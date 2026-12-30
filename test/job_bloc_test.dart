import 'package:fieldops_flutter/bloc/job_bloc.dart';
import 'package:fieldops_flutter/data/job_repository.dart';
import 'package:fieldops_flutter/models/job.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('loads jobs from the repository', () async {
    final job = _job();
    final bloc = JobBloc(_FakeJobRepository([job]));
    addTearDown(bloc.close);

    bloc.add(const JobsRequested());
    final state = await bloc.stream.firstWhere(
      (state) => state.status == JobStateStatus.loaded,
    );

    expect(state.jobs, [job]);
  });

  test('saves checklist changes before reporting them as loaded', () async {
    final repository = _FakeJobRepository([_job()]);
    final bloc = JobBloc(repository);
    addTearDown(bloc.close);

    bloc.add(const JobsRequested());
    await bloc.stream.firstWhere(
      (state) => state.status == JobStateStatus.loaded,
    );

    bloc.add(const ChecklistItemToggled('job-1', 'safety'));
    final state = await bloc.stream.firstWhere(
      (state) =>
          state.status == JobStateStatus.loaded &&
          state.jobs.single.checklist.single.isCompleted,
    );

    expect(repository.savedJobs, isNotNull);
    expect(repository.savedJobs!.single.hasPendingChanges, isTrue);
    expect(state.jobs.single.checklist.single.isCompleted, isTrue);
  });
}

class _FakeJobRepository implements JobRepository {
  _FakeJobRepository(this.jobs);

  List<Job> jobs;
  List<Job>? savedJobs;

  @override
  Future<List<Job>> loadJobs() async => jobs;

  @override
  Future<void> saveJobs(List<Job> jobs) async {
    savedJobs = jobs;
    this.jobs = jobs;
  }
}

Job _job() => Job(
  id: 'job-1',
  code: 'FO-1042',
  customerName: 'Northstar Dental',
  serviceType: 'Equipment inspection',
  address: '24 Market Street',
  scheduledAt: DateTime(2026, 12, 30, 9),
  status: JobStatus.inProgress,
  checklist: const [
    ChecklistItem(id: 'safety', title: 'Complete safety check'),
  ],
);
