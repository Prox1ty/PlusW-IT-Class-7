FROM python:3.12-slim
WORKDIR /app
COPY requirements.txt .
RUN pip install -r requirements.txt
COPY . .
RUN useradd -m appuser \
	&& mkdir -p logs \
	&& chown -R appuser /app
USER appuser
EXPOSE 5000
CMD ["python", "app.py"]
