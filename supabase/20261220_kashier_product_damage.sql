-- إتلاف بضاعة الماركت: حركة مخزون مستقلة مع تكلفة الشراء وسبب الإتلاف.
create table if not exists public.kashier_product_damage (
  merchant_phone text not null,
  id text not null,
  product_id text not null,
  product_name text not null,
  barcode text,
  qty integer not null check (qty > 0),
  weighed boolean not null default false,
  stock_before integer not null,
  stock_after integer not null check (stock_after >= 0),
  cost_total numeric(18, 0),
  reason text not null check (length(btrim(reason)) between 1 and 300),
  created_by_name text not null,
  created_at timestamptz not null default now(),
  primary key (merchant_phone, id),
  check (stock_before - stock_after = qty)
);

create index if not exists idx_kashier_damage_store_date
  on public.kashier_product_damage (merchant_phone, created_at desc);
alter table public.kashier_product_damage enable row level security;
grant select, insert on public.kashier_product_damage to service_role;

-- القيد وخصم المخزون في معاملة واحدة. معرّف العملية يمنع الخصم مرتين عند إعادة الطلب.
create or replace function public.kashier_record_product_damage(
  p_store text, p_phones text[], p_id text, p_product text,
  p_qty integer, p_reason text, p_actor text
) returns jsonb
language plpgsql security invoker set search_path = public as $$
declare
  item public.merchant_products%rowtype;
  entry public.kashier_product_damage%rowtype;
  config jsonb;
  pricing jsonb;
  weighed boolean;
  old_cost numeric;
  new_cost numeric;
  old_qty integer;
  loss numeric;
begin
  if p_qty is null or p_qty < 1 or p_qty > 1000000 or
     p_reason is null or length(btrim(p_reason)) not between 1 and 300 then
    raise exception 'invalid_damage' using errcode = '22023';
  end if;

  -- قفل الطلب ذاته حتى إن وصل أكثر من مرة في الوقت نفسه.
  perform pg_advisory_xact_lock(hashtextextended(p_store || ':' || p_id, 0));
  select * into entry from public.kashier_product_damage
    where merchant_phone = p_store and id = p_id;
  if found then
    if entry.product_id <> p_product or entry.qty <> p_qty or entry.reason <> btrim(p_reason) then
      raise exception 'damage_id_conflict' using errcode = '22023';
    end if;
    return to_jsonb(entry);
  end if;

  select * into item from public.merchant_products
    where id = p_product and phone = any(p_phones) for update;
  if not found then raise exception 'damage_product_missing' using errcode = 'P0002'; end if;
  if item.stock_quantity is null then raise exception 'damage_stock_untracked' using errcode = '22023'; end if;
  if item.stock_quantity < p_qty then raise exception 'damage_insufficient_stock' using errcode = '22023'; end if;

  select pos_config into config from public.merchant_profiles where phone = p_store;
  weighed := coalesce(config #>> array['scale','byProduct',p_product], '') ~ '^[0-9]{1,5}$'
    and coalesce(config #>> array['scale','byProduct',p_product], '') !~ '^0+$';
  pricing := config #> array['pricing','byProduct',p_product];
  if coalesce(pricing->>'cost', '') ~ '^[1-9][0-9]{0,12}$' then
    old_cost := (pricing->>'cost')::numeric;
    old_qty := p_qty;
    -- اتّبع ترتيب صرف المخزون الحالي: الأقدم ثم الدفعة الجديدة المؤجلة.
    if coalesce(pricing #>> '{next,cost}', '') ~ '^[1-9][0-9]{0,12}$' and
       coalesce(pricing #>> '{next,switchAtQty}', '') ~ '^[0-9]{1,9}$' then
      new_cost := (pricing #>> '{next,cost}')::numeric;
      old_qty := least(p_qty, greatest(0, item.stock_quantity - (pricing #>> '{next,switchAtQty}')::integer));
    end if;
    loss := round((old_qty * old_cost + (p_qty - old_qty) * coalesce(new_cost, old_cost)) / case when weighed then 1000 else 1 end);
  end if;

  update public.merchant_products set
    stock_quantity = item.stock_quantity - p_qty,
    is_available = case when item.stock_quantity = p_qty then false else item.is_available end,
    updated_at = clock_timestamp()
  where id = item.id;

  insert into public.kashier_product_damage (
    merchant_phone, id, product_id, product_name, barcode, qty, weighed,
    stock_before, stock_after, cost_total, reason, created_by_name
  ) values (
    p_store, p_id, item.id, item.name_ar, item.barcode, p_qty, weighed,
    item.stock_quantity, item.stock_quantity - p_qty, loss, btrim(p_reason), p_actor
  ) returning * into entry;
  return to_jsonb(entry);
end;
$$;

revoke all on function public.kashier_record_product_damage(text, text[], text, text, integer, text, text) from public, anon, authenticated;
grant execute on function public.kashier_record_product_damage(text, text[], text, text, integer, text, text) to service_role;
