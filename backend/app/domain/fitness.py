"""Pure Python lexicographic and scalar fitness evaluator."""

from __future__ import annotations

from collections import defaultdict
from dataclasses import dataclass
from enum import Enum
from typing import Any

from .chromosome import TimetableChromosome
from .problem import TimetableProblem

HARD_PENALTY_WEIGHT: int = 100
ELECTIVE_OVERLAP_WEIGHT: int = 5
STUDENT_GAP_WEIGHT: int = 1


class ConstraintKind(str, Enum):
    """Constraint violation categories aligned 1:1 with OpenAPI ConstraintKind."""

    LECTURER_CONFLICT = "lecturer_conflict"
    ROOM_CONFLICT = "room_conflict"
    GROUP_CONFLICT = "group_conflict"
    ELECTIVE_OVERLAP = "elective_overlap"
    STUDENT_GAP = "student_gap"

    @property
    def is_hard(self) -> bool:
        return self in (
            ConstraintKind.LECTURER_CONFLICT,
            ConstraintKind.ROOM_CONFLICT,
            ConstraintKind.GROUP_CONFLICT,
        )


_KIND_SORT_ORDER: dict[ConstraintKind, int] = {
    ConstraintKind.LECTURER_CONFLICT: 0,
    ConstraintKind.ROOM_CONFLICT: 1,
    ConstraintKind.GROUP_CONFLICT: 2,
    ConstraintKind.ELECTIVE_OVERLAP: 3,
    ConstraintKind.STUDENT_GAP: 4,
}


@dataclass(frozen=True, slots=True)
class ConstraintBreakdown:
    """Counts of individual hard and soft constraint violations."""

    lecturer_conflicts: int
    room_conflicts: int
    group_conflicts: int
    elective_overlaps: int
    student_gaps: int

    @property
    def hard_violations(self) -> int:
        return self.lecturer_conflicts + self.room_conflicts + self.group_conflicts

    @property
    def soft_penalty(self) -> int:
        return (
            ELECTIVE_OVERLAP_WEIGHT * self.elective_overlaps
            + STUDENT_GAP_WEIGHT * self.student_gaps
        )

    def to_dict(self) -> dict[str, int]:
        """Serialize to OpenAPI Breakdown schema."""
        return {
            "lecturer_conflicts": self.lecturer_conflicts,
            "room_conflicts": self.room_conflicts,
            "group_conflicts": self.group_conflicts,
            "elective_overlaps": self.elective_overlaps,
            "student_gaps": self.student_gaps,
        }


@dataclass(frozen=True, slots=True)
class ConstraintDetail:
    """Structured violation entry aligned 1:1 with OpenAPI ConstraintDetail."""

    kind: ConstraintKind
    resource_ids: tuple[str, ...]
    day: str
    slots: tuple[str, ...]
    session_ids: tuple[str, ...]
    count: int

    def to_dict(self) -> dict[str, Any]:
        """Serialize to OpenAPI ConstraintDetail schema."""
        return {
            "kind": self.kind.value,
            "resource_ids": list(self.resource_ids),
            "day": self.day,
            "slots": list(self.slots),
            "session_ids": list(self.session_ids),
            "count": self.count,
        }


@dataclass(frozen=True, slots=True)
class FitnessEvaluation:
    """Complete evaluation outcome for a TimetableChromosome."""

    hard_violations: int
    soft_penalty: int
    breakdown: ConstraintBreakdown
    clashing_indices: frozenset[int]
    soft_issue_indices: frozenset[int]
    constraint_details: tuple[ConstraintDetail, ...]

    @property
    def constraint_logs(self) -> tuple[ConstraintDetail, ...]:
        """Alias for constraint_details matching Phase 1 specification terminology."""
        return self.constraint_details

    @property
    def feasible(self) -> bool:
        return self.hard_violations == 0

    @property
    def is_optimal(self) -> bool:
        return self.hard_violations == 0 and self.soft_penalty == 0

    @property
    def fitness_tuple(self) -> tuple[int, int]:
        return (self.hard_violations, self.soft_penalty)

    @property
    def scalar_penalty(self) -> int:
        return HARD_PENALTY_WEIGHT * self.hard_violations + self.soft_penalty

    @property
    def normalized_fitness(self) -> float:
        return 1.0 / (1.0 + self.scalar_penalty)

    def is_better_than(self, other: FitnessEvaluation) -> bool:
        """Lexicographically compare (hard_violations, soft_penalty)."""
        return self.fitness_tuple < other.fitness_tuple

    def fitness_dict(self) -> dict[str, int]:
        """Serialize to OpenAPI Fitness schema."""
        return {
            "hard_violations": self.hard_violations,
            "soft_penalty": self.soft_penalty,
        }


def compare_fitness(a: tuple[int, int], b: tuple[int, int]) -> int:
    """Compare two (hard_violations, soft_penalty) tuples lexicographically."""
    if a < b:
        return -1
    if a > b:
        return 1
    return 0


class FitnessEvaluator:
    """Evaluates hard clashes (H1-H3) and soft penalties (S1-S2) for a problem."""

    def __init__(self, problem: TimetableProblem) -> None:
        self.problem = problem

    def evaluate(
        self,
        chromosome: TimetableChromosome,
        *,
        include_details: bool = True,
    ) -> FitnessEvaluation:
        """Evaluate chromosome fitness, clashing indices, and optional detail logs."""
        problem = self.problem
        chromosome.validate_bounds(problem)

        sessions = problem.sessions
        days = problem.days
        slots = problem.slots
        rooms = problem.rooms

        lecturer_buckets: dict[tuple[int, int, str], list[int]] = defaultdict(list)
        room_buckets: dict[tuple[int, int, int], list[int]] = defaultdict(list)
        group_buckets: dict[tuple[int, int, str], list[int]] = defaultdict(list)
        slot_course_buckets: dict[tuple[int, int], dict[str, list[int]]] = defaultdict(
            lambda: defaultdict(list)
        )
        group_day_slots: dict[tuple[str, int], dict[int, list[int]]] = defaultdict(
            lambda: defaultdict(list)
        )

        for gene_idx, (day_idx, slot_idx, room_idx) in enumerate(chromosome.genes):
            session = sessions[gene_idx]
            lecturer_buckets[(day_idx, slot_idx, session.lecturer_id)].append(gene_idx)
            room_buckets[(day_idx, slot_idx, room_idx)].append(gene_idx)
            slot_course_buckets[(day_idx, slot_idx)][session.course_id].append(gene_idx)
            for group_id in session.group_ids:
                group_buckets[(day_idx, slot_idx, group_id)].append(gene_idx)
                group_day_slots[(group_id, day_idx)][slot_idx].append(gene_idx)

        clashing: set[int] = set()
        soft_issues: set[int] = set()
        sortable_details: list[tuple[tuple[int, int, int, tuple[int, ...]], ConstraintDetail]] = []

        lecturer_conflicts = 0
        for (day_idx, slot_idx, lecturer_id), idxs in lecturer_buckets.items():
            if len(idxs) > 1:
                excess = len(idxs) - 1
                lecturer_conflicts += excess
                clashing.update(idxs)
                if include_details:
                    sortable_details.append(
                        (
                            (
                                _KIND_SORT_ORDER[ConstraintKind.LECTURER_CONFLICT],
                                day_idx,
                                slot_idx,
                                (problem.lecturer_index[lecturer_id],),
                            ),
                            ConstraintDetail(
                                kind=ConstraintKind.LECTURER_CONFLICT,
                                resource_ids=(lecturer_id,),
                                day=days[day_idx],
                                slots=(slots[slot_idx],),
                                session_ids=tuple(sessions[i].session_id for i in idxs),
                                count=excess,
                            ),
                        )
                    )

        room_conflicts = 0
        for (day_idx, slot_idx, room_idx), idxs in room_buckets.items():
            if len(idxs) > 1:
                excess = len(idxs) - 1
                room_conflicts += excess
                clashing.update(idxs)
                if include_details:
                    room_id = rooms[room_idx].id
                    sortable_details.append(
                        (
                            (
                                _KIND_SORT_ORDER[ConstraintKind.ROOM_CONFLICT],
                                day_idx,
                                slot_idx,
                                (room_idx,),
                            ),
                            ConstraintDetail(
                                kind=ConstraintKind.ROOM_CONFLICT,
                                resource_ids=(room_id,),
                                day=days[day_idx],
                                slots=(slots[slot_idx],),
                                session_ids=tuple(sessions[i].session_id for i in idxs),
                                count=excess,
                            ),
                        )
                    )

        group_conflicts = 0
        for (day_idx, slot_idx, group_id), idxs in group_buckets.items():
            if len(idxs) > 1:
                excess = len(idxs) - 1
                group_conflicts += excess
                clashing.update(idxs)
                if include_details:
                    sortable_details.append(
                        (
                            (
                                _KIND_SORT_ORDER[ConstraintKind.GROUP_CONFLICT],
                                day_idx,
                                slot_idx,
                                (problem.group_index[group_id],),
                            ),
                            ConstraintDetail(
                                kind=ConstraintKind.GROUP_CONFLICT,
                                resource_ids=(group_id,),
                                day=days[day_idx],
                                slots=(slots[slot_idx],),
                                session_ids=tuple(sessions[i].session_id for i in idxs),
                                count=excess,
                            ),
                        )
                    )

        elective_overlaps = 0
        if problem.elective_pairs:
            for (day_idx, slot_idx), courses_at_slot in slot_course_buckets.items():
                if len(courses_at_slot) < 2:
                    continue
                for pair in problem.elective_pairs:
                    idxs_a = courses_at_slot.get(pair.course_a)
                    if not idxs_a:
                        continue
                    idxs_b = courses_at_slot.get(pair.course_b)
                    if not idxs_b:
                        continue
                    overlap_count = len(idxs_a) * len(idxs_b)
                    elective_overlaps += overlap_count
                    soft_issues.update(idxs_a)
                    soft_issues.update(idxs_b)
                    if include_details:
                        combined_idxs = sorted((*idxs_a, *idxs_b))
                        sortable_details.append(
                            (
                                (
                                    _KIND_SORT_ORDER[ConstraintKind.ELECTIVE_OVERLAP],
                                    day_idx,
                                    slot_idx,
                                    (
                                        problem.course_index[pair.course_a],
                                        problem.course_index[pair.course_b],
                                    ),
                                ),
                                ConstraintDetail(
                                    kind=ConstraintKind.ELECTIVE_OVERLAP,
                                    resource_ids=(pair.course_a, pair.course_b),
                                    day=days[day_idx],
                                    slots=(slots[slot_idx],),
                                    session_ids=tuple(
                                        sessions[i].session_id for i in combined_idxs
                                    ),
                                    count=overlap_count,
                                ),
                            )
                        )

        student_gaps = 0
        for (group_id, day_idx), slot_map in group_day_slots.items():
            if len(slot_map) < 2:
                continue
            occupied_slots = sorted(slot_map.keys())
            min_slot = occupied_slots[0]
            max_slot = occupied_slots[-1]
            gap_count = (max_slot - min_slot + 1) - len(occupied_slots)
            if gap_count > 0:
                student_gaps += gap_count
                for idxs in slot_map.values():
                    soft_issues.update(idxs)
                if include_details:
                    occupied_set = set(occupied_slots)
                    gap_slot_labels = tuple(
                        slots[s_idx]
                        for s_idx in range(min_slot + 1, max_slot)
                        if s_idx not in occupied_set
                    )
                    day_gene_idxs = [
                        gene_idx
                        for s_idx in occupied_slots
                        for gene_idx in slot_map[s_idx]
                    ]
                    sortable_details.append(
                        (
                            (
                                _KIND_SORT_ORDER[ConstraintKind.STUDENT_GAP],
                                day_idx,
                                min_slot,
                                (problem.group_index[group_id],),
                            ),
                            ConstraintDetail(
                                kind=ConstraintKind.STUDENT_GAP,
                                resource_ids=(group_id,),
                                day=days[day_idx],
                                slots=gap_slot_labels,
                                session_ids=tuple(
                                    sessions[i].session_id for i in day_gene_idxs
                                ),
                                count=gap_count,
                            ),
                        )
                    )

        breakdown = ConstraintBreakdown(
            lecturer_conflicts=lecturer_conflicts,
            room_conflicts=room_conflicts,
            group_conflicts=group_conflicts,
            elective_overlaps=elective_overlaps,
            student_gaps=student_gaps,
        )

        ordered_details: tuple[ConstraintDetail, ...]
        if include_details and sortable_details:
            sortable_details.sort(key=lambda item: item[0])
            ordered_details = tuple(detail for _, detail in sortable_details)
        else:
            ordered_details = ()

        return FitnessEvaluation(
            hard_violations=breakdown.hard_violations,
            soft_penalty=breakdown.soft_penalty,
            breakdown=breakdown,
            clashing_indices=frozenset(clashing),
            soft_issue_indices=frozenset(soft_issues),
            constraint_details=ordered_details,
        )


def evaluate_chromosome(
    problem: TimetableProblem,
    chromosome: TimetableChromosome,
    *,
    include_details: bool = True,
) -> FitnessEvaluation:
    """Convenience wrapper to evaluate a single chromosome once."""
    return FitnessEvaluator(problem).evaluate(chromosome, include_details=include_details)
