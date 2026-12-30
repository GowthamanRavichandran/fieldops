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

## Run locally (demo mode)

```sh
flutter pub get
flutter run
```

Demo mode uses seeded local jobs and requires no Supabase configuration.

Run checks:

```sh
dart format --set-exit-if-changed lib test
flutter analyze
flutter test
```

## Connect to Supabase

To try authentication, remote job sync, and private photo uploads:

1. Create a Supabase project. In the project dashboard, open **Project
   Settings → API** and copy the **Project URL** and a **Publishable key**.
   The key is public-client configuration; never use a `service_role` or
   secret key in this app.
2. In **SQL Editor**, run the migration files below in timestamp order:
   - `supabase/migrations/20261230160000_fieldops_access.sql`
   - `supabase/migrations/20261230170000_sync_outbox.sql`
   - `supabase/migrations/20261230180000_job_evidence.sql`
3. In **Authentication → Users**, create a test user with an email and
   password, confirm the test account, and copy its user UUID.
4. In **SQL Editor**, add a sample job assigned to that UUID and its checklist.
   Replace `<AUTH_USER_UUID>` with the UUID from the previous step:

   ```sql
   insert into public.jobs (
     id, code, customer_name, service_type, address, scheduled_at,
     duration_minutes, status, customer_note, assigned_to
   ) values (
     'demo-001', 'FO-1001', 'Northstar Dental', 'Equipment inspection',
     '24 Market Street, Downtown', now() + interval '1 hour',
     75, 'scheduled', 'Inspect the compressor.', '<AUTH_USER_UUID>'
   );

   insert into public.checklist_items (
     job_id, id, title, is_required, is_completed, sort_order
   ) values
     ('demo-001', 'confirm-access', 'Confirm site access', true, false, 1),
     ('demo-001', 'inspect-equipment', 'Inspect equipment', true, false, 2);
   ```

   Run this seed SQL in the Supabase dashboard, not from the Flutter app.
   Use test data only.
5. From the project root, run the app with your project URL and publishable
   key:

   ```sh
   flutter run \
     --dart-define=SUPABASE_URL=https://YOUR_PROJECT_ID.supabase.co \
     --dart-define=SUPABASE_PUBLISHABLE_KEY=YOUR_PUBLISHABLE_KEY
   ```

6. Sign in with the test user's email and password. The assigned sample job
   should appear in the workspace.

If the app opens straight to the dashboard, it is running in local demo mode:
check that **both** Dart defines were passed. If the signed-in workspace has no
jobs, verify the job's `assigned_to` value matches that user's UUID. See
[`supabase/README.md`](./supabase/README.md) for access-control and sync checks.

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
