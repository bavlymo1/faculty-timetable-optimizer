# Phase 3 — Two-Phase Local Search & Memetic Algorithm (`backend/app/core/`)

## Objective
Implement the Two-Phase Local Search operator and Memetic Algorithm (MA) extending `BaseOptimizer` to eliminate hard clashes rapidly and refine soft penalties.

## Target Files
- `backend/app/core/local_search.py`
- `backend/app/core/memetic_algorithm.py`
- `backend/tests/test_ma.py`

## Specifications
1. **Two-Phase Local Search (`local_search.py`):**
   - Bounded by `local_search_steps` (default `15`) per individual, using isolated `rng: random.Random` and incremental occupancy lookup tables for speed.
   - **Phase 1 — Conflict-Guided Repair (when `Hard(X) > 0`):**
     - Inspect `clashing_indices` from `FitnessEvaluator`.
     - Sample candidate free `(day, slot, room)` tuples for clashing genes using First-Improvement strategy.
     - Accept move immediately if `Hard(X') < Hard(X)`.
   - **Phase 2 — Elite Soft-Constraint Hill-Climbing (when `Hard(X) == 0`):**
     - Target genes causing elective overlaps (`S1`) or boundary slots creating student daily idle gaps (`S2`).
     - Probe alternative `(day, slot, room)` assignments.
     - Accept move **only if** `Hard(X') == 0` is strictly preserved AND `Soft(X') < Soft(X)`.
2. **Memetic Algorithm (`memetic_algorithm.py`):**
   - Shares the exact evolutionary loop, operators, and `seed` handling of `GeneticAlgorithm`.
   - Applies `TwoPhaseLocalSearch` to the top elite individuals (`ls_elite_ratio = 0.15`) in each generation before advancing to the next generation.
   - Tracks all fitness evaluations accurately in `evaluations_used`.

## Exit Criteria
- `pytest backend/tests/test_ma.py -v` passes.
- Verified that MA never breaks `Hard == 0` during Phase 2.
- Verified on `sample_medium.json` (same seed) that MA achieves equal or better `(Hard, Soft)` quality in fewer generations than standalone GA.
