begin;
-- Allow any owned invoice within the active shift; keep prior closed cash reconciliations intact.
create or replace function public.kashier_correct_owned_sale(
 p_store text,p_phones text[],p_sale text,p_operation text,p_actor uuid,p_actor_name text,
 p_revision integer,p_items jsonb,p_total numeric,p_discount jsonb,p_reason text,p_expected jsonb
) returns jsonb language plpgsql security invoker set search_path=public as $$
declare
 old_sale public.kashier_pos_sales%rowtype;
 new_sale public.kashier_pos_sales%rowtype;
 prior public.kashier_sale_events%rowtype;
 original_gross numeric;
 original_discounts numeric;
 use_raw boolean;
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
 if not found or old_sale.staff_id is distinct from p_actor or old_sale.partners_total>0 or old_sale.sale_revision<>p_revision then raise exception 'correction_sale_changed' using errcode='22023';end if;
 if p_actor is null and (old_sale.created_at at time zone 'Asia/Baghdad')::date<>(now() at time zone 'Asia/Baghdad')::date then raise exception 'correction_shift_closed' using errcode='22023';end if;
 if p_actor is not null then
  perform 1 from public.kashier_shifts sh where sh.merchant_phone=p_store and sh.staff_id=p_actor and sh.closed_at is null and sh.opened_at<=old_sale.created_at for update;
  if not found then raise exception 'correction_shift_closed' using errcode='22023';end if;
 end if;
 if exists(select 1 from public.kashier_returns r where r.merchant_phone=p_store and r.cancelled_at is null and (r.sale_id=p_sale or (r.sale_id is null and r.created_at>=old_sale.created_at and exists(select 1 from jsonb_array_elements(old_sale.items) l where l->>'productId'=r.product_id)))) then raise exception 'correction_standalone_return' using errcode='22023';end if;
 select coalesce(sum(public.kashier_sale_line_gross(l)),0),coalesce(sum(coalesce((l->>'discountAmount')::numeric,0)),0) into original_gross,original_discounts from jsonb_array_elements(old_sale.items) l;
 use_raw:=old_sale.total=original_gross-original_discounts and (not old_sale.stock_committed or old_sale.total<>public.kashier_sale_lines_rounded_total(old_sale.items)-original_discounts);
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
 if p_total<total_cost or discounts<0 or discounts>gross or p_total<>greatest(0,(case when use_raw then gross else public.kashier_sale_lines_rounded_total(p_items) end)-discounts) then raise exception 'correction_total_mismatch' using errcode='22023';end if;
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
commit;
