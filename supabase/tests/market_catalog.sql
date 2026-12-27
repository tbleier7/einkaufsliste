-- Run with psql against a Supabase database after the migration.
-- All identities and rows are isolated and rolled back.
begin;

insert into auth.users (id, email) values
  ('dcfb4100-0000-4000-8000-000000000001', 'market-a@example.invalid'),
  ('dcfb4100-0000-4000-8000-000000000002', 'market-b@example.invalid'),
  ('dcfb4100-0000-4000-8000-000000000003', 'market-other@example.invalid'),
  ('dcfb4100-0000-4000-8000-000000000004', 'market-unassigned@example.invalid');

insert into public.market_catalog_members (user_id, catalog_id) values
  ('dcfb4100-0000-4000-8000-000000000001', 'dcfb4100-0000-4000-8000-000000000010'),
  ('dcfb4100-0000-4000-8000-000000000002', 'dcfb4100-0000-4000-8000-000000000010'),
  ('dcfb4100-0000-4000-8000-000000000003', 'dcfb4100-0000-4000-8000-000000000020');

set local role authenticated;
select set_config('request.jwt.claim.sub', 'dcfb4100-0000-4000-8000-000000000001', true);

insert into public.market_catalog_markets (name) values ('TEST Market A'), ('TEST Market B');
update public.market_catalog_markets
   set categories = '[
     {"id":"dcfb4100-0000-4000-8000-000000000011","name":"Obst","description":"","examples":"Apfel"},
     {"id":"dcfb4100-0000-4000-8000-000000000012","name":"Kühlregal","description":"Wurst","examples":"Salami"}
   ]'
 where name = 'TEST Market A' and revision = 0;

select set_config('request.jwt.claim.sub', 'dcfb4100-0000-4000-8000-000000000002', true);

do $$
declare
  market public.market_catalog_markets;
  affected integer;
begin
  select * into strict market from public.market_catalog_markets where name = 'TEST Market A';
  assert market.revision = 1 and market.categories -> 0 ->> 'name' = 'Obst';

  update public.market_catalog_markets
     set categories = jsonb_build_array(
       jsonb_set(market.categories -> 1, '{description}', '"Wurst und Käse"'),
       market.categories -> 0
     )
   where id = market.id and revision = market.revision;
  get diagnostics affected = row_count;
  assert affected = 1;

  update public.market_catalog_markets set name = 'Lost update'
   where id = market.id and revision = market.revision;
  get diagnostics affected = row_count;
  assert affected = 0;
  delete from public.market_catalog_markets
   where id = market.id and revision = market.revision;
  get diagnostics affected = row_count;
  assert affected = 0;

  begin
    update public.market_catalog_markets
       set categories = jsonb_build_array(market.categories -> 0, market.categories -> 0)
     where id = market.id;
    raise exception 'Duplicate category IDs accepted';
  exception when check_violation then null;
  end;

  begin
    update public.market_catalog_markets
       set catalog_id = 'dcfb4100-0000-4000-8000-000000000020'
     where id = market.id;
    raise exception 'Catalog ownership is writable';
  exception when insufficient_privilege then null;
  end;
end;
$$;

select set_config('request.jwt.claim.sub', 'dcfb4100-0000-4000-8000-000000000003', true);

do $$
declare
  affected integer;
begin
  assert (select count(*) from public.market_catalog_markets) = 0;
  assert (select count(*) from public.market_catalog_members) = 1;
  update public.market_catalog_markets set name = 'Unauthorized edit';
  get diagnostics affected = row_count;
  assert affected = 0;
  delete from public.market_catalog_markets;
  get diagnostics affected = row_count;
  assert affected = 0;
  insert into public.market_catalog_markets (name) values ('TEST Other catalog');
end;
$$;

select set_config('request.jwt.claim.sub', 'dcfb4100-0000-4000-8000-000000000004', true);

do $$
begin
  assert (select count(*) from public.market_catalog_markets) = 0;
  assert (select count(*) from public.market_catalog_members) = 0;
  begin
    insert into public.market_catalog_markets (name) values ('Unauthorized insert');
    raise exception 'Unassigned account created a market';
  exception when insufficient_privilege or not_null_violation then null;
  end;
  begin
    insert into public.market_catalog_members (user_id, catalog_id) values
      ('dcfb4100-0000-4000-8000-000000000004', 'dcfb4100-0000-4000-8000-000000000010');
    raise exception 'Account granted itself access';
  exception when insufficient_privilege then null;
  end;
end;
$$;

set local role anon;
do $$
begin
  begin
    perform id from public.market_catalog_markets;
    raise exception 'Anonymous read accepted';
  exception when insufficient_privilege then null;
  end;
end;
$$;

set local role authenticated;
select set_config('request.jwt.claim.sub', 'dcfb4100-0000-4000-8000-000000000001', true);

do $$
declare
  market public.market_catalog_markets;
begin
  select * into strict market from public.market_catalog_markets where name = 'TEST Market A';
  assert market.revision = 2;
  assert market.categories -> 0 ->> 'description' = 'Wurst und Käse';
  assert market.categories -> 1 ->> 'name' = 'Obst';
  delete from public.market_catalog_markets where id = market.id and revision = market.revision;
  assert (select array_agg(name) from public.market_catalog_markets) = array['TEST Market B'];
end;
$$;

rollback;
