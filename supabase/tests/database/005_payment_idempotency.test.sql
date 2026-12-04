-- 005_payment_idempotency.test.sql : Covers §13 Tests 5, 6, 13, 14 + T3.2 server pricing & P§7 expired-attempt late success
begin;
select plan(11);

-- Prepare an approved event with open registration (Organizer A2 = a0000000-0000-0000-0000-000000000001)
set local role postgres;

insert into public.events (
  id, slug, event_type_id, institution_id, organizer_person_id,
  title_fr, venue, objectives, starts_at, ends_at,
  planned_budget
)
select
  'd0000000-0000-0000-0000-000000000301',
  'test-reg-event',
  et.id,
  '11111111-0000-0000-0000-000000000013',
  'b0000000-0000-0000-0000-000000000001',
  'Colloque Test Paiement',
  'Amphi A',
  'Test objectif paiement',
  now() + interval '15 days',
  now() + interval '16 days',
  100000
from public.event_types et
where et.code = 'study_day'
limit 1;

insert into private.event_validations (event_id, level, validator_person_id, decision, opinion, allocated_amount, budget_code)
values
  ('d0000000-0000-0000-0000-000000000301', 'N2', 'b0000000-0000-0000-0000-000000000002', 'approved', 'OK N2', null, null),
  ('d0000000-0000-0000-0000-000000000301', 'N3', 'b0000000-0000-0000-0000-000000000003', 'approved', 'OK N3', 100000, 'BUD-T3-01');

update public.events set status = 'submitted', submitted_at = now() where id = 'd0000000-0000-0000-0000-000000000301';
update public.events set status = 'n2_approved' where id = 'd0000000-0000-0000-0000-000000000301';
update public.events
set status = 'approved', allocated_budget = 100000, budget_code = 'BUD-T3-01', approved_at = now()
where id = 'd0000000-0000-0000-0000-000000000301';
update public.events set registration_status = 'open' where id = 'd0000000-0000-0000-0000-000000000301';
select private.seed_default_registration_categories('d0000000-0000-0000-0000-000000000301');

-- 1. Create registration as service_role -> server computes 5000 DZD for presenter
do $$
declare
  v_cat uuid;
  v_res record;
begin
  select id into v_cat from public.registration_categories
  where event_id = 'd0000000-0000-0000-0000-000000000301' and code = 'presenter';

  select * into v_res from public.svc_create_registration(
    'test-reg-event', v_cat, 'Participant Test', 'paytest@demo.r6.test', null, 'Univ Test'
  );
  perform set_config('r6.test_reg_id', v_res.registration_id::text, true);
  perform set_config('r6.test_attempt_1', v_res.attempt_id::text, true);
  perform set_config('r6.test_token', v_res.access_token, true);
end $$;

select is(
  (select amount_due from private.registrations where id = current_setting('r6.test_reg_id')::uuid),
  5000::bigint,
  'T3.2: server assigns 5000 DZD for presenter category'
);

-- Test 5a: Retry while attempt is still open reuses the open attempt
select is(
  (select attempt_id from public.retry_payment_by_token(current_setting('r6.test_token'))),
  current_setting('r6.test_attempt_1')::uuid,
  'Test 5a: retry while open reuses existing attempt'
);

-- Fail first attempt via webhook
select is(
  public.svc_process_gateway_event(
    'mock_satim',
    'evt-fail-1',
    current_setting('r6.test_attempt_1')::uuid,
    'failure',
    '{}'::jsonb
  ),
  'failed',
  'Failure event marks attempt failed'
);

-- Test 5b: Retry after failure creates 1 new attempt (different id)
do $$
declare
  v_retry record;
begin
  select * into v_retry from public.retry_payment_by_token(current_setting('r6.test_token'));
  perform set_config('r6.test_attempt_2', v_retry.attempt_id::text, true);
end $$;

select isnt(
  current_setting('r6.test_attempt_2')::uuid,
  current_setting('r6.test_attempt_1')::uuid,
  'Test 5b: retry after failure creates a new attempt'
);

select is(
  (select count(*) from private.registrations where id = current_setting('r6.test_reg_id')::uuid),
  1::bigint,
  'Test 5c: failing then retrying keeps exactly 1 registration'
);

-- Test 5d: Partial unique index prevents two simultaneous initiated attempts
select throws_ok(
  format($$ insert into private.payment_attempts (registration_id, status, amount) values (%L::uuid, 'initiated', 5000) $$, current_setting('r6.test_reg_id')),
  '23505',
  null,
  'Test 5d: one_open_attempt rejects duplicate initiated attempt'
);

-- Mark second attempt expired manually, then deliver a late success event -> accepted while registration is pending_payment (P§7.4)
update private.payment_attempts set status = 'expired' where id = current_setting('r6.test_attempt_2')::uuid;

select is(
  public.svc_process_gateway_event(
    'mock_satim',
    'evt-succ-1',
    current_setting('r6.test_attempt_2')::uuid,
    'success',
    '{"provider_ref":"SATIM-LATE-OK"}'::jsonb
  ),
  'paid',
  'P§7.4: late success on expired attempt settles pending_payment registration'
);

-- Test 6: Replayed webhook with same (provider, external_event_id) is ignored
select is(
  public.svc_process_gateway_event(
    'mock_satim',
    'evt-succ-1',
    current_setting('r6.test_attempt_2')::uuid,
    'success',
    '{}'::jsonb
  ),
  'ignored_duplicate',
  'Test 6: duplicated webhook event id is ignored'
);

-- Test 13 & 14: Distinct external event id arriving after already paid -> duplicate_success audit + still 1 receipt
select is(
  public.svc_process_gateway_event(
    'mock_satim',
    'evt-succ-2',
    current_setting('r6.test_attempt_2')::uuid,
    'success',
    '{}'::jsonb
  ),
  'duplicate_success',
  'Test 14a: second distinct success on paid registration returns duplicate_success'
);

select is(
  (select count(*) from private.generated_documents where registration_id = current_setting('r6.test_reg_id')::uuid and type = 'receipt' and revoked_at is null),
  1::bigint,
  'Test 13: exactly 1 receipt exists despite retries and duplicate webhooks'
);

select is(
  (select count(*) from private.audit_log where entity_id = current_setting('r6.test_reg_id')::uuid and action = 'duplicate_success'),
  1::bigint,
  'Test 14b: duplicate_success is recorded in private.audit_log'
);

select * from finish();
rollback;
