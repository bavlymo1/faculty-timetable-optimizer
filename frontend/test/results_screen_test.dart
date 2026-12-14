import 'dart:convert';
import 'dart:io';

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/core/theme/app_theme.dart';
import 'package:frontend/features/optimization/models/optimization_models.dart';
import 'package:frontend/features/problem_setup/models/problem_models.dart';
import 'package:frontend/features/results/presentation/comparison_tab.dart';
import 'package:frontend/features/results/presentation/results_screen.dart';
import 'package:frontend/features/results/presentation/timetable_tab.dart';

Job _loadJobFixture(String relativePath) {
  final file = File(relativePath);
  expect(file.existsSync(), isTrue, reason: 'Missing fixture $relativePath');
  final json = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
  return Job.fromJson(json);
}

Future<void> _pumpResultsScreen(
  WidgetTester tester, {
  Job? job,
  Size size = const Size(1440, 1000),
  bool isProblemModifiedSinceJob = false,
  VoidCallback? onNavigateToSetup,
  VoidCallback? onNavigateToOptimize,
  VoidCallback? onOpenHistory,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.lightTheme,
      home: Scaffold(
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1360),
              child: ResultsScreen(
                job: job,
                isProblemModifiedSinceJob: isProblemModifiedSinceJob,
                onNavigateToSetup: onNavigateToSetup,
                onNavigateToOptimize: onNavigateToOptimize,
                onOpenHistory: onOpenHistory,
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Problem _sampleProblem() {
  return const Problem(
    courses: <Course>[
      Course(id: 'CS101', name: 'Algorithms', department: 'CS'),
      Course(id: 'CS102', name: 'Databases', department: 'CS'),
      Course(id: 'CS103', name: 'Networks', department: 'CS'),
    ],
    lecturers: <Lecturer>[
      Lecturer(id: 'L1', name: 'Dr. Ada Lovelace', department: 'CS'),
      Lecturer(id: 'L2', name: 'Dr. Alan Turing', department: 'CS'),
    ],
    rooms: <Classroom>[
      Classroom(id: 'R1', name: 'Hall A'),
      Classroom(id: 'R2', name: 'Lab B'),
    ],
    studentGroups: <StudentGroup>[
      StudentGroup(
        id: 'G1',
        name: 'Year 1 A',
        mandatoryCourseIds: <String>['CS101'],
      ),
      StudentGroup(
        id: 'G2',
        name: 'Year 1 B',
        mandatoryCourseIds: <String>['CS102'],
      ),
    ],
    electivePairs: <ElectivePair>[
      ElectivePair(first: 'CS101', second: 'CS103'),
    ],
    requirementsMatrix: <String, Map<String, int>>{
      'L1': <String, int>{'CS101': 1, 'CS102': 0, 'CS103': 1},
      'L2': <String, int>{'CS101': 0, 'CS102': 1, 'CS103': 0},
    },
    workingSchedule: WorkingSchedule(
      days: <String>['Sunday', 'Monday', 'Tuesday'],
      slots: <String>['09:00', '10:00', '11:00'],
    ),
  );
}

Job _buildCustomJob({
  JobStatus status = JobStatus.completed,
  OptimizationMode algorithm = OptimizationMode.compare,
  AlgorithmResult? ga,
  AlgorithmResult? ma,
  ApiErrorDetail? error,
}) {
  return Job(
    jobId: 'custom_job_1',
    algorithm: algorithm,
    status: status,
    createdAt: DateTime.utc(2026, 12, 4, 10),
    startedAt: DateTime.utc(2026, 12, 4, 10, 0, 1),
    finishedAt: status.isTerminal ? DateTime.utc(2026, 12, 4, 10, 0, 5) : null,
    problem: _sampleProblem(),
    config: const OptimizationConfig(),
    progress: null,
    results: JobResults(ga: ga, ma: ma),
    error: error,
  );
}

void main() {
  group('ResultsScreen empty, failed, and modified states', () {
    testWidgets('renders empty state and triggers navigation callbacks', (
      WidgetTester tester,
    ) async {
      var optimizeTapped = false;
      var historyTapped = false;

      await _pumpResultsScreen(
        tester,
        job: null,
        onNavigateToOptimize: () => optimizeTapped = true,
        onOpenHistory: () => historyTapped = true,
      );

      expect(find.text('Optimization Results'), findsOneWidget);
      expect(find.text('No Optimization Results Selected'), findsOneWidget);
      expect(find.text('Go to Optimization'), findsOneWidget);
      expect(find.text('Browse Job History'), findsOneWidget);

      await tester.tap(find.text('Go to Optimization'));
      await tester.tap(find.text('Browse Job History'));
      expect(optimizeTapped, isTrue);
      expect(historyTapped, isTrue);
    });

    testWidgets('renders failed job error banner with navigation buttons', (
      WidgetTester tester,
    ) async {
      final failedJob = _buildCustomJob(
        status: JobStatus.failed,
        algorithm: OptimizationMode.ma,
        error: const ApiErrorDetail(
          code: 'solver_error',
          message: 'Solver aborted due to invalid matrix state.',
          issues: <ValidationIssue>[],
        ),
      );

      await _pumpResultsScreen(tester, job: failedJob);

      expect(find.text('Optimization Results'), findsOneWidget);
      expect(find.text('Job Failed (solver_error)'), findsOneWidget);
      expect(
        find.text('Solver aborted due to invalid matrix state.'),
        findsOneWidget,
      );
      expect(find.text('Go to Optimization'), findsOneWidget);
      expect(find.text('Browse Job History'), findsOneWidget);
    });

    testWidgets(
      'shows warning notice when problem was modified since job run',
      (WidgetTester tester) async {
        final job = _loadJobFixture('test/fixtures/comparison_result.json');
        var setupTapped = false;

        await _pumpResultsScreen(
          tester,
          job: job,
          isProblemModifiedSinceJob: true,
          onNavigateToSetup: () => setupTapped = true,
        );

        expect(
          find.text('Problem Setup Modified Since Job Run'),
          findsOneWidget,
        );
        await tester.tap(find.text('Review Setup'));
        expect(setupTapped, isTrue);
      },
    );
  });

  group('TimetableTab rendering, filtering, overlaps, and conflicts', () {
    testWidgets(
      'renders comparison_result.json timetable using job.problem snapshot and filters',
      (WidgetTester tester) async {
        final job = _loadJobFixture('test/fixtures/comparison_result.json');

        await _pumpResultsScreen(tester, job: job);

        expect(find.text('Optimization Results'), findsOneWidget);
        expect(find.byType(TimetableGrid), findsOneWidget);

        // Snapshot names & schedule headers
        expect(find.text('Sunday'), findsOneWidget);
        expect(find.text('Monday'), findsOneWidget);
        expect(find.text('09:00'), findsOneWidget);
        expect(find.text('10:00'), findsOneWidget);
        expect(find.text('Course 1'), findsNWidgets(2));
        expect(find.text('Course 2'), findsNWidgets(2));
        expect(find.text('Lecturer 1'), findsNWidgets(2));
        expect(find.text('Lecturer 2'), findsNWidgets(2));
        expect(find.text('Room 1'), findsNWidgets(4));
        expect(find.text('Showing 4 of 4 scheduled sessions'), findsOneWidget);

        // Filter by Student Group -> Group 1
        await tester.tap(find.text('All groups'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Group 1').last);
        await tester.pumpAndSettle();

        expect(find.text('Showing 2 of 4 scheduled sessions'), findsOneWidget);
        expect(find.text('Course 1'), findsNWidgets(2));
        expect(find.text('Course 2'), findsNothing);

        // Filter further by Lecturer -> Lecturer 2 -> 0 matches
        await tester.tap(find.text('All lecturers'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Lecturer 2').last);
        await tester.pumpAndSettle();

        expect(find.text('No Matching Sessions'), findsOneWidget);

        // Reset Filters restores all 4 sessions
        await tester.tap(find.text('Reset Filters').first);
        await tester.pumpAndSettle();
        expect(find.text('Showing 4 of 4 scheduled sessions'), findsOneWidget);
        expect(find.text('Course 2'), findsNWidgets(2));
      },
    );

    testWidgets(
      'renders overlapping sessions stacked in same cell and highlights hard conflicts only',
      (WidgetTester tester) async {
        final job = _buildCustomJob(
          algorithm: OptimizationMode.compare,
          ga: const AlgorithmResult(
            algorithm: AlgorithmType.ga,
            feasible: false,
            fitness: Fitness(hardViolations: 1, softPenalty: 5),
            constraintBreakdown: Breakdown(
              lecturerConflicts: 0,
              roomConflicts: 1,
              groupConflicts: 0,
              electiveOverlaps: 1,
              studentGaps: 0,
            ),
            assignments: <Assignment>[
              Assignment(
                sessionId: 'S1',
                courseId: 'CS101',
                lecturerId: 'L1',
                roomId: 'R1',
                day: 'Sunday',
                slot: '09:00',
                groupIds: <String>['G1'],
              ),
              Assignment(
                sessionId: 'S2',
                courseId: 'CS102',
                lecturerId: 'L2',
                roomId: 'R1',
                day: 'Sunday',
                slot: '09:00',
                groupIds: <String>['G2'],
              ),
              Assignment(
                sessionId: 'S3',
                courseId: 'CS103',
                lecturerId: 'L1',
                roomId: 'R2',
                day: 'Monday',
                slot: '10:00',
                groupIds: <String>['G1'],
              ),
            ],
            metrics: Metrics(
              elapsedMs: 120,
              generations: 25,
              fitnessEvaluations: 1500,
              seed: 42,
              stopReason: StopReason.maxGenerations,
            ),
            history: <HistoryPoint>[
              HistoryPoint(
                generation: 0,
                fitnessEvaluations: 80,
                fitness: Fitness(hardViolations: 2, softPenalty: 5),
                elapsedMs: 10,
              ),
              HistoryPoint(
                generation: 25,
                fitnessEvaluations: 1500,
                fitness: Fitness(hardViolations: 1, softPenalty: 5),
                elapsedMs: 120,
              ),
            ],
            constraintDetails: <ConstraintDetail>[
              ConstraintDetail(
                kind: ConstraintKind.roomConflict,
                resourceIds: <String>['R1'],
                day: 'Sunday',
                slots: <String>['09:00'],
                sessionIds: <String>['S1', 'S2'],
                count: 1,
              ),
              // Soft constraint must NOT trigger Conflict tag on S3
              ConstraintDetail(
                kind: ConstraintKind.electiveOverlap,
                resourceIds: <String>['CS101', 'CS103'],
                day: 'Monday',
                slots: <String>['10:00'],
                sessionIds: <String>['S3'],
                count: 1,
              ),
            ],
          ),
          ma: const AlgorithmResult(
            algorithm: AlgorithmType.ma,
            feasible: true,
            fitness: Fitness(hardViolations: 0, softPenalty: 0),
            constraintBreakdown: Breakdown(
              lecturerConflicts: 0,
              roomConflicts: 0,
              groupConflicts: 0,
              electiveOverlaps: 0,
              studentGaps: 0,
            ),
            assignments: <Assignment>[
              Assignment(
                sessionId: 'S1',
                courseId: 'CS101',
                lecturerId: 'L1',
                roomId: 'R1',
                day: 'Sunday',
                slot: '09:00',
                groupIds: <String>['G1'],
              ),
            ],
            metrics: Metrics(
              elapsedMs: 90,
              generations: 10,
              fitnessEvaluations: 800,
              seed: 42,
              stopReason: StopReason.optimal,
            ),
            history: <HistoryPoint>[
              HistoryPoint(
                generation: 10,
                fitnessEvaluations: 800,
                fitness: Fitness(hardViolations: 0, softPenalty: 0),
                elapsedMs: 90,
              ),
            ],
            constraintDetails: <ConstraintDetail>[],
          ),
        );

        await _pumpResultsScreen(tester, job: job);

        // Both overlapping sessions S1 and S2 in (Sunday, 09:00) are rendered
        expect(find.text('Algorithms'), findsOneWidget);
        expect(find.text('Databases'), findsOneWidget);
        expect(find.text('Networks'), findsOneWidget);

        // Only S1 and S2 have hard conflict tag (not S3 which only has soft elective overlap)
        expect(find.text('Conflict'), findsNWidgets(2));

        // Switch GA -> MA toggle updates the visible timetable
        await tester.tap(find.text('MA'));
        await tester.pumpAndSettle();
        expect(find.text('Showing 1 of 1 scheduled sessions'), findsOneWidget);
        expect(find.text('Conflict'), findsNothing);
      },
    );
  });

  group('ConstraintAnalysisTab banners and constraint details table', () {
    testWidgets('renders Feasible Solution banner for comparison_result.json', (
      WidgetTester tester,
    ) async {
      final job = _loadJobFixture('test/fixtures/comparison_result.json');
      await _pumpResultsScreen(tester, job: job);

      await tester.tap(find.text('Constraint Analysis'));
      await tester.pumpAndSettle();

      expect(find.text('Feasible Solution'), findsOneWidget);
      expect(find.text('Must Equal 0'), findsOneWidget);
      expect(
        find.text('S = 5 * elective_overlaps + 1 * student_gaps'),
        findsOneWidget,
      );
      expect(find.text('No Constraint Violations Recorded'), findsOneWidget);
    });

    testWidgets(
      'renders Partial Solution banner for job_cancelled.json even when feasible=true',
      (WidgetTester tester) async {
        final job = _loadJobFixture('test/fixtures/job_cancelled.json');
        await _pumpResultsScreen(tester, job: job);

        // Switch to MA whose stop_reason is cancelled (job.status is also cancelled)
        await tester.tap(find.text('MA'));
        await tester.pumpAndSettle();

        await tester.tap(find.text('Constraint Analysis'));
        await tester.pumpAndSettle();

        expect(find.text('Partial Solution'), findsOneWidget);
        expect(find.text('Feasible Solution'), findsNothing);
      },
    );

    testWidgets(
      'renders Infeasible Solution banner and all 5 constraint kinds with resolved names',
      (WidgetTester tester) async {
        final job = _buildCustomJob(
          algorithm: OptimizationMode.ga,
          ga: const AlgorithmResult(
            algorithm: AlgorithmType.ga,
            feasible: false,
            fitness: Fitness(hardViolations: 3, softPenalty: 6),
            constraintBreakdown: Breakdown(
              lecturerConflicts: 1,
              roomConflicts: 1,
              groupConflicts: 1,
              electiveOverlaps: 1,
              studentGaps: 1,
            ),
            assignments: <Assignment>[
              Assignment(
                sessionId: 'S1',
                courseId: 'CS101',
                lecturerId: 'L1',
                roomId: 'R1',
                day: 'Sunday',
                slot: '09:00',
                groupIds: <String>['G1'],
              ),
            ],
            metrics: Metrics(
              elapsedMs: 250,
              generations: 50,
              fitnessEvaluations: 3000,
              seed: 42,
              stopReason: StopReason.evaluationBudget,
            ),
            history: <HistoryPoint>[
              HistoryPoint(
                generation: 50,
                fitnessEvaluations: 3000,
                fitness: Fitness(hardViolations: 3, softPenalty: 6),
                elapsedMs: 250,
              ),
            ],
            constraintDetails: <ConstraintDetail>[
              ConstraintDetail(
                kind: ConstraintKind.lecturerConflict,
                resourceIds: <String>['L1'],
                day: 'Sunday',
                slots: <String>['09:00'],
                sessionIds: <String>['S1', 'S2'],
                count: 1,
              ),
              ConstraintDetail(
                kind: ConstraintKind.roomConflict,
                resourceIds: <String>['R1'],
                day: 'Sunday',
                slots: <String>['09:00'],
                sessionIds: <String>['S1', 'S3'],
                count: 1,
              ),
              ConstraintDetail(
                kind: ConstraintKind.groupConflict,
                resourceIds: <String>['G1'],
                day: 'Monday',
                slots: <String>['10:00'],
                sessionIds: <String>['S4', 'S5'],
                count: 1,
              ),
              ConstraintDetail(
                kind: ConstraintKind.electiveOverlap,
                resourceIds: <String>['CS101', 'CS103'],
                day: 'Tuesday',
                slots: <String>['11:00'],
                sessionIds: <String>['S6', 'S7'],
                count: 1,
              ),
              ConstraintDetail(
                kind: ConstraintKind.studentGap,
                resourceIds: <String>['G2'],
                day: 'Tuesday',
                slots: <String>['10:00'],
                sessionIds: <String>[],
                count: 1,
              ),
            ],
          ),
        );

        await _pumpResultsScreen(tester, job: job);
        await tester.tap(find.text('Constraint Analysis'));
        await tester.pumpAndSettle();

        expect(find.text('Infeasible Solution'), findsOneWidget);
        expect(find.text('(3, 6)'), findsOneWidget);

        // 3 hard + 2 soft severity badges (note electiveOverlap must be Soft!)
        expect(find.text('Hard'), findsNWidgets(3));
        expect(find.text('Soft'), findsNWidgets(2));

        // All 5 constraint type labels
        expect(find.text('Lecturer Conflict'), findsOneWidget);
        expect(find.text('Classroom Conflict'), findsOneWidget);
        expect(find.text('Group Conflict'), findsOneWidget);
        expect(find.text('Elective Overlap'), findsOneWidget);
        expect(find.text('Student Gap'), findsOneWidget);

        // Resolved names from job.problem
        expect(find.text('Dr. Ada Lovelace'), findsOneWidget);
        expect(find.text('Hall A'), findsOneWidget);
        expect(find.text('Year 1 A'), findsOneWidget);
        expect(find.text('Algorithms, Networks'), findsOneWidget);
        expect(find.text('Year 1 B'), findsOneWidget);
      },
    );
  });

  group('ComparisonTab table, missing MA handling, and ConvergenceChart', () {
    testWidgets(
      'renders comparison table, 1-point ConvergenceChart, and BarCharts for comparison_result.json',
      (WidgetTester tester) async {
        final job = _loadJobFixture('test/fixtures/comparison_result.json');
        await _pumpResultsScreen(tester, job: job);

        await tester.tap(find.text('Comparison'));
        await tester.pumpAndSettle();

        expect(find.text('Algorithm Comparison'), findsOneWidget);
        expect(find.text('Hard violations'), findsOneWidget);
        expect(find.text('Soft penalty'), findsOneWidget);
        expect(find.text('Fitness (H, S)'), findsOneWidget);
        expect(find.text('Execution time'), findsOneWidget);
        expect(find.text('Generations'), findsOneWidget);
        expect(find.text('Fitness evaluations'), findsOneWidget);
        expect(find.text('Seed'), findsOneWidget);
        expect(find.text('Stop reason'), findsOneWidget);

        expect(find.byType(ConvergenceChart), findsOneWidget);
        expect(find.byType(LineChart), findsNWidgets(2));
        expect(find.byType(BarChart), findsNWidgets(3));

        // Toggle x-axis cleanly on 1-point history
        await tester.tap(find.text('By Generations'));
        await tester.pumpAndSettle();
        expect(find.byType(LineChart), findsNWidgets(2));

        await tester.tap(find.text('By Fitness Evaluations'));
        await tester.pumpAndSettle();
        expect(find.byType(LineChart), findsNWidgets(2));
      },
    );

    testWidgets(
      'handles missing MA gracefully in job_progress.json with Not available column',
      (WidgetTester tester) async {
        final job = _loadJobFixture('test/fixtures/job_progress.json');
        await _pumpResultsScreen(tester, job: job);

        // Only GA is available so toggle is replaced by single badge
        expect(find.text('Showing Genetic Algorithm (GA)'), findsOneWidget);

        await tester.tap(find.text('Comparison'));
        await tester.pumpAndSettle();

        expect(find.text('Partial Comparison Data'), findsOneWidget);
        expect(find.text('Not available'), findsWidgets);
        // BarChart comparison is omitted when one algorithm is missing
        expect(find.byType(BarChart), findsNothing);
        // LineCharts still render for GA
        expect(find.byType(LineChart), findsNWidgets(2));
      },
    );

    testWidgets(
      'renders multi-point ConvergenceChart across Evaluations and Generations toggles',
      (WidgetTester tester) async {
        final job = _buildCustomJob(
          ga: const AlgorithmResult(
            algorithm: AlgorithmType.ga,
            feasible: true,
            fitness: Fitness(hardViolations: 0, softPenalty: 7),
            constraintBreakdown: Breakdown(
              lecturerConflicts: 0,
              roomConflicts: 0,
              groupConflicts: 0,
              electiveOverlaps: 1,
              studentGaps: 2,
            ),
            assignments: <Assignment>[],
            metrics: Metrics(
              elapsedMs: 310,
              generations: 40,
              fitnessEvaluations: 3200,
              seed: 42,
              stopReason: StopReason.maxGenerations,
            ),
            history: <HistoryPoint>[
              HistoryPoint(
                generation: 0,
                fitnessEvaluations: 80,
                fitness: Fitness(hardViolations: 4, softPenalty: 18),
                elapsedMs: 12,
              ),
              HistoryPoint(
                generation: 20,
                fitnessEvaluations: 1600,
                fitness: Fitness(hardViolations: 1, softPenalty: 11),
                elapsedMs: 150,
              ),
              HistoryPoint(
                generation: 40,
                fitnessEvaluations: 3200,
                fitness: Fitness(hardViolations: 0, softPenalty: 7),
                elapsedMs: 310,
              ),
            ],
            constraintDetails: <ConstraintDetail>[],
          ),
          ma: const AlgorithmResult(
            algorithm: AlgorithmType.ma,
            feasible: true,
            fitness: Fitness(hardViolations: 0, softPenalty: 3),
            constraintBreakdown: Breakdown(
              lecturerConflicts: 0,
              roomConflicts: 0,
              groupConflicts: 0,
              electiveOverlaps: 0,
              studentGaps: 3,
            ),
            assignments: <Assignment>[],
            metrics: Metrics(
              elapsedMs: 280,
              generations: 30,
              fitnessEvaluations: 2900,
              seed: 42,
              stopReason: StopReason.maxGenerations,
            ),
            history: <HistoryPoint>[
              HistoryPoint(
                generation: 0,
                fitnessEvaluations: 80,
                fitness: Fitness(hardViolations: 3, softPenalty: 15),
                elapsedMs: 14,
              ),
              HistoryPoint(
                generation: 15,
                fitnessEvaluations: 1450,
                fitness: Fitness(hardViolations: 0, softPenalty: 6),
                elapsedMs: 140,
              ),
              HistoryPoint(
                generation: 30,
                fitnessEvaluations: 2900,
                fitness: Fitness(hardViolations: 0, softPenalty: 3),
                elapsedMs: 280,
              ),
            ],
            constraintDetails: <ConstraintDetail>[],
          ),
        );

        await _pumpResultsScreen(tester, job: job);
        await tester.tap(find.text('Comparison'));
        await tester.pumpAndSettle();

        expect(find.byType(LineChart), findsNWidgets(2));
        expect(find.byType(BarChart), findsNWidgets(3));
        expect(find.text('(0, 7)'), findsOneWidget);
        expect(find.text('(0, 3)'), findsOneWidget);
        expect(find.text('310 ms'), findsOneWidget);
        expect(find.text('280 ms'), findsOneWidget);

        await tester.tap(find.text('By Generations'));
        await tester.pumpAndSettle();
        expect(find.byType(LineChart), findsNWidgets(2));
      },
    );

    testWidgets(
      'renders MA-only 1-point ComparisonTab without GA chart legend or overflow',
      (WidgetTester tester) async {
        final job = _buildCustomJob(
          algorithm: OptimizationMode.ma,
          ga: null,
          ma: const AlgorithmResult(
            algorithm: AlgorithmType.ma,
            feasible: true,
            fitness: Fitness(hardViolations: 0, softPenalty: 0),
            constraintBreakdown: Breakdown(
              lecturerConflicts: 0,
              roomConflicts: 0,
              groupConflicts: 0,
              electiveOverlaps: 0,
              studentGaps: 0,
            ),
            assignments: <Assignment>[],
            metrics: Metrics(
              elapsedMs: 110,
              generations: 12,
              fitnessEvaluations: 1040,
              seed: 42,
              stopReason: StopReason.optimal,
            ),
            history: <HistoryPoint>[
              HistoryPoint(
                generation: 12,
                fitnessEvaluations: 1040,
                fitness: Fitness(hardViolations: 0, softPenalty: 0),
                elapsedMs: 110,
              ),
            ],
            constraintDetails: <ConstraintDetail>[],
          ),
        );

        await _pumpResultsScreen(tester, job: job, size: const Size(1366, 768));
        await tester.tap(find.text('Comparison'));
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.byType(LineChart), findsNWidgets(2));
        expect(find.text('110 ms'), findsOneWidget);
      },
    );

    for (final viewport in const <Size>[
      Size(1280, 720),
      Size(1024, 768),
      Size(2560, 1440),
    ]) {
      testWidgets(
        'renders stress data (long IDs, 3 overlapping conflicts, 200k history) with zero overflow at ${viewport.width.toInt()}x${viewport.height.toInt()}',
        (WidgetTester tester) async {
          const longProblem = Problem(
            courses: <Course>[
              Course(
                id: 'CS-ADV-401-ARCHITECTURES-ENTERPRISE-DISTRIBUTED-SYSTEMS-MOD1',
                name: 'Distributed Systems and Cloud Computing Seminar',
                department: 'Department of Computer Science',
              ),
              Course(
                id: 'AI-OPT-502-METAHEURISTIC-COMPUTATION-MOD2',
                name: 'Evolutionary Computation and Combinatorial Optimization',
                department: 'Department of Artificial Intelligence',
              ),
              Course(
                id: 'SE-VER-310-QUALITY',
                name: 'Formal Verification and Automated Software Testing',
                department: 'Software Engineering',
              ),
            ],
            lecturers: <Lecturer>[
              Lecturer(
                id: 'L_LONG_1',
                name: 'Prof. Dr. Augusta Ada King-Noel Countess of Lovelace',
                department: 'CS',
              ),
            ],
            rooms: <Classroom>[
              Classroom(
                id: 'BLDG_A_101',
                name: 'Main Engineering Amphitheater Hall 101',
              ),
            ],
            studentGroups: <StudentGroup>[
              StudentGroup(
                id: 'GRP_HONORS_Y4',
                name: 'Fourth Year Honors Computer Science Cohort',
                mandatoryCourseIds: <String>[
                  'CS-ADV-401-ARCHITECTURES-ENTERPRISE-DISTRIBUTED-SYSTEMS-MOD1',
                ],
              ),
            ],
            electivePairs: <ElectivePair>[
              ElectivePair(
                first: 'CS-ADV-401-ARCHITECTURES-ENTERPRISE-DISTRIBUTED-SYSTEMS-MOD1',
                second: 'AI-OPT-502-METAHEURISTIC-COMPUTATION-MOD2',
              ),
            ],
            requirementsMatrix: <String, Map<String, int>>{
              'L_LONG_1': <String, int>{
                'CS-ADV-401-ARCHITECTURES-ENTERPRISE-DISTRIBUTED-SYSTEMS-MOD1':
                    1,
                'AI-OPT-502-METAHEURISTIC-COMPUTATION-MOD2': 1,
                'SE-VER-310-QUALITY': 1,
              },
            },
            workingSchedule: WorkingSchedule(
              days: WorkingSchedule.validDays,
              slots: <String>[
                '09:00',
                '10:00',
                '11:00',
                '12:00',
                '13:00',
                '14:00',
              ],
            ),
          );

          final history = <HistoryPoint>[
            for (var g = 0; g < 20; g++)
              HistoryPoint(
                generation: g * 10,
                fitnessEvaluations: (g + 1) * 10000,
                fitness: Fitness(
                  hardViolations: g < 18 ? 2 : 1,
                  softPenalty: 60 - g * 2,
                ),
                elapsedMs: (g + 1) * 700,
              ),
          ];

          final stressJob = Job(
            jobId: 'stress_job_1',
            algorithm: OptimizationMode.compare,
            status: JobStatus.completed,
            createdAt: DateTime.utc(2026, 12, 4, 10),
            startedAt: DateTime.utc(2026, 12, 4, 10, 0, 1),
            finishedAt: DateTime.utc(2026, 12, 4, 10, 0, 15),
            problem: longProblem,
            config: const OptimizationConfig(),
            progress: null,
            results: JobResults(
              ga: AlgorithmResult(
                algorithm: AlgorithmType.ga,
                feasible: false,
                fitness: const Fitness(hardViolations: 1, softPenalty: 12),
                constraintBreakdown: const Breakdown(
                  lecturerConflicts: 1,
                  roomConflicts: 0,
                  groupConflicts: 0,
                  electiveOverlaps: 1,
                  studentGaps: 7,
                ),
                assignments: const <Assignment>[
                  Assignment(
                    sessionId: 'S1',
                    courseId: 'CS-ADV-401-ARCHITECTURES-ENTERPRISE-DISTRIBUTED-SYSTEMS-MOD1',
                    lecturerId: 'L_LONG_1',
                    roomId: 'BLDG_A_101',
                    day: 'Sunday',
                    slot: '09:00',
                    groupIds: <String>['GRP_HONORS_Y4'],
                  ),
                  Assignment(
                    sessionId: 'S2',
                    courseId: 'AI-OPT-502-METAHEURISTIC-COMPUTATION-MOD2',
                    lecturerId: 'L_LONG_1',
                    roomId: 'BLDG_A_101',
                    day: 'Sunday',
                    slot: '09:00',
                    groupIds: <String>['GRP_HONORS_Y4'],
                  ),
                  Assignment(
                    sessionId: 'S3',
                    courseId: 'SE-VER-310-QUALITY',
                    lecturerId: 'L_LONG_1',
                    roomId: 'BLDG_A_101',
                    day: 'Sunday',
                    slot: '09:00',
                    groupIds: <String>['GRP_HONORS_Y4'],
                  ),
                ],
                metrics: const Metrics(
                  elapsedMs: 14820,
                  generations: 200,
                  fitnessEvaluations: 200000,
                  seed: 42,
                  stopReason: StopReason.evaluationBudget,
                ),
                history: history,
                constraintDetails: const <ConstraintDetail>[
                  ConstraintDetail(
                    kind: ConstraintKind.lecturerConflict,
                    resourceIds: <String>['L_LONG_1'],
                    day: 'Sunday',
                    slots: <String>['09:00'],
                    sessionIds: <String>['S1', 'S2', 'S3'],
                    count: 1,
                  ),
                  ConstraintDetail(
                    kind: ConstraintKind.electiveOverlap,
                    resourceIds: <String>[
                      'CS-ADV-401-ARCHITECTURES-ENTERPRISE-DISTRIBUTED-SYSTEMS-MOD1',
                      'AI-OPT-502-METAHEURISTIC-COMPUTATION-MOD2',
                    ],
                    day: 'Sunday',
                    slots: <String>['09:00'],
                    sessionIds: <String>['S1', 'S2'],
                    count: 1,
                  ),
                ],
              ),
              ma: AlgorithmResult(
                algorithm: AlgorithmType.ma,
                feasible: true,
                fitness: const Fitness(hardViolations: 0, softPenalty: 5),
                constraintBreakdown: const Breakdown(
                  lecturerConflicts: 0,
                  roomConflicts: 0,
                  groupConflicts: 0,
                  electiveOverlaps: 1,
                  studentGaps: 0,
                ),
                assignments: const <Assignment>[],
                metrics: const Metrics(
                  elapsedMs: 13800,
                  generations: 190,
                  fitnessEvaluations: 190000,
                  seed: 42,
                  stopReason: StopReason.maxGenerations,
                ),
                history: history,
                constraintDetails: const <ConstraintDetail>[],
              ),
            ),
            error: null,
          );

          await _pumpResultsScreen(tester, job: stressJob, size: viewport);
          expect(tester.takeException(), isNull);
          expect(find.text('Conflict'), findsNWidgets(3));
          if (viewport.height == 1440) {
            expect(find.text('14:00').hitTestable(), findsOneWidget);
          }

          await tester.tap(find.text('Constraint Analysis'));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          expect(find.text('1 Violation'), findsOneWidget);

          await tester.tap(find.text('Comparison'));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          expect(find.byType(LineChart), findsNWidgets(2));

          await tester.ensureVisible(find.text('By Generations'));
          await tester.tap(find.text('By Generations'));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        },
      );
    }

    testWidgets(
      'highlights lexicographic winner and renders separate hard/soft bar charts even when infeasible has lower soft penalty',
      (WidgetTester tester) async {
        final job = _buildCustomJob(
          ga: const AlgorithmResult(
            algorithm: AlgorithmType.ga,
            feasible: false,
            fitness: Fitness(hardViolations: 1, softPenalty: 0),
            constraintBreakdown: Breakdown(
              lecturerConflicts: 1,
              roomConflicts: 0,
              groupConflicts: 0,
              electiveOverlaps: 0,
              studentGaps: 0,
            ),
            assignments: <Assignment>[],
            metrics: Metrics(
              elapsedMs: 120,
              generations: 25,
              fitnessEvaluations: 2000,
              seed: 42,
              stopReason: StopReason.evaluationBudget,
            ),
            history: <HistoryPoint>[
              HistoryPoint(
                generation: 25,
                fitnessEvaluations: 2000,
                fitness: Fitness(hardViolations: 1, softPenalty: 0),
                elapsedMs: 120,
              ),
            ],
            constraintDetails: <ConstraintDetail>[],
          ),
          ma: const AlgorithmResult(
            algorithm: AlgorithmType.ma,
            feasible: true,
            fitness: Fitness(hardViolations: 0, softPenalty: 120),
            constraintBreakdown: Breakdown(
              lecturerConflicts: 0,
              roomConflicts: 0,
              groupConflicts: 0,
              electiveOverlaps: 0,
              studentGaps: 120,
            ),
            assignments: <Assignment>[],
            metrics: Metrics(
              elapsedMs: 180,
              generations: 20,
              fitnessEvaluations: 2000,
              seed: 42,
              stopReason: StopReason.maxGenerations,
            ),
            history: <HistoryPoint>[
              HistoryPoint(
                generation: 20,
                fitnessEvaluations: 2000,
                fitness: Fitness(hardViolations: 0, softPenalty: 120),
                elapsedMs: 180,
              ),
            ],
            constraintDetails: <ConstraintDetail>[],
          ),
        );

        await _pumpResultsScreen(tester, job: job);
        await tester.tap(find.text('Comparison'));
        await tester.pumpAndSettle();

        final tableFinder = find.byType(DataTable);
        final gaFitnessText = tester.widget<Text>(
          find.descendant(of: tableFinder, matching: find.text('(1, 0)')),
        );
        final maFitnessText = tester.widget<Text>(
          find.descendant(of: tableFinder, matching: find.text('(0, 120)')),
        );
        expect(gaFitnessText.style?.color, equals(AppColors.onSurface));
        expect(maFitnessText.style?.color, equals(AppColors.accent));

        final gaSoftText = tester.widget<Text>(
          find.descendant(of: tableFinder, matching: find.text('0')).last,
        );
        final maSoftText = tester.widget<Text>(
          find.descendant(of: tableFinder, matching: find.text('120')),
        );
        expect(gaSoftText.style?.color, equals(AppColors.onSurface));
        expect(maSoftText.style?.color, equals(AppColors.onSurface));

        expect(find.byType(BarChart), findsNWidgets(3));
        expect(
          find.text('Final Hard Violations (Primary Objective)'),
          findsOneWidget,
        );
        expect(
          find.text('Final Soft Penalty (Tie-Breaker Objective)'),
          findsOneWidget,
        );
        expect(find.text('Execution Time Comparison (ms)'), findsOneWidget);
        expect(find.text('GA: 1 violations'), findsOneWidget);
        expect(find.text('MA: 0 violations'), findsOneWidget);
        expect(find.text('GA: 0 penalty'), findsOneWidget);
        expect(find.text('MA: 120 penalty'), findsOneWidget);
        expect(find.textContaining('Total Penalty'), findsNothing);
        expect(find.textContaining('100×Hard'), findsNothing);
      },
    );

    testWidgets(
      'renders two-hour timetable slot ranges when slot_minutes is 120',
      (WidgetTester tester) async {
        final job = _loadJobFixture('test/fixtures/comparison_result.json');
        final problem = job.problem.copyWith(
          workingSchedule: const WorkingSchedule(
            days: ['Sunday', 'Monday', 'Tuesday'],
            slots: ['08:00', '10:00', '12:00', '14:00'],
            slotMinutes: 120,
          ),
        );
        final data = job.results.ma!.toJson();
        for (final assignment in data['assignments']) {
          if (assignment['slot'] == '09:00') assignment['slot'] = '08:00';
        }
        final result = AlgorithmResult.fromJson(data);
        await tester.binding.setSurfaceSize(const Size(1280, 900));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: TimetableTab(problem: problem, result: result),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('08:00–10:00'), findsOneWidget);
        expect(find.text('10:00–12:00'), findsOneWidget);
        expect(find.text('12:00–14:00'), findsOneWidget);
        expect(find.text('14:00–16:00'), findsOneWidget);
      },
    );
  });
}
