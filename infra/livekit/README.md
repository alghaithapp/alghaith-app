# LiveKit — سيرفر المكالمات الصوتية (الغيث)

سيرفر WebRTC ذاتي الاستضافة للمكالمات الصوتية في الإنتاج. الباكند يصدر JWT؛ التطبيق يتصل مباشرة بهذا السيرفر.

## التشغيل

```bash
cd infra/livekit
docker compose up -d
```

التحقق:

```bash
curl http://127.0.0.1:7880
```

## ربط باكند الغيث

```env
VOICE_PROVIDER=livekit
LIVEKIT_URL=wss://voice.your-domain.com
LIVEKIT_API_KEY=alghaithdevkey
LIVEKIT_API_SECRET=alghaith_livekit_dev_secret_change_me_32b
```

- المفتاح والسر يجب أن يطابقا قسم `keys` في `livekit.yaml`.
- غيّر المفاتيح قبل الإنتاج.
- من هاتف على نفس الشبكة (بدون دومين): استخدم `ws://LAN_IP:7880` وليس `127.0.0.1`.

دليل التكامل الكامل: [`docs/LIVEKIT_VOICE.md`](../../docs/LIVEKIT_VOICE.md).

## المنافذ

| منفذ | بروتوكول | الغرض |
|------|----------|--------|
| 7880 | TCP | WebSocket / HTTP API |
| 7881 | TCP | RTC عبر TCP |
| 50000–50100 | UDP | وسائط WebRTC |

افتحها في جدار نار الـ VPS.

## إنتاج على VPS

1. انسخ `infra/livekit` إلى السيرفر.
2. ضع مفاتيح قوية في `livekit.yaml`.
3. `docker compose up -d`
4. TLS أمام 7880 (Caddy / Nginx / Cloudflare Tunnel) → `wss://`
5. حدّث Railway: `LIVEKIT_URL` + المفاتيح + `VOICE_PROVIDER=livekit`

## احتياطي Zego

```env
VOICE_PROVIDER=zego
```

الافتراضي في الباكند هو LiveKit.
