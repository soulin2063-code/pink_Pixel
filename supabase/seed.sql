-- seed.sql : Applies complete deterministic demo dataset (institutions, 14 demo accounts,
-- Event 1 open for Steps 4-8 with 4 themes, 6 members, 12 papers, 30 registrations,
-- and Event 2 in draft for Steps 1-3). Password for all @demo.r6.test users: DemoR6!2026

select private.apply_demo_seed();
