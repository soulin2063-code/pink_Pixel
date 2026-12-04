-- 0006_committee_notifications_rpcs.sql : T1.4 committee, invitations, notifications, demo mailbox + T1.5 get_public_event

create or replace function public.add_committee_member(
  p_event_id uuid,
  p_full_name text,
  p_email text,
  p_role text,
  p_is_external boolean default false,
  p_institution_id uuid default null,
  p_affiliation_text text default ''
)
returns table (
  member_id uuid,
  invite_sent boolean
)
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_person_id uuid;
  v_event public.events%rowtype;
  v_target_person_id uuid;
  v_member_id uuid;
  v_raw_token text;
  v_token_hash text;
  v_invite_sent boolean := false;
  v_clean_email text := lower(trim(coalesce(p_email, '')));
begin
  if auth.uid() is null then
    raise exception 'forbidden' using errcode = '42501';
  end if;
  v_person_id := private.current_person_id();
  if v_person_id is null then
    raise exception 'person_not_found' using errcode = '42501';
  end if;

  select * into v_event from public.events where id = p_event_id;
  if not found then
    raise exception 'event_not_found' using errcode = 'P0002';
  end if;

  if v_event.organizer_person_id <> v_person_id
     and not private.has_role('ADMIN', null) then
    raise exception 'forbidden' using errcode = '42501';
  end if;

  if p_role not in ('chair', 'reviewer') then
    raise exception 'invalid_committee_role' using errcode = '22023';
  end if;
  if length(trim(coalesce(p_full_name, ''))) < 2 or position('@' in v_clean_email) = 0 then
    raise exception 'invalid_member_name_or_email' using errcode = '22023';
  end if;

  -- Match existing person by email, or create a non-auth person record for external invite tracking
  select id into v_target_person_id
  from private.persons
  where lower(email) = v_clean_email
  limit 1;

  if v_target_person_id is null then
    insert into private.persons (full_name, email, institution_id, affiliation_text)
    values (trim(p_full_name), v_clean_email, p_institution_id, nullif(trim(coalesce(p_affiliation_text, '')), ''))
    returning id into v_target_person_id;
  end if;

  if p_is_external then
    v_raw_token := encode(extensions.gen_random_bytes(16), 'hex');
    v_token_hash := encode(extensions.digest(v_raw_token, 'sha256'), 'hex');
    v_invite_sent := true;
  end if;

  insert into private.committee_members (
    event_id, person_id, full_name, email, role, is_external,
    institution_id, affiliation_text, invite_token_hash,
    invited_at, accepted_at
  ) values (
    p_event_id,
    case when p_is_external then null else v_target_person_id end,
    trim(p_full_name),
    v_clean_email,
    p_role,
    p_is_external,
    p_institution_id,
    coalesce(nullif(trim(coalesce(p_affiliation_text, '')), ''), ''),
    v_token_hash,
    case when p_is_external then now() else null end,
    case when p_is_external then null else now() end
  )
  on conflict (event_id, lower(email)) do update set
    full_name = excluded.full_name,
    role = excluded.role,
    is_external = excluded.is_external,
    institution_id = excluded.institution_id,
    affiliation_text = excluded.affiliation_text,
    invite_token_hash = coalesce(excluded.invite_token_hash, private.committee_members.invite_token_hash),
    invited_at = coalesce(excluded.invited_at, private.committee_members.invited_at)
  returning id into v_member_id;

  if p_is_external then
    insert into private.notifications (
      recipient_person_id, recipient_email, kind, title, body, payload, outbox_status
    ) values (
      v_target_person_id,
      v_clean_email,
      'committee_invite',
      'Invitation au comité scientifique : ' || v_event.title_fr,
      'Vous êtes invité(e) en tant que ' || p_role || '. Lien d''acceptation : /#/invite?token=' || v_raw_token,
      jsonb_build_object(
        'event_id', p_event_id,
        'member_id', v_member_id,
        'invite_path', '/invite?token=' || v_raw_token,
        'token', v_raw_token
      ),
      'queued'
    );
  end if;

  perform private.log_audit(
    v_person_id,
    'committee_member_added',
    'event',
    p_event_id,
    jsonb_build_object('member_id', v_member_id, 'role', p_role, 'is_external', p_is_external)
  );

  return query select v_member_id, v_invite_sent;
end $$;

revoke all on function public.add_committee_member(uuid, text, text, text, boolean, uuid, text) from public, anon;
grant execute on function public.add_committee_member(uuid, text, text, text, boolean, uuid, text) to authenticated;

create or replace function public.accept_invitation(p_token text)
returns table (
  event_id uuid,
  event_title text,
  role text
)
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_person_id uuid;
  v_hash text;
  v_member private.committee_members%rowtype;
  v_event_title text;
begin
  if auth.uid() is null then
    raise exception 'forbidden' using errcode = '42501';
  end if;
  v_person_id := private.current_person_id();
  if v_person_id is null then
    raise exception 'person_not_found' using errcode = '42501';
  end if;

  if length(trim(coalesce(p_token, ''))) < 16 then
    raise exception 'invalid_invitation_token' using errcode = '42501';
  end if;

  v_hash := encode(extensions.digest(trim(p_token), 'sha256'), 'hex');

  select * into v_member
  from private.committee_members
  where invite_token_hash = v_hash
    and accepted_at is null
  for update;

  if not found then
    raise exception 'invalid_or_already_used_token' using errcode = '42501';
  end if;

  update private.committee_members
  set person_id = v_person_id,
      accepted_at = now(),
      invite_token_hash = null
  where id = v_member.id;

  select e.title_fr into v_event_title from public.events e where e.id = v_member.event_id;

  perform private.log_audit(
    v_person_id,
    'committee_invitation_accepted',
    'event',
    v_member.event_id,
    jsonb_build_object('member_id', v_member.id, 'role', v_member.role)
  );

  return query select v_member.event_id, v_event_title, v_member.role;
end $$;

revoke all on function public.accept_invitation(text) from public, anon;
grant execute on function public.accept_invitation(text) to authenticated;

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
  select * into v_event from public.events where id = p_event_id;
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

create or replace function public.rpc_my_notifications()
returns table (
  id uuid,
  kind text,
  title text,
  body text,
  payload jsonb,
  read_at timestamptz,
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
  if v_person_id is null then
    raise exception 'person_not_found' using errcode = '42501';
  end if;

  return query
  select n.id, n.kind, n.title, n.body, n.payload, n.read_at, n.created_at
  from private.notifications n
  where n.recipient_person_id = v_person_id
  order by n.created_at desc
  limit 100;
end $$;

revoke all on function public.rpc_my_notifications() from public, anon;
grant execute on function public.rpc_my_notifications() to authenticated;

create or replace function public.mark_notification_read(p_notification_id uuid)
returns void
language plpgsql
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
  update private.notifications
  set read_at = now()
  where id = p_notification_id
    and recipient_person_id = v_person_id
    and read_at is null;
end $$;

revoke all on function public.mark_notification_read(uuid) from public, anon;
grant execute on function public.mark_notification_read(uuid) to authenticated;

-- Demo mailbox: lists simulated email outbox notifications (demo use only; never exposes blind review content)
create or replace function public.rpc_demo_mailbox()
returns table (
  id uuid,
  recipient_name text,
  recipient_email text,
  kind text,
  title text,
  body text,
  payload jsonb,
  outbox_status text,
  created_at timestamptz
)
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  if auth.uid() is null then
    raise exception 'forbidden' using errcode = '42501';
  end if;

  return query
  select
    n.id,
    p.full_name as recipient_name,
    coalesce(n.recipient_email, p.email) as recipient_email,
    n.kind,
    n.title,
    n.body,
    n.payload,
    n.outbox_status,
    n.created_at
  from private.notifications n
  join private.persons p on p.id = n.recipient_person_id
  where n.kind not in ('review_assigned', 'review_submitted')
  order by n.created_at desc
  limit 100;
end $$;

revoke all on function public.rpc_demo_mailbox() from public, anon;
grant execute on function public.rpc_demo_mailbox() to authenticated;

-- ============================================================================
-- T1.5 Public Event RPC: get_public_event(p_slug text)
-- ============================================================================

create or replace function public.get_public_event(p_slug text)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select
    case
      when e.id is null then null
      else jsonb_build_object(
        'event', to_jsonb(e),
        'themes', coalesce((
          select jsonb_agg(
            jsonb_build_object('id', t.id, 'title', t.title, 'sort_order', t.sort_order)
            order by t.sort_order, t.created_at
          )
          from public.event_themes t
          where t.event_id = e.id
        ), '[]'::jsonb),
        'committee', coalesce((
          select jsonb_agg(
            jsonb_build_object(
              'full_name', cm.full_name,
              'role', cm.role,
              'affiliation_text', cm.affiliation_text,
              'is_external', cm.is_external
            )
            order by cm.role asc, cm.full_name asc
          )
          from private.committee_members cm
          where cm.event_id = e.id
        ), '[]'::jsonb)
      )
    end
  from public.v_public_events e
  where e.slug = p_slug
  limit 1;
$$;

revoke all on function public.get_public_event(text) from public;
grant execute on function public.get_public_event(text) to anon, authenticated, service_role;
