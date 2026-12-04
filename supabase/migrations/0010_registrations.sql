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
