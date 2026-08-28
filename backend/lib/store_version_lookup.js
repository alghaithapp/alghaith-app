'use strict';

const IOS_BUNDLE_ID = 'com.alghaith.app';
const IOS_APP_ID = '6776741811';
const ANDROID_PACKAGE_ID = 'com.alghaith.app';
const TIMEOUT_MS = 12_000;

function compareVersionStrings(left, right) {
  const leftParts = String(left || '')
    .split('.')
    .map((part) => Number.parseInt(String(part).replace(/\D/g, ''), 10) || 0);
  const rightParts = String(right || '')
    .split('.')
    .map((part) => Number.parseInt(String(part).replace(/\D/g, ''), 10) || 0);
  const maxLength = Math.max(leftParts.length, rightParts.length);
  for (let index = 0; index < maxLength; index += 1) {
    const a = index < leftParts.length ? leftParts[index] : 0;
    const b = index < rightParts.length ? rightParts[index] : 0;
    if (a !== b) return a - b;
  }
  return 0;
}

async function fetchJson(url, headers = {}) {
  const controller = new AbortController();
  const timer = setTimeout(() => controller.abort(), TIMEOUT_MS);
  try {
    const response = await fetch(url, {
      headers,
      signal: controller.signal,
    });
    if (!response.ok) return null;
    return await response.json();
  } catch (_) {
    return null;
  } finally {
    clearTimeout(timer);
  }
}

async function fetchText(url, headers = {}) {
  const controller = new AbortController();
  const timer = setTimeout(() => controller.abort(), TIMEOUT_MS);
  try {
    const response = await fetch(url, {
      headers,
      signal: controller.signal,
    });
    if (!response.ok) return null;
    return await response.text();
  } catch (_) {
    return null;
  } finally {
    clearTimeout(timer);
  }
}

function parsePlayStoreVersion(html) {
  const patterns = [
    /itemprop="softwareVersion"[^>]*content="([^"]+)"/i,
    /itemprop="softwareVersion"[^>]*>([^<]+)</i,
    /\[\[\["([0-9]+(?:\.[0-9]+){1,3})"\]\]/,
    /Current Version<\/div><span[^>]*><div[^>]*><span[^>]*>([^<]+)</i,
  ];
  for (const pattern of patterns) {
    const match = String(html || '').match(pattern);
    const value = match?.[1]?.trim();
    if (value) return value;
  }
  return null;
}

async function fetchIosStoreVersion() {
  const uris = [
    `https://itunes.apple.com/lookup?bundleId=${IOS_BUNDLE_ID}&country=iq`,
    `https://itunes.apple.com/lookup?id=${IOS_APP_ID}&country=iq`,
    `https://itunes.apple.com/lookup?bundleId=${IOS_BUNDLE_ID}`,
  ];
  for (const uri of uris) {
    const decoded = await fetchJson(uri);
    const results = decoded?.results;
    if (!Array.isArray(results) || results.length === 0) continue;
    const version = String(results[0]?.version || '').trim();
    if (!version) continue;
    return {
      platform: 'ios',
      version,
      buildNumber: null,
      source: 'app_store',
    };
  }
  return null;
}

async function fetchAndroidStoreVersion() {
  const uris = [
    `https://play.google.com/store/apps/details?id=${ANDROID_PACKAGE_ID}&hl=ar`,
    `https://play.google.com/store/apps/details?id=${ANDROID_PACKAGE_ID}&hl=en`,
  ];
  const headers = {
    'User-Agent':
      'Mozilla/5.0 (Linux; Android 13) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Mobile Safari/537.36',
    'Accept-Language': 'ar,en;q=0.9',
  };
  for (const uri of uris) {
    const html = await fetchText(uri, headers);
    if (!html) continue;
    const version = parsePlayStoreVersion(html);
    if (!version) continue;
    return {
      platform: 'android',
      version,
      buildNumber: null,
      source: 'play_store',
    };
  }
  return null;
}

async function fetchStoreVersions() {
  const [ios, android] = await Promise.all([
    fetchIosStoreVersion(),
    fetchAndroidStoreVersion(),
  ]);
  return { ios, android };
}

module.exports = {
  compareVersionStrings,
  fetchStoreVersions,
  fetchIosStoreVersion,
  fetchAndroidStoreVersion,
};
