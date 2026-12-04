import uuid
from typing import Annotated, Literal

from pydantic import AwareDatetime, BaseModel, ConfigDict, Field, StringConstraints, model_validator

Title = Annotated[str, StringConstraints(strip_whitespace=True, min_length=1, max_length=255)]
Prompt = Annotated[str, StringConstraints(strip_whitespace=True, min_length=1, max_length=2000)]
Kind = Literal["single_choice", "multiple_choice", "short_text"]
ResultTiming = Literal["after_submit", "after_close", "never"]


class OptionIn(BaseModel):
    text: Prompt
    is_correct: bool


class QuestionIn(BaseModel):
    kind: Kind
    prompt: Prompt
    points: int = Field(ge=1, le=100)
    options: list[OptionIn] = Field(default_factory=list, max_length=12)

    @model_validator(mode="after")
    def validate_options(self):
        correct = sum(option.is_correct for option in self.options)
        if self.kind == "short_text" and not self.options:
            return self
        if len(self.options) >= 2 and (
            self.kind == "single_choice" and correct == 1 or self.kind == "multiple_choice" and correct >= 1
        ):
            return self
        raise ValueError("Savol turiga mos javob variantlarini belgilang")


class QuestionTextIn(BaseModel):
    prompt: Prompt
    option_texts: dict[uuid.UUID, Prompt] = Field(default_factory=dict, max_length=12)


class ExamIn(BaseModel):
    model_config = ConfigDict(extra="forbid")

    title: Title
    description: str = Field(default="", max_length=4000)
    opens_at: AwareDatetime
    closes_at: AwareDatetime
    duration_minutes: int | None = Field(default=None, ge=1, le=1440)
    max_attempts: int | None = Field(default=None, ge=1, le=20)
    pass_score_percent: int | None = Field(default=None, ge=0, le=100)
    shuffle_questions: bool | None = None
    shuffle_options: bool | None = None
    show_results: ResultTiming | None = None
    proctoring_enabled: bool | None = None


class StartIn(BaseModel):
    model_config = ConfigDict(extra="forbid")

    camera_consent: bool = False


class AnswerIn(BaseModel):
    model_config = ConfigDict(extra="forbid")

    revision: int = Field(ge=1, le=2147483647)
    option_ids: list[uuid.UUID] = Field(default_factory=list, max_length=12)
    text: str | None = Field(default=None, max_length=4000)


class GradeIn(BaseModel):
    points: int = Field(ge=0, le=100)
