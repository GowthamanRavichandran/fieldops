# Supabase setup and access checks

1. Create a Supabase project and apply both SQL migrations in `migrations/` in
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
