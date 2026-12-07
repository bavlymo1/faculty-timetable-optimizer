"""Thread-safe persistent job manager and algorithm runners for GA, MA, and Compare."""

from __future__ import annotations

import copy
import threading
import uuid
from collections.abc import Callable, Mapping
from concurrent.futures import ThreadPoolExecutor
from dataclasses import dataclass, field
from datetime import datetime, timezone
from enum import Enum
from pathlib import Path
from typing import Any

from app.core.genetic_algorithm import run_ga
from app.core.memetic_algorithm import run_ma
from app.core.models import (
    EvolutionConfig,
    OptimizationResult,
    ProgressSnapshot,
    StopReason,
)
from app.domain.problem import TimetableProblem
from app.services.storage import JobStorage


def run_single(
    algorithm: str,
    problem: TimetableProblem,
    config: EvolutionConfig,
    *,
    should_cancel: Callable[[], bool] | None = None,
    on_progress: Callable[[ProgressSnapshot], None] | None = None,
) -> OptimizationResult:
    """Run standalone 'ga' or 'ma' with isolated seed and budget."""
    if algorithm == "ga":
        return run_ga(
            problem,
            config,
            should_cancel=should_cancel,
            on_progress=on_progress,
        )
    if algorithm == "ma":
        return run_ma(
            problem,
            config,
            should_cancel=should_cancel,
            on_progress=on_progress,
        )
    raise ValueError(f"Unsupported single algorithm '{algorithm}'. Expected 'ga' or 'ma'.")


def run_compare(
    problem: TimetableProblem,
    config: EvolutionConfig,
    *,
    should_cancel: Callable[[], bool] | None = None,
    on_progress: Callable[[ProgressSnapshot], None] | None = None,
    on_ga_complete: Callable[[OptimizationResult], None] | None = None,
) -> tuple[OptimizationResult, OptimizationResult | None]:
    """Run GA first, then MA on the exact same problem, config, and seed."""
    ga_result = run_single(
        "ga",
        problem,
        config,
        should_cancel=should_cancel,
        on_progress=on_progress,
    )
    if on_ga_complete is not None:
        on_ga_complete(ga_result)

    if should_cancel is not None and should_cancel():
        return ga_result, None

    ma_result = run_single(
        "ma",
        problem,
        config,
        should_cancel=should_cancel,
        on_progress=on_progress,
    )
    return ga_result, ma_result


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
    """Manages background GA, MA, and Compare jobs with SQLite persistence."""

    def __init__(
        self,
        *,
        db_path: str | Path = ":memory:",
        single_runner: Callable[..., OptimizationResult] = run_single,
        compare_runner: Callable[
            ..., tuple[OptimizationResult, OptimizationResult | None]
        ] = run_compare,
        max_workers: int = 1,
    ) -> None:
        self._single_runner = single_runner
        self._compare_runner = compare_runner
        self._storage = JobStorage(db_path)
        self._storage.reconcile_interrupted_jobs(_utc_now_iso())
        self._executor = ThreadPoolExecutor(
            max_workers=max_workers,
            thread_name_prefix="timetable-job",
        )
        self._lock = threading.Lock()
        self._active_job: _JobRecord | None = None
        self._stop_event = threading.Event()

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
            existing = self._active_job
            if existing is not None and existing.status.is_active:
                raise JobConflictError(
                    code="active_job_exists",
                    message=(
                        f'Job "{existing.job_id}" is currently {existing.status.value}. '
                        "Wait for it to finish or cancel it before starting a new job."
                    ),
                )
            self._storage.insert_job(
                job_id=job_id,
                algorithm=mode,
                status=JobStatus.QUEUED.value,
                created_at=record.created_at,
                problem=record.problem,
                config=record.config,
                results=record.results,
            )
            self._active_job = record

        self._executor.submit(self._execute_job, job_id)
        return {"job_id": job_id, "status": JobStatus.QUEUED.value}

    def list_jobs(self, *, limit: int = 20, offset: int = 0) -> dict[str, Any]:
        """Return paginated JobSummary list ordered newest-first."""
        return self._storage.list_jobs(limit=limit, offset=offset)

    def get_job(self, job_id: str) -> dict[str, Any]:
        """Return full Job snapshot dict or raise JobNotFoundError."""
        with self._lock:
            active = self._active_job
            if active is not None and active.job_id == job_id:
                return active.to_full_dict()
        stored = self._storage.get_job(job_id)
        if stored is None:
            raise JobNotFoundError(job_id)
        return stored

    def cancel_job(self, job_id: str) -> tuple[dict[str, str], int]:
        """Request cooperative cancellation; returns (CancelResponse dict, http_status)."""
        with self._lock:
            record = self._active_job
            if record is not None and record.job_id == job_id:
                if record.status.is_terminal:
                    raise JobConflictError(
                        code="job_already_terminal",
                        message=f'Job "{job_id}" is already {record.status.value} and cannot be cancelled.',
                    )
                record.cancel_event.set()
                if record.status == JobStatus.QUEUED:
                    record.status = JobStatus.CANCELLED
                    record.finished_at = _utc_now_iso()
                    self._storage.update_job(
                        job_id,
                        status=record.status.value,
                        finished_at=record.finished_at,
                    )
                    self._active_job = None
                    return {"job_id": job_id, "status": JobStatus.CANCELLED.value}, 200
                record.status = JobStatus.CANCELLING
                self._storage.update_job(job_id, status=record.status.value)
                return {"job_id": job_id, "status": JobStatus.CANCELLING.value}, 202

        status_str = self._storage.get_job_status(job_id)
        if status_str is None:
            raise JobNotFoundError(job_id)
        raise JobConflictError(
            code="job_already_terminal",
            message=f'Job "{job_id}" is already {status_str} and cannot be cancelled.',
        )

    def _execute_job(self, job_id: str) -> None:
        with self._lock:
            record = self._active_job
            if record is None or record.job_id != job_id:
                return
            if record.status == JobStatus.CANCELLED or record.cancel_event.is_set():
                record.status = JobStatus.CANCELLED
                if record.finished_at is None:
                    record.finished_at = _utc_now_iso()
                self._storage.update_job(
                    job_id,
                    status=record.status.value,
                    finished_at=record.finished_at,
                )
                self._active_job = None
                return
            if self._stop_event.is_set():
                return
            record.status = JobStatus.RUNNING
            record.started_at = _utc_now_iso()
            self._storage.update_job(
                job_id,
                status=record.status.value,
                started_at=record.started_at,
            )
            problem_snapshot = copy.deepcopy(record.problem)
            config_snapshot = copy.deepcopy(record.config)
            mode = record.algorithm
            cancel_event = record.cancel_event

        progress_algo: str | None = None
        serialized_history: list[dict[str, Any]] = []

        def should_cancel() -> bool:
            return cancel_event.is_set() or self._stop_event.is_set()

        def on_progress(snapshot: ProgressSnapshot) -> None:
            nonlocal progress_algo, serialized_history
            if (
                snapshot.algorithm != progress_algo
                or len(snapshot.history) < len(serialized_history)
            ):
                progress_algo = snapshot.algorithm
                serialized_history = []
            for entry in snapshot.history[len(serialized_history) :]:
                serialized_history.append(entry.to_history_point_dict())

            fitness_payload: dict[str, int] | None
            if snapshot.hard_violations is None or snapshot.soft_penalty is None:
                fitness_payload = None
            else:
                fitness_payload = {
                    "hard_violations": snapshot.hard_violations,
                    "soft_penalty": snapshot.soft_penalty,
                }
            progress_dict = {
                "algorithm": snapshot.algorithm,
                "generation": snapshot.generation,
                "max_generations": snapshot.max_generations,
                "fitness_evaluations": snapshot.fitness_evaluations,
                "evaluation_budget": snapshot.evaluation_budget,
                "fitness": fitness_payload,
                "elapsed_ms": snapshot.elapsed_ms,
                "history": list(serialized_history),
            }
            with self._lock:
                record.progress = progress_dict

        def on_ga_complete(ga_result: OptimizationResult) -> None:
            ga_dict = ga_result.to_algorithm_result_dict()
            with self._lock:
                if self._stop_event.is_set() and not cancel_event.is_set():
                    return
                record.results["ga"] = ga_dict
                self._storage.update_job(
                    job_id,
                    progress=record.progress,
                    results=record.results,
                )

        try:
            problem = TimetableProblem.from_dict(problem_snapshot)
            evo_config = EvolutionConfig.from_dict(config_snapshot)

            if mode == "compare":
                ga_result, ma_result = self._compare_runner(
                    problem,
                    evo_config,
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
                    if self._stop_event.is_set() and not cancel_event.is_set():
                        if self._active_job is record:
                            self._active_job = None
                        return
                    record.results["ga"] = ga_dict
                    record.results["ma"] = ma_dict
                    record.finished_at = _utc_now_iso()
                    record.status = (
                        JobStatus.CANCELLED if was_cancelled else JobStatus.COMPLETED
                    )
                    self._storage.update_job(
                        job_id,
                        status=record.status.value,
                        finished_at=record.finished_at,
                        progress=record.progress,
                        results=record.results,
                        error=None,
                    )
                    if self._active_job is record:
                        self._active_job = None
            else:
                result = self._single_runner(
                    mode,
                    problem,
                    evo_config,
                    should_cancel=should_cancel,
                    on_progress=on_progress,
                )
                res_dict = result.to_algorithm_result_dict()
                was_cancelled = (
                    cancel_event.is_set()
                    or result.stop_reason == StopReason.CANCELLED
                )
                with self._lock:
                    if self._stop_event.is_set() and not cancel_event.is_set():
                        if self._active_job is record:
                            self._active_job = None
                        return
                    record.results[mode] = res_dict
                    record.finished_at = _utc_now_iso()
                    record.status = (
                        JobStatus.CANCELLED if was_cancelled else JobStatus.COMPLETED
                    )
                    self._storage.update_job(
                        job_id,
                        status=record.status.value,
                        finished_at=record.finished_at,
                        progress=record.progress,
                        results=record.results,
                        error=None,
                    )
                    if self._active_job is record:
                        self._active_job = None
        except Exception as exc:
            with self._lock:
                if self._stop_event.is_set() and not cancel_event.is_set():
                    if self._active_job is record:
                        self._active_job = None
                    return
                record.finished_at = _utc_now_iso()
                record.status = JobStatus.FAILED
                record.error = {
                    "code": "execution_failed",
                    "message": str(exc),
                    "issues": [],
                }
                self._storage.update_job(
                    job_id,
                    status=record.status.value,
                    finished_at=record.finished_at,
                    progress=record.progress,
                    results=record.results,
                    error=record.error,
                )
                if self._active_job is record:
                    self._active_job = None

    def shutdown(self, *, wait: bool = True) -> None:
        """Stop background execution cleanly without marking interrupted jobs cancelled."""
        with self._lock:
            self._stop_event.set()
        try:
            self._executor.shutdown(wait=wait)
        finally:
            self._storage.close()
