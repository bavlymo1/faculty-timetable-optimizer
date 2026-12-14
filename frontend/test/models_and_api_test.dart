import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:frontend/core/network/api_client.dart';
import 'package:frontend/features/optimization/models/optimization_models.dart';
import 'package:frontend/features/problem_setup/models/problem_models.dart';

Map<String, dynamic> _readJson(String relativePath) {
  final file = File(relativePath);
  expect(file.existsSync(), isTrue, reason: 'Missing fixture $relativePath');
  return jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
}

Problem _minimalValidProblem() {
  return Problem.fromJson(_readJson('assets/samples/sample_small.json'));
}

void main() {
  group('Sample problems round-trip & validation', () {
    for (final sample in <String>[
      'assets/samples/sample_small.json',
      'assets/samples/sample_medium.json',
      'assets/samples/sample_large.json',
      'assets/samples/swe_faculty.json',
    ]) {
      test('parses, round-trips, and validates $sample', () {
        final raw = _readJson(sample);
        final problem = Problem.fromJson(raw);
        expect(problem.toJson(), equals(raw));
        expect(Problem.fromJson(problem.toJson()), equals(problem));

        final result = ProblemValidator.validate(problem);
        expect(result.valid, isTrue, reason: result.errors.toString());
        expect(result.errors, isEmpty);
        expect(result.sessionCount, equals(problem.totalSessions));
        expect(result.sessionCount, greaterThan(0));
      });
    }
  });

  group('Mock payload fixtures round-trip', () {
    test('optimization_request.json', () {
      final raw = _readJson('test/fixtures/optimization_request.json');
      final req = OptimizeRequest.fromJson(raw);
      expect(req.algorithm, AlgorithmType.ga);
      expect(req.toJson(), equals(raw));
      expect(ProblemValidator.validate(req.problem).valid, isTrue);
      expect(ConfigValidator.validate(req.config), isEmpty);
    });

    test('comparison_request.json', () {
      final raw = _readJson('test/fixtures/comparison_request.json');
      final req = CompareRequest.fromJson(raw);
      expect(req.toJson(), equals(raw));
      expect(ConfigValidator.validate(req.config), isEmpty);
    });

    test('job_accepted.json', () {
      final raw = _readJson('test/fixtures/job_accepted.json');
      final accepted = JobAccepted.fromJson(raw);
      expect(accepted.jobId, 'fixture_001');
      expect(accepted.status, JobStatus.queued);
      expect(accepted.status.isActive, isTrue);
      expect(accepted.status.isTerminal, isFalse);
      expect(accepted.toJson(), equals(raw));

      expect(
        () => JobAccepted.fromJson(<String, dynamic>{
          'job_id': 'fixture_001',
          'status': 'running',
        }),
        throwsFormatException,
      );
    });

    test('job_progress.json', () {
      final raw = _readJson('test/fixtures/job_progress.json');
      final job = Job.fromJson(raw);
      expect(job.jobId, 'fixture_001');
      expect(job.algorithm, OptimizationMode.compare);
      expect(job.status, JobStatus.running);
      expect(job.status.isActive, isTrue);
      expect(job.finishedAt, isNull);
      expect(job.progress, isNotNull);
      expect(job.progress!.algorithm, AlgorithmType.ma);
      expect(job.results.ga, isNotNull);
      expect(job.results.ma, isNull);
      expect(Job.fromJson(job.toJson()), equals(job));
    });

    test('comparison_result.json', () {
      final raw = _readJson('test/fixtures/comparison_result.json');
      final job = Job.fromJson(raw);
      expect(job.status, JobStatus.completed);
      expect(job.status.isTerminal, isTrue);
      expect(job.results.ga?.feasible, isTrue);
      expect(job.results.ma?.assignments.length, 4);
      expect(job.results.ma?.metrics.stopReason, StopReason.optimal);
      expect(Job.fromJson(job.toJson()), equals(job));
    });

    test('job_cancelled.json', () {
      final raw = _readJson('test/fixtures/job_cancelled.json');
      final job = Job.fromJson(raw);
      expect(job.status, JobStatus.cancelled);
      expect(job.status.isTerminal, isTrue);
      expect(job.results.ma?.metrics.stopReason, StopReason.cancelled);
      expect(Job.fromJson(job.toJson()), equals(job));
    });

    test('ConstraintKind.isHard classifies hard vs soft constraints', () {
      expect(ConstraintKind.lecturerConflict.isHard, isTrue);
      expect(ConstraintKind.roomConflict.isHard, isTrue);
      expect(ConstraintKind.groupConflict.isHard, isTrue);
      expect(ConstraintKind.electiveOverlap.isHard, isFalse);
      expect(ConstraintKind.studentGap.isHard, isFalse);
    });
  });

  group('Strict fromJson validation', () {
    test('rejects booleans, fractional ints, and invalid types', () {
      final base = _readJson('assets/samples/sample_small.json');

      final boolInMatrix = jsonDecode(jsonEncode(base)) as Map<String, dynamic>;
      (boolInMatrix['requirements_matrix']
              as Map<String, dynamic>)['L1']['C1'] =
          true;
      expect(
        () => Problem.fromJson(boolInMatrix),
        throwsA(isA<FormatException>()),
      );

      final doubleInMatrix =
          jsonDecode(jsonEncode(base)) as Map<String, dynamic>;
      (doubleInMatrix['requirements_matrix']
              as Map<String, dynamic>)['L1']['C1'] =
          1.5;
      expect(
        () => Problem.fromJson(doubleInMatrix),
        throwsA(isA<FormatException>()),
      );

      final boolInId = jsonDecode(jsonEncode(base)) as Map<String, dynamic>;
      ((boolInId['courses'] as List).first as Map<String, dynamic>)['id'] =
          true;
      expect(() => Problem.fromJson(boolInId), throwsA(isA<FormatException>()));

      final badPairLength =
          jsonDecode(jsonEncode(base)) as Map<String, dynamic>;
      badPairLength['elective_pairs'] = <dynamic>[
        <String>['C1'],
      ];
      expect(
        () => Problem.fromJson(badPairLength),
        throwsA(isA<FormatException>()),
      );

      expect(
        () => OptimizationConfig.fromJson(<String, dynamic>{
          'population_size': true,
        }),
        throwsA(isA<FormatException>()),
      );
      expect(
        () => OptimizationConfig.fromJson(<String, dynamic>{
          'population_size': 80.5,
        }),
        throwsA(isA<FormatException>()),
      );
      expect(
        () => JobStatus.fromJson('unknown_status'),
        throwsA(isA<FormatException>()),
      );
    });
  });

  group('ProblemValidator edge cases', () {
    test('rejects invalid IDs, duplicates, and empty required collections', () {
      final valid = _minimalValidProblem();
      final emptyCollections = valid.copyWith(
        courses: const <Course>[],
        lecturers: const <Lecturer>[],
        rooms: const <Classroom>[],
        workingSchedule: const WorkingSchedule(
          days: <String>[],
          slots: <String>[],
        ),
      );
      final emptyRes = ProblemValidator.validate(emptyCollections);
      expect(emptyRes.valid, isFalse);
      expect(
        emptyRes.errors.map((e) => e.path),
        containsAll(<String>[
          'courses',
          'lecturers',
          'rooms',
          'working_schedule.days',
          'working_schedule.slots',
        ]),
      );

      final duplicateAndBadIds = valid.copyWith(
        courses: const <Course>[
          Course(id: 'bad id!', name: ' ', department: ''),
          Course(id: 'C1', name: 'Course 1', department: 'SE'),
          Course(id: 'C1', name: 'Course 1b', department: 'SE'),
        ],
      );
      final idRes = ProblemValidator.validate(duplicateAndBadIds);
      expect(idRes.valid, isFalse);
      expect(
        idRes.errors.map((e) => e.code),
        containsAll(<String>[
          'invalid_id',
          'duplicate_id',
          'empty_name',
          'empty_department',
        ]),
      );
    });

    test('validates student group mandatory courses and elective pairs', () {
      final valid = _minimalValidProblem();
      final zeroHourProblem = valid.copyWith(
        courses: <Course>[
          ...valid.courses,
          const Course(id: 'C3', name: 'Course 3', department: 'CS'),
        ],
        requirementsMatrix: const <String, Map<String, int>>{
          'L1': <String, int>{'C1': 2, 'C2': 0, 'C3': 0},
          'L2': <String, int>{'C1': 0, 'C2': 2, 'C3': 0},
        },
        studentGroups: const <StudentGroup>[
          StudentGroup(id: 'G1', name: 'G1', mandatoryCourseIds: <String>[]),
          StudentGroup(
            id: 'G2',
            name: 'G2',
            mandatoryCourseIds: <String>['C1', 'C1', 'C3', 'C99'],
          ),
        ],
        electivePairs: const <ElectivePair>[
          ElectivePair(first: 'C1', second: 'C1'),
          ElectivePair(first: 'C1', second: 'C2'),
          ElectivePair(first: 'C2', second: 'C1'),
          ElectivePair(first: 'C1', second: 'C99'),
        ],
      );
      final res = ProblemValidator.validate(zeroHourProblem);
      expect(res.valid, isFalse);
      expect(
        res.errors.map((e) => e.code),
        containsAll(<String>[
          'min_items',
          'duplicate_mandatory_course',
          'mandatory_course_zero_hours',
          'unknown_course',
          'self_elective_pair',
          'duplicate_elective_pair',
        ]),
      );
    });

    test(
      'validates dense matrix, totalSessions >= 1, and schedule sorting',
      () {
        final valid = _minimalValidProblem();
        final badMatrixAndSchedule = valid.copyWith(
          requirementsMatrix: const <String, Map<String, int>>{
            'L1': <String, int>{'C1': -1, 'C_EXTRA': 0},
            'L_UNKNOWN': <String, int>{'C1': 0, 'C2': 0},
          },
          workingSchedule: const WorkingSchedule(
            days: <String>['Sunday', 'Sunday', 'Funday'],
            slots: <String>['11:00', '09:00', '09:00', '9:00', '24:00'],
          ),
        );
        final res = ProblemValidator.validate(badMatrixAndSchedule);
        expect(res.valid, isFalse);
        expect(
          res.errors.map((e) => e.code),
          containsAll(<String>[
            'missing_matrix_lecturer',
            'unknown_matrix_lecturer',
            'missing_matrix_course',
            'unknown_matrix_course',
            'negative_hours',
            'no_sessions',
            'duplicate_day',
            'invalid_day',
            'unsorted_slots',
            'duplicate_slot',
            'invalid_slot',
          ]),
        );
      },
    );

    test('emits capacity warnings while keeping problem valid', () {
      final valid = _minimalValidProblem();
      final tight = valid.copyWith(
        courses: <Course>[
          ...valid.courses,
          const Course(id: 'C3', name: 'Optional', department: 'SE'),
        ],
        requirementsMatrix: const <String, Map<String, int>>{
          'L1': <String, int>{'C1': 4, 'C2': 0, 'C3': 0},
          'L2': <String, int>{'C1': 0, 'C2': 1, 'C3': 0},
        },
        workingSchedule: const WorkingSchedule(
          days: <String>['Sunday'],
          slots: <String>['09:00', '10:00'],
        ),
      );
      final res = ProblemValidator.validate(tight);
      expect(res.valid, isTrue);
      expect(
        res.warnings.map((w) => w.code),
        containsAll(<String>[
          'room_capacity_exceeded',
          'lecturer_capacity_exceeded',
          'group_capacity_exceeded',
          'unscheduled_course',
        ]),
      );
    });
  });

  group('ConfigValidator', () {
    test('accepts default config and catches bounds + cross-field errors', () {
      expect(ConfigValidator.validate(const OptimizationConfig()), isEmpty);

      const invalid = OptimizationConfig(
        populationSize: 4,
        maxGenerations: 0,
        evaluationBudget: 3,
        crossoverRate: 1.2,
        mutationRate: -0.1,
        tournamentSize: 5,
        eliteCount: 4,
        seed: -1,
        localSearch: LocalSearchConfig(eliteFraction: 1.5, maxAttempts: 101),
      );
      final issues = ConfigValidator.validate(invalid);
      expect(
        issues.map((i) => i.code),
        containsAll(<String>[
          'out_of_range',
          'tournament_exceeds_population',
          'elite_exceeds_population',
          'budget_below_population',
        ]),
      );
    });
  });

  group('ApiClient endpoints & error handling', () {
    test('validateProblem, startOptimization, and startComparison', () async {
      final problem = _minimalValidProblem();
      const config = OptimizationConfig();

      final client = ApiClient(
        baseUrl: 'http://localhost:8000/',
        httpClient: MockClient((request) async {
          switch (request.url.path) {
            case '/api/validate':
              expect(request.method, 'POST');
              return http.Response(
                jsonEncode(<String, dynamic>{
                  'valid': true,
                  'session_count': 4,
                  'errors': <dynamic>[],
                  'warnings': <dynamic>[],
                }),
                200,
              );
            case '/api/optimize':
              expect(request.method, 'POST');
              final decoded = jsonDecode(request.body) as Map<String, dynamic>;
              expect(decoded['algorithm'], 'ma');
              return http.Response(
                jsonEncode(_readJson('test/fixtures/job_accepted.json')),
                202,
              );
            case '/api/compare':
              expect(request.method, 'POST');
              final decoded = jsonDecode(request.body) as Map<String, dynamic>;
              expect(decoded.containsKey('algorithm'), isFalse);
              return http.Response(
                jsonEncode(_readJson('test/fixtures/job_accepted.json')),
                202,
              );
            default:
              return http.Response('Not found', 404);
          }
        }),
      );

      final validation = await client.validateProblem(problem);
      expect(validation.valid, isTrue);
      expect(validation.sessionCount, 4);

      final optAccepted = await client.startOptimization(
        algorithm: AlgorithmType.ma,
        problem: problem,
        config: config,
      );
      expect(optAccepted.jobId, 'fixture_001');
      expect(optAccepted.status, JobStatus.queued);

      final cmpAccepted = await client.startComparison(
        problem: problem,
        config: config,
      );
      expect(cmpAccepted.jobId, 'fixture_001');
    });

    test('listJobs, getJob, and cancelJob (202 & 200)', () async {
      var cancelCalls = 0;
      final client = ApiClient(
        baseUrl: '',
        httpClient: MockClient((request) async {
          if (request.url.toString() == '/api/jobs?limit=10&offset=5') {
            return http.Response(
              jsonEncode(<String, dynamic>{
                'items': <dynamic>[
                  <String, dynamic>{
                    'job_id': 'fixture_001',
                    'algorithm': 'compare',
                    'status': 'completed',
                    'created_at': '2026-12-04T10:00:00Z',
                    'started_at': '2026-12-04T10:00:00Z',
                    'finished_at': '2026-12-04T10:00:01Z',
                  },
                ],
                'limit': 10,
                'offset': 5,
                'total': 1,
              }),
              200,
            );
          }
          if (request.url.toString() == '/api/jobs/fixture_001') {
            return http.Response(
              jsonEncode(_readJson('test/fixtures/comparison_result.json')),
              200,
            );
          }
          if (request.url.toString() == '/api/jobs/fixture_001/cancel' &&
              request.method == 'POST') {
            cancelCalls += 1;
            return http.Response(
              jsonEncode(<String, dynamic>{
                'job_id': 'fixture_001',
                'status': cancelCalls == 1 ? 'cancelling' : 'cancelled',
              }),
              cancelCalls == 1 ? 202 : 200,
            );
          }
          return http.Response('unexpected', 500);
        }),
      );

      final list = await client.listJobs(limit: 10, offset: 5);
      expect(list.items.length, 1);
      expect(list.limit, 10);
      expect(list.offset, 5);
      expect(list.total, 1);

      final job = await client.getJob('fixture_001');
      expect(job.status, JobStatus.completed);
      expect(job.results.ga?.feasible, isTrue);

      final firstCancel = await client.cancelJob('fixture_001');
      expect(firstCancel.status, JobStatus.cancelling);

      final secondCancel = await client.cancelJob('fixture_001');
      expect(secondCancel.status, JobStatus.cancelled);
    });

    test(
      'parses contract Error JSON, FastAPI detail JSON, and network errors',
      () async {
        final contractErrorClient = ApiClient(
          baseUrl: 'http://localhost:8000',
          httpClient: MockClient(
            (_) async => http.Response(
              jsonEncode(<String, dynamic>{
                'code': 'invalid_problem',
                'message': 'Problem validation failed.',
                'issues': <dynamic>[
                  <String, dynamic>{
                    'code': 'no_sessions',
                    'path': 'requirements_matrix',
                    'message': 'Must schedule at least 1 session.',
                  },
                ],
              }),
              422,
            ),
          ),
        );

        await expectLater(
          contractErrorClient.validateProblem(_minimalValidProblem()),
          throwsA(
            isA<ApiException>()
                .having((e) => e.statusCode, 'statusCode', 422)
                .having((e) => e.code, 'code', 'invalid_problem')
                .having((e) => e.issues.length, 'issues.length', 1)
                .having((e) => e.isNetworkError, 'isNetworkError', isFalse),
          ),
        );

        final fastApi404Client = ApiClient(
          baseUrl: 'http://localhost:8000',
          httpClient: MockClient(
            (_) async => http.Response(
              jsonEncode(<String, dynamic>{'detail': 'Job not found'}),
              404,
            ),
          ),
        );

        await expectLater(
          fastApi404Client.getJob('missing'),
          throwsA(
            isA<ApiException>()
                .having((e) => e.statusCode, 'statusCode', 404)
                .having((e) => e.code, 'code', 'not_found')
                .having((e) => e.message, 'message', 'Job not found'),
          ),
        );

        final networkFailClient = ApiClient(
          baseUrl: 'http://localhost:8000',
          httpClient: MockClient(
            (_) async => throw http.ClientException('Connection refused'),
          ),
        );

        await expectLater(
          networkFailClient.listJobs(),
          throwsA(
            isA<ApiException>()
                .having((e) => e.isNetworkError, 'isNetworkError', isTrue)
                .having((e) => e.code, 'code', 'network_error'),
          ),
        );
      },
    );

    test(
      'validates allowed_room_ids, slot_minutes, and preserves legacy omission',
      () {
        final base = _minimalValidProblem();
        expect(
          base.toJson()['courses'][0].containsKey('allowed_room_ids'),
          isFalse,
        );
        expect(
          base.toJson()['working_schedule'].containsKey('slot_minutes'),
          isFalse,
        );

        expect(
          () => Course.fromJson({
            ...base.courses.first.toJson(),
            'allowed_room_ids': null,
          }),
          throwsFormatException,
        );
        expect(
          () => WorkingSchedule.fromJson({
            ...base.workingSchedule.toJson(),
            'slot_minutes': null,
          }),
          throwsFormatException,
        );

        for (final entry in {
          'min_items': <String>[],
          'unknown_room': ['NO_ROOM'],
          'duplicate_room_id': [base.rooms.first.id, base.rooms.first.id],
        }.entries) {
          final problem = base.copyWith(
            courses: [
              base.courses.first.copyWith(allowedRoomIds: entry.value),
              ...base.courses.skip(1),
            ],
          );
          expect(
            ProblemValidator.validate(problem).errors.map((e) => e.code),
            contains(entry.key),
          );
        }

        final overlappingSlots = base.copyWith(
          workingSchedule: const WorkingSchedule(
            days: <String>['Sunday'],
            slots: <String>['08:00', '09:00'],
            slotMinutes: 120,
          ),
        );
        expect(
          ProblemValidator.validate(overlappingSlots).errors.map((e) => e.code),
          contains('overlapping_slots'),
        );
      },
    );
  });
}
