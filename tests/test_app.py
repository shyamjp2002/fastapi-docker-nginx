import fakeredis
import pytest
from fastapi.testclient import TestClient

import app as app_module


class BrokenRedis:
    """Redis stand-in whose commands always fail, for error-path coverage."""

    def __init__(self, message="connection refused"):
        self.message = message

    def set(self, *args, **kwargs):
        raise ConnectionError(self.message)

    def get(self, *args, **kwargs):
        raise ConnectionError(self.message)

    def ping(self):
        raise ConnectionError(self.message)


@pytest.fixture
def fake_redis(monkeypatch):
    client = fakeredis.FakeRedis(decode_responses=True)
    monkeypatch.setattr(app_module, "redis_client", client)
    return client


@pytest.fixture
def broken_redis(monkeypatch):
    client = BrokenRedis()
    monkeypatch.setattr(app_module, "redis_client", client)
    return client


@pytest.fixture
def client():
    with TestClient(app_module.app) as test_client:
        yield test_client


def test_test_endpoint_writes_and_reads_back(client, fake_redis):
    response = client.get("/api/test")

    assert response.status_code == 200
    assert response.json() == {"message": "Hello World!"}
    assert fake_redis.get("message") == "Hello World!"


def test_test_endpoint_returns_error_when_redis_unavailable(client, broken_redis):
    response = client.get("/api/test")

    assert response.status_code == 200
    assert response.json() == {"error": "connection refused"}


@pytest.mark.parametrize("path", ["/api/health", "/api/redis/health"])
def test_health_endpoints_report_ok(client, fake_redis, path):
    response = client.get(path)

    assert response.status_code == 200
    assert response.json() == {"status": "ok"}


@pytest.mark.parametrize("path", ["/api/health", "/api/redis/health"])
def test_health_endpoints_report_error_when_redis_unavailable(client, broken_redis, path):
    response = client.get(path)

    assert response.status_code == 200
    assert response.json() == {"status": "error", "error": "connection refused"}


def test_redis_client_configuration():
    kwargs = app_module.redis_client.get_connection_kwargs()

    assert kwargs["host"] == "redis"
    assert kwargs["port"] == 6379
    assert kwargs["decode_responses"] is True
    assert kwargs["socket_connect_timeout"] == 5
    assert kwargs["socket_timeout"] == 5


def test_cors_allows_any_origin(client, fake_redis):
    response = client.get("/api/health", headers={"Origin": "https://example.com"})

    assert response.headers["access-control-allow-origin"] == "https://example.com"
    assert response.headers["access-control-allow-credentials"] == "true"


def test_cors_preflight_allows_arbitrary_method_and_header(client):
    response = client.options(
        "/api/test",
        headers={
            "Origin": "https://example.com",
            "Access-Control-Request-Method": "DELETE",
            "Access-Control-Request-Headers": "X-Custom",
        },
    )

    assert response.status_code == 200
    assert response.headers["access-control-allow-origin"] == "https://example.com"


def test_unknown_route_returns_404(client):
    assert client.get("/api/does-not-exist").status_code == 404
