"""Pure Python domain entities for the Faculty Timetable Scheduling Problem."""

from __future__ import annotations

from dataclasses import dataclass
from typing import Any


@dataclass(frozen=True, slots=True)
class Course:
    """Academic course to be scheduled."""

    id: str
    name: str
    department: str

    def to_dict(self) -> dict[str, str]:
        """Serialize to OpenAPI Course schema."""
        return {
            "id": self.id,
            "name": self.name,
            "department": self.department,
        }


@dataclass(frozen=True, slots=True)
class Lecturer:
    """Faculty member assigned to teach one or more courses."""

    id: str
    name: str
    department: str

    def to_dict(self) -> dict[str, str]:
        """Serialize to OpenAPI Lecturer schema."""
        return {
            "id": self.id,
            "name": self.name,
            "department": self.department,
        }


@dataclass(frozen=True, slots=True)
class Classroom:
    """Physical classroom available for scheduling sessions."""

    id: str
    name: str

    def to_dict(self) -> dict[str, str]:
        """Serialize to OpenAPI Classroom schema."""
        return {
            "id": self.id,
            "name": self.name,
        }


@dataclass(frozen=True, slots=True)
class StudentGroup:
    """Fixed cohort of students with a list of mandatory courses."""

    id: str
    name: str
    mandatory_course_ids: tuple[str, ...]

    def __post_init__(self) -> None:
        object.__setattr__(
            self,
            "mandatory_course_ids",
            tuple(self.mandatory_course_ids),
        )

    def to_dict(self) -> dict[str, Any]:
        """Serialize to OpenAPI StudentGroup schema."""
        return {
            "id": self.id,
            "name": self.name,
            "mandatory_course_ids": list(self.mandatory_course_ids),
        }


@dataclass(frozen=True, slots=True)
class ElectivePair:
    """Pair of elective courses that should ideally not overlap in time."""

    course_a: str
    course_b: str

    def as_tuple(self) -> tuple[str, str]:
        """Return ordered pair tuple."""
        return (self.course_a, self.course_b)

    def normalized(self) -> tuple[str, str]:
        """Return canonical sorted pair tuple for unordered comparison."""
        if self.course_a <= self.course_b:
            return (self.course_a, self.course_b)
        return (self.course_b, self.course_a)

    def to_list(self) -> list[str]:
        """Serialize to OpenAPI 2-element ElectivePair array."""
        return [self.course_a, self.course_b]


@dataclass(frozen=True, slots=True)
class WorkingSchedule:
    """Dynamic weekly working days and hourly time slots."""

    days: tuple[str, ...]
    slots: tuple[str, ...]

    def __post_init__(self) -> None:
        object.__setattr__(self, "days", tuple(self.days))
        object.__setattr__(self, "slots", tuple(self.slots))

    @property
    def num_days(self) -> int:
        return len(self.days)

    @property
    def slots_per_day(self) -> int:
        return len(self.slots)

    @property
    def total_weekly_slots(self) -> int:
        return len(self.days) * len(self.slots)

    def to_dict(self) -> dict[str, list[str]]:
        """Serialize to OpenAPI WorkingSchedule schema."""
        return {
            "days": list(self.days),
            "slots": list(self.slots),
        }


@dataclass(frozen=True, slots=True)
class SessionUnit:
    """Atomic 1-hour teaching session derived from the requirements matrix."""

    session_id: str
    index: int
    course_id: str
    lecturer_id: str
    group_ids: tuple[str, ...]
    hour_number: int

    def __post_init__(self) -> None:
        object.__setattr__(self, "group_ids", tuple(self.group_ids))


@dataclass(frozen=True, slots=True)
class ScheduledAssignment:
    """Decoded timetable placement for a single 1-hour session unit."""

    session_id: str
    course_id: str
    lecturer_id: str
    room_id: str
    day: str
    slot: str
    group_ids: tuple[str, ...]

    def __post_init__(self) -> None:
        object.__setattr__(self, "group_ids", tuple(self.group_ids))

    def to_dict(self) -> dict[str, Any]:
        """Serialize to OpenAPI Assignment schema."""
        return {
            "session_id": self.session_id,
            "course_id": self.course_id,
            "lecturer_id": self.lecturer_id,
            "room_id": self.room_id,
            "day": self.day,
            "slot": self.slot,
            "group_ids": list(self.group_ids),
        }
