# AGENTS.md — Architectural & Contract Rules

This file governs all AI coding agents and contributors working in `faculty-timetable-optimizer`.

---

## 1. Contract Is Law (`shared/openapi_contract.yaml`)

- **`shared/openapi_contract.yaml` is the single source of truth** for all backend–frontend communication.
- **Strictly 7 REST Endpoints (No `/v1` prefix, no unconsumed endpoints):**
  1. `GET /api/health` -> `200` `HealthResponse` (`{"status": "ok"}`)
  2. `POST /api/validate` -> `200` `ValidationResult` | `422` `ApiErrorDetail`
  3. `POST /api/optimize` -> `202` `JobAccepted` | `409` `ApiErrorDetail` | `422` `ApiErrorDetail`
  4. `POST /api/compare` -> `202` `JobAccepted` | `409` `ApiErrorDetail` | `422` `ApiErrorDetail`
  5. `GET /api/jobs` -> `200` `JobList` | `422` `ApiErrorDetail`
  6. `GET /api/jobs/{job_id}` -> `200` `Job` | `404` `ApiErrorDetail`
  7. `POST /api/jobs/{job_id}/cancel` -> `200` or `202` `CancelResponse` | `404` `ApiErrorDetail` | `409` `ApiErrorDetail`
- **No Unconsumed REST Endpoints:** Scenario generation (`scenario_generator.py`) and 300 DPI Matplotlib plot exporting (`plot_exporter.py`, `experiments/run_benchmarks.py`) MUST remain internal Python services and CLI benchmark scripts, NOT REST routes.
- **Any schema or endpoint change** requires updating `shared/openapi_contract.yaml` and verifying compatibility with `frontend/` models and fixtures first.

---

## 2. Strict JSON Serialization & Job Lifecycle Rules

Flutter's `JsonParse` helper enforces strict runtime assertions on every response:

1. **Explicit `null` Keys Required (Never `exclude_none=True`):**
   - `JsonParse.requireField` verifies `map.containsKey(key)` even for nullable fields. Missing keys throw `FormatException`.
   - Always serialize explicit `null` for: `started_at`, `finished_at`, `progress`, `progress.fitness`, `results.ga`, `results.ma`, and `error`.
2. **Strict Integer Types:**
   - `JsonParse.requireInt` checks `value is int` (rejects floats like `1.0` and booleans).
   - `hard_violations`, `soft_penalty`, `generation`, `max_generations`, `fitness_evaluations`, `evaluation_budget`, `elapsed_ms`, `generations`, `seed`, `count`, `session_count`, `limit`, `offset`, `total`, `population_size`, `tournament_size`, `elite_count`, `local_search.max_attempts`, `constraint_breakdown.*`, and all `requirements_matrix` hour values MUST serialize as JSON integers.
3. **Timestamps:**
   - `created_at`, `started_at`, and `finished_at` MUST be ISO-8601 UTC date-time strings (e.g., `2026-12-04T10:00:00Z`).
4. **Exact 6 `JobStatus` States (NEVER `"processing"`):**
   - Active states: `queued`, `running`, `cancelling`
   - Terminal states: `completed`, `cancelled`, `failed`
5. **Exact HTTP Status Codes & Error Envelope:**
   - `POST /api/optimize` and `POST /api/compare` MUST return HTTP `202` with `{"job_id": "<id>", "status": "queued"}` (`JobAccepted.fromJson` rejects any status other than `"queued"`).
   - `POST /api/jobs/{job_id}/cancel` returns `202` (`status: "cancelling"`) while cooperative cancellation is in flight, or `200` (`status: "cancelled"` or current terminal state).
   - Return `409 Conflict` when starting a new job while another job is active, or when cancelling a job that is already terminal.
   - Return `404 Not Found` for an unknown `job_id`.
   - Return `422 Unprocessable Entity` for invalid payloads or invalid problem/config requests.
   - All `404`, `409`, `422`, and `500` errors SHOULD use `ApiErrorDetail`: `{"code": "...", "message": "...", "issues": [...]}`.
6. **Assignment & `ConstraintDetail` Parity:**
   - `Assignment.session_id` MUST match `ConstraintDetail.session_ids` for hard conflicts (`lecturer_conflict`, `room_conflict`, `group_conflict`) so Flutter's Timetable tab highlights clashing sessions in red.
   - `ConstraintDetail.resource_ids` MUST contain:
     - Lecturer ID(s) for `lecturer_conflict`
     - Room ID(s) for `room_conflict`
     - Student group ID(s) for `group_conflict` and `student_gap`
     - Conflicting course IDs for `elective_overlap`

---

## 3. Zero Hardcoded Domain Data

- **NEVER** hardcode courses, lecturers, rooms, student groups, elective pairs, working days, time slots, or requirements matrices inside `backend/app/domain/` or `backend/app/core/`.
- Every problem instance must be constructed dynamically from `Problem` inputs (including dynamic `working_schedule.days` and `working_schedule.slots`).

---

## 4. Strict 4-Layer Architecture & Isolation

Code in `backend/app/` is organized into 4 strictly isolated layers:

1. **`backend/app/domain/` (Layer 1 — Pure Python Domain & Fitness):**
   - Entities, `TimetableProblem`, `TimetableChromosome` (direct 1-hour session encoding `(day_idx, slot_idx, room_idx)`), and `fitness.py`.
   - Computes lexicographic `(hard_violations, soft_penalty)`:
     - `hard_violations = lecturer_conflicts + room_conflicts + group_conflicts`
     - `soft_penalty = 5 * elective_overlaps + 1 * student_gaps`
   - Outputs breakdown counts, `clashing_indices`, and `ConstraintDetail` entries.
   - **MUST NOT import** `fastapi`, `starlette`, `pydantic`, `httpx`, `core/`, `services/`, or `api/`.
2. **`backend/app/core/` (Layer 2 — Pure Python AI Optimization Engine):**
   - `BaseOptimizer`, Strategy operators (`selection`, `crossover`, `mutation`), `GeneticAlgorithm`, `TwoPhaseLocalSearch`, and `MemeticAlgorithm`.
   - **May import `domain/` only.**
   - **MUST NOT import** `fastapi`, `starlette`, `pydantic`, `httpx`, `services/`, or `api/`.
3. **`backend/app/services/` (Layer 3 — Application Services):**
   - `validator.py`, `runner_service.py`, `job_manager.py`, plus internal `scenario_generator.py` and `plot_exporter.py`.
   - Orchestrates `domain/` and `core/`, manages background job execution, cooperative cancellation, and live progress snapshots.
   - **MUST NOT import** `fastapi` or API route modules.
4. **`backend/app/api/` (Layer 4 — FastAPI Routes & Pydantic v2 Schemas):**
   - Thin HTTP handlers and Pydantic v2 models aligned 1:1 with `shared/openapi_contract.yaml`.
   - No optimization or fitness logic lives here.

---

## 5. Determinism, Equal-Budget Evaluation & Compare Semantics

- **Isolated RNG:** Every optimizer MUST accept `seed: int` and use a dedicated `random.Random(seed)` instance. Never mutate Python's global `random` state.
- **Equal-Budget Accounting:** Both GA and MA MUST count every fitness evaluation (including MA local search evaluations) against `config.evaluation_budget`.
- **Stopping Criteria (`StopReason`):** Stop on `optimal` (`hard_violations == 0 and soft_penalty == 0`), `evaluation_budget`, `max_generations`, or cooperative `cancelled`.
- **Compare Mode (`POST /api/compare`):**
  - Runs GA first, then MA on the exact same `problem` snapshot, `config`, and `seed`.
  - Populates `results.ga` immediately upon GA completion while `results.ma` remains `null` and `progress.algorithm` transitions to `"ma"`.

---

## 6. Validation Parity (`POST /api/validate` & Submission Guardrails)

Backend validation MUST mirror Flutter's `ProblemValidator` and `ConfigValidator`:

- **Identifiers:** `id` fields must match `^[A-Za-z0-9_-]{1,64}$` and be unique within each collection (`courses`, `lecturers`, `rooms`, `student_groups`).
- **Working Schedule:** `days` non-empty and unique from `Sunday..Saturday`; `slots` non-empty, unique, strictly ascending 24-hour `"HH:00"` strings matching `^(?:[01][0-9]|2[0-3]):00$`.
- **Dense Requirements Matrix:** Every lecturer in `lecturers` must have a row containing every course in `courses` with integer hours `>= 0`, no unknown lecturer/course keys, and total sessions `>= 1`.
- **Groups & Electives:** Non-empty `mandatory_course_ids` referencing valid courses with `> 0` assigned hours; `elective_pairs` are 2-element arrays `[course_a, course_b]` with distinct valid courses and no unordered duplicates.
- **Errors vs. Warnings:** Structural/referential violations belong in `errors` (`valid = false`). Capacity checks (`room_capacity_exceeded`, `lecturer_capacity_exceeded`, `group_capacity_exceeded`, `unscheduled_course`) belong in `warnings` (`valid = true` unless errors exist).
- **OptimizationConfig Bounds:**
  - `population_size`: `4..500`
  - `max_generations`: `1..5000`
  - `evaluation_budget`: `4..1000000` and `>= population_size`
  - `crossover_rate`, `mutation_rate`, `local_search.elite_fraction`: `0.0..1.0`
  - `tournament_size`: `2..500` and `<= population_size`
  - `elite_count`: `1..499` and `< population_size`
  - `seed`: `0..2147483647`
  - `local_search.max_attempts`: `1..100`

---

## 7. Test-First & Git Hygiene

- Write `pytest` unit tests for `domain/` (fitness, breakdown, constraint details, chromosome encoding) and `core/` (GA, MA, two-phase local search, determinism, evaluation budget) before wiring API endpoints.
- Validate Pydantic serialization round-trips against all files in `frontend/test/fixtures/*.json` and `frontend/assets/samples/*.json`.
- Keep backend work on `feat/backend-ai` and run `pytest` before committing or merging into `dev`.
