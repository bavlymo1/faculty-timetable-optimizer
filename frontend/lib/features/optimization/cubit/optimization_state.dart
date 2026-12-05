import 'package:flutter/foundation.dart';

import '../../problem_setup/models/problem_models.dart';
import '../models/optimization_models.dart';

const Object _unset = Object();

@immutable
class OptimizationState {
  const OptimizationState({
    this.mode = OptimizationMode.ma,
    this.config = const OptimizationConfig(),
    this.configErrors = const <ValidationIssue>[],
    this.isSubmitting = false,
    this.isCancelling = false,
    this.activeJobId,
    this.activeStatus,
    this.currentJob,
    this.submittedProblemVersion,
    this.submissionError,
    this.transientPollWarning,
    this.consecutivePollFailures = 0,
    this.historyPage,
    this.isLoadingHistory = false,
    this.historyError,
  });

  final OptimizationMode mode;
  final OptimizationConfig config;
  final List<ValidationIssue> configErrors;
  final bool isSubmitting;
  final bool isCancelling;
  final String? activeJobId;
  final JobStatus? activeStatus;
  final Job? currentJob;
  final int? submittedProblemVersion;
  final String? submissionError;
  final String? transientPollWarning;
  final int consecutivePollFailures;
  final JobList? historyPage;
  final bool isLoadingHistory;
  final String? historyError;

  bool get hasActiveJob => activeStatus?.isActive ?? false;

  bool get isConfigValid => configErrors.isEmpty;

  bool get hasResults =>
      (currentJob?.results.ga != null) || (currentJob?.results.ma != null);

  OptimizationState copyWith({
    OptimizationMode? mode,
    OptimizationConfig? config,
    List<ValidationIssue>? configErrors,
    bool? isSubmitting,
    bool? isCancelling,
    Object? activeJobId = _unset,
    Object? activeStatus = _unset,
    Object? currentJob = _unset,
    Object? submittedProblemVersion = _unset,
    Object? submissionError = _unset,
    Object? transientPollWarning = _unset,
    int? consecutivePollFailures,
    Object? historyPage = _unset,
    bool? isLoadingHistory,
    Object? historyError = _unset,
  }) {
    return OptimizationState(
      mode: mode ?? this.mode,
      config: config ?? this.config,
      configErrors: configErrors ?? this.configErrors,
      isSubmitting: isSubmitting ?? this.isSubmitting,
      isCancelling: isCancelling ?? this.isCancelling,
      activeJobId: identical(activeJobId, _unset)
          ? this.activeJobId
          : activeJobId as String?,
      activeStatus: identical(activeStatus, _unset)
          ? this.activeStatus
          : activeStatus as JobStatus?,
      currentJob: identical(currentJob, _unset)
          ? this.currentJob
          : currentJob as Job?,
      submittedProblemVersion: identical(submittedProblemVersion, _unset)
          ? this.submittedProblemVersion
          : submittedProblemVersion as int?,
      submissionError: identical(submissionError, _unset)
          ? this.submissionError
          : submissionError as String?,
      transientPollWarning: identical(transientPollWarning, _unset)
          ? this.transientPollWarning
          : transientPollWarning as String?,
      consecutivePollFailures:
          consecutivePollFailures ?? this.consecutivePollFailures,
      historyPage: identical(historyPage, _unset)
          ? this.historyPage
          : historyPage as JobList?,
      isLoadingHistory: isLoadingHistory ?? this.isLoadingHistory,
      historyError: identical(historyError, _unset)
          ? this.historyError
          : historyError as String?,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is OptimizationState &&
          other.mode == mode &&
          other.config == config &&
          listEquals(other.configErrors, configErrors) &&
          other.isSubmitting == isSubmitting &&
          other.isCancelling == isCancelling &&
          other.activeJobId == activeJobId &&
          other.activeStatus == activeStatus &&
          other.currentJob == currentJob &&
          other.submittedProblemVersion == submittedProblemVersion &&
          other.submissionError == submissionError &&
          other.transientPollWarning == transientPollWarning &&
          other.consecutivePollFailures == consecutivePollFailures &&
          other.historyPage == historyPage &&
          other.isLoadingHistory == isLoadingHistory &&
          other.historyError == historyError;

  @override
  int get hashCode => Object.hash(
    mode,
    config,
    Object.hashAll(configErrors),
    isSubmitting,
    isCancelling,
    activeJobId,
    activeStatus,
    currentJob,
    submittedProblemVersion,
    submissionError,
    transientPollWarning,
    consecutivePollFailures,
    historyPage,
    isLoadingHistory,
    historyError,
  );
}
