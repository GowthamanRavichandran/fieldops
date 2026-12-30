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

@DriftDatabase(tables: [Jobs, ChecklistItems])
class AppDatabase extends _$AppDatabase {
  AppDatabase([QueryExecutor? executor])
    : super(executor ?? driftDatabase(name: 'fieldops'));

  @override
  int get schemaVersion => 2;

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
    },
    beforeOpen: (_) async {
      await customStatement('PRAGMA foreign_keys = ON');
    },
  );
}
