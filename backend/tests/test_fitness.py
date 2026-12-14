"""Unit tests for the pure Python domain layer and fitness evaluator."""

from __future__ import annotations

import ast
import json
import random
from pathlib import Path

import pytest

from app.domain.chromosome import TimetableChromosome
from app.domain.entities import (
    Classroom,
    Course,
    ElectivePair,
    Lecturer,
    StudentGroup,
    WorkingSchedule,
)
from app.domain.fitness import (
    ConstraintBreakdown,
    ConstraintDetail,
    ConstraintKind,
    FitnessEvaluation,
    FitnessEvaluator,
)
from app.domain.problem import TimetableProblem

REPO_ROOT = Path(__file__).resolve().parents[2]
SAMPLES_DIR = REPO_ROOT / "frontend" / "assets" / "samples"
FIXTURES_DIR = REPO_ROOT / "frontend" / "test" / "fixtures"
DOMAIN_DIR = REPO_ROOT / "backend" / "app" / "domain"


def _build_standard_problem(
    *,
    elective_pairs: tuple[ElectivePair, ...] = (),
) -> TimetableProblem:
    """Create a small dynamic problem with 4 distinct sessions across 2 days x 4 slots."""
    return TimetableProblem(
        courses=[
            Course("C1", "Algorithms", "CS"),
            Course("C2", "Databases", "IS"),
            Course("C3", "Networks", "CS"),
            Course("C4", "Security", "IS"),
        ],
        lecturers=[
            Lecturer("L1", "Dr. Adel", "CS"),
            Lecturer("L2", "Dr. Mona", "IS"),
            Lecturer("L3", "Dr. Tarek", "CS"),
            Lecturer("L4", "Dr. Sara", "IS"),
        ],
        rooms=[
            Classroom("R1", "Hall A"),
            Classroom("R2", "Hall B"),
        ],
        student_groups=[
            StudentGroup("G1", "Level 3 CS", ("C1", "C2")),
            StudentGroup("G2", "Level 3 IS", ("C3",)),
        ],
        elective_pairs=elective_pairs,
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


def test_direct_session_encoding_flattens_matrix_deterministically() -> None:
    """K = sum(M[i, j]) atomic SessionUnit items map deterministically to S1..SK."""
    problem = TimetableProblem(
        courses=[
            Course("C1", "Course 1", "CS"),
            Course("C2", "Course 2", "IS"),
        ],
        lecturers=[
            Lecturer("L1", "Lecturer 1", "CS"),
            Lecturer("L2", "Lecturer 2", "IS"),
        ],
        rooms=[Classroom("R1", "Room 1")],
        student_groups=[
            StudentGroup("G1", "Group 1", ("C1",)),
            StudentGroup("G2", "Group 2", ("C1", "C2")),
        ],
        elective_pairs=[],
        requirements_matrix={
            "L1": {"C1": 2, "C2": 1},
            "L2": {"C1": 0, "C2": 2},
        },
        working_schedule=WorkingSchedule(
            days=("Sunday", "Monday"),
            slots=("09:00", "10:00", "11:00"),
        ),
    )

    assert problem.num_sessions == 5
    assert [(s.session_id, s.index, s.lecturer_id, s.course_id, s.hour_number, s.group_ids) for s in problem.sessions] == [
        ("S1", 0, "L1", "C1", 1, ("G1", "G2")),
        ("S2", 1, "L1", "C1", 2, ("G1", "G2")),
        ("S3", 2, "L1", "C2", 1, ("G2",)),
        ("S4", 3, "L2", "C2", 1, ("G2",)),
        ("S5", 4, "L2", "C2", 2, ("G2",)),
    ]


def test_chromosome_random_determinism_and_decode() -> None:
    """Isolated RNG produces reproducible chromosomes without mutating global random state."""
    problem = _build_standard_problem()

    random.seed(999)
    global_before = random.getstate()

    c1 = TimetableChromosome.random(problem, random.Random(42))
    c2 = TimetableChromosome.random(problem, random.Random(42))
    c3 = TimetableChromosome.random(problem, random.Random(7))

    assert random.getstate() == global_before
    assert c1 == c2
    assert c1 != c3
    assert len(c1) == problem.num_sessions

    cloned = c1.clone()
    assert cloned == c1
    cloned[0] = (1, 3, 1)
    assert cloned != c1

    decoded = c1.decode(problem)
    assert len(decoded) == problem.num_sessions
    for session, assignment in zip(problem.sessions, decoded):
        payload = assignment.to_dict()
        assert set(payload.keys()) == {
            "session_id",
            "course_id",
            "lecturer_id",
            "room_id",
            "day",
            "slot",
            "group_ids",
        }
        assert payload["session_id"] == session.session_id
        assert payload["course_id"] == session.course_id
        assert payload["lecturer_id"] == session.lecturer_id
        assert payload["group_ids"] == list(session.group_ids)
        assert payload["day"] in problem.days
        assert payload["slot"] in problem.slots
        assert payload["room_id"] in {r.id for r in problem.rooms}


def test_chromosome_bounds_validation_rejects_invalid_genes() -> None:
    """Invalid chromosome lengths, out-of-range indices, and bool/float coordinates raise ValueError."""
    problem = _build_standard_problem()

    with pytest.raises(ValueError, match="strictly integer"):
        TimetableChromosome([(True, 0, 0), (0, 1, 0), (1, 0, 0), (1, 1, 0)])  # type: ignore[list-item]

    with pytest.raises(ValueError, match="strictly integer"):
        TimetableChromosome([(0.0, 0, 0), (0, 1, 0), (1, 0, 0), (1, 1, 0)])  # type: ignore[list-item]

    with pytest.raises(ValueError, match="length"):
        TimetableChromosome([(0, 0, 0)]).validate_bounds(problem)

    with pytest.raises(ValueError, match="day_idx"):
        TimetableChromosome([(2, 0, 0), (0, 1, 0), (1, 0, 0), (1, 1, 0)]).validate_bounds(problem)

    with pytest.raises(ValueError, match="slot_idx"):
        TimetableChromosome([(0, 4, 0), (0, 1, 0), (1, 0, 0), (1, 1, 0)]).validate_bounds(problem)

    with pytest.raises(ValueError, match="room_idx"):
        TimetableChromosome([(0, 0, 2), (0, 1, 0), (1, 0, 0), (1, 1, 0)]).validate_bounds(problem)


def test_valid_clash_free_optimal_schedule() -> None:
    """Clash-free schedule with no gaps or elective overlaps yields optimal (0, 0) fitness."""
    problem = _build_standard_problem(elective_pairs=(ElectivePair("C3", "C4"),))
    evaluator = FitnessEvaluator(problem)

    # S1(G1) -> Sun 09:00 R1, S2(G1) -> Sun 10:00 R1 (consecutive, no gap)
    # S3(G2,C3) -> Mon 09:00 R2, S4(C4) -> Mon 10:00 R2 (distinct slots)
    chrom = TimetableChromosome([(0, 0, 0), (0, 1, 0), (1, 0, 1), (1, 1, 1)])
    result = evaluator.evaluate(chrom)

    assert result.hard_violations == 0
    assert result.soft_penalty == 0
    assert result.feasible is True
    assert result.is_optimal is True
    assert result.fitness_tuple == (0, 0)
    assert result.scalar_penalty == 0
    assert result.normalized_fitness == 1.0
    assert result.clashing_indices == frozenset()
    assert result.soft_issue_indices == frozenset()
    assert result.constraint_details == ()
    assert result.breakdown == ConstraintBreakdown(0, 0, 0, 0, 0)


def test_h1_lecturer_clash_isolated() -> None:
    """H1 detects lecturer double-booking and n-1 multiplicity without triggering H2 or H3."""
    problem = TimetableProblem(
        courses=[
            Course("C1", "C1", "CS"),
            Course("C2", "C2", "CS"),
            Course("C3", "C3", "CS"),
        ],
        lecturers=[Lecturer("L1", "Dr. Adel", "CS")],
        rooms=[
            Classroom("R1", "Room 1"),
            Classroom("R2", "Room 2"),
            Classroom("R3", "Room 3"),
        ],
        student_groups=[
            StudentGroup("G1", "G1", ("C1",)),
            StudentGroup("G2", "G2", ("C2",)),
            StudentGroup("G3", "G3", ("C3",)),
        ],
        elective_pairs=[],
        requirements_matrix={"L1": {"C1": 1, "C2": 1, "C3": 1}},
        working_schedule=WorkingSchedule(days=("Sunday",), slots=("09:00", "10:00")),
    )
    evaluator = FitnessEvaluator(problem)

    # 2-way clash: S1 and S2 at Sun 09:00 in distinct rooms R1, R2
    two_way = evaluator.evaluate(TimetableChromosome([(0, 0, 0), (0, 0, 1), (0, 1, 2)]))
    assert two_way.breakdown.lecturer_conflicts == 1
    assert two_way.breakdown.room_conflicts == 0
    assert two_way.breakdown.group_conflicts == 0
    assert two_way.hard_violations == 1
    assert two_way.feasible is False
    assert two_way.clashing_indices == frozenset({0, 1})
    assert two_way.constraint_details == (
        ConstraintDetail(
            kind=ConstraintKind.LECTURER_CONFLICT,
            resource_ids=("L1",),
            day="Sunday",
            slots=("09:00",),
            session_ids=("S1", "S2"),
            count=1,
        ),
    )

    # 3-way clash: S1, S2, S3 all at Sun 09:00 in distinct rooms R1, R2, R3 -> count = 2
    three_way = evaluator.evaluate(TimetableChromosome([(0, 0, 0), (0, 0, 1), (0, 0, 2)]))
    assert three_way.breakdown.lecturer_conflicts == 2
    assert three_way.hard_violations == 2
    assert three_way.clashing_indices == frozenset({0, 1, 2})
    assert three_way.constraint_details[0].count == 2
    assert three_way.constraint_details[0].session_ids == ("S1", "S2", "S3")


def test_h2_room_clash_isolated() -> None:
    """H2 detects classroom double-booking without triggering H1 or H3."""
    problem = _build_standard_problem()
    evaluator = FitnessEvaluator(problem)

    # S1(L1,C1,G1) and S3(L3,C3,G2) both booked in R1 at Sunday 09:00
    chrom = TimetableChromosome([(0, 0, 0), (0, 1, 1), (0, 0, 0), (1, 0, 1)])
    result = evaluator.evaluate(chrom)

    assert result.breakdown.room_conflicts == 1
    assert result.breakdown.lecturer_conflicts == 0
    assert result.breakdown.group_conflicts == 0
    assert result.hard_violations == 1
    assert result.clashing_indices == frozenset({0, 2})
    assert result.constraint_details == (
        ConstraintDetail(
            kind=ConstraintKind.ROOM_CONFLICT,
            resource_ids=("R1",),
            day="Sunday",
            slots=("09:00",),
            session_ids=("S1", "S3"),
            count=1,
        ),
    )


def test_h3_mandatory_group_clash_isolated() -> None:
    """H3 detects mandatory student group overlap without triggering H1 or H2."""
    problem = _build_standard_problem()
    evaluator = FitnessEvaluator(problem)

    # S1(L1,C1,G1) and S2(L2,C2,G1) both scheduled Sunday 09:00 in distinct rooms R1 and R2
    chrom = TimetableChromosome([(0, 0, 0), (0, 0, 1), (1, 0, 0), (1, 1, 1)])
    result = evaluator.evaluate(chrom)

    assert result.breakdown.group_conflicts == 1
    assert result.breakdown.lecturer_conflicts == 0
    assert result.breakdown.room_conflicts == 0
    assert result.hard_violations == 1
    assert result.clashing_indices == frozenset({0, 1})
    assert result.constraint_details == (
        ConstraintDetail(
            kind=ConstraintKind.GROUP_CONFLICT,
            resource_ids=("G1",),
            day="Sunday",
            slots=("09:00",),
            session_ids=("S1", "S2"),
            count=1,
        ),
    )


def test_combined_hard_constraints_h1_h2_h3() -> None:
    """Combined H1 + H2 + H3 violations sum accurately and populate all clashing indices and logs."""
    problem = TimetableProblem(
        courses=[
            Course("C1", "C1", "CS"),
            Course("C2", "C2", "CS"),
        ],
        lecturers=[Lecturer("L1", "Dr. Adel", "CS")],
        rooms=[Classroom("R1", "Hall A")],
        student_groups=[StudentGroup("G1", "Group 1", ("C1", "C2"))],
        elective_pairs=[],
        requirements_matrix={"L1": {"C1": 1, "C2": 1}},
        working_schedule=WorkingSchedule(days=("Sunday",), slots=("09:00", "10:00")),
    )
    result = FitnessEvaluator(problem).evaluate(TimetableChromosome([(0, 0, 0), (0, 0, 0)]))

    assert result.breakdown.lecturer_conflicts == 1
    assert result.breakdown.room_conflicts == 1
    assert result.breakdown.group_conflicts == 1
    assert result.hard_violations == 3
    assert result.clashing_indices == frozenset({0, 1})
    assert [d.kind for d in result.constraint_details] == [
        ConstraintKind.LECTURER_CONFLICT,
        ConstraintKind.ROOM_CONFLICT,
        ConstraintKind.GROUP_CONFLICT,
    ]


def test_s1_elective_overlap_weight_five() -> None:
    """S1 penalizes overlapping elective course pairs with weight 5 while keeping hard_violations == 0."""
    problem = _build_standard_problem(elective_pairs=(ElectivePair("C3", "C4"),))
    evaluator = FitnessEvaluator(problem)

    # S1(G1)->Sun 09:00 R1, S2(G1)->Sun 10:00 R1, S3(L3,C3,G2)->Mon 09:00 R1, S4(L4,C4,())->Mon 09:00 R2
    chrom = TimetableChromosome([(0, 0, 0), (0, 1, 0), (1, 0, 0), (1, 0, 1)])
    result = evaluator.evaluate(chrom)

    assert result.hard_violations == 0
    assert result.feasible is True
    assert result.breakdown.elective_overlaps == 1
    assert result.breakdown.student_gaps == 0
    assert result.soft_penalty == 5
    assert result.soft_issue_indices == frozenset({2, 3})
    assert result.constraint_details == (
        ConstraintDetail(
            kind=ConstraintKind.ELECTIVE_OVERLAP,
            resource_ids=("C3", "C4"),
            day="Monday",
            slots=("09:00",),
            session_ids=("S3", "S4"),
            count=1,
        ),
    )


def test_s2_student_daily_idle_gaps_and_edge_cases() -> None:
    """S2 handles 0/1 session days, consecutive slots, multi-day splits, and multi-gap days."""
    problem = TimetableProblem(
        courses=[
            Course("C1", "C1", "CS"),
            Course("C2", "C2", "CS"),
            Course("C3", "C3", "CS"),
        ],
        lecturers=[
            Lecturer("L1", "L1", "CS"),
            Lecturer("L2", "L2", "CS"),
            Lecturer("L3", "L3", "CS"),
        ],
        rooms=[Classroom("R1", "R1")],
        student_groups=[StudentGroup("G1", "Group 1", ("C1", "C2", "C3"))],
        elective_pairs=[],
        requirements_matrix={
            "L1": {"C1": 1, "C2": 0, "C3": 0},
            "L2": {"C1": 0, "C2": 1, "C3": 0},
            "L3": {"C1": 0, "C2": 0, "C3": 1},
        },
        working_schedule=WorkingSchedule(
            days=("Sunday", "Monday", "Tuesday"),
            slots=("09:00", "10:00", "11:00", "12:00", "13:00"),
        ),
    )
    evaluator = FitnessEvaluator(problem)

    # Edge case 1: 1 session per day across 3 days (and 0 sessions on unused day combos) -> 0 gaps
    split_days = evaluator.evaluate(TimetableChromosome([(0, 0, 0), (1, 4, 0), (2, 2, 0)]))
    assert split_days.breakdown.student_gaps == 0
    assert split_days.soft_penalty == 0
    assert split_days.constraint_details == ()

    # Edge case 2: 3 consecutive sessions on Sunday (09:00, 10:00, 11:00) + 0 on Mon/Tue -> 0 gaps
    consecutive = evaluator.evaluate(TimetableChromosome([(0, 0, 0), (0, 1, 0), (0, 2, 0)]))
    assert consecutive.breakdown.student_gaps == 0
    assert consecutive.soft_penalty == 0

    # Non-consecutive slots on Sunday: {0, 2, 4} -> 2 gaps at 10:00 and 12:00
    gapped = evaluator.evaluate(TimetableChromosome([(0, 0, 0), (0, 2, 0), (0, 4, 0)]))
    assert gapped.hard_violations == 0
    assert gapped.breakdown.student_gaps == 2
    assert gapped.soft_penalty == 2
    assert gapped.soft_issue_indices == frozenset({0, 1, 2})
    assert gapped.constraint_details == (
        ConstraintDetail(
            kind=ConstraintKind.STUDENT_GAP,
            resource_ids=("G1",),
            day="Sunday",
            slots=("10:00", "12:00"),
            session_ids=("S1", "S2", "S3"),
            count=2,
        ),
    )


def test_combined_soft_constraints_s1_and_s2() -> None:
    """Combined S1 (weight 5) and S2 (weight 1) produce exact soft penalty and scalar fitness."""
    problem = _build_standard_problem(elective_pairs=(ElectivePair("C3", "C4"),))
    evaluator = FitnessEvaluator(problem)

    # S1(G1)->Sun 09:00 R1, S2(G1)->Sun 12:00 R1 => G1 slots {0, 3} => 2 gaps (10:00, 11:00)
    # S3(C3)->Mon 09:00 R1, S4(C4)->Mon 09:00 R2 => 1 elective overlap (weight 5)
    chrom = TimetableChromosome([(0, 0, 0), (0, 3, 0), (1, 0, 0), (1, 0, 1)])
    result = evaluator.evaluate(chrom)

    assert result.hard_violations == 0
    assert result.breakdown.elective_overlaps == 1
    assert result.breakdown.student_gaps == 2
    assert result.soft_penalty == 7
    assert result.scalar_penalty == 7
    assert result.normalized_fitness == pytest.approx(1.0 / 8.0)
    assert [d.kind for d in result.constraint_details] == [
        ConstraintKind.ELECTIVE_OVERLAP,
        ConstraintKind.STUDENT_GAP,
    ]


def test_lexicographic_dominance_and_scalar_fitness() -> None:
    """Feasible high-soft-penalty schedules strictly dominate infeasible schedules."""
    feasible_high_soft = FitnessEvaluation(
        hard_violations=0,
        soft_penalty=250,
        breakdown=ConstraintBreakdown(0, 0, 0, 50, 0),
        clashing_indices=frozenset(),
        soft_issue_indices=frozenset({0}),
        constraint_details=(),
    )
    infeasible_zero_soft = FitnessEvaluation(
        hard_violations=1,
        soft_penalty=0,
        breakdown=ConstraintBreakdown(1, 0, 0, 0, 0),
        clashing_indices=frozenset({0, 1}),
        soft_issue_indices=frozenset(),
        constraint_details=(),
    )

    assert feasible_high_soft.is_better_than(infeasible_zero_soft) is True
    assert infeasible_zero_soft.is_better_than(feasible_high_soft) is False
    assert feasible_high_soft.scalar_penalty == 250
    assert infeasible_zero_soft.scalar_penalty == 100
    assert feasible_high_soft.normalized_fitness == pytest.approx(1.0 / 251.0)
    assert infeasible_zero_soft.normalized_fitness == pytest.approx(1.0 / 101.0)


def test_constraint_logs_openapi_alignment_and_fast_mode() -> None:
    """Serialized outputs match OpenAPI schemas and include_details=False preserves counts."""
    problem = _build_standard_problem(elective_pairs=(ElectivePair("C3", "C4"),))
    evaluator = FitnessEvaluator(problem)

    # S1 & S2 clash on G1 at Sun 09:00 (H3=1) in distinct rooms; S3 & S4 overlap at Mon 09:00 (S1=1)
    chrom = TimetableChromosome([(0, 0, 0), (0, 0, 1), (1, 0, 0), (1, 0, 1)])
    full_eval = evaluator.evaluate(chrom, include_details=True)
    fast_eval = evaluator.evaluate(chrom, include_details=False)

    assert fast_eval.hard_violations == full_eval.hard_violations
    assert fast_eval.soft_penalty == full_eval.soft_penalty
    assert fast_eval.breakdown == full_eval.breakdown
    assert fast_eval.clashing_indices == full_eval.clashing_indices
    assert fast_eval.soft_issue_indices == full_eval.soft_issue_indices
    assert fast_eval.constraint_details == ()

    fitness_dict = full_eval.fitness_dict()
    assert set(fitness_dict.keys()) == {"hard_violations", "soft_penalty"}
    assert all(type(v) is int for v in fitness_dict.values())

    breakdown_dict = full_eval.breakdown.to_dict()
    assert set(breakdown_dict.keys()) == {
        "lecturer_conflicts",
        "room_conflicts",
        "group_conflicts",
        "elective_overlaps",
        "student_gaps",
    }
    assert all(type(v) is int for v in breakdown_dict.values())

    assignments = chrom.decode(problem)
    assignment_ids = {a.session_id for a in assignments}
    for detail in full_eval.constraint_details:
        d = detail.to_dict()
        assert set(d.keys()) == {
            "kind",
            "resource_ids",
            "day",
            "slots",
            "session_ids",
            "count",
        }
        assert type(d["count"]) is int and d["count"] >= 1
        assert set(d["session_ids"]).issubset(assignment_ids)
        if detail.kind.is_hard:
            assert d["session_ids"] == ["S1", "S2"]


@pytest.mark.parametrize(
    ("sample_name", "expected_sessions"),
    [
        ("sample_small.json", 4),
        ("sample_medium.json", 24),
    ],
)
def test_sample_small_and_medium_parse_roundtrip_and_evaluate(
    sample_name: str,
    expected_sessions: int,
) -> None:
    """Sample datasets load dynamically, round-trip 1:1, and evaluate cleanly."""
    raw = json.loads((SAMPLES_DIR / sample_name).read_text(encoding="utf-8"))
    problem = TimetableProblem.from_dict(raw)

    assert problem.num_sessions == expected_sessions
    assert problem.to_dict() == raw

    chrom = TimetableChromosome.random(problem, random.Random(42))
    result = FitnessEvaluator(problem).evaluate(chrom)
    assert result.hard_violations == result.breakdown.hard_violations
    assert result.soft_penalty == result.breakdown.soft_penalty
    assert len(chrom.decode(problem)) == expected_sessions

    if sample_name == "sample_small.json":
        fixture = json.loads(
            (FIXTURES_DIR / "comparison_result.json").read_text(encoding="utf-8")
        )
        day_to_idx = {d: i for i, d in enumerate(problem.days)}
        slot_to_idx = {s: i for i, s in enumerate(problem.slots)}
        ga_assignments = fixture["results"]["ga"]["assignments"]
        genes = [
            (
                day_to_idx[item["day"]],
                slot_to_idx[item["slot"]],
                problem.room_index[item["room_id"]],
            )
            for item in ga_assignments
        ]
        fixture_eval = FitnessEvaluator(problem).evaluate(TimetableChromosome(genes))
        assert fixture_eval.hard_violations == 0
        assert fixture_eval.soft_penalty == 0
        assert fixture_eval.is_optimal is True


def test_domain_layer_has_no_web_or_upper_layer_imports() -> None:
    """Verify backend/app/domain/ contains zero FastAPI, Pydantic, HTTP, or upper-layer imports."""
    forbidden_roots = {
        "fastapi",
        "pydantic",
        "starlette",
        "httpx",
        "requests",
        "aiohttp",
    }
    forbidden_prefixes = ("app.core", "app.services", "app.api")

    py_files = sorted(DOMAIN_DIR.glob("*.py"))
    assert len(py_files) == 4

    for py_file in py_files:
        tree = ast.parse(py_file.read_text(encoding="utf-8"), filename=str(py_file))
        for node in ast.walk(tree):
            if isinstance(node, ast.Import):
                for alias in node.names:
                    root = alias.name.split(".")[0]
                    assert root not in forbidden_roots, f"{py_file.name} imports {alias.name}"
                    assert not alias.name.startswith(forbidden_prefixes), (
                        f"{py_file.name} imports {alias.name}"
                    )
            elif isinstance(node, ast.ImportFrom):
                module = node.module or ""
                root = module.split(".")[0]
                assert root not in forbidden_roots, f"{py_file.name} imports {module}"
                assert not module.startswith(forbidden_prefixes), (
                    f"{py_file.name} imports {module}"
                )
                assert node.level <= 1, f"{py_file.name} uses relative parent import"


def _build_room_restricted_problem() -> TimetableProblem:
    return TimetableProblem(
        courses=[
            Course("C1", "Lecture 1", "SWE", allowed_room_ids=("H1",)),
            Course("C2", "Lab 1", "SWE", allowed_room_ids=("LAB1",)),
            Course("C3", "Any Room", "SWE"),
        ],
        lecturers=[Lecturer("L1", "Dr. A", "SWE")],
        rooms=[
            Classroom("H1", "Hall 1"),
            Classroom("LAB1", "Lab 1"),
        ],
        student_groups=[StudentGroup("G1", "Group 1", ("C1", "C2", "C3"))],
        elective_pairs=[],
        requirements_matrix={"L1": {"C1": 1, "C2": 1, "C3": 1}},
        working_schedule=WorkingSchedule(
            days=("Sunday", "Monday"),
            slots=("08:00", "10:00"),
            slot_minutes=120,
        ),
    )


def test_room_restrictions_and_slot_minutes_roundtrip_and_bounds() -> None:
    """Course.allowed_room_ids and WorkingSchedule.slot_minutes round-trip and restrict initialization/bounds."""
    problem = _build_room_restricted_problem()
    serialized = problem.to_dict()
    assert serialized["courses"][0]["allowed_room_ids"] == ["H1"]
    assert "allowed_room_ids" not in serialized["courses"][2]
    assert serialized["working_schedule"]["slot_minutes"] == 120
    assert TimetableProblem.from_dict(serialized).to_dict() == serialized

    for seed in range(10):
        chrom = TimetableChromosome.random(problem, random.Random(seed))
        chrom.validate_bounds(problem)
        assert chrom.genes[0][2] == 0  # C1 -> H1
        assert chrom.genes[1][2] == 1  # C2 -> LAB1

    bad_chrom = TimetableChromosome([(0, 0, 1), (0, 1, 1), (1, 0, 0)])  # C1 in LAB1
    with pytest.raises(ValueError, match="allowed"):
        bad_chrom.validate_bounds(problem)


def test_direct_problem_rejects_invalid_intervals_and_null_rooms():
    data = _build_room_restricted_problem().to_dict()
    for slots in (["08:00", "09:00"], ["23:00"]):
        data["working_schedule"]["slots"] = slots
        with pytest.raises(ValueError, match="slot"):
            TimetableProblem.from_dict(data)
    data["working_schedule"]["slots"] = ["22:00"]
    TimetableProblem.from_dict(data)
    data["courses"][0]["allowed_room_ids"] = None
    with pytest.raises(ValueError, match="allowed_room_ids"):
        TimetableProblem.from_dict(data)


def test_swe_faculty_sample_parses_roundtrips_and_validates() -> None:
    """SWE Faculty dataset loads, round-trips 1:1, and passes validation."""
    from app.services.validator import validate_problem

    raw = json.loads((SAMPLES_DIR / "swe_faculty.json").read_text(encoding="utf-8"))
    report = validate_problem(raw)
    assert report.valid is True
    assert report.errors == ()
    assert report.session_count == 55

    problem = TimetableProblem.from_dict(raw)
    assert problem.to_dict() == raw
    assert problem.working_schedule.slot_minutes == 120
    assert len(problem.lecturers) == 30
    groups = {session.course_id: set(session.group_ids) for session in problem.sessions}
    assert len(groups) == 55
    assert groups["IS451_LAB_Y3"] == {"Y3A", "Y3B"}
    assert groups["IS451_LEC_Y4"] == {"Y4A", "Y4B"}
    assert groups["HUM331_LEC"] == {"Y2"}
    assert groups["CS361_LEC"] == groups["CS361_LAB"] == {"Y4_AI"}
    assert raw["elective_pairs"] == [["CS361_LEC", "HUM331_LEC"], ["CS361_LAB", "HUM331_LEC"]]
    for course in problem.courses:
        expected = {"LAB3", "LAB4", "LAB7", "LABM"} if "_LAB" in course.id else {"H7", "H9", "H10"}
        assert set(course.allowed_room_ids) == expected

    chrom = TimetableChromosome.random(problem, random.Random(42))
    chrom.validate_bounds(problem)

    for i, session in enumerate(problem.sessions):
        if session.course_id in ("CS361_LEC", "CS361_LAB"):
            chrom.genes[i] = (0, 0, chrom.genes[i][2])
    details = FitnessEvaluator(problem).evaluate(chrom).constraint_details
    assert any(d.resource_ids == ("Y4_AI",) for d in details)
