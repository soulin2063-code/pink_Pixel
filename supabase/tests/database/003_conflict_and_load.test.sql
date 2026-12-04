-- 003_conflict_and_load.test.sql : SQL tests 3, 4, 18 + unverified file guard + load balance
begin;
select plan(6);

-- Setup event with committee M2 (B), M3 (C), M5 (D), M6 (E)
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"a0000000-0000-0000-0000-000000000001","role":"authenticated"}', true);

select public.upsert_event_draft(
  null, '10000000-0000-0000-0000-000000000002', '11111111-0000-0000-0000-000000000013',
  'Journée Conflit & Charge', null, 'coi-load-event', 'Objectifs test COI', 'Amphi B',
  now() + interval '30 days', now() + interval '31 days', 100000, 2, array['Sécurité']
) as ev_id \gset
select * from public.submit_event(:'ev_id');
select * from public.add_committee_member(:'ev_id', 'Dr. Nadia Bouzid', 'reviewer2@demo.r6.test', 'reviewer', false, '11111111-0000-0000-0000-000000000002', 'ENP B');
select * from public.add_committee_member(:'ev_id', 'Dr. Sofiane Haddad', 'reviewer3@demo.r6.test', 'reviewer', false, '11111111-0000-0000-0000-000000000003', 'UST C');
select * from public.add_committee_member(:'ev_id', 'Pr. Farid Ouali', 'reviewer5@demo.r6.test', 'reviewer', false, '11111111-0000-0000-0000-000000000004', 'Université Externe D');

select set_config('request.jwt.claims', '{"sub":"a0000000-0000-0000-0000-000000000002","role":"authenticated"}', true);
select public.validate_event(:'ev_id', 'approved', 'OK');
select set_config('request.jwt.claims', '{"sub":"a0000000-0000-0000-0000-000000000003","role":"authenticated"}', true);
select public.validate_event(:'ev_id', 'approved', 'OK', null, 100000, 'Amphi B', 'BUD-COI');

select set_config('request.jwt.claims', '{"sub":"a0000000-0000-0000-0000-000000000001","role":"authenticated"}', true);
select public.open_call(:'ev_id');

-- External author (Institution D) submits paper 1 (with anonymized file NOT verified yet)
select set_config('request.jwt.claims', '{"sub":"a0000000-0000-0000-0000-000000000011","role":"authenticated"}', true);
select submission_id as sub1 from public.submit_paper(
  :'ev_id', null, 'Papier Institution D',
  'Résumé scientifique suffisamment long pour tester la détection de conflit d''intérêt.',
  array['coi'],
  '[{"full_name":"Dr. Tariq Belkacem","email":"auteur.ext@demo.r6.test","affiliation_text":"Université Externe D","is_corresponding":true}]'::jsonb,
  'a0000000-0000-0000-0000-000000000011/o1.pdf',
  'a0000000-0000-0000-0000-000000000011/a1.pdf'
) \gset

-- Organizer also submits a paper (for Test 18)
select set_config('request.jwt.claims', '{"sub":"a0000000-0000-0000-0000-000000000001","role":"authenticated"}', true);
select submission_id as sub_org from public.submit_paper(
  :'ev_id', null, 'Papier de l Organisateur',
  'Résumé scientifique suffisamment long pour vérifier la règle de non-décision sur son propre article.',
  array['org'],
  '[{"full_name":"Dr. Karim Benali","email":"directeur@demo.r6.test","affiliation_text":"RIIMA","is_corresponding":true}]'::jsonb,
  'a0000000-0000-0000-0000-000000000001/o2.pdf',
  'a0000000-0000-0000-0000-000000000001/a2.pdf'
) \gset

-- Verify sub1 anonymized file ONLY (not sub_org) and close call without bulk verify
select public.confirm_anonymized(:'sub1');
select * from public.close_call(:'ev_id', false);

-- Test 3: Reviewer5 (Inst D) MUST NOT be assigned to sub1 (author at Inst D)
reset role;
select is(
  (
    select count(*)::int
    from private.review_assignments ra
    join private.committee_members cm on cm.id = ra.member_id
    where ra.submission_id = :'sub1'
      and cm.institution_id = '11111111-0000-0000-0000-000000000004'
  ),
  0,
  'Test 3: reviewer from author institution D is never assigned'
);

-- Unverified anonymized file for sub_org puts sub_org in needs_manual_assignment
select is(
  (select status from public.submissions where id = :'sub_org'),
  'needs_manual_assignment',
  'T2.4: unverified anonymized file is skipped by auto-assignment'
);

-- Reviewer3 assigned to sub1 cannot see unverified sub_org
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"a0000000-0000-0000-0000-000000000007","role":"authenticated"}', true);
select is(
  (select count(*)::int from public.rpc_reviewer_submissions() where submission_id = :'sub_org'),
  0,
  'T2.4: reviewer never receives unverified file/submission'
);

-- Test 4: Late submission refused after call closed (and after deadline)
select throws_ok(
  format($$ select * from public.submit_paper(
    '%s', null, 'Papier Tardif',
    'Résumé scientifique suffisamment long pour tester le refus après clôture.',
    array['late'],
    '[{"full_name":"Dr. Sofiane","email":"auteur2@demo.r6.test","affiliation_text":"UST C","is_corresponding":true}]'::jsonb,
    'a0000000-0000-0000-0000-000000000007/late.pdf',
    null
  ) $$, :'ev_id'),
  '42501',
  null,
  'Test 4: submission after call closed is refused'
);

-- Use a separate open call so this check does not depend on demo event state.
reset role;
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"a0000000-0000-0000-0000-000000000001","role":"authenticated"}', true);
select public.upsert_event_draft(
  null, '10000000-0000-0000-0000-000000000002', '11111111-0000-0000-0000-000000000013',
  'Journée Test Date Limite', null, 'coi-deadline-test', 'Objectifs test date limite', 'Amphi C',
  now() + interval '40 days', now() + interval '41 days', 100000, 2, array['Recherche']
) as deadline_event_id \gset
select * from public.submit_event(:'deadline_event_id');
select set_config('request.jwt.claims', '{"sub":"a0000000-0000-0000-0000-000000000002","role":"authenticated"}', true);
select public.validate_event(:'deadline_event_id', 'approved', 'OK');
select set_config('request.jwt.claims', '{"sub":"a0000000-0000-0000-0000-000000000003","role":"authenticated"}', true);
select public.validate_event(:'deadline_event_id', 'approved', 'OK', null, 100000, 'Amphi C', 'BUD-LIMIT');
select set_config('request.jwt.claims', '{"sub":"a0000000-0000-0000-0000-000000000001","role":"authenticated"}', true);
select public.open_call(
  :'deadline_event_id',
  now() - interval '2 hours',
  now() - interval '1 hour'
);
select set_config('request.jwt.claims', '{"sub":"a0000000-0000-0000-0000-000000000012","role":"authenticated"}', true);
select throws_ok(
  format($$ select * from public.submit_paper(
    '%s', null, 'Papier Après Date Limite',
    'Résumé scientifique suffisamment long pour tester le refus après date limite.',
    array['late'],
    '[{"full_name":"Dr. Meriem Saidi","email":"auteur1@demo.r6.test","affiliation_text":"RIIMA","is_corresponding":true}]'::jsonb,
    'a0000000-0000-0000-0000-000000000012/late2.pdf',
    null
  ) $$, :'deadline_event_id'),
  '22023',
  null,
  'Test 4b: submission after call_closes_at deadline is refused'
);

-- Test 18: Organizer who authored sub_org cannot decide on sub_org
select set_config('request.jwt.claims', '{"sub":"a0000000-0000-0000-0000-000000000001","role":"authenticated"}', true);
select throws_ok(
  format($$ select public.decide_submission('%s', 'accepted', 'Auto-acceptation') $$, :'sub_org'),
  '42501',
  null,
  'Test 18: organizer/chair who authored a paper cannot decide on it'
);

select * from finish();
rollback;
