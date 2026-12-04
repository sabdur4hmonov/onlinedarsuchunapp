import json
import logging

from app.api.routes import health
from app.core.http_logging import JsonFormatter
from app.core.config import get_settings


async def test_liveness_and_sanitized_request_ids(client, caplog):
    with caplog.at_level(logging.INFO, logger="app.http"):
        response = await client.get("/healthz", params={"probe": "sensitive-query-data"}, headers={"X-Request-ID": "abc_123"})
        assert response.status_code == 200
        assert response.headers["X-Request-ID"] == "abc_123"
        record = next(record for record in caplog.records if record.name == "app.http")
        data = json.loads(JsonFormatter().format(record))
        assert data["route"] == "/healthz"
        assert data["request_id"] == "abc_123"
        assert "sensitive-query-data" not in data["message"]
        generated = await client.get("/healthz", headers={"X-Request-ID": "not a valid id"})
        assert len(generated.headers["X-Request-ID"]) == 32


async def test_public_app_config_only_returns_the_minimum_version(client, monkeypatch):
    monkeypatch.setattr(get_settings(), "min_supported_version", "1.2.3")
    response = await client.get("/app/config")
    assert response.status_code == 200
    assert response.json() == {"min_supported_version": "1.2.3"}
    assert response.headers["cache-control"] == "no-store"


async def test_readiness_depends_on_database_and_redis(client, monkeypatch):
    async def database_up():
        return True

    async def redis_up():
        return "ok"

    async def redis_down():
        return "unavailable"

    async def database_down():
        return False

    monkeypatch.setattr(health, "database_ready", database_up)
    monkeypatch.setattr(health, "redis_ready", redis_up)
    assert (await client.get("/readyz")).json() == {"status": "ok", "database": "ok", "redis": "ok"}
    monkeypatch.setattr(health, "redis_ready", redis_down)
    assert (await client.get("/readyz")).status_code == 503
    monkeypatch.setattr(health, "database_ready", database_down)
    unavailable = await client.get("/readyz")
    assert unavailable.status_code == 503 and unavailable.json()["database"] == "unavailable"
    assert (await client.get("/healthz")).status_code == 200
