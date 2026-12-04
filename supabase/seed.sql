-- seed.sql (Part 1 - T0.4: Institutions A..F, Demo Persons, Roles, and Auth Users)
-- Shared demo password for all @demo.r6.test accounts: DemoR6!2026

do $$
declare
  v_pw_hash text := extensions.crypt('DemoR6!2026', extensions.gen_salt('bf'));
  v_now timestamptz := now();
begin
  -- ==========================================================================
  -- 1. Institutions (A, B, C independent internal roots; D, E, F external)
  -- ==========================================================================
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

  -- ==========================================================================
  -- 2. Auth Users (fixed UUIDs a0000000-...-00xx)
  -- ==========================================================================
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

  -- ==========================================================================
  -- 3. Persons (fixed UUIDs b0000000-...-00xx)
  -- ==========================================================================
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

  -- ==========================================================================
  -- 4. Person Roles (from tables, never from JWT user_metadata)
  -- ==========================================================================
  insert into private.person_roles (person_id, role, institution_id) values
    ('b0000000-0000-0000-0000-000000000001', 'A2',  '11111111-0000-0000-0000-000000000013'),
    ('b0000000-0000-0000-0000-000000000001', 'N4',  '11111111-0000-0000-0000-000000000013'),
    ('b0000000-0000-0000-0000-000000000002', 'N2',  '11111111-0000-0000-0000-000000000011'),
    ('b0000000-0000-0000-0000-000000000003', 'N3',  null),
    ('b0000000-0000-0000-0000-000000000004', 'N1',  '11111111-0000-0000-0000-000000000012'),
    ('b0000000-0000-0000-0000-000000000014', 'ATS', '11111111-0000-0000-0000-000000000001'),
    ('b0000000-0000-0000-0000-000000000014', 'A3',  '11111111-0000-0000-0000-000000000001')
  on conflict do nothing;
end $$;
