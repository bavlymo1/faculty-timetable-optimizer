# Phase 4 — Application Services, Job Manager & FastAPI Routes

## Objective
Build the application services and FastAPI REST layer matching `shared/openapi_contract.yaml` and Bahy's Flutter client expectations.

## Target Files
- `backend/app/services/__init__.py`
- `backend/app/services/validator.py`
- `backend/app/services/scenario_generator.py`
- `backend/app/services/runner_service.py`
- `backend/app/services/job_manager.py`
- `backend/app/services/plot_exporter.py`
- `backend/app/api/__init__.py`
- `backend/app/api/schemas.py`
- `backend/app/api/routes/__init__.py`
- `backend/app/api/routes/scenarios.py`
- `backend/app/api/routes/optimize.py`
- `backend/app/main.py`
- `backend/tests/test_api.py`

## Specifications
1. **Validator (`validator.py`):** Check non-empty courses/lecturers/rooms/slots, matrix dimensions `|L| x |C|`, and feasibility bounds (e.g., each lecturer's total hours <= `days * slots_per_day`, total sessions <= `rooms * days * slots_per_day`).
2. **Scenario Generator (`scenario_generator.py`):** Generate guaranteed-solvable instances for `small`, `medium`, `large`, or custom parameters.
3. **Runner Service (`runner_service.py`):**
   - Execute standalone `GA`, standalone `MA`, or fair `Compare Both` (running GA then MA on the exact same `TimetableProblem` and `seed`).
   - Map results into Flutter-expected structures (`events`, `hard_breakdown`, `soft_breakdown`, `constraint_logs`, `history`, `metrics`).
4. **Job Manager (`job_manager.py`):**
   - Background execution (`ThreadPoolExecutor` / `asyncio`) storing job status (`processing`, `completed`, `failed`, `cancelled`), current generation, progress percentage, and cancellation flags.
5. **Plot Exporter (`plot_exporter.py`):** Export 300 DPI Matplotlib PNG comparison figures (Hard/Soft convergence over generations, runtime & quality bar charts).
6. **FastAPI Endpoints (`routes/` & `main.py`):**
   - `GET /api/v1/scenarios/sample`
   - `POST /api/v1/scenarios/generate`
   - `POST /api/v1/scenarios/validate`
   - `POST /api/v1/optimize/ga`
   - `POST /api/v1/optimize/ma`
   - `POST /api/v1/optimize/compare`
   - `GET /api/v1/jobs/{job_id}` (and cancel endpoint if present in Flutter `api_client.dart`)
   - `GET /api/v1/jobs/{job_id}/export-plots`
   - Mount `frontend/build/web` at `/` via `StaticFiles` when built, plus CORS middleware for dev mode.

## Exit Criteria
- `pytest backend/tests/test_api.py -v` passes all lifecycle tests (`POST` -> polling `GET /jobs/{id}` -> result payload validation).
- Response payloads deserialize cleanly against Flutter's test fixtures and models.
