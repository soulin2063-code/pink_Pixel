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
