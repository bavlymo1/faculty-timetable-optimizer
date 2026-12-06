# Phase 5 — End-to-End Integration, Single-Server Demo & Benchmarks

## Objective
Integrate Flutter Web with the live FastAPI backend, verify end-to-end flows and edge cases, build the 1-click offline demo, and generate multi-seed academic benchmark results.

## Target Files
- `frontend/lib/core/network/api_client.dart` (verify base URL & endpoints)
- `backend/experiments/run_benchmarks.py`
- `run_demo.bat`
- `docs/plots/*.png`

## Specifications
1. **Frontend-Backend Integration Verification:**
   - Run `uvicorn app.main:app --reload --port 8000` and `flutter run -d chrome` (or `flutter test`).
   - Verify full flow: `Load Sample / Generate Scenario` -> `Edit Requirements Matrix` -> `Validate` -> `Run GA / MA / Compare` -> `Live Progress Polling` -> `Timetable Grid + Filters + Constraint Analysis + Comparison Charts`.
   - Test edge cases: empty matrix, infeasible lecturer hours, cancellation mid-run, JSON import/export round-trip.
2. **Single-Server Demo Packaging:**
   - Run `flutter build web` inside `frontend/`.
   - Verify `http://localhost:8000` serves both the Flutter UI and `/api/v1/*` endpoints cleanly.
   - Create `run_demo.bat` to start FastAPI and open `http://localhost:8000` in one click.
3. **Scientific Benchmarking (`experiments/run_benchmarks.py`):**
   - Run 5–10 random seeds across 3 scales (`Small`, `Medium`, `Large`) comparing GA vs. MA.
   - Compute `mean +/- std` for final hard violations, final soft penalty, convergence generation, evaluations used, and execution runtime.
   - Export 300 DPI Matplotlib figures into `docs/plots/` for the academic report.

## Exit Criteria
- All `pytest` and `flutter test` suites pass.
- `run_demo.bat` launches the complete offline demo cleanly on `http://localhost:8000`.
- Multi-seed benchmark tables (`mean +/- std`) and 300 DPI plots are saved in `docs/plots/`.
