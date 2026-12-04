-- 009_publication_guard.test.sql : SQL test 9 (public page hidden before N3 approval)
begin;
select plan(4);

-- Setup a draft event as postgres inside transaction
insert into public.events (
  id, event_type_id, organizer_person_id, institution_id,
  title_fr, slug, starts_at, ends_at, planned_budget
) values (
  'e0000000-0000-0000-0000-000000000099',
  '10000000-0000-0000-0000-000000000002',
  'b0000000-0000-0000-0000-000000000001',
  '11111111-0000-0000-0000-000000000013',
  'Journée Test Publication Guard',
  'test-pub-guard',
  now() + interval '30 days',
  now() + interval '31 days',
  150000
);

-- 1. Direct approval without N3 validation row or budget fails
select throws_ok(
  $$ update public.events
     set status = 'submitted'
     where id = 'e0000000-0000-0000-0000-000000000099';
     update public.events
     set status = 'n2_approved'
     where id = 'e0000000-0000-0000-0000-000000000099';
     update public.events
     set status = 'approved', budget_code = 'BUD-01', allocated_budget = 100000
     where id = 'e0000000-0000-0000-0000-000000000099' $$,
  '42501',
  null,
  'cannot approve event without N3 validation row'
);

-- 2. Anon cannot see draft/submitted/n2_approved event via v_public_events
set local role anon;
select is(
  (select count(*)::int from public.v_public_events where slug = 'test-pub-guard'),
  0,
  'anon sees 0 rows in v_public_events before N3 approval'
);

-- 3. Anon cannot select directly from public.events
select throws_ok(
  $$ select id from public.events where slug = 'test-pub-guard' $$,
  '42501',
  null,
  'anon cannot select directly from public.events'
);

-- 4. After N2 + N3 validation row + budget, event becomes visible in v_public_events
reset role;
update public.events set status = 'submitted' where id = 'e0000000-0000-0000-0000-000000000099';
update public.events set status = 'n2_approved' where id = 'e0000000-0000-0000-0000-000000000099';
insert into private.event_validations (
  event_id, level, decision, opinion, allocated_amount, budget_code, validator_person_id
) values (
  'e0000000-0000-0000-0000-000000000099', 'N3', 'approved', 'OK', 100000, 'BUD-2026-99',
  'b0000000-0000-0000-0000-000000000003'
);
update public.events
set status = 'approved', budget_code = 'BUD-2026-99', allocated_budget = 100000, approved_at = now()
where id = 'e0000000-0000-0000-0000-000000000099';

set local role anon;
select is(
  (select count(*)::int from public.v_public_events where slug = 'test-pub-guard'),
  1,
  'anon sees approved event in v_public_events after N3 approval'
);

select * from finish();
rollback;
