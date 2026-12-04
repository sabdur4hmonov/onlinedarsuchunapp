import logging
from functools import lru_cache

from app.core.config import get_settings
from app.services.video.base import (
    PlaybackCredentials,
    UploadCredentials,
    VideoInfo,
    VideoProvider,
    VideoProviderError,
    Watermark,
)
from app.services.video.bunny import BunnyStreamProvider
from app.services.video.mock import MockVideoProvider
from app.services.video.vdocipher import VdoCipherProvider

logger = logging.getLogger(__name__)

__all__ = [
    "BunnyStreamProvider",
    "MockVideoProvider",
    "PlaybackCredentials",
    "UploadCredentials",
    "VdoCipherProvider",
    "VideoInfo",
    "VideoProvider",
    "VideoProviderError",
    "Watermark",
    "get_video_provider",
]


@lru_cache
def get_video_provider() -> VideoProvider:
    """Select the configured provider or preserve the legacy automatic selection."""
    settings = get_settings()
    choice = settings.video_provider or ("vdocipher" if settings.vdocipher_api_secret else "mock")
    if choice == "bunny":
        if not all((settings.bunny_library_id, settings.bunny_api_key,
                    settings.bunny_cdn_hostname, settings.bunny_token_auth_key)):
            raise RuntimeError("Bunny requires BUNNY_LIBRARY_ID, BUNNY_API_KEY, BUNNY_CDN_HOSTNAME and BUNNY_TOKEN_AUTH_KEY")
        return BunnyStreamProvider(
            library_id=settings.bunny_library_id,
            api_key=settings.bunny_api_key,
            cdn_hostname=settings.bunny_cdn_hostname,
            token_auth_key=settings.bunny_token_auth_key,
            api_base_url=settings.bunny_api_base_url,
        )
    if choice == "vdocipher":
        if not settings.vdocipher_api_secret:
            raise RuntimeError("VDOCIPHER_API_SECRET is required by VIDEO_PROVIDER=vdocipher")
        return VdoCipherProvider(settings.vdocipher_api_secret, settings.vdocipher_api_base_url)
    if settings.environment == "production":
        raise RuntimeError("Production refuses the mock video provider")
    logger.warning("MockVideoProvider is used (no real DRM, dev only)")
    return MockVideoProvider(
        auto_ready=True,
        upload_base_url=settings.mock_video_upload_url or None,
        processing_seconds=settings.mock_video_processing_seconds,
        hls_url=settings.mock_hls_url,
    )
