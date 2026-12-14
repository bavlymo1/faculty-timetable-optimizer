"""Dynamic problem definition and session-unit expansion."""

from __future__ import annotations

import random
import re
from collections.abc import Mapping, Sequence
from typing import Any

from .entities import (
    Classroom,
    Course,
    ElectivePair,
    Lecturer,
    SessionUnit,
    StudentGroup,
    WorkingSchedule,
)


SLOT_PATTERN = re.compile(r"^(?:[01][0-9]|2[0-3]):00$")


def slot_interval_error(slot: str, previous: str | None, duration: int) -> str | None:
    start = int(slot[:2]) * 60
    if start + duration > 24 * 60:
        return "slot_exceeds_day"
    if previous is not None and start < int(previous[:2]) * 60 + duration:
        return "overlapping_slots"
    return None


def _require_strict_int(value: Any, context: str) -> int:
    """Verify value is a true int (rejecting bool and float)."""
    if type(value) is not int:
        raise ValueError(f"{context} must be an integer, got {type(value).__name__}.")
    return value


def _ensure_unique_ids(items: Sequence[Any], label: str) -> None:
    seen: set[str] = set()
    for item in items:
        if item.id in seen:
            raise ValueError(f"Duplicate {label} id '{item.id}'.")
        seen.add(item.id)


class TimetableProblem:
    """Immutable faculty timetabling problem constructed dynamically from inputs."""

    def __init__(
        self,
        *,
        courses: Sequence[Course],
        lecturers: Sequence[Lecturer],
        rooms: Sequence[Classroom],
        student_groups: Sequence[StudentGroup],
        elective_pairs: Sequence[ElectivePair],
        requirements_matrix: Mapping[str, Mapping[str, int]],
        working_schedule: WorkingSchedule,
    ) -> None:
        self.courses: tuple[Course, ...] = tuple(courses)
        self.lecturers: tuple[Lecturer, ...] = tuple(lecturers)
        self.rooms: tuple[Classroom, ...] = tuple(rooms)
        self.student_groups: tuple[StudentGroup, ...] = tuple(student_groups)
        self.elective_pairs: tuple[ElectivePair, ...] = tuple(elective_pairs)
        self.working_schedule: WorkingSchedule = working_schedule

        if not self.courses:
            raise ValueError("Problem must contain at least one course.")
        if not self.lecturers:
            raise ValueError("Problem must contain at least one lecturer.")
        if not self.rooms:
            raise ValueError("Problem must contain at least one room.")
        if self.working_schedule.num_days < 1:
            raise ValueError("Working schedule must contain at least one day.")
        if self.working_schedule.slots_per_day < 1:
            raise ValueError("Working schedule must contain at least one slot.")
        if self.working_schedule.slot_minutes is not None and (
            type(self.working_schedule.slot_minutes) is not int
            or self.working_schedule.slot_minutes not in (60, 120)
        ):
            raise ValueError("Working schedule slot_minutes must be 60 or 120.")

        previous = None
        for slot in self.working_schedule.slots:
            if not SLOT_PATTERN.fullmatch(slot):
                raise ValueError(f"Invalid time slot {slot!r}.")
            error = slot_interval_error(slot, previous, self.working_schedule.slot_minutes or 60)
            if error:
                raise ValueError(f"{error}: {slot}")
            previous = slot

        _ensure_unique_ids(self.courses, "course")
        _ensure_unique_ids(self.lecturers, "lecturer")
        _ensure_unique_ids(self.rooms, "room")
        _ensure_unique_ids(self.student_groups, "student_group")

        self.courses_by_id: dict[str, Course] = {c.id: c for c in self.courses}
        self.lecturers_by_id: dict[str, Lecturer] = {l.id: l for l in self.lecturers}

        self.course_index: dict[str, int] = {
            c.id: idx for idx, c in enumerate(self.courses)
        }
        self.lecturer_index: dict[str, int] = {
            l.id: idx for idx, l in enumerate(self.lecturers)
        }
        self.room_index: dict[str, int] = {
            r.id: idx for idx, r in enumerate(self.rooms)
        }
        self.group_index: dict[str, int] = {
            g.id: idx for idx, g in enumerate(self.student_groups)
        }

        course_rooms = {}
        for course in self.courses:
            allowed = course.allowed_room_ids
            if allowed is None:
                continue
            unique_rooms = set(allowed)
            if not allowed or len(unique_rooms) != len(allowed):
                raise ValueError(f"Course '{course.id}' requires a nonempty list of unique rooms.")
            if not unique_rooms.issubset(self.room_index):
                raise ValueError(f"Course '{course.id}' references an unknown room.")
            course_rooms[course.id] = tuple(self.room_index[r] for r in allowed)

        for lecturer_id in requirements_matrix:
            if lecturer_id not in self.lecturers_by_id:
                raise ValueError(
                    f"Requirements matrix references unknown lecturer '{lecturer_id}'."
                )

        normalized_matrix: dict[str, dict[str, int]] = {}
        total_sessions = 0
        for lecturer in self.lecturers:
            raw_row = requirements_matrix.get(lecturer.id, {})
            if not isinstance(raw_row, Mapping):
                raise ValueError(
                    f"Requirements matrix row for '{lecturer.id}' must be a mapping."
                )
            for course_id in raw_row:
                if course_id not in self.courses_by_id:
                    raise ValueError(
                        f"Requirements matrix row '{lecturer.id}' references unknown course '{course_id}'."
                    )
            row: dict[str, int] = {}
            for course in self.courses:
                hours = _require_strict_int(
                    raw_row.get(course.id, 0),
                    f"requirements_matrix[{lecturer.id}][{course.id}]",
                )
                if hours < 0:
                    raise ValueError(
                        f"requirements_matrix[{lecturer.id}][{course.id}] must be >= 0 (got {hours})."
                    )
                row[course.id] = hours
                total_sessions += hours
            normalized_matrix[lecturer.id] = row

        if total_sessions < 1:
            raise ValueError("Problem must require at least 1 scheduled session.")

        self.requirements_matrix: dict[str, dict[str, int]] = normalized_matrix

        course_groups_mut: dict[str, list[str]] = {c.id: [] for c in self.courses}
        for group in self.student_groups:
            seen_group_courses: set[str] = set()
            for course_id in group.mandatory_course_ids:
                if course_id not in self.courses_by_id:
                    raise ValueError(
                        f"StudentGroup '{group.id}' references unknown course '{course_id}'."
                    )
                if course_id not in seen_group_courses:
                    seen_group_courses.add(course_id)
                    course_groups_mut[course_id].append(group.id)

        self.course_to_group_ids: dict[str, tuple[str, ...]] = {
            cid: tuple(gids) for cid, gids in course_groups_mut.items()
        }

        for pair in self.elective_pairs:
            if pair.course_a not in self.courses_by_id:
                raise ValueError(
                    f"ElectivePair references unknown course '{pair.course_a}'."
                )
            if pair.course_b not in self.courses_by_id:
                raise ValueError(
                    f"ElectivePair references unknown course '{pair.course_b}'."
                )
            if pair.course_a == pair.course_b:
                raise ValueError(
                    f"ElectivePair cannot reference course '{pair.course_a}' twice."
                )

        sessions: list[SessionUnit] = []
        session_idx = 0
        for lecturer in self.lecturers:
            row = self.requirements_matrix[lecturer.id]
            for course in self.courses:
                hours = row[course.id]
                group_ids = self.course_to_group_ids[course.id]
                for hour_num in range(1, hours + 1):
                    sessions.append(
                        SessionUnit(
                            session_id=f"S{session_idx + 1}",
                            index=session_idx,
                            course_id=course.id,
                            lecturer_id=lecturer.id,
                            group_ids=group_ids,
                            hour_number=hour_num,
                        )
                    )
                    session_idx += 1

        self.sessions: tuple[SessionUnit, ...] = tuple(sessions)
        self.session_allowed_room_indices = tuple(
            course_rooms.get(session.course_id) for session in self.sessions
        )

    def choose_room_index(self, session_idx: int, rng: random.Random) -> int:
        allowed = self.session_allowed_room_indices[session_idx]
        return rng.randrange(self.num_rooms) if allowed is None else rng.choice(allowed)

    def is_room_allowed(self, session_idx: int, room_idx: int) -> bool:
        allowed = self.session_allowed_room_indices[session_idx]
        return allowed is None or room_idx in allowed

    @property
    def days(self) -> tuple[str, ...]:
        return self.working_schedule.days

    @property
    def slots(self) -> tuple[str, ...]:
        return self.working_schedule.slots

    @property
    def num_days(self) -> int:
        return self.working_schedule.num_days

    @property
    def slots_per_day(self) -> int:
        return self.working_schedule.slots_per_day

    @property
    def num_rooms(self) -> int:
        return len(self.rooms)

    @property
    def num_sessions(self) -> int:
        return len(self.sessions)

    @classmethod
    def from_dict(cls, data: Mapping[str, Any]) -> TimetableProblem:
        """Construct a TimetableProblem from an OpenAPI Problem dictionary."""
        if not isinstance(data, Mapping):
            raise ValueError("Problem payload must be a mapping.")

        for item in data["courses"]:
            if "allowed_room_ids" in item and item["allowed_room_ids"] is None:
                raise ValueError("allowed_room_ids cannot be null.")

        courses = [
            Course(
                id=str(item["id"]),
                name=str(item["name"]),
                department=str(item["department"]),
                allowed_room_ids=item.get("allowed_room_ids"),
            )
            for item in data["courses"]
        ]
        lecturers = [
            Lecturer(
                id=str(item["id"]),
                name=str(item["name"]),
                department=str(item["department"]),
            )
            for item in data["lecturers"]
        ]
        rooms = [
            Classroom(
                id=str(item["id"]),
                name=str(item["name"]),
            )
            for item in data["rooms"]
        ]
        student_groups = [
            StudentGroup(
                id=str(item["id"]),
                name=str(item["name"]),
                mandatory_course_ids=tuple(str(cid) for cid in item["mandatory_course_ids"]),
            )
            for item in data["student_groups"]
        ]

        elective_pairs: list[ElectivePair] = []
        for raw_pair in data["elective_pairs"]:
            if isinstance(raw_pair, str) or not isinstance(raw_pair, Sequence) or len(raw_pair) != 2:
                raise ValueError(
                    f"Each elective_pair must be a 2-element sequence, got {raw_pair!r}."
                )
            elective_pairs.append(
                ElectivePair(course_a=str(raw_pair[0]), course_b=str(raw_pair[1]))
            )

        raw_matrix = data["requirements_matrix"]
        if not isinstance(raw_matrix, Mapping):
            raise ValueError("requirements_matrix must be a mapping.")

        matrix: dict[str, dict[str, int]] = {}
        for lecturer_id, raw_row in raw_matrix.items():
            if not isinstance(raw_row, Mapping):
                raise ValueError(
                    f"requirements_matrix[{lecturer_id!r}] must be a mapping."
                )
            matrix[str(lecturer_id)] = {
                str(course_id): _require_strict_int(
                    hours, f"requirements_matrix[{lecturer_id}][{course_id}]"
                )
                for course_id, hours in raw_row.items()
            }

        raw_ws = data["working_schedule"]
        working_schedule = WorkingSchedule(
            days=tuple(str(d) for d in raw_ws["days"]),
            slots=tuple(str(s) for s in raw_ws["slots"]),
            slot_minutes=(
                _require_strict_int(raw_ws["slot_minutes"], "working_schedule.slot_minutes")
                if "slot_minutes" in raw_ws
                else None
            ),
        )

        return cls(
            courses=courses,
            lecturers=lecturers,
            rooms=rooms,
            student_groups=student_groups,
            elective_pairs=elective_pairs,
            requirements_matrix=matrix,
            working_schedule=working_schedule,
        )

    def to_dict(self) -> dict[str, Any]:
        """Serialize to an OpenAPI Problem dictionary."""
        return {
            "courses": [c.to_dict() for c in self.courses],
            "lecturers": [l.to_dict() for l in self.lecturers],
            "rooms": [r.to_dict() for r in self.rooms],
            "student_groups": [g.to_dict() for g in self.student_groups],
            "elective_pairs": [p.to_list() for p in self.elective_pairs],
            "requirements_matrix": {
                lecturer_id: dict(row)
                for lecturer_id, row in self.requirements_matrix.items()
            },
            "working_schedule": self.working_schedule.to_dict(),
        }
