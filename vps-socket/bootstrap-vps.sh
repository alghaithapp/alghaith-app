#!/usr/bin/env bash
# تثبيت خادم Socket.io على الـ VPS الحالي (نفس VPS الخاص بـ LiveKit).
# يعمل سواء دخلت كـ root أو كمستخدم administrator (مع sudo).
# يُشغَّل مرة واحدة بعد نسخ محتويات vps-socket إلى /opt/alghaith-socket:
#   bash /opt/alghaith-socket/bootstrap-vps.sh
#
# ثم من Windows لإعادة النشر لاحقاً:
#   $env:ALGHAITH_VPS_PASSWORD = '****'
#   .\scripts\deploy-socket-vps.ps1

set -euo pipefail
DIR="$(cd "$(dirname "$0")" && pwd)"
cd "$DIR"

# sudo فقط عند عدم الدخول كـ root. إن وُجدت كلمة المرور في متغير
# ALGHAITH_SUDO_PASS (يضبطها سكربت النشر) تُستخدم مع sudo -S بدون طلب.
if [ "$(id -u)" -eq 0 ]; then
  SUDO=""
elif [ -n "${ALGHAITH_SUDO_PASS:-}" ]; then
  SUDO="echo \"$ALGHAITH_SUDO_PASS\" | sudo -S"
else
  SUDO="sudo"
fi

DOMAIN="${SOCKET_DOMAIN:-socket.alghaithst.com}"

echo "[socket] Updating packages..."
$SUDO apt-get update -y
$SUDO apt-get install -y nginx certbot python3-certbot-nginx redis-server ufw || \
  $SUDO apt-get install -y nginx certbot python3-certbot-nginx redis-server ufw

echo "[socket] Ensuring Node.js >= 18..."
NODE_MAJOR=$(node -v 2>/dev/null | sed 's/v\([0-9]*\).*/\1/')
if [ -z "$NODE_MAJOR" ] || [ "$NODE_MAJOR" -lt 18 ]; then
  curl -fsSL https://deb.nodesource.com/setup_20.x | $SUDO bash -
  $SUDO apt-get install -y nodejs
fi
NODE_MAJOR=$(node -v | sed 's/v\([0-9]*\).*/\1/')
echo "[socket] Node major: $NODE_MAJOR"

echo "[socket] Starting Redis..."
$SUDO systemctl enable --now redis-server

echo "[socket] Installing dependencies..."
npm install --omit=dev

if [ ! -f .env ]; then
  echo "[socket] Generating .env with a new BROADCAST_KEY..."
  BROADCAST_KEY="$(openssl rand -hex 32)"
  cat > .env <<EOF
PORT=3001
REDIS_URL=redis://127.0.0.1:6379
BROADCAST_KEY=${BROADCAST_KEY}
PUBLIC_SOCKET_URL=https://${DOMAIN}
EOF
  chmod 600 .env
  echo "[socket] New BROADCAST_KEY generated."
else
  echo "[socket] .env already exists — keeping existing BROADCAST_KEY."
fi

if ! command -v pm2 >/dev/null 2>&1; then
  echo "[socket] Installing pm2..."
  $SUDO npm install -g pm2
fi

echo "[socket] Configuring nginx for ${DOMAIN}..."
$SUDO sed "s/socket.alghaithst.com/${DOMAIN}/g" alghaith-socket-nginx.conf | \
  $SUDO tee /etc/nginx/sites-available/alghaith-socket >/dev/null
$SUDO ln -sf /etc/nginx/sites-available/alghaith-socket /etc/nginx/sites-enabled/alghaith-socket
$SUDO nginx -t
$SUDO systemctl reload nginx || $SUDO systemctl restart nginx

echo "[socket] Issuing TLS certificate..."
$SUDO certbot --nginx -d "${DOMAIN}" --non-interactive --agree-tos -m support@alghaithst.com --redirect || true
$SUDO nginx -t && $SUDO systemctl reload nginx

echo "[socket] Firewall..."
$SUDO ufw allow OpenSSH || true
$SUDO ufw allow 80/tcp || true
$SUDO ufw allow 443/tcp || true
$SUDO ufw --force enable || true

echo "[socket] Starting PM2..."
if pm2 list 2>/dev/null | grep -q alghaith-socket; then
  pm2 restart alghaith-socket
else
  pm2 start server.js --name alghaith-socket
fi
pm2 save

echo "==== SOCKET DONE ===="
grep '^BROADCAST_KEY=' .env
echo "Verify: curl -I https://${DOMAIN}/health"
