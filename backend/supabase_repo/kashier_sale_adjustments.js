'use strict';
const {createHash}=require('node:crypto');
const market=require('./kashier_market');
const config=require('./kashier_pos_config');
const {assertSupabaseAdmin}=require('./common');
const {KashierError}=market;
const db=()=>assertSupabaseAdmin();
const hash=value=>createHash('sha256').update(JSON.stringify(value)).digest('hex');
const gross=line=>config.lineAmount({...line,discountAmount:0});
const net=line=>gross(line)-Number(line.discountAmount||0);
const sum=(rows,fn)=>rows.reduce((n,r)=>n+fn(r),0);
const invoiceNo=id=>String(id||'').replace(/[^A-Za-z0-9]/g,'').slice(-8).toUpperCase();
const actorId=staff=>staff?.staffId||null;
const actorName=staff=>staff?.displayName||'المدير';

function readDiscount(raw,lines,baseTotal){
 if(raw==null)return {lines,total:baseTotal,discount:null};
 if(!['percent','amount'].includes(raw.mode))throw new KashierError('اختر نسبة أو مبلغ خصم.');
 const value=Number(raw.value),reason=String(raw.reason||'').trim();
 if(!Number.isFinite(value)||value<=0||value>1000000000||raw.mode==='percent'&&value>100||raw.mode==='amount'&&!Number.isSafeInteger(value)||!reason||reason.length>300)
  throw new KashierError('أدخل قيمة خصم صحيحة وسبب الخصم.');
 if(lines.some(l=>l.partnerId||l.costTotal==null||!Number.isSafeInteger(l.costTotal)||l.costTotal<0))throw new KashierError('تعذر الخصم لوجود صنف مساهم أو صنف بلا كلفة شراء مؤكدة.');
 const margins=lines.map(l=>gross(l)-l.costTotal);
 if(margins.some(m=>m<0))throw new KashierError('أحد الأصناف سعره أقل من كلفة الشراء.');
 const capacity=sum(margins,m=>m),cost=sum(lines,l=>l.costTotal);
 const max=Math.max(0,Math.min(capacity,baseTotal-cost));
 const amount=raw.mode==='percent'?Math.round(baseTotal*value/100):value;
 if(!Number.isSafeInteger(amount)||amount<=0||amount>max)throw new KashierError('الخصم يتجاوز الحد المسموح. الحد الأقصى '+max.toLocaleString('en-US')+' د.ع.');
 let left=amount;
 const discounts=margins.map(m=>Math.min(m,Math.floor(amount*m/capacity)));
 left-=sum(discounts,x=>x);
 for(let i=0;i<discounts.length&&left>0;i++){
  const extra=Math.min(left,margins[i]-discounts[i]);discounts[i]+=extra;left-=extra;
 }
 if(left!==0)throw new KashierError('تعذر توزيع الخصم على الأصناف.');
 return {lines:lines.map((l,i)=>({...l,...(discounts[i]?{discountAmount:discounts[i]}:{})})),total:baseTotal-amount,discount:{mode:raw.mode,value,reason,amount,baseTotal}};
}

async function run(q){const {data,error}=await q;if(error)throw error;return data;}
function expectedOf(products){return Object.fromEntries(products.map(p=>[p.id,{stock:p.stockQuantity??null,price:p.price}]));}
function cleanId(raw){const id=String(raw||'');if(!/^[A-Za-z0-9:-]{8,80}$/.test(id))throw new KashierError('معرف العملية غير صالح.');return id;}
async function mustShift(store,staff){if(staff&&!await market.getOpenStaffShift(store.phone,staff.staffId))throw new KashierError('افتح النظام أولاً.',403);}
function mappedSale(row){return market.mapSale(row);}
function mappedEvent(row){return {id:row.id,saleId:row.sale_id,invoiceNo:invoiceNo(row.sale_id),eventType:row.event_type,staffId:row.staff_id,cashierName:row.cashier_name,reason:row.reason,before:row.before_data,after:row.after_data,amountDelta:Number(row.amount_delta),createdAt:row.created_at};}
function safeError(error){
 const msg=String(error?.message||'');
 if(/correction_standalone_return/.test(msg))return new KashierError('توجد حركة استرجاع مرتبطة بهذه الفاتورة أو تحتاج مراجعة المدير.',409);
 if(/sale_below_cost/.test(msg))return new KashierError('الخصم ينزل عن كلفة الشراء.',409);
 if(/sale_insufficient_stock|correction_insufficient_stock/.test(msg))return new KashierError('الكمية المطلوبة تتجاوز المخزون المتوفر.',409);
 if(/stock_or_price_changed|sale_changed|not_latest|shift_closed/.test(msg))return new KashierError('تغيّرت الفاتورة أو المخزون أو السعر. حدّث المعاينة.',409);
 if(/sale_|correction_/.test(msg))return new KashierError('تعذر حفظ العملية؛ راجع الفاتورة.',409);
 if(/schema cache|does not exist|could not find/i.test(msg))return new KashierError('يحتاج الكاشير إلى تحديث قاعدة البيانات.',503);
 return error;
}

async function previewSale(phone,staff,input,products){
 const store=await market.requirePosStore(phone);
 await mustShift(store,staff);
 if(!['cash','card'].includes(String(input.paymentMethod||'cash')))throw new KashierError('طريقة دفع غير صحيحة.');
 if(products.some(p=>p.partnerId)&&input.discount)throw new KashierError('الخصم اليدوي يحتاج سلة من منتجات الماركت فقط.');
 if(!Array.isArray(input.items)||!input.items.length||input.items.length>200)throw new KashierError('Invalid sale items.');
 if(new Set(input.items.map(x=>String(x.productId||x.id))).size!==input.items.length)throw new KashierError('Duplicate product line.');
 const priced=market.priceSale(input.items,products,store.pricing?.wholesaleAt??0,input.roundingStep);
 for(const line of priced.lines){const product=products.find(p=>p.id===line.productId);if(product?.stockQuantity!=null&&line.qty>product.stockQuantity)throw new KashierError('Insufficient stock.');}
 return readDiscount(input.discount,priced.lines,priced.total);
}

async function commitOwnedSale(phone,staff,body,products){
 const store=await market.requirePosStore(phone),id=cleanId(body.id);
 await mustShift(store,staff);
 return market.withStoreProductLock(store.phone,async()=>{
  const existing=await run(db().from('kashier_pos_sales').select('*').eq('merchant_phone',store.phone).eq('id',id).maybeSingle());
  if(existing){if(existing.staff_id!==actorId(staff))throw new KashierError('معرف فاتورة مستخدم.',409);return {sale:mappedSale(existing),duplicate:true,stockApplied:true};}
  const fresh=await market.listStoreProductsByIds(store.phone,body.items.map(x=>String(x.productId||x.id)),{maintenance:false});
  if(fresh.length!==new Set(body.items.map(x=>String(x.productId||x.id))).size||products.some(p=>p.partnerId))throw new KashierError('خصم وتصحيح الفاتورة لمنتجات الماركت فقط.');
  const priced=await previewSale(store.phone,staff,body,fresh);
  const row={id,staff_id:actorId(staff),cashier_name:actorName(staff),payment_method:body.paymentMethod||'cash',created_at:market.saleCreatedAt(body.createdAt),total:priced.total,items:priced.lines,manual_discount:priced.discount};
  if(body.expectedTotal!==undefined&&Number(body.expectedTotal)!==priced.total)throw new KashierError('تغير مجموع البيع. اطلب معاينة جديدة قبل استلام المبلغ.',409);
  try{
   const result=await run(db().rpc('kashier_apply_owned_sale',{p_store:store.phone,p_phones:market.phonesOf(store),p_row:row,p_expected:expectedOf(fresh)}));
   await market.invalidateMergedCatalog(store.phone);
   const sale=mappedSale(result.sale);
   if(priced.discount&&!result.duplicate)void require('./kashier_sale_event_delivery').dispatch();
   if(priced.discount&&!result.duplicate)await market.notify(store.phone,{kind:'sale_discount',text:actorName(staff)+' منح خصماً بقيمة '+priced.discount.amount+' د.ع على فاتورة '+invoiceNo(sale.id),roles:['manager'],by:market.actorOf(staff).key,saleId:sale.id});
   return {sale,duplicate:result.duplicate,stockApplied:true};
  }catch(e){throw safeError(e);}
 });
}

async function lastSale(phone,staff){
 const store=await market.requirePosStore(phone);await mustShift(store,staff);
 let q=db().from('kashier_pos_sales').select('*').eq('merchant_phone',store.phone).gte('created_at',market.dayRange().startIso).order('created_at',{ascending:false}).order('id',{ascending:false}).limit(1);
 q=staff?q.eq('staff_id',staff.staffId):q.is('staff_id',null);
 const rows=await run(q);
 return rows?.[0]?mappedSale(rows[0]):null;
}

function buildCorrection(sale,desired,products,wholesaleAt,reason){
 if(sale.partnersTotal>0||sale.items.some(l=>l.partnerId))throw new KashierError('لا تشمل تصحيحات الفاتورة أصناف المساهمين.');
 if(!Array.isArray(desired)||desired.length>200)throw new KashierError('أدخل أصناف الفاتورة الجديدة.');
 const wanted=new Map();
 for(const raw of desired){
  const id=String(raw.productId||''),qty=Number(raw.quantity);
  const product=products.find(p=>p.id===id);
  if(!id||!Number.isSafeInteger(qty)||qty<1||qty>(product?.scaleCode||product?.quantityWholesale?999999:999)||wanted.has(id))throw new KashierError('كمية أو صنف غير صحيح.');
  wanted.set(id,qty);
 }
 const retained=[];
 for(const old of sale.items){
  const qty=Math.min(old.qty,wanted.get(old.productId)||0);
  if(qty<=0)continue;
  wanted.set(old.productId,(wanted.get(old.productId)||0)-qty);
  const line={...old,qty};
  if(old.costTotal!=null)line.costTotal=qty===old.qty?old.costTotal:Math.round(old.costTotal*qty/old.qty);
  if(old.discountAmount){
   const allocated=Math.round(old.discountAmount*qty/old.qty);
   line.discountAmount=Math.max(0,Math.min(allocated,gross(line)-(line.costTotal??gross(line))));
  }
  if(line.weighed)line.amount=net(line);
  if(line.quantityPricing)line.amount=gross(line);
  retained.push(line);
 }
 const added=Array.from(wanted.entries()).filter(([,qty])=>qty>0).map(([productId,quantity])=>({productId,quantity}));
 const newLines=added.length?market.priceSale(added,products,wholesaleAt,undefined).lines:[];
 const lines=[...retained,...newLines];
 if(lines.some(l=>l.partnerId))throw new KashierError('لا تشمل تصحيحات الفاتورة أصناف المساهمين.');
 const oldQty=new Map(),newQty=new Map();
 for(const l of sale.items)oldQty.set(l.productId,(oldQty.get(l.productId)||0)+l.qty);
 for(const l of lines)newQty.set(l.productId,(newQty.get(l.productId)||0)+l.qty);
 const changes=[];
 for(const id of new Set([...oldQty.keys(),...newQty.keys()])){
  const delta=(newQty.get(id)||0)-(oldQty.get(id)||0);
  if(!delta)continue;
  const product=products.find(x=>x.id===id);
  if(!product)throw new KashierError('منتج غير متاح للتحرير.');
  if(delta>0&&product.stockQuantity!=null&&delta>product.stockQuantity)throw new KashierError('الكمية الجديدة تتجاوز المخزون.');
  changes.push({productId:id,name:product.nameAr,quantityDelta:delta});
 }
 if(!changes.length)throw new KashierError('لم تتغير أي كمية أو صنف في الفاتورة.');
 const discountAmount=sum(lines,l=>l.discountAmount||0);
 const originalDiscount=sum(sale.items,l=>l.discountAmount||0),originalGross=sum(sale.items,gross);
 const useRaw=sale.total===originalGross-originalDiscount&&(!sale.stockCommitted||sale.total!==config.saleLinesTotal(sale.items,config.PRICE_STEP)-originalDiscount);
 const baseTotal=config.saleLinesTotal(lines,useRaw?undefined:config.PRICE_STEP);
 const total=Math.max(0,baseTotal-discountAmount);
 if(discountAmount&&(lines.some(l=>l.costTotal==null||net(l)<l.costTotal)||total<sum(lines,l=>l.costTotal)))throw new KashierError('Discount falls below purchase cost.');
 const manualDiscount=discountAmount?{...(sale.manualDiscount||{}),amount:discountAmount,baseTotal,reason:sale.manualDiscount?.reason||'خصم محفوظ من الفاتورة الأصلية'}:null;
 return {saleId:sale.id,revision:sale.revision,items:lines,total,oldTotal:sale.total,difference:total-sale.total,changes,manualDiscount,reason};
}

async function correctionSale(phone,staff,saleId){
 const store=await market.requirePosStore(phone);
 const sale=await market.getSale(store.phone,saleId);
 if(sale.staffId!==actorId(staff))throw new KashierError('لا يمكنك تعديل فاتورة لا تخص حسابك.',403);
 if(staff){const shift=await market.getOpenStaffShift(store.phone,staff.staffId);if(!shift||Date.parse(sale.createdAt)<Date.parse(shift.opened_at))throw new KashierError('الفاتورة ليست ضمن الدوام المفتوح.',409);}
 else if(market.baghdadToday(new Date(sale.createdAt))!==market.baghdadToday())throw new KashierError('الفاتورة ليست ضمن يوم العمل الحالي.',409);
 if(sale.partnersTotal>0||sale.items.some(line=>line.partnerId))throw new KashierError('لا تشمل تصحيحات الفاتورة أصناف المساهمين.',409);
 return sale;
}

async function previewCorrection(phone,staff,saleId,input){
 const store=await market.requirePosStore(phone);
 const sale=await correctionSale(store.phone,staff,saleId);
 const reason=String(input.reason||'').trim();if(!reason||reason.length>300)throw new KashierError('اكتب سبب الاسترجاع أو الاستبدال.');
 if(!Array.isArray(input.items))throw new KashierError('Invalid correction items.');
 const ids=[...new Set([...sale.items.map(l=>l.productId),...(input.items||[]).map(l=>String(l.productId))])];
 const products=await market.listStoreProductsByIds(store.phone,ids,{maintenance:false});
 const preview=buildCorrection(sale,input.items,products,store.pricing?.wholesaleAt??0,reason);
 const expected=expectedOf(products);
 return {...preview,expected,previewRevision:hash({preview,expected})};
}

async function commitCorrection(phone,staff,saleId,input){
 const store=await market.requirePosStore(phone),operationId=cleanId(input.operationId);
 await mustShift(store,staff);
 return market.withStoreProductLock(store.phone,async()=>{
  const previous=await run(db().from('kashier_sale_events').select('*').eq('merchant_phone',store.phone).eq('id',operationId).maybeSingle());
  if(previous){if(previous.sale_id!==saleId||previous.staff_id!==actorId(staff)||previous.event_type!=='correction')throw new KashierError('معرف التعديل مستخدم.',409);return {sale:mappedSale(previous.after_data),event:mappedEvent(previous),duplicate:true};}
  const p=await previewCorrection(store.phone,staff,saleId,input);
  if(input.confirmed!==true||p.previewRevision!==input.previewRevision)throw new KashierError('تغيّرت المعاينة؛ راجع فرق المبلغ وأكد من جديد.',409);
  try{
   const result=await run(db().rpc('kashier_correct_owned_sale',{p_store:store.phone,p_phones:market.phonesOf(store),p_sale:saleId,p_operation:operationId,p_actor:actorId(staff),p_actor_name:actorName(staff),p_revision:p.revision,p_items:p.items,p_total:p.total,p_discount:p.manualDiscount,p_reason:p.reason,p_expected:p.expected}));
   await market.invalidateMergedCatalog(store.phone);
   const event=mappedEvent(result.event);
   if(!result.duplicate)void require('./kashier_sale_event_delivery').dispatch();
   if(!result.duplicate)await market.notify(store.phone,{kind:'sale_correction',text:actorName(staff)+' عدّل فاتورة '+invoiceNo(saleId)+'، فرق المبلغ '+event.amountDelta+' د.ع',roles:['manager'],by:market.actorOf(staff).key,saleId});
   return {sale:mappedSale(result.sale),event,duplicate:result.duplicate};
  }catch(e){throw safeError(e);}
 });
}

async function listEvents(phone,{from,to,staffId,type,offset=0,limit=100}={}){
 const store=await market.requirePosStore(phone),range=market.dayRange(from,to);
 let q=db().from('kashier_sale_events').select('*').eq('merchant_phone',store.phone).gte('created_at',range.startIso).lt('created_at',range.endIso).order('created_at',{ascending:false}).order('id',{ascending:false});
 if(staffId)q=staffId==='manager'?q.is('staff_id',null):q.eq('staff_id',staffId);
 if(['discount','correction'].includes(type))q=q.eq('event_type',type);
 const page=Math.max(0,Math.min(10000,Number(offset)||0)),size=Math.max(1,Math.min(200,Number(limit)||100));
 const rows=await run(q.range(page,page+size-1));
 return {items:(rows||[]).map(mappedEvent),nextOffset:rows?.length===size?page+size:null};
}
module.exports={readDiscount,buildCorrection,previewSale,commitOwnedSale,lastSale,correctionSale,previewCorrection,commitCorrection,listEvents};
