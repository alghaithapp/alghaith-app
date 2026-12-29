'use strict';
const market = require('./kashier_market');
const { assertSupabaseAdmin } = require('./common');
const { KashierError } = market;
const uuid = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
function inputOf(input) {
  const saleId=String(input.saleId||'').trim(),productId=String(input.productId||'').trim(),quantity=Number(input.quantity);
  if (!saleId || saleId.length>64 || !productId || productId.length>120 || !Number.isSafeInteger(quantity) || quantity<1 || quantity>999999) throw new KashierError('اختر الفاتورة الأصلية والصنف والكمية الصحيحة.');
  return {saleId,productId,quantity};
}
function mapError(error) {
  const messages={invoice_return_sale:'الفاتورة غير موجودة أو لا تخص حسابك.',invoice_return_unavailable:'الفاتورة غير مؤهلة للاسترجاع الآمن.',invoice_return_shift:'افتح النظام أولاً.',invoice_return_legacy_review:'توجد حركة مرتجع قديمة غير مرتبطة بهذه الفاتورة. اطلب مراجعة المدير قبل الاسترجاع.',invoice_return_excess:'الكمية تتجاوز المتبقي من الفاتورة الأصلية.',invoice_return_product:'المنتج غير موجود في الفاتورة أو المخزون.',invoice_return_changed:'تغيّرت الفاتورة أو الكمية المرتجعة. أعد المعاينة.',invoice_return_conflict:'معرف العملية مستخدم لطلب مختلف.',invoice_return_stock:'تجاوز المخزون الحد المسموح.'};
  for(const [key,message] of Object.entries(messages))if(String(error.message||'').includes(key))return new KashierError(message,409);
  if(/schema cache|does not exist|could not find/i.test(String(error.message)))return new KashierError('يلزم تحديث قاعدة بيانات الاسترجاع.',503);
  return error;
}
async function rpc(name,args) {
  const {data,error}=await assertSupabaseAdmin().rpc(name,args);
  if(error)throw mapError(error);
  return data;
}
async function preview(phone,staff,input) {
  const store=await market.requirePosStore(phone);
  const {saleId,productId,quantity}=inputOf(input);
  return rpc('kashier_invoice_return_quote',{p_store:store.phone,p_actor:staff?.staffId||null,p_sale:saleId,p_product:productId,p_qty:quantity});
}
async function apply(phone,staff,input) {
  const store=await market.requirePosStore(phone);
  const {saleId,productId,quantity}=inputOf(input);
  if(!uuid.test(String(input.operationId||''))||input.confirmed!==true||!input.expected||typeof input.expected!=='object')throw new KashierError('عاين مبلغ الاسترجاع من الفاتورة ثم أكده.');
  const result=await rpc('kashier_commit_invoice_return',{p_store:store.phone,p_phones:market.phonesOf(store),p_actor:staff?.staffId||null,p_actor_name:staff?.displayName||'المدير',p_id:input.operationId,p_sale:saleId,p_product:productId,p_qty:quantity,p_expected:input.expected,p_note:String(input.note||'').trim().slice(0,200)});
  const row=market.mapReturn(result.return);
  await market.invalidateMergedCatalog(store.phone).catch(()=>{});
  if(!result.duplicate&&staff)await market.notify(store.phone,{kind:'stock',text:`${staff.displayName||'موظف'} استرجع ${quantity} × «${row.productName}» — أُعيد للزبون ${row.amount} د.ع`,roles:['manager'],by:market.actorOf(staff).key,productId:row.productId}).catch(()=>{});
  return {return:row,stockQuantity:result.stockQuantity,duplicate:result.duplicate};
}
module.exports={preview,apply};
