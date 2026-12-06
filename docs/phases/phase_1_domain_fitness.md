# Phase 1 — Domain Layer & Fitness Engine (`backend/app/domain/`)

## Objective
Build the pure Python mathematical and domain representation of the Faculty Timetable Scheduling Problem with zero web framework dependencies.

## Target Files
- `backend/app/domain/__init__.py`
- `backend/app/domain/entities.py`
- `backend/app/domain/problem.py`
- `backend/app/domain/chromosome.py`
- `backend/app/domain/fitness.py`
- `backend/tests/test_fitness.py`

## Specifications
1. **Entities (`entities.py`):** `Course`, `Lecturer`, `Classroom`, `StudentGroup`, `ElectivePair`, `SessionUnit`.
2. **Problem (`problem.py`):** `TimetableProblem` storing entities, `days`, `slots_per_day`, and the `|L| x |C|` integer Course Requirements Matrix `M`.
3. **Direct 1-Hour Session Encoding (`chromosome.py`):**
   - Flatten matrix `M` into `K = sum(M[i, j])` atomic 1-hour `SessionUnit` items.
   - Encode chromosome as `X = [Gene_1, ..., Gene_K]` where `Gene_k = (day, slot, room)`.
   - Structurally guarantees 0 violations for required weekly teaching hours and valid working slots.
4. **Fitness Evaluation (`fitness.py`):**
   - **Hard Constraints (must equal 0):**
     - `H1`: Lecturer clashes (same lecturer assigned >1 session at `(day, slot)`).
     - `H2`: Classroom clashes (same room booked >1 session at `(day, slot)`).
     - `H3`: Mandatory student group clashes (same group scheduled >1 mandatory course at `(day, slot)`).
     - `Hard(X) = H1 + H2 + H3`
   - **Soft Constraints (minimize penalty):**
     - `S1` (Weight `5`): Simultaneous `(day, slot)` overlaps between configured non-overlapping elective course pairs.
     - `S2` (Weight `1`): Total daily idle gap slots between a student group's first and last session on each day.
     - `Soft(X) = 5 * S1 + 1 * S2`
   - **Lexicographic & Scalar Outputs:**
     - Compare candidates lexicographically via `(Hard(X), Soft(X))`.
     - Compute `Penalty(X) = 100 * Hard(X) + Soft(X)` and normalized fitness `F(X) = 1 / (1 + Penalty(X))`.
     - Return `clashing_indices` (used by MA local search) and structured `constraint_logs` (used by Flutter Constraint Analysis UI).

## Exit Criteria
- `pytest backend/tests/test_fitness.py -v` passes 100% covering clashes (`H1`, `H2`, `H3`), elective overlaps (`S1`), idle gaps (`S2`), and valid clash-free schedules.
- `domain/` contains zero `fastapi` or HTTP imports.
