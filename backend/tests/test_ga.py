"""Unit tests for the pure Python Genetic Algorithm engine and operators."""

from __future__ import annotations

import ast
import json
import random
from pathlib import Path

import pytest

from app.core.genetic_algorithm import run_ga
from app.core.models import (
    EvaluatedIndividual,
    EvolutionConfig,
    ProgressSnapshot,
    StopReason,
)
from app.core.operators import mutate, tournament_selection, uniform_crossover
from app.domain.chromosome import TimetableChromosome
from app.domain.entities import (
    Classroom,
    Course,
    ElectivePair,
    Lecturer,
    StudentGroup,
    WorkingSchedule,
)
from app.domain.fitness import FitnessEvaluator
from app.domain.problem import TimetableProblem

REPO_ROOT = Path(__file__).resolve().parents[2]
SAMPLES_DIR = REPO_ROOT / "frontend" / "assets" / "samples"
CORE_DIR = REPO_ROOT / "backend" / "app" / "core"


def _load_sample(name: str) -> TimetableProblem:
    raw = json.loads((SAMPLES_DIR / name).read_text(encoding="utf-8"))
    return TimetableProblem.from_dict(raw)


def _build_tight_problem() -> TimetableProblem:
    """Create a tightly constrained dynamic problem guaranteed to start with hard clashes."""
    courses = [Course(f"C{i}", f"Course {i}", "CS") for i in range(1, 9)]
    lecturers = [Lecturer(f"L{i}", f"Lecturer {i}", "CS") for i in range(1, 5)]
    rooms = [Classroom("R1", "Room 1"), Classroom("R2", "Room 2")]
    groups = [
        StudentGroup("G1", "Group 1", ("C1", "C2", "C3", "C4")),
        StudentGroup("G2", "Group 2", ("C5", "C6", "C7", "C8")),
    ]
    matrix: dict[str, dict[str, int]] = {
        l.id: {c.id: 0 for c in courses} for l in lecturers
    }
    # 16 total sessions: 4 lecturers x 2 courses x 2 hours each across 3 days x 4 slots (12 slots/day*days=24 room-slots)
    matrix["L1"]["C1"] = 2
    matrix["L1"]["C2"] = 2
    matrix["L2"]["C3"] = 2
    matrix["L2"]["C4"] = 2
    matrix["L3"]["C5"] = 2
    matrix["L3"]["C6"] = 2
    matrix["L4"]["C7"] = 2
    matrix["L4"]["C8"] = 2

    return TimetableProblem(
        courses=courses,
        lecturers=lecturers,
        rooms=rooms,
        student_groups=groups,
        elective_pairs=[ElectivePair("C1", "C5")],
        requirements_matrix=matrix,
        working_schedule=WorkingSchedule(
            days=("Sunday", "Monday", "Tuesday"),
            slots=("09:00", "10:00", "11:00", "12:00"),
        ),
    )


def test_ga_exact_determinism_without_mutating_global_random() -> None:
    """Running GA twice with the same seed produces identical results and leaves global random intact."""
    problem = _load_sample("sample_medium.json")

    random.seed(12345)
    global_state_before = random.getstate()

    res_a = run_ga(
        problem,
        EvolutionConfig(
            population_size=24,
            max_generations=30,
            evaluation_budget=2000,
            seed=42,
        ),
    )
    res_b = run_ga(
        problem,
        EvolutionConfig(
            population_size=24,
            max_generations=30,
            evaluation_budget=2000,
            seed=42,
        ),
    )

    assert random.getstate() == global_state_before

    assert res_a.best_chromosome == res_b.best_chromosome
    assert res_a.best_fitness == res_b.best_fitness
    assert res_a.assignments == res_b.assignments
    assert res_a.fitness_evaluations == res_b.fitness_evaluations
    assert res_a.generations == res_b.generations
    assert res_a.stop_reason == res_b.stop_reason
    assert [
        (h.generation, h.fitness_evaluations, h.hard_violations, h.soft_penalty)
        for h in res_a.history
    ] == [
        (h.generation, h.fitness_evaluations, h.hard_violations, h.soft_penalty)
        for h in res_b.history
    ]

    # Different seed produces a distinct initial/search trajectory
    res_other = run_ga(
        problem,
        EvolutionConfig(
            population_size=24,
            max_generations=1,
            evaluation_budget=2000,
            seed=99,
        ),
    )
    assert res_other.best_chromosome != res_a.best_chromosome


def test_ga_elitism_guarantees_monotonic_best_fitness() -> None:
    """Elitism ensures best (Hard, Soft) fitness never degrades across generations."""
    problem = _load_sample("sample_large.json")
    result = run_ga(
        problem,
        EvolutionConfig(
            population_size=20,
            max_generations=15,
            evaluation_budget=5000,
            elite_count=2,
            seed=42,
        ),
    )

    assert len(result.history) >= 2
    for prev, curr in zip(result.history, result.history[1:]):
        assert curr.fitness_tuple <= prev.fitness_tuple


@pytest.mark.parametrize("sample_name", ["sample_small.json", "sample_medium.json"])
def test_ga_converges_on_sample_small_and_sample_medium(sample_name: str) -> None:
    """GA finds a feasible schedule and outputs OpenAPI-compliant AlgorithmResult dicts."""
    problem = _load_sample(sample_name)
    result = run_ga(
        problem,
        EvolutionConfig(
            population_size=30,
            max_generations=100,
            evaluation_budget=5000,
            seed=42,
        ),
    )

    assert result.feasible is True
    assert result.best_evaluation.hard_violations == 0
    assert result.fitness_evaluations <= 5000
    assert result.history[0].generation == 0

    payload = result.to_algorithm_result_dict()
    assert set(payload.keys()) == {
        "algorithm",
        "feasible",
        "fitness",
        "constraint_breakdown",
        "assignments",
        "metrics",
        "history",
        "constraint_details",
    }
    assert payload["algorithm"] == "ga"
    assert payload["feasible"] is True
    assert type(payload["fitness"]["hard_violations"]) is int
    assert type(payload["fitness"]["soft_penalty"]) is int
    assert type(payload["metrics"]["elapsed_ms"]) is int
    assert type(payload["metrics"]["generations"]) is int
    assert type(payload["metrics"]["fitness_evaluations"]) is int
    assert type(payload["metrics"]["seed"]) is int


def test_ga_strictly_reduces_hard_clashes_across_generations() -> None:
    """On a tightly constrained problem, GA strictly reduces hard clashes over generations."""
    problem = _build_tight_problem()
    result = run_ga(
        problem,
        EvolutionConfig(
            population_size=16,
            max_generations=80,
            evaluation_budget=5000,
            seed=42,
        ),
    )

    initial_hard = result.history[0].hard_violations
    final_hard = result.history[-1].hard_violations
    assert initial_hard > 0
    assert final_hard < initial_hard
    assert result.best_evaluation.hard_violations == final_hard


def test_ga_stops_on_optimal() -> None:
    """GA stops early with StopReason.OPTIMAL when (0, 0) is achieved."""
    problem = _load_sample("sample_small.json")
    result = run_ga(
        problem,
        EvolutionConfig(
            population_size=20,
            max_generations=200,
            evaluation_budget=5000,
            seed=42,
        ),
    )

    assert result.stop_reason == StopReason.OPTIMAL
    assert result.best_fitness == (0, 0)
    assert result.generations < 200


def test_ga_stops_on_evaluation_budget() -> None:
    """GA never exceeds evaluation_budget and reports StopReason.EVALUATION_BUDGET."""
    problem = _load_sample("sample_large.json")
    result = run_ga(
        problem,
        EvolutionConfig(
            population_size=16,
            max_generations=100,
            evaluation_budget=45,
            seed=42,
        ),
    )

    assert result.stop_reason == StopReason.EVALUATION_BUDGET
    assert result.fitness_evaluations == 45


def test_ga_stops_on_max_generations() -> None:
    """GA terminates with StopReason.MAX_GENERATIONS after running max_generations."""
    problem = _load_sample("sample_large.json")
    result = run_ga(
        problem,
        EvolutionConfig(
            population_size=12,
            max_generations=4,
            evaluation_budget=10000,
            seed=42,
        ),
    )

    assert result.stop_reason == StopReason.MAX_GENERATIONS
    assert result.generations == 4
    assert len(result.history) == 5  # Generations 0..4


def test_ga_cooperative_cancellation_and_progress_snapshots() -> None:
    """Cooperative cancellation halts promptly and on_progress emits valid JobProgress dicts."""
    problem = _load_sample("sample_medium.json")
    snapshots: list[ProgressSnapshot] = []
    checks = 0

    def cancel_after_initial_gen() -> bool:
        nonlocal checks
        checks += 1
        return checks > 25

    mid_cancel = run_ga(
        problem,
        EvolutionConfig(
            population_size=20,
            max_generations=100,
            evaluation_budget=5000,
            seed=42,
        ),
        should_cancel=cancel_after_initial_gen,
        on_progress=snapshots.append,
    )

    assert mid_cancel.stop_reason == StopReason.CANCELLED
    assert mid_cancel.fitness_evaluations >= 1
    assert len(snapshots) == len(mid_cancel.history)
    last_progress = snapshots[-1].to_dict()
    assert set(last_progress.keys()) == {
        "algorithm",
        "generation",
        "max_generations",
        "fitness_evaluations",
        "evaluation_budget",
        "fitness",
        "elapsed_ms",
        "history",
    }
    assert last_progress["algorithm"] == "ga"
    assert last_progress["fitness"] is not None

    # Immediate cancellation before gen 0 still yields valid chromosome, history, and >= 1 eval
    imm_cancel = run_ga(
        problem,
        EvolutionConfig(
            population_size=20,
            max_generations=100,
            evaluation_budget=5000,
            seed=42,
        ),
        should_cancel=lambda: True,
    )
    assert imm_cancel.stop_reason == StopReason.CANCELLED
    assert imm_cancel.fitness_evaluations == 1
    assert len(imm_cancel.history) == 1
    assert len(imm_cancel.assignments) == problem.num_sessions


def test_genetic_operators_behavior_and_clone_safety() -> None:
    """Procedural tournament_selection, uniform_crossover, and mutate preserve invariants."""
    problem = _load_sample("sample_medium.json")
    evaluator = FitnessEvaluator(problem)
    rng = random.Random(42)

    pop = [
        EvaluatedIndividual(
            chromosome=c,
            evaluation=evaluator.evaluate(c, include_details=False),
        )
        for c in (TimetableChromosome.random(problem, rng) for _ in range(10))
    ]

    # Tournament size == len(pop) inspects the entire population and picks the global best.
    best_ind = min(pop, key=lambda ind: ind.fitness_tuple)
    selected = tournament_selection(pop, tournament_size=len(pop), rng=rng)
    assert selected.fitness_tuple == best_ind.fitness_tuple

    p1 = pop[0].chromosome
    p2 = pop[1].chromosome
    no_cx_a, no_cx_b = uniform_crossover(p1, p2, crossover_rate=0.0, rng=rng)
    assert no_cx_a is not p1 and no_cx_b is not p2
    assert no_cx_a == p1 and no_cx_b == p2

    cx_a, cx_b = uniform_crossover(p1, p2, crossover_rate=1.0, rng=rng)
    assert cx_a is not p1 and cx_b is not p2
    assert len(cx_a) == len(p1) and len(cx_b) == len(p2)

    no_mut = mutate(p1, problem, mutation_rate=0.0, rng=rng)
    assert no_mut is not p1 and no_mut == p1

    full_mut = mutate(p1, problem, mutation_rate=1.0, rng=rng)
    assert full_mut is not p1
    full_mut.validate_bounds(problem)


def test_core_layer_has_no_web_imports_or_global_random_calls() -> None:
    """Verify backend/app/core/ has zero web imports and never uses global random.* functions."""
    forbidden_roots = {
        "fastapi",
        "pydantic",
        "starlette",
        "httpx",
        "requests",
        "aiohttp",
    }
    forbidden_prefixes = ("app.services", "app.api")
    forbidden_global_random_attrs = {
        "random",
        "randint",
        "randrange",
        "choice",
        "choices",
        "sample",
        "shuffle",
        "uniform",
        "seed",
        "getstate",
        "setstate",
    }

    py_files = sorted(CORE_DIR.rglob("*.py"))
    assert len(py_files) >= 5

    for py_file in py_files:
        tree = ast.parse(py_file.read_text(encoding="utf-8"), filename=str(py_file))
        for node in ast.walk(tree):
            if isinstance(node, ast.Import):
                for alias in node.names:
                    root = alias.name.split(".")[0]
                    assert root not in forbidden_roots, f"{py_file} imports {alias.name}"
                    assert not alias.name.startswith(forbidden_prefixes), (
                        f"{py_file} imports {alias.name}"
                    )
            elif isinstance(node, ast.ImportFrom):
                module = node.module or ""
                root = module.split(".")[0]
                assert root not in forbidden_roots, f"{py_file} imports {module}"
                assert not module.startswith(forbidden_prefixes), (
                    f"{py_file} imports {module}"
                )
            elif isinstance(node, ast.Call) and isinstance(node.func, ast.Attribute):
                if (
                    isinstance(node.func.value, ast.Name)
                    and node.func.value.id == "random"
                ):
                    assert node.func.attr not in forbidden_global_random_attrs, (
                        f"{py_file} calls global random.{node.func.attr}()"
                    )


def test_ga_mutation_and_result_respect_room_restrictions() -> None:
    problem = _load_sample("swe_faculty.json")
    base = TimetableChromosome.random(problem, random.Random(0))
    for seed in range(5):
        mutate(base, problem, 1.0, random.Random(seed)).validate_bounds(problem)

    result = run_ga(problem, EvolutionConfig(population_size=12, evaluation_budget=100))
    for assignment in result.assignments:
        assert assignment.room_id in problem.courses_by_id[assignment.course_id].allowed_room_ids
