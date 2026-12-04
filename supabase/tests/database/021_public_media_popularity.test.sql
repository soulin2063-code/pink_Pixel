begin;
select plan(4);

select has_column(
  'private',
  'persons',
  'avatar_url',
  'Private people profiles support HTTPS avatar URLs'
);
select has_column(
  'public',
  'events',
  'cover_image_url',
  'Events support HTTPS cover media'
);
select has_view(
  'public',
  'v_public_event_popularity',
  'Published events expose an aggregate popularity view'
);
select ok(
  has_table_privilege('anon', 'public.v_public_event_popularity', 'SELECT'),
  'Anonymous visitors can read aggregate popularity totals'
);

select * from finish();
rollback;
