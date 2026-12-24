'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const { normalizeInvoice, analyzeInvoice, clarifyInvoice } = require('../supabase_repo/kashier_invoice_ai');

test('استخراج قائمة مشتريات يحافظ على القيم غير الواضحة دون تخمينها', () => {
  const result = normalizeInvoice({ supplierName: 'التاجر', currency: 'IQD', items: [{ name: 'حليب 200 غم', totalQuantity: 24, lineTotal: 24000, questions: [] }, { name: 'شاي', totalQuantity: null, lineTotal: 1000, questions: ['كم عدد القطع؟'] }] });
  assert.equal(result.supplierName, 'التاجر');
  assert.equal(result.items[0].totalQuantity, 24);
  assert.equal(result.items[1].totalQuantity, null);
  assert.equal(result.items[1].questions[0], 'كم عدد القطع؟');
  assert.throws(() => normalizeInvoice({ items: [] }), /أصناف واضحة/);
});

test('المحادثة تحدد نسب الربح والتعديلات ولا ترسل سؤال هوية النموذج', async () => {
  const context = { question: 'كم نسبة الربح؟', header: {}, items: [{index: 1, name: 'حليب'}] };
  let called = false;
  await assert.rejects(clarifyInvoice({ answer: 'أي نموذج أنت؟', context }, async () => { called = true; }), /مخصصة/);
  assert.equal(called, false);
  const previous = process.env.DEEPSEEK_API_KEY;
  process.env.DEEPSEEK_API_KEY = 'test-placeholder';
  try {
    const result = await clarifyInvoice({ answer: 'المفرد 20 والجملة 10', context }, async (_url, request) => {
      const body = JSON.parse(request.body);
      assert.equal(body.model, 'deepseek-flash');
      const patch = { reply: 'تم تحديد النسب.', header: { retailPct: 20, wholesalePct: 10, unknown: 'ignored' }, items: [{index: 1, totalQuantity: 24}, {index: 500, totalQuantity: 1}] };
      return { ok: true, json: async () => ({ choices: [{ message: { content: JSON.stringify(patch) } }] }) };
    });
    assert.deepEqual(result.header, { retailPct: 20, wholesalePct: 10 });
    assert.deepEqual(result.items, [{ index: 1, totalQuantity: 24 }]);
  } finally {
    if (previous === undefined) delete process.env.DEEPSEEK_API_KEY;
    else process.env.DEEPSEEK_API_KEY = previous;
  }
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
