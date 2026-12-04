import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../optimization/models/optimization_models.dart';
import '../../problem_setup/models/problem_models.dart';

typedef CourseCardPalette = ({Color background, Color foreground});

const List<CourseCardPalette> _coursePalettes = <CourseCardPalette>[
  (background: AppColors.courseNavy, foreground: AppColors.onCourseNavy),
  (background: AppColors.courseTeal, foreground: AppColors.onCourseTeal),
  (background: AppColors.courseIndigo, foreground: AppColors.onCourseIndigo),
  (background: AppColors.courseSlate, foreground: AppColors.onCourseSlate),
];

/// Lookup index built from a job's immutable [Problem] snapshot.
class ProblemIndex {
  ProblemIndex(this.problem)
    : coursesById = <String, Course>{for (final c in problem.courses) c.id: c},
      courseIndexById = <String, int>{
        for (var i = 0; i < problem.courses.length; i++)
          problem.courses[i].id: i,
      },
      lecturersById = <String, Lecturer>{
        for (final l in problem.lecturers) l.id: l,
      },
      roomsById = <String, Classroom>{for (final r in problem.rooms) r.id: r},
      groupsById = <String, StudentGroup>{
        for (final g in problem.studentGroups) g.id: g,
      };

  final Problem problem;
  final Map<String, Course> coursesById;
  final Map<String, int> courseIndexById;
  final Map<String, Lecturer> lecturersById;
  final Map<String, Classroom> roomsById;
  final Map<String, StudentGroup> groupsById;

  String courseCodeAndName(String courseId) {
    final course = coursesById[courseId];
    return course == null ? courseId : '${course.id} (${course.name})';
  }

  String courseName(String courseId) => coursesById[courseId]?.name ?? courseId;

  String lecturerName(String lecturerId) =>
      lecturersById[lecturerId]?.name ?? lecturerId;

  String roomName(String roomId) => roomsById[roomId]?.name ?? roomId;

  String groupName(String groupId) => groupsById[groupId]?.name ?? groupId;

  List<String> groupNames(List<String> groupIds) => <String>[
    for (final id in groupIds) groupName(id),
  ];

  CourseCardPalette paletteForCourse(String courseId) {
    final index = courseIndexById[courseId] ?? courseId.hashCode.abs();
    return _coursePalettes[index % _coursePalettes.length];
  }

  String resolveResourceName(ConstraintKind kind, String id) {
    return switch (kind) {
      ConstraintKind.lecturerConflict => lecturerName(id),
      ConstraintKind.roomConflict => roomName(id),
      ConstraintKind.groupConflict => groupName(id),
      ConstraintKind.electiveOverlap =>
        coursesById[id]?.name ?? groupsById[id]?.name ?? id,
      ConstraintKind.studentGap => groupsById[id]?.name ?? id,
    };
  }
}

/// Only lecturer, room, and mandatory group conflicts are hard constraints.
/// Elective overlap and student gap are soft constraints.
bool isHardConstraint(ConstraintKind kind) {
  return switch (kind) {
    ConstraintKind.lecturerConflict ||
    ConstraintKind.roomConflict ||
    ConstraintKind.groupConflict => true,
    ConstraintKind.electiveOverlap || ConstraintKind.studentGap => false,
  };
}

String constraintTypeLabel(ConstraintKind kind) {
  return switch (kind) {
    ConstraintKind.lecturerConflict => 'Lecturer Conflict',
    ConstraintKind.roomConflict => 'Classroom Conflict',
    ConstraintKind.groupConflict => 'Group Conflict',
    ConstraintKind.electiveOverlap => 'Elective Overlap',
    ConstraintKind.studentGap => 'Student Gap',
  };
}

String stopReasonLabel(StopReason reason) {
  return switch (reason) {
    StopReason.optimal => 'Optimal',
    StopReason.evaluationBudget => 'Evaluation Budget',
    StopReason.maxGenerations => 'Max Generations',
    StopReason.cancelled => 'Cancelled',
  };
}

String algorithmShortLabel(AlgorithmType algorithm) {
  return switch (algorithm) {
    AlgorithmType.ga => 'GA',
    AlgorithmType.ma => 'MA',
  };
}

String algorithmFullLabel(AlgorithmType algorithm) {
  return switch (algorithm) {
    AlgorithmType.ga => 'Genetic Algorithm (GA)',
    AlgorithmType.ma => 'Memetic Algorithm (MA)',
  };
}

String modeLabel(OptimizationMode mode) {
  return switch (mode) {
    OptimizationMode.ga => 'GA',
    OptimizationMode.ma => 'MA',
    OptimizationMode.compare => 'GA vs MA',
  };
}

bool isPartialSolution(Job job, AlgorithmResult result) {
  return job.status == JobStatus.cancelled ||
      job.status == JobStatus.failed ||
      result.metrics.stopReason == StopReason.cancelled;
}
