"""Thread-safe in-memory job manager for asynchronous optimization & comparison."""

from __future__ import annotations

import copy
import threading
import uuid
from collections.abc import Mapping
from concurrent.futures import ThreadPoolExecutor
from dataclasses import dataclass, field
from datetime import datetime, timezone
from enum import Enum
from typing import Any

from app.core import OptimizationResult, ProgressSnapshot, StopReason
from app.domain import TimetableProblem
from app.services.runner_service import RunConfig, RunnerService


class JobStatus(str, Enum):
    """Exact 6 lifecycle states aligned 1:1 with OpenAPI JobStatus."""

    QUEUED = "queued"
    RUNNING = "running"
    CANCELLING = "cancelling"
    COMPLETED = "completed"
    CANCELLED = "cancelled"
    FAILED = "failed"

    @property
    def is_active(self) -> bool:
        return self in (JobStatus.QUEUED, JobStatus.RUNNING, JobStatus.CANCELLING)

    @property
    def is_terminal(self) -> bool:
        return self in (JobStatus.COMPLETED, JobStatus.CANCELLED, JobStatus.FAILED)


class JobNotFoundError(Exception):
    """Raised when a requested job_id does not exist."""

    def __init__(self, job_id: str) -> None:
        self.job_id = job_id
        super().__init__(f'Job "{job_id}" was not found.')


class JobConflictError(Exception):
    """Raised on active job concurrency conflict or cancelling a terminal job."""

    def __init__(self, code: str, message: str) -> None:
        self.code = code
        self.message = message
        super().__init__(message)


def _utc_now_iso() -> str:
    return datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


@dataclass
class _JobRecord:
    job_id: str
    algorithm: str
    status: JobStatus
    created_at: str
    problem: dict[str, Any]
    config: dict[str, Any]
    started_at: str | None = None
    finished_at: str | None = None
    progress: dict[str, Any] | None = None
    results: dict[str, dict[str, Any] | None] = field(
        default_factory=lambda: {"ga": None, "ma": None}
    )
    error: dict[str, Any] | None = None
    cancel_event: threading.Event = field(default_factory=threading.Event)

    def to_summary_dict(self) -> dict[str, Any]:
        return {
            "job_id": self.job_id,
            "algorithm": self.algorithm,
            "status": self.status.value,
            "created_at": self.created_at,
            "started_at": self.started_at,
            "finished_at": self.finished_at,
        }

    def to_full_dict(self) -> dict[str, Any]:
        return {
            "job_id": self.job_id,
            "algorithm": self.algorithm,
            "status": self.status.value,
            "created_at": self.created_at,
            "started_at": self.started_at,
            "finished_at": self.finished_at,
            "problem": copy.deepcopy(self.problem),
            "config": copy.deepcopy(self.config),
            "progress": copy.deepcopy(self.progress),
            "results": copy.deepcopy(self.results),
            "error": copy.deepcopy(self.error),
        }


class JobManager:
    """Manages background GA, MA, and Compare jobs with cooperative cancellation."""

    def __init__(
        self,
        runner: RunnerService | None = None,
        *,
        max_workers: int = 1,
    ) -> None:
        self._runner = runner if runner is not None else RunnerService()
        self._executor = ThreadPoolExecutor(
            max_workers=max_workers,
            thread_name_prefix="timetable-job",
        )
        self._lock = threading.Lock()
        self._jobs: dict[str, _JobRecord] = {}
        self._order: list[str] = []

    def submit_optimize(
        self,
        algorithm: str,
        problem_data: Mapping[str, Any],
        config_data: Mapping[str, Any],
    ) -> dict[str, str]:
        """Queue a single 'ga' or 'ma' job and return JobAccepted payload."""
        if algorithm not in ("ga", "ma"):
            raise ValueError(f"Unsupported optimization algorithm '{algorithm}'.")
        return self._submit(algorithm, problem_data, config_data)

    def submit_compare(
        self,
        problem_data: Mapping[str, Any],
        config_data: Mapping[str, Any],
    ) -> dict[str, str]:
        """Queue a 'compare' job (GA then MA) and return JobAccepted payload."""
        return self._submit("compare", problem_data, config_data)

    def _submit(
        self,
        mode: str,
        problem_data: Mapping[str, Any],
        config_data: Mapping[str, Any],
    ) -> dict[str, str]:
        job_id = f"job_{uuid.uuid4().hex[:12]}"
        record = _JobRecord(
            job_id=job_id,
            algorithm=mode,
            status=JobStatus.QUEUED,
            created_at=_utc_now_iso(),
            problem=copy.deepcopy(dict(problem_data)),
            config=copy.deepcopy(dict(config_data)),
        )

        with self._lock:
            for existing in self._jobs.values():
                if existing.status.is_active:
                    raise JobConflictError(
                        code="active_job_exists",
                        message=(
                            f'Job "{existing.job_id}" is currently {existing.status.value}. '
                            "Wait for it to finish or cancel it before starting a new job."
                        ),
                    )
            self._jobs[job_id] = record
            self._order.append(job_id)

        self._executor.submit(self._execute_job, job_id)
        return {"job_id": job_id, "status": JobStatus.QUEUED.value}

    def list_jobs(self, *, limit: int = 20, offset: int = 0) -> dict[str, Any]:
        """Return paginated JobSummary list ordered newest-first."""
        with self._lock:
            total = len(self._order)
            ordered_ids = list(reversed(self._order))
            page_ids = ordered_ids[offset : offset + limit]
            items = [self._jobs[jid].to_summary_dict() for jid in page_ids]
        return {
            "items": items,
            "limit": limit,
            "offset": offset,
            "total": total,
        }

    def get_job(self, job_id: str) -> dict[str, Any]:
        """Return full Job snapshot dict or raise JobNotFoundError."""
        with self._lock:
            record = self._jobs.get(job_id)
            if record is None:
                raise JobNotFoundError(job_id)
            return record.to_full_dict()

    def cancel_job(self, job_id: str) -> tuple[dict[str, str], int]:
        """Request cooperative cancellation; returns (CancelResponse dict, http_status)."""
        with self._lock:
            record = self._jobs.get(job_id)
            if record is None:
                raise JobNotFoundError(job_id)
            if record.status.is_terminal:
                raise JobConflictError(
                    code="job_already_terminal",
                    message=f'Job "{job_id}" is already {record.status.value} and cannot be cancelled.',
                )
            record.cancel_event.set()
            if record.status == JobStatus.QUEUED:
                record.status = JobStatus.CANCELLED
                record.finished_at = _utc_now_iso()
                return {"job_id": job_id, "status": JobStatus.CANCELLED.value}, 200
            record.status = JobStatus.CANCELLING
            return {"job_id": job_id, "status": JobStatus.CANCELLING.value}, 202

    def _execute_job(self, job_id: str) -> None:
        with self._lock:
            record = self._jobs.get(job_id)
            if record is None:
                return
            if record.status == JobStatus.CANCELLED or record.cancel_event.is_set():
                record.status = JobStatus.CANCELLED
                if record.finished_at is None:
                    record.finished_at = _utc_now_iso()
                return
            record.status = JobStatus.RUNNING
            record.started_at = _utc_now_iso()
            problem_snapshot = copy.deepcopy(record.problem)
            config_snapshot = copy.deepcopy(record.config)
            mode = record.algorithm
            cancel_event = record.cancel_event

        def should_cancel() -> bool:
            return cancel_event.is_set()

        def on_progress(snapshot: ProgressSnapshot) -> None:
            progress_dict = snapshot.to_dict()
            with self._lock:
                rec = self._jobs.get(job_id)
                if rec is not None:
                    rec.progress = progress_dict

        def on_ga_complete(ga_result: OptimizationResult) -> None:
            ga_dict = ga_result.to_algorithm_result_dict()
            with self._lock:
                rec = self._jobs.get(job_id)
                if rec is not None:
                    rec.results["ga"] = ga_dict

        try:
            problem = TimetableProblem.from_dict(problem_snapshot)
            run_config = RunConfig.from_dict(config_snapshot)

            if mode == "compare":
                ga_result, ma_result = self._runner.run_compare(
                    problem,
                    run_config,
                    should_cancel=should_cancel,
                    on_progress=on_progress,
                    on_ga_complete=on_ga_complete,
                )
                ga_dict = ga_result.to_algorithm_result_dict()
                ma_dict = (
                    ma_result.to_algorithm_result_dict()
                    if ma_result is not None
                    else None
                )
                was_cancelled = (
                    cancel_event.is_set()
                    or ga_result.stop_reason == StopReason.CANCELLED
                    or (
                        ma_result is not None
                        and ma_result.stop_reason == StopReason.CANCELLED
                    )
                )
                with self._lock:
                    rec = self._jobs[job_id]
                    rec.results["ga"] = ga_dict
                    rec.results["ma"] = ma_dict
                    rec.finished_at = _utc_now_iso()
                    rec.status = (
                        JobStatus.CANCELLED if was_cancelled else JobStatus.COMPLETED
                    )
            else:
                result = self._runner.run_single(
                    mode,
                    problem,
                    run_config,
                    should_cancel=should_cancel,
                    on_progress=on_progress,
                )
                res_dict = result.to_algorithm_result_dict()
                was_cancelled = (
                    cancel_event.is_set()
                    or result.stop_reason == StopReason.CANCELLED
                )
                with self._lock:
                    rec = self._jobs[job_id]
                    rec.results[mode] = res_dict
                    rec.finished_at = _utc_now_iso()
                    rec.status = (
                        JobStatus.CANCELLED if was_cancelled else JobStatus.COMPLETED
                    )
        except Exception as exc:
            with self._lock:
                rec = self._jobs.get(job_id)
                if rec is not None:
                    rec.finished_at = _utc_now_iso()
                    rec.status = JobStatus.FAILED
                    rec.error = {
                        "code": "execution_failed",
                        "message": str(exc),
                        "issues": [],
                    }

    def shutdown(self, *, wait: bool = True) -> None:
        """Signal any active job to cancel and shut down the background worker pool."""
        with self._lock:
            for record in self._jobs.values():
                if record.status.is_active:
                    record.cancel_event.set()
        self._executor.shutdown(wait=wait)
