import pytest

from app import create_app


@pytest.fixture()
def client():
    app = create_app({"TESTING": True})

    @app.get("/boom")
    def boom():
        raise RuntimeError("simulated failure")

    app.config["PROPAGATE_EXCEPTIONS"] = False
    return app.test_client()


def test_health(client):
    r = client.get("/health")
    assert r.status_code == 200 and r.json["status"] == "healthy"


def test_index_renders(client):
    assert b"Deployed via Azure Pipelines" in client.get("/").data


def test_info(client):
    assert {"version", "build", "monitoring"} <= set(client.get("/api/info").json)


def test_echo_ok(client):
    r = client.post("/api/echo", json={"message": " hi "})
    assert r.status_code == 200 and r.json["echo"] == "hi"


@pytest.mark.parametrize("payload,code", [({}, 422), ({"message": ""}, 422), ({"message": "x" * 501}, 422), ({"message": 5}, 422)])
def test_echo_validation(client, payload, code):
    assert client.post("/api/echo", json=payload).status_code == code


def test_echo_bad_json(client):
    r = client.post("/api/echo", data="not json", content_type="application/json")
    assert r.status_code == 400 and "error" in r.json


def test_404_is_json(client):
    r = client.get("/nope")
    assert r.status_code == 404 and r.json["error"]["code"] == 404


def test_405(client):
    assert client.get("/api/echo").status_code == 405


def test_unhandled_exception_returns_500_json(client):
    r = client.get("/boom")
    assert r.status_code == 500 and r.json["error"]["message"] == "Internal server error."


def test_request_id_header(client):
    assert client.get("/health", headers={"X-Request-ID": "abc"}).headers["X-Request-ID"] == "abc"
