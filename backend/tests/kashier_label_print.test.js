'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const { randomUUID } = require('node:crypto');
const common = require('../supabase_repo/common');
const market = require('../supabase_repo/kashier_market');
const tables = { kashier_label_print_devices: [], kashier_label_print_jobs: [], kashier_receipt_print_devices: [], kashier_receipt_print_jobs: [] };
class Query {
  constructor(table) { this.table = table; this.filters = []; this.action = 'select'; }
  select() { return this; }
  eq(key,value) { this.filters.push(row => row[key] === value); return this; }
  not(key,operator,value) { assert.equal(operator,"like"); this.filters.push(row => !String(row[key]).startsWith(value.slice(0,-1))); return this; }
  order() { return this; }
  limit(n) { this.max = n; return this; }
  insert(value) { this.value = value; this.action = 'insert'; return this; }
  upsert(value) { this.value = value; this.action = 'upsert'; return this; }
  update(value) { this.value = value; this.action = 'update'; return this; }
  delete() { this.action = 'delete'; return this; }
  single() { this.one = true; return this; }
  maybeSingle() { this.one = true; return this; }
  then(resolve,reject) {
    try {
      const rows = tables[this.table];
      let matched = rows.filter(row => this.filters.every(f => f(row)));
      if (this.action === 'insert') {
        if (rows.some(row => row.id === this.value.id && row.merchant_phone === this.value.merchant_phone)) return resolve({error:{code:'23505'}});
        const row = {status:'pending',submitted_copies:0,created_at:new Date().toISOString(),...this.value}; rows.push(row); matched = [row];
      } else if (this.action === 'upsert') {
        const i = rows.findIndex(row => row.merchant_phone === this.value.merchant_phone);
        if (i < 0) rows.push(this.value); else rows[i] = this.value;
        matched = [this.value];
      } else if (this.action === 'update') matched.forEach(row => Object.assign(row,this.value));
      else if (this.action === 'delete') { for (const row of matched) rows.splice(rows.indexOf(row),1); }
      if (this.max !== undefined) matched = matched.slice(0,this.max);
      return resolve({data:structuredClone(this.one ? matched[0] || null : matched),error:null});
    } catch (error) { return reject(error); }
  }
}
common.assertSupabaseAdmin = () => ({from:table => new Query(table)});
market.requirePosStore = async phone => ({phone});
market.getStoreProduct = async (_phone,id) => ({id, nameAr:'حليب', barcode:id === 'missing' ? '' : '2000000000015', price:1000, wholesalePrice:900});
const bridge = require('../supabase_repo/kashier_label_print');
const receipts = require('../supabase_repo/kashier_receipt_print');

test('receipt bridge is separate, snapshots real records and claims only once', async () => {
  const phone = 'receipt-test-store';
  market.getSale = async (_phone,id) => ({id,total:1750,items:[]});
  const labelDevice = await bridge.pair(phone,{printer:'Labels'});
  const receiptDevice = await receipts.pair(phone,{printer:'Receipt'});
  assert.notEqual(labelDevice.deviceId,receiptDevice.deviceId);
  assert.equal((await bridge.deviceStatus(phone)).printer,'Labels');
  assert.equal((await receipts.deviceStatus(phone)).printer,'Receipt');
  const input = {id:randomUUID(),kind:'sale',documentId:'sale-1',copies:2};
  const queued = await receipts.queue(phone,input);
  assert.equal(queued.document.data.total,1750);
  assert.equal((await receipts.queue(phone,input)).id,queued.id);
  await assert.rejects(receipts.queue(phone,{...input,documentId:'sale-2'}),/مختلفة/);
  await assert.rejects(receipts.claim(phone,{...labelDevice,printer:'Receipt'}),/غير مربوط/);
  const claims=await Promise.all([receipts.claim(phone,{...receiptDevice,printer:'Receipt'}),receipts.claim(phone,{...receiptDevice,printer:'Receipt'})]);
  assert.equal(claims.filter(c=>c.job).length,1);
  assert.equal((await receipts.report(phone,{...receiptDevice,id:input.id,ok:true,submittedCopies:2})).status,'submitted');
  assert.equal((await receipts.report(phone,{...receiptDevice,id:input.id,ok:false,submittedCopies:0})).status,'submitted');
  assert.equal((await bridge.claim(phone,{...labelDevice,printer:'Labels'})).job,null);
  await assert.rejects(receipts.status('other-store',input.id),/غير موجود/);
  const purchases = require('../supabase_repo/kashier_purchases');
  purchases.getPurchase = async (_phone,id) => ({id,invoiceNo:'42',total:2500,items:[]});
  const purchase = await receipts.queue(phone,{id:randomUUID(),kind:'purchase',documentId:'list-1',copies:1});
  assert.equal(purchase.document.kind,'purchase');
  assert.equal(purchase.document.data.total,2500);
  market.buildReport = async () => ({totals:{posTotal:1000,posCount:1,partnersTotal:0,returnsTotal:0,ordersCompleted:0,ordersTotal:0,ordersWaiting:0},byStaff:[]});
  const report = await receipts.queue(phone,{id:randomUUID(),kind:'sales_report',from:'2026-12-01',to:'2026-12-28',copies:1});
  assert.equal(report.document.kind,'report');
  assert.equal(report.document.rows[0].value,'1,000 د.ع');
  await assert.rejects(receipts.queue(phone,{id:randomUUID(),kind:'sales_report',from:'2026-02-31',copies:1}),/فترة/);
});

test('approved label requests use selected device, atomic claim and idempotent reporting', async () => {
  const phone = 'test-store';
  const id = randomUUID();
  await assert.rejects(bridge.queue(phone,{id,productId:'milk',copies:3}), /اربط/);
  const paired = await bridge.pair(phone,{printer:'Label printer'});
  assert.notEqual(tables.kashier_label_print_devices[0].token_hash,paired.token);
  assert.equal((await bridge.deviceStatus(phone)).online,true);
  await assert.rejects(bridge.queue(phone,{id:randomUUID(),productId:'missing',copies:3}), /بلا باركود/);
  await assert.rejects(bridge.queue(phone,{id:randomUUID(),productId:'milk',copies:5001}), /عدد/);
  const input = {id,productId:'milk',copies:30};
  const first = await bridge.queue(phone,input);
  assert.equal(first.status,'pending');
  const duplicate = await bridge.queue(phone,input);
  assert.equal(duplicate.id,first.id);
  assert.equal(tables.kashier_label_print_jobs.length,1);
  await assert.rejects(bridge.queue(phone,{...input,copies:31}),/مختلفة/);
  await assert.rejects(bridge.claim(phone,{...paired,token:'0'.repeat(64),printer:'Label printer'}),/غير مربوط/);
  await assert.rejects(bridge.claim(phone,{...paired,printer:'Other printer'}),/تغيّرت/);
  const claims = await Promise.all([bridge.claim(phone,{...paired,printer:'Label printer'}),bridge.claim(phone,{...paired,printer:'Label printer'})]);
  assert.equal(claims.filter(c=>c.job).length,1);
  const job = claims.find(c=>c.job).job;
  assert.equal(job.product.barcode,'2000000000015');
  assert.equal(job.copies,30);
  assert.equal((await bridge.claim(phone,{...paired,printer:'Label printer'})).job,null);
  await assert.rejects(bridge.report(phone,{...paired,id,ok:true,submittedCopies:29}),/غير صالحة/);
  const report = await bridge.report(phone,{...paired,id,ok:true,submittedCopies:30});
  assert.equal(report.status,'submitted');
  assert.equal((await bridge.report(phone,{...paired,id,ok:false,submittedCopies:0})).status,'submitted');
  assert.equal((await bridge.status(phone,id)).submittedCopies,30);
  await assert.rejects(bridge.status('different-store',id),/غير موجود/);
  const second = await bridge.queue(phone,{id:randomUUID(),productId:'milk',copies:500});
  await bridge.claim(phone,{...paired,printer:'Label printer'});
  const uncertain = await bridge.report(phone,{...paired,id:second.id,ok:false,submittedCopies:100,error:'Printer stopped'});
  assert.equal(uncertain.status,'review_required');
  assert.equal(uncertain.submittedCopies,100);
  assert.equal((await bridge.claim(phone,{...paired,printer:'Label printer'})).job,null);
  await bridge.unpair(phone,paired);
  assert.equal((await bridge.deviceStatus(phone)).paired,false);
});


test('shelf sample is isolated from legacy clients and batch excludes the 36 specified products', async () => {
  const phone = 'shelf-store';
  market.listStoreProductsByIds = async (_phone,ids) => ids.map(id => ({ id,nameAr:id,barcode:'123456',price:12000,wholesalePrice:10000 }));
  const paired=await bridge.pair(phone,{printer:'HPRT SL32BT'});
  const sample={id:randomUUID(),kind:'shelf',productIds:['sample'],copies:1};
  const queued=await bridge.queue(phone,sample);
  assert.deepEqual(queued.product.labels,[{id:'sample',nameAr:'sample',price:12000,wholesalePrice:10000}]);
  assert.equal(queued.product.heightMm,20);
  assert.equal((await bridge.claim(phone,{...paired,printer:'HPRT SL32BT'})).job,null);
  const claim=await bridge.claim(phone,{...paired,printer:'HPRT SL32BT',shelfLabels:true});
  assert.equal(claim.job.id,sample.id);
  assert.equal((await bridge.claim(phone,{...paired,printer:'HPRT SL32BT',shelfLabels:true})).job,null);
  await bridge.report(phone,{...paired,id:sample.id,ok:true,submittedCopies:1});
  const excluded=Array.from({length:36},(_,i)=>'exclude-'+i);
  const batch={id:randomUUID(),kind:'shelf',productIds:['a','b',...excluded],excludeProductIds:excluded,copies:2,sampleJobId:sample.id,confirmed:true};
  await assert.rejects(bridge.queue(phone,{...batch,confirmed:false}));
  const job=await bridge.queue(phone,batch);
  assert.deepEqual(job.product.labels.map(p=>p.id),['a','b']);
  assert.equal((await bridge.queue(phone,batch)).id,job.id);
});


test('optional shelf barcode is explicitly matched to a compatible cashier', async()=>{
  const phone='shelf-barcode-store';
  market.listStoreProductsByIds=async(_phone,ids)=>ids.map(id=>({id,nameAr:id,barcode:id==='missing'?'':'2000000000015',price:10000,wholesalePrice:8000}));
  const paired=await bridge.pair(phone,{printer:'HPRT SL32BT'});
  const noCode=await bridge.queue(phone,{id:randomUUID(),kind:'shelf',productIds:['missing'],copies:1});
  assert.equal(noCode.product.labels[0].barcode,undefined);
  await bridge.claim(phone,{...paired,printer:'HPRT SL32BT',shelfLabels:true});
  await assert.rejects(bridge.queue(phone,{id:randomUUID(),kind:'shelf',productIds:['missing'],copies:1,showBarcode:true}));
  const withCode=await bridge.queue(phone,{id:randomUUID(),kind:'shelf',productIds:['sample'],copies:1,showBarcode:true});
  assert.equal(withCode.product.labels[0].barcode,'2000000000015');
  assert.equal((await bridge.claim(phone,{...paired,printer:'HPRT SL32BT',shelfLabels:true})).job,null);
  assert.equal((await bridge.claim(phone,{...paired,printer:'HPRT SL32BT',shelfLabelsV2:true})).job.id,withCode.id);
});
