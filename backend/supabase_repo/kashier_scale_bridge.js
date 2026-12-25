'use strict';

const { createHash, randomBytes, timingSafeEqual } = require('node:crypto');
const market = require('./kashier_market');

function catalogRevision(products) {
  return createHash('sha256').update(JSON.stringify(products)).digest('hex');
}

async function getCatalog(phone) {
  const store = await market.requirePosStore(phone);
  const products = (await market.listStoreProducts(store.phone))
    .filter(p => p.scaleCode && !p.partnerId)
    .map(p => ({ id: String(p.id), scaleCode: String(p.scaleCode), name: String(p.nameAr || '').trim(), price: Number(p.price) }))
    .sort((a, b) => a.scaleCode.localeCompare(b.scaleCode));
  const revision = catalogRevision(products);
  const saved = (await market.requirePosStore(store.phone)).config?.scaleBridge || null;
  const online = !!saved && Date.now() - Date.parse(saved.checkedAt) < 180_000;
  const synchronized = saved?.revision === revision && saved?.verified === products.length && !saved?.error;
  return { products, revision, bridge: saved ? { ...saved, online, synchronized } : null };
}

async function reportSync(phone, input = {}) {
  const store = await market.requirePosStore(phone);
  const catalog = await getCatalog(store.phone);
  const { serial, revision, verified } = input;
  if (typeof serial !== 'string' || !/^[A-Za-z0-9._-]{1,80}$/.test(serial)) throw new market.KashierError('رقم الميزان التسلسلي غير صحيح.');
  if (revision !== catalog.revision) throw new market.KashierError('تغيّرت قائمة الميزان. أعد المزامنة.', 409);
  if (input.ok === true && (!Number.isInteger(verified) || verified !== catalog.products.length)) {
    throw new market.KashierError('عدد الأصناف المؤكدة لا يطابق قائمة الميزان.');
  }
  return market.updatePosConfig(store.phone, config => {
    if (input.token && (config.scaleBridgePairing?.serial !== serial || config.scaleBridgePairing?.hash !== tokenHash(input.token))) {
      throw new market.KashierError('تم إلغاء ربط هذا الميزان.', 403);
    }
    const previous = config.scaleBridge;
    const checkedAt = new Date().toISOString();
    if (previous?.serial && previous.serial !== serial && input.ok !== true) {
      throw new market.KashierError('لم يتم التحقق من الميزان الجديد.', 409);
    }
    const next = {
      serial, checkedAt,
      revision: input.ok === true ? revision : previous?.serial === serial ? previous.revision : null,
      verified: input.ok === true ? verified : previous?.serial === serial ? previous.verified : 0,
      error: input.ok === true ? null : String(input.error || 'تعذّر الاتصال بالميزان.').slice(0, 300),
      lastVerifiedAt: input.ok === true ? checkedAt : previous?.serial === serial ? previous.lastVerifiedAt : null,
    };
    config.scaleBridge = next;
    return next;
  });
}


const tokenHash = token => createHash('sha256').update(token).digest('hex');
async function pair(phone, serial) {
  if (typeof serial !== 'string' || !/^[A-Za-z0-9._-]{1,80}$/.test(serial)) throw new market.KashierError('رقم الميزان التسلسلي غير صحيح.');
  const store = await market.requirePosStore(phone);
  const token = randomBytes(32).toString('hex');
  await market.updatePosConfig(store.phone, config => {
    config.scaleBridgePairing = { serial, hash: tokenHash(token) };
    config.scaleBridge = null;
  });
  return { token, serial };
}
async function unpair(phone) {
  const store = await market.requirePosStore(phone);
  await market.updatePosConfig(store.phone, config => {
    delete config.scaleBridgePairing;
    delete config.scaleBridge;
  });
  return { paired: false };
}
async function assertPairing(phone, token, serial) {
  const store = await market.requirePosStore(phone);
  const pairing = store.config?.scaleBridgePairing;
  if (typeof token !== 'string' || !/^[a-f0-9]{64}$/.test(token) || !pairing || pairing.serial !== serial || !/^[a-f0-9]{64}$/.test(pairing.hash) ||
      !timingSafeEqual(Buffer.from(tokenHash(token), 'hex'), Buffer.from(pairing.hash, 'hex'))) {
    throw new market.KashierError('الميزان غير مربوط بهذا الجهاز. أعد الربط بحساب المدير.', 403);
  }
  return store;
}
async function bridgeCatalog(phone, input = {}) {
  await assertPairing(phone, input.token, input.serial);
  return getCatalog(phone);
}
async function bridgeReport(phone, input = {}) {
  await assertPairing(phone, input.token, input.serial);
  return reportSync(phone, input);
}

/** Suggest unused PLU within the cashier. The local bridge protects physical conflicts. */
async function suggestCode(phone) {
  const store = await market.requirePosStore(phone);
  const taken = new Set(Object.values(store.scale?.byProduct || {}).map(Number));
  for (let code = 1; code <= 99999; code += 1) {
    if (!taken.has(code)) return { scaleCode: String(code).padStart(5, '0') };
  }
  throw new market.KashierError('لا يوجد رقم ميزان متاح.', 409);
}

module.exports = { getCatalog, reportSync, catalogRevision, pair, unpair, bridgeCatalog, bridgeReport, suggestCode };
