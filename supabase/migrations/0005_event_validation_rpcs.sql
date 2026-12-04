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
