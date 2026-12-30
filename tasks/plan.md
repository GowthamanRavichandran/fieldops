# Implementation Plan: FieldOps

## Overview

Grow the current FieldOps technician MVP into a credible offline-first portfolio
app. The existing app supports seeded jobs, job status transitions, required
checklists, BLoC state, and local persistence. The next work should strengthen
the storage foundation before introducing authentication, remote sync, and job
evidence.

## Architecture decisions

- Replace `SharedPreferences` job storage with Drift/SQLite. Keep the existing
  repository boundary so screens and BLoC do not depend on database details.
- Treat the local database as the UI's source of truth. Persist a user action
  and its outbox operation atomically before reporting it as saved.
- Supabase is the proposed backend for authentication, PostgreSQL, and object
  storage. Confirm this choice and configure a project before implementing the
  integration. Never commit a service-role key or real customer data.
- Give each queued operation a stable ID and retry it idempotently. Do not
  silently overwrite server changes: detect revision conflicts and expose a
  refresh/review path.
- Keep demo mode available so reviewers can run the app without credentials.

## Task list

### Phase 1: Durable local data

#### Task 1: Replace preference storage with Drift — completed

Move jobs and checklist items into a versioned SQLite schema, preserving the
current `JobRepository` contract where practical.

**Acceptance criteria**

- Jobs and checklist changes survive app restarts.
- Job and checklist writes use a transaction where they must be consistent.
- A schema migration test covers at least one upgrade path.
- The UI and BLoC still work through the repository abstraction.

**Verification:** repository and migration tests, `flutter test`, and
`flutter analyze`.

**Dependencies:** None.

### Checkpoint: Local workflow

- Existing job status and required-checklist behavior passes against Drift.
- A fresh install still loads demo jobs when demo mode is enabled.

### Phase 2: Backend boundary and access control

#### Task 2: Add authenticated Supabase access — implemented

Define the remote job contract, sign-in/session handling, and database access
policies before syncing user data. Keep demo mode available.

**Acceptance criteria**

- A signed-in technician can only read and update jobs assigned to them.
- Authorization is enforced by backend policies, not only Flutter UI checks.
- Missing configuration produces a clear setup error; secrets are not in source
  control.

**Verification:** auth BLoC and widget tests, remote-row mapper tests,
documented SQL access checks, and `flutter analyze`. Live RLS verification
requires applying the migration to a Supabase project.

**Dependencies:** Task 1.

### Phase 3: Offline synchronization

#### Task 3: Add a persistent, retryable sync outbox — implemented

Queue local status and checklist edits in the same local transaction as the
user-facing update. Sync queued operations when the app is opened or the user
requests a retry. Each account has an isolated local cache and outbox.

**Acceptance criteria**

- Offline edits remain visible and survive process restarts.
- Failed operations remain queued and can be retried.
- Retrying an operation does not apply the same change twice.
- A conflicting server revision is surfaced for review instead of silently
  replacing local work.

**Verification:** Drift persistence/migration tests and deterministic fake
remote tests cover retry, stable operation IDs, revision conflicts, and both
conflict-resolution choices. `flutter test`, `flutter analyze`, and formatting
checks pass. A live Supabase project is still required to exercise the SQL RPC
and RLS policies end to end.

**Dependencies:** Tasks 1 and 2.

### Phase 4: Job evidence

#### Task 4: Add notes and photo attachments — implemented

Let technicians add notes and attach photos to a job. Store attachment metadata
locally and upload files through the sync pipeline.

**Acceptance criteria**

- Notes and attachment metadata remain available offline.
- Uploads have explicit queued, uploaded, and failed states.
- File type and size are checked before upload; failures have a retry action.
- Backend storage access follows the same user/job authorization boundary.

**Verification:** local persistence, photo validation, upload retry tests,
Supabase adapter and widget tests, `flutter test`, and `flutter analyze`.
Live Supabase Storage/RLS verification requires a configured project.

**Dependencies:** Tasks 1, 2, and 3.

### Phase 5: Portfolio readiness

#### Task 5: Add CI and finish the portfolio presentation — implemented

Automate formatting, analysis, tests, and an Android build. Refresh the README
with a real simulator screenshot, an architecture diagram, setup instructions,
and honest feature limitations.

**Acceptance criteria**

- CI runs format checks, `flutter analyze`, `flutter test`, and an Android
  debug build.
- README includes a dashboard screenshot and explains offline behavior and sync
  conflict handling.
- Demo mode works without any service credentials.
- No local secrets, generated build output, or real customer data are committed.

**Verification:** local format, analysis, full tests, Android debug build, and
iOS simulator build pass. GitHub Actions has not run because this workspace
has no remote configured; a fresh-clone setup check remains a manual follow-up.

**Dependencies:** Tasks 1 through 4.

## Risks and mitigations

| Risk | Impact | Mitigation |
|---|---|---|
| Key-value storage becomes difficult to migrate | High | Move to a versioned SQLite schema before adding remote sync |
| Duplicate sync after network retries | High | Stable operation IDs and idempotent server handling |
| Cross-technician job exposure | High | Backend-enforced row-level access policies and authorization tests |
| Scope grows into a full dispatch platform | Medium | Defer dispatcher/admin UI until the technician workflow is complete |
| Backend setup blocks local development | Medium | Keep seeded demo mode independent from remote configuration |

## Open setup requirement before live integration

- Supabase is confirmed. The project URL and publishable key are not configured
  in this workspace; add them as local Dart defines to test a real session.
- Apply the SQL migration and run the documented RLS checks before using real
  technician data. Never use a service-role key in the Flutter app.
