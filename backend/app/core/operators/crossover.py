"""Crossover operator strategies using isolated RNG instances."""

from __future__ import annotations

import random
from abc import ABC, abstractmethod

from app.domain import TimetableChromosome


class CrossoverStrategy(ABC):
    """Strategy interface for recombining two parent chromosomes."""

    @abstractmethod
    def crossover(
        self,
        parent_a: TimetableChromosome,
        parent_b: TimetableChromosome,
        rng: random.Random,
    ) -> tuple[TimetableChromosome, TimetableChromosome]:
        """Produce two offspring chromosomes from two parents."""


class UniformCrossover(CrossoverStrategy):
    """Uniform gene-wise crossover with crossover probability pc."""

    def __init__(self, crossover_rate: float = 0.85) -> None:
        if not (0.0 <= crossover_rate <= 1.0):
            raise ValueError(
                f"crossover_rate must be between 0.0 and 1.0 (got {crossover_rate!r})."
            )
        self.crossover_rate = float(crossover_rate)

    def crossover(
        self,
        parent_a: TimetableChromosome,
        parent_b: TimetableChromosome,
        rng: random.Random,
    ) -> tuple[TimetableChromosome, TimetableChromosome]:
        if len(parent_a) != len(parent_b):
            raise ValueError("Parents must have identical chromosome lengths.")
        child_a = parent_a.clone()
        child_b = parent_b.clone()
        if len(parent_a) <= 1 or rng.random() >= self.crossover_rate:
            return child_a, child_b

        genes_a = child_a.genes
        genes_b = child_b.genes
        for idx in range(len(genes_a)):
            if rng.random() < 0.5:
                genes_a[idx], genes_b[idx] = genes_b[idx], genes_a[idx]
        return child_a, child_b


class TwoPointCrossover(CrossoverStrategy):
    """Two-point segment crossover with crossover probability pc."""

    def __init__(self, crossover_rate: float = 0.85) -> None:
        if not (0.0 <= crossover_rate <= 1.0):
            raise ValueError(
                f"crossover_rate must be between 0.0 and 1.0 (got {crossover_rate!r})."
            )
        self.crossover_rate = float(crossover_rate)

    def crossover(
        self,
        parent_a: TimetableChromosome,
        parent_b: TimetableChromosome,
        rng: random.Random,
    ) -> tuple[TimetableChromosome, TimetableChromosome]:
        if len(parent_a) != len(parent_b):
            raise ValueError("Parents must have identical chromosome lengths.")
        child_a = parent_a.clone()
        child_b = parent_b.clone()
        n = len(parent_a)
        if n < 2 or rng.random() >= self.crossover_rate:
            return child_a, child_b

        genes_a = child_a.genes
        genes_b = child_b.genes
        if n == 2:
            genes_a[1], genes_b[1] = genes_b[1], genes_a[1]
            return child_a, child_b

        p1, p2 = sorted(rng.sample(range(1, n), 2))
        genes_a[p1:p2], genes_b[p1:p2] = genes_b[p1:p2], genes_a[p1:p2]
        return child_a, child_b
