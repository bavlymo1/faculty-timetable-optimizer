import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:frontend/app.dart';
import 'package:frontend/core/network/api_client.dart';
import 'package:frontend/core/widgets/app_shell.dart';
import 'package:frontend/features/optimization/models/optimization_models.dart';

class _MissingAssetBundle extends CachingAssetBundle {
  @override
  Future<ByteData> load(String key) async {
    throw FlutterError('Unable to load asset: "$key".');
  }
}

Map<String, dynamic> _readJson(String relativePath) {
  final file = File(relativePath);
  expect(file.existsSync(), isTrue, reason: 'Missing fixture $relativePath');
  return jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
}

void main() {
  setUp(() {
    rootBundle.clear();
  });

  Future<void> pumpApp(WidgetTester tester, ApiClient apiClient) async {
    tester.view.physicalSize = const Size(1440, 960);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(FacultyTimetableApp(apiClient: apiClient));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pumpAndSettle();
  }

  testWidgets(
    'journey (a): startup health, sample load, Compare Both polling across screen switches, and Results inspection',
    (WidgetTester tester) async {
      final acceptedJson = _readJson('test/fixtures/job_accepted.json');
      final progressJson = _readJson('test/fixtures/job_progress.json');
      final completedJson = _readJson('test/fixtures/comparison_result.json');

      var pollCount = 0;
      var compareRequested = false;

      final apiClient = ApiClient(
        baseUrl: 'http://localhost:8000',
        httpClient: MockClient((request) async {
          if (request.method == 'GET' && request.url.path == '/api/health') {
            return http.Response(jsonEncode({'status': 'ok'}), 200);
          }
          if (request.method == 'POST' && request.url.path == '/api/compare') {
            compareRequested = true;
            return http.Response(jsonEncode(acceptedJson), 202);
          }
          if (request.method == 'GET' &&
              request.url.path == '/api/jobs/fixture_001') {
            pollCount++;
            if (pollCount == 1) {
              return http.Response(jsonEncode(progressJson), 200);
            }
            return http.Response(jsonEncode(completedJson), 200);
          }
          return http.Response(jsonEncode({'detail': 'Not Found'}), 404);
        }),
      );

      await pumpApp(tester, apiClient);

      // Startup health + default small sample loaded.
      expect(find.text('API: ok'), findsOneWidget);
      expect(find.text('Scheduling Problem Definition'), findsOneWidget);
      expect(find.text('Loaded Small (4h) sample dataset.'), findsOneWidget);

      // Navigate to Optimize via ProblemSetupScreen CTA.
      await tester.ensureVisible(find.text('Continue to Optimization'));
      await tester.tap(find.text('Continue to Optimization'));
      await tester.pumpAndSettle();
      expect(find.text('Algorithm Execution Workspace'), findsOneWidget);

      // Select Compare Both and start run.
      await tester.tap(find.text('Compare Both'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Start Optimization'));
      await tester.tap(find.text('Start Optimization'));
      await tester.pump();

      expect(compareRequested, isTrue);
      expect(find.text('Job Queued'), findsOneWidget);

      // Switch to Results while queued (before first poll returns currentJob) — polling stays alive across navigation.
      await tester.tap(find.text('Results'));
      await tester.pump();
      expect(find.text('No Optimization Results Selected'), findsOneWidget);
      expect(find.text('Job Queued'), findsOneWidget);

      // Switch to Problem Setup and advance past the 400ms poll interval.
      await tester.tap(find.text('Problem Setup').first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 450));

      expect(pollCount, 1);
      expect(find.text('Job Running'), findsOneWidget);

      // Tapping the top-bar active job pill navigates back to Optimize.
      await tester.tap(find.text('Job Running'));
      await tester.pump();
      expect(find.text('Algorithm Execution Workspace'), findsOneWidget);
      expect(find.text('Live Job Monitoring'), findsOneWidget);
      expect(find.text('80 / 15000'), findsOneWidget);

      // Advance next 400ms poll -> job completes.
      await tester.pump(const Duration(milliseconds: 450));
      await tester.pumpAndSettle();

      expect(pollCount, 2);
      expect(find.text('Completed'), findsWidgets);
      expect(find.text('Job Running'), findsNothing);
      expect(find.text('View Detailed Results'), findsOneWidget);

      // Navigate to Results and inspect all 3 tabs.
      await tester.ensureVisible(find.text('View Detailed Results'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('View Detailed Results'));
      await tester.pumpAndSettle();
      expect(find.text('Optimization Results'), findsOneWidget);

      // Timetable tab (default): shows snapshot entities.
      expect(find.text('C1'), findsWidgets);
      expect(find.text('Course 1'), findsWidgets);
      expect(find.text('C2'), findsWidgets);
      expect(find.text('Course 2'), findsWidgets);

      // Switch to Constraint Analysis tab.
      await tester.ensureVisible(find.text('Constraint Analysis'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Constraint Analysis'));
      await tester.pumpAndSettle();
      expect(find.text('Feasible Solution'), findsOneWidget);
      expect(find.text('Hard Violations'), findsOneWidget);
      expect(find.text('Soft Penalty'), findsOneWidget);

      // Switch to Comparison tab.
      await tester.ensureVisible(find.text('Comparison'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Comparison'));
      await tester.pumpAndSettle();
      expect(find.text('Algorithm Comparison'), findsOneWidget);
      expect(find.text('Convergence Comparison'), findsOneWidget);
      expect(find.text('Execution Time & Solution Quality'), findsOneWidget);
    },
  );

  testWidgets(
    'journey (b): start run, navigate away and back, cancel optimization, and inspect partial cancelled results',
    (WidgetTester tester) async {
      final acceptedJson = _readJson('test/fixtures/job_accepted.json');
      final progressJson = _readJson('test/fixtures/job_progress.json');
      final cancelledJson = _readJson('test/fixtures/job_cancelled.json');

      var cancelCalled = false;

      final apiClient = ApiClient(
        baseUrl: 'http://localhost:8000',
        httpClient: MockClient((request) async {
          if (request.method == 'GET' && request.url.path == '/api/health') {
            return http.Response(jsonEncode({'status': 'ok'}), 200);
          }
          if (request.method == 'POST' && request.url.path == '/api/optimize') {
            return http.Response(jsonEncode(acceptedJson), 202);
          }
          if (request.method == 'POST' &&
              request.url.path == '/api/jobs/fixture_001/cancel') {
            cancelCalled = true;
            return http.Response(
              jsonEncode({'job_id': 'fixture_001', 'status': 'cancelling'}),
              202,
            );
          }
          if (request.method == 'GET' &&
              request.url.path == '/api/jobs/fixture_001') {
            return http.Response(
              jsonEncode(cancelCalled ? cancelledJson : progressJson),
              200,
            );
          }
          return http.Response(jsonEncode({'detail': 'Not Found'}), 404);
        }),
      );

      await pumpApp(tester, apiClient);

      await tester.tap(find.text('Optimize'));
      await tester.pumpAndSettle();
      expect(find.text('Algorithm Execution Workspace'), findsOneWidget);
      expect(find.textContaining('Problem Ready'), findsOneWidget);
      await tester.ensureVisible(find.text('Start Optimization'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Start Optimization'));
      await tester.pump();
      expect(find.text('Job Queued'), findsOneWidget);

      // Navigate away while polling runs.
      await tester.tap(find.text('Problem Setup').first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 450));
      expect(find.text('Job Running'), findsOneWidget);

      // Navigate back to Optimize and cancel.
      await tester.tap(find.text('Optimize'));
      await tester.pump();
      await tester.ensureVisible(find.text('Cancel Optimization'));
      await tester.tap(find.text('Cancel Optimization'));
      await tester.pump();

      expect(cancelCalled, isTrue);
      expect(find.text('Cancelling Job'), findsOneWidget);

      // Next poll resolves cancelled state with partial results.
      await tester.pump(const Duration(milliseconds: 450));
      await tester.pumpAndSettle();

      expect(find.text('Cancelled'), findsWidgets);
      expect(find.text('View Detailed Results'), findsOneWidget);

      await tester.ensureVisible(find.text('View Detailed Results'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('View Detailed Results'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Constraint Analysis'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Constraint Analysis'));
      await tester.pumpAndSettle();

      expect(find.text('Partial Solution'), findsOneWidget);
    },
  );

  testWidgets(
    'journey (c): open Job History from top bar, paginate, reopen previous job, and view Results',
    (WidgetTester tester) async {
      final completedJson = _readJson('test/fixtures/comparison_result.json');
      completedJson['job_id'] = 'job_prev_21';

      final requestedOffsets = <int>[];

      final apiClient = ApiClient(
        baseUrl: 'http://localhost:8000',
        httpClient: MockClient((request) async {
          if (request.method == 'GET' && request.url.path == '/api/health') {
            return http.Response(jsonEncode({'status': 'ok'}), 200);
          }
          if (request.method == 'GET' && request.url.path == '/api/jobs') {
            final offset =
                int.tryParse(request.url.queryParameters['offset'] ?? '0') ?? 0;
            requestedOffsets.add(offset);
            if (offset == 0) {
              return http.Response(
                jsonEncode(
                  JobList(
                    items: List.generate(
                      20,
                      (index) => JobSummary(
                        jobId: 'job_page1_${index + 1}',
                        algorithm: OptimizationMode.ma,
                        status: JobStatus.completed,
                        createdAt: DateTime.utc(2026, 12, 4, 10, index),
                        startedAt: DateTime.utc(2026, 12, 4, 10, index),
                        finishedAt: DateTime.utc(2026, 12, 4, 10, index, 5),
                      ),
                    ),
                    limit: 20,
                    offset: 0,
                    total: 21,
                  ).toJson(),
                ),
                200,
              );
            }
            return http.Response(
              jsonEncode(
                JobList(
                  items: [
                    JobSummary(
                      jobId: 'job_prev_21',
                      algorithm: OptimizationMode.compare,
                      status: JobStatus.completed,
                      createdAt: DateTime.utc(2026, 12, 4, 9, 0),
                      startedAt: DateTime.utc(2026, 12, 4, 9, 0),
                      finishedAt: DateTime.utc(2026, 12, 4, 9, 0, 1),
                    ),
                  ],
                  limit: 20,
                  offset: 20,
                  total: 21,
                ).toJson(),
              ),
              200,
            );
          }
          if (request.method == 'GET' &&
              request.url.path == '/api/jobs/job_prev_21') {
            return http.Response(jsonEncode(completedJson), 200);
          }
          return http.Response(jsonEncode({'detail': 'Not Found'}), 404);
        }),
      );

      await pumpApp(tester, apiClient);

      // Open Job History from top bar button.
      await tester.tap(find.text('History'));
      await tester.pumpAndSettle();

      expect(find.text('Job History'), findsOneWidget);
      expect(find.text('job_page1_1'), findsOneWidget);
      expect(find.text('Showing 1–20 of 21'), findsOneWidget);

      // Paginate to page 2.
      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();

      expect(requestedOffsets, equals(<int>[0, 20]));
      expect(find.text('job_prev_21'), findsOneWidget);
      expect(find.text('Showing 21–21 of 21'), findsOneWidget);

      // Reopen the previous job.
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      expect(find.text('Job History'), findsNothing);

      // Switch to Results and verify reopened job is displayed.
      await tester.tap(find.text('Results'));
      await tester.pumpAndSettle();

      expect(find.text('Optimization Results'), findsOneWidget);
      expect(find.text('Job job_prev_21'), findsOneWidget);
      expect(find.text('C1'), findsWidgets);
      expect(find.text('Course 1'), findsWidgets);
    },
  );

  testWidgets(
    'journey (d): 404 missing optimization endpoint surfaces clear API error without fabricating fallback results',
    (WidgetTester tester) async {
      final apiClient = ApiClient(
        baseUrl: 'http://localhost:8000',
        httpClient: MockClient((request) async {
          if (request.method == 'GET' && request.url.path == '/api/health') {
            return http.Response(jsonEncode({'status': 'ok'}), 200);
          }
          return http.Response(jsonEncode({'detail': 'Not Found'}), 404);
        }),
      );

      await pumpApp(tester, apiClient);

      await tester.tap(find.text('Optimize'));
      await tester.pumpAndSettle();
      expect(find.text('Algorithm Execution Workspace'), findsOneWidget);
      expect(find.textContaining('Problem Ready'), findsOneWidget);

      await tester.ensureVisible(find.text('Start Optimization'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Start Optimization'));
      await tester.pumpAndSettle();

      expect(find.text('Submission Error'), findsOneWidget);
      expect(find.text('Not Found'), findsOneWidget);
      expect(find.text('No Active Optimization Job'), findsOneWidget);
      expect(find.text('View Detailed Results'), findsNothing);
      expect(find.text('Job Queued'), findsNothing);
      expect(find.text('Job Running'), findsNothing);

      // Confirm Results screen remains empty with no fabricated timetable.
      await tester.tap(find.text('Results'));
      await tester.pumpAndSettle();
      expect(find.text('No Optimization Results Selected'), findsOneWidget);
    },
  );

  testWidgets('gracefully handles missing default sample asset on startup', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1440, 960);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final apiClient = ApiClient(
      baseUrl: 'http://localhost:8000',
      httpClient: MockClient(
        (_) async => http.Response(jsonEncode({'status': 'ok'}), 200),
      ),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: AppShell(
          apiClient: apiClient,
          assetBundle: _MissingAssetBundle(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Scheduling Problem Definition'), findsOneWidget);
    expect(find.text('API: ok'), findsOneWidget);
    expect(
      find.textContaining('Failed to load sample Small (4h)'),
      findsOneWidget,
    );
  });

  testWidgets(
    'journey (e): opening missing job from Job History while job_a is running preserves polling until job_a completes and renders in Results',
    (WidgetTester tester) async {
      final progressJson = _readJson('test/fixtures/job_progress.json');
      progressJson['job_id'] = 'job_a';
      final completedJson = _readJson('test/fixtures/comparison_result.json');
      completedJson['job_id'] = 'job_a';

      var allowComplete = false;
      var jobAPollCount = 0;

      final apiClient = ApiClient(
        baseUrl: 'http://localhost:8000',
        httpClient: MockClient((request) async {
          if (request.method == 'GET' && request.url.path == '/api/health') {
            return http.Response(jsonEncode({'status': 'ok'}), 200);
          }
          if (request.method == 'POST' && request.url.path == '/api/compare') {
            return http.Response(
              jsonEncode({'job_id': 'job_a', 'status': 'queued'}),
              202,
            );
          }
          if (request.method == 'GET' && request.url.path == '/api/jobs') {
            return http.Response(
              jsonEncode(
                JobList(
                  items: [
                    JobSummary(
                      jobId: 'job_b',
                      algorithm: OptimizationMode.ma,
                      status: JobStatus.completed,
                      createdAt: DateTime.utc(2026, 12, 4, 9, 0),
                      startedAt: DateTime.utc(2026, 12, 4, 9, 0),
                      finishedAt: DateTime.utc(2026, 12, 4, 9, 0, 1),
                    ),
                    JobSummary(
                      jobId: 'job_a',
                      algorithm: OptimizationMode.compare,
                      status: JobStatus.running,
                      createdAt: DateTime.utc(2026, 12, 4, 10, 0),
                      startedAt: DateTime.utc(2026, 12, 4, 10, 0),
                      finishedAt: null,
                    ),
                  ],
                  limit: 20,
                  offset: 0,
                  total: 2,
                ).toJson(),
              ),
              200,
            );
          }
          if (request.method == 'GET' &&
              request.url.path == '/api/jobs/job_b') {
            return http.Response(jsonEncode({'detail': 'Job not found'}), 404);
          }
          if (request.method == 'GET' &&
              request.url.path == '/api/jobs/job_a') {
            jobAPollCount++;
            return http.Response(
              jsonEncode(allowComplete ? completedJson : progressJson),
              200,
            );
          }
          return http.Response(jsonEncode({'detail': 'Not Found'}), 404);
        }),
      );

      await pumpApp(tester, apiClient);

      // Navigate to Optimize, select Compare Both, and start job_a.
      await tester.tap(find.text('Optimize'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Compare Both'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Start Optimization'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Start Optimization'));
      await tester.pump();
      expect(find.text('Job Queued'), findsOneWidget);

      // Advance past first 400ms poll so job_a is running.
      await tester.pump(const Duration(milliseconds: 450));
      expect(jobAPollCount, greaterThanOrEqualTo(1));
      expect(find.text('Job Running'), findsOneWidget);
      expect(find.text('Live Job Monitoring'), findsOneWidget);

      // Open Job History from top bar while job_a is running.
      await tester.tap(find.text('History'));
      await tester.pumpAndSettle();
      expect(find.text('Job History'), findsOneWidget);
      expect(find.text('job_b'), findsOneWidget);

      // Tap Open on missing job_b (404) and verify error stays inside dialog.
      final jobBRow = find.ancestor(
        of: find.text('job_b'),
        matching: find.byType(Row),
      );
      await tester.tap(
        find.descendant(of: jobBRow.first, matching: find.text('Open')),
      );
      await tester.pumpAndSettle();

      expect(find.text('Job History'), findsOneWidget);
      expect(find.text('Failed to Load Job History'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(Dialog),
          matching: find.text('Job not found'),
        ),
        findsOneWidget,
      );

      // Close Job History dialog and verify job_a is still running cleanly.
      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();
      expect(find.text('Job History'), findsNothing);
      expect(find.text('Job Running'), findsOneWidget);
      expect(find.text('Submission Error'), findsNothing);

      // Allow job_a to complete on the next poll interval and verify live update.
      allowComplete = true;
      await tester.pump(const Duration(milliseconds: 450));
      await tester.pumpAndSettle();

      expect(find.text('Completed'), findsWidgets);
      expect(find.text('Job Running'), findsNothing);
      expect(find.text('View Detailed Results'), findsOneWidget);

      // Navigate to Results and verify job_a renders.
      await tester.ensureVisible(find.text('View Detailed Results'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('View Detailed Results'));
      await tester.pumpAndSettle();

      expect(find.text('Optimization Results'), findsOneWidget);
      expect(find.text('Job job_a'), findsOneWidget);
      expect(find.text('C1'), findsWidgets);
      expect(find.text('Course 1'), findsWidgets);
    },
  );
}
