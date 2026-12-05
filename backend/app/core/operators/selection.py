"""Selection operator strategies using isolated RNG instances."""

from __future__ import annotations

import random
from abc import ABC, abstractmethod
from collections.abc import Sequence

from app.core.base_optimizer import EvaluatedIndividual


class SelectionStrategy(ABC):
    """Strategy interface for selecting a parent from an evaluated population."""

    @abstractmethod
    def select(
        self,
        population: Sequence[EvaluatedIndividual],
        rng: random.Random,
    ) -> EvaluatedIndividual:
        """Select and return one individual from population."""


class TournamentSelection(SelectionStrategy):
    """Tournament selection comparing individuals lexicographically by (Hard, Soft)."""

    def __init__(self, tournament_size: int = 3) -> None:
        if type(tournament_size) is not int or tournament_size < 2:
            raise ValueError(
                f"tournament_size must be an integer >= 2 (got {tournament_size!r})."
            )
        self.tournament_size = tournament_size

    def select(
        self,
        population: Sequence[EvaluatedIndividual],
        rng: random.Random,
    ) -> EvaluatedIndividual:
        if not population:
            raise ValueError("Cannot select from an empty population.")
        k = min(self.tournament_size, len(population))
        contender_indices = rng.sample(range(len(population)), k)
        best_idx = contender_indices[0]
        best_fitness = population[best_idx].fitness_tuple
        for idx in contender_indices[1:]:
            candidate_fitness = population[idx].fitness_tuple
            if candidate_fitness < best_fitness:
                best_idx = idx
                best_fitness = candidate_fitness
        return population[best_idx]


class RouletteWheelSelection(SelectionStrategy):
    """Fitness-proportionate roulette selection using normalized_fitness weights."""

    def select(
        self,
        population: Sequence[EvaluatedIndividual],
        rng: random.Random,
    ) -> EvaluatedIndividual:
        if not population:
            raise ValueError("Cannot select from an empty population.")
        weights = [ind.evaluation.normalized_fitness for ind in population]
        total_weight = sum(weights)
        if total_weight <= 0.0:
            return population[rng.randrange(len(population))]
        threshold = rng.random() * total_weight
        cumulative = 0.0
        for ind, weight in zip(population, weights):
            cumulative += weight
            if cumulative >= threshold:
                return ind
        return population[-1]
