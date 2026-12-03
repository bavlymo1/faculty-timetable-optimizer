from fastapi.testclient import TestClient

from app.main import app

client = TestClient(app)


def test_health_check_and_cors() -> None:
    response = client.get("/api/health", headers={"Origin": "http://localhost:8080"})
    assert response.status_code == 200
    assert response.json() == {"status": "ok"}
    assert response.headers.get("access-control-allow-origin") == "http://localhost:8080"

    blocked = client.get("/api/health", headers={"Origin": "https://example.com"})
    assert blocked.status_code == 200
    assert "access-control-allow-origin" not in blocked.headers


def test_openapi_and_docs_available() -> None:
    openapi = client.get("/openapi.json")
    assert openapi.status_code == 200
    assert "/api/health" in openapi.json()["paths"]

    docs = client.get("/docs")
    assert docs.status_code == 200
    assert "text/html" in docs.headers["content-type"]
