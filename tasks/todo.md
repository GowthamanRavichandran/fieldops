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

- [ ] **Task 2 — Add authenticated Supabase access**
  - Confirm Supabase and configure a project before implementation.
  - Add auth/session handling and backend-enforced technician access policies.
  - Dependencies: Task 1.

## Phase 3: Offline synchronization

- [ ] **Task 3 — Add a persistent sync outbox**
  - Queue local edits transactionally; implement retry, idempotency, and
    explicit conflict handling.
  - Dependencies: Tasks 1 and 2.

## Phase 4: Job evidence

- [ ] **Task 4 — Add notes and photo attachments**
  - Persist evidence metadata offline and make file upload retryable and
    authorization-scoped.
  - Dependencies: Tasks 1, 2, and 3.

## Phase 5: Portfolio readiness

- [ ] **Task 5 — Add CI and finish portfolio presentation**
  - Run format, analysis, tests, and Android build in CI; add screenshots and
    setup/architecture documentation.
  - Dependencies: Tasks 1 through 4.
