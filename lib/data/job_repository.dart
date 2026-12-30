import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../models/job.dart';
import 'app_database.dart';

abstract interface class JobRepository {
  Future<List<Job>> loadJobs();
  Future<void> saveJobs(List<Job> jobs);
}

abstract interface class SyncingJobRepository implements JobRepository {
  Future<SyncSummary> synchronize();
  Future<void> resolveConflict(String jobId, {required bool keepLocal});
}

class SyncSummary {
  const SyncSummary({
    required this.pendingCount,
    required this.conflictCount,
    this.conflicts = const [],
    this.errorMessage,
  });

  final int pendingCount;
  final int conflictCount;
  final List<SyncConflict> conflicts;
  final String? errorMessage;
}

class SyncConflict {
  const SyncConflict({required this.localJob, required this.remoteJob});

  final Job localJob;
  final Job remoteJob;
}

class QueuedJobOperation {
  const QueuedJobOperation({
    required this.id,
    required this.ownerUserId,
    required this.jobId,
    required this.payload,
    required this.baseRevision,
    required this.createdAt,
    required this.attempts,
    required this.state,
    this.lastError,
  });

  final String id;
  final String ownerUserId;
  final String jobId;
  final String payload;
  final int baseRevision;
  final DateTime createdAt;
  final int attempts;
  final String state;
  final String? lastError;

  Job get job => Job.fromJson(jsonDecode(payload) as Map<String, dynamic>);
}

class LocalJobRepository implements JobRepository {
  LocalJobRepository({
    AppDatabase? database,
    String ownerUserId = 'demo',
    String Function()? ownerUserIdResolver,
  }) : _database = database ?? AppDatabase(),
       _ownerUserIdResolver = ownerUserIdResolver ?? (() => ownerUserId);

  final AppDatabase _database;
  final String Function() _ownerUserIdResolver;
  static const _uuid = Uuid();

  String get ownerUserId => _ownerUserIdResolver();

  @override
  Future<List<Job>> loadJobs() async {
    final records =
        await (_database.select(_database.jobs)
              ..where((job) => job.ownerUserId.equals(ownerUserId))
              ..orderBy([(job) => OrderingTerm.asc(job.scheduledAt)]))
            .get();
    if (records.isEmpty) {
      if (ownerUserId != 'demo') return const [];
      final jobs = _demoJobs();
      await saveJobs(jobs);
      return jobs;
    }

    final jobIds = records.map((record) => record.id).toList();
    final checklistRecords =
        await (_database.select(_database.checklistItems)
              ..where((item) => item.jobId.isIn(jobIds))
              ..orderBy([
                (item) => OrderingTerm.asc(item.jobId),
                (item) => OrderingTerm.asc(item.sortOrder),
              ]))
            .get();
    final checklistByJob = <String, List<ChecklistItem>>{};
    for (final item in checklistRecords) {
      checklistByJob
          .putIfAbsent(item.jobId, () => [])
          .add(
            ChecklistItem(
              id: item.id,
              title: item.title,
              isRequired: item.isRequired,
              isCompleted: item.isCompleted,
            ),
          );
    }

    return records
        .map(
          (record) => Job(
            id: record.id,
            code: record.code,
            customerName: record.customerName,
            serviceType: record.serviceType,
            address: record.address,
            scheduledAt: record.scheduledAt,
            durationMinutes: record.durationMinutes,
            status: JobStatus.values.byName(record.status),
            customerNote: record.customerNote,
            hasPendingChanges: record.hasPendingChanges,
            remoteRevision: record.remoteRevision,
            checklist: List.unmodifiable(
              checklistByJob[record.id] ?? const <ChecklistItem>[],
            ),
          ),
        )
        .toList();
  }

  @override
  Future<void> saveJobs(List<Job> jobs) async {
    final updatedAt = DateTime.now();
    await _database.transaction(() async {
      for (final job in jobs) {
        await _saveJob(job, updatedAt);
      }
    });
  }

  Future<List<QueuedJobOperation>> pendingOperations() =>
      _loadOperations(state: 'pending');

  Future<List<QueuedJobOperation>> conflictedOperations() =>
      _loadOperations(state: 'conflict');

  Future<void> recordSyncFailure(String operationId, String message) async {
    final operation = await (_database.select(
      _database.syncOperations,
    )..where((row) => row.id.equals(operationId))).getSingle();
    await (_database.update(
      _database.syncOperations,
    )..where((row) => row.id.equals(operationId))).write(
      SyncOperationsCompanion(
        attempts: Value(operation.attempts + 1),
        lastError: Value(message),
      ),
    );
  }

  Future<void> recordSyncConflict(
    String operationId,
    String serverPayload,
  ) async {
    await (_database.update(
      _database.syncOperations,
    )..where((row) => row.id.equals(operationId))).write(
      SyncOperationsCompanion(
        state: const Value('conflict'),
        lastError: Value(serverPayload),
      ),
    );
  }

  Future<void> completeOperation(
    QueuedJobOperation operation,
    int remoteRevision,
  ) async {
    await _database.transaction(() async {
      await (_database.update(_database.jobs)..where(
            (job) =>
                job.id.equals(operation.jobId) &
                job.ownerUserId.equals(ownerUserId),
          ))
          .write(
            JobsCompanion(
              hasPendingChanges: const Value(false),
              remoteRevision: Value(remoteRevision),
            ),
          );
      await (_database.delete(
        _database.syncOperations,
      )..where((row) => row.id.equals(operation.id))).go();
    });
  }

  Future<void> resolveConflict(String jobId, {required bool keepLocal}) async {
    final operation = (await conflictedOperations()).singleWhere(
      (row) => row.jobId == jobId,
    );
    if (operation.lastError == null || operation.lastError!.isEmpty) {
      throw StateError('The server version for this conflict is unavailable.');
    }
    final remoteJob = Job.fromJson(
      jsonDecode(operation.lastError!) as Map<String, dynamic>,
    );
    await _database.transaction(() async {
      if (keepLocal) {
        final localJob = operation.job.copyWith(
          remoteRevision: remoteJob.remoteRevision,
          hasPendingChanges: true,
        );
        await (_database.update(_database.jobs)..where(
              (row) =>
                  row.id.equals(jobId) & row.ownerUserId.equals(ownerUserId),
            ))
            .write(
              JobsCompanion(remoteRevision: Value(remoteJob.remoteRevision)),
            );
        await (_database.update(
          _database.syncOperations,
        )..where((row) => row.id.equals(operation.id))).write(
          SyncOperationsCompanion(
            id: Value(_uuid.v4()),
            payload: Value(jsonEncode(localJob.toJson())),
            baseRevision: Value(remoteJob.remoteRevision),
            state: const Value('pending'),
            lastError: const Value(null),
          ),
        );
      } else {
        await _saveJob(
          remoteJob.copyWith(hasPendingChanges: false),
          DateTime.now(),
        );
        await (_database.delete(
          _database.syncOperations,
        )..where((row) => row.id.equals(operation.id))).go();
      }
    });
  }

  Future<void> mergeRemoteJobs(List<Job> remoteJobs) async {
    await _database.transaction(() async {
      for (final job in remoteJobs) {
        final local =
            await (_database.select(_database.jobs)..where(
                  (row) =>
                      row.id.equals(job.id) &
                      row.ownerUserId.equals(ownerUserId),
                ))
                .getSingleOrNull();
        if (local?.hasPendingChanges ?? false) continue;
        await _saveJob(job.copyWith(hasPendingChanges: false), DateTime.now());
      }
    });
  }

  Future<void> _saveJob(Job job, DateTime updatedAt) async {
    final currentOwner = await (_database.select(
      _database.jobs,
    )..where((row) => row.id.equals(job.id))).getSingleOrNull();
    if (currentOwner != null && currentOwner.ownerUserId != ownerUserId) {
      throw StateError('This job is cached for a different account.');
    }
    await _database
        .into(_database.jobs)
        .insertOnConflictUpdate(
          JobsCompanion.insert(
            id: job.id,
            code: job.code,
            customerName: job.customerName,
            serviceType: job.serviceType,
            address: job.address,
            scheduledAt: job.scheduledAt,
            durationMinutes: job.durationMinutes,
            status: job.status.name,
            customerNote: Value(job.customerNote),
            hasPendingChanges: Value(job.hasPendingChanges),
            localUpdatedAt: Value(updatedAt),
            ownerUserId: Value(ownerUserId),
            remoteRevision: Value(job.remoteRevision),
          ),
        );
    await (_database.delete(
      _database.checklistItems,
    )..where((item) => item.jobId.equals(job.id))).go();
    await _database.batch((batch) {
      batch.insertAll(_database.checklistItems, [
        for (var index = 0; index < job.checklist.length; index++)
          ChecklistItemsCompanion.insert(
            id: job.checklist[index].id,
            jobId: job.id,
            title: job.checklist[index].title,
            isRequired: Value(job.checklist[index].isRequired),
            isCompleted: Value(job.checklist[index].isCompleted),
            sortOrder: Value(index),
          ),
      ]);
    });
    if (ownerUserId != 'demo' && job.hasPendingChanges) {
      await _queueOperation(job, updatedAt);
    }
  }

  Future<List<QueuedJobOperation>> _loadOperations({
    required String state,
  }) async {
    final rows =
        await (_database.select(_database.syncOperations)
              ..where(
                (row) =>
                    row.ownerUserId.equals(ownerUserId) &
                    row.state.equals(state),
              )
              ..orderBy([(row) => OrderingTerm.asc(row.createdAt)]))
            .get();
    return rows
        .map(
          (row) => QueuedJobOperation(
            id: row.id,
            ownerUserId: row.ownerUserId,
            jobId: row.jobId,
            payload: row.payload,
            baseRevision: row.baseRevision,
            createdAt: row.createdAt,
            attempts: row.attempts,
            state: row.state,
            lastError: row.lastError,
          ),
        )
        .toList();
  }

  Future<void> _queueOperation(Job job, DateTime createdAt) async {
    final existing =
        await (_database.select(_database.syncOperations)..where(
              (row) =>
                  row.ownerUserId.equals(ownerUserId) &
                  row.jobId.equals(job.id),
            ))
            .getSingleOrNull();
    if (existing == null) {
      await _database
          .into(_database.syncOperations)
          .insert(
            SyncOperationsCompanion.insert(
              id: _uuid.v4(),
              ownerUserId: ownerUserId,
              jobId: job.id,
              payload: jsonEncode(job.toJson()),
              baseRevision: job.remoteRevision,
              createdAt: createdAt,
            ),
          );
      return;
    }

    await (_database.update(
      _database.syncOperations,
    )..where((row) => row.id.equals(existing.id))).write(
      SyncOperationsCompanion(
        payload: Value(jsonEncode(job.toJson())),
        state: const Value('pending'),
        lastError: const Value(null),
      ),
    );
  }

  List<Job> _demoJobs() {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    return [
      Job(
        id: 'job-1042',
        code: 'FO-1042',
        customerName: 'Northstar Dental',
        serviceType: 'Equipment inspection',
        address: '24 Market Street, Downtown',
        scheduledAt: today.add(const Duration(hours: 9)),
        durationMinutes: 75,
        status: JobStatus.scheduled,
        customerNote: 'Use the side entrance beside the pharmacy.',
        checklist: const [
          ChecklistItem(id: 'safety', title: 'Complete safety check'),
          ChecklistItem(id: 'inspect', title: 'Inspect equipment'),
          ChecklistItem(id: 'report', title: 'Share findings with customer'),
        ],
      ),
      Job(
        id: 'job-1048',
        code: 'FO-1048',
        customerName: 'Pine & Co. Workspace',
        serviceType: 'Network installation',
        address: '8 Riverside Avenue, West End',
        scheduledAt: today.add(const Duration(hours: 11, minutes: 30)),
        durationMinutes: 90,
        status: JobStatus.inProgress,
        checklist: const [
          ChecklistItem(
            id: 'safety',
            title: 'Complete safety check',
            isCompleted: true,
          ),
          ChecklistItem(id: 'install', title: 'Install network equipment'),
          ChecklistItem(id: 'test', title: 'Test customer connection'),
        ],
      ),
      Job(
        id: 'job-1051',
        code: 'FO-1051',
        customerName: 'Oakline Coffee',
        serviceType: 'Preventive maintenance',
        address: '51 Garden Road, Old Town',
        scheduledAt: today.add(const Duration(hours: 14, minutes: 15)),
        durationMinutes: 60,
        status: JobStatus.scheduled,
        checklist: const [
          ChecklistItem(id: 'clean', title: 'Clean service components'),
          ChecklistItem(id: 'test', title: 'Run performance test'),
        ],
      ),
    ];
  }
}
