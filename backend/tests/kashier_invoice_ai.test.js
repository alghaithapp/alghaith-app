'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const { normalizeInvoice, analyzeInvoice } = require('../supabase_repo/kashier_invoice_ai');

test('استخراج قائمة مشتريات يحافظ على القيم غير الواضحة دون تخمينها', () => {
  const result = normalizeInvoice({ supplierName: 'التاجر', currency: 'IQD', items: [{ name: 'حليب 200 غم', totalQuantity: 24, lineTotal: 24000, questions: [] }, { name: 'شاي', totalQuantity: null, lineTotal: 1000, questions: ['كم عدد القطع؟'] }] });
  assert.equal(result.supplierName, 'التاجر');
  assert.equal(result.items[0].totalQuantity, 24);
  assert.equal(result.items[1].totalQuantity, null);
  assert.equal(result.items[1].questions[0], 'كم عدد القطع؟');
  assert.throws(() => normalizeInvoice({ items: [] }), /أصناف واضحة/);
});

test('واجهة التحليل ترسل صورة فقط مع تعليمات ثابتة إلى النموذج المحدد', async () => {
  const previous = process.env.DEEPSEEK_API_KEY;
  process.env.DEEPSEEK_API_KEY = 'test-placeholder';
  try {
    await assert.rejects(analyzeInvoice('اي نموذج انت؟', async () => { throw new Error('لا يجب إرسال النص'); }), /اختر صورة/);
    const result = await analyzeInvoice('data:image/png;base64,YQ==', async (url, request) => {
      assert.equal(url, 'https://api.deepseek.com/chat/completions');
      const body = JSON.parse(request.body);
      assert.equal(body.model, 'deepseek-flash');
      assert.equal(body.messages[1].content[1].type, 'image_url');
      return { ok: true, json: async () => ({ choices: [{ message: { content: JSON.stringify({ items: [{ name: 'سكر', totalQuantity: 2, lineTotal: 2000 }] }) } }] }) };
    });
    assert.equal(result.items[0].name, 'سكر');
  } finally {
    if (previous === undefined) delete process.env.DEEPSEEK_API_KEY;
    else process.env.DEEPSEEK_API_KEY = previous;
  }
});
