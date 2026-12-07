"""Procedural evolutionary loop shared by GA and MA."""

from __future__ import annotations

import random
import time
from collections.abc import Callable

from app.core.models import (
    EvaluatedIndividual,
    EvolutionConfig,
    GenerationRecord,
    OptimizationResult,
    ProgressSnapshot,
    StopReason,
)
from app.core.operators import mutate, tournament_selection, uniform_crossover
from app.domain.chromosome import TimetableChromosome
from app.domain.fitness import FitnessEvaluation, FitnessEvaluator
from app.domain.problem import TimetableProblem

RefineHook = Callable[
    [list[EvaluatedIndividual], int, random.Random, FitnessEvaluator, int],
    tuple[list[EvaluatedIndividual], int],
]


def _elapsed_ms(start_perf: float) -> int:
    return max(0, int((time.perf_counter() - start_perf) * 1000))


def run_evolution(
    problem: TimetableProblem,
    config: EvolutionConfig | None = None,
    *,
    algorithm: str,
    refine_population: RefineHook | None = None,
    should_cancel: Callable[[], bool] | None = None,
    on_progress: Callable[[ProgressSnapshot], None] | None = None,
) -> OptimizationResult:
    """Execute deterministic, budget-bounded evolutionary optimization."""
    cfg = config if config is not None else EvolutionConfig()
    rng = random.Random(cfg.seed)
    evaluator = FitnessEvaluator(problem)
    start_perf = time.perf_counter()
    evaluations_used = 0
    history: list[GenerationRecord] = []

    def is_cancelled() -> bool:
        return should_cancel is not None and bool(should_cancel())

    def remaining_budget() -> int:
        return max(0, cfg.evaluation_budget - evaluations_used)

    def evaluate_candidate(chromosome: TimetableChromosome) -> FitnessEvaluation:
        nonlocal evaluations_used
        evaluations_used += 1
        return evaluator.evaluate(
            chromosome, include_details=False, check_bounds=False
        )

    def record_and_emit(generation: int, best: EvaluatedIndividual) -> None:
        elapsed = _elapsed_ms(start_perf)
        ev = best.evaluation
        history.append(
            GenerationRecord(
                generation=generation,
                fitness_evaluations=evaluations_used,
                hard_violations=ev.hard_violations,
                soft_penalty=ev.soft_penalty,
                elapsed_ms=elapsed,
            )
        )
        if on_progress is not None:
            on_progress(
                ProgressSnapshot(
                    algorithm=algorithm,
                    generation=generation,
                    max_generations=cfg.max_generations,
                    fitness_evaluations=evaluations_used,
                    evaluation_budget=cfg.evaluation_budget,
                    hard_violations=ev.hard_violations,
                    soft_penalty=ev.soft_penalty,
                    elapsed_ms=elapsed,
                    history=tuple(history),
                )
            )

    def build_result(
        best_chromosome: TimetableChromosome,
        generations: int,
        stop_reason: StopReason,
    ) -> OptimizationResult:
        final_chromosome = best_chromosome.clone()
        final_eval = evaluator.evaluate(final_chromosome, include_details=True)
        assignments = tuple(final_chromosome.decode(problem))
        return OptimizationResult(
            algorithm=algorithm,
            best_chromosome=final_chromosome,
            best_evaluation=final_eval,
            assignments=assignments,
            history=tuple(history),
            elapsed_ms=_elapsed_ms(start_perf),
            generations=generations,
            fitness_evaluations=evaluations_used,
            seed=cfg.seed,
            stop_reason=stop_reason,
        )

    def terminal_reason(
        best: EvaluatedIndividual,
        *,
        cancelled: bool,
        budget_exhausted: bool = False,
    ) -> StopReason | None:
        if cancelled:
            return StopReason.CANCELLED
        if best.evaluation.is_optimal:
            return StopReason.OPTIMAL
        if budget_exhausted or remaining_budget() <= 0:
            return StopReason.EVALUATION_BUDGET
        return None

    # --- Generation 0: Initialization ---
    population: list[EvaluatedIndividual] = []
    cancelled = False

    for _ in range(cfg.population_size):
        if is_cancelled():
            cancelled = True
            break
        if remaining_budget() <= 0:
            break
        chrom = TimetableChromosome.random(problem, rng)
        ev = evaluate_candidate(chrom)
        population.append(EvaluatedIndividual(chromosome=chrom, evaluation=ev))

    if not population:
        # Preserve a valid evaluated candidate if cancelled before the first evaluation.
        chrom = TimetableChromosome.random(problem, rng)
        ev = evaluate_candidate(chrom)
        population.append(EvaluatedIndividual(chromosome=chrom, evaluation=ev))

    population.sort(key=lambda ind: ind.fitness_tuple)
    if not cancelled and remaining_budget() > 0 and refine_population is not None:
        population, extra_evals = refine_population(
            population, 0, rng, evaluator, remaining_budget()
        )
        evaluations_used += extra_evals
        population.sort(key=lambda ind: ind.fitness_tuple)
        if is_cancelled():
            cancelled = True

    best = population[0]
    last_generation = 0
    record_and_emit(0, best)

    stop_reason = terminal_reason(best, cancelled=cancelled)
    if stop_reason is not None:
        return build_result(best.chromosome, last_generation, stop_reason)

    # --- Generations 1..max_generations ---
    for gen in range(1, cfg.max_generations + 1):
        if is_cancelled():
            return build_result(best.chromosome, last_generation, StopReason.CANCELLED)
        if remaining_budget() <= 0:
            return build_result(
                best.chromosome, last_generation, StopReason.EVALUATION_BUDGET
            )

        next_population = [
            EvaluatedIndividual(
                chromosome=ind.chromosome.clone(),
                evaluation=ind.evaluation,
            )
            for ind in population[: cfg.elite_count]
        ]

        budget_exhausted = False
        while len(next_population) < cfg.population_size:
            if is_cancelled():
                cancelled = True
                break
            if remaining_budget() <= 0:
                budget_exhausted = True
                break

            parent_a = tournament_selection(population, cfg.tournament_size, rng)
            parent_b = tournament_selection(population, cfg.tournament_size, rng)
            child_a, child_b = uniform_crossover(
                parent_a.chromosome,
                parent_b.chromosome,
                cfg.crossover_rate,
                rng,
            )

            for idx_in_pair, child in enumerate((child_a, child_b)):
                if idx_in_pair == 1:
                    if len(next_population) >= cfg.population_size:
                        break
                    if is_cancelled():
                        cancelled = True
                        break
                    if remaining_budget() <= 0:
                        budget_exhausted = True
                        break
                mutated = mutate(child, problem, cfg.mutation_rate, rng)
                ev = evaluate_candidate(mutated)
                next_population.append(
                    EvaluatedIndividual(chromosome=mutated, evaluation=ev)
                )

            if cancelled or budget_exhausted:
                break

        if len(next_population) == cfg.elite_count and (cancelled or budget_exhausted):
            return build_result(
                best.chromosome,
                last_generation,
                StopReason.CANCELLED if cancelled else StopReason.EVALUATION_BUDGET,
            )

        next_population.sort(key=lambda ind: ind.fitness_tuple)
        if (
            not cancelled
            and not budget_exhausted
            and remaining_budget() > 0
            and refine_population is not None
        ):
            next_population, extra_evals = refine_population(
                next_population, gen, rng, evaluator, remaining_budget()
            )
            evaluations_used += extra_evals
            next_population.sort(key=lambda ind: ind.fitness_tuple)
            if is_cancelled():
                cancelled = True

        population = next_population
        if population[0].fitness_tuple < best.fitness_tuple:
            best = population[0]

        last_generation = gen
        record_and_emit(gen, best)

        stop_reason = terminal_reason(
            best, cancelled=cancelled, budget_exhausted=budget_exhausted
        )
        if stop_reason is not None:
            return build_result(best.chromosome, last_generation, stop_reason)

    return build_result(best.chromosome, last_generation, StopReason.MAX_GENERATIONS)
