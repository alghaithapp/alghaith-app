'use strict';
const market = require('./kashier_market');
const { assertSupabaseAdmin } = require('./common');
const { KashierError } = market;
const db = () => assertSupabaseAdmin();
function checkedId(id) {
  if (!/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(String(id))) throw new KashierError('معرّف الاسترجاع غير صالح.');
  return String(id);
}
async function readReturn(store,id) {
  const {data,error}=await db().from('kashier_returns').select('*').eq('merchant_phone',store.phone).eq('id',checkedId(id)).maybeSingle();
  if(error)throw error;
  if(!data)throw new KashierError('حركة الاسترجاع غير موجودة.',404);
  return data;
}
async function preview(phone,id) {
  const store=await market.requirePosStore(phone);
  const row=await readReturn(store,id);
  const {data:product,error}=await db().from('merchant_products').select('id,name_ar,barcode,stock_quantity').eq('id',row.product_id).in('phone',market.phonesOf(store)).maybeSingle();
  if(error)throw error;
  const stock=product?.stock_quantity??null;
  let blocked=null;
  if(row.cancelled_at)blocked='الحركة ملغاة مسبقاً.';
  else if(!product)blocked='المنتج غير متاح.';
  else if(market.baghdadToday(new Date(row.created_at))!==market.baghdadToday())blocked='انتهى يوم الاسترجاع؛ يلزم تسوية محاسبية للمدة السابقة.';
  else if(row.staff_id){
    const shift=await market.getOpenStaffShift(store.phone,row.staff_id);
    if(!shift||Date.parse(shift.opened_at)>Date.parse(row.created_at))blocked='دوام الاسترجاع مغلق؛ يلزم تسوية الصندوق.';
  }
  if(!blocked&&stock!==null&&stock<row.qty)blocked='الكمية المتوفرة أقل من الكمية المطلوب عكسها.';
  return {return:market.mapReturn(row),product:product?{id:product.id,name:product.name_ar,barcode:product.barcode}:null,stockBefore:stock,stockAfter:stock===null?null:stock-row.qty,cashCorrection:Number(row.amount),canCancel:!blocked,blocked};
}
async function apply(phone,id,input) {
  const store=await market.requirePosStore(phone);
  const reason=String(input.reason||'').trim();
  if(input.confirmed!==true||!reason||reason.length>300)throw new KashierError('أكد إلغاء الاسترجاع وأدخل السبب.');
  const old=await readReturn(store,id);
  if(old.cancelled_at)return {return:market.mapReturn(old),duplicate:true};
  const p=await preview(store.phone,id);
  if(!p.canCancel)throw new KashierError(p.blocked,409);
  if(input.expectedQty!==p.return.qty||input.expectedAmount!==p.return.amount||input.expectedStock!==p.stockBefore)throw new KashierError('تغيرت البيانات. اطلب معاينة جديدة.',409);
  const {data,error}=await db().rpc('kashier_cancel_return',{p_store:store.phone,p_phones:market.phonesOf(store),p_return:checkedId(id),p_actor:'المدير',p_reason:reason,p_expected_qty:p.return.qty,p_expected_amount:p.return.amount,p_expected_stock:p.stockBefore});
  if(error){
    if(/return_cancel_/.test(String(error.message)))throw new KashierError('تعذر إلغاء الاسترجاع: تغيرت الحركة أو المخزون أو أغلق الدوام.',409);
    throw error;
  }
  await market.invalidateMergedCatalog(store.phone);
  if(!data.duplicate)await market.notify(store.phone,{kind:'stock',text:'أُلغي استرجاع '+p.return.productName+' بمبلغ '+p.return.amount+' د.ع',roles:['manager'],by:'manager',productId:p.return.productId});
  return {return:market.mapReturn(data.return),duplicate:data.duplicate};
}
module.exports={preview,apply};
