import 'dart:convert';
import 'dart:io';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/job.dart';
import 'app_database.dart';
import 'evidence_photo_validator.dart';
import 'job_evidence.dart';
import 'job_repository.dart';
import 'job_sync_api.dart';
import 'supabase_job_mapper.dart';

class SupabaseJobRepository
    implements SyncingJobRepository, SyncingJobEvidenceRepository {
  SupabaseJobRepository(
    SupabaseClient client, {
    AppDatabase? database,
    JobSyncApi? syncApi,
    JobEvidenceSyncApi? evidenceSyncApi,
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
       _syncApi = syncApi ?? _SupabaseJobSyncApi(client),
       _evidenceSyncApi =
           evidenceSyncApi ?? _SupabaseJobEvidenceSyncApi(client);

  final LocalJobRepository _localRepository;
  final JobSyncApi _syncApi;
  final JobEvidenceSyncApi _evidenceSyncApi;

  @override
  Future<List<Job>> loadJobs() => _localRepository.loadJobs();

  @override
  Future<void> saveJobs(List<Job> jobs) => _localRepository.saveJobs(jobs);

  @override
  Future<void> resolveConflict(String jobId, {required bool keepLocal}) =>
      _localRepository.resolveConflict(jobId, keepLocal: keepLocal);

  @override
  Future<List<JobEvidence>> evidenceForJob(String jobId) =>
      _localRepository.evidenceForJob(jobId);

  @override
  Future<JobEvidence> addNoteEvidence(String jobId, String note) =>
      _localRepository.addNoteEvidence(jobId, note);

  @override
  Future<JobEvidence> addPhotoEvidence(
    String jobId, {
    required List<int> bytes,
    String? declaredContentType,
  }) => _localRepository.addPhotoEvidence(
    jobId,
    bytes: bytes,
    declaredContentType: declaredContentType,
  );

  @override
  Future<List<JobEvidence>> pendingEvidence() =>
      _localRepository.pendingEvidence();

  @override
  Future<void> markEvidenceUploaded(String id, {String? storagePath}) =>
      _localRepository.markEvidenceUploaded(id, storagePath: storagePath);

  @override
  Future<void> markEvidenceFailed(String id, String error) =>
      _localRepository.markEvidenceFailed(id, error);

  @override
  Future<void> synchronizeEvidence() async {
    for (final evidence in await pendingEvidence()) {
      try {
        final storagePath = await _evidenceSyncApi.sync(evidence);
        await markEvidenceUploaded(evidence.id, storagePath: storagePath);
      } on Exception catch (error) {
        await markEvidenceFailed(evidence.id, error.toString());
      }
    }
  }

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
    await synchronizeEvidence();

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

class _SupabaseJobEvidenceSyncApi implements JobEvidenceSyncApi {
  const _SupabaseJobEvidenceSyncApi(this._client);

  static const _bucket = 'job-evidence';
  final SupabaseClient _client;

  @override
  Future<String?> sync(JobEvidence evidence) async {
    final existing = await _client
        .from('job_evidence')
        .select(
          'state, storage_path, user_id, job_id, kind, note, content_type, file_size',
        )
        .eq('id', evidence.id)
        .maybeSingle();

    final extension = switch (evidence.contentType) {
      'image/jpeg' => 'jpg',
      'image/png' => 'png',
      'image/webp' => 'webp',
      null => null,
      _ => throw const FormatException('Unsupported evidence image type.'),
    };
    final storagePath = extension == null
        ? null
        : '${evidence.ownerUserId}/${evidence.id}.$extension';

    if (existing != null) {
      if (existing['user_id'] != evidence.ownerUserId ||
          existing['job_id'] != evidence.jobId ||
          existing['kind'] != evidence.kind.name ||
          existing['note'] != evidence.note ||
          existing['content_type'] != evidence.contentType ||
          existing['file_size'] != evidence.fileSize ||
          existing['storage_path'] != storagePath) {
        throw const FormatException('Stored evidence metadata does not match.');
      }
      if (existing['state'] == 'uploaded') return storagePath;
      if (evidence.kind == EvidenceKind.note) {
        await _client
            .from('job_evidence')
            .update({'state': 'uploaded'})
            .eq('id', evidence.id);
        return null;
      }
    } else {
      await _client.from('job_evidence').insert({
        'id': evidence.id,
        'user_id': evidence.ownerUserId,
        'job_id': evidence.jobId,
        'kind': evidence.kind.name,
        'note': evidence.note,
        'content_type': evidence.contentType,
        'file_size': evidence.fileSize,
        'storage_path': storagePath,
        'state': evidence.kind == EvidenceKind.note ? 'uploaded' : 'pending',
      });
    }

    if (evidence.kind == EvidenceKind.note) return null;
    final localPath = evidence.localPath;
    final contentType = evidence.contentType;
    if (localPath == null || contentType == null || storagePath == null) {
      throw const FormatException('Photo evidence is missing local file data.');
    }
    final bytes = await File(localPath).readAsBytes();
    final validatedType = EvidencePhotoValidator.validate(
      bytes,
      declaredContentType: contentType,
    );
    if (bytes.length != evidence.fileSize) {
      throw const FormatException('Photo evidence changed after it was saved.');
    }
    await _client.storage
        .from(_bucket)
        .uploadBinary(
          storagePath,
          bytes,
          fileOptions: FileOptions(contentType: validatedType, upsert: true),
        );
    await _client
        .from('job_evidence')
        .update({'state': 'uploaded'})
        .eq('id', evidence.id);
    return storagePath;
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
