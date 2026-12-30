create table public.job_evidence (
  id uuid primary key,
  user_id uuid not null references auth.users (id) on delete cascade,
  job_id text not null references public.jobs (id) on delete cascade,
  kind text not null check (kind in ('note', 'photo')),
  note text,
  content_type text,
  file_size integer not null,
  storage_path text unique,
  state text not null check (state in ('pending', 'uploaded')),
  created_at timestamptz not null default now(),
  check (
    (kind = 'note'
      and note is not null
      and length(note) between 1 and 2000
      and content_type is null
      and file_size = 0
      and storage_path is null
      and state = 'uploaded')
    or
    (kind = 'photo'
      and note is null
      and content_type in ('image/jpeg', 'image/png', 'image/webp')
      and file_size between 1 and 5242880
      and storage_path is not null)
  )
);

create index job_evidence_owner_job_created_idx
  on public.job_evidence (user_id, job_id, created_at);

alter table public.job_evidence enable row level security;
revoke all on public.job_evidence from anon, authenticated;
grant select, insert on public.job_evidence to authenticated;
grant update (state) on public.job_evidence to authenticated;

create policy "Technicians can read evidence for assigned jobs"
on public.job_evidence
for select
to authenticated
using (
  user_id = (select auth.uid())
  and exists (
    select 1
    from public.jobs
    where jobs.id = job_evidence.job_id
      and jobs.assigned_to = (select auth.uid())
  )
);

create policy "Technicians can add evidence to assigned jobs"
on public.job_evidence
for insert
to authenticated
with check (
  user_id = (select auth.uid())
  and exists (
    select 1
    from public.jobs
    where jobs.id = job_evidence.job_id
      and jobs.assigned_to = (select auth.uid())
  )
);

create policy "Technicians can update evidence upload state"
on public.job_evidence
for update
to authenticated
using (
  user_id = (select auth.uid())
  and exists (
    select 1
    from public.jobs
    where jobs.id = job_evidence.job_id
      and jobs.assigned_to = (select auth.uid())
  )
)
with check (
  user_id = (select auth.uid())
  and exists (
    select 1
    from public.jobs
    where jobs.id = job_evidence.job_id
      and jobs.assigned_to = (select auth.uid())
  )
);

insert into storage.buckets (
  id, name, public, file_size_limit, allowed_mime_types
) values (
  'job-evidence',
  'job-evidence',
  false,
  5242880,
  array['image/jpeg', 'image/png', 'image/webp']
)
on conflict (id) do update
set public = false,
    file_size_limit = excluded.file_size_limit,
    allowed_mime_types = excluded.allowed_mime_types;

create policy "Assigned technicians can upload job evidence photos"
on storage.objects
for insert
to authenticated
with check (
  bucket_id = 'job-evidence'
  and split_part(name, '/', 1) = (select auth.uid()::text)
  and exists (
    select 1
    from public.job_evidence as evidence
    join public.jobs on jobs.id = evidence.job_id
    where evidence.storage_path = name
      and evidence.kind = 'photo'
      and evidence.state = 'pending'
      and evidence.user_id = (select auth.uid())
      and jobs.assigned_to = (select auth.uid())
  )
);

create policy "Assigned technicians can replace pending job evidence photos"
on storage.objects
for update
to authenticated
using (
  bucket_id = 'job-evidence'
  and split_part(name, '/', 1) = (select auth.uid()::text)
  and exists (
    select 1
    from public.job_evidence as evidence
    join public.jobs on jobs.id = evidence.job_id
    where evidence.storage_path = name
      and evidence.kind = 'photo'
      and evidence.user_id = (select auth.uid())
      and jobs.assigned_to = (select auth.uid())
  )
)
with check (
  bucket_id = 'job-evidence'
  and split_part(name, '/', 1) = (select auth.uid()::text)
  and exists (
    select 1
    from public.job_evidence as evidence
    join public.jobs on jobs.id = evidence.job_id
    where evidence.storage_path = name
      and evidence.kind = 'photo'
      and evidence.user_id = (select auth.uid())
      and jobs.assigned_to = (select auth.uid())
  )
);

create policy "Assigned technicians can read uploaded job evidence photos"
on storage.objects
for select
to authenticated
using (
  bucket_id = 'job-evidence'
  and split_part(name, '/', 1) = (select auth.uid()::text)
  and exists (
    select 1
    from public.job_evidence as evidence
    join public.jobs on jobs.id = evidence.job_id
    where evidence.storage_path = name
      and evidence.kind = 'photo'
      and evidence.state = 'uploaded'
      and evidence.user_id = (select auth.uid())
      and jobs.assigned_to = (select auth.uid())
  )
);
