-- 0015_public_media_popularity.sql : public event imagery and privacy-safe popularity totals

alter table private.persons
  add column if not exists avatar_url text
  check (avatar_url is null or avatar_url ~ '^https://');

alter table public.events
  add column if not exists cover_image_url text
  check (cover_image_url is null or cover_image_url ~ '^https://');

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
  i.name as institution_name,
  e.cover_image_url
from public.events e
join public.event_types et on et.id = e.event_type_id
join public.institutions i on i.id = e.institution_id
where e.status = 'approved';

create or replace view public.v_public_event_popularity as
select
  e.id as event_id,
  (
    select count(*)::integer
    from private.registrations r
    where r.event_id = e.id and r.status = 'paid'
  ) as paid_registration_count,
  (
    select count(*)::integer
    from public.submissions s
    where s.event_id = e.id and s.decision = 'accepted'
  ) as accepted_submission_count
from public.events e
where e.status = 'approved';

revoke all on public.v_public_events from public, anon, authenticated;
grant select on public.v_public_events to anon, authenticated, service_role;

revoke all on public.v_public_event_popularity from public, anon, authenticated;
grant select on public.v_public_event_popularity to anon, authenticated, service_role;

notify pgrst, 'reload schema';
