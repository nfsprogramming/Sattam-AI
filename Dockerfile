# syntax=docker/dockerfile:1

# --- Stage 1: Builder ---
FROM python:3.11.11-slim-bookworm AS builder

ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    PIP_NO_CACHE_DIR=1 \
    PIP_DISABLE_PIP_VERSION_CHECK=1

WORKDIR /build

RUN apt-get update && apt-get install -y --no-install-recommends \
    build-essential \
    && rm -rf /var/lib/apt/lists/*

COPY scripts/ai_backend/requirements.txt .
RUN python -m venv /opt/venv \
    && /opt/venv/bin/pip install --upgrade pip \
    && /opt/venv/bin/pip install -r requirements.txt

# --- Stage 2: Production Runtime ---
FROM python:3.11.11-slim-bookworm AS runtime

ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    PATH="/opt/venv/bin:$PATH" \
    NUMPY_DB_DIR="/app/datasets/numpy_db" \
    FASTEMBED_CACHE_PATH="/app/models"

# Create non-root user and group
RUN groupadd --gid 10001 sattam \
    && useradd --uid 10001 --gid sattam --shell /usr/sbin/nologin --create-home sattam

WORKDIR /app

COPY --from=builder /opt/venv /opt/venv
COPY --chown=sattam:sattam scripts/ai_backend/ /app/backend/

COPY datasets/numpy_db/ /app/datasets/numpy_db/
RUN python -c "from fastembed import TextEmbedding; TextEmbedding('sentence-transformers/all-MiniLM-L6-v2')" \
    && chown -R sattam:sattam /app

USER sattam

WORKDIR /app/backend

EXPOSE 8000

HEALTHCHECK --interval=30s --timeout=5s --start-period=20s --retries=3 \
    CMD python -c "import urllib.request; urllib.request.urlopen('http://127.0.0.1:8000/', timeout=3)" || exit 1

CMD ["gunicorn", "api:app", "-k", "uvicorn.workers.UvicornWorker", "--bind", "0.0.0.0:8000", "--workers", "1", "--timeout", "120", "--access-logfile", "-"]
