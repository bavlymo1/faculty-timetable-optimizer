"""Direct session chromosome representation."""

from __future__ import annotations

import random
from collections.abc import Iterator, Sequence
from typing import Any, overload

from .entities import ScheduledAssignment
from .problem import TimetableProblem

Gene = tuple[int, int, int]


def _validate_gene(gene: Any, index: int) -> Gene:
    """Validate and normalize a gene into a strict 3-int tuple (day, slot, room)."""
    if isinstance(gene, (str, bytes)) or not isinstance(gene, Sequence) or len(gene) != 3:
        raise ValueError(f"Gene at index {index} must be a 3-element (day, slot, room) tuple.")
    day_idx, slot_idx, room_idx = gene[0], gene[1], gene[2]
    if type(day_idx) is not int or type(slot_idx) is not int or type(room_idx) is not int:
        raise ValueError(
            f"Gene at index {index} must contain strictly integer indices, got {gene!r}."
        )
    return (day_idx, slot_idx, room_idx)


class TimetableChromosome:
    """Chromosome encoding K atomic sessions as (day_idx, slot_idx, room_idx)."""

    __slots__ = ("genes",)

    def __init__(self, genes: Sequence[Gene]) -> None:
        self.genes: list[Gene] = [
            _validate_gene(gene, idx) for idx, gene in enumerate(genes)
        ]

    @classmethod
    def random(cls, problem: TimetableProblem, rng: random.Random) -> TimetableChromosome:
        """Create a random valid-bounds chromosome using an isolated RNG instance."""
        num_days = problem.num_days
        slots_per_day = problem.slots_per_day
        genes: list[Gene] = [
            (
                rng.randrange(num_days),
                rng.randrange(slots_per_day),
                problem.choose_room_index(idx, rng),
            )
            for idx in range(problem.num_sessions)
        ]
        return cls(genes)

    def clone(self) -> TimetableChromosome:
        """Return a deep copy of this chromosome's gene list."""
        cloned = object.__new__(TimetableChromosome)
        cloned.genes = self.genes.copy()
        return cloned

    def validate_bounds(self, problem: TimetableProblem) -> None:
        """Verify chromosome length and gene coordinates match problem dimensions."""
        expected_len = problem.num_sessions
        if len(self.genes) != expected_len:
            raise ValueError(
                f"Chromosome length {len(self.genes)} does not match problem session count {expected_len}."
            )
        num_days = problem.num_days
        slots_per_day = problem.slots_per_day
        num_rooms = problem.num_rooms
        for idx, (day_idx, slot_idx, room_idx) in enumerate(self.genes):
            if not (0 <= day_idx < num_days):
                raise ValueError(
                    f"Gene {idx} day_idx={day_idx} out of bounds [0, {num_days})."
                )
            if not (0 <= slot_idx < slots_per_day):
                raise ValueError(
                    f"Gene {idx} slot_idx={slot_idx} out of bounds [0, {slots_per_day})."
                )
            if not (0 <= room_idx < num_rooms):
                raise ValueError(
                    f"Gene {idx} room_idx={room_idx} out of bounds [0, {num_rooms})."
                )
            if not problem.is_room_allowed(idx, room_idx):
                raise ValueError(
                    f"Gene {idx} room_idx={room_idx} is not in allowed rooms for session {idx}."
                )

    def decode(self, problem: TimetableProblem) -> list[ScheduledAssignment]:
        """Decode all genes into human-readable ScheduledAssignment objects."""
        self.validate_bounds(problem)
        days = problem.days
        slots = problem.slots
        rooms = problem.rooms
        assignments: list[ScheduledAssignment] = []
        for session, (day_idx, slot_idx, room_idx) in zip(problem.sessions, self.genes):
            assignments.append(
                ScheduledAssignment(
                    session_id=session.session_id,
                    course_id=session.course_id,
                    lecturer_id=session.lecturer_id,
                    room_id=rooms[room_idx].id,
                    day=days[day_idx],
                    slot=slots[slot_idx],
                    group_ids=session.group_ids,
                )
            )
        return assignments

    def __len__(self) -> int:
        return len(self.genes)

    @overload
    def __getitem__(self, index: int) -> Gene: ...

    @overload
    def __getitem__(self, index: slice) -> list[Gene]: ...

    def __getitem__(self, index: int | slice) -> Gene | list[Gene]:
        return self.genes[index]

    def __setitem__(self, index: int, value: Gene) -> None:
        self.genes[index] = _validate_gene(value, index)

    def __iter__(self) -> Iterator[Gene]:
        return iter(self.genes)

    def __eq__(self, other: object) -> bool:
        if not isinstance(other, TimetableChromosome):
            return NotImplemented
        return self.genes == other.genes

    def __repr__(self) -> str:
        return f"TimetableChromosome(genes={self.genes!r})"
