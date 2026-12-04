-- 008_checkin_and_attestations.test.sql : Covers §13 Tests 8, 17, 19 + check-in rules
begin;
select plan(12);

set local role postgres;

insert into public.events (
  id, slug, event_type_id, institution_id, organizer_person_id,
  title_fr, venue, objectives, starts_at, ends_at,
  planned_budget
)
select
  'd0000000-0000-0000-0000-000000000302',
  'test-checkin-event',
  et.id,
  '11111111-0000-0000-0000-000000000013',
  'b0000000-0000-0000-0000-000000000001',
  'Colloque Test Attestations',
  'Amphi B',
  'Test checkin et attestations',
  now() + interval '15 days',
  now() + interval '16 days',
  100000
from public.event_types et
where et.code = 'study_day'
limit 1;

insert into private.event_validations (event_id, level, validator_person_id, decision, opinion, allocated_amount, budget_code)
values
  ('d0000000-0000-0000-0000-000000000302', 'N2', 'b0000000-0000-0000-0000-000000000002', 'approved', 'OK N2', null, null),
  ('d0000000-0000-0000-0000-000000000302', 'N3', 'b0000000-0000-0000-0000-000000000003', 'approved', 'OK N3', 100000, 'BUD-T3-02');

update public.events set status = 'submitted', submitted_at = now() where id = 'd0000000-0000-0000-0000-000000000302';
update public.events set status = 'n2_approved' where id = 'd0000000-0000-0000-0000-000000000302';
update public.events
set status = 'approved', allocated_budget = 100000, budget_code = 'BUD-T3-02', approved_at = now()
where id = 'd0000000-0000-0000-0000-000000000302';
update public.events set registration_status = 'open' where id = 'd0000000-0000-0000-0000-000000000302';
select private.seed_default_registration_categories('d0000000-0000-0000-0000-000000000302');

-- Create 2 paid registrations: P1 will check in, P2 will NOT check in
do $$
declare
  v_cat uuid;
  v_r1 record;
  v_r2 record;
  v_badge_1 text;
begin
  select id into v_cat from public.registration_categories
  where event_id = 'd0000000-0000-0000-0000-000000000302' and code = 'listener';

  select * into v_r1 from public.svc_create_registration(
    'test-checkin-event', v_cat, 'Alice Presente', 'alice-ci@demo.r6.test', null, 'Lab A1'
  );
  perform public.svc_process_gateway_event('mock_satim', 'ci-ok-1', v_r1.attempt_id, 'success', '{}'::jsonb);

  select * into v_r2 from public.svc_create_registration(
    'test-checkin-event', v_cat, 'Karim Absent', 'karim-abs@demo.r6.test', null, 'Lab A1'
  );
  perform public.svc_process_gateway_event('mock_satim', 'ci-ok-2', v_r2.attempt_id, 'success', '{}'::jsonb);

  select verification_code into v_badge_1 from private.generated_documents
  where registration_id = v_r1.registration_id and type = 'badge';

  perform set_config('r6.ci_reg1', v_r1.registration_id::text, true);
  perform set_config('r6.ci_reg2', v_r2.registration_id::text, true);
  perform set_config('r6.ci_badge1', v_badge_1, true);
  perform set_config('r6.ci_tok1', v_r1.access_token, true);
end $$;

-- Act as ATS (a0000000-0000-0000-0000-000000000014)
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"a0000000-0000-0000-0000-000000000014","role":"authenticated"}', true);

-- First check-in succeeds
select is(
  (select result from public.check_in(current_setting('r6.ci_badge1'), 'd0000000-0000-0000-0000-000000000302')),
  'ok',
  'ATS check-in returns ok on first scan'
);

-- Second check-in returns already_checked_in
select is(
  (select result from public.check_in(current_setting('r6.ci_badge1'), 'd0000000-0000-0000-0000-000000000302')),
  'already_checked_in',
  'Second scan returns already_checked_in'
);

-- Test 17a: Badge code cannot verify as an attestation
reset role;
set local role anon;
select is(
  public.verify_document(current_setting('r6.ci_badge1'))->>'status',
  'invalid',
  'Test 17a: badge verification_code is rejected by verify_document'
);

-- Test 8a: Cannot issue attestations before event ends
reset role;
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"a0000000-0000-0000-0000-000000000001","role":"authenticated"}', true);

select throws_ok(
  $$ select public.issue_attestations('d0000000-0000-0000-0000-000000000302') $$,
  '22023',
  null,
  'T3.6: issue_attestations refuses before end_event'
);

-- End event and issue attestations
select lives_ok(
  $$ select public.end_event('d0000000-0000-0000-0000-000000000302') $$,
  'Organizer ends approved event'
);

select is(
  public.issue_attestations('d0000000-0000-0000-0000-000000000302'),
  1,
  'Test 8b: only 1 attestation issued (for checked-in Alice, not absent Karim)'
);

-- Verify Karim really has 0 attestations
reset role;
set local role postgres;
do $$
declare
  v_att_1 text;
begin
  select verification_code into v_att_1 from private.generated_documents
  where registration_id = current_setting('r6.ci_reg1')::uuid and type = 'attestation';
  perform set_config('r6.ci_att1', v_att_1, true);
end $$;

select is(
  (select count(*) from private.generated_documents where registration_id = current_setting('r6.ci_reg2')::uuid and type = 'attestation'),
  0::bigint,
  'Test 8c: non-checked-in participant receives no certificate'
);

-- Test 17b: Attestation code cannot pass check_in
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"a0000000-0000-0000-0000-000000000014","role":"authenticated"}', true);
select is(
  (select result from public.check_in(current_setting('r6.ci_att1'), 'd0000000-0000-0000-0000-000000000302')),
  'invalid',
  'Test 17b: attestation verification_code is rejected by check_in'
);

-- Test 19: Whitelisted anon calls work & sensitive calls rejected
reset role;
set local role anon;
select is(
  public.verify_document(current_setting('r6.ci_att1'))->>'masked_name',
  'A**** P*******',
  'Test 19a: verify_document returns masked name to anon'
);

select is(
  public.registration_status_by_token(current_setting('r6.ci_tok1'))->>'status',
  'paid',
  'Test 19b: registration_status_by_token works for anon'
);

select throws_ok(
  $$ select public.check_in('any', null) $$,
  '42501',
  null,
  'Test 19c: anon cannot call check_in'
);

select throws_ok(
  $$ select public.end_event('d0000000-0000-0000-0000-000000000302') $$,
  '42501',
  null,
  'Test 19d: anon cannot call end_event'
);

select * from finish();
rollback;
