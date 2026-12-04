-- 001_double_blind.test.sql : SQL tests 1, 2, 11, 12, 15, 16
begin;
select plan(9);

-- Setup an approved event with open call, two reviewers (M2, M3), and one submission by auteur.ext
set local role authenticated;
select set_config('request.jwt.claims',
  '{"sub":"a0000000-0000-0000-0000-000000000001","role":"authenticated"}', true);

select public.upsert_event_draft(
  null, '10000000-0000-0000-0000-000000000002', '11111111-0000-0000-0000-000000000013',
  'Journée Double Aveugle', null, 'dbl-test-event', 'Objectifs test', 'Amphi A',
  now() + interval '30 days', now() + interval '31 days', 100000, 2, array['IA']
) as ev_id \gset
select * from public.submit_event(:'ev_id');
select * from public.add_committee_member(:'ev_id', 'Dr. Nadia Bouzid', 'reviewer2@demo.r6.test', 'reviewer', false, '11111111-0000-0000-0000-000000000002', 'ENP B');
select * from public.add_committee_member(:'ev_id', 'Dr. Sofiane Haddad', 'reviewer3@demo.r6.test', 'reviewer', false, '11111111-0000-0000-0000-000000000003', 'UST C');

select set_config('request.jwt.claims', '{"sub":"a0000000-0000-0000-0000-000000000002","role":"authenticated"}', true);
select public.validate_event(:'ev_id', 'approved', 'OK');
select set_config('request.jwt.claims', '{"sub":"a0000000-0000-0000-0000-000000000003","role":"authenticated"}', true);
select public.validate_event(:'ev_id', 'approved', 'OK', null, 100000, 'Amphi A', 'BUD-DBL');

select set_config('request.jwt.claims', '{"sub":"a0000000-0000-0000-0000-000000000001","role":"authenticated"}', true);
select public.open_call(:'ev_id');

-- External author submits paper
select set_config('request.jwt.claims', '{"sub":"a0000000-0000-0000-0000-000000000011","role":"authenticated"}', true);
select submission_id as sub_id from public.submit_paper(
  :'ev_id', null, 'Article Confidentiel Test',
  'Résumé scientifique suffisamment long pour passer la validation de vingt caractères.',
  array['ia','r6'],
  '[{"full_name":"Dr. Tariq Belkacem","email":"auteur.ext@demo.r6.test","affiliation_text":"Université Externe D","is_corresponding":true}]'::jsonb,
  'a0000000-0000-0000-0000-000000000011/orig-1.pdf',
  'a0000000-0000-0000-0000-000000000011/anon-1.pdf'
) \gset

-- Organizer confirms anon and closes call
select set_config('request.jwt.claims', '{"sub":"a0000000-0000-0000-0000-000000000001","role":"authenticated"}', true);
select * from public.close_call(:'ev_id', true);

-- Test 1: Reviewer2 cannot read public.submissions or private.submission_authors directly
select set_config('request.jwt.claims', '{"sub":"a0000000-0000-0000-0000-000000000006","role":"authenticated"}', true);
select throws_ok($$ select * from public.submissions $$, '42501', null, 'Test 1a: reviewer cannot select public.submissions directly');
select throws_ok($$ select * from private.submission_authors $$, '42501', null, 'Test 1b: reviewer cannot select private.submission_authors');
select is(
  (select count(*)::int from storage.objects where bucket_id = 'submissions'),
  0,
  'Test 1c: reviewer cannot list storage.objects in submissions bucket'
);

-- Reviewer2 submits review
select assignment_id as ra2 from public.rpc_reviewer_submissions() where submission_id = :'sub_id' \gset
select jsonb_object_agg(id::text, 8) as scores_json from public.review_criteria where event_id = :'ev_id' \gset
select lives_ok(
  format($$ select public.rpc_submit_review('%s', '%s'::jsonb, 'Bon travail', 'Note confidentielle comité') $$, :'ra2', :'scores_json'),
  'reviewer2 submits review'
);

-- Test 11: Reviewer3 cannot read or submit review for Reviewer2's assignment
select set_config('request.jwt.claims', '{"sub":"a0000000-0000-0000-0000-000000000007","role":"authenticated"}', true);
select throws_ok(
  format($$ select public.rpc_submit_review('%s', '%s'::jsonb, 'Hack', '') $$, :'ra2', :'scores_json'),
  '42501',
  null,
  'Test 11: reviewer cannot overwrite another reviewer assignment'
);

-- Test 12: Cannot change submission_id on review_assignments (even as postgres/service_role)
reset role;
select throws_ok(
  format($$ update private.review_assignments set submission_id = gen_random_uuid() where id = '%s' $$, :'ra2'),
  '42501',
  null,
  'Test 12: review_assignments.submission_id is immutable'
);

-- Test 2: Author cannot see reviewer identity or confidential comment in rpc_author_reviews
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"a0000000-0000-0000-0000-000000000007","role":"authenticated"}', true);
select public.rpc_reviewer_submissions();
select assignment_id as ra3 from public.rpc_reviewer_submissions() where submission_id = :'sub_id' \gset
select public.rpc_submit_review(:'ra3', :'scores_json'::jsonb, 'Clair et solide', 'Secret interne');

select set_config('request.jwt.claims', '{"sub":"a0000000-0000-0000-0000-000000000001","role":"authenticated"}', true);
select public.decide_submission(:'sub_id', 'accepted', 'Accepté');
select public.release_report(:'sub_id');

select set_config('request.jwt.claims', '{"sub":"a0000000-0000-0000-0000-000000000011","role":"authenticated"}', true);
select is(
  (public.rpc_author_reviews(:'sub_id')::text ~* 'Bouzid|Haddad|Secret interne|Note confidentielle'),
  false,
  'Test 2: author report contains no reviewer identity or confidential comments'
);

-- Test 15: Spoofing user_metadata role in JWT claims grants zero privileges
select set_config('request.jwt.claims',
  '{"sub":"a0000000-0000-0000-0000-000000000011","role":"authenticated","user_metadata":{"role":"N3","roles":["N3","ADMIN"]}}', true);
select throws_ok(
  $$ select * from public.rpc_validation_inbox() $$,
  '42501',
  null,
  'Test 15: user_metadata role spoofing grants no access'
);

-- Test 16: anon cannot execute non-public functions
reset role;
set local role anon;
select throws_ok(
  $$ select * from public.rpc_reviewer_submissions() $$,
  '42501',
  null,
  'Test 16: anon cannot execute rpc_reviewer_submissions'
);

select * from finish();
rollback;
