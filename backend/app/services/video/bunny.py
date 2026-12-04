import base64
import hashlib
import hmac
import time
import uuid
from urllib.parse import quote

import httpx

from app.models import LessonStatus
from app.services.video.base import (
    PlaybackCredentials,
    UploadCredentials,
    VideoInfo,
    VideoProvider,
    VideoProviderError,
    Watermark,
)


# Get Video states (distinct from webhook events). Uploaded, processing,
# transcoding, JIT segmenting, and unknown states fall through to PROCESSING.
# https://github.com/BunnyWay/bunny-stream-react-native/blob/main/src/api/models/video.ts
_STATUS = {
    0: LessonStatus.UPLOADING,  # Created
    4: LessonStatus.READY,  # Finished
    5: LessonStatus.FAILED,  # Error
    6: LessonStatus.FAILED,  # Upload failed
    8: LessonStatus.READY,  # JIT playlists created
}


def _video_guid(value: object) -> str | None:
    try:
        return str(uuid.UUID(value)) if isinstance(value, str) else None
    except ValueError:
        return None


def sign_hls_url(hostname: str, video_id: str, key: str, expires: int) -> str:
    # Path tokens survive relative HLS playlist, segment and key requests.
    # https://docs.bunny.net/cdn/security/token-authentication/advanced
    path = f"/{video_id}/"
    message = f"{path}{expires}token_path={path}".encode()
    digest = hmac.digest(key.encode(), message, "sha256")
    signature = base64.urlsafe_b64encode(digest).decode().rstrip("=")
    token = f"bcdn_token=HS256-{signature}&token_path={quote(path, safe='')}&expires={expires}"
    return f"https://{hostname}/{token}{path}playlist.m3u8"


class BunnyStreamProvider(VideoProvider):
    name = "bunny"
    playback_kind = "hls"

    def __init__(
        self, *, library_id: int, api_key: str, cdn_hostname: str, token_auth_key: str,
        api_base_url: str = "https://video.bunnycdn.com", transport: httpx.AsyncBaseTransport | None = None,
    ) -> None:
        self.library_id = library_id
        self.api_key = api_key
        self.cdn_hostname = cdn_hostname
        self.token_auth_key = token_auth_key
        self.api_base_url = api_base_url.rstrip("/")
        self.transport = transport

    async def _request(self, method: str, path: str, *, body: dict | None = None) -> httpx.Response:
        url = f"{self.api_base_url}/library/{self.library_id}/videos{path}"
        try:
            async with httpx.AsyncClient(transport=self.transport, timeout=20) as client:
                response = await client.request(method, url, headers={"AccessKey": self.api_key}, json=body)
        except httpx.RequestError:
            raise VideoProviderError("Bunny Stream request failed") from None
        if response.is_success or (response.status_code == 404 and method in {"GET", "DELETE"}):
            return response
        raise VideoProviderError(f"Bunny Stream returned HTTP {response.status_code}")

    @staticmethod
    def _json(response: httpx.Response) -> dict:
        try:
            data = response.json()
        except ValueError:
            raise VideoProviderError("Bunny Stream returned invalid JSON") from None
        if not isinstance(data, dict):
            raise VideoProviderError("Bunny Stream returned an invalid response")
        return data

    async def _create_video(self, title: str) -> str:
        # https://docs.bunny.net/api-reference/stream/manage-videos/create-video
        response = await self._request("POST", "", body={"title": title})
        video_id = _video_guid(self._json(response).get("guid"))
        if video_id is None:
            raise VideoProviderError("Bunny Stream did not return a video GUID")
        return video_id

    async def create_upload(self, *, title: str) -> UploadCredentials:
        video_id = await self._create_video(title)
        expires = str(int(time.time()) + 3600)
        library_id = str(self.library_id)
        # https://docs.bunny.net/stream/tus-resumable-uploads
        signature = hashlib.sha256(f"{library_id}{self.api_key}{expires}{video_id}".encode()).hexdigest()
        return UploadCredentials(
            video_id=video_id,
            upload_url=f"{self.api_base_url}/tusupload",
            fields={},
            protocol="tus",
            headers={
                "AuthorizationSignature": signature,
                "AuthorizationExpire": expires,
                "LibraryId": library_id,
                "VideoId": video_id,
            },
        )

    async def import_from_url(self, *, url: str, title: str) -> str:
        # Fetching into an existing video lets the recording keep the GUID while Bunny queues the job.
        # https://docs.bunny.net/api-reference/stream/manage-videos/fetch-video
        # https://github.com/BunnyWay/bunny-stream-android/blob/main/docs/ManageVideosApi.md#videoFetchVideo
        video_id = await self._create_video(title)
        try:
            response = await self._request("POST", f"/{video_id}/fetch", body={"url": url})
            if self._json(response).get("success") is not True:
                raise VideoProviderError("Bunny Stream did not accept the video fetch")
        except VideoProviderError:
            try:
                await self.delete_video(video_id)
            except VideoProviderError:
                pass  # Preserve the original fetch error for the recording retry.
            raise
        return video_id

    async def get_video_info(self, video_id: str) -> VideoInfo | None:
        # https://docs.bunny.net/api-reference/stream/manage-videos/get-video
        response = await self._request("GET", f"/{quote(video_id, safe='')}")
        if response.status_code == 404:
            return None
        data = self._json(response)
        status, length = data.get("status"), data.get("length")
        return VideoInfo(
            status=_STATUS.get(status, LessonStatus.PROCESSING) if type(status) is int else LessonStatus.PROCESSING,
            duration_seconds=length if type(length) is int and length >= 0 else None,
        )

    async def create_playback(self, video_id: str, *, ttl_seconds: int, watermark: Watermark) -> PlaybackCredentials:
        guid = _video_guid(video_id)
        if guid is None:
            raise VideoProviderError("Invalid Bunny Stream video GUID")
        expires = int(time.time()) + ttl_seconds
        # https://docs.bunny.net/stream/storage-structure
        url = sign_hls_url(self.cdn_hostname, guid, self.token_auth_key, expires)
        return PlaybackCredentials(kind="hls", expires_in=ttl_seconds, hls_url=url)

    async def delete_video(self, video_id: str) -> None:
        # https://docs.bunny.net/api-reference/stream/manage-videos/delete-video
        await self._request("DELETE", f"/{quote(video_id, safe='')}")

    def parse_webhook(self, payload: dict) -> str | None:
        # https://docs.bunny.net/stream/webhooks
        if type(payload.get("VideoLibraryId")) is not int or payload["VideoLibraryId"] != self.library_id:
            return None
        if payload.get("IsLiveStreamWebhook"):
            return None
        return _video_guid(payload.get("VideoGuid"))
