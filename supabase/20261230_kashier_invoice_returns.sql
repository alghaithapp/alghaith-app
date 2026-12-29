begin;
-- Link each refund to a source invoice; preserve the historical return and cancellation rows.
alter table public.kashier_returns add column if not exists sale_id text,
  add column if not exists sale_revision integer,
  add column if not exists cost_total numeric;
alter table public.kashier_returns alter column unit_price type numeric(18,4);
create index if not exists idx_kashier_returns_sale on public.kashier_returns(merchant_phone,sale_id,product_id) where cancelled_at is null;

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
 if s.stock_committed is not true or coalesce(s.partners_total,0)>0 or exists(select 1 from jsonb_array_elements(s.items) l where l->>'partnerId' is not null) then raise exception 'invoice_return_unavailable' using errcode='22023'; end if;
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

create or replace function public.kashier_commit_invoice_return(p_store text,p_phones text[],p_actor uuid,p_actor_name text,p_id uuid,p_sale text,p_product text,p_qty integer,p_expected jsonb,p_note text)
returns jsonb language plpgsql security invoker set search_path=public as $$
declare
 r public.kashier_returns%rowtype; s public.kashier_pos_sales%rowtype; p public.merchant_products%rowtype;
 quote jsonb; next_stock integer; actor_text text:=p_actor::text;
begin
 perform pg_advisory_xact_lock(hashtextextended(p_store||':return:'||p_id::text,0));
 perform pg_advisory_xact_lock(hashtextextended(p_store||':cashier:'||coalesce(actor_text,'manager'),0));
 select * into r from public.kashier_returns x where x.id=p_id;
 if found then
  if r.merchant_phone<>p_store or r.staff_id is distinct from actor_text or r.sale_id is distinct from p_sale or r.product_id<>p_product or r.qty<>p_qty then raise exception 'invoice_return_conflict' using errcode='22023';end if;
  select stock_quantity into next_stock from public.merchant_products where id=p_product and phone=any(p_phones);
  return jsonb_build_object('return',to_jsonb(r),'stockQuantity',next_stock,'duplicate',true);
 end if;
 select * into s from public.kashier_pos_sales x where x.id=p_sale and x.merchant_phone=p_store for update;
 if not found then raise exception 'invoice_return_sale' using errcode='22023';end if;
 if p_actor is not null then
  perform 1 from public.kashier_shifts sh where sh.merchant_phone=p_store and sh.staff_id=p_actor and sh.closed_at is null for update;
  if not found then raise exception 'invoice_return_shift' using errcode='22023';end if;
 end if;
 quote:=public.kashier_invoice_return_quote(p_store,p_actor,p_sale,p_product,p_qty);
 if p_expected is distinct from quote then raise exception 'invoice_return_changed' using errcode='22023';end if;
 select * into p from public.merchant_products x where x.id=p_product and x.phone=any(p_phones) for update;
 if not found then raise exception 'invoice_return_product' using errcode='22023';end if;
 if p.stock_quantity is not null then
  next_stock:=p.stock_quantity+p_qty;
  if next_stock>1000000 then raise exception 'invoice_return_stock' using errcode='22023';end if;
  update public.merchant_products x set stock_quantity=next_stock,is_available=case when p.stock_quantity<=0 then true else p.is_available end,updated_at=clock_timestamp() where x.id=p.id;
 end if;
 insert into public.kashier_returns(id,merchant_phone,product_id,product_name,barcode,qty,unit_price,amount,staff_id,cashier_name,note,sale_id,sale_revision,cost_total)
 values(p_id,p_store,p_product,p.name_ar,p.barcode,p_qty,(quote->>'unitPrice')::numeric,(quote->>'amount')::numeric,actor_text,p_actor_name,left(p_note,200),p_sale,(quote->>'revision')::integer,(quote->>'costTotal')::numeric) returning * into r;
 return jsonb_build_object('return',to_jsonb(r),'stockQuantity',next_stock,'duplicate',false);
end;$$;

-- Invoice correction and a separate linked return must never both restore the same stock.
create or replace function public.kashier_guard_linked_return_correction() returns trigger language plpgsql security invoker set search_path=public as $$
begin
 if new.sale_revision is distinct from old.sale_revision and exists(select 1 from public.kashier_returns r where r.merchant_phone=old.merchant_phone and r.sale_id=old.id and r.cancelled_at is null) then raise exception 'correction_standalone_return' using errcode='22023';end if;
 return new;
end;$$;
drop trigger if exists kashier_guard_linked_return_correction on public.kashier_pos_sales;
create trigger kashier_guard_linked_return_correction before update of sale_revision on public.kashier_pos_sales for each row execute function public.kashier_guard_linked_return_correction();

-- Reconcile today's verified Vaseline refund: its recorded amount is already correct.
-- Keep the cancelled meat refund amount and cancellation audit exactly as recorded; net effect is zero.
update public.kashier_returns r set sale_id=s.id,sale_revision=coalesce(s.sale_revision,0),cost_total=917
from public.kashier_pos_sales s where r.id='d288961d-bec3-4b89-88c1-6bcd66fb0515'::uuid and s.id='64f4431a-d286-42dc-a460-1f89f0f3cf4e'
 and r.merchant_phone=s.merchant_phone and r.staff_id=s.staff_id::text and r.product_id='1798289079142' and r.qty=1 and r.amount=1250 and r.cancelled_at is null and r.sale_id is null
 and exists(select 1 from jsonb_array_elements(s.items) l where l->>'productId'=r.product_id and (l->>'qty')::integer=1 and (l->>'unitPrice')::numeric=1250 and (l->>'costTotal')::numeric=917);
update public.kashier_returns r set sale_id=s.id,sale_revision=coalesce(s.sale_revision,0)
from public.kashier_pos_sales s where r.id='4f6ab5b5-64c7-4f35-9558-33691fe662d8'::uuid and s.id='428d4d05-d5b7-4297-9dd7-fbdcff0b1a12'
 and r.merchant_phone=s.merchant_phone and r.staff_id=s.staff_id::text and r.product_id='1797603466173' and r.qty=2 and r.amount=450500 and r.cancelled_at is not null and r.sale_id is null and s.total=438166;
revoke all on function public.kashier_invoice_return_quote(text,uuid,text,text,integer) from public,anon,authenticated;
revoke all on function public.kashier_commit_invoice_return(text,text[],uuid,text,uuid,text,text,integer,jsonb,text) from public,anon,authenticated;
grant execute on function public.kashier_invoice_return_quote(text,uuid,text,text,integer) to service_role;
grant execute on function public.kashier_commit_invoice_return(text,text[],uuid,text,uuid,text,text,integer,jsonb,text) to service_role;
commit;
