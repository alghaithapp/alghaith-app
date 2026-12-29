'use strict';

const { assertSupabaseAdmin } = require('./common');
const market = require('./kashier_market');
const posConfig = require('./kashier_pos_config');

const { KashierError } = market;
const CHART = [
  ['cash', 'النقد والصندوق', 'asset'], ['card', 'البنك والبطاقات', 'asset'],
  ['inventory', 'المخزون', 'asset'], ['staffReceivable', 'سلف وذمم الموظفين', 'asset'],
  ['receivable', 'ذمم مدينة أخرى', 'asset'], ['fixedAssets', 'الموجودات الثابتة', 'asset'],
  ['suppliers', 'ذمم التجار', 'liability'], ['partners', 'ذمم المساهمين', 'liability'],
  ['payroll', 'رواتب مستحقة', 'liability'], ['otherPayable', 'ذمم دائنة أخرى', 'liability'],
  ['capital', 'رأس المال', 'equity'], ['drawings', 'المسحوبات الشخصية', 'equity'],
  ['sales', 'إيرادات المبيعات', 'income'], ['commission', 'عمولات المساهمين', 'income'],
  ['returns', 'مردودات المبيعات', 'income'], ['otherIncome', 'إيرادات أخرى', 'income'],
  ['cogs', 'تكلفة البضاعة المباعة', 'expense'], ['damage', 'خسائر الإتلاف', 'expense'], ['inventoryAdjustment', 'فروقات المخزون', 'expense'],
  ['salary', 'الرواتب والأجور', 'expense'], ['rent', 'الإيجار', 'expense'],
  ['utilities', 'الكهرباء والماء والإنترنت', 'expense'], ['transport', 'النقل والشحن', 'expense'],
  ['maintenance', 'الصيانة', 'expense'], ['supplies', 'المستلزمات', 'expense'],
  ['otherExpense', 'مصروفات أخرى', 'expense'],
].map(([id, name, type]) => ({ id, name, type }));
const accounts = new Set(CHART.map((a) => a.id));
const expenses = new Set(CHART.filter((a) => a.type === 'expense' && !['cogs', 'damage', 'salary', 'inventoryAdjustment'].includes(a.id)).map((a) => a.id));
const assets = new Set(['cash', 'card']);
const amount = (value) => Math.round(Number(value || 0));
const day = (value) => {
  if (!value) return '';
  if (/^\d{4}-\d{2}-\d{2}$/.test(String(value))) return String(value);
  const time = new Date(value).getTime();
  return Number.isFinite(time) ? new Date(time + 10800000).toISOString().slice(0, 10) : '';
};
function date(value) {
  const text = String(value || '');
  if (!/^\d{4}-\d{2}-\d{2}$/.test(text) || !Number.isFinite(Date.parse(text)) || new Date(text).toISOString().slice(0, 10) !== text) throw new KashierError('التاريخ غير صحيح.');
  return text;
}
function positive(value) {
  const n = Number(value);
  if (!Number.isSafeInteger(n) || n < 1 || n > 1000000000000) throw new KashierError('المبلغ يجب أن يكون عدداً صحيحاً موجباً بالدينار.');
  return n;
}
function makeLine(account, debit = 0, credit = 0) {
  return { account, debit, credit };
}
function pair(debit, credit, value) {
  const n = amount(value);
  return n > 0 ? [makeLine(debit, n), makeLine(credit, 0, n)] : [];
}
function balanced(lines) {
  return lines.length >= 2 && lines.every((line) => accounts.has(line.account) && Number.isSafeInteger(line.debit) && Number.isSafeInteger(line.credit) && line.debit >= 0 && line.credit >= 0 && Boolean(line.debit) !== Boolean(line.credit))
    && lines.reduce((sum, l) => sum + l.debit - l.credit, 0) === 0;
}
function entry(id, dateValue, kind, description, lines, extra = {}) {
  if (!lines.length) return null;
  if (!balanced(lines)) throw new Error('Unbalanced accounting entry: ' + id);
  return { id, date: dateValue, kind, description, lines, ...extra };
}
const manualKinds = ['expense','otherIncome','salaryAccrual','salaryPaid','salaryPayment','advance','advanceRepayment','salaryOffset','salaryDeduction','capital','withdrawal','transfer','assetPurchase','opening','journal','reversal'];
function manualEntry(input, actor, staff = []) {
  const id = String(input.id || '');
  if (!/^[A-Za-z0-9_-]{8,100}$/.test(id)) throw new KashierError('معرف العملية غير صحيح.');
  const postedOn = date(input.date);
  if (postedOn > market.baghdadToday()) throw new KashierError('لا يمكن ترحيل قيد بتاريخ مستقبلي.');
  const kind = String(input.kind || '');
  if (!manualKinds.includes(kind) || kind === 'reversal') throw new KashierError('نوع العملية غير صحيح.');
  const description = String(input.description || '').trim();
  if (!description || description.length > 300) throw new KashierError('اكتب بيان العملية (حتى 300 حرف).');
  const staffId = String(input.staffId || '');
  const staffKinds = ['salaryAccrual','salaryPaid','salaryPayment','advance','advanceRepayment','salaryOffset','salaryDeduction'];
  if (staffKinds.includes(kind) && !staff.some((s) => s.id === staffId)) throw new KashierError('اختر الموظف.');
  const account = String(input.paymentAccount || 'cash');
  if (!assets.has(account)) throw new KashierError('اختر الصندوق أو البنك.');
  const n = ['opening','journal'].includes(kind) ? 0 : positive(input.amount);
  let lines;
  switch (kind) {
    case 'expense':
      if (!expenses.has(input.category)) throw new KashierError('اختر بند المصروف.');
      lines = pair(input.category, account, n); break;
    case 'otherIncome': lines = pair(account,'otherIncome',n); break;
    case 'salaryAccrual': lines = pair('salary','payroll',n); break;
    case 'salaryPaid': lines = pair('salary',account,n); break;
    case 'salaryPayment': lines = pair('payroll',account,n); break;
    case 'advance': lines = pair('staffReceivable',account,n); break;
    case 'advanceRepayment': lines = pair(account,'staffReceivable',n); break;
    case 'salaryOffset': lines = pair('payroll','staffReceivable',n); break;
    case 'salaryDeduction': lines = pair('payroll','salary',n); break;
    case 'capital': lines = pair(account,'capital',n); break;
    case 'withdrawal': lines = pair('drawings',account,n); break;
    case 'transfer': lines = pair(account === 'cash' ? 'card' : 'cash', account,n); break;
    case 'assetPurchase': lines = pair('fixedAssets',account,n); break;
    default:
      if (!Array.isArray(input.lines) || input.lines.length > 50) throw new KashierError('أدخل سطور القيد.');
      lines = input.lines.map((l) => makeLine(String(l.account), l.debit ? positive(l.debit) : 0, l.credit ? positive(l.credit) : 0));
      if (kind === 'opening' && lines.some((l) => CHART.find((a) => a.id === l.account)?.type === 'income' || CHART.find((a) => a.id === l.account)?.type === 'expense')) throw new KashierError('الرصيد الافتتاحي للحسابات الدائمة فقط.');
  }
  if (!balanced(lines)) throw new KashierError('القيد غير متوازن. مجموع المدين يجب أن يساوي مجموع الدائن.');
  return entry(id, postedOn, kind, description, lines, {
    source: 'manual', staffId: staffId || null, staffName: staff.find((s) => s.id === staffId)?.displayName || '',
    actor: actor?.name || 'المدير', createdAt: new Date().toISOString()
  });
}
async function queryRows(table, phone, column, cutoff) {
  const rows = [];
  for (let offset = 0; ; offset += 500) {
    let q = assertSupabaseAdmin().from(table).select('*').eq('merchant_phone', phone);
    if (column && cutoff) q = q.lt(column, cutoff);
    const { data, error } = await q.order(column || 'created_at',{ascending:true}).order('id',{ascending:true}).range(offset,offset+499);
    if (error) throw error;
    rows.push(...(data || []));
    if (!data || data.length < 500) return rows;
  }
}
const cfgEntries = (config) => Array.isArray(config?.accounting?.entries) ? config.accounting.entries : [];
async function postEntry(phone, input, actor) {
  const store = await market.requirePosStore(phone);
  const staff = await market.listStaff(store.phone);
  const record = manualEntry(input, actor, staff);
  return market.updatePosConfig(store.phone, (config) => {
    const accounting = config.accounting ||= {};
    const records = accounting.entries ||= [];
    const existing = records.find((r) => r.id === record.id);
    if (existing) {
      if (existing.date !== record.date || existing.kind !== record.kind || existing.description !== record.description || existing.staffId !== record.staffId || JSON.stringify(existing.lines) !== JSON.stringify(record.lines)) throw new KashierError('معرف العملية مستخدم لعملية مختلفة.',409);
      return existing;
    }
    if (record.kind === 'opening' && records.some(r => r.kind === 'opening' && r.date !== record.date)) throw new KashierError('قيود الأرصدة الافتتاحية يجب أن تكون في نفس اليوم.');
    records.push(record);
    return record;
  });
}
async function reverseEntry(phone, input, actor) {
  const store = await market.requirePosStore(phone);
  const id = String(input.id || '');
  const reason = String(input.reason || '').trim();
  const when = date(input.date);
  if (!reason || reason.length > 300 || when > market.baghdadToday()) throw new KashierError('اكتب سبب العكس والتاريخ الصحيح.');
  return market.updatePosConfig(store.phone, (config) => {
    const records = config.accounting?.entries || [];
    const original = records.find((r) => r.id === id);
    if (!original || original.kind === 'reversal') throw new KashierError('القيد اليدوي غير موجود.',404);
    const found = records.find((r) => r.reverses === id);
    if (found) return found;
    if (when < original.date) throw new KashierError('تاريخ العكس قبل القيد.');
    const reversal = entry('reverse-' + id, when, 'reversal', reason, original.lines.map((l) => makeLine(l.account,l.credit,l.debit)), {source:'manual',reverses:id,staffId:original.staffId,staffName:original.staffName,actor:actor?.name || 'المدير',createdAt:new Date().toISOString()});
    records.push(reversal); return reversal;
  });
}

function buildLedger(data, config = {}) {
  const journal = [];
  const issues = [];
  const source = (e) => { if (e) journal.push(e); };
  const purchases = new Map(data.purchases.map((p) => [String(p.id),p]));
  const suppliers = new Map(data.suppliers.map((s) => [String(s.id),s.name]));
  const history = new Map();
  for (const row of data.items) {
    const p = purchases.get(String(row.purchase_id));
    const at = row.created_at || p?.created_at;
    if (!p || !at || !(Number(row.unit_cost) > 0 || (Number(row.unit_cost) === 0 && row.price_mode === 'free_new'))) continue;
    const historicalProduct = String(row.merge_data?.originalProductId || row.product_id);
    const list = history.get(historicalProduct) || [];
    list.push({ at: new Date(at).getTime(), cost: amount(row.merge_data?.originalUnitCost ?? row.unit_cost) });
    history.set(historicalProduct, list);
  }
  for (const list of history.values()) list.sort((a,b) => a.at - b.at);
  const costAt = (id, at, qty, weighed) => {
    const list = history.get(String(id));
    const found = list?.findLast((i) => i.at <= new Date(at).getTime());
    return found ? amount(found.cost * Number(qty) / (weighed ? 1000 : 1)) : null;
  };
  for (const p of data.purchases) {
    const d = day(p.invoice_date);
    const value = amount(Number(p.total_iqd) > 0 ? p.total_iqd : p.currency === 'USD' ? Number(p.total)*Number(p.exchange_rate) : p.total);
    const name = suppliers.get(String(p.supplier_id)) || 'تاجر';
    source(entry('purchase:'+p.id,d,'purchase','شراء — '+name,pair('inventory','suppliers',value),{source:'purchase',subject:name,supplierId:p.supplier_id,sourceId:p.id,currency:p.currency||'IQD',originalAmount:Number(p.total||0)}));
    if (p.payment_type === 'cash') source(entry('purchase-cash:'+p.id,d,'supplierPayment','تسديد نقدي — '+name,pair('suppliers','cash',value),{source:'purchase',subject:name,supplierId:p.supplier_id,sourceId:p.id}));
  }
  for (const pay of data.payments) {
    const p = purchases.get(String(pay.purchase_id));
    if (!p || p.payment_type === 'cash') continue;
    const value = amount(Number(pay.amount) * (p.currency === 'USD' ? Number(p.exchange_rate) : 1));
    const name = suppliers.get(String(p.supplier_id)) || 'تاجر';
    source(entry('payment:'+pay.id,day(pay.paid_on),'supplierPayment','تسديد — '+name,pair('suppliers','cash',value),{source:'payment',subject:name,supplierId:p.supplier_id,sourceId:pay.id,currency:p.currency||'IQD',originalAmount:Number(pay.amount)}));
  }
  for (const s of data.sales) {
    const d = day(s.created_at);
    const items = Array.isArray(s.items) ? s.items : [];
    const total = amount(s.total);
    const partnerTotal = amount(s.partners_total ?? items.filter(l=>l.partnerId).reduce((n,l)=>n+posConfig.lineAmount(l),0));
    const commission = items.filter(l=>l.partnerId).reduce((n,l)=>n+amount(posConfig.lineAmount(l)*Number(l.commissionPct||0)/100),0);
    const own = total-partnerTotal;
    const lines = total > 0 ? [makeLine(s.payment_method==='card'?'card':'cash',total)] : [];
    if (own > 0) lines.push(makeLine('sales',0,own));
    else if (own < 0) lines.push(makeLine('sales',-own));
    if (commission > 0) lines.push(makeLine('commission',0,commission));
    if (partnerTotal > commission) lines.push(makeLine('partners',0,partnerTotal-commission));
    source(entry('sale:'+s.id,d,'sale','فاتورة بيع — '+(s.cashier_name||''),lines,{source:'sale',sourceId:s.id,staffId:s.staff_id||null,staffName:s.cashier_name||''}));
    let known=0,estimated=0,unknown=0;
    for (const l of items.filter(l=>!l.partnerId)) {
      if (l.costTotal !== undefined && l.costTotal !== null && Number(l.costTotal)>=0) known+=amount(l.costTotal);
      else {
        const value=costAt(l.productId,s.created_at,l.qty,l.weighed);
        if(value===null) unknown++; else estimated+=value;
      }
    }
    if (unknown || estimated) issues.push({date:d,sourceId:s.id,kind:'saleCost',unknown,estimated:!!estimated});
    source(entry('cogs:'+s.id,d,'costOfSale','تكلفة فاتورة البيع',pair('cogs','inventory',known+estimated),{source:'sale',sourceId:s.id,estimated:estimated>0,unknown}));
  }
  for (const r of data.orders || []) {
    const payload=r.order_payload || {};
    if (payload.posEnabled !== true || payload.codConfirmed !== true || !['completed','cash_received'].includes(r.status_key || payload.statusKey)) continue;
    const at=payload.codConfirmedAt || payload.deliveredAt || r.updated_at || r.created_at;
    const d=day(at);
    const value=amount(payload.itemsSubtotalIqd ?? payload.price);
    source(entry('app-sale:'+r.id,d,'appSale','طلب تطبيق الغيث — '+String(payload.orderNumber||r.id),pair('cash','sales',value),{source:'appOrder',sourceId:r.id,estimated:!payload.codConfirmedAt}));
    let cost=0,unknown=0;
    const lines=Array.isArray(payload.lineItems)?payload.lineItems:[];
    for(const line of lines){
      const qty=Number(line.quantity??line.qty??0),id=line.productId??line.id;
      const n=qty>0&&id?costAt(id,at,qty,Boolean(line.weighed)):null;
      if(n===null)unknown++;else cost+=n;
    }
    if(!lines.length)unknown++;
    issues.push({date:d,sourceId:r.id,kind:'appSaleCost',unknown,estimated:true});
    source(entry('app-cost:'+r.id,d,'costOfSale','تكلفة طلب التطبيق',pair('cogs','inventory',cost),{source:'appOrder',sourceId:r.id,estimated:true,unknown}));
  }
  const productById=new Map(data.products.map(p=>[String(p.id),p]));
  for (const r of data.returns) {
    const d=day(r.created_at);
    source(entry('return:'+r.id,d,'return','استرجاع — '+(r.product_name||''),pair('returns','cash',r.amount),{source:'return',sourceId:r.id,staffId:r.staff_id||null,staffName:r.cashier_name||''}));
    if(r.cancelled_at) source(entry('return-reversal:'+r.id,day(r.cancelled_at),'reversal','إلغاء استرجاع — '+(r.product_name||''),pair('cash','returns',r.amount),{source:'return',sourceId:r.id,reverses:'return:'+r.id,staffId:r.staff_id||null,staffName:r.cashier_name||'',actor:r.cancelled_by||'',reason:r.cancellation_reason||''}));
    const product=productById.get(String(r.product_id));
    const weighed=Boolean(product?.scaleCode);
    const snapshot=config.accounting?.returnCosts?.[r.id];
    const recordedCost=r.cost_total ?? snapshot?.value;
    const value=recordedCost ?? costAt(r.product_id,r.created_at,r.qty,weighed);
    if(value===null&&!r.cancelled_at) issues.push({date:d,sourceId:r.id,kind:'returnCost',unknown:1,estimated:false});
    else if(value!==null) {
      if (recordedCost==null&&!r.cancelled_at) issues.push({date:d,sourceId:r.id,kind:'returnCost',unknown:0,estimated:true});
      source(entry('return-cost:'+r.id,d,'returnCost','إعادة تكلفة المرتجع للمخزون',pair('inventory','cogs',value),{source:'return',sourceId:r.id,estimated:recordedCost==null}));
      if(r.cancelled_at)source(entry('return-cost-reversal:'+r.id,day(r.cancelled_at),'reversal','عكس تكلفة المرتجع الملغى',pair('cogs','inventory',value),{source:'return',sourceId:r.id,reverses:'return-cost:'+r.id,estimated:recordedCost==null}));

    }
  }
  for (const r of data.damage) {
    const d=day(r.created_at);
    if (r.cost_total==null) issues.push({date:d,sourceId:r.id,kind:'damageCost',unknown:1,estimated:false});
    else source(entry('damage:'+r.id,d,'damage','إتلاف — '+(r.product_name||''),pair('damage','inventory',r.cost_total),{source:'damage',sourceId:r.id}));
  }
  for (const r of data.staffDebts) {
    const shortage=r.kind==='shortage';
    source(entry('staff-debt:'+r.id,day(r.created_at),shortage?'shortage':'staffPayment',r.note||(shortage?'نقص صندوق':'تسديد ذمة'),pair(shortage?'staffReceivable':'cash',shortage?'cash':'staffReceivable',r.amount),{source:'staffDebt',sourceId:r.id,staffId:r.staff_id,staffName:r.cashier_name||''}));
  }
  for (const r of data.settlements) source(entry('partner-settlement:'+r.id,day(r.created_at),'partnerSettlement','تسوية مساهم',pair('partners','cash',r.net),{source:'partnerSettlement',sourceId:r.id,subject:String(r.partner_id||'')}));
  for (const r of config.accounting?.inventoryAdjustments || []) {
    if (r.value === null || r.value === undefined) issues.push({date:r.date,sourceId:r.id,kind:'inventoryAdjustment',unknown:1,estimated:false});
    else source(entry('stock-adjustment:'+r.id,r.date,'inventoryAdjustment',r.reason+' — '+r.name,r.value>0?pair('inventory','inventoryAdjustment',r.value):pair('inventoryAdjustment','inventory',-r.value),{source:'stockAdjustment',sourceId:r.id,actor:r.actor}));
  }
  for (const record of cfgEntries(config)) if (balanced(record.lines)) journal.push(record);
  return { journal: journal.filter(e=>e.date).sort((a,b)=>a.date.localeCompare(b.date)||a.id.localeCompare(b.id)), issues };
}

function summarize(journal) {
  const totals = new Map(CHART.map(a=>[a.id,{...a,debit:0,credit:0}]));
  for(const e of journal) for(const l of e.lines){const account=totals.get(l.account);account.debit+=l.debit;account.credit+=l.credit;}
  const rows=[...totals.values()].map(a=>({...a,balance:a.type==='asset'||a.type==='expense'?a.debit-a.credit:a.credit-a.debit}));
  const byId=Object.fromEntries(rows.map(a=>[a.id,a.balance]));
  const totalDebit=rows.reduce((n,a)=>n+a.debit,0),totalCredit=rows.reduce((n,a)=>n+a.credit,0);
  const income=rows.filter(a=>a.type==='income').reduce((n,a)=>n+a.balance,0);
  const expenses=rows.filter(a=>a.type==='expense').reduce((n,a)=>n+a.balance,0);
  const assets=rows.filter(a=>a.type==='asset').reduce((n,a)=>n+a.balance,0);
  const liabilities=rows.filter(a=>a.type==='liability').reduce((n,a)=>n+a.balance,0);
  const equity=rows.filter(a=>a.type==='equity').reduce((n,a)=>n+a.balance,0);
  return {accounts:rows,byId,totalDebit,totalCredit,income,expenseTotal:expenses,profit:income-expenses,assets,liabilities,equity:equity+income-expenses};
}

async function report(phone, input={}) {
  const store=await market.requirePosStore(phone);
  const from=date(input.from||market.baghdadToday().slice(0,7)+'-01'),to=date(input.to||market.baghdadToday());
  if(from>to||to>market.baghdadToday()) throw new KashierError('الفترة غير صحيحة.');
  const tomorrow=new Date(Date.parse(to)+86400000).toISOString().slice(0,10);
  const cutoff=new Date(Date.parse(to+'T21:00:00Z')).toISOString();
  const [sales,purchases,items,payments,returns,damage,staffDebts,settlements,suppliers,products,staff,shifts,orders]=await Promise.all([
    queryRows('kashier_pos_sales',store.phone,'created_at',cutoff),
    queryRows('kashier_purchases',store.phone,'invoice_date',tomorrow),
    queryRows('kashier_purchase_items',store.phone,'created_at',cutoff),
    queryRows('kashier_purchase_payments',store.phone,'paid_on',tomorrow),
    queryRows('kashier_returns',store.phone,'created_at',cutoff),
    queryRows('kashier_product_damage',store.phone,'created_at',cutoff),
    queryRows('kashier_staff_debts',store.phone,'created_at',cutoff),
    queryRows('kashier_partner_settlements',store.phone,'created_at',cutoff),
    queryRows('kashier_suppliers',store.phone),
    market.listStoreProducts(store.phone,{maintenance:false}), market.listStaff(store.phone),
    queryRows('kashier_shifts',store.phone,'opened_at',cutoff),
    queryRows('customer_orders',store.phone,'created_at',cutoff),
  ]);
  const {journal,issues}=buildLedger({sales,purchases,items,payments,returns,damage,staffDebts,settlements,suppliers,products,orders},store.config);
  const dated=journal.filter(e=>e.date<=to);
  const openingDate=dated.find(e=>e.kind==='opening'&&!dated.some(r=>r.reverses===e.id))?.date||null;
  const all=dated.filter(e=>!openingDate||e.date>=openingDate);
  const period=all.filter(e=>e.date>=from);
  const balance=summarize(all),summary=summarize(period);
  const valued=products.map(p=>({id:p.id,name:p.nameAr,qty:p.stockQuantity,weighed:!!p.scaleCode,cost:p.costPrice??null,value:p.stockQuantity!==null&&p.costPrice!=null?amount((Math.min(p.stockQuantity,p.nextPrice?.oldQtyLeft??p.stockQuantity)*p.costPrice+Math.max(0,p.stockQuantity-(p.nextPrice?.oldQtyLeft??p.stockQuantity))*(p.nextPrice?.cost??p.costPrice))/(p.scaleCode?1000:1)):null}));
  const inventoryValue=valued.reduce((n,p)=>n+(p.value||0),0);
  const staffAccounts=staff.map(s=>{
    const rows=all.filter(e=>e.staffId===s.id);
    const values=summarize(rows).byId;
    return {id:s.id,name:s.displayName,role:s.role,active:s.isActive,receivable:values.staffReceivable,payable:values.payroll,salary:summarize(rows.filter(e=>e.date>=from)).byId.salary};
  });
  const supplierAccounts=suppliers.map(s=>{
    const entries=all.filter(e=>String(e.supplierId||'')===String(s.id));
    const lines=entries.flatMap(e=>e.lines).filter(l=>l.account==='suppliers');
    const payable=lines.reduce((n,l)=>n+l.credit-l.debit,0);
    const purchasesValue=period.filter(e=>e.kind==='purchase'&&String(e.supplierId||'')===String(s.id)).flatMap(e=>e.lines).filter(l=>l.account==='inventory').reduce((n,l)=>n+l.debit,0);
    return {id:s.id,name:s.name,phone:s.phone||'',payable,purchases:purchasesValue,paid:period.filter(e=>e.kind==='supplierPayment'&&String(e.supplierId||'')===String(s.id)).flatMap(e=>e.lines).filter(l=>l.account==='suppliers').reduce((n,l)=>n+l.debit,0)};
  });
  const openingRecorded=!!openingDate;
  const periodIssues=issues.filter(i=>i.date>=from&&i.date<=to&&(!openingDate||i.date>=openingDate));
  const offset=Math.max(0,Math.min(10000000,Number.parseInt(input.offset||0,10)||0));
  const limit=Math.max(1,Math.min(500,Number.parseInt(input.limit||100,10)||100));
  const account=String(input.account||'');
  const kind=String(input.kind||'');
  const subjectId=String(input.subjectId||'');
  const filtered=period.filter(e=>(!account||e.lines.some(l=>l.account===account))&&(!kind||e.kind===kind)&&(!subjectId||String(e.staffId||'')===subjectId||String(e.supplierId||'')===subjectId));
  const ordered=[...filtered].reverse();
  const cash=period.filter(e=>e.lines.some(l=>l.account==='cash'||l.account==='card'));
  return {from,to,summary,balance,openingRecorded,openingDate,issues:{unknown:periodIssues.reduce((n,i)=>n+i.unknown,0),estimated:periodIssues.filter(i=>i.estimated).length,allUnknown:issues.filter(i=>i.date<=to).reduce((n,i)=>n+i.unknown,0)},
    sourceCounts:{sales:period.filter(e=>e.kind==='sale').length,appSales:period.filter(e=>e.kind==='appSale').length,purchases:period.filter(e=>e.kind==='purchase').length,returns:period.filter(e=>e.kind==='return'&&!period.some(r=>r.reverses===e.id)).length,damage:period.filter(e=>e.kind==='damage').length},
    inventory:{value:inventoryValue,unknown:valued.filter(p=>p.qty>0&&p.cost===null).length,products:valued,asOf:market.baghdadToday()},
    staff:staffAccounts,suppliers:supplierAccounts,staffHandover:shifts.filter(s=>s.received_at&&day(s.received_at)>=from&&day(s.received_at)<=to).map(s=>({id:s.id,name:s.cashier_name,date:day(s.received_at),cash:amount(s.received_cash)})),
    cash:{opening:summarize(all.filter(e=>e.date<from)).byId.cash,received:cash.flatMap(e=>e.lines).filter(l=>l.account==='cash').reduce((n,l)=>n+l.debit,0),paid:cash.flatMap(e=>e.lines).filter(l=>l.account==='cash').reduce((n,l)=>n+l.credit,0),balance:balance.byId.cash},
    journal:{total:filtered.length,offset,limit,entries:ordered.slice(offset,offset+limit)},manualCount:period.filter(e=>e.source==='manual').length};
}

module.exports={CHART,manualKinds,manualEntry,buildLedger,summarize,postEntry,reverseEntry,report,balanced};
