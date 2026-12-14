# Hyperparameter Sensitivity Summary — SWE Faculty

- **Exact reproduction command:** `cd backend && .\.venv\Scripts\python.exe experiments/run_sensitivity.py`
- **Dataset:** `frontend/assets/samples/swe_faculty.json` (55 sessions, 7 rooms, 49.1% utilization)
- **Seeds (`n = 5`):** `7, 21, 42, 84, 100`
- **Fixed baseline:** `population_size=80`, `mutation_rate=0.10`, `local_search_steps=10`, `crossover_rate=0.85`, `tournament_size=3`, `elite_count=2`, `ls_elite_ratio=0.15`, `evaluation_budget=15000`, `max_generations=5000`
- **Unique cached executions:** `60` (`75` sweep rows with baseline reuse)

| Sweep | Value | Algorithm | Hard Violations (Mean ± SD) | Soft Penalty (Mean ± SD) | Feasibility Rate | Evaluations (Mean ± SD) | Runtime (ms, Mean ± SD) |
|---|---|---|---:|---:|---:|---:|---:|
| `population_size` | `40` | GA | 3.00 ± 0.71 | 5.00 ± 2.12 | 0% (0/5) | 15000.0 ± 0.0 | 2562.03 ± 493.15 |
| `population_size` | `40` | MA | 0.00 ± 0.00 | 0.00 ± 0.00 | 100% (5/5) | 780.6 ± 225.5 | 96.35 ± 21.11 |
| `population_size` | `80` | GA | 5.40 ± 1.52 | 5.60 ± 1.14 | 0% (0/5) | 15000.0 ± 0.0 | 2598.78 ± 162.71 |
| `population_size` | `80` | MA | 0.00 ± 0.00 | 0.00 ± 0.00 | 100% (5/5) | 1240.6 ± 449.7 | 164.87 ± 56.39 |
| `population_size` | `120` | GA | 5.60 ± 1.14 | 4.80 ± 2.28 | 0% (0/5) | 15000.0 ± 0.0 | 2841.22 ± 522.31 |
| `population_size` | `120` | MA | 0.00 ± 0.00 | 0.00 ± 0.00 | 100% (5/5) | 2396.4 ± 629.8 | 329.09 ± 111.59 |
| `mutation_rate` | `0.05` | GA | 0.00 ± 0.00 | 2.80 ± 1.64 | 100% (5/5) | 15000.0 ± 0.0 | 2284.60 ± 251.99 |
| `mutation_rate` | `0.05` | MA | 0.00 ± 0.00 | 0.00 ± 0.00 | 100% (5/5) | 1205.2 ± 104.3 | 165.20 ± 20.43 |
| `mutation_rate` | `0.10` | GA | 5.40 ± 1.52 | 5.60 ± 1.14 | 0% (0/5) | 15000.0 ± 0.0 | 2598.78 ± 162.71 |
| `mutation_rate` | `0.10` | MA | 0.00 ± 0.00 | 0.00 ± 0.00 | 100% (5/5) | 1240.6 ± 449.7 | 164.87 ± 56.39 |
| `mutation_rate` | `0.20` | GA | 9.20 ± 0.84 | 5.00 ± 1.00 | 0% (0/5) | 15000.0 ± 0.0 | 3003.54 ± 295.59 |
| `mutation_rate` | `0.20` | MA | 0.00 ± 0.00 | 0.00 ± 0.00 | 100% (5/5) | 1411.4 ± 368.5 | 183.96 ± 33.75 |
| `local_search_steps` | `5` | MA | 0.00 ± 0.00 | 0.00 ± 0.00 | 100% (5/5) | 1690.6 ± 294.8 | 240.55 ± 59.35 |
| `local_search_steps` | `10` | MA | 0.00 ± 0.00 | 0.00 ± 0.00 | 100% (5/5) | 1240.6 ± 449.7 | 164.87 ± 56.39 |
| `local_search_steps` | `20` | MA | 0.00 ± 0.00 | 0.00 ± 0.00 | 100% (5/5) | 1137.8 ± 118.9 | 164.49 ± 18.82 |
