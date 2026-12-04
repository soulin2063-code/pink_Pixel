-- 0008_call_and_submissions_rpcs.sql : T2.2 open_call/close_call, T2.3 submit_paper, T2.4 confirm_anonymized

create or replace function public.rpc_open_calls()
returns table (
  id uuid,
  slug text,
  title_fr text,
  title_en text,
  institution_name text,
  venue text,
  starts_at timestamptz,
  ends_at timestamptz,
  call_opens_at timestamptz,
  call_closes_at timestamptz,
  submission_formats text[],
  themes jsonb
)
language sql
stable
security definer
set search_path = ''
as $$
  select
    e.id,
    e.slug,
    e.title_fr,
    e.title_en,
    i.name as institution_name,
    e.venue,
    e.starts_at,
    e.ends_at,
    e.call_opens_at,
    e.call_closes_at,
    e.submission_formats,
    coalesce((
      select jsonb_agg(jsonb_build_object('id', t.id, 'title', t.title) order by t.sort_order)
      from public.event_themes t
      where t.event_id = e.id
    ), '[]'::jsonb) as themes
  from public.events e
  join public.institutions i on i.id = e.institution_id
  where e.status = 'approved'
    and e.call_status = 'open'
    and (e.call_closes_at is null or e.call_closes_at >= now())
  order by e.call_closes_at asc nulls last, e.starts_at asc;
$$;

revoke all on function public.rpc_open_calls() from public, anon;
grant execute on function public.rpc_open_calls() to authenticated;

create or replace function public.open_call(
  p_event_id uuid,
  p_call_opens_at timestamptz default null,
  p_call_closes_at timestamptz default null,
  p_submission_formats text[] default null,
  p_themes text[] default null
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_person_id uuid;
  v_event public.events%rowtype;
  v_theme text;
  v_idx int := 0;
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

  perform private.seed_default_review_criteria(p_event_id);

  update public.events
  set call_status = 'open',
      call_opens_at = coalesce(p_call_opens_at, call_opens_at, now()),
      call_closes_at = coalesce(p_call_closes_at, call_closes_at, starts_at - interval '7 days'),
      submission_formats = coalesce(p_submission_formats, submission_formats)
  where id = p_event_id;

  if p_themes is not null then
    delete from public.event_themes where event_id = p_event_id;
    foreach v_theme in array p_themes loop
      if length(trim(coalesce(v_theme, ''))) >= 2 then
        v_idx := v_idx + 1;
        insert into public.event_themes (event_id, title, sort_order)
        values (p_event_id, trim(v_theme), v_idx);
      end if;
    end loop;
  end if;

  perform private.log_audit(v_person_id, 'call_opened', 'event', p_event_id, '{}'::jsonb);
end $$;

revoke all on function public.open_call(uuid, timestamptz, timestamptz, text[], text[]) from public, anon;
grant execute on function public.open_call(uuid, timestamptz, timestamptz, text[], text[]) to authenticated;

create or replace function public.submit_paper(
  p_event_id uuid,
  p_theme_id uuid,
  p_title text,
  p_abstract text,
  p_keywords text[],
  p_authors jsonb,
  p_original_object_path text,
  p_anonymized_object_path text default null
)
returns table (
  submission_id uuid,
  submission_number text
)
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_person_id uuid;
  v_event public.events%rowtype;
  v_counter int;
  v_number text;
  v_sub_id uuid;
  v_author jsonb;
  v_idx int := 0;
  v_inst_id uuid;
  v_affil text;
  v_unknown boolean;
  v_author_person_id uuid;
  v_author_email text;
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

  if v_event.status <> 'approved' or v_event.call_status <> 'open' then
    raise exception 'call_is_not_open' using errcode = '42501';
  end if;

  if v_event.call_closes_at is not null and now() > v_event.call_closes_at then
    raise exception 'call_deadline_passed' using errcode = '22023';
  end if;

  if length(trim(coalesce(p_title, ''))) < 5 or length(trim(coalesce(p_abstract, ''))) < 20 then
    raise exception 'invalid_title_or_abstract' using errcode = '22023';
  end if;

  if p_authors is null or jsonb_typeof(p_authors) <> 'array' or jsonb_array_length(p_authors) = 0 then
    raise exception 'at_least_one_author_required' using errcode = '22023';
  end if;

  if length(trim(coalesce(p_original_object_path, ''))) < 5 then
    raise exception 'original_pdf_required' using errcode = '22023';
  end if;

  v_counter := v_event.submission_counter + 1;
  update public.events set submission_counter = v_counter where id = p_event_id;
  v_number := v_event.slug || '-' || lpad(v_counter::text, 3, '0');

  insert into public.submissions (
    event_id, theme_id, number, title, abstract, keywords, status
  ) values (
    p_event_id, p_theme_id, v_number, trim(p_title), trim(p_abstract), coalesce(p_keywords, '{}'::text[]), 'submitted'
  )
  returning id into v_sub_id;

  for v_author in select * from jsonb_array_elements(p_authors) loop
    v_idx := v_idx + 1;
    v_author_email := lower(trim(coalesce(v_author->>'email', '')));
    v_affil := trim(coalesce(v_author->>'affiliation_text', ''));
    v_inst_id := nullif(trim(coalesce(v_author->>'institution_id', '')), '')::uuid;

    if v_inst_id is null and length(v_affil) > 0 then
      select i.id into v_inst_id
      from public.institutions i
      where lower(i.name) = lower(v_affil)
         or exists (select 1 from unnest(i.aliases) a where lower(a) = lower(v_affil))
      limit 1;
    end if;

    v_unknown := (v_inst_id is null);

    select p.id into v_author_person_id
    from private.persons p
    where lower(p.email) = v_author_email
    limit 1;

    insert into private.submission_authors (
      submission_id, person_id, submitter_person_id,
      full_name, email, institution_id, affiliation_text, affiliation_unknown,
      is_corresponding, author_order
    ) values (
      v_sub_id,
      v_author_person_id,
      v_person_id,
      trim(coalesce(v_author->>'full_name', '')),
      v_author_email,
      v_inst_id,
      v_affil,
      v_unknown,
      coalesce((v_author->>'is_corresponding')::boolean, v_idx = 1),
      v_idx
    );
  end loop;

  insert into private.submission_files (
    submission_id, kind, bucket, object_path, version, uploaded_by_person_id
  ) values (
    v_sub_id, 'original', 'submissions', trim(p_original_object_path), 1, v_person_id
  );

  if nullif(trim(coalesce(p_anonymized_object_path, '')), '') is not null then
    insert into private.submission_files (
      submission_id, kind, bucket, object_path, version, uploaded_by_person_id
    ) values (
      v_sub_id, 'anonymized', 'submissions', trim(p_anonymized_object_path), 1, v_person_id
    );
  end if;

  insert into private.notifications (recipient_person_id, kind, title, body, payload)
  values (
    v_person_id,
    'submission_ack',
    'Accusé de réception : ' || v_number,
    'Votre soumission "' || trim(p_title) || '" a été enregistrée sous le numéro ' || v_number || '.',
    jsonb_build_object('submission_id', v_sub_id, 'submission_number', v_number, 'event_id', p_event_id)
  );

  perform private.log_audit(
    v_person_id,
    'paper_submitted',
    'submission',
    v_sub_id,
    jsonb_build_object('event_id', p_event_id, 'number', v_number)
  );

  return query select v_sub_id, v_number;
end $$;

revoke all on function public.submit_paper(uuid, uuid, text, text, text[], jsonb, text, text) from public, anon;
grant execute on function public.submit_paper(uuid, uuid, text, text, text[], jsonb, text, text) to authenticated;

create or replace function public.rpc_my_submissions()
returns table (
  id uuid,
  event_id uuid,
  event_title text,
  theme_title text,
  number text,
  title text,
  abstract text,
  keywords text[],
  status text,
  decision text,
  decision_comment text,
  report_released_at timestamptz,
  version int,
  created_at timestamptz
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
  select distinct
    s.id,
    s.event_id,
    e.title_fr as event_title,
    t.title as theme_title,
    s.number,
    s.title,
    s.abstract,
    s.keywords,
    s.status,
    s.decision,
    s.decision_comment,
    s.report_released_at,
    s.version,
    s.created_at
  from public.submissions s
  join public.events e on e.id = s.event_id
  left join public.event_themes t on t.id = s.theme_id
  join private.submission_authors sa on sa.submission_id = s.id
  where sa.submitter_person_id = v_person_id
     or sa.person_id = v_person_id
  order by s.created_at desc;
end $$;

revoke all on function public.rpc_my_submissions() from public, anon;
grant execute on function public.rpc_my_submissions() to authenticated;

create or replace function public.confirm_anonymized(p_submission_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_person_id uuid;
  v_event_id uuid;
  v_org_id uuid;
  v_file_id uuid;
begin
  if auth.uid() is null then
    raise exception 'forbidden' using errcode = '42501';
  end if;
  v_person_id := private.current_person_id();

  select s.event_id, e.organizer_person_id
  into v_event_id, v_org_id
  from public.submissions s
  join public.events e on e.id = s.event_id
  where s.id = p_submission_id;

  if not found then
    raise exception 'submission_not_found' using errcode = 'P0002';
  end if;

  if v_org_id <> v_person_id
     and not exists (
       select 1 from private.committee_members cm
       where cm.event_id = v_event_id and cm.person_id = v_person_id and cm.role = 'chair'
     ) then
    raise exception 'forbidden' using errcode = '42501';
  end if;

  select f.id into v_file_id
  from private.submission_files f
  where f.submission_id = p_submission_id
    and f.kind = 'anonymized'
  order by f.version desc, f.created_at desc
  limit 1;

  if v_file_id is null then
    raise exception 'no_anonymized_file_uploaded' using errcode = '22023';
  end if;

  update private.submission_files
  set anon_verified_at = now(),
      anon_verified_by = v_person_id
  where id = v_file_id;

  perform private.log_audit(v_person_id, 'anonymization_confirmed', 'submission', p_submission_id, '{}'::jsonb);
end $$;

revoke all on function public.confirm_anonymized(uuid) from public, anon;
grant execute on function public.confirm_anonymized(uuid) to authenticated;

create or replace function public.confirm_all_anonymized(p_event_id uuid)
returns int
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_person_id uuid;
  v_org_id uuid;
  v_count int;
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

  update private.submission_files f
  set anon_verified_at = now(),
      anon_verified_by = v_person_id
  from public.submissions s
  where f.submission_id = s.id
    and s.event_id = p_event_id
    and f.kind = 'anonymized'
    and f.anon_verified_at is null;

  get diagnostics v_count = row_count;
  return v_count;
end $$;

revoke all on function public.confirm_all_anonymized(uuid) from public, anon;
grant execute on function public.confirm_all_anonymized(uuid) to authenticated;
