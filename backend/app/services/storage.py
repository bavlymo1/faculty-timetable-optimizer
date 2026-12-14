"""Lightweight stdlib sqlite3 persistence for job history and restart recovery."""

from __future__ import annotations

import json
import os
import sqlite3
import threading
from collections.abc import Mapping
from pathlib import Path
from typing import Any

DB_PATH_ENV_VAR = "TIMETABLE_DB_PATH"
DEFAULT_LOCAL_DB_PATH = Path(__file__).resolve().parents[2] / "data" / "jobs.sqlite3"
_UNSET = object()

INTERRUPTED_ERROR: dict[str, Any] = {
    "code": "interrupted_by_restart",
    "message": "Job was interrupted by application restart before completion.",
    "issues": [],
}

_SCHEMA_SQL = """
CREATE TABLE IF NOT EXISTS jobs (
    seq INTEGER PRIMARY KEY AUTOINCREMENT,
    job_id TEXT NOT NULL UNIQUE,
    algorithm TEXT NOT NULL,
    status TEXT NOT NULL,
    created_at TEXT NOT NULL,
    started_at TEXT,
    finished_at TEXT,
    problem_json TEXT NOT NULL,
    config_json TEXT NOT NULL,
    progress_json TEXT,
    results_json TEXT NOT NULL,
    error_json TEXT
)
"""


def resolve_db_path(explicit: str | Path | None = None) -> str | Path:
    """Resolve SQLite database path from explicit override, env var, or local default."""
    if explicit is not None:
        return ":memory:" if str(explicit) == ":memory:" else Path(explicit)
    env_val = os.environ.get(DB_PATH_ENV_VAR, "").strip()
    if env_val:
        return ":memory:" if env_val == ":memory:" else Path(env_val)
    return DEFAULT_LOCAL_DB_PATH


def _dumps_optional(value: Any) -> str | None:
    if value is None:
        return None
    return json.dumps(value)


def _loads_optional(raw: str | None) -> Any:
    if raw is None:
        return None
    return json.loads(raw)


def _normalize_results(results: Mapping[str, Any] | None) -> dict[str, Any]:
    if not results:
        return {"ga": None, "ma": None}
    return {"ga": results.get("ga"), "ma": results.get("ma")}


class JobStorage:
    """Thread-safe single-table sqlite3 store for optimization jobs."""

    def __init__(self, db_path: str | Path = ":memory:") -> None:
        target = resolve_db_path(db_path)
        is_memory = target == ":memory:"
        if not is_memory:
            Path(target).parent.mkdir(parents=True, exist_ok=True)

        self._lock = threading.Lock()
        self._closed = False
        self._conn = sqlite3.connect(str(target), check_same_thread=False)
        self._conn.row_factory = sqlite3.Row
        with self._lock:
            if not is_memory:
                self._conn.execute("PRAGMA journal_mode=WAL;")
                self._conn.execute("PRAGMA synchronous=NORMAL;")
                self._conn.execute("PRAGMA busy_timeout=5000;")
            self._conn.execute(_SCHEMA_SQL)
            self._conn.commit()

    def reconcile_interrupted_jobs(self, finished_at: str) -> int:
        """Mark any interrupted queued, running, or cancelling jobs as failed."""
        error_payload = json.dumps(INTERRUPTED_ERROR)
        with self._lock:
            if self._closed:
                return 0
            cur = self._conn.execute(
                """
                UPDATE jobs
                SET status = 'failed',
                    finished_at = COALESCE(finished_at, ?),
                    error_json = ?
                WHERE status IN ('queued', 'running', 'cancelling')
                """,
                (finished_at, error_payload),
            )
            self._conn.commit()
            return cur.rowcount

    def insert_job(
        self,
        *,
        job_id: str,
        algorithm: str,
        status: str,
        created_at: str,
        problem: Mapping[str, Any],
        config: Mapping[str, Any],
        started_at: str | None = None,
        finished_at: str | None = None,
        progress: Mapping[str, Any] | None = None,
        results: Mapping[str, Any] | None = None,
        error: Mapping[str, Any] | None = None,
    ) -> None:
        """Insert a newly created job row."""
        with self._lock:
            if self._closed:
                return
            self._conn.execute(
                """
                INSERT INTO jobs (
                    job_id,
                    algorithm,
                    status,
                    created_at,
                    started_at,
                    finished_at,
                    problem_json,
                    config_json,
                    progress_json,
                    results_json,
                    error_json
                ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                """,
                (
                    job_id,
                    algorithm,
                    status,
                    created_at,
                    started_at,
                    finished_at,
                    json.dumps(dict(problem)),
                    json.dumps(dict(config)),
                    _dumps_optional(progress),
                    json.dumps(_normalize_results(results)),
                    _dumps_optional(error),
                ),
            )
            self._conn.commit()

    def update_job(
        self,
        job_id: str,
        *,
        status: str | None = None,
        started_at: Any = _UNSET,
        finished_at: Any = _UNSET,
        progress: Any = _UNSET,
        results: Any = _UNSET,
        error: Any = _UNSET,
    ) -> None:
        """Persist lifecycle or result fields for an existing job."""
        assignments: list[str] = []
        params: list[Any] = []

        if status is not None:
            assignments.append("status = ?")
            params.append(status)
        if started_at is not _UNSET:
            assignments.append("started_at = ?")
            params.append(started_at)
        if finished_at is not _UNSET:
            assignments.append("finished_at = ?")
            params.append(finished_at)
        if progress is not _UNSET:
            assignments.append("progress_json = ?")
            params.append(_dumps_optional(progress))
        if results is not _UNSET:
            assignments.append("results_json = ?")
            params.append(json.dumps(_normalize_results(results)))
        if error is not _UNSET:
            assignments.append("error_json = ?")
            params.append(_dumps_optional(error))

        if not assignments:
            return

        params.append(job_id)
        sql = f"UPDATE jobs SET {', '.join(assignments)} WHERE job_id = ?"
        with self._lock:
            if self._closed:
                return
            self._conn.execute(sql, params)
            self._conn.commit()

    def get_job(self, job_id: str) -> dict[str, Any] | None:
        """Return full OpenAPI Job dict for job_id, or None if not found."""
        with self._lock:
            if self._closed:
                return None
            row = self._conn.execute(
                """
                SELECT
                    job_id,
                    algorithm,
                    status,
                    created_at,
                    started_at,
                    finished_at,
                    problem_json,
                    config_json,
                    progress_json,
                    results_json,
                    error_json
                FROM jobs
                WHERE job_id = ?
                """,
                (job_id,),
            ).fetchone()

        if row is None:
            return None

        return {
            "job_id": row["job_id"],
            "algorithm": row["algorithm"],
            "status": row["status"],
            "created_at": row["created_at"],
            "started_at": row["started_at"],
            "finished_at": row["finished_at"],
            "problem": json.loads(row["problem_json"]),
            "config": json.loads(row["config_json"]),
            "progress": _loads_optional(row["progress_json"]),
            "results": _normalize_results(json.loads(row["results_json"])),
            "error": _loads_optional(row["error_json"]),
        }

    def get_job_status(self, job_id: str) -> str | None:
        """Return current status string for job_id, or None if missing."""
        with self._lock:
            if self._closed:
                return None
            row = self._conn.execute(
                "SELECT status FROM jobs WHERE job_id = ?",
                (job_id,),
            ).fetchone()
        return str(row["status"]) if row is not None else None

    def list_jobs(self, *, limit: int = 20, offset: int = 0) -> dict[str, Any]:
        """Return paginated JobSummary dicts ordered newest-first."""
        with self._lock:
            if self._closed:
                return {"items": [], "limit": limit, "offset": offset, "total": 0}
            total_row = self._conn.execute("SELECT COUNT(*) FROM jobs").fetchone()
            total = int(total_row[0]) if total_row is not None else 0
            rows = self._conn.execute(
                """
                SELECT
                    job_id,
                    algorithm,
                    status,
                    created_at,
                    started_at,
                    finished_at
                FROM jobs
                ORDER BY seq DESC
                LIMIT ? OFFSET ?
                """,
                (limit, offset),
            ).fetchall()

        items = [
            {
                "job_id": row["job_id"],
                "algorithm": row["algorithm"],
                "status": row["status"],
                "created_at": row["created_at"],
                "started_at": row["started_at"],
                "finished_at": row["finished_at"],
            }
            for row in rows
        ]
        return {
            "items": items,
            "limit": limit,
            "offset": offset,
            "total": total,
        }

    def close(self) -> None:
        """Close the underlying SQLite connection safely."""
        with self._lock:
            if self._closed:
                return
            self._closed = True
            self._conn.close()
