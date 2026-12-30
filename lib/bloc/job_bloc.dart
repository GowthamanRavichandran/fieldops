import 'package:bloc_concurrency/bloc_concurrency.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../data/job_repository.dart';
import '../models/job.dart';

sealed class JobEvent {
  const JobEvent();
}

final class JobsRequested extends JobEvent {
  const JobsRequested();
}

final class SyncRequested extends JobEvent {
  const SyncRequested();
}

final class SyncConflictResolved extends JobEvent {
  const SyncConflictResolved(this.jobId, {required this.keepLocal});

  final String jobId;
  final bool keepLocal;
}

final class JobStarted extends JobEvent {
  const JobStarted(this.jobId);

  final String jobId;
}

final class ChecklistItemToggled extends JobEvent {
  const ChecklistItemToggled(this.jobId, this.itemId);

  final String jobId;
  final String itemId;
}

final class JobCompleted extends JobEvent {
  const JobCompleted(this.jobId);

  final String jobId;
}

enum JobStateStatus { initial, loading, loaded, failure }

class JobState {
  const JobState({
    this.status = JobStateStatus.initial,
    this.jobs = const [],
    this.errorMessage,
    this.isSyncing = false,
    this.syncSummary,
  });

  final JobStateStatus status;
  final List<Job> jobs;
  final String? errorMessage;
  final bool isSyncing;
  final SyncSummary? syncSummary;

  JobState copyWith({
    JobStateStatus? status,
    List<Job>? jobs,
    String? errorMessage,
    bool clearError = false,
    bool? isSyncing,
    SyncSummary? syncSummary,
  }) {
    return JobState(
      status: status ?? this.status,
      jobs: jobs ?? this.jobs,
      errorMessage: clearError ? null : errorMessage ?? this.errorMessage,
      isSyncing: isSyncing ?? this.isSyncing,
      syncSummary: syncSummary ?? this.syncSummary,
    );
  }
}

class JobBloc extends Bloc<JobEvent, JobState> {
  JobBloc(this._repository) : super(const JobState()) {
    on<JobEvent>(_onEvent, transformer: sequential());
  }

  final JobRepository _repository;

  Future<void> _onEvent(JobEvent event, Emitter<JobState> emit) async {
    try {
      switch (event) {
        case JobsRequested():
          emit(
            state.copyWith(status: JobStateStatus.loading, clearError: true),
          );
          final jobs = await _repository.loadJobs();
          emit(
            JobState(
              status: JobStateStatus.loaded,
              jobs: List.unmodifiable(jobs),
            ),
          );
          if (_repository case final SyncingJobRepository repository) {
            await _synchronize(repository, emit);
          }
        case SyncRequested():
          if (_repository case final SyncingJobRepository repository) {
            await _synchronize(repository, emit);
          }
        case SyncConflictResolved(:final jobId, :final keepLocal):
          if (_repository case final SyncingJobRepository repository) {
            await repository.resolveConflict(jobId, keepLocal: keepLocal);
            await _synchronize(repository, emit);
          }
        case JobStarted(:final jobId):
          final job = _findJob(jobId);
          await _saveUpdatedJob(job.start(), emit);
        case ChecklistItemToggled(:final jobId, :final itemId):
          final job = _findJob(jobId);
          await _saveUpdatedJob(job.toggleChecklistItem(itemId), emit);
        case JobCompleted(:final jobId):
          final job = _findJob(jobId);
          await _saveUpdatedJob(job.complete(), emit);
      }
    } on Object catch (error) {
      final message = error is StateError
          ? error.message.toString()
          : 'We could not save your changes. Please try again.';
      emit(
        state.copyWith(status: JobStateStatus.failure, errorMessage: message),
      );
    }
  }

  Job _findJob(String jobId) {
    return state.jobs.firstWhere(
      (job) => job.id == jobId,
      orElse: () => throw StateError('This job is no longer available.'),
    );
  }

  Future<void> _saveUpdatedJob(Job updatedJob, Emitter<JobState> emit) async {
    final jobs = state.jobs
        .map((job) => job.id == updatedJob.id ? updatedJob : job)
        .toList();
    await _repository.saveJobs(jobs);
    emit(
      JobState(status: JobStateStatus.loaded, jobs: List.unmodifiable(jobs)),
    );
    if (_repository case final SyncingJobRepository repository) {
      await _synchronize(repository, emit);
    }
  }

  Future<void> _synchronize(
    SyncingJobRepository repository,
    Emitter<JobState> emit,
  ) async {
    emit(state.copyWith(isSyncing: true, clearError: true));
    try {
      final summary = await repository.synchronize();
      final jobs = await repository.loadJobs();
      emit(
        JobState(
          status: JobStateStatus.loaded,
          jobs: List.unmodifiable(jobs),
          syncSummary: summary,
          errorMessage: summary.errorMessage,
        ),
      );
    } on Object {
      final previousSummary = state.syncSummary;
      const errorMessage =
          'Sync failed unexpectedly. Your local work remains on this device.';
      emit(
        state.copyWith(
          isSyncing: false,
          syncSummary: SyncSummary(
            pendingCount: state.jobs
                .where((job) => job.hasPendingChanges)
                .length,
            conflictCount: previousSummary?.conflictCount ?? 0,
            conflicts: previousSummary?.conflicts ?? const [],
            errorMessage: errorMessage,
          ),
          errorMessage: errorMessage,
        ),
      );
    }
  }
}
