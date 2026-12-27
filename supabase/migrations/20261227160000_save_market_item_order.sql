create function public.save_market_item_order(
  p_list_id uuid,
  p_market_id uuid,
  p_market_revision bigint,
  p_expected jsonb,
  p_order uuid[]
)
returns boolean
language plpgsql security invoker
set search_path = ''
set lock_timeout = '3s'
as $$
declare
  actual jsonb;
  item_count integer;
  updated_count integer;
begin
  if auth.uid() is null or not coalesce(public.is_list_member(p_list_id), false) then
    return false;
  end if;

  -- Keep the chosen category revision stable through the commit.
  perform 1 from public.market_catalog_markets
    where id = p_market_id and revision = p_market_revision
    for share;
  if not found then return false; end if;

  -- This short transaction also has to exclude inserts by older clients.
  -- Hold the write lock only for the snapshot check and the bulk UPDATE.
  lock table public.items in share row exclusive mode;

  select coalesce(jsonb_object_agg(i.id, jsonb_build_array(
    i.name, coalesce(i.quantity, 1), i.is_checked, i.default_order
  )), '{}'::jsonb), count(*)
  into actual, item_count
  from public.items i where i.list_id = p_list_id;

  if actual is distinct from p_expected
    or p_order is null
    or cardinality(p_order) <> item_count
    or (select count(distinct id) from unnest(p_order) as ids(id)
        where actual ? id::text) <> item_count
  then
    return false;
  end if;

  update public.items i set default_order = (sorted.position - 1)::integer
    from unnest(p_order) with ordinality as sorted(id, position)
    where i.list_id = p_list_id and i.id = sorted.id;
  get diagnostics updated_count = row_count;
  if updated_count <> item_count then
    raise exception 'Could not save complete market order';
  end if;
  return true;
end;
$$;

revoke all on function public.save_market_item_order(uuid, uuid, bigint, jsonb, uuid[])
  from public, anon, authenticated;
grant execute on function public.save_market_item_order(uuid, uuid, bigint, jsonb, uuid[])
  to authenticated;

create table public.market_sort_usage (
  user_id uuid primary key references auth.users(id) on delete cascade,
  usage_day date not null,
  request_count integer not null
);
alter table public.market_sort_usage enable row level security;
revoke all on public.market_sort_usage from public, anon, authenticated;

create function public.reserve_market_sort_request()
returns boolean
language plpgsql security definer
set search_path = ''
as $$
declare
  caller uuid := auth.uid();
  today date := (now() at time zone 'UTC')::date;
begin
  if caller is null or public.current_market_catalog_id() is null then
    return false;
  end if;

  perform pg_advisory_xact_lock(1736029461);
  if (select coalesce(sum(request_count), 0)
      from public.market_sort_usage where usage_day = today) >= 50 then
    return false;
  end if;

  insert into public.market_sort_usage as usage (user_id, usage_day, request_count)
  values (caller, today, 1)
  on conflict (user_id) do update
    set usage_day = today,
        request_count = case when usage.usage_day = today
          then usage.request_count + 1 else 1 end
    where usage.usage_day <> today or usage.request_count < 10;
  return found;
end;
$$;

revoke all on function public.reserve_market_sort_request() from public, anon, authenticated;
grant execute on function public.reserve_market_sort_request() to authenticated;
