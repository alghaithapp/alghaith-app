-- Apply exact quantity wholesale extensions and retain ordinary commercial rounding.
begin;
create or replace function public.kashier_sale_line_gross(line jsonb)
returns numeric language sql immutable set search_path=public as $$
 select case
 when coalesce((line->>'weighed')::boolean,false) then round((line->>'qty')::numeric*(line->>'unitPrice')::numeric/1000)
 when coalesce((line#>>'{quantityPricing,applied}')::boolean,false) then round((line->>'qty')::numeric*(line#>>'{quantityPricing,packPrice}')::numeric/(line#>>'{quantityPricing,packQuantity}')::numeric)
 when jsonb_typeof(line->'quantityPricing')='object' then round((line->>'qty')::numeric*(line->>'unitPrice')::numeric)
 else (line->>'qty')::numeric*(line->>'unitPrice')::numeric end
$$;
create or replace function public.kashier_sale_lines_rounded_total(items jsonb)
returns numeric language sql immutable set search_path=public as $$
 with amounts as (
 select coalesce(sum(public.kashier_sale_line_gross(l)) filter(where jsonb_typeof(l->'quantityPricing')='object'),0) exact_amount,
 coalesce(sum(public.kashier_sale_line_gross(l)) filter(where jsonb_typeof(l->'quantityPricing') is distinct from 'object'),0) standard_amount
 from jsonb_array_elements(items) l
 )
 select exact_amount+case when standard_amount>0 then greatest(250,round(standard_amount/250)*250) else 0 end from amounts
$$;
create or replace function public.kashier_apply_owned_sale(
 p_store text,p_phones text[],p_row jsonb,p_expected jsonb
) returns jsonb language plpgsql security invoker set search_path=public as $$
declare
 existing public.kashier_pos_sales%rowtype;
 saved public.kashier_pos_sales%rowtype;
 product public.merchant_products%rowtype;
 line jsonb;
 group_row record;
 gross numeric:=0;
 total_cost numeric:=0;
 discount numeric:=0;
 line_gross numeric;
 line_discount numeric;
 line_cost numeric;
 sale_id_arg text:=p_row->>'id';
 pricing_config jsonb;
 quantity_rule jsonb;
 line_rule jsonb;
 price_entry jsonb;
 current_cost numeric;
 old_qty numeric;
 checked_cost numeric;
 actor_id uuid:=nullif(p_row->>'staff_id','')::uuid;
 total numeric:=(p_row->>'total')::numeric;
 manual jsonb:=p_row->'manual_discount';
begin
 if sale_id_arg is null or length(sale_id_arg)<8 or length(sale_id_arg)>64 or jsonb_typeof(p_row->'items')<>'array' or jsonb_array_length(p_row->'items') not between 1 and 200 then raise exception 'sale_invalid' using errcode='22023';end if;
 perform pg_advisory_xact_lock(hashtextextended(p_store||':sale:'||sale_id_arg,0));
 perform pg_advisory_xact_lock(hashtextextended(p_store||':cashier:'||coalesce(actor_id::text,'manager'),0));
 select * into existing from public.kashier_pos_sales s where s.id=sale_id_arg and s.merchant_phone=p_store;
 if found then
  if existing.staff_id is distinct from actor_id then raise exception 'sale_id_conflict' using errcode='22023';end if;
  return jsonb_build_object('sale',to_jsonb(existing),'duplicate',true);
 end if;
 if actor_id is not null then
  perform 1 from public.kashier_shifts sh where sh.merchant_phone=p_store and sh.staff_id=actor_id and sh.closed_at is null for update;
  if not found then raise exception 'sale_shift_closed' using errcode='22023';end if;
 end if;
 for line in select value from jsonb_array_elements(p_row->'items') loop
  if line->>'partnerId' is not null or (line->>'qty')::integer<1 or (line->>'unitPrice')::numeric<0 then raise exception 'sale_invalid_line' using errcode='22023';end if;
  line_gross:=public.kashier_sale_line_gross(line);
  line_discount:=coalesce((line->>'discountAmount')::numeric,0);
  if line_discount<0 or line_discount>line_gross then raise exception 'sale_invalid_discount' using errcode='22023';end if;
  if manual is not null and jsonb_typeof(manual)='object' then
   line_cost:=(line->>'costTotal')::numeric;
   if line_cost is null or line_cost<0 or line_gross-line_discount<line_cost then raise exception 'sale_below_cost' using errcode='22023';end if;
   total_cost:=total_cost+line_cost;
  elsif line_discount<>0 then raise exception 'sale_invalid_discount' using errcode='22023';end if;
  gross:=gross+line_gross;discount:=discount+line_discount;
 end loop;
 if manual is not null and jsonb_typeof(manual)='object' then
  if discount<=0 or discount<>(manual->>'amount')::numeric or total<total_cost or total<>(manual->>'baseTotal')::numeric-discount or (manual->>'baseTotal')::numeric not in (gross,public.kashier_sale_lines_rounded_total(p_row->'items')) then raise exception 'sale_below_cost' using errcode='22023';end if;
 elsif total not in (gross,public.kashier_sale_lines_rounded_total(p_row->'items')) then raise exception 'sale_total_mismatch' using errcode='22023';end if;
 if total<0 then raise exception 'sale_total_mismatch' using errcode='22023';end if;
 select pos_config into pricing_config from public.merchant_profiles where phone=p_store for update;
 for group_row in select l->>'productId' as product_id,sum((l->>'qty')::integer)::integer as qty from jsonb_array_elements(p_row->'items') l group by l->>'productId' order by l->>'productId' loop
  select * into product from public.merchant_products m where m.id=group_row.product_id and m.phone=any(p_phones) for update;
  if not found or product.stock_quantity is distinct from (p_expected #>> array[group_row.product_id,'stock'])::integer or product.price is distinct from (p_expected #>> array[group_row.product_id,'price'])::integer then raise exception 'sale_stock_or_price_changed' using errcode='22023';end if;
  quantity_rule:=pricing_config #> array['quantityWholesale',group_row.product_id];
  for line in select value from jsonb_array_elements(p_row->'items') where value->>'productId'=group_row.product_id loop
   line_rule:=line->'quantityPricing';
   if jsonb_typeof(quantity_rule)='object' and not coalesce((line->>'weighed')::boolean,false) then
    if jsonb_typeof(line_rule) is distinct from 'object' or (line_rule-'applied') is distinct from quantity_rule or group_row.qty<>(line->>'qty')::integer or coalesce((line_rule->>'applied')::boolean,false) is distinct from (group_row.qty>=(quantity_rule->>'minQuantity')::integer) then raise exception 'sale_quantity_price_changed' using errcode='22023';end if;
    if (line_rule->>'applied')::boolean then
      if abs((line->>'unitPrice')::numeric-(quantity_rule->>'packPrice')::numeric/(quantity_rule->>'packQuantity')::numeric)>0.000001 then raise exception 'sale_quantity_price_changed' using errcode='22023';end if;
    elsif (line->>'unitPrice')::numeric<>product.price then raise exception 'sale_quantity_price_changed' using errcode='22023';end if;
   elsif jsonb_typeof(line_rule)='object' then raise exception 'sale_quantity_price_changed' using errcode='22023';
   end if;
  end loop;
  if jsonb_typeof(manual)='object' then
   price_entry:=pricing_config #> array['pricing','byProduct',group_row.product_id];
   current_cost:=coalesce((price_entry->>'cost')::numeric,product.cost_price);
   old_qty:=case when jsonb_typeof(price_entry->'next')='object' then least(group_row.qty,greatest(0,coalesce(product.stock_quantity,0)-(price_entry#>>'{next,switchAtQty}')::numeric)) else group_row.qty end;
   for line in select value from jsonb_array_elements(p_row->'items') where value->>'productId'=group_row.product_id loop
    checked_cost:=ceil((current_cost*old_qty+coalesce((price_entry#>>'{next,cost}')::numeric,current_cost)*(group_row.qty-old_qty))/case when coalesce((line->>'weighed')::boolean,false) then 1000 else 1 end);
    if current_cost is null or checked_cost is null or (line->>'costTotal')::numeric<checked_cost then raise exception 'sale_below_cost' using errcode='22023';end if;
   end loop;
  end if;
  if product.stock_quantity is not null then
   if product.stock_quantity<group_row.qty then raise exception 'sale_insufficient_stock' using errcode='22023';end if;
   update public.merchant_products m set stock_quantity=product.stock_quantity-group_row.qty,is_available=case when product.stock_quantity=group_row.qty then false else product.is_available end,updated_at=clock_timestamp() where m.id=product.id;
  end if;
 end loop;
 insert into public.kashier_pos_sales(id,merchant_phone,staff_id,cashier_name,department,total,payment_method,items,created_at,store_total,partners_total,stock_committed,sale_revision,manual_discount)
 values(sale_id_arg,p_store,actor_id,p_row->>'cashier_name','both',total,p_row->>'payment_method',p_row->'items',(p_row->>'created_at')::timestamptz,total,0,true,0,manual) returning * into saved;
 if manual is not null and jsonb_typeof(manual)='object' then
  perform pg_advisory_xact_lock(hashtextextended(p_store||':sale-event',0));
  insert into public.kashier_sale_events(merchant_phone,id,sale_id,event_type,staff_id,cashier_name,reason,before_data,after_data,amount_delta,created_at)
  values(p_store,'discount:'||sale_id_arg,sale_id_arg,'discount',actor_id,saved.cashier_name,manual->>'reason',jsonb_build_object('total',manual->'baseTotal'),to_jsonb(saved),-discount,clock_timestamp());
 end if;
 return jsonb_build_object('sale',to_jsonb(saved),'duplicate',false);
end;$$;

create or replace function public.kashier_correct_owned_sale(
 p_store text,p_phones text[],p_sale text,p_operation text,p_actor uuid,p_actor_name text,
 p_revision integer,p_items jsonb,p_total numeric,p_discount jsonb,p_reason text,p_expected jsonb
) returns jsonb language plpgsql security invoker set search_path=public as $$
declare
 old_sale public.kashier_pos_sales%rowtype;
 new_sale public.kashier_pos_sales%rowtype;
 prior public.kashier_sale_events%rowtype;
 latest text;
 product public.merchant_products%rowtype;
 grp record;
 gross numeric:=0;
 discounts numeric:=0;
 line jsonb;
 next_stock integer;
 total_cost numeric:=0;
 line_gross numeric;
begin
 if p_operation is null or length(p_operation) not between 8 and 80 or length(btrim(coalesce(p_reason,''))) not between 1 and 300 or jsonb_typeof(p_items)<>'array' or jsonb_array_length(p_items)>200 or p_total<0 then raise exception 'correction_invalid' using errcode='22023';end if;
 perform pg_advisory_xact_lock(hashtextextended(p_store||':correction:'||p_operation,0));
 perform pg_advisory_xact_lock(hashtextextended(p_store||':cashier:'||coalesce(p_actor::text,'manager'),0));
 select * into prior from public.kashier_sale_events e where e.merchant_phone=p_store and e.id=p_operation;
 if found then
  if prior.sale_id<>p_sale or prior.staff_id is distinct from p_actor or prior.event_type<>'correction' then raise exception 'correction_id_conflict' using errcode='22023';end if;
  return jsonb_build_object('sale',prior.after_data,'event',to_jsonb(prior),'duplicate',true);
 end if;
 select * into old_sale from public.kashier_pos_sales s where s.id=p_sale and s.merchant_phone=p_store for update;
 if not found or old_sale.staff_id is distinct from p_actor or old_sale.stock_committed is not true or old_sale.partners_total>0 or old_sale.sale_revision<>p_revision then raise exception 'correction_sale_changed' using errcode='22023';end if;
 select s.id into latest from public.kashier_pos_sales s where s.merchant_phone=p_store and s.staff_id is not distinct from p_actor order by s.created_at desc,s.id desc limit 1;
 if latest<>p_sale or (old_sale.created_at at time zone 'Asia/Baghdad')::date<>(now() at time zone 'Asia/Baghdad')::date then raise exception 'correction_not_latest' using errcode='22023';end if;
 if p_actor is not null then
  perform 1 from public.kashier_shifts sh where sh.merchant_phone=p_store and sh.staff_id=p_actor and sh.closed_at is null and sh.opened_at<=old_sale.created_at for update;
  if not found then raise exception 'correction_shift_closed' using errcode='22023';end if;
 end if;
 if exists(select 1 from public.kashier_returns r where r.merchant_phone=p_store and r.staff_id is not distinct from p_actor::text and r.created_at>old_sale.created_at) then raise exception 'correction_standalone_return' using errcode='22023';end if;
 for line in select value from jsonb_array_elements(p_items) loop
  if line->>'partnerId' is not null or (line->>'qty')::integer<1 or (line->>'unitPrice')::numeric<0 then raise exception 'correction_invalid_line' using errcode='22023';end if;
  line_gross:=public.kashier_sale_line_gross(line);
  gross:=gross+line_gross;
  if jsonb_typeof(p_discount)='object' then
   if line->>'costTotal' is null or line_gross-coalesce((line->>'discountAmount')::numeric,0)<(line->>'costTotal')::numeric then raise exception 'sale_below_cost' using errcode='22023';end if;
   total_cost:=total_cost+(line->>'costTotal')::numeric;
  end if;
  discounts:=discounts+coalesce((line->>'discountAmount')::numeric,0);
 end loop;
 if p_total<total_cost or discounts<0 or discounts>gross or p_total<>greatest(0,(public.kashier_sale_lines_rounded_total(p_items))-discounts) then raise exception 'correction_total_mismatch' using errcode='22023';end if;
 for grp in with original as (select l->>'productId' id,sum((l->>'qty')::integer)::integer qty from jsonb_array_elements(old_sale.items) l group by l->>'productId'), desired as (select l->>'productId' id,sum((l->>'qty')::integer)::integer qty from jsonb_array_elements(p_items) l group by l->>'productId')
  select coalesce(original.id,desired.id) product_id,coalesce(original.qty,0)-coalesce(desired.qty,0) delta from original full join desired using(id) where coalesce(original.qty,0)<>coalesce(desired.qty,0) order by 1 loop
  select * into product from public.merchant_products m where m.id=grp.product_id and m.phone=any(p_phones) for update;
  if not found or product.stock_quantity is distinct from (p_expected #>> array[grp.product_id,'stock'])::integer or product.price is distinct from (p_expected #>> array[grp.product_id,'price'])::integer then raise exception 'correction_stock_or_price_changed' using errcode='22023';end if;
  if product.stock_quantity is not null then
   next_stock:=product.stock_quantity+grp.delta;
   if next_stock<0 or next_stock>1000000 then raise exception 'correction_insufficient_stock' using errcode='22023';end if;
   update public.merchant_products m set stock_quantity=next_stock,is_available=case when next_stock=0 then false when product.stock_quantity=0 and grp.delta>0 then true else product.is_available end,updated_at=clock_timestamp() where m.id=product.id;
  end if;
 end loop;
 update public.kashier_pos_sales s set items=p_items,total=p_total,store_total=p_total,manual_discount=p_discount,sale_revision=s.sale_revision+1 where s.id=p_sale returning * into new_sale;
 perform pg_advisory_xact_lock(hashtextextended(p_store||':sale-event',0));
 insert into public.kashier_sale_events(merchant_phone,id,sale_id,event_type,staff_id,cashier_name,reason,before_data,after_data,amount_delta,created_at)
 values(p_store,p_operation,p_sale,'correction',p_actor,p_actor_name,btrim(p_reason),to_jsonb(old_sale),to_jsonb(new_sale),p_total-old_sale.total,clock_timestamp()) returning * into prior;
 return jsonb_build_object('sale',to_jsonb(new_sale),'event',to_jsonb(prior),'duplicate',false);
end;$$;
revoke all on function public.kashier_apply_owned_sale(text,text[],jsonb,jsonb) from public,anon,authenticated;
grant execute on function public.kashier_apply_owned_sale(text,text[],jsonb,jsonb) to service_role;
revoke all on function public.kashier_correct_owned_sale(text,text[],text,text,uuid,text,integer,jsonb,numeric,jsonb,text,jsonb) from public,anon,authenticated;
grant execute on function public.kashier_correct_owned_sale(text,text[],text,text,uuid,text,integer,jsonb,numeric,jsonb,text,jsonb) to service_role;

commit;
