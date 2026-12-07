"""Standard Genetic Algorithm entry point."""

from __future__ import annotations

from collections.abc import Callable

from app.core.evolution import run_evolution
from app.core.models import EvolutionConfig, OptimizationResult, ProgressSnapshot
from app.domain.problem import TimetableProblem


def run_ga(
    problem: TimetableProblem,
    config: EvolutionConfig | None = None,
    *,
    should_cancel: Callable[[], bool] | None = None,
    on_progress: Callable[[ProgressSnapshot], None] | None = None,
) -> OptimizationResult:
    """Run the deterministic Genetic Algorithm over a TimetableProblem."""
    return run_evolution(
        problem,
        config,
        algorithm="ga",
        should_cancel=should_cancel,
        on_progress=on_progress,
    )
