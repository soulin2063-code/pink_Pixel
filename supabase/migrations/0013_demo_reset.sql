-- 0013_demo_reset.sql : T4.1 Full idempotent demo seed helper + guarded reset_demo()

create table if not exists private.app_settings (
  key text primary key,
  value text not null,
  updated_at timestamptz not null default now()
);

revoke all on table private.app_settings from public, anon, authenticated;
grant select, insert, update, delete on table private.app_settings to service_role;

insert into private.app_settings (key, value)
values ('demo_mode', 'true')
on conflict (key) do nothing;

create or replace function private.apply_demo_seed()
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_pw_hash text := extensions.crypt('DemoR6!2026', extensions.gen_salt('bf'));
  v_now timestamptz := now();
  v_ev1 uuid := 'e0000000-0000-0000-0000-000000000001';
  v_ev2 uuid := 'e0000000-0000-0000-0000-000000000002';
  v_theme_ids uuid[];
  v_cat_pres uuid;
  v_cat_list uuid;
  v_cat_stud uuid;
  v_cat_id uuid;
  v_amount bigint;
  i int;
  v_sub_id uuid;
  v_reg_id uuid;
  v_pid uuid;
  v_inst uuid;
  v_aff text;
  v_author_name text;
  v_author_email text;
  v_tok_raw text;
  v_tok_hash text;
begin
  perform set_config('app.resetting_demo', 'on', true);

  -- 1. Institutions (A, B, C independent roots; D, E, F external)
  insert into public.institutions (id, code, name, aliases, parent_id, kind) values
    ('11111111-0000-0000-0000-000000000001', 'UNIV_A', 'Université A (R6)', array['Univ A', 'UA', 'Université R6'], null, 'university'),
    ('11111111-0000-0000-0000-000000000011', 'FAC_A1', 'Faculté des Sciences (Univ A)', array['Fac Sciences A', 'FS-UA'], '11111111-0000-0000-0000-000000000001', 'faculty'),
    ('11111111-0000-0000-0000-000000000012', 'DEPT_A1', 'Département Informatique (Univ A)', array['Dept Info A'], '11111111-0000-0000-0000-000000000011', 'department'),
    ('11111111-0000-0000-0000-000000000013', 'LAB_A1', 'Laboratoire RIIMA (Univ A)', array['RIIMA', 'Lab A1'], '11111111-0000-0000-0000-000000000012', 'lab'),
    ('11111111-0000-0000-0000-000000000002', 'UNIV_B', 'École Nationale Polytechnique B', array['ENP B', 'Ecole B', 'Institution B'], null, 'university'),
    ('11111111-0000-0000-0000-000000000021', 'LAB_B1', 'Laboratoire Systèmes B', array['Lab B1', 'Systèmes B'], '11111111-0000-0000-0000-000000000002', 'lab'),
    ('11111111-0000-0000-0000-000000000003', 'UNIV_C', 'Université C des Sciences et Technologie', array['UST C', 'Univ C', 'Institution C'], null, 'university'),
    ('11111111-0000-0000-0000-000000000004', 'EXT_D',  'Université Externe D', array['Univ D', 'External D', 'Institution D'], null, 'external'),
    ('11111111-0000-0000-0000-000000000005', 'EXT_E',  'Institut Externe E', array['Inst E', 'External E', 'Institution E'], null, 'external'),
    ('11111111-0000-0000-0000-000000000006', 'EXT_F',  'Centre de Recherche F', array['CR F', 'Centre F', 'Institution F'], null, 'external')
  on conflict (id) do nothing;

  -- 2. Auth Users & Identities (14 demo accounts)
  insert into auth.users (
    id, instance_id, aud, role, email, encrypted_password,
    email_confirmed_at, raw_app_meta_data, raw_user_meta_data,
    confirmation_token, recovery_token, email_change, email_change_token_new,
    email_change_token_current, phone_change, phone_change_token, reauthentication_token,
    is_super_admin, created_at, updated_at
  )
  select
    u.auth_id,
    '00000000-0000-0000-0000-000000000000'::uuid,
    'authenticated',
    'authenticated',
    u.email,
    v_pw_hash,
    v_now,
    '{"provider":"email","providers":["email"]}'::jsonb,
    jsonb_build_object('full_name', u.full_name),
    '', '', '', '', '', '', '', '',
    false,
    v_now,
    v_now
  from (values
    ('a0000000-0000-0000-0000-000000000001'::uuid, 'directeur@demo.r6.test',  'Dr. Karim Benali'),
    ('a0000000-0000-0000-0000-000000000002'::uuid, 'doyen@demo.r6.test',      'Pr. Samira Khelifi'),
    ('a0000000-0000-0000-0000-000000000003'::uuid, 'rectorat@demo.r6.test',   'Pr. Mourad Mansouri'),
    ('a0000000-0000-0000-0000-000000000004'::uuid, 'n1@demo.r6.test',         'Dr. Yasmine Toumi'),
    ('a0000000-0000-0000-0000-000000000005'::uuid, 'chair@demo.r6.test',      'Pr. Rachid Meziane'),
    ('a0000000-0000-0000-0000-000000000006'::uuid, 'reviewer2@demo.r6.test',  'Dr. Nadia Bouzid'),
    ('a0000000-0000-0000-0000-000000000007'::uuid, 'reviewer3@demo.r6.test',  'Dr. Sofiane Haddad'),
    ('a0000000-0000-0000-0000-000000000008'::uuid, 'reviewer4@demo.r6.test',  'Dr. Amel Ziani'),
    ('a0000000-0000-0000-0000-000000000009'::uuid, 'reviewer5@demo.r6.test',  'Pr. Farid Ouali'),
    ('a0000000-0000-0000-0000-000000000010'::uuid, 'reviewer6@demo.r6.test',  'Dr. Leila Cherif'),
    ('a0000000-0000-0000-0000-000000000011'::uuid, 'auteur.ext@demo.r6.test', 'Dr. Tariq Belkacem'),
    ('a0000000-0000-0000-0000-000000000012'::uuid, 'auteur1@demo.r6.test',    'Dr. Meriem Saidi'),
    ('a0000000-0000-0000-0000-000000000013'::uuid, 'auteur2@demo.r6.test',    'Dr. Walid Brahimi'),
    ('a0000000-0000-0000-0000-000000000014'::uuid, 'ats@demo.r6.test',        'M. Adel Djabri')
  ) as u(auth_id, email, full_name)
  on conflict (id) do nothing;

  insert into auth.identities (
    id, user_id, provider_id, identity_data, provider, last_sign_in_at, created_at, updated_at
  )
  select
    u.auth_id,
    u.auth_id,
    u.auth_id::text,
    jsonb_build_object('sub', u.auth_id::text, 'email', u.email),
    'email',
    v_now,
    v_now,
    v_now
  from (values
    ('a0000000-0000-0000-0000-000000000001'::uuid, 'directeur@demo.r6.test'),
    ('a0000000-0000-0000-0000-000000000002'::uuid, 'doyen@demo.r6.test'),
    ('a0000000-0000-0000-0000-000000000003'::uuid, 'rectorat@demo.r6.test'),
    ('a0000000-0000-0000-0000-000000000004'::uuid, 'n1@demo.r6.test'),
    ('a0000000-0000-0000-0000-000000000005'::uuid, 'chair@demo.r6.test'),
    ('a0000000-0000-0000-0000-000000000006'::uuid, 'reviewer2@demo.r6.test'),
    ('a0000000-0000-0000-0000-000000000007'::uuid, 'reviewer3@demo.r6.test'),
    ('a0000000-0000-0000-0000-000000000008'::uuid, 'reviewer4@demo.r6.test'),
    ('a0000000-0000-0000-0000-000000000009'::uuid, 'reviewer5@demo.r6.test'),
    ('a0000000-0000-0000-0000-000000000010'::uuid, 'reviewer6@demo.r6.test'),
    ('a0000000-0000-0000-0000-000000000011'::uuid, 'auteur.ext@demo.r6.test'),
    ('a0000000-0000-0000-0000-000000000012'::uuid, 'auteur1@demo.r6.test'),
    ('a0000000-0000-0000-0000-000000000013'::uuid, 'auteur2@demo.r6.test'),
    ('a0000000-0000-0000-0000-000000000014'::uuid, 'ats@demo.r6.test')
  ) as u(auth_id, email)
  on conflict do nothing;

  -- 3. Persons & Roles
  insert into private.persons (id, full_name, email, auth_user_id, institution_id, affiliation_text) values
    ('b0000000-0000-0000-0000-000000000001', 'Dr. Karim Benali',   'directeur@demo.r6.test',  'a0000000-0000-0000-0000-000000000001', '11111111-0000-0000-0000-000000000013', 'Laboratoire RIIMA (Univ A)'),
    ('b0000000-0000-0000-0000-000000000002', 'Pr. Samira Khelifi', 'doyen@demo.r6.test',      'a0000000-0000-0000-0000-000000000002', '11111111-0000-0000-0000-000000000011', 'Faculté des Sciences (Univ A)'),
    ('b0000000-0000-0000-0000-000000000003', 'Pr. Mourad Mansouri','rectorat@demo.r6.test',   'a0000000-0000-0000-0000-000000000003', '11111111-0000-0000-0000-000000000001', 'Rectorat Université A (R6)'),
    ('b0000000-0000-0000-0000-000000000004', 'Dr. Yasmine Toumi',  'n1@demo.r6.test',         'a0000000-0000-0000-0000-000000000004', '11111111-0000-0000-0000-000000000012', 'Département Informatique (Univ A)'),
    ('b0000000-0000-0000-0000-000000000005', 'Pr. Rachid Meziane', 'chair@demo.r6.test',      'a0000000-0000-0000-0000-000000000005', '11111111-0000-0000-0000-000000000001', 'Université A (R6)'),
    ('b0000000-0000-0000-0000-000000000006', 'Dr. Nadia Bouzid',   'reviewer2@demo.r6.test',  'a0000000-0000-0000-0000-000000000006', '11111111-0000-0000-0000-000000000002', 'École Nationale Polytechnique B'),
    ('b0000000-0000-0000-0000-000000000007', 'Dr. Sofiane Haddad', 'reviewer3@demo.r6.test',  'a0000000-0000-0000-0000-000000000007', '11111111-0000-0000-0000-000000000003', 'Université C des Sciences et Technologie'),
    ('b0000000-0000-0000-0000-000000000008', 'Dr. Amel Ziani',     'reviewer4@demo.r6.test',  'a0000000-0000-0000-0000-000000000008', '11111111-0000-0000-0000-000000000021', 'Laboratoire Systèmes B'),
    ('b0000000-0000-0000-0000-000000000009', 'Pr. Farid Ouali',    'reviewer5@demo.r6.test',  'a0000000-0000-0000-0000-000000000009', '11111111-0000-0000-0000-000000000004', 'Université Externe D'),
    ('b0000000-0000-0000-0000-000000000010', 'Dr. Leila Cherif',   'reviewer6@demo.r6.test',  'a0000000-0000-0000-0000-000000000010', '11111111-0000-0000-0000-000000000005', 'Institut Externe E'),
    ('b0000000-0000-0000-0000-000000000011', 'Dr. Tariq Belkacem', 'auteur.ext@demo.r6.test', 'a0000000-0000-0000-0000-000000000011', '11111111-0000-0000-0000-000000000004', 'Université Externe D'),
    ('b0000000-0000-0000-0000-000000000012', 'Dr. Meriem Saidi',   'auteur1@demo.r6.test',    'a0000000-0000-0000-0000-000000000012', '11111111-0000-0000-0000-000000000013', 'Laboratoire RIIMA (Univ A)'),
    ('b0000000-0000-0000-0000-000000000013', 'Dr. Walid Brahimi',  'auteur2@demo.r6.test',    'a0000000-0000-0000-0000-000000000013', '11111111-0000-0000-0000-000000000003', 'Université C des Sciences et Technologie'),
    ('b0000000-0000-0000-0000-000000000014', 'M. Adel Djabri',     'ats@demo.r6.test',        'a0000000-0000-0000-0000-000000000014', '11111111-0000-0000-0000-000000000001', 'Administration Université A (R6)')
  on conflict (id) do nothing;

  insert into private.person_roles (person_id, role, institution_id) values
    ('b0000000-0000-0000-0000-000000000001', 'A2',  '11111111-0000-0000-0000-000000000013'),
    ('b0000000-0000-0000-0000-000000000001', 'N4',  '11111111-0000-0000-0000-000000000013'),
    ('b0000000-0000-0000-0000-000000000002', 'N2',  '11111111-0000-0000-0000-000000000011'),
    ('b0000000-0000-0000-0000-000000000003', 'N3',  null),
    ('b0000000-0000-0000-0000-000000000004', 'N1',  '11111111-0000-0000-0000-000000000012'),
    ('b0000000-0000-0000-0000-000000000014', 'ATS', '11111111-0000-0000-0000-000000000001'),
    ('b0000000-0000-0000-0000-000000000014', 'A3',  '11111111-0000-0000-0000-000000000001')
  on conflict do nothing;

  -- 4. Event 1 (Study day approved + call open + registration open for Steps 4-8)
  insert into public.events (
    id, event_type_id, organizer_person_id, institution_id,
    title_fr, title_en, slug, objectives, venue,
    starts_at, ends_at, call_opens_at, call_closes_at,
    reviewers_per_paper, planned_budget, allocated_budget, budget_code,
    status, call_status, registration_status, phase,
    submission_counter, submitted_at, approved_at
  ) values (
    v_ev1,
    '10000000-0000-0000-0000-000000000002',
    'b0000000-0000-0000-0000-000000000001',
    '11111111-0000-0000-0000-000000000013',
    'Journée d''Étude IA & Systèmes Intelligents 2026',
    'AI & Intelligent Systems Study Day 2026',
    'journee-ia-2026',
    'Réunir chercheurs et doctorants autour des avancées en IA, cybersécurité et systèmes distribués.',
    'Grand Amphithéâtre — Université A',
    v_now + interval '21 days',
    v_now + interval '22 days',
    v_now - interval '5 days',
    v_now + interval '10 days',
    2,
    250000,
    240000,
    'BUD-2026-IA01',
    'approved',
    'open',
    'open',
    'upcoming',
    12,
    v_now - interval '10 days',
    v_now - interval '7 days'
  )
  on conflict (id) do nothing;

  insert into private.event_validations (
    id, event_id, level, decision, opinion, allocated_amount, allocated_resources, budget_code, validator_person_id
  ) values
    ('e1000000-0000-0000-0000-000000000001', v_ev1, 'N2', 'approved', 'Avis très favorable de la faculté', null, 'Salle B + Amphithéâtre', null, 'b0000000-0000-0000-0000-000000000002'),
    ('e1000000-0000-0000-0000-000000000002', v_ev1, 'N3', 'approved', 'Approuvé par le rectorat', 240000, 'Grand Amphithéâtre + Sonorisation', 'BUD-2026-IA01', 'b0000000-0000-0000-0000-000000000003')
  on conflict (id) do nothing;

  -- 4 themes
  insert into public.event_themes (id, event_id, title, sort_order) values
    ('e2000000-0000-0000-0000-000000000001', v_ev1, 'Intelligence Artificielle', 1),
    ('e2000000-0000-0000-0000-000000000002', v_ev1, 'Systèmes Distribués', 2),
    ('e2000000-0000-0000-0000-000000000003', v_ev1, 'Cybersécurité & Confiance', 3),
    ('e2000000-0000-0000-0000-000000000004', v_ev1, 'Science des Données', 4)
  on conflict (id) do nothing;

  v_theme_ids := array[
    'e2000000-0000-0000-0000-000000000001'::uuid,
    'e2000000-0000-0000-0000-000000000002'::uuid,
    'e2000000-0000-0000-0000-000000000003'::uuid,
    'e2000000-0000-0000-0000-000000000004'::uuid
  ];

  perform private.seed_default_review_criteria(v_ev1);
  perform private.seed_default_registration_categories(v_ev1);

  -- 6 committee members: M1 chair (A), M2 (B), M3 (C), M4 (B), M5 ext (D), M6 ext (E)
  insert into private.committee_members (
    id, event_id, person_id, full_name, email, role, is_external, institution_id, affiliation_text, invited_at, accepted_at
  ) values
    ('e3000000-0000-0000-0000-000000000001', v_ev1, 'b0000000-0000-0000-0000-000000000005', 'Pr. Rachid Meziane', 'chair@demo.r6.test',     'chair',    false, '11111111-0000-0000-0000-000000000001', 'Université A (R6)', null, v_now),
    ('e3000000-0000-0000-0000-000000000002', v_ev1, 'b0000000-0000-0000-0000-000000000006', 'Dr. Nadia Bouzid',   'reviewer2@demo.r6.test', 'reviewer', false, '11111111-0000-0000-0000-000000000002', 'École Nationale Polytechnique B', null, v_now),
    ('e3000000-0000-0000-0000-000000000003', v_ev1, 'b0000000-0000-0000-0000-000000000007', 'Dr. Sofiane Haddad', 'reviewer3@demo.r6.test', 'reviewer', false, '11111111-0000-0000-0000-000000000003', 'Université C des Sciences et Technologie', null, v_now),
    ('e3000000-0000-0000-0000-000000000004', v_ev1, 'b0000000-0000-0000-0000-000000000008', 'Dr. Amel Ziani',     'reviewer4@demo.r6.test', 'reviewer', false, '11111111-0000-0000-0000-000000000021', 'Laboratoire Systèmes B', null, v_now),
    ('e3000000-0000-0000-0000-000000000005', v_ev1, 'b0000000-0000-0000-0000-000000000009', 'Pr. Farid Ouali',    'reviewer5@demo.r6.test', 'reviewer', true,  '11111111-0000-0000-0000-000000000004', 'Université Externe D', v_now - interval '4 days', v_now - interval '3 days'),
    ('e3000000-0000-0000-0000-000000000006', v_ev1, 'b0000000-0000-0000-0000-000000000010', 'Dr. Leila Cherif',   'reviewer6@demo.r6.test', 'reviewer', true,  '11111111-0000-0000-0000-000000000005', 'Institut Externe E', v_now - interval '4 days', v_now - interval '3 days')
  on conflict (id) do nothing;

  -- 5. 12 seeded papers across 3 independent institutions (A, B, C), anon_verified_at set
  for i in 1..12 loop
    v_sub_id := ('f0000000-0000-0000-0000-0000000000' || lpad(i::text, 2, '0'))::uuid;
    if i <= 4 then
      v_inst := '11111111-0000-0000-0000-000000000013';
      v_aff := 'Laboratoire RIIMA (Univ A)';
      v_author_name := 'Dr. Meriem Saidi';
      v_author_email := 'auteur1@demo.r6.test';
      v_pid := 'b0000000-0000-0000-0000-000000000012';
    elsif i <= 8 then
      v_inst := '11111111-0000-0000-0000-000000000002';
      v_aff := 'École Nationale Polytechnique B';
      v_author_name := 'Dr. Yacine Mansour';
      v_author_email := 'auteur.b' || i::text || '@demo.r6.test';
      v_pid := null;
    else
      v_inst := '11111111-0000-0000-0000-000000000003';
      v_aff := 'Université C des Sciences et Technologie';
      v_author_name := 'Dr. Walid Brahimi';
      v_author_email := 'auteur2@demo.r6.test';
      v_pid := 'b0000000-0000-0000-0000-000000000013';
    end if;

    insert into public.submissions (id, event_id, theme_id, number, title, abstract, keywords, status)
    values (
      v_sub_id,
      v_ev1,
      v_theme_ids[((i - 1) % 4) + 1],
      'journee-ia-2026-' || lpad(i::text, 3, '0'),
      'Contribution scientifique #' || i::text || ' : Modèles fiables pour la recherche',
      'Résumé scientifique anonymisé de l''article #' || i::text || ' présentant la méthodologie et les résultats expérimentaux.',
      array['ia', 'r6', 'recherche'],
      'submitted'
    )
    on conflict (id) do nothing;

    insert into private.submission_authors (
      submission_id, person_id, submitter_person_id, full_name, email,
      institution_id, affiliation_text, affiliation_unknown, is_corresponding, author_order
    ) values (
      v_sub_id,
      v_pid,
      coalesce(v_pid, 'b0000000-0000-0000-0000-000000000012'),
      v_author_name,
      v_author_email,
      v_inst,
      v_aff,
      false,
      true,
      1
    )
    on conflict do nothing;

    insert into private.submission_files (submission_id, kind, object_path, version, uploaded_by_person_id, anon_verified_at, anon_verified_by)
    values
      (v_sub_id, 'original',   'seed/' || v_sub_id::text || '-orig.pdf', 1, coalesce(v_pid, 'b0000000-0000-0000-0000-000000000012'), null, null),
      (v_sub_id, 'anonymized', 'seed/' || v_sub_id::text || '-anon.pdf', 1, coalesce(v_pid, 'b0000000-0000-0000-0000-000000000012'), v_now - interval '1 day', 'b0000000-0000-0000-0000-000000000005')
    on conflict (object_path) do nothing;
  end loop;

  -- 6. 30 seeded registrations across presenter (10), listener (10), student (10)
  select id into v_cat_pres from public.registration_categories where event_id = v_ev1 and code = 'presenter';
  select id into v_cat_list from public.registration_categories where event_id = v_ev1 and code = 'listener';
  select id into v_cat_stud from public.registration_categories where event_id = v_ev1 and code = 'student';

  for i in 1..30 loop
    v_pid := ('b0000000-0000-0000-0000-0000000001' || lpad(i::text, 2, '0'))::uuid;
    v_reg_id := ('c0000000-0000-0000-0000-0000000000' || lpad(i::text, 2, '0'))::uuid;

    if i <= 10 then
      v_cat_id := v_cat_pres; v_amount := 5000;
    elsif i <= 20 then
      v_cat_id := v_cat_list; v_amount := 3000;
    else
      v_cat_id := v_cat_stud; v_amount := 1500;
    end if;

    insert into private.persons (id, full_name, email, institution_id, affiliation_text)
    values (
      v_pid,
      'Participant Démo ' || lpad(i::text, 2, '0'),
      'participant' || lpad(i::text, 2, '0') || '@demo.r6.test',
      '11111111-0000-0000-0000-000000000001',
      'Université A (R6)'
    )
    on conflict (id) do nothing;

    v_tok_raw := 'demo-reg-' || lpad(i::text, 2, '0');
    v_tok_hash := encode(extensions.digest(v_tok_raw, 'sha256'), 'hex');

    insert into private.registrations (
      id, event_id, person_id, category_id, amount_due, currency, status,
      access_token_hash, checked_in_at, checked_in_by
    ) values (
      v_reg_id,
      v_ev1,
      v_pid,
      v_cat_id,
      v_amount,
      'DZD',
      case when i <= 24 then 'paid' else 'pending_payment' end,
      v_tok_hash,
      case when i <= 15 then v_now - interval '2 hours' else null end,
      case when i <= 15 then 'b0000000-0000-0000-0000-000000000014'::uuid else null end
    )
    on conflict (id) do nothing;

    if i <= 24 then
      insert into private.payment_attempts (id, registration_id, status, amount, currency, provider_ref)
      values (
        ('c1000000-0000-0000-0000-0000000000' || lpad(i::text, 2, '0'))::uuid,
        v_reg_id,
        'succeeded',
        v_amount,
        'DZD',
        'SATIM-SEED-' || lpad(i::text, 2, '0')
      )
      on conflict (id) do nothing;

      perform private.issue_receipt_and_badge(v_reg_id, 'SATIM-SEED-' || lpad(i::text, 2, '0'));
    else
      insert into private.payment_attempts (id, registration_id, status, amount, currency)
      values (
        ('c1000000-0000-0000-0000-0000000000' || lpad(i::text, 2, '0'))::uuid,
        v_reg_id,
        'initiated',
        v_amount,
        'DZD'
      )
      on conflict (id) do nothing;
    end if;
  end loop;

  -- 7. Event 2 (Draft event ready for live proposal / validation demo in Steps 1-3)
  insert into public.events (
    id, event_type_id, organizer_person_id, institution_id,
    title_fr, title_en, slug, objectives, venue,
    starts_at, ends_at, reviewers_per_paper, planned_budget, status
  ) values (
    v_ev2,
    '10000000-0000-0000-0000-000000000001',
    'b0000000-0000-0000-0000-000000000001',
    '11111111-0000-0000-0000-000000000013',
    'Conférence Systèmes Embarqués & Cloud 2026',
    'Embedded Systems & Cloud Conference 2026',
    'conf-sys-2026',
    'Échanges scientifiques entre équipes académiques et partenaires industriels.',
    'Auditorium Central — Faculté des Sciences',
    v_now + interval '45 days',
    v_now + interval '47 days',
    2,
    180000,
    'draft'
  )
  on conflict (id) do nothing;

  insert into public.event_themes (id, event_id, title, sort_order) values
    ('e2000000-0000-0000-0000-000000000011', v_ev2, 'Systèmes Embarqués', 1),
    ('e2000000-0000-0000-0000-000000000012', v_ev2, 'Cloud & Edge Computing', 2)
  on conflict (id) do nothing;
end $$;

revoke all on function private.apply_demo_seed() from public, anon, authenticated;

-- Guarded public reset_demo() RPC
create or replace function public.reset_demo()
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_person_id uuid;
  v_demo_mode text;
begin
  v_demo_mode := coalesce(
    nullif(current_setting('app.demo_mode', true), ''),
    (select value from private.app_settings where key = 'demo_mode')
  );
  if v_demo_mode is distinct from 'true' then
    raise exception 'demo_mode_disabled' using errcode = '42501';
  end if;

  if auth.uid() is null then
    raise exception 'forbidden' using errcode = '42501';
  end if;
  v_person_id := private.current_person_id();
  if not (
    private.has_role('A2', null)
    or private.has_role('N4', null)
    or private.has_role('ADMIN', null)
  ) then
    raise exception 'organizer_or_admin_required' using errcode = '42501';
  end if;

  perform set_config('app.resetting_demo', 'on', true);

  -- Wipe transactional data while keeping immutable audit_log append-only
  delete from private.generated_documents;
  delete from private.gateway_events;
  delete from private.payment_attempts;
  delete from private.registrations;
  delete from private.reviews;
  delete from private.review_assignments;
  delete from private.submission_files;
  delete from private.submission_authors;
  delete from public.submissions;
  delete from private.notifications;
  delete from private.committee_members;
  delete from public.event_themes;
  delete from private.event_validations;
  delete from public.registration_categories;
  delete from public.review_criteria;
  delete from public.events;

  perform private.apply_demo_seed();
  perform private.log_audit(v_person_id, 'demo_reset', 'system', null, '{}'::jsonb);
end $$;

revoke all on function public.reset_demo() from public, anon;
grant execute on function public.reset_demo() to authenticated;
