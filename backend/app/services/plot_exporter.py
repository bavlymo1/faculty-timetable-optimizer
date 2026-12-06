"""300 DPI Matplotlib plot exporter for academic reporting and benchmarks."""

from __future__ import annotations

from pathlib import Path

import matplotlib

matplotlib.use("Agg")
import matplotlib.pyplot as plt

from app.core import OptimizationResult

_GA_COLOR = "#1E3A5F"
_MA_COLOR = "#0F766E"


def export_convergence_plot(
    ga_result: OptimizationResult,
    ma_result: OptimizationResult,
    output_path: str | Path,
    *,
    x_axis: str = "evaluations",
    dpi: int = 300,
) -> Path:
    """Export dual-panel Hard Violations & Soft Penalty convergence curves at 300 DPI."""
    if x_axis not in ("evaluations", "generations"):
        raise ValueError("x_axis must be 'evaluations' or 'generations'.")

    path = Path(output_path)
    path.parent.mkdir(parents=True, exist_ok=True)

    ga_x = [
        h.fitness_evaluations if x_axis == "evaluations" else h.generation
        for h in ga_result.history
    ]
    ma_x = [
        h.fitness_evaluations if x_axis == "evaluations" else h.generation
        for h in ma_result.history
    ]
    ga_hard = [h.hard_violations for h in ga_result.history]
    ma_hard = [h.hard_violations for h in ma_result.history]
    ga_soft = [h.soft_penalty for h in ga_result.history]
    ma_soft = [h.soft_penalty for h in ma_result.history]

    xlabel = "Fitness Evaluations" if x_axis == "evaluations" else "Generation"

    fig, (ax_hard, ax_soft) = plt.subplots(1, 2, figsize=(11.0, 4.4), dpi=dpi)

    ax_hard.plot(
        ga_x, ga_hard, label="GA", color=_GA_COLOR, linewidth=2.0, marker="o", markersize=3
    )
    ax_hard.plot(
        ma_x, ma_hard, label="MA", color=_MA_COLOR, linewidth=2.0, marker="s", markersize=3
    )
    ax_hard.set_title("Hard Violations Convergence")
    ax_hard.set_xlabel(xlabel)
    ax_hard.set_ylabel("Hard Violations")
    ax_hard.grid(True, linestyle="--", alpha=0.35)
    ax_hard.legend()

    ax_soft.plot(
        ga_x, ga_soft, label="GA", color=_GA_COLOR, linewidth=2.0, marker="o", markersize=3
    )
    ax_soft.plot(
        ma_x, ma_soft, label="MA", color=_MA_COLOR, linewidth=2.0, marker="s", markersize=3
    )
    ax_soft.set_title("Soft Penalty Convergence")
    ax_soft.set_xlabel(xlabel)
    ax_soft.set_ylabel("Soft Penalty")
    ax_soft.grid(True, linestyle="--", alpha=0.35)
    ax_soft.legend()

    fig.suptitle("GA vs. MA Equal-Budget Convergence Comparison", fontweight="bold")
    fig.tight_layout()
    fig.savefig(path, dpi=dpi, bbox_inches="tight")
    plt.close(fig)
    return path


def export_comparison_bars(
    ga_result: OptimizationResult,
    ma_result: OptimizationResult,
    output_path: str | Path,
    *,
    dpi: int = 300,
) -> Path:
    """Export final quality and execution time comparison bar charts at 300 DPI."""
    path = Path(output_path)
    path.parent.mkdir(parents=True, exist_ok=True)

    labels = ["GA", "MA"]
    colors = [_GA_COLOR, _MA_COLOR]

    fig, axes = plt.subplots(1, 3, figsize=(12.0, 4.0), dpi=dpi)

    hard_vals = [
        ga_result.best_evaluation.hard_violations,
        ma_result.best_evaluation.hard_violations,
    ]
    soft_vals = [
        ga_result.best_evaluation.soft_penalty,
        ma_result.best_evaluation.soft_penalty,
    ]
    time_vals = [ga_result.elapsed_ms, ma_result.elapsed_ms]

    for ax, values, title, ylabel in [
        (axes[0], hard_vals, "Final Hard Violations", "Violations"),
        (axes[1], soft_vals, "Final Soft Penalty", "Penalty"),
        (axes[2], time_vals, "Execution Time", "Elapsed (ms)"),
    ]:
        bars = ax.bar(labels, values, color=colors, width=0.52)
        ax.set_title(title)
        ax.set_ylabel(ylabel)
        ax.grid(True, axis="y", linestyle="--", alpha=0.35)
        for bar, val in zip(bars, values):
            ax.text(
                bar.get_x() + bar.get_width() / 2.0,
                bar.get_height(),
                f"{val}",
                ha="center",
                va="bottom",
                fontsize=9,
            )

    fig.suptitle("GA vs. MA Summary Metrics", fontweight="bold")
    fig.tight_layout()
    fig.savefig(path, dpi=dpi, bbox_inches="tight")
    plt.close(fig)
    return path


def export_all_comparison_plots(
    ga_result: OptimizationResult,
    ma_result: OptimizationResult,
    output_dir: str | Path,
    *,
    prefix: str = "benchmark",
    dpi: int = 300,
) -> dict[str, Path]:
    """Generate convergence (by evaluations & generations) and comparison bar PNGs."""
    out_dir = Path(output_dir)
    out_dir.mkdir(parents=True, exist_ok=True)
    return {
        "convergence_evaluations": export_convergence_plot(
            ga_result,
            ma_result,
            out_dir / f"{prefix}_convergence_evals.png",
            x_axis="evaluations",
            dpi=dpi,
        ),
        "convergence_generations": export_convergence_plot(
            ga_result,
            ma_result,
            out_dir / f"{prefix}_convergence_gens.png",
            x_axis="generations",
            dpi=dpi,
        ),
        "comparison_bars": export_comparison_bars(
            ga_result,
            ma_result,
            out_dir / f"{prefix}_comparison_bars.png",
            dpi=dpi,
        ),
    }
