-- 020_seed_eligibility.test.sql : Covers §13 Test 20 (every seeded paper has >= N eligible reviewers) + double reset_demo()
begin;
select plan(9);

-- 1. Non-organizer cannot call reset_demo()
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"a0000000-0000-0000-0000-000000000012","role":"authenticated"}', true);
select throws_ok(
  $$ select public.reset_demo() $$,
  '42501',
  null,
  'T4.1: author cannot invoke reset_demo()'
);

-- 2. Organizer invokes reset_demo() twice in a row cleanly
select set_config('request.jwt.claims', '{"sub":"a0000000-0000-0000-0000-000000000001","role":"authenticated"}', true);
select lives_ok($$ select public.reset_demo() $$, 'T4.1a: first reset_demo() succeeds');
select lives_ok($$ select public.reset_demo() $$, 'T4.1b: second consecutive reset_demo() succeeds');

reset role;

-- 3. Verify seeded counts after reset_demo()
select is(
  (select count(*)::int from public.event_themes where event_id = 'e0000000-0000-0000-0000-000000000001'),
  4,
  'Seeded Event 1 has 4 themes'
);

select is(
  (select count(*)::int from private.committee_members where event_id = 'e0000000-0000-0000-0000-000000000001'),
  6,
  'Seeded Event 1 has 6 committee members (2 external)'
);

select is(
  (select count(*)::int from public.submissions where event_id = 'e0000000-0000-0000-0000-000000000001'),
  12,
  'Seeded Event 1 has 12 papers'
);

select is(
  (select count(*)::int from private.submission_files f join public.submissions s on s.id = f.submission_id
   where s.event_id = 'e0000000-0000-0000-0000-000000000001' and f.kind = 'anonymized' and f.anon_verified_at is not null),
  12,
  'All 12 seeded papers have verified anonymized copies'
);

select is(
  (select count(*)::int from private.registrations where event_id = 'e0000000-0000-0000-0000-000000000001'),
  30,
  'Seeded Event 1 has 30 registrations across 3 categories'
);

-- 4. Test 20: Every seeded paper has at least reviewers_per_paper (2) eligible conflict-free reviewers
select is(
  (
    select count(*)::int
    from public.submissions s
    join public.events e on e.id = s.event_id
    where s.event_id = 'e0000000-0000-0000-0000-000000000001'
      and (
        select count(*)::int
        from private.committee_members cm
        where cm.event_id = s.event_id
          and cm.role = 'reviewer'
          and not private.has_conflict(s.id, cm.id)
      ) < e.reviewers_per_paper
  ),
  0,
  'Test 20: every seeded paper has at least N=2 eligible non-conflicting reviewers'
);

select * from finish();
rollback;
