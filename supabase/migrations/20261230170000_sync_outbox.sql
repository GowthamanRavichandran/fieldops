alter table public.jobs
  add column revision integer not null default 1 check (revision > 0);

create table public.job_sync_operations (
  user_id uuid not null references auth.users (id) on delete cascade,
  operation_id uuid not null,
  job_id text not null references public.jobs (id) on delete cascade,
  result jsonb not null,
  created_at timestamptz not null default now(),
  primary key (user_id, operation_id)
);

alter table public.job_sync_operations enable row level security;
revoke all on public.job_sync_operations from anon, authenticated;
revoke update (status) on public.jobs from authenticated;
revoke update (is_completed) on public.checklist_items from authenticated;

create function public.apply_job_sync_operation(
  p_operation_id uuid,
  p_job_id text,
  p_expected_revision integer,
  p_payload jsonb
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := auth.uid();
  v_job public.jobs%rowtype;
  v_result jsonb;
  v_snapshot jsonb;
  v_status text;
  v_new_revision integer;
  v_checklist_count integer;
  v_unique_checklist_count integer;
  v_server_checklist_count integer;
begin
  if v_user_id is null then
    raise exception 'Authentication is required';
  end if;

  if p_operation_id is null
    or p_job_id is null
    or p_expected_revision is null
    or p_expected_revision <= 0
  then
    raise exception 'Invalid sync operation metadata';
  end if;

  if jsonb_typeof(p_payload) <> 'object'
    or jsonb_typeof(p_payload -> 'checklist') is distinct from 'array'
    or jsonb_typeof(p_payload -> 'status') is distinct from 'string'
  then
    raise exception 'Invalid sync payload';
  end if;

  select operation.result
    into v_result
    from public.job_sync_operations as operation
    where operation.user_id = v_user_id
      and operation.operation_id = p_operation_id;
  if found then
    return v_result;
  end if;

  select job.*
    into v_job
    from public.jobs as job
    where job.id = p_job_id
      and job.assigned_to = v_user_id
    for update;
  if not found then
    raise exception 'Job is unavailable';
  end if;

  select operation.result
    into v_result
    from public.job_sync_operations as operation
    where operation.user_id = v_user_id
      and operation.operation_id = p_operation_id;
  if found then
    return v_result;
  end if;

  if v_job.revision <> p_expected_revision then
    select
      (to_jsonb(job) - 'assigned_to')
      || jsonb_build_object(
        'checklist',
        coalesce(
          (
            select jsonb_agg(to_jsonb(item) order by item.sort_order)
            from public.checklist_items as item
            where item.job_id = job.id
          ),
          '[]'::jsonb
        )
      )
      into v_snapshot
      from public.jobs as job
      where job.id = p_job_id;

    v_result := jsonb_build_object(
      'outcome', 'conflict',
      'revision', v_job.revision,
      'server_job', v_snapshot
    );
    insert into public.job_sync_operations (user_id, operation_id, job_id, result)
      values (v_user_id, p_operation_id, p_job_id, v_result);
    return v_result;
  end if;

  v_status := p_payload ->> 'status';
  if v_status is null
    or v_status not in ('scheduled', 'inProgress', 'completed')
  then
    raise exception 'Invalid job status';
  end if;

  select count(*), count(distinct item.id)
    into v_checklist_count, v_unique_checklist_count
    from jsonb_to_recordset(p_payload -> 'checklist')
      as item(id text, is_completed boolean);
  select count(*)
    into v_server_checklist_count
    from public.checklist_items as item
    where item.job_id = p_job_id;
  if v_checklist_count <> v_unique_checklist_count
    or v_checklist_count <> v_server_checklist_count
    or exists (
      select 1
      from jsonb_to_recordset(p_payload -> 'checklist')
        as requested(id text, is_completed boolean)
      where requested.id is null
        or requested.is_completed is null
        or not exists (
          select 1
          from public.checklist_items as existing
          where existing.job_id = p_job_id
            and existing.id = requested.id
        )
    )
  then
    raise exception 'Checklist does not match the assigned job';
  end if;

  update public.checklist_items as item
    set is_completed = requested.is_completed
    from jsonb_to_recordset(p_payload -> 'checklist')
      as requested(id text, is_completed boolean)
    where item.job_id = p_job_id
      and item.id = requested.id;

  update public.jobs as job
    set status = v_status,
        revision = job.revision + 1
    where job.id = p_job_id
    returning job.revision into v_new_revision;

  v_result := jsonb_build_object(
    'outcome', 'applied',
    'revision', v_new_revision,
    'server_job', null
  );
  insert into public.job_sync_operations (user_id, operation_id, job_id, result)
    values (v_user_id, p_operation_id, p_job_id, v_result);
  return v_result;
end;
$$;

revoke all on function public.apply_job_sync_operation(uuid, text, integer, jsonb)
  from public, anon;
grant execute on function public.apply_job_sync_operation(uuid, text, integer, jsonb)
  to authenticated;
