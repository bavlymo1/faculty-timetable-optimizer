"""Memetic Algorithm entry point (GA + Two-Phase Local Search on elites)."""

from __future__ import annotations

import random
from collections.abc import Callable

from app.core.evolution import run_evolution
from app.core.local_search import two_phase_local_search
from app.core.models import (
    EvaluatedIndividual,
    EvolutionConfig,
    OptimizationResult,
    ProgressSnapshot,
)
from app.domain.fitness import FitnessEvaluator
from app.domain.problem import TimetableProblem


def run_ma(
    problem: TimetableProblem,
    config: EvolutionConfig | None = None,
    *,
    should_cancel: Callable[[], bool] | None = None,
    on_progress: Callable[[ProgressSnapshot], None] | None = None,
) -> OptimizationResult:
    """Run the deterministic Memetic Algorithm over a TimetableProblem."""
    cfg = config if config is not None else EvolutionConfig()

    def refine_elites(
        population: list[EvaluatedIndividual],
        generation: int,
        rng: random.Random,
        evaluator: FitnessEvaluator,
        remaining_budget: int,
    ) -> tuple[list[EvaluatedIndividual], int]:
        if (
            not population
            or cfg.ls_elite_ratio <= 0.0
            or remaining_budget <= 0
            or (should_cancel is not None and bool(should_cancel()))
        ):
            return population, 0

        elite_ls_count = max(
            1,
            min(len(population), int(round(len(population) * cfg.ls_elite_ratio))),
        )
        evals_used = 0
        for idx in range(elite_ls_count):
            if (should_cancel is not None and bool(should_cancel())) or evals_used >= remaining_budget:
                break
            individual = population[idx]
            if individual.evaluation.is_optimal:
                break
            outcome = two_phase_local_search(
                problem=problem,
                chromosome=individual.chromosome,
                evaluation=individual.evaluation,
                evaluator=evaluator,
                rng=rng,
                max_evaluations=remaining_budget - evals_used,
                local_search_steps=cfg.local_search_steps,
                should_cancel=should_cancel,
            )
            evals_used += outcome.evaluations_used
            if outcome.improvements > 0:
                population[idx] = EvaluatedIndividual(
                    chromosome=outcome.chromosome,
                    evaluation=outcome.evaluation,
                )
                if outcome.evaluation.is_optimal:
                    break
        return population, evals_used

    return run_evolution(
        problem,
        cfg,
        algorithm="ma",
        refine_population=refine_elites,
        should_cancel=should_cancel,
        on_progress=on_progress,
    )
