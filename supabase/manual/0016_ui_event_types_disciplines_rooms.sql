begin;

create extension if not exists btree_gist;

alter table public.event_types
  add column if not exists scope_fr text,
  add column if not exists circuit_fr text,
  add column if not exists min_delay_days int;

grant select (scope_fr, circuit_fr, min_delay_days)
  on public.event_types to anon, authenticated;

insert into public.event_types (
  code, name_fr, name_en, scope_fr, circuit_fr, min_delay_days,
  has_call_for_papers, requires_peer_review, default_reviewers_count, has_paid_registration
) values
  ('conference_international', 'Conférence internationale', 'International Conference', 'Internationale', 'N1/N4 -> N2 -> N3', 90, true, true, 2, true),
  ('colloque_international', 'Colloque international', 'International Colloquium', 'Internationale', 'N1/N4 -> N2 -> N3', 90, true, true, 2, true),
  ('conference_national', 'Conférence nationale', 'National Conference', 'Nationale', 'N1/N4 -> N2 -> N3', 60, true, true, 2, true),
  ('colloque_national', 'Colloque national', 'National Colloquium', 'Nationale', 'N1/N4 -> N2 -> N3', 60, true, true, 2, true),
  ('ecole_thematique', 'École thématique ou d''été', 'Thematic or Summer School', 'Nationale ou internationale', 'N1/N4 -> N2 -> N3', 60, true, true, 2, true),
  ('journee_etude', 'Journée d''étude', 'Study Day', 'Locale', 'N1/N4 -> N2', 30, true, true, 2, true),
  ('seminaire', 'Séminaire', 'Seminar', 'Locale', 'N1/N4 -> N2', 30, true, true, 2, true),
  ('workshop', 'Workshop', 'Workshop', 'Locale', 'N1/N4 -> N2', 30, false, false, 0, true),
  ('journee_doctorale', 'Journée doctorale', 'Doctoral Day', 'Locale', 'N1/N4 -> N2', 30, true, true, 2, true),
  ('table_ronde', 'Table ronde', 'Round Table', 'Locale', 'N1/N4 -> N2', 30, false, false, 0, true)
on conflict (code) do update set
  name_fr = excluded.name_fr,
  name_en = excluded.name_en,
  scope_fr = excluded.scope_fr,
  circuit_fr = excluded.circuit_fr,
  min_delay_days = excluded.min_delay_days,
  has_call_for_papers = excluded.has_call_for_papers,
  requires_peer_review = excluded.requires_peer_review,
  default_reviewers_count = excluded.default_reviewers_count,
  has_paid_registration = excluded.has_paid_registration;

create table if not exists public.disciplines (
  id uuid primary key default gen_random_uuid(),
  code text not null unique,
  name_fr text not null,
  sort_order int not null default 0
);
alter table public.disciplines enable row level security;
revoke all on table public.disciplines from public, anon, authenticated;
grant select on table public.disciplines to anon, authenticated;
grant all on table public.disciplines to service_role;
drop policy if exists disciplines_public_read on public.disciplines;
create policy disciplines_public_read on public.disciplines for select to anon, authenticated using (true);

insert into public.disciplines(code,name_fr,sort_order) values
  ('informatique_ia','Informatique et IA',1),
  ('sciences_matiere','Sciences de la matière',2),
  ('sciences_nature_vie','Sciences de la nature et de la vie',3),
  ('medecine','Médecine',4),
  ('economie_gestion','Sciences économiques et de gestion',5),
  ('droit','Droit',6),
  ('lettres_langues','Lettres et langues',7),
  ('sciences_humaines','Sciences humaines et sociales',8),
  ('technologie_genie','Technologie et génie civil',9)
on conflict(code) do update set name_fr=excluded.name_fr, sort_order=excluded.sort_order;

alter table public.events
  add column if not exists discipline_id uuid references public.disciplines(id),
  add column if not exists format text check (format in ('presentiel','hybride','en_ligne')),
  add column if not exists max_in_person int check (max_in_person is null or max_in_person >= 0),
  add column if not exists is_sample boolean not null default false;

create table if not exists public.rooms (
  id uuid primary key default gen_random_uuid(),
  institution_id uuid not null references public.institutions(id),
  name text not null,
  capacity int not null check (capacity >= 1),
  equipment text[] not null default '{}',
  is_mock_r13 boolean not null default false,
  active boolean not null default true,
  unique(institution_id,name)
);
alter table public.rooms enable row level security;
revoke all on table public.rooms from public, anon, authenticated;
grant select on table public.rooms to anon, authenticated;
grant all on table public.rooms to service_role;
drop policy if exists rooms_public_read on public.rooms;
create policy rooms_public_read on public.rooms for select to anon, authenticated
  using (active);

create table if not exists public.room_bookings (
  id uuid primary key default gen_random_uuid(),
  room_id uuid not null references public.rooms(id),
  event_id uuid references public.events(id),
  session_label text not null,
  starts_at timestamptz not null,
  ends_at timestamptz not null,
  created_by uuid references private.persons(id),
  created_at timestamptz not null default now(),
  check (ends_at > starts_at)
);
alter table public.room_bookings enable row level security;
revoke all on table public.room_bookings from public, anon, authenticated;
grant select on table public.room_bookings to anon, authenticated, service_role;
grant insert on table public.room_bookings to authenticated;
grant all on table public.room_bookings to service_role;

create table if not exists public.event_media (
  id uuid primary key default gen_random_uuid(),
  event_id uuid not null references public.events(id) on delete cascade,
  media_url text not null,
  alt_text text not null default '',
  credit text,
  sort_order int not null default 0,
  created_at timestamptz not null default now()
);
alter table public.event_media enable row level security;
revoke all on table public.event_media from public, anon, authenticated;
grant select on table public.event_media to anon, authenticated;
grant all on table public.event_media to service_role;
drop policy if exists event_media_public_read on public.event_media;
create policy event_media_public_read on public.event_media for select to anon, authenticated
  using (exists(select 1 from public.events e where e.id=event_media.event_id and e.status='approved'));

alter table public.room_bookings
  drop constraint if exists room_bookings_no_overlap;
alter table public.room_bookings
  add constraint room_bookings_no_overlap
  exclude using gist (room_id with =, tstzrange(starts_at, ends_at, '[)' ) with &&);

create or replace function public.available_rooms(p_entity uuid, p_starts timestamptz, p_ends timestamptz)
returns table(id uuid,name text,capacity int,equipment text[],is_mock_r13 boolean)
language sql stable security definer set search_path=''
as $$
  select r.id,r.name,r.capacity,r.equipment,r.is_mock_r13
  from public.rooms r
  where r.active
    and (r.institution_id=p_entity or r.is_mock_r13)
    and not exists (
      select 1 from public.room_bookings b
      where b.room_id=r.id
        and tstzrange(b.starts_at,b.ends_at,'[)')
            && tstzrange(p_starts,p_ends,'[)')
    )
  order by r.capacity,r.name;
$$;
revoke all on function public.available_rooms(uuid,timestamptz,timestamptz) from public, anon, authenticated;
grant execute on function public.available_rooms(uuid,timestamptz,timestamptz) to anon, authenticated;

create or replace function public.rpc_demo_accounts()
returns table(email text,label text,role_summary text,avatar_url text)
language sql stable security definer set search_path=''
as $$
  select p.email,
         p.full_name,
         coalesce(string_agg(distinct pr.role, ' / '),'Auteur / Participant'),
         p.avatar_url
  from private.persons p
  left join private.person_roles pr on pr.person_id=p.id and (pr.valid_to is null or pr.valid_to>now())
  where coalesce(p.email,'') like '%@demo.r6.test'
  group by p.email,p.full_name,p.avatar_url
  order by p.full_name;
$$;
revoke all on function public.rpc_demo_accounts() from public, anon, authenticated;
grant execute on function public.rpc_demo_accounts() to anon,authenticated;

create or replace function public.remove_samples()
returns int language plpgsql security definer set search_path='' as $$
declare n int;
begin
  delete from public.events where is_sample=true;
  get diagnostics n=row_count;
  return n;
end $$;
revoke all on function public.remove_samples() from public, anon, authenticated;
grant execute on function public.remove_samples() to authenticated;

create or replace view public.v_public_events_filtered as
select * from public.v_public_events
where true;

revoke all on public.v_public_events_filtered from public, anon, authenticated;
grant select on public.v_public_events_filtered to anon,authenticated;

do $$ begin
  raise notice 'verification: fixed types %, disciplines %, rooms %',
    (select count(*) from public.event_types),
    (select count(*) from public.disciplines),
    (select count(*) from public.rooms);
end $$;

notify pgrst, 'reload schema';
commit;
