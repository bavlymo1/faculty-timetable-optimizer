"""Procedural genetic operators using isolated RNG instances."""

from __future__ import annotations

import random
from collections.abc import Sequence

from app.core.models import EvaluatedIndividual
from app.domain.chromosome import TimetableChromosome
from app.domain.problem import TimetableProblem


def tournament_selection(
    population: Sequence[EvaluatedIndividual],
    tournament_size: int,
    rng: random.Random,
) -> EvaluatedIndividual:
    """Select one parent via lexicographic (Hard, Soft) tournament comparison."""
    if not population:
        raise ValueError("Cannot select from an empty population.")
    if type(tournament_size) is not int or tournament_size < 2:
        raise ValueError(
            f"tournament_size must be an integer >= 2 (got {tournament_size!r})."
        )
    k = min(tournament_size, len(population))
    contender_indices = rng.sample(range(len(population)), k)
    best_idx = contender_indices[0]
    best_fitness = population[best_idx].fitness_tuple
    for idx in contender_indices[1:]:
        candidate_fitness = population[idx].fitness_tuple
        if candidate_fitness < best_fitness:
            best_idx = idx
            best_fitness = candidate_fitness
    return population[best_idx]


def uniform_crossover(
    parent_a: TimetableChromosome,
    parent_b: TimetableChromosome,
    crossover_rate: float,
    rng: random.Random,
) -> tuple[TimetableChromosome, TimetableChromosome]:
    """Recombine two parent chromosomes gene-wise with probability crossover_rate."""
    if len(parent_a) != len(parent_b):
        raise ValueError("Parents must have identical chromosome lengths.")
    if not (0.0 <= crossover_rate <= 1.0):
        raise ValueError(
            f"crossover_rate must be between 0.0 and 1.0 (got {crossover_rate!r})."
        )
    child_a = parent_a.clone()
    child_b = parent_b.clone()
    if len(parent_a) <= 1 or rng.random() >= crossover_rate:
        return child_a, child_b

    genes_a = child_a.genes
    genes_b = child_b.genes
    for idx in range(len(genes_a)):
        if rng.random() < 0.5:
            genes_a[idx], genes_b[idx] = genes_b[idx], genes_a[idx]
    return child_a, child_b


def mutate(
    chromosome: TimetableChromosome,
    problem: TimetableProblem,
    mutation_rate: float,
    rng: random.Random,
) -> TimetableChromosome:
    """Reassign each gene's (day, slot, room) independently with probability mutation_rate."""
    if not (0.0 <= mutation_rate <= 1.0):
        raise ValueError(
            f"mutation_rate must be between 0.0 and 1.0 (got {mutation_rate!r})."
        )
    mutated = chromosome.clone()
    if mutation_rate == 0.0:
        return mutated

    num_days = problem.num_days
    slots_per_day = problem.slots_per_day
    num_rooms = problem.num_rooms
    genes = mutated.genes
    for idx in range(len(genes)):
        if rng.random() < mutation_rate:
            genes[idx] = (
                rng.randrange(num_days),
                rng.randrange(slots_per_day),
                rng.randrange(num_rooms),
            )
    return mutated
