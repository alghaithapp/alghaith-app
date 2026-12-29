begin;
alter table public.kashier_returns
 add column if not exists cancelled_at timestamptz,
 add column if not exists cancelled_by text,
 add column if not exists cancellation_reason text,
 add column if not exists cancellation_stock_before integer,
 add column if not exists cancellation_stock_after integer;
create or replace function public.kashier_cancel_return(
 p_store text,p_phones text[],p_return uuid,p_actor text,p_reason text,
 p_expected_qty integer,p_expected_amount numeric,p_expected_stock integer
) returns jsonb language plpgsql security invoker set search_path=public as $$
declare
 r public.kashier_returns%rowtype;
 p public.merchant_products%rowtype;
 next_stock integer;
begin
 if length(btrim(coalesce(p_reason,''))) not between 1 and 300 then
  raise exception 'return_cancel_reason' using errcode='22023';
 end if;
 select * into r from public.kashier_returns x where x.id=p_return and x.merchant_phone=p_store for update;
 if not found then raise exception 'return_cancel_not_found' using errcode='22023';end if;
 if r.cancelled_at is not null then
  return jsonb_build_object('return',to_jsonb(r),'duplicate',true);
 end if;
 if r.qty is distinct from p_expected_qty or r.amount is distinct from p_expected_amount then
  raise exception 'return_cancel_changed' using errcode='22023';
 end if;
 if (r.created_at at time zone 'Asia/Baghdad')::date<>(now() at time zone 'Asia/Baghdad')::date then
  raise exception 'return_cancel_closed_day' using errcode='22023';
 end if;
 if r.staff_id is not null then
  perform 1 from public.kashier_shifts sh where sh.merchant_phone=p_store and sh.staff_id::text=r.staff_id and sh.opened_at<=r.created_at and sh.closed_at is null for update;
  if not found then raise exception 'return_cancel_closed_shift' using errcode='22023';end if;
 end if;
 select * into p from public.merchant_products m where m.id=r.product_id and m.phone=any(p_phones) for update;
 if not found or p.stock_quantity is distinct from p_expected_stock then
  raise exception 'return_cancel_stock_changed' using errcode='22023';
 end if;
 if p.stock_quantity is not null then
  if p.stock_quantity<r.qty then raise exception 'return_cancel_insufficient_stock' using errcode='22023';end if;
  next_stock:=p.stock_quantity-r.qty;
  update public.merchant_products m set stock_quantity=next_stock,
   is_available=case when next_stock=0 then false else p.is_available end,
   updated_at=clock_timestamp() where m.id=p.id;
 end if;
 update public.kashier_returns x set cancelled_at=clock_timestamp(),cancelled_by=p_actor,
  cancellation_reason=btrim(p_reason),cancellation_stock_before=p.stock_quantity,
  cancellation_stock_after=next_stock where x.id=r.id returning * into r;
 return jsonb_build_object('return',to_jsonb(r),'duplicate',false);
end;$$;
revoke all on function public.kashier_cancel_return(text,text[],uuid,text,text,integer,numeric,integer) from public,anon,authenticated;
grant execute on function public.kashier_cancel_return(text,text[],uuid,text,text,integer,numeric,integer) to service_role;
commit;
