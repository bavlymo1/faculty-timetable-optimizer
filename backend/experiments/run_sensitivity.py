"""Reproducible hyperparameter sensitivity experiment on SWE Faculty dataset."""

from __future__ import annotations

import csv
import json
import statistics
import sys
import time
from collections.abc import Sequence
from dataclasses import dataclass
from pathlib import Path

BACKEND_DIR = Path(__file__).resolve().parents[1]
REPO_ROOT = BACKEND_DIR.parent
if str(BACKEND_DIR) not in sys.path:
    sys.path.insert(0, str(BACKEND_DIR))

from app.core.genetic_algorithm import run_ga
from app.core.memetic_algorithm import run_ma
from app.core.models import EvolutionConfig, OptimizationResult
from app.domain.fitness import FitnessEvaluator
from app.domain.problem import TimetableProblem
from experiments.plot_exporter import export_sensitivity_plot

SEEDS: tuple[int, ...] = (7, 21, 42, 84, 100)
SWE_PATH = REPO_ROOT / "frontend" / "assets" / "samples" / "swe_faculty.json"
RESULTS_DIR = Path(__file__).resolve().parent / "results"


@dataclass(frozen=True, slots=True)
class SensitivityRecord:
    """Single hyperparameter sensitivity execution record."""

    sweep: str
    param_name: str
    param_value: str
    algorithm: str
    seed: int
    population_size: int
    mutation_rate: float
    local_search_steps: int
    hard_violations: int
    soft_penalty: int
    feasible: bool
    elapsed_ms: float
    fitness_evaluations: int
    generations: int
    stop_reason: str


def _mean_std(values: Sequence[float | int]) -> tuple[float, float]:
    return float(statistics.mean(values)), (
        float(statistics.stdev(values)) if len(values) >= 2 else 0.0
    )


def _fmt(values: Sequence[float | int], decimals: int = 2) -> str:
    m, s = _mean_std(values)
    return f"{m:.{decimals}f} ± {s:.{decimals}f}"


def _run_one(
    problem: TimetableProblem,
    algo: str,
    cfg: EvolutionConfig,
) -> tuple[OptimizationResult, float]:
    runner = run_ga if algo == "ga" else run_ma
    t0 = time.perf_counter()
    res = runner(problem, cfg)
    elapsed_ms = round((time.perf_counter() - t0) * 1000.0, 2)
    verified = FitnessEvaluator(problem).evaluate(res.best_chromosome, include_details=False)
    assert verified.hard_violations == res.best_evaluation.hard_violations
    assert verified.soft_penalty == res.best_evaluation.soft_penalty
    assert 1 <= res.fitness_evaluations <= cfg.evaluation_budget
    return res, elapsed_ms


def run_sensitivity_suite(
    *,
    seeds: Sequence[int] = SEEDS,
    evaluation_budget: int = 15000,
    max_generations: int = 5000,
    output_dir: Path = RESULTS_DIR,
) -> list[SensitivityRecord]:
    """Run one-at-a-time hyperparameter sensitivity on SWE Faculty."""
    raw = json.loads(SWE_PATH.read_text(encoding="utf-8"))
    problem = TimetableProblem.from_dict(raw)

    # Cache by (algo, pop, mut, ls, seed) so baseline runs are reused identically.
    cache: dict[tuple[str, int, float, int, int], tuple[OptimizationResult, float]] = {}

    def get_run(
        algo: str, pop: int, mut: float, ls_steps: int, seed: int
    ) -> tuple[OptimizationResult, float]:
        key = (algo, pop, mut, ls_steps, seed)
        if key not in cache:
            cfg = EvolutionConfig(
                population_size=pop,
                max_generations=max_generations,
                evaluation_budget=evaluation_budget,
                crossover_rate=0.85,
                mutation_rate=mut,
                tournament_size=3,
                elite_count=2,
                seed=seed,
                ls_elite_ratio=0.15,
                local_search_steps=ls_steps,
            )
            cache[key] = _run_one(problem, algo, cfg)
        return cache[key]

    records: list[SensitivityRecord] = []

    sweeps: list[tuple[str, str, list[tuple[str, int, float, int]], tuple[str, ...]]] = [
        (
            "population_size",
            "population_size",
            [("40", 40, 0.10, 10), ("80", 80, 0.10, 10), ("120", 120, 0.10, 10)],
            ("ga", "ma"),
        ),
        (
            "mutation_rate",
            "mutation_rate",
            [("0.05", 80, 0.05, 10), ("0.10", 80, 0.10, 10), ("0.20", 80, 0.20, 10)],
            ("ga", "ma"),
        ),
        (
            "local_search_steps",
            "local_search_steps",
            [("5", 80, 0.10, 5), ("10", 80, 0.10, 10), ("20", 80, 0.10, 20)],
            ("ma",),
        ),
    ]

    for sweep_name, param_name, configs, algos in sweeps:
        for val_label, pop, mut, ls_steps in configs:
            for algo in algos:
                for seed in seeds:
                    res, elapsed_ms = get_run(algo, pop, mut, ls_steps, seed)
                    records.append(
                        SensitivityRecord(
                            sweep=sweep_name,
                            param_name=param_name,
                            param_value=val_label,
                            algorithm=algo,
                            seed=seed,
                            population_size=pop,
                            mutation_rate=mut,
                            local_search_steps=ls_steps,
                            hard_violations=res.best_evaluation.hard_violations,
                            soft_penalty=res.best_evaluation.soft_penalty,
                            feasible=res.feasible,
                            elapsed_ms=elapsed_ms,
                            fitness_evaluations=res.fitness_evaluations,
                            generations=res.generations,
                            stop_reason=res.stop_reason.value,
                        )
                    )

    output_dir.mkdir(parents=True, exist_ok=True)
    csv_path = output_dir / "sensitivity.csv"
    with csv_path.open("w", newline="", encoding="utf-8") as f:
        writer = csv.writer(f)
        writer.writerow(
            [
                "sweep",
                "param_name",
                "param_value",
                "algorithm",
                "seed",
                "population_size",
                "mutation_rate",
                "local_search_steps",
                "hard_violations",
                "soft_penalty",
                "feasible",
                "elapsed_ms",
                "fitness_evaluations",
                "generations",
                "stop_reason",
            ]
        )
        for r in records:
            writer.writerow(
                [
                    r.sweep,
                    r.param_name,
                    r.param_value,
                    r.algorithm,
                    r.seed,
                    r.population_size,
                    r.mutation_rate,
                    r.local_search_steps,
                    r.hard_violations,
                    r.soft_penalty,
                    r.feasible,
                    f"{r.elapsed_ms:.2f}",
                    r.fitness_evaluations,
                    r.generations,
                    r.stop_reason,
                ]
            )

    summary_lines = [
        "# Hyperparameter Sensitivity Summary — SWE Faculty",
        "",
        f"- **Exact reproduction command:** `cd backend && .\\.venv\\Scripts\\python.exe experiments/run_sensitivity.py`",
        f"- **Dataset:** `frontend/assets/samples/swe_faculty.json` (55 sessions, 7 rooms, 49.1% utilization)",
        f"- **Seeds (`n = {len(seeds)}`):** `{', '.join(str(s) for s in seeds)}`",
        f"- **Fixed baseline:** `population_size=80`, `mutation_rate=0.10`, `local_search_steps=10`, `crossover_rate=0.85`, `tournament_size=3`, `elite_count=2`, `ls_elite_ratio=0.15`, `evaluation_budget=15000`, `max_generations=5000`",
        f"- **Unique cached executions:** `{len(cache)}` (`{len(records)}` sweep rows with baseline reuse)",
        "",
        "| Sweep | Value | Algorithm | Hard Violations (Mean ± SD) | Soft Penalty (Mean ± SD) | Feasibility Rate | Evaluations (Mean ± SD) | Runtime (ms, Mean ± SD) |",
        "|---|---|---|---:|---:|---:|---:|---:|",
    ]
    for sweep_name, _, configs, algos in sweeps:
        for val_label, _, _, _ in configs:
            for algo in algos:
                rows = [
                    r
                    for r in records
                    if r.sweep == sweep_name and r.param_value == val_label and r.algorithm == algo
                ]
                feas_cnt = sum(1 for r in rows if r.feasible)
                feas_pct = 100.0 * feas_cnt / len(rows)
                summary_lines.append(
                    f"| `{sweep_name}` | `{val_label}` | {algo.upper()} | "
                    f"{_fmt([r.hard_violations for r in rows])} | "
                    f"{_fmt([r.soft_penalty for r in rows])} | "
                    f"{feas_pct:.0f}% ({feas_cnt}/{len(rows)}) | "
                    f"{_fmt([r.fitness_evaluations for r in rows], 1)} | "
                    f"{_fmt([r.elapsed_ms for r in rows], 2)} |"
                )

    (output_dir / "sensitivity_summary.md").write_text(
        "\n".join(summary_lines) + "\n", encoding="utf-8"
    )

    def _collect(sweep_name: str, val_label: str, algo: str) -> tuple[float, float, float, float, float, float]:
        rows = [
            r
            for r in records
            if r.sweep == sweep_name and r.param_value == val_label and r.algorithm == algo
        ]
        hm, hs = _mean_std([r.hard_violations for r in rows])
        em, es = _mean_std([r.fitness_evaluations for r in rows])
        tm, ts = _mean_std([r.elapsed_ms for r in rows])
        return hm, hs, em, es, tm, ts

    pop_labels = ["40", "80", "120"]
    pop_ga_h = [_collect("population_size", v, "ga") for v in pop_labels]
    pop_ma_e = [_collect("population_size", v, "ma") for v in pop_labels]

    mut_labels = ["0.05", "0.10", "0.20"]
    mut_ga_h = [_collect("mutation_rate", v, "ga") for v in mut_labels]
    mut_ma_e = [_collect("mutation_rate", v, "ma") for v in mut_labels]

    ls_labels = ["5", "10", "20"]
    ls_ma = [_collect("local_search_steps", v, "ma") for v in ls_labels]

    export_sensitivity_plot(
        pop_labels,
        [x[0] for x in pop_ga_h],
        [x[1] for x in pop_ga_h],
        [x[2] for x in pop_ma_e],
        [x[3] for x in pop_ma_e],
        mut_labels,
        [x[0] for x in mut_ga_h],
        [x[1] for x in mut_ga_h],
        [x[2] for x in mut_ma_e],
        [x[3] for x in mut_ma_e],
        ls_labels,
        [x[2] for x in ls_ma],
        [x[3] for x in ls_ma],
        [x[4] for x in ls_ma],
        [x[5] for x in ls_ma],
        output_dir / "plots" / "hyperparameter_sensitivity.png",
        dpi=300,
    )
    return records


def main() -> None:
    records = run_sensitivity_suite()
    print(f"Completed sensitivity suite ({len(records)} rows) -> {RESULTS_DIR}")


if __name__ == "__main__":
    main()
