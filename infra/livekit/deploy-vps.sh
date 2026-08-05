# نشر LiveKit للإنتاج على VPS الغيث (لكل مستخدمي التطبيق)
#
# المتطلبات:
# 1) DNS: voice.alghaithst.com → IP الـ VPS (يفضّل DNS only وليس Cloudflare proxy لأن WebRTC/UDP)
# 2) SSH إلى الـ VPS
# 3) Docker على الـ VPS
#
# على الـ VPS:
#
#   mkdir -p /opt/alghaith-livekit
#   # انسخ محتويات infra/livekit إلى /opt/alghaith-livekit
#   cp livekit.prod.yaml.example livekit.prod.yaml
#   # عدّل المفاتيح في livekit.prod.yaml
#   docker compose -f docker-compose.prod.yml up -d
#   cp alghaith-livekit-nginx.conf /etc/nginx/sites-available/alghaith-livekit
#   ln -sf /etc/nginx/sites-available/alghaith-livekit /etc/nginx/sites-enabled/
#   certbot --nginx -d voice.alghaithst.com
#   nginx -t && systemctl reload nginx
#   ufw allow 7881/tcp
#   ufw allow 50000:50100/udp
#
# على Railway:
#
#   VOICE_PROVIDER=livekit
#   LIVEKIT_URL=wss://voice.alghaithst.com
#   LIVEKIT_API_KEY=<نفس مفتاح yaml>
#   LIVEKIT_API_SECRET=<نفس سر yaml>
#
# التحقق:
#   curl -I https://voice.alghaithst.com
#   Invoke-WebRequest https://alghaith-app-production.up.railway.app/health

set -euo pipefail
ROOT="$(cd "$(dirname "$0")" && pwd)"
TARGET="${1:-/opt/alghaith-livekit}"

echo "Deploy files into $TARGET"
mkdir -p "$TARGET"
cp -f "$ROOT/docker-compose.prod.yml" "$TARGET/"
cp -f "$ROOT/alghaith-livekit-nginx.conf" "$TARGET/"
if [[ ! -f "$TARGET/livekit.prod.yaml" ]]; then
  cp -f "$ROOT/livekit.prod.yaml.example" "$TARGET/livekit.prod.yaml"
  echo "Created livekit.prod.yaml — EDIT keys before starting"
fi

cd "$TARGET"
docker compose -f docker-compose.prod.yml pull
docker compose -f docker-compose.prod.yml up -d
echo "LiveKit container started. Configure nginx + certbot + Railway LIVEKIT_URL=wss://voice.alghaithst.com"
