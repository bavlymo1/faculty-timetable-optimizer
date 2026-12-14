"""Smoke test for 300 DPI Matplotlib plot exporter utility."""

from __future__ import annotations

import json
from pathlib import Path

from app.core.genetic_algorithm import run_ga
from app.core.memetic_algorithm import run_ma
from app.core.models import EvolutionConfig
from app.domain.problem import TimetableProblem
from app.services.validator import validate_problem
from experiments.plot_exporter import (
    export_all_comparison_plots,
    export_benchmark_convergence_plot,
    export_execution_time_plot,
    export_feasibility_rate_plot,
)

REPO_ROOT = Path(__file__).resolve().parents[2]
SAMPLES_DIR = REPO_ROOT / "frontend" / "assets" / "samples"
STRESS_DATASET = REPO_ROOT / "backend" / "experiments" / "stress_dataset.json"


def test_export_all_comparison_plots_writes_three_non_empty_pngs(tmp_path: Path) -> None:
    """Plot exporter writes convergence_evals, convergence_gens, and comparison_bars PNGs."""
    raw = json.loads((SAMPLES_DIR / "sample_small.json").read_text(encoding="utf-8"))
    problem = TimetableProblem.from_dict(raw)
    config = EvolutionConfig(
        population_size=12,
        max_generations=5,
        evaluation_budget=100,
        seed=42,
    )
    ga_result = run_ga(problem, config)
    ma_result = run_ma(problem, config)

    outputs = export_all_comparison_plots(ga_result, ma_result, tmp_path)
    assert set(outputs.keys()) == {
        "convergence_evaluations",
        "convergence_generations",
        "comparison_bars",
    }
    for path in outputs.values():
        assert path.exists()
        assert path.stat().st_size > 0



def test_stress_dataset_and_benchmark_plots_valid(tmp_path: Path) -> None:
    """Stress dataset passes validation and multi-seed benchmark plots export cleanly."""
    stress_raw = json.loads(STRESS_DATASET.read_text(encoding="utf-8"))
    report = validate_problem(stress_raw)
    assert report.valid is True
    assert report.session_count == 60
    assert len(stress_raw["rooms"]) == 3

    small_raw = json.loads((SAMPLES_DIR / "sample_small.json").read_text(encoding="utf-8"))
    problem = TimetableProblem.from_dict(small_raw)
    config = EvolutionConfig(population_size=8, max_generations=3, evaluation_budget=60, seed=7)
    ga_res = run_ga(problem, config)
    ma_res = run_ma(problem, config)

    conv = export_benchmark_convergence_plot(
        [("Small", [ga_res], [ma_res])], tmp_path / "convergence.png", max_budget=60
    )
    time_png = export_execution_time_plot(
        ["Small"], [1.5], [0.2], [1.8], [0.3], tmp_path / "execution_time.png"
    )
    feas_png = export_feasibility_rate_plot(
        ["Small"], [100.0], [1], [100.0], [1], 1, tmp_path / "feasibility_rate.png"
    )
    for path in (conv, time_png, feas_png):
        assert path.exists()
        assert path.stat().st_size > 0
