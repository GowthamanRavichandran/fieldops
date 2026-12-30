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
      } finally {
        await database.close();
        await directory.delete(recursive: true);
      }
    },
  );
}
