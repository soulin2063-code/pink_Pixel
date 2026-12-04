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
