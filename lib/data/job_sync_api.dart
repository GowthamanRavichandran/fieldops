import '../models/job.dart';
import 'job_repository.dart';

class SyncApplyResult {
  const SyncApplyResult.applied(this.revision)
    : isConflict = false,
      serverSnapshot = null;

  const SyncApplyResult.conflict(this.revision, this.serverSnapshot)
    : isConflict = true;

  final bool isConflict;
  final int revision;
  final Job? serverSnapshot;
}

abstract interface class JobSyncApi {
  Future<List<Job>> fetchAssignedJobs();

  Future<SyncApplyResult> apply(QueuedJobOperation operation);
}
