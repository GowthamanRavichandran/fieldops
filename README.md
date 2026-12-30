# FieldOps

FieldOps is a local-first Flutter app for field technicians. It provides a daily
job list and a focused job workflow that remains usable without a network
connection.

## Current features

- Browse seeded technician jobs by today's route, all assigned jobs, or completed
  work.
- Start jobs, complete required checklist items, and finish jobs.
- Persist job and checklist changes in a versioned Drift/SQLite database so they
  survive app restarts.
- Show loading, empty, and error states.
- Process job actions sequentially through BLoC to avoid overlapping local saves.

## Technology

- Flutter and Dart
- `flutter_bloc` for workflow state
- Drift/SQLite behind a repository interface, with a v1-to-v2 migration

The repository is the boundary for local data access. The local database is the
source of truth for the current demo. This starter does not yet include a
backend, authentication, photo uploads, or remote synchronization.

After changing a Drift table or migration, regenerate the database code with:

```sh
dart run build_runner build
```

## Run locally

```sh
flutter pub get
flutter run
```

Run checks:

```sh
dart format --set-exit-if-changed lib test
flutter analyze
flutter test
```

The app starts with sample jobs and does not require credentials or service
configuration.

## Project structure

```text
lib/
  app.dart                  App theme and BLoC setup
  bloc/job_bloc.dart        Job events, state, and workflow handling
  data/app_database.dart    Drift tables and schema migrations
  data/job_repository.dart  Local persistence and demo data
  models/job.dart           Job, checklist, and lifecycle rules
  screens/                  Technician dashboard and job details
test/                       Model, repository, BLoC, and widget tests
```
