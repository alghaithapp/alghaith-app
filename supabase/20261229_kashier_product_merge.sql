-- Merge one unsold temporary purchase receipt into an existing barcoded product.
-- The original product and receipt snapshot remain in the audit table.
begin;
alter table public.kashier_purchase_items
  alter column unit_cost type numeric(24,10),
  alter column unit_cost_usd type numeric(24,10),
  add column if not exists line_cost_iqd numeric(18,0),
  add column if not exists line_cost_usd numeric(18,2),
  add column if not exists merge_data jsonb;

create table if not exists public.kashier_product_merges (
  merchant_phone text not null,
  id text not null,
  source_product_id text not null,
  target_product_id text not null,
  purchase_id uuid not null,
  item_id uuid not null,
  plan jsonb not null,
  original jsonb not null,
  result jsonb not null,
  created_by_name text not null,
  created_at timestamptz not null default now(),
  primary key (merchant_phone,id),
  unique (merchant_phone,source_product_id)
);
alter table public.kashier_product_merges enable row level security;
revoke all on public.kashier_product_merges from public,anon,authenticated;
grant select,insert on public.kashier_product_merges to service_role;

create or replace function public.kashier_merge_purchase_product(
 p_store text,p_phones text[],p_id text,p_plan jsonb,p_actor text
) returns jsonb
language plpgsql security invoker set search_path=public as $$
declare
 invoice public.kashier_purchases%rowtype;
 receipt public.kashier_purchase_items%rowtype;
 src public.merchant_products%rowtype;
 dst public.merchant_products%rowtype;
 previous public.kashier_product_merges%rowtype;
 config jsonb;
 old_details jsonb;
 source_batches jsonb;
 target_batches jsonb;
 merged_batches jsonb;
 merged_meta jsonb;
 source_id text;
 target_id text:=p_plan->>'targetProductId';
 item_id uuid:=(p_plan->>'itemId')::uuid;
 purchase_id uuid:=(p_plan->>'purchaseId')::uuid;
 factor integer:=(p_plan->>'unitsPerSourceUnit')::integer;
 units integer;
 target_stock integer;
 cost_iqd numeric;
 cost_usd numeric;
 before_iqd numeric;
 before_usd numeric;
 after_iqd numeric;
 after_usd numeric;
 target_wholesale numeric;
 merge_time timestamptz:=clock_timestamp();
 result jsonb;
begin
 if p_id is null or p_id !~ '^[a-zA-Z0-9-]{16,80}$'
    or factor is null or factor<1 or factor>1000000 or p_plan->>'barcode' is null
    or length(btrim(p_plan->>'barcode'))=0 or length(coalesce(p_plan->>'unit',''))>40 then
  raise exception 'merge_invalid' using errcode='22023';
 end if;
 perform pg_advisory_xact_lock(hashtextextended(p_store||':merge:'||p_id,0));
 select * into previous from public.kashier_product_merges where merchant_phone=p_store and id=p_id;
 if found then
  if previous.plan<>p_plan then raise exception 'merge_id_conflict' using errcode='22023'; end if;
  return previous.result;
 end if;
 select p.* into invoice from public.kashier_purchases p where p.id=purchase_id and p.merchant_phone=p_store for update;
 if not found then raise exception 'merge_purchase_missing' using errcode='P0002'; end if;
 select i.* into receipt from public.kashier_purchase_items i where i.id=item_id and i.purchase_id=invoice.id and i.merchant_phone=p_store for update;
 if not found then raise exception 'merge_item_missing' using errcode='P0002'; end if;
 source_id:=receipt.product_id;
 if source_id=target_id or receipt.merge_data is not null or source_id<>p_plan->>'sourceProductId' then
  raise exception 'merge_already_or_stale' using errcode='22023';
 end if;
 -- Lock both stock records in stable order to prevent concurrent stock adjustment.
 perform 1 from public.merchant_products where id in (source_id,target_id) and phone=any(p_phones) order by id for update;
 select * into src from public.merchant_products where id=source_id and phone=any(p_phones);
 select * into dst from public.merchant_products where id=target_id and phone=any(p_phones);
 if src.id is null or dst.id is null or coalesce(src.barcode,'')<>'' or coalesce(receipt.barcode,'')<>''
    or coalesce(dst.barcode,'')<>p_plan->>'barcode' then
  raise exception 'merge_barcode_mismatch' using errcode='22023';
 end if;
 if src.stock_quantity is null or dst.stock_quantity is null or src.stock_quantity<=0 or src.stock_quantity<>receipt.qty
    or src.stock_quantity<>(p_plan->>'sourceStock')::integer or dst.stock_quantity<>(p_plan->>'targetStock')::integer
    or receipt.qty<>(p_plan->>'sourceQty')::integer or dst.price<>(p_plan->>'targetPrice')::numeric then
  raise exception 'merge_stock_or_price_changed' using errcode='22023';
 end if;
 if (receipt.qty::bigint*factor)>1000000 or (dst.stock_quantity::bigint+receipt.qty::bigint*factor)>1000000 then
  raise exception 'merge_quantity_limit' using errcode='22023';
 end if;
 units:=receipt.qty*factor;
 target_stock:=dst.stock_quantity+units;
 if target_stock<>(p_plan->>'expectedFinalStock')::integer then raise exception 'merge_physical_count_mismatch' using errcode='22023'; end if;
 -- This workflow is deliberately limited to one intact temporary receipt.
 if exists(select 1 from public.kashier_purchase_items i where i.merchant_phone=p_store and i.product_id=source_id and i.id<>receipt.id)
    or exists(select 1 from public.kashier_pos_sales s cross join lateral jsonb_array_elements(case when jsonb_typeof(s.items)='array' then s.items else '[]'::jsonb end) l where s.merchant_phone=p_store and l->>'productId'=source_id)
    or exists(select 1 from public.kashier_returns r where r.merchant_phone=p_store and r.product_id=source_id)
    or exists(select 1 from public.kashier_product_damage d where d.merchant_phone=p_store and d.product_id=source_id) then
  raise exception 'merge_source_has_history' using errcode='22023';
 end if;
 select coalesce(pos_config,'{}'::jsonb) into config from public.merchant_profiles where phone=p_store for update;
 if not found then raise exception 'merge_store_missing' using errcode='P0002'; end if;
 if config #> array['mergedProducts',source_id] is not null or config #> array['mergedProducts',target_id] is not null
    or jsonb_typeof(config #> array['pricing','byProduct',source_id,'next'])='object'
    or jsonb_typeof(config #> array['pricing','byProduct',target_id,'next'])='object'
    or config #> array['offers',source_id] is not null
    or coalesce(config #>> array['scale','byProduct',source_id],'')<>'' or coalesce(config #>> array['scale','byProduct',target_id],'')<>'' then
  raise exception 'merge_unsupported_product_state' using errcode='22023';
 end if;
 cost_iqd:=coalesce(receipt.line_cost_iqd,round(receipt.unit_cost*receipt.qty));
 cost_usd:=case when invoice.currency='USD' then coalesce(receipt.line_cost_usd,round(receipt.unit_cost_usd*receipt.qty,2)) else null end;
 if cost_iqd<>(p_plan->>'lineTotalIqd')::numeric or (invoice.currency='USD' and cost_usd is distinct from (p_plan->>'lineTotalUsd')::numeric)
    or invoice.total<>(p_plan->>'invoiceTotal')::numeric then
  raise exception 'merge_cost_changed' using errcode='22023';
 end if;
 select coalesce(sum(coalesce(i.line_cost_iqd,round(i.unit_cost*i.qty))),0),
        round(coalesce(sum(coalesce(i.line_cost_usd,i.unit_cost_usd*i.qty)),0),2)
 into before_iqd,before_usd from public.kashier_purchase_items i where i.purchase_id=invoice.id;
 if (invoice.currency='USD' and (before_usd<>invoice.total or before_iqd<>invoice.total_iqd)) or (invoice.currency<>'USD' and before_iqd<>invoice.total) then
  raise exception 'merge_invoice_total_mismatch' using errcode='22023';
 end if;
 source_batches:=coalesce(config #> array['expiry','byProduct',source_id],'[]'::jsonb);
 target_batches:=coalesce(config #> array['expiry','byProduct',target_id],'[]'::jsonb);
 -- Keep the target's remaining expiry quantities and the converted source batches.
 with target_remaining as (
  select b->>'on' as expiry_date, greatest(0,least((b->>'qty')::integer,
      dst.stock_quantity-coalesce(sum((b->>'qty')::integer) over(order by b->>'on' desc rows between unbounded preceding and 1 preceding),0)))::integer as qty
  from jsonb_array_elements(target_batches) b
 ), combined as (
  select expiry_date,qty from target_remaining where qty>0
  union all select b->>'on',(b->>'qty')::integer*factor from jsonb_array_elements(source_batches) b
 ), totals as (select expiry_date,sum(qty) as qty from combined where qty>0 group by expiry_date)
 select coalesce(jsonb_agg(jsonb_build_object('on',expiry_date,'qty',qty) order by expiry_date),'[]'::jsonb) into merged_batches from totals;
 if jsonb_array_length(merged_batches)>12 or exists(select 1 from jsonb_array_elements(merged_batches) b where b->>'on' is null or (b->>'qty')::integer<1)
    or coalesce((select sum((b->>'qty')::integer) from jsonb_array_elements(merged_batches) b),0)>target_stock then
  raise exception 'merge_expiry_incompatible' using errcode='22023';
 end if;
 target_wholesale:=nullif(config #>> array['pricing','byProduct',target_id,'wholesale'],'')::numeric;
 if target_wholesale is distinct from nullif(p_plan->>'targetWholesale','')::numeric then raise exception 'merge_price_changed' using errcode='22023'; end if;
 old_details:=coalesce(config #> array['purchaseItemDetails',invoice.id::text,receipt.id::text],'{}'::jsonb);
 merged_meta:=jsonb_build_object('operationId',p_id,'originalProductId',source_id,'originalName',receipt.product_name,
   'originalQty',receipt.qty,'originalUnitCost',receipt.unit_cost,'originalUnitCostUsd',receipt.unit_cost_usd,
   'originalRetailPrice',receipt.retail_price,'originalWholesalePrice',receipt.wholesale_price,'unitsPerSourceUnit',factor,
   'originalLineTotalIqd',cost_iqd,'originalLineTotalUsd',cost_usd,'mergedAt',merge_time);
 update public.kashier_purchase_items set product_id=target_id,product_name=dst.name_ar,barcode=dst.barcode,qty=units,
   unit_cost=cost_iqd/units,unit_cost_usd=case when invoice.currency='USD' then cost_usd/units else null end,
   line_cost_iqd=cost_iqd,line_cost_usd=cost_usd,retail_price=dst.price,wholesale_price=target_wholesale,merge_data=merged_meta
 where id=receipt.id;
 update public.merchant_products set stock_quantity=target_stock,updated_at=merge_time where id=dst.id;
 update public.merchant_products set stock_quantity=0,is_available=false,updated_at=merge_time where id=src.id;
 config:=jsonb_set(config,'{mergedProducts}',coalesce(config->'mergedProducts','{}'::jsonb)||jsonb_build_object(source_id,jsonb_build_object('targetProductId',target_id,'operationId',p_id,'mergedAt',merge_time)),true);
 config:=jsonb_set(config,'{expiry}',coalesce(config->'expiry','{}'::jsonb),true);
 config:=jsonb_set(config,'{expiry,byProduct}',(coalesce(config #> '{expiry,byProduct}','{}'::jsonb)-source_id-target_id)||case when jsonb_array_length(merged_batches)>0 then jsonb_build_object(target_id,merged_batches) else '{}'::jsonb end,true);
 config:=jsonb_set(config,'{purchaseItemDetails}',coalesce(config->'purchaseItemDetails','{}'::jsonb),true);
 config:=jsonb_set(config,array['purchaseItemDetails',invoice.id::text],coalesce(config #> array['purchaseItemDetails',invoice.id::text],'{}'::jsonb),true);
 config:=jsonb_set(config,array['purchaseItemDetails',invoice.id::text,receipt.id::text],old_details||jsonb_build_object('cartons',case when factor>1 then to_jsonb(receipt.qty) else old_details->'cartons' end,'unit',coalesce(nullif(p_plan->>'unit',''),old_details->>'unit','قطعة')),true);
 update public.merchant_profiles set pos_config=config where phone=p_store;
 select coalesce(sum(coalesce(i.line_cost_iqd,round(i.unit_cost*i.qty))),0),
        round(coalesce(sum(coalesce(i.line_cost_usd,i.unit_cost_usd*i.qty)),0),2)
 into after_iqd,after_usd from public.kashier_purchase_items i where i.purchase_id=invoice.id;
 if before_iqd<>after_iqd or before_usd<>after_usd then raise exception 'merge_total_changed' using errcode='22023'; end if;
 result:=jsonb_build_object('status','completed','operationId',p_id,'purchaseId',invoice.id,'itemId',receipt.id,
  'sourceProductId',source_id,'targetProductId',target_id,'barcode',dst.barcode,'stockBefore',dst.stock_quantity,
  'convertedQuantity',units,'stockAfter',target_stock,'sourceStockAfter',0,'unitCostIqd',cost_iqd/units,
  'lineTotalIqd',cost_iqd,'lineTotalUsd',cost_usd,'invoiceTotal',invoice.total,'retailPrice',dst.price,'wholesalePrice',target_wholesale);
 insert into public.kashier_product_merges(merchant_phone,id,source_product_id,target_product_id,purchase_id,item_id,plan,original,result,created_by_name)
 values(p_store,p_id,source_id,target_id,invoice.id,receipt.id,p_plan,jsonb_build_object('receipt',to_jsonb(receipt),'sourceProduct',to_jsonb(src)-'image'-'image_base64','targetProduct',to_jsonb(dst)-'image'-'image_base64','purchaseDetails',old_details,'sourceExpiry',source_batches,'targetExpiry',target_batches),result,p_actor);
 return result;
end;
$$;
revoke all on function public.kashier_merge_purchase_product(text,text[],text,jsonb,text) from public,anon,authenticated;
grant execute on function public.kashier_merge_purchase_product(text,text[],text,jsonb,text) to service_role;
commit;
