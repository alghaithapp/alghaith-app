'use strict';
const { createHash } = require('node:crypto');
const { createPrintBridge } = require('./kashier_print_bridge');
const market = require('./kashier_market');
const PREFIX = 'shelf:';
function ids(values) {
  if (!Array.isArray(values) || values.some(v => typeof v !== 'string' || !v.trim() || v.length > 120)) throw new market.KashierError('حدد معرفات الأصناف الفعلية.');
  return [...new Set(values)].sort();
}
function shelfProduct(product) {
  const nameAr = String(product.nameAr || '').trim();
  const price = Number(product.price);
  const wholesalePrice = Number(product.wholesalePrice);
  if (!nameAr || !Number.isFinite(price) || price <= 0 || !Number.isFinite(wholesalePrice) || wholesalePrice <= 0) {
    throw new market.KashierError('لا يوجد سعر مفرد وجملة صالح للصنف ' + nameAr);
  }
  return { nameAr, price, wholesalePrice };
}
const bridge = createPrintBridge({
  deviceTable: 'kashier_label_print_devices', jobTable: 'kashier_label_print_jobs',
  keyColumn: 'product_id', dataColumn: 'product', responseKey: 'productId', responseData: 'product',
  maxCopies: 5000, kind: 'الستيكرات',
  claimFilter(query,input) { return input.shelfLabels === true ? query : query.not('product_id','like',PREFIX+'%'); },
  normalize(input) {
    if (input.kind === 'shelf') {
      const excluded = ids(input.excludeProductIds ?? []);
      const selected = ids(input.productIds).filter(id => !excluded.includes(id));
      if (!selected.length || selected.length !== input.copies || selected.length > 5000) throw new market.KashierError('حدد صنفاً واحداً لكل ملصق بعد الاستثناءات.');
      const key = PREFIX + createHash('sha256').update(JSON.stringify({selected,excluded,sampleJobId:input.sampleJobId || null})).digest('hex');
      return { key, selected, sampleJobId:input.sampleJobId, confirmed:input.confirmed === true, excluded };
    }
    const key = String(input.productId || '').trim();
    if (!key || key.length > 120 || key.startsWith(PREFIX)) throw new market.KashierError('حدد المنتج.');
    return { key };
  },
  async snapshot(phone, request) {
    if (request.selected) {
      if (request.selected.length > 1) {
        if (!request.confirmed || !request.sampleJobId || request.excluded.length !== 36) throw new market.KashierError('اعتمد النموذج وحدد معرفات الأصناف الـ36 المستثناة قبل الدفعة.');
        const sample = await bridge.status(phone, request.sampleJobId);
        if (sample.status !== 'submitted' || sample.copies !== 1 || sample.product?.kind !== 'shelf') throw new market.KashierError('يجب تأكيد إرسال النموذج الواحد أولاً.');
      }
      const products = await market.listStoreProductsByIds(phone,request.selected,{maintenance:false});
      const byId = new Map(products.map(p => [String(p.id),p]));
      const labels = request.selected.map(id => {
        const product = byId.get(id);
        if (!product) throw new market.KashierError('صنف غير موجود: '+id);
        if (!String(product.barcode || '').trim()) throw new market.KashierError('صنف ينتظر باركود: '+product.nameAr);
        return { id, ...shelfProduct(product) };
      });
      return { kind:'shelf',widthMm:50,heightMm:20,labels };
    }
    const product = await market.getStoreProduct(phone, request.key);
    const barcode = String(product.barcode || '').trim();
    if (!barcode) throw new market.KashierError('المنتج بلا باركود. احفظ باركود المنتج أولاً.');
    return { nameAr: String(product.nameAr || ''), barcode, price: Number(product.price), wholesalePrice: product.wholesalePrice ?? null };
  },
});
module.exports = bridge;
