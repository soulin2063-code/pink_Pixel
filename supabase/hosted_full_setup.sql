-- R6 Full Hosted Setup (0001..0013 + seed.sql)

-- === 0001_schemas_privileges.sql ===
-- 0001_schemas_privileges.sql : private schema and restrictive default privileges
create schema if not exists private;

-- Private schema is strictly internal (never exposed to PostgREST or client roles)
revoke all on schema private from public, anon, authenticated;
grant usage on schema private to service_role;

-- Public schema: keep usage for API roles, forbid DDL by public
revoke create on schema public from public;
grant usage on schema public to anon, authenticated, service_role;

-- Ensure extensions schema is reachable for schema-qualified extensions.crypt / gen_random_bytes
grant usage on schema extensions to postgres, anon, authenticated, service_role;

-- Default privileges: no implicit EXECUTE, SELECT, INSERT, UPDATE, DELETE for public/anon/authenticated
alter default privileges in schema public revoke execute on functions from public, anon, authenticated;
alter default privileges in schema public revoke all on tables from public, anon, authenticated;
alter default privileges in schema public revoke all on sequences from public, anon, authenticated;

alter default privileges in schema private revoke execute on functions from public, anon, authenticated;
alter default privileges in schema private revoke all on tables from public, anon, authenticated;
alter default privileges in schema private revoke all on sequences from public, anon, authenticated;


-- === 0002_identity.sql ===
-- 0002_identity.sql : institutions, event_types, persons, person_roles, notifications, audit_log, helpers, rpc_my_roles

-- ============================================================================
-- 1. Public reference tables (no personal/identity data)
-- ============================================================================

create table public.institutions (
  id uuid primary key default gen_random_uuid(),
  code text unique,
  name text not null,
  aliases text[] not null default '{}',
  parent_id uuid references public.institutions(id) on delete restrict,
  kind text not null default 'university'
    check (kind in ('university', 'faculty', 'department', 'lab', 'external')),
  created_at timestamptz not null default now()
);

create index institutions_parent_idx on public.institutions (parent_id);

alter table public.institutions enable row level security;
revoke all on table public.institutions from public, anon, authenticated;
grant select (id, code, name, aliases, parent_id, kind) on public.institutions to anon, authenticated;
grant all on table public.institutions to service_role;

create policy institutions_public_read on public.institutions
  for select to anon, authenticated
  using (true);

create table public.event_types (
  id uuid primary key default gen_random_uuid(),
  code text not null unique,
  name_fr text not null,
  name_en text not null,
  has_call_for_papers boolean not null default true,
  requires_peer_review boolean not null default true,
  default_reviewers_count int not null default 2 check (default_reviewers_count >= 0),
  has_paid_registration boolean not null default true,
  created_at timestamptz not null default now()
);

alter table public.event_types enable row level security;
revoke all on table public.event_types from public, anon, authenticated;
grant select (
  id, code, name_fr, name_en,
  has_call_for_papers, requires_peer_review,
  default_reviewers_count, has_paid_registration
) on public.event_types to anon, authenticated;
grant all on table public.event_types to service_role;

create policy event_types_public_read on public.event_types
  for select to anon, authenticated
  using (true);

-- Seed 4 standard scientific event types
insert into public.event_types (
  id, code, name_fr, name_en,
  has_call_for_papers, requires_peer_review, default_reviewers_count, has_paid_registration
) values
  ('10000000-0000-0000-0000-000000000001', 'conference', 'Conférence scientifique', 'Scientific Conference', true, true, 2, true),
  ('10000000-0000-0000-0000-000000000002', 'study_day',  'Journée d''étude',        'Study Day',             true, true, 2, true),
  ('10000000-0000-0000-0000-000000000003', 'workshop',   'Atelier',                  'Workshop',              false, false, 0, true),
  ('10000000-0000-0000-0000-000000000004', 'seminar',    'Séminaire',                'Seminar',               false, false, 0, false)
on conflict (code) do nothing;

-- ============================================================================
-- 2. Private identity, roles, notifications, and immutable audit_log
-- ============================================================================

create table private.persons (
  id uuid primary key default gen_random_uuid(),
  full_name text not null,
  email text not null,
  auth_user_id uuid unique references auth.users(id) on delete set null,
  institution_id uuid references public.institutions(id) on delete set null,
  affiliation_text text,
  phone text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create unique index persons_email_lower_uq on private.persons (lower(email));
create index persons_institution_idx on private.persons (institution_id);

revoke all on table private.persons from public, anon, authenticated;
grant select, insert, update, delete on table private.persons to service_role;

create table private.person_roles (
  id uuid primary key default gen_random_uuid(),
  person_id uuid not null references private.persons(id) on delete cascade,
  role text not null check (role in ('A2', 'A3', 'ATS', 'N1', 'N2', 'N3', 'N4', 'ADMIN')),
  institution_id uuid references public.institutions(id) on delete restrict,
  valid_from timestamptz not null default now(),
  valid_to timestamptz,
  created_at timestamptz not null default now(),
  check (valid_to is null or valid_to > valid_from)
);

create unique index person_roles_uq
  on private.person_roles (
    person_id,
    role,
    coalesce(institution_id, '00000000-0000-0000-0000-000000000000'::uuid)
  );
create index person_roles_person_idx on private.person_roles (person_id);

revoke all on table private.person_roles from public, anon, authenticated;
grant select, insert, update, delete on table private.person_roles to service_role;

create table private.notifications (
  id uuid primary key default gen_random_uuid(),
  recipient_person_id uuid not null references private.persons(id) on delete cascade,
  recipient_email text,
  kind text not null,
  title text not null,
  body text not null,
  payload jsonb not null default '{}'::jsonb,
  read_at timestamptz,
  outbox_status text not null default 'queued'
    check (outbox_status in ('queued', 'sent', 'failed', 'skipped')),
  created_at timestamptz not null default now()
);

create index notifications_recipient_idx
  on private.notifications (recipient_person_id, created_at desc);

revoke all on table private.notifications from public, anon, authenticated;
grant select, insert, update, delete on table private.notifications to service_role;

create table private.audit_log (
  id uuid primary key default gen_random_uuid(),
  actor_person_id uuid references private.persons(id) on delete set null,
  actor_auth_uid uuid,
  action text not null,
  entity_type text not null,
  entity_id uuid,
  details jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now()
);

create index audit_log_entity_idx on private.audit_log (entity_type, entity_id, created_at);

revoke all on table private.audit_log from public, anon, authenticated;
grant select, insert on table private.audit_log to service_role;

-- Append-only enforcement (rejects UPDATE, DELETE, TRUNCATE even for service_role)
create or replace function private.audit_immutable()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  raise exception 'audit_log is append-only' using errcode = '42501';
end $$;

revoke all on function private.audit_immutable() from public, anon, authenticated;

create trigger audit_no_update_delete
  before update or delete on private.audit_log
  for each row execute function private.audit_immutable();

create trigger audit_no_truncate
  before truncate on private.audit_log
  for each statement execute function private.audit_immutable();

-- ============================================================================
-- 3. Private security & hierarchy helpers
-- ============================================================================

create or replace function private.institution_ancestors(p_id uuid)
returns setof uuid
language sql
stable
security definer
set search_path = ''
as $$
  with recursive tree as (
    select i.id, i.parent_id, 0 as depth
    from public.institutions i
    where i.id = p_id
    union all
    select p.id, p.parent_id, t.depth + 1
    from public.institutions p
    join tree t on t.parent_id = p.id
    where t.depth < 20
  )
  select id from tree;
$$;

revoke all on function private.institution_ancestors(uuid) from public, anon, authenticated;

create or replace function private.institution_root(p_id uuid)
returns uuid
language sql
stable
security definer
set search_path = ''
as $$
  with recursive tree as (
    select i.id, i.parent_id, 0 as depth
    from public.institutions i
    where i.id = p_id
    union all
    select p.id, p.parent_id, t.depth + 1
    from public.institutions p
    join tree t on t.parent_id = p.id
    where t.depth < 20
  )
  select id
  from tree
  order by depth desc
  limit 1;
$$;

revoke all on function private.institution_root(uuid) from public, anon, authenticated;

create or replace function private.current_person_id()
returns uuid
language sql
stable
security definer
set search_path = ''
as $$
  select p.id
  from private.persons p
  where p.auth_user_id = auth.uid()
  limit 1;
$$;

revoke all on function private.current_person_id() from public, anon, authenticated;

create or replace function private.has_role(p_role text, p_institution_id uuid default null)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from private.person_roles pr
    where pr.person_id = private.current_person_id()
      and pr.role = p_role
      and pr.valid_from <= now()
      and (pr.valid_to is null or pr.valid_to > now())
      and (
        p_institution_id is null
        or pr.institution_id is null
        or pr.institution_id in (select private.institution_ancestors(p_institution_id))
      )
  );
$$;

revoke all on function private.has_role(text, uuid) from public, anon, authenticated;

create or replace function private.log_audit(
  p_actor uuid,
  p_action text,
  p_entity text,
  p_entity_id uuid,
  p_details jsonb default '{}'::jsonb
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_id uuid;
begin
  insert into private.audit_log (
    actor_person_id,
    actor_auth_uid,
    action,
    entity_type,
    entity_id,
    details
  ) values (
    coalesce(p_actor, private.current_person_id()),
    auth.uid(),
    p_action,
    p_entity,
    p_entity_id,
    coalesce(p_details, '{}'::jsonb)
  )
  returning id into v_id;

  return v_id;
end $$;

revoke all on function private.log_audit(uuid, text, text, uuid, jsonb) from public, anon, authenticated;

-- ============================================================================
-- 4. Public RPC: rpc_my_roles()
-- ============================================================================

create or replace function public.rpc_my_roles()
returns table (
  person_id uuid,
  full_name text,
  email text,
  person_institution_id uuid,
  role text,
  institution_id uuid,
  institution_name text,
  valid_from timestamptz,
  valid_to timestamptz
)
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_person_id uuid;
begin
  if auth.uid() is null then
    raise exception 'forbidden' using errcode = '42501';
  end if;

  v_person_id := private.current_person_id();
  if v_person_id is null then
    raise exception 'person_not_found' using errcode = '42501';
  end if;

  return query
  select
    p.id as person_id,
    p.full_name,
    p.email,
    p.institution_id as person_institution_id,
    pr.role,
    pr.institution_id,
    i.name as institution_name,
    pr.valid_from,
    pr.valid_to
  from private.persons p
  left join private.person_roles pr
    on pr.person_id = p.id
   and pr.valid_from <= now()
   and (pr.valid_to is null or pr.valid_to > now())
  left join public.institutions i
    on i.id = pr.institution_id
  where p.id = v_person_id
  order by pr.role nulls last, i.name nulls last;
end $$;

revoke all on function public.rpc_my_roles() from public, anon;
grant execute on function public.rpc_my_roles() to authenticated;


-- === 0003_events.sql ===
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


-- === 0004_event_proposal_rpcs.sql ===
-- 0004_event_proposal_rpcs.sql : T1.2 upsert_event_draft, submit_event, rpc_my_events

create or replace function public.upsert_event_draft(
  p_event_id uuid default null,
  p_event_type_id uuid default null,
  p_institution_id uuid default null,
  p_title_fr text default null,
  p_title_en text default null,
  p_slug text default null,
  p_objectives text default '',
  p_venue text default '',
  p_starts_at timestamptz default null,
  p_ends_at timestamptz default null,
  p_planned_budget bigint default 0,
  p_reviewers_per_paper int default 2,
  p_themes text[] default null
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_person_id uuid;
  v_event_id uuid;
  v_existing public.events%rowtype;
  v_slug text;
  v_theme text;
  v_idx int := 0;
begin
  if auth.uid() is null then
    raise exception 'forbidden' using errcode = '42501';
  end if;
  v_person_id := private.current_person_id();
  if v_person_id is null then
    raise exception 'person_not_found' using errcode = '42501';
  end if;

  if p_event_id is not null then
    select * into v_existing from public.events where id = p_event_id;
    if not found then
      raise exception 'event_not_found' using errcode = 'P0002';
    end if;
    if v_existing.organizer_person_id <> v_person_id then
      raise exception 'forbidden' using errcode = '42501';
    end if;
    if v_existing.status not in ('draft', 'returned') then
      raise exception 'event_locked_in_status_%', v_existing.status using errcode = '42501';
    end if;
  end if;

  if p_institution_id is null then
    p_institution_id := v_existing.institution_id;
  end if;
  if not (
    private.has_role('A2', p_institution_id)
    or private.has_role('N4', p_institution_id)
  ) then
    raise exception 'organizer_role_required' using errcode = '42501';
  end if;

  if p_title_fr is null or length(trim(p_title_fr)) < 5 then
    raise exception 'title_fr_too_short' using errcode = '22023';
  end if;
  if p_starts_at is null or p_ends_at is null or p_ends_at < p_starts_at then
    raise exception 'invalid_event_dates' using errcode = '22023';
  end if;
  if p_planned_budget is null or p_planned_budget <= 0 then
    raise exception 'planned_budget_must_be_positive' using errcode = '22023';
  end if;

  if p_event_id is null then
    v_slug := nullif(trim(coalesce(p_slug, '')), '');
    if v_slug is null then
      v_slug := regexp_replace(lower(trim(p_title_fr)), '[^a-z0-9]+', '-', 'g');
      v_slug := trim(both '-' from v_slug);
      if length(v_slug) < 3 then
        v_slug := 'event';
      end if;
      v_slug := left(v_slug, 48) || '-' || encode(extensions.gen_random_bytes(3), 'hex');
    end if;

    insert into public.events (
      event_type_id, organizer_person_id, institution_id,
      title_fr, title_en, slug, objectives, venue,
      starts_at, ends_at, reviewers_per_paper, planned_budget, status
    ) values (
      p_event_type_id, v_person_id, p_institution_id,
      trim(p_title_fr), nullif(trim(coalesce(p_title_en, '')), ''),
      v_slug, coalesce(p_objectives, ''), coalesce(p_venue, ''),
      p_starts_at, p_ends_at, coalesce(p_reviewers_per_paper, 2), p_planned_budget, 'draft'
    )
    returning id into v_event_id;
  else
    update public.events
    set event_type_id = coalesce(p_event_type_id, event_type_id),
        institution_id = p_institution_id,
        title_fr = trim(p_title_fr),
        title_en = nullif(trim(coalesce(p_title_en, '')), ''),
        objectives = coalesce(p_objectives, objectives),
        venue = coalesce(p_venue, venue),
        starts_at = p_starts_at,
        ends_at = p_ends_at,
        reviewers_per_paper = coalesce(p_reviewers_per_paper, reviewers_per_paper),
        planned_budget = p_planned_budget
    where id = p_event_id
    returning id into v_event_id;
  end if;

  if p_themes is not null then
    delete from public.event_themes where event_id = v_event_id;
    foreach v_theme in array p_themes loop
      if length(trim(coalesce(v_theme, ''))) >= 2 then
        v_idx := v_idx + 1;
        insert into public.event_themes (event_id, title, sort_order)
        values (v_event_id, trim(v_theme), v_idx);
      end if;
    end loop;
  end if;

  return v_event_id;
end $$;

revoke all on function public.upsert_event_draft(
  uuid, uuid, uuid, text, text, text, text, text, timestamptz, timestamptz, bigint, int, text[]
) from public, anon;
grant execute on function public.upsert_event_draft(
  uuid, uuid, uuid, text, text, text, text, text, timestamptz, timestamptz, bigint, int, text[]
) to authenticated;

create or replace function public.submit_event(p_event_id uuid)
returns table (
  event_id uuid,
  receipt_number text,
  submitted_at timestamptz
)
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_person_id uuid;
  v_event public.events%rowtype;
  v_now timestamptz := now();
  v_receipt text;
  v_n2_person_id uuid;
begin
  if auth.uid() is null then
    raise exception 'forbidden' using errcode = '42501';
  end if;
  v_person_id := private.current_person_id();
  if v_person_id is null then
    raise exception 'person_not_found' using errcode = '42501';
  end if;

  select * into v_event from public.events where id = p_event_id for update;
  if not found then
    raise exception 'event_not_found' using errcode = 'P0002';
  end if;

  if v_event.organizer_person_id <> v_person_id then
    raise exception 'forbidden' using errcode = '42501';
  end if;

  if not (
    private.has_role('A2', v_event.institution_id)
    or private.has_role('N4', v_event.institution_id)
  ) then
    raise exception 'organizer_role_required' using errcode = '42501';
  end if;

  if v_event.status not in ('draft', 'returned') then
    raise exception 'event_must_be_draft_or_returned' using errcode = '22023';
  end if;

  if length(trim(v_event.title_fr)) < 5
     or length(trim(v_event.venue)) < 2
     or length(trim(v_event.objectives)) < 5
     or v_event.planned_budget <= 0
     or v_event.starts_at <= v_now
     or v_event.ends_at < v_event.starts_at then
    raise exception 'event_incomplete_or_past_dates' using errcode = '22023';
  end if;

  update public.events
  set status = 'submitted',
      submitted_at = v_now
  where id = p_event_id;

  v_receipt := 'REC-' || to_char(v_now at time zone 'Africa/Algiers', 'YYYYMMDD-HH24MISS')
    || '-' || upper(left(replace(p_event_id::text, '-', ''), 6));

  perform private.log_audit(
    v_person_id,
    'event_submitted',
    'event',
    p_event_id,
    jsonb_build_object('receipt_number', v_receipt, 'submitted_at', v_now)
  );

  for v_n2_person_id in
    select distinct pr.person_id
    from private.person_roles pr
    where pr.role = 'N2'
      and pr.valid_from <= v_now
      and (pr.valid_to is null or pr.valid_to > v_now)
      and (
        pr.institution_id is null
        or pr.institution_id in (select private.institution_ancestors(v_event.institution_id))
      )
  loop
    insert into private.notifications (
      recipient_person_id, kind, title, body, payload
    ) values (
      v_n2_person_id,
      'event_submitted',
      'Nouvelle manifestation à valider (N2)',
      'La manifestation "' || v_event.title_fr || '" a été soumise pour validation.',
      jsonb_build_object('event_id', p_event_id, 'receipt_number', v_receipt)
    );
  end loop;

  return query select p_event_id, v_receipt, v_now;
end $$;

revoke all on function public.submit_event(uuid) from public, anon;
grant execute on function public.submit_event(uuid) to authenticated;

create or replace function public.rpc_my_events()
returns table (
  id uuid,
  event_type_id uuid,
  event_type_fr text,
  institution_id uuid,
  institution_name text,
  title_fr text,
  title_en text,
  slug text,
  objectives text,
  venue text,
  starts_at timestamptz,
  ends_at timestamptz,
  planned_budget bigint,
  allocated_budget bigint,
  budget_code text,
  currency text,
  status text,
  call_status text,
  registration_status text,
  phase text,
  submitted_at timestamptz,
  approved_at timestamptz,
  latest_return_reason text
)
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_person_id uuid;
begin
  if auth.uid() is null then
    raise exception 'forbidden' using errcode = '42501';
  end if;
  v_person_id := private.current_person_id();
  if v_person_id is null then
    raise exception 'person_not_found' using errcode = '42501';
  end if;

  return query
  select
    e.id,
    e.event_type_id,
    et.name_fr as event_type_fr,
    e.institution_id,
    i.name as institution_name,
    e.title_fr,
    e.title_en,
    e.slug,
    e.objectives,
    e.venue,
    e.starts_at,
    e.ends_at,
    e.planned_budget,
    e.allocated_budget,
    e.budget_code,
    e.currency,
    e.status,
    e.call_status,
    e.registration_status,
    e.phase,
    e.submitted_at,
    e.approved_at,
    (
      select ev.reason
      from private.event_validations ev
      where ev.event_id = e.id
        and ev.decision = 'returned'
      order by ev.created_at desc
      limit 1
    ) as latest_return_reason
  from public.events e
  join public.event_types et on et.id = e.event_type_id
  join public.institutions i on i.id = e.institution_id
  where e.organizer_person_id = v_person_id
  order by e.created_at desc;
end $$;

revoke all on function public.rpc_my_events() from public, anon;
grant execute on function public.rpc_my_events() to authenticated;


-- === 0005_event_validation_rpcs.sql ===
-- 0005_event_validation_rpcs.sql : T1.3 N2/N3 validation inbox, timeline, and validate_event

create or replace function public.rpc_validation_inbox()
returns table (
  id uuid,
  event_type_fr text,
  institution_id uuid,
  institution_name text,
  organizer_name text,
  title_fr text,
  slug text,
  venue text,
  starts_at timestamptz,
  ends_at timestamptz,
  planned_budget bigint,
  allocated_budget bigint,
  budget_code text,
  status text,
  submitted_at timestamptz,
  can_validate_n2 boolean,
  can_validate_n3 boolean
)
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_person_id uuid;
begin
  if auth.uid() is null then
    raise exception 'forbidden' using errcode = '42501';
  end if;
  v_person_id := private.current_person_id();
  if v_person_id is null then
    raise exception 'person_not_found' using errcode = '42501';
  end if;

  if not (
    private.has_role('N1', null)
    or private.has_role('N2', null)
    or private.has_role('N3', null)
    or private.has_role('ADMIN', null)
  ) then
    raise exception 'validator_role_required' using errcode = '42501';
  end if;

  return query
  select
    e.id,
    et.name_fr as event_type_fr,
    e.institution_id,
    i.name as institution_name,
    org.full_name as organizer_name,
    e.title_fr,
    e.slug,
    e.venue,
    e.starts_at,
    e.ends_at,
    e.planned_budget,
    e.allocated_budget,
    e.budget_code,
    e.status,
    e.submitted_at,
    (e.status = 'submitted' and e.organizer_person_id <> v_person_id and private.has_role('N2', e.institution_id)) as can_validate_n2,
    (e.status = 'n2_approved' and e.organizer_person_id <> v_person_id and private.has_role('N3', null)) as can_validate_n3
  from public.events e
  join public.event_types et on et.id = e.event_type_id
  join public.institutions i on i.id = e.institution_id
  join private.persons org on org.id = e.organizer_person_id
  where e.status <> 'draft'
    and (
      private.has_role('N3', null)
      or private.has_role('ADMIN', null)
      or private.has_role('N2', e.institution_id)
      or private.has_role('N1', e.institution_id)
    )
  order by
    case e.status
      when 'submitted' then 1
      when 'n2_approved' then 2
      when 'returned' then 3
      else 4
    end,
    e.submitted_at desc nulls last;
end $$;

revoke all on function public.rpc_validation_inbox() from public, anon;
grant execute on function public.rpc_validation_inbox() to authenticated;

create or replace function public.rpc_event_timeline(p_event_id uuid)
returns table (
  entry_id uuid,
  entry_source text,
  title text,
  actor_name text,
  details text,
  is_error boolean,
  is_success boolean,
  created_at timestamptz
)
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_person_id uuid;
  v_event public.events%rowtype;
begin
  if auth.uid() is null then
    raise exception 'forbidden' using errcode = '42501';
  end if;
  v_person_id := private.current_person_id();
  select * into v_event from public.events where id = p_event_id;
  if not found then
    raise exception 'event_not_found' using errcode = 'P0002';
  end if;

  if not (
    v_event.organizer_person_id = v_person_id
    or private.has_role('N3', null)
    or private.has_role('ADMIN', null)
    or private.has_role('N2', v_event.institution_id)
    or private.has_role('N1', v_event.institution_id)
    or exists (
      select 1 from private.committee_members cm
      where cm.event_id = p_event_id and cm.person_id = v_person_id
    )
  ) then
    raise exception 'forbidden' using errcode = '42501';
  end if;

  return query
  select
    ev.id as entry_id,
    'validation'::text as entry_source,
    ('Validation ' || ev.level || ' : ' ||
      case ev.decision when 'approved' then 'Approuvé' else 'Retourné' end)::text as title,
    vp.full_name as actor_name,
    concat_ws(' | ',
      nullif(ev.opinion, ''),
      case when ev.reason is not null then 'Motif : ' || ev.reason end,
      case when ev.allocated_amount is not null then 'Budget : ' || ev.allocated_amount::text || ' DZD' end,
      case when ev.budget_code is not null then 'Code : ' || ev.budget_code end,
      nullif(ev.allocated_resources, '')
    ) as details,
    (ev.decision = 'returned') as is_error,
    (ev.decision = 'approved') as is_success,
    ev.created_at
  from private.event_validations ev
  join private.persons vp on vp.id = ev.validator_person_id
  where ev.event_id = p_event_id

  union all

  select
    al.id as entry_id,
    'audit'::text as entry_source,
    case al.action
      when 'event_submitted' then 'Dossier soumis par l''organisateur'
      when 'committee_member_added' then 'Membre du comité ajouté'
      when 'committee_invitation_accepted' then 'Invitation comité acceptée'
      when 'call_opened' then 'Appel à communications ouvert'
      when 'call_closed' then 'Appel à communications clôturé'
      when 'event_ended' then 'Manifestation clôturée'
      else al.action
    end as title,
    ap.full_name as actor_name,
    coalesce(al.details->>'receipt_number', al.details->>'budget_code', al.details->>'reason', '') as details,
    (al.action like '%returned%') as is_error,
    (al.action in ('event_n3_approved', 'event_ended', 'call_opened')) as is_success,
    al.created_at
  from private.audit_log al
  left join private.persons ap on ap.id = al.actor_person_id
  where al.entity_type = 'event'
    and al.entity_id = p_event_id
    and al.action not in ('event_n2_approved', 'event_n2_returned', 'event_n3_approved', 'event_n3_returned')

  order by created_at asc;
end $$;

revoke all on function public.rpc_event_timeline(uuid) from public, anon;
grant execute on function public.rpc_event_timeline(uuid) to authenticated;

create or replace function public.validate_event(
  p_event_id uuid,
  p_decision text,
  p_opinion text default null,
  p_reason text default null,
  p_allocated_amount bigint default null,
  p_allocated_resources text default null,
  p_budget_code text default null
)
returns text
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_person_id uuid;
  v_event public.events%rowtype;
  v_level text;
  v_new_status text;
  v_n3_person_id uuid;
begin
  if auth.uid() is null then
    raise exception 'forbidden' using errcode = '42501';
  end if;
  v_person_id := private.current_person_id();
  if v_person_id is null then
    raise exception 'person_not_found' using errcode = '42501';
  end if;

  if p_decision not in ('approved', 'returned') then
    raise exception 'invalid_decision' using errcode = '22023';
  end if;

  select * into v_event from public.events where id = p_event_id for update;
  if not found then
    raise exception 'event_not_found' using errcode = 'P0002';
  end if;

  -- Business rule: validator cannot be the organizer
  if v_event.organizer_person_id = v_person_id then
    raise exception 'cannot_validate_own_event' using errcode = '42501';
  end if;

  if v_event.status = 'submitted' then
    v_level := 'N2';
    if not private.has_role('N2', v_event.institution_id) then
      raise exception 'n2_role_required_for_faculty' using errcode = '42501';
    end if;
  elsif v_event.status = 'n2_approved' then
    v_level := 'N3';
    if not private.has_role('N3', null) then
      raise exception 'n3_role_required' using errcode = '42501';
    end if;
  else
    raise exception 'event_not_awaiting_validation' using errcode = '22023';
  end if;

  if p_decision = 'returned' then
    if length(trim(coalesce(p_reason, ''))) < 10 then
      raise exception 'return_reason_min_10_chars' using errcode = '22023';
    end if;
    v_new_status := 'returned';

    insert into private.event_validations (
      event_id, level, decision, opinion, reason, validator_person_id
    ) values (
      p_event_id, v_level, 'returned', nullif(trim(coalesce(p_opinion, '')), ''), trim(p_reason), v_person_id
    );

    update public.events set status = 'returned' where id = p_event_id;

    insert into private.notifications (recipient_person_id, kind, title, body, payload)
    values (
      v_event.organizer_person_id,
      'event_returned',
      'Manifestation retournée (' || v_level || ')',
      'Votre manifestation "' || v_event.title_fr || '" a été retournée : ' || trim(p_reason),
      jsonb_build_object('event_id', p_event_id, 'level', v_level, 'reason', trim(p_reason))
    );
  else
    if v_level = 'N2' then
      v_new_status := 'n2_approved';

      insert into private.event_validations (
        event_id, level, decision, opinion, allocated_resources, validator_person_id
      ) values (
        p_event_id, 'N2', 'approved',
        nullif(trim(coalesce(p_opinion, '')), ''),
        nullif(trim(coalesce(p_allocated_resources, '')), ''),
        v_person_id
      );

      update public.events set status = 'n2_approved' where id = p_event_id;

      for v_n3_person_id in
        select distinct pr.person_id
        from private.person_roles pr
        where pr.role = 'N3'
          and pr.valid_from <= now()
          and (pr.valid_to is null or pr.valid_to > now())
      loop
        insert into private.notifications (recipient_person_id, kind, title, body, payload)
        values (
          v_n3_person_id,
          'event_n2_approved',
          'Manifestation en attente de validation finale (N3)',
          'La manifestation "' || v_event.title_fr || '" a été validée par N2.',
          jsonb_build_object('event_id', p_event_id)
        );
      end loop;
    else
      if p_allocated_amount is null or p_allocated_amount <= 0 then
        raise exception 'allocated_budget_required_for_n3' using errcode = '22023';
      end if;
      if length(trim(coalesce(p_budget_code, ''))) < 2 then
        raise exception 'budget_code_required_for_n3' using errcode = '22023';
      end if;

      v_new_status := 'approved';

      insert into private.event_validations (
        event_id, level, decision, opinion, allocated_amount, allocated_resources, budget_code, validator_person_id
      ) values (
        p_event_id, 'N3', 'approved',
        nullif(trim(coalesce(p_opinion, '')), ''),
        p_allocated_amount,
        nullif(trim(coalesce(p_allocated_resources, '')), ''),
        trim(p_budget_code),
        v_person_id
      );

      update public.events
      set status = 'approved',
          allocated_budget = p_allocated_amount,
          budget_code = trim(p_budget_code),
          approved_at = now()
      where id = p_event_id;

      insert into private.notifications (recipient_person_id, kind, title, body, payload)
      values (
        v_event.organizer_person_id,
        'event_approved',
        'Manifestation approuvée et publiée (N3)',
        'Votre manifestation "' || v_event.title_fr || '" est approuvée (code ' || trim(p_budget_code) || ').',
        jsonb_build_object('event_id', p_event_id, 'budget_code', trim(p_budget_code), 'slug', v_event.slug)
      );
    end if;
  end if;

  perform private.log_audit(
    v_person_id,
    'event_' || lower(v_level) || '_' || p_decision,
    'event',
    p_event_id,
    jsonb_build_object(
      'level', v_level,
      'decision', p_decision,
      'reason', p_reason,
      'budget_code', p_budget_code,
      'allocated_amount', p_allocated_amount
    )
  );

  return v_new_status;
end $$;

revoke all on function public.validate_event(uuid, text, text, text, bigint, text, text) from public, anon;
grant execute on function public.validate_event(uuid, text, text, text, bigint, text, text) to authenticated;


-- === 0006_committee_notifications_rpcs.sql ===
-- 0006_committee_notifications_rpcs.sql : T1.4 committee, invitations, notifications, demo mailbox + T1.5 get_public_event

create or replace function public.add_committee_member(
  p_event_id uuid,
  p_full_name text,
  p_email text,
  p_role text,
  p_is_external boolean default false,
  p_institution_id uuid default null,
  p_affiliation_text text default ''
)
returns table (
  member_id uuid,
  invite_sent boolean
)
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_person_id uuid;
  v_event public.events%rowtype;
  v_target_person_id uuid;
  v_member_id uuid;
  v_raw_token text;
  v_token_hash text;
  v_invite_sent boolean := false;
  v_clean_email text := lower(trim(coalesce(p_email, '')));
begin
  if auth.uid() is null then
    raise exception 'forbidden' using errcode = '42501';
  end if;
  v_person_id := private.current_person_id();
  if v_person_id is null then
    raise exception 'person_not_found' using errcode = '42501';
  end if;

  select * into v_event from public.events where id = p_event_id;
  if not found then
    raise exception 'event_not_found' using errcode = 'P0002';
  end if;

  if v_event.organizer_person_id <> v_person_id
     and not private.has_role('ADMIN', null) then
    raise exception 'forbidden' using errcode = '42501';
  end if;

  if p_role not in ('chair', 'reviewer') then
    raise exception 'invalid_committee_role' using errcode = '22023';
  end if;
  if length(trim(coalesce(p_full_name, ''))) < 2 or position('@' in v_clean_email) = 0 then
    raise exception 'invalid_member_name_or_email' using errcode = '22023';
  end if;

  -- Match existing person by email, or create a non-auth person record for external invite tracking
  select id into v_target_person_id
  from private.persons
  where lower(email) = v_clean_email
  limit 1;

  if v_target_person_id is null then
    insert into private.persons (full_name, email, institution_id, affiliation_text)
    values (trim(p_full_name), v_clean_email, p_institution_id, nullif(trim(coalesce(p_affiliation_text, '')), ''))
    returning id into v_target_person_id;
  end if;

  if p_is_external then
    v_raw_token := encode(extensions.gen_random_bytes(16), 'hex');
    v_token_hash := encode(extensions.digest(v_raw_token, 'sha256'), 'hex');
    v_invite_sent := true;
  end if;

  insert into private.committee_members (
    event_id, person_id, full_name, email, role, is_external,
    institution_id, affiliation_text, invite_token_hash,
    invited_at, accepted_at
  ) values (
    p_event_id,
    case when p_is_external then null else v_target_person_id end,
    trim(p_full_name),
    v_clean_email,
    p_role,
    p_is_external,
    p_institution_id,
    coalesce(nullif(trim(coalesce(p_affiliation_text, '')), ''), ''),
    v_token_hash,
    case when p_is_external then now() else null end,
    case when p_is_external then null else now() end
  )
  on conflict (event_id, lower(email)) do update set
    full_name = excluded.full_name,
    role = excluded.role,
    is_external = excluded.is_external,
    institution_id = excluded.institution_id,
    affiliation_text = excluded.affiliation_text,
    invite_token_hash = coalesce(excluded.invite_token_hash, private.committee_members.invite_token_hash),
    invited_at = coalesce(excluded.invited_at, private.committee_members.invited_at)
  returning id into v_member_id;

  if p_is_external then
    insert into private.notifications (
      recipient_person_id, recipient_email, kind, title, body, payload, outbox_status
    ) values (
      v_target_person_id,
      v_clean_email,
      'committee_invite',
      'Invitation au comité scientifique : ' || v_event.title_fr,
      'Vous êtes invité(e) en tant que ' || p_role || '. Lien d''acceptation : /#/invite?token=' || v_raw_token,
      jsonb_build_object(
        'event_id', p_event_id,
        'member_id', v_member_id,
        'invite_path', '/invite?token=' || v_raw_token,
        'token', v_raw_token
      ),
      'queued'
    );
  end if;

  perform private.log_audit(
    v_person_id,
    'committee_member_added',
    'event',
    p_event_id,
    jsonb_build_object('member_id', v_member_id, 'role', p_role, 'is_external', p_is_external)
  );

  return query select v_member_id, v_invite_sent;
end $$;

revoke all on function public.add_committee_member(uuid, text, text, text, boolean, uuid, text) from public, anon;
grant execute on function public.add_committee_member(uuid, text, text, text, boolean, uuid, text) to authenticated;

create or replace function public.accept_invitation(p_token text)
returns table (
  event_id uuid,
  event_title text,
  role text
)
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_person_id uuid;
  v_hash text;
  v_member private.committee_members%rowtype;
  v_event_title text;
begin
  if auth.uid() is null then
    raise exception 'forbidden' using errcode = '42501';
  end if;
  v_person_id := private.current_person_id();
  if v_person_id is null then
    raise exception 'person_not_found' using errcode = '42501';
  end if;

  if length(trim(coalesce(p_token, ''))) < 16 then
    raise exception 'invalid_invitation_token' using errcode = '42501';
  end if;

  v_hash := encode(extensions.digest(trim(p_token), 'sha256'), 'hex');

  select * into v_member
  from private.committee_members
  where invite_token_hash = v_hash
    and accepted_at is null
  for update;

  if not found then
    raise exception 'invalid_or_already_used_token' using errcode = '42501';
  end if;

  update private.committee_members
  set person_id = v_person_id,
      accepted_at = now(),
      invite_token_hash = null
  where id = v_member.id;

  select e.title_fr into v_event_title from public.events e where e.id = v_member.event_id;

  perform private.log_audit(
    v_person_id,
    'committee_invitation_accepted',
    'event',
    v_member.event_id,
    jsonb_build_object('member_id', v_member.id, 'role', v_member.role)
  );

  return query select v_member.event_id, v_event_title, v_member.role;
end $$;

revoke all on function public.accept_invitation(text) from public, anon;
grant execute on function public.accept_invitation(text) to authenticated;

create or replace function public.rpc_committee_members(p_event_id uuid)
returns table (
  id uuid,
  full_name text,
  email text,
  role text,
  is_external boolean,
  institution_id uuid,
  institution_name text,
  affiliation_text text,
  invited_at timestamptz,
  accepted_at timestamptz
)
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_person_id uuid;
  v_event public.events%rowtype;
begin
  if auth.uid() is null then
    raise exception 'forbidden' using errcode = '42501';
  end if;
  v_person_id := private.current_person_id();
  select * into v_event from public.events where id = p_event_id;
  if not found then
    raise exception 'event_not_found' using errcode = 'P0002';
  end if;

  if not (
    v_event.organizer_person_id = v_person_id
    or private.has_role('N3', null)
    or private.has_role('ADMIN', null)
    or private.has_role('N2', v_event.institution_id)
    or exists (
      select 1 from private.committee_members cm
      where cm.event_id = p_event_id and cm.person_id = v_person_id and cm.role = 'chair'
    )
  ) then
    raise exception 'forbidden' using errcode = '42501';
  end if;

  return query
  select
    cm.id,
    cm.full_name,
    cm.email,
    cm.role,
    cm.is_external,
    cm.institution_id,
    i.name as institution_name,
    cm.affiliation_text,
    cm.invited_at,
    cm.accepted_at
  from private.committee_members cm
  left join public.institutions i on i.id = cm.institution_id
  where cm.event_id = p_event_id
  order by cm.role asc, cm.full_name asc;
end $$;

revoke all on function public.rpc_committee_members(uuid) from public, anon;
grant execute on function public.rpc_committee_members(uuid) to authenticated;

create or replace function public.rpc_my_notifications()
returns table (
  id uuid,
  kind text,
  title text,
  body text,
  payload jsonb,
  read_at timestamptz,
  created_at timestamptz
)
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_person_id uuid;
begin
  if auth.uid() is null then
    raise exception 'forbidden' using errcode = '42501';
  end if;
  v_person_id := private.current_person_id();
  if v_person_id is null then
    raise exception 'person_not_found' using errcode = '42501';
  end if;

  return query
  select n.id, n.kind, n.title, n.body, n.payload, n.read_at, n.created_at
  from private.notifications n
  where n.recipient_person_id = v_person_id
  order by n.created_at desc
  limit 100;
end $$;

revoke all on function public.rpc_my_notifications() from public, anon;
grant execute on function public.rpc_my_notifications() to authenticated;

create or replace function public.mark_notification_read(p_notification_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_person_id uuid;
begin
  if auth.uid() is null then
    raise exception 'forbidden' using errcode = '42501';
  end if;
  v_person_id := private.current_person_id();
  update private.notifications
  set read_at = now()
  where id = p_notification_id
    and recipient_person_id = v_person_id
    and read_at is null;
end $$;

revoke all on function public.mark_notification_read(uuid) from public, anon;
grant execute on function public.mark_notification_read(uuid) to authenticated;

-- Demo mailbox: lists simulated email outbox notifications (demo use only; never exposes blind review content)
create or replace function public.rpc_demo_mailbox()
returns table (
  id uuid,
  recipient_name text,
  recipient_email text,
  kind text,
  title text,
  body text,
  payload jsonb,
  outbox_status text,
  created_at timestamptz
)
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  if auth.uid() is null then
    raise exception 'forbidden' using errcode = '42501';
  end if;

  return query
  select
    n.id,
    p.full_name as recipient_name,
    coalesce(n.recipient_email, p.email) as recipient_email,
    n.kind,
    n.title,
    n.body,
    n.payload,
    n.outbox_status,
    n.created_at
  from private.notifications n
  join private.persons p on p.id = n.recipient_person_id
  where n.kind not in ('review_assigned', 'review_submitted')
  order by n.created_at desc
  limit 100;
end $$;

revoke all on function public.rpc_demo_mailbox() from public, anon;
grant execute on function public.rpc_demo_mailbox() to authenticated;

-- ============================================================================
-- T1.5 Public Event RPC: get_public_event(p_slug text)
-- ============================================================================

create or replace function public.get_public_event(p_slug text)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select
    case
      when e.id is null then null
      else jsonb_build_object(
        'event', to_jsonb(e),
        'themes', coalesce((
          select jsonb_agg(
            jsonb_build_object('id', t.id, 'title', t.title, 'sort_order', t.sort_order)
            order by t.sort_order, t.created_at
          )
          from public.event_themes t
          where t.event_id = e.id
        ), '[]'::jsonb),
        'committee', coalesce((
          select jsonb_agg(
            jsonb_build_object(
              'full_name', cm.full_name,
              'role', cm.role,
              'affiliation_text', cm.affiliation_text,
              'is_external', cm.is_external
            )
            order by cm.role asc, cm.full_name asc
          )
          from private.committee_members cm
          where cm.event_id = e.id
        ), '[]'::jsonb)
      )
    end
  from public.v_public_events e
  where e.slug = p_slug
  limit 1;
$$;

revoke all on function public.get_public_event(text) from public;
grant execute on function public.get_public_event(text) to anon, authenticated, service_role;


-- === 0007_submissions.sql ===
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

do $$
begin
  drop policy if exists submissions_insert_own_folder on storage.objects;
  create policy submissions_insert_own_folder on storage.objects
    for insert to authenticated
    with check (
      bucket_id = 'submissions'
      and (storage.foldername(name))[1] = auth.uid()::text
    );
exception when insufficient_privilege then
  raise notice 'Skipping storage.objects policy creation due to table owner permissions (configure via Storage UI if needed).';
end $$;


-- === 0008_call_and_submissions_rpcs.sql ===
-- 0008_call_and_submissions_rpcs.sql : T2.2 open_call/close_call, T2.3 submit_paper, T2.4 confirm_anonymized

create or replace function public.rpc_open_calls()
returns table (
  id uuid,
  slug text,
  title_fr text,
  title_en text,
  institution_name text,
  venue text,
  starts_at timestamptz,
  ends_at timestamptz,
  call_opens_at timestamptz,
  call_closes_at timestamptz,
  submission_formats text[],
  themes jsonb
)
language sql
stable
security definer
set search_path = ''
as $$
  select
    e.id,
    e.slug,
    e.title_fr,
    e.title_en,
    i.name as institution_name,
    e.venue,
    e.starts_at,
    e.ends_at,
    e.call_opens_at,
    e.call_closes_at,
    e.submission_formats,
    coalesce((
      select jsonb_agg(jsonb_build_object('id', t.id, 'title', t.title) order by t.sort_order)
      from public.event_themes t
      where t.event_id = e.id
    ), '[]'::jsonb) as themes
  from public.events e
  join public.institutions i on i.id = e.institution_id
  where e.status = 'approved'
    and e.call_status = 'open'
    and (e.call_closes_at is null or e.call_closes_at >= now())
  order by e.call_closes_at asc nulls last, e.starts_at asc;
$$;

revoke all on function public.rpc_open_calls() from public, anon;
grant execute on function public.rpc_open_calls() to authenticated;

create or replace function public.open_call(
  p_event_id uuid,
  p_call_opens_at timestamptz default null,
  p_call_closes_at timestamptz default null,
  p_submission_formats text[] default null,
  p_themes text[] default null
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_person_id uuid;
  v_event public.events%rowtype;
  v_theme text;
  v_idx int := 0;
begin
  if auth.uid() is null then
    raise exception 'forbidden' using errcode = '42501';
  end if;
  v_person_id := private.current_person_id();

  select * into v_event from public.events where id = p_event_id for update;
  if not found then
    raise exception 'event_not_found' using errcode = 'P0002';
  end if;

  if v_event.organizer_person_id <> v_person_id then
    raise exception 'forbidden' using errcode = '42501';
  end if;
  if v_event.status <> 'approved' then
    raise exception 'event_must_be_approved' using errcode = '42501';
  end if;

  perform private.seed_default_review_criteria(p_event_id);

  update public.events
  set call_status = 'open',
      call_opens_at = coalesce(p_call_opens_at, call_opens_at, now()),
      call_closes_at = coalesce(p_call_closes_at, call_closes_at, starts_at - interval '7 days'),
      submission_formats = coalesce(p_submission_formats, submission_formats)
  where id = p_event_id;

  if p_themes is not null then
    delete from public.event_themes where event_id = p_event_id;
    foreach v_theme in array p_themes loop
      if length(trim(coalesce(v_theme, ''))) >= 2 then
        v_idx := v_idx + 1;
        insert into public.event_themes (event_id, title, sort_order)
        values (p_event_id, trim(v_theme), v_idx);
      end if;
    end loop;
  end if;

  perform private.log_audit(v_person_id, 'call_opened', 'event', p_event_id, '{}'::jsonb);
end $$;

revoke all on function public.open_call(uuid, timestamptz, timestamptz, text[], text[]) from public, anon;
grant execute on function public.open_call(uuid, timestamptz, timestamptz, text[], text[]) to authenticated;

create or replace function public.submit_paper(
  p_event_id uuid,
  p_theme_id uuid,
  p_title text,
  p_abstract text,
  p_keywords text[],
  p_authors jsonb,
  p_original_object_path text,
  p_anonymized_object_path text default null
)
returns table (
  submission_id uuid,
  submission_number text
)
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_person_id uuid;
  v_event public.events%rowtype;
  v_counter int;
  v_number text;
  v_sub_id uuid;
  v_author jsonb;
  v_idx int := 0;
  v_inst_id uuid;
  v_affil text;
  v_unknown boolean;
  v_author_person_id uuid;
  v_author_email text;
begin
  if auth.uid() is null then
    raise exception 'forbidden' using errcode = '42501';
  end if;
  v_person_id := private.current_person_id();
  if v_person_id is null then
    raise exception 'person_not_found' using errcode = '42501';
  end if;

  select * into v_event from public.events where id = p_event_id for update;
  if not found then
    raise exception 'event_not_found' using errcode = 'P0002';
  end if;

  if v_event.status <> 'approved' or v_event.call_status <> 'open' then
    raise exception 'call_is_not_open' using errcode = '42501';
  end if;

  if v_event.call_closes_at is not null and now() > v_event.call_closes_at then
    raise exception 'call_deadline_passed' using errcode = '22023';
  end if;

  if length(trim(coalesce(p_title, ''))) < 5 or length(trim(coalesce(p_abstract, ''))) < 20 then
    raise exception 'invalid_title_or_abstract' using errcode = '22023';
  end if;

  if p_authors is null or jsonb_typeof(p_authors) <> 'array' or jsonb_array_length(p_authors) = 0 then
    raise exception 'at_least_one_author_required' using errcode = '22023';
  end if;

  if length(trim(coalesce(p_original_object_path, ''))) < 5 then
    raise exception 'original_pdf_required' using errcode = '22023';
  end if;

  v_counter := v_event.submission_counter + 1;
  update public.events set submission_counter = v_counter where id = p_event_id;
  v_number := v_event.slug || '-' || lpad(v_counter::text, 3, '0');

  insert into public.submissions (
    event_id, theme_id, number, title, abstract, keywords, status
  ) values (
    p_event_id, p_theme_id, v_number, trim(p_title), trim(p_abstract), coalesce(p_keywords, '{}'::text[]), 'submitted'
  )
  returning id into v_sub_id;

  for v_author in select * from jsonb_array_elements(p_authors) loop
    v_idx := v_idx + 1;
    v_author_email := lower(trim(coalesce(v_author->>'email', '')));
    v_affil := trim(coalesce(v_author->>'affiliation_text', ''));
    v_inst_id := nullif(trim(coalesce(v_author->>'institution_id', '')), '')::uuid;

    if v_inst_id is null and length(v_affil) > 0 then
      select i.id into v_inst_id
      from public.institutions i
      where lower(i.name) = lower(v_affil)
         or exists (select 1 from unnest(i.aliases) a where lower(a) = lower(v_affil))
      limit 1;
    end if;

    v_unknown := (v_inst_id is null);

    select p.id into v_author_person_id
    from private.persons p
    where lower(p.email) = v_author_email
    limit 1;

    insert into private.submission_authors (
      submission_id, person_id, submitter_person_id,
      full_name, email, institution_id, affiliation_text, affiliation_unknown,
      is_corresponding, author_order
    ) values (
      v_sub_id,
      v_author_person_id,
      v_person_id,
      trim(coalesce(v_author->>'full_name', '')),
      v_author_email,
      v_inst_id,
      v_affil,
      v_unknown,
      coalesce((v_author->>'is_corresponding')::boolean, v_idx = 1),
      v_idx
    );
  end loop;

  insert into private.submission_files (
    submission_id, kind, bucket, object_path, version, uploaded_by_person_id
  ) values (
    v_sub_id, 'original', 'submissions', trim(p_original_object_path), 1, v_person_id
  );

  if nullif(trim(coalesce(p_anonymized_object_path, '')), '') is not null then
    insert into private.submission_files (
      submission_id, kind, bucket, object_path, version, uploaded_by_person_id
    ) values (
      v_sub_id, 'anonymized', 'submissions', trim(p_anonymized_object_path), 1, v_person_id
    );
  end if;

  insert into private.notifications (recipient_person_id, kind, title, body, payload)
  values (
    v_person_id,
    'submission_ack',
    'Accusé de réception : ' || v_number,
    'Votre soumission "' || trim(p_title) || '" a été enregistrée sous le numéro ' || v_number || '.',
    jsonb_build_object('submission_id', v_sub_id, 'submission_number', v_number, 'event_id', p_event_id)
  );

  perform private.log_audit(
    v_person_id,
    'paper_submitted',
    'submission',
    v_sub_id,
    jsonb_build_object('event_id', p_event_id, 'number', v_number)
  );

  return query select v_sub_id, v_number;
end $$;

revoke all on function public.submit_paper(uuid, uuid, text, text, text[], jsonb, text, text) from public, anon;
grant execute on function public.submit_paper(uuid, uuid, text, text, text[], jsonb, text, text) to authenticated;

create or replace function public.rpc_my_submissions()
returns table (
  id uuid,
  event_id uuid,
  event_title text,
  theme_title text,
  number text,
  title text,
  abstract text,
  keywords text[],
  status text,
  decision text,
  decision_comment text,
  report_released_at timestamptz,
  version int,
  created_at timestamptz
)
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_person_id uuid;
begin
  if auth.uid() is null then
    raise exception 'forbidden' using errcode = '42501';
  end if;
  v_person_id := private.current_person_id();

  return query
  select distinct
    s.id,
    s.event_id,
    e.title_fr as event_title,
    t.title as theme_title,
    s.number,
    s.title,
    s.abstract,
    s.keywords,
    s.status,
    s.decision,
    s.decision_comment,
    s.report_released_at,
    s.version,
    s.created_at
  from public.submissions s
  join public.events e on e.id = s.event_id
  left join public.event_themes t on t.id = s.theme_id
  join private.submission_authors sa on sa.submission_id = s.id
  where sa.submitter_person_id = v_person_id
     or sa.person_id = v_person_id
  order by s.created_at desc;
end $$;

revoke all on function public.rpc_my_submissions() from public, anon;
grant execute on function public.rpc_my_submissions() to authenticated;

create or replace function public.confirm_anonymized(p_submission_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_person_id uuid;
  v_event_id uuid;
  v_org_id uuid;
  v_file_id uuid;
begin
  if auth.uid() is null then
    raise exception 'forbidden' using errcode = '42501';
  end if;
  v_person_id := private.current_person_id();

  select s.event_id, e.organizer_person_id
  into v_event_id, v_org_id
  from public.submissions s
  join public.events e on e.id = s.event_id
  where s.id = p_submission_id;

  if not found then
    raise exception 'submission_not_found' using errcode = 'P0002';
  end if;

  if v_org_id <> v_person_id
     and not exists (
       select 1 from private.committee_members cm
       where cm.event_id = v_event_id and cm.person_id = v_person_id and cm.role = 'chair'
     ) then
    raise exception 'forbidden' using errcode = '42501';
  end if;

  select f.id into v_file_id
  from private.submission_files f
  where f.submission_id = p_submission_id
    and f.kind = 'anonymized'
  order by f.version desc, f.created_at desc
  limit 1;

  if v_file_id is null then
    raise exception 'no_anonymized_file_uploaded' using errcode = '22023';
  end if;

  update private.submission_files
  set anon_verified_at = now(),
      anon_verified_by = v_person_id
  where id = v_file_id;

  perform private.log_audit(v_person_id, 'anonymization_confirmed', 'submission', p_submission_id, '{}'::jsonb);
end $$;

revoke all on function public.confirm_anonymized(uuid) from public, anon;
grant execute on function public.confirm_anonymized(uuid) to authenticated;

create or replace function public.confirm_all_anonymized(p_event_id uuid)
returns int
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_person_id uuid;
  v_org_id uuid;
  v_count int;
begin
  if auth.uid() is null then
    raise exception 'forbidden' using errcode = '42501';
  end if;
  v_person_id := private.current_person_id();

  select organizer_person_id into v_org_id from public.events where id = p_event_id;
  if not found then
    raise exception 'event_not_found' using errcode = 'P0002';
  end if;

  if v_org_id <> v_person_id
     and not exists (
       select 1 from private.committee_members cm
       where cm.event_id = p_event_id and cm.person_id = v_person_id and cm.role = 'chair'
     ) then
    raise exception 'forbidden' using errcode = '42501';
  end if;

  update private.submission_files f
  set anon_verified_at = now(),
      anon_verified_by = v_person_id
  from public.submissions s
  where f.submission_id = s.id
    and s.event_id = p_event_id
    and f.kind = 'anonymized'
    and f.anon_verified_at is null;

  get diagnostics v_count = row_count;
  return v_count;
end $$;

revoke all on function public.confirm_all_anonymized(uuid) from public, anon;
grant execute on function public.confirm_all_anonymized(uuid) to authenticated;


-- === 0009_assignment_review_chair_rpcs.sql ===
-- 0009_assignment_review_chair_rpcs.sql : T2.2 close_call + T2.5 assignment + T2.6 reviewer/file access + T2.7 chair

create or replace function private.has_conflict(p_submission_id uuid, p_member_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  with member as (
    select
      cm.id,
      cm.person_id,
      lower(cm.email) as email,
      cm.institution_id,
      private.institution_root(cm.institution_id) as inst_root,
      lower(trim(cm.affiliation_text)) as affil_text,
      i.aliases as inst_aliases,
      lower(coalesce(i.name, '')) as inst_name
    from private.committee_members cm
    left join public.institutions i on i.id = cm.institution_id
    where cm.id = p_member_id
  ),
  authors as (
    select
      sa.person_id,
      lower(sa.email) as email,
      sa.institution_id,
      private.institution_root(sa.institution_id) as inst_root,
      lower(trim(sa.affiliation_text)) as affil_text,
      i.aliases as inst_aliases,
      lower(coalesce(i.name, '')) as inst_name
    from private.submission_authors sa
    left join public.institutions i on i.id = sa.institution_id
    where sa.submission_id = p_submission_id
  )
  select exists (
    select 1
    from member m, authors a
    where
      -- Same person / email
      (m.person_id is not null and a.person_id = m.person_id)
      or (m.email = a.email)
      -- Same root institution
      or (m.inst_root is not null and a.inst_root is not null and m.inst_root = a.inst_root)
      -- Exact text / alias match
      or (
        length(m.affil_text) > 0 and length(a.affil_text) > 0
        and m.affil_text = a.affil_text
      )
      or (
        length(a.affil_text) > 0 and m.inst_aliases is not null
        and exists (select 1 from unnest(m.inst_aliases) al where lower(al) = a.affil_text)
      )
      or (
        length(m.affil_text) > 0 and a.inst_aliases is not null
        and exists (select 1 from unnest(a.inst_aliases) al where lower(al) = m.affil_text)
      )
  );
$$;

revoke all on function private.has_conflict(uuid, uuid) from public, anon, authenticated;

create or replace function private.assign_reviewers(p_event_id uuid)
returns table (
  assigned_submissions int,
  needs_manual_submissions int
)
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_event public.events%rowtype;
  v_sub public.submissions%rowtype;
  v_existing_count int;
  v_needed int;
  v_member_id uuid;
  v_has_unknown boolean;
  v_has_verified_anon boolean;
  v_assigned_subs int := 0;
  v_manual_subs int := 0;
  v_final_count int;
begin
  select * into v_event from public.events where id = p_event_id;
  if not found then
    raise exception 'event_not_found' using errcode = 'P0002';
  end if;

  for v_sub in
    select *
    from public.submissions
    where event_id = p_event_id
      and status in ('submitted', 'needs_manual_assignment')
    order by number asc
  loop
    select exists (
      select 1 from private.submission_authors sa
      where sa.submission_id = v_sub.id and sa.affiliation_unknown = true
    ) into v_has_unknown;

    select exists (
      select 1 from private.submission_files f
      where f.submission_id = v_sub.id
        and f.kind = 'anonymized'
        and f.anon_verified_at is not null
    ) into v_has_verified_anon;

    if v_has_unknown or not v_has_verified_anon then
      update public.submissions set status = 'needs_manual_assignment' where id = v_sub.id;
      v_manual_subs := v_manual_subs + 1;
      continue;
    end if;

    select count(*)::int into v_existing_count
    from private.review_assignments
    where submission_id = v_sub.id;

    v_needed := greatest(0, v_event.reviewers_per_paper - v_existing_count);

    while v_needed > 0 loop
      select cm.id into v_member_id
      from private.committee_members cm
      where cm.event_id = p_event_id
        and cm.role = 'reviewer'
        and not private.has_conflict(v_sub.id, cm.id)
        and not exists (
          select 1 from private.review_assignments ra
          where ra.submission_id = v_sub.id and ra.member_id = cm.id
        )
      order by (
        select count(*)::int
        from private.review_assignments ra
        join public.submissions s2 on s2.id = ra.submission_id
        where s2.event_id = p_event_id
          and ra.member_id = cm.id
      ) asc,
      cm.id asc
      limit 1;

      exit when v_member_id is null;

      insert into private.review_assignments (submission_id, member_id, status, due_at)
      values (v_sub.id, v_member_id, 'assigned', now() + interval '7 days');

      v_needed := v_needed - 1;
    end loop;

    select count(*)::int into v_final_count
    from private.review_assignments
    where submission_id = v_sub.id;

    if v_final_count >= v_event.reviewers_per_paper then
      update public.submissions set status = 'under_review' where id = v_sub.id;
      v_assigned_subs := v_assigned_subs + 1;
    else
      update public.submissions set status = 'needs_manual_assignment' where id = v_sub.id;
      v_manual_subs := v_manual_subs + 1;
    end if;
  end loop;

  return query select v_assigned_subs, v_manual_subs;
end $$;

revoke all on function private.assign_reviewers(uuid) from public, anon, authenticated;

create or replace function public.close_call(
  p_event_id uuid,
  p_confirm_all_anonymized boolean default false
)
returns table (
  assigned_submissions int,
  needs_manual_submissions int
)
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_person_id uuid;
  v_event public.events%rowtype;
begin
  if auth.uid() is null then
    raise exception 'forbidden' using errcode = '42501';
  end if;
  v_person_id := private.current_person_id();

  select * into v_event from public.events where id = p_event_id for update;
  if not found then
    raise exception 'event_not_found' using errcode = 'P0002';
  end if;

  if v_event.organizer_person_id <> v_person_id
     and not exists (
       select 1 from private.committee_members cm
       where cm.event_id = p_event_id and cm.person_id = v_person_id and cm.role = 'chair'
     ) then
    raise exception 'forbidden' using errcode = '42501';
  end if;

  if v_event.call_status <> 'open' then
    raise exception 'call_is_not_open' using errcode = '22023';
  end if;

  if p_confirm_all_anonymized then
    perform public.confirm_all_anonymized(p_event_id);
  end if;

  update public.events set call_status = 'closed' where id = p_event_id;
  perform private.log_audit(v_person_id, 'call_closed', 'event', p_event_id, '{}'::jsonb);

  return query select * from private.assign_reviewers(p_event_id);
end $$;

revoke all on function public.close_call(uuid, boolean) from public, anon;
grant execute on function public.close_call(uuid, boolean) to authenticated;

create or replace function public.rpc_manual_assign(
  p_submission_id uuid,
  p_member_id uuid
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_person_id uuid;
  v_sub public.submissions%rowtype;
  v_event public.events%rowtype;
  v_member private.committee_members%rowtype;
  v_count int;
begin
  if auth.uid() is null then
    raise exception 'forbidden' using errcode = '42501';
  end if;
  v_person_id := private.current_person_id();

  select * into v_sub from public.submissions where id = p_submission_id for update;
  if not found then
    raise exception 'submission_not_found' using errcode = 'P0002';
  end if;
  select * into v_event from public.events where id = v_sub.event_id;

  if v_event.organizer_person_id <> v_person_id
     and not exists (
       select 1 from private.committee_members cm
       where cm.event_id = v_sub.event_id and cm.person_id = v_person_id and cm.role = 'chair'
     ) then
    raise exception 'forbidden' using errcode = '42501';
  end if;

  select * into v_member from private.committee_members where id = p_member_id and event_id = v_sub.event_id;
  if not found then
    raise exception 'committee_member_not_found' using errcode = 'P0002';
  end if;

  if private.has_conflict(p_submission_id, p_member_id) then
    raise exception 'conflict_of_interest_same_institution_or_author' using errcode = '42501';
  end if;

  insert into private.review_assignments (submission_id, member_id, status, due_at)
  values (p_submission_id, p_member_id, 'assigned', now() + interval '7 days')
  on conflict (submission_id, member_id) do nothing;

  select count(*)::int into v_count from private.review_assignments where submission_id = p_submission_id;
  if v_count >= v_event.reviewers_per_paper and v_sub.status in ('submitted', 'needs_manual_assignment') then
    update public.submissions set status = 'under_review' where id = p_submission_id;
  end if;
end $$;

revoke all on function public.rpc_manual_assign(uuid, uuid) from public, anon;
grant execute on function public.rpc_manual_assign(uuid, uuid) to authenticated;

-- ============================================================================
-- T2.6 Double-blind reviewer RPCs & file access check
-- ============================================================================

create or replace function public.rpc_reviewer_submissions()
returns table (
  assignment_id uuid,
  submission_id uuid,
  event_id uuid,
  event_title text,
  submission_number text,
  theme_title text,
  title text,
  abstract text,
  keywords text[],
  due_at timestamptz,
  assignment_status text,
  anonymized_file_id uuid,
  my_scores jsonb,
  my_overall_score numeric,
  my_comment_to_authors text,
  my_confidential_comment text
)
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_person_id uuid;
begin
  if auth.uid() is null then
    raise exception 'forbidden' using errcode = '42501';
  end if;
  v_person_id := private.current_person_id();
  if v_person_id is null then
    raise exception 'person_not_found' using errcode = '42501';
  end if;

  -- Strictly explicit columns: NO author names, affiliations, emails, created_by, or storage object_path!
  return query
  select
    ra.id as assignment_id,
    s.id as submission_id,
    s.event_id,
    e.title_fr as event_title,
    s.number as submission_number,
    t.title as theme_title,
    s.title,
    s.abstract,
    s.keywords,
    ra.due_at,
    ra.status as assignment_status,
    (
      select f.id
      from private.submission_files f
      where f.submission_id = s.id
        and f.kind = 'anonymized'
        and f.anon_verified_at is not null
      order by f.version desc, f.created_at desc
      limit 1
    ) as anonymized_file_id,
    rv.scores as my_scores,
    rv.overall_score as my_overall_score,
    rv.comment_to_authors as my_comment_to_authors,
    rv.confidential_comment as my_confidential_comment
  from private.review_assignments ra
  join private.committee_members cm on cm.id = ra.member_id
  join public.submissions s on s.id = ra.submission_id
  join public.events e on e.id = s.event_id
  left join public.event_themes t on t.id = s.theme_id
  left join private.reviews rv on rv.assignment_id = ra.id
  where cm.person_id = v_person_id
  order by ra.assigned_at desc;
end $$;

revoke all on function public.rpc_reviewer_submissions() from public, anon;
grant execute on function public.rpc_reviewer_submissions() to authenticated;

create or replace function public.check_file_access(p_file_id uuid)
returns table (
  allowed boolean,
  bucket text,
  object_path text,
  submission_id uuid
)
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_person_id uuid;
  v_file private.submission_files%rowtype;
  v_event_id uuid;
  v_org_id uuid;
  v_is_author boolean;
  v_is_chair_or_org boolean;
  v_is_assigned_reviewer boolean;
begin
  if auth.uid() is null then
    raise exception 'forbidden' using errcode = '42501';
  end if;
  v_person_id := private.current_person_id();

  select * into v_file from private.submission_files where id = p_file_id;
  if not found then
    raise exception 'file_not_found' using errcode = 'P0002';
  end if;

  select s.event_id, e.organizer_person_id
  into v_event_id, v_org_id
  from public.submissions s
  join public.events e on e.id = s.event_id
  where s.id = v_file.submission_id;

  select exists (
    select 1 from private.submission_authors sa
    where sa.submission_id = v_file.submission_id
      and (sa.submitter_person_id = v_person_id or sa.person_id = v_person_id)
  ) into v_is_author;

  v_is_chair_or_org := (
    v_org_id = v_person_id
    or exists (
      select 1 from private.committee_members cm
      where cm.event_id = v_event_id and cm.person_id = v_person_id and cm.role = 'chair'
    )
  );

  select exists (
    select 1 from private.review_assignments ra
    join private.committee_members cm on cm.id = ra.member_id
    where ra.submission_id = v_file.submission_id
      and cm.person_id = v_person_id
  ) into v_is_assigned_reviewer;

  if v_is_author or v_is_chair_or_org then
    return query select true, v_file.bucket, v_file.object_path, v_file.submission_id;
    return;
  end if;

  if v_is_assigned_reviewer
     and v_file.kind = 'anonymized'
     and v_file.anon_verified_at is not null then
    return query select true, v_file.bucket, v_file.object_path, v_file.submission_id;
    return;
  end if;

  raise exception 'forbidden' using errcode = '42501';
end $$;

revoke all on function public.check_file_access(uuid) from public, anon;
grant execute on function public.check_file_access(uuid) to authenticated;

create or replace function public.rpc_submit_review(
  p_assignment_id uuid,
  p_scores jsonb,
  p_comment_to_authors text,
  p_confidential_comment text default ''
)
returns numeric
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_person_id uuid;
  v_ra private.review_assignments%rowtype;
  v_event_id uuid;
  v_crit public.review_criteria%rowtype;
  v_score numeric;
  v_weighted_sum numeric := 0;
  v_weight_total numeric := 0;
  v_overall numeric(5,2);
begin
  if auth.uid() is null then
    raise exception 'forbidden' using errcode = '42501';
  end if;
  v_person_id := private.current_person_id();

  select ra.* into v_ra
  from private.review_assignments ra
  join private.committee_members cm on cm.id = ra.member_id
  where ra.id = p_assignment_id
    and cm.person_id = v_person_id
  for update;

  if not found then
    raise exception 'forbidden' using errcode = '42501';
  end if;

  if v_ra.status = 'submitted' then
    raise exception 'review_already_submitted_and_locked' using errcode = '42501';
  end if;

  select s.event_id into v_event_id from public.submissions s where s.id = v_ra.submission_id;
  perform private.seed_default_review_criteria(v_event_id);

  for v_crit in
    select * from public.review_criteria where event_id = v_event_id order by sort_order
  loop
    v_score := nullif(trim(coalesce(p_scores->>(v_crit.id::text), '')), '')::numeric;
    if v_score is null or v_score < 0 or v_score > 10 then
      raise exception 'invalid_score_for_criterion_%', v_crit.label using errcode = '22023';
    end if;
    v_weighted_sum := v_weighted_sum + (v_score * v_crit.weight);
    v_weight_total := v_weight_total + v_crit.weight;
  end loop;

  if v_weight_total <= 0 then
    raise exception 'no_criteria_configured' using errcode = '22023';
  end if;

  v_overall := round(v_weighted_sum / v_weight_total, 2);

  insert into private.reviews (
    assignment_id, scores, overall_score, comment_to_authors, confidential_comment
  ) values (
    p_assignment_id, p_scores, v_overall, coalesce(trim(p_comment_to_authors), ''), coalesce(trim(p_confidential_comment), '')
  );

  update private.review_assignments set status = 'submitted' where id = p_assignment_id;

  perform private.log_audit(
    v_person_id,
    'review_submitted',
    'submission',
    v_ra.submission_id,
    jsonb_build_object('overall_score', v_overall)
  );

  return v_overall;
end $$;

revoke all on function public.rpc_submit_review(uuid, jsonb, text, text) from public, anon;
grant execute on function public.rpc_submit_review(uuid, jsonb, text, text) to authenticated;

-- ============================================================================
-- T2.7 Chair dashboard, reminders, decision, release_report, rpc_author_reviews
-- ============================================================================

create or replace function public.rpc_chair_dashboard(p_event_id uuid)
returns table (
  submission_id uuid,
  number text,
  title text,
  theme_title text,
  status text,
  decision text,
  decision_comment text,
  report_released_at timestamptz,
  has_verified_anon_file boolean,
  anon_file_id uuid,
  original_file_id uuid,
  assigned_count int,
  submitted_reviews_count int,
  avg_overall_score numeric,
  has_unknown_affiliation boolean,
  is_caller_author boolean
)
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_person_id uuid;
  v_event public.events%rowtype;
begin
  if auth.uid() is null then
    raise exception 'forbidden' using errcode = '42501';
  end if;
  v_person_id := private.current_person_id();

  select * into v_event from public.events where id = p_event_id;
  if not found then
    raise exception 'event_not_found' using errcode = 'P0002';
  end if;

  if v_event.organizer_person_id <> v_person_id
     and not exists (
       select 1 from private.committee_members cm
       where cm.event_id = p_event_id and cm.person_id = v_person_id and cm.role = 'chair'
     ) then
    raise exception 'forbidden' using errcode = '42501';
  end if;

  return query
  select
    s.id as submission_id,
    s.number,
    s.title,
    t.title as theme_title,
    s.status,
    s.decision,
    s.decision_comment,
    s.report_released_at,
    exists (
      select 1 from private.submission_files f
      where f.submission_id = s.id and f.kind = 'anonymized' and f.anon_verified_at is not null
    ) as has_verified_anon_file,
    (
      select f.id from private.submission_files f
      where f.submission_id = s.id and f.kind = 'anonymized'
      order by f.version desc, f.created_at desc limit 1
    ) as anon_file_id,
    (
      select f.id from private.submission_files f
      where f.submission_id = s.id and f.kind = 'original'
      order by f.version desc, f.created_at desc limit 1
    ) as original_file_id,
    (select count(*)::int from private.review_assignments ra where ra.submission_id = s.id) as assigned_count,
    (select count(*)::int from private.review_assignments ra where ra.submission_id = s.id and ra.status = 'submitted') as submitted_reviews_count,
    (
      select round(avg(rv.overall_score), 2)
      from private.review_assignments ra
      join private.reviews rv on rv.assignment_id = ra.id
      where ra.submission_id = s.id
    ) as avg_overall_score,
    exists (
      select 1 from private.submission_authors sa
      where sa.submission_id = s.id and sa.affiliation_unknown = true
    ) as has_unknown_affiliation,
    exists (
      select 1 from private.submission_authors sa
      where sa.submission_id = s.id and (sa.submitter_person_id = v_person_id or sa.person_id = v_person_id)
    ) as is_caller_author
  from public.submissions s
  left join public.event_themes t on t.id = s.theme_id
  where s.event_id = p_event_id
  order by s.number asc;
end $$;

revoke all on function public.rpc_chair_dashboard(uuid) from public, anon;
grant execute on function public.rpc_chair_dashboard(uuid) to authenticated;

create or replace function public.send_reminders(p_event_id uuid)
returns int
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_person_id uuid;
  v_event public.events%rowtype;
  v_rec record;
  v_count int := 0;
begin
  if auth.uid() is null then
    raise exception 'forbidden' using errcode = '42501';
  end if;
  v_person_id := private.current_person_id();

  select * into v_event from public.events where id = p_event_id;
  if not found then
    raise exception 'event_not_found' using errcode = 'P0002';
  end if;

  if v_event.organizer_person_id <> v_person_id
     and not exists (
       select 1 from private.committee_members cm
       where cm.event_id = p_event_id and cm.person_id = v_person_id and cm.role = 'chair'
     ) then
    raise exception 'forbidden' using errcode = '42501';
  end if;

  for v_rec in
    select ra.id as assignment_id, cm.person_id, s.number, s.title
    from private.review_assignments ra
    join private.committee_members cm on cm.id = ra.member_id
    join public.submissions s on s.id = ra.submission_id
    where s.event_id = p_event_id
      and ra.status = 'assigned'
      and cm.person_id is not null
  loop
    update private.review_assignments
    set reminders_sent = reminders_sent + 1,
        last_reminded_at = now()
    where id = v_rec.assignment_id;

    insert into private.notifications (recipient_person_id, kind, title, body, payload)
    values (
      v_rec.person_id,
      'review_reminder',
      'Rappel d''évaluation : ' || v_rec.number,
      'Merci de compléter votre évaluation pour l''article "' || v_rec.title || '" (' || v_rec.number || ').',
      jsonb_build_object('event_id', p_event_id, 'submission_number', v_rec.number)
    );
    v_count := v_count + 1;
  end loop;

  return v_count;
end $$;

revoke all on function public.send_reminders(uuid) from public, anon;
grant execute on function public.send_reminders(uuid) to authenticated;

create or replace function public.decide_submission(
  p_submission_id uuid,
  p_decision text,
  p_comment text default ''
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_person_id uuid;
  v_sub public.submissions%rowtype;
  v_event public.events%rowtype;
  v_submitted_count int;
begin
  if auth.uid() is null then
    raise exception 'forbidden' using errcode = '42501';
  end if;
  v_person_id := private.current_person_id();

  if p_decision not in ('accepted', 'rejected', 'minor_revision') then
    raise exception 'invalid_decision' using errcode = '22023';
  end if;

  select * into v_sub from public.submissions where id = p_submission_id for update;
  if not found then
    raise exception 'submission_not_found' using errcode = 'P0002';
  end if;
  select * into v_event from public.events where id = v_sub.event_id;

  if v_event.organizer_person_id <> v_person_id
     and not exists (
       select 1 from private.committee_members cm
       where cm.event_id = v_sub.event_id and cm.person_id = v_person_id and cm.role = 'chair'
     ) then
    raise exception 'forbidden' using errcode = '42501';
  end if;

  -- Business rule: chair or organizer who authored the paper cannot decide on it
  if exists (
    select 1 from private.submission_authors sa
    where sa.submission_id = p_submission_id
      and (sa.submitter_person_id = v_person_id or sa.person_id = v_person_id)
  ) then
    raise exception 'author_cannot_decide_own_submission' using errcode = '42501';
  end if;

  select count(*)::int into v_submitted_count
  from private.review_assignments
  where submission_id = p_submission_id
    and status = 'submitted';

  if v_submitted_count < v_event.reviewers_per_paper then
    raise exception 'required_reviews_not_completed' using errcode = '22023';
  end if;

  update public.submissions
  set status = p_decision,
      decision = p_decision,
      decision_comment = coalesce(trim(p_comment), ''),
      decided_at = now(),
      updated_at = now()
  where id = p_submission_id;

  perform private.log_audit(
    v_person_id,
    'submission_decided',
    'submission',
    p_submission_id,
    jsonb_build_object('decision', p_decision)
  );
end $$;

revoke all on function public.decide_submission(uuid, text, text) from public, anon;
grant execute on function public.decide_submission(uuid, text, text) to authenticated;

create or replace function public.release_report(p_submission_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_person_id uuid;
  v_sub public.submissions%rowtype;
  v_event public.events%rowtype;
  v_author_pid uuid;
begin
  if auth.uid() is null then
    raise exception 'forbidden' using errcode = '42501';
  end if;
  v_person_id := private.current_person_id();

  select * into v_sub from public.submissions where id = p_submission_id for update;
  if not found then
    raise exception 'submission_not_found' using errcode = 'P0002';
  end if;
  select * into v_event from public.events where id = v_sub.event_id;

  if v_event.organizer_person_id <> v_person_id
     and not exists (
       select 1 from private.committee_members cm
       where cm.event_id = v_sub.event_id and cm.person_id = v_person_id and cm.role = 'chair'
     ) then
    raise exception 'forbidden' using errcode = '42501';
  end if;

  if exists (
    select 1 from private.submission_authors sa
    where sa.submission_id = p_submission_id
      and (sa.submitter_person_id = v_person_id or sa.person_id = v_person_id)
  ) then
    raise exception 'author_cannot_release_own_report' using errcode = '42501';
  end if;

  if v_sub.decision is null then
    raise exception 'decision_required_before_release' using errcode = '22023';
  end if;

  update public.submissions set report_released_at = now() where id = p_submission_id;

  for v_author_pid in
    select distinct coalesce(sa.person_id, sa.submitter_person_id)
    from private.submission_authors sa
    where sa.submission_id = p_submission_id
      and sa.is_corresponding = true
  loop
    insert into private.notifications (recipient_person_id, kind, title, body, payload)
    values (
      v_author_pid,
      'decision_released',
      'Décision disponible : ' || v_sub.number,
      'La décision (' || v_sub.decision || ') et le rapport anonymisé pour "' || v_sub.title || '" sont disponibles.',
      jsonb_build_object('submission_id', p_submission_id, 'number', v_sub.number, 'decision', v_sub.decision)
    );
  end loop;
end $$;

revoke all on function public.release_report(uuid) from public, anon;
grant execute on function public.release_report(uuid) to authenticated;

create or replace function public.rpc_author_reviews(p_submission_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_person_id uuid;
  v_sub public.submissions%rowtype;
  v_reviews jsonb;
begin
  if auth.uid() is null then
    raise exception 'forbidden' using errcode = '42501';
  end if;
  v_person_id := private.current_person_id();

  if not exists (
    select 1 from private.submission_authors sa
    where sa.submission_id = p_submission_id
      and (sa.submitter_person_id = v_person_id or sa.person_id = v_person_id)
  ) then
    raise exception 'forbidden' using errcode = '42501';
  end if;

  select * into v_sub from public.submissions where id = p_submission_id;

  if v_sub.report_released_at is null then
    return jsonb_build_object(
      'submission_id', v_sub.id,
      'number', v_sub.number,
      'title', v_sub.title,
      'status', v_sub.status,
      'released', false,
      'reviews', '[]'::jsonb
    );
  end if;

  -- Anonymized labels (Évaluateur A, B, ...), NO confidential_comment, NO reviewer identity!
  select coalesce(jsonb_agg(
    jsonb_build_object(
      'reviewer_label', 'Évaluateur ' || chr(64 + rn),
      'overall_score', overall_score,
      'scores', scores,
      'comment_to_authors', comment_to_authors
    )
    order by rn
  ), '[]'::jsonb)
  into v_reviews
  from (
    select
      row_number() over (order by rv.submitted_at, rv.id) as rn,
      rv.overall_score,
      rv.scores,
      rv.comment_to_authors
    from private.review_assignments ra
    join private.reviews rv on rv.assignment_id = ra.id
    where ra.submission_id = p_submission_id
  ) sub;

  return jsonb_build_object(
    'submission_id', v_sub.id,
    'number', v_sub.number,
    'title', v_sub.title,
    'status', v_sub.status,
    'decision', v_sub.decision,
    'decision_comment', v_sub.decision_comment,
    'released', true,
    'average_score', (
      select round(avg(rv.overall_score), 2)
      from private.review_assignments ra
      join private.reviews rv on rv.assignment_id = ra.id
      where ra.submission_id = p_submission_id
    ),
    'reviews', v_reviews
  );
end $$;

revoke all on function public.rpc_author_reviews(uuid) from public, anon;
grant execute on function public.rpc_author_reviews(uuid) to authenticated;

create or replace function public.rpc_my_chair_events()
returns table (
  id uuid,
  title_fr text,
  slug text,
  status text,
  call_status text,
  registration_status text,
  phase text,
  call_closes_at timestamptz,
  starts_at timestamptz,
  is_organizer boolean,
  is_chair boolean
)
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_person_id uuid;
begin
  if auth.uid() is null then
    raise exception 'forbidden' using errcode = '42501';
  end if;
  v_person_id := private.current_person_id();

  return query
  select
    e.id,
    e.title_fr,
    e.slug,
    e.status,
    e.call_status,
    e.registration_status,
    e.phase,
    e.call_closes_at,
    e.starts_at,
    (e.organizer_person_id = v_person_id) as is_organizer,
    exists (
      select 1 from private.committee_members cm
      where cm.event_id = e.id and cm.person_id = v_person_id and cm.role = 'chair'
    ) as is_chair
  from public.events e
  where e.status = 'approved'
    and (
      e.organizer_person_id = v_person_id
      or exists (
        select 1 from private.committee_members cm
        where cm.event_id = e.id and cm.person_id = v_person_id and cm.role = 'chair'
      )
    )
  order by e.starts_at desc;
end $$;

revoke all on function public.rpc_my_chair_events() from public, anon;
grant execute on function public.rpc_my_chair_events() to authenticated;

create or replace function public.rpc_event_reviewers_for_chair(p_event_id uuid)
returns table (
  member_id uuid,
  full_name text,
  affiliation_text text
)
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_person_id uuid;
  v_org_id uuid;
begin
  if auth.uid() is null then
    raise exception 'forbidden' using errcode = '42501';
  end if;
  v_person_id := private.current_person_id();
  select organizer_person_id into v_org_id from public.events where id = p_event_id;
  if not found then
    raise exception 'event_not_found' using errcode = 'P0002';
  end if;
  if v_org_id <> v_person_id
     and not exists (
       select 1 from private.committee_members cm
       where cm.event_id = p_event_id and cm.person_id = v_person_id and cm.role = 'chair'
     ) then
    raise exception 'forbidden' using errcode = '42501';
  end if;

  return query
  select cm.id as member_id, cm.full_name, cm.affiliation_text
  from private.committee_members cm
  where cm.event_id = p_event_id
    and cm.role = 'reviewer'
  order by cm.full_name asc;
end $$;

revoke all on function public.rpc_event_reviewers_for_chair(uuid) from public, anon;
grant execute on function public.rpc_event_reviewers_for_chair(uuid) to authenticated;


-- === 0010_registrations.sql ===
-- 0010_registrations.sql : T3.1 registration_categories, registrations, payment_attempts, gateway_events, generated_documents

create table public.registration_categories (
  id uuid primary key default gen_random_uuid(),
  event_id uuid not null references public.events(id) on delete cascade,
  code text not null,
  name_fr text not null,
  name_en text not null,
  price bigint not null check (price >= 0),
  currency text not null default 'DZD',
  sort_order int not null default 0,
  created_at timestamptz not null default now(),
  unique (event_id, code)
);

create index reg_categories_event_idx on public.registration_categories (event_id, sort_order);

alter table public.registration_categories enable row level security;
revoke all on table public.registration_categories from public, anon, authenticated;
grant select (id, event_id, code, name_fr, name_en, price, currency, sort_order)
  on public.registration_categories to anon, authenticated;
grant all on table public.registration_categories to service_role;

create policy reg_categories_public_read on public.registration_categories
  for select to anon, authenticated
  using (
    exists (
      select 1 from public.events e
      where e.id = registration_categories.event_id
        and e.status = 'approved'
    )
  );

create or replace function private.seed_default_registration_categories(p_event_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if not exists (select 1 from public.registration_categories where event_id = p_event_id) then
    insert into public.registration_categories (event_id, code, name_fr, name_en, price, currency, sort_order) values
      (p_event_id, 'presenter', 'Présentateur', 'Presenter', 5000, 'DZD', 1),
      (p_event_id, 'listener',  'Auditeur',     'Listener',  3000, 'DZD', 2),
      (p_event_id, 'student',   'Étudiant',     'Student',   1500, 'DZD', 3)
    on conflict (event_id, code) do nothing;
  end if;
end $$;

revoke all on function private.seed_default_registration_categories(uuid) from public, anon, authenticated;

-- ============================================================================
-- Private registration, payment, and generated documents tables
-- ============================================================================

create table private.registrations (
  id uuid primary key default gen_random_uuid(),
  event_id uuid not null references public.events(id) on delete cascade,
  person_id uuid not null references private.persons(id) on delete restrict,
  category_id uuid not null references public.registration_categories(id) on delete restrict,
  amount_due bigint not null check (amount_due >= 0),
  currency text not null default 'DZD',
  status text not null default 'pending_payment'
    check (status in ('pending_payment', 'paid', 'cancelled')),
  needs_review boolean not null default false,
  access_token_hash text not null unique,
  token_expires_at timestamptz not null default (now() + interval '180 days'),
  checked_in_at timestamptz,
  checked_in_by uuid references private.persons(id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (event_id, person_id)
);

create index registrations_event_idx on private.registrations (event_id, status);
create index registrations_token_idx on private.registrations (access_token_hash);

revoke all on table private.registrations from public, anon, authenticated;
grant select, insert, update, delete on table private.registrations to service_role;

create table private.payment_attempts (
  id uuid primary key default gen_random_uuid(),
  registration_id uuid not null references private.registrations(id) on delete cascade,
  status text not null default 'initiated'
    check (status in ('initiated', 'succeeded', 'failed', 'expired')),
  amount bigint not null check (amount >= 0),
  currency text not null default 'DZD',
  provider text not null default 'mock_satim',
  provider_ref text,
  expires_at timestamptz not null default (now() + interval '15 minutes'),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

-- Enforce at most ONE open attempt per registration
create unique index one_open_attempt
  on private.payment_attempts (registration_id)
  where status = 'initiated';

create index payment_attempts_reg_idx on private.payment_attempts (registration_id, created_at desc);

revoke all on table private.payment_attempts from public, anon, authenticated;
grant select, insert, update, delete on table private.payment_attempts to service_role;

create table private.gateway_events (
  id uuid primary key default gen_random_uuid(),
  provider text not null,
  external_event_id text not null,
  attempt_id uuid references private.payment_attempts(id) on delete set null,
  raw_payload jsonb not null default '{}'::jsonb,
  processing_result text not null,
  created_at timestamptz not null default now(),
  unique (provider, external_event_id)
);

revoke all on table private.gateway_events from public, anon, authenticated;
grant select, insert, update, delete on table private.gateway_events to service_role;

create table private.generated_documents (
  id uuid primary key default gen_random_uuid(),
  registration_id uuid not null references private.registrations(id) on delete cascade,
  type text not null check (type in ('receipt', 'badge', 'attestation')),
  verification_code text not null unique,
  metadata jsonb not null default '{}'::jsonb,
  revoked_at timestamptz,
  replaced_by uuid references private.generated_documents(id) on delete set null,
  created_at timestamptz not null default now()
);

create unique index generated_documents_active_uq
  on private.generated_documents (registration_id, type)
  where revoked_at is null;
create index generated_documents_code_idx on private.generated_documents (verification_code);

revoke all on table private.generated_documents from public, anon, authenticated;
grant select, insert, update, delete on table private.generated_documents to service_role;


-- === 0011_registrations_payment_rpcs.sql ===
-- 0011_registrations_payment_rpcs.sql : T3.2/T3.3 registration creation, payment retry, gateway idempotency, polling

create or replace function public.open_registration(p_event_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_person_id uuid;
  v_event public.events%rowtype;
begin
  if auth.uid() is null then
    raise exception 'forbidden' using errcode = '42501';
  end if;
  v_person_id := private.current_person_id();

  select * into v_event from public.events where id = p_event_id for update;
  if not found then
    raise exception 'event_not_found' using errcode = 'P0002';
  end if;
  if v_event.organizer_person_id <> v_person_id then
    raise exception 'forbidden' using errcode = '42501';
  end if;
  if v_event.status <> 'approved' then
    raise exception 'event_must_be_approved' using errcode = '42501';
  end if;

  perform private.seed_default_registration_categories(p_event_id);

  update public.events set registration_status = 'open' where id = p_event_id;
  perform private.log_audit(v_person_id, 'registration_opened', 'event', p_event_id, '{}'::jsonb);
end $$;

revoke all on function public.open_registration(uuid) from public, anon;
grant execute on function public.open_registration(uuid) to authenticated;

create or replace function private.issue_receipt_and_badge(
  p_registration_id uuid,
  p_provider_ref text default null
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_reg private.registrations%rowtype;
begin
  select * into v_reg from private.registrations where id = p_registration_id;
  if not found then
    return;
  end if;

  insert into private.generated_documents (registration_id, type, verification_code, metadata)
  values (
    p_registration_id,
    'receipt',
    encode(extensions.gen_random_bytes(16), 'hex'),
    jsonb_build_object(
      'amount', v_reg.amount_due,
      'currency', v_reg.currency,
      'provider_ref', coalesce(p_provider_ref, 'SIM-' || upper(left(replace(p_registration_id::text, '-', ''), 8)))
    )
  )
  on conflict (registration_id, type) where revoked_at is null do nothing;

  insert into private.generated_documents (registration_id, type, verification_code, metadata)
  values (
    p_registration_id,
    'badge',
    encode(extensions.gen_random_bytes(16), 'hex'),
    '{}'::jsonb
  )
  on conflict (registration_id, type) where revoked_at is null do nothing;
end $$;

revoke all on function private.issue_receipt_and_badge(uuid, text) from public, anon, authenticated;

-- Service-only function called by Edge create-registration
create or replace function public.svc_create_registration(
  p_event_slug text,
  p_category_id uuid,
  p_full_name text,
  p_email text,
  p_institution_id uuid default null,
  p_affiliation_text text default ''
)
returns table (
  registration_id uuid,
  attempt_id uuid,
  access_token text,
  amount_due bigint,
  currency text,
  status text
)
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_event public.events%rowtype;
  v_et public.event_types%rowtype;
  v_cat public.registration_categories%rowtype;
  v_person_id uuid;
  v_reg_id uuid;
  v_attempt_id uuid;
  v_raw_token text;
  v_token_hash text;
  v_amount bigint;
  v_status text;
  v_clean_email text := lower(trim(coalesce(p_email, '')));
begin
  if length(trim(coalesce(p_full_name, ''))) < 2 or position('@' in v_clean_email) = 0 then
    raise exception 'invalid_participant_identity' using errcode = '22023';
  end if;

  select * into v_event from public.events where slug = trim(p_event_slug);
  if not found or v_event.status <> 'approved' then
    raise exception 'event_not_available' using errcode = 'P0002';
  end if;
  if v_event.registration_status <> 'open' then
    raise exception 'registration_not_open' using errcode = '42501';
  end if;
  if v_event.phase = 'ended' then
    raise exception 'event_already_ended' using errcode = '22023';
  end if;

  select * into v_et from public.event_types where id = v_event.event_type_id;

  select * into v_cat
  from public.registration_categories
  where id = p_category_id and event_id = v_event.id;
  if not found then
    raise exception 'category_not_found' using errcode = 'P0002';
  end if;

  -- Server computes price strictly from category / event type
  v_amount := case when v_et.has_paid_registration then v_cat.price else 0 end;

  select id into v_person_id from private.persons where lower(email) = v_clean_email limit 1;
  if v_person_id is null then
    insert into private.persons (full_name, email, institution_id, affiliation_text)
    values (trim(p_full_name), v_clean_email, p_institution_id, nullif(trim(coalesce(p_affiliation_text, '')), ''))
    returning id into v_person_id;
  end if;

  -- Prevent duplicate registration for same person & event
  select * into v_reg_id
  from private.registrations
  where event_id = v_event.id and person_id = v_person_id
  limit 1;

  if v_reg_id is not null then
    raise exception 'already_registered_for_event' using errcode = '23505';
  end if;

  v_raw_token := encode(extensions.gen_random_bytes(16), 'hex');
  v_token_hash := encode(extensions.digest(v_raw_token, 'sha256'), 'hex');
  v_status := case when v_amount = 0 then 'paid' else 'pending_payment' end;

  insert into private.registrations (
    event_id, person_id, category_id, amount_due, currency, status, access_token_hash
  ) values (
    v_event.id, v_person_id, v_cat.id, v_amount, v_cat.currency, v_status, v_token_hash
  )
  returning id into v_reg_id;

  if v_amount = 0 then
    perform private.issue_receipt_and_badge(v_reg_id, 'FREE-EVENT');
  else
    insert into private.payment_attempts (registration_id, status, amount, currency)
    values (v_reg_id, 'initiated', v_amount, v_cat.currency)
    returning id into v_attempt_id;
  end if;

  perform private.log_audit(
    v_person_id,
    'registration_created',
    'registration',
    v_reg_id,
    jsonb_build_object('event_id', v_event.id, 'category', v_cat.code, 'amount_due', v_amount)
  );

  return query select v_reg_id, v_attempt_id, v_raw_token, v_amount, v_cat.currency, v_status;
end $$;

revoke all on function public.svc_create_registration(text, uuid, text, text, uuid, text)
  from public, anon, authenticated;
grant execute on function public.svc_create_registration(text, uuid, text, text, uuid, text)
  to service_role;

-- Retry payment (reuses open attempt or creates one new if previous failed/expired)
create or replace function public.retry_payment_by_token(p_access_token text)
returns table (
  registration_id uuid,
  attempt_id uuid,
  amount bigint,
  currency text,
  reg_status text
)
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_hash text;
  v_reg private.registrations%rowtype;
  v_open_attempt private.payment_attempts%rowtype;
  v_new_attempt_id uuid;
begin
  v_hash := encode(extensions.digest(trim(coalesce(p_access_token, '')), 'sha256'), 'hex');
  select * into v_reg from private.registrations where access_token_hash = v_hash for update;
  if not found or v_reg.token_expires_at < now() then
    raise exception 'invalid_or_expired_token' using errcode = '42501';
  end if;

  if v_reg.status = 'paid' then
    return query select v_reg.id, null::uuid, v_reg.amount_due, v_reg.currency, v_reg.status;
    return;
  end if;

  if v_reg.status <> 'pending_payment' then
    raise exception 'registration_not_payable' using errcode = '22023';
  end if;

  select * into v_open_attempt
  from private.payment_attempts
  where registration_id = v_reg.id
    and status = 'initiated'
  for update;

  if found then
    if v_open_attempt.expires_at > now() then
      return query select v_reg.id, v_open_attempt.id, v_open_attempt.amount, v_open_attempt.currency, v_reg.status;
      return;
    else
      update private.payment_attempts set status = 'expired', updated_at = now() where id = v_open_attempt.id;
    end if;
  end if;

  insert into private.payment_attempts (registration_id, status, amount, currency)
  values (v_reg.id, 'initiated', v_reg.amount_due, v_reg.currency)
  returning id into v_new_attempt_id;

  return query select v_reg.id, v_new_attempt_id, v_reg.amount_due, v_reg.currency, v_reg.status;
end $$;

revoke all on function public.retry_payment_by_token(text) from public;
grant execute on function public.retry_payment_by_token(text) to anon, authenticated, service_role;

create or replace function public.svc_get_attempt_info(p_attempt_id uuid)
returns table (
  attempt_id uuid,
  registration_id uuid,
  amount bigint,
  currency text,
  attempt_status text,
  reg_status text,
  event_title text,
  category_name text
)
language sql
stable
security definer
set search_path = ''
as $$
  select
    pa.id as attempt_id,
    r.id as registration_id,
    pa.amount,
    pa.currency,
    pa.status as attempt_status,
    r.status as reg_status,
    e.title_fr as event_title,
    rc.name_fr as category_name
  from private.payment_attempts pa
  join private.registrations r on r.id = pa.registration_id
  join public.events e on e.id = r.event_id
  join public.registration_categories rc on rc.id = r.category_id
  where pa.id = p_attempt_id;
$$;

revoke all on function public.svc_get_attempt_info(uuid) from public, anon, authenticated;
grant execute on function public.svc_get_attempt_info(uuid) to service_role;

-- Service-only idempotent webhook processor (P§7)
create or replace function public.svc_process_gateway_event(
  p_provider text,
  p_external_event_id text,
  p_attempt_id uuid,
  p_outcome text,
  p_raw_payload jsonb default '{}'::jsonb
)
returns text
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_event_row_id uuid;
  v_attempt private.payment_attempts%rowtype;
  v_reg private.registrations%rowtype;
  v_result text;
  v_ref text;
begin
  if p_outcome not in ('success', 'failure') then
    raise exception 'invalid_gateway_outcome' using errcode = '22023';
  end if;

  insert into private.gateway_events (
    provider, external_event_id, attempt_id, raw_payload, processing_result
  ) values (
    trim(p_provider), trim(p_external_event_id), p_attempt_id, coalesce(p_raw_payload, '{}'::jsonb), 'processing'
  )
  on conflict (provider, external_event_id) do nothing
  returning id into v_event_row_id;

  if v_event_row_id is null then
    return 'ignored_duplicate';
  end if;

  select * into v_attempt from private.payment_attempts where id = p_attempt_id for update;
  if not found then
    update private.gateway_events set processing_result = 'attempt_not_found' where id = v_event_row_id;
    raise exception 'attempt_not_found' using errcode = 'P0002';
  end if;

  select * into v_reg from private.registrations where id = v_attempt.registration_id for update;

  if p_outcome = 'success' then
    v_ref := coalesce(p_raw_payload->>'provider_ref', 'PAY-' || upper(left(replace(p_attempt_id::text, '-', ''), 8)));

    if v_reg.status = 'pending_payment' then
      -- Late success for expired attempt is accepted while registration is pending_payment
      update private.payment_attempts
      set status = 'succeeded', provider_ref = v_ref, updated_at = now()
      where id = v_attempt.id;

      update private.registrations
      set status = 'paid', updated_at = now()
      where id = v_reg.id;

      perform private.issue_receipt_and_badge(v_reg.id, v_ref);

      perform private.log_audit(
        v_reg.person_id,
        'registration_paid',
        'registration',
        v_reg.id,
        jsonb_build_object('attempt_id', v_attempt.id, 'amount', v_reg.amount_due, 'provider_ref', v_ref)
      );

      insert into private.notifications (recipient_person_id, kind, title, body, payload)
      values (
        v_reg.person_id,
        'registration_paid',
        'Inscription confirmée et payée',
        'Votre paiement de ' || v_reg.amount_due::text || ' ' || v_reg.currency || ' a été confirmé. Votre reçu et votre badge QR sont prêts.',
        jsonb_build_object('registration_id', v_reg.id, 'provider_ref', v_ref)
      );

      v_result := 'paid';
    elsif v_reg.status = 'paid' then
      -- Second success after already paid: no duplicate receipt!
      if v_attempt.status = 'initiated' then
        update private.payment_attempts set status = 'failed', updated_at = now() where id = v_attempt.id;
      end if;
      perform private.log_audit(
        v_reg.person_id,
        'duplicate_success',
        'registration',
        v_reg.id,
        jsonb_build_object('attempt_id', v_attempt.id, 'external_event_id', p_external_event_id)
      );
      v_result := 'duplicate_success';
    else
      v_result := 'ignored_status_' || v_reg.status;
    end if;
  else
    if v_attempt.status = 'initiated' then
      update private.payment_attempts
      set status = 'failed', updated_at = now()
      where id = v_attempt.id;
    end if;
    v_result := 'failed';
  end if;

  update private.gateway_events set processing_result = v_result where id = v_event_row_id;
  return v_result;
end $$;

revoke all on function public.svc_process_gateway_event(text, text, uuid, text, jsonb)
  from public, anon, authenticated;
grant execute on function public.svc_process_gateway_event(text, text, uuid, text, jsonb)
  to service_role;

-- Public polling RPC by token (whitelisted for anon)
create or replace function public.registration_status_by_token(p_access_token text)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_hash text;
  v_res jsonb;
begin
  v_hash := encode(extensions.digest(trim(coalesce(p_access_token, '')), 'sha256'), 'hex');

  select jsonb_build_object(
    'registration_id', r.id,
    'event_slug', e.slug,
    'event_title', e.title_fr,
    'event_phase', e.phase,
    'category_name', rc.name_fr,
    'amount_due', r.amount_due,
    'currency', r.currency,
    'status', r.status,
    'checked_in_at', r.checked_in_at,
    'open_attempt_id', (
      select pa.id from private.payment_attempts pa
      where pa.registration_id = r.id and pa.status = 'initiated' and pa.expires_at > now()
      limit 1
    ),
    'documents', coalesce((
      select jsonb_agg(
        jsonb_build_object(
          'type', gd.type,
          'verification_code', gd.verification_code,
          'created_at', gd.created_at
        )
        order by gd.type
      )
      from private.generated_documents gd
      where gd.registration_id = r.id and gd.revoked_at is null
    ), '[]'::jsonb)
  )
  into v_res
  from private.registrations r
  join public.events e on e.id = r.event_id
  join public.registration_categories rc on rc.id = r.category_id
  where r.access_token_hash = v_hash
    and r.token_expires_at > now()
  limit 1;

  return v_res;
end $$;

revoke all on function public.registration_status_by_token(text) from public;
grant execute on function public.registration_status_by_token(text) to anon, authenticated, service_role;


-- === 0012_documents_checkin_attestations.sql ===
-- 0012_documents_checkin_attestations.sql : T3.4 rpc_document_data, T3.5 check_in, T3.6 end_event, issue_attestations, verify_document

create or replace function public.rpc_document_data(p_access_token text)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_hash text;
  v_res jsonb;
begin
  v_hash := encode(extensions.digest(trim(coalesce(p_access_token, '')), 'sha256'), 'hex');

  select jsonb_build_object(
    'registration_id', r.id,
    'status', r.status,
    'full_name', p.full_name,
    'category_name', rc.name_fr,
    'amount_due', r.amount_due,
    'currency', r.currency,
    'checked_in_at', r.checked_in_at,
    'event_title', e.title_fr,
    'event_venue', e.venue,
    'event_starts_at', e.starts_at,
    'event_ends_at', e.ends_at,
    'institution_name', i.name,
    'documents', coalesce((
      select jsonb_agg(
        jsonb_build_object(
          'id', gd.id,
          'type', gd.type,
          'verification_code', gd.verification_code,
          'metadata', gd.metadata,
          'created_at', gd.created_at
        )
        order by gd.type
      )
      from private.generated_documents gd
      where gd.registration_id = r.id
        and gd.revoked_at is null
    ), '[]'::jsonb)
  )
  into v_res
  from private.registrations r
  join private.persons p on p.id = r.person_id
  join public.registration_categories rc on rc.id = r.category_id
  join public.events e on e.id = r.event_id
  join public.institutions i on i.id = e.institution_id
  where r.access_token_hash = v_hash
    and r.token_expires_at > now()
  limit 1;

  return v_res;
end $$;

revoke all on function public.rpc_document_data(text) from public;
grant execute on function public.rpc_document_data(text) to anon, authenticated, service_role;

-- T3.5 ATS check-in
create or replace function public.check_in(
  p_code text,
  p_event_id uuid default null
)
returns table (
  result text,
  participant_name text,
  category_name text,
  event_title text
)
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_person_id uuid;
  v_doc private.generated_documents%rowtype;
  v_reg private.registrations%rowtype;
  v_event public.events%rowtype;
  v_pname text;
  v_cname text;
begin
  if auth.uid() is null then
    raise exception 'forbidden' using errcode = '42501';
  end if;
  v_person_id := private.current_person_id();

  if not (
    private.has_role('ATS', null)
    or private.has_role('A3', null)
    or private.has_role('A2', null)
    or private.has_role('N4', null)
    or private.has_role('ADMIN', null)
  ) then
    raise exception 'ats_or_organizer_role_required' using errcode = '42501';
  end if;

  select * into v_doc
  from private.generated_documents
  where verification_code = trim(coalesce(p_code, ''))
    and revoked_at is null
  limit 1;

  -- Rule: only badge codes can pass check-in (attestation/receipt codes are invalid)
  if not found or v_doc.type <> 'badge' then
    return query select 'invalid'::text, null::text, null::text, null::text;
    return;
  end if;

  select * into v_reg from private.registrations where id = v_doc.registration_id for update;
  select * into v_event from public.events where id = v_reg.event_id;
  select p.full_name into v_pname from private.persons p where p.id = v_reg.person_id;
  select rc.name_fr into v_cname from public.registration_categories rc where rc.id = v_reg.category_id;

  -- Check caller has ATS/A3 for event's institution OR is organizer of that event
  if not (
    v_event.organizer_person_id = v_person_id
    or private.has_role('ATS', v_event.institution_id)
    or private.has_role('A3', v_event.institution_id)
    or private.has_role('ADMIN', null)
  ) then
    raise exception 'forbidden' using errcode = '42501';
  end if;

  if p_event_id is not null and v_reg.event_id <> p_event_id then
    return query select 'wrong_event'::text, v_pname, v_cname, v_event.title_fr;
    return;
  end if;

  if v_reg.status <> 'paid' then
    return query select 'not_paid'::text, v_pname, v_cname, v_event.title_fr;
    return;
  end if;

  if v_reg.checked_in_at is not null then
    return query select 'already_checked_in'::text, v_pname, v_cname, v_event.title_fr;
    return;
  end if;

  update private.registrations
  set checked_in_at = now(),
      checked_in_by = v_person_id,
      updated_at = now()
  where id = v_reg.id;

  perform private.log_audit(
    v_person_id,
    'attendee_checked_in',
    'registration',
    v_reg.id,
    jsonb_build_object('event_id', v_reg.event_id)
  );

  return query select 'ok'::text, v_pname, v_cname, v_event.title_fr;
end $$;

revoke all on function public.check_in(text, uuid) from public, anon;
grant execute on function public.check_in(text, uuid) to authenticated;

create or replace function public.rpc_event_attendees(p_event_id uuid)
returns table (
  registration_id uuid,
  full_name text,
  email text,
  category_name text,
  status text,
  checked_in_at timestamptz,
  badge_code text,
  has_attestation boolean
)
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_person_id uuid;
  v_event public.events%rowtype;
begin
  if auth.uid() is null then
    raise exception 'forbidden' using errcode = '42501';
  end if;
  v_person_id := private.current_person_id();
  select * into v_event from public.events where id = p_event_id;
  if not found then
    raise exception 'event_not_found' using errcode = 'P0002';
  end if;

  if not (
    v_event.organizer_person_id = v_person_id
    or private.has_role('ATS', v_event.institution_id)
    or private.has_role('A3', v_event.institution_id)
    or private.has_role('ADMIN', null)
  ) then
    raise exception 'forbidden' using errcode = '42501';
  end if;

  return query
  select
    r.id as registration_id,
    p.full_name,
    p.email,
    rc.name_fr as category_name,
    r.status,
    r.checked_in_at,
    (
      select gd.verification_code from private.generated_documents gd
      where gd.registration_id = r.id and gd.type = 'badge' and gd.revoked_at is null
      limit 1
    ) as badge_code,
    exists (
      select 1 from private.generated_documents gd
      where gd.registration_id = r.id and gd.type = 'attestation' and gd.revoked_at is null
    ) as has_attestation
  from private.registrations r
  join private.persons p on p.id = r.person_id
  join public.registration_categories rc on rc.id = r.category_id
  where r.event_id = p_event_id
  order by r.checked_in_at desc nulls last, p.full_name asc;
end $$;

revoke all on function public.rpc_event_attendees(uuid) from public, anon;
grant execute on function public.rpc_event_attendees(uuid) to authenticated;

-- T3.6 End event, issue attestations, and public verify_document
create or replace function public.end_event(p_event_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_person_id uuid;
  v_event public.events%rowtype;
begin
  if auth.uid() is null then
    raise exception 'forbidden' using errcode = '42501';
  end if;
  v_person_id := private.current_person_id();

  select * into v_event from public.events where id = p_event_id for update;
  if not found then
    raise exception 'event_not_found' using errcode = 'P0002';
  end if;
  if v_event.organizer_person_id <> v_person_id then
    raise exception 'forbidden' using errcode = '42501';
  end if;
  if v_event.status <> 'approved' then
    raise exception 'event_must_be_approved' using errcode = '42501';
  end if;

  update public.events
  set phase = 'ended',
      ended_at = now()
  where id = p_event_id;

  perform private.log_audit(v_person_id, 'event_ended', 'event', p_event_id, '{}'::jsonb);
end $$;

revoke all on function public.end_event(uuid) from public, anon;
grant execute on function public.end_event(uuid) to authenticated;

create or replace function public.issue_attestations(p_event_id uuid)
returns int
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_person_id uuid;
  v_event public.events%rowtype;
  v_reg record;
  v_count int := 0;
begin
  if auth.uid() is null then
    raise exception 'forbidden' using errcode = '42501';
  end if;
  v_person_id := private.current_person_id();

  select * into v_event from public.events where id = p_event_id;
  if not found then
    raise exception 'event_not_found' using errcode = 'P0002';
  end if;
  if v_event.organizer_person_id <> v_person_id then
    raise exception 'forbidden' using errcode = '42501';
  end if;
  if v_event.phase <> 'ended' then
    raise exception 'event_must_be_ended_before_attestations' using errcode = '22023';
  end if;

  for v_reg in
    select r.id, r.person_id
    from private.registrations r
    where r.event_id = p_event_id
      and r.status = 'paid'
      and r.checked_in_at is not null
      and not exists (
        select 1 from private.generated_documents gd
        where gd.registration_id = r.id and gd.type = 'attestation' and gd.revoked_at is null
      )
  loop
    insert into private.generated_documents (registration_id, type, verification_code, metadata)
    values (
      v_reg.id,
      'attestation',
      encode(extensions.gen_random_bytes(16), 'hex'),
      jsonb_build_object('event_id', p_event_id)
    );

    insert into private.notifications (recipient_person_id, kind, title, body, payload)
    values (
      v_reg.person_id,
      'attestation_issued',
      'Attestation de participation disponible',
      'Votre attestation pour "' || v_event.title_fr || '" a été émise.',
      jsonb_build_object('event_id', p_event_id, 'registration_id', v_reg.id)
    );

    v_count := v_count + 1;
  end loop;

  perform private.log_audit(
    v_person_id,
    'attestations_issued',
    'event',
    p_event_id,
    jsonb_build_object('count', v_count)
  );

  return v_count;
end $$;

revoke all on function public.issue_attestations(uuid) from public, anon;
grant execute on function public.issue_attestations(uuid) to authenticated;

create or replace function private.mask_name(p_name text)
returns text
language sql
immutable
set search_path = ''
as $$
  select string_agg(
    case
      when length(word) <= 1 then word
      else substr(word, 1, 1) || repeat('*', greatest(2, length(word) - 1))
    end,
    ' '
  )
  from unnest(regexp_split_to_array(trim(coalesce(p_name, '')), '\s+')) as word;
$$;

revoke all on function private.mask_name(text) from public, anon, authenticated;

-- Public certificate verification (whitelisted for anon; refuses badge codes!)
create or replace function public.verify_document(p_code text)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_res jsonb;
begin
  select jsonb_build_object(
    'valid', (gd.revoked_at is null),
    'doc_type', gd.type,
    'masked_name', private.mask_name(p.full_name),
    'event_title', e.title_fr,
    'event_date', e.starts_at,
    'status', case when gd.revoked_at is null then 'active' else 'revoked' end
  )
  into v_res
  from private.generated_documents gd
  join private.registrations r on r.id = gd.registration_id
  join private.persons p on p.id = r.person_id
  join public.events e on e.id = r.event_id
  where gd.verification_code = trim(coalesce(p_code, ''))
    and gd.type = 'attestation'
  limit 1;

  if v_res is null then
    return jsonb_build_object('valid', false, 'status', 'invalid');
  end if;

  return v_res;
end $$;

revoke all on function public.verify_document(text) from public;
grant execute on function public.verify_document(text) to anon, authenticated, service_role;


-- === 0013_demo_reset.sql ===
-- 0013_demo_reset.sql : T4.1 Full idempotent demo seed helper + guarded reset_demo()

create table if not exists private.app_settings (
  key text primary key,
  value text not null,
  updated_at timestamptz not null default now()
);

revoke all on table private.app_settings from public, anon, authenticated;
grant select, insert, update, delete on table private.app_settings to service_role;

insert into private.app_settings (key, value)
values ('demo_mode', 'true')
on conflict (key) do nothing;

create or replace function private.apply_demo_seed()
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_pw_hash text := extensions.crypt('DemoR6!2026', extensions.gen_salt('bf'));
  v_now timestamptz := now();
  v_ev1 uuid := 'e0000000-0000-0000-0000-000000000001';
  v_ev2 uuid := 'e0000000-0000-0000-0000-000000000002';
  v_theme_ids uuid[];
  v_cat_pres uuid;
  v_cat_list uuid;
  v_cat_stud uuid;
  v_cat_id uuid;
  v_amount bigint;
  i int;
  v_sub_id uuid;
  v_reg_id uuid;
  v_pid uuid;
  v_inst uuid;
  v_aff text;
  v_author_name text;
  v_author_email text;
  v_tok_raw text;
  v_tok_hash text;
begin
  perform set_config('app.resetting_demo', 'on', true);

  -- 1. Institutions (A, B, C independent roots; D, E, F external)
  insert into public.institutions (id, code, name, aliases, parent_id, kind) values
    ('11111111-0000-0000-0000-000000000001', 'UNIV_A', 'Université A (R6)', array['Univ A', 'UA', 'Université R6'], null, 'university'),
    ('11111111-0000-0000-0000-000000000011', 'FAC_A1', 'Faculté des Sciences (Univ A)', array['Fac Sciences A', 'FS-UA'], '11111111-0000-0000-0000-000000000001', 'faculty'),
    ('11111111-0000-0000-0000-000000000012', 'DEPT_A1', 'Département Informatique (Univ A)', array['Dept Info A'], '11111111-0000-0000-0000-000000000011', 'department'),
    ('11111111-0000-0000-0000-000000000013', 'LAB_A1', 'Laboratoire RIIMA (Univ A)', array['RIIMA', 'Lab A1'], '11111111-0000-0000-0000-000000000012', 'lab'),
    ('11111111-0000-0000-0000-000000000002', 'UNIV_B', 'École Nationale Polytechnique B', array['ENP B', 'Ecole B', 'Institution B'], null, 'university'),
    ('11111111-0000-0000-0000-000000000021', 'LAB_B1', 'Laboratoire Systèmes B', array['Lab B1', 'Systèmes B'], '11111111-0000-0000-0000-000000000002', 'lab'),
    ('11111111-0000-0000-0000-000000000003', 'UNIV_C', 'Université C des Sciences et Technologie', array['UST C', 'Univ C', 'Institution C'], null, 'university'),
    ('11111111-0000-0000-0000-000000000004', 'EXT_D',  'Université Externe D', array['Univ D', 'External D', 'Institution D'], null, 'external'),
    ('11111111-0000-0000-0000-000000000005', 'EXT_E',  'Institut Externe E', array['Inst E', 'External E', 'Institution E'], null, 'external'),
    ('11111111-0000-0000-0000-000000000006', 'EXT_F',  'Centre de Recherche F', array['CR F', 'Centre F', 'Institution F'], null, 'external')
  on conflict (id) do nothing;

  -- 2. Auth Users & Identities (14 demo accounts)
  insert into auth.users (
    id, instance_id, aud, role, email, encrypted_password,
    email_confirmed_at, raw_app_meta_data, raw_user_meta_data,
    confirmation_token, recovery_token, email_change, email_change_token_new,
    email_change_token_current, phone_change, phone_change_token, reauthentication_token,
    is_super_admin, created_at, updated_at
  )
  select
    u.auth_id,
    '00000000-0000-0000-0000-000000000000'::uuid,
    'authenticated',
    'authenticated',
    u.email,
    v_pw_hash,
    v_now,
    '{"provider":"email","providers":["email"]}'::jsonb,
    jsonb_build_object('full_name', u.full_name),
    '', '', '', '', '', '', '', '',
    false,
    v_now,
    v_now
  from (values
    ('a0000000-0000-0000-0000-000000000001'::uuid, 'directeur@demo.r6.test',  'Dr. Karim Benali'),
    ('a0000000-0000-0000-0000-000000000002'::uuid, 'doyen@demo.r6.test',      'Pr. Samira Khelifi'),
    ('a0000000-0000-0000-0000-000000000003'::uuid, 'rectorat@demo.r6.test',   'Pr. Mourad Mansouri'),
    ('a0000000-0000-0000-0000-000000000004'::uuid, 'n1@demo.r6.test',         'Dr. Yasmine Toumi'),
    ('a0000000-0000-0000-0000-000000000005'::uuid, 'chair@demo.r6.test',      'Pr. Rachid Meziane'),
    ('a0000000-0000-0000-0000-000000000006'::uuid, 'reviewer2@demo.r6.test',  'Dr. Nadia Bouzid'),
    ('a0000000-0000-0000-0000-000000000007'::uuid, 'reviewer3@demo.r6.test',  'Dr. Sofiane Haddad'),
    ('a0000000-0000-0000-0000-000000000008'::uuid, 'reviewer4@demo.r6.test',  'Dr. Amel Ziani'),
    ('a0000000-0000-0000-0000-000000000009'::uuid, 'reviewer5@demo.r6.test',  'Pr. Farid Ouali'),
    ('a0000000-0000-0000-0000-000000000010'::uuid, 'reviewer6@demo.r6.test',  'Dr. Leila Cherif'),
    ('a0000000-0000-0000-0000-000000000011'::uuid, 'auteur.ext@demo.r6.test', 'Dr. Tariq Belkacem'),
    ('a0000000-0000-0000-0000-000000000012'::uuid, 'auteur1@demo.r6.test',    'Dr. Meriem Saidi'),
    ('a0000000-0000-0000-0000-000000000013'::uuid, 'auteur2@demo.r6.test',    'Dr. Walid Brahimi'),
    ('a0000000-0000-0000-0000-000000000014'::uuid, 'ats@demo.r6.test',        'M. Adel Djabri')
  ) as u(auth_id, email, full_name)
  on conflict (id) do nothing;

  insert into auth.identities (
    id, user_id, provider_id, identity_data, provider, last_sign_in_at, created_at, updated_at
  )
  select
    u.auth_id,
    u.auth_id,
    u.auth_id::text,
    jsonb_build_object('sub', u.auth_id::text, 'email', u.email),
    'email',
    v_now,
    v_now,
    v_now
  from (values
    ('a0000000-0000-0000-0000-000000000001'::uuid, 'directeur@demo.r6.test'),
    ('a0000000-0000-0000-0000-000000000002'::uuid, 'doyen@demo.r6.test'),
    ('a0000000-0000-0000-0000-000000000003'::uuid, 'rectorat@demo.r6.test'),
    ('a0000000-0000-0000-0000-000000000004'::uuid, 'n1@demo.r6.test'),
    ('a0000000-0000-0000-0000-000000000005'::uuid, 'chair@demo.r6.test'),
    ('a0000000-0000-0000-0000-000000000006'::uuid, 'reviewer2@demo.r6.test'),
    ('a0000000-0000-0000-0000-000000000007'::uuid, 'reviewer3@demo.r6.test'),
    ('a0000000-0000-0000-0000-000000000008'::uuid, 'reviewer4@demo.r6.test'),
    ('a0000000-0000-0000-0000-000000000009'::uuid, 'reviewer5@demo.r6.test'),
    ('a0000000-0000-0000-0000-000000000010'::uuid, 'reviewer6@demo.r6.test'),
    ('a0000000-0000-0000-0000-000000000011'::uuid, 'auteur.ext@demo.r6.test'),
    ('a0000000-0000-0000-0000-000000000012'::uuid, 'auteur1@demo.r6.test'),
    ('a0000000-0000-0000-0000-000000000013'::uuid, 'auteur2@demo.r6.test'),
    ('a0000000-0000-0000-0000-000000000014'::uuid, 'ats@demo.r6.test')
  ) as u(auth_id, email)
  on conflict do nothing;

  -- 3. Persons & Roles
  insert into private.persons (id, full_name, email, auth_user_id, institution_id, affiliation_text) values
    ('b0000000-0000-0000-0000-000000000001', 'Dr. Karim Benali',   'directeur@demo.r6.test',  'a0000000-0000-0000-0000-000000000001', '11111111-0000-0000-0000-000000000013', 'Laboratoire RIIMA (Univ A)'),
    ('b0000000-0000-0000-0000-000000000002', 'Pr. Samira Khelifi', 'doyen@demo.r6.test',      'a0000000-0000-0000-0000-000000000002', '11111111-0000-0000-0000-000000000011', 'Faculté des Sciences (Univ A)'),
    ('b0000000-0000-0000-0000-000000000003', 'Pr. Mourad Mansouri','rectorat@demo.r6.test',   'a0000000-0000-0000-0000-000000000003', '11111111-0000-0000-0000-000000000001', 'Rectorat Université A (R6)'),
    ('b0000000-0000-0000-0000-000000000004', 'Dr. Yasmine Toumi',  'n1@demo.r6.test',         'a0000000-0000-0000-0000-000000000004', '11111111-0000-0000-0000-000000000012', 'Département Informatique (Univ A)'),
    ('b0000000-0000-0000-0000-000000000005', 'Pr. Rachid Meziane', 'chair@demo.r6.test',      'a0000000-0000-0000-0000-000000000005', '11111111-0000-0000-0000-000000000001', 'Université A (R6)'),
    ('b0000000-0000-0000-0000-000000000006', 'Dr. Nadia Bouzid',   'reviewer2@demo.r6.test',  'a0000000-0000-0000-0000-000000000006', '11111111-0000-0000-0000-000000000002', 'École Nationale Polytechnique B'),
    ('b0000000-0000-0000-0000-000000000007', 'Dr. Sofiane Haddad', 'reviewer3@demo.r6.test',  'a0000000-0000-0000-0000-000000000007', '11111111-0000-0000-0000-000000000003', 'Université C des Sciences et Technologie'),
    ('b0000000-0000-0000-0000-000000000008', 'Dr. Amel Ziani',     'reviewer4@demo.r6.test',  'a0000000-0000-0000-0000-000000000008', '11111111-0000-0000-0000-000000000021', 'Laboratoire Systèmes B'),
    ('b0000000-0000-0000-0000-000000000009', 'Pr. Farid Ouali',    'reviewer5@demo.r6.test',  'a0000000-0000-0000-0000-000000000009', '11111111-0000-0000-0000-000000000004', 'Université Externe D'),
    ('b0000000-0000-0000-0000-000000000010', 'Dr. Leila Cherif',   'reviewer6@demo.r6.test',  'a0000000-0000-0000-0000-000000000010', '11111111-0000-0000-0000-000000000005', 'Institut Externe E'),
    ('b0000000-0000-0000-0000-000000000011', 'Dr. Tariq Belkacem', 'auteur.ext@demo.r6.test', 'a0000000-0000-0000-0000-000000000011', '11111111-0000-0000-0000-000000000004', 'Université Externe D'),
    ('b0000000-0000-0000-0000-000000000012', 'Dr. Meriem Saidi',   'auteur1@demo.r6.test',    'a0000000-0000-0000-0000-000000000012', '11111111-0000-0000-0000-000000000013', 'Laboratoire RIIMA (Univ A)'),
    ('b0000000-0000-0000-0000-000000000013', 'Dr. Walid Brahimi',  'auteur2@demo.r6.test',    'a0000000-0000-0000-0000-000000000013', '11111111-0000-0000-0000-000000000003', 'Université C des Sciences et Technologie'),
    ('b0000000-0000-0000-0000-000000000014', 'M. Adel Djabri',     'ats@demo.r6.test',        'a0000000-0000-0000-0000-000000000014', '11111111-0000-0000-0000-000000000001', 'Administration Université A (R6)')
  on conflict (id) do nothing;

  insert into private.person_roles (person_id, role, institution_id) values
    ('b0000000-0000-0000-0000-000000000001', 'A2',  '11111111-0000-0000-0000-000000000013'),
    ('b0000000-0000-0000-0000-000000000001', 'N4',  '11111111-0000-0000-0000-000000000013'),
    ('b0000000-0000-0000-0000-000000000002', 'N2',  '11111111-0000-0000-0000-000000000011'),
    ('b0000000-0000-0000-0000-000000000003', 'N3',  null),
    ('b0000000-0000-0000-0000-000000000004', 'N1',  '11111111-0000-0000-0000-000000000012'),
    ('b0000000-0000-0000-0000-000000000014', 'ATS', '11111111-0000-0000-0000-000000000001'),
    ('b0000000-0000-0000-0000-000000000014', 'A3',  '11111111-0000-0000-0000-000000000001')
  on conflict do nothing;

  -- 4. Event 1 (Study day approved + call open + registration open for Steps 4-8)
  insert into public.events (
    id, event_type_id, organizer_person_id, institution_id,
    title_fr, title_en, slug, objectives, venue,
    starts_at, ends_at, call_opens_at, call_closes_at,
    reviewers_per_paper, planned_budget, allocated_budget, budget_code,
    status, call_status, registration_status, phase,
    submission_counter, submitted_at, approved_at
  ) values (
    v_ev1,
    '10000000-0000-0000-0000-000000000002',
    'b0000000-0000-0000-0000-000000000001',
    '11111111-0000-0000-0000-000000000013',
    'Journée d''Étude IA & Systèmes Intelligents 2026',
    'AI & Intelligent Systems Study Day 2026',
    'journee-ia-2026',
    'Réunir chercheurs et doctorants autour des avancées en IA, cybersécurité et systèmes distribués.',
    'Grand Amphithéâtre — Université A',
    v_now + interval '21 days',
    v_now + interval '22 days',
    v_now - interval '5 days',
    v_now + interval '10 days',
    2,
    250000,
    240000,
    'BUD-2026-IA01',
    'approved',
    'open',
    'open',
    'upcoming',
    12,
    v_now - interval '10 days',
    v_now - interval '7 days'
  )
  on conflict (id) do nothing;

  insert into private.event_validations (
    id, event_id, level, decision, opinion, allocated_amount, allocated_resources, budget_code, validator_person_id
  ) values
    ('e1000000-0000-0000-0000-000000000001', v_ev1, 'N2', 'approved', 'Avis très favorable de la faculté', null, 'Salle B + Amphithéâtre', null, 'b0000000-0000-0000-0000-000000000002'),
    ('e1000000-0000-0000-0000-000000000002', v_ev1, 'N3', 'approved', 'Approuvé par le rectorat', 240000, 'Grand Amphithéâtre + Sonorisation', 'BUD-2026-IA01', 'b0000000-0000-0000-0000-000000000003')
  on conflict (id) do nothing;

  -- 4 themes
  insert into public.event_themes (id, event_id, title, sort_order) values
    ('e2000000-0000-0000-0000-000000000001', v_ev1, 'Intelligence Artificielle', 1),
    ('e2000000-0000-0000-0000-000000000002', v_ev1, 'Systèmes Distribués', 2),
    ('e2000000-0000-0000-0000-000000000003', v_ev1, 'Cybersécurité & Confiance', 3),
    ('e2000000-0000-0000-0000-000000000004', v_ev1, 'Science des Données', 4)
  on conflict (id) do nothing;

  v_theme_ids := array[
    'e2000000-0000-0000-0000-000000000001'::uuid,
    'e2000000-0000-0000-0000-000000000002'::uuid,
    'e2000000-0000-0000-0000-000000000003'::uuid,
    'e2000000-0000-0000-0000-000000000004'::uuid
  ];

  perform private.seed_default_review_criteria(v_ev1);
  perform private.seed_default_registration_categories(v_ev1);

  -- 6 committee members: M1 chair (A), M2 (B), M3 (C), M4 (B), M5 ext (D), M6 ext (E)
  insert into private.committee_members (
    id, event_id, person_id, full_name, email, role, is_external, institution_id, affiliation_text, invited_at, accepted_at
  ) values
    ('e3000000-0000-0000-0000-000000000001', v_ev1, 'b0000000-0000-0000-0000-000000000005', 'Pr. Rachid Meziane', 'chair@demo.r6.test',     'chair',    false, '11111111-0000-0000-0000-000000000001', 'Université A (R6)', null, v_now),
    ('e3000000-0000-0000-0000-000000000002', v_ev1, 'b0000000-0000-0000-0000-000000000006', 'Dr. Nadia Bouzid',   'reviewer2@demo.r6.test', 'reviewer', false, '11111111-0000-0000-0000-000000000002', 'École Nationale Polytechnique B', null, v_now),
    ('e3000000-0000-0000-0000-000000000003', v_ev1, 'b0000000-0000-0000-0000-000000000007', 'Dr. Sofiane Haddad', 'reviewer3@demo.r6.test', 'reviewer', false, '11111111-0000-0000-0000-000000000003', 'Université C des Sciences et Technologie', null, v_now),
    ('e3000000-0000-0000-0000-000000000004', v_ev1, 'b0000000-0000-0000-0000-000000000008', 'Dr. Amel Ziani',     'reviewer4@demo.r6.test', 'reviewer', false, '11111111-0000-0000-0000-000000000021', 'Laboratoire Systèmes B', null, v_now),
    ('e3000000-0000-0000-0000-000000000005', v_ev1, 'b0000000-0000-0000-0000-000000000009', 'Pr. Farid Ouali',    'reviewer5@demo.r6.test', 'reviewer', true,  '11111111-0000-0000-0000-000000000004', 'Université Externe D', v_now - interval '4 days', v_now - interval '3 days'),
    ('e3000000-0000-0000-0000-000000000006', v_ev1, 'b0000000-0000-0000-0000-000000000010', 'Dr. Leila Cherif',   'reviewer6@demo.r6.test', 'reviewer', true,  '11111111-0000-0000-0000-000000000005', 'Institut Externe E', v_now - interval '4 days', v_now - interval '3 days')
  on conflict (id) do nothing;

  -- 5. 12 seeded papers across 3 independent institutions (A, B, C), anon_verified_at set
  for i in 1..12 loop
    v_sub_id := ('f0000000-0000-0000-0000-0000000000' || lpad(i::text, 2, '0'))::uuid;
    if i <= 4 then
      v_inst := '11111111-0000-0000-0000-000000000013';
      v_aff := 'Laboratoire RIIMA (Univ A)';
      v_author_name := 'Dr. Meriem Saidi';
      v_author_email := 'auteur1@demo.r6.test';
      v_pid := 'b0000000-0000-0000-0000-000000000012';
    elsif i <= 8 then
      v_inst := '11111111-0000-0000-0000-000000000002';
      v_aff := 'École Nationale Polytechnique B';
      v_author_name := 'Dr. Yacine Mansour';
      v_author_email := 'auteur.b' || i::text || '@demo.r6.test';
      v_pid := null;
    else
      v_inst := '11111111-0000-0000-0000-000000000003';
      v_aff := 'Université C des Sciences et Technologie';
      v_author_name := 'Dr. Walid Brahimi';
      v_author_email := 'auteur2@demo.r6.test';
      v_pid := 'b0000000-0000-0000-0000-000000000013';
    end if;

    insert into public.submissions (id, event_id, theme_id, number, title, abstract, keywords, status)
    values (
      v_sub_id,
      v_ev1,
      v_theme_ids[((i - 1) % 4) + 1],
      'journee-ia-2026-' || lpad(i::text, 3, '0'),
      'Contribution scientifique #' || i::text || ' : Modèles fiables pour la recherche',
      'Résumé scientifique anonymisé de l''article #' || i::text || ' présentant la méthodologie et les résultats expérimentaux.',
      array['ia', 'r6', 'recherche'],
      'submitted'
    )
    on conflict (id) do nothing;

    insert into private.submission_authors (
      submission_id, person_id, submitter_person_id, full_name, email,
      institution_id, affiliation_text, affiliation_unknown, is_corresponding, author_order
    ) values (
      v_sub_id,
      v_pid,
      coalesce(v_pid, 'b0000000-0000-0000-0000-000000000012'),
      v_author_name,
      v_author_email,
      v_inst,
      v_aff,
      false,
      true,
      1
    )
    on conflict do nothing;

    insert into private.submission_files (submission_id, kind, object_path, version, uploaded_by_person_id, anon_verified_at, anon_verified_by)
    values
      (v_sub_id, 'original',   'seed/' || v_sub_id::text || '-orig.pdf', 1, coalesce(v_pid, 'b0000000-0000-0000-0000-000000000012'), null, null),
      (v_sub_id, 'anonymized', 'seed/' || v_sub_id::text || '-anon.pdf', 1, coalesce(v_pid, 'b0000000-0000-0000-0000-000000000012'), v_now - interval '1 day', 'b0000000-0000-0000-0000-000000000005')
    on conflict (object_path) do nothing;
  end loop;

  -- 6. 30 seeded registrations across presenter (10), listener (10), student (10)
  select id into v_cat_pres from public.registration_categories where event_id = v_ev1 and code = 'presenter';
  select id into v_cat_list from public.registration_categories where event_id = v_ev1 and code = 'listener';
  select id into v_cat_stud from public.registration_categories where event_id = v_ev1 and code = 'student';

  for i in 1..30 loop
    v_pid := ('b0000000-0000-0000-0000-0000000001' || lpad(i::text, 2, '0'))::uuid;
    v_reg_id := ('c0000000-0000-0000-0000-0000000000' || lpad(i::text, 2, '0'))::uuid;

    if i <= 10 then
      v_cat_id := v_cat_pres; v_amount := 5000;
    elsif i <= 20 then
      v_cat_id := v_cat_list; v_amount := 3000;
    else
      v_cat_id := v_cat_stud; v_amount := 1500;
    end if;

    insert into private.persons (id, full_name, email, institution_id, affiliation_text)
    values (
      v_pid,
      'Participant Démo ' || lpad(i::text, 2, '0'),
      'participant' || lpad(i::text, 2, '0') || '@demo.r6.test',
      '11111111-0000-0000-0000-000000000001',
      'Université A (R6)'
    )
    on conflict (id) do nothing;

    v_tok_raw := 'demo-reg-' || lpad(i::text, 2, '0');
    v_tok_hash := encode(extensions.digest(v_tok_raw, 'sha256'), 'hex');

    insert into private.registrations (
      id, event_id, person_id, category_id, amount_due, currency, status,
      access_token_hash, checked_in_at, checked_in_by
    ) values (
      v_reg_id,
      v_ev1,
      v_pid,
      v_cat_id,
      v_amount,
      'DZD',
      case when i <= 24 then 'paid' else 'pending_payment' end,
      v_tok_hash,
      case when i <= 15 then v_now - interval '2 hours' else null end,
      case when i <= 15 then 'b0000000-0000-0000-0000-000000000014'::uuid else null end
    )
    on conflict (id) do nothing;

    if i <= 24 then
      insert into private.payment_attempts (id, registration_id, status, amount, currency, provider_ref)
      values (
        ('c1000000-0000-0000-0000-0000000000' || lpad(i::text, 2, '0'))::uuid,
        v_reg_id,
        'succeeded',
        v_amount,
        'DZD',
        'SATIM-SEED-' || lpad(i::text, 2, '0')
      )
      on conflict (id) do nothing;

      perform private.issue_receipt_and_badge(v_reg_id, 'SATIM-SEED-' || lpad(i::text, 2, '0'));
    else
      insert into private.payment_attempts (id, registration_id, status, amount, currency)
      values (
        ('c1000000-0000-0000-0000-0000000000' || lpad(i::text, 2, '0'))::uuid,
        v_reg_id,
        'initiated',
        v_amount,
        'DZD'
      )
      on conflict (id) do nothing;
    end if;
  end loop;

  -- 7. Event 2 (Draft event ready for live proposal / validation demo in Steps 1-3)
  insert into public.events (
    id, event_type_id, organizer_person_id, institution_id,
    title_fr, title_en, slug, objectives, venue,
    starts_at, ends_at, reviewers_per_paper, planned_budget, status
  ) values (
    v_ev2,
    '10000000-0000-0000-0000-000000000001',
    'b0000000-0000-0000-0000-000000000001',
    '11111111-0000-0000-0000-000000000013',
    'Conférence Systèmes Embarqués & Cloud 2026',
    'Embedded Systems & Cloud Conference 2026',
    'conf-sys-2026',
    'Échanges scientifiques entre équipes académiques et partenaires industriels.',
    'Auditorium Central — Faculté des Sciences',
    v_now + interval '45 days',
    v_now + interval '47 days',
    2,
    180000,
    'draft'
  )
  on conflict (id) do nothing;

  insert into public.event_themes (id, event_id, title, sort_order) values
    ('e2000000-0000-0000-0000-000000000011', v_ev2, 'Systèmes Embarqués', 1),
    ('e2000000-0000-0000-0000-000000000012', v_ev2, 'Cloud & Edge Computing', 2)
  on conflict (id) do nothing;
end $$;

revoke all on function private.apply_demo_seed() from public, anon, authenticated;

-- Guarded public reset_demo() RPC
create or replace function public.reset_demo()
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_person_id uuid;
  v_demo_mode text;
begin
  v_demo_mode := coalesce(
    nullif(current_setting('app.demo_mode', true), ''),
    (select value from private.app_settings where key = 'demo_mode')
  );
  if v_demo_mode is distinct from 'true' then
    raise exception 'demo_mode_disabled' using errcode = '42501';
  end if;

  if auth.uid() is null then
    raise exception 'forbidden' using errcode = '42501';
  end if;
  v_person_id := private.current_person_id();
  if not (
    private.has_role('A2', null)
    or private.has_role('N4', null)
    or private.has_role('ADMIN', null)
  ) then
    raise exception 'organizer_or_admin_required' using errcode = '42501';
  end if;

  perform set_config('app.resetting_demo', 'on', true);

  -- Wipe transactional data while keeping immutable audit_log append-only
  delete from private.generated_documents;
  delete from private.gateway_events;
  delete from private.payment_attempts;
  delete from private.registrations;
  delete from private.reviews;
  delete from private.review_assignments;
  delete from private.submission_files;
  delete from private.submission_authors;
  delete from public.submissions;
  delete from private.notifications;
  delete from private.committee_members;
  delete from public.event_themes;
  delete from private.event_validations;
  delete from public.registration_categories;
  delete from public.review_criteria;
  delete from public.events;

  perform private.apply_demo_seed();
  perform private.log_audit(v_person_id, 'demo_reset', 'system', null, '{}'::jsonb);
end $$;

revoke all on function public.reset_demo() from public, anon;
grant execute on function public.reset_demo() to authenticated;


-- === seed.sql ===
-- seed.sql : Applies complete deterministic demo dataset (institutions, 14 demo accounts,
-- Event 1 open for Steps 4-8 with 4 themes, 6 members, 12 papers, 30 registrations,
-- and Event 2 in draft for Steps 1-3). Password for all @demo.r6.test users: DemoR6!2026

select private.apply_demo_seed();
