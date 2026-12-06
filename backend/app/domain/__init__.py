"""Pure Python domain layer for the Faculty Timetable Optimizer."""

from .chromosome import Gene, TimetableChromosome
from .entities import (
    Classroom,
    Course,
    ElectivePair,
    Lecturer,
    ScheduledAssignment,
    SessionUnit,
    StudentGroup,
    WorkingSchedule,
)
from .fitness import (
    ELECTIVE_OVERLAP_WEIGHT,
    HARD_PENALTY_WEIGHT,
    STUDENT_GAP_WEIGHT,
    ConstraintBreakdown,
    ConstraintDetail,
    ConstraintKind,
    FitnessEvaluation,
    FitnessEvaluator,
    compare_fitness,
    evaluate_chromosome,
)
from .problem import TimetableProblem

__all__ = [
    "Classroom",
    "Course",
    "ElectivePair",
    "Lecturer",
    "ScheduledAssignment",
    "SessionUnit",
    "StudentGroup",
    "WorkingSchedule",
    "TimetableProblem",
    "Gene",
    "TimetableChromosome",
    "HARD_PENALTY_WEIGHT",
    "ELECTIVE_OVERLAP_WEIGHT",
    "STUDENT_GAP_WEIGHT",
    "ConstraintKind",
    "ConstraintBreakdown",
    "ConstraintDetail",
    "FitnessEvaluation",
    "FitnessEvaluator",
    "compare_fitness",
    "evaluate_chromosome",
]
