/**
 * استخراج اسم وإحداثيات من رابط Google Maps (مشاركة قصيرة أو كاملة).
 */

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

async function resolveGoogleMapsUrl(inputUrl) {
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

  const coords = coordsFromUrl(finalUrl);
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
};
