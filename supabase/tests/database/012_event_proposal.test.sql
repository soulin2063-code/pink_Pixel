-- 012_event_proposal.test.sql : Only organizer roles can propose/submit; drafts hidden publicly
begin;
select plan(4);

-- 1. Non-organizer (auteur1) cannot create an event draft
set local role authenticated;
select set_config('request.jwt.claims',
  '{"sub":"a0000000-0000-0000-0000-000000000012","role":"authenticated"}', true);

select throws_ok(
  $$ select public.upsert_event_draft(
    null,
    '10000000-0000-0000-0000-000000000002',
    '11111111-0000-0000-0000-000000000013',
    'Tentative Auteur',
    null,
    'tentative-auteur',
    'Objectifs',
    'Salle',
    now() + interval '20 days',
    now() + interval '21 days',
    50000,
    2,
    null
  ) $$,
  '42501',
  null,
  'non-organizer cannot create event draft'
);

-- 2. Directeur (A2/N4) creates draft and cannot submit if not organizer of another event
select set_config('request.jwt.claims',
  '{"sub":"a0000000-0000-0000-0000-000000000001","role":"authenticated"}', true);

select lives_ok(
  $$ select public.upsert_event_draft(
    null,
    '10000000-0000-0000-0000-000000000002',
    '11111111-0000-0000-0000-000000000013',
    'Brouillon Organisateur',
    null,
    'brouillon-org-test',
    'Objectifs valides pour test',
    'Amphi 1',
    now() + interval '25 days',
    now() + interval '26 days',
    80000,
    2,
    array['Thème 1']
  ) $$,
  'organizer creates draft event'
);

-- 3. Draft is hidden from anon v_public_events and get_public_event
reset role;
set local role anon;
select is(
  (select count(*)::int from public.v_public_events where slug = 'brouillon-org-test'),
  0,
  'draft event is hidden in v_public_events'
);

select is(
  public.get_public_event('brouillon-org-test'),
  null::jsonb,
  'get_public_event returns null for draft event'
);

select * from finish();
rollback;
