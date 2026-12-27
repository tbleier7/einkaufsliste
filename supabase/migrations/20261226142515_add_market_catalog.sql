-- Each Auth account belongs to at most one explicitly provisioned catalog.
create table public.market_catalog_members (
  user_id uuid primary key references auth.users(id) on delete cascade,
  catalog_id uuid not null
);

alter table public.market_catalog_members enable row level security;
revoke all on public.market_catalog_members from public, anon, authenticated;
grant select on public.market_catalog_members to authenticated;

create policy market_catalog_read_own_membership
  on public.market_catalog_members for select to authenticated
  using (user_id = (select auth.uid()));

create function public.current_market_catalog_id()
returns uuid
language sql stable security invoker
set search_path = ''
as $$
  select catalog_id from public.market_catalog_members
  where user_id = (select auth.uid());
$$;

create function public.valid_market_categories(categories jsonb)
returns boolean
language plpgsql immutable strict security invoker
set search_path = ''
as $$
declare
  category jsonb;
  ids text[] := '{}';
begin
  if jsonb_typeof(categories) <> 'array' then
    return false;
  end if;
  for category in select value from jsonb_array_elements(categories) loop
    if jsonb_typeof(category) <> 'object'
      or jsonb_typeof(category -> 'id') is distinct from 'string'
      or (category ->> 'id') !~ '^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$'
      or (category ->> 'id') = any(ids)
      or jsonb_typeof(category -> 'name') is distinct from 'string'
      or (category ->> 'name') !~ '[^[:space:]]'
      or jsonb_typeof(category -> 'description') is distinct from 'string'
      or jsonb_typeof(category -> 'examples') is distinct from 'string'
    then
      return false;
    end if;
    ids := array_append(ids, category ->> 'id');
  end loop;
  return true;
end;
$$;

create table public.market_catalog_markets (
  id uuid primary key default gen_random_uuid(),
  catalog_id uuid not null default public.current_market_catalog_id(),
  name text not null check (name ~ '[^[:space:]]'),
  categories jsonb not null default '[]' check (public.valid_market_categories(categories)),
  revision bigint not null default 0
);

create index market_catalog_markets_catalog_id_idx
  on public.market_catalog_markets(catalog_id);

alter table public.market_catalog_markets enable row level security;
revoke all on public.market_catalog_markets from public, anon, authenticated;
grant select, delete on public.market_catalog_markets to authenticated;
grant insert (name), update (name, categories) on public.market_catalog_markets to authenticated;

create policy market_catalog_manage_own_markets
  on public.market_catalog_markets for all to authenticated
  using (catalog_id = (select public.current_market_catalog_id()))
  with check (catalog_id = (select public.current_market_catalog_id()));

create function public.advance_market_catalog_revision()
returns trigger
language plpgsql security invoker
set search_path = ''
as $$
begin
  new.revision := old.revision + 1;
  return new;
end;
$$;

create trigger market_catalog_advance_revision
  before update on public.market_catalog_markets
  for each row execute function public.advance_market_catalog_revision();

revoke all on function public.current_market_catalog_id(),
  public.valid_market_categories(jsonb), public.advance_market_catalog_revision()
  from public, anon, authenticated;
grant execute on function public.current_market_catalog_id(),
  public.valid_market_categories(jsonb) to authenticated;
