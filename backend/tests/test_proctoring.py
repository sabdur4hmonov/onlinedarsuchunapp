import uuid
from datetime import datetime, timedelta

from app.core.config import get_settings
from tests.test_exams import setup_exam, start


async def test_camera_requires_separate_consent_and_events_stay_advisory(client, db, monkeypatch):
    monkeypatch.setattr(get_settings(), "proctor_face_hold_ms", 500)
    _, exam, student, teacher = await setup_exam(client, db, kinds=("single_choice",), proctoring=True)
    url = f"/exams/{exam['id']}/start"
    response = await client.post(url, headers=student.headers())
    assert response.status_code == 403 and response.json()["detail"]["code"] == "exam_camera_consent_required"
    response = await client.post(url, headers=student.headers(), json={"camera_consent": True})
    assert response.status_code == 200, response.text
    attempt = response.json()
    assert attempt["proctoring_config"]["face_hold_ms"] == 500
    body = {"events": [{
        "id": str(uuid.uuid4()), "event_type": "no_face",
        "started_at": attempt["started_at"], "duration_ms": 500, "details": {"face_count": 0},
    }]}
    events = f"/exam-attempts/{attempt['id']}/events"
    assert (await client.post(events, headers=student.headers(), json=body)).status_code == 200
    assert (await client.post(events, headers=student.headers(), json=body)).status_code == 200
    detail = f"/teacher/exams/{exam['id']}/attempts"
    response = await client.get(detail, headers=teacher.headers())
    assert response.json()[0]["risk"] == {"no_face": {"count": 1, "duration_ms": 500}}
    response = await client.get(f"{detail}/{attempt['id']}", headers=teacher.headers())
    assert len(response.json()["timeline"]) == 1
    await client.put(f"/exam-attempts/{attempt['id']}/answers/{exam['questions'][0]['id']}",
                     headers=student.headers(), json={"revision": 1, "option_ids": [exam["questions"][0]["options"][0]["id"]]})
    submitted = await client.post(f"/exam-attempts/{attempt['id']}/submit", headers=student.headers())
    assert submitted.json()["score"] == 100 and submitted.json()["passed"]
    assert (await client.post(events, headers=student.headers(), json=body)).status_code == 409


async def test_events_reject_images_outside_dates_and_camera_on_unflagged_exam(client, db):
    _, exam, student, _ = await setup_exam(client, db, kinds=("single_choice",))
    attempt = await start(client, exam, student)
    path = f"/exam-attempts/{attempt['id']}/events"
    event = {"id": str(uuid.uuid4()), "event_type": "app_backgrounded", "started_at": attempt["started_at"],
             "duration_ms": 0}
    response = await client.post(path, headers=student.headers(), json={"events": [{**event, "image": "invalid"}]})
    assert response.status_code == 422
    earlier = datetime.fromisoformat(attempt["started_at"]) - timedelta(minutes=1)
    response = await client.post(path, headers=student.headers(), json={"events": [{**event, "started_at": earlier.isoformat()}]})
    assert response.status_code == 422
    response = await client.post(path, headers=student.headers(), json={"events": [{**event, "event_type": "camera_error"}]})
    assert response.status_code == 403
    assert (await client.post(path, headers=student.headers(), json={"events": [event]})).status_code == 200
