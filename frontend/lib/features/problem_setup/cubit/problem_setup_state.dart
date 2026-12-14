import 'package:flutter/foundation.dart';

import '../models/problem_models.dart';

enum SampleDataset {
  small('assets/samples/sample_small.json', 'Small (4h)'),
  medium('assets/samples/sample_medium.json', 'Medium (24h)'),
  large('assets/samples/sample_large.json', 'Large (60h)'),
  sweFaculty('assets/samples/swe_faculty.json', 'SWE Faculty (110h)');

  const SampleDataset(this.assetPath, this.label);

  final String assetPath;
  final String label;
}

@immutable
class ProblemSetupState {
  static const Object _unset = Object();

  const ProblemSetupState({
    required this.problem,
    required this.version,
    required this.localValidation,
    this.serverValidation,
    this.serverValidatedVersion,
    this.isValidatingServer = false,
    this.statusMessage,
    this.errorMessage,
  });

  final Problem problem;
  final int version;
  final ValidationResult localValidation;
  final ValidationResult? serverValidation;
  final int? serverValidatedVersion;
  final bool isValidatingServer;
  final String? statusMessage;
  final String? errorMessage;

  bool get isServerValidationCurrent =>
      serverValidation != null && serverValidatedVersion == version;

  bool get canStartOptimization =>
      localValidation.valid &&
      !(serverValidatedVersion == version &&
          serverValidation != null &&
          !serverValidation!.valid);

  ProblemSetupState copyWith({
    Problem? problem,
    int? version,
    ValidationResult? localValidation,
    Object? serverValidation = _unset,
    Object? serverValidatedVersion = _unset,
    bool? isValidatingServer,
    Object? statusMessage = _unset,
    Object? errorMessage = _unset,
  }) {
    return ProblemSetupState(
      problem: problem ?? this.problem,
      version: version ?? this.version,
      localValidation: localValidation ?? this.localValidation,
      serverValidation: identical(serverValidation, _unset)
          ? this.serverValidation
          : serverValidation as ValidationResult?,
      serverValidatedVersion: identical(serverValidatedVersion, _unset)
          ? this.serverValidatedVersion
          : serverValidatedVersion as int?,
      isValidatingServer: isValidatingServer ?? this.isValidatingServer,
      statusMessage: identical(statusMessage, _unset)
          ? this.statusMessage
          : statusMessage as String?,
      errorMessage: identical(errorMessage, _unset)
          ? this.errorMessage
          : errorMessage as String?,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ProblemSetupState &&
          other.problem == problem &&
          other.version == version &&
          other.localValidation == localValidation &&
          other.serverValidation == serverValidation &&
          other.serverValidatedVersion == serverValidatedVersion &&
          other.isValidatingServer == isValidatingServer &&
          other.statusMessage == statusMessage &&
          other.errorMessage == errorMessage;

  @override
  int get hashCode => Object.hash(
    problem,
    version,
    localValidation,
    serverValidation,
    serverValidatedVersion,
    isValidatingServer,
    statusMessage,
    errorMessage,
  );
}
