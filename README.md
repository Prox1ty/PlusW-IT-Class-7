# Broken Flask + Postgres: Docker Debugging Exercise

LinkedIn post: https://www.linkedin.com/feed/update/urn:li:activity:7539795106804092929/

A small Flask app that counts page visits in a PostgreSQL database, run with Docker Compose. I started with a deliberately broken setup and debugged it step by step, using build errors, `docker logs`, and `docker inspect`-style checks.

Built as the hands-on project for Class 6 (AI-Assisted Debugging of Docker Builds and Image Issues) of the Plus W IT training course.

## What it does

Each request to `/` creates a `visits` table if needed, inserts a row, and returns the total, e.g. `Visits: 3`. The count is stored in Postgres in a named volume, so it survives container restarts.

## Project structure

```
flask-broken/
├── app.py                # Flask app (connects to Postgres via env vars)
├── requirements.txt      # Python dependencies
├── Dockerfile            # Builds the web image
├── docker-compose.yaml   # Runs web + db together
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

## Screenshots

### 1. Build error: typo in `COPY`
Docker points to the exact Dockerfile line with `>>>`. The root cause is at the bottom of the output.

![COPY typo build error](screenshots/01-copy-typo-build-error.png)

### 2. Dependency error: version does not exist
`pip` lists every available version, which makes the wrong pin easy to spot.

![pip version error](screenshots/02-pip-version-error.png)

### 3. Runtime error: container exits immediately
The build succeeded, but the app crashed at start. `docker ps -a` shows `Exited (1)`, and `docker logs` shows the missing module.

![Container exits with code 1](screenshots/03-module-not-found-exit1.png)

### 4. Database connection refused
Inside the web container, `localhost` is the container itself, not Postgres. The fix is to use the Compose service name `db`.

![Database connection refused](screenshots/04-db-connection-refused-500.png)

### 5. File permissions with a non-root user
Before: `/app` is owned by root and the app user cannot write. After: `chown -R appuser /app` fixes it.

![Permission denied before and after](screenshots/05-permission-denied-before-after.png)

### 6. Data persists in a named volume
After `docker compose down` and `up -d`, the visit counter keeps counting instead of resetting.

![Volume persistence](screenshots/06-volume-persists-visits-3.png)

## Bugs found and fixed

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
- Fix one thing at a time and rebuild after each fix.
