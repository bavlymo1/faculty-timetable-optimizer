"""Reproducible GA vs. MA experimental benchmark runner for Phase I05."""

from __future__ import annotations

import csv
import ctypes
import json
import os
import platform
import statistics
import subprocess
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
from app.core.models import EvolutionConfig, OptimizationResult, StopReason
from app.domain.fitness import FitnessEvaluator
from app.domain.problem import TimetableProblem
from app.services.validator import validate_problem
from experiments.plot_exporter import (
    export_benchmark_convergence_plot,
    export_execution_time_plot,
    export_feasibility_rate_plot,
    export_hard_violations_plot,
    export_soft_penalty_plot,
    export_swe_case_study_plot,
)

SEEDS: tuple[int, ...] = (7, 21, 42, 84, 100)
SAMPLES_DIR = REPO_ROOT / "frontend" / "assets" / "samples"
EXPERIMENTS_DIR = Path(__file__).resolve().parent
RESULTS_DIR = EXPERIMENTS_DIR / "results"

DATASETS: tuple[tuple[str, str, Path], ...] = (
    ("small", "Small", SAMPLES_DIR / "sample_small.json"),
    ("medium", "Medium", SAMPLES_DIR / "sample_medium.json"),
    ("large", "Large", SAMPLES_DIR / "sample_large.json"),
    ("stress", "Stress", EXPERIMENTS_DIR / "stress_dataset.json"),
    ("swe_faculty", "SWE Faculty", SAMPLES_DIR / "swe_faculty.json"),
)


@dataclass(frozen=True, slots=True)
class RunRecord:
    """Single verified algorithm execution record."""

    dataset_key: str
    dataset_label: str
    algorithm: str
    seed: int
    hard_violations: int
    soft_penalty: int
    feasible: bool
    elapsed_ms: float
    fitness_evaluations: int
    generations: int
    stop_reason: str
    result: OptimizationResult


def _mean_std(values: Sequence[float | int]) -> tuple[float, float]:
    return float(statistics.mean(values)), (
        float(statistics.stdev(values)) if len(values) >= 2 else 0.0
    )


def _fmt_mean_std(values: Sequence[float | int], decimals: int = 2) -> str:
    if not values:
        return "N/A"
    m, s = _mean_std(values)
    return f"{m:.{decimals}f} ± {s:.{decimals}f}"


def _verify_result(
    problem: TimetableProblem,
    config: EvolutionConfig,
    result: OptimizationResult,
) -> None:
    verified = FitnessEvaluator(problem).evaluate(
        result.best_chromosome, include_details=True
    )
    assert verified.hard_violations == result.best_evaluation.hard_violations
    assert verified.soft_penalty == result.best_evaluation.soft_penalty
    assert verified.feasible == result.feasible == (verified.hard_violations == 0)
    assert 1 <= result.fitness_evaluations <= config.evaluation_budget
    assert 0 <= result.generations <= config.max_generations
    if result.stop_reason == StopReason.OPTIMAL:
        assert (verified.hard_violations, verified.soft_penalty) == (0, 0)
    for idx in range(1, len(result.history)):
        assert result.history[idx].fitness_tuple <= result.history[idx - 1].fitness_tuple


def _machine_specs() -> dict[str, str]:
    cpu_name = platform.processor() or "Unknown CPU"
    if platform.system() == "Windows":
        try:
            import winreg

            with winreg.OpenKey(
                winreg.HKEY_LOCAL_MACHINE,
                r"HARDWARE\DESCRIPTION\System\CentralProcessor\0",
            ) as key:
                cpu_name = str(winreg.QueryValueEx(key, "ProcessorNameString")[0]).strip()
        except OSError:
            pass

    ram_gb = "Unknown"
    if platform.system() == "Windows":
        class _MemoryStatusEx(ctypes.Structure):
            _fields_ = [
                ("dwLength", ctypes.c_ulong),
                ("dwMemoryLoad", ctypes.c_ulong),
                ("ullTotalPhys", ctypes.c_ulonglong),
                ("ullAvailPhys", ctypes.c_ulonglong),
                ("ullTotalPageFile", ctypes.c_ulonglong),
                ("ullAvailPageFile", ctypes.c_ulonglong),
                ("ullTotalVirtual", ctypes.c_ulonglong),
                ("ullAvailVirtual", ctypes.c_ulonglong),
                ("ullAvailExtendedVirtual", ctypes.c_ulonglong),
            ]

        mem = _MemoryStatusEx()
        mem.dwLength = ctypes.sizeof(_MemoryStatusEx)
        if ctypes.windll.kernel32.GlobalMemoryStatusEx(ctypes.byref(mem)):
            ram_gb = f"{mem.ullTotalPhys / (1024 ** 3):.2f} GiB"

    def _git(args: list[str]) -> str:
        proc = subprocess.run(
            ["git", *args],
            cwd=REPO_ROOT,
            capture_output=True,
            text=True,
            check=False,
        )
        return proc.stdout.strip() if proc.returncode == 0 else "unavailable"

    branch = _git(["rev-parse", "--abbrev-ref", "HEAD"])
    commit = _git(["rev-parse", "--short", "HEAD"])
    dirty_lines = [ln for ln in _git(["status", "--short"]).splitlines() if ln.strip()]
    return {
        "os": platform.platform(),
        "python": platform.python_version(),
        "cpu": f"{cpu_name} ({os.cpu_count() or '?'} logical cores)",
        "ram": ram_gb,
        "git_branch": branch,
        "git_commit": commit,
        "git_status": f"{len(dirty_lines)} modified/untracked working-tree entries",
    }


def _write_csv(records: Sequence[RunRecord], csv_path: Path) -> None:
    csv_path.parent.mkdir(parents=True, exist_ok=True)
    with csv_path.open("w", newline="", encoding="utf-8") as handle:
        writer = csv.writer(handle)
        writer.writerow(
            [
                "dataset",
                "algorithm",
                "seed",
                "hard_violations",
                "soft_penalty",
                "feasible",
                "elapsed_ms",
                "fitness_evaluations",
                "generations",
                "stop_reason",
            ]
        )
        for rec in records:
            writer.writerow(
                [
                    rec.dataset_key,
                    rec.algorithm,
                    rec.seed,
                    rec.hard_violations,
                    rec.soft_penalty,
                    rec.feasible,
                    f"{rec.elapsed_ms:.2f}",
                    rec.fitness_evaluations,
                    rec.generations,
                    rec.stop_reason,
                ]
            )


def _write_summary(
    *,
    dataset_meta: Sequence[dict[str, str | int]],
    records: Sequence[RunRecord],
    seeds: Sequence[int],
    population_size: int,
    evaluation_budget: int,
    max_generations: int,
    summary_path: Path,
) -> None:
    specs = _machine_specs()
    lines: list[str] = [
        "# Phase I05 Scientific Benchmark Summary — GA vs. MA",
        "",
        "## 1. Experimental Setup & Reproducibility",
        "",
        f"- **Exact reproduction command:** `cd backend && .\\.venv\\Scripts\\python.exe experiments/run_benchmarks.py`",
        f"- **Predetermined seeds (`n = {len(seeds)}`):** `{', '.join(str(s) for s in seeds)}`",
        f"- **Total executions:** `{len(records)}` ({len(dataset_meta)} datasets × 2 algorithms × {len(seeds)} seeds)",
        f"- **Git baseline:** branch `{specs['git_branch']}` at `{specs['git_commit']}` ({specs['git_status']})",
        f"- **Environment:** Python `{specs['python']}`, OS `{specs['os']}`, CPU `{specs['cpu']}`, RAM `{specs['ram']}`",
        "",
        "| Shared Parameter | Value |",
        "|---|---:|",
        f"| Population size | {population_size} |",
        f"| Evaluation budget | {evaluation_budget:,} |",
        f"| Maximum generations (experiment override) | {max_generations:,} |",
        "| Crossover rate | 0.85 |",
        "| Mutation rate | 0.10 |",
        "| Tournament size | 3 |",
        "| Elite count | 2 |",
        "| MA local-search elite fraction | 0.15 |",
        "| MA local-search max attempts | 10 |",
        "| Early stopping on optimal `(0, 0)` | Preserved |",
        "",
        "### Dataset Specifications",
        "",
        "| Dataset | Sessions | Courses | Lecturers | Rooms | Groups | Electives | Weekly Slots/Room | Room Capacity | Utilization | Validator Status |",
        "|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---|",
    ]
    for dm in dataset_meta:
        lines.append(
            f"| {dm['label']} (`{dm['file']}`) | {dm['sessions']} | {dm['courses']} | {dm['lecturers']} | "
            f"{dm['rooms']} | {dm['groups']} | {dm['electives']} | {dm['slots_per_room']} | "
            f"{dm['room_capacity']} | {dm['utilization']} | {dm['validation']} |"
        )

    lines.extend(
        [
            "",
            "## 2. Per-Dataset GA vs. MA Comparison",
            "",
            "> **Note on Soft Penalty:** Soft penalty (`5 × elective_overlaps + 1 × student_gaps`) is secondary to hard violations under lexicographic `(Hard, Soft)` ranking. All-run means mix feasible and infeasible schedules; **Feasible-Only Soft Penalty** restricts comparison to runs with `Hard = 0`.",
            "",
            "| Dataset | Algorithm | Runtime (ms, Mean ± SD) | Hard Violations (Mean ± SD) | All-Run Soft Penalty (Mean ± SD) | Feasible-Only Soft Penalty (Mean ± SD) | Feasibility Rate | Evaluations Consumed (Mean ± SD) | Generations (Mean ± SD) | Paired Lexicographic `(H, S)` Record |",
            "|---|---|---:|---:|---:|---:|---:|---:|---:|---|",
        ]
    )

    by_ds: dict[str, dict[str, dict[int, RunRecord]]] = {}
    for rec in records:
        by_ds.setdefault(rec.dataset_key, {}).setdefault(rec.algorithm, {})[rec.seed] = rec

    for dm in dataset_meta:
        key = str(dm["key"])
        label = str(dm["label"])
        ga_map = by_ds[key]["ga"]
        ma_map = by_ds[key]["ma"]
        ga_wins = ma_wins = ties = 0
        for s in seeds:
            gf = (ga_map[s].hard_violations, ga_map[s].soft_penalty)
            mf = (ma_map[s].hard_violations, ma_map[s].soft_penalty)
            if mf < gf:
                ma_wins += 1
            elif gf < mf:
                ga_wins += 1
            else:
                ties += 1
        paired_summary = f"GA wins: {ga_wins}, MA wins: {ma_wins}, Ties: {ties}"

        for algo, amap, row_paired in (
            ("GA", ga_map, paired_summary),
            ("MA", ma_map, "—"),
        ):
            runs = [amap[s] for s in seeds]
            feas_runs = [r for r in runs if r.feasible]
            feas_pct = 100.0 * len(feas_runs) / len(runs)
            feas_soft = (
                _fmt_mean_std([r.soft_penalty for r in feas_runs], 2)
                if feas_runs
                else "N/A (0 feasible)"
            )
            lines.append(
                f"| {label} | {algo} | {_fmt_mean_std([r.elapsed_ms for r in runs], 2)} | "
                f"{_fmt_mean_std([r.hard_violations for r in runs], 2)} | "
                f"{_fmt_mean_std([r.soft_penalty for r in runs], 2)} | {feas_soft} | "
                f"{feas_pct:.0f}% ({len(feas_runs)}/{len(runs)}) | "
                f"{_fmt_mean_std([r.fitness_evaluations for r in runs], 1)} | "
                f"{_fmt_mean_std([r.generations for r in runs], 1)} | {row_paired} |"
            )

    lines.extend(
        [
            "",
            f"## 3. All {len(records)} Execution Records (Paired by Dataset & Seed)",
            "",
            "| Dataset | Seed | GA `(H, S)` | GA Feasible | GA Time (ms) | GA Evals | GA Gens | GA Stop | MA `(H, S)` | MA Feasible | MA Time (ms) | MA Evals | MA Gens | MA Stop | Paired Winner |",
            "|---|---:|---|---|---:|---:|---:|---|---|---|---|---:|---:|---|---|",
        ]
    )
    for dm in dataset_meta:
        key = str(dm["key"])
        label = str(dm["label"])
        for s in seeds:
            g = by_ds[key]["ga"][s]
            m = by_ds[key]["ma"][s]
            gf = (g.hard_violations, g.soft_penalty)
            mf = (m.hard_violations, m.soft_penalty)
            winner = "MA" if mf < gf else ("GA" if gf < mf else "Tie")
            lines.append(
                f"| {label} | {s} | `({g.hard_violations}, {g.soft_penalty})` | {g.feasible} | {g.elapsed_ms:.2f} | "
                f"{g.fitness_evaluations} | {g.generations} | `{g.stop_reason}` | "
                f"`({m.hard_violations}, {m.soft_penalty})` | {m.feasible} | {m.elapsed_ms:.2f} | "
                f"{m.fitness_evaluations} | {m.generations} | `{m.stop_reason}` | {winner} |"
            )

    lines.extend(
        [
            "",
            "## 4. Convergence Methodology & Limitations",
            "",
            "- **Convergence checkpointing:** Evaluation-aligned checkpoints (`[80, 100, 200, ..., 15,000]`) track each run's best-so-far `(Hard, Soft)` record at `fitness_evaluations <= checkpoint`. Runs that terminate early upon reaching `(0, 0)` carry forward `(0, 0)` across remaining checkpoints so optimal runs are never dropped from later evaluation averages. Because MA applies two-phase local search inside Generation 0 before emitting `history[0]`, each algorithm's aggregated curve starts at `max(history[0].fitness_evaluations)` across its 5 seeds.",
            "- **Statistical scope:** Five predetermined seeds (`n = 5`) provide an exploratory, reproducible comparison rather than sufficient sample size for formal statistical significance claims. Furthermore, because `FitnessEvaluator` is pure Python (~9–11k evals/s), runtime differences reflect both operator efficiency and early stopping at `(0, 0)`.",
            "",
            "### Generated Figures",
            "",
            "- `plots/convergence.png` — Multi-seed Hard Violations & Soft Penalty vs. Fitness Evaluations (Mean ± 1 SD, 300 DPI)",
            "- `plots/execution_time.png` — Mean Execution Time ± 1 SD per Dataset (300 DPI)",
            "- `plots/feasibility_rate.png` — Feasibility Success Rate (`Hard = 0`) per Dataset (300 DPI)",
            "- `plots/hard_violations.png` — Final Hard Violations (Mean ± 1 SD) per Dataset (300 DPI)",
            "- `plots/soft_penalty.png` — Final Soft Penalty (Mean ± 1 SD, with Feasibility Annotations) per Dataset (300 DPI)",
            "- `plots/swe_case_study.png` — SWE Faculty Case Study Convergence & Evaluations Comparison (300 DPI)",
            "",
        ]
    )
    summary_path.parent.mkdir(parents=True, exist_ok=True)
    summary_path.write_text("\n".join(lines), encoding="utf-8")


def run_benchmark_suite(
    *,
    seeds: Sequence[int] = SEEDS,
    population_size: int = 80,
    evaluation_budget: int = 15000,
    max_generations: int = 5000,
    output_dir: Path = RESULTS_DIR,
) -> list[RunRecord]:
    """Execute paired GA/MA benchmarks across all datasets and save CSV, MD, and PNG plots."""
    records: list[RunRecord] = []
    dataset_meta: list[dict[str, str | int]] = []
    convergence_input: list[tuple[str, list[OptimizationResult], list[OptimizationResult]]] = []

    for ds_key, ds_label, ds_path in DATASETS:
        raw = json.loads(ds_path.read_text(encoding="utf-8"))
        report = validate_problem(raw)
        if not report.valid:
            raise RuntimeError(f"Dataset '{ds_path}' failed validation: {report.errors}")
        problem = TimetableProblem.from_dict(raw)
        slots_per_room = problem.num_days * problem.slots_per_day
        room_capacity = problem.num_rooms * slots_per_room
        dataset_meta.append(
            {
                "key": ds_key,
                "label": ds_label,
                "file": ds_path.name,
                "sessions": problem.num_sessions,
                "courses": len(raw["courses"]),
                "lecturers": len(raw["lecturers"]),
                "rooms": problem.num_rooms,
                "groups": len(raw["student_groups"]),
                "electives": len(raw["elective_pairs"]),
                "slots_per_room": slots_per_room,
                "room_capacity": room_capacity,
                "utilization": f"{100.0 * problem.num_sessions / room_capacity:.1f}%",
                "validation": f"valid (warnings={len(report.warnings)})",
            }
        )

        ga_runs: list[OptimizationResult] = []
        ma_runs: list[OptimizationResult] = []
        for seed in seeds:
            cfg = EvolutionConfig(
                population_size=population_size,
                max_generations=max_generations,
                evaluation_budget=evaluation_budget,
                crossover_rate=0.85,
                mutation_rate=0.10,
                tournament_size=3,
                elite_count=2,
                seed=seed,
                ls_elite_ratio=0.15,
                local_search_steps=10,
            )
            for algo_name, runner, bucket in (
                ("ga", run_ga, ga_runs),
                ("ma", run_ma, ma_runs),
            ):
                t0 = time.perf_counter()
                res = runner(problem, cfg)
                elapsed_ms = round((time.perf_counter() - t0) * 1000.0, 2)
                _verify_result(problem, cfg, res)
                bucket.append(res)
                records.append(
                    RunRecord(
                        dataset_key=ds_key,
                        dataset_label=ds_label,
                        algorithm=algo_name,
                        seed=seed,
                        hard_violations=res.best_evaluation.hard_violations,
                        soft_penalty=res.best_evaluation.soft_penalty,
                        feasible=res.feasible,
                        elapsed_ms=elapsed_ms,
                        fitness_evaluations=res.fitness_evaluations,
                        generations=res.generations,
                        stop_reason=res.stop_reason.value,
                        result=res,
                    )
                )
        convergence_input.append((ds_label, ga_runs, ma_runs))

    csv_path = output_dir / "results.csv"
    summary_path = output_dir / "summary.md"
    plots_dir = output_dir / "plots"

    _write_csv(records, csv_path)
    _write_summary(
        dataset_meta=dataset_meta,
        records=records,
        seeds=seeds,
        population_size=population_size,
        evaluation_budget=evaluation_budget,
        max_generations=max_generations,
        summary_path=summary_path,
    )

    labels = [dm["label"] for dm in dataset_meta]
    ga_means: list[float] = []
    ga_stds: list[float] = []
    ma_means: list[float] = []
    ma_stds: list[float] = []
    ga_rates: list[float] = []
    ga_counts: list[int] = []
    ma_rates: list[float] = []
    ma_counts: list[int] = []
    for ds_key, _, _ in DATASETS:
        g_rows = [r for r in records if r.dataset_key == ds_key and r.algorithm == "ga"]
        m_rows = [r for r in records if r.dataset_key == ds_key and r.algorithm == "ma"]
        gm, gs = _mean_std([r.elapsed_ms for r in g_rows])
        mm, ms = _mean_std([r.elapsed_ms for r in m_rows])
        ga_means.append(gm)
        ga_stds.append(gs)
        ma_means.append(mm)
        ma_stds.append(ms)
        g_cnt = sum(1 for r in g_rows if r.feasible)
        m_cnt = sum(1 for r in m_rows if r.feasible)
        ga_counts.append(g_cnt)
        ma_counts.append(m_cnt)
        ga_rates.append(100.0 * g_cnt / len(g_rows))
        ma_rates.append(100.0 * m_cnt / len(m_rows))

    export_benchmark_convergence_plot(
        convergence_input,
        plots_dir / "convergence.png",
        max_budget=evaluation_budget,
        dpi=300,
    )
    export_execution_time_plot(
        [str(lbl) for lbl in labels],
        ga_means,
        ga_stds,
        ma_means,
        ma_stds,
        plots_dir / "execution_time.png",
        dpi=300,
    )
    export_feasibility_rate_plot(
        [str(lbl) for lbl in labels],
        ga_rates,
        ga_counts,
        ma_rates,
        ma_counts,
        len(seeds),
        plots_dir / "feasibility_rate.png",
        dpi=300,
    )

    ga_hard_m, ga_hard_s, ma_hard_m, ma_hard_s = [], [], [], []
    ga_soft_m, ga_soft_s, ma_soft_m, ma_soft_s = [], [], [], []
    for ds_key, _, _ in DATASETS:
        g_rows = [r for r in records if r.dataset_key == ds_key and r.algorithm == "ga"]
        m_rows = [r for r in records if r.dataset_key == ds_key and r.algorithm == "ma"]
        ghm, ghs = _mean_std([r.hard_violations for r in g_rows])
        mhm, mhs = _mean_std([r.hard_violations for r in m_rows])
        gsm, gss = _mean_std([r.soft_penalty for r in g_rows])
        msm, mss = _mean_std([r.soft_penalty for r in m_rows])
        ga_hard_m.append(ghm)
        ga_hard_s.append(ghs)
        ma_hard_m.append(mhm)
        ma_hard_s.append(mhs)
        ga_soft_m.append(gsm)
        ga_soft_s.append(gss)
        ma_soft_m.append(msm)
        ma_soft_s.append(mss)

    export_hard_violations_plot(
        [str(lbl) for lbl in labels],
        ga_hard_m,
        ga_hard_s,
        ma_hard_m,
        ma_hard_s,
        plots_dir / "hard_violations.png",
        dpi=300,
    )
    export_soft_penalty_plot(
        [str(lbl) for lbl in labels],
        ga_soft_m,
        ga_soft_s,
        ga_counts,
        ma_soft_m,
        ma_soft_s,
        ma_counts,
        len(seeds),
        plots_dir / "soft_penalty.png",
        dpi=300,
    )
    swe_ga_runs = [r.result for r in records if r.dataset_key == "swe_faculty" and r.algorithm == "ga"]
    swe_ma_runs = [r.result for r in records if r.dataset_key == "swe_faculty" and r.algorithm == "ma"]
    if swe_ga_runs and swe_ma_runs:
        export_swe_case_study_plot(
            swe_ga_runs,
            swe_ma_runs,
            plots_dir / "swe_case_study.png",
            max_budget=evaluation_budget,
            dpi=300,
        )
    return records


def main() -> None:
    records = run_benchmark_suite()
    print(f"Completed {len(records)} benchmark runs -> {RESULTS_DIR}")


if __name__ == "__main__":
    main()
