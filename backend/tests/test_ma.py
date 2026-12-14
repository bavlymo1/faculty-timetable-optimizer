"""Unit tests for TwoPhaseLocalSearch, MemeticAlgorithm, and domain/core layer purity."""

from __future__ import annotations

import ast
import json
import random
from pathlib import Path

import pytest

from app.core.genetic_algorithm import run_ga
from app.core.local_search import two_phase_local_search
from app.core.memetic_algorithm import run_ma
from app.core.models import EvolutionConfig, ProgressSnapshot, StopReason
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
DOMAIN_DIR = REPO_ROOT / "backend" / "app" / "domain"
CORE_DIR = REPO_ROOT / "backend" / "app" / "core"


def _load_sample(name: str) -> TimetableProblem:
    raw = json.loads((SAMPLES_DIR / name).read_text(encoding="utf-8"))
    return TimetableProblem.from_dict(raw)


def _build_tight_problem() -> TimetableProblem:
    """Create a tightly constrained dynamic problem for GA vs MA comparison."""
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
    for lid, course_ids in [
        ("L1", ("C1", "C2")),
        ("L2", ("C3", "C4")),
        ("L3", ("C5", "C6")),
        ("L4", ("C7", "C8")),
    ]:
        for cid in course_ids:
            matrix[lid][cid] = 2

    return TimetableProblem(
        courses=courses,
        lecturers=lecturers,
        rooms=rooms,
        student_groups=groups,
        elective_pairs=[ElectivePair("C1", "C5"), ElectivePair("C2", "C6")],
        requirements_matrix=matrix,
        working_schedule=WorkingSchedule(
            days=("Sunday", "Monday", "Tuesday"),
            slots=("09:00", "10:00", "11:00", "12:00"),
        ),
    )


def test_two_phase_local_search_probe_accounting_and_immutability() -> None:
    """Procedural two_phase_local_search matches FitnessEvaluator, caps budget, and clones input."""
    problem = _load_sample("sample_medium.json")
    evaluator = FitnessEvaluator(problem)
    rng = random.Random(123)
    chrom = TimetableChromosome.random(problem, rng)
    initial_genes = list(chrom.genes)
    initial_eval = evaluator.evaluate(chrom, include_details=False)

    outcome = two_phase_local_search(
        problem=problem,
        chromosome=chrom,
        evaluation=initial_eval,
        evaluator=evaluator,
        rng=rng,
        max_evaluations=40,
        local_search_steps=10,
        candidate_probes=12,
    )

    assert chrom.genes == initial_genes
    assert outcome.chromosome is not chrom
    assert 0 <= outcome.evaluations_used <= 40
    ref = evaluator.evaluate(outcome.chromosome, include_details=False)
    assert outcome.evaluation.hard_violations == ref.hard_violations
    assert outcome.evaluation.breakdown == ref.breakdown
    assert outcome.evaluation.soft_penalty == ref.soft_penalty
    assert outcome.evaluation.fitness_tuple <= initial_eval.fitness_tuple

    # Strict budget cap of 5 probes counts both accepted and rejected evaluations
    tight_prob = _build_tight_problem()
    tight_eval = FitnessEvaluator(tight_prob)
    tight_chrom = TimetableChromosome.random(tight_prob, random.Random(7))
    capped = two_phase_local_search(
        problem=tight_prob,
        chromosome=tight_chrom,
        evaluation=tight_eval.evaluate(tight_chrom, include_details=False),
        evaluator=tight_eval,
        rng=random.Random(7),
        max_evaluations=5,
        local_search_steps=10,
        candidate_probes=12,
    )
    assert capped.evaluations_used <= 5


def test_phase1_conflict_guided_repair_only_mutates_clashing_genes() -> None:
    """Phase 1 strictly reduces Hard(X) while leaving unrelated non-clashing genes untouched."""
    problem = TimetableProblem(
        courses=[
            Course("C1", "C1", "CS"),
            Course("C2", "C2", "CS"),
            Course("C3", "C3", "IS"),
            Course("C4", "C4", "IS"),
        ],
        lecturers=[
            Lecturer("L1", "L1", "CS"),
            Lecturer("L2", "L2", "IS"),
            Lecturer("L3", "L3", "IS"),
        ],
        rooms=[Classroom("R1", "R1"), Classroom("R2", "R2")],
        student_groups=[
            StudentGroup("G1", "G1", ("C1", "C2")),
            StudentGroup("G2", "G2", ("C3",)),
        ],
        elective_pairs=[],
        requirements_matrix={
            "L1": {"C1": 1, "C2": 1, "C3": 0, "C4": 0},
            "L2": {"C1": 0, "C2": 0, "C3": 1, "C4": 0},
            "L3": {"C1": 0, "C2": 0, "C3": 0, "C4": 1},
        },
        working_schedule=WorkingSchedule(
            days=("Sunday", "Monday"),
            slots=("09:00", "10:00", "11:00"),
        ),
    )
    evaluator = FitnessEvaluator(problem)

    # Genes 0 & 1 (L1, C1/C2, G1) clash at Sun 09:00 R1.
    # Genes 2 & 3 (L2/L3) are completely clash-free on Mon 09:00 R1 and Mon 10:00 R2.
    chrom = TimetableChromosome([(0, 0, 0), (0, 0, 0), (1, 0, 0), (1, 1, 1)])
    initial_eval = evaluator.evaluate(chrom, include_details=False)
    assert initial_eval.hard_violations == 3
    assert initial_eval.clashing_indices == frozenset({0, 1})

    outcome = two_phase_local_search(
        problem=problem,
        chromosome=chrom,
        evaluation=initial_eval,
        evaluator=evaluator,
        rng=random.Random(42),
        max_evaluations=100,
        local_search_steps=10,
        candidate_probes=15,
    )

    assert outcome.evaluation.hard_violations < initial_eval.hard_violations
    assert outcome.improvements >= 1
    assert outcome.evaluations_used <= 100
    # Unrelated genes 2 & 3 must remain completely untouched
    assert outcome.chromosome[2] == chrom[2]
    assert outcome.chromosome[3] == chrom[3]
    # Original input chromosome was not mutated in-place
    assert chrom[0] == (0, 0, 0) and chrom[1] == (0, 0, 0)


def test_phase2_soft_hill_climbing_preserves_zero_hard_violations() -> None:
    """Phase 2 reduces Soft(X) on a feasible schedule while strictly maintaining Hard(X') == 0."""
    problem = TimetableProblem(
        courses=[
            Course("C1", "C1", "SE"),
            Course("C2", "C2", "SE"),
            Course("C3", "C3", "IS"),
            Course("C4", "C4", "IS"),
        ],
        lecturers=[
            Lecturer("L1", "L1", "SE"),
            Lecturer("L2", "L2", "SE"),
            Lecturer("L3", "L3", "IS"),
            Lecturer("L4", "L4", "IS"),
        ],
        rooms=[Classroom("R1", "R1"), Classroom("R2", "R2")],
        student_groups=[StudentGroup("G1", "G1", ("C1", "C2"))],
        elective_pairs=[ElectivePair("C3", "C4")],
        requirements_matrix={
            "L1": {"C1": 1, "C2": 0, "C3": 0, "C4": 0},
            "L2": {"C1": 0, "C2": 1, "C3": 0, "C4": 0},
            "L3": {"C1": 0, "C2": 0, "C3": 1, "C4": 0},
            "L4": {"C1": 0, "C2": 0, "C3": 0, "C4": 1},
        },
        working_schedule=WorkingSchedule(
            days=("Sunday", "Monday"),
            slots=("09:00", "10:00", "11:00", "12:00"),
        ),
    )
    evaluator = FitnessEvaluator(problem)

    # Hard = 0, Soft = 7 (2 daily idle gaps for G1 + 1 elective overlap for C3/C4)
    chrom = TimetableChromosome([(0, 0, 0), (0, 3, 0), (1, 0, 0), (1, 0, 1)])
    initial_eval = evaluator.evaluate(chrom, include_details=False)
    assert initial_eval.hard_violations == 0
    assert initial_eval.soft_penalty == 7

    for seed in (1, 7, 42):
        outcome = two_phase_local_search(
            problem=problem,
            chromosome=chrom,
            evaluation=initial_eval,
            evaluator=evaluator,
            rng=random.Random(seed),
            max_evaluations=150,
            local_search_steps=15,
            candidate_probes=12,
        )
        assert outcome.evaluation.hard_violations == 0
        assert outcome.evaluation.feasible is True
        assert outcome.evaluation.soft_penalty < initial_eval.soft_penalty


def test_ma_exact_determinism_without_mutating_global_random() -> None:
    """Running MA twice with identical seed produces identical results without touching global random."""
    problem = _build_tight_problem()

    random.seed(777)
    global_state_before = random.getstate()

    cfg = EvolutionConfig(
        population_size=20,
        max_generations=25,
        evaluation_budget=1500,
        ls_elite_ratio=0.15,
        local_search_steps=10,
        seed=42,
    )
    res_a = run_ma(problem, cfg)
    res_b = run_ma(problem, cfg)

    assert random.getstate() == global_state_before
    assert res_a.algorithm == "ma"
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


def test_ma_budget_accounting_and_all_stopping_criteria() -> None:
    """MA accurately counts local search evaluations and honors all 4 StopReason paths."""
    small_prob = _load_sample("sample_small.json")
    large_prob = _load_sample("sample_large.json")

    # 1. Early stop on optimal (0, 0)
    opt_res = run_ma(
        small_prob,
        EvolutionConfig(
            population_size=20,
            max_generations=100,
            evaluation_budget=5000,
            seed=42,
        ),
    )
    assert opt_res.stop_reason == StopReason.OPTIMAL
    assert opt_res.best_fitness == (0, 0)
    assert opt_res.to_algorithm_result_dict()["algorithm"] == "ma"

    # 2. Strict evaluation_budget cap (including local search probes)
    tight_prob = _build_tight_problem()
    budget_res = run_ma(
        tight_prob,
        EvolutionConfig(
            population_size=16,
            max_generations=100,
            evaluation_budget=28,
            ls_elite_ratio=0.25,
            local_search_steps=15,
            seed=42,
        ),
    )
    assert budget_res.stop_reason == StopReason.EVALUATION_BUDGET
    assert budget_res.fitness_evaluations == 28
    assert budget_res.fitness_evaluations > 16

    # 3. max_generations stop
    maxgen_res = run_ma(
        tight_prob,
        EvolutionConfig(
            population_size=10,
            max_generations=1,
            evaluation_budget=10000,
            ls_elite_ratio=0.15,
            local_search_steps=1,
            seed=42,
        ),
    )
    assert maxgen_res.stop_reason == StopReason.MAX_GENERATIONS
    assert maxgen_res.generations == 1
    assert len(maxgen_res.history) == 2

    # 4. Cooperative cancellation + progress snapshots
    snapshots: list[ProgressSnapshot] = []
    checks = 0

    def cancel_soon() -> bool:
        nonlocal checks
        checks += 1
        return checks > 18

    cancel_res = run_ma(
        large_prob,
        EvolutionConfig(
            population_size=20,
            max_generations=50,
            evaluation_budget=5000,
            seed=42,
        ),
        should_cancel=cancel_soon,
        on_progress=snapshots.append,
    )
    assert cancel_res.stop_reason == StopReason.CANCELLED
    assert cancel_res.fitness_evaluations >= 1
    assert len(snapshots) == len(cancel_res.history)
    assert snapshots[-1].to_dict()["algorithm"] == "ma"


@pytest.mark.parametrize("sample_name", ["sample_small.json", "sample_medium.json"])
def test_ma_matches_or_beats_ga_same_seed_on_samples(sample_name: str) -> None:
    """Under identical seed and budget, MA achieves equal or better (Hard, Soft) than GA."""
    problem = _load_sample(sample_name)
    ga_res = run_ga(
        problem,
        EvolutionConfig(
            population_size=30,
            max_generations=100,
            evaluation_budget=5000,
            seed=42,
        ),
    )
    ma_res = run_ma(
        problem,
        EvolutionConfig(
            population_size=30,
            max_generations=100,
            evaluation_budget=5000,
            ls_elite_ratio=0.15,
            local_search_steps=15,
            seed=42,
        ),
    )

    assert ma_res.best_fitness <= ga_res.best_fitness
    assert ma_res.feasible is True
    assert ma_res.fitness_evaluations <= 5000


def test_ma_outperforms_or_matches_ga_on_tight_problem_same_seed() -> None:
    """On a tightly constrained faculty instance, MA achieves equal or better quality in fewer evals."""
    problem = _build_tight_problem()
    ga_res = run_ga(
        problem,
        EvolutionConfig(
            population_size=24,
            max_generations=40,
            evaluation_budget=2500,
            seed=42,
        ),
    )
    ma_res = run_ma(
        problem,
        EvolutionConfig(
            population_size=24,
            max_generations=40,
            evaluation_budget=2500,
            ls_elite_ratio=0.15,
            local_search_steps=15,
            seed=42,
        ),
    )

    assert ma_res.best_fitness <= ga_res.best_fitness
    assert ma_res.feasible is True
    assert ma_res.fitness_evaluations <= ga_res.fitness_evaluations


def test_domain_and_core_layers_have_zero_web_imports() -> None:
    """Verify neither backend/app/domain/ nor backend/app/core/ imports web or HTTP libraries."""
    forbidden_roots = {
        "fastapi",
        "pydantic",
        "starlette",
        "httpx",
        "requests",
        "aiohttp",
    }

    domain_files = sorted(DOMAIN_DIR.rglob("*.py"))
    core_files = sorted(CORE_DIR.rglob("*.py"))
    assert len(domain_files) == 4
    assert len(core_files) >= 5

    for py_file in (*domain_files, *core_files):
        tree = ast.parse(py_file.read_text(encoding="utf-8"), filename=str(py_file))
        for node in ast.walk(tree):
            if isinstance(node, ast.Import):
                for alias in node.names:
                    root = alias.name.split(".")[0]
                    assert root not in forbidden_roots, f"{py_file} imports {alias.name}"
                    assert not alias.name.startswith(("app.services", "app.api")), (
                        f"{py_file} imports {alias.name}"
                    )
            elif isinstance(node, ast.ImportFrom):
                module = node.module or ""
                root = module.split(".")[0]
                assert root not in forbidden_roots, f"{py_file} imports {module}"
                assert not module.startswith(("app.services", "app.api")), (
                    f"{py_file} imports {module}"
                )


def test_local_search_and_ma_respect_room_restrictions_and_budget() -> None:
    """Both local search phases and MA respect Course.allowed_room_ids and stay within budget."""
    problem = TimetableProblem(
        courses=[
            Course("C1", "Lecture", "SWE", allowed_room_ids=("H1",)),
            Course("C2", "Lab", "SWE", allowed_room_ids=("LAB1",)),
        ],
        lecturers=[Lecturer("L1", "Dr. A", "SWE")],
        rooms=[Classroom("H1", "Hall 1"), Classroom("LAB1", "Lab 1")],
        student_groups=[StudentGroup("G1", "Y1", ("C1", "C2"))],
        elective_pairs=[],
        requirements_matrix={"L1": {"C1": 2, "C2": 1}},
        working_schedule=WorkingSchedule(
            days=("Sunday",),
            slots=("08:00", "10:00", "12:00", "14:00"),
            slot_minutes=120,
        ),
    )
    evaluator = FitnessEvaluator(problem)

    for second_slot, hard in [(0, True), (3, False)]:
        chrom = TimetableChromosome([(0, 0, 0), (0, second_slot, 0), (0, 2, 1)])
        initial = evaluator.evaluate(chrom)
        assert (initial.hard_violations > 0) == hard
        assert not initial.is_optimal
        outcome = two_phase_local_search(
            problem=problem, chromosome=chrom, evaluation=initial, evaluator=evaluator,
            rng=random.Random(7), max_evaluations=50,
        )
        outcome.chromosome.validate_bounds(problem)
        assert 0 < outcome.evaluations_used <= 50

    ma_res = run_ma(
        problem,
        EvolutionConfig(population_size=10, max_generations=20, evaluation_budget=300, seed=42),
    )
    assert ma_res.fitness_evaluations <= 300
    for a in ma_res.assignments:
        assert a.room_id == ("H1" if a.course_id == "C1" else "LAB1")


@pytest.mark.parametrize("run", [run_ga, run_ma])
def test_faculty_counts_every_evaluation_and_repeats(run, monkeypatch):
    problem = _load_sample("swe_faculty.json")
    config = EvolutionConfig(population_size=12, evaluation_budget=101, seed=42)
    evaluate = FitnessEvaluator.evaluate
    calls = 0

    def counted(self, chromosome, **kwargs):
        nonlocal calls
        calls += 1
        chromosome.validate_bounds(problem)
        return evaluate(self, chromosome, **kwargs)

    monkeypatch.setattr(FitnessEvaluator, "evaluate", counted)
    result = run(problem, config)
    assert calls == result.fitness_evaluations == config.evaluation_budget
    assert result.best_evaluation == evaluate(FitnessEvaluator(problem), result.best_chromosome)
    assert run(problem, config).assignments == result.assignments
