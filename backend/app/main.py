"""FastAPI entrypoint, exception handlers, CORS, and single-server static hosting."""

from __future__ import annotations

from contextlib import asynccontextmanager
from pathlib import Path
from typing import AsyncIterator

from fastapi import FastAPI, Request, status
from fastapi.exceptions import RequestValidationError
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import JSONResponse
from fastapi.staticfiles import StaticFiles
from starlette.exceptions import HTTPException as StarletteHTTPException

from app.api.routes import get_job_manager, router as api_router, shutdown_job_manager
from app.api.schemas import ApiErrorDetailSchema, ValidationIssueSchema


def _default_error_code(status_code: int) -> str:
    if status_code == 404:
        return "not_found"
    if status_code == 409:
        return "conflict"
    if status_code == 422:
        return "validation_error"
    if status_code >= 500:
        return "server_error"
    return "http_error"


@asynccontextmanager
async def _lifespan(_: FastAPI) -> AsyncIterator[None]:
    get_job_manager()
    try:
        yield
    finally:
        shutdown_job_manager(wait=True)


app = FastAPI(
    title="Faculty Timetable Optimizer API",
    version="1.0.0",
    lifespan=_lifespan,
)

app.add_middleware(
    CORSMiddleware,
    allow_origin_regex=r"^https?://(localhost|127\.0\.0\.1)(:\d+)?$",
    allow_methods=["*"],
    allow_headers=["*"],
)


@app.exception_handler(RequestValidationError)
async def request_validation_exception_handler(
    _request: Request,
    exc: RequestValidationError,
) -> JSONResponse:
    issues: list[ValidationIssueSchema] = []
    for err in exc.errors():
        loc = ".".join(str(part) for part in err.get("loc", ()))
        issues.append(
            ValidationIssueSchema(
                code=str(err.get("type", "validation_error")),
                path=loc,
                message=str(err.get("msg", "Validation error")),
            )
        )
    summary = "; ".join(issue.message for issue in issues) or "Request validation failed."
    payload = ApiErrorDetailSchema(
        code="validation_error",
        message=summary,
        issues=issues,
    ).model_dump(mode="json")
    return JSONResponse(
        status_code=status.HTTP_422_UNPROCESSABLE_CONTENT,
        content=payload,
    )


@app.exception_handler(StarletteHTTPException)
async def http_exception_handler(
    _request: Request,
    exc: StarletteHTTPException,
) -> JSONResponse:
    detail = exc.detail
    if isinstance(detail, dict) and {"code", "message", "issues"}.issubset(detail):
        return JSONResponse(status_code=exc.status_code, content=detail)
    message = detail if isinstance(detail, str) and detail else f"HTTP {exc.status_code}"
    payload = ApiErrorDetailSchema(
        code=_default_error_code(exc.status_code),
        message=message,
        issues=[],
    ).model_dump(mode="json")
    return JSONResponse(status_code=exc.status_code, content=payload)


@app.exception_handler(Exception)
async def unhandled_exception_handler(
    _request: Request,
    _exc: Exception,
) -> JSONResponse:
    payload = ApiErrorDetailSchema(
        code="server_error",
        message="Internal server error.",
        issues=[],
    ).model_dump(mode="json")
    return JSONResponse(
        status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
        content=payload,
    )


app.include_router(api_router)

_FRONTEND_BUILD_DIR = (
    Path(__file__).resolve().parents[2] / "frontend" / "build" / "web"
)
if _FRONTEND_BUILD_DIR.is_dir():
    app.mount(
        "/",
        StaticFiles(directory=str(_FRONTEND_BUILD_DIR), html=True),
        name="frontend",
    )
