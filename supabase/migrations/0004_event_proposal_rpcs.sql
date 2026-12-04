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
