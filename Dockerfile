# Python 3.12 base image
FROM python:3.12-slim

# GIT_SHA passed as build argument -> environment variable
ARG GIT_SHA=unknown
ENV GIT_SHA=${GIT_SHA} \
    LOG_FORMAT=json \
    PYTHONUNBUFFERED=1 \
    PYTHONDONTWRITEBYTECODE=1

WORKDIR /app

# Install dependencies
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt

# Copy app/ into the working directory
COPY app/ .

# Run as non-root user
RUN useradd -r -u 10001 appuser && chown -R appuser /app
USER appuser

EXPOSE 8080

# Health check on /health
HEALTHCHECK --interval=30s --timeout=5s --start-period=15s --retries=3 \
  CMD python -c "import urllib.request,sys; sys.exit(0 if urllib.request.urlopen('http://localhost:8080/health').status==200 else 1)"

# Start command
CMD ["uvicorn", "main:app", "--host", "0.0.0.0", "--port", "8080"]
