# ---------- Stage 1: build wheels ----------
FROM python:3.12-slim AS builder
WORKDIR /build
COPY requirements.txt .
RUN pip wheel --no-cache-dir --wheel-dir /wheels -r requirements.txt

# ---------- Stage 2: runtime ----------
FROM python:3.12-slim
ENV PYTHONDONTWRITEBYTECODE=1 PYTHONUNBUFFERED=1 PORT=8000
ARG APP_VERSION=dev
ARG BUILD_ID=local
ENV APP_VERSION=${APP_VERSION} BUILD_ID=${BUILD_ID}
RUN useradd --create-home --uid 10001 appuser
WORKDIR /home/appuser
COPY --from=builder /wheels /wheels
RUN pip install --no-cache-dir --no-index --find-links=/wheels /wheels/* && rm -rf /wheels
COPY app ./app
USER appuser
EXPOSE 8000
HEALTHCHECK --interval=30s --timeout=5s --start-period=10s --retries=3 \
  CMD python -c "import urllib.request,os;urllib.request.urlopen(f'http://127.0.0.1:{os.environ.get(\"PORT\",\"8000\")}/health',timeout=3)" || exit 1
CMD ["sh","-c","gunicorn app.wsgi:app --bind 0.0.0.0:${PORT} --workers 2 --timeout 60 --access-logfile -"]
