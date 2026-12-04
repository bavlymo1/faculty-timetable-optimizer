import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/network/api_client.dart';
import '../models/problem_models.dart';
import 'problem_setup_state.dart';

export 'problem_setup_state.dart';

typedef PickJsonCallback = Future<String?> Function();
typedef SaveJsonCallback = Future<bool> Function(
  String fileName,
  String content,
);

class ProblemSetupCubit extends Cubit<ProblemSetupState> {
  static const List<String> _defaultDays = <String>[
    'Sunday',
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
  ];

  static const List<String> _defaultSlots = <String>[
    '09:00',
    '10:00',
    '11:00',
    '12:00',
    '13:00',
  ];

  static Problem createEmptyProblem() {
    return const Problem(
      courses: <Course>[],
      lecturers: <Lecturer>[],
      rooms: <Classroom>[],
      studentGroups: <StudentGroup>[],
      electivePairs: <ElectivePair>[],
      requirementsMatrix: <String, Map<String, int>>{},
      workingSchedule: WorkingSchedule(
        days: _defaultDays,
        slots: _defaultSlots,
      ),
    );
  }

  static Future<String?> _defaultPickJson() async {
    final picked = await FilePicker.pickFile(
      dialogTitle: 'Import Scheduling Problem JSON',
      type: FileType.custom,
      allowedExtensions: const <String>['json'],
    );
    if (picked == null) return null;
    final bytes = await picked.readAsBytes();
    return utf8.decode(bytes);
  }

  static Future<bool> _defaultSaveJson(String fileName, String content) async {
    final uri = await FilePicker.saveFile(
      dialogTitle: 'Export Scheduling Problem JSON',
      fileName: fileName,
      bytes: Uint8List.fromList(utf8.encode(content)),
      mimeType: 'application/json',
    );
    return uri != null;
  }

  ProblemSetupCubit({
    required this._apiClient,
    this._assetBundle,
    PickJsonCallback? pickJson,
    SaveJsonCallback? saveJson,
    Problem? initialProblem,
  }) : _pickJson = pickJson ?? _defaultPickJson,
       _saveJson = saveJson ?? _defaultSaveJson,
       super(_buildInitialState(initialProblem ?? createEmptyProblem()));

  final ApiClient _apiClient;
  final AssetBundle? _assetBundle;
  final PickJsonCallback _pickJson;
  final SaveJsonCallback _saveJson;

  static ProblemSetupState _buildInitialState(Problem problem) {
    return ProblemSetupState(
      problem: problem,
      version: 1,
      localValidation: ProblemValidator.validate(problem),
    );
  }

  void dismissMessages() {
    emit(state.copyWith(statusMessage: null, errorMessage: null));
  }

  void _emitError(String message) {
    emit(state.copyWith(errorMessage: message, statusMessage: null));
  }

  void _commitProblem(
    Problem nextProblem, {
    String? statusMessage,
    bool clearServerValidation = false,
  }) {
    final validation = ProblemValidator.validate(nextProblem);
    emit(
      state.copyWith(
        problem: nextProblem,
        version: state.version + 1,
        localValidation: validation,
        serverValidation: clearServerValidation ? null : state.serverValidation,
        serverValidatedVersion: clearServerValidation
            ? null
            : state.serverValidatedVersion,
        statusMessage: statusMessage,
        errorMessage: null,
      ),
    );
  }

  Map<String, Map<String, int>> _normalizeMatrix({
    required List<Lecturer> lecturers,
    required List<Course> courses,
    required Map<String, Map<String, int>> source,
  }) {
    final matrix = <String, Map<String, int>>{};
    for (final lecturer in lecturers) {
      final sourceRow = source[lecturer.id];
      final row = <String, int>{};
      for (final course in courses) {
        final rawValue = sourceRow?[course.id] ?? 0;
        row[course.id] = rawValue < 0 ? 0 : rawValue;
      }
      matrix[lecturer.id] = Map<String, int>.unmodifiable(row);
    }
    return Map<String, Map<String, int>>.unmodifiable(matrix);
  }

  Future<bool> loadSample(SampleDataset dataset) async {
    try {
      final bundle = _assetBundle ?? rootBundle;
      final raw = await bundle.loadString(dataset.assetPath);
      if (isClosed) return false;
      final ok = importJsonString(
        raw,
        successMessage: 'Loaded ${dataset.label} sample dataset.',
      );
      return ok;
    } on Object catch (e) {
      if (!isClosed) {
        _emitError('Failed to load sample ${dataset.label}: $e');
      }
      return false;
    }
  }

  Future<bool> importFromPicker() async {
    try {
      final raw = await _pickJson();
      if (isClosed || raw == null) return false;
      return importJsonString(raw);
    } on Object catch (e) {
      if (!isClosed) {
        _emitError('Failed to read selected JSON file: $e');
      }
      return false;
    }
  }

  bool importJsonString(String raw, {String? successMessage}) {
    final Object? decoded;
    try {
      decoded = jsonDecode(raw);
    } on FormatException catch (e) {
      _emitError('Invalid JSON syntax: ${e.message}');
      return false;
    }

    final Problem parsed;
    try {
      parsed = Problem.fromJson(decoded);
    } on FormatException catch (e) {
      _emitError('Invalid problem schema: ${e.message}');
      return false;
    } on Object catch (e) {
      _emitError('Failed to parse problem JSON: $e');
      return false;
    }

    final validation = ProblemValidator.validate(parsed);
    if (!validation.valid) {
      final firstIssue = validation.errors.first.message;
      final suffix = validation.errors.length > 1
          ? ' (+${validation.errors.length - 1} more)'
          : '';
      _emitError('Imported JSON failed validation: $firstIssue$suffix');
      return false;
    }

    _commitProblem(
      parsed,
      statusMessage: successMessage ?? 'Imported problem JSON successfully.',
      clearServerValidation: true,
    );
    return true;
  }

  Future<bool> exportToJson({
    String fileName = 'scheduling_problem.json',
  }) async {
    try {
      final formatted = const JsonEncoder.withIndent('  ')
          .convert(state.problem.toJson());
      final saved = await _saveJson(fileName, formatted);
      if (isClosed) return false;
      if (saved) {
        emit(
          state.copyWith(
            statusMessage: 'Exported problem JSON to $fileName.',
            errorMessage: null,
          ),
        );
      }
      return saved;
    } on Object catch (e) {
      if (!isClosed) {
        _emitError('Failed to export problem JSON: $e');
      }
      return false;
    }
  }

  void clearProblem() {
    _commitProblem(
      createEmptyProblem(),
      statusMessage: 'Cleared problem definition.',
      clearServerValidation: true,
    );
  }

  // --- Courses CRUD ---

  bool addCourse(Course course) {
    final normalized = Course(
      id: course.id.trim(),
      name: course.name.trim(),
      department: course.department.trim(),
    );
    if (!ProblemValidator.idPattern.hasMatch(normalized.id)) {
      _emitError(
        'Course ID "${normalized.id}" must match ${ProblemValidator.idPattern.pattern}.',
      );
      return false;
    }
    if (normalized.name.isEmpty || normalized.department.isEmpty) {
      _emitError('Course name and department must not be empty.');
      return false;
    }
    if (state.problem.courses.any((c) => c.id == normalized.id)) {
      _emitError('Duplicate course ID "${normalized.id}".');
      return false;
    }

    final nextCourses = List<Course>.unmodifiable(<Course>[
      ...state.problem.courses,
      normalized,
    ]);
    final nextMatrix = _normalizeMatrix(
      lecturers: state.problem.lecturers,
      courses: nextCourses,
      source: state.problem.requirementsMatrix,
    );
    _commitProblem(
      state.problem.copyWith(
        courses: nextCourses,
        requirementsMatrix: nextMatrix,
      ),
      statusMessage: 'Added course ${normalized.id}.',
    );
    return true;
  }

  bool updateCourse(String oldId, Course updated) {
    final index = state.problem.courses.indexWhere((c) => c.id == oldId);
    if (index == -1) {
      _emitError('Course "$oldId" was not found.');
      return false;
    }
    final normalized = Course(
      id: updated.id.trim(),
      name: updated.name.trim(),
      department: updated.department.trim(),
    );
    if (!ProblemValidator.idPattern.hasMatch(normalized.id)) {
      _emitError(
        'Course ID "${normalized.id}" must match ${ProblemValidator.idPattern.pattern}.',
      );
      return false;
    }
    if (normalized.name.isEmpty || normalized.department.isEmpty) {
      _emitError('Course name and department must not be empty.');
      return false;
    }
    if (normalized.id != oldId &&
        state.problem.courses.any((c) => c.id == normalized.id)) {
      _emitError('Duplicate course ID "${normalized.id}".');
      return false;
    }

    final nextCourses = List<Course>.of(state.problem.courses);
    nextCourses[index] = normalized;

    final renamed = normalized.id != oldId;
    var nextMatrixSource = state.problem.requirementsMatrix;
    var nextGroups = state.problem.studentGroups;
    var nextPairs = state.problem.electivePairs;

    if (renamed) {
      nextMatrixSource = <String, Map<String, int>>{
        for (final entry in state.problem.requirementsMatrix.entries)
          entry.key: <String, int>{
            for (final cell in entry.value.entries)
              (cell.key == oldId ? normalized.id : cell.key): cell.value,
          },
      };

      nextGroups = List<StudentGroup>.unmodifiable(<StudentGroup>[
        for (final group in state.problem.studentGroups)
          group.copyWith(
            mandatoryCourseIds: List<String>.unmodifiable(
              _replaceAndDedupe(group.mandatoryCourseIds, oldId, normalized.id),
            ),
          ),
      ]);

      nextPairs = _dedupeElectivePairs(<ElectivePair>[
        for (final pair in state.problem.electivePairs)
          ElectivePair(
            first: pair.first == oldId ? normalized.id : pair.first,
            second: pair.second == oldId ? normalized.id : pair.second,
          ),
      ]);
    }

    final immutableCourses = List<Course>.unmodifiable(nextCourses);
    final nextMatrix = _normalizeMatrix(
      lecturers: state.problem.lecturers,
      courses: immutableCourses,
      source: nextMatrixSource,
    );

    _commitProblem(
      state.problem.copyWith(
        courses: immutableCourses,
        studentGroups: nextGroups,
        electivePairs: nextPairs,
        requirementsMatrix: nextMatrix,
      ),
      statusMessage: 'Updated course ${normalized.id}.',
    );
    return true;
  }

  void deleteCourse(String courseId) {
    final nextCourses = List<Course>.unmodifiable(
      state.problem.courses.where((c) => c.id != courseId),
    );
    final nextGroups = List<StudentGroup>.unmodifiable(<StudentGroup>[
      for (final group in state.problem.studentGroups)
        group.copyWith(
          mandatoryCourseIds: List<String>.unmodifiable(
            group.mandatoryCourseIds.where((id) => id != courseId),
          ),
        ),
    ]);
    final nextPairs = List<ElectivePair>.unmodifiable(
      state.problem.electivePairs.where(
        (pair) => pair.first != courseId && pair.second != courseId,
      ),
    );
    final nextMatrix = _normalizeMatrix(
      lecturers: state.problem.lecturers,
      courses: nextCourses,
      source: state.problem.requirementsMatrix,
    );

    _commitProblem(
      state.problem.copyWith(
        courses: nextCourses,
        studentGroups: nextGroups,
        electivePairs: nextPairs,
        requirementsMatrix: nextMatrix,
      ),
      statusMessage: 'Removed course $courseId.',
    );
  }

  // --- Lecturers CRUD ---

  bool addLecturer(Lecturer lecturer) {
    final normalized = Lecturer(
      id: lecturer.id.trim(),
      name: lecturer.name.trim(),
      department: lecturer.department.trim(),
    );
    if (!ProblemValidator.idPattern.hasMatch(normalized.id)) {
      _emitError(
        'Lecturer ID "${normalized.id}" must match ${ProblemValidator.idPattern.pattern}.',
      );
      return false;
    }
    if (normalized.name.isEmpty || normalized.department.isEmpty) {
      _emitError('Lecturer name and department must not be empty.');
      return false;
    }
    if (state.problem.lecturers.any((l) => l.id == normalized.id)) {
      _emitError('Duplicate lecturer ID "${normalized.id}".');
      return false;
    }

    final nextLecturers = List<Lecturer>.unmodifiable(<Lecturer>[
      ...state.problem.lecturers,
      normalized,
    ]);
    final nextMatrix = _normalizeMatrix(
      lecturers: nextLecturers,
      courses: state.problem.courses,
      source: state.problem.requirementsMatrix,
    );

    _commitProblem(
      state.problem.copyWith(
        lecturers: nextLecturers,
        requirementsMatrix: nextMatrix,
      ),
      statusMessage: 'Added lecturer ${normalized.id}.',
    );
    return true;
  }

  bool updateLecturer(String oldId, Lecturer updated) {
    final index = state.problem.lecturers.indexWhere((l) => l.id == oldId);
    if (index == -1) {
      _emitError('Lecturer "$oldId" was not found.');
      return false;
    }
    final normalized = Lecturer(
      id: updated.id.trim(),
      name: updated.name.trim(),
      department: updated.department.trim(),
    );
    if (!ProblemValidator.idPattern.hasMatch(normalized.id)) {
      _emitError(
        'Lecturer ID "${normalized.id}" must match ${ProblemValidator.idPattern.pattern}.',
      );
      return false;
    }
    if (normalized.name.isEmpty || normalized.department.isEmpty) {
      _emitError('Lecturer name and department must not be empty.');
      return false;
    }
    if (normalized.id != oldId &&
        state.problem.lecturers.any((l) => l.id == normalized.id)) {
      _emitError('Duplicate lecturer ID "${normalized.id}".');
      return false;
    }

    final nextLecturers = List<Lecturer>.of(state.problem.lecturers);
    nextLecturers[index] = normalized;

    var nextMatrixSource = state.problem.requirementsMatrix;
    if (normalized.id != oldId) {
      nextMatrixSource = <String, Map<String, int>>{
        for (final entry in state.problem.requirementsMatrix.entries)
          (entry.key == oldId ? normalized.id : entry.key): entry.value,
      };
    }

    final immutableLecturers = List<Lecturer>.unmodifiable(nextLecturers);
    final nextMatrix = _normalizeMatrix(
      lecturers: immutableLecturers,
      courses: state.problem.courses,
      source: nextMatrixSource,
    );

    _commitProblem(
      state.problem.copyWith(
        lecturers: immutableLecturers,
        requirementsMatrix: nextMatrix,
      ),
      statusMessage: 'Updated lecturer ${normalized.id}.',
    );
    return true;
  }

  void deleteLecturer(String lecturerId) {
    final nextLecturers = List<Lecturer>.unmodifiable(
      state.problem.lecturers.where((l) => l.id != lecturerId),
    );
    final nextMatrix = _normalizeMatrix(
      lecturers: nextLecturers,
      courses: state.problem.courses,
      source: state.problem.requirementsMatrix,
    );

    _commitProblem(
      state.problem.copyWith(
        lecturers: nextLecturers,
        requirementsMatrix: nextMatrix,
      ),
      statusMessage: 'Removed lecturer $lecturerId.',
    );
  }

  // --- Classrooms CRUD ---

  bool addClassroom(Classroom room) {
    final normalized = Classroom(id: room.id.trim(), name: room.name.trim());
    if (!ProblemValidator.idPattern.hasMatch(normalized.id)) {
      _emitError(
        'Classroom ID "${normalized.id}" must match ${ProblemValidator.idPattern.pattern}.',
      );
      return false;
    }
    if (normalized.name.isEmpty) {
      _emitError('Classroom name must not be empty.');
      return false;
    }
    if (state.problem.rooms.any((r) => r.id == normalized.id)) {
      _emitError('Duplicate classroom ID "${normalized.id}".');
      return false;
    }

    _commitProblem(
      state.problem.copyWith(
        rooms: List<Classroom>.unmodifiable(<Classroom>[
          ...state.problem.rooms,
          normalized,
        ]),
      ),
      statusMessage: 'Added classroom ${normalized.id}.',
    );
    return true;
  }

  bool updateClassroom(String oldId, Classroom updated) {
    final index = state.problem.rooms.indexWhere((r) => r.id == oldId);
    if (index == -1) {
      _emitError('Classroom "$oldId" was not found.');
      return false;
    }
    final normalized = Classroom(
      id: updated.id.trim(),
      name: updated.name.trim(),
    );
    if (!ProblemValidator.idPattern.hasMatch(normalized.id)) {
      _emitError(
        'Classroom ID "${normalized.id}" must match ${ProblemValidator.idPattern.pattern}.',
      );
      return false;
    }
    if (normalized.name.isEmpty) {
      _emitError('Classroom name must not be empty.');
      return false;
    }
    if (normalized.id != oldId &&
        state.problem.rooms.any((r) => r.id == normalized.id)) {
      _emitError('Duplicate classroom ID "${normalized.id}".');
      return false;
    }

    final nextRooms = List<Classroom>.of(state.problem.rooms);
    nextRooms[index] = normalized;
    _commitProblem(
      state.problem.copyWith(rooms: List<Classroom>.unmodifiable(nextRooms)),
      statusMessage: 'Updated classroom ${normalized.id}.',
    );
    return true;
  }

  void deleteClassroom(String roomId) {
    _commitProblem(
      state.problem.copyWith(
        rooms: List<Classroom>.unmodifiable(
          state.problem.rooms.where((r) => r.id != roomId),
        ),
      ),
      statusMessage: 'Removed classroom $roomId.',
    );
  }

  // --- Student Groups CRUD ---

  bool addStudentGroup(StudentGroup group) {
    final normalized = StudentGroup(
      id: group.id.trim(),
      name: group.name.trim(),
      mandatoryCourseIds: List<String>.unmodifiable(
        group.mandatoryCourseIds.toSet(),
      ),
    );
    if (!ProblemValidator.idPattern.hasMatch(normalized.id)) {
      _emitError(
        'Group ID "${normalized.id}" must match ${ProblemValidator.idPattern.pattern}.',
      );
      return false;
    }
    if (normalized.name.isEmpty) {
      _emitError('Group name must not be empty.');
      return false;
    }
    if (state.problem.studentGroups.any((g) => g.id == normalized.id)) {
      _emitError('Duplicate student group ID "${normalized.id}".');
      return false;
    }

    _commitProblem(
      state.problem.copyWith(
        studentGroups: List<StudentGroup>.unmodifiable(<StudentGroup>[
          ...state.problem.studentGroups,
          normalized,
        ]),
      ),
      statusMessage: 'Added student group ${normalized.id}.',
    );
    return true;
  }

  bool updateStudentGroup(String oldId, StudentGroup updated) {
    final index = state.problem.studentGroups.indexWhere((g) => g.id == oldId);
    if (index == -1) {
      _emitError('Student group "$oldId" was not found.');
      return false;
    }
    final normalized = StudentGroup(
      id: updated.id.trim(),
      name: updated.name.trim(),
      mandatoryCourseIds: List<String>.unmodifiable(
        updated.mandatoryCourseIds.toSet(),
      ),
    );
    if (!ProblemValidator.idPattern.hasMatch(normalized.id)) {
      _emitError(
        'Group ID "${normalized.id}" must match ${ProblemValidator.idPattern.pattern}.',
      );
      return false;
    }
    if (normalized.name.isEmpty) {
      _emitError('Group name must not be empty.');
      return false;
    }
    if (normalized.id != oldId &&
        state.problem.studentGroups.any((g) => g.id == normalized.id)) {
      _emitError('Duplicate student group ID "${normalized.id}".');
      return false;
    }

    final nextGroups = List<StudentGroup>.of(state.problem.studentGroups);
    nextGroups[index] = normalized;
    _commitProblem(
      state.problem.copyWith(
        studentGroups: List<StudentGroup>.unmodifiable(nextGroups),
      ),
      statusMessage: 'Updated student group ${normalized.id}.',
    );
    return true;
  }

  void deleteStudentGroup(String groupId) {
    _commitProblem(
      state.problem.copyWith(
        studentGroups: List<StudentGroup>.unmodifiable(
          state.problem.studentGroups.where((g) => g.id != groupId),
        ),
      ),
      statusMessage: 'Removed student group $groupId.',
    );
  }

  // --- Elective Pairs ---

  bool addElectivePair(String firstCourseId, String secondCourseId) {
    final first = firstCourseId.trim();
    final second = secondCourseId.trim();
    final validCourseIds = state.problem.courses.map((c) => c.id).toSet();

    if (!validCourseIds.contains(first) || !validCourseIds.contains(second)) {
      _emitError('Elective pair must reference existing courses.');
      return false;
    }
    if (first == second) {
      _emitError(
        'Elective pair cannot reference the same course "$first" twice.',
      );
      return false;
    }

    final key = _unorderedPairKey(first, second);
    final exists = state.problem.electivePairs.any(
      (p) => _unorderedPairKey(p.first, p.second) == key,
    );
    if (exists) {
      _emitError('Elective pair ($first, $second) already exists.');
      return false;
    }

    _commitProblem(
      state.problem.copyWith(
        electivePairs: List<ElectivePair>.unmodifiable(<ElectivePair>[
          ...state.problem.electivePairs,
          ElectivePair(first: first, second: second),
        ]),
      ),
      statusMessage: 'Added elective pair ($first, $second).',
    );
    return true;
  }

  void removeElectivePair(ElectivePair pair) {
    final targetKey = _unorderedPairKey(pair.first, pair.second);
    _commitProblem(
      state.problem.copyWith(
        electivePairs: List<ElectivePair>.unmodifiable(
          state.problem.electivePairs.where(
            (p) => _unorderedPairKey(p.first, p.second) != targetKey,
          ),
        ),
      ),
      statusMessage: 'Removed elective pair (${pair.first}, ${pair.second}).',
    );
  }

  // --- Requirements Matrix ---

  bool setMatrixHours(String lecturerId, String courseId, int hours) {
    if (!state.problem.lecturers.any((l) => l.id == lecturerId)) {
      _emitError('Unknown lecturer "$lecturerId".');
      return false;
    }
    if (!state.problem.courses.any((c) => c.id == courseId)) {
      _emitError('Unknown course "$courseId".');
      return false;
    }
    if (hours < 0) {
      _emitError('Session hours must be >= 0.');
      return false;
    }

    final current =
        state.problem.requirementsMatrix[lecturerId]?[courseId] ?? 0;
    if (current == hours) {
      return true;
    }

    final mutableSource = <String, Map<String, int>>{
      for (final entry in state.problem.requirementsMatrix.entries)
        entry.key: Map<String, int>.from(entry.value),
    };
    mutableSource.putIfAbsent(lecturerId, () => <String, int>{})[courseId] =
        hours;

    final nextMatrix = _normalizeMatrix(
      lecturers: state.problem.lecturers,
      courses: state.problem.courses,
      source: mutableSource,
    );

    _commitProblem(state.problem.copyWith(requirementsMatrix: nextMatrix));
    return true;
  }

  // --- Working Schedule ---

  void toggleWorkingDay(String day) {
    if (!WorkingSchedule.validDays.contains(day)) {
      _emitError('Invalid working day "$day".');
      return;
    }

    final selected = state.problem.workingSchedule.days.toSet();
    if (!selected.remove(day)) {
      selected.add(day);
    }

    final orderedDays = List<String>.unmodifiable(
      WorkingSchedule.validDays.where(selected.contains),
    );
    _commitProblem(
      state.problem.copyWith(
        workingSchedule: state.problem.workingSchedule.copyWith(
          days: orderedDays,
        ),
      ),
    );
  }

  bool addTimeSlot(String slot) {
    final trimmed = slot.trim();
    if (!ProblemValidator.slotPattern.hasMatch(trimmed)) {
      _emitError('Time slot "$trimmed" must use 24-hour HH:00 format.');
      return false;
    }
    if (state.problem.workingSchedule.slots.contains(trimmed)) {
      _emitError('Time slot "$trimmed" already exists.');
      return false;
    }

    final nextSlots = List<String>.of(state.problem.workingSchedule.slots)
      ..add(trimmed)
      ..sort();

    _commitProblem(
      state.problem.copyWith(
        workingSchedule: state.problem.workingSchedule.copyWith(
          slots: List<String>.unmodifiable(nextSlots),
        ),
      ),
      statusMessage: 'Added time slot $trimmed.',
    );
    return true;
  }

  void removeTimeSlot(String slot) {
    final nextSlots = List<String>.unmodifiable(
      state.problem.workingSchedule.slots.where((s) => s != slot),
    );
    _commitProblem(
      state.problem.copyWith(
        workingSchedule: state.problem.workingSchedule.copyWith(
          slots: nextSlots,
        ),
      ),
      statusMessage: 'Removed time slot $slot.',
    );
  }

  // --- Backend Validation ---

  Future<ValidationResult?> validateWithBackend() async {
    if (state.isValidatingServer) return null;

    final targetVersion = state.version;
    final targetProblem = state.problem;
    emit(
      state.copyWith(
        isValidatingServer: true,
        statusMessage: null,
        errorMessage: null,
      ),
    );

    try {
      final result = await _apiClient.validateProblem(targetProblem);
      if (isClosed) return null;

      emit(
        state.copyWith(
          isValidatingServer: false,
          serverValidation: result,
          serverValidatedVersion: targetVersion,
          statusMessage: result.valid
              ? 'Backend validation passed (${result.sessionCount} sessions).'
              : null,
          errorMessage: result.valid
              ? null
              : 'Backend validation reported ${result.errors.length} error(s).',
        ),
      );
      return result;
    } on ApiException catch (e) {
      if (isClosed) return null;
      emit(
        state.copyWith(
          isValidatingServer: false,
          errorMessage: 'API validation failed: ${e.message}',
        ),
      );
      return null;
    } on Object catch (e) {
      if (isClosed) return null;
      emit(
        state.copyWith(
          isValidatingServer: false,
          errorMessage: 'API validation failed: $e',
        ),
      );
      return null;
    }
  }

  static String _unorderedPairKey(String a, String b) =>
      a.compareTo(b) <= 0 ? '$a\u0000$b' : '$b\u0000$a';

  static List<String> _replaceAndDedupe(
    List<String> items,
    String oldValue,
    String newValue,
  ) {
    final seen = <String>{};
    final result = <String>[];
    for (final item in items) {
      final mapped = item == oldValue ? newValue : item;
      if (seen.add(mapped)) {
        result.add(mapped);
      }
    }
    return result;
  }

  static List<ElectivePair> _dedupeElectivePairs(List<ElectivePair> pairs) {
    final seen = <String>{};
    final result = <ElectivePair>[];
    for (final pair in pairs) {
      if (pair.first == pair.second) continue;
      final key = _unorderedPairKey(pair.first, pair.second);
      if (seen.add(key)) {
        result.add(pair);
      }
    }
    return List<ElectivePair>.unmodifiable(result);
  }
}
