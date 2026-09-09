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

## الـ VPS الحالي

نستخدم **نفس VPS الخاص بـ LiveKit** (لا حاجة لخادم جديد):

| | |
|---|---|
| IP | `155.117.43.250` |
| SSH port | `10034` (root) |
| مجلد النشر | `/opt/alghaith-socket` |
| النطاق | `socket.alghaithst.com` |

**قبل أول نشر — DNS:** سجل `socket.alghaithst.com` يشير حالياً إلى
`216.150.16.129` (استضافة GoDaddy — خاطئ). غيّره إلى **A → `155.117.43.250`**.

## النشر (من Windows)

```powershell
$env:ALGHAITH_VPS_PASSWORD = '****'
.\scripts\deploy-socket-vps.ps1
```

السكربت يرفع الملفات إلى `/opt/alghaith-socket`، يشغّل `bootstrap-vps.sh`
(node/redis/nginx/certbot/pm2)، يقرأ `BROADCAST_KEY`، ويضبط
`SOCKET_BROADCAST_KEY` + `SOCKET_BROADCAST_URL` على Railway ثم يعيد النشر.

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
| `SOCKET_BROADCAST_URL=http://155.117.43.250:10035` | منفذ النشر الحالي (Traefik يملك 80/443 على الـ IP العام) |

> **ملاحظة تشغيل (2026-09):** الضيف `192.168.122.6` يشغّل السوكيت؛ المضيف يوجّه `:10035` إليه.
> `https://socket.alghaithst.com` ما زال خلف Traefik (شهادة ذاتية + 404) — لا تستخدمه للبث حتى يُضبط مسار Host على المضيف.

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
