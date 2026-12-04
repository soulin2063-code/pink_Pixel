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
