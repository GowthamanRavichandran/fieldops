import 'dart:convert';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/job.dart';
import 'app_database.dart';
import 'job_repository.dart';
import 'job_sync_api.dart';
import 'supabase_job_mapper.dart';

class SupabaseJobRepository implements SyncingJobRepository {
  SupabaseJobRepository(
    SupabaseClient client, {
    AppDatabase? database,
    JobSyncApi? syncApi,
    String Function()? ownerUserIdResolver,
  }) : _localRepository = LocalJobRepository(
         database: database,
         ownerUserIdResolver:
             ownerUserIdResolver ??
             () {
               final user = client.auth.currentUser;
               if (user == null) {
                 throw StateError('Sign in before syncing assigned jobs.');
               }
               return user.id;
             },
       ),
       _syncApi = syncApi ?? _SupabaseJobSyncApi(client);

  final LocalJobRepository _localRepository;
  final JobSyncApi _syncApi;

  @override
  Future<List<Job>> loadJobs() => _localRepository.loadJobs();

  @override
  Future<void> saveJobs(List<Job> jobs) => _localRepository.saveJobs(jobs);

  @override
  Future<void> resolveConflict(String jobId, {required bool keepLocal}) =>
      _localRepository.resolveConflict(jobId, keepLocal: keepLocal);

  @override
  Future<SyncSummary> synchronize() async {
    late final List<Job> remoteJobs;
    try {
      remoteJobs = await _syncApi.fetchAssignedJobs();
    } on Exception {
      return _buildSyncSummary(
        errorMessage:
            'Could not reach the server. Your local work is preserved.',
      );
    }
    await _localRepository.mergeRemoteJobs(remoteJobs);

    for (final operation in await _localRepository.pendingOperations()) {
      try {
        final result = await _syncApi.apply(operation);
        if (result.isConflict) {
          final snapshot = result.serverSnapshot;
          await _localRepository.recordSyncConflict(
            operation.id,
            snapshot == null ? '' : jsonEncode(snapshot.toJson()),
          );
        } else {
          await _localRepository.completeOperation(operation, result.revision);
        }
      } on Exception catch (error) {
        await _localRepository.recordSyncFailure(
          operation.id,
          error.toString(),
        );
        return _buildSyncSummary(
          errorMessage:
              'Some changes could not sync. They remain queued for retry.',
        );
      }
    }

    return _buildSyncSummary();
  }

  Future<SyncSummary> _buildSyncSummary({String? errorMessage}) async {
    final conflicts = await _localRepository.conflictedOperations();
    return SyncSummary(
      pendingCount: (await _localRepository.pendingOperations()).length,
      conflictCount: conflicts.length,
      errorMessage: errorMessage,
      conflicts: conflicts.map((operation) {
        final snapshot = operation.lastError;
        if (snapshot == null || snapshot.isEmpty) {
          throw StateError('The server version for a conflict is unavailable.');
        }
        return SyncConflict(
          localJob: operation.job,
          remoteJob: Job.fromJson(jsonDecode(snapshot) as Map<String, dynamic>),
        );
      }).toList(),
    );
  }
}

class _SupabaseJobSyncApi implements JobSyncApi {
  const _SupabaseJobSyncApi(this._client);

  final SupabaseClient _client;

  @override
  Future<List<Job>> fetchAssignedJobs() async {
    final jobRows = _asRows(
      await _client.from('jobs').select().order('scheduled_at'),
    );
    if (jobRows.isEmpty) return [];

    final checklistRows = _asRows(
      await _client.from('checklist_items').select().order('sort_order'),
    );
    return SupabaseJobMapper.fromRows(
      jobRows: jobRows,
      checklistRows: checklistRows,
    );
  }

  @override
  Future<SyncApplyResult> apply(QueuedJobOperation operation) async {
    final response = await _client.rpc(
      'apply_job_sync_operation',
      params: {
        'p_operation_id': operation.id,
        'p_job_id': operation.jobId,
        'p_expected_revision': operation.baseRevision,
        'p_payload': {
          'status': operation.job.status.name,
          'checklist': operation.job.checklist
              .map((item) => {'id': item.id, 'is_completed': item.isCompleted})
              .toList(),
        },
      },
    );
    if (response is! Map) {
      throw const FormatException('Supabase returned an invalid sync result.');
    }
    final result = Map<String, dynamic>.from(response);
    final revision = result['revision'];
    if (revision is! int) {
      throw const FormatException('Supabase returned an invalid job revision.');
    }
    return switch (result['outcome']) {
      'applied' => SyncApplyResult.applied(revision),
      'conflict' => SyncApplyResult.conflict(
        revision,
        _jobFromSnapshot(result['server_job']),
      ),
      _ => throw const FormatException(
        'Supabase returned an unknown sync outcome.',
      ),
    };
  }

  Job? _jobFromSnapshot(dynamic value) {
    if (value == null) return null;
    if (value is! Map) {
      throw const FormatException('Supabase returned an invalid job snapshot.');
    }
    return SupabaseJobMapper.fromSnapshot(Map<String, dynamic>.from(value));
  }

  List<Map<String, dynamic>> _asRows(dynamic data) {
    if (data is! List) {
      throw const FormatException(
        'Supabase returned an invalid row collection.',
      );
    }
    return data.map((row) {
      if (row is! Map) {
        throw const FormatException('Supabase returned an invalid row.');
      }
      return Map<String, dynamic>.from(row);
    }).toList();
  }
}
