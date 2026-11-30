from fastapi.testclient import TestClient

from backend.main import app

client = TestClient(app)


def test_root_returns_api_message():
    response = client.get("/")
    assert response.status_code == 200
    assert response.json() == {"message": "DevOps Study Tracker API"}


def test_health_returns_healthy():
    response = client.get("/health")
    assert response.status_code == 200
    assert response.json() == {"status": "healthy"}
