# Phase 0 — Repository Audit & Contract Lock

## Objective
Inspect Bahy's existing Flutter Web implementation (`frontend/`) and test fixtures to lock an exact, unambiguous JSON/API contract (`shared/openapi_contract.yaml` + `AGENTS.md`) before writing backend code.

## Target Files to Inspect
- `frontend/lib/core/network/api_client.dart`
- `frontend/lib/features/problem_setup/models/problem_models.dart`
- `frontend/lib/features/optimization/models/optimization_models.dart`
- `frontend/lib/features/optimization/cubit/optimization_cubit.dart`
- `frontend/lib/features/problem_setup/cubit/problem_setup_cubit.dart`
- `frontend/assets/samples/sample_small.json`, `sample_medium.json`, `sample_large.json`
- `frontend/test/fixtures/*.json` (`optimization_request.json`, `comparison_request.json`, `job_accepted.json`, `job_progress.json`, `job_cancelled.json`, `comparison_result.json`)

## Deliverables
1. `AGENTS.md` in repository root enforcing:
   - Contract-first alignment with `shared/openapi_contract.yaml`.
   - Zero hardcoded faculty/course/room/schedule data in `domain/` or `core/`.
   - Strict layer isolation (`domain/` and `core/` never import `fastapi` or HTTP libraries).
   - Isolated `random.Random(seed)` instances for full determinism.
2. `shared/openapi_contract.yaml` aligned with Flutter's exact endpoints, request payloads, polling states (`processing`, `completed`, `failed`, `cancelled`), and result fields.
3. Schema Reconciliation Table summarizing any differences between the initial Master Plan and Bahy's Flutter models.

## Exit Criteria
- Every endpoint and JSON key expected by `api_client.dart` and `test/fixtures/*.json` is documented in `shared/openapi_contract.yaml`.
- Zero backend application code written until contract alignment is verified.
