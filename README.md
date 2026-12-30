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
- Keep each signed-in user's job cache separate on the device.
- Queue job and checklist edits in a durable SQLite outbox and retry them from
  the dashboard.
- Detect remote revision conflicts and let the technician keep local work or
  use the server version.
- Save technician notes and attach JPEG, PNG, or WebP evidence photos up to
  5 MiB, with retryable private Supabase Storage uploads.
- Show loading, empty, and error states.
- Process job actions sequentially through BLoC to avoid overlapping local saves.

## Technology

- Flutter and Dart
- `flutter_bloc` for workflow state
- Drift/SQLite behind a repository interface, with versioned migrations
- Supabase Auth and Postgres Row Level Security for configured online sessions

The local database is the source of truth in both demo and authenticated modes.
Authenticated edits are saved locally with an idempotent, revision-aware sync
operation. The app attempts sync when the workspace opens and offers manual
retry from the dashboard. The server applies each operation transactionally and
rejects stale revisions for explicit conflict review. Photo uploads are not
public; metadata and storage access are scoped to the assigned technician.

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

To enable Supabase sign-in and sync, apply all SQL migrations in
`supabase/migrations` in timestamp order, then run with your project URL and
public client key. The third migration creates the private evidence bucket and
its assignment-scoped policies:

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
  bloc/job_evidence_bloc.dart  Notes, photo evidence, and upload state
  data/job_evidence.dart   Evidence model and repository contract
  models/job.dart           Job, checklist, and lifecycle rules
  screens/                  Technician dashboard and job details
test/                       Model, repository, BLoC, and widget tests
supabase/                   RLS, sync RPC, and evidence storage migrations
```

## Architecture

```mermaid
flowchart LR
  UI[Flutter screens] --> BLOC[BLoC workflows]
  BLOC --> REPO[Repository contracts]
  REPO --> DB[(Drift / SQLite\njobs, outbox, evidence)]
  REPO --> SYNC[Supabase adapters]
  SYNC --> AUTH[Supabase Auth + RLS]
  SYNC --> PG[(Postgres)]
  SYNC --> STORAGE[(Private evidence bucket)]
```

## Dashboard

The app's seeded local demo is available without Supabase credentials:

![FieldOps technician dashboard](screenshots/fieldops-dashboard.png)
