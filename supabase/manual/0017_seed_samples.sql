begin;

set local app.resetting_demo = 'on';

alter table public.events drop constraint if exists events_cover_image_url_check;
alter table public.events
  add constraint events_cover_image_url_check
  check (cover_image_url is null or cover_image_url ~ '^(https://|/media/)');

create table if not exists public.event_people (
  id uuid primary key default gen_random_uuid(),
  event_id uuid not null references public.events(id) on delete cascade,
  full_name text not null check (length(trim(full_name)) >= 3),
  role_fr text not null check (length(trim(role_fr)) >= 2),
  affiliation text not null default '',
  sort_order int not null default 0,
  created_at timestamptz not null default now()
);
create index if not exists event_people_event_idx on public.event_people (event_id, sort_order);
alter table public.event_people enable row level security;
revoke all on table public.event_people from public, anon, authenticated;
grant select on table public.event_people to anon, authenticated;
grant all on table public.event_people to service_role;
drop policy if exists event_people_public_read on public.event_people;
create policy event_people_public_read on public.event_people
  for select to anon, authenticated
  using (exists (
    select 1 from public.events e
    where e.id = event_people.event_id and e.status = 'approved'
  ));

create or replace view public.v_public_events as
select
  e.id,
  e.slug,
  e.title_fr,
  e.title_en,
  e.objectives,
  e.venue,
  e.starts_at,
  e.ends_at,
  e.call_opens_at,
  e.call_closes_at,
  e.submission_formats,
  e.call_status,
  e.registration_status,
  e.phase,
  e.currency,
  e.approved_at,
  et.code as event_type_code,
  et.name_fr as event_type_fr,
  et.name_en as event_type_en,
  et.has_call_for_papers,
  et.has_paid_registration,
  i.name as institution_name,
  e.cover_image_url,
  d.code as discipline_code,
  d.name_fr as discipline_fr,
  e.format,
  e.max_in_person
from public.events e
join public.event_types et on et.id = e.event_type_id
join public.institutions i on i.id = e.institution_id
left join public.disciplines d on d.id = e.discipline_id
where e.status = 'approved';

drop view if exists public.v_public_events_filtered;
create view public.v_public_events_filtered as
select * from public.v_public_events;

revoke all on public.v_public_events from public, anon, authenticated;
grant select on public.v_public_events to anon, authenticated, service_role;
revoke all on public.v_public_events_filtered from public, anon, authenticated;
grant select on public.v_public_events_filtered to anon, authenticated;

create or replace function public.get_public_event(p_slug text)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select
    case
      when e.id is null then null
      else jsonb_build_object(
        'event', to_jsonb(e),
        'themes', coalesce((
          select jsonb_agg(
            jsonb_build_object('id', t.id, 'title', t.title, 'sort_order', t.sort_order)
            order by t.sort_order, t.created_at
          )
          from public.event_themes t
          where t.event_id = e.id
        ), '[]'::jsonb),
        'committee', coalesce((
          select jsonb_agg(
            jsonb_build_object(
              'full_name', cm.full_name,
              'role', cm.role,
              'affiliation_text', cm.affiliation_text,
              'is_external', cm.is_external
            )
            order by cm.role asc, cm.full_name asc
          )
          from private.committee_members cm
          where cm.event_id = e.id
        ), '[]'::jsonb),
        'people', coalesce((
          select jsonb_agg(
            jsonb_build_object(
              'full_name', p.full_name,
              'role_fr', p.role_fr,
              'affiliation', p.affiliation,
              'sort_order', p.sort_order
            )
            order by p.sort_order, p.full_name
          )
          from public.event_people p
          where p.event_id = e.id
        ), '[]'::jsonb),
        'media', coalesce((
          select jsonb_agg(
            jsonb_build_object(
              'media_url', m.media_url,
              'alt_text', m.alt_text,
              'credit', m.credit,
              'sort_order', m.sort_order
            )
            order by m.sort_order
          )
          from public.event_media m
          where m.event_id = e.id
        ), '[]'::jsonb)
      )
    end
  from public.v_public_events e
  where e.slug = p_slug
  limit 1;
$$;

revoke all on function public.get_public_event(text) from public;
grant execute on function public.get_public_event(text) to anon, authenticated, service_role;

insert into public.institutions (code, name, aliases, parent_id, kind) values
  ('UBMA', 'Université Badji Mokhtar – Annaba', array['UBMA','Université d''Annaba','Badji Mokhtar'], null, 'university')
on conflict (code) do update
  set name = excluded.name, aliases = excluded.aliases, kind = excluded.kind;

insert into public.institutions (code, name, aliases, parent_id, kind) values
  ('UBMA_FS', 'Faculté des Sciences – UBMA', array['Faculté des Sciences','FS UBMA'], (select id from public.institutions where code = 'UBMA'), 'faculty'),
  ('UBMA_FSI', 'Faculté des Sciences de l''Ingénieur – UBMA', array['FSI','Faculté de technologie'], (select id from public.institutions where code = 'UBMA'), 'faculty'),
  ('UBMA_LRS', 'Laboratoire Réseaux et Systèmes (LRS)', array['LRS','Networks and Systems Laboratory'], (select id from public.institutions where code = 'UBMA_FSI'), 'lab'),
  ('UBMA_LMBM', 'Laboratoire de Microbiologie et Biologie Moléculaire', array['LMBM'], (select id from public.institutions where code = 'UBMA_FS'), 'lab')
on conflict (code) do update
  set name = excluded.name,
      aliases = excluded.aliases,
      parent_id = excluded.parent_id,
      kind = excluded.kind;

delete from public.room_bookings b
using public.events e
where b.event_id = e.id
  and (e.is_sample or e.slug in (
    'conference-internationale-ia-2027','colloque-international-sciences-2027',
    'conference-nationale-numerique-2027','colloque-national-gestion-2027',
    'ecole-thematique-donnees-ete-2027','journee-etude-ia-systemes-2027',
    'seminaire-sciences-matiere-2027','workshop-prototypage-2027',
    'journee-doctorale-2027','table-ronde-etique-recherche-2027',
    'conference-nationale-archivee-2025'
  ));

delete from public.events
where is_sample
   or slug in (
    'conference-internationale-ia-2027','colloque-international-sciences-2027',
    'conference-nationale-numerique-2027','colloque-national-gestion-2027',
    'ecole-thematique-donnees-ete-2027','journee-etude-ia-systemes-2027',
    'seminaire-sciences-matiere-2027','workshop-prototypage-2027',
    'journee-doctorale-2027','table-ronde-etique-recherche-2027',
    'conference-nationale-archivee-2025'
  );

insert into public.events (
  id, event_type_id, organizer_person_id, institution_id, discipline_id,
  title_fr, title_en, slug, objectives, venue, starts_at, ends_at,
  call_opens_at, call_closes_at,
  call_status, registration_status, phase, status,
  allocated_budget, budget_code, planned_budget,
  format, max_in_person, cover_image_url, is_sample
)
select
  v.id::uuid,
  et.id,
  (select p.id from private.persons p order by p.created_at limit 1),
  i.id,
  d.id,
  v.title_fr,
  v.title_en,
  v.slug,
  v.objectives,
  v.venue,
  v.starts_at,
  v.ends_at,
  v.call_opens_at,
  v.call_closes_at,
  v.call_status,
  v.registration_status,
  v.phase,
  'approved',
  v.allocated_budget,
  v.budget_code,
  v.planned_budget,
  v.format,
  v.max_in_person,
  v.cover_image_url,
  true
from (
  values
  (
    '20000000-0000-0000-0000-000000000001',
    'conference_international','UBMA_LRS','informatique_ia',
    '5e conférence internationale ICNAS 2021',
    '5th International Conference on Networking and Advanced Systems',
    'icnas-2021',
    'Cinquième édition de la série biennale ICNAS (2013, 2015, 2017, 2019, 2021), organisée par le Laboratoire Réseaux et Systèmes à l''occasion de ses dix ans. La conférence, tenue en ligne et publiée chez IEEE (ISBN 978-1-6654-2821-7, CFP21U31-ART), a croisé réseaux, systèmes avancés, sécurité, internet des objets, analytique des données massives et intelligence artificielle. Les articles acceptés et présentés ont été retenus pour les actes, avec une sélection élargie vers des revues. Président d''honneur : le recteur Pr. Mohamed Manaa. Présidente : Pr. Nassira Ghoualmi-Zine, directrice du LRS. Partenaire affiché : IEEE Algeria Section.',
    'En ligne — Université Badji Mokhtar, Annaba (Faculté des Sciences de l''Ingénieur / LRS)',
    timestamp '2021-10-27 09:00:00+01', timestamp '2021-10-28 17:00:00+01',
    timestamp '2021-03-01 08:00:00+01', timestamp '2021-08-25 23:59:00+01',
    'closed','closed','ended',
    900000,'BUD-UBMA-ICNAS-2021',1100000,
    'en_ligne',500,'/media/icnas-2021.jpg'
  ),
  (
    '20000000-0000-0000-0000-000000000002',
    'seminaire','UBMA','informatique_ia',
    'Conférence ACM : livraison par drones dans les skyways',
    'ACM Distinguished Speaker: Drone Service Delivery in Skyway Networks',
    'acm-skyway-2023',
    'Invitation de l''Université Badji Mokhtar – Annaba, dans le programme ACM Distinguished Speaker, à la conférence du Pr. Athman Bouguettaya (Université de Sydney, ancien directeur de l''École d''informatique). La séance, annoncée par l''université en juin 2023 et tenue le jeudi 6 juillet 2023 à 9 h, présente une approche orientée services pour composer des livraisons par drones dans un réseau de skyways : charge utile, autonomie, vent, recharge et délai. Public visé par l''affiche : étudiants, collègues et auditeurs intéressés.',
    'Auditorium Guellalti, pôle universitaire Sidi Amar',
    timestamp '2023-07-06 09:00:00+01', timestamp '2023-07-06 12:00:00+01',
    null, null,
    'closed','closed','ended',
    180000,'BUD-UBMA-ACM-2023',200000,
    'presentiel',400,'/media/acm-skyway-2023.jpg'
  ),
  (
    '20000000-0000-0000-0000-000000000003',
    'seminaire','UBMA','informatique_ia',
    'Séminaire cybersécurité 2025 : tendances et contre-mesures',
    'Cybersecurity Seminar 2025: Recent Trends and Countermeasures',
    'cybersecurite-2025',
    'Séminaire ouvert aux étudiants, enseignants et personnes intéressées par la sécurité numérique, tenu le 29 mai 2025 à 9 h 30 (l''affiche indique par erreur « p.m. » ; la presse et l''invitation indiquent le matin). Le Pr. Seung Jaemo (Centre de recherche sur l''innovation numérique, Korea University) a traité de l''usage de l''intelligence artificielle dans les attaques, des vulnérabilités des chaînes d''approvisionnement, de l''indice mondial de cybersécurité et du modèle coréen KISA. La séance s''inscrivait dans la visite d''une délégation académique sud-coréenne, accueillie par le vice-recteur chargé des études supérieures. Animation du débat : Rabah Rahal. Organisation associée : Pr. Nassira Ghoualmi-Zine.',
    'Auditorium Abdelhamid Guellalti, pôle Sidi Amar',
    timestamp '2025-05-29 09:30:00+01', timestamp '2025-05-29 12:30:00+01',
    null, null,
    'closed','closed','ended',
    220000,'BUD-UBMA-CYBER-2025',250000,
    'presentiel',400,'/media/cyber-2025.jpg'
  ),
  (
    '20000000-0000-0000-0000-000000000004',
    'conference_international','UBMA_FS','sciences_matiere',
    'ICFMD 2025 — matériaux fonctionnels',
    'International Conference on Functional Material Development 2025',
    'icfmd-2025',
    'Conférence internationale organisée par la Faculté des Sciences de l''Université Badji Mokhtar – Annaba, annoncée par la Pr. Salima Labidi, et tenue du 18 au 20 octobre 2025 à l''hôtel Sabri à Annaba. Elle a réuni chercheurs, doctorants et professionnels autour de la conception, de l''élaboration et de la fabrication des matériaux fonctionnels. Dates clés de l''affiche : soumission le 30 juillet 2025, notification le 15 août 2025, inscription le 3 septembre 2025.',
    'Hôtel Sabri, Annaba',
    timestamp '2025-10-18 09:00:00+01', timestamp '2025-10-20 17:00:00+01',
    timestamp '2025-04-01 08:00:00+01', timestamp '2025-07-30 23:59:00+01',
    'closed','closed','ended',
    1400000,'BUD-UBMA-ICFMD-2025',1600000,
    'presentiel',250,'/media/icfmd-2025.jpg'
  ),
  (
    '20000000-0000-0000-0000-000000000005',
    'journee_etude','UBMA','technologie_genie',
    'Journées de l''innovation d''Annaba 2026',
    'Annaba Innovation Days 2026',
    'innovation-annaba-2026',
    'Visite de l''exposition des projets innovants, le 24 mai 2026. Les équipes étudiantes ont présenté des prototypes — ordinateurs, dispositifs électroniques et maquettes — à des responsables universitaires et à un public d''enseignants et d''étudiants. Les personnes visibles sur la photographie ne sont pas identifiées nominativement ici.',
    'Hall d''exposition, Université Badji Mokhtar – Annaba',
    timestamp '2026-05-24 09:00:00+01', timestamp '2026-05-24 17:00:00+01',
    null, null,
    'closed','closed','ended',
    260000,'BUD-UBMA-INNOV-2026',300000,
    'presentiel',300,'/media/innovation-2026.jpg'
  ),
  (
    '20000000-0000-0000-0000-000000000006',
    'conference_national','UBMA_LMBM','sciences_nature_vie',
    '1er séminaire national de microbiologie et d''innovations biologiques',
    '1st National Seminar on Microbiology and Biological Innovations',
    'microbiologie-innovations-2026',
    'Première édition organisée par le Laboratoire de Microbiologie et Biologie Moléculaire, les 25 et 26 novembre 2026 au pôle Sidi Amar. Le séminaire relie biodiversité, santé, environnement et biotechnologies. Droits d''inscription annoncés : 3 000 DA étudiants, 5 000 DA enseignants-chercheurs, 8 000 DA professionnels. Résumés jusqu''au 15 septembre 2026, acceptation le 15 octobre 2026. Le comité scientifique réunissait des chercheurs d''Annaba, Guelma, Khenchela, Souk Ahras, Tizi Ouzou et El Tarf.',
    'Pôle universitaire Sidi Amar, Annaba',
    timestamp '2026-11-25 08:00:00+01', timestamp '2026-11-26 18:00:00+01',
    timestamp '2026-06-01 08:00:00+01', timestamp '2026-09-15 23:59:00+01',
    'closed','closed','ended',
    450000,'BUD-UBMA-MIB-2026',520000,
    'presentiel',220,'/media/microbio-2026.jpg'
  ),
  (
    '20000000-0000-0000-0000-000000000007',
    'conference_international','UBMA_LRS','informatique_ia',
    'Proposition — prochaine édition ICNAS 2027',
    'Proposed next ICNAS edition 2027',
    'icnas-2027-proposition',
    'Proposition de calendrier, non annoncée par l''université. Elle prolonge la série ICNAS du LRS (dernière édition documentée : 2021, IEEE) sur les réseaux, la sécurité, l''internet des objets et l''intelligence artificielle, en format hybride à Annaba.',
    'Faculté des Sciences de l''Ingénieur, Annaba — hybride',
    timestamp '2027-10-27 09:00:00+01', timestamp '2027-10-28 17:00:00+01',
    timestamp '2027-01-15 08:00:00+01', timestamp '2027-07-30 23:59:00+01',
    'open','open','upcoming',
    1200000,'BUD-UBMA-ICNAS-2027',1400000,
    'hybride',350,'/media/icnas-2021.jpg'
  ),
  (
    '20000000-0000-0000-0000-000000000008',
    'conference_international','UBMA_FS','sciences_matiere',
    'Proposition — ICFMD 2027',
    'Proposed ICFMD 2027',
    'icfmd-2027-proposition',
    'Proposition de calendrier, non annoncée par l''université. Deuxième rendez-vous suggéré après ICFMD 2025, sur les nanomatériaux, les matériaux pour l''énergie, la fabrication additive et l''environnement.',
    'Annaba — Faculté des Sciences',
    timestamp '2027-10-16 09:00:00+01', timestamp '2027-10-18 17:00:00+01',
    timestamp '2027-03-01 08:00:00+01', timestamp '2027-07-15 23:59:00+01',
    'open','open','upcoming',
    1300000,'BUD-UBMA-ICFMD-2027',1500000,
    'presentiel',250,'/media/icfmd-2025.jpg'
  ),
  (
    '20000000-0000-0000-0000-000000000009',
    'conference_national','UBMA_LMBM','sciences_nature_vie',
    'Proposition — 2e séminaire national de microbiologie 2027',
    'Proposed 2nd National Microbiology Seminar 2027',
    'microbiologie-2027-proposition',
    'Proposition de calendrier, non annoncée par l''université. Elle reprend les quatre axes de l''édition 2026 : molécules bioactives, xénobiotiques, biofilms et biotechnologies microbiennes.',
    'Pôle Sidi Amar, Annaba',
    timestamp '2027-11-24 08:30:00+01', timestamp '2027-11-25 17:30:00+01',
    timestamp '2027-05-01 08:00:00+01', timestamp '2027-09-15 23:59:00+01',
    'open','open','upcoming',
    480000,'BUD-UBMA-MIB-2027',540000,
    'presentiel',220,'/media/microbio-2026.jpg'
  ),
  (
    '20000000-0000-0000-0000-000000000010',
    'seminaire','UBMA','informatique_ia',
    'Proposition — séminaire cybersécurité 2027',
    'Proposed Cybersecurity Seminar 2027',
    'cybersecurite-2027-proposition',
    'Proposition de calendrier, non annoncée par l''université. Un séminaire d''une journée pour prolonger l''échange de mai 2025 avec des spécialistes internationaux, ouvert aux étudiants et aux enseignants.',
    'Auditorium Guellalti, Sidi Amar',
    timestamp '2027-05-27 09:30:00+01', timestamp '2027-05-27 16:30:00+01',
    null, null,
    'closed','open','upcoming',
    240000,'BUD-UBMA-CYBER-2027',280000,
    'presentiel',400,'/media/cyber-2025.jpg'
  ),
  (
    '20000000-0000-0000-0000-000000000011',
    'conference_national','UBMA','informatique_ia',
    'Proposition — CCA 2027, cybersécurité et applications',
    'Proposed Conference on Cybersecurity and Applications 2027',
    'cca-2027-proposition',
    'Proposition de calendrier, non annoncée par l''université. Le site de l''UBMA mentionnait une conférence CCA’2026 les 25 et 26 novembre 2026 ; cette fiche propose l''édition suivante, sans reprendre un programme qui n''a pas été publié dans les affiches disponibles.',
    'Pôle Sidi Amar, Annaba',
    timestamp '2027-11-17 08:30:00+01', timestamp '2027-11-18 17:30:00+01',
    timestamp '2027-04-01 08:00:00+01', timestamp '2027-09-01 23:59:00+01',
    'open','open','upcoming',
    700000,'BUD-UBMA-CCA-2027',800000,
    'hybride',300,'/media/cyber-2025.jpg'
  ),
  (
    '20000000-0000-0000-0000-000000000012',
    'journee_etude','UBMA','technologie_genie',
    'Proposition — Journées de l''innovation 2027',
    'Proposed Annaba Innovation Days 2027',
    'innovation-annaba-2027-proposition',
    'Proposition de calendrier, non annoncée par l''université. Une journée d''exposition des prototypes étudiants, dans l''esprit de la visite du 24 mai 2026.',
    'Hall d''exposition, campus d''Annaba',
    timestamp '2027-05-23 09:00:00+01', timestamp '2027-05-23 17:00:00+01',
    null, null,
    'closed','open','upcoming',
    280000,'BUD-UBMA-INNOV-2027',320000,
    'presentiel',300,'/media/innovation-2026.jpg'
  ),
  (
    '20000000-0000-0000-0000-000000000013',
    'ecole_thematique','UBMA_LRS','informatique_ia',
    'Proposition — école d''été réseaux, IoT et sécurité 2027',
    'Proposed Summer School on Networks, IoT and Security 2027',
    'ecole-reseaux-securite-2027',
    'Proposition de calendrier, non annoncée par l''université. Cinq jours de formation pour doctorants et étudiants de master, à partir des axes du LRS : protocoles, objets connectés, vie privée et analytique.',
    'Laboratoire Réseaux et Systèmes, Annaba',
    timestamp '2027-07-05 09:00:00+01', timestamp '2027-07-09 16:00:00+01',
    timestamp '2027-02-01 08:00:00+01', timestamp '2027-06-01 23:59:00+01',
    'open','open','upcoming',
    760000,'BUD-UBMA-ECOLE-2027',820000,
    'presentiel',80,'/media/icnas-2021.jpg'
  ),
  (
    '20000000-0000-0000-0000-000000000014',
    'journee_doctorale','UBMA','sciences_humaines',
    'Proposition — journée doctorale pluridisciplinaire 2027',
    'Proposed Multidisciplinary Doctoral Day 2027',
    'journee-doctorale-ubma-2027',
    'Proposition de calendrier, non annoncée par l''université. Une journée pour les doctorants de plusieurs facultés : informatique, matériaux, vivant, économie et droit.',
    'Campus Sidi Amar, Annaba',
    timestamp '2027-04-21 08:30:00+01', timestamp '2027-04-21 17:30:00+01',
    timestamp '2027-01-10 08:00:00+01', timestamp '2027-03-20 23:59:00+01',
    'open','open','upcoming',
    210000,'BUD-UBMA-DOC-2027',240000,
    'presentiel',180,'/media/ubma-campus.jpg'
  ),
  (
    '20000000-0000-0000-0000-000000000015',
    'workshop','UBMA_FSI','technologie_genie',
    'Proposition — atelier de prototypage IoT 2027',
    'Proposed IoT Prototyping Workshop 2027',
    'workshop-iot-2027',
    'Proposition de calendrier, non annoncée par l''université. Deux jours pour passer d''un résultat de recherche à un prototype démontrable, dans la continuité de l''exposition d''innovation.',
    'Faculté des Sciences de l''Ingénieur, Annaba',
    timestamp '2027-03-16 09:00:00+01', timestamp '2027-03-17 16:00:00+01',
    null, null,
    'closed','open','upcoming',
    160000,'BUD-UBMA-IOT-2027',190000,
    'presentiel',40,'/media/innovation-2026.jpg'
  ),
  (
    '20000000-0000-0000-0000-000000000016',
    'table_ronde','UBMA','sciences_humaines',
    'Proposition — table ronde éthique de l''IA et des données',
    'Proposed Round Table on AI and Data Ethics 2027',
    'table-ronde-ethique-ia-2027',
    'Proposition de calendrier, non annoncée par l''université. Un après-midi de débat entre informatique, droit et sciences humaines sur les usages responsables de l''intelligence artificielle dans la recherche.',
    'Salle du conseil, rectorat, Annaba',
    timestamp '2027-02-17 14:00:00+01', timestamp '2027-02-17 18:00:00+01',
    null, null,
    'closed','closed','upcoming',
    60000,'BUD-UBMA-ETH-2027',70000,
    'hybride',80,'/media/ubma-campus.jpg'
  ),
  (
    '20000000-0000-0000-0000-000000000017',
    'colloque_national','UBMA','economie_gestion',
    'Proposition — colloque port, logistique et économie bleue',
    'Proposed Colloquium on Port, Logistics and Blue Economy',
    'colloque-port-annaba-2027',
    'Proposition de calendrier, non annoncée par l''université. Un colloque national ancré à Annaba, ville portuaire, sur la logistique, la performance portuaire et l''économie du littoral.',
    'Annaba',
    timestamp '2027-06-09 09:00:00+01', timestamp '2027-06-10 17:00:00+01',
    timestamp '2027-01-20 08:00:00+01', timestamp '2027-04-30 23:59:00+01',
    'open','open','upcoming',
    520000,'BUD-UBMA-PORT-2027',600000,
    'presentiel',200,'/media/ubma-campus.jpg'
  ),
  (
    '20000000-0000-0000-0000-000000000018',
    'journee_etude','UBMA','droit',
    'Proposition — journée d''étude droit du numérique',
    'Proposed Study Day on Digital Law 2027',
    'journee-droit-numerique-2027',
    'Proposition de calendrier, non annoncée par l''université. Une journée sur la preuve numérique, les données personnelles (loi 18-07) et la responsabilité liée aux systèmes d''intelligence artificielle.',
    'Faculté de droit, Annaba',
    timestamp '2027-03-03 09:00:00+01', timestamp '2027-03-03 16:30:00+01',
    timestamp '2027-01-05 08:00:00+01', timestamp '2027-02-10 23:59:00+01',
    'open','open','upcoming',
    140000,'BUD-UBMA-DROIT-2027',160000,
    'presentiel',120,'/media/ubma-campus.jpg'
  )
) as v(
  id, type_code, inst_code, disc_code,
  title_fr, title_en, slug, objectives, venue,
  starts_at, ends_at, call_opens_at, call_closes_at,
  call_status, registration_status, phase,
  allocated_budget, budget_code, planned_budget,
  format, max_in_person, cover_image_url
)
join public.event_types et on et.code = v.type_code
join public.institutions i on i.code = v.inst_code
join public.disciplines d on d.code = v.disc_code
on conflict (slug) do update set
  title_fr = excluded.title_fr,
  title_en = excluded.title_en,
  objectives = excluded.objectives,
  venue = excluded.venue,
  starts_at = excluded.starts_at,
  ends_at = excluded.ends_at,
  call_opens_at = excluded.call_opens_at,
  call_closes_at = excluded.call_closes_at,
  call_status = excluded.call_status,
  registration_status = excluded.registration_status,
  phase = excluded.phase,
  status = excluded.status,
  allocated_budget = excluded.allocated_budget,
  budget_code = excluded.budget_code,
  planned_budget = excluded.planned_budget,
  format = excluded.format,
  max_in_person = excluded.max_in_person,
  cover_image_url = excluded.cover_image_url,
  discipline_id = excluded.discipline_id,
  institution_id = excluded.institution_id,
  event_type_id = excluded.event_type_id,
  is_sample = true;

insert into public.event_themes(event_id, title, sort_order)
select e.id, t.title, t.sort_order
from public.events e
join (
  values
    ('icnas-2021','Sécurité et vie privée',1),
    ('icnas-2021','Internet du futur et objets connectés',2),
    ('icnas-2021','Analytique des données massives',3),
    ('icnas-2021','Intelligence artificielle pour la cybersécurité',4),
    ('acm-skyway-2023','Services de livraison par drones',1),
    ('acm-skyway-2023','Réseaux de skyways et contraintes environnementales',2),
    ('cybersecurite-2025','Attaques assistées par intelligence artificielle',1),
    ('cybersecurite-2025','Chaînes d''approvisionnement et indice mondial de cybersécurité',2),
    ('cybersecurite-2025','Stratégies nationales et expérience KISA',3),
    ('icfmd-2025','Nanomatériaux et nanotechnologies',1),
    ('icfmd-2025','Matériaux intelligents et réactifs',2),
    ('icfmd-2025','Biomatériaux, biophotonique et biotechnologie',3),
    ('icfmd-2025','Stockage et conversion d''énergie',4),
    ('icfmd-2025','Matériaux magnétiques, céramiques, polymères et composites',5),
    ('icfmd-2025','Environnement, thermique et fabrication additive',6),
    ('innovation-annaba-2026','Prototypes et projets étudiants',1),
    ('innovation-annaba-2026','Visite de l''exposition',2),
    ('microbiologie-innovations-2026','Valorisation des ressources naturelles et molécules bioactives',1),
    ('microbiologie-innovations-2026','Écotoxicologie et microbiologie des xénobiotiques',2),
    ('microbiologie-innovations-2026','Interactions microbiennes et biofilms',3),
    ('microbiologie-innovations-2026','Biotechnologies microbiennes',4),
    ('icnas-2027-proposition','Réseaux, IoT et sécurité',1),
    ('icnas-2027-proposition','Systèmes intelligents',2),
    ('icfmd-2027-proposition','Matériaux pour l''énergie et l''environnement',1),
    ('microbiologie-2027-proposition','Substances naturelles et bioactives',1),
    ('cybersecurite-2027-proposition','Contre-mesures et résilience numérique',1),
    ('cca-2027-proposition','Cybersécurité appliquée',1),
    ('innovation-annaba-2027-proposition','Prototypage étudiant',1),
    ('ecole-reseaux-securite-2027','Protocoles, IoT et vie privée',1),
    ('journee-doctorale-ubma-2027','Recherches doctorales pluridisciplinaires',1),
    ('workshop-iot-2027','Du résultat de recherche au démonstrateur',1),
    ('table-ronde-ethique-ia-2027','Éthique, données et intelligence artificielle',1),
    ('colloque-port-annaba-2027','Logistique portuaire et économie du littoral',1),
    ('journee-droit-numerique-2027','Droit du numérique et données personnelles',1)
) as t(slug, title, sort_order) on t.slug = e.slug
where e.is_sample
  and not exists (
    select 1 from public.event_themes x
    where x.event_id = e.id and x.title = t.title
  );

insert into public.event_media(event_id, media_url, alt_text, credit, sort_order)
select e.id, m.media_url, m.alt_text, m.credit, m.sort_order
from public.events e
join (
  values
    ('icnas-2021','/media/icnas-2021.jpg','Affiche de la 5e ICNAS, 27-28 octobre 2021, Annaba','Affiche LRS / IEEE Algeria Section',1),
    ('acm-skyway-2023','/media/acm-skyway-2023.jpg','Affiche ACM Distinguished Speaker, Pr. Athman Bouguettaya, 6 juillet 2023','Affiche UBMA / ACM',1),
    ('cybersecurite-2025','/media/cyber-2025.jpg','Affiche du séminaire cybersécurité du 29 mai 2025 avec le Pr. Seung Jaemo','Affiche UBMA',1),
    ('icfmd-2025','/media/icfmd-2025.jpg','Affiche ICFMD 2025, Faculté des Sciences, 18-20 octobre 2025','Affiche Faculté des Sciences',1),
    ('innovation-annaba-2026','/media/innovation-2026.jpg','Visite de l''exposition des projets innovants, 24 mai 2026','Photographie de la journée',1),
    ('microbiologie-innovations-2026','/media/microbio-2026.jpg','Affiche du séminaire des 25-26 novembre 2026 : présidents et thèmes','Affiche LMBM',1),
    ('icnas-2027-proposition','/media/icnas-2021.jpg','Rappel visuel de l''édition ICNAS 2021','Affiche historique',1),
    ('icfmd-2027-proposition','/media/icfmd-2025.jpg','Rappel visuel d''ICFMD 2025','Affiche historique',1),
    ('microbiologie-2027-proposition','/media/microbio-2026.jpg','Rappel visuel du séminaire 2026','Affiche historique',1),
    ('cybersecurite-2027-proposition','/media/cyber-2025.jpg','Rappel visuel du séminaire 2025','Affiche historique',1),
    ('cca-2027-proposition','/media/cyber-2025.jpg','Visuel cybersécurité du campus','Affiche UBMA',1),
    ('innovation-annaba-2027-proposition','/media/innovation-2026.jpg','Exposition de prototypes sur le campus','Photographie 2026',1),
    ('ecole-reseaux-securite-2027','/media/icnas-2021.jpg','Thèmes réseaux et systèmes du LRS','Affiche ICNAS',1),
    ('journee-doctorale-ubma-2027','/media/ubma-campus.jpg','Entrée de l''Université Badji Mokhtar – Annaba','Université Badji Mokhtar – Annaba',1),
    ('workshop-iot-2027','/media/innovation-2026.jpg','Prototypes présentés à Annaba','Photographie 2026',1),
    ('table-ronde-ethique-ia-2027','/media/ubma-campus.jpg','Campus de l''Université Badji Mokhtar – Annaba','Université Badji Mokhtar – Annaba',1),
    ('colloque-port-annaba-2027','/media/ubma-campus.jpg','Université Badji Mokhtar – Annaba','Université Badji Mokhtar – Annaba',1),
    ('journee-droit-numerique-2027','/media/ubma-campus.jpg','Université Badji Mokhtar – Annaba','Université Badji Mokhtar – Annaba',1)
) as m(slug, media_url, alt_text, credit, sort_order) on m.slug = e.slug
where e.is_sample
  and not exists (
    select 1 from public.event_media x
    where x.event_id = e.id and x.media_url = m.media_url
  );

insert into public.event_people(event_id, full_name, role_fr, affiliation, sort_order)
select e.id, p.full_name, p.role_fr, p.affiliation, p.sort_order
from public.events e
join (
  values
    ('icnas-2021','Pr. Mohamed Manaa','Président d''honneur','Recteur de l''Université Badji Mokhtar – Annaba',1),
    ('icnas-2021','Pr. Nassira Ghoualmi-Zine','Présidente de la conférence','Directrice du Laboratoire Réseaux et Systèmes',2),
    ('acm-skyway-2023','Pr. Athman Bouguettaya','Conférencier distingué ACM','Université de Sydney, ancien directeur de l''École d''informatique',1),
    ('cybersecurite-2025','Pr. Seung Jaemo','Conférencier','Korea University, Centre de recherche sur l''innovation numérique',1),
    ('cybersecurite-2025','Rabah Rahal','Modérateur','Spécialiste en cybersécurité',2),
    ('cybersecurite-2025','Pr. Nassira Ghoualmi-Zine','Organisation','Laboratoire Réseaux et Systèmes, UBMA',3),
    ('cybersecurite-2025','Lee Boon Soo','Délégation invitée','SoluTek, République de Corée',4),
    ('cybersecurite-2025','Sojeong Youn','Délégation invitée','KOICA',5),
    ('cybersecurite-2025','Pr. Hamouda Boutaghane','Accueil de la délégation','Vice-recteur chargé des études supérieures',6),
    ('icfmd-2025','Pr. Salima Labidi','Organisation et annonce scientifique','Faculté des Sciences, UBMA',1),
    ('microbiologie-innovations-2026','Pr. Mohamed Manaa','Président d''honneur','Recteur de l''Université Badji Mokhtar – Annaba',1),
    ('microbiologie-innovations-2026','Pr. Abdelhak Djebabla','Président d''honneur','Doyen de la Faculté des Sciences',2),
    ('microbiologie-innovations-2026','Pr. Houneida Benbouzid-Haddad','Présidente du séminaire','Laboratoire de Microbiologie et Biologie Moléculaire',3),
    ('microbiologie-innovations-2026','Dr. Houda Bouraoui','Présidente du comité d''organisation','Faculté des Sciences, UBMA',4),
    ('microbiologie-innovations-2026','Dr. Chahrazed Benzaid','Présidente du comité scientifique','Faculté des Sciences, UBMA',5)
) as p(slug, full_name, role_fr, affiliation, sort_order) on p.slug = e.slug
where e.is_sample
  and not exists (
    select 1 from public.event_people x
    where x.event_id = e.id and x.full_name = p.full_name and x.role_fr = p.role_fr
  );

insert into private.committee_members(
  event_id, full_name, email, role, is_external, affiliation_text, accepted_at
)
select e.id, c.full_name, c.email, 'chair', c.is_external, c.affiliation, e.starts_at
from public.events e
join (
  values
    ('icnas-2021','Pr. Nassira Ghoualmi-Zine','nassira.ghoualmi.sample@demo.ubma.test',false,'Laboratoire Réseaux et Systèmes'),
    ('acm-skyway-2023','Pr. Athman Bouguettaya','athman.bouguettaya.sample@demo.ubma.test',true,'Université de Sydney'),
    ('cybersecurite-2025','Pr. Seung Jaemo','seung.jaemo.sample@demo.ubma.test',true,'Korea University'),
    ('icfmd-2025','Pr. Salima Labidi','salima.labidi.sample@demo.ubma.test',false,'Faculté des Sciences, UBMA'),
    ('microbiologie-innovations-2026','Pr. Houneida Benbouzid-Haddad','houneida.benbouzid.sample@demo.ubma.test',false,'LMBM, UBMA')
) as c(slug, full_name, email, is_external, affiliation) on c.slug = e.slug
where e.is_sample
  and not exists (
    select 1 from private.committee_members x
    where x.event_id = e.id and lower(x.email) = lower(c.email)
  );

insert into private.event_validations(
  event_id, level, decision, opinion, reason, allocated_amount, allocated_resources, budget_code, validator_person_id, created_at
)
select e.id, 'N2', 'approved', 'Avis favorable', 'Dossier conforme', e.allocated_budget, 'Moyens universitaires', e.budget_code,
       n2.id, e.created_at + interval '2 days'
from public.events e
cross join lateral (
  select p.id
  from private.persons p
  join private.person_roles pr on pr.person_id = p.id
  where pr.role = 'N2'
  order by p.created_at
  limit 1
) n2
where e.is_sample
  and not exists (
    select 1 from private.event_validations v
    where v.event_id = e.id and v.level = 'N2' and v.decision = 'approved'
  );

insert into private.event_validations(
  event_id, level, decision, opinion, reason, allocated_amount, allocated_resources, budget_code, validator_person_id, created_at
)
select e.id, 'N3', 'approved', 'Avis favorable', 'Validation finale', e.allocated_budget, 'Ressources rectorales', e.budget_code,
       n3.id, e.created_at + interval '4 days'
from public.events e
join public.event_types et on et.id = e.event_type_id
cross join lateral (
  select p.id
  from private.persons p
  join private.person_roles pr on pr.person_id = p.id
  where pr.role = 'N3'
  order by p.created_at
  limit 1
) n3
where e.is_sample
  and et.scope_fr in ('Internationale', 'Nationale', 'Nationale ou internationale')
  and not exists (
    select 1 from private.event_validations v
    where v.event_id = e.id and v.level = 'N3' and v.decision = 'approved'
  );

do $$ begin
  raise notice 'verification: sample events %, themes %, media %, people %',
    (select count(*) from public.events where is_sample),
    (select count(*) from public.event_themes t join public.events e on e.id = t.event_id where e.is_sample),
    (select count(*) from public.event_media m join public.events e on e.id = m.event_id where e.is_sample),
    (select count(*) from public.event_people p join public.events e on e.id = p.event_id where e.is_sample);
end $$;

notify pgrst, 'reload schema';
commit;
