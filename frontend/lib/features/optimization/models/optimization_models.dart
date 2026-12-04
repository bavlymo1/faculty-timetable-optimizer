import 'package:flutter/foundation.dart';

import '../../../core/utils/json_helpers.dart';
import '../../problem_setup/models/problem_models.dart';

enum OptimizationMode {
  ga('ga'),
  ma('ma'),
  compare('compare');

  const OptimizationMode(this.value);
  final String value;

  static OptimizationMode fromJson(Object? json, [String path = 'algorithm']) {
    final raw = JsonParse.requireString(json, path);
    for (final mode in values) {
      if (mode.value == raw) return mode;
    }
    throw FormatException('Invalid optimization mode "$raw" at "$path".');
  }
}

enum AlgorithmType {
  ga('ga'),
  ma('ma');

  const AlgorithmType(this.value);
  final String value;

  static AlgorithmType fromJson(Object? json, [String path = 'algorithm']) {
    final raw = JsonParse.requireString(json, path);
    for (final type in values) {
      if (type.value == raw) return type;
    }
    throw FormatException('Invalid algorithm "$raw" at "$path".');
  }
}

enum JobStatus {
  queued('queued'),
  running('running'),
  cancelling('cancelling'),
  completed('completed'),
  cancelled('cancelled'),
  failed('failed');

  const JobStatus(this.value);
  final String value;

  bool get isTerminal =>
      this == completed || this == cancelled || this == failed;

  bool get isActive => this == queued || this == running || this == cancelling;

  static JobStatus fromJson(Object? json, [String path = 'status']) {
    final raw = JsonParse.requireString(json, path);
    for (final status in values) {
      if (status.value == raw) return status;
    }
    throw FormatException('Invalid job status "$raw" at "$path".');
  }
}

enum StopReason {
  evaluationBudget('evaluation_budget'),
  maxGenerations('max_generations'),
  optimal('optimal'),
  cancelled('cancelled');

  const StopReason(this.value);
  final String value;

  static StopReason fromJson(Object? json, [String path = 'stop_reason']) {
    final raw = JsonParse.requireString(json, path);
    for (final reason in values) {
      if (reason.value == raw) return reason;
    }
    throw FormatException('Invalid stop reason "$raw" at "$path".');
  }
}

enum ConstraintKind {
  lecturerConflict('lecturer_conflict'),
  roomConflict('room_conflict'),
  groupConflict('group_conflict'),
  electiveOverlap('elective_overlap'),
  studentGap('student_gap');

  const ConstraintKind(this.value);
  final String value;

  bool get isHard =>
      this == lecturerConflict || this == roomConflict || this == groupConflict;

  static ConstraintKind fromJson(Object? json, [String path = 'kind']) {
    final raw = JsonParse.requireString(json, path);
    for (final kind in values) {
      if (kind.value == raw) return kind;
    }
    throw FormatException('Invalid constraint kind "$raw" at "$path".');
  }
}

@immutable
class LocalSearchConfig {
  const LocalSearchConfig({this.eliteFraction = 0.15, this.maxAttempts = 10});

  final double eliteFraction;
  final int maxAttempts;

  LocalSearchConfig copyWith({double? eliteFraction, int? maxAttempts}) {
    return LocalSearchConfig(
      eliteFraction: eliteFraction ?? this.eliteFraction,
      maxAttempts: maxAttempts ?? this.maxAttempts,
    );
  }

  factory LocalSearchConfig.fromJson(
    Object? json, [
    String path = 'local_search',
  ]) {
    final map = JsonParse.requireMap(json, path);
    return LocalSearchConfig(
      eliteFraction: map.containsKey('elite_fraction')
          ? JsonParse.requireDouble(
              map['elite_fraction'],
              '$path.elite_fraction',
            )
          : 0.15,
      maxAttempts: map.containsKey('max_attempts')
          ? JsonParse.requireInt(map['max_attempts'], '$path.max_attempts')
          : 10,
    );
  }

  JsonMap toJson() => <String, dynamic>{
    'elite_fraction': eliteFraction,
    'max_attempts': maxAttempts,
  };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is LocalSearchConfig &&
          other.eliteFraction == eliteFraction &&
          other.maxAttempts == maxAttempts;

  @override
  int get hashCode => Object.hash(eliteFraction, maxAttempts);
}

@immutable
class OptimizationConfig {
  const OptimizationConfig({
    this.populationSize = 80,
    this.maxGenerations = 200,
    this.evaluationBudget = 15000,
    this.crossoverRate = 0.85,
    this.mutationRate = 0.10,
    this.tournamentSize = 3,
    this.eliteCount = 2,
    this.seed = 42,
    this.localSearch = const LocalSearchConfig(),
  });

  final int populationSize;
  final int maxGenerations;
  final int evaluationBudget;
  final double crossoverRate;
  final double mutationRate;
  final int tournamentSize;
  final int eliteCount;
  final int seed;
  final LocalSearchConfig localSearch;

  OptimizationConfig copyWith({
    int? populationSize,
    int? maxGenerations,
    int? evaluationBudget,
    double? crossoverRate,
    double? mutationRate,
    int? tournamentSize,
    int? eliteCount,
    int? seed,
    LocalSearchConfig? localSearch,
  }) {
    return OptimizationConfig(
      populationSize: populationSize ?? this.populationSize,
      maxGenerations: maxGenerations ?? this.maxGenerations,
      evaluationBudget: evaluationBudget ?? this.evaluationBudget,
      crossoverRate: crossoverRate ?? this.crossoverRate,
      mutationRate: mutationRate ?? this.mutationRate,
      tournamentSize: tournamentSize ?? this.tournamentSize,
      eliteCount: eliteCount ?? this.eliteCount,
      seed: seed ?? this.seed,
      localSearch: localSearch ?? this.localSearch,
    );
  }

  factory OptimizationConfig.fromJson(Object? json, [String path = 'config']) {
    final map = JsonParse.requireMap(json, path);
    return OptimizationConfig(
      populationSize: map.containsKey('population_size')
          ? JsonParse.requireInt(
              map['population_size'],
              '$path.population_size',
            )
          : 80,
      maxGenerations: map.containsKey('max_generations')
          ? JsonParse.requireInt(
              map['max_generations'],
              '$path.max_generations',
            )
          : 200,
      evaluationBudget: map.containsKey('evaluation_budget')
          ? JsonParse.requireInt(
              map['evaluation_budget'],
              '$path.evaluation_budget',
            )
          : 15000,
      crossoverRate: map.containsKey('crossover_rate')
          ? JsonParse.requireDouble(
              map['crossover_rate'],
              '$path.crossover_rate',
            )
          : 0.85,
      mutationRate: map.containsKey('mutation_rate')
          ? JsonParse.requireDouble(map['mutation_rate'], '$path.mutation_rate')
          : 0.10,
      tournamentSize: map.containsKey('tournament_size')
          ? JsonParse.requireInt(
              map['tournament_size'],
              '$path.tournament_size',
            )
          : 3,
      eliteCount: map.containsKey('elite_count')
          ? JsonParse.requireInt(map['elite_count'], '$path.elite_count')
          : 2,
      seed: map.containsKey('seed')
          ? JsonParse.requireInt(map['seed'], '$path.seed')
          : 42,
      localSearch: map.containsKey('local_search')
          ? LocalSearchConfig.fromJson(
              map['local_search'],
              '$path.local_search',
            )
          : const LocalSearchConfig(),
    );
  }

  JsonMap toJson() => <String, dynamic>{
    'population_size': populationSize,
    'max_generations': maxGenerations,
    'evaluation_budget': evaluationBudget,
    'crossover_rate': crossoverRate,
    'mutation_rate': mutationRate,
    'tournament_size': tournamentSize,
    'elite_count': eliteCount,
    'seed': seed,
    'local_search': localSearch.toJson(),
  };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is OptimizationConfig &&
          other.populationSize == populationSize &&
          other.maxGenerations == maxGenerations &&
          other.evaluationBudget == evaluationBudget &&
          other.crossoverRate == crossoverRate &&
          other.mutationRate == mutationRate &&
          other.tournamentSize == tournamentSize &&
          other.eliteCount == eliteCount &&
          other.seed == seed &&
          other.localSearch == localSearch;

  @override
  int get hashCode => Object.hash(
    populationSize,
    maxGenerations,
    evaluationBudget,
    crossoverRate,
    mutationRate,
    tournamentSize,
    eliteCount,
    seed,
    localSearch,
  );
}

abstract final class ConfigValidator {
  static List<ValidationIssue> validate(OptimizationConfig config) {
    final issues = <ValidationIssue>[];

    void checkIntRange(String path, String label, int value, int min, int max) {
      if (value < min || value > max) {
        issues.add(
          ValidationIssue(
            code: 'out_of_range',
            path: path,
            message: '$label must be between $min and $max (got $value).',
          ),
        );
      }
    }

    void checkDoubleRange(
      String path,
      String label,
      double value,
      double min,
      double max,
    ) {
      if (value.isNaN || value.isInfinite || value < min || value > max) {
        issues.add(
          ValidationIssue(
            code: 'out_of_range',
            path: path,
            message: '$label must be between $min and $max (got $value).',
          ),
        );
      }
    }

    checkIntRange(
      'config.population_size',
      'Population size',
      config.populationSize,
      4,
      500,
    );
    checkIntRange(
      'config.max_generations',
      'Max generations',
      config.maxGenerations,
      1,
      5000,
    );
    checkIntRange(
      'config.evaluation_budget',
      'Evaluation budget',
      config.evaluationBudget,
      4,
      1000000,
    );
    checkDoubleRange(
      'config.crossover_rate',
      'Crossover rate',
      config.crossoverRate,
      0.0,
      1.0,
    );
    checkDoubleRange(
      'config.mutation_rate',
      'Mutation rate',
      config.mutationRate,
      0.0,
      1.0,
    );
    checkIntRange(
      'config.tournament_size',
      'Tournament size',
      config.tournamentSize,
      2,
      500,
    );
    checkIntRange(
      'config.elite_count',
      'Elite count',
      config.eliteCount,
      1,
      499,
    );
    checkIntRange('config.seed', 'Seed', config.seed, 0, 2147483647);

    checkDoubleRange(
      'config.local_search.elite_fraction',
      'Local search elite fraction',
      config.localSearch.eliteFraction,
      0.0,
      1.0,
    );
    checkIntRange(
      'config.local_search.max_attempts',
      'Local search max attempts',
      config.localSearch.maxAttempts,
      1,
      100,
    );

    if (config.tournamentSize > config.populationSize) {
      issues.add(
        ValidationIssue(
          code: 'tournament_exceeds_population',
          path: 'config.tournament_size',
          message:
              'Tournament size (${config.tournamentSize}) must be <= population size (${config.populationSize}).',
        ),
      );
    }

    if (config.eliteCount >= config.populationSize) {
      issues.add(
        ValidationIssue(
          code: 'elite_exceeds_population',
          path: 'config.elite_count',
          message:
              'Elite count (${config.eliteCount}) must be < population size (${config.populationSize}).',
        ),
      );
    }

    if (config.evaluationBudget < config.populationSize) {
      issues.add(
        ValidationIssue(
          code: 'budget_below_population',
          path: 'config.evaluation_budget',
          message:
              'Evaluation budget (${config.evaluationBudget}) must be >= population size (${config.populationSize}).',
        ),
      );
    }

    return List<ValidationIssue>.unmodifiable(issues);
  }
}

@immutable
class OptimizeRequest {
  const OptimizeRequest({
    required this.algorithm,
    required this.problem,
    required this.config,
  });

  final AlgorithmType algorithm;
  final Problem problem;
  final OptimizationConfig config;

  factory OptimizeRequest.fromJson(
    Object? json, [
    String path = 'optimize_request',
  ]) {
    final map = JsonParse.requireMap(json, path);
    return OptimizeRequest(
      algorithm: AlgorithmType.fromJson(
        JsonParse.requireField(map, 'algorithm', path),
        '$path.algorithm',
      ),
      problem: Problem.fromJson(
        JsonParse.requireField(map, 'problem', path),
        '$path.problem',
      ),
      config: OptimizationConfig.fromJson(
        JsonParse.requireField(map, 'config', path),
        '$path.config',
      ),
    );
  }

  JsonMap toJson() => <String, dynamic>{
    'algorithm': algorithm.value,
    'problem': problem.toJson(),
    'config': config.toJson(),
  };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is OptimizeRequest &&
          other.algorithm == algorithm &&
          other.problem == problem &&
          other.config == config;

  @override
  int get hashCode => Object.hash(algorithm, problem, config);
}

@immutable
class CompareRequest {
  const CompareRequest({required this.problem, required this.config});

  final Problem problem;
  final OptimizationConfig config;

  factory CompareRequest.fromJson(
    Object? json, [
    String path = 'compare_request',
  ]) {
    final map = JsonParse.requireMap(json, path);
    return CompareRequest(
      problem: Problem.fromJson(
        JsonParse.requireField(map, 'problem', path),
        '$path.problem',
      ),
      config: OptimizationConfig.fromJson(
        JsonParse.requireField(map, 'config', path),
        '$path.config',
      ),
    );
  }

  JsonMap toJson() => <String, dynamic>{
    'problem': problem.toJson(),
    'config': config.toJson(),
  };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CompareRequest &&
          other.problem == problem &&
          other.config == config;

  @override
  int get hashCode => Object.hash(problem, config);
}

@immutable
class Fitness {
  const Fitness({required this.hardViolations, required this.softPenalty});

  final int hardViolations;
  final int softPenalty;

  factory Fitness.fromJson(Object? json, [String path = 'fitness']) {
    final map = JsonParse.requireMap(json, path);
    return Fitness(
      hardViolations: JsonParse.requireInt(
        JsonParse.requireField(map, 'hard_violations', path),
        '$path.hard_violations',
      ),
      softPenalty: JsonParse.requireInt(
        JsonParse.requireField(map, 'soft_penalty', path),
        '$path.soft_penalty',
      ),
    );
  }

  JsonMap toJson() => <String, dynamic>{
    'hard_violations': hardViolations,
    'soft_penalty': softPenalty,
  };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Fitness &&
          other.hardViolations == hardViolations &&
          other.softPenalty == softPenalty;

  @override
  int get hashCode => Object.hash(hardViolations, softPenalty);
}

@immutable
class Breakdown {
  const Breakdown({
    required this.lecturerConflicts,
    required this.roomConflicts,
    required this.groupConflicts,
    required this.electiveOverlaps,
    required this.studentGaps,
  });

  final int lecturerConflicts;
  final int roomConflicts;
  final int groupConflicts;
  final int electiveOverlaps;
  final int studentGaps;

  factory Breakdown.fromJson(Object? json, [String path = 'breakdown']) {
    final map = JsonParse.requireMap(json, path);
    return Breakdown(
      lecturerConflicts: JsonParse.requireInt(
        JsonParse.requireField(map, 'lecturer_conflicts', path),
        '$path.lecturer_conflicts',
      ),
      roomConflicts: JsonParse.requireInt(
        JsonParse.requireField(map, 'room_conflicts', path),
        '$path.room_conflicts',
      ),
      groupConflicts: JsonParse.requireInt(
        JsonParse.requireField(map, 'group_conflicts', path),
        '$path.group_conflicts',
      ),
      electiveOverlaps: JsonParse.requireInt(
        JsonParse.requireField(map, 'elective_overlaps', path),
        '$path.elective_overlaps',
      ),
      studentGaps: JsonParse.requireInt(
        JsonParse.requireField(map, 'student_gaps', path),
        '$path.student_gaps',
      ),
    );
  }

  JsonMap toJson() => <String, dynamic>{
    'lecturer_conflicts': lecturerConflicts,
    'room_conflicts': roomConflicts,
    'group_conflicts': groupConflicts,
    'elective_overlaps': electiveOverlaps,
    'student_gaps': studentGaps,
  };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Breakdown &&
          other.lecturerConflicts == lecturerConflicts &&
          other.roomConflicts == roomConflicts &&
          other.groupConflicts == groupConflicts &&
          other.electiveOverlaps == electiveOverlaps &&
          other.studentGaps == studentGaps;

  @override
  int get hashCode => Object.hash(
    lecturerConflicts,
    roomConflicts,
    groupConflicts,
    electiveOverlaps,
    studentGaps,
  );
}

@immutable
class HistoryPoint {
  const HistoryPoint({
    required this.generation,
    required this.fitnessEvaluations,
    required this.fitness,
    required this.elapsedMs,
  });

  final int generation;
  final int fitnessEvaluations;
  final Fitness fitness;
  final int elapsedMs;

  factory HistoryPoint.fromJson(Object? json, [String path = 'history_point']) {
    final map = JsonParse.requireMap(json, path);
    return HistoryPoint(
      generation: JsonParse.requireInt(
        JsonParse.requireField(map, 'generation', path),
        '$path.generation',
      ),
      fitnessEvaluations: JsonParse.requireInt(
        JsonParse.requireField(map, 'fitness_evaluations', path),
        '$path.fitness_evaluations',
      ),
      fitness: Fitness.fromJson(
        JsonParse.requireField(map, 'fitness', path),
        '$path.fitness',
      ),
      elapsedMs: JsonParse.requireInt(
        JsonParse.requireField(map, 'elapsed_ms', path),
        '$path.elapsed_ms',
      ),
    );
  }

  JsonMap toJson() => <String, dynamic>{
    'generation': generation,
    'fitness_evaluations': fitnessEvaluations,
    'fitness': fitness.toJson(),
    'elapsed_ms': elapsedMs,
  };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is HistoryPoint &&
          other.generation == generation &&
          other.fitnessEvaluations == fitnessEvaluations &&
          other.fitness == fitness &&
          other.elapsedMs == elapsedMs;

  @override
  int get hashCode =>
      Object.hash(generation, fitnessEvaluations, fitness, elapsedMs);
}

@immutable
class Assignment {
  const Assignment({
    required this.sessionId,
    required this.courseId,
    required this.lecturerId,
    required this.roomId,
    required this.day,
    required this.slot,
    required this.groupIds,
  });

  final String sessionId;
  final String courseId;
  final String lecturerId;
  final String roomId;
  final String day;
  final String slot;
  final List<String> groupIds;

  factory Assignment.fromJson(Object? json, [String path = 'assignment']) {
    final map = JsonParse.requireMap(json, path);
    return Assignment(
      sessionId: JsonParse.requireString(
        JsonParse.requireField(map, 'session_id', path),
        '$path.session_id',
      ),
      courseId: JsonParse.requireString(
        JsonParse.requireField(map, 'course_id', path),
        '$path.course_id',
      ),
      lecturerId: JsonParse.requireString(
        JsonParse.requireField(map, 'lecturer_id', path),
        '$path.lecturer_id',
      ),
      roomId: JsonParse.requireString(
        JsonParse.requireField(map, 'room_id', path),
        '$path.room_id',
      ),
      day: JsonParse.requireString(
        JsonParse.requireField(map, 'day', path),
        '$path.day',
      ),
      slot: JsonParse.requireString(
        JsonParse.requireField(map, 'slot', path),
        '$path.slot',
      ),
      groupIds: List<String>.unmodifiable(
        JsonParse.requireStringList(
          JsonParse.requireField(map, 'group_ids', path),
          '$path.group_ids',
        ),
      ),
    );
  }

  JsonMap toJson() => <String, dynamic>{
    'session_id': sessionId,
    'course_id': courseId,
    'lecturer_id': lecturerId,
    'room_id': roomId,
    'day': day,
    'slot': slot,
    'group_ids': List<String>.from(groupIds),
  };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Assignment &&
          other.sessionId == sessionId &&
          other.courseId == courseId &&
          other.lecturerId == lecturerId &&
          other.roomId == roomId &&
          other.day == day &&
          other.slot == slot &&
          listEquals(other.groupIds, groupIds);

  @override
  int get hashCode => Object.hash(
    sessionId,
    courseId,
    lecturerId,
    roomId,
    day,
    slot,
    Object.hashAll(groupIds),
  );
}

@immutable
class ConstraintDetail {
  const ConstraintDetail({
    required this.kind,
    required this.resourceIds,
    required this.day,
    required this.slots,
    required this.sessionIds,
    required this.count,
  });

  final ConstraintKind kind;
  final List<String> resourceIds;
  final String day;
  final List<String> slots;
  final List<String> sessionIds;
  final int count;

  factory ConstraintDetail.fromJson(
    Object? json, [
    String path = 'constraint_detail',
  ]) {
    final map = JsonParse.requireMap(json, path);
    return ConstraintDetail(
      kind: ConstraintKind.fromJson(
        JsonParse.requireField(map, 'kind', path),
        '$path.kind',
      ),
      resourceIds: List<String>.unmodifiable(
        JsonParse.requireStringList(
          JsonParse.requireField(map, 'resource_ids', path),
          '$path.resource_ids',
        ),
      ),
      day: JsonParse.requireString(
        JsonParse.requireField(map, 'day', path),
        '$path.day',
      ),
      slots: List<String>.unmodifiable(
        JsonParse.requireStringList(
          JsonParse.requireField(map, 'slots', path),
          '$path.slots',
        ),
      ),
      sessionIds: List<String>.unmodifiable(
        JsonParse.requireStringList(
          JsonParse.requireField(map, 'session_ids', path),
          '$path.session_ids',
        ),
      ),
      count: JsonParse.requireInt(
        JsonParse.requireField(map, 'count', path),
        '$path.count',
      ),
    );
  }

  JsonMap toJson() => <String, dynamic>{
    'kind': kind.value,
    'resource_ids': List<String>.from(resourceIds),
    'day': day,
    'slots': List<String>.from(slots),
    'session_ids': List<String>.from(sessionIds),
    'count': count,
  };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ConstraintDetail &&
          other.kind == kind &&
          listEquals(other.resourceIds, resourceIds) &&
          other.day == day &&
          listEquals(other.slots, slots) &&
          listEquals(other.sessionIds, sessionIds) &&
          other.count == count;

  @override
  int get hashCode => Object.hash(
    kind,
    Object.hashAll(resourceIds),
    day,
    Object.hashAll(slots),
    Object.hashAll(sessionIds),
    count,
  );
}

@immutable
class Metrics {
  const Metrics({
    required this.elapsedMs,
    required this.generations,
    required this.fitnessEvaluations,
    required this.seed,
    required this.stopReason,
  });

  final int elapsedMs;
  final int generations;
  final int fitnessEvaluations;
  final int seed;
  final StopReason stopReason;

  factory Metrics.fromJson(Object? json, [String path = 'metrics']) {
    final map = JsonParse.requireMap(json, path);
    return Metrics(
      elapsedMs: JsonParse.requireInt(
        JsonParse.requireField(map, 'elapsed_ms', path),
        '$path.elapsed_ms',
      ),
      generations: JsonParse.requireInt(
        JsonParse.requireField(map, 'generations', path),
        '$path.generations',
      ),
      fitnessEvaluations: JsonParse.requireInt(
        JsonParse.requireField(map, 'fitness_evaluations', path),
        '$path.fitness_evaluations',
      ),
      seed: JsonParse.requireInt(
        JsonParse.requireField(map, 'seed', path),
        '$path.seed',
      ),
      stopReason: StopReason.fromJson(
        JsonParse.requireField(map, 'stop_reason', path),
        '$path.stop_reason',
      ),
    );
  }

  JsonMap toJson() => <String, dynamic>{
    'elapsed_ms': elapsedMs,
    'generations': generations,
    'fitness_evaluations': fitnessEvaluations,
    'seed': seed,
    'stop_reason': stopReason.value,
  };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Metrics &&
          other.elapsedMs == elapsedMs &&
          other.generations == generations &&
          other.fitnessEvaluations == fitnessEvaluations &&
          other.seed == seed &&
          other.stopReason == stopReason;

  @override
  int get hashCode =>
      Object.hash(elapsedMs, generations, fitnessEvaluations, seed, stopReason);
}

@immutable
class AlgorithmResult {
  const AlgorithmResult({
    required this.algorithm,
    required this.feasible,
    required this.fitness,
    required this.constraintBreakdown,
    required this.assignments,
    required this.metrics,
    required this.history,
    required this.constraintDetails,
  });

  final AlgorithmType algorithm;
  final bool feasible;
  final Fitness fitness;
  final Breakdown constraintBreakdown;
  final List<Assignment> assignments;
  final Metrics metrics;
  final List<HistoryPoint> history;
  final List<ConstraintDetail> constraintDetails;

  factory AlgorithmResult.fromJson(
    Object? json, [
    String path = 'algorithm_result',
  ]) {
    final map = JsonParse.requireMap(json, path);
    return AlgorithmResult(
      algorithm: AlgorithmType.fromJson(
        JsonParse.requireField(map, 'algorithm', path),
        '$path.algorithm',
      ),
      feasible: JsonParse.requireBool(
        JsonParse.requireField(map, 'feasible', path),
        '$path.feasible',
      ),
      fitness: Fitness.fromJson(
        JsonParse.requireField(map, 'fitness', path),
        '$path.fitness',
      ),
      constraintBreakdown: Breakdown.fromJson(
        JsonParse.requireField(map, 'constraint_breakdown', path),
        '$path.constraint_breakdown',
      ),
      assignments: List<Assignment>.unmodifiable(
        JsonParse.requireObjectList(
          JsonParse.requireField(map, 'assignments', path),
          '$path.assignments',
          Assignment.fromJson,
        ),
      ),
      metrics: Metrics.fromJson(
        JsonParse.requireField(map, 'metrics', path),
        '$path.metrics',
      ),
      history: List<HistoryPoint>.unmodifiable(
        JsonParse.requireObjectList(
          JsonParse.requireField(map, 'history', path),
          '$path.history',
          HistoryPoint.fromJson,
        ),
      ),
      constraintDetails: List<ConstraintDetail>.unmodifiable(
        JsonParse.requireObjectList(
          JsonParse.requireField(map, 'constraint_details', path),
          '$path.constraint_details',
          ConstraintDetail.fromJson,
        ),
      ),
    );
  }

  JsonMap toJson() => <String, dynamic>{
    'algorithm': algorithm.value,
    'feasible': feasible,
    'fitness': fitness.toJson(),
    'constraint_breakdown': constraintBreakdown.toJson(),
    'assignments': <JsonMap>[for (final a in assignments) a.toJson()],
    'metrics': metrics.toJson(),
    'history': <JsonMap>[for (final h in history) h.toJson()],
    'constraint_details': <JsonMap>[
      for (final d in constraintDetails) d.toJson(),
    ],
  };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AlgorithmResult &&
          other.algorithm == algorithm &&
          other.feasible == feasible &&
          other.fitness == fitness &&
          other.constraintBreakdown == constraintBreakdown &&
          listEquals(other.assignments, assignments) &&
          other.metrics == metrics &&
          listEquals(other.history, history) &&
          listEquals(other.constraintDetails, constraintDetails);

  @override
  int get hashCode => Object.hash(
    algorithm,
    feasible,
    fitness,
    constraintBreakdown,
    Object.hashAll(assignments),
    metrics,
    Object.hashAll(history),
    Object.hashAll(constraintDetails),
  );
}

@immutable
class JobResults {
  const JobResults({this.ga, this.ma});

  final AlgorithmResult? ga;
  final AlgorithmResult? ma;

  factory JobResults.fromJson(Object? json, [String path = 'results']) {
    final map = JsonParse.requireMap(json, path);
    return JobResults(
      ga: JsonParse.nullableObject(
        JsonParse.requireField(map, 'ga', path),
        '$path.ga',
        AlgorithmResult.fromJson,
      ),
      ma: JsonParse.nullableObject(
        JsonParse.requireField(map, 'ma', path),
        '$path.ma',
        AlgorithmResult.fromJson,
      ),
    );
  }

  JsonMap toJson() => <String, dynamic>{'ga': ga?.toJson(), 'ma': ma?.toJson()};

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is JobResults && other.ga == ga && other.ma == ma;

  @override
  int get hashCode => Object.hash(ga, ma);
}

@immutable
class JobProgress {
  const JobProgress({
    required this.algorithm,
    required this.generation,
    required this.maxGenerations,
    required this.fitnessEvaluations,
    required this.evaluationBudget,
    required this.fitness,
    required this.elapsedMs,
    required this.history,
  });

  final AlgorithmType algorithm;
  final int generation;
  final int maxGenerations;
  final int fitnessEvaluations;
  final int evaluationBudget;
  final Fitness? fitness;
  final int elapsedMs;
  final List<HistoryPoint> history;

  factory JobProgress.fromJson(Object? json, [String path = 'progress']) {
    final map = JsonParse.requireMap(json, path);
    return JobProgress(
      algorithm: AlgorithmType.fromJson(
        JsonParse.requireField(map, 'algorithm', path),
        '$path.algorithm',
      ),
      generation: JsonParse.requireInt(
        JsonParse.requireField(map, 'generation', path),
        '$path.generation',
      ),
      maxGenerations: JsonParse.requireInt(
        JsonParse.requireField(map, 'max_generations', path),
        '$path.max_generations',
      ),
      fitnessEvaluations: JsonParse.requireInt(
        JsonParse.requireField(map, 'fitness_evaluations', path),
        '$path.fitness_evaluations',
      ),
      evaluationBudget: JsonParse.requireInt(
        JsonParse.requireField(map, 'evaluation_budget', path),
        '$path.evaluation_budget',
      ),
      fitness: JsonParse.nullableObject(
        JsonParse.requireField(map, 'fitness', path),
        '$path.fitness',
        Fitness.fromJson,
      ),
      elapsedMs: JsonParse.requireInt(
        JsonParse.requireField(map, 'elapsed_ms', path),
        '$path.elapsed_ms',
      ),
      history: List<HistoryPoint>.unmodifiable(
        JsonParse.requireObjectList(
          JsonParse.requireField(map, 'history', path),
          '$path.history',
          HistoryPoint.fromJson,
        ),
      ),
    );
  }

  JsonMap toJson() => <String, dynamic>{
    'algorithm': algorithm.value,
    'generation': generation,
    'max_generations': maxGenerations,
    'fitness_evaluations': fitnessEvaluations,
    'evaluation_budget': evaluationBudget,
    'fitness': fitness?.toJson(),
    'elapsed_ms': elapsedMs,
    'history': <JsonMap>[for (final h in history) h.toJson()],
  };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is JobProgress &&
          other.algorithm == algorithm &&
          other.generation == generation &&
          other.maxGenerations == maxGenerations &&
          other.fitnessEvaluations == fitnessEvaluations &&
          other.evaluationBudget == evaluationBudget &&
          other.fitness == fitness &&
          other.elapsedMs == elapsedMs &&
          listEquals(other.history, history);

  @override
  int get hashCode => Object.hash(
    algorithm,
    generation,
    maxGenerations,
    fitnessEvaluations,
    evaluationBudget,
    fitness,
    elapsedMs,
    Object.hashAll(history),
  );
}

@immutable
class ApiErrorDetail {
  const ApiErrorDetail({
    required this.code,
    required this.message,
    required this.issues,
  });

  final String code;
  final String message;
  final List<ValidationIssue> issues;

  factory ApiErrorDetail.fromJson(Object? json, [String path = 'error']) {
    final map = JsonParse.requireMap(json, path);
    return ApiErrorDetail(
      code: JsonParse.requireString(
        JsonParse.requireField(map, 'code', path),
        '$path.code',
      ),
      message: JsonParse.requireString(
        JsonParse.requireField(map, 'message', path),
        '$path.message',
      ),
      issues: List<ValidationIssue>.unmodifiable(
        JsonParse.requireObjectList(
          JsonParse.requireField(map, 'issues', path),
          '$path.issues',
          ValidationIssue.fromJson,
        ),
      ),
    );
  }

  JsonMap toJson() => <String, dynamic>{
    'code': code,
    'message': message,
    'issues': <JsonMap>[for (final issue in issues) issue.toJson()],
  };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ApiErrorDetail &&
          other.code == code &&
          other.message == message &&
          listEquals(other.issues, issues);

  @override
  int get hashCode => Object.hash(code, message, Object.hashAll(issues));
}

@immutable
class JobSummary {
  const JobSummary({
    required this.jobId,
    required this.algorithm,
    required this.status,
    required this.createdAt,
    required this.startedAt,
    required this.finishedAt,
  });

  final String jobId;
  final OptimizationMode algorithm;
  final JobStatus status;
  final DateTime createdAt;
  final DateTime? startedAt;
  final DateTime? finishedAt;

  factory JobSummary.fromJson(Object? json, [String path = 'job_summary']) {
    final map = JsonParse.requireMap(json, path);
    return JobSummary(
      jobId: JsonParse.requireString(
        JsonParse.requireField(map, 'job_id', path),
        '$path.job_id',
      ),
      algorithm: OptimizationMode.fromJson(
        JsonParse.requireField(map, 'algorithm', path),
        '$path.algorithm',
      ),
      status: JobStatus.fromJson(
        JsonParse.requireField(map, 'status', path),
        '$path.status',
      ),
      createdAt: JsonParse.requireDateTime(
        JsonParse.requireField(map, 'created_at', path),
        '$path.created_at',
      ),
      startedAt: JsonParse.nullableDateTime(
        JsonParse.requireField(map, 'started_at', path),
        '$path.started_at',
      ),
      finishedAt: JsonParse.nullableDateTime(
        JsonParse.requireField(map, 'finished_at', path),
        '$path.finished_at',
      ),
    );
  }

  JsonMap toJson() => <String, dynamic>{
    'job_id': jobId,
    'algorithm': algorithm.value,
    'status': status.value,
    'created_at': createdAt.toUtc().toIso8601String(),
    'started_at': startedAt?.toUtc().toIso8601String(),
    'finished_at': finishedAt?.toUtc().toIso8601String(),
  };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is JobSummary &&
          other.jobId == jobId &&
          other.algorithm == algorithm &&
          other.status == status &&
          other.createdAt == createdAt &&
          other.startedAt == startedAt &&
          other.finishedAt == finishedAt;

  @override
  int get hashCode =>
      Object.hash(jobId, algorithm, status, createdAt, startedAt, finishedAt);
}

@immutable
class JobList {
  const JobList({
    required this.items,
    required this.limit,
    required this.offset,
    required this.total,
  });

  final List<JobSummary> items;
  final int limit;
  final int offset;
  final int total;

  factory JobList.fromJson(Object? json, [String path = 'job_list']) {
    final map = JsonParse.requireMap(json, path);
    return JobList(
      items: List<JobSummary>.unmodifiable(
        JsonParse.requireObjectList(
          JsonParse.requireField(map, 'items', path),
          '$path.items',
          JobSummary.fromJson,
        ),
      ),
      limit: JsonParse.requireInt(
        JsonParse.requireField(map, 'limit', path),
        '$path.limit',
      ),
      offset: JsonParse.requireInt(
        JsonParse.requireField(map, 'offset', path),
        '$path.offset',
      ),
      total: JsonParse.requireInt(
        JsonParse.requireField(map, 'total', path),
        '$path.total',
      ),
    );
  }

  JsonMap toJson() => <String, dynamic>{
    'items': <JsonMap>[for (final item in items) item.toJson()],
    'limit': limit,
    'offset': offset,
    'total': total,
  };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is JobList &&
          listEquals(other.items, items) &&
          other.limit == limit &&
          other.offset == offset &&
          other.total == total;

  @override
  int get hashCode => Object.hash(Object.hashAll(items), limit, offset, total);
}

@immutable
class Job {
  const Job({
    required this.jobId,
    required this.algorithm,
    required this.status,
    required this.createdAt,
    required this.startedAt,
    required this.finishedAt,
    required this.problem,
    required this.config,
    required this.progress,
    required this.results,
    required this.error,
  });

  final String jobId;
  final OptimizationMode algorithm;
  final JobStatus status;
  final DateTime createdAt;
  final DateTime? startedAt;
  final DateTime? finishedAt;
  final Problem problem;
  final OptimizationConfig config;
  final JobProgress? progress;
  final JobResults results;
  final ApiErrorDetail? error;

  factory Job.fromJson(Object? json, [String path = 'job']) {
    final map = JsonParse.requireMap(json, path);
    return Job(
      jobId: JsonParse.requireString(
        JsonParse.requireField(map, 'job_id', path),
        '$path.job_id',
      ),
      algorithm: OptimizationMode.fromJson(
        JsonParse.requireField(map, 'algorithm', path),
        '$path.algorithm',
      ),
      status: JobStatus.fromJson(
        JsonParse.requireField(map, 'status', path),
        '$path.status',
      ),
      createdAt: JsonParse.requireDateTime(
        JsonParse.requireField(map, 'created_at', path),
        '$path.created_at',
      ),
      startedAt: JsonParse.nullableDateTime(
        JsonParse.requireField(map, 'started_at', path),
        '$path.started_at',
      ),
      finishedAt: JsonParse.nullableDateTime(
        JsonParse.requireField(map, 'finished_at', path),
        '$path.finished_at',
      ),
      problem: Problem.fromJson(
        JsonParse.requireField(map, 'problem', path),
        '$path.problem',
      ),
      config: OptimizationConfig.fromJson(
        JsonParse.requireField(map, 'config', path),
        '$path.config',
      ),
      progress: JsonParse.nullableObject(
        JsonParse.requireField(map, 'progress', path),
        '$path.progress',
        JobProgress.fromJson,
      ),
      results: JobResults.fromJson(
        JsonParse.requireField(map, 'results', path),
        '$path.results',
      ),
      error: JsonParse.nullableObject(
        JsonParse.requireField(map, 'error', path),
        '$path.error',
        ApiErrorDetail.fromJson,
      ),
    );
  }

  JsonMap toJson() => <String, dynamic>{
    'job_id': jobId,
    'algorithm': algorithm.value,
    'status': status.value,
    'created_at': createdAt.toUtc().toIso8601String(),
    'started_at': startedAt?.toUtc().toIso8601String(),
    'finished_at': finishedAt?.toUtc().toIso8601String(),
    'problem': problem.toJson(),
    'config': config.toJson(),
    'progress': progress?.toJson(),
    'results': results.toJson(),
    'error': error?.toJson(),
  };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Job &&
          other.jobId == jobId &&
          other.algorithm == algorithm &&
          other.status == status &&
          other.createdAt == createdAt &&
          other.startedAt == startedAt &&
          other.finishedAt == finishedAt &&
          other.problem == problem &&
          other.config == config &&
          other.progress == progress &&
          other.results == results &&
          other.error == error;

  @override
  int get hashCode => Object.hash(
    jobId,
    algorithm,
    status,
    createdAt,
    startedAt,
    finishedAt,
    problem,
    config,
    progress,
    results,
    error,
  );
}

@immutable
class JobAccepted {
  const JobAccepted({required this.jobId, required this.status});

  final String jobId;
  final JobStatus status;

  factory JobAccepted.fromJson(Object? json, [String path = 'job_accepted']) {
    final map = JsonParse.requireMap(json, path);
    final status = JobStatus.fromJson(
      JsonParse.requireField(map, 'status', path),
      '$path.status',
    );
    if (status != JobStatus.queued) {
      throw FormatException(
        'JobAccepted status must be "queued" (got "${status.value}") at "$path.status".',
      );
    }
    return JobAccepted(
      jobId: JsonParse.requireString(
        JsonParse.requireField(map, 'job_id', path),
        '$path.job_id',
      ),
      status: status,
    );
  }

  JsonMap toJson() => <String, dynamic>{
    'job_id': jobId,
    'status': status.value,
  };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is JobAccepted && other.jobId == jobId && other.status == status;

  @override
  int get hashCode => Object.hash(jobId, status);
}

@immutable
class CancelResponse {
  const CancelResponse({required this.jobId, required this.status});

  final String jobId;
  final JobStatus status;

  factory CancelResponse.fromJson(
    Object? json, [
    String path = 'cancel_response',
  ]) {
    final map = JsonParse.requireMap(json, path);
    return CancelResponse(
      jobId: JsonParse.requireString(
        JsonParse.requireField(map, 'job_id', path),
        '$path.job_id',
      ),
      status: JobStatus.fromJson(
        JsonParse.requireField(map, 'status', path),
        '$path.status',
      ),
    );
  }

  JsonMap toJson() => <String, dynamic>{
    'job_id': jobId,
    'status': status.value,
  };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CancelResponse && other.jobId == jobId && other.status == status;

  @override
  int get hashCode => Object.hash(jobId, status);
}
