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
- Sign in with Supabase when configured, or use the credential-free local demo.
- Read and update assigned jobs through Supabase Row Level Security policies.
- Show loading, empty, and error states.
- Process job actions sequentially through BLoC to avoid overlapping local saves.

## Technology

- Flutter and Dart
- `flutter_bloc` for workflow state
- Drift/SQLite behind a repository interface, with a v1-to-v2 migration
- Supabase Auth and Postgres Row Level Security for configured online sessions

The local database is the source of truth for demo mode. Authenticated mode
reads and writes jobs directly to Supabase while online; a persistent offline
sync queue and photo uploads are not implemented yet.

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

To enable Supabase sign-in, apply the migration in `supabase/migrations`, then
run with your project URL and public client key:

```sh
flutter run \
  --dart-define=SUPABASE_URL=https://YOUR_PROJECT.supabase.co \
  --dart-define=SUPABASE_PUBLISHABLE_KEY=YOUR_PUBLIC_CLIENT_KEY
```

Never use a Supabase `service_role` key in the Flutter app or commit it to the
repository. Without both defines, FieldOps opens directly in local demo mode.

## Project structure

```text
lib/
  app.dart                  App theme and BLoC setup
  auth/                     Auth BLoC, sign-in screen, and Supabase adapter
  bloc/job_bloc.dart        Job events, state, and workflow handling
  data/app_database.dart    Drift tables and schema migrations
  data/job_repository.dart  Local persistence and demo data
  data/supabase_job_repository.dart  Authenticated remote job access
  models/job.dart           Job, checklist, and lifecycle rules
  screens/                  Technician dashboard and job details
test/                       Model, repository, BLoC, and widget tests
supabase/                   RLS schema migration and verification notes
```
