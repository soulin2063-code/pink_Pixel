-- 0003_events.sql : events, event_themes, event_validations, committee_members, state machine, publication guard

-- ============================================================================
-- 1. Public events & themes (strict column & RLS controls)
-- ============================================================================

create table public.events (
  id uuid primary key default gen_random_uuid(),
  event_type_id uuid not null references public.event_types(id) on delete restrict,
  organizer_person_id uuid not null references private.persons(id) on delete restrict,
  institution_id uuid not null references public.institutions(id) on delete restrict,
  title_fr text not null check (length(trim(title_fr)) >= 5),
  title_en text,
  slug text not null unique,
  objectives text not null default '',
  venue text not null default '',
  starts_at timestamptz not null,
  ends_at timestamptz not null,
  call_opens_at timestamptz,
  call_closes_at timestamptz,
  submission_formats text[] not null default array['pdf'],
  reviewers_per_paper int not null default 2 check (reviewers_per_paper >= 1 and reviewers_per_paper <= 5),
  planned_budget bigint not null default 0 check (planned_budget >= 0),
  allocated_budget bigint check (allocated_budget is null or allocated_budget >= 0),
  budget_code text,
  currency text not null default 'DZD',
  status text not null default 'draft'
    check (status in ('draft', 'submitted', 'n2_approved', 'approved', 'returned')),
  call_status text not null default 'not_open'
    check (call_status in ('not_open', 'open', 'closed')),
  registration_status text not null default 'not_open'
    check (registration_status in ('not_open', 'open', 'closed')),
  phase text not null default 'upcoming'
    check (phase in ('upcoming', 'ended')),
  submission_counter int not null default 0 check (submission_counter >= 0),
  submitted_at timestamptz,
  approved_at timestamptz,
  ended_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check (ends_at >= starts_at),
  -- Publication guard constraint: approved requires budget_code and allocated_budget
  constraint events_approved_requires_budget
    check (
      status <> 'approved'
      or (
        budget_code is not null
        and length(trim(budget_code)) > 0
        and allocated_budget is not null
        and allocated_budget >= 0
      )
    )
);

create index events_organizer_idx on public.events (organizer_person_id);
create index events_institution_idx on public.events (institution_id);
create index events_status_idx on public.events (status);

alter table public.events enable row level security;

-- Explicit privileges: anon has NO direct access to public.events (must use v_public_events / get_public_event).
-- Authenticated can only select non-sensitive columns via RLS, and CANNOT update status/call_status/registration_status/phase directly.
revoke all on table public.events from public, anon, authenticated;
grant select (
  id, event_type_id, institution_id, title_fr, title_en, slug, objectives, venue,
  starts_at, ends_at, call_opens_at, call_closes_at, submission_formats,
  reviewers_per_paper, planned_budget, allocated_budget, budget_code, currency,
  status, call_status, registration_status, phase, submitted_at, approved_at, ended_at,
  created_at, updated_at
) on public.events to authenticated;
grant all on table public.events to service_role;

create table public.event_themes (
  id uuid primary key default gen_random_uuid(),
  event_id uuid not null references public.events(id) on delete cascade,
  title text not null check (length(trim(title)) >= 2),
  sort_order int not null default 0,
  created_at timestamptz not null default now()
);

create index event_themes_event_idx on public.event_themes (event_id, sort_order);

alter table public.event_themes enable row level security;
revoke all on table public.event_themes from public, anon, authenticated;
grant select (id, event_id, title, sort_order) on public.event_themes to anon, authenticated;
grant all on table public.event_themes to service_role;

-- ============================================================================
-- 2. Private validations & committee members
-- ============================================================================

create table private.event_validations (
  id uuid primary key default gen_random_uuid(),
  event_id uuid not null references public.events(id) on delete cascade,
  level text not null check (level in ('N2', 'N3')),
  decision text not null check (decision in ('approved', 'returned')),
  opinion text,
  reason text,
  allocated_amount bigint check (allocated_amount is null or allocated_amount >= 0),
  allocated_resources text,
  budget_code text,
  validator_person_id uuid not null references private.persons(id) on delete restrict,
  created_at timestamptz not null default now(),
  check (decision <> 'returned' or (reason is not null and length(trim(reason)) >= 10))
);

create index event_validations_event_idx on private.event_validations (event_id, created_at);

revoke all on table private.event_validations from public, anon, authenticated;
grant select, insert, update, delete on table private.event_validations to service_role;

create table private.committee_members (
  id uuid primary key default gen_random_uuid(),
  event_id uuid not null references public.events(id) on delete cascade,
  person_id uuid references private.persons(id) on delete set null,
  full_name text not null,
  email text not null,
  role text not null check (role in ('chair', 'reviewer')),
  is_external boolean not null default false,
  institution_id uuid references public.institutions(id) on delete set null,
  affiliation_text text not null default '',
  invite_token_hash text,
  invited_at timestamptz,
  accepted_at timestamptz,
  created_at timestamptz not null default now()
);

create unique index committee_members_event_email_uq
  on private.committee_members (event_id, lower(email));
create index committee_members_person_idx on private.committee_members (person_id);
create index committee_members_token_idx on private.committee_members (invite_token_hash)
  where invite_token_hash is not null;

revoke all on table private.committee_members from public, anon, authenticated;
grant select, insert, update, delete on table private.committee_members to service_role;

-- ============================================================================
-- 3. RLS policies on public.events & public.event_themes
-- ============================================================================

create policy events_authenticated_read on public.events
  for select to authenticated
  using (
    status = 'approved'
    or organizer_person_id = private.current_person_id()
    or private.has_role('N3', null)
    or private.has_role('ADMIN', null)
    or private.has_role('N2', institution_id)
    or private.has_role('N1', institution_id)
    or private.has_role('A2', institution_id)
    or private.has_role('N4', institution_id)
    or exists (
      select 1
      from private.committee_members cm
      where cm.event_id = events.id
        and cm.person_id = private.current_person_id()
    )
  );

create policy event_themes_public_read on public.event_themes
  for select to anon
  using (
    exists (
      select 1
      from public.events e
      where e.id = event_themes.event_id
        and e.status = 'approved'
    )
  );

create policy event_themes_authenticated_read on public.event_themes
  for select to authenticated
  using (
    exists (
      select 1
      from public.events e
      where e.id = event_themes.event_id
        and (
          e.status = 'approved'
          or e.organizer_person_id = private.current_person_id()
          or private.has_role('N3', null)
          or private.has_role('ADMIN', null)
          or private.has_role('N2', e.institution_id)
          or private.has_role('N1', e.institution_id)
          or exists (
            select 1
            from private.committee_members cm
            where cm.event_id = e.id
              and cm.person_id = private.current_person_id()
          )
        )
    )
  );

-- ============================================================================
-- 4. State machine trigger (plan §9) & publication guard
-- ============================================================================

create or replace function private.enforce_event_transition()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  -- Allow demo reset when transaction-local flag is set by postgres/service_role
  if current_setting('app.resetting_demo', true) = 'on' then
    return new;
  end if;

  if tg_op = 'INSERT' then
    if new.status <> 'draft' or new.call_status <> 'not_open'
       or new.registration_status <> 'not_open' or new.phase <> 'upcoming' then
      raise exception 'new event must start in draft/not_open/upcoming' using errcode = '42501';
    end if;
    return new;
  end if;

  -- Status transitions
  if new.status is distinct from old.status then
    if not (
      (old.status = 'draft'       and new.status = 'submitted') or
      (old.status = 'submitted'   and new.status in ('n2_approved', 'returned')) or
      (old.status = 'n2_approved' and new.status in ('approved', 'returned')) or
      (old.status = 'returned'    and new.status = 'submitted')
    ) then
      raise exception 'invalid event status transition: % -> %', old.status, new.status
        using errcode = '22023';
    end if;

    if new.status = 'approved' then
      if not exists (
        select 1
        from private.event_validations ev
        where ev.event_id = new.id
          and ev.level = 'N3'
          and ev.decision = 'approved'
      ) then
        raise exception 'approval requires N3 validation row' using errcode = '42501';
      end if;
    end if;
  end if;

  -- Operational flags require approved status
  if new.call_status is distinct from old.call_status then
    if new.status <> 'approved' then
      raise exception 'call_status cannot change before event approval' using errcode = '42501';
    end if;
    if not (
      (old.call_status = 'not_open' and new.call_status = 'open') or
      (old.call_status = 'open'     and new.call_status = 'closed')
    ) then
      raise exception 'invalid call_status transition: % -> %', old.call_status, new.call_status
        using errcode = '22023';
    end if;
  end if;

  if new.registration_status is distinct from old.registration_status then
    if new.status <> 'approved' then
      raise exception 'registration_status cannot change before event approval' using errcode = '42501';
    end if;
    if not (
      (old.registration_status = 'not_open' and new.registration_status = 'open') or
      (old.registration_status = 'open'     and new.registration_status = 'closed')
    ) then
      raise exception 'invalid registration_status transition: % -> %',
        old.registration_status, new.registration_status using errcode = '22023';
    end if;
  end if;

  if new.phase is distinct from old.phase then
    if new.status <> 'approved' then
      raise exception 'phase cannot change before event approval' using errcode = '42501';
    end if;
    if not (old.phase = 'upcoming' and new.phase = 'ended') then
      raise exception 'invalid phase transition: % -> %', old.phase, new.phase
        using errcode = '22023';
    end if;
  end if;

  new.updated_at := now();
  return new;
end $$;

revoke all on function private.enforce_event_transition() from public, anon, authenticated;

create trigger trg_enforce_event_transition
  before insert or update on public.events
  for each row execute function private.enforce_event_transition();

-- ============================================================================
-- 5. Public view v_public_events (approved events only, explicit columns)
-- ============================================================================

create or replace view public.v_public_events as
select
  e.id,
  e.slug,
  e.title_fr,
  e.title_en,
  e.objectives,
  e.venue,
  e.starts_at,
  e.ends_at,
  e.call_opens_at,
  e.call_closes_at,
  e.submission_formats,
  e.call_status,
  e.registration_status,
  e.phase,
  e.currency,
  e.approved_at,
  et.code as event_type_code,
  et.name_fr as event_type_fr,
  et.name_en as event_type_en,
  et.has_call_for_papers,
  et.has_paid_registration,
  i.name as institution_name
from public.events e
join public.event_types et on et.id = e.event_type_id
join public.institutions i on i.id = e.institution_id
where e.status = 'approved';

revoke all on public.v_public_events from public, anon, authenticated;
grant select on public.v_public_events to anon, authenticated, service_role;
