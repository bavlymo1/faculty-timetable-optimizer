"""Two-Phase Local Search with incremental occupancy lookups for Memetic Algorithm."""

from __future__ import annotations

import random
from collections import defaultdict
from collections.abc import Callable
from dataclasses import dataclass

from app.domain import (
    ELECTIVE_OVERLAP_WEIGHT,
    STUDENT_GAP_WEIGHT,
    FitnessEvaluation,
    FitnessEvaluator,
    TimetableChromosome,
    TimetableProblem,
)


@dataclass(frozen=True, slots=True)
class LocalSearchOutcome:
    """Result of applying TwoPhaseLocalSearch to a single chromosome."""

    chromosome: TimetableChromosome
    evaluation: FitnessEvaluation
    evaluations_used: int
    improvements: int


def _day_gaps(slot_counts: dict[int, int]) -> int:
    """Compute idle slot gaps between first and last occupied slot on a single day."""
    min_slot: int | None = None
    max_slot: int | None = None
    occupied = 0
    for slot_idx, count in slot_counts.items():
        if count > 0:
            occupied += 1
            if min_slot is None or slot_idx < min_slot:
                min_slot = slot_idx
            if max_slot is None or slot_idx > max_slot:
                max_slot = slot_idx
    if occupied < 2 or min_slot is None or max_slot is None:
        return 0
    return (max_slot - min_slot + 1) - occupied


class _OccupancyState:
    """Incremental occupancy tables for fast O(1) move delta evaluation."""

    __slots__ = (
        "problem",
        "chromosome",
        "lecturer_counts",
        "room_counts",
        "group_counts",
        "slot_course_counts",
        "group_day_slot_counts",
        "hard_violations",
        "elective_overlaps",
        "student_gaps",
        "soft_penalty",
    )

    def __init__(
        self,
        problem: TimetableProblem,
        chromosome: TimetableChromosome,
        initial_eval: FitnessEvaluation,
    ) -> None:
        self.problem = problem
        self.chromosome = chromosome
        self.lecturer_counts: dict[tuple[int, int, str], int] = defaultdict(int)
        self.room_counts: dict[tuple[int, int, int], int] = defaultdict(int)
        self.group_counts: dict[tuple[int, int, str], int] = defaultdict(int)
        self.slot_course_counts: dict[tuple[int, int, str], int] = defaultdict(int)
        self.group_day_slot_counts: dict[tuple[str, int], dict[int, int]] = defaultdict(
            lambda: defaultdict(int)
        )

        for session, (day_idx, slot_idx, room_idx) in zip(
            problem.sessions, chromosome.genes
        ):
            self.lecturer_counts[(day_idx, slot_idx, session.lecturer_id)] += 1
            self.room_counts[(day_idx, slot_idx, room_idx)] += 1
            self.slot_course_counts[(day_idx, slot_idx, session.course_id)] += 1
            for group_id in session.group_ids:
                self.group_counts[(day_idx, slot_idx, group_id)] += 1
                self.group_day_slot_counts[(group_id, day_idx)][slot_idx] += 1

        self.hard_violations = initial_eval.hard_violations
        self.elective_overlaps = initial_eval.breakdown.elective_overlaps
        self.student_gaps = initial_eval.breakdown.student_gaps
        self.soft_penalty = initial_eval.soft_penalty

    def clashing_gene_indices(self) -> list[int]:
        """Return indices of genes currently involved in at least one hard clash."""
        clashing: list[int] = []
        for idx, (session, (day_idx, slot_idx, room_idx)) in enumerate(
            zip(self.problem.sessions, self.chromosome.genes)
        ):
            if self.lecturer_counts.get((day_idx, slot_idx, session.lecturer_id), 0) > 1:
                clashing.append(idx)
                continue
            if self.room_counts.get((day_idx, slot_idx, room_idx), 0) > 1:
                clashing.append(idx)
                continue
            for group_id in session.group_ids:
                if self.group_counts.get((day_idx, slot_idx, group_id), 0) > 1:
                    clashing.append(idx)
                    break
        return clashing

    def soft_issue_gene_indices(self) -> list[int]:
        """Return indices of genes contributing to elective overlaps or student daily gaps."""
        gapped_group_days: set[tuple[str, int]] = {
            key
            for key, slot_map in self.group_day_slot_counts.items()
            if _day_gaps(slot_map) > 0
        }
        elective_partners = self.problem.elective_partners
        soft_indices: list[int] = []

        for idx, (session, (day_idx, slot_idx, _)) in enumerate(
            zip(self.problem.sessions, self.chromosome.genes)
        ):
            has_overlap = False
            for partner in elective_partners[session.course_id]:
                if self.slot_course_counts.get((day_idx, slot_idx, partner), 0) > 0:
                    has_overlap = True
                    break
            if has_overlap:
                soft_indices.append(idx)
                continue
            for group_id in session.group_ids:
                if (group_id, day_idx) in gapped_group_days:
                    soft_indices.append(idx)
                    break
        return soft_indices

    def delta_move(
        self,
        gene_idx: int,
        new_day: int,
        new_slot: int,
        new_room: int,
    ) -> tuple[int, int, int, int]:
        """Compute exact (delta_hard, delta_elective, delta_gaps, delta_soft) incrementally."""
        old_day, old_slot, old_room = self.chromosome.genes[gene_idx]
        if old_day == new_day and old_slot == new_slot and old_room == new_room:
            return (0, 0, 0, 0)

        left_room = self.room_counts.get((old_day, old_slot, old_room), 0)
        entered_room = self.room_counts.get((new_day, new_slot, new_room), 0)
        delta_hard = (-1 if left_room >= 2 else 0) + (1 if entered_room >= 1 else 0)

        if old_day == new_day and old_slot == new_slot:
            return (delta_hard, 0, 0, 0)

        session = self.problem.sessions[gene_idx]

        left_lec = self.lecturer_counts.get((old_day, old_slot, session.lecturer_id), 0)
        entered_lec = self.lecturer_counts.get((new_day, new_slot, session.lecturer_id), 0)
        delta_hard += (-1 if left_lec >= 2 else 0) + (1 if entered_lec >= 1 else 0)

        for group_id in session.group_ids:
            left_grp = self.group_counts.get((old_day, old_slot, group_id), 0)
            entered_grp = self.group_counts.get((new_day, new_slot, group_id), 0)
            delta_hard += (-1 if left_grp >= 2 else 0) + (1 if entered_grp >= 1 else 0)

        delta_elective = 0
        for partner in self.problem.elective_partners[session.course_id]:
            delta_elective -= self.slot_course_counts.get((old_day, old_slot, partner), 0)
            delta_elective += self.slot_course_counts.get((new_day, new_slot, partner), 0)

        delta_gaps = 0
        for group_id in session.group_ids:
            if old_day == new_day:
                day_map = self.group_day_slot_counts.get((group_id, old_day), {})
                before = _day_gaps(day_map)
                sim_map = dict(day_map)
                sim_map[old_slot] = sim_map.get(old_slot, 0) - 1
                sim_map[new_slot] = sim_map.get(new_slot, 0) + 1
                after = _day_gaps(sim_map)
                delta_gaps += after - before
            else:
                old_map = self.group_day_slot_counts.get((group_id, old_day), {})
                before_old = _day_gaps(old_map)
                sim_old = dict(old_map)
                sim_old[old_slot] = sim_old.get(old_slot, 0) - 1
                after_old = _day_gaps(sim_old)

                new_map = self.group_day_slot_counts.get((group_id, new_day), {})
                before_new = _day_gaps(new_map)
                sim_new = dict(new_map)
                sim_new[new_slot] = sim_new.get(new_slot, 0) + 1
                after_new = _day_gaps(sim_new)

                delta_gaps += (after_old - before_old) + (after_new - before_new)

        delta_soft = (
            ELECTIVE_OVERLAP_WEIGHT * delta_elective + STUDENT_GAP_WEIGHT * delta_gaps
        )
        return (delta_hard, delta_elective, delta_gaps, delta_soft)

    def apply_move(
        self,
        gene_idx: int,
        new_day: int,
        new_slot: int,
        new_room: int,
        delta_hard: int,
        delta_elective: int,
        delta_gaps: int,
    ) -> None:
        """Commit a move and update occupancy maps and running penalties in O(1)."""
        old_day, old_slot, old_room = self.chromosome.genes[gene_idx]
        session = self.problem.sessions[gene_idx]

        self.room_counts[(old_day, old_slot, old_room)] -= 1
        self.room_counts[(new_day, new_slot, new_room)] += 1

        if old_day != new_day or old_slot != new_slot:
            self.lecturer_counts[(old_day, old_slot, session.lecturer_id)] -= 1
            self.lecturer_counts[(new_day, new_slot, session.lecturer_id)] += 1

            self.slot_course_counts[(old_day, old_slot, session.course_id)] -= 1
            self.slot_course_counts[(new_day, new_slot, session.course_id)] += 1

            for group_id in session.group_ids:
                self.group_counts[(old_day, old_slot, group_id)] -= 1
                self.group_counts[(new_day, new_slot, group_id)] += 1

                self.group_day_slot_counts[(group_id, old_day)][old_slot] -= 1
                self.group_day_slot_counts[(group_id, new_day)][new_slot] += 1

        self.chromosome.genes[gene_idx] = (new_day, new_slot, new_room)
        self.hard_violations += delta_hard
        self.elective_overlaps += delta_elective
        self.student_gaps += delta_gaps
        self.soft_penalty = (
            ELECTIVE_OVERLAP_WEIGHT * self.elective_overlaps
            + STUDENT_GAP_WEIGHT * self.student_gaps
        )


class TwoPhaseLocalSearch:
    """Two-Phase Local Search: Phase 1 Conflict Repair + Phase 2 Soft Hill-Climbing."""

    def __init__(
        self,
        local_search_steps: int = 15,
        candidate_probes: int = 12,
    ) -> None:
        if type(local_search_steps) is not int or not (1 <= local_search_steps <= 100):
            raise ValueError(
                f"local_search_steps must be an integer in [1, 100] (got {local_search_steps!r})."
            )
        if type(candidate_probes) is not int or candidate_probes < 1:
            raise ValueError(
                f"candidate_probes must be an integer >= 1 (got {candidate_probes!r})."
            )
        self.local_search_steps = local_search_steps
        self.candidate_probes = candidate_probes

    def improve(
        self,
        *,
        problem: TimetableProblem,
        chromosome: TimetableChromosome,
        evaluation: FitnessEvaluation,
        evaluator: FitnessEvaluator,
        rng: random.Random,
        max_evaluations: int,
        should_cancel: Callable[[], bool] | None = None,
    ) -> LocalSearchOutcome:
        """Apply bounded two-phase local search using isolated rng and budget cap."""
        working = chromosome.clone()
        if max_evaluations <= 0 or evaluation.is_optimal:
            return LocalSearchOutcome(
                chromosome=working,
                evaluation=evaluation,
                evaluations_used=0,
                improvements=0,
            )

        state = _OccupancyState(problem, working, evaluation)
        num_days = problem.num_days
        slots_per_day = problem.slots_per_day
        num_rooms = problem.num_rooms
        total_positions = num_days * slots_per_day * num_rooms
        if total_positions <= 1:
            return LocalSearchOutcome(
                chromosome=working,
                evaluation=evaluation,
                evaluations_used=0,
                improvements=0,
            )

        steps_used = 0
        evals_used = 0
        improvements = 0

        def cancelled() -> bool:
            return should_cancel is not None and bool(should_cancel())

        # --- Phase 1: Conflict-Guided Repair (Hard(X) > 0) ---
        while (
            state.hard_violations > 0
            and steps_used < self.local_search_steps
            and evals_used < max_evaluations
            and not cancelled()
        ):
            clashing = state.clashing_gene_indices()
            if not clashing:
                break
            gene_idx = clashing[rng.randrange(len(clashing))]
            old_gene = working.genes[gene_idx]
            probes = min(self.candidate_probes, max_evaluations - evals_used)

            for _ in range(probes):
                if cancelled() or evals_used >= max_evaluations:
                    break
                new_day = rng.randrange(num_days)
                new_slot = rng.randrange(slots_per_day)
                new_room = rng.randrange(num_rooms)
                if (new_day, new_slot, new_room) == old_gene:
                    continue

                evals_used += 1
                delta_hard, delta_elective, delta_gaps, _ = state.delta_move(
                    gene_idx, new_day, new_slot, new_room
                )
                if delta_hard < 0:
                    state.apply_move(
                        gene_idx,
                        new_day,
                        new_slot,
                        new_room,
                        delta_hard,
                        delta_elective,
                        delta_gaps,
                    )
                    improvements += 1
                    break

            steps_used += 1

        # --- Phase 2: Elite Soft-Constraint Hill-Climbing (Hard(X) == 0) ---
        while (
            state.hard_violations == 0
            and state.soft_penalty > 0
            and steps_used < self.local_search_steps
            and evals_used < max_evaluations
            and not cancelled()
        ):
            soft_genes = state.soft_issue_gene_indices()
            if not soft_genes:
                break
            gene_idx = soft_genes[rng.randrange(len(soft_genes))]
            old_gene = working.genes[gene_idx]
            probes = min(self.candidate_probes, max_evaluations - evals_used)

            for _ in range(probes):
                if cancelled() or evals_used >= max_evaluations:
                    break
                new_day = rng.randrange(num_days)
                new_slot = rng.randrange(slots_per_day)
                new_room = rng.randrange(num_rooms)
                if (new_day, new_slot, new_room) == old_gene:
                    continue

                evals_used += 1
                delta_hard, delta_elective, delta_gaps, delta_soft = state.delta_move(
                    gene_idx, new_day, new_slot, new_room
                )
                if delta_hard == 0 and delta_soft < 0:
                    state.apply_move(
                        gene_idx,
                        new_day,
                        new_slot,
                        new_room,
                        delta_hard,
                        delta_elective,
                        delta_gaps,
                    )
                    improvements += 1
                    break

            steps_used += 1

        final_eval = (
            evaluator.evaluate(working, include_details=False)
            if improvements > 0
            else evaluation
        )
        return LocalSearchOutcome(
            chromosome=working,
            evaluation=final_eval,
            evaluations_used=evals_used,
            improvements=improvements,
        )
