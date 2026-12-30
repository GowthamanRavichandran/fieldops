import 'package:fieldops_flutter/data/job_repository.dart';
import 'package:fieldops_flutter/models/job.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('provides demo jobs when no local jobs have been saved', () async {
    final jobs = await LocalJobRepository().loadJobs();

    expect(jobs, isNotEmpty);
    expect(jobs.first.customerName, isNotEmpty);
  });

  test('persists job changes across repository instances', () async {
    final repository = LocalJobRepository();
    final jobs = await repository.loadJobs();
    final startedJob = jobs.first.start();

    await repository.saveJobs([startedJob]);

    final restoredJobs = await LocalJobRepository().loadJobs();
    expect(restoredJobs.single.status, JobStatus.inProgress);
    expect(restoredJobs.single.hasPendingChanges, isTrue);
  });
}
