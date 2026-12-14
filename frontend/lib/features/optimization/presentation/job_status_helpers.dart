import '../../../core/widgets/status_badge.dart';
import '../models/optimization_models.dart';

({String label, StatusTone tone}) jobStatusBadgeMeta(JobStatus? status) {
  return switch (status) {
    null => (label: 'Ready', tone: StatusTone.neutral),
    JobStatus.queued => (label: 'Queued', tone: StatusTone.primary),
    JobStatus.running => (label: 'Running', tone: StatusTone.accent),
    JobStatus.cancelling => (label: 'Cancelling', tone: StatusTone.warning),
    JobStatus.completed => (label: 'Completed', tone: StatusTone.success),
    JobStatus.cancelled => (label: 'Cancelled', tone: StatusTone.warning),
    JobStatus.failed => (label: 'Failed', tone: StatusTone.error),
  };
}

String optimizationModeLabel(OptimizationMode mode) {
  return switch (mode) {
    OptimizationMode.ga => 'GA',
    OptimizationMode.ma => 'MA',
    OptimizationMode.compare => 'GA vs MA',
  };
}
