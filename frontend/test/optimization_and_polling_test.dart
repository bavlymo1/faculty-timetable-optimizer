import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:frontend/core/network/api_client.dart';
import 'package:frontend/core/theme/app_theme.dart';
import 'package:frontend/features/optimization/cubit/optimization_cubit.dart';
import 'package:frontend/features/optimization/models/optimization_models.dart';
import 'package:frontend/features/optimization/presentation/optimization_screen.dart';
import 'package:frontend/features/problem_setup/models/problem_models.dart';

Map<String, dynamic> _readJson(String relativePath) {
  final file = File(relativePath);
  expect(file.existsSync(), isTrue, reason: 'Missing fixture $relativePath');
  return jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
}

Problem _sampleProblem() =>
    Problem.fromJson(_readJson('assets/samples/sample_small.json'));

Job _jobFromFixture(String path) => Job.fromJson(_readJson(path));

Widget _wrapScreen({
  required OptimizationCubit cubit,
  required Problem problem,
  int problemVersion = 1,
  bool isProblemValid = true,
  VoidCallback? onViewResults,
  VoidCallback? onOpenSetup,
  VoidCallback? onOpenHistory,
}) {
  return MaterialApp(
    theme: AppTheme.lightTheme,
    home: Scaffold(
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: BlocProvider<OptimizationCubit>.value(
          value: cubit,
          child: OptimizationScreen(
            problem: problem,
            problemVersion: problemVersion,
            isProblemValid: isProblemValid,
            onViewResults: onViewResults,
            onOpenSetup: onOpenSetup,
            onOpenHistory: onOpenHistory,
          ),
        ),
      ),
    ),
  );
}

void main() {
  group('OptimizationCubit unit tests', () {
    test('initializes with MA mode and approved default config', () async {
      final cubit = OptimizationCubit(
        apiClient: ApiClient(
          baseUrl: 'http://localhost:8000',
          httpClient: MockClient((_) async => http.Response('{}', 200)),
        ),
      );
      addTearDown(cubit.close);

      expect(cubit.state.mode, OptimizationMode.ma);
      expect(cubit.state.config.populationSize, 80);
      expect(cubit.state.config.maxGenerations, 200);
      expect(cubit.state.config.evaluationBudget, 15000);
      expect(cubit.state.config.crossoverRate, 0.85);
      expect(cubit.state.config.mutationRate, 0.10);
      expect(cubit.state.config.tournamentSize, 3);
      expect(cubit.state.config.eliteCount, 2);
      expect(cubit.state.config.seed, 42);
      expect(cubit.state.config.localSearch.eliteFraction, 0.15);
      expect(cubit.state.config.localSearch.maxAttempts, 10);
      expect(cubit.state.configErrors, isEmpty);
    });

    test(
      'validates bounds and cross-field rules and resets defaults',
      () async {
        final cubit = OptimizationCubit(
          apiClient: ApiClient(
            baseUrl: 'http://localhost:8000',
            httpClient: MockClient((_) async => http.Response('{}', 200)),
          ),
        );
        addTearDown(cubit.close);

        cubit.updateConfig(
          cubit.state.config.copyWith(
            populationSize: 20,
            tournamentSize: 25,
            eliteCount: 20,
            evaluationBudget: 10,
          ),
        );

        final codes = cubit.state.configErrors.map((e) => e.code).toSet();
        expect(codes, contains('tournament_exceeds_population'));
        expect(codes, contains('elite_exceeds_population'));
        expect(codes, contains('budget_below_population'));

        cubit.resetDefaults();
        expect(cubit.state.config, const OptimizationConfig());
        expect(cubit.state.configErrors, isEmpty);
      },
    );

    test('prevents duplicate submissions and invalid startRun calls', () async {
      final problem = _sampleProblem();
      final acceptedJson = jsonEncode(
        _readJson('test/fixtures/job_accepted.json'),
      );
      final submitCompleter = Completer<http.Response>();
      var postCount = 0;

      final cubit = OptimizationCubit(
        apiClient: ApiClient(
          baseUrl: 'http://localhost:8000',
          httpClient: MockClient((request) async {
            if (request.url.path == '/api/optimize') {
              postCount++;
              return submitCompleter.future;
            }
            return http.Response(
              jsonEncode(_readJson('test/fixtures/comparison_result.json')),
              200,
            );
          }),
        ),
        pollInterval: const Duration(seconds: 10),
      );
      addTearDown(cubit.close);

      // Refuses invalid problem
      expect(
        await cubit.startRun(
          problemSnapshot: problem,
          problemVersion: 1,
          isProblemValid: false,
        ),
        isFalse,
      );
      expect(postCount, 0);

      // Refuses invalid config
      cubit.updateConfig(cubit.state.config.copyWith(populationSize: 2));
      expect(
        await cubit.startRun(
          problemSnapshot: problem,
          problemVersion: 1,
          isProblemValid: true,
        ),
        isFalse,
      );
      expect(postCount, 0);
      cubit.resetDefaults();

      // In-flight submission blocks concurrent second startRun
      final firstCall = cubit.startRun(
        problemSnapshot: problem,
        problemVersion: 2,
        isProblemValid: true,
      );
      expect(cubit.state.isSubmitting, isTrue);

      final secondCall = await cubit.startRun(
        problemSnapshot: problem,
        problemVersion: 2,
        isProblemValid: true,
      );
      expect(secondCall, isFalse);
      await Future<void>.delayed(Duration.zero);
      expect(postCount, 1);

      submitCompleter.complete(http.Response(acceptedJson, 202));
      expect(await firstCall, isTrue);
      expect(cubit.state.activeJobId, 'fixture_001');
      expect(cubit.state.activeStatus, JobStatus.queued);
      expect(cubit.state.submittedProblemVersion, 2);

      // Active job blocks subsequent startRun
      expect(
        await cubit.startRun(
          problemSnapshot: problem,
          problemVersion: 2,
          isProblemValid: true,
        ),
        isFalse,
      );
      expect(postCount, 1);
    });

    test(
      'handles 409 submission conflict by setting error and loading history',
      () async {
        final problem = _sampleProblem();
        var listedHistory = false;
        final historyPayload = JobList(
          items: [
            JobSummary(
              jobId: 'existing_job',
              algorithm: OptimizationMode.ma,
              status: JobStatus.running,
              createdAt: DateTime.utc(2026, 12, 4, 10),
              startedAt: DateTime.utc(2026, 12, 4, 10),
              finishedAt: null,
            ),
          ],
          limit: 20,
          offset: 0,
          total: 1,
        );

        final cubit = OptimizationCubit(
          apiClient: ApiClient(
            baseUrl: 'http://localhost:8000',
            httpClient: MockClient((request) async {
              if (request.url.path == '/api/optimize') {
                return http.Response(
                  jsonEncode({'detail': 'Another optimization job is active.'}),
                  409,
                );
              }
              if (request.url.path == '/api/jobs') {
                listedHistory = true;
                return http.Response(jsonEncode(historyPayload.toJson()), 200);
              }
              return http.Response('{}', 404);
            }),
          ),
        );
        addTearDown(cubit.close);

        final started = await cubit.startRun(
          problemSnapshot: problem,
          problemVersion: 1,
          isProblemValid: true,
        );
        expect(started, isFalse);
        expect(cubit.state.isSubmitting, isFalse);
        expect(
          cubit.state.submissionError,
          contains('Another optimization job'),
        );
        expect(listedHistory, isTrue);
        expect(cubit.state.historyPage?.items.single.jobId, 'existing_job');
      },
    );

    test('single-flight 400ms polling never overlaps slow getJob requests', () async {
      final problem = _sampleProblem();
      final acceptedJson = jsonEncode(
        _readJson('test/fixtures/job_accepted.json'),
      );
      final progressJob = _jobFromFixture('test/fixtures/job_progress.json');
      final completedJob = _jobFromFixture(
        'test/fixtures/comparison_result.json',
      );

      var inFlightPolls = 0;
      var maxConcurrentPolls = 0;
      var pollCount = 0;
      final firstPollStarted = Completer<void>();
      final firstPollRelease = Completer<void>();

      final cubit = OptimizationCubit(
        apiClient: ApiClient(
          baseUrl: 'http://localhost:8000',
          httpClient: MockClient((request) async {
            if (request.url.path == '/api/compare') {
              return http.Response(acceptedJson, 202);
            }
            if (request.url.path == '/api/jobs/fixture_001') {
              pollCount++;
              inFlightPolls++;
              if (inFlightPolls > maxConcurrentPolls) {
                maxConcurrentPolls = inFlightPolls;
              }
              try {
                if (pollCount == 1) {
                  firstPollStarted.complete();
                  await firstPollRelease.future;
                  return http.Response(jsonEncode(progressJob.toJson()), 200);
                }
                return http.Response(jsonEncode(completedJob.toJson()), 200);
              } finally {
                inFlightPolls--;
              }
            }
            return http.Response('{}', 404);
          }),
        ),
        pollInterval: const Duration(milliseconds: 400),
      );
      addTearDown(cubit.close);

      cubit.setMode(OptimizationMode.compare);
      expect(
        await cubit.startRun(
          problemSnapshot: problem,
          problemVersion: 1,
          isProblemValid: true,
        ),
        isTrue,
      );

      // Before 400ms, no poll yet.
      await Future<void>.delayed(const Duration(milliseconds: 200));
      expect(pollCount, 0);

      // Wait for first poll to start, then hold it open for > 400ms to prove
      // no Timer.periodic fires a second overlapping request.
      await firstPollStarted.future;
      expect(pollCount, 1);
      await Future<void>.delayed(const Duration(milliseconds: 500));
      expect(pollCount, 1);
      expect(maxConcurrentPolls, 1);

      // Release first poll -> second poll schedules 400ms later and completes.
      firstPollRelease.complete();
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(cubit.state.activeStatus, JobStatus.running);
      expect(pollCount, 1);

      await Future<void>.delayed(const Duration(milliseconds: 450));
      expect(pollCount, 2);
      expect(cubit.state.activeStatus, JobStatus.completed);

      // Terminal state stops polling.
      await Future<void>.delayed(const Duration(milliseconds: 500));
      expect(pollCount, 2);
    });

    test(
      'recovers from transient poll errors with backoff and preserves jobId',
      () async {
        final problem = _sampleProblem();
        final acceptedJson = jsonEncode(
          _readJson('test/fixtures/job_accepted.json'),
        );
        final progressJob = _jobFromFixture('test/fixtures/job_progress.json');
        final completedJob = _jobFromFixture(
          'test/fixtures/comparison_result.json',
        );
        var pollCount = 0;
        final poll1Done = Completer<void>();
        final poll2Done = Completer<void>();
        final poll3Done = Completer<void>();
        final poll4Done = Completer<void>();

        final cubit = OptimizationCubit(
          apiClient: ApiClient(
            baseUrl: 'http://localhost:8000',
            httpClient: MockClient((request) async {
              if (request.url.path == '/api/optimize') {
                return http.Response(acceptedJson, 202);
              }
              if (request.url.path == '/api/jobs/fixture_001') {
                pollCount++;
                if (pollCount == 1) {
                  poll1Done.complete();
                  return http.Response(jsonEncode(progressJob.toJson()), 200);
                }
                if (pollCount == 2) {
                  poll2Done.complete();
                  return http.Response('Service unavailable', 503);
                }
                if (pollCount == 3) {
                  poll3Done.complete();
                  throw http.ClientException('Socket closed');
                }
                poll4Done.complete();
                return http.Response(jsonEncode(completedJob.toJson()), 200);
              }
              return http.Response('{}', 404);
            }),
          ),
          pollInterval: const Duration(milliseconds: 50),
        );
        addTearDown(cubit.close);

        await cubit.startRun(
          problemSnapshot: problem,
          problemVersion: 1,
          isProblemValid: true,
        );

        await poll1Done.future;
        await Future<void>.delayed(const Duration(milliseconds: 15));
        expect(cubit.state.currentJob?.jobId, 'fixture_001');
        expect(cubit.state.consecutivePollFailures, 0);

        await poll2Done.future;
        await Future<void>.delayed(const Duration(milliseconds: 15));
        expect(cubit.state.activeJobId, 'fixture_001');
        expect(cubit.state.currentJob, isNotNull);
        expect(cubit.state.consecutivePollFailures, 1);
        expect(cubit.state.transientPollWarning, isNotNull);

        await poll3Done.future;
        await Future<void>.delayed(const Duration(milliseconds: 15));
        expect(cubit.state.consecutivePollFailures, 2);
        expect(cubit.state.activeJobId, 'fixture_001');

        await poll4Done.future;
        await Future<void>.delayed(const Duration(milliseconds: 15));
        expect(cubit.state.activeStatus, JobStatus.completed);
        expect(cubit.state.consecutivePollFailures, 0);
        expect(cubit.state.transientPollWarning, isNull);
      },
    );

    test('stops polling and sets submissionError on 404 during poll', () async {
      final problem = _sampleProblem();
      final acceptedJson = jsonEncode(
        _readJson('test/fixtures/job_accepted.json'),
      );
      var pollCount = 0;

      final cubit = OptimizationCubit(
        apiClient: ApiClient(
          baseUrl: 'http://localhost:8000',
          httpClient: MockClient((request) async {
            if (request.url.path == '/api/optimize') {
              return http.Response(acceptedJson, 202);
            }
            pollCount++;
            return http.Response(jsonEncode({'detail': 'Job not found'}), 404);
          }),
        ),
        pollInterval: const Duration(milliseconds: 30),
      );
      addTearDown(cubit.close);

      await cubit.startRun(
        problemSnapshot: problem,
        problemVersion: 1,
        isProblemValid: true,
      );
      await Future<void>.delayed(const Duration(milliseconds: 120));

      expect(pollCount, 1);
      expect(cubit.state.activeJobId, isNull);
      expect(cubit.state.activeStatus, isNull);
      expect(cubit.state.submissionError, contains('Job not found'));
    });

    test(
      'ignores stale running status while cancelling and older progress',
      () async {
        final problem = _sampleProblem();
        final acceptedJson = jsonEncode(
          _readJson('test/fixtures/job_accepted.json'),
        );
        final baseProgressJob = _jobFromFixture(
          'test/fixtures/job_progress.json',
        );
        final cancelledJob = _jobFromFixture(
          'test/fixtures/job_cancelled.json',
        );

        final maHighEvals = Job(
          jobId: baseProgressJob.jobId,
          algorithm: baseProgressJob.algorithm,
          status: JobStatus.running,
          createdAt: baseProgressJob.createdAt,
          startedAt: baseProgressJob.startedAt,
          finishedAt: null,
          problem: baseProgressJob.problem,
          config: baseProgressJob.config,
          progress: const JobProgress(
            algorithm: AlgorithmType.ma,
            generation: 10,
            maxGenerations: 200,
            fitnessEvaluations: 500,
            evaluationBudget: 15000,
            fitness: Fitness(hardViolations: 0, softPenalty: 2),
            elapsedMs: 40,
            history: [],
          ),
          results: baseProgressJob.results,
          error: null,
        );

        final maOlderEvals = Job(
          jobId: baseProgressJob.jobId,
          algorithm: baseProgressJob.algorithm,
          status: JobStatus.running,
          createdAt: baseProgressJob.createdAt,
          startedAt: baseProgressJob.startedAt,
          finishedAt: null,
          problem: baseProgressJob.problem,
          config: baseProgressJob.config,
          progress: const JobProgress(
            algorithm: AlgorithmType.ma,
            generation: 4,
            maxGenerations: 200,
            fitnessEvaluations: 200,
            evaluationBudget: 15000,
            fitness: Fitness(hardViolations: 1, softPenalty: 5),
            elapsedMs: 20,
            history: [],
          ),
          results: baseProgressJob.results,
          error: null,
        );

        var pollCount = 0;
        final poll1Done = Completer<void>();
        final poll2Started = Completer<void>();
        final poll2Release = Completer<void>();
        final poll3Done = Completer<void>();

        final cubit = OptimizationCubit(
          apiClient: ApiClient(
            baseUrl: 'http://localhost:8000',
            httpClient: MockClient((request) async {
              if (request.url.path == '/api/compare') {
                return http.Response(acceptedJson, 202);
              }
              if (request.url.path == '/api/jobs/fixture_001/cancel') {
                return http.Response(
                  jsonEncode({'job_id': 'fixture_001', 'status': 'cancelling'}),
                  202,
                );
              }
              if (request.url.path == '/api/jobs/fixture_001') {
                pollCount++;
                if (pollCount == 1) {
                  poll1Done.complete();
                  return http.Response(jsonEncode(maHighEvals.toJson()), 200);
                }
                if (pollCount == 2) {
                  poll2Started.complete();
                  await poll2Release.future;
                  return http.Response(jsonEncode(maOlderEvals.toJson()), 200);
                }
                poll3Done.complete();
                return http.Response(jsonEncode(cancelledJob.toJson()), 200);
              }
              return http.Response('{}', 404);
            }),
          ),
          pollInterval: const Duration(milliseconds: 25),
        );
        addTearDown(cubit.close);

        cubit.setMode(OptimizationMode.compare);
        await cubit.startRun(
          problemSnapshot: problem,
          problemVersion: 1,
          isProblemValid: true,
        );

        // Poll 1 brings 500 evals
        await poll1Done.future;
        await Future<void>.delayed(const Duration(milliseconds: 10));
        expect(cubit.state.currentJob?.progress?.fitnessEvaluations, 500);

        // Wait for Poll 2 to be in-flight, request cancellation, then release Poll 2
        await poll2Started.future;
        await cubit.cancelActiveJob();
        expect(cubit.state.activeStatus, JobStatus.cancelling);

        poll2Release.complete();
        await Future<void>.delayed(const Duration(milliseconds: 10));
        expect(cubit.state.activeStatus, JobStatus.cancelling);
        expect(cubit.state.currentJob?.status, JobStatus.cancelling);
        expect(cubit.state.currentJob?.progress?.fitnessEvaluations, 500);

        // Poll 3 returns terminal cancelled with partial results
        await poll3Done.future;
        await Future<void>.delayed(const Duration(milliseconds: 10));
        expect(cubit.state.activeStatus, JobStatus.cancelled);
        expect(cubit.state.isCancelling, isFalse);
        expect(cubit.state.currentJob?.results.ga, isNotNull);
        expect(
          cubit.state.currentJob?.results.ma?.metrics.stopReason,
          StopReason.cancelled,
        );
      },
    );

    test('immediate cancel returning 200 cancelled fetches partial results once and stops polling', () async {
      final problem = _sampleProblem();
      final acceptedJson = jsonEncode(
        _readJson('test/fixtures/job_accepted.json'),
      );
      final cancelledJob = _jobFromFixture('test/fixtures/job_cancelled.json');
      var getJobCount = 0;

      final cubit = OptimizationCubit(
        apiClient: ApiClient(
          baseUrl: 'http://localhost:8000',
          httpClient: MockClient((request) async {
            if (request.url.path == '/api/compare') {
              return http.Response(acceptedJson, 202);
            }
            if (request.url.path == '/api/jobs/fixture_001/cancel') {
              return http.Response(
                jsonEncode({'job_id': 'fixture_001', 'status': 'cancelled'}),
                200,
              );
            }
            if (request.url.path == '/api/jobs/fixture_001') {
              getJobCount++;
              return http.Response(jsonEncode(cancelledJob.toJson()), 200);
            }
            return http.Response('{}', 404);
          }),
        ),
        pollInterval: const Duration(milliseconds: 100),
      );
      addTearDown(cubit.close);

      cubit.setMode(OptimizationMode.compare);
      await cubit.startRun(
        problemSnapshot: problem,
        problemVersion: 1,
        isProblemValid: true,
      );
      await cubit.cancelActiveJob();

      expect(getJobCount, 1);
      expect(cubit.state.activeStatus, JobStatus.cancelled);
      expect(cubit.state.currentJob?.results.ma, isNotNull);

      await Future<void>.delayed(const Duration(milliseconds: 180));
      expect(getJobCount, 1);
    });

    test(
      '409 on cancelActiveJob triggers immediate poll to sync terminal state',
      () async {
        final problem = _sampleProblem();
        final acceptedJson = jsonEncode(
          _readJson('test/fixtures/job_accepted.json'),
        );
        final completedJob = _jobFromFixture(
          'test/fixtures/comparison_result.json',
        );
        var getJobCount = 0;

        final cubit = OptimizationCubit(
          apiClient: ApiClient(
            baseUrl: 'http://localhost:8000',
            httpClient: MockClient((request) async {
              if (request.url.path == '/api/compare') {
                return http.Response(acceptedJson, 202);
              }
              if (request.url.path == '/api/jobs/fixture_001/cancel') {
                return http.Response(
                  jsonEncode({'detail': 'Job already completed'}),
                  409,
                );
              }
              if (request.url.path == '/api/jobs/fixture_001') {
                getJobCount++;
                return http.Response(jsonEncode(completedJob.toJson()), 200);
              }
              return http.Response('{}', 404);
            }),
          ),
          pollInterval: const Duration(seconds: 10),
        );
        addTearDown(cubit.close);

        cubit.setMode(OptimizationMode.compare);
        await cubit.startRun(
          problemSnapshot: problem,
          problemVersion: 1,
          isProblemValid: true,
        );
        await cubit.cancelActiveJob();

        expect(getJobCount, 1);
        expect(cubit.state.activeStatus, JobStatus.completed);
        expect(cubit.state.isCancelling, isFalse);
      },
    );

    test('close() cancels pending poll timers', () async {
      final problem = _sampleProblem();
      final acceptedJson = jsonEncode(
        _readJson('test/fixtures/job_accepted.json'),
      );
      var getJobCount = 0;

      final cubit = OptimizationCubit(
        apiClient: ApiClient(
          baseUrl: 'http://localhost:8000',
          httpClient: MockClient((request) async {
            if (request.url.path == '/api/optimize') {
              return http.Response(acceptedJson, 202);
            }
            getJobCount++;
            return http.Response(
              jsonEncode(_readJson('test/fixtures/job_progress.json')),
              200,
            );
          }),
        ),
        pollInterval: const Duration(milliseconds: 40),
      );

      await cubit.startRun(
        problemSnapshot: problem,
        problemVersion: 1,
        isProblemValid: true,
      );
      await cubit.close();

      await Future<void>.delayed(const Duration(milliseconds: 120));
      expect(getJobCount, 0);
    });

    test('preserves active job polling when openJob fails with 404 for another job', () async {
      final problem = _sampleProblem();
      final progressJson = _readJson('test/fixtures/job_progress.json');
      progressJson['job_id'] = 'job_a';
      final completedJson = _readJson('test/fixtures/comparison_result.json');
      completedJson['job_id'] = 'job_a';

      var jobAPollCount = 0;
      final poll1Done = Completer<void>();
      final poll2Done = Completer<void>();

      final cubit = OptimizationCubit(
        apiClient: ApiClient(
          baseUrl: 'http://localhost:8000',
          httpClient: MockClient((request) async {
            if (request.method == 'POST' &&
                request.url.path == '/api/compare') {
              return http.Response(
                jsonEncode({'job_id': 'job_a', 'status': 'queued'}),
                202,
              );
            }
            if (request.method == 'GET' &&
                request.url.path == '/api/jobs/job_a') {
              jobAPollCount++;
              if (jobAPollCount == 1) {
                if (!poll1Done.isCompleted) poll1Done.complete();
                return http.Response(jsonEncode(progressJson), 200);
              }
              if (!poll2Done.isCompleted) poll2Done.complete();
              return http.Response(jsonEncode(completedJson), 200);
            }
            if (request.method == 'GET' &&
                request.url.path == '/api/jobs/missing_job_b') {
              return http.Response(
                jsonEncode({'detail': 'Job not found'}),
                404,
              );
            }
            return http.Response('{}', 404);
          }),
        ),
        pollInterval: const Duration(milliseconds: 400),
      );
      addTearDown(cubit.close);

      cubit.setMode(OptimizationMode.compare);
      final started = await cubit.startRun(
        problemSnapshot: problem,
        problemVersion: 1,
        isProblemValid: true,
      );
      expect(started, isTrue);
      expect(cubit.state.activeJobId, 'job_a');
      expect(cubit.state.activeStatus, JobStatus.queued);

      // Wait for the first 400ms poll to transition job_a to running.
      await poll1Done.future;
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(cubit.state.activeJobId, 'job_a');
      expect(cubit.state.activeStatus, JobStatus.running);

      // Attempt to open a missing job while job_a is actively polling.
      final opened = await cubit.openJob('missing_job_b');
      expect(opened, isFalse);
      expect(cubit.state.historyError, contains('Job not found'));
      expect(cubit.state.activeJobId, 'job_a');
      expect(cubit.state.activeStatus, JobStatus.running);
      expect(cubit.state.submissionError, isNull);

      // Subsequent 400ms poll must still run and advance job_a to completed.
      await poll2Done.future;
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(jobAPollCount, 2);
      expect(cubit.state.activeJobId, 'job_a');
      expect(cubit.state.activeStatus, JobStatus.completed);
      expect(cubit.state.hasResults, isTrue);
      expect(cubit.state.currentJob?.results.ga, isNotNull);
      expect(cubit.state.currentJob?.results.ma, isNotNull);
    });
  });

  group('OptimizationScreen and JobHistoryDialog widget tests', () {
    testWidgets(
      'shows defaults, conditional MA fields, validation errors, and reset',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(1440, 1200);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final cubit = OptimizationCubit(
          apiClient: ApiClient(
            baseUrl: 'http://localhost:8000',
            httpClient: MockClient((_) async => http.Response('{}', 200)),
          ),
        );
        addTearDown(cubit.close);

        await tester.pumpWidget(
          _wrapScreen(cubit: cubit, problem: _sampleProblem()),
        );

        expect(find.text('Algorithm Execution Workspace'), findsOneWidget);
        expect(find.text('Ready'), findsOneWidget);
        expect(find.text('Local Search Elite Fraction'), findsOneWidget);
        expect(find.text('Local Search Max Attempts'), findsOneWidget);

        // Switch to GA -> local search fields disappear
        await tester.tap(find.text('Genetic Algorithm (GA)'));
        await tester.pumpAndSettle();
        expect(find.text('Local Search Elite Fraction'), findsNothing);
        expect(find.text('Local Search Max Attempts'), findsNothing);

        // Switch to Compare -> local search fields reappear
        await tester.tap(find.text('Compare Both'));
        await tester.pumpAndSettle();
        expect(find.text('Local Search Elite Fraction'), findsOneWidget);
        expect(find.text('Local Search Max Attempts'), findsOneWidget);

        // Trigger cross-field error: tournamentSize > populationSize
        await tester.enterText(
          find.byKey(const ValueKey<String>('config_tournament_size')),
          '100',
        );
        await tester.pumpAndSettle();
        expect(
          find.textContaining(
            'Tournament size (100) must be <= population size (80).',
          ),
          findsWidgets,
        );

        // Reset to Defaults clears error and restores 3
        await tester.tap(find.text('Reset to Defaults'));
        await tester.pumpAndSettle();
        expect(cubit.state.config.tournamentSize, 3);
        expect(cubit.state.configErrors, isEmpty);
      },
    );

    testWidgets(
      'renders compare GA->MA progress, chart, null fitness dashes, and partial cancelled results',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(1440, 1200);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final progressJob = _jobFromFixture('test/fixtures/job_progress.json');
        final nullFitnessJob = Job(
          jobId: progressJob.jobId,
          algorithm: progressJob.algorithm,
          status: JobStatus.running,
          createdAt: progressJob.createdAt,
          startedAt: progressJob.startedAt,
          finishedAt: null,
          problem: progressJob.problem,
          config: progressJob.config,
          progress: JobProgress(
            algorithm: AlgorithmType.ga,
            generation: 0,
            maxGenerations: 200,
            fitnessEvaluations: 0,
            evaluationBudget: 15000,
            fitness: null,
            elapsedMs: 1,
            history: const <HistoryPoint>[],
          ),
          results: const JobResults(),
          error: null,
        );
        final cancelledJob = _jobFromFixture(
          'test/fixtures/job_cancelled.json',
        );

        var viewResultsTapped = false;
        var pollStep = 0;

        final cubit = OptimizationCubit(
          apiClient: ApiClient(
            baseUrl: 'http://localhost:8000',
            httpClient: MockClient((request) async {
              if (request.url.path == '/api/jobs/fixture_001') {
                pollStep++;
                if (pollStep == 1) {
                  return http.Response(
                    jsonEncode(nullFitnessJob.toJson()),
                    200,
                  );
                }
                return http.Response(jsonEncode(progressJob.toJson()), 200);
              }
              if (request.url.path == '/api/jobs/fixture_001/cancel') {
                return http.Response(
                  jsonEncode({'job_id': 'fixture_001', 'status': 'cancelled'}),
                  200,
                );
              }
              return http.Response('{}', 404);
            }),
          ),
          pollInterval: const Duration(seconds: 10),
        );
        addTearDown(cubit.close);

        await tester.pumpWidget(
          _wrapScreen(
            cubit: cubit,
            problem: _sampleProblem(),
            onViewResults: () => viewResultsTapped = true,
          ),
        );

        // Open job with null fitness and 0 history points -> displays '—' and placeholder
        await cubit.openJob('fixture_001');
        await tester.pumpAndSettle();
        expect(find.text('Running'), findsNWidgets(2));
        expect(find.text('—'), findsNWidgets(2));
        expect(find.text('Waiting for convergence samples...'), findsOneWidget);

        // Update with job_progress.json (GA completed, MA active, 1 history point)
        await cubit.openJob('fixture_001');
        await tester.pumpAndSettle();
        expect(find.text('GA Phase'), findsOneWidget);
        expect(find.text('MA Phase'), findsOneWidget);
        expect(find.text('Completed'), findsOneWidget);
        expect(find.text('Active'), findsOneWidget);
        expect(find.text('0 / 200'), findsOneWidget);
        expect(find.text('80 / 15000'), findsOneWidget);
        expect(find.text('12 ms'), findsOneWidget);
        expect(find.byType(LineChart), findsOneWidget);
        expect(find.text('View Detailed Results'), findsOneWidget);
        expect(find.text('Cancel Optimization'), findsOneWidget);

        // Simulate cancelled job with partial results
        pollStep = 1; // Not used since cancel returns cancelled & fetches job_cancelled
        final cancelCubit = OptimizationCubit(
          apiClient: ApiClient(
            baseUrl: 'http://localhost:8000',
            httpClient: MockClient((request) async {
              if (request.url.path == '/api/jobs/fixture_001') {
                return http.Response(jsonEncode(cancelledJob.toJson()), 200);
              }
              return http.Response('{}', 404);
            }),
          ),
        );
        addTearDown(cancelCubit.close);
        await cancelCubit.openJob('fixture_001');

        await tester.pumpWidget(
          _wrapScreen(
            cubit: cancelCubit,
            problem: _sampleProblem(),
            onViewResults: () => viewResultsTapped = true,
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Cancelled'), findsWidgets);
        await tester.tap(find.text('View Detailed Results'));
        expect(viewResultsTapped, isTrue);
      },
    );

    testWidgets(
      'JobHistoryDialog paginates and reopens jobs with active polling',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(1440, 1200);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final runningJob = _jobFromFixture('test/fixtures/job_progress.json');
        final requestedOffsets = <int>[];

        final cubit = OptimizationCubit(
          apiClient: ApiClient(
            baseUrl: 'http://localhost:8000',
            httpClient: MockClient((request) async {
              if (request.url.path == '/api/jobs') {
                final offset =
                    int.tryParse(
                      request.url.queryParameters['offset'] ?? '0',
                    ) ??
                    0;
                requestedOffsets.add(offset);
                if (offset == 0) {
                  return http.Response(
                    jsonEncode(
                      JobList(
                        items: [
                          JobSummary(
                            jobId: 'job_page_1',
                            algorithm: OptimizationMode.ga,
                            status: JobStatus.completed,
                            createdAt: DateTime.utc(2026, 12, 4, 10),
                            startedAt: DateTime.utc(2026, 12, 4, 10),
                            finishedAt: DateTime.utc(2026, 12, 4, 10, 1),
                          ),
                        ],
                        limit: 1,
                        offset: 0,
                        total: 2,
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
                          jobId: 'fixture_001',
                          algorithm: OptimizationMode.compare,
                          status: JobStatus.running,
                          createdAt: DateTime.utc(2026, 12, 4, 10, 5),
                          startedAt: DateTime.utc(2026, 12, 4, 10, 5),
                          finishedAt: null,
                        ),
                      ],
                      limit: 1,
                      offset: 1,
                      total: 2,
                    ).toJson(),
                  ),
                  200,
                );
              }
              if (request.url.path == '/api/jobs/fixture_001') {
                return http.Response(jsonEncode(runningJob.toJson()), 200);
              }
              return http.Response('{}', 404);
            }),
          ),
          pollInterval: const Duration(seconds: 10),
        );
        addTearDown(cubit.close);

        await tester.pumpWidget(
          _wrapScreen(cubit: cubit, problem: _sampleProblem()),
        );

        // Open dialog via button, verify first page
        await tester.tap(find.text('Open Job History'));
        await tester.pumpAndSettle();

        // Note: pageSize defaults to 20 from OptimizationScreen; load page 1 with limit 1
        await cubit.loadHistory(limit: 1, offset: 0);
        await tester.pumpAndSettle();

        expect(find.text('job_page_1'), findsOneWidget);
        expect(find.textContaining('UTC'), findsWidgets);
        expect(find.text('Showing 1–1 of 2'), findsOneWidget);

        // Next page
        await tester.tap(find.text('Next'));
        await tester.pumpAndSettle();
        expect(find.text('fixture_001'), findsOneWidget);
        expect(find.text('Showing 2–2 of 2'), findsOneWidget);
        expect(requestedOffsets, containsAllInOrder(<int>[0, 0, 1]));

        // Previous page and back to Next
        await tester.tap(find.text('Previous'));
        await tester.pumpAndSettle();
        expect(find.text('job_page_1'), findsOneWidget);

        await tester.tap(find.text('Next'));
        await tester.pumpAndSettle();

        // Reopen running job -> closes dialog, populates active job & starts polling
        await tester.tap(find.text('Open'));
        await tester.pumpAndSettle();

        expect(find.text('Job History'), findsNothing);
        expect(cubit.state.activeJobId, 'fixture_001');
        expect(cubit.state.activeStatus, JobStatus.running);
        expect(cubit.state.hasActiveJob, isTrue);
      },
    );

    testWidgets(
      'JobHistoryDialog stays open and shows error when openJob fails',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(1440, 1200);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final cubit = OptimizationCubit(
          apiClient: ApiClient(
            baseUrl: 'http://localhost:8000',
            httpClient: MockClient((request) async {
              if (request.url.path == '/api/jobs') {
                return http.Response(
                  jsonEncode(
                    JobList(
                      items: [
                        JobSummary(
                          jobId: 'missing_job',
                          algorithm: OptimizationMode.ma,
                          status: JobStatus.completed,
                          createdAt: DateTime.utc(2026, 12, 4, 10),
                          startedAt: DateTime.utc(2026, 12, 4, 10),
                          finishedAt: DateTime.utc(2026, 12, 4, 10, 1),
                        ),
                      ],
                      limit: 20,
                      offset: 0,
                      total: 1,
                    ).toJson(),
                  ),
                  200,
                );
              }
              return http.Response(
                jsonEncode({'detail': 'Job not found'}),
                404,
              );
            }),
          ),
        );
        addTearDown(cubit.close);

        await tester.pumpWidget(
          _wrapScreen(cubit: cubit, problem: _sampleProblem()),
        );

        await tester.tap(find.text('Open Job History'));
        await tester.pumpAndSettle();

        expect(find.text('missing_job'), findsOneWidget);
        await tester.tap(find.text('Open'));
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
      },
    );

    testWidgets(
      'ComparePhaseStrip renders Cancelled GA and Not Started MA when cancelled mid-GA',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(1440, 1200);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final baseCancelled = _jobFromFixture('test/fixtures/job_cancelled.json');
        final ga = baseCancelled.results.ga!;
        final midGaCancelledJob = Job(
          jobId: baseCancelled.jobId,
          algorithm: OptimizationMode.compare,
          status: JobStatus.cancelled,
          createdAt: baseCancelled.createdAt,
          startedAt: baseCancelled.startedAt,
          finishedAt: baseCancelled.finishedAt,
          problem: baseCancelled.problem,
          config: baseCancelled.config,
          progress: baseCancelled.progress,
          results: JobResults(
            ga: AlgorithmResult(
              algorithm: AlgorithmType.ga,
              feasible: false,
              fitness: const Fitness(hardViolations: 1, softPenalty: 2),
              constraintBreakdown: ga.constraintBreakdown,
              assignments: ga.assignments,
              metrics: const Metrics(
                elapsedMs: 15,
                generations: 2,
                fitnessEvaluations: 180,
                seed: 42,
                stopReason: StopReason.cancelled,
              ),
              history: ga.history,
              constraintDetails: ga.constraintDetails,
            ),
            ma: null,
          ),
          error: null,
        );

        final cubit = OptimizationCubit(
          apiClient: ApiClient(
            baseUrl: 'http://localhost:8000',
            httpClient: MockClient((request) async {
              if (request.url.path == '/api/jobs/fixture_001') {
                return http.Response(jsonEncode(midGaCancelledJob.toJson()), 200);
              }
              return http.Response('{}', 404);
            }),
          ),
        );
        addTearDown(cubit.close);
        await cubit.openJob('fixture_001');

        await tester.pumpWidget(
          _wrapScreen(cubit: cubit, problem: _sampleProblem()),
        );
        await tester.pumpAndSettle();

        expect(find.text('GA Phase'), findsOneWidget);
        expect(find.text('MA Phase'), findsOneWidget);
        expect(find.text('Cancelled'), findsWidgets);
        expect(find.text('Not Started'), findsOneWidget);
        expect(find.text('Completed'), findsNothing);
      },
    );
  });
}
