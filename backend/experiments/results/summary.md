# Phase I05 Scientific Benchmark Summary — GA vs. MA

## 1. Experimental Setup & Reproducibility

- **Exact reproduction command:** `cd backend && .\.venv\Scripts\python.exe experiments/run_benchmarks.py`
- **Predetermined seeds (`n = 5`):** `7, 21, 42, 84, 100`
- **Total executions:** `40` (4 datasets × 2 algorithms × 5 seeds)
- **Git baseline:** branch `feat/integration-qa` at `bf411db` (48 modified/untracked working-tree entries)
- **Environment:** Python `3.13.17`, OS `Windows-11-10.0.26300-SP0`, CPU `12th Gen Intel(R) Core(TM) i7-12650H (16 logical cores)`, RAM `15.73 GiB`

| Shared Parameter | Value |
|---|---:|
| Population size | 80 |
| Evaluation budget | 15,000 |
| Maximum generations (experiment override) | 5,000 |
| Crossover rate | 0.85 |
| Mutation rate | 0.10 |
| Tournament size | 3 |
| Elite count | 2 |
| MA local-search elite fraction | 0.15 |
| MA local-search max attempts | 10 |
| Early stopping on optimal `(0, 0)` | Preserved |

### Dataset Specifications

| Dataset | Sessions | Courses | Lecturers | Rooms | Groups | Electives | Weekly Slots/Room | Room Capacity | Utilization | Validator Status |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---|
| Small (`sample_small.json`) | 4 | 2 | 2 | 1 | 2 | 1 | 25 | 25 | 16.0% | valid (warnings=0) |
| Medium (`sample_medium.json`) | 24 | 12 | 12 | 6 | 12 | 6 | 25 | 150 | 16.0% | valid (warnings=0) |
| Large (`sample_large.json`) | 60 | 30 | 30 | 15 | 30 | 15 | 25 | 375 | 16.0% | valid (warnings=0) |
| Stress (`stress_dataset.json`) | 60 | 30 | 30 | 3 | 30 | 15 | 25 | 75 | 80.0% | valid (warnings=0) |

## 2. Per-Dataset GA vs. MA Comparison

> **Note on Soft Penalty:** Soft penalty (`5 × elective_overlaps + 1 × student_gaps`) is secondary to hard violations under lexicographic `(Hard, Soft)` ranking. All-run means mix feasible and infeasible schedules; **Feasible-Only Soft Penalty** restricts comparison to runs with `Hard = 0`.

| Dataset | Algorithm | Runtime (ms, Mean ± SD) | Hard Violations (Mean ± SD) | All-Run Soft Penalty (Mean ± SD) | Feasible-Only Soft Penalty (Mean ± SD) | Feasibility Rate | Evaluations Consumed (Mean ± SD) | Generations (Mean ± SD) | Paired Lexicographic `(H, S)` Record |
|---|---|---:|---:|---:|---:|---:|---:|---:|---|
| Small | GA | 2.38 ± 0.56 | 0.00 ± 0.00 | 0.00 ± 0.00 | 0.00 ± 0.00 | 100% (5/5) | 80.0 ± 0.0 | 0.0 ± 0.0 | GA wins: 0, MA wins: 0, Ties: 5 |
| Small | MA | 2.16 ± 0.39 | 0.00 ± 0.00 | 0.00 ± 0.00 | 0.00 ± 0.00 | 100% (5/5) | 80.0 ± 0.0 | 0.0 ± 0.0 | — |
| Medium | GA | 15.73 ± 8.23 | 0.00 ± 0.00 | 0.00 ± 0.00 | 0.00 ± 0.00 | 100% (5/5) | 95.6 ± 34.9 | 0.2 ± 0.4 | GA wins: 0, MA wins: 0, Ties: 5 |
| Medium | MA | 10.88 ± 1.92 | 0.00 ± 0.00 | 0.00 ± 0.00 | 0.00 ± 0.00 | 100% (5/5) | 80.2 ± 0.4 | 0.0 ± 0.0 | — |
| Large | GA | 349.78 ± 126.77 | 0.00 ± 0.00 | 0.00 ± 0.00 | 0.00 ± 0.00 | 100% (5/5) | 1608.8 ± 429.4 | 19.6 ± 5.5 | GA wins: 0, MA wins: 0, Ties: 5 |
| Large | MA | 27.43 ± 2.50 | 0.00 ± 0.00 | 0.00 ± 0.00 | 0.00 ± 0.00 | 100% (5/5) | 89.6 ± 3.6 | 0.0 ± 0.0 | — |
| Stress | GA | 3201.14 ± 297.93 | 3.80 ± 1.30 | 5.00 ± 3.67 | N/A (0 feasible) | 0% (0/5) | 15000.0 ± 0.0 | 192.0 ± 0.0 | GA wins: 0, MA wins: 5, Ties: 0 |
| Stress | MA | 125.43 ± 53.11 | 0.00 ± 0.00 | 0.00 ± 0.00 | 0.00 ± 0.00 | 100% (5/5) | 623.0 ± 209.1 | 1.2 ± 0.4 | — |

## 3. All 40 Execution Records (Paired by Dataset & Seed)

| Dataset | Seed | GA `(H, S)` | GA Feasible | GA Time (ms) | GA Evals | GA Gens | GA Stop | MA `(H, S)` | MA Feasible | MA Time (ms) | MA Evals | MA Gens | MA Stop | Paired Winner |
|---|---:|---|---|---:|---:|---:|---|---|---|---|---:|---:|---|---|
| Small | 7 | `(0, 0)` | True | 3.16 | 80 | 0 | `optimal` | `(0, 0)` | True | 2.41 | 80 | 0 | `optimal` | Tie |
| Small | 21 | `(0, 0)` | True | 2.14 | 80 | 0 | `optimal` | `(0, 0)` | True | 1.76 | 80 | 0 | `optimal` | Tie |
| Small | 42 | `(0, 0)` | True | 2.75 | 80 | 0 | `optimal` | `(0, 0)` | True | 1.81 | 80 | 0 | `optimal` | Tie |
| Small | 84 | `(0, 0)` | True | 1.86 | 80 | 0 | `optimal` | `(0, 0)` | True | 2.14 | 80 | 0 | `optimal` | Tie |
| Small | 100 | `(0, 0)` | True | 1.97 | 80 | 0 | `optimal` | `(0, 0)` | True | 2.68 | 80 | 0 | `optimal` | Tie |
| Medium | 7 | `(0, 0)` | True | 30.24 | 158 | 1 | `optimal` | `(0, 0)` | True | 9.27 | 81 | 0 | `optimal` | Tie |
| Medium | 21 | `(0, 0)` | True | 10.55 | 80 | 0 | `optimal` | `(0, 0)` | True | 8.59 | 80 | 0 | `optimal` | Tie |
| Medium | 42 | `(0, 0)` | True | 12.49 | 80 | 0 | `optimal` | `(0, 0)` | True | 13.14 | 80 | 0 | `optimal` | Tie |
| Medium | 84 | `(0, 0)` | True | 11.16 | 80 | 0 | `optimal` | `(0, 0)` | True | 11.22 | 80 | 0 | `optimal` | Tie |
| Medium | 100 | `(0, 0)` | True | 14.22 | 80 | 0 | `optimal` | `(0, 0)` | True | 12.18 | 80 | 0 | `optimal` | Tie |
| Large | 7 | `(0, 0)` | True | 512.82 | 2108 | 26 | `optimal` | `(0, 0)` | True | 29.16 | 88 | 0 | `optimal` | Tie |
| Large | 21 | `(0, 0)` | True | 387.94 | 1640 | 20 | `optimal` | `(0, 0)` | True | 30.50 | 96 | 0 | `optimal` | Tie |
| Large | 42 | `(0, 0)` | True | 348.77 | 1562 | 19 | `optimal` | `(0, 0)` | True | 24.23 | 87 | 0 | `optimal` | Tie |
| Large | 84 | `(0, 0)` | True | 339.72 | 1796 | 22 | `optimal` | `(0, 0)` | True | 25.93 | 88 | 0 | `optimal` | Tie |
| Large | 100 | `(0, 0)` | True | 159.67 | 938 | 11 | `optimal` | `(0, 0)` | True | 27.33 | 89 | 0 | `optimal` | Tie |
| Stress | 7 | `(5, 2)` | False | 3009.49 | 15000 | 192 | `evaluation_budget` | `(0, 0)` | True | 95.41 | 547 | 1 | `optimal` | MA |
| Stress | 21 | `(3, 5)` | False | 3563.41 | 15000 | 192 | `evaluation_budget` | `(0, 0)` | True | 153.34 | 519 | 1 | `optimal` | MA |
| Stress | 42 | `(2, 11)` | False | 3487.37 | 15000 | 192 | `evaluation_budget` | `(0, 0)` | True | 110.19 | 509 | 1 | `optimal` | MA |
| Stress | 84 | `(5, 5)` | False | 2952.73 | 15000 | 192 | `evaluation_budget` | `(0, 0)` | True | 202.00 | 996 | 2 | `optimal` | MA |
| Stress | 100 | `(4, 2)` | False | 2992.68 | 15000 | 192 | `evaluation_budget` | `(0, 0)` | True | 66.20 | 544 | 1 | `optimal` | MA |

## 4. Convergence Methodology & Limitations

- **Convergence checkpointing:** Evaluation-aligned checkpoints (`[80, 100, 200, ..., 15,000]`) track each run's best-so-far `(Hard, Soft)` record at `fitness_evaluations <= checkpoint`. Runs that terminate early upon reaching `(0, 0)` carry forward `(0, 0)` across remaining checkpoints so optimal runs are never dropped from later evaluation averages. Because MA applies two-phase local search inside Generation 0 before emitting `history[0]`, each algorithm's aggregated curve starts at `max(history[0].fitness_evaluations)` across its 5 seeds.
- **Statistical scope:** Five predetermined seeds (`n = 5`) provide an exploratory, reproducible comparison rather than sufficient sample size for formal statistical significance claims. Furthermore, because `FitnessEvaluator` is pure Python (~9–11k evals/s), runtime differences reflect both operator efficiency and early stopping at `(0, 0)`.

### Generated Figures

- `plots/convergence.png` — Multi-seed Hard Violations & Soft Penalty vs. Fitness Evaluations (Mean ± 1 SD, 300 DPI)
- `plots/execution_time.png` — Mean Execution Time ± 1 SD per Dataset (300 DPI)
- `plots/feasibility_rate.png` — Feasibility Success Rate (`Hard = 0`) per Dataset (300 DPI)
