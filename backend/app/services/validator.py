"""Pure Python problem and optimization config validation matching Flutter parity."""

from __future__ import annotations

import math
import re
from collections.abc import Mapping, Sequence
from dataclasses import dataclass
from typing import Any

ID_PATTERN = re.compile(r"^[A-Za-z0-9_-]{1,64}$")
SLOT_PATTERN = re.compile(r"^(?:[01][0-9]|2[0-3]):00$")
VALID_DAYS: tuple[str, ...] = (
    "Sunday",
    "Monday",
    "Tuesday",
    "Wednesday",
    "Thursday",
    "Friday",
    "Saturday",
)
_VALID_DAYS_SET = frozenset(VALID_DAYS)


@dataclass(frozen=True, slots=True)
class ValidationIssue:
    """Single validation error or warning aligned with OpenAPI ValidationIssue."""

    code: str
    path: str
    message: str

    def to_dict(self) -> dict[str, str]:
        return {
            "code": self.code,
            "path": self.path,
            "message": self.message,
        }


@dataclass(frozen=True, slots=True)
class ValidationReport:
    """Full validation report aligned with OpenAPI ValidationResult."""

    valid: bool
    session_count: int
    errors: tuple[ValidationIssue, ...]
    warnings: tuple[ValidationIssue, ...]

    def to_dict(self) -> dict[str, Any]:
        return {
            "valid": self.valid,
            "session_count": self.session_count,
            "errors": [issue.to_dict() for issue in self.errors],
            "warnings": [issue.to_dict() for issue in self.warnings],
        }


def _validate_entities(
    *,
    items: Sequence[Mapping[str, Any]],
    collection_path: str,
    label: str,
    require_department: bool,
    errors: list[ValidationIssue],
) -> set[str]:
    if not items:
        errors.append(
            ValidationIssue(
                code="min_items",
                path=collection_path,
                message=f"At least one {label.lower()} is required.",
            )
        )

    seen_ids: set[str] = set()
    for idx, item in enumerate(items):
        item_path = f"{collection_path}[{idx}]"
        entity_id = str(item.get("id", ""))
        if not ID_PATTERN.fullmatch(entity_id):
            errors.append(
                ValidationIssue(
                    code="invalid_id",
                    path=f"{item_path}.id",
                    message=f'{label} ID "{entity_id}" must match {ID_PATTERN.pattern}.',
                )
            )
        elif entity_id in seen_ids:
            errors.append(
                ValidationIssue(
                    code="duplicate_id",
                    path=f"{item_path}.id",
                    message=f'Duplicate {label.lower()} ID "{entity_id}".',
                )
            )
        else:
            seen_ids.add(entity_id)

        name = str(item.get("name", ""))
        if not name.strip():
            errors.append(
                ValidationIssue(
                    code="empty_name",
                    path=f"{item_path}.name",
                    message=f"{label} name must not be empty.",
                )
            )

        if require_department:
            dept = str(item.get("department", ""))
            if not dept.strip():
                errors.append(
                    ValidationIssue(
                        code="empty_department",
                        path=f"{item_path}.department",
                        message=f"{label} department must not be empty.",
                    )
                )

    return seen_ids


def validate_problem(problem_data: Mapping[str, Any]) -> ValidationReport:
    """Validate a Problem dict mirroring Flutter's ProblemValidator."""
    errors: list[ValidationIssue] = []
    warnings: list[ValidationIssue] = []

    courses = list(problem_data.get("courses", ()))
    lecturers = list(problem_data.get("lecturers", ()))
    rooms = list(problem_data.get("rooms", ()))
    student_groups = list(problem_data.get("student_groups", ()))
    elective_pairs = list(problem_data.get("elective_pairs", ()))
    matrix = problem_data.get("requirements_matrix", {})
    schedule = problem_data.get("working_schedule", {})

    course_ids = _validate_entities(
        items=courses,
        collection_path="courses",
        label="Course",
        require_department=True,
        errors=errors,
    )
    lecturer_ids = _validate_entities(
        items=lecturers,
        collection_path="lecturers",
        label="Lecturer",
        require_department=True,
        errors=errors,
    )
    room_ids = _validate_entities(
        items=rooms,
        collection_path="rooms",
        label="Room",
        require_department=False,
        errors=errors,
    )

    for idx, course in enumerate(courses):
        if not isinstance(course, Mapping) or "allowed_room_ids" not in course:
            continue
        allowed = course["allowed_room_ids"]
        path = f"courses[{idx}].allowed_room_ids"
        if not isinstance(allowed, (list, tuple)) or not allowed:
            errors.append(ValidationIssue("min_items", path, "Choose at least one room."))
            continue
        seen_rooms: set[str] = set()
        for j, rid in enumerate(allowed):
            room_path = f"{path}[{j}]"
            if not isinstance(rid, str) or rid not in room_ids:
                errors.append(ValidationIssue("unknown_room", room_path, f'Unknown room "{rid}".'))
            elif rid in seen_rooms:
                errors.append(ValidationIssue("duplicate_room_id", room_path, f'Duplicate room "{rid}".'))
            else:
                seen_rooms.add(rid)

    # --- Matrix validation ---
    course_hours: dict[str, int] = {cid: 0 for cid in course_ids}
    total_positive_sessions = 0

    for lecturer_id in lecturer_ids:
        row = matrix.get(lecturer_id)
        if not isinstance(row, Mapping):
            errors.append(
                ValidationIssue(
                    code="missing_matrix_lecturer",
                    path=f"requirements_matrix.{lecturer_id}",
                    message=f'Requirements matrix is missing row for lecturer "{lecturer_id}".',
                )
            )
            continue

        for course_id in course_ids:
            if course_id not in row:
                errors.append(
                    ValidationIssue(
                        code="missing_matrix_course",
                        path=f"requirements_matrix.{lecturer_id}.{course_id}",
                        message=f'Requirements matrix row "{lecturer_id}" is missing course "{course_id}".',
                    )
                )
                continue
            hours = row[course_id]
            if type(hours) is not int or hours < 0:
                errors.append(
                    ValidationIssue(
                        code="negative_hours",
                        path=f"requirements_matrix.{lecturer_id}.{course_id}",
                        message=f"Session counts must be >= 0 (got {hours}).",
                    )
                )
            else:
                course_hours[course_id] += hours
                total_positive_sessions += hours

        for course_key in row:
            if course_key not in course_ids:
                errors.append(
                    ValidationIssue(
                        code="unknown_matrix_course",
                        path=f"requirements_matrix.{lecturer_id}.{course_key}",
                        message=f'Requirements matrix references unknown course "{course_key}".',
                    )
                )

    if isinstance(matrix, Mapping):
        for lecturer_key in matrix:
            if lecturer_key not in lecturer_ids:
                errors.append(
                    ValidationIssue(
                        code="unknown_matrix_lecturer",
                        path=f"requirements_matrix.{lecturer_key}",
                        message=f'Requirements matrix references unknown lecturer "{lecturer_key}".',
                    )
                )

    if total_positive_sessions < 1:
        errors.append(
            ValidationIssue(
                code="no_sessions",
                path="requirements_matrix",
                message="Problem must require at least 1 scheduled session.",
            )
        )

    # --- Student Groups ---
    seen_group_ids: set[str] = set()
    all_mandatory_courses: set[str] = set()

    for idx, group in enumerate(student_groups):
        group_path = f"student_groups[{idx}]"
        group_id = str(group.get("id", ""))
        if not ID_PATTERN.fullmatch(group_id):
            errors.append(
                ValidationIssue(
                    code="invalid_id",
                    path=f"{group_path}.id",
                    message=f'Student group ID "{group_id}" must match {ID_PATTERN.pattern}.',
                )
            )
        elif group_id in seen_group_ids:
            errors.append(
                ValidationIssue(
                    code="duplicate_id",
                    path=f"{group_path}.id",
                    message=f'Duplicate student group ID "{group_id}".',
                )
            )
        else:
            seen_group_ids.add(group_id)

        group_name = str(group.get("name", ""))
        if not group_name.strip():
            errors.append(
                ValidationIssue(
                    code="empty_name",
                    path=f"{group_path}.name",
                    message="Student group name must not be empty.",
                )
            )

        mandatory = list(group.get("mandatory_course_ids", ()))
        if not mandatory:
            errors.append(
                ValidationIssue(
                    code="min_items",
                    path=f"{group_path}.mandatory_course_ids",
                    message=f'Student group "{group_id}" must have at least one mandatory course.',
                )
            )
            continue

        seen_courses: set[str] = set()
        for c_idx, cid in enumerate(mandatory):
            c_path = f"{group_path}.mandatory_course_ids[{c_idx}]"
            cid_str = str(cid)
            if not ID_PATTERN.fullmatch(cid_str):
                errors.append(
                    ValidationIssue(
                        code="invalid_id",
                        path=c_path,
                        message=f'Course ID "{cid_str}" must match {ID_PATTERN.pattern}.',
                    )
                )
                continue
            if cid_str in seen_courses:
                errors.append(
                    ValidationIssue(
                        code="duplicate_mandatory_course",
                        path=c_path,
                        message=f'Duplicate mandatory course "{cid_str}" in group "{group_id}".',
                    )
                )
                continue
            seen_courses.add(cid_str)
            if cid_str not in course_ids:
                errors.append(
                    ValidationIssue(
                        code="unknown_course",
                        path=c_path,
                        message=f'Group "{group_id}" references unknown course "{cid_str}".',
                    )
                )
                continue

            all_mandatory_courses.add(cid_str)
            if course_hours.get(cid_str, 0) <= 0:
                errors.append(
                    ValidationIssue(
                        code="mandatory_course_zero_hours",
                        path=c_path,
                        message=(
                            f'Mandatory course "{cid_str}" for group "{group_id}" '
                            "has 0 assigned sessions in requirements matrix."
                        ),
                    )
                )

    # --- Elective Pairs ---
    seen_unordered: set[tuple[str, str]] = set()
    for idx, pair in enumerate(elective_pairs):
        pair_path = f"elective_pairs[{idx}]"
        if isinstance(pair, (str, bytes)) or not isinstance(pair, Sequence) or len(pair) != 2:
            errors.append(
                ValidationIssue(
                    code="invalid_elective_pair",
                    path=pair_path,
                    message="Elective pair must contain exactly 2 course IDs.",
                )
            )
            continue
        first = str(pair[0])
        second = str(pair[1])
        first_valid = bool(ID_PATTERN.fullmatch(first))
        second_valid = bool(ID_PATTERN.fullmatch(second))
        if not first_valid:
            errors.append(
                ValidationIssue(
                    code="invalid_id",
                    path=f"{pair_path}[0]",
                    message=f'Course ID "{first}" must match {ID_PATTERN.pattern}.',
                )
            )
        if not second_valid:
            errors.append(
                ValidationIssue(
                    code="invalid_id",
                    path=f"{pair_path}[1]",
                    message=f'Course ID "{second}" must match {ID_PATTERN.pattern}.',
                )
            )
        if first == second:
            errors.append(
                ValidationIssue(
                    code="self_elective_pair",
                    path=pair_path,
                    message=f'Elective pair cannot reference the same course "{first}" twice.',
                )
            )
            continue
        if first_valid and first not in course_ids:
            errors.append(
                ValidationIssue(
                    code="unknown_course",
                    path=f"{pair_path}[0]",
                    message=f'Elective pair references unknown course "{first}".',
                )
            )
        if second_valid and second not in course_ids:
            errors.append(
                ValidationIssue(
                    code="unknown_course",
                    path=f"{pair_path}[1]",
                    message=f'Elective pair references unknown course "{second}".',
                )
            )
        unordered_key = (first, second) if first <= second else (second, first)
        if unordered_key in seen_unordered:
            errors.append(
                ValidationIssue(
                    code="duplicate_elective_pair",
                    path=pair_path,
                    message=f'Duplicate elective pair ("{first}", "{second}").',
                )
            )
        else:
            seen_unordered.add(unordered_key)

    # --- Working Schedule ---
    days = list(schedule.get("days", ())) if isinstance(schedule, Mapping) else []
    slots = list(schedule.get("slots", ())) if isinstance(schedule, Mapping) else []
    duration = schedule.get("slot_minutes", 60) if isinstance(schedule, Mapping) else 60
    if type(duration) is not int or duration not in (60, 120):
        errors.append(ValidationIssue(
            "invalid_slot_minutes", "working_schedule.slot_minutes", "Slot duration must be 60 or 120."
        ))
        duration = 60

    if not days:
        errors.append(
            ValidationIssue(
                code="min_items",
                path="working_schedule.days",
                message="At least one working day is required.",
            )
        )
    else:
        seen_days: set[str] = set()
        for idx, day in enumerate(days):
            day_str = str(day)
            day_path = f"working_schedule.days[{idx}]"
            if day_str not in _VALID_DAYS_SET:
                errors.append(
                    ValidationIssue(
                        code="invalid_day",
                        path=day_path,
                        message=f'Invalid working day "{day_str}".',
                    )
                )
            elif day_str in seen_days:
                errors.append(
                    ValidationIssue(
                        code="duplicate_day",
                        path=day_path,
                        message=f'Duplicate working day "{day_str}".',
                    )
                )
            else:
                seen_days.add(day_str)

    if not slots:
        errors.append(
            ValidationIssue(
                code="min_items",
                path="working_schedule.slots",
                message="At least one time slot is required.",
            )
        )
    else:
        seen_slots: set[str] = set()
        prev_valid_slot: str | None = None
        prev_end_minutes: int | None = None
        reported_unsorted = False
        for idx, slot in enumerate(slots):
            slot_str = str(slot)
            slot_path = f"working_schedule.slots[{idx}]"
            if not SLOT_PATTERN.fullmatch(slot_str):
                errors.append(
                    ValidationIssue(
                        code="invalid_slot",
                        path=slot_path,
                        message=f'Time slot "{slot_str}" must use 24-hour HH:00 format.',
                    )
                )
                continue
            if slot_str in seen_slots:
                errors.append(
                    ValidationIssue(
                        code="duplicate_slot",
                        path=slot_path,
                        message=f'Duplicate time slot "{slot_str}".',
                    )
                )
                continue
            seen_slots.add(slot_str)
            start_minutes = int(slot_str[:2]) * 60
            if start_minutes + duration > 24 * 60:
                errors.append(
                    ValidationIssue(
                        code="slot_exceeds_day",
                        path=slot_path,
                        message=f'Time slot "{slot_str}" with {duration}-minute duration extends past 24:00.',
                    )
                )
            if not reported_unsorted and prev_valid_slot is not None and slot_str <= prev_valid_slot:
                errors.append(
                    ValidationIssue(
                        code="unsorted_slots",
                        path="working_schedule.slots",
                        message="Time slots must be sorted in ascending order.",
                    )
                )
                reported_unsorted = True
            elif prev_end_minutes is not None and start_minutes < prev_end_minutes:
                errors.append(
                    ValidationIssue(
                        code="overlapping_slots",
                        path=slot_path,
                        message=f'Time slot "{slot_str}" overlaps the preceding {duration}-minute slot.',
                    )
                )
            prev_valid_slot = slot_str
            prev_end_minutes = start_minutes + duration

    # --- Capacity & Unscheduled Warnings ---
    total_raw_sessions = 0
    if isinstance(matrix, Mapping):
        for raw_row in matrix.values():
            if isinstance(raw_row, Mapping):
                for val in raw_row.values():
                    if type(val) is int:
                        total_raw_sessions += val

    weekly_slots = len(days) * len(slots)
    total_room_slots = len(rooms) * weekly_slots

    if total_room_slots > 0 and total_raw_sessions > total_room_slots:
        warnings.append(
            ValidationIssue(
                code="room_capacity_exceeded",
                path="requirements_matrix",
                message=(
                    f"Total sessions ({total_raw_sessions}) exceed "
                    f"available room-slots ({total_room_slots})."
                ),
            )
        )

    if weekly_slots > 0 and isinstance(matrix, Mapping):
        for lecturer in lecturers:
            lid = str(lecturer.get("id", ""))
            row = matrix.get(lid)
            if not isinstance(row, Mapping):
                continue
            lec_sessions = sum(
                v for v in row.values() if type(v) is int and v > 0
            )
            if lec_sessions > weekly_slots:
                warnings.append(
                    ValidationIssue(
                        code="lecturer_capacity_exceeded",
                        path=f"requirements_matrix.{lid}",
                        message=(
                            f'Lecturer "{lid}" has {lec_sessions} sessions '
                            f"for {weekly_slots} weekly slots."
                        ),
                    )
                )

        for idx, group in enumerate(student_groups):
            gid = str(group.get("id", ""))
            distinct_courses = set(str(c) for c in group.get("mandatory_course_ids", ()))
            grp_sessions = sum(course_hours.get(cid, 0) for cid in distinct_courses)
            if grp_sessions > weekly_slots:
                warnings.append(
                    ValidationIssue(
                        code="group_capacity_exceeded",
                        path=f"student_groups[{idx}]",
                        message=(
                            f'Group "{gid}" requires {grp_sessions} mandatory sessions '
                            f"for {weekly_slots} weekly slots."
                        ),
                    )
                )

    for idx, course in enumerate(courses):
        cid = str(course.get("id", ""))
        if cid in course_hours and cid not in all_mandatory_courses and course_hours[cid] == 0:
            warnings.append(
                ValidationIssue(
                    code="unscheduled_course",
                    path=f"courses[{idx}]",
                    message=f'Course "{cid}" has 0 assigned sessions in requirements matrix.',
                )
            )

    session_count = max(0, total_raw_sessions)
    return ValidationReport(
        valid=len(errors) == 0,
        session_count=session_count,
        errors=tuple(errors),
        warnings=tuple(warnings),
    )


def validate_config(config_data: Mapping[str, Any]) -> list[ValidationIssue]:
    """Validate OptimizationConfig bounds mirroring Flutter's ConfigValidator."""
    issues: list[ValidationIssue] = []

    def check_int_range(path: str, label: str, value: Any, low: int, high: int) -> None:
        if type(value) is not int or value < low or value > high:
            issues.append(
                ValidationIssue(
                    code="out_of_range",
                    path=path,
                    message=f"{label} must be between {low} and {high} (got {value}).",
                )
            )

    def check_float_range(
        path: str, label: str, value: Any, low: float, high: float
    ) -> None:
        if type(value) not in (int, float) or math.isnan(value) or math.isinf(value) or value < low or value > high:
            issues.append(
                ValidationIssue(
                    code="out_of_range",
                    path=path,
                    message=f"{label} must be between {low} and {high} (got {value}).",
                )
            )

    pop_size = config_data.get("population_size", 80)
    max_gens = config_data.get("max_generations", 200)
    eval_budget = config_data.get("evaluation_budget", 15000)
    crossover_rate = config_data.get("crossover_rate", 0.85)
    mutation_rate = config_data.get("mutation_rate", 0.10)
    tournament_size = config_data.get("tournament_size", 3)
    elite_count = config_data.get("elite_count", 2)
    seed = config_data.get("seed", 42)
    local_search = config_data.get("local_search", {})
    if not isinstance(local_search, Mapping):
        local_search = {}
    elite_fraction = local_search.get("elite_fraction", 0.15)
    max_attempts = local_search.get("max_attempts", 10)

    check_int_range("config.population_size", "Population size", pop_size, 4, 500)
    check_int_range("config.max_generations", "Max generations", max_gens, 1, 5000)
    check_int_range("config.evaluation_budget", "Evaluation budget", eval_budget, 4, 1000000)
    check_float_range("config.crossover_rate", "Crossover rate", crossover_rate, 0.0, 1.0)
    check_float_range("config.mutation_rate", "Mutation rate", mutation_rate, 0.0, 1.0)
    check_int_range("config.tournament_size", "Tournament size", tournament_size, 2, 500)
    check_int_range("config.elite_count", "Elite count", elite_count, 1, 499)
    check_int_range("config.seed", "Seed", seed, 0, 2147483647)
    check_float_range(
        "config.local_search.elite_fraction",
        "Local search elite fraction",
        elite_fraction,
        0.0,
        1.0,
    )
    check_int_range(
        "config.local_search.max_attempts",
        "Local search max attempts",
        max_attempts,
        1,
        100,
    )

    if type(pop_size) is int:
        if type(tournament_size) is int and tournament_size > pop_size:
            issues.append(
                ValidationIssue(
                    code="tournament_exceeds_population",
                    path="config.tournament_size",
                    message=f"Tournament size ({tournament_size}) must be <= population size ({pop_size}).",
                )
            )
        if type(elite_count) is int and elite_count >= pop_size:
            issues.append(
                ValidationIssue(
                    code="elite_exceeds_population",
                    path="config.elite_count",
                    message=f"Elite count ({elite_count}) must be < population size ({pop_size}).",
                )
            )
        if type(eval_budget) is int and eval_budget < pop_size:
            issues.append(
                ValidationIssue(
                    code="budget_below_population",
                    path="config.evaluation_budget",
                    message=f"Evaluation budget ({eval_budget}) must be >= population size ({pop_size}).",
                )
            )

    return issues
