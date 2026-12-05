"""Mutation operator strategies using isolated RNG instances."""

from __future__ import annotations

import random
from abc import ABC, abstractmethod

from app.domain import TimetableChromosome, TimetableProblem


class MutationStrategy(ABC):
    """Strategy interface for mutating a chromosome within problem bounds."""

    @abstractmethod
    def mutate(
        self,
        chromosome: TimetableChromosome,
        problem: TimetableProblem,
        rng: random.Random,
        *,
        clashing_indices: frozenset[int] | None = None,
    ) -> TimetableChromosome:
        """Return a mutated copy of chromosome."""


class RandomSlotRoomMutation(MutationStrategy):
    """Uniformly reassigns (day_idx, slot_idx, room_idx) per gene with probability pm."""

    def __init__(self, mutation_rate: float = 0.10) -> None:
        if not (0.0 <= mutation_rate <= 1.0):
            raise ValueError(
                f"mutation_rate must be between 0.0 and 1.0 (got {mutation_rate!r})."
            )
        self.mutation_rate = float(mutation_rate)

    def mutate(
        self,
        chromosome: TimetableChromosome,
        problem: TimetableProblem,
        rng: random.Random,
        *,
        clashing_indices: frozenset[int] | None = None,
    ) -> TimetableChromosome:
        mutated = chromosome.clone()
        if self.mutation_rate == 0.0:
            return mutated

        num_days = problem.num_days
        slots_per_day = problem.slots_per_day
        num_rooms = problem.num_rooms
        genes = mutated.genes
        for idx in range(len(genes)):
            if rng.random() < self.mutation_rate:
                genes[idx] = (
                    rng.randrange(num_days),
                    rng.randrange(slots_per_day),
                    rng.randrange(num_rooms),
                )
        return mutated


class ConflictBiasedMutation(MutationStrategy):
    """Biases mutation probability toward genes involved in hard conflicts."""

    def __init__(
        self,
        mutation_rate: float = 0.10,
        conflict_bias: float = 0.70,
    ) -> None:
        if not (0.0 <= mutation_rate <= 1.0):
            raise ValueError(
                f"mutation_rate must be between 0.0 and 1.0 (got {mutation_rate!r})."
            )
        if not (0.0 <= conflict_bias <= 1.0):
            raise ValueError(
                f"conflict_bias must be between 0.0 and 1.0 (got {conflict_bias!r})."
            )
        self.mutation_rate = float(mutation_rate)
        self.conflict_bias = float(conflict_bias)

    def mutate(
        self,
        chromosome: TimetableChromosome,
        problem: TimetableProblem,
        rng: random.Random,
        *,
        clashing_indices: frozenset[int] | None = None,
    ) -> TimetableChromosome:
        mutated = chromosome.clone()
        if self.mutation_rate == 0.0:
            return mutated

        num_days = problem.num_days
        slots_per_day = problem.slots_per_day
        num_rooms = problem.num_rooms
        genes = mutated.genes

        if clashing_indices:
            clashing_rate = min(
                1.0,
                self.mutation_rate + self.conflict_bias * (1.0 - self.mutation_rate),
            )
            calm_rate = self.mutation_rate * (1.0 - self.conflict_bias)
            for idx in range(len(genes)):
                prob = clashing_rate if idx in clashing_indices else calm_rate
                if rng.random() < prob:
                    genes[idx] = (
                        rng.randrange(num_days),
                        rng.randrange(slots_per_day),
                        rng.randrange(num_rooms),
                    )
        else:
            for idx in range(len(genes)):
                if rng.random() < self.mutation_rate:
                    genes[idx] = (
                        rng.randrange(num_days),
                        rng.randrange(slots_per_day),
                        rng.randrange(num_rooms),
                    )
        return mutated
