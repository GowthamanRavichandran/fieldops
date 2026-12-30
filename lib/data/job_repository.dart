import 'package:drift/drift.dart';

import '../models/job.dart';
import 'app_database.dart';

abstract interface class JobRepository {
  Future<List<Job>> loadJobs();
  Future<void> saveJobs(List<Job> jobs);
}

class LocalJobRepository implements JobRepository {
  LocalJobRepository({AppDatabase? database})
    : _database = database ?? AppDatabase();

  final AppDatabase _database;

  @override
  Future<List<Job>> loadJobs() async {
    final records = await (_database.select(
      _database.jobs,
    )..orderBy([(job) => OrderingTerm.asc(job.scheduledAt)])).get();
    if (records.isEmpty) {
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
      await _database.delete(_database.checklistItems).go();
      await _database.delete(_database.jobs).go();
      await _database.batch((batch) {
        batch.insertAll(
          _database.jobs,
          jobs.map(
            (job) => JobsCompanion.insert(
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
            ),
          ),
        );
        batch.insertAll(_database.checklistItems, [
          for (final job in jobs)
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
    });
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
