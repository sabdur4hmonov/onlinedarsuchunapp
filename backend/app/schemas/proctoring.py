import uuid
from typing import Literal

from pydantic import AwareDatetime, BaseModel, ConfigDict, Field, model_validator

CameraEvent = Literal["no_face", "multiple_faces", "looking_away", "camera_blocked", "camera_error"]
EventType = CameraEvent | Literal["app_backgrounded", "screen_capture_detected"]


class ProctoringDetails(BaseModel):
    model_config = ConfigDict(extra="forbid", strict=True)

    face_count: int | None = Field(default=None, ge=0, le=20)
    yaw: int | None = Field(default=None, ge=-180, le=180)
    pitch: int | None = Field(default=None, ge=-180, le=180)


class ProctoringEventIn(BaseModel):
    model_config = ConfigDict(extra="forbid")

    id: uuid.UUID
    event_type: EventType
    started_at: AwareDatetime
    duration_ms: int = Field(ge=0, le=86_400_000)
    details: ProctoringDetails = Field(default_factory=ProctoringDetails)

    @model_validator(mode="after")
    def validate_event_details(self):
        details = self.details
        if self.event_type == "no_face" and details.face_count != 0:
            raise ValueError("no_face requires face_count=0")
        if self.event_type == "multiple_faces" and (details.face_count is None or details.face_count < 2):
            raise ValueError("multiple_faces requires face_count >= 2")
        if self.event_type != "looking_away" and (details.yaw is not None or details.pitch is not None):
            raise ValueError("angles are only accepted for looking_away")
        if self.event_type not in {"no_face", "multiple_faces"} and details.face_count is not None:
            raise ValueError("face_count is only accepted for face-count events")
        return self


class ProctoringBatch(BaseModel):
    model_config = ConfigDict(extra="forbid")

    events: list[ProctoringEventIn] = Field(min_length=1, max_length=40)
