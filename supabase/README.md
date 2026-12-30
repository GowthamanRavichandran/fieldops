# Supabase setup and access checks

1. Create a Supabase project and apply all SQL migrations in `migrations/` in
   timestamp order.
2. Create two technician accounts with Supabase Auth.
3. Add jobs whose `assigned_to` values are the technicians' Auth user IDs, plus
   their checklist rows.
4. Run FieldOps with `SUPABASE_URL` and `SUPABASE_PUBLISHABLE_KEY` Dart defines.
   Never put a `service_role` key in the app.

RLS filters job and checklist reads through `auth.uid()`. The sync migration
revokes direct job/checklist updates and grants authenticated users access to
the revision-aware `apply_job_sync_operation` RPC only. The RPC applies
checklist and status updates atomically, records operation IDs for idempotent
retries, and returns a server snapshot when the submitted revision is stale. A
database trigger rejects invalid status transitions and completion while
required checklist items remain incomplete.

The evidence migration adds technician notes and photos with the same assigned
job boundary. The `job-evidence` bucket is private and limited to JPEG, PNG,
and WebP files up to 5 MiB. The app also validates image signatures before
persisting photos; local metadata and photo files remain queued when offline.
Storage uploads use stable object paths and upsert so retrying after an
interrupted response does not create duplicate photos.

## Manual RLS verification

Run the following checks in a transaction using two real test accounts and
their UUIDs. Replace the placeholders with test data, not production customer
data:

```sql
begin;
set local role authenticated;
select set_config('request.jwt.claim.sub', '<TECHNICIAN_A_UUID>', true);

-- This technician should see only their assigned jobs.
select id, assigned_to from public.jobs;

-- Direct updates should fail; edits must use the sync RPC.
update public.jobs
set status = 'inProgress'
where id = '<TECHNICIAN_A_JOB_ID>';

-- The RPC for another technician's job should be rejected.
select public.apply_job_sync_operation(
  gen_random_uuid(),
  '<TECHNICIAN_B_JOB_ID>',
  1,
  '{"status":"scheduled","checklist":[]}'::jsonb
);

-- Checklist rows should follow the same assignment boundary.
select job_id, id from public.checklist_items;

rollback;
```

Also verify that trying to mark a job completed while a required checklist item
is incomplete is rejected by the database trigger. Roll back all verification
updates after testing.

To confirm idempotency, call the RPC twice with the same operation UUID and
payload. The second call should return the first result without applying a
second revision increment. To confirm conflict handling, submit a stale
`p_expected_revision` and check for `outcome = 'conflict'` with a server
snapshot.

For evidence access, verify that an assigned technician can insert a note and
upload a photo only after inserting its matching `job_evidence` row. Confirm
that a different technician cannot read the row or access the private object,
and that direct anonymous requests are denied.
