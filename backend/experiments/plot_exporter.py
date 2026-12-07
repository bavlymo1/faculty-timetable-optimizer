"""300 DPI Matplotlib plot exporter for academic reporting and benchmarks."""

from __future__ import annotations

import statistics
from collections.abc import Sequence
from pathlib import Path

import matplotlib

matplotlib.use("Agg")
import matplotlib.pyplot as plt

from app.core.models import OptimizationResult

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


def _mean_and_std(values: Sequence[float | int]) -> tuple[float, float]:
    mean_val = statistics.mean(values)
    std_val = statistics.stdev(values) if len(values) >= 2 else 0.0
    return float(mean_val), float(std_val)


def _checkpoint_grid(max_budget: int) -> list[int]:
    step = 100 if max_budget >= 1000 else max(10, (max_budget // 15) // 10 * 10 or 10)
    pts = {min(80, max_budget), max_budget}
    pts.update(range(step, max_budget + 1, step))
    return sorted(pts)


def _best_at_eval(result: OptimizationResult, budget_point: int) -> tuple[int, int]:
    """Return incumbent best-so-far (hard, soft) with carry-forward for early stops."""
    chosen = result.history[0]
    for rec in result.history:
        if rec.fitness_evaluations <= budget_point:
            chosen = rec
        else:
            break
    return chosen.hard_violations, chosen.soft_penalty


def _aggregate_curves(
    runs: Sequence[OptimizationResult],
    checkpoints: Sequence[int],
) -> tuple[list[int], list[float], list[float], list[float], list[float]]:
    start_e = max(r.history[0].fitness_evaluations for r in runs)
    xs = [e for e in checkpoints if e >= start_e]
    if not xs:
        xs = [start_e]
    elif xs[0] > start_e:
        xs = [start_e, *xs]

    h_means: list[float] = []
    h_stds: list[float] = []
    s_means: list[float] = []
    s_stds: list[float] = []
    for e in xs:
        pairs = [_best_at_eval(r, e) for r in runs]
        hm, hs = _mean_and_std([p[0] for p in pairs])
        sm, ss = _mean_and_std([p[1] for p in pairs])
        h_means.append(hm)
        h_stds.append(hs)
        s_means.append(sm)
        s_stds.append(ss)
    return xs, h_means, h_stds, s_means, s_stds


def export_benchmark_convergence_plot(
    runs_by_dataset: Sequence[
        tuple[str, Sequence[OptimizationResult], Sequence[OptimizationResult]]
    ],
    output_path: str | Path,
    *,
    max_budget: int = 15000,
    dpi: int = 300,
) -> Path:
    """Export 300 DPI multi-seed Hard Violations & Soft Penalty convergence curves."""
    path = Path(output_path)
    path.parent.mkdir(parents=True, exist_ok=True)
    checkpoints = _checkpoint_grid(max_budget)
    rows = len(runs_by_dataset)
    fig, axes = plt.subplots(
        rows,
        2,
        figsize=(12.5, 3.25 * rows),
        dpi=dpi,
        squeeze=False,
    )

    for row_idx, (label, ga_runs, ma_runs) in enumerate(runs_by_dataset):
        ax_hard, ax_soft = axes[row_idx]
        for algo_label, color, marker, runs in (
            ("GA (mean ± 1 SD)", _GA_COLOR, "o", ga_runs),
            ("MA (mean ± 1 SD)", _MA_COLOR, "s", ma_runs),
        ):
            xs, h_mean, h_std, s_mean, s_std = _aggregate_curves(runs, checkpoints)
            h_lo = [max(0.0, m - s) for m, s in zip(h_mean, h_std)]
            h_hi = [m + s for m, s in zip(h_mean, h_std)]
            s_lo = [max(0.0, m - s) for m, s in zip(s_mean, s_std)]
            s_hi = [m + s for m, s in zip(s_mean, s_std)]

            mark_every = max(1, len(xs) // 10)
            ax_hard.plot(
                xs,
                h_mean,
                label=algo_label,
                color=color,
                linewidth=2.0,
                marker=marker,
                markersize=3.5,
                markevery=mark_every,
            )
            ax_hard.fill_between(xs, h_lo, h_hi, color=color, alpha=0.14)

            ax_soft.plot(
                xs,
                s_mean,
                label=algo_label,
                color=color,
                linewidth=2.0,
                marker=marker,
                markersize=3.5,
                markevery=mark_every,
            )
            ax_soft.fill_between(xs, s_lo, s_hi, color=color, alpha=0.14)

        ax_hard.set_title(f"{label} — Hard Violations")
        ax_soft.set_title(f"{label} — Soft Penalty")
        ax_hard.set_ylabel("Hard Violations")
        ax_soft.set_ylabel("Soft Penalty")
        for ax in (ax_hard, ax_soft):
            ax.set_xlim(0, max_budget)
            ax.set_ylim(bottom=0)
            ax.grid(True, linestyle="--", alpha=0.35)
            if row_idx == rows - 1:
                ax.set_xlabel("Fitness Evaluations")
        if row_idx == 0:
            ax_hard.legend(loc="upper right", fontsize=8.5)
            ax_soft.legend(loc="upper right", fontsize=8.5)

    n_seeds = len(runs_by_dataset[0][1]) if runs_by_dataset else 0
    fig.suptitle(
        f"GA vs. MA Convergence Across Benchmarks (Mean ± 1 SD, n = {n_seeds} Seeds)",
        fontweight="bold",
        y=0.992,
    )
    fig.tight_layout(rect=[0.0, 0.0, 1.0, 0.97])
    fig.savefig(path, dpi=dpi, bbox_inches="tight")
    plt.close(fig)
    return path


def export_execution_time_plot(
    dataset_labels: Sequence[str],
    ga_means: Sequence[float],
    ga_stds: Sequence[float],
    ma_means: Sequence[float],
    ma_stds: Sequence[float],
    output_path: str | Path,
    *,
    dpi: int = 300,
) -> Path:
    """Export 300 DPI grouped bar chart of mean runtime ± 1 SD per dataset."""
    path = Path(output_path)
    path.parent.mkdir(parents=True, exist_ok=True)

    fig, ax = plt.subplots(figsize=(8.8, 4.9), dpi=dpi)
    indices = list(range(len(dataset_labels)))
    width = 0.36

    ga_bars = ax.bar(
        [i - width / 2 for i in indices],
        ga_means,
        width=width,
        yerr=ga_stds,
        capsize=4,
        color=_GA_COLOR,
        label="GA (mean ± 1 SD)",
        error_kw={"ecolor": "#1E293B", "elinewidth": 1.1},
    )
    ma_bars = ax.bar(
        [i + width / 2 for i in indices],
        ma_means,
        width=width,
        yerr=ma_stds,
        capsize=4,
        color=_MA_COLOR,
        label="MA (mean ± 1 SD)",
        error_kw={"ecolor": "#1E293B", "elinewidth": 1.1},
    )

    max_top = max(
        [m + s for m, s in zip(ga_means, ga_stds)]
        + [m + s for m, s in zip(ma_means, ma_stds)]
        + [1.0]
    )
    ax.set_ylim(0, max_top * 1.20)
    offset = max_top * 0.025
    for bars, stds in ((ga_bars, ga_stds), (ma_bars, ma_stds)):
        for bar, sd in zip(bars, stds):
            val = bar.get_height()
            label_txt = f"{val:.1f}" if val < 100 else f"{val:.0f}"
            ax.text(
                bar.get_x() + bar.get_width() / 2.0,
                val + sd + offset,
                label_txt,
                ha="center",
                va="bottom",
                fontsize=8.5,
            )

    ax.set_xticks(indices)
    ax.set_xticklabels(dataset_labels)
    ax.set_ylabel("Execution Time (ms)")
    ax.set_title("Execution Time Comparison by Dataset (Mean ± 1 SD)", fontweight="bold")
    ax.grid(True, axis="y", linestyle="--", alpha=0.35)
    ax.legend(loc="upper left")
    fig.tight_layout()
    fig.savefig(path, dpi=dpi, bbox_inches="tight")
    plt.close(fig)
    return path


def export_feasibility_rate_plot(
    dataset_labels: Sequence[str],
    ga_rates_pct: Sequence[float],
    ga_counts: Sequence[int],
    ma_rates_pct: Sequence[float],
    ma_counts: Sequence[int],
    total_seeds: int,
    output_path: str | Path,
    *,
    dpi: int = 300,
) -> Path:
    """Export 300 DPI grouped bar chart of feasibility success rate (Hard = 0)."""
    path = Path(output_path)
    path.parent.mkdir(parents=True, exist_ok=True)

    fig, ax = plt.subplots(figsize=(8.8, 4.9), dpi=dpi)
    indices = list(range(len(dataset_labels)))
    width = 0.36

    ga_bars = ax.bar(
        [i - width / 2 for i in indices],
        ga_rates_pct,
        width=width,
        color=_GA_COLOR,
        label="GA",
    )
    ma_bars = ax.bar(
        [i + width / 2 for i in indices],
        ma_rates_pct,
        width=width,
        color=_MA_COLOR,
        label="MA",
    )

    for bars, counts in ((ga_bars, ga_counts), (ma_bars, ma_counts)):
        for bar, cnt in zip(bars, counts):
            pct = bar.get_height()
            ax.text(
                bar.get_x() + bar.get_width() / 2.0,
                pct + 2.0,
                f"{pct:.0f}%\n({cnt}/{total_seeds})",
                ha="center",
                va="bottom",
                fontsize=8.5,
            )

    ax.set_xticks(indices)
    ax.set_xticklabels(dataset_labels)
    ax.set_ylim(0, 136)
    ax.set_yticks([0, 20, 40, 60, 80, 100])
    ax.set_ylabel("Feasibility Success Rate (%)")
    ax.set_title("Feasibility Success Rate by Dataset (Hard Violations = 0)", fontweight="bold")
    ax.grid(True, axis="y", linestyle="--", alpha=0.35)
    ax.legend(loc="upper right", ncol=2)
    fig.tight_layout()
    fig.savefig(path, dpi=dpi, bbox_inches="tight")
    plt.close(fig)
    return path
