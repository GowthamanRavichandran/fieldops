import 'dart:io';

import 'package:drift/native.dart';
import 'package:fieldops_flutter/data/app_database.dart';
import 'package:fieldops_flutter/data/job_repository.dart';
import 'package:fieldops_flutter/models/job.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';

void main() {
  test('provides demo jobs when the database is empty', () async {
    final database = AppDatabase(NativeDatabase.memory());
    addTearDown(database.close);
    final jobs = await LocalJobRepository(database: database).loadJobs();

    expect(jobs, hasLength(3));
    expect(jobs.first.customerName, 'Northstar Dental');
    expect(jobs.first.checklist, hasLength(3));
  });

  test('keeps authenticated job caches and outboxes scoped per user', () async {
    final database = AppDatabase(NativeDatabase.memory());
    addTearDown(database.close);
    final userOne = LocalJobRepository(
      database: database,
      ownerUserId: 'user-1',
    );
    final userTwo = LocalJobRepository(
      database: database,
      ownerUserId: 'user-2',
    );
    final job = Job(
      id: 'shared-job-id',
      code: 'FO-0002',
      customerName: 'Cache Customer',
      serviceType: 'Inspection',
      address: '2 Test Street',
      scheduledAt: DateTime(2026, 12, 30),
      status: JobStatus.scheduled,
      checklist: const [ChecklistItem(id: 'safety', title: 'Safety check')],
    );

    await userOne.saveJobs([job.start()]);
    await userTwo.saveJobs([
      Job(
        id: 'user-two-job',
        code: job.code,
        customerName: job.customerName,
        serviceType: job.serviceType,
        address: job.address,
        scheduledAt: job.scheduledAt,
        status: job.status,
        checklist: job.checklist,
      ),
    ]);

    expect((await userOne.loadJobs()).single.status, JobStatus.inProgress);
    expect((await userTwo.loadJobs()).single.status, JobStatus.scheduled);
    expect(await userOne.pendingOperations(), hasLength(1));
    expect(await userTwo.pendingOperations(), isEmpty);
  });

  test('does not let one account replace another account job cache', () async {
    final database = AppDatabase(NativeDatabase.memory());
    addTearDown(database.close);
    final owner = LocalJobRepository(database: database, ownerUserId: 'owner');
    final otherUser = LocalJobRepository(
      database: database,
      ownerUserId: 'other-user',
    );
    final job = Job(
      id: 'account-owned-job',
      code: 'FO-0004',
      customerName: 'Owner Customer',
      serviceType: 'Inspection',
      address: '4 Test Street',
      scheduledAt: DateTime(2026, 12, 30),
      status: JobStatus.scheduled,
      checklist: const [],
    );

    await owner.saveJobs([job]);

    await expectLater(otherUser.saveJobs([job]), throwsA(isA<StateError>()));
    expect((await owner.loadJobs()).single.customerName, 'Owner Customer');
  });

  test('coalesces repeated edits into one stable queued operation', () async {
    final database = AppDatabase(NativeDatabase.memory());
    addTearDown(database.close);
    final repository = LocalJobRepository(
      database: database,
      ownerUserId: 'user-1',
    );
    final job = Job(
      id: 'queued-job',
      code: 'FO-0003',
      customerName: 'Queue Customer',
      serviceType: 'Inspection',
      address: '3 Test Street',
      scheduledAt: DateTime(2026, 12, 30),
      status: JobStatus.scheduled,
      checklist: const [
        ChecklistItem(id: 'safety', title: 'Safety check'),
        ChecklistItem(id: 'report', title: 'Write report'),
      ],
    );

    await repository.saveJobs([job.start()]);
    final firstOperation = (await repository.pendingOperations()).single;
    await repository.saveJobs([
      job.start().toggleChecklistItem('safety').copyWith(remoteRevision: 7),
    ]);

    final operations = await repository.pendingOperations();
    expect(operations, hasLength(1));
    expect(operations.single.id, firstOperation.id);
    expect(operations.single.baseRevision, 1);
    expect(operations.single.job.remoteRevision, 7);
    expect(
      operations.single.job.checklist
          .singleWhere((item) => item.id == 'safety')
          .isCompleted,
      isTrue,
    );
  });

  test('restores queued operations after reopening the database', () async {
    final directory = await Directory.systemTemp.createTemp('fieldops-outbox-');
    final file = File('${directory.path}/jobs.sqlite');
    var database = AppDatabase(NativeDatabase(file));

    try {
      var repository = LocalJobRepository(
        database: database,
        ownerUserId: 'user-1',
      );
      final job = Job(
        id: 'durable-operation',
        code: 'FO-0005',
        customerName: 'Offline Customer',
        serviceType: 'Inspection',
        address: '5 Test Street',
        scheduledAt: DateTime(2026, 12, 30),
        status: JobStatus.scheduled,
        checklist: const [ChecklistItem(id: 'safety', title: 'Safety check')],
      );
      await repository.saveJobs([job.start()]);
      final operationId = (await repository.pendingOperations()).single.id;
      await database.close();

      database = AppDatabase(NativeDatabase(file));
      repository = LocalJobRepository(
        database: database,
        ownerUserId: 'user-1',
      );
      final operations = await repository.pendingOperations();
      final restoredJob = (await repository.loadJobs()).single;

      expect(operations, hasLength(1));
      expect(operations.single.id, operationId);
      expect(restoredJob.status, JobStatus.inProgress);
      expect(restoredJob.hasPendingChanges, isTrue);
    } finally {
      await database.close();
      await directory.delete(recursive: true);
    }
  });

  test(
    'persists job and checklist changes after reopening the database',
    () async {
      final directory = await Directory.systemTemp.createTemp('fieldops-test-');
      final file = File('${directory.path}/jobs.sqlite');
      var database = AppDatabase(NativeDatabase(file));

      try {
        final repository = LocalJobRepository(database: database);
        final jobs = await repository.loadJobs();
        final updatedJob = jobs.first.start().toggleChecklistItem('safety');
        await repository.saveJobs([updatedJob, ...jobs.skip(1)]);
        await database.close();

        database = AppDatabase(NativeDatabase(file));
        final restoredJobs = await LocalJobRepository(
          database: database,
        ).loadJobs();

        expect(restoredJobs, hasLength(3));
        final restoredJob = restoredJobs.singleWhere(
          (job) => job.id == updatedJob.id,
        );
        expect(restoredJob.status, JobStatus.inProgress);
        expect(restoredJob.hasPendingChanges, isTrue);
        expect(
          restoredJob.checklist
              .singleWhere((item) => item.id == 'safety')
              .isCompleted,
          isTrue,
        );
      } finally {
        await database.close();
        await directory.delete(recursive: true);
      }
    },
  );

  test(
    'migrates a version 1 database without losing jobs or checklist data',
    () async {
      final directory = await Directory.systemTemp.createTemp('fieldops-v1-');
      final file = File('${directory.path}/jobs.sqlite');
      final legacyDatabase = sqlite3.open(file.path);
      legacyDatabase.execute('''
      CREATE TABLE jobs (
        id TEXT NOT NULL PRIMARY KEY,
        code TEXT NOT NULL,
        customer_name TEXT NOT NULL,
        service_type TEXT NOT NULL,
        address TEXT NOT NULL,
        scheduled_at INTEGER NOT NULL,
        duration_minutes INTEGER NOT NULL,
        status TEXT NOT NULL,
        customer_note TEXT,
        has_pending_changes INTEGER NOT NULL DEFAULT 0
      )
    ''');
      legacyDatabase.execute('''
      CREATE TABLE checklist_items (
        id TEXT NOT NULL,
        job_id TEXT NOT NULL REFERENCES jobs (id),
        title TEXT NOT NULL,
        is_required INTEGER NOT NULL DEFAULT 1,
        is_completed INTEGER NOT NULL DEFAULT 0,
        PRIMARY KEY (job_id, id)
      )
    ''');
      legacyDatabase
          .execute('INSERT INTO jobs VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)', [
            'legacy-job',
            'FO-0001',
            'Migration Customer',
            'Inspection',
            '1 Test Street',
            DateTime(2026, 12, 30).millisecondsSinceEpoch ~/ 1000,
            60,
            'inProgress',
            null,
            1,
          ]);
      legacyDatabase.execute(
        'INSERT INTO checklist_items VALUES (?, ?, ?, ?, ?)',
        ['legacy-first', 'legacy-job', 'First migration check', 1, 1],
      );
      legacyDatabase.execute(
        'INSERT INTO checklist_items VALUES (?, ?, ?, ?, ?)',
        ['legacy-second', 'legacy-job', 'Second migration check', 1, 0],
      );
      legacyDatabase.userVersion = 1;
      legacyDatabase.close();

      final database = AppDatabase(NativeDatabase(file));
      try {
        final jobs = await LocalJobRepository(database: database).loadJobs();
        final columns = await database
            .customSelect('PRAGMA table_info(jobs)')
            .get();
        final syncTables = await database
            .customSelect(
              "SELECT name FROM sqlite_master WHERE type = 'table' AND name = 'sync_operations'",
            )
            .get();
        final evidenceTables = await database
            .customSelect(
              "SELECT name FROM sqlite_master WHERE type = 'table' AND name = 'job_evidence_items'",
            )
            .get();

        expect(jobs, hasLength(1));
        expect(jobs.single.code, 'FO-0001');
        expect(jobs.single.checklist.map((item) => item.title), [
          'First migration check',
          'Second migration check',
        ]);
        expect(
          columns.any(
            (column) => column.read<String>('name') == 'local_updated_at',
          ),
          isTrue,
        );
        expect(
          columns.any(
            (column) => column.read<String>('name') == 'owner_user_id',
          ),
          isTrue,
        );
        expect(
          columns.any(
            (column) => column.read<String>('name') == 'remote_revision',
          ),
          isTrue,
        );
        expect(syncTables, hasLength(1));
        expect(evidenceTables, hasLength(1));
        expect(jobs.single.remoteRevision, 1);
      } finally {
        await database.close();
        await directory.delete(recursive: true);
      }
    },
  );
}
