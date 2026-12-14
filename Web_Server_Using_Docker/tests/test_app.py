import os
import sys

import pytest

sys.path.insert(0, os.path.join(os.path.dirname(__file__), "..", "app"))

from app import Config, create_app  # noqa: E402


class DebugConfig(Config):
    ENABLE_DEBUG_ENDPOINTS = True


@pytest.fixture()
def client():
    return create_app().test_client()


@pytest.fixture()
def debug_client():
    application = create_app(DebugConfig)
    application.config["PROPAGATE_EXCEPTIONS"] = False
    return application.test_client()


def test_index_page(client):
    response = client.get("/")
    assert response.status_code == 200
    assert b"Containerized Web Server" in response.data


def test_health(client):
    response = client.get("/health")
    assert response.status_code == 200
    assert response.get_json()["status"] == "ok"


def test_ready(client):
    response = client.get("/ready")
    assert response.status_code == 200
    assert response.get_json()["status"] == "ready"


def test_info(client):
    data = client.get("/api/info").get_json()
    assert {"name", "version", "hostname", "uptime_seconds"} <= data.keys()


def test_request_id_header(client):
    response = client.get("/health", headers={"X-Request-ID": "abc123"})
    assert response.headers["X-Request-ID"] == "abc123"


def test_not_found_json_for_api(client):
    response = client.get("/api/missing")
    assert response.status_code == 404
    assert response.get_json()["error"] == "not_found"


def test_not_found_html_for_browser(client):
    response = client.get("/missing", headers={"Accept": "text/html"})
    assert response.status_code == 404
    assert b"Not Found" in response.data


def test_method_not_allowed(client):
    assert client.get("/api/echo").status_code == 405


def test_echo_success(client):
    response = client.post("/api/echo", json={"message": "hello"})
    assert response.status_code == 200
    assert response.get_json()["echo"] == "hello"


def test_echo_wrong_content_type(client):
    assert client.post("/api/echo", data="x", content_type="text/plain").status_code == 415


def test_echo_invalid_json(client):
    response = client.post("/api/echo", data="{bad", content_type="application/json")
    assert response.status_code == 400


def test_echo_validation(client):
    assert client.post("/api/echo", json={}).status_code == 422
    assert client.post("/api/echo", json={"message": ""}).status_code == 422
    assert client.post("/api/echo", json={"message": "x" * 501}).status_code == 422


def test_debug_endpoint_disabled_by_default(client):
    assert client.get("/api/debug/fail").status_code == 404


def test_unhandled_exception_returns_500(debug_client):
    response = debug_client.get("/api/debug/fail")
    assert response.status_code == 500
    assert response.get_json()["error"] == "internal_server_error"
