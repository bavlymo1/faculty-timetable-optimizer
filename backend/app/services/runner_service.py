"""Orchestration service for standalone GA, standalone MA, and fair Compare runs."""

from __future__ import annotations

from collections.abc import Callable, Mapping
from dataclasses import dataclass
from typing import Any

from app.core import (
    GeneticAlgorithm,
    MemeticAlgorithm,
    OptimizationResult,
    ProgressSnapshot,
)
from app.domain import TimetableProblem


@dataclass(frozen=True, slots=True)
class RunConfig:
    """Normalized execution parameters mapped from OpenAPI OptimizationConfig."""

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

    @classmethod
    def from_dict(cls, data: Mapping[str, Any]) -> RunConfig:
        local_search = data.get("local_search", {})
        if not isinstance(local_search, Mapping):
            local_search = {}
        return cls(
            population_size=int(data.get("population_size", 80)),
            max_generations=int(data.get("max_generations", 200)),
            evaluation_budget=int(data.get("evaluation_budget", 15000)),
            crossover_rate=float(data.get("crossover_rate", 0.85)),
            mutation_rate=float(data.get("mutation_rate", 0.10)),
            tournament_size=int(data.get("tournament_size", 3)),
            elite_count=int(data.get("elite_count", 2)),
            seed=int(data.get("seed", 42)),
            ls_elite_ratio=float(local_search.get("elite_fraction", 0.15)),
            local_search_steps=int(local_search.get("max_attempts", 10)),
        )


class RunnerService:
    """Executes GA, MA, or fair same-seed Compare runs over a TimetableProblem."""

    def run_single(
        self,
        algorithm: str,
        problem: TimetableProblem,
        config: RunConfig,
        *,
        should_cancel: Callable[[], bool] | None = None,
        on_progress: Callable[[ProgressSnapshot], None] | None = None,
    ) -> OptimizationResult:
        """Run standalone 'ga' or 'ma' with isolated seed and budget."""
        if algorithm == "ga":
            optimizer = GeneticAlgorithm(
                problem,
                population_size=config.population_size,
                max_generations=config.max_generations,
                evaluation_budget=config.evaluation_budget,
                crossover_rate=config.crossover_rate,
                mutation_rate=config.mutation_rate,
                tournament_size=config.tournament_size,
                elite_count=config.elite_count,
                seed=config.seed,
                should_cancel=should_cancel,
                on_progress=on_progress,
            )
            return optimizer.run()

        if algorithm == "ma":
            optimizer = MemeticAlgorithm(
                problem,
                population_size=config.population_size,
                max_generations=config.max_generations,
                evaluation_budget=config.evaluation_budget,
                crossover_rate=config.crossover_rate,
                mutation_rate=config.mutation_rate,
                tournament_size=config.tournament_size,
                elite_count=config.elite_count,
                ls_elite_ratio=config.ls_elite_ratio,
                local_search_steps=config.local_search_steps,
                seed=config.seed,
                should_cancel=should_cancel,
                on_progress=on_progress,
            )
            return optimizer.run()

        raise ValueError(f"Unsupported single algorithm '{algorithm}'. Expected 'ga' or 'ma'.")

    def run_compare(
        self,
        problem: TimetableProblem,
        config: RunConfig,
        *,
        should_cancel: Callable[[], bool] | None = None,
        on_progress: Callable[[ProgressSnapshot], None] | None = None,
        on_ga_complete: Callable[[OptimizationResult], None] | None = None,
    ) -> tuple[OptimizationResult, OptimizationResult | None]:
        """Run GA first, then MA on the exact same problem, config, and seed."""
        ga_result = self.run_single(
            "ga",
            problem,
            config,
            should_cancel=should_cancel,
            on_progress=on_progress,
        )
        if on_ga_complete is not None:
            on_ga_complete(ga_result)

        if should_cancel is not None and should_cancel():
            return ga_result, None

        ma_result = self.run_single(
            "ma",
            problem,
            config,
            should_cancel=should_cancel,
            on_progress=on_progress,
        )
        return ga_result, ma_result
