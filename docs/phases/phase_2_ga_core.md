# Phase 2 — Genetic Algorithm Core Engine (`backend/app/core/`)

## Objective
Implement the extensible Strategy-Pattern optimization base and the standard Genetic Algorithm (GA) with isolated deterministic seeding.

## Target Files
- `backend/app/core/__init__.py`
- `backend/app/core/base_optimizer.py`
- `backend/app/core/operators/__init__.py`
- `backend/app/core/operators/selection.py`
- `backend/app/core/operators/crossover.py`
- `backend/app/core/operators/mutation.py`
- `backend/app/core/genetic_algorithm.py`
- `backend/tests/test_ga.py`

## Specifications
1. **Base Optimizer (`base_optimizer.py`):**
   - `GenerationRecord`: generation index, best `(hard, soft)`, scalar penalty, normalized fitness, elapsed time, evaluations count.
   - `OptimizationResult`: best chromosome, best fitness tuple, generation history, metrics (`total_time_ms`, `evaluations_used`, `generations_run`).
   - Abstract `BaseOptimizer` accepting `seed: int` and instantiating an isolated `random.Random(seed)` (never touching global `random`).
   - Support cooperative cancellation callback/flag (`should_cancel`) so background jobs can stop cleanly if cancelled from UI.
2. **Operators (`operators/`):**
   - `TournamentSelection(k=3)` using lexicographic `(Hard, Soft)` comparison.
   - `UniformCrossover(pc=0.85)` and `TwoPointCrossover(pc=0.85)`.
   - `RandomSlotRoomMutation(pm=0.10)` and `ConflictBiasedMutation(pm=0.10)`.
3. **Genetic Algorithm (`genetic_algorithm.py`):**
   - Random population initialization of size `pop_size` (default `80`).
   - Elitism preserving top `elitism_count = 2` individuals each generation.
   - Tournament selection -> Crossover -> Mutation -> Evaluation -> History recording.
   - Early stop if ideal `(0, 0)` is reached or `max_generations` (default `200`) is completed.

## Exit Criteria
- `pytest backend/tests/test_ga.py -v` passes.
- Determinism verified: running GA twice with the same `seed` yields identical chromosomes and generation histories.
- Convergence verified: hard clashes decrease monotonically across generations on `sample_small.json` and `sample_medium.json`.
