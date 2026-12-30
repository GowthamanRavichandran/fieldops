import 'package:bloc_concurrency/bloc_concurrency.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../data/job_evidence.dart';

sealed class JobEvidenceEvent {
  const JobEvidenceEvent();
}

final class JobEvidenceRequested extends JobEvidenceEvent {
  const JobEvidenceRequested(this.jobId);

  final String jobId;
}

final class JobNoteAdded extends JobEvidenceEvent {
  const JobNoteAdded(this.jobId, this.note);

  final String jobId;
  final String note;
}

final class JobPhotoAdded extends JobEvidenceEvent {
  const JobPhotoAdded(
    this.jobId, {
    required this.bytes,
    this.declaredContentType,
  });

  final String jobId;
  final List<int> bytes;
  final String? declaredContentType;
}

final class JobEvidenceRetryRequested extends JobEvidenceEvent {
  const JobEvidenceRetryRequested(this.jobId);

  final String jobId;
}

class JobEvidenceState {
  const JobEvidenceState({
    this.items = const [],
    this.isLoading = false,
    this.isSaving = false,
    this.errorMessage,
  });

  final List<JobEvidence> items;
  final bool isLoading;
  final bool isSaving;
  final String? errorMessage;

  JobEvidenceState copyWith({
    List<JobEvidence>? items,
    bool? isLoading,
    bool? isSaving,
    String? errorMessage,
    bool clearError = false,
  }) => JobEvidenceState(
    items: items ?? this.items,
    isLoading: isLoading ?? this.isLoading,
    isSaving: isSaving ?? this.isSaving,
    errorMessage: clearError ? null : errorMessage ?? this.errorMessage,
  );
}

class JobEvidenceBloc extends Bloc<JobEvidenceEvent, JobEvidenceState> {
  JobEvidenceBloc(this._repository) : super(const JobEvidenceState()) {
    on<JobEvidenceEvent>(_onEvent, transformer: sequential());
  }

  final JobEvidenceRepository _repository;

  bool get canSyncEvidence => _repository is SyncingJobEvidenceRepository;

  Future<void> _onEvent(
    JobEvidenceEvent event,
    Emitter<JobEvidenceState> emit,
  ) async {
    try {
      switch (event) {
        case JobEvidenceRequested(:final jobId):
          emit(state.copyWith(isLoading: true, clearError: true));
          await _refresh(jobId, emit);
        case JobNoteAdded(:final jobId, :final note):
          emit(state.copyWith(isSaving: true, clearError: true));
          await _repository.addNoteEvidence(jobId, note);
          await _syncIfAvailable();
          await _refresh(jobId, emit);
        case JobPhotoAdded(
          :final jobId,
          :final bytes,
          :final declaredContentType,
        ):
          emit(state.copyWith(isSaving: true, clearError: true));
          await _repository.addPhotoEvidence(
            jobId,
            bytes: bytes,
            declaredContentType: declaredContentType,
          );
          await _syncIfAvailable();
          await _refresh(jobId, emit);
        case JobEvidenceRetryRequested(:final jobId):
          if (_repository is SyncingJobEvidenceRepository) {
            emit(state.copyWith(isSaving: true, clearError: true));
            await _repository.synchronizeEvidence();
          }
          await _refresh(jobId, emit);
      }
    } on Object catch (error) {
      final message = error is FormatException
          ? error.message.toString()
          : error is StateError
          ? error.message.toString()
          : 'Unable to save job evidence. Please try again.';
      emit(
        state.copyWith(
          isLoading: false,
          isSaving: false,
          errorMessage: message,
        ),
      );
    }
  }

  Future<void> _syncIfAvailable() async {
    if (_repository is SyncingJobEvidenceRepository) {
      await _repository.synchronizeEvidence();
    }
  }

  Future<void> _refresh(String jobId, Emitter<JobEvidenceState> emit) async {
    final items = await _repository.evidenceForJob(jobId);
    emit(
      JobEvidenceState(
        items: List.unmodifiable(items),
        isLoading: false,
        isSaving: false,
      ),
    );
  }
}
