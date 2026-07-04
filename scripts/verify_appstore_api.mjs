import fs from 'fs';
import crypto from 'crypto';

const keyPath = process.argv[2] || String.raw`C:\Users\MTECH\Downloads\AuthKey_NYR5N5R784.p8`;
const keyId = process.argv[3] || 'NYR5N5R784';
const issuerId = process.argv[4] || 'e0685f56-01ae-48e4-9100-a870d39904d7';

function base64url(input) {
  return Buffer.from(input)
    .toString('base64')
    .replace(/=/g, '')
    .replace(/\+/g, '-')
    .replace(/\//g, '_');
}

function signJwt(privateKey) {
  const header = base64url(JSON.stringify({ alg: 'ES256', kid: keyId, typ: 'JWT' }));
  const now = Math.floor(Date.now() / 1000);
  const payload = base64url(
    JSON.stringify({
      iss: issuerId,
      iat: now,
      exp: now + 1200,
      aud: 'appstoreconnect-v1',
    }),
  );
  const data = `${header}.${payload}`;
  const signature = crypto.sign('sha256', Buffer.from(data), {
    key: privateKey,
    dsaEncoding: 'ieee-p1363',
  });
  return `${data}.${base64url(signature)}`;
}

const privateKey = fs.readFileSync(keyPath, 'utf8');
const token = signJwt(privateKey);
const res = await fetch('https://api.appstoreconnect.apple.com/v1/apps?limit=1', {
  headers: { Authorization: `Bearer ${token}` },
});
const text = await res.text();
console.log(`HTTP ${res.status}`);
console.log(text.slice(0, 500));
