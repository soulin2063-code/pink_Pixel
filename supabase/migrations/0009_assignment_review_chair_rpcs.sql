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
