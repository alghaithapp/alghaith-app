'use strict';
const { createPrintBridge } = require('./kashier_print_bridge');
const market = require('./kashier_market');
const purchases = require('./kashier_purchases');
const accounting = require('./kashier_accounting');
const handover = require('./kashier_handover');

const titles = {
  sales_report: 'تقرير المبيعات', accounting_report: 'التقرير المحاسبي',
  damage_report: 'تقرير الإتلاف', inventory_report: 'تقرير المخزون',
  supplier_report: 'تقرير التجار', staff_report: 'تقرير الموظفين',
  cash_report: 'تقرير الصندوق', journal_report: 'تقرير القيود المحاسبية',
  handover_report: 'تقرير تسليمات الصندوق', staff_debts_report: 'تقرير ذمم الموظفين',
  purchases_report: 'تقرير المشتريات', partner_report: 'تقرير المساهمين',
};
const fail = message => { throw new market.KashierError(message); };
const money = v => v == null ? '—' : `${Number(v).toLocaleString('en-US', { maximumFractionDigits: 2 })} د.ع`;
const row = (label, value, strong = false) => ({ label: String(label || '—'), value: String(value ?? '—'), strong });
const date = v => typeof v === 'string' && /^\d{4}-\d{2}-\d{2}$/.test(v) && Number.isFinite(Date.parse(v)) && new Date(v).toISOString().slice(0,10) === v;

function normalize(input) {
  const kind = input.kind;
  if (kind === 'sale' || kind === 'purchase') {
    const id = String(input.documentId || '').trim();
    if (!id || id.length > 120 || input.from || input.to || input.staffId) fail('حدد معرّف الفاتورة أو القائمة فقط.');
    return { kind, id, key: JSON.stringify({ kind, documentId: id }) };
  }
  if (!Object.hasOwn(titles, kind) || input.documentId) fail('حدد نوع التقرير الصحيح.');
  const from = input.from || market.baghdadToday();
  const to = input.to || from;
  if (!date(from) || !date(to) || from > to) fail('حدد فترة التقرير بالتاريخ الصحيح.');
  const staffId = String(input.staffId || '').trim();
  if (staffId && (kind !== 'sales_report' || staffId.length > 120)) fail('فلتر الموظف خاص بتقرير المبيعات.');
  return { kind, from, to, staffId, key: JSON.stringify({ kind, from, to, ...(staffId ? { staffId } : {}) }) };
}

async function snapshot(phone, request) {
  const { kind, id, from, to, staffId } = request;
  if (kind === 'sale') return { kind, data: await market.getSale(phone, id) };
  if (kind === 'purchase') return { kind, data: await purchases.getPurchase(phone, id) };
  let rows = [];
  let details = [];
  const period = { from, to, ...(staffId ? { staffId } : {}) };
  if (kind === 'sales_report') {
    const report = await market.buildReport(phone, period);
    const t = report.totals;
    rows = [row('مبيعات الماركت', money(t.posTotal), true),row('عدد المبيعات', t.posCount),row('مبيعات المساهمين', money(t.partnersTotal)),row('الاسترجاع', money(t.returnsTotal)),row('طلبات التطبيق المكتملة', t.ordersCompleted),row('مبلغ طلبات التطبيق', money(t.ordersTotal)),row('طلبات قيد الانتظار', t.ordersWaiting)];
    details = report.byStaff.map(p => row(p.name, `مبيعات ${money(p.posTotal)} · استرجاع ${money(p.returnsTotal)} · طلبات ${money(p.ordersTotal)}`));
  } else if (kind === 'damage_report') {
    const report = await market.listDamage(phone, period);
    rows = [row('عدد سجلات الإتلاف', report.records.length),row('إجمالي الخسائر', money(report.totalCost), true),row('تكلفة غير معروفة', report.unknownCostCount)];
    details = report.records.map(d => row(d.productName || d.name, `${d.quantity ?? d.qty} · ${money(d.costTotal)} · ${d.reason || ''}`));
  } else if (kind === 'staff_debts_report') {
    const report = await handover.listStaffDebts(phone);
    rows = [row('إجمالي الذمم', money(report.balances.reduce((sum, p) => sum + p.balance, 0)), true)];
    details = report.balances.map(p => row(p.name, `نقص ${money(p.shortages)} · تسديد ${money(p.payments)} · ذمة ${money(p.balance)}`));
  } else if (kind === 'handover_report') {
    const [pending, received] = await Promise.all([handover.listHandovers(phone), handover.listHandovers(phone, {status:'received',from,to})]);
    rows = [row('تسليمات معلقة', pending.length),row('تسليمات مستلمة بالفترة', received.length)];
    details = [...pending, ...received].map(p => row(p.cashierName, `فاتورة ${p.number || p.id} · المتوقع ${money(p.expectedCash)} · المستلم ${money(p.receivedCash)}`));
  } else if (kind === 'purchases_report') {
    const list = (await purchases.listPurchases(phone)).filter(p => p.invoiceDate >= from && p.invoiceDate <= to);
    rows = [row('عدد القوائم', list.length),row('إجمالي القوائم بالدينار', money(list.filter(p => p.currency !== 'USD').reduce((n,p) => n+p.total,0)),true),row('إجمالي القوائم بالدولار', `${list.filter(p => p.currency === 'USD').reduce((n,p) => n+p.total,0).toLocaleString('en-US')} USD`,true)];
    details = list.map(p => row(`${p.invoiceNo || p.id} · ${p.supplierName}`, `${p.total} ${p.currency}`));
  } else if (kind === 'partner_report') {
    const list = await require('./kashier_partners').listPartners(phone);
    rows = [row('عدد المساهمين', list.length)];
    details = list.map(p => row(p.name, `${p.phone || ''} · ${p.isActive === false ? 'متوقف' : 'فعال'}`));
  } else {
    const report = await accounting.report(phone, {from,to,limit:500});
    const s = report.summary;
    if (kind === 'accounting_report') {
      rows = [row('الإيرادات',money(s.income)),row('المصروفات',money(s.expenseTotal)),row('الربح',money(s.profit),true),row('الأصول',money(report.balance.assets)),row('الالتزامات',money(report.balance.liabilities)),row('حقوق الملكية',money(report.balance.equity)),row('قيود بكلفة غير معروفة',report.issues.unknown)];
      details = s.accounts.map(a => row(a.name || a.id,`مدين ${money(a.debit)} · دائن ${money(a.credit)}`));
    } else if (kind === 'cash_report') {
      const c = report.cash;
      rows = [row('رصيد البداية',money(c.opening)),row('المقبوض',money(c.received)),row('المدفوع',money(c.paid)),row('الرصيد',money(c.balance),true)];
    } else if (kind === 'inventory_report') {
      rows = [row('قيمة المخزون',money(report.inventory.value),true),row('تكلفة أصناف غير معروفة',report.inventory.unknown),row('بتاريخ',report.inventory.asOf)];
      details = report.inventory.products.map(p => row(p.name,`كمية ${p.weighed && p.qty != null ? p.qty/1000+' كغم' : p.qty ?? '—'} · قيمة ${money(p.value)}`));
    } else if (kind === 'supplier_report') {
      rows = [row('إجمالي ذمم التجار',money(report.suppliers.reduce((n,p)=>n+p.payable,0)),true)];
      details = report.suppliers.map(p=>row(p.name,`مشتريات ${money(p.purchases)} · مدفوع ${money(p.paid)} · ذمة ${money(p.payable)}`));
    } else if (kind === 'staff_report') {
      rows = [row('عدد الموظفين',report.staff.length)];
      details = report.staff.map(p=>row(p.name,`راتب ${money(p.salary)} · مستحق ${money(p.payable)} · ذمة ${money(p.receivable)}`));
    } else if (kind === 'journal_report') {
      rows = [row('عدد القيود',report.journal.total),row('مجموع المدين',money(s.totalDebit)),row('مجموع الدائن',money(s.totalCredit))];
      let entries = [...report.journal.entries];
      for (let offset=entries.length; offset<report.journal.total; offset=entries.length) {
        const page=await accounting.report(phone,{from,to,limit:500,offset});
        if (!page.journal.entries.length) fail('تغيّرت القيود أثناء إعداد التقرير.');
        entries.push(...page.journal.entries);
      }
      details = entries.map(e=>row(`${e.date} · ${e.description}`,e.lines.map(l=>`${l.account}: ${money(l.debit)} / ${money(l.credit)}`).join(' · ')));
    }
  }
  return {kind:'report',title:titles[kind],from,to,rows,details};
}

module.exports = createPrintBridge({
  deviceTable:'kashier_receipt_print_devices',jobTable:'kashier_receipt_print_jobs',
  keyColumn:'document_key',dataColumn:'document',responseKey:'documentKey',responseData:'document',
  maxCopies:20,kind:'الفواتير',normalize,snapshot,
});
