-- 000_roles.test.sql : Verify private isolation, rpc_my_roles, and anon refusal
begin;
select plan(4);

-- 1. Authenticated user (directeur) cannot read private.persons directly
set local role authenticated;
select set_config('request.jwt.claims',
  '{"sub":"a0000000-0000-0000-0000-000000000001","role":"authenticated"}', true);

select throws_ok(
  $$ select * from private.persons $$,
  '42501',
  null,
  'authenticated user cannot select from private.persons'
);

-- 2. Authenticated user can call rpc_my_roles() and gets expected roles (A2 and N4)
select lives_ok(
  $$ select * from public.rpc_my_roles() $$,
  'authenticated user can call rpc_my_roles()'
);

select is(
  (select array_agg(role order by role) from public.rpc_my_roles()),
  array['A2', 'N4'],
  'directeur gets A2 and N4 roles from tables'
);

-- 3. Anon cannot execute rpc_my_roles()
reset role;
set local role anon;
select set_config('request.jwt.claims', '{"role":"anon"}', true);

select throws_ok(
  $$ select * from public.rpc_my_roles() $$,
  '42501',
  null,
  'anon is refused execute on rpc_my_roles()'
);

select * from finish();
rollback;
