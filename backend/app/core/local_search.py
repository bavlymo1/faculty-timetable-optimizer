"""Procedural Two-Phase Local Search using FitnessEvaluator as single source of truth."""

from __future__ import annotations

import random
from collections.abc import Callable
from dataclasses import dataclass

from app.domain.chromosome import TimetableChromosome
from app.domain.fitness import FitnessEvaluation, FitnessEvaluator
from app.domain.problem import TimetableProblem


@dataclass(frozen=True, slots=True)
class LocalSearchOutcome:
    """Result of applying two-phase local search to a single chromosome."""

    chromosome: TimetableChromosome
    evaluation: FitnessEvaluation
    evaluations_used: int
    improvements: int


def two_phase_local_search(
    *,
    problem: TimetableProblem,
    chromosome: TimetableChromosome,
    evaluation: FitnessEvaluation,
    evaluator: FitnessEvaluator,
    rng: random.Random,
    max_evaluations: int,
    local_search_steps: int = 10,
    candidate_probes: int = 12,
    should_cancel: Callable[[], bool] | None = None,
) -> LocalSearchOutcome:
    """Apply conflict-guided repair (Phase 1) then feasible soft hill-climbing (Phase 2)."""
    if type(local_search_steps) is not int or not (1 <= local_search_steps <= 100):
        raise ValueError(
            f"local_search_steps must be an integer in [1, 100] (got {local_search_steps!r})."
        )
    if type(candidate_probes) is not int or candidate_probes < 1:
        raise ValueError(
            f"candidate_probes must be an integer >= 1 (got {candidate_probes!r})."
        )

    working = chromosome.clone()
    num_days = problem.num_days
    slots_per_day = problem.slots_per_day
    num_rooms = problem.num_rooms
    total_positions = num_days * slots_per_day * num_rooms

    if max_evaluations <= 0 or evaluation.is_optimal or total_positions <= 1:
        return LocalSearchOutcome(
            chromosome=working,
            evaluation=evaluation,
            evaluations_used=0,
            improvements=0,
        )

    current_eval = evaluation
    steps_used = 0
    evals_used = 0
    improvements = 0

    def cancelled() -> bool:
        return should_cancel is not None and bool(should_cancel())

    # --- Phase 1: Conflict-Guided Repair (Hard(X) > 0) ---
    while (
        current_eval.hard_violations > 0
        and steps_used < local_search_steps
        and evals_used < max_evaluations
        and not cancelled()
    ):
        clashing = sorted(current_eval.clashing_indices)
        if not clashing:
            break
        gene_idx = clashing[rng.randrange(len(clashing))]
        old_gene = working.genes[gene_idx]
        probes = min(candidate_probes, max_evaluations - evals_used)

        for _ in range(probes):
            if cancelled() or evals_used >= max_evaluations:
                break
            candidate_gene = (
                rng.randrange(num_days),
                rng.randrange(slots_per_day),
                rng.randrange(num_rooms),
            )
            if candidate_gene == old_gene:
                continue

            working.genes[gene_idx] = candidate_gene
            evals_used += 1
            cand_eval = evaluator.evaluate(
                working, include_details=False, check_bounds=False
            )
            if cand_eval.hard_violations < current_eval.hard_violations:
                current_eval = cand_eval
                improvements += 1
                break
            working.genes[gene_idx] = old_gene

        steps_used += 1

    # --- Phase 2: Elite Soft-Constraint Hill-Climbing (Hard(X) == 0) ---
    while (
        current_eval.hard_violations == 0
        and current_eval.soft_penalty > 0
        and steps_used < local_search_steps
        and evals_used < max_evaluations
        and not cancelled()
    ):
        soft_genes = sorted(current_eval.soft_issue_indices)
        if not soft_genes:
            break
        gene_idx = soft_genes[rng.randrange(len(soft_genes))]
        old_gene = working.genes[gene_idx]
        probes = min(candidate_probes, max_evaluations - evals_used)

        for _ in range(probes):
            if cancelled() or evals_used >= max_evaluations:
                break
            candidate_gene = (
                rng.randrange(num_days),
                rng.randrange(slots_per_day),
                rng.randrange(num_rooms),
            )
            if candidate_gene == old_gene:
                continue

            working.genes[gene_idx] = candidate_gene
            evals_used += 1
            cand_eval = evaluator.evaluate(
                working, include_details=False, check_bounds=False
            )
            if cand_eval.hard_violations == 0 and cand_eval.soft_penalty < current_eval.soft_penalty:
                current_eval = cand_eval
                improvements += 1
                break
            working.genes[gene_idx] = old_gene

        steps_used += 1

    return LocalSearchOutcome(
        chromosome=working,
        evaluation=current_eval,
        evaluations_used=evals_used,
        improvements=improvements,
    )
