import hashlib
import hmac
import json
from urllib.parse import urljoin

import httpx
import pytest

from app.core.config import Settings, get_settings
from app.main import app
from app.models import LessonStatus
from app.services.video import BunnyStreamProvider, MockVideoProvider, VdoCipherProvider, get_video_provider
from app.services.video.base import VideoInfo, VideoProviderError
from app.services.video.bunny import sign_hls_url
from tests.conftest import audit_events
from tests.test_playback import _setup


GUID = "657bb740-a71b-4529-a012-528021c31a92"
VIDEOS = "/library/133/videos"
API_KEY = "test-api-key"
WEBHOOK_TOKEN = "test-callback-token"
SIGNING_KEY = "test-read-only-key"


def _provider(handler):
    return BunnyStreamProvider(
        library_id=133, api_key=API_KEY, cdn_hostname="cdn.example",
        token_auth_key="SecurityKey", transport=httpx.MockTransport(handler),
    )


async def test_tus_credentials(monkeypatch):
    monkeypatch.setattr("app.services.video.bunny.time.time", lambda: 1000)

    def handler(request):
        assert (request.method, request.url.host, request.url.path) == ("POST", "video.bunnycdn.com", VIDEOS)
        assert request.headers["AccessKey"] == API_KEY
        assert json.loads(request.content) == {"title": "Test"}
        return httpx.Response(200, json={"guid": GUID})

    upload = await _provider(handler).create_upload(title="Test")
    assert upload.video_id == GUID
    assert upload.protocol == "tus"
    assert upload.upload_url == "https://video.bunnycdn.com/tusupload"
    assert upload.fields == {}
    assert upload.headers == {
        "AuthorizationSignature": hashlib.sha256(f"133{API_KEY}4600{GUID}".encode()).hexdigest(),
        "AuthorizationExpire": "4600", "LibraryId": "133", "VideoId": GUID,
    }


@pytest.mark.parametrize(("code", "status"), [
    (0, LessonStatus.UPLOADING), (1, LessonStatus.PROCESSING), (2, LessonStatus.PROCESSING),
    (3, LessonStatus.PROCESSING), (4, LessonStatus.READY), (5, LessonStatus.FAILED),
    (6, LessonStatus.FAILED), (7, LessonStatus.PROCESSING), (8, LessonStatus.READY),
    (99, LessonStatus.PROCESSING),
])
async def test_get_video_info(code, status):
    def handler(request):
        assert (request.method, request.url.path) == ("GET", f"{VIDEOS}/{GUID}")
        return httpx.Response(200, json={"status": code, "length": 605})

    assert await _provider(handler).get_video_info(GUID) == VideoInfo(status, 605)


@pytest.mark.parametrize("accepted", [True, False])
async def test_fetch_recording_into_known_video_and_delete(accepted):
    source = "https://storage.example/recording.mp4"
    calls = []

    def handler(request):
        calls.append((request.method, request.url.path))
        if request.url.path == VIDEOS:
            assert json.loads(request.content) == {"title": "Dars"}
            return httpx.Response(200, json={"guid": GUID})
        if request.url.path.endswith("/fetch"):
            assert json.loads(request.content) == {"url": source}
            return httpx.Response(200, json={"success": accepted})
        return httpx.Response(404)

    provider = _provider(handler)
    if accepted:
        assert await provider.import_from_url(url=source, title="Dars") == GUID
        await provider.delete_video(GUID)
    else:
        with pytest.raises(VideoProviderError):
            await provider.import_from_url(url=source, title="Dars")
    assert await provider.get_video_info(GUID) is None
    assert calls == [
        ("POST", VIDEOS), ("POST", f"{VIDEOS}/{GUID}/fetch"),
        ("DELETE", f"{VIDEOS}/{GUID}"), ("GET", f"{VIDEOS}/{GUID}"),
    ]


def test_bunny_cdn_signature_and_relative_segment():
    # Output from Bunny's reference signer for this UUID, key and expiry.
    # https://github.com/BunnyWay/BunnyCDN.TokenAuthentication/blob/master/python3/token.py
    expected = (
        "https://cdn.example/bcdn_token=HS256-kWAH_Nl2viAwNyXLpGeE9j1IdZHu13oFjTmbTdUrTyQ"
        f"&token_path=%2F{GUID}%2F&expires=1598024587/{GUID}/playlist.m3u8"
    )
    url = sign_hls_url("cdn.example", GUID, "SecurityKey", 1598024587)
    assert url == expected
    assert urljoin(url, "720p/segment-1.ts") == expected.replace("playlist.m3u8", "720p/segment-1.ts")


def test_webhook_parsing():
    provider = _provider(None)
    event = {"VideoLibraryId": 133, "VideoGuid": GUID, "Status": 5}
    assert provider.parse_webhook(event) == GUID
    assert provider.parse_webhook({**event, "VideoLibraryId": 134}) is None
    assert provider.parse_webhook({**event, "VideoGuid": "../bad"}) is None
    assert provider.parse_webhook({**event, "IsLiveStreamWebhook": True}) is None


@pytest.mark.parametrize(("duration", "expected_ttl"), [(600, 2400), (20000, 14400)])
async def test_bunny_playback_and_signed_webhook(client, db, video, monkeypatch, duration, expected_ttl):
    student, lesson, tokens = await _setup(client, db, video, status=LessonStatus.PROCESSING)
    lesson.provider = "bunny"
    lesson.provider_video_id = GUID
    await db.commit()

    def handler(request):
        assert (request.method, request.url.path) == ("GET", f"{VIDEOS}/{GUID}")
        return httpx.Response(200, json={"status": 4, "length": duration})

    app.dependency_overrides[get_video_provider] = lambda: _provider(handler)
    settings = get_settings()
    monkeypatch.setattr(settings, "bunny_library_id", 133)
    monkeypatch.setattr(settings, "bunny_webhook_secret", WEBHOOK_TOKEN)
    monkeypatch.setattr(settings, "bunny_webhook_signing_key", SIGNING_KEY)

    def signed(library_id):
        content = json.dumps({"VideoLibraryId": library_id, "VideoGuid": GUID, "Status": 5}).encode()
        headers = {
            "X-BunnyStream-Signature-Version": "v1",
            "X-BunnyStream-Signature-Algorithm": "hmac-sha256",
            "X-BunnyStream-Signature": hmac.digest(SIGNING_KEY.encode(), content, "sha256").hex(),
        }
        return content, headers

    webhook = "/webhooks/bunny"
    content, headers = signed(133)
    assert (await client.post(webhook, content=content, headers=headers)).status_code == 401
    params = {"token": WEBHOOK_TOKEN}
    assert (await client.post(webhook, params=params, content=content + b" ", headers=headers)).status_code == 401
    wrong_content, wrong_headers = signed(134)
    assert (await client.post(webhook, params=params, content=wrong_content, headers=wrong_headers)).status_code == 400
    response = await client.post(webhook, params=params, content=content, headers=headers)
    assert response.json() == {"status": "ok", "lesson_status": "ready"}
    assert len(await audit_events(db, "webhook_rejected")) == 3

    response = await client.post(f"/lessons/{lesson.id}/playback", headers=tokens.headers())
    assert response.status_code == 200
    body = response.json()
    assert body["kind"] == "hls"
    assert body["hls_url"].endswith(f"/{GUID}/playlist.m3u8")
    assert body["expires_in"] == expected_ttl
    assert body["otp"] is None and body["playback_info"] is None
    assert body["watermark"] == {
        "user_id": student["id"], "phone": student["phone"], "text": f"{student['phone']} | ID: {student['id']}",
    }


@pytest.mark.parametrize(("choice", "environment", "vdo_key", "expected"), [
    ("", "development", "", MockVideoProvider),
    ("", "development", "test-vdo-key", VdoCipherProvider),
    ("mock", "development", "test-vdo-key", MockVideoProvider),
    ("bunny", "production", "", BunnyStreamProvider),
    ("mock", "production", "test-vdo-key", None),
    ("", "production", "", None),
    ("vdocipher", "development", "", None),
])
def test_provider_selection(monkeypatch, choice, environment, vdo_key, expected):
    settings = Settings.model_construct(
        video_provider=choice, environment=environment, vdocipher_api_secret=vdo_key,
        bunny_library_id=133, bunny_cdn_hostname="cdn.example",
        bunny_api_key=API_KEY, bunny_token_auth_key="test-cdn-key",
    )
    monkeypatch.setattr("app.services.video.get_settings", lambda: settings)
    get_video_provider.cache_clear()
    try:
        if expected is None:
            with pytest.raises(RuntimeError):
                get_video_provider()
        else:
            assert isinstance(get_video_provider(), expected)
    finally:
        get_video_provider.cache_clear()
