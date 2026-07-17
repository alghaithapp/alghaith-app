# VPS Socket.io Server

خادم WebSocket فوري للدردشة والإشعارات الداخلية.

## البنية (إنتاج)

```
Clients / Railway
    → https://socket.alghaithst.com  (DNS + TLS)
    → Nginx :443
    → Socket.io 127.0.0.1:3001
    → Redis
```

لا تستخدم IP خام ولا HTTP بدون TLS في الإنتاج.

## متغيرات البيئة

| المتغير | إلزامي؟ | الشرح |
|---------|---------|--------|
| `BROADCAST_KEY` | نعم | مفتاح ≥ 24 حرفاً لـ `POST /api/broadcast` — **بدون قيمة افتراضية** |
| `PORT` | لا | افتراضي `3001` (localhost فقط) |
| `REDIS_URL` | لا | افتراضي `redis://127.0.0.1:6379` |

على Railway يجب ضبط نفس السر:

| Railway | VPS |
|---------|-----|
| `SOCKET_BROADCAST_KEY` | `BROADCAST_KEY` |
| `SOCKET_BROADCAST_URL=https://socket.alghaithst.com` | — |

## إعداد DNS + HTTPS

```bash
# 1) DNS: سجل A
#    socket.alghaithst.com  →  <عنوان_الـ_VPS_العام>

# 2) على الـ VPS
apt update && apt install -y nginx certbot python3-certbot-nginx
cp alghaith-socket-nginx.conf /etc/nginx/sites-available/alghaith-socket
ln -sf /etc/nginx/sites-available/alghaith-socket /etc/nginx/sites-enabled/
certbot --nginx -d socket.alghaithst.com
nginx -t && systemctl reload nginx
```

## التشغيل

```bash
cd /opt/alghaith-socket   # أو مسار المشروع
cp .env.example .env
# عدّل BROADCAST_KEY إلى سر قوي جديد (لا تستخدم المفتاح القديم المعروف)
npm install
pm2 start server.js --name alghaith-socket
pm2 save
```

بدون `BROADCAST_KEY` صالح لن يعمل الخادم (يخرج فوراً).

## الـ API

| المسار | الطريقة | الاستخدام |
|--------|---------|-----------|
| `/health` | GET | فحص الصحة |
| `/socket.io/` | WebSocket | اتصال العملاء |
| `/api/broadcast` | POST | بث من Railway فقط (يتطلب المفتاح) |

```json
POST https://socket.alghaithst.com/api/broadcast
{
  "key": "<SOCKET_BROADCAST_KEY>",
  "room": "store:9647...",
  "event": "message",
  "payload": { "id": "...", "content": "مرحبا" }
}
```

## Flutter

```dart
// الافتراضي في AppConfig:
// https://socket.alghaithst.com
// أو عبر --dart-define=VPS_SOCKET_URL=https://socket.alghaithst.com
```

## تدوير المفتاح

1. ولّد سراً جديداً: `openssl rand -hex 32`
2. حدّث `BROADCAST_KEY` على الـ VPS وأعد تشغيل PM2
3. حدّث `SOCKET_BROADCAST_KEY` على Railway
4. لا تُبقِ المفتاح الافتراضي القديم (`alghaith-socket-broadcast-key`) في أي بيئة
