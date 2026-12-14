"""Core evolutionary configuration, telemetry, and result models."""

from __future__ import annotations

from collections.abc import Mapping
from dataclasses import dataclass
from enum import Enum
from typing import Any

from app.domain.chromosome import TimetableChromosome
from app.domain.entities import ScheduledAssignment
from app.domain.fitness import FitnessEvaluation


class StopReason(str, Enum):
    """Termination reason aligned 1:1 with OpenAPI StopReason."""

    EVALUATION_BUDGET = "evaluation_budget"
    MAX_GENERATIONS = "max_generations"
    OPTIMAL = "optimal"
    CANCELLED = "cancelled"


def _require_ratio(name: str, value: Any) -> float:
    if isinstance(value, bool) or not isinstance(value, (int, float)) or not (0.0 <= value <= 1.0):
        raise ValueError(f"{name} must be between 0.0 and 1.0 (got {value!r}).")
    return float(value)


@dataclass(frozen=True, slots=True)
class EvolutionConfig:
    """Validated parameters for deterministic GA and MA runs."""

    population_size: int = 80
    max_generations: int = 200
    evaluation_budget: int = 15000
    crossover_rate: float = 0.85
    mutation_rate: float = 0.10
    tournament_size: int = 3
    elite_count: int = 2
    seed: int = 42
    ls_elite_ratio: float = 0.15
    local_search_steps: int = 10

    def __post_init__(self) -> None:
        if type(self.population_size) is not int or self.population_size < 4:
            raise ValueError(
                f"population_size must be an integer >= 4 (got {self.population_size!r})."
            )
        if type(self.max_generations) is not int or self.max_generations < 1:
            raise ValueError(
                f"max_generations must be an integer >= 1 (got {self.max_generations!r})."
            )
        if (
            type(self.evaluation_budget) is not int
            or self.evaluation_budget < self.population_size
        ):
            raise ValueError(
                f"evaluation_budget ({self.evaluation_budget!r}) must be an integer >= population_size ({self.population_size})."
            )
        if type(self.seed) is not int or self.seed < 0:
            raise ValueError(f"seed must be a non-negative integer (got {self.seed!r}).")
        if type(self.elite_count) is not int or not (1 <= self.elite_count < self.population_size):
            raise ValueError(
                f"elite_count ({self.elite_count!r}) must be an integer in [1, {self.population_size - 1}]."
            )
        if type(self.tournament_size) is not int or not (
            2 <= self.tournament_size <= self.population_size
        ):
            raise ValueError(
                f"tournament_size ({self.tournament_size!r}) must be an integer in [2, {self.population_size}]."
            )
        if type(self.local_search_steps) is not int or not (1 <= self.local_search_steps <= 100):
            raise ValueError(
                f"local_search_steps must be an integer in [1, 100] (got {self.local_search_steps!r})."
            )

        object.__setattr__(
            self, "crossover_rate", _require_ratio("crossover_rate", self.crossover_rate)
        )
        object.__setattr__(
            self, "mutation_rate", _require_ratio("mutation_rate", self.mutation_rate)
        )
        object.__setattr__(
            self, "ls_elite_ratio", _require_ratio("ls_elite_ratio", self.ls_elite_ratio)
        )

    @classmethod
    def from_dict(cls, data: Mapping[str, Any]) -> EvolutionConfig:
        """Build an EvolutionConfig from an OpenAPI OptimizationConfig dictionary."""
        local_search = data.get("local_search", {})
        if not isinstance(local_search, Mapping):
            local_search = {}
        return cls(
            population_size=data.get("population_size", 80),
            max_generations=data.get("max_generations", 200),
            evaluation_budget=data.get("evaluation_budget", 15000),
            crossover_rate=data.get("crossover_rate", 0.85),
            mutation_rate=data.get("mutation_rate", 0.10),
            tournament_size=data.get("tournament_size", 3),
            elite_count=data.get("elite_count", 2),
            seed=data.get("seed", 42),
            ls_elite_ratio=local_search.get("elite_fraction", 0.15),
            local_search_steps=local_search.get("max_attempts", 10),
        )


@dataclass(slots=True)
class EvaluatedIndividual:
    """Pair of a chromosome and its cached fitness evaluation."""

    chromosome: TimetableChromosome
    evaluation: FitnessEvaluation

    @property
    def fitness_tuple(self) -> tuple[int, int]:
        return self.evaluation.fitness_tuple


@dataclass(frozen=True, slots=True)
class GenerationRecord:
    """Best-of-generation telemetry matching OpenAPI HistoryPoint."""

    generation: int
    fitness_evaluations: int
    hard_violations: int
    soft_penalty: int
    elapsed_ms: int

    @property
    def fitness_tuple(self) -> tuple[int, int]:
        return (self.hard_violations, self.soft_penalty)

    def to_history_point_dict(self) -> dict[str, Any]:
        """Serialize to OpenAPI HistoryPoint schema."""
        return {
            "generation": self.generation,
            "fitness_evaluations": self.fitness_evaluations,
            "fitness": {
                "hard_violations": self.hard_violations,
                "soft_penalty": self.soft_penalty,
            },
            "elapsed_ms": self.elapsed_ms,
        }


@dataclass(frozen=True, slots=True)
class ProgressSnapshot:
    """Live progress payload matching OpenAPI JobProgress."""

    algorithm: str
    generation: int
    max_generations: int
    fitness_evaluations: int
    evaluation_budget: int
    hard_violations: int | None
    soft_penalty: int | None
    elapsed_ms: int
    history: tuple[GenerationRecord, ...]

    def to_dict(self) -> dict[str, Any]:
        """Serialize to OpenAPI JobProgress schema with explicit null fitness."""
        fitness_payload: dict[str, int] | None
        if self.hard_violations is None or self.soft_penalty is None:
            fitness_payload = None
        else:
            fitness_payload = {
                "hard_violations": self.hard_violations,
                "soft_penalty": self.soft_penalty,
            }
        return {
            "algorithm": self.algorithm,
            "generation": self.generation,
            "max_generations": self.max_generations,
            "fitness_evaluations": self.fitness_evaluations,
            "evaluation_budget": self.evaluation_budget,
            "fitness": fitness_payload,
            "elapsed_ms": self.elapsed_ms,
            "history": [record.to_history_point_dict() for record in self.history],
        }


@dataclass(frozen=True, slots=True)
class OptimizationResult:
    """Complete optimization run result matching OpenAPI AlgorithmResult."""

    algorithm: str
    best_chromosome: TimetableChromosome
    best_evaluation: FitnessEvaluation
    assignments: tuple[ScheduledAssignment, ...]
    history: tuple[GenerationRecord, ...]
    elapsed_ms: int
    generations: int
    fitness_evaluations: int
    seed: int
    stop_reason: StopReason

    @property
    def feasible(self) -> bool:
        return self.best_evaluation.feasible

    @property
    def best_fitness(self) -> tuple[int, int]:
        return self.best_evaluation.fitness_tuple

    def metrics_dict(self) -> dict[str, Any]:
        """Serialize to OpenAPI Metrics schema."""
        return {
            "elapsed_ms": self.elapsed_ms,
            "generations": self.generations,
            "fitness_evaluations": self.fitness_evaluations,
            "seed": self.seed,
            "stop_reason": self.stop_reason.value,
        }

    def to_algorithm_result_dict(self) -> dict[str, Any]:
        """Serialize to OpenAPI AlgorithmResult schema."""
        return {
            "algorithm": self.algorithm,
            "feasible": self.feasible,
            "fitness": self.best_evaluation.fitness_dict(),
            "constraint_breakdown": self.best_evaluation.breakdown.to_dict(),
            "assignments": [assignment.to_dict() for assignment in self.assignments],
            "metrics": self.metrics_dict(),
            "history": [record.to_history_point_dict() for record in self.history],
            "constraint_details": [
                detail.to_dict() for detail in self.best_evaluation.constraint_details
            ],
        }
