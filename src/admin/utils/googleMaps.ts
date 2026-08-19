export function isValidMapCoord(lat?: number | null, lng?: number | null) {
  const a = Number(lat);
  const b = Number(lng);
  return Number.isFinite(a) && Number.isFinite(b) && Math.abs(a) > 0.0001 && Math.abs(b) > 0.0001;
}

export function googleMapsPinUrl(lat: number, lng: number) {
  return `https://www.google.com/maps?q=${lat},${lng}`;
}

export function googleMapsDirUrl(options: {
  originLat?: number | null;
  originLng?: number | null;
  originQuery?: string;
  destLat?: number | null;
  destLng?: number | null;
  destQuery?: string;
}) {
  const origin = isValidMapCoord(options.originLat, options.originLng)
    ? `${Number(options.originLat)},${Number(options.originLng)}`
    : String(options.originQuery || '').trim();
  const dest = isValidMapCoord(options.destLat, options.destLng)
    ? `${Number(options.destLat)},${Number(options.destLng)}`
    : String(options.destQuery || '').trim();
  if (!origin || !dest) return null;
  return `https://www.google.com/maps/dir/?api=1&origin=${encodeURIComponent(origin)}&destination=${encodeURIComponent(dest)}&travelmode=driving`;
}
