const { v4: uuidv4 } = require('uuid');
const { resolvePhoneKey, nowIso } = require('./common');
const { getUserState, saveUserState } = require('./users');

const MAX_PLACES = 10;

/**
 * أماكن عامة (معالم الصويرة) تُدمج مع أماكن الزبون المحفوظة —
 * تظهر دائماً لكل الزبائن في خدمة التاكسي.
 */
const DEFAULT_PLACES = [
  {
    id: 'default_alt_sohaira_bridge',
    label: 'مجسر الصويرة',
    address: 'مجسر الصويرة — الصويرة، واسط',
    lat: 33.0142497,
    lng: 44.8170489,
    sortOrder: 0,
  },
  {
    id: 'default_abu_ghazwan',
    label: 'معرض ابو غزوان',
    address: 'معرض ابو غزوان للجرارات الزراعية — الصويرة، واسط',
    lat: 33.0073955,
    lng: 44.8264198,
    sortOrder: 1,
  },
  {
    id: 'default_kadhim_alshmari',
    label: 'كاظم الشمري',
    address: 'كاظم الشمري — الصويرة، واسط',
    lat: 33.0137489,
    lng: 44.8438649,
    sortOrder: 2,
  },
  {
    id: 'default_ceramic_alrahman',
    label: 'مجمع سيراميك الرحمن',
    address: 'مجمع سيراميك الرحمن — الصويرة، واسط',
    lat: 33.0039763,
    lng: 44.8312261,
    sortOrder: 3,
  },
  {
    id: 'default_shams_aldeen_school',
    label: 'متوسطة شمس الدين للبنين',
    address: 'متوسطة شمس الدين للبنين — الصويرة، واسط',
    lat: 33.0012386,
    lng: 44.8461133,
    sortOrder: 4,
  },
  {
    id: 'default_hafriya_rest',
    label: 'مطعم الحفرية السياحي',
    address: 'مطعم الحفرية السياحي — الحفرية، الصويرة، واسط',
    lat: 32.9915924,
    lng: 44.8436386,
    sortOrder: 5,
  },
  {
    id: 'default_saleem_comms',
    label: 'شركة سليم للاتصالات',
    address: 'شركة سليم للاتصالات وبطاقة كي كارد — الصويرة، واسط',
    lat: 32.9878184,
    lng: 44.8410994,
    sortOrder: 6,
  },
  {
    id: 'default_barakat_rest',
    label: 'أستراحة بركات تاج الدين',
    address: 'أستراحة بركات تاج الدين (ع) — الحفرية، واسط',
    lat: 32.9836556,
    lng: 44.8463691,
    sortOrder: 7,
  },
];

function normalizePlace(raw = {}) {
  const lat = Number(raw.lat ?? raw.latitude ?? 0);
  const lng = Number(raw.lng ?? raw.longitude ?? 0);
  const address = String(raw.address ?? raw.addressText ?? raw.address_text ?? '').trim();
  const label = String(raw.label ?? '').trim();
  return {
    id: String(raw.id || uuidv4()).trim(),
    label: label || 'مكان مفضل',
    address,
    lat: Number.isFinite(lat) ? lat : 0,
    lng: Number.isFinite(lng) ? lng : 0,
    sortOrder: Number.parseInt(raw.sortOrder ?? raw.sort_order, 10) || 0,
    updatedAt: raw.updatedAt || raw.updated_at || nowIso(),
  };
}

function readPlaces(state) {
  const list = state?.taxiFavoritePlaces;
  if (!Array.isArray(list)) return [];
  return list
    .map((item) => normalizePlace(item))
    .filter((item) => item.address && item.lat && item.lng)
    .sort((a, b) => a.sortOrder - b.sortOrder || a.label.localeCompare(b.label, 'ar'));
}

async function getTaxiFavoritePlaces(phone) {
  const phoneKey = await resolvePhoneKey(phone);
  const state = (await getUserState(phoneKey)) || {};
  const userPlaces = readPlaces(state);
  const userIds = new Set(userPlaces.map((item) => item.id));
  const hiddenDefaultIds = new Set(
    (Array.isArray(state.hiddenDefaultPlaces) ? state.hiddenDefaultPlaces : [])
      .map((id) => String(id).trim())
      .filter(Boolean)
  );
  const defaults = DEFAULT_PLACES.map((item) =>
    normalizePlace({ ...item, updatedAt: item.updatedAt })
  ).filter(
    (item) => !userIds.has(item.id) && !hiddenDefaultIds.has(item.id)
  );
  // الأماكن العامة أولاً ثم أماكن الزبون.
  return [...defaults, ...userPlaces];
}

async function saveTaxiFavoritePlace(phone, data = {}) {
  const phoneKey = await resolvePhoneKey(phone);
  const state = (await getUserState(phoneKey)) || {};
  const places = readPlaces(state);
  const next = normalizePlace(data);

  if (!next.address) {
    throw new Error('Address is required.');
  }
  if (!next.lat || !next.lng) {
    throw new Error('Valid coordinates are required.');
  }

  const existingIndex = places.findIndex((item) => item.id === next.id);
  if (existingIndex >= 0) {
    places[existingIndex] = { ...places[existingIndex], ...next, updatedAt: nowIso() };
  } else {
    if (places.length >= MAX_PLACES) {
      throw new Error(`Maximum ${MAX_PLACES} favorite places allowed.`);
    }
    next.sortOrder = places.length;
    places.push({ ...next, updatedAt: nowIso() });
  }

  await saveUserState(phoneKey, {
    ...state,
    taxiFavoritePlaces: places,
  });
  return places;
}

async function deleteTaxiFavoritePlace(phone, placeId) {
  const phoneKey = await resolvePhoneKey(phone);
  const id = String(placeId || '').trim();
  if (!id) throw new Error('Place id is required.');

  const state = (await getUserState(phoneKey)) || {};
  const places = readPlaces(state).filter((item) => item.id !== id);

  // إن كان المكان عاماً (في DEFAULT_PLACES) فأخفِه لهذا الزبون فقط.
  const isDefault = DEFAULT_PLACES.some((item) => item.id === id);
  const hiddenDefaultIds = new Set(
    (Array.isArray(state.hiddenDefaultPlaces) ? state.hiddenDefaultPlaces : [])
      .map((entry) => String(entry).trim())
      .filter(Boolean)
  );
  if (isDefault) {
    hiddenDefaultIds.add(id);
  }

  await saveUserState(phoneKey, {
    ...state,
    taxiFavoritePlaces: places,
    hiddenDefaultPlaces: [...hiddenDefaultIds],
  });
  return places;
}

module.exports = {
  getTaxiFavoritePlaces,
  saveTaxiFavoritePlace,
  deleteTaxiFavoritePlace,
  MAX_PLACES,
};
