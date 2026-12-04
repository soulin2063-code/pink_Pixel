-- 014_committee_invites.test.sql : Invite token cannot be reused; per-event isolation
begin;
select plan(4);

-- Setup two events as directeur
set local role authenticated;
select set_config('request.jwt.claims',
  '{"sub":"a0000000-0000-0000-0000-000000000001","role":"authenticated"}', true);

select public.upsert_event_draft(
  null, '10000000-0000-0000-0000-000000000002', '11111111-0000-0000-0000-000000000013',
  'Event X Comité', null, 'event-x-comite', 'Objectifs X', 'Salle X',
  now() + interval '30 days', now() + interval '31 days', 50000, 2, null
) as ev_x \gset

select public.upsert_event_draft(
  null, '10000000-0000-0000-0000-000000000002', '11111111-0000-0000-0000-000000000013',
  'Event Y Comité', null, 'event-y-comite', 'Objectifs Y', 'Salle Y',
  now() + interval '32 days', now() + interval '33 days', 50000, 2, null
) as ev_y \gset

select * from public.add_committee_member(
  :'ev_x', 'Pr. Farid Ouali', 'reviewer5@demo.r6.test', 'reviewer', true,
  '11111111-0000-0000-0000-000000000004', 'Université Externe D'
);

-- Fetch the generated raw token from demo mailbox
select payload->>'token' as invite_token
from public.rpc_demo_mailbox()
where kind = 'committee_invite'
  and payload->>'event_id' = :'ev_x'
limit 1 \gset

-- 1. External reviewer5 accepts the invitation
select set_config('request.jwt.claims',
  '{"sub":"a0000000-0000-0000-0000-000000000009","role":"authenticated"}', true);

select is(
  (select event_id from public.accept_invitation(:'invite_token')),
  :'ev_x'::uuid,
  'external member accepts invitation for event X'
);

-- 2. Reusing the same token fails
select throws_ok(
  format($$ select * from public.accept_invitation('%s') $$, :'invite_token'),
  '42501',
  null,
  'invitation token cannot be reused after acceptance'
);

-- 3. Reviewer of event X can see event X via RLS, but cannot see draft event Y
select is(
  (select count(*)::int from public.events where id = :'ev_x'),
  1,
  'committee member sees event X'
);

select is(
  (select count(*)::int from public.events where id = :'ev_y'),
  0,
  'committee member of event X has no access to draft event Y'
);

select * from finish();
rollback;
