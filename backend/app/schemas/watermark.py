import uuid

from pydantic import BaseModel


class WatermarkOut(BaseModel):
    """Text to draw over the video, moving every few seconds."""

    user_id: uuid.UUID
    phone: str
    text: str
