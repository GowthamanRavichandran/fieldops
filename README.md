# FieldOps

FieldOps is a local-first Flutter app for field technicians. It provides a daily
job list and a focused job workflow that remains usable without a network
connection.

## Current features

- Browse seeded technician jobs by today's route, all assigned jobs, or completed
  work.
- Start jobs, complete required checklist items, and finish jobs.
- Persist job and checklist changes on-device so they survive app restarts.
- Show loading, empty, and error states.
- Process job actions sequentially through BLoC to avoid overlapping local saves.

## Technology

- Flutter and Dart
- `flutter_bloc` for workflow state
- `shared_preferences` behind a repository interface for this small local demo

The repository is the boundary for local data access. For a production-sized
offline dataset, replace the current key-value persistence with Drift/SQLite,
then add an authenticated remote repository and an explicit retryable sync
queue. This starter does not yet include a backend, authentication, photo
uploads, or remote synchronization.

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
  data/job_repository.dart  Local persistence and demo data
  models/job.dart           Job, checklist, and lifecycle rules
  screens/                  Technician dashboard and job details
test/                       Model, repository, BLoC, and widget tests
```
