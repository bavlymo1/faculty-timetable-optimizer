"""Memetic Algorithm (GA + Two-Phase Local Search on elite individuals)."""

from __future__ import annotations

from collections.abc import Callable

from app.core.base_optimizer import EvaluatedIndividual, ProgressSnapshot
from app.core.genetic_algorithm import GeneticAlgorithm
from app.core.local_search import TwoPhaseLocalSearch
from app.core.operators import CrossoverStrategy, MutationStrategy, SelectionStrategy
from app.domain import TimetableProblem


class MemeticAlgorithm(GeneticAlgorithm):
    """Hybrid Memetic Algorithm applying TwoPhaseLocalSearch to top elites each generation."""

    def __init__(
        self,
        problem: TimetableProblem,
        *,
        population_size: int = 80,
        max_generations: int = 200,
        evaluation_budget: int = 15000,
        crossover_rate: float = 0.85,
        mutation_rate: float = 0.10,
        tournament_size: int = 3,
        elite_count: int = 2,
        ls_elite_ratio: float = 0.15,
        local_search_steps: int = 15,
        seed: int = 42,
        selection: SelectionStrategy | None = None,
        crossover: CrossoverStrategy | None = None,
        mutation: MutationStrategy | None = None,
        local_search: TwoPhaseLocalSearch | None = None,
        should_cancel: Callable[[], bool] | None = None,
        on_progress: Callable[[ProgressSnapshot], None] | None = None,
    ) -> None:
        super().__init__(
            problem,
            population_size=population_size,
            max_generations=max_generations,
            evaluation_budget=evaluation_budget,
            crossover_rate=crossover_rate,
            mutation_rate=mutation_rate,
            tournament_size=tournament_size,
            elite_count=elite_count,
            seed=seed,
            selection=selection,
            crossover=crossover,
            mutation=mutation,
            should_cancel=should_cancel,
            on_progress=on_progress,
        )
        if not (0.0 <= ls_elite_ratio <= 1.0):
            raise ValueError(
                f"ls_elite_ratio must be between 0.0 and 1.0 (got {ls_elite_ratio!r})."
            )
        if type(local_search_steps) is not int or not (1 <= local_search_steps <= 100):
            raise ValueError(
                f"local_search_steps must be an integer in [1, 100] (got {local_search_steps!r})."
            )

        self.ls_elite_ratio = float(ls_elite_ratio)
        self.local_search_steps = local_search_steps
        self.local_search: TwoPhaseLocalSearch = (
            local_search
            if local_search is not None
            else TwoPhaseLocalSearch(local_search_steps=local_search_steps)
        )

    @property
    def algorithm_name(self) -> str:
        return "ma"

    def _post_generation_hook(
        self,
        population: list[EvaluatedIndividual],
        generation: int,
    ) -> list[EvaluatedIndividual]:
        """Apply TwoPhaseLocalSearch to the top ls_elite_ratio individuals within budget."""
        if (
            not population
            or self.ls_elite_ratio <= 0.0
            or self._remaining_budget() <= 0
            or self._is_cancelled()
        ):
            return population

        elite_ls_count = max(
            1,
            min(len(population), int(round(len(population) * self.ls_elite_ratio))),
        )
        for idx in range(elite_ls_count):
            if self._is_cancelled() or self._remaining_budget() <= 0:
                break
            individual = population[idx]
            if individual.evaluation.is_optimal:
                break
            outcome = self.local_search.improve(
                problem=self.problem,
                chromosome=individual.chromosome,
                evaluation=individual.evaluation,
                evaluator=self.evaluator,
                rng=self.rng,
                max_evaluations=self._remaining_budget(),
                should_cancel=self.should_cancel,
            )
            self._evaluations_used += outcome.evaluations_used
            if outcome.improvements > 0:
                population[idx] = EvaluatedIndividual(
                    chromosome=outcome.chromosome,
                    evaluation=outcome.evaluation,
                )
                if outcome.evaluation.is_optimal:
                    break
        return population
