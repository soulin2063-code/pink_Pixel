-- 0014_fix_rls_and_rpcs.sql : Fix RLS helper isolation, ambiguous OUT params, chr(bigint), and add rpc_event_details

-- ============================================================================
-- 1. Security-definer RLS helpers so authenticated/anon never need schema private USAGE
-- ============================================================================

create or replace function public.can_read_event(
  p_event_id uuid,
  p_status text,
  p_organizer_person_id uuid,
  p_institution_id uuid
)
returns boolean
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_person_id uuid;
begin
  if p_status = 'approved' then
    return true;
  end if;

  if auth.uid() is null then
    return false;
  end if;

  v_person_id := private.current_person_id();
  if v_person_id is null then
    return false;
  end if;

  return (
    p_organizer_person_id = v_person_id
    or private.has_role('N3', null)
    or private.has_role('ADMIN', null)
    or private.has_role('N2', p_institution_id)
    or private.has_role('N1', p_institution_id)
    or private.has_role('A2', p_institution_id)
    or private.has_role('N4', p_institution_id)
    or exists (
      select 1
      from private.committee_members cm
      where cm.event_id = p_event_id
        and cm.person_id = v_person_id
    )
  );
end $$;

revoke all on function public.can_read_event(uuid, text, uuid, uuid) from public, anon;
grant execute on function public.can_read_event(uuid, text, uuid, uuid) to authenticated;

create or replace function public.can_read_event_by_id(p_event_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from public.events e
    where e.id = p_event_id
      and public.can_read_event(e.id, e.status, e.organizer_person_id, e.institution_id)
  );
$$;

revoke all on function public.can_read_event_by_id(uuid) from public, anon;
grant execute on function public.can_read_event_by_id(uuid) to authenticated;

-- Recreate RLS policies without exposing private.* or public.events directly to anon
drop policy if exists events_authenticated_read on public.events;
create policy events_authenticated_read on public.events
  for select to authenticated
  using (
    public.can_read_event(id, status, organizer_person_id, institution_id)
  );

drop policy if exists event_themes_public_read on public.event_themes;
create policy event_themes_public_read on public.event_themes
  for select to anon
  using (
    exists (
      select 1
      from public.v_public_events e
      where e.id = event_themes.event_id
    )
  );

drop policy if exists event_themes_authenticated_read on public.event_themes;
create policy event_themes_authenticated_read on public.event_themes
  for select to authenticated
  using (
    public.can_read_event_by_id(event_id)
  );

drop policy if exists reg_categories_public_read on public.registration_categories;
create policy reg_categories_public_read on public.registration_categories
  for select to anon, authenticated
  using (
    exists (
      select 1
      from public.v_public_events e
      where e.id = registration_categories.event_id
    )
  );

-- ============================================================================
-- 2. Fix rpc_committee_members (ambiguous OUT parameter "id")
-- ============================================================================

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
  select * into v_event from public.events e where e.id = p_event_id;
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

-- ============================================================================
-- 3. Fix rpc_author_reviews (chr(bigint) -> chr(64 + rn::int))
-- ============================================================================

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
      'reviewer_label', 'Évaluateur ' || chr(64 + rn::int),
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

-- ============================================================================
-- 4. Fix retry_payment_by_token (ambiguous OUT param registration_id)
-- ============================================================================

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
  select * into v_reg from private.registrations r where r.access_token_hash = v_hash for update;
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
  from private.payment_attempts pa
  where pa.registration_id = v_reg.id
    and pa.status = 'initiated'
  for update;

  if found then
    if v_open_attempt.expires_at > now() then
      return query select v_reg.id, v_open_attempt.id, v_open_attempt.amount, v_open_attempt.currency, v_reg.status;
      return;
    else
      update private.payment_attempts pa set status = 'expired', updated_at = now() where pa.id = v_open_attempt.id;
    end if;
  end if;

  insert into private.payment_attempts (registration_id, status, amount, currency)
  values (v_reg.id, 'initiated', v_reg.amount_due, v_reg.currency)
  returning id into v_new_attempt_id;

  return query select v_reg.id, v_new_attempt_id, v_reg.amount_due, v_reg.currency, v_reg.status;
end $$;

revoke all on function public.retry_payment_by_token(text) from public;
grant execute on function public.retry_payment_by_token(text) to anon, authenticated, service_role;

-- ============================================================================
-- 5. Add rpc_event_details(p_event_id uuid) for direct EventFile / Call / Edit loading
-- ============================================================================

create or replace function public.rpc_event_details(p_event_id uuid)
returns table (
  id uuid,
  event_type_id uuid,
  event_type_fr text,
  institution_id uuid,
  institution_name text,
  organizer_name text,
  title_fr text,
  title_en text,
  slug text,
  objectives text,
  venue text,
  starts_at timestamptz,
  ends_at timestamptz,
  call_opens_at timestamptz,
  call_closes_at timestamptz,
  planned_budget bigint,
  allocated_budget bigint,
  budget_code text,
  reviewers_per_paper int,
  status text,
  call_status text,
  registration_status text,
  phase text,
  submitted_at timestamptz,
  approved_at timestamptz,
  themes text[],
  latest_return_reason text,
  can_validate_n2 boolean,
  can_validate_n3 boolean,
  is_organizer boolean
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
    e.event_type_id,
    et.name_fr as event_type_fr,
    e.institution_id,
    i.name as institution_name,
    org.full_name as organizer_name,
    e.title_fr,
    e.title_en,
    e.slug,
    e.objectives,
    e.venue,
    e.starts_at,
    e.ends_at,
    e.call_opens_at,
    e.call_closes_at,
    e.planned_budget,
    e.allocated_budget,
    e.budget_code,
    e.reviewers_per_paper,
    e.status,
    e.call_status,
    e.registration_status,
    e.phase,
    e.submitted_at,
    e.approved_at,
    coalesce((
      select array_agg(t.title order by t.sort_order, t.created_at)
      from public.event_themes t
      where t.event_id = e.id
    ), '{}'::text[]) as themes,
    (
      select ev.reason
      from private.event_validations ev
      where ev.event_id = e.id and ev.decision = 'returned'
      order by ev.created_at desc
      limit 1
    ) as latest_return_reason,
    (e.status = 'submitted' and e.organizer_person_id <> v_person_id and private.has_role('N2', e.institution_id)) as can_validate_n2,
    (e.status = 'n2_approved' and e.organizer_person_id <> v_person_id and private.has_role('N3', null)) as can_validate_n3,
    (e.organizer_person_id = v_person_id) as is_organizer
  from public.events e
  join public.event_types et on et.id = e.event_type_id
  join public.institutions i on i.id = e.institution_id
  join private.persons org on org.id = e.organizer_person_id
  where e.id = p_event_id
    and public.can_read_event(e.id, e.status, e.organizer_person_id, e.institution_id)
  limit 1;
end $$;

revoke all on function public.rpc_event_details(uuid) from public, anon;
grant execute on function public.rpc_event_details(uuid) to authenticated;

notify pgrst, 'reload schema';
