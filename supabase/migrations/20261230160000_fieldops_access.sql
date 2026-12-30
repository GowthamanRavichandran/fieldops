create table public.jobs (
  id text primary key,
  code text not null,
  customer_name text not null,
  service_type text not null,
  address text not null,
  scheduled_at timestamptz not null,
  duration_minutes integer not null check (duration_minutes > 0),
  status text not null check (status in ('scheduled', 'inProgress', 'completed')),
  customer_note text,
  assigned_to uuid not null references auth.users (id) on delete cascade
);

create index jobs_assigned_schedule_idx
  on public.jobs (assigned_to, scheduled_at);

create table public.checklist_items (
  job_id text not null references public.jobs (id) on delete cascade,
  id text not null,
  title text not null,
  is_required boolean not null default true,
  is_completed boolean not null default false,
  sort_order integer not null default 0,
  primary key (job_id, id)
);

alter table public.jobs enable row level security;
alter table public.checklist_items enable row level security;

revoke all on public.jobs from anon, authenticated;
revoke all on public.checklist_items from anon, authenticated;

grant select on public.jobs to authenticated;
grant update (status) on public.jobs to authenticated;
grant select on public.checklist_items to authenticated;
grant update (is_completed) on public.checklist_items to authenticated;

create policy "Technicians can read assigned jobs"
on public.jobs
for select
to authenticated
using (assigned_to = (select auth.uid()));

create policy "Technicians can update assigned jobs"
on public.jobs
for update
to authenticated
using (assigned_to = (select auth.uid()))
with check (assigned_to = (select auth.uid()));

create policy "Technicians can read assigned checklist items"
on public.checklist_items
for select
to authenticated
using (
  exists (
    select 1
    from public.jobs
    where jobs.id = checklist_items.job_id
      and jobs.assigned_to = (select auth.uid())
  )
);

create policy "Technicians can update assigned checklist items"
on public.checklist_items
for update
to authenticated
using (
  exists (
    select 1
    from public.jobs
    where jobs.id = checklist_items.job_id
      and jobs.assigned_to = (select auth.uid())
  )
)
with check (
  exists (
    select 1
    from public.jobs
    where jobs.id = checklist_items.job_id
      and jobs.assigned_to = (select auth.uid())
  )
);

create function public.enforce_job_status_transition()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if new.status = old.status then
    return new;
  end if;

  if old.status = 'scheduled' and new.status = 'inProgress' then
    return new;
  end if;

  if old.status = 'inProgress' and new.status = 'completed' then
    if exists (
      select 1
      from public.checklist_items
      where job_id = new.id
        and is_required
        and not is_completed
    ) then
      raise exception 'Required checklist items must be completed first';
    end if;
    return new;
  end if;

  raise exception 'Invalid job status transition';
end;
$$;

create trigger jobs_enforce_status_transition
before update of status on public.jobs
for each row
execute function public.enforce_job_status_transition();
