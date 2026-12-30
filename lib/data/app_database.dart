import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

part 'app_database.g.dart';

@DataClassName('JobRecord')
class Jobs extends Table {
  TextColumn get id => text()();
  TextColumn get code => text()();
  TextColumn get customerName => text()();
  TextColumn get serviceType => text()();
  TextColumn get address => text()();
  DateTimeColumn get scheduledAt => dateTime()();
  IntColumn get durationMinutes => integer()();
  TextColumn get status => text()();
  TextColumn get customerNote => text().nullable()();
  BoolColumn get hasPendingChanges =>
      boolean().withDefault(const Constant(false))();
  DateTimeColumn get localUpdatedAt => dateTime().nullable()();
  TextColumn get ownerUserId => text().withDefault(const Constant('demo'))();
  IntColumn get remoteRevision => integer().withDefault(const Constant(1))();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

@DataClassName('ChecklistRecord')
class ChecklistItems extends Table {
  TextColumn get id => text()();
  TextColumn get jobId =>
      text().references(Jobs, #id, onDelete: KeyAction.cascade)();
  TextColumn get title => text()();
  BoolColumn get isRequired => boolean().withDefault(const Constant(true))();
  BoolColumn get isCompleted => boolean().withDefault(const Constant(false))();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();

  @override
  Set<Column<Object>> get primaryKey => {jobId, id};
}

@DataClassName('SyncOperationRecord')
@TableIndex(
  name: 'sync_operations_owner_job',
  columns: {#ownerUserId, #jobId},
  unique: true,
)
class SyncOperations extends Table {
  TextColumn get id => text()();
  TextColumn get ownerUserId => text()();
  TextColumn get jobId => text()();
  TextColumn get payload => text()();
  IntColumn get baseRevision => integer()();
  DateTimeColumn get createdAt => dateTime()();
  IntColumn get attempts => integer().withDefault(const Constant(0))();
  TextColumn get state => text().withDefault(const Constant('pending'))();
  TextColumn get lastError => text().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

@DataClassName('JobEvidenceRecord')
@TableIndex(
  name: 'job_evidence_owner_job_created',
  columns: {#ownerUserId, #jobId, #createdAt},
)
class JobEvidenceItems extends Table {
  TextColumn get id => text()();
  TextColumn get ownerUserId => text()();
  TextColumn get jobId =>
      text().references(Jobs, #id, onDelete: KeyAction.cascade)();
  TextColumn get kind => text()();
  TextColumn get note => text().nullable()();
  TextColumn get localPath => text().nullable()();
  TextColumn get contentType => text().nullable()();
  IntColumn get fileSize => integer()();
  TextColumn get status => text().withDefault(const Constant('queued'))();
  DateTimeColumn get createdAt => dateTime()();
  TextColumn get storagePath => text().nullable()();
  TextColumn get lastError => text().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

@DriftDatabase(tables: [Jobs, ChecklistItems, SyncOperations, JobEvidenceItems])
class AppDatabase extends _$AppDatabase {
  AppDatabase([QueryExecutor? executor])
    : super(executor ?? driftDatabase(name: 'fieldops'));

  @override
  int get schemaVersion => 4;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (migrator) => migrator.createAll(),
    onUpgrade: (migrator, from, to) async {
      if (from < 2) {
        await migrator.addColumn(jobs, jobs.localUpdatedAt);
        await migrator.addColumn(checklistItems, checklistItems.sortOrder);
        await customStatement('''
          UPDATE checklist_items
          SET sort_order = (
            SELECT COUNT(*) - 1
            FROM checklist_items AS earlier
            WHERE earlier.job_id = checklist_items.job_id
              AND earlier.rowid <= checklist_items.rowid
          )
        ''');
      }
      if (from < 3) {
        await migrator.addColumn(jobs, jobs.ownerUserId);
        await migrator.addColumn(jobs, jobs.remoteRevision);
        await migrator.createTable(syncOperations);
      }
      if (from < 4) {
        await migrator.createTable(jobEvidenceItems);
      }
    },
    beforeOpen: (_) async {
      await customStatement('PRAGMA foreign_keys = ON');
    },
  );
}
