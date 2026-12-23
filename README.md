LinkedIn Post: https://lnkd.in/p/ef_z6_Uj
# Flask + Postgres with Jenkins CI

A small Flask app that counts page visits in a PostgreSQL database, run with Docker Compose. This repo builds on my Class 6 Docker debugging exercise and adds the Class 7 work: Jenkins on AWS EC2, part of the Plus W IT training course.

## Class 7: Jenkins on AWS EC2

### Server setup

- Ubuntu EC2 instance
- Java 21 and Jenkins (LTS) from the official Jenkins apt repository
- Security group: ports 22 and 8080

```bash
sudo apt update
sudo apt install -y fontconfig openjdk-21-jre
sudo mkdir -p /etc/apt/keyrings
sudo wget -O /etc/apt/keyrings/jenkins-keyring.asc https://pkg.jenkins.io/debian-stable/jenkins.io-2026.key
echo "deb [signed-by=/etc/apt/keyrings/jenkins-keyring.asc] https://pkg.jenkins.io/debian-stable binary/" | sudo tee /etc/apt/sources.list.d/jenkins.list > /dev/null
sudo apt update
sudo apt install -y jenkins git
sudo systemctl enable --now jenkins
```

### Freestyle job

The job pulls the `main` branch of this repo and runs this shell step:

```bash
ls -l
find . -name "*.py" -exec python3 -m py_compile {} +
echo "Build OK"
```

It checks the Python files for syntax errors. It does not run or test the app.

The `Jenkinsfile` is a simple example of Build, Test and Deploy stages that only print messages. The Freestyle job does not use it.

## The app

Each request to `/` creates a `visits` table if needed, inserts a row, and returns the total, e.g. `Visits: 3`. The count is stored in a named volume, so it survives container restarts.

## Project structure

```
├── app.py                # Flask app (connects to Postgres via env vars)
├── requirements.txt      # Python dependencies
├── Dockerfile            # Builds the web image
├── docker-compose.yaml   # Runs web + db together
├── Jenkinsfile           # Example pipeline
├── .env.example          # Template for required environment variables
├── .dockerignore         # Keeps .env out of the image
└── .gitignore            # Keeps .env out of Git
```

## Run it

Requires Docker with the Compose plugin.

```bash
cp .env.example .env      # then edit the values if you like
docker compose up --build
```

In another terminal:

```bash
curl http://localhost:5000        # Visits: 1, then 2, 3, ...
```

Stop it:

```bash
docker compose down        # removes containers, keeps the data volume
docker compose down -v     # also deletes the volume (counter resets)
```

## Configuration

Set in `.env` (never commit this file):

| Variable | Purpose |
|---|---|
| `DB_NAME` | Database name, used by both Postgres and Flask |
| `DB_USER` | Database user |
| `DB_PASSWORD` | Database password |

Compose also sets `DB_HOST=db` for the web service. `db` is the Postgres service name, which Docker's internal DNS resolves to its container.

## Class 6: bugs found and fixed

| # | Stage | Symptom | Root cause | Fix |
|---|---|---|---|---|
| 1 | Build | `pull access denied for pyhton` | Typo in `FROM` | `FROM python:3.12-slim` |
| 2 | Build | `"/requirment.txt": not found` | Typo in `COPY` filename | `COPY requirements.txt .` |
| 3 | Build | `No matching distribution found for psycopg2-binary==2.9.99` | Version does not exist | Pin `psycopg2-binary==2.9.9` |
| 4 | Runtime | `ModuleNotFoundError: No module named 'flask'`, container exits with code 1 | Flask missing from `requirements.txt` | Add `Flask` |
| 5 | Network | Connection refused from the host | App bound to `127.0.0.1` inside the container | `app.run(host="0.0.0.0", port=5000)` |
| 6 | Port | `EXPOSE 8000` but app on 5000 | Wrong documented port | `EXPOSE 5000` |
| 7 | Database | `connection to server at "localhost" ... refused` (HTTP 500) | `localhost` inside the web container is itself, not Postgres | Compose service `db`, `DB_HOST=db`, shared env vars |
| 8 | Permissions | `touch: Permission denied` in `/app` | App runs as non-root `appuser`, but `/app` was root-owned | `mkdir -p logs && chown -R appuser /app` |

## Key takeaways

- Read errors from the bottom up: root cause first, then the failing step, then the Dockerfile line.
- Build-time failures (`docker build`) and run-time failures (`docker logs`) need different tools.
- `localhost` means "this machine", and inside a container that is the container itself.
- Copy `requirements.txt` and install before copying the code, so the layer cache skips `pip install` on code edits.
- Run as a non-root user, and keep secrets out of images with `.dockerignore`.
- A Jenkins Freestyle job can pull code from GitHub and check it on each build.

## Screenshots

### Jenkins service running
![Service running](screenshots/01-jenkins-service-running.png)

### Setup wizard
![Setup wizard](screenshots/02-setup-wizard.png)

### Dashboard
![Dashboard](screenshots/03-dashboard.png)

### Build stuck: /tmp too small, so the node was offline
![Waiting for executor](screenshots/04-build-waiting-for-executor.png)

### First successful build
![Build success](screenshots/05-first-build-success.png)

### Console output, build #1
![Console 1](screenshots/06-console-output-build-1.png)

### Console output, build #2
![Console 2](screenshots/07-console-output-build-2.png)
