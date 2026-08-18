/**
 * استخراج اسم وإحداثيات من رابط Google Maps (مشاركة قصيرة أو كاملة).
 */

// مرجع افتراضي لفك أكواد Plus القصيرة (العراق — سوق التطبيق).
const DEFAULT_SHORT_CODE_REFERENCE = { latitude: 33.0, longitude: 44.0 };

function decodePlaceName(url) {
  const placeMatch = String(url).match(/\/maps\/place\/([^/@]+)/i);
  if (!placeMatch) return '';
  return decodeURIComponent(placeMatch[1].replace(/\+/g, ' '))
    .replace(/[\u200e\u200f]/g, '')
    .trim();
}

function coordsFromUrl(url) {
  const text = String(url);
  const precise = text.match(/!3d(-?\d+(?:\.\d+)?)!4d(-?\d+(?:\.\d+)?)/);
  if (precise) {
    return { latitude: Number(precise[1]), longitude: Number(precise[2]) };
  }
  const atMatch = text.match(/@(-?\d+(?:\.\d+)?),(-?\d+(?:\.\d+)?)/);
  if (atMatch) {
    return { latitude: Number(atMatch[1]), longitude: Number(atMatch[2]) };
  }
  const qMatch = text.match(/[?&]q=(-?\d+(?:\.\d+)?),(-?\d+(?:\.\d+)?)/);
  if (qMatch) {
    return { latitude: Number(qMatch[1]), longitude: Number(qMatch[2]) };
  }
  return null;
}

function plusCodeFromUrl(url) {
  const text = decodeURIComponent(String(url));
  // كود Plus في أي مكان بالرابط (غالباً داخل اسم المكان) مثل XVPV+2G
  const direct = text.match(/([A-Z0-9]{2,4}\+[A-Z0-9]{2,7})/i);
  if (direct) return direct[1].toUpperCase();
  // مشفّر مثل WQMJ%2BWJ4
  const encoded = String(url).match(/[A-Z0-9%]{2,8}%2B[A-Z0-9%]{2,7}/i);
  if (encoded) return decodeURIComponent(encoded[0]).toUpperCase();
  return null;
}

function coordsFromPlusCode(code, referenceLatitude, referenceLongitude) {
  if (!code) return null;
  try {
    const { OpenLocationCode } = require('open-location-code');
    const olc = new OpenLocationCode();
    const refLat = Number(referenceLatitude) || DEFAULT_SHORT_CODE_REFERENCE.latitude;
    const refLng = Number(referenceLongitude) || DEFAULT_SHORT_CODE_REFERENCE.longitude;
    const full = olc.recoverNearest(code, refLat, refLng);
    const area = olc.decode(full);
    return {
      latitude: area.latitudeCenter,
      longitude: area.longitudeCenter,
    };
  } catch (_) {
    return null;
  }
}

async function resolveGoogleMapsUrl(inputUrl, options = {}) {
  const raw = String(inputUrl || '').trim();
  if (!raw) {
    throw new Error('رابط Google Maps مطلوب.');
  }

  let finalUrl = raw;
  try {
    const response = await fetch(raw, { redirect: 'follow' });
    if (response.url) finalUrl = response.url;
  } catch (error) {
    throw new Error('تعذر فتح رابط الخريطة. تحقق من الرابط والإنترنت.');
  }

  let coords = coordsFromUrl(finalUrl);
  if (!coords) {
    // جرب Plus Code (روابط مشاركة Google القصيرة تعيد كوداً قصيراً).
    coords = coordsFromPlusCode(
      plusCodeFromUrl(finalUrl),
      options.referenceLatitude,
      options.referenceLongitude
    );
  }
  if (!coords || !Number.isFinite(coords.latitude) || !Number.isFinite(coords.longitude)) {
    throw new Error('تعذر استخراج الإحداثيات من الرابط.');
  }

  const name = decodePlaceName(finalUrl);
  return {
    name,
    latitude: coords.latitude,
    longitude: coords.longitude,
    resolvedUrl: finalUrl,
  };
}

module.exports = {
  resolveGoogleMapsUrl,
  decodePlaceName,
  coordsFromUrl,
  coordsFromPlusCode,
};
