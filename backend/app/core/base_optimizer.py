"""Abstract optimizer base, progress snapshots, and optimization result models."""

from __future__ import annotations

import random
import time
from abc import ABC, abstractmethod
from collections.abc import Callable, Sequence
from dataclasses import dataclass
from enum import Enum
from typing import Any

from app.domain import (
    FitnessEvaluation,
    FitnessEvaluator,
    ScheduledAssignment,
    TimetableChromosome,
    TimetableProblem,
)


class StopReason(str, Enum):
    """Termination reason aligned 1:1 with OpenAPI StopReason."""

    EVALUATION_BUDGET = "evaluation_budget"
    MAX_GENERATIONS = "max_generations"
    OPTIMAL = "optimal"
    CANCELLED = "cancelled"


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
    scalar_penalty: int
    normalized_fitness: float
    elapsed_ms: int

    @property
    def fitness_tuple(self) -> tuple[int, int]:
        return (self.hard_violations, self.soft_penalty)

    @property
    def evaluations_used(self) -> int:
        return self.fitness_evaluations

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

    @property
    def total_time_ms(self) -> int:
        return self.elapsed_ms

    @property
    def evaluations_used(self) -> int:
        return self.fitness_evaluations

    @property
    def generations_run(self) -> int:
        return self.generations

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


class BaseOptimizer(ABC):
    """Abstract base class for deterministic, budget-bounded timetable optimizers."""

    def __init__(
        self,
        problem: TimetableProblem,
        *,
        population_size: int = 80,
        max_generations: int = 200,
        evaluation_budget: int = 15000,
        seed: int = 42,
        should_cancel: Callable[[], bool] | None = None,
        on_progress: Callable[[ProgressSnapshot], None] | None = None,
    ) -> None:
        if type(population_size) is not int or population_size < 4:
            raise ValueError(
                f"population_size must be an integer >= 4 (got {population_size!r})."
            )
        if type(max_generations) is not int or max_generations < 1:
            raise ValueError(
                f"max_generations must be an integer >= 1 (got {max_generations!r})."
            )
        if type(evaluation_budget) is not int or evaluation_budget < population_size:
            raise ValueError(
                f"evaluation_budget ({evaluation_budget!r}) must be an integer >= population_size ({population_size})."
            )
        if type(seed) is not int or seed < 0:
            raise ValueError(f"seed must be a non-negative integer (got {seed!r}).")

        self.problem = problem
        self.population_size = population_size
        self.max_generations = max_generations
        self.evaluation_budget = evaluation_budget
        self.seed = seed
        self.should_cancel = should_cancel
        self.on_progress = on_progress

        self.rng: random.Random = random.Random(seed)
        self.evaluator: FitnessEvaluator = FitnessEvaluator(problem)
        self._evaluations_used: int = 0

    @property
    @abstractmethod
    def algorithm_name(self) -> str:
        """Short identifier ('ga' or 'ma') matching OpenAPI AlgorithmType."""

    @abstractmethod
    def run(self) -> OptimizationResult:
        """Execute optimization and return an OptimizationResult."""

    def _reset_run_state(self) -> None:
        """Re-seed the isolated RNG and zero the evaluation counter before a run."""
        self.rng = random.Random(self.seed)
        self._evaluations_used = 0

    def _is_cancelled(self) -> bool:
        return self.should_cancel is not None and bool(self.should_cancel())

    def _remaining_budget(self) -> int:
        return max(0, self.evaluation_budget - self._evaluations_used)

    @staticmethod
    def _elapsed_ms(start_perf: float) -> int:
        return max(0, int((time.perf_counter() - start_perf) * 1000))

    def _evaluate_candidate(
        self,
        chromosome: TimetableChromosome,
        *,
        include_details: bool = False,
    ) -> FitnessEvaluation:
        """Evaluate a candidate chromosome and charge 1 evaluation against budget."""
        self._evaluations_used += 1
        return self.evaluator.evaluate(chromosome, include_details=include_details)

    def _make_generation_record(
        self,
        generation: int,
        best: EvaluatedIndividual,
        start_perf: float,
    ) -> GenerationRecord:
        ev = best.evaluation
        return GenerationRecord(
            generation=generation,
            fitness_evaluations=self._evaluations_used,
            hard_violations=ev.hard_violations,
            soft_penalty=ev.soft_penalty,
            scalar_penalty=ev.scalar_penalty,
            normalized_fitness=ev.normalized_fitness,
            elapsed_ms=self._elapsed_ms(start_perf),
        )

    def _emit_progress(
        self,
        generation: int,
        best: EvaluatedIndividual | None,
        history: Sequence[GenerationRecord],
        start_perf: float,
    ) -> None:
        if self.on_progress is None:
            return
        hard_violations = best.evaluation.hard_violations if best is not None else None
        soft_penalty = best.evaluation.soft_penalty if best is not None else None
        snapshot = ProgressSnapshot(
            algorithm=self.algorithm_name,
            generation=generation,
            max_generations=self.max_generations,
            fitness_evaluations=self._evaluations_used,
            evaluation_budget=self.evaluation_budget,
            hard_violations=hard_violations,
            soft_penalty=soft_penalty,
            elapsed_ms=self._elapsed_ms(start_perf),
            history=tuple(history),
        )
        self.on_progress(snapshot)

    def _build_result(
        self,
        best_chromosome: TimetableChromosome,
        history: Sequence[GenerationRecord],
        generations: int,
        stop_reason: StopReason,
        start_perf: float,
    ) -> OptimizationResult:
        """Construct final OptimizationResult with full constraint details without extra budget cost."""
        final_chromosome = best_chromosome.clone()
        final_eval = self.evaluator.evaluate(final_chromosome, include_details=True)
        assignments = tuple(final_chromosome.decode(self.problem))
        return OptimizationResult(
            algorithm=self.algorithm_name,
            best_chromosome=final_chromosome,
            best_evaluation=final_eval,
            assignments=assignments,
            history=tuple(history),
            elapsed_ms=self._elapsed_ms(start_perf),
            generations=generations,
            fitness_evaluations=self._evaluations_used,
            seed=self.seed,
            stop_reason=stop_reason,
        )
