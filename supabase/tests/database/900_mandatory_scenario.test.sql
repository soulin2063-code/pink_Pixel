-- 900_mandatory_scenario.test.sql : Covers §13 Test 21 (replays all 8 mandatory demo steps with role impersonation)
begin;
select plan(15);

-- ============================================================================
-- STEP 1: Organizer proposes event, adds committee & external invitee, submits
-- ============================================================================
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"a0000000-0000-0000-0000-000000000001","role":"authenticated"}', true);

select public.upsert_event_draft(
  null,
  '10000000-0000-0000-0000-000000000002',
  '11111111-0000-0000-0000-000000000013',
  'Journée Nationale R6 Live Scenario',
  'R6 National Study Day Live',
  'live-scenario-r6',
  'Valider l''ensemble du cycle scientifique de bout en bout.',
  'Grand Amphi',
  now() + interval '25 days',
  now() + interval '26 days',
  200000,
  2,
  array['IA', 'Systèmes']
) as ev_id \gset

select is((select count(*)::int from public.v_public_events where slug = 'live-scenario-r6'), 0, 'Step 1: draft hidden from public');

select * from public.submit_event(:'ev_id');
select * from public.add_committee_member(:'ev_id', 'Pr. Rachid Meziane', 'chair@demo.r6.test', 'chair', false, '11111111-0000-0000-0000-000000000001', 'Univ A');
select * from public.add_committee_member(:'ev_id', 'Dr. Nadia Bouzid', 'reviewer2@demo.r6.test', 'reviewer', false, '11111111-0000-0000-0000-000000000002', 'ENP B');
select * from public.add_committee_member(:'ev_id', 'Dr. Sofiane Haddad', 'reviewer3@demo.r6.test', 'reviewer', false, '11111111-0000-0000-0000-000000000003', 'UST C');
select * from public.add_committee_member(:'ev_id', 'Pr. Farid Ouali', 'reviewer5@demo.r6.test', 'reviewer', true, '11111111-0000-0000-0000-000000000004', 'Université Externe D');

-- External reviewer5 accepts invitation from demo mailbox notification
select set_config('request.jwt.claims', '{"sub":"a0000000-0000-0000-0000-000000000009","role":"authenticated"}', true);
select payload->>'token' as inv_tok
from public.rpc_my_notifications()
where kind = 'committee_invite'
  and (payload->>'event_id')::uuid = :'ev_id'
limit 1 \gset

select lives_ok(format($$ select * from public.accept_invitation('%s') $$, :'inv_tok'), 'Step 1b: external member accepts invitation');

-- ============================================================================
-- STEP 2: Doyen (N2) returns -> Organizer corrects & resubmits -> N2 & N3 approve -> Published
-- ============================================================================
select set_config('request.jwt.claims', '{"sub":"a0000000-0000-0000-0000-000000000002","role":"authenticated"}', true);
select is(
  public.validate_event(:'ev_id', 'returned', 'Préciser les salles', 'Veuillez détailler la répartition des amphithéâtres.'),
  'returned',
  'Step 2a: N2 returns file with reason'
);

select set_config('request.jwt.claims', '{"sub":"a0000000-0000-0000-0000-000000000001","role":"authenticated"}', true);
select * from public.submit_event(:'ev_id');

select set_config('request.jwt.claims', '{"sub":"a0000000-0000-0000-0000-000000000002","role":"authenticated"}', true);
select is(
  public.validate_event(:'ev_id', 'approved', 'Avis favorable faculté'),
  'n2_approved',
  'Step 2b: N2 approves resubmitted file'
);

select set_config('request.jwt.claims', '{"sub":"a0000000-0000-0000-0000-000000000003","role":"authenticated"}', true);
select is(
  public.validate_event(:'ev_id', 'approved', 'Accord final rectorat', null, 190000, 'Grand Amphi + Salle C', 'BUD-LIVE-01'),
  'approved',
  'Step 2c: N3 approves with budget and code'
);

reset role;
set local role anon;
select is((select count(*)::int from public.v_public_events where slug = 'live-scenario-r6'), 1, 'Step 3a: event visible publicly after N3');

-- ============================================================================
-- STEP 3 & 4: Open call + registration, external author (Inst D) submits paper
-- ============================================================================
reset role;
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"a0000000-0000-0000-0000-000000000001","role":"authenticated"}', true);
select public.open_call(:'ev_id', now() - interval '1 hour', now() + interval '5 days');
select public.open_registration(:'ev_id');

select set_config('request.jwt.claims', '{"sub":"a0000000-0000-0000-0000-000000000011","role":"authenticated"}', true);
select submission_id as sub_id, submission_number as sub_num
from public.submit_paper(
  :'ev_id', null, 'Approche Décentralisée Sécurisée',
  'Résumé scientifique complet validant le dépôt de communication pour la démonstration.',
  array['securite', 'ia'],
  '[{"full_name":"Dr. Tariq Belkacem","email":"auteur.ext@demo.r6.test","affiliation_text":"Université Externe D","is_corresponding":true}]'::jsonb,
  'a0000000-0000-0000-0000-000000000011/live-orig.pdf',
  'a0000000-0000-0000-0000-000000000011/live-anon.pdf'
) \gset

select is(:'sub_num', 'live-scenario-r6-001', 'Step 4: author receives deterministic submission number');

-- ============================================================================
-- STEP 5: Chair confirms anonymization & closes call -> Inst D reviewer skipped!
-- ============================================================================
select set_config('request.jwt.claims', '{"sub":"a0000000-0000-0000-0000-000000000005","role":"authenticated"}', true);
select public.confirm_anonymized(:'sub_id');
select * from public.close_call(:'ev_id', false);

reset role;
select is(
  (
    select count(*)::int from private.review_assignments ra
    join private.committee_members cm on cm.id = ra.member_id
    where ra.submission_id = :'sub_id' and cm.institution_id = '11111111-0000-0000-0000-000000000004'
  ),
  0,
  'Step 5a: COI rule skipped external reviewer from author institution D'
);
select is(
  (select count(*)::int from private.review_assignments where submission_id = :'sub_id'),
  2,
  'Step 5b: paper received 2 eligible non-conflicting reviewers'
);

-- ============================================================================
-- STEP 6: Reviewers review blindly -> Chair decides -> Report released -> Author views
-- ============================================================================
set local role authenticated;
select jsonb_object_agg(id::text, 8.5) as scores_json from public.review_criteria where event_id = :'ev_id' \gset

select set_config('request.jwt.claims', '{"sub":"a0000000-0000-0000-0000-000000000006","role":"authenticated"}', true);
select assignment_id as ra_m2 from public.rpc_reviewer_submissions() where submission_id = :'sub_id' \gset
select public.rpc_submit_review(:'ra_m2', :'scores_json'::jsonb, 'Très bonne approche.', 'Solide');

select set_config('request.jwt.claims', '{"sub":"a0000000-0000-0000-0000-000000000007","role":"authenticated"}', true);
select assignment_id as ra_m3 from public.rpc_reviewer_submissions() where submission_id = :'sub_id' \gset
select public.rpc_submit_review(:'ra_m3', :'scores_json'::jsonb, 'Présentation claire.', 'OK accept');

select set_config('request.jwt.claims', '{"sub":"a0000000-0000-0000-0000-000000000005","role":"authenticated"}', true);
select public.decide_submission(:'sub_id', 'accepted', 'Article accepté pour présentation orale.');
select public.release_report(:'sub_id');

select set_config('request.jwt.claims', '{"sub":"a0000000-0000-0000-0000-000000000011","role":"authenticated"}', true);
select is(
  (public.rpc_author_reviews(:'sub_id')->>'decision'),
  'accepted',
  'Step 6: author views accepted decision in anonymized report'
);

-- ============================================================================
-- STEP 7: Registration -> fail -> retry -> success -> idempotent duplicate check
-- ============================================================================
reset role;
do $$
declare
  v_ev_id uuid;
  v_cat uuid;
  v_r record;
  v_retry record;
begin
  select id into v_ev_id from public.events where slug = 'live-scenario-r6';
  select id into v_cat from public.registration_categories
  where event_id = v_ev_id and code = 'presenter';

  select * into v_r from public.svc_create_registration(
    'live-scenario-r6', v_cat, 'Dr. Tariq Belkacem', 'auteur.ext@demo.r6.test',
    '11111111-0000-0000-0000-000000000004', 'Université Externe D'
  );
  perform public.svc_process_gateway_event('mock_satim', 'scen-fail-1', v_r.attempt_id, 'failure', '{}'::jsonb);

  select * into v_retry from public.retry_payment_by_token(v_r.access_token);
  perform public.svc_process_gateway_event('mock_satim', 'scen-ok-1', v_retry.attempt_id, 'success', '{}'::jsonb);
  perform public.svc_process_gateway_event('mock_satim', 'scen-ok-1', v_retry.attempt_id, 'success', '{}'::jsonb);

  perform set_config('r6.scen_ev_id', v_ev_id::text, true);
  perform set_config('r6.scen_reg_id', v_r.registration_id::text, true);
  perform set_config('r6.scen_tok', v_r.access_token, true);
end $$;

select is(
  (select status from private.registrations where id = current_setting('r6.scen_reg_id')::uuid),
  'paid',
  'Step 7a: registration settled after retry'
);
select is(
  (select count(*)::int from private.generated_documents where registration_id = current_setting('r6.scen_reg_id')::uuid and type = 'receipt'),
  1,
  'Step 7b: exactly 1 receipt issued'
);

-- ============================================================================
-- STEP 8: ATS check-in -> end event -> issue attestations -> public verification
-- ============================================================================
do $$
declare
  v_badge text;
begin
  select verification_code into v_badge from private.generated_documents
  where registration_id = current_setting('r6.scen_reg_id')::uuid and type = 'badge';
  perform set_config('r6.scen_badge', v_badge, true);
end $$;

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"a0000000-0000-0000-0000-000000000014","role":"authenticated"}', true);
select is(
  (select result from public.check_in(current_setting('r6.scen_badge'), current_setting('r6.scen_ev_id')::uuid)),
  'ok',
  'Step 8a: ATS badge scan records attendance'
);

select set_config('request.jwt.claims', '{"sub":"a0000000-0000-0000-0000-000000000001","role":"authenticated"}', true);
select public.end_event(:'ev_id');
select is(public.issue_attestations(:'ev_id'), 1, 'Step 8b: organizer issues attestation to checked-in participant');

reset role;
do $$
declare
  v_att text;
begin
  select verification_code into v_att from private.generated_documents
  where registration_id = current_setting('r6.scen_reg_id')::uuid and type = 'attestation';
  perform set_config('r6.scen_att', v_att, true);
end $$;

set local role anon;
select is(
  (public.verify_document(current_setting('r6.scen_att'))->>'valid')::boolean,
  true,
  'Step 8c: public verification confirms active certificate with masked name'
);

select * from finish();
rollback;
