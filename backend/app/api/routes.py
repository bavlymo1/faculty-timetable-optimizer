"""FastAPI REST router exposing strictly the 7 OpenAPI contract endpoints."""

from __future__ import annotations

from typing import Any

from fastapi import APIRouter, Query, status
from fastapi.responses import JSONResponse

from app.api.schemas import (
    ApiErrorDetailSchema,
    CancelResponseSchema,
    CompareRequestSchema,
    HealthResponse,
    JobAcceptedSchema,
    JobListSchema,
    JobSchema,
    OptimizeRequestSchema,
    ProblemSchema,
    ValidationResultSchema,
)
from app.services.job_manager import (
    JobConflictError,
    JobManager,
    JobNotFoundError,
)
from app.services.storage import resolve_db_path
from app.services.validator import (
    validate_config,
    validate_problem,
)

router = APIRouter(prefix="/api")

_job_manager: JobManager | None = None


def get_job_manager() -> JobManager:
    """Return the process-wide JobManager singleton."""
    global _job_manager
    if _job_manager is None:
        _job_manager = JobManager(db_path=resolve_db_path())
    return _job_manager


def set_job_manager(manager: JobManager | None) -> None:
    """Replace the JobManager singleton (primarily for isolated tests)."""
    global _job_manager
    _job_manager = manager


def shutdown_job_manager(*, wait: bool = True) -> None:
    """Shut down and clear the process-wide JobManager singleton if active."""
    global _job_manager
    if _job_manager is not None:
        manager = _job_manager
        _job_manager = None
        manager.shutdown(wait=wait)


def _error_response(
    status_code: int,
    code: str,
    message: str,
    issues: list[dict[str, str]] | None = None,
) -> JSONResponse:
    payload = ApiErrorDetailSchema(
        code=code,
        message=message,
        issues=issues or [],
    ).model_dump(mode="json")
    return JSONResponse(status_code=status_code, content=payload)


def _validate_submission(
    problem_dict: dict[str, Any],
    config_dict: dict[str, Any],
) -> JSONResponse | None:
    report = validate_problem(problem_dict)
    if not report.valid:
        return _error_response(
            status.HTTP_422_UNPROCESSABLE_CONTENT,
            "invalid_problem",
            "Problem validation failed.",
            [issue.to_dict() for issue in report.errors],
        )
    config_issues = validate_config(config_dict)
    if config_issues:
        return _error_response(
            status.HTTP_422_UNPROCESSABLE_CONTENT,
            "invalid_config",
            "Optimization configuration failed validation.",
            [issue.to_dict() for issue in config_issues],
        )
    return None


@router.get("/health", response_model=HealthResponse, status_code=status.HTTP_200_OK)
def check_health() -> HealthResponse:
    return HealthResponse(status="ok")


@router.post(
    "/validate",
    response_model=ValidationResultSchema,
    status_code=status.HTTP_200_OK,
)
def validate_problem_endpoint(payload: ProblemSchema) -> dict[str, Any]:
    report = validate_problem(payload.model_dump(mode="python"))
    return report.to_dict()


@router.post(
    "/optimize",
    response_model=JobAcceptedSchema,
    status_code=status.HTTP_202_ACCEPTED,
)
def start_optimization(payload: OptimizeRequestSchema) -> Any:
    problem_dict = payload.problem.model_dump(mode="python")
    config_dict = payload.config.model_dump(mode="python")

    validation_err = _validate_submission(problem_dict, config_dict)
    if validation_err is not None:
        return validation_err

    try:
        return get_job_manager().submit_optimize(
            payload.algorithm,
            problem_dict,
            config_dict,
        )
    except JobConflictError as exc:
        return _error_response(status.HTTP_409_CONFLICT, exc.code, exc.message)


@router.post(
    "/compare",
    response_model=JobAcceptedSchema,
    status_code=status.HTTP_202_ACCEPTED,
)
def start_comparison(payload: CompareRequestSchema) -> Any:
    problem_dict = payload.problem.model_dump(mode="python")
    config_dict = payload.config.model_dump(mode="python")

    validation_err = _validate_submission(problem_dict, config_dict)
    if validation_err is not None:
        return validation_err

    try:
        return get_job_manager().submit_compare(problem_dict, config_dict)
    except JobConflictError as exc:
        return _error_response(status.HTTP_409_CONFLICT, exc.code, exc.message)


@router.get("/jobs", response_model=JobListSchema, status_code=status.HTTP_200_OK)
def list_jobs(
    limit: int = Query(default=20, ge=1, le=100),
    offset: int = Query(default=0, ge=0),
) -> dict[str, Any]:
    return get_job_manager().list_jobs(limit=limit, offset=offset)


@router.get("/jobs/{job_id}", response_model=JobSchema, status_code=status.HTTP_200_OK)
def get_job(job_id: str) -> Any:
    try:
        return get_job_manager().get_job(job_id)
    except JobNotFoundError as exc:
        return _error_response(status.HTTP_404_NOT_FOUND, "not_found", str(exc))


@router.post(
    "/jobs/{job_id}/cancel",
    response_model=CancelResponseSchema,
    status_code=status.HTTP_202_ACCEPTED,
)
def cancel_job(job_id: str) -> Any:
    try:
        payload, http_status = get_job_manager().cancel_job(job_id)
        return JSONResponse(status_code=http_status, content=payload)
    except JobNotFoundError as exc:
        return _error_response(status.HTTP_404_NOT_FOUND, "not_found", str(exc))
    except JobConflictError as exc:
        return _error_response(status.HTTP_409_CONFLICT, exc.code, exc.message)
