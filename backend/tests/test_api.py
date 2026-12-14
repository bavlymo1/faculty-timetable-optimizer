"""End-to-end FastAPI integration and OpenAPI contract round-trip tests."""

from __future__ import annotations

import ast
import copy
import json
import subprocess
import sys
import threading
import time
from datetime import datetime
from pathlib import Path
from typing import Any

import pytest
from fastapi.testclient import TestClient

from app.api.routes import get_job_manager, set_job_manager, shutdown_job_manager
from app.api.schemas import (
    ApiErrorDetailSchema,
    CancelResponseSchema,
    CompareRequestSchema,
    JobAcceptedSchema,
    JobListSchema,
    JobSchema,
    OptimizeRequestSchema,
    ValidationResultSchema,
)
from app.core.models import EvolutionConfig, OptimizationResult, StopReason
from app.domain.chromosome import TimetableChromosome
from app.domain.fitness import FitnessEvaluator
from app.domain.problem import TimetableProblem
from app.main import app
from app.services.job_manager import JobManager
from app.services.storage import DB_PATH_ENV_VAR, JobStorage

REPO_ROOT = Path(__file__).resolve().parents[2]
SAMPLES_DIR = REPO_ROOT / "frontend" / "assets" / "samples"
FIXTURES_DIR = REPO_ROOT / "frontend" / "test" / "fixtures"
DOMAIN_DIR = REPO_ROOT / "backend" / "app" / "domain"
CORE_DIR = REPO_ROOT / "backend" / "app" / "core"
SERVICES_DIR = REPO_ROOT / "backend" / "app" / "services"


def _read_json(path: Path) -> dict[str, Any]:
    return json.loads(path.read_text(encoding="utf-8"))


def _assert_iso_utc(value: Any) -> None:
    assert isinstance(value, str) and value.endswith("Z")
    datetime.fromisoformat(value[:-1] + "+00:00")


def _assert_algorithm_result_contract(result: dict[str, Any], expected_algo: str) -> None:
    assert set(result.keys()) == {
        "algorithm",
        "feasible",
        "fitness",
        "constraint_breakdown",
        "assignments",
        "metrics",
        "history",
        "constraint_details",
    }
    assert result["algorithm"] == expected_algo
    assert type(result["feasible"]) is bool

    fitness = result["fitness"]
    assert set(fitness.keys()) == {"hard_violations", "soft_penalty"}
    assert type(fitness["hard_violations"]) is int
    assert type(fitness["soft_penalty"]) is int

    breakdown = result["constraint_breakdown"]
    assert set(breakdown.keys()) == {
        "lecturer_conflicts",
        "room_conflicts",
        "group_conflicts",
        "elective_overlaps",
        "student_gaps",
    }
    assert all(type(v) is int for v in breakdown.values())

    metrics = result["metrics"]
    assert set(metrics.keys()) == {
        "elapsed_ms",
        "generations",
        "fitness_evaluations",
        "seed",
        "stop_reason",
    }
    assert type(metrics["elapsed_ms"]) is int
    assert type(metrics["generations"]) is int
    assert type(metrics["fitness_evaluations"]) is int
    assert type(metrics["seed"]) is int
    assert metrics["stop_reason"] in {
        "evaluation_budget",
        "max_generations",
        "optimal",
        "cancelled",
    }

    assert len(result["history"]) >= 1
    for point in result["history"]:
        assert set(point.keys()) == {
            "generation",
            "fitness_evaluations",
            "fitness",
            "elapsed_ms",
        }
        assert type(point["generation"]) is int
        assert type(point["fitness_evaluations"]) is int
        assert type(point["elapsed_ms"]) is int
        assert type(point["fitness"]["hard_violations"]) is int
        assert type(point["fitness"]["soft_penalty"]) is int

    assignment_ids: set[str] = set()
    for assignment in result["assignments"]:
        assert set(assignment.keys()) == {
            "session_id",
            "course_id",
            "lecturer_id",
            "room_id",
            "day",
            "slot",
            "group_ids",
        }
        assignment_ids.add(assignment["session_id"])

    for detail in result["constraint_details"]:
        assert set(detail.keys()) == {
            "kind",
            "resource_ids",
            "day",
            "slots",
            "session_ids",
            "count",
        }
        assert type(detail["count"]) is int and detail["count"] >= 1
        assert set(detail["session_ids"]).issubset(assignment_ids)


@pytest.fixture(autouse=True)
def _isolate_default_sqlite_db(
    tmp_path: Path, monkeypatch: pytest.MonkeyPatch
) -> None:
    """Keep tests isolated from backend/data/jobs.sqlite3 and close singletons cleanly."""
    monkeypatch.setenv(DB_PATH_ENV_VAR, str(tmp_path / "default_test.sqlite3"))
    yield
    shutdown_job_manager(wait=True)


@pytest.fixture()
def api_client() -> TestClient:
    """Provide a TestClient backed by a fresh isolated JobManager."""
    previous = get_job_manager()
    manager = JobManager()
    set_job_manager(manager)
    client = TestClient(app)
    try:
        yield client
    finally:
        manager.shutdown(wait=True)
        set_job_manager(previous)


def _poll_until_terminal(
    client: TestClient,
    job_id: str,
    *,
    timeout_s: float = 10.0,
) -> dict[str, Any]:
    deadline = time.monotonic() + timeout_s
    while time.monotonic() < deadline:
        resp = client.get(f"/api/jobs/{job_id}")
        assert resp.status_code == 200
        payload = resp.json()
        if payload["status"] in {"completed", "cancelled", "failed"}:
            return payload
        time.sleep(0.02)
    raise AssertionError(f"Job {job_id} did not reach a terminal state within {timeout_s}s.")


def test_health_check_and_cors(api_client: TestClient) -> None:
    response = api_client.get(
        "/api/health",
        headers={"Origin": "http://localhost:8080"},
    )
    assert response.status_code == 200
    assert response.json() == {"status": "ok"}
    assert (
        response.headers.get("access-control-allow-origin") == "http://localhost:8080"
    )

    blocked = api_client.get(
        "/api/health",
        headers={"Origin": "https://example.com"},
    )
    assert blocked.status_code == 200
    assert "access-control-allow-origin" not in blocked.headers


def test_openapi_and_docs_available(api_client: TestClient) -> None:
    openapi = api_client.get("/openapi.json")
    assert openapi.status_code == 200
    paths = set(openapi.json()["paths"].keys())
    assert paths == {
        "/api/health",
        "/api/validate",
        "/api/optimize",
        "/api/compare",
        "/api/jobs",
        "/api/jobs/{job_id}",
        "/api/jobs/{job_id}/cancel",
    }

    docs = api_client.get("/docs")
    assert docs.status_code == 200
    assert "text/html" in docs.headers["content-type"]


@pytest.mark.parametrize(
    ("sample_name", "expected_sessions"),
    [
        ("sample_small.json", 4),
        ("sample_medium.json", 24),
        ("sample_large.json", 60),
        ("swe_faculty.json", 55),
    ],
)
def test_validate_accepts_all_sample_datasets(
    api_client: TestClient,
    sample_name: str,
    expected_sessions: int,
) -> None:
    sample = _read_json(SAMPLES_DIR / sample_name)
    resp = api_client.post("/api/validate", json=sample)
    assert resp.status_code == 200

    body = resp.json()
    ValidationResultSchema.model_validate(body)
    assert body["valid"] is True
    assert type(body["session_count"]) is int
    assert body["session_count"] == expected_sessions
    assert body["errors"] == []
    assert body["warnings"] == []


def test_validate_semantic_errors_warnings_and_malformed_422(
    api_client: TestClient,
) -> None:
    base = _read_json(SAMPLES_DIR / "sample_small.json")

    # Semantic errors return 200 ValidationResult(valid=False, errors=[...])
    semantic_bad = copy.deepcopy(base)
    semantic_bad["working_schedule"]["slots"] = ["10:00", "09:00"]
    semantic_bad["elective_pairs"] = [["C1", "C1"]]
    resp_sem = api_client.post("/api/validate", json=semantic_bad)
    assert resp_sem.status_code == 200
    sem_body = resp_sem.json()
    assert sem_body["valid"] is False
    error_codes = {e["code"] for e in sem_body["errors"]}
    assert {"unsorted_slots", "self_elective_pair"}.issubset(error_codes)

    # Capacity overflow returns 200 ValidationResult(valid=True, warnings=[...])
    capacity_warn = copy.deepcopy(base)
    capacity_warn["requirements_matrix"]["L1"]["C1"] = 30
    resp_warn = api_client.post("/api/validate", json=capacity_warn)
    assert resp_warn.status_code == 200
    warn_body = resp_warn.json()
    assert warn_body["valid"] is True
    warning_codes = {w["code"] for w in warn_body["warnings"]}
    assert "room_capacity_exceeded" in warning_codes
    assert "lecturer_capacity_exceeded" in warning_codes

    # Malformed payload (non-integer bool/float or unexpected field) returns 422 ApiErrorDetail
    malformed = copy.deepcopy(base)
    malformed["requirements_matrix"]["L1"]["C1"] = 2.5
    resp_422 = api_client.post("/api/validate", json=malformed)
    assert resp_422.status_code == 422
    err_body = resp_422.json()
    ApiErrorDetailSchema.model_validate(err_body)
    assert set(err_body.keys()) == {"code", "message", "issues"}


def test_optimize_rejects_invalid_problem_or_config_with_422(
    api_client: TestClient,
) -> None:
    req = _read_json(FIXTURES_DIR / "optimization_request.json")

    bad_prob_req = copy.deepcopy(req)
    bad_prob_req["problem"]["courses"] = []
    r1 = api_client.post("/api/optimize", json=bad_prob_req)
    assert r1.status_code == 422
    ApiErrorDetailSchema.model_validate(r1.json())
    assert r1.json()["code"] == "invalid_problem"
    assert len(r1.json()["issues"]) >= 1

    bad_cfg_req = copy.deepcopy(req)
    bad_cfg_req["config"]["population_size"] = 2
    r2 = api_client.post("/api/optimize", json=bad_cfg_req)
    assert r2.status_code == 422
    ApiErrorDetailSchema.model_validate(r2.json())
    assert r2.json()["code"] == "invalid_config"
    assert len(r2.json()["issues"]) >= 1

    str_rate_req = copy.deepcopy(req)
    str_rate_req["config"]["crossover_rate"] = "0.85"
    r3 = api_client.post("/api/optimize", json=str_rate_req)
    assert r3.status_code == 422
    ApiErrorDetailSchema.model_validate(r3.json())


def test_optimize_full_async_lifecycle_and_contract_parity(
    api_client: TestClient,
) -> None:
    req = _read_json(FIXTURES_DIR / "optimization_request.json")
    accepted_resp = api_client.post("/api/optimize", json=req)
    assert accepted_resp.status_code == 202

    accepted_body = accepted_resp.json()
    JobAcceptedSchema.model_validate(accepted_body)
    assert set(accepted_body.keys()) == {"job_id", "status"}
    assert accepted_body["status"] == "queued"

    job_id = accepted_body["job_id"]
    job = _poll_until_terminal(api_client, job_id)
    JobSchema.model_validate(job)

    assert set(job.keys()) == {
        "job_id",
        "algorithm",
        "status",
        "created_at",
        "started_at",
        "finished_at",
        "problem",
        "config",
        "progress",
        "results",
        "error",
    }
    assert job["job_id"] == job_id
    assert job["algorithm"] == "ga"
    assert job["status"] == "completed"
    _assert_iso_utc(job["created_at"])
    _assert_iso_utc(job["started_at"])
    _assert_iso_utc(job["finished_at"])

    # Explicit null keys required by Flutter JsonParse.requireField
    assert "error" in job and job["error"] is None
    assert "ma" in job["results"] and job["results"]["ma"] is None
    assert job["results"]["ga"] is not None
    _assert_algorithm_result_contract(job["results"]["ga"], "ga")
    assert job["results"]["ga"]["feasible"] is True
    assert job["results"]["ga"]["metrics"]["seed"] == req["config"]["seed"]


def test_compare_full_async_lifecycle_matches_fixture_structure(
    api_client: TestClient,
) -> None:
    req = _read_json(FIXTURES_DIR / "comparison_request.json")
    expected_fixture = _read_json(FIXTURES_DIR / "comparison_result.json")

    accepted_resp = api_client.post("/api/compare", json=req)
    assert accepted_resp.status_code == 202
    accepted_body = accepted_resp.json()
    assert accepted_body["status"] == "queued"

    job = _poll_until_terminal(api_client, accepted_body["job_id"])
    JobSchema.model_validate(job)

    assert set(job.keys()) == set(expected_fixture.keys())
    assert job["algorithm"] == "compare"
    assert job["status"] == "completed"
    assert job["error"] is None
    assert job["problem"] == req["problem"]
    assert job["config"] == req["config"]

    ga_res = job["results"]["ga"]
    ma_res = job["results"]["ma"]
    assert ga_res is not None and ma_res is not None
    _assert_algorithm_result_contract(ga_res, "ga")
    _assert_algorithm_result_contract(ma_res, "ma")
    assert ga_res["metrics"]["seed"] == req["config"]["seed"]
    assert ma_res["metrics"]["seed"] == req["config"]["seed"]
    assert len(ga_res["assignments"]) == 4
    assert len(ma_res["assignments"]) == 4


def test_all_flutter_fixtures_validate_against_api_schemas() -> None:
    """Verify Flutter's mock fixtures deserialize cleanly through backend Pydantic schemas."""
    OptimizeRequestSchema.model_validate(
        _read_json(FIXTURES_DIR / "optimization_request.json")
    )
    CompareRequestSchema.model_validate(
        _read_json(FIXTURES_DIR / "comparison_request.json")
    )
    JobAcceptedSchema.model_validate(_read_json(FIXTURES_DIR / "job_accepted.json"))
    JobSchema.model_validate(_read_json(FIXTURES_DIR / "job_progress.json"))
    JobSchema.model_validate(_read_json(FIXTURES_DIR / "job_cancelled.json"))
    JobSchema.model_validate(_read_json(FIXTURES_DIR / "comparison_result.json"))


def test_jobs_listing_pagination_cancel_flow_404_and_409(
    api_client: TestClient,
) -> None:
    # 404 on unknown job_id
    r_missing_get = api_client.get("/api/jobs/unknown_job_999")
    assert r_missing_get.status_code == 404
    ApiErrorDetailSchema.model_validate(r_missing_get.json())

    r_missing_cancel = api_client.post("/api/jobs/unknown_job_999/cancel")
    assert r_missing_cancel.status_code == 404
    ApiErrorDetailSchema.model_validate(r_missing_cancel.json())

    # 1. Run a quick job to completion first so history has >= 1 item
    quick_req = _read_json(FIXTURES_DIR / "optimization_request.json")
    r_quick = api_client.post("/api/optimize", json=quick_req)
    assert r_quick.status_code == 202
    quick_id = r_quick.json()["job_id"]
    _poll_until_terminal(api_client, quick_id)

    # Cancelling an already terminal job must return 409 Conflict
    r_term_cancel = api_client.post(f"/api/jobs/{quick_id}/cancel")
    assert r_term_cancel.status_code == 409
    ApiErrorDetailSchema.model_validate(r_term_cancel.json())

    # 2. Submit a compare job on a controlled runner so cancellation & 409 conflict are race-free
    started_event = threading.Event()

    def _cooperative_cancel_compare(
        problem: TimetableProblem,
        config: EvolutionConfig,
        *,
        should_cancel=None,
        on_progress=None,
        on_ga_complete=None,
    ) -> tuple[OptimizationResult, OptimizationResult | None]:
        started_event.set()
        while should_cancel is not None and not should_cancel():
            time.sleep(0.01)
        chrom = TimetableChromosome([(0, 0, 0)] * problem.num_sessions)
        ev = FitnessEvaluator(problem).evaluate(chrom, include_details=True)
        ga_res = OptimizationResult(
            algorithm="ga",
            best_chromosome=chrom,
            best_evaluation=ev,
            assignments=tuple(chrom.decode(problem)),
            history=(),
            elapsed_ms=5,
            generations=0,
            fitness_evaluations=1,
            seed=config.seed,
            stop_reason=StopReason.CANCELLED,
        )
        if on_ga_complete is not None:
            on_ga_complete(ga_res)
        return ga_res, None

    cancel_manager = JobManager(compare_runner=_cooperative_cancel_compare)
    prev_manager = get_job_manager()
    set_job_manager(cancel_manager)
    try:
        cmp_req = _read_json(FIXTURES_DIR / "comparison_request.json")
        r_long = api_client.post("/api/compare", json=cmp_req)
        assert r_long.status_code == 202
        long_id = r_long.json()["job_id"]
        assert started_event.wait(timeout=2.0)

        # Starting a second job while one is active must return 409 Conflict
        r_conflict = api_client.post("/api/optimize", json=quick_req)
        assert r_conflict.status_code == 409
        ApiErrorDetailSchema.model_validate(r_conflict.json())

        # Cancel the active running job -> 202 cancelling
        r_cancel = api_client.post(f"/api/jobs/{long_id}/cancel")
        assert r_cancel.status_code == 202
        cancel_body = r_cancel.json()
        CancelResponseSchema.model_validate(cancel_body)
        assert cancel_body["job_id"] == long_id
        assert cancel_body["status"] == "cancelling"

        final_long = _poll_until_terminal(api_client, long_id)
        JobSchema.model_validate(final_long)
        assert final_long["status"] == "cancelled"
        _assert_iso_utc(final_long["finished_at"])

        # Cancelling a cancelled job returns 409
        r_again = api_client.post(f"/api/jobs/{long_id}/cancel")
        assert r_again.status_code == 409
        ApiErrorDetailSchema.model_validate(r_again.json())
    finally:
        cancel_manager.shutdown(wait=True)
        set_job_manager(prev_manager)

    # 3. Verify GET /api/jobs listing & pagination (newest-first) on primary manager
    r_second = api_client.post("/api/optimize", json=quick_req)
    assert r_second.status_code == 202
    second_id = r_second.json()["job_id"]
    _poll_until_terminal(api_client, second_id)

    list_all = api_client.get("/api/jobs?limit=20&offset=0")
    assert list_all.status_code == 200
    list_body = list_all.json()
    JobListSchema.model_validate(list_body)
    assert list_body["total"] == 2
    assert list_body["limit"] == 20
    assert list_body["offset"] == 0
    assert [item["job_id"] for item in list_body["items"]] == [second_id, quick_id]

    list_page = api_client.get("/api/jobs?limit=1&offset=1")
    assert list_page.status_code == 200
    page_body = list_page.json()
    assert page_body["total"] == 2
    assert len(page_body["items"]) == 1
    assert page_body["items"][0]["job_id"] == quick_id


def test_layered_architecture_import_isolation() -> None:
    """Re-verify domain/ and core/ have zero web/Pydantic imports and services/ has zero FastAPI imports."""
    forbidden_domain_core = {
        "fastapi",
        "pydantic",
        "starlette",
        "httpx",
        "requests",
        "aiohttp",
    }
    for py_file in (*DOMAIN_DIR.rglob("*.py"), *CORE_DIR.rglob("*.py")):
        tree = ast.parse(py_file.read_text(encoding="utf-8"), filename=str(py_file))
        for node in ast.walk(tree):
            if isinstance(node, ast.Import):
                for alias in node.names:
                    assert alias.name.split(".")[0] not in forbidden_domain_core
                    assert not alias.name.startswith(("app.services", "app.api"))
            elif isinstance(node, ast.ImportFrom):
                mod = node.module or ""
                assert mod.split(".")[0] not in forbidden_domain_core
                assert not mod.startswith(("app.services", "app.api"))

    forbidden_services = {"fastapi", "starlette", "pydantic"}
    for py_file in SERVICES_DIR.rglob("*.py"):
        tree = ast.parse(py_file.read_text(encoding="utf-8"), filename=str(py_file))
        for node in ast.walk(tree):
            if isinstance(node, ast.Import):
                for alias in node.names:
                    assert alias.name.split(".")[0] not in forbidden_services
                    assert not alias.name.startswith("app.api")
            elif isinstance(node, ast.ImportFrom):
                mod = node.module or ""
                assert mod.split(".")[0] not in forbidden_services
                assert not mod.startswith("app.api")


def test_job_manager_snapshot_isolation() -> None:
    """Mutating a returned Job snapshot must not corrupt stored state."""
    req = _read_json(FIXTURES_DIR / "optimization_request.json")
    manager = JobManager()
    try:
        accepted = manager.submit_optimize("ga", req["problem"], req["config"])
        job_id = accepted["job_id"]
        deadline = time.monotonic() + 5.0
        while time.monotonic() < deadline:
            snapshot = manager.get_job(job_id)
            if snapshot["status"] in {"completed", "cancelled", "failed"}:
                break
            time.sleep(0.01)

        first = manager.get_job(job_id)
        original_history_len = len(first["progress"]["history"])
        original_assignments_len = len(first["results"]["ga"]["assignments"])
        original_courses_len = len(first["problem"]["courses"])

        first["progress"]["history"].clear()
        first["results"]["ga"]["assignments"].clear()
        first["problem"]["courses"].clear()

        second = manager.get_job(job_id)
        assert len(second["progress"]["history"]) == original_history_len
        assert len(second["results"]["ga"]["assignments"]) == original_assignments_len
        assert len(second["problem"]["courses"]) == original_courses_len
    finally:
        manager.shutdown(wait=True)


def test_fastapi_app_imports_without_matplotlib() -> None:
    """FastAPI app startup succeeds when optional matplotlib dev dependency is unavailable."""
    proc = subprocess.run(
        [
            sys.executable,
            "-c",
            "import sys; sys.modules['matplotlib'] = None; import app.main",
        ],
        cwd=REPO_ROOT / "backend",
        capture_output=True,
        text=True,
        check=False,
    )
    assert proc.returncode == 0, proc.stderr


def _wait_manager_terminal(
    manager: JobManager, job_id: str, *, timeout_s: float = 5.0
) -> dict[str, Any]:
    deadline = time.monotonic() + timeout_s
    while time.monotonic() < deadline:
        snapshot = manager.get_job(job_id)
        if snapshot["status"] in {"completed", "cancelled", "failed"}:
            return snapshot
        time.sleep(0.01)
    raise AssertionError(f"Job {job_id} did not reach terminal status within {timeout_s}s.")


def test_sqlite_persistence_completed_cancelled_and_pagination(tmp_path: Path) -> None:
    """Completed and cancelled jobs survive restart with exact newest-first pagination."""
    db_file = tmp_path / "persisted_jobs.sqlite3"
    ga_req = _read_json(FIXTURES_DIR / "optimization_request.json")
    cmp_req = _read_json(FIXTURES_DIR / "comparison_request.json")
    started = threading.Event()

    def _cancellable_compare(
        problem: TimetableProblem,
        config: EvolutionConfig,
        *,
        should_cancel=None,
        on_progress=None,
        on_ga_complete=None,
    ) -> tuple[OptimizationResult, OptimizationResult | None]:
        started.set()
        while should_cancel is not None and not should_cancel():
            time.sleep(0.01)
        chrom = TimetableChromosome([(0, 0, 0)] * problem.num_sessions)
        ev = FitnessEvaluator(problem).evaluate(chrom, include_details=True)
        ga_res = OptimizationResult(
            algorithm="ga",
            best_chromosome=chrom,
            best_evaluation=ev,
            assignments=tuple(chrom.decode(problem)),
            history=(),
            elapsed_ms=4,
            generations=0,
            fitness_evaluations=1,
            seed=config.seed,
            stop_reason=StopReason.CANCELLED,
        )
        if on_ga_complete is not None:
            on_ga_complete(ga_res)
        return ga_res, None

    m1 = JobManager(db_path=db_file, compare_runner=_cancellable_compare)
    try:
        j1 = m1.submit_optimize("ga", ga_req["problem"], ga_req["config"])["job_id"]
        _wait_manager_terminal(m1, j1)

        j2 = m1.submit_compare(cmp_req["problem"], cmp_req["config"])["job_id"]
        assert started.wait(timeout=2.0)
        cancel_resp, cancel_code = m1.cancel_job(j2)
        assert cancel_code == 202
        assert cancel_resp["status"] == "cancelling"
        _wait_manager_terminal(m1, j2)

        j3 = m1.submit_optimize("ma", ga_req["problem"], ga_req["config"])["job_id"]
        _wait_manager_terminal(m1, j3)
    finally:
        m1.shutdown(wait=True)

    m2 = JobManager(db_path=db_file)
    try:
        page1 = m2.list_jobs(limit=2, offset=0)
        JobListSchema.model_validate(page1)
        assert page1["total"] == 3
        assert [item["job_id"] for item in page1["items"]] == [j3, j2]

        page2 = m2.list_jobs(limit=2, offset=2)
        JobListSchema.model_validate(page2)
        assert page2["total"] == 3
        assert [item["job_id"] for item in page2["items"]] == [j1]

        restored_ga = m2.get_job(j1)
        restored_cancel = m2.get_job(j2)
        restored_ma = m2.get_job(j3)
        for restored in (restored_ga, restored_cancel, restored_ma):
            JobSchema.model_validate(restored)

        assert restored_ga["status"] == "completed"
        assert restored_ga["results"]["ga"] is not None
        assert restored_ga["results"]["ma"] is None

        assert restored_cancel["status"] == "cancelled"
        assert restored_cancel["results"]["ga"] is not None
        assert restored_cancel["results"]["ma"] is None

        assert restored_ma["status"] == "completed"
        assert restored_ma["results"]["ma"] is not None
        assert restored_ma["results"]["ga"] is None

        # Post-restart submission works normally
        j4 = m2.submit_optimize("ga", ga_req["problem"], ga_req["config"])["job_id"]
        final4 = _wait_manager_terminal(m2, j4)
        assert final4["status"] == "completed"
        assert m2.list_jobs(limit=10, offset=0)["total"] == 4
    finally:
        m2.shutdown(wait=True)


def test_startup_reconciles_interrupted_jobs_and_preserves_terminal_jobs(
    tmp_path: Path,
) -> None:
    """Startup reconciles queued/running/cancelling jobs to failed without altering terminal rows."""
    db_file = tmp_path / "recovery.sqlite3"
    req = _read_json(FIXTURES_DIR / "comparison_request.json")
    completed_fixture = _read_json(FIXTURES_DIR / "comparison_result.json")
    partial_ga = completed_fixture["results"]["ga"]

    storage = JobStorage(db_file)
    try:
        storage.insert_job(
            job_id="job_done_ok",
            algorithm="compare",
            status="completed",
            created_at="2026-12-07T10:00:00Z",
            started_at="2026-12-07T10:00:01Z",
            finished_at="2026-12-07T10:00:02Z",
            problem=req["problem"],
            config=req["config"],
            results=completed_fixture["results"],
        )
        storage.insert_job(
            job_id="job_user_cancelled",
            algorithm="ga",
            status="cancelled",
            created_at="2026-12-07T10:01:00Z",
            started_at="2026-12-07T10:01:01Z",
            finished_at="2026-12-07T10:01:02Z",
            problem=req["problem"],
            config=req["config"],
            results={"ga": partial_ga, "ma": None},
        )
        storage.insert_job(
            job_id="job_int_queued",
            algorithm="ga",
            status="queued",
            created_at="2026-12-07T10:02:00Z",
            problem=req["problem"],
            config=req["config"],
        )
        storage.insert_job(
            job_id="job_int_running",
            algorithm="compare",
            status="running",
            created_at="2026-12-07T10:03:00Z",
            started_at="2026-12-07T10:03:01Z",
            problem=req["problem"],
            config=req["config"],
            results={"ga": partial_ga, "ma": None},
        )
        storage.insert_job(
            job_id="job_int_cancelling",
            algorithm="ma",
            status="cancelling",
            created_at="2026-12-07T10:04:00Z",
            started_at="2026-12-07T10:04:01Z",
            problem=req["problem"],
            config=req["config"],
        )
    finally:
        storage.close()

    manager = JobManager(db_path=db_file)
    try:
        done = manager.get_job("job_done_ok")
        assert done["status"] == "completed"
        assert done["error"] is None

        cancelled = manager.get_job("job_user_cancelled")
        assert cancelled["status"] == "cancelled"
        assert cancelled["error"] is None

        for jid in ("job_int_queued", "job_int_running", "job_int_cancelling"):
            reconciled = manager.get_job(jid)
            JobSchema.model_validate(reconciled)
            assert reconciled["status"] == "failed"
            _assert_iso_utc(reconciled["finished_at"])
            assert reconciled["error"]["code"] == "interrupted_by_restart"

        # Pre-interruption GA results saved before restart remain accessible
        assert manager.get_job("job_int_running")["results"]["ga"] is not None

        # Active slot is clear so new jobs start cleanly after restart recovery
        new_id = manager.submit_optimize("ga", req["problem"], req["config"])["job_id"]
        assert _wait_manager_terminal(manager, new_id)["status"] == "completed"
    finally:
        manager.shutdown(wait=True)


def test_app_shutdown_mid_run_reconciles_to_failed_on_restart(
    tmp_path: Path, monkeypatch: pytest.MonkeyPatch
) -> None:
    """FastAPI lifespan shutdown leaves active job non-terminal so next boot reconciles it to failed."""
    db_file = tmp_path / "lifespan_recovery.sqlite3"
    monkeypatch.setenv(DB_PATH_ENV_VAR, str(db_file))
    shutdown_job_manager(wait=True)

    started = threading.Event()
    req = _read_json(FIXTURES_DIR / "optimization_request.json")

    def _blocking_runner(
        algorithm: str,
        problem: TimetableProblem,
        config: EvolutionConfig,
        *,
        should_cancel=None,
        on_progress=None,
    ) -> OptimizationResult:
        started.set()
        while should_cancel is not None and not should_cancel():
            time.sleep(0.01)
        chrom = TimetableChromosome([(0, 0, 0)] * problem.num_sessions)
        ev = FitnessEvaluator(problem).evaluate(chrom, include_details=True)
        return OptimizationResult(
            algorithm=algorithm,
            best_chromosome=chrom,
            best_evaluation=ev,
            assignments=tuple(chrom.decode(problem)),
            history=(),
            elapsed_ms=5,
            generations=0,
            fitness_evaluations=1,
            seed=config.seed,
            stop_reason=StopReason.CANCELLED,
        )

    set_job_manager(JobManager(db_path=db_file, single_runner=_blocking_runner))
    with TestClient(app) as client1:
        accepted = client1.post("/api/optimize", json=req)
        assert accepted.status_code == 202
        interrupted_id = accepted.json()["job_id"]
        assert started.wait(timeout=2.0)

    # Boot fresh FastAPI app against the same SQLite database file
    with TestClient(app) as client2:
        resp = client2.get(f"/api/jobs/{interrupted_id}")
        assert resp.status_code == 200
        body = resp.json()
        JobSchema.model_validate(body)
        assert body["status"] == "failed"
        assert body["error"]["code"] == "interrupted_by_restart"


def test_lifecycle_write_policy_avoids_per_generation_db_writes(
    tmp_path: Path, monkeypatch: pytest.MonkeyPatch
) -> None:
    """Intermediate on_progress callbacks stay in memory rather than writing every generation."""
    db_file = tmp_path / "write_policy.sqlite3"
    req = _read_json(FIXTURES_DIR / "optimization_request.json")
    large = _read_json(SAMPLES_DIR / "sample_large.json")
    large["rooms"] = large["rooms"][:2]
    req["problem"] = large
    req["config"]["population_size"] = 8
    req["config"]["max_generations"] = 15
    req["config"]["evaluation_budget"] = 200

    update_calls: list[dict[str, Any]] = []
    orig_update = JobStorage.update_job

    def _counting_update(self: JobStorage, job_id: str, **kwargs: Any) -> None:
        update_calls.append({"job_id": job_id, **kwargs})
        orig_update(self, job_id, **kwargs)

    monkeypatch.setattr(JobStorage, "update_job", _counting_update)

    manager = JobManager(db_path=db_file)
    try:
        job_id = manager.submit_optimize("ga", req["problem"], req["config"])["job_id"]
        final_job = _wait_manager_terminal(manager, job_id)
        assert final_job["status"] == "completed"
        assert final_job["results"]["ga"]["metrics"]["generations"] == 15
        # Expect only RUNNING transition + COMPLETED transition (2 SQLite update writes)
        assert len(update_calls) == 2
        assert [c["status"] for c in update_calls] == ["running", "completed"]
    finally:
        manager.shutdown(wait=True)


@pytest.mark.parametrize(("rooms", "slots", "duration", "issue"), [
    (["R1"], ["08:00", "10:00", "22:00"], 120, None),
    ([], ["08:00"], 60, "min_items"),
    (["R1", "R1"], ["08:00"], 60, "duplicate_room_id"),
    (["UNKNOWN"], ["08:00"], 60, "unknown_room"),
    (["R1"], ["08:00", "09:00"], 120, "overlapping_slots"),
    (["R1"], ["23:00"], 120, "slot_exceeds_day"),
    (["R1"], ["08:00"], 90, "invalid_slot_minutes"),
])
def test_room_and_slot_validation(api_client, rooms, slots, duration, issue):
    data = _read_json(SAMPLES_DIR / "sample_small.json")
    data["courses"][0]["allowed_room_ids"] = rooms
    data["working_schedule"].update(slots=slots, slot_minutes=duration)
    response = api_client.post("/api/validate", json=data)
    assert response.status_code == 200
    result = response.json()
    assert result["valid"] == (issue is None)
    if issue:
        assert issue in {error["code"] for error in result["errors"]}


@pytest.mark.parametrize("model,field", [
    ("CourseSchema", "allowed_room_ids"), ("WorkingScheduleSchema", "slot_minutes"),
])
def test_optional_fields_reject_explicit_null(api_client, model, field):
    schema = api_client.app.openapi()["components"]["schemas"][model]
    prop = schema["properties"][field]
    assert field not in schema["required"]
    assert "default" not in prop
    assert prop["type"] == ("array" if model == "CourseSchema" else "integer")
    data = _read_json(SAMPLES_DIR / "sample_small.json")
    target = data["courses"][0] if model == "CourseSchema" else data["working_schedule"]
    target[field] = None
    assert api_client.post("/api/validate", json=data).status_code == 422
