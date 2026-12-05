"""Standard Genetic Algorithm optimizer using Strategy operators."""

from __future__ import annotations

import time
from collections.abc import Callable

from app.core.base_optimizer import (
    BaseOptimizer,
    EvaluatedIndividual,
    GenerationRecord,
    OptimizationResult,
    ProgressSnapshot,
    StopReason,
)
from app.core.operators import (
    CrossoverStrategy,
    MutationStrategy,
    RandomSlotRoomMutation,
    SelectionStrategy,
    TournamentSelection,
    UniformCrossover,
)
from app.domain import TimetableChromosome, TimetableProblem


class GeneticAlgorithm(BaseOptimizer):
    """Standard Genetic Algorithm with elitism and pluggable strategy operators."""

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
        seed: int = 42,
        selection: SelectionStrategy | None = None,
        crossover: CrossoverStrategy | None = None,
        mutation: MutationStrategy | None = None,
        should_cancel: Callable[[], bool] | None = None,
        on_progress: Callable[[ProgressSnapshot], None] | None = None,
    ) -> None:
        super().__init__(
            problem,
            population_size=population_size,
            max_generations=max_generations,
            evaluation_budget=evaluation_budget,
            seed=seed,
            should_cancel=should_cancel,
            on_progress=on_progress,
        )
        if type(elite_count) is not int or not (1 <= elite_count < population_size):
            raise ValueError(
                f"elite_count ({elite_count!r}) must be an integer in [1, {population_size - 1}]."
            )
        if type(tournament_size) is not int or not (2 <= tournament_size <= population_size):
            raise ValueError(
                f"tournament_size ({tournament_size!r}) must be an integer in [2, {population_size}]."
            )
        if not (0.0 <= crossover_rate <= 1.0):
            raise ValueError(
                f"crossover_rate must be between 0.0 and 1.0 (got {crossover_rate!r})."
            )
        if not (0.0 <= mutation_rate <= 1.0):
            raise ValueError(
                f"mutation_rate must be between 0.0 and 1.0 (got {mutation_rate!r})."
            )

        self.crossover_rate = float(crossover_rate)
        self.mutation_rate = float(mutation_rate)
        self.tournament_size = tournament_size
        self.elite_count = elite_count

        self.selection: SelectionStrategy = (
            selection if selection is not None else TournamentSelection(tournament_size)
        )
        self.crossover: CrossoverStrategy = (
            crossover if crossover is not None else UniformCrossover(self.crossover_rate)
        )
        self.mutation: MutationStrategy = (
            mutation if mutation is not None else RandomSlotRoomMutation(self.mutation_rate)
        )

    @property
    def algorithm_name(self) -> str:
        return "ga"

    def _post_generation_hook(
        self,
        population: list[EvaluatedIndividual],
        generation: int,
    ) -> list[EvaluatedIndividual]:
        """Template Method hook overridden by MemeticAlgorithm for local search."""
        return population

    def run(self) -> OptimizationResult:
        """Execute the evolutionary loop until optimal, budget, generations, or cancel."""
        self._reset_run_state()
        start_perf = time.perf_counter()
        history: list[GenerationRecord] = []

        # --- Generation 0: Initialization ---
        population: list[EvaluatedIndividual] = []
        cancelled = False

        for _ in range(self.population_size):
            if self._is_cancelled():
                cancelled = True
                break
            if self._remaining_budget() <= 0:
                break
            chrom = TimetableChromosome.random(self.problem, self.rng)
            ev = self._evaluate_candidate(chrom, include_details=False)
            population.append(EvaluatedIndividual(chromosome=chrom, evaluation=ev))
            if ev.is_optimal:
                # Continue or stop immediately? Check stop after finishing initial population or right away:
                # Stopping only after finishing gen 0 or immediately is both valid, but continuing gen 0
                # until population_size or stopping at gen 0 end keeps gen 0 history consistent.
                pass

        if not population:
            # Ensure at least one valid evaluated individual if cancelled before iteration 0.
            chrom = TimetableChromosome.random(self.problem, self.rng)
            ev = self._evaluate_candidate(chrom, include_details=False)
            population.append(EvaluatedIndividual(chromosome=chrom, evaluation=ev))

        population.sort(key=lambda ind: ind.fitness_tuple)
        if not cancelled and self._remaining_budget() > 0:
            population = self._post_generation_hook(population, 0)
            population.sort(key=lambda ind: ind.fitness_tuple)
            if self._is_cancelled():
                cancelled = True

        best = population[0]
        last_generation = 0
        history.append(self._make_generation_record(0, best, start_perf))
        self._emit_progress(0, best, history, start_perf)

        if cancelled:
            return self._build_result(
                best.chromosome, history, last_generation, StopReason.CANCELLED, start_perf
            )
        if best.evaluation.is_optimal:
            return self._build_result(
                best.chromosome, history, last_generation, StopReason.OPTIMAL, start_perf
            )
        if self._remaining_budget() <= 0:
            return self._build_result(
                best.chromosome,
                history,
                last_generation,
                StopReason.EVALUATION_BUDGET,
                start_perf,
            )

        # --- Generations 1..max_generations ---
        for gen in range(1, self.max_generations + 1):
            if self._is_cancelled():
                return self._build_result(
                    best.chromosome, history, last_generation, StopReason.CANCELLED, start_perf
                )
            if self._remaining_budget() <= 0:
                return self._build_result(
                    best.chromosome,
                    history,
                    last_generation,
                    StopReason.EVALUATION_BUDGET,
                    start_perf,
                )

            elites = [
                EvaluatedIndividual(
                    chromosome=ind.chromosome.clone(),
                    evaluation=ind.evaluation,
                )
                for ind in population[: self.elite_count]
            ]
            next_population: list[EvaluatedIndividual] = list(elites)

            budget_exhausted = False
            while len(next_population) < self.population_size:
                if self._is_cancelled():
                    cancelled = True
                    break
                if self._remaining_budget() <= 0:
                    budget_exhausted = True
                    break

                parent_a = self.selection.select(population, self.rng)
                parent_b = self.selection.select(population, self.rng)
                child_a, child_b = self.crossover.crossover(
                    parent_a.chromosome,
                    parent_b.chromosome,
                    self.rng,
                )

                mutated_a = self.mutation.mutate(
                    child_a,
                    self.problem,
                    self.rng,
                    clashing_indices=parent_a.evaluation.clashing_indices,
                )
                eval_a = self._evaluate_candidate(mutated_a, include_details=False)
                next_population.append(
                    EvaluatedIndividual(chromosome=mutated_a, evaluation=eval_a)
                )

                if len(next_population) >= self.population_size:
                    break
                if self._is_cancelled():
                    cancelled = True
                    break
                if self._remaining_budget() <= 0:
                    budget_exhausted = True
                    break

                mutated_b = self.mutation.mutate(
                    child_b,
                    self.problem,
                    self.rng,
                    clashing_indices=parent_b.evaluation.clashing_indices,
                )
                eval_b = self._evaluate_candidate(mutated_b, include_details=False)
                next_population.append(
                    EvaluatedIndividual(chromosome=mutated_b, evaluation=eval_b)
                )

            next_population.sort(key=lambda ind: ind.fitness_tuple)
            if not cancelled and not budget_exhausted and self._remaining_budget() > 0:
                next_population = self._post_generation_hook(next_population, gen)
                next_population.sort(key=lambda ind: ind.fitness_tuple)
                if self._is_cancelled():
                    cancelled = True

            population = next_population
            if population[0].fitness_tuple < best.fitness_tuple:
                best = population[0]

            last_generation = gen
            history.append(self._make_generation_record(gen, best, start_perf))
            self._emit_progress(gen, best, history, start_perf)

            if cancelled:
                return self._build_result(
                    best.chromosome,
                    history,
                    last_generation,
                    StopReason.CANCELLED,
                    start_perf,
                )
            if best.evaluation.is_optimal:
                return self._build_result(
                    best.chromosome,
                    history,
                    last_generation,
                    StopReason.OPTIMAL,
                    start_perf,
                )
            if budget_exhausted or self._remaining_budget() <= 0:
                return self._build_result(
                    best.chromosome,
                    history,
                    last_generation,
                    StopReason.EVALUATION_BUDGET,
                    start_perf,
                )

        return self._build_result(
            best.chromosome,
            history,
            last_generation,
            StopReason.MAX_GENERATIONS,
            start_perf,
        )
