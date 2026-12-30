enum EvidenceKind { note, photo }

enum EvidenceSyncStatus { queued, uploaded, failed }

class JobEvidence {
  const JobEvidence({
    required this.id,
    required this.ownerUserId,
    required this.jobId,
    required this.kind,
    required this.fileSize,
    required this.status,
    required this.createdAt,
    this.note,
    this.localPath,
    this.contentType,
    this.storagePath,
    this.lastError,
  });

  final String id;
  final String ownerUserId;
  final String jobId;
  final EvidenceKind kind;
  final String? note;
  final String? localPath;
  final String? contentType;
  final int fileSize;
  final EvidenceSyncStatus status;
  final DateTime createdAt;
  final String? storagePath;
  final String? lastError;
}

abstract interface class JobEvidenceRepository {
  Future<List<JobEvidence>> evidenceForJob(String jobId);

  Future<JobEvidence> addNoteEvidence(String jobId, String note);

  Future<JobEvidence> addPhotoEvidence(
    String jobId, {
    required List<int> bytes,
    String? declaredContentType,
  });

  Future<List<JobEvidence>> pendingEvidence();

  Future<void> markEvidenceUploaded(String id, {String? storagePath});

  Future<void> markEvidenceFailed(String id, String error);
}

abstract interface class SyncingJobEvidenceRepository
    implements JobEvidenceRepository {
  Future<void> synchronizeEvidence();
}

abstract interface class JobEvidenceSyncApi {
  Future<String?> sync(JobEvidence evidence);
}
