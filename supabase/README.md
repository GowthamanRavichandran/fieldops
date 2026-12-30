# Supabase setup and access checks

1. Create a Supabase project and apply the SQL migration in
   `migrations/20261230160000_fieldops_access.sql`.
2. Create two technician accounts with Supabase Auth.
3. Add jobs whose `assigned_to` values are the technicians' Auth user IDs, plus
   their checklist rows.
4. Run FieldOps with `SUPABASE_URL` and `SUPABASE_PUBLISHABLE_KEY` Dart defines.
   Never put a `service_role` key in the app.

The migration grants authenticated users only `SELECT` and narrowly scoped
`UPDATE` permissions. RLS filters jobs and checklist items through
`auth.uid()`. It does not grant technicians permission to insert or delete
jobs. A database trigger also rejects invalid status transitions and completion
while required checklist items remain incomplete.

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

-- Updating an assigned job should affect one row.
update public.jobs
set status = 'inProgress'
where id = '<TECHNICIAN_A_JOB_ID>';

-- Updating another technician's job should affect zero rows.
update public.jobs
set status = 'inProgress'
where id = '<TECHNICIAN_B_JOB_ID>';

-- Checklist rows should follow the same assignment boundary.
select job_id, id from public.checklist_items;

rollback;
```

Also verify that trying to mark a job completed while a required checklist item
is incomplete is rejected by the database trigger. Roll back all verification
updates after testing.
