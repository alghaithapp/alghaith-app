'use strict';
const { createPrintBridge } = require('./kashier_print_bridge');
const market = require('./kashier_market');

module.exports = createPrintBridge({
  deviceTable: 'kashier_label_print_devices', jobTable: 'kashier_label_print_jobs',
  keyColumn: 'product_id', dataColumn: 'product', responseKey: 'productId', responseData: 'product',
  maxCopies: 5000, kind: 'الستيكرات',
  normalize(input) {
    const key = String(input.productId || '').trim();
    if (!key || key.length > 120) throw new market.KashierError('حدد المنتج.');
    return { key };
  },
  async snapshot(phone, { key }) {
    const product = await market.getStoreProduct(phone, key);
    const barcode = String(product.barcode || '').trim();
    if (!barcode) throw new market.KashierError('المنتج بلا باركود. احفظ باركود المنتج أولاً.');
    return { nameAr: String(product.nameAr || ''), barcode, price: Number(product.price), wholesalePrice: product.wholesalePrice ?? null };
  },
});
