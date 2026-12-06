"""Guaranteed-solvable dynamic scenario generator for benchmarking and testing."""

from __future__ import annotations

import random
from dataclasses import dataclass

from app.domain import (
    Classroom,
    Course,
    ElectivePair,
    Lecturer,
    StudentGroup,
    TimetableProblem,
    WorkingSchedule,
)

_DEPARTMENTS: tuple[str, ...] = ("CS", "IS", "SE", "AI")
_DEFAULT_DAYS: tuple[str, ...] = (
    "Sunday",
    "Monday",
    "Tuesday",
    "Wednesday",
    "Thursday",
)


@dataclass(frozen=True, slots=True)
class ScenarioPreset:
    num_courses: int
    num_lecturers: int
    num_rooms: int
    num_groups: int
    num_elective_pairs: int
    num_days: int
    slots_per_day: int
    hours_per_course: int


SCENARIO_PRESETS: dict[str, ScenarioPreset] = {
    "small": ScenarioPreset(
        num_courses=6,
        num_lecturers=5,
        num_rooms=3,
        num_groups=3,
        num_elective_pairs=2,
        num_days=5,
        slots_per_day=6,
        hours_per_course=2,
    ),
    "medium": ScenarioPreset(
        num_courses=16,
        num_lecturers=10,
        num_rooms=6,
        num_groups=4,
        num_elective_pairs=5,
        num_days=5,
        slots_per_day=6,
        hours_per_course=2,
    ),
    "large": ScenarioPreset(
        num_courses=30,
        num_lecturers=18,
        num_rooms=10,
        num_groups=6,
        num_elective_pairs=10,
        num_days=5,
        slots_per_day=7,
        hours_per_course=2,
    ),
}


def generate_scenario(
    scale: str = "medium",
    *,
    seed: int = 42,
    num_courses: int | None = None,
    num_lecturers: int | None = None,
    num_rooms: int | None = None,
    num_groups: int | None = None,
    num_elective_pairs: int | None = None,
    num_days: int | None = None,
    slots_per_day: int | None = None,
    hours_per_course: int | None = None,
) -> TimetableProblem:
    """Generate a guaranteed-feasible TimetableProblem using isolated RNG."""
    if scale not in SCENARIO_PRESETS:
        raise ValueError(
            f"Unknown scenario scale '{scale}'. Choose from {tuple(SCENARIO_PRESETS)}."
        )
    preset = SCENARIO_PRESETS[scale]
    rng = random.Random(seed)

    c_count = num_courses if num_courses is not None else preset.num_courses
    l_count = num_lecturers if num_lecturers is not None else preset.num_lecturers
    r_count = num_rooms if num_rooms is not None else preset.num_rooms
    g_count = num_groups if num_groups is not None else preset.num_groups
    p_count = (
        num_elective_pairs
        if num_elective_pairs is not None
        else preset.num_elective_pairs
    )
    d_count = num_days if num_days is not None else preset.num_days
    s_count = slots_per_day if slots_per_day is not None else preset.slots_per_day
    h_per_course = (
        hours_per_course if hours_per_course is not None else preset.hours_per_course
    )

    if c_count < 1 or l_count < 1 or r_count < 1 or g_count < 1:
        raise ValueError("Course, lecturer, room, and group counts must all be >= 1.")
    if not (1 <= d_count <= 7):
        raise ValueError("num_days must be between 1 and 7.")
    if not (1 <= s_count <= 14):
        raise ValueError("slots_per_day must be between 1 and 14.")
    if h_per_course < 1:
        raise ValueError("hours_per_course must be >= 1.")

    weekly_slots = d_count * s_count
    days = _DEFAULT_DAYS[:d_count] if d_count <= len(_DEFAULT_DAYS) else (
        "Sunday",
        "Monday",
        "Tuesday",
        "Wednesday",
        "Thursday",
        "Friday",
        "Saturday",
    )[:d_count]
    slots = tuple(f"{9 + idx:02d}:00" for idx in range(s_count))

    courses = [
        Course(
            id=f"C{i + 1}",
            name=f"Course {i + 1}",
            department=_DEPARTMENTS[i % len(_DEPARTMENTS)],
        )
        for i in range(c_count)
    ]
    lecturers = [
        Lecturer(
            id=f"L{i + 1}",
            name=f"Lecturer {i + 1}",
            department=_DEPARTMENTS[i % len(_DEPARTMENTS)],
        )
        for i in range(l_count)
    ]
    rooms = [Classroom(id=f"R{i + 1}", name=f"Room {i + 1}") for i in range(r_count)]

    matrix: dict[str, dict[str, int]] = {
        l.id: {c.id: 0 for c in courses} for l in lecturers
    }
    lecturer_load: dict[str, int] = {l.id: 0 for l in lecturers}

    # Assign each course to a lecturer respecting weekly_slots capacity.
    shuffled_lecturers = [l.id for l in lecturers]
    for c_idx, course in enumerate(courses):
        rng.shuffle(shuffled_lecturers)
        chosen_lecturer: str | None = None
        for lid in sorted(shuffled_lecturers, key=lambda item: lecturer_load[item]):
            if lecturer_load[lid] + h_per_course <= weekly_slots:
                chosen_lecturer = lid
                break
        if chosen_lecturer is None:
            raise ValueError(
                "Insufficient weekly lecturer capacity for requested scenario size."
            )
        matrix[chosen_lecturer][course.id] = h_per_course
        lecturer_load[chosen_lecturer] += h_per_course

    total_sessions = sum(lecturer_load.values())
    if total_sessions > r_count * weekly_slots:
        raise ValueError(
            f"Total sessions ({total_sessions}) exceed room capacity ({r_count * weekly_slots})."
        )

    # Partition courses cleanly across student groups so every group's hours <= weekly_slots
    # and every group has at least 1 mandatory course.
    group_courses: list[list[str]] = [[] for _ in range(g_count)]
    group_hours: list[int] = [0 for _ in range(g_count)]

    for idx, course in enumerate(courses):
        target_group = idx % g_count
        if group_hours[target_group] + h_per_course <= weekly_slots:
            group_courses[target_group].append(course.id)
            group_hours[target_group] += h_per_course

    # Ensure no empty mandatory_course_ids if c_count < g_count
    for g_idx in range(g_count):
        if not group_courses[g_idx]:
            group_courses[g_idx].append(courses[g_idx % c_count].id)

    student_groups = [
        StudentGroup(
            id=f"G{i + 1}",
            name=f"Group {i + 1}",
            mandatory_course_ids=tuple(group_courses[i]),
        )
        for i in range(g_count)
    ]

    # Build distinct unordered elective pairs avoiding pairs already sharing a mandatory group
    # when possible, so the instance remains cleanly solvable.
    course_group_sets: dict[str, set[int]] = {c.id: set() for c in courses}
    for g_idx, cids in enumerate(group_courses):
        for cid in cids:
            course_group_sets[cid].add(g_idx)

    candidate_pairs: list[tuple[str, str]] = []
    fallback_pairs: list[tuple[str, str]] = []
    for i in range(c_count):
        for j in range(i + 1, c_count):
            ca, cb = courses[i].id, courses[j].id
            if course_group_sets[ca].isdisjoint(course_group_sets[cb]):
                candidate_pairs.append((ca, cb))
            else:
                fallback_pairs.append((ca, cb))

    rng.shuffle(candidate_pairs)
    rng.shuffle(fallback_pairs)
    ordered_pool = candidate_pairs + fallback_pairs
    chosen_pairs = [
        ElectivePair(a, b) for a, b in ordered_pool[: min(p_count, len(ordered_pool))]
    ]

    return TimetableProblem(
        courses=courses,
        lecturers=lecturers,
        rooms=rooms,
        student_groups=student_groups,
        elective_pairs=chosen_pairs,
        requirements_matrix=matrix,
        working_schedule=WorkingSchedule(days=days, slots=slots),
    )
