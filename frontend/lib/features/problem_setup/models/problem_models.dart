import 'package:flutter/foundation.dart';

import '../../../core/utils/json_helpers.dart';

@immutable
class Course {
  const Course({
    required this.id,
    required this.name,
    required this.department,
    this.allowedRoomIds,
  });

  final String id;
  final String name;
  final String department;
  final List<String>? allowedRoomIds;

  Course copyWith({
    String? id,
    String? name,
    String? department,
    List<String>? allowedRoomIds,
  }) {
    return Course(
      id: id ?? this.id,
      name: name ?? this.name,
      department: department ?? this.department,
      allowedRoomIds: allowedRoomIds ?? this.allowedRoomIds,
    );
  }

  factory Course.fromJson(Object? json, [String path = 'course']) {
    final map = JsonParse.requireMap(json, path);
    return Course(
      id: JsonParse.requireString(
        JsonParse.requireField(map, 'id', path),
        '$path.id',
      ),
      name: JsonParse.requireString(
        JsonParse.requireField(map, 'name', path),
        '$path.name',
      ),
      department: JsonParse.requireString(
        JsonParse.requireField(map, 'department', path),
        '$path.department',
      ),
      allowedRoomIds: map.containsKey('allowed_room_ids')
          ? List<String>.unmodifiable(
              JsonParse.requireStringList(
                map['allowed_room_ids'],
                '$path.allowed_room_ids',
              ),
            )
          : null,
    );
  }

  JsonMap toJson() => <String, dynamic>{
    'id': id,
    'name': name,
    'department': department,
    if (allowedRoomIds != null)
      'allowed_room_ids': List<String>.from(allowedRoomIds!),
  };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Course &&
          other.id == id &&
          other.name == name &&
          other.department == department &&
          listEquals(other.allowedRoomIds, allowedRoomIds);

  @override
  int get hashCode => Object.hash(
    id,
    name,
    department,
    allowedRoomIds == null ? null : Object.hashAll(allowedRoomIds!),
  );
}

@immutable
class Lecturer {
  const Lecturer({
    required this.id,
    required this.name,
    required this.department,
  });

  final String id;
  final String name;
  final String department;

  Lecturer copyWith({String? id, String? name, String? department}) {
    return Lecturer(
      id: id ?? this.id,
      name: name ?? this.name,
      department: department ?? this.department,
    );
  }

  factory Lecturer.fromJson(Object? json, [String path = 'lecturer']) {
    final map = JsonParse.requireMap(json, path);
    return Lecturer(
      id: JsonParse.requireString(
        JsonParse.requireField(map, 'id', path),
        '$path.id',
      ),
      name: JsonParse.requireString(
        JsonParse.requireField(map, 'name', path),
        '$path.name',
      ),
      department: JsonParse.requireString(
        JsonParse.requireField(map, 'department', path),
        '$path.department',
      ),
    );
  }

  JsonMap toJson() => <String, dynamic>{
    'id': id,
    'name': name,
    'department': department,
  };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Lecturer &&
          other.id == id &&
          other.name == name &&
          other.department == department;

  @override
  int get hashCode => Object.hash(id, name, department);
}

@immutable
class Classroom {
  const Classroom({required this.id, required this.name});

  final String id;
  final String name;

  Classroom copyWith({String? id, String? name}) {
    return Classroom(id: id ?? this.id, name: name ?? this.name);
  }

  factory Classroom.fromJson(Object? json, [String path = 'room']) {
    final map = JsonParse.requireMap(json, path);
    return Classroom(
      id: JsonParse.requireString(
        JsonParse.requireField(map, 'id', path),
        '$path.id',
      ),
      name: JsonParse.requireString(
        JsonParse.requireField(map, 'name', path),
        '$path.name',
      ),
    );
  }

  JsonMap toJson() => <String, dynamic>{'id': id, 'name': name};

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Classroom && other.id == id && other.name == name;

  @override
  int get hashCode => Object.hash(id, name);
}

@immutable
class StudentGroup {
  const StudentGroup({
    required this.id,
    required this.name,
    required this.mandatoryCourseIds,
  });

  final String id;
  final String name;
  final List<String> mandatoryCourseIds;

  StudentGroup copyWith({
    String? id,
    String? name,
    List<String>? mandatoryCourseIds,
  }) {
    return StudentGroup(
      id: id ?? this.id,
      name: name ?? this.name,
      mandatoryCourseIds: mandatoryCourseIds ?? this.mandatoryCourseIds,
    );
  }

  factory StudentGroup.fromJson(Object? json, [String path = 'student_group']) {
    final map = JsonParse.requireMap(json, path);
    return StudentGroup(
      id: JsonParse.requireString(
        JsonParse.requireField(map, 'id', path),
        '$path.id',
      ),
      name: JsonParse.requireString(
        JsonParse.requireField(map, 'name', path),
        '$path.name',
      ),
      mandatoryCourseIds: List<String>.unmodifiable(
        JsonParse.requireStringList(
          JsonParse.requireField(map, 'mandatory_course_ids', path),
          '$path.mandatory_course_ids',
        ),
      ),
    );
  }

  JsonMap toJson() => <String, dynamic>{
    'id': id,
    'name': name,
    'mandatory_course_ids': List<String>.from(mandatoryCourseIds),
  };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is StudentGroup &&
          other.id == id &&
          other.name == name &&
          listEquals(other.mandatoryCourseIds, mandatoryCourseIds);

  @override
  int get hashCode => Object.hash(id, name, Object.hashAll(mandatoryCourseIds));
}

@immutable
class ElectivePair {
  const ElectivePair({required this.first, required this.second});

  final String first;
  final String second;

  ElectivePair copyWith({String? first, String? second}) {
    return ElectivePair(
      first: first ?? this.first,
      second: second ?? this.second,
    );
  }

  factory ElectivePair.fromJson(Object? json, [String path = 'elective_pair']) {
    final list = JsonParse.requireList(json, path);
    if (list.length != 2) {
      throw FormatException('Expected 2-element array at "$path".');
    }
    return ElectivePair(
      first: JsonParse.requireString(list[0], '$path[0]'),
      second: JsonParse.requireString(list[1], '$path[1]'),
    );
  }

  List<String> toJson() => <String>[first, second];

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ElectivePair && other.first == first && other.second == second;

  @override
  int get hashCode => Object.hash(first, second);
}

@immutable
class WorkingSchedule {
  const WorkingSchedule({
    required this.days,
    required this.slots,
    this.slotMinutes,
  });

  static const List<String> validDays = <String>[
    'Sunday',
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
  ];

  final List<String> days;
  final List<String> slots;
  final int? slotMinutes;

  int get effectiveSlotMinutes => slotMinutes ?? 60;

  WorkingSchedule copyWith({
    List<String>? days,
    List<String>? slots,
    int? slotMinutes,
  }) {
    return WorkingSchedule(
      days: days ?? this.days,
      slots: slots ?? this.slots,
      slotMinutes: slotMinutes ?? this.slotMinutes,
    );
  }

  factory WorkingSchedule.fromJson(
    Object? json, [
    String path = 'working_schedule',
  ]) {
    final map = JsonParse.requireMap(json, path);
    return WorkingSchedule(
      days: List<String>.unmodifiable(
        JsonParse.requireStringList(
          JsonParse.requireField(map, 'days', path),
          '$path.days',
        ),
      ),
      slots: List<String>.unmodifiable(
        JsonParse.requireStringList(
          JsonParse.requireField(map, 'slots', path),
          '$path.slots',
        ),
      ),
      slotMinutes: map.containsKey('slot_minutes')
          ? JsonParse.requireInt(map['slot_minutes'], '$path.slot_minutes')
          : null,
    );
  }

  JsonMap toJson() => <String, dynamic>{
    'days': List<String>.from(days),
    'slots': List<String>.from(slots),
    if (slotMinutes != null) 'slot_minutes': slotMinutes,
  };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is WorkingSchedule &&
          listEquals(other.days, days) &&
          listEquals(other.slots, slots) &&
          other.slotMinutes == slotMinutes;

  @override
  int get hashCode =>
      Object.hash(Object.hashAll(days), Object.hashAll(slots), slotMinutes);
}

@immutable
class Problem {
  const Problem({
    required this.courses,
    required this.lecturers,
    required this.rooms,
    required this.studentGroups,
    required this.electivePairs,
    required this.requirementsMatrix,
    required this.workingSchedule,
  });

  final List<Course> courses;
  final List<Lecturer> lecturers;
  final List<Classroom> rooms;
  final List<StudentGroup> studentGroups;
  final List<ElectivePair> electivePairs;
  final Map<String, Map<String, int>> requirementsMatrix;
  final WorkingSchedule workingSchedule;

  int get totalSessions {
    var total = 0;
    for (final row in requirementsMatrix.values) {
      for (final hours in row.values) {
        total += hours;
      }
    }
    return total;
  }

  int get totalTeachingHours =>
      totalSessions * (workingSchedule.effectiveSlotMinutes ~/ 60);

  Problem copyWith({
    List<Course>? courses,
    List<Lecturer>? lecturers,
    List<Classroom>? rooms,
    List<StudentGroup>? studentGroups,
    List<ElectivePair>? electivePairs,
    Map<String, Map<String, int>>? requirementsMatrix,
    WorkingSchedule? workingSchedule,
  }) {
    return Problem(
      courses: courses ?? this.courses,
      lecturers: lecturers ?? this.lecturers,
      rooms: rooms ?? this.rooms,
      studentGroups: studentGroups ?? this.studentGroups,
      electivePairs: electivePairs ?? this.electivePairs,
      requirementsMatrix: requirementsMatrix ?? this.requirementsMatrix,
      workingSchedule: workingSchedule ?? this.workingSchedule,
    );
  }

  factory Problem.fromJson(Object? json, [String path = 'problem']) {
    final map = JsonParse.requireMap(json, path);

    final courses = List<Course>.unmodifiable(
      JsonParse.requireObjectList(
        JsonParse.requireField(map, 'courses', path),
        '$path.courses',
        Course.fromJson,
      ),
    );
    final lecturers = List<Lecturer>.unmodifiable(
      JsonParse.requireObjectList(
        JsonParse.requireField(map, 'lecturers', path),
        '$path.lecturers',
        Lecturer.fromJson,
      ),
    );
    final rooms = List<Classroom>.unmodifiable(
      JsonParse.requireObjectList(
        JsonParse.requireField(map, 'rooms', path),
        '$path.rooms',
        Classroom.fromJson,
      ),
    );
    final studentGroups = List<StudentGroup>.unmodifiable(
      JsonParse.requireObjectList(
        JsonParse.requireField(map, 'student_groups', path),
        '$path.student_groups',
        StudentGroup.fromJson,
      ),
    );

    final rawPairs = JsonParse.requireList(
      JsonParse.requireField(map, 'elective_pairs', path),
      '$path.elective_pairs',
    );
    final electivePairs = List<ElectivePair>.unmodifiable(<ElectivePair>[
      for (var i = 0; i < rawPairs.length; i++)
        ElectivePair.fromJson(rawPairs[i], '$path.elective_pairs[$i]'),
    ]);

    final rawMatrix = JsonParse.requireMap(
      JsonParse.requireField(map, 'requirements_matrix', path),
      '$path.requirements_matrix',
    );
    final matrix = <String, Map<String, int>>{};
    for (final lecturerEntry in rawMatrix.entries) {
      final rowPath = '$path.requirements_matrix.${lecturerEntry.key}';
      final rawRow = JsonParse.requireMap(lecturerEntry.value, rowPath);
      final parsedRow = <String, int>{};
      for (final courseEntry in rawRow.entries) {
        parsedRow[courseEntry.key] = JsonParse.requireInt(
          courseEntry.value,
          '$rowPath.${courseEntry.key}',
        );
      }
      matrix[lecturerEntry.key] = Map<String, int>.unmodifiable(parsedRow);
    }

    final workingSchedule = WorkingSchedule.fromJson(
      JsonParse.requireField(map, 'working_schedule', path),
      '$path.working_schedule',
    );

    return Problem(
      courses: courses,
      lecturers: lecturers,
      rooms: rooms,
      studentGroups: studentGroups,
      electivePairs: electivePairs,
      requirementsMatrix: Map<String, Map<String, int>>.unmodifiable(matrix),
      workingSchedule: workingSchedule,
    );
  }

  JsonMap toJson() => <String, dynamic>{
    'courses': <JsonMap>[for (final c in courses) c.toJson()],
    'lecturers': <JsonMap>[for (final l in lecturers) l.toJson()],
    'rooms': <JsonMap>[for (final r in rooms) r.toJson()],
    'student_groups': <JsonMap>[for (final g in studentGroups) g.toJson()],
    'elective_pairs': <List<String>>[for (final p in electivePairs) p.toJson()],
    'requirements_matrix': <String, Map<String, int>>{
      for (final entry in requirementsMatrix.entries)
        entry.key: Map<String, int>.from(entry.value),
    },
    'working_schedule': workingSchedule.toJson(),
  };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Problem &&
          listEquals(other.courses, courses) &&
          listEquals(other.lecturers, lecturers) &&
          listEquals(other.rooms, rooms) &&
          listEquals(other.studentGroups, studentGroups) &&
          listEquals(other.electivePairs, electivePairs) &&
          JsonParse.nestedIntMapEquals(
            other.requirementsMatrix,
            requirementsMatrix,
          ) &&
          other.workingSchedule == workingSchedule;

  @override
  int get hashCode => Object.hash(
    Object.hashAll(courses),
    Object.hashAll(lecturers),
    Object.hashAll(rooms),
    Object.hashAll(studentGroups),
    Object.hashAll(electivePairs),
    requirementsMatrix.length,
    workingSchedule,
  );
}

@immutable
class ValidationIssue {
  const ValidationIssue({
    required this.code,
    required this.path,
    required this.message,
  });

  final String code;
  final String path;
  final String message;

  factory ValidationIssue.fromJson(Object? json, [String path = 'issue']) {
    final map = JsonParse.requireMap(json, path);
    return ValidationIssue(
      code: JsonParse.requireString(
        JsonParse.requireField(map, 'code', path),
        '$path.code',
      ),
      path: JsonParse.requireString(
        JsonParse.requireField(map, 'path', path),
        '$path.path',
      ),
      message: JsonParse.requireString(
        JsonParse.requireField(map, 'message', path),
        '$path.message',
      ),
    );
  }

  JsonMap toJson() => <String, dynamic>{
    'code': code,
    'path': path,
    'message': message,
  };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ValidationIssue &&
          other.code == code &&
          other.path == path &&
          other.message == message;

  @override
  int get hashCode => Object.hash(code, path, message);
}

@immutable
class ValidationResult {
  const ValidationResult({
    required this.valid,
    required this.sessionCount,
    required this.errors,
    required this.warnings,
  });

  final bool valid;
  final int sessionCount;
  final List<ValidationIssue> errors;
  final List<ValidationIssue> warnings;

  factory ValidationResult.fromJson(
    Object? json, [
    String path = 'validation_result',
  ]) {
    final map = JsonParse.requireMap(json, path);
    return ValidationResult(
      valid: JsonParse.requireBool(
        JsonParse.requireField(map, 'valid', path),
        '$path.valid',
      ),
      sessionCount: JsonParse.requireInt(
        JsonParse.requireField(map, 'session_count', path),
        '$path.session_count',
      ),
      errors: List<ValidationIssue>.unmodifiable(
        JsonParse.requireObjectList(
          JsonParse.requireField(map, 'errors', path),
          '$path.errors',
          ValidationIssue.fromJson,
        ),
      ),
      warnings: List<ValidationIssue>.unmodifiable(
        JsonParse.requireObjectList(
          JsonParse.requireField(map, 'warnings', path),
          '$path.warnings',
          ValidationIssue.fromJson,
        ),
      ),
    );
  }

  JsonMap toJson() => <String, dynamic>{
    'valid': valid,
    'session_count': sessionCount,
    'errors': <JsonMap>[for (final e in errors) e.toJson()],
    'warnings': <JsonMap>[for (final w in warnings) w.toJson()],
  };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ValidationResult &&
          other.valid == valid &&
          other.sessionCount == sessionCount &&
          listEquals(other.errors, errors) &&
          listEquals(other.warnings, warnings);

  @override
  int get hashCode => Object.hash(
    valid,
    sessionCount,
    Object.hashAll(errors),
    Object.hashAll(warnings),
  );
}

abstract final class ProblemValidator {
  static final RegExp idPattern = RegExp(r'^[A-Za-z0-9_-]{1,64}$');
  static final RegExp slotPattern = RegExp(r'^(?:[01][0-9]|2[0-3]):00$');
  static final Set<String> _validDaysSet = WorkingSchedule.validDays.toSet();

  static ValidationResult validate(Problem problem) {
    final errors = <ValidationIssue>[];
    final warnings = <ValidationIssue>[];

    final courseIds = _validateEntities(
      items: problem.courses,
      collectionPath: 'courses',
      label: 'Course',
      getId: (c) => c.id,
      getName: (c) => c.name,
      getDepartment: (c) => c.department,
      errors: errors,
    );

    final lecturerIds = _validateEntities(
      items: problem.lecturers,
      collectionPath: 'lecturers',
      label: 'Lecturer',
      getId: (l) => l.id,
      getName: (l) => l.name,
      getDepartment: (l) => l.department,
      errors: errors,
    );

    final roomIds = _validateEntities(
      items: problem.rooms,
      collectionPath: 'rooms',
      label: 'Room',
      getId: (r) => r.id,
      getName: (r) => r.name,
      errors: errors,
    );

    _validateCourseRoomRestrictions(
      courses: problem.courses,
      roomIds: roomIds,
      errors: errors,
    );

    final courseHours = _validateMatrix(
      problem: problem,
      courseIds: courseIds,
      lecturerIds: lecturerIds,
      errors: errors,
    );

    final mandatoryCourses = _validateGroups(
      groups: problem.studentGroups,
      courseIds: courseIds,
      courseHours: courseHours,
      errors: errors,
    );

    _validateElectivePairs(
      pairs: problem.electivePairs,
      courseIds: courseIds,
      errors: errors,
    );

    _validateSchedule(problem.workingSchedule, errors);

    _collectCapacityWarnings(
      problem: problem,
      courseHours: courseHours,
      mandatoryCourses: mandatoryCourses,
      warnings: warnings,
    );

    final sessionCount = problem.totalSessions < 0 ? 0 : problem.totalSessions;
    return ValidationResult(
      valid: errors.isEmpty,
      sessionCount: sessionCount,
      errors: List<ValidationIssue>.unmodifiable(errors),
      warnings: List<ValidationIssue>.unmodifiable(warnings),
    );
  }

  static Set<String> _validateEntities<T>({
    required List<T> items,
    required String collectionPath,
    required String label,
    required String Function(T) getId,
    required String Function(T) getName,
    String Function(T)? getDepartment,
    required List<ValidationIssue> errors,
  }) {
    if (items.isEmpty) {
      errors.add(
        ValidationIssue(
          code: 'min_items',
          path: collectionPath,
          message: 'At least one ${label.toLowerCase()} is required.',
        ),
      );
    }

    final seenIds = <String>{};
    for (var i = 0; i < items.length; i++) {
      final item = items[i];
      final itemPath = '$collectionPath[$i]';
      final id = getId(item);
      if (!idPattern.hasMatch(id)) {
        errors.add(
          ValidationIssue(
            code: 'invalid_id',
            path: '$itemPath.id',
            message: '$label ID "$id" must match ${idPattern.pattern}.',
          ),
        );
      } else if (!seenIds.add(id)) {
        errors.add(
          ValidationIssue(
            code: 'duplicate_id',
            path: '$itemPath.id',
            message: 'Duplicate ${label.toLowerCase()} ID "$id".',
          ),
        );
      }

      if (getName(item).trim().isEmpty) {
        errors.add(
          ValidationIssue(
            code: 'empty_name',
            path: '$itemPath.name',
            message: '$label name must not be empty.',
          ),
        );
      }

      if (getDepartment != null && getDepartment(item).trim().isEmpty) {
        errors.add(
          ValidationIssue(
            code: 'empty_department',
            path: '$itemPath.department',
            message: '$label department must not be empty.',
          ),
        );
      }
    }
    return seenIds;
  }

  static Map<String, int> _validateMatrix({
    required Problem problem,
    required Set<String> courseIds,
    required Set<String> lecturerIds,
    required List<ValidationIssue> errors,
  }) {
    final matrix = problem.requirementsMatrix;
    final courseHours = <String, int>{for (final cId in courseIds) cId: 0};
    var totalSessions = 0;

    for (final lecturerId in lecturerIds) {
      final row = matrix[lecturerId];
      if (row == null) {
        errors.add(
          ValidationIssue(
            code: 'missing_matrix_lecturer',
            path: 'requirements_matrix.$lecturerId',
            message:
                'Requirements matrix is missing row for lecturer "$lecturerId".',
          ),
        );
        continue;
      }

      for (final courseId in courseIds) {
        if (!row.containsKey(courseId)) {
          errors.add(
            ValidationIssue(
              code: 'missing_matrix_course',
              path: 'requirements_matrix.$lecturerId.$courseId',
              message:
                  'Requirements matrix row "$lecturerId" is missing course "$courseId".',
            ),
          );
          continue;
        }
        final hours = row[courseId]!;
        if (hours < 0) {
          errors.add(
            ValidationIssue(
              code: 'negative_hours',
              path: 'requirements_matrix.$lecturerId.$courseId',
              message: 'Session counts must be >= 0 (got $hours).',
            ),
          );
        } else {
          courseHours[courseId] = (courseHours[courseId] ?? 0) + hours;
          totalSessions += hours;
        }
      }

      for (final courseKey in row.keys) {
        if (!courseIds.contains(courseKey)) {
          errors.add(
            ValidationIssue(
              code: 'unknown_matrix_course',
              path: 'requirements_matrix.$lecturerId.$courseKey',
              message:
                  'Requirements matrix references unknown course "$courseKey".',
            ),
          );
        }
      }
    }

    for (final lecturerKey in matrix.keys) {
      if (!lecturerIds.contains(lecturerKey)) {
        errors.add(
          ValidationIssue(
            code: 'unknown_matrix_lecturer',
            path: 'requirements_matrix.$lecturerKey',
            message:
                'Requirements matrix references unknown lecturer "$lecturerKey".',
          ),
        );
      }
    }

    if (totalSessions < 1) {
      errors.add(
        const ValidationIssue(
          code: 'no_sessions',
          path: 'requirements_matrix',
          message: 'Problem must require at least 1 scheduled session.',
        ),
      );
    }

    return courseHours;
  }

  static Set<String> _validateGroups({
    required List<StudentGroup> groups,
    required Set<String> courseIds,
    required Map<String, int> courseHours,
    required List<ValidationIssue> errors,
  }) {
    final seenGroupIds = <String>{};
    final allMandatoryCourses = <String>{};

    for (var i = 0; i < groups.length; i++) {
      final group = groups[i];
      final groupPath = 'student_groups[$i]';

      if (!idPattern.hasMatch(group.id)) {
        errors.add(
          ValidationIssue(
            code: 'invalid_id',
            path: '$groupPath.id',
            message:
                'Student group ID "${group.id}" must match ${idPattern.pattern}.',
          ),
        );
      } else if (!seenGroupIds.add(group.id)) {
        errors.add(
          ValidationIssue(
            code: 'duplicate_id',
            path: '$groupPath.id',
            message: 'Duplicate student group ID "${group.id}".',
          ),
        );
      }

      if (group.name.trim().isEmpty) {
        errors.add(
          ValidationIssue(
            code: 'empty_name',
            path: '$groupPath.name',
            message: 'Student group name must not be empty.',
          ),
        );
      }

      if (group.mandatoryCourseIds.isEmpty) {
        errors.add(
          ValidationIssue(
            code: 'min_items',
            path: '$groupPath.mandatory_course_ids',
            message:
                'Student group "${group.id}" must have at least one mandatory course.',
          ),
        );
        continue;
      }

      final seenCourseIds = <String>{};
      for (var j = 0; j < group.mandatoryCourseIds.length; j++) {
        final cId = group.mandatoryCourseIds[j];
        final cPath = '$groupPath.mandatory_course_ids[$j]';

        if (!idPattern.hasMatch(cId)) {
          errors.add(
            ValidationIssue(
              code: 'invalid_id',
              path: cPath,
              message: 'Course ID "$cId" must match ${idPattern.pattern}.',
            ),
          );
          continue;
        }
        if (!seenCourseIds.add(cId)) {
          errors.add(
            ValidationIssue(
              code: 'duplicate_mandatory_course',
              path: cPath,
              message:
                  'Duplicate mandatory course "$cId" in group "${group.id}".',
            ),
          );
          continue;
        }
        if (!courseIds.contains(cId)) {
          errors.add(
            ValidationIssue(
              code: 'unknown_course',
              path: cPath,
              message: 'Group "${group.id}" references unknown course "$cId".',
            ),
          );
          continue;
        }

        allMandatoryCourses.add(cId);
        if ((courseHours[cId] ?? 0) <= 0) {
          errors.add(
            ValidationIssue(
              code: 'mandatory_course_zero_hours',
              path: cPath,
              message:
                  'Mandatory course "$cId" for group "${group.id}" has 0 assigned sessions in requirements matrix.',
            ),
          );
        }
      }
    }

    return allMandatoryCourses;
  }

  static void _validateElectivePairs({
    required List<ElectivePair> pairs,
    required Set<String> courseIds,
    required List<ValidationIssue> errors,
  }) {
    final seenUnordered = <String>{};

    for (var i = 0; i < pairs.length; i++) {
      final pair = pairs[i];
      final pairPath = 'elective_pairs[$i]';

      final firstValidId = idPattern.hasMatch(pair.first);
      final secondValidId = idPattern.hasMatch(pair.second);
      if (!firstValidId) {
        errors.add(
          ValidationIssue(
            code: 'invalid_id',
            path: '$pairPath[0]',
            message:
                'Course ID "${pair.first}" must match ${idPattern.pattern}.',
          ),
        );
      }
      if (!secondValidId) {
        errors.add(
          ValidationIssue(
            code: 'invalid_id',
            path: '$pairPath[1]',
            message:
                'Course ID "${pair.second}" must match ${idPattern.pattern}.',
          ),
        );
      }

      if (pair.first == pair.second) {
        errors.add(
          ValidationIssue(
            code: 'self_elective_pair',
            path: pairPath,
            message:
                'Elective pair cannot reference the same course "${pair.first}" twice.',
          ),
        );
        continue;
      }

      if (firstValidId && !courseIds.contains(pair.first)) {
        errors.add(
          ValidationIssue(
            code: 'unknown_course',
            path: '$pairPath[0]',
            message: 'Elective pair references unknown course "${pair.first}".',
          ),
        );
      }
      if (secondValidId && !courseIds.contains(pair.second)) {
        errors.add(
          ValidationIssue(
            code: 'unknown_course',
            path: '$pairPath[1]',
            message:
                'Elective pair references unknown course "${pair.second}".',
          ),
        );
      }

      final key = pair.first.compareTo(pair.second) <= 0
          ? '${pair.first}\u0000${pair.second}'
          : '${pair.second}\u0000${pair.first}';
      if (!seenUnordered.add(key)) {
        errors.add(
          ValidationIssue(
            code: 'duplicate_elective_pair',
            path: pairPath,
            message:
                'Duplicate elective pair ("${pair.first}", "${pair.second}").',
          ),
        );
      }
    }
  }

  static void _validateCourseRoomRestrictions({
    required List<Course> courses,
    required Set<String> roomIds,
    required List<ValidationIssue> errors,
  }) {
    for (var i = 0; i < courses.length; i++) {
      final allowed = courses[i].allowedRoomIds;
      if (allowed == null) continue;
      final allowedPath = 'courses[$i].allowed_room_ids';
      if (allowed.isEmpty) {
        errors.add(
          ValidationIssue(
            code: 'min_items',
            path: allowedPath,
            message:
                'Course allowed_room_ids must contain at least one room ID.',
          ),
        );
        continue;
      }
      final seen = <String>{};
      for (var j = 0; j < allowed.length; j++) {
        final rid = allowed[j];
        final ridPath = '$allowedPath[$j]';
        if (!seen.add(rid)) {
          errors.add(
            ValidationIssue(
              code: 'duplicate_room_id',
              path: ridPath,
              message: 'Duplicate room ID "$rid" in allowed_room_ids.',
            ),
          );
        } else if (!roomIds.contains(rid)) {
          errors.add(
            ValidationIssue(
              code: 'unknown_room',
              path: ridPath,
              message: 'Course references unknown room "$rid".',
            ),
          );
        }
      }
    }
  }

  static void _validateSchedule(
    WorkingSchedule schedule,
    List<ValidationIssue> errors,
  ) {
    var duration = schedule.effectiveSlotMinutes;
    if (duration != 60 && duration != 120) {
      errors.add(
        const ValidationIssue(
          code: 'invalid_slot_minutes',
          path: 'working_schedule.slot_minutes',
          message: 'Slot duration must be 60 or 120.',
        ),
      );
      duration = 60;
    }
    if (schedule.days.isEmpty) {
      errors.add(
        const ValidationIssue(
          code: 'min_items',
          path: 'working_schedule.days',
          message: 'At least one working day is required.',
        ),
      );
    } else {
      final seenDays = <String>{};
      for (var i = 0; i < schedule.days.length; i++) {
        final day = schedule.days[i];
        final dayPath = 'working_schedule.days[$i]';
        if (!_validDaysSet.contains(day)) {
          errors.add(
            ValidationIssue(
              code: 'invalid_day',
              path: dayPath,
              message: 'Invalid working day "$day".',
            ),
          );
        } else if (!seenDays.add(day)) {
          errors.add(
            ValidationIssue(
              code: 'duplicate_day',
              path: dayPath,
              message: 'Duplicate working day "$day".',
            ),
          );
        }
      }
    }

    validateSlots(schedule.slots, duration, errors);
  }

  static void validateSlots(
    List<String> slots,
    int duration,
    List<ValidationIssue> errors,
  ) {
    if (slots.isEmpty) {
      errors.add(
        const ValidationIssue(
          code: 'min_items',
          path: 'working_schedule.slots',
          message: 'At least one time slot is required.',
        ),
      );
    } else {
      final seenSlots = <String>{};
      String? prevValidSlot;
      int? prevEndMinutes;
      var reportedUnsorted = false;

      for (var i = 0; i < slots.length; i++) {
        final slot = slots[i];
        final slotPath = 'working_schedule.slots[$i]';
        if (!slotPattern.hasMatch(slot)) {
          errors.add(
            ValidationIssue(
              code: 'invalid_slot',
              path: slotPath,
              message: 'Time slot "$slot" must use 24-hour HH:00 format.',
            ),
          );
          continue;
        }
        if (!seenSlots.add(slot)) {
          errors.add(
            ValidationIssue(
              code: 'duplicate_slot',
              path: slotPath,
              message: 'Duplicate time slot "$slot".',
            ),
          );
          continue;
        }
        final startMinutes = int.parse(slot.substring(0, 2)) * 60;
        if (startMinutes + duration > 24 * 60) {
          errors.add(
            ValidationIssue(
              code: 'slot_exceeds_day',
              path: slotPath,
              message:
                  'Time slot "$slot" with $duration-minute duration extends past 24:00.',
            ),
          );
        }
        if (!reportedUnsorted &&
            prevValidSlot != null &&
            slot.compareTo(prevValidSlot) <= 0) {
          errors.add(
            const ValidationIssue(
              code: 'unsorted_slots',
              path: 'working_schedule.slots',
              message: 'Time slots must be sorted in ascending order.',
            ),
          );
          reportedUnsorted = true;
        } else if (prevEndMinutes != null && startMinutes < prevEndMinutes) {
          errors.add(
            ValidationIssue(
              code: 'overlapping_slots',
              path: slotPath,
              message:
                  'Time slot "$slot" overlaps the preceding $duration-minute slot.',
            ),
          );
        }
        prevValidSlot = slot;
        prevEndMinutes = startMinutes + duration;
      }
    }
  }

  static void _collectCapacityWarnings({
    required Problem problem,
    required Map<String, int> courseHours,
    required Set<String> mandatoryCourses,
    required List<ValidationIssue> warnings,
  }) {
    final weeklySlots =
        problem.workingSchedule.days.length *
        problem.workingSchedule.slots.length;
    final totalRoomSlots = problem.rooms.length * weeklySlots;
    final totalSessions = problem.totalSessions;

    if (totalRoomSlots > 0 && totalSessions > totalRoomSlots) {
      warnings.add(
        ValidationIssue(
          code: 'room_capacity_exceeded',
          path: 'requirements_matrix',
          message:
              'Total sessions ($totalSessions) exceed available room-slots ($totalRoomSlots).',
        ),
      );
    }

    if (weeklySlots > 0) {
      for (final lecturer in problem.lecturers) {
        final row = problem.requirementsMatrix[lecturer.id];
        if (row == null) continue;
        final lecturerSessions = row.values.fold<int>(
          0,
          (sum, h) => sum + (h > 0 ? h : 0),
        );
        if (lecturerSessions > weeklySlots) {
          warnings.add(
            ValidationIssue(
              code: 'lecturer_capacity_exceeded',
              path: 'requirements_matrix.${lecturer.id}',
              message:
                  'Lecturer "${lecturer.id}" has $lecturerSessions sessions for $weeklySlots weekly slots.',
            ),
          );
        }
      }

      for (var i = 0; i < problem.studentGroups.length; i++) {
        final group = problem.studentGroups[i];
        final distinctCourses = group.mandatoryCourseIds.toSet();
        final groupSessions = distinctCourses.fold<int>(
          0,
          (sum, cId) => sum + (courseHours[cId] ?? 0),
        );
        if (groupSessions > weeklySlots) {
          warnings.add(
            ValidationIssue(
              code: 'group_capacity_exceeded',
              path: 'student_groups[$i]',
              message:
                  'Group "${group.id}" requires $groupSessions mandatory sessions for $weeklySlots weekly slots.',
            ),
          );
        }
      }
    }

    for (var i = 0; i < problem.courses.length; i++) {
      final course = problem.courses[i];
      if (!mandatoryCourses.contains(course.id) &&
          courseHours[course.id] == 0) {
        warnings.add(
          ValidationIssue(
            code: 'unscheduled_course',
            path: 'courses[$i]',
            message:
                'Course "${course.id}" has 0 assigned sessions in requirements matrix.',
          ),
        );
      }
    }
  }
}
