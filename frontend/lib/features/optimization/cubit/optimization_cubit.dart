import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/network/api_client.dart';
import '../../problem_setup/models/problem_models.dart';
import '../models/optimization_models.dart';
import 'optimization_state.dart';

class OptimizationCubit extends Cubit<OptimizationState> {
  OptimizationCubit({
    required ApiClient apiClient,
    Duration pollInterval = const Duration(milliseconds: 400),
  }) : _apiClient = apiClient,
       _pollInterval = pollInterval,
       super(const OptimizationState());

  final ApiClient _apiClient;
  final Duration _pollInterval;

  Timer? _pollTimer;
  int _pollSessionToken = 0;
  bool _pollInFlight = false;

  void setMode(OptimizationMode mode) {
    final errors = ConfigValidator.validate(state.config, mode: mode);
    emit(state.copyWith(mode: mode, configErrors: errors));
  }

  void updateConfig(OptimizationConfig config) {
    final errors = ConfigValidator.validate(config, mode: state.mode);
    emit(state.copyWith(config: config, configErrors: errors));
  }

  void resetDefaults() {
    const defaults = OptimizationConfig();
    final errors = ConfigValidator.validate(defaults, mode: state.mode);
    emit(state.copyWith(config: defaults, configErrors: errors));
  }

  Future<bool> startRun({
    required Problem problemSnapshot,
    required int problemVersion,
    required bool isProblemValid,
  }) async {
    final errors = ConfigValidator.validate(state.config, mode: state.mode);
    if (errors != state.configErrors) {
      emit(state.copyWith(configErrors: errors));
    }

    if (!isProblemValid ||
        errors.isNotEmpty ||
        state.isSubmitting ||
        (state.activeStatus?.isActive ?? false)) {
      return false;
    }

    _cancelPollTimer();
    _pollSessionToken++;

    emit(
      state.copyWith(
        isSubmitting: true,
        isCancelling: false,
        submissionError: null,
        transientPollWarning: null,
        consecutivePollFailures: 0,
      ),
    );

    try {
      final JobAccepted accepted;
      if (state.mode == OptimizationMode.compare) {
        accepted = await _apiClient.startComparison(
          problem: problemSnapshot,
          config: state.config,
        );
      } else {
        final algorithm = state.mode == OptimizationMode.ga
            ? AlgorithmType.ga
            : AlgorithmType.ma;
        accepted = await _apiClient.startOptimization(
          algorithm: algorithm,
          problem: problemSnapshot,
          config: state.config,
        );
      }

      if (isClosed) return false;

      final token = ++_pollSessionToken;
      emit(
        state.copyWith(
          isSubmitting: false,
          isCancelling: false,
          activeJobId: accepted.jobId,
          activeStatus: JobStatus.queued,
          currentJob: null,
          submittedProblemVersion: problemVersion,
          submissionError: null,
          transientPollWarning: null,
          consecutivePollFailures: 0,
        ),
      );
      _schedulePoll(token, accepted.jobId, _pollInterval);
      return true;
    } on ApiException catch (e) {
      if (isClosed) return false;
      emit(state.copyWith(isSubmitting: false, submissionError: e.message));
      if (e.statusCode == 409) {
        await loadHistory();
      }
      return false;
    } catch (e) {
      if (isClosed) return false;
      emit(state.copyWith(isSubmitting: false, submissionError: e.toString()));
      return false;
    }
  }

  Future<void> cancelActiveJob() async {
    final jobId = state.activeJobId;
    if (jobId == null || !(state.activeStatus?.isActive ?? false)) {
      return;
    }

    emit(
      state.copyWith(isCancelling: true, activeStatus: JobStatus.cancelling),
    );

    try {
      final res = await _apiClient.cancelJob(jobId);
      if (isClosed || state.activeJobId != jobId) return;

      if (res.status == JobStatus.cancelled || res.status.isTerminal) {
        _cancelPollTimer();
        final token = ++_pollSessionToken;
        try {
          final finalJob = await _apiClient.getJob(jobId);
          if (isClosed || token != _pollSessionToken) return;
          emit(
            state.copyWith(
              isCancelling: false,
              activeStatus: finalJob.status,
              currentJob: finalJob,
              transientPollWarning: null,
              consecutivePollFailures: 0,
            ),
          );
        } on ApiException catch (e) {
          if (isClosed || token != _pollSessionToken) return;
          emit(
            state.copyWith(
              isCancelling: false,
              activeStatus: res.status,
              transientPollWarning: e.message,
            ),
          );
        }
        return;
      }

      if (res.status == JobStatus.cancelling &&
          _pollTimer == null &&
          !_pollInFlight) {
        _schedulePoll(_pollSessionToken, jobId, _pollInterval);
      }
    } on ApiException catch (e) {
      if (isClosed || state.activeJobId != jobId) return;
      if (e.statusCode == 409) {
        _cancelPollTimer();
        final token = ++_pollSessionToken;
        await _pollOnce(token, jobId);
      } else {
        emit(
          state.copyWith(
            isCancelling: false,
            activeStatus: state.currentJob?.status ?? state.activeStatus,
            transientPollWarning: e.message,
          ),
        );
      }
    } catch (e) {
      if (isClosed || state.activeJobId != jobId) return;
      emit(
        state.copyWith(
          isCancelling: false,
          activeStatus: state.currentJob?.status ?? state.activeStatus,
          transientPollWarning: e.toString(),
        ),
      );
    }
  }

  Future<void> loadHistory({int limit = 20, int offset = 0}) async {
    emit(state.copyWith(isLoadingHistory: true, historyError: null));

    try {
      final page = await _apiClient.listJobs(limit: limit, offset: offset);
      if (isClosed) return;
      emit(
        state.copyWith(
          isLoadingHistory: false,
          historyPage: page,
          historyError: null,
        ),
      );
    } on ApiException catch (e) {
      if (isClosed) return;
      emit(state.copyWith(isLoadingHistory: false, historyError: e.message));
    } catch (e) {
      if (isClosed) return;
      emit(state.copyWith(isLoadingHistory: false, historyError: e.toString()));
    }
  }

  Future<void> openJob(String jobId) async {
    _cancelPollTimer();
    final token = ++_pollSessionToken;

    emit(
      state.copyWith(
        submissionError: null,
        transientPollWarning: null,
        consecutivePollFailures: 0,
      ),
    );

    try {
      final job = await _apiClient.getJob(jobId);
      if (isClosed || token != _pollSessionToken) return;

      emit(
        state.copyWith(
          activeJobId: job.jobId,
          activeStatus: job.status,
          currentJob: job,
          submittedProblemVersion: null,
          isCancelling: job.status == JobStatus.cancelling,
          submissionError: null,
          transientPollWarning: null,
          consecutivePollFailures: 0,
        ),
      );

      if (job.status.isActive) {
        _schedulePoll(token, job.jobId, _pollInterval);
      }
    } on ApiException catch (e) {
      if (isClosed || token != _pollSessionToken) return;
      emit(state.copyWith(submissionError: e.message));
    } catch (e) {
      if (isClosed || token != _pollSessionToken) return;
      emit(state.copyWith(submissionError: e.toString()));
    }
  }

  void _schedulePoll(int token, String jobId, Duration delay) {
    _cancelPollTimer();
    if (isClosed || token != _pollSessionToken) return;
    _pollTimer = Timer(delay, () => _pollOnce(token, jobId));
  }

  void _cancelPollTimer() {
    _pollTimer?.cancel();
    _pollTimer = null;
  }

  Future<void> _pollOnce(int token, String jobId) async {
    _pollTimer = null;
    if (isClosed || token != _pollSessionToken) return;

    _pollInFlight = true;
    try {
      final job = await _apiClient.getJob(jobId);
      if (isClosed || token != _pollSessionToken) return;

      final bool preserveCancelling =
          state.activeJobId == jobId &&
          state.activeStatus == JobStatus.cancelling &&
          (job.status == JobStatus.queued || job.status == JobStatus.running);
      final JobStatus effectiveStatus = preserveCancelling
          ? JobStatus.cancelling
          : job.status;

      final JobProgress? currentProgress = state.activeJobId == jobId
          ? state.currentJob?.progress
          : null;
      final JobProgress? incomingProgress = job.progress;
      final bool isOlderProgress =
          currentProgress != null &&
          incomingProgress != null &&
          currentProgress.algorithm == incomingProgress.algorithm &&
          incomingProgress.fitnessEvaluations <
              currentProgress.fitnessEvaluations;
      final JobProgress? effectiveProgress = isOlderProgress
          ? currentProgress
          : incomingProgress;

      final Job effectiveJob =
          (effectiveStatus != job.status ||
              !identical(effectiveProgress, job.progress))
          ? Job(
              jobId: job.jobId,
              algorithm: job.algorithm,
              status: effectiveStatus,
              createdAt: job.createdAt,
              startedAt: job.startedAt,
              finishedAt: job.finishedAt,
              problem: job.problem,
              config: job.config,
              progress: effectiveProgress,
              results: job.results,
              error: job.error,
            )
          : job;

      emit(
        state.copyWith(
          activeJobId: effectiveJob.jobId,
          activeStatus: effectiveStatus,
          currentJob: effectiveJob,
          isCancelling: effectiveStatus == JobStatus.cancelling,
          transientPollWarning: null,
          consecutivePollFailures: 0,
        ),
      );

      if (job.status.isTerminal) {
        _cancelPollTimer();
        return;
      }

      _schedulePoll(token, jobId, _pollInterval);
    } on ApiException catch (e) {
      if (isClosed || token != _pollSessionToken) return;

      if (e.statusCode == 404) {
        _cancelPollTimer();
        _pollSessionToken++;
        emit(
          state.copyWith(
            isCancelling: false,
            activeStatus: null,
            submissionError: e.message,
            transientPollWarning: null,
          ),
        );
        return;
      }

      final failures = state.consecutivePollFailures + 1;
      final baseMs = _pollInterval.inMilliseconds > 0
          ? _pollInterval.inMilliseconds
          : 400;
      final shift = (failures - 1).clamp(0, 10);
      final backoffMs = math.min(baseMs * (1 << shift), math.max(baseMs, 3200));

      emit(
        state.copyWith(
          consecutivePollFailures: failures,
          transientPollWarning: e.message,
        ),
      );
      _schedulePoll(token, jobId, Duration(milliseconds: backoffMs));
    } catch (e) {
      if (isClosed || token != _pollSessionToken) return;

      final failures = state.consecutivePollFailures + 1;
      final baseMs = _pollInterval.inMilliseconds > 0
          ? _pollInterval.inMilliseconds
          : 400;
      final shift = (failures - 1).clamp(0, 10);
      final backoffMs = math.min(baseMs * (1 << shift), math.max(baseMs, 3200));

      emit(
        state.copyWith(
          consecutivePollFailures: failures,
          transientPollWarning: e.toString(),
        ),
      );
      _schedulePoll(token, jobId, Duration(milliseconds: backoffMs));
    } finally {
      _pollInFlight = false;
    }
  }

  @override
  Future<void> close() {
    _cancelPollTimer();
    _pollSessionToken++;
    return super.close();
  }
}
