"""Flask web application served by Gunicorn inside a Docker container.

Features:
  * Structured JSON logging to stdout (container friendly)
  * Liveness (/health) and readiness (/ready) probes
  * Centralised error handling with JSON or HTML responses
  * Request ID propagation for traceability
  * Configuration exclusively through environment variables
"""
import json
import logging
import os
import socket
import sys
import tempfile
import threading
import time
import uuid
from datetime import datetime, timezone

from flask import Flask, g, jsonify, render_template, request
from werkzeug.exceptions import HTTPException

START_TIME = time.time()


class Config:
    APP_NAME = os.getenv("APP_NAME", "Docker Web Server")
    APP_VERSION = os.getenv("APP_VERSION", "1.0.0")
    APP_ENV = os.getenv("APP_ENV", "production")
    LOG_LEVEL = os.getenv("LOG_LEVEL", "INFO").upper()
    ENABLE_DEBUG_ENDPOINTS = os.getenv("ENABLE_DEBUG_ENDPOINTS", "false").lower() == "true"
    MAX_CONTENT_LENGTH = int(os.getenv("MAX_CONTENT_LENGTH", str(1024 * 64)))


class JsonFormatter(logging.Formatter):
    """Emit one JSON object per log line."""

    def format(self, record):
        payload = {
            "time": datetime.now(timezone.utc).isoformat(),
            "level": record.levelname,
            "logger": record.name,
            "message": record.getMessage(),
        }
        for key in ("request_id", "method", "path", "status", "duration_ms", "remote_addr"):
            value = getattr(record, key, None)
            if value is not None:
                payload[key] = value
        if record.exc_info:
            payload["exception"] = self.formatException(record.exc_info)
        return json.dumps(payload)


def configure_logging(level):
    handler = logging.StreamHandler(sys.stdout)
    handler.setFormatter(JsonFormatter())
    root = logging.getLogger()
    root.handlers = [handler]
    if level not in logging._nameToLevel:
        level = "INFO"
    root.setLevel(level)


_stats_lock = threading.Lock()
_stats = {"requests_total": 0, "errors_total": 0}


def create_app(config=Config):
    configure_logging(config.LOG_LEVEL)
    log = logging.getLogger("webserver")

    app = Flask(__name__)
    app.config.from_object(config)

    # ------------------------------------------------------------------
    # Request lifecycle hooks
    # ------------------------------------------------------------------
    @app.before_request
    def start_request():
        g.start = time.perf_counter()
        g.request_id = request.headers.get("X-Request-ID") or uuid.uuid4().hex

    @app.after_request
    def finish_request(response):
        duration = (time.perf_counter() - getattr(g, "start", time.perf_counter())) * 1000
        response.headers["X-Request-ID"] = getattr(g, "request_id", "-")
        response.headers["X-Content-Type-Options"] = "nosniff"
        response.headers["X-Frame-Options"] = "DENY"
        response.headers["Referrer-Policy"] = "no-referrer"
        with _stats_lock:
            _stats["requests_total"] += 1
            if response.status_code >= 500:
                _stats["errors_total"] += 1
        if request.path not in ("/health", "/ready"):
            log.info(
                "request completed",
                extra={
                    "request_id": getattr(g, "request_id", "-"),
                    "method": request.method,
                    "path": request.path,
                    "status": response.status_code,
                    "duration_ms": round(duration, 2),
                    "remote_addr": request.headers.get("X-Real-IP", request.remote_addr),
                },
            )
        return response

    # ------------------------------------------------------------------
    # Pages
    # ------------------------------------------------------------------
    @app.route("/")
    def index():
        return render_template(
            "index.html",
            name=config.APP_NAME,
            version=config.APP_VERSION,
            env=config.APP_ENV,
            hostname=socket.gethostname(),
        )

    # ------------------------------------------------------------------
    # Health probes
    # ------------------------------------------------------------------
    @app.route("/health")
    def health():
        """Liveness: the process is running and able to answer requests."""
        return jsonify(status="ok", uptime_seconds=int(time.time() - START_TIME)), 200

    @app.route("/ready")
    def ready():
        """Readiness: dependencies required to serve traffic are usable."""
        checks = {}
        try:
            with tempfile.NamedTemporaryFile(dir=tempfile.gettempdir()) as handle:
                handle.write(b"ok")
            checks["filesystem"] = "ok"
        except OSError as exc:
            checks["filesystem"] = f"failed: {exc}"
        healthy = all(value == "ok" for value in checks.values())
        return jsonify(status="ready" if healthy else "not_ready", checks=checks), (200 if healthy else 503)

    # ------------------------------------------------------------------
    # API
    # ------------------------------------------------------------------
    @app.route("/api/info")
    def info():
        with _stats_lock:
            stats = dict(_stats)
        return jsonify(
            name=config.APP_NAME,
            version=config.APP_VERSION,
            environment=config.APP_ENV,
            hostname=socket.gethostname(),
            pid=os.getpid(),
            uptime_seconds=int(time.time() - START_TIME),
            worker_stats=stats,
            timestamp=datetime.now(timezone.utc).isoformat(),
        )

    @app.route("/api/echo", methods=["POST"])
    def echo():
        if not request.is_json:
            return jsonify(error="unsupported_media_type", message="Content-Type must be application/json"), 415
        payload = request.get_json(silent=True)
        if payload is None:
            return jsonify(error="bad_request", message="Request body is not valid JSON"), 400
        if not isinstance(payload, dict) or "message" not in payload:
            return jsonify(error="validation_error", message="Field 'message' is required"), 422
        message = payload["message"]
        if not isinstance(message, str) or not 1 <= len(message) <= 500:
            return jsonify(error="validation_error", message="'message' must be a string of 1 to 500 characters"), 422
        return jsonify(echo=message, length=len(message), request_id=g.request_id), 200

    if config.ENABLE_DEBUG_ENDPOINTS:
        @app.route("/api/debug/fail")
        def debug_fail():
            raise RuntimeError("Intentional failure for troubleshooting exercises")

        @app.route("/api/debug/slow")
        def debug_slow():
            delay = min(max(request.args.get("seconds", default=5, type=int), 0), 30)
            time.sleep(delay)
            return jsonify(slept=delay)

    # ------------------------------------------------------------------
    # Error handling
    # ------------------------------------------------------------------
    def wants_json():
        if request.path.startswith("/api/") or request.path in ("/health", "/ready"):
            return True
        best = request.accept_mimetypes.best_match(["application/json", "text/html"])
        return best == "application/json" and request.accept_mimetypes[best] > request.accept_mimetypes["text/html"]

    def error_response(status, title, message):
        if wants_json():
            return jsonify(error=title.lower().replace(" ", "_"), message=message,
                           request_id=getattr(g, "request_id", "-")), status
        return render_template("error.html", status=status, title=title, message=message,
                               request_id=getattr(g, "request_id", "-")), status

    @app.errorhandler(HTTPException)
    def handle_http_exception(exc):
        return error_response(exc.code or 500, exc.name, exc.description)

    @app.errorhandler(Exception)
    def handle_unexpected(exc):
        log.exception("unhandled exception", extra={"request_id": getattr(g, "request_id", "-")})
        return error_response(500, "Internal Server Error", "An unexpected error occurred. Reference the request ID when reporting this issue.")

    return app


app = create_app()

if __name__ == "__main__":
    app.run(host="0.0.0.0", port=int(os.getenv("PORT", "8000")))
