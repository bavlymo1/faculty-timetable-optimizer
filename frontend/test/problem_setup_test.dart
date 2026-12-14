import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:frontend/core/network/api_client.dart';
import 'package:frontend/core/theme/app_theme.dart';
import 'package:frontend/features/problem_setup/cubit/problem_setup_cubit.dart';
import 'package:frontend/features/problem_setup/models/problem_models.dart';
import 'package:frontend/features/problem_setup/presentation/problem_setup_screen.dart';

class _FileAssetBundle extends CachingAssetBundle {
  @override
  Future<ByteData> load(String key) {
    final bytes = File(key).readAsBytesSync();
    return Future<ByteData>.value(
      ByteData.sublistView(Uint8List.fromList(bytes)),
    );
  }

  @override
  Future<String> loadString(String key, {bool cache = true}) {
    return Future<String>.value(File(key).readAsStringSync());
  }
}

Problem _readSample(String path) {
  final raw = jsonDecode(File(path).readAsStringSync());
  return Problem.fromJson(raw);
}

ApiClient _okApiClient({ValidationResult? validationResult}) {
  return ApiClient(
    baseUrl: 'http://localhost:8000',
    httpClient: MockClient((request) async {
      if (request.url.path == '/api/validate') {
        final payload =
            validationResult ??
            const ValidationResult(
              valid: true,
              sessionCount: 4,
              errors: <ValidationIssue>[],
              warnings: <ValidationIssue>[],
            );
        return http.Response(jsonEncode(payload.toJson()), 200);
      }
      return http.Response(jsonEncode({'status': 'ok'}), 200);
    }),
  );
}

void main() {
  group('ProblemSetupCubit unit tests', () {
    test('loads small, medium, and large sample datasets accurately', () async {
      final cubit = ProblemSetupCubit(
        apiClient: _okApiClient(),
        assetBundle: _FileAssetBundle(),
      );
      addTearDown(cubit.close);

      expect(cubit.state.localValidation.valid, isFalse);
      expect(cubit.state.canStartOptimization, isFalse);

      expect(await cubit.loadSample(SampleDataset.small), isTrue);
      expect(cubit.state.problem.totalSessions, 4);
      expect(cubit.state.localValidation.valid, isTrue);
      expect(cubit.state.canStartOptimization, isTrue);

      expect(await cubit.loadSample(SampleDataset.medium), isTrue);
      expect(cubit.state.problem.totalSessions, 24);
      expect(cubit.state.localValidation.valid, isTrue);

      expect(await cubit.loadSample(SampleDataset.large), isTrue);
      expect(cubit.state.problem.courses.length, 30);
      expect(cubit.state.problem.lecturers.length, 30);
      expect(cubit.state.problem.totalSessions, 60);
      expect(cubit.state.localValidation.valid, isTrue);
    });

    test('entity CRUD, ID rename migration, and deletion preserve matrix consistency', () {
      final cubit = ProblemSetupCubit(
        apiClient: _okApiClient(),
        initialProblem: _readSample('assets/samples/sample_small.json'),
      );
      addTearDown(cubit.close);

      // Add course and lecturer while preserving existing hours.
      expect(
        cubit.addCourse(
          const Course(id: 'C3', name: 'Course 3', department: 'CS'),
        ),
        isTrue,
      );
      expect(
        cubit.addLecturer(
          const Lecturer(id: 'L3', name: 'Lecturer 3', department: 'CS'),
        ),
        isTrue,
      );
      expect(cubit.state.problem.requirementsMatrix['L1']?['C1'], 2);
      expect(cubit.state.problem.requirementsMatrix['L1']?['C3'], 0);
      expect(cubit.state.problem.requirementsMatrix['L3']?['C1'], 0);
      expect(cubit.setMatrixHours('L3', 'C3', 3), isTrue);
      expect(cubit.state.problem.totalSessions, 7);

      // Rename course C1 -> C101 and verify matrix, groups, and elective pairs migrate.
      expect(
        cubit.updateCourse(
          'C1',
          const Course(id: 'C101', name: 'Algorithms', department: 'SE'),
        ),
        isTrue,
      );
      expect(cubit.state.problem.requirementsMatrix['L1']?['C101'], 2);
      expect(
        cubit.state.problem.requirementsMatrix['L1']?.containsKey('C1'),
        isFalse,
      );
      expect(
        cubit.state.problem.studentGroups
            .firstWhere((g) => g.id == 'G1')
            .mandatoryCourseIds,
        equals(<String>['C101']),
      );
      expect(
        cubit.state.problem.electivePairs.any(
          (p) => p.first == 'C101' && p.second == 'C2',
        ),
        isTrue,
      );

      // Rename lecturer L1 -> L101 and verify row hours migrate.
      expect(
        cubit.updateLecturer(
          'L1',
          const Lecturer(id: 'L101', name: 'Dr. Ada', department: 'SE'),
        ),
        isTrue,
      );
      expect(cubit.state.problem.requirementsMatrix['L101']?['C101'], 2);
      expect(cubit.state.problem.requirementsMatrix.containsKey('L1'), isFalse);

      // Delete course C101 and verify matrix, groups, and elective pairs are cleaned.
      cubit.deleteCourse('C101');
      expect(
        cubit.state.problem.requirementsMatrix['L101']?.containsKey('C101'),
        isFalse,
      );
      expect(
        cubit.state.problem.studentGroups
            .firstWhere((g) => g.id == 'G1')
            .mandatoryCourseIds,
        isEmpty,
      );
      expect(cubit.state.problem.electivePairs, isEmpty);

      // Delete lecturer L3 and verify L2 and L101 remain intact.
      cubit.deleteLecturer('L3');
      expect(cubit.state.problem.requirementsMatrix.containsKey('L3'), isFalse);
      expect(cubit.state.problem.requirementsMatrix['L2']?['C2'], 2);
    });

    test('prevents duplicate unordered elective pairs and self-pairs', () {
      final cubit = ProblemSetupCubit(
        apiClient: _okApiClient(),
        initialProblem: _readSample('assets/samples/sample_small.json'),
      );
      addTearDown(cubit.close);

      // C1-C2 already exists in sample_small.json.
      expect(cubit.addElectivePair('C2', 'C1'), isFalse);
      expect(cubit.state.errorMessage, isNotNull);
      expect(cubit.state.problem.electivePairs.length, 1);

      // Self-pair rejected.
      expect(cubit.addElectivePair('C1', 'C1'), isFalse);
      expect(cubit.state.problem.electivePairs.length, 1);

      // Unknown course rejected.
      expect(cubit.addElectivePair('C1', 'UNKNOWN'), isFalse);
      expect(cubit.state.problem.electivePairs.length, 1);
    });

    test(
      'invalid JSON import does not overwrite current valid problem',
      () async {
        final initial = _readSample('assets/samples/sample_small.json');
        String? exportedName;
        String? exportedContent;
        final cubit = ProblemSetupCubit(
          apiClient: _okApiClient(),
          initialProblem: initial,
          pickJson: () async => '{not valid json',
          saveJson: (fileName, content) async {
            exportedName = fileName;
            exportedContent = content;
            return true;
          },
        );
        addTearDown(cubit.close);

        final beforeVersion = cubit.state.version;

        // Malformed syntax via picker.
        expect(await cubit.importFromPicker(), isFalse);
        expect(cubit.state.problem, equals(initial));
        expect(cubit.state.version, beforeVersion);
        expect(cubit.state.errorMessage, contains('Invalid JSON'));

        // Schema-valid JSON that violates domain validation (empty courses).
        final invalidDomain = initial.toJson()..['courses'] = <dynamic>[];
        expect(cubit.importJsonString(jsonEncode(invalidDomain)), isFalse);
        expect(cubit.state.problem, equals(initial));
        expect(cubit.state.version, beforeVersion);
        expect(cubit.state.errorMessage, contains('failed validation'));

        // Export still outputs valid initial problem.
        expect(await cubit.exportToJson(), isTrue);
        expect(exportedName, 'scheduling_problem.json');
        expect(Problem.fromJson(jsonDecode(exportedContent!)), equals(initial));
      },
    );

    test(
      'working schedule keeps canonical day order and sorted HH:00 slots',
      () {
        final cubit = ProblemSetupCubit(apiClient: _okApiClient());
        addTearDown(cubit.close);

        // Toggle Friday on -> should appear after Thursday, before Saturday.
        cubit.toggleWorkingDay('Friday');
        expect(
          cubit.state.problem.workingSchedule.days,
          equals(<String>[
            'Sunday',
            'Monday',
            'Tuesday',
            'Wednesday',
            'Thursday',
            'Friday',
          ]),
        );

        // Add early slot 08:00 -> sorted before 09:00.
        expect(cubit.addTimeSlot('08:00'), isTrue);
        expect(cubit.state.problem.workingSchedule.slots.first, '08:00');
        expect(cubit.addTimeSlot('08:00'), isFalse);
        expect(cubit.addTimeSlot('8:00'), isFalse);

        cubit.removeTimeSlot('08:00');
        expect(
          cubit.state.problem.workingSchedule.slots.contains('08:00'),
          isFalse,
        );
      },
    );

    test(
      'rejects overlapping and overnight slots without changing the schedule',
      () {
        final swe = _readSample('assets/samples/swe_faculty.json');
        final cubit = ProblemSetupCubit(apiClient: _okApiClient(), initialProblem: swe);
        addTearDown(cubit.close);
        for (final slot in ['09:00', '23:00']) {
          expect(cubit.addTimeSlot(slot), isFalse);
          expect(cubit.state.problem, swe);
        }
        expect(cubit.addTimeSlot('22:00'), isTrue);
      },
    );

    test(
      'preserves room restrictions, slot_minutes, and updates/guards room IDs',
      () {
        final swe = _readSample('assets/samples/swe_faculty.json');
        expect(swe.totalSessions, 55);
        expect(swe.totalTeachingHours, 110);

        final cubit = ProblemSetupCubit(
          apiClient: _okApiClient(),
          initialProblem: swe,
        );
        addTearDown(cubit.close);

        final firstCourse = cubit.state.problem.courses.first;
        expect(
          cubit.updateCourse(
            firstCourse.id,
            Course(
              id: firstCourse.id,
              name: 'Updated Name',
              department: firstCourse.department,
            ),
          ),
          isTrue,
        );
        expect(
          cubit.state.problem.courses.first.allowedRoomIds,
          equals(firstCourse.allowedRoomIds),
        );

        expect(cubit.addCourse(firstCourse.copyWith(id: 'EXTRA')), isTrue);
        expect(
          cubit.state.problem.courses.last.allowedRoomIds,
          firstCourse.allowedRoomIds,
        );
        cubit.toggleWorkingDay('Tuesday');
        expect(cubit.state.problem.workingSchedule.slotMinutes, 120);

        expect(
          cubit.updateClassroom(
            'H7',
            const Classroom(id: 'H7_NEW', name: 'Hall 7 Renamed'),
          ),
          isTrue,
        );
        expect(
          cubit.state.problem.courses.first.allowedRoomIds,
          contains('H7_NEW'),
        );
        expect(cubit.state.localValidation.valid, isTrue);

        cubit.deleteClassroom('H7_NEW');
        expect(cubit.state.errorMessage, contains('referenced by course'));
        expect(cubit.state.problem.rooms.any((r) => r.id == 'H7_NEW'), isTrue);
      },
    );

    test(
      'validateWithBackend handles valid, invalid, and ApiException responses',
      () async {
        final initial = _readSample('assets/samples/sample_small.json');

        // 1. Valid server response.
        final validCubit = ProblemSetupCubit(
          apiClient: _okApiClient(),
          initialProblem: initial,
        );
        addTearDown(validCubit.close);

        final okRes = await validCubit.validateWithBackend();
        expect(okRes?.valid, isTrue);
        expect(validCubit.state.isServerValidationCurrent, isTrue);
        expect(validCubit.state.canStartOptimization, isTrue);

        // 2. Server returns valid=false.
        final invalidServerCubit = ProblemSetupCubit(
          apiClient: _okApiClient(
            validationResult: const ValidationResult(
              valid: false,
              sessionCount: 4,
              errors: <ValidationIssue>[
                ValidationIssue(
                  code: 'server_rule',
                  path: 'requirements_matrix',
                  message: 'Backend rejected matrix.',
                ),
              ],
              warnings: <ValidationIssue>[],
            ),
          ),
          initialProblem: initial,
        );
        addTearDown(invalidServerCubit.close);

        final badRes = await invalidServerCubit.validateWithBackend();
        expect(badRes?.valid, isFalse);
        expect(invalidServerCubit.state.canStartOptimization, isFalse);
        expect(invalidServerCubit.state.errorMessage, isNotNull);

        // Editing problem advances version past serverValidatedVersion.
        invalidServerCubit.setMatrixHours('L1', 'C1', 3);
        expect(invalidServerCubit.state.isServerValidationCurrent, isFalse);
        expect(invalidServerCubit.state.canStartOptimization, isTrue);

        // 3. Network / 500 ApiException.
        final errorClient = ApiClient(
          baseUrl: 'http://localhost:8000',
          httpClient: MockClient(
            (_) async => http.Response('Service unavailable', 503),
          ),
        );
        final errorCubit = ProblemSetupCubit(
          apiClient: errorClient,
          initialProblem: initial,
        );
        addTearDown(errorCubit.close);

        expect(await errorCubit.validateWithBackend(), isNull);
        expect(errorCubit.state.isValidatingServer, isFalse);
        expect(
          errorCubit.state.errorMessage,
          contains('API validation failed'),
        );
      },
    );
  });

  group('ProblemSetupScreen widget tests', () {
    Future<void> pumpSetupScreen(
      WidgetTester tester, {
      required ProblemSetupCubit cubit,
      Size size = const Size(1440, 900),
      VoidCallback? onContinue,
    }) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: Scaffold(
            body: BlocProvider<ProblemSetupCubit>.value(
              value: cubit,
              child: ProblemSetupScreen(onContinueToOptimize: onContinue),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets(
      'supports sample loading, entity dialog, matrix edit, and validation gating',
      (WidgetTester tester) async {
        var continued = false;
        final cubit = ProblemSetupCubit(
          apiClient: _okApiClient(),
          assetBundle: _FileAssetBundle(),
        );
        addTearDown(cubit.close);

        await pumpSetupScreen(
          tester,
          cubit: cubit,
          onContinue: () => continued = true,
        );

        expect(find.text('Scheduling Problem Definition'), findsOneWidget);
        expect(find.text('Import JSON'), findsOneWidget);
        expect(find.text('Export JSON'), findsOneWidget);
        expect(find.text('Load Sample'), findsOneWidget);
        expect(find.text('Validate with API'), findsOneWidget);
        expect(find.text('Clear Problem'), findsOneWidget);

        // Continue button disabled when empty problem is invalid.
        final continueButtonBefore = tester.widget<FilledButton>(
          find.widgetWithText(FilledButton, 'Continue to Optimization'),
        );
        expect(continueButtonBefore.onPressed, isNull);

        // Load Small sample from menu.
        await tester.tap(find.text('Load Sample'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Small (4h)'));
        await tester.pumpAndSettle();

        expect(cubit.state.problem.totalSessions, 4);
        expect(find.text('Valid Problem'), findsOneWidget);

        // Continue button now enabled and triggers callback.
        await tester.ensureVisible(find.text('Continue to Optimization'));
        await tester.tap(find.text('Continue to Optimization'));
        await tester.pumpAndSettle();
        expect(continued, isTrue);

        // Edit matrix cell L1 x C1 from 2 -> 5 and confirm Total Sessions updates.
        await tester.ensureVisible(find.text('Requirements Matrix'));
        await tester.tap(find.text('Requirements Matrix'));
        await tester.pumpAndSettle();

        final cellFinder = find.byKey(
          const ValueKey<String>('matrix-cell-L1-C1'),
        );
        expect(cellFinder, findsOneWidget);
        await tester.enterText(cellFinder, '5');
        await tester.pumpAndSettle();

        expect(cubit.state.problem.totalSessions, 7);
        expect(find.text('Total Sessions: 7'), findsOneWidget);

        // Validate with API updates status badge.
        await tester.ensureVisible(find.text('Validate with API'));
        await tester.tap(find.text('Validate with API'));
        await tester.pumpAndSettle();
        expect(find.text('Valid (Local & API)'), findsOneWidget);
      },
    );

    testWidgets(
      'supports Entities dialog, Groups & Electives, and Working Schedule tabs',
      (WidgetTester tester) async {
        final cubit = ProblemSetupCubit(
          apiClient: _okApiClient(),
          initialProblem: _readSample('assets/samples/sample_small.json'),
        );
        addTearDown(cubit.close);

        await pumpSetupScreen(tester, cubit: cubit);

        // Add Course via Entities dialog.
        await tester.tap(find.text('Add Course'));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.widgetWithText(TextFormField, 'Course ID'),
          'C3',
        );
        await tester.enterText(
          find.widgetWithText(TextFormField, 'Course Name'),
          'Databases',
        );
        await tester.enterText(
          find.widgetWithText(TextFormField, 'Department'),
          'CS',
        );
        await tester.tap(find.widgetWithText(FilledButton, 'Save'));
        await tester.pumpAndSettle();
        expect(cubit.state.problem.courses.any((c) => c.id == 'C3'), isTrue);

        // Switch to Groups & Electives tab and check duplicate warning for C1/C2.
        await tester.tap(find.text('Groups & Electives'));
        await tester.pumpAndSettle();
        expect(
          find.text('Elective pair (C1, C2) is already configured.'),
          findsOneWidget,
        );

        // Switch to Working Schedule tab, toggle Friday, and add 14:00 slot.
        await tester.tap(find.text('Working Schedule'));
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(FilterChip, 'Friday'));
        await tester.pumpAndSettle();
        expect(
          cubit.state.problem.workingSchedule.days.contains('Friday'),
          isTrue,
        );

        await tester.enterText(
          find.widgetWithText(TextFormField, 'New Time Slot'),
          '14:00',
        );
        await tester.tap(find.widgetWithText(FilledButton, 'Add Slot'));
        await tester.pumpAndSettle();
        expect(
          cubit.state.problem.workingSchedule.slots.contains('14:00'),
          isTrue,
        );
      },
    );

    for (final viewport in const <Size>[Size(1440, 900), Size(1280, 800)]) {
      testWidgets(
        'renders 30x30 large sample matrix with horizontal scrolling and no overflow at ${viewport.width.toInt()}x${viewport.height.toInt()}',
        (WidgetTester tester) async {
          final cubit = ProblemSetupCubit(
            apiClient: _okApiClient(),
            assetBundle: _FileAssetBundle(),
            initialProblem: _readSample('assets/samples/sample_large.json'),
          );
          addTearDown(cubit.close);

          await pumpSetupScreen(tester, cubit: cubit, size: viewport);
          expect(tester.takeException(), isNull);

          await tester.tap(find.text('Requirements Matrix'));
          await tester.pumpAndSettle();

          expect(tester.takeException(), isNull);
          expect(find.text('Total Sessions: 60'), findsOneWidget);

          // Verify horizontal scrolling works across 30 course columns.
          final hScrollable = find.byKey(
            const ValueKey<String>('matrix-horizontal-scroll'),
          );
          expect(hScrollable, findsOneWidget);

          final scrollView = tester.widget<SingleChildScrollView>(hScrollable);
          final controller = scrollView.controller!;
          expect(controller.position.maxScrollExtent, greaterThan(500));

          controller.jumpTo(400);
          await tester.pumpAndSettle();
          expect(controller.offset, 400);
          expect(tester.takeException(), isNull);
        },
      );
    }

    testWidgets(
      'confirms before clearing a populated problem and cancels safely',
      (WidgetTester tester) async {
        final cubit = ProblemSetupCubit(
          apiClient: _okApiClient(),
          assetBundle: _FileAssetBundle(),
          initialProblem: _readSample('assets/samples/sample_small.json'),
        );
        addTearDown(cubit.close);

        await pumpSetupScreen(
          tester,
          cubit: cubit,
          size: const Size(1280, 720),
        );
        expect(cubit.state.problem.courses.length, 2);

        await tester.tap(find.widgetWithText(OutlinedButton, 'Clear Problem'));
        await tester.pumpAndSettle();
        expect(find.text('Clear Problem Definition?'), findsOneWidget);

        await tester.tap(find.widgetWithText(OutlinedButton, 'Cancel'));
        await tester.pumpAndSettle();
        expect(find.text('Clear Problem Definition?'), findsNothing);
        expect(cubit.state.problem.courses.length, 2);

        await tester.tap(find.widgetWithText(OutlinedButton, 'Clear Problem'));
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(FilledButton, 'Clear Problem'));
        await tester.pumpAndSettle();
        expect(cubit.state.problem.courses, isEmpty);
      },
    );
  });
}
