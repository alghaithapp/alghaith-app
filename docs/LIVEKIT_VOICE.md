# مكالمات صوتية عبر LiveKit (الإنتاج)

LiveKit هو **مزود المكالمات الصوتية الأساسي** في الغيث. Zego يبقى في الكود كاحتياطي فقط (`VOICE_PROVIDER=zego`).

## المعمارية

1. التطبيق يطلب `GET /db/voice/config` → `provider: livekit` + `livekitUrl`
2. عند الاتصال: `POST /db/voice/call` أو `/token` → JWT موقَّع من الباكند
3. التطبيق يتصل مباشرة بسيرفر LiveKit (`ws://` أو `wss://`) بالصوت فقط
4. الرنين وسجل المكالمات (`voice_call_logs` + FCM) يبقيان عبر باكند الغيث كما هما

## متغيرات البيئة (Railway / backend/.env)

```env
VOICE_PROVIDER=livekit
LIVEKIT_URL=wss://voice.your-domain.com
LIVEKIT_API_KEY=your_api_key
LIVEKIT_API_SECRET=your_api_secret
```

| متغير | مطلوب | ملاحظات |
|--------|--------|---------|
| `VOICE_PROVIDER` | لا | الافتراضي `livekit` |
| `LIVEKIT_URL` | نعم | عنوان يصل إليه الهاتف (`wss://` في الإنتاج) |
| `LIVEKIT_API_KEY` / `SECRET` | نعم | يجب أن يطابقا مفاتيح سيرفر LiveKit |

التحقق بعد النشر:

```powershell
Invoke-WebRequest https://alghaith-app-production.up.railway.app/health
```

في الاستجابة يظهر:

```json
"voice": { "provider": "livekit", "enabled": true, "livekitConfigured": true, ... }
```

## للمستخدمين في كل مكان (إنتاج)

السيرفر على جهازك الشخصي (`ws://10.x.x.x`) يصل فقط لأجهزة نفس الواي فاي.

لكي يتصل **كل** مستخدمي التطبيق بعد التحديث:

1. شغّل LiveKit على **VPS** عام (مثل سيرفر `socket.alghaithst.com`).
2. دومين: `voice.alghaithst.com` + شهادة HTTPS.
3. على Railway:
   ```env
   LIVEKIT_URL=wss://voice.alghaithst.com
   ```
4. انشر التطبيق المحدَّث على الهواتف.

ملفات النشر: `infra/livekit/docker-compose.prod.yml` و`deploy-vps.sh` و`alghaith-livekit-nginx.conf`.

## العميل (Flutter)

- الحزمة: `livekit_client`
- الخدمة: `lib/services/livekit_voice_service.dart`
- الشاشة تختار المزود من `config.provider` (LiveKit افتراضياً)

لا حاجة لمتغيرات LiveKit داخل التطبيق — العنوان والتوكن يأتيان من الباكند.

## احتياطي Zego

```env
VOICE_PROVIDER=zego
ZEGO_APP_ID=...
ZEGO_SERVER_SECRET=...
```

يُستخدم فقط عند الحاجة؛ المسار الافتراضي المعتمد هو LiveKit.
