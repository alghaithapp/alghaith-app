begin;
-- Legacy sales used a separate stock decrement, so stock_committed=false is not a failed sale indicator.
create or replace function public.kashier_invoice_return_quote(p_store text,p_actor uuid,p_sale text,p_product text,p_qty integer)
returns jsonb language plpgsql security invoker set search_path=public as $$
declare
 s public.kashier_pos_sales%rowtype;
 sold integer; returned integer; paid numeric; costs numeric; gross_price numeric; is_weight boolean;
 refund numeric; return_cost numeric; net_total numeric; current_revision integer; prior_paid numeric; prior_cost numeric;
begin
 if p_qty is null or p_qty<1 then raise exception 'invoice_return_quantity' using errcode='22023'; end if;
 select * into s from public.kashier_pos_sales x where x.merchant_phone=p_store and x.id=p_sale;
 if not found or (p_actor is not null and s.staff_id is distinct from p_actor) then raise exception 'invoice_return_sale' using errcode='22023'; end if;
 if coalesce(s.partners_total,0)>0 or exists(select 1 from jsonb_array_elements(s.items) l where l->>'partnerId' is not null) then raise exception 'invoice_return_unavailable' using errcode='22023'; end if;
 if p_actor is not null and not exists(select 1 from public.kashier_shifts sh where sh.merchant_phone=p_store and sh.staff_id=p_actor and sh.closed_at is null) then raise exception 'invoice_return_shift' using errcode='22023'; end if;
 -- Unlinked historical refunds cannot be assigned to an arbitrary invoice by guessing.
 if exists(select 1 from public.kashier_returns r where r.merchant_phone=p_store and r.product_id=p_product and r.sale_id is null and r.cancelled_at is null and r.created_at>=s.created_at) then raise exception 'invoice_return_legacy_review' using errcode='22023'; end if;
 with raw as (
  select l,ord, greatest(0,public.kashier_sale_line_gross(l)-coalesce((l->>'discountAmount')::numeric,0)) as net
  from jsonb_array_elements(s.items) with ordinality as t(l,ord)
 ), sums as (select *,sum(net) over(order by ord) cumulative,sum(net) over() invoice_net from raw), allocated as (
  select *,case when invoice_net>0 then round(s.total*cumulative/invoice_net)-round(s.total*(cumulative-net)/invoice_net) else 0 end paid_part from sums
 ) select sum((l->>'qty')::integer)::integer,sum(paid_part),
  case when count(*)=count(l->>'costTotal') then sum((l->>'costTotal')::numeric) else null end,
  sum((l->>'qty')::numeric*(l->>'unitPrice')::numeric)/nullif(sum((l->>'qty')::numeric),0),
  bool_or(coalesce((l->>'weighed')::boolean,false)),max(invoice_net)
 into sold,paid,costs,gross_price,is_weight,net_total from allocated where l->>'productId'=p_product;
 if sold is null or sold<1 or (net_total=0 and s.total<>0) then raise exception 'invoice_return_product' using errcode='22023';end if;
 select coalesce(sum(r.qty),0)::integer,coalesce(sum(r.amount),0),coalesce(sum(r.cost_total),0) into returned,prior_paid,prior_cost from public.kashier_returns r where r.merchant_phone=p_store and r.sale_id=p_sale and r.product_id=p_product and r.cancelled_at is null;
 if p_qty>sold-returned then raise exception 'invoice_return_excess' using errcode='22023';end if;
 refund:=round(paid*(returned+p_qty)/sold)-prior_paid;
 if refund<0 then raise exception 'invoice_return_legacy_review' using errcode='22023';end if;
 if costs is not null then return_cost:=round(costs*(returned+p_qty)/sold)-prior_cost;end if;
 current_revision:=coalesce(s.sale_revision,0);
 return jsonb_build_object('saleId',s.id,'productId',p_product,'quantity',p_qty,'soldQuantity',sold,'returnedQuantity',returned,'remainingQuantity',sold-returned,'unitPrice',gross_price,'amount',refund,'costTotal',return_cost,'revision',current_revision,'weighed',is_weight,'originalPayment',s.payment_method);
end;$$;

commit;
