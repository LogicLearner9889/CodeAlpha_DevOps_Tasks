"""Flask application factory with structured logging, health checks and JSON error handling."""
import logging
import os
import sys
import time
import uuid

from flask import Flask, g, jsonify, render_template_string, request
from werkzeug.exceptions import HTTPException

logger = logging.getLogger("app")

LANDING = """<!doctype html><html lang="en"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1"><title>Azure CI/CD Demo</title>
<style>
body{margin:0;font-family:system-ui,sans-serif;background:#0b1220;color:#e6edf7;display:grid;place-items:center;min-height:100vh}
.card{background:#111a2e;border:1px solid #1f2d4d;border-radius:16px;padding:2rem 2.5rem;max-width:520px;text-align:center}
.dot{display:inline-block;width:12px;height:12px;border-radius:50%;background:#2ecc71;margin-right:8px;animation:p 1.6s infinite}
@keyframes p{0%{box-shadow:0 0 0 0 #2ecc7199}70%{box-shadow:0 0 0 12px #2ecc7100}100%{box-shadow:0 0 0 0 #2ecc7100}}
code{background:#0b1220;padding:2px 8px;border-radius:6px;color:#7cc4ff}
</style></head><body><div class="card">
<h1>🚀 Deployed via Azure Pipelines</h1>
<p><span class="dot"></span>Service is healthy</p>
<p>Version <code>{{ v }}</code> · Build <code>{{ b }}</code></p>
<p><a style="color:#7cc4ff" href="/health">/health</a> · <a style="color:#7cc4ff" href="/api/info">/api/info</a></p>
</div></body></html>"""


def configure_logging() -> None:
    logging.basicConfig(
        level=os.getenv("LOG_LEVEL", "INFO").upper(),
        format="%(asctime)s %(levelname)s %(name)s [%(request_id)s] %(message)s",
        stream=sys.stdout,
    )
    old_factory = logging.getLogRecordFactory()

    def factory(*a, **kw):
        record = old_factory(*a, **kw)
        record.request_id = getattr(g, "request_id", "-") if _in_ctx() else "-"
        return record

    logging.setLogRecordFactory(factory)


def _in_ctx() -> bool:
    try:
        from flask import has_request_context
        return has_request_context()
    except Exception:  # pragma: no cover
        return False


def init_monitoring() -> bool:
    """Enable Azure Application Insights when a connection string is configured.

    Monitoring must never crash the app, so every failure is logged and swallowed.
    """
    conn = os.getenv("APPLICATIONINSIGHTS_CONNECTION_STRING")
    if not conn:
        logger.info("Application Insights disabled (no connection string).")
        return False
    try:
        from azure.monitor.opentelemetry import configure_azure_monitor
        configure_azure_monitor(connection_string=conn)
        logger.info("Application Insights enabled.")
        return True
    except Exception:
        logger.exception("Could not initialise Application Insights; continuing without it.")
        return False


def create_app(config: dict | None = None) -> Flask:
    configure_logging()
    app = Flask(__name__)
    app.config.update(
        APP_VERSION=os.getenv("APP_VERSION", "dev"),
        BUILD_ID=os.getenv("BUILD_ID", "local"),
        START_TIME=time.time(),
        MAX_CONTENT_LENGTH=1024 * 1024,  # 1 MB request cap
    )
    if config:
        app.config.update(config)
    if not app.config.get("TESTING"):
        init_monitoring()

    @app.before_request
    def _start():
        g.request_id = request.headers.get("X-Request-ID", uuid.uuid4().hex[:12])
        g.t0 = time.perf_counter()

    @app.after_request
    def _finish(resp):
        ms = (time.perf_counter() - g.get("t0", time.perf_counter())) * 1000
        resp.headers["X-Request-ID"] = g.get("request_id", "-")
        resp.headers["X-Content-Type-Options"] = "nosniff"
        resp.headers["X-Frame-Options"] = "DENY"
        logger.info("%s %s -> %s (%.1f ms)", request.method, request.path, resp.status_code, ms)
        return resp

    @app.get("/")
    def index():
        return render_template_string(LANDING, v=app.config["APP_VERSION"], b=app.config["BUILD_ID"])

    @app.get("/health")
    def health():
        return jsonify(status="healthy", uptime_s=round(time.time() - app.config["START_TIME"], 1))

    @app.get("/api/info")
    def info():
        return jsonify(
            version=app.config["APP_VERSION"],
            build=app.config["BUILD_ID"],
            monitoring=bool(os.getenv("APPLICATIONINSIGHTS_CONNECTION_STRING")),
        )

    @app.post("/api/echo")
    def echo():
        data = request.get_json(silent=True)
        if not isinstance(data, dict):
            return _error(400, "Request body must be a JSON object.")
        msg = data.get("message")
        if not isinstance(msg, str) or not msg.strip():
            return _error(422, "Field 'message' is required and must be a non-empty string.")
        if len(msg) > 500:
            return _error(422, "Field 'message' must be at most 500 characters.")
        return jsonify(echo=msg.strip())

    @app.errorhandler(HTTPException)
    def http_error(e: HTTPException):
        return _error(e.code or 500, e.description or e.name)

    @app.errorhandler(Exception)
    def unhandled(e: Exception):
        logger.exception("Unhandled exception")
        return _error(500, "Internal server error.")

    return app


def _error(code: int, message: str):
    resp = jsonify(error={"code": code, "message": message, "request_id": g.get("request_id", "-")})
    resp.status_code = code
    return resp
