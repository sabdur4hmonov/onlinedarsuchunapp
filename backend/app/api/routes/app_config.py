from fastapi import APIRouter, Response

from app.core.config import get_settings

router = APIRouter(prefix="/app", tags=["system"])


@router.get("/config")
async def app_config(response: Response) -> dict[str, str]:
    response.headers["Cache-Control"] = "no-store"
    return {"min_supported_version": get_settings().min_supported_version}
