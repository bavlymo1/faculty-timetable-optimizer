"""Pydantic v2 API schemas aligned 1:1 with shared/openapi_contract.yaml."""

from __future__ import annotations

from typing import Any, Literal

from pydantic.json_schema import SkipJsonSchema
from pydantic import BaseModel, ConfigDict, Field, StrictBool, StrictFloat, StrictInt, field_validator, model_serializer


class _StrictModel(BaseModel):
    model_config = ConfigDict(extra="forbid")


class HealthResponse(_StrictModel):
    status: Literal["ok"] = "ok"


class _ProblemFields(_StrictModel):
    # Only optional input fields may be omitted. Job responses retain explicit nulls.
    @field_validator("allowed_room_ids", "slot_minutes", check_fields=False)
    @classmethod
    def reject_null(cls, value: Any) -> Any:
        if value is None:
            raise ValueError("Omit optional fields instead of sending null.")
        return value

    @model_serializer(mode="wrap")
    def serialize(self, handler):
        return {k: v for k, v in handler(self).items() if v is not None}


class CourseSchema(_ProblemFields):
    id: str
    name: str
    department: str
    allowed_room_ids: list[str] | SkipJsonSchema[None] = Field(default_factory=lambda: None)


class LecturerSchema(_StrictModel):
    id: str
    name: str
    department: str


class ClassroomSchema(_StrictModel):
    id: str
    name: str


class StudentGroupSchema(_StrictModel):
    id: str
    name: str
    mandatory_course_ids: list[str]


class WorkingScheduleSchema(_ProblemFields):
    days: list[str]
    slots: list[str]
    slot_minutes: StrictInt | SkipJsonSchema[None] = Field(default_factory=lambda: None)


class ProblemSchema(_StrictModel):
    courses: list[CourseSchema]
    lecturers: list[LecturerSchema]
    rooms: list[ClassroomSchema]
    student_groups: list[StudentGroupSchema]
    elective_pairs: list[list[str]]
    requirements_matrix: dict[str, dict[str, StrictInt]]
    working_schedule: WorkingScheduleSchema


class ValidationIssueSchema(_StrictModel):
    code: str
    path: str
    message: str


class ValidationResultSchema(_StrictModel):
    valid: StrictBool
    session_count: StrictInt
    errors: list[ValidationIssueSchema]
    warnings: list[ValidationIssueSchema]


class ApiErrorDetailSchema(_StrictModel):
    code: str
    message: str
    issues: list[ValidationIssueSchema]


class LocalSearchConfigSchema(_StrictModel):
    elite_fraction: StrictFloat | StrictInt = Field(default=0.15)
    max_attempts: StrictInt = Field(default=10)


class OptimizationConfigSchema(_StrictModel):
    population_size: StrictInt = Field(default=80)
    max_generations: StrictInt = Field(default=200)
    evaluation_budget: StrictInt = Field(default=15000)
    crossover_rate: StrictFloat | StrictInt = Field(default=0.85)
    mutation_rate: StrictFloat | StrictInt = Field(default=0.10)
    tournament_size: StrictInt = Field(default=3)
    elite_count: StrictInt = Field(default=2)
    seed: StrictInt = Field(default=42)
    local_search: LocalSearchConfigSchema = Field(
        default_factory=LocalSearchConfigSchema
    )


class OptimizeRequestSchema(_StrictModel):
    algorithm: Literal["ga", "ma"]
    problem: ProblemSchema
    config: OptimizationConfigSchema


class CompareRequestSchema(_StrictModel):
    problem: ProblemSchema
    config: OptimizationConfigSchema


JobStatusLiteral = Literal[
    "queued",
    "running",
    "cancelling",
    "completed",
    "cancelled",
    "failed",
]
OptimizationModeLiteral = Literal["ga", "ma", "compare"]
AlgorithmTypeLiteral = Literal["ga", "ma"]
StopReasonLiteral = Literal[
    "evaluation_budget",
    "max_generations",
    "optimal",
    "cancelled",
]
ConstraintKindLiteral = Literal[
    "lecturer_conflict",
    "room_conflict",
    "group_conflict",
    "elective_overlap",
    "student_gap",
]


class JobAcceptedSchema(_StrictModel):
    job_id: str
    status: Literal["queued"]


class CancelResponseSchema(_StrictModel):
    job_id: str
    status: JobStatusLiteral


class FitnessSchema(_StrictModel):
    hard_violations: StrictInt
    soft_penalty: StrictInt


class BreakdownSchema(_StrictModel):
    lecturer_conflicts: StrictInt
    room_conflicts: StrictInt
    group_conflicts: StrictInt
    elective_overlaps: StrictInt
    student_gaps: StrictInt


class HistoryPointSchema(_StrictModel):
    generation: StrictInt
    fitness_evaluations: StrictInt
    fitness: FitnessSchema
    elapsed_ms: StrictInt


class AssignmentSchema(_StrictModel):
    session_id: str
    course_id: str
    lecturer_id: str
    room_id: str
    day: str
    slot: str
    group_ids: list[str]


class ConstraintDetailSchema(_StrictModel):
    kind: ConstraintKindLiteral
    resource_ids: list[str]
    day: str
    slots: list[str]
    session_ids: list[str]
    count: StrictInt


class MetricsSchema(_StrictModel):
    elapsed_ms: StrictInt
    generations: StrictInt
    fitness_evaluations: StrictInt
    seed: StrictInt
    stop_reason: StopReasonLiteral


class AlgorithmResultSchema(_StrictModel):
    algorithm: AlgorithmTypeLiteral
    feasible: StrictBool
    fitness: FitnessSchema
    constraint_breakdown: BreakdownSchema
    assignments: list[AssignmentSchema]
    metrics: MetricsSchema
    history: list[HistoryPointSchema]
    constraint_details: list[ConstraintDetailSchema]


class JobResultsSchema(_StrictModel):
    ga: AlgorithmResultSchema | None
    ma: AlgorithmResultSchema | None


class JobProgressSchema(_StrictModel):
    algorithm: AlgorithmTypeLiteral
    generation: StrictInt
    max_generations: StrictInt
    fitness_evaluations: StrictInt
    evaluation_budget: StrictInt
    fitness: FitnessSchema | None
    elapsed_ms: StrictInt
    history: list[HistoryPointSchema]


class JobSummarySchema(_StrictModel):
    job_id: str
    algorithm: OptimizationModeLiteral
    status: JobStatusLiteral
    created_at: str
    started_at: str | None
    finished_at: str | None


class JobListSchema(_StrictModel):
    items: list[JobSummarySchema]
    limit: StrictInt
    offset: StrictInt
    total: StrictInt


class JobSchema(_StrictModel):
    job_id: str
    algorithm: OptimizationModeLiteral
    status: JobStatusLiteral
    created_at: str
    started_at: str | None
    finished_at: str | None
    problem: ProblemSchema
    config: OptimizationConfigSchema
    progress: JobProgressSchema | None
    results: JobResultsSchema
    error: ApiErrorDetailSchema | None
