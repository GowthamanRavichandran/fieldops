# FieldOps implementation checklist

## Phase 1: Durable local data

- [x] **Task 1 — Replace preference storage with Drift**
  - Add versioned jobs and checklist tables while preserving the repository
    boundary.
  - Add migration and persistence tests; verify the existing workflow.
  - Dependencies: none.
  - Verified: disk reopen persistence, v1-to-v2 data-preserving migration,
    full `flutter test`, and `flutter analyze`.

## Phase 2: Backend and access control

- [x] **Task 2 — Add authenticated Supabase access**
  - Supabase selected; configure a project before live verification.
  - Add auth/session handling and backend-enforced technician access policies.
  - Dependencies: Task 1.
  - Implemented: auth screen, Supabase adapters, RLS migration, and documented
    manual policy checks. A live project is still needed for end-to-end RLS
    verification.

## Phase 3: Offline synchronization

- [x] **Task 3 — Add a persistent sync outbox**
  - Queue local edits transactionally; implement retry, idempotency, and
    explicit conflict handling.
  - Dependencies: Tasks 1 and 2.
  - Verified: disk-reopen queue persistence, retry/idempotency behavior, both
    conflict-resolution choices, `flutter test`, and `flutter analyze`.
  - Live Supabase execution still requires applying both migrations to a
    configured project.

## Phase 4: Job evidence

- [x] **Task 4 — Add notes and photo attachments**
  - Persist evidence metadata offline and make file upload retryable and
    authorization-scoped.
  - Dependencies: Tasks 1, 2, and 3.
  - Verified: local persistence, photo validation, upload retry behavior,
    Supabase adapter, widget tests, `flutter test`, and `flutter analyze`.
  - Live Supabase Storage/RLS checks still require a configured project.

## Phase 5: Portfolio readiness

- [x] **Task 5 — Add CI and finish portfolio presentation**
  - Run format, analysis, tests, and Android build in CI; add a real dashboard
    screenshot and setup/architecture documentation.
  - Dependencies: Tasks 1 through 4.
  - Verified locally with format, analysis, full tests, Android debug build,
    and iOS simulator build. GitHub Actions has not run because no remote is
    configured.
