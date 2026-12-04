-- 010_audit_and_validation.test.sql : Test 10 (audit log immutable) + EV-02 N2/N3 validation rules
begin;
select plan(8);

-- 1. Create and submit an event as directeur (Lab A1)
set local role authenticated;
select set_config('request.jwt.claims',
  '{"sub":"a0000000-0000-0000-0000-000000000001","role":"authenticated"}', true);

select public.upsert_event_draft(
  null,
  '10000000-0000-0000-0000-000000000002',
  '11111111-0000-0000-0000-000000000013',
  'Journée Validation Test',
  'Validation Test Day',
  'val-test-day',
  'Objectifs complets de test validation',
  'Amphi A',
  now() + interval '40 days',
  now() + interval '41 days',
  120000,
  2,
  array['IA', 'Systèmes']
) as ev_id \gset

select lives_ok(
  format($$ select * from public.submit_event('%s') $$, :'ev_id'),
  'organizer submits event'
);

-- 2. Self-validation refused even if caller holds N2 (check with direct N2 attempt by organizer -> rejected)
select throws_ok(
  format($$ select public.validate_event('%s', 'approved', 'ok') $$, :'ev_id'),
  '42501',
  null,
  'organizer cannot validate own event'
);

-- 3. Wrong faculty/role (N1 at Dept A1) cannot validate as N2
select set_config('request.jwt.claims',
  '{"sub":"a0000000-0000-0000-0000-000000000004","role":"authenticated"}', true);
select throws_ok(
  format($$ select public.validate_event('%s', 'approved', 'ok') $$, :'ev_id'),
  '42501',
  null,
  'non-N2 user cannot perform N2 validation'
);

-- 4. Doyen (N2 at Faculty A1) refusal without >=10 char reason is refused
select set_config('request.jwt.claims',
  '{"sub":"a0000000-0000-0000-0000-000000000002","role":"authenticated"}', true);
select throws_ok(
  format($$ select public.validate_event('%s', 'returned', null, 'court') $$, :'ev_id'),
  '22023',
  null,
  'refusal without reason of at least 10 chars is refused'
);

-- 5. Doyen returns event with valid reason, organizer resubmits, N2 approves, N3 approves
select is(
  public.validate_event(:'ev_id', 'returned', 'À revoir', 'Veuillez préciser le programme détaillé'),
  'returned',
  'N2 returns event with valid reason'
);

select set_config('request.jwt.claims',
  '{"sub":"a0000000-0000-0000-0000-000000000001","role":"authenticated"}', true);
select lives_ok(
  format($$ select * from public.submit_event('%s') $$, :'ev_id'),
  'organizer resubmits returned event'
);

select set_config('request.jwt.claims',
  '{"sub":"a0000000-0000-0000-0000-000000000002","role":"authenticated"}', true);
select is(
  public.validate_event(:'ev_id', 'approved', 'Avis favorable faculté', null, null, 'Salle B2'),
  'n2_approved',
  'N2 approves resubmitted event'
);

select set_config('request.jwt.claims',
  '{"sub":"a0000000-0000-0000-0000-000000000003","role":"authenticated"}', true);
select is(
  public.validate_event(:'ev_id', 'approved', 'Accord rectorat', null, 120000, 'Amphi', 'BUD-2026-VAL'),
  'approved',
  'N3 approves event with budget and code'
);

-- 6. Audit log cannot be modified or deleted even by service_role
reset role;
set local role service_role;
select throws_ok(
  $$ delete from private.audit_log $$,
  '42501',
  null,
  'service_role cannot delete from private.audit_log'
);

select * from finish();
rollback;
