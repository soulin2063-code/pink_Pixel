-- 0007_submissions.sql : T2.1 submissions (no identity), review_criteria, private authors/files/assignments/reviews, storage bucket

-- ============================================================================
-- 1. Public tables (NO identity columns on submissions!)
-- ============================================================================

create table public.submissions (
  id uuid primary key default gen_random_uuid(),
  event_id uuid not null references public.events(id) on delete cascade,
  theme_id uuid references public.event_themes(id) on delete set null,
  number text not null unique,
  title text not null check (length(trim(title)) >= 5),
  abstract text not null check (length(trim(abstract)) >= 20),
  keywords text[] not null default '{}',
  status text not null default 'submitted'
    check (status in ('submitted', 'under_review', 'needs_manual_assignment', 'accepted', 'rejected', 'minor_revision')),
  decision text check (decision in ('accepted', 'rejected', 'minor_revision')),
  decision_comment text,
  decided_at timestamptz,
  report_released_at timestamptz,
  version int not null default 1 check (version >= 1),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index submissions_event_idx on public.submissions (event_id, status);

alter table public.submissions enable row level security;
-- No direct table access for anon or authenticated: all access goes through strict explicit-column RPCs.
revoke all on table public.submissions from public, anon, authenticated;
grant all on table public.submissions to service_role;

create table public.review_criteria (
  id uuid primary key default gen_random_uuid(),
  event_id uuid not null references public.events(id) on delete cascade,
  label text not null,
  weight int not null check (weight > 0 and weight <= 100),
  sort_order int not null default 0,
  created_at timestamptz not null default now()
);

create index review_criteria_event_idx on public.review_criteria (event_id, sort_order);

alter table public.review_criteria enable row level security;
revoke all on table public.review_criteria from public, anon, authenticated;
grant select (id, event_id, label, weight, sort_order) on public.review_criteria to authenticated;
grant all on table public.review_criteria to service_role;

create policy review_criteria_auth_read on public.review_criteria
  for select to authenticated
  using (true);

create or replace function private.seed_default_review_criteria(p_event_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if not exists (select 1 from public.review_criteria where event_id = p_event_id) then
    insert into public.review_criteria (event_id, label, weight, sort_order) values
      (p_event_id, 'Originalité', 30, 1),
      (p_event_id, 'Qualité scientifique', 30, 2),
      (p_event_id, 'Clarté', 20, 3),
      (p_event_id, 'Pertinence', 20, 4);
  end if;
end $$;

revoke all on function private.seed_default_review_criteria(uuid) from public, anon, authenticated;

-- ============================================================================
-- 2. Private double-blind tables
-- ============================================================================

create table private.submission_authors (
  id uuid primary key default gen_random_uuid(),
  submission_id uuid not null references public.submissions(id) on delete cascade,
  person_id uuid references private.persons(id) on delete set null,
  submitter_person_id uuid not null references private.persons(id) on delete restrict,
  full_name text not null,
  email text not null,
  institution_id uuid references public.institutions(id) on delete set null,
  affiliation_text text not null default '',
  affiliation_unknown boolean not null default false,
  is_corresponding boolean not null default false,
  author_order int not null default 1,
  created_at timestamptz not null default now()
);

create index submission_authors_sub_idx on private.submission_authors (submission_id, author_order);
create index submission_authors_submitter_idx on private.submission_authors (submitter_person_id);
create index submission_authors_person_idx on private.submission_authors (person_id);

revoke all on table private.submission_authors from public, anon, authenticated;
grant select, insert, update, delete on table private.submission_authors to service_role;

create table private.submission_files (
  id uuid primary key default gen_random_uuid(),
  submission_id uuid not null references public.submissions(id) on delete cascade,
  kind text not null check (kind in ('original', 'anonymized')),
  bucket text not null default 'submissions',
  object_path text not null unique,
  version int not null default 1,
  uploaded_by_person_id uuid not null references private.persons(id) on delete restrict,
  anon_verified_at timestamptz,
  anon_verified_by uuid references private.persons(id) on delete set null,
  created_at timestamptz not null default now()
);

create index submission_files_sub_idx on private.submission_files (submission_id, kind, version desc);

revoke all on table private.submission_files from public, anon, authenticated;
grant select, insert, update, delete on table private.submission_files to service_role;

create table private.review_assignments (
  id uuid primary key default gen_random_uuid(),
  submission_id uuid not null references public.submissions(id) on delete cascade,
  member_id uuid not null references private.committee_members(id) on delete cascade,
  status text not null default 'assigned' check (status in ('assigned', 'submitted')),
  due_at timestamptz,
  reminders_sent int not null default 0,
  last_reminded_at timestamptz,
  assigned_at timestamptz not null default now(),
  unique (submission_id, member_id)
);

create index review_assignments_member_idx on private.review_assignments (member_id, status);
create index review_assignments_sub_idx on private.review_assignments (submission_id);

revoke all on table private.review_assignments from public, anon, authenticated;
grant select, insert, update, delete on table private.review_assignments to service_role;

create or replace function private.protect_assignment_keys()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if new.submission_id is distinct from old.submission_id
     or new.member_id is distinct from old.member_id then
    raise exception 'cannot change submission_id or member_id on review_assignment' using errcode = '42501';
  end if;
  return new;
end $$;

revoke all on function private.protect_assignment_keys() from public, anon, authenticated;

create trigger trg_protect_assignment_keys
  before update on private.review_assignments
  for each row execute function private.protect_assignment_keys();

create table private.reviews (
  id uuid primary key default gen_random_uuid(),
  assignment_id uuid not null unique references private.review_assignments(id) on delete cascade,
  scores jsonb not null,
  overall_score numeric(5,2) not null check (overall_score >= 0 and overall_score <= 10),
  comment_to_authors text not null default '',
  confidential_comment text not null default '',
  submitted_at timestamptz not null default now()
);

revoke all on table private.reviews from public, anon, authenticated;
grant select, insert, update, delete on table private.reviews to service_role;

-- ============================================================================
-- 3. Private Storage bucket 'submissions' (INSERT own folder only; NO SELECT/LIST)
-- ============================================================================

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('submissions', 'submissions', false, 20971520, array['application/pdf'])
on conflict (id) do nothing;

drop policy if exists submissions_insert_own_folder on storage.objects;
create policy submissions_insert_own_folder on storage.objects
  for insert to authenticated
  with check (
    bucket_id = 'submissions'
    and (storage.foldername(name))[1] = auth.uid()::text
  );
