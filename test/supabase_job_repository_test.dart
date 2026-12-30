import 'package:drift/native.dart';
import 'package:fieldops_flutter/data/app_database.dart';
import 'package:fieldops_flutter/data/job_repository.dart';
import 'package:fieldops_flutter/data/job_evidence.dart';
import 'package:fieldops_flutter/data/job_sync_api.dart';
import 'package:fieldops_flutter/data/supabase_job_repository.dart';
import 'package:fieldops_flutter/models/job.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  test('retries failed evidence uploads using the same evidence ID', () async {
    final database = AppDatabase(NativeDatabase.memory());
    addTearDown(database.close);
    final evidenceApi = _FakeEvidenceSyncApi()
      ..error = Exception('Temporary upload failure');
    final repository = SupabaseJobRepository(
      SupabaseClient('http://localhost:54321', 'test-key'),
      database: database,
      syncApi: _FakeJobSyncApi(),
      evidenceSyncApi: evidenceApi,
      ownerUserIdResolver: () => 'user-1',
    );
    final job = _job();
    await repository.saveJobs([job]);
    final note = await repository.addNoteEvidence(job.id, 'Replaced filter');

    await repository.synchronizeEvidence();
    final failed = (await repository.evidenceForJob(job.id)).single;
    expect(failed.status, EvidenceSyncStatus.failed);
    expect(failed.lastError, contains('Temporary upload failure'));

    evidenceApi.error = null;
    await repository.synchronizeEvidence();
    final uploaded = (await repository.evidenceForJob(job.id)).single;

    expect(evidenceApi.ids, [note.id, note.id]);
    expect(uploaded.status, EvidenceSyncStatus.uploaded);
    expect(uploaded.lastError, isNull);
    expect(await repository.pendingEvidence(), isEmpty);
  });

  test(
    'retains failed operations and retries with the same operation id',
    () async {
      final database = AppDatabase(NativeDatabase.memory());
      addTearDown(database.close);
      final api = _FakeJobSyncApi();
      final repository = SupabaseJobRepository(
        SupabaseClient('http://localhost:54321', 'test-key'),
        database: database,
        syncApi: api,
        ownerUserIdResolver: () => 'user-1',
      );
      final job = _job();
      await repository.saveJobs([job.start()]);
      api.applyError = Exception('Temporary network failure');

      final failedSummary = await repository.synchronize();
      expect(failedSummary.errorMessage, isNotNull);
      expect(failedSummary.pendingCount, 1);
      final failedOperation = (await LocalJobRepository(
        database: database,
        ownerUserId: 'user-1',
      ).pendingOperations()).single;
      expect(failedOperation.attempts, 1);

      api.applyError = null;
      api.result = const SyncApplyResult.applied(2);
      final summary = await repository.synchronize();
      final syncedJob = (await repository.loadJobs()).single;

      expect(api.appliedOperationIds, [failedOperation.id, failedOperation.id]);
      expect(summary.pendingCount, 0);
      expect(syncedJob.hasPendingChanges, isFalse);
      expect(syncedJob.remoteRevision, 2);
    },
  );

  test(
    'marks revision conflicts and does not retry them automatically',
    () async {
      final database = AppDatabase(NativeDatabase.memory());
      addTearDown(database.close);
      final api = _FakeJobSyncApi()
        ..result = SyncApplyResult.conflict(
          4,
          _job().copyWith(remoteRevision: 4),
        );
      final repository = SupabaseJobRepository(
        SupabaseClient('http://localhost:54321', 'test-key'),
        database: database,
        syncApi: api,
        ownerUserIdResolver: () => 'user-1',
      );
      await repository.saveJobs([_job().start()]);

      final summary = await repository.synchronize();
      final operations = await LocalJobRepository(
        database: database,
        ownerUserId: 'user-1',
      ).conflictedOperations();
      final secondSummary = await repository.synchronize();

      expect(summary.conflictCount, 1);
      expect(operations, hasLength(1));
      expect(operations.single.lastError, contains('"remoteRevision":4'));
      expect(secondSummary.conflictCount, 1);
      expect(api.appliedOperationIds, hasLength(1));
      expect((await repository.loadJobs()).single.status, JobStatus.inProgress);

      await repository.resolveConflict('sync-job', keepLocal: true);
      final retriedOperation = (await LocalJobRepository(
        database: database,
        ownerUserId: 'user-1',
      ).pendingOperations()).single;
      expect(retriedOperation.id, isNot(api.appliedOperationIds.single));
      expect(retriedOperation.baseRevision, 4);
      api.result = const SyncApplyResult.applied(5);

      final resolvedSummary = await repository.synchronize();
      final resolvedJob = (await repository.loadJobs()).single;
      expect(resolvedSummary.conflictCount, 0);
      expect(resolvedSummary.pendingCount, 0);
      expect(resolvedJob.status, JobStatus.inProgress);
      expect(resolvedJob.remoteRevision, 5);
    },
  );

  test(
    'can discard local conflicting edits in favor of the server version',
    () async {
      final database = AppDatabase(NativeDatabase.memory());
      addTearDown(database.close);
      final serverJob = _job()
          .copyWith(status: JobStatus.inProgress, remoteRevision: 3)
          .toggleChecklistItem('safety');
      final api = _FakeJobSyncApi()
        ..result = SyncApplyResult.conflict(3, serverJob);
      final repository = SupabaseJobRepository(
        SupabaseClient('http://localhost:54321', 'test-key'),
        database: database,
        syncApi: api,
        ownerUserIdResolver: () => 'user-1',
      );
      await repository.saveJobs([_job().start()]);
      await repository.synchronize();

      await repository.resolveConflict('sync-job', keepLocal: false);

      final job = (await repository.loadJobs()).single;
      expect(job.status, JobStatus.inProgress);
      expect(job.remoteRevision, 3);
      expect(job.hasPendingChanges, isFalse);
      expect(job.checklist.single.isCompleted, isTrue);
      expect(
        await LocalJobRepository(
          database: database,
          ownerUserId: 'user-1',
        ).conflictedOperations(),
        isEmpty,
      );
    },
  );
}

class _FakeJobSyncApi implements JobSyncApi {
  List<Job> remoteJobs = const [];
  SyncApplyResult result = const SyncApplyResult.applied(2);
  Object? applyError;
  final List<String> appliedOperationIds = [];

  @override
  Future<List<Job>> fetchAssignedJobs() async => remoteJobs;

  @override
  Future<SyncApplyResult> apply(QueuedJobOperation operation) async {
    appliedOperationIds.add(operation.id);
    if (applyError case final error?) throw error;
    return result;
  }
}

class _FakeEvidenceSyncApi implements JobEvidenceSyncApi {
  Object? error;
  final List<String> ids = [];

  @override
  Future<String?> sync(JobEvidence evidence) async {
    ids.add(evidence.id);
    if (error case final caught?) throw caught;
    return evidence.kind == EvidenceKind.photo
        ? '${evidence.ownerUserId}/${evidence.id}.jpg'
        : null;
  }
}

Job _job() => Job(
  id: 'sync-job',
  code: 'FO-1000',
  customerName: 'Sync Customer',
  serviceType: 'Inspection',
  address: '10 Sync Street',
  scheduledAt: DateTime(2026, 12, 30),
  status: JobStatus.scheduled,
  checklist: const [ChecklistItem(id: 'safety', title: 'Safety check')],
);
