# نشر LiveKit العام على VPS — دومين: voice.alghaithst.com (من عائلة alghaithst.com)
# شغّل على الـ VPS كـ root بعد نسخ مجلد infra/livekit:
#   bash /opt/alghaith-livekit/bootstrap-vps.sh

set -euo pipefail
DIR="$(cd "$(dirname "$0")" && pwd)"
cd "$DIR"

API_KEY="${LIVEKIT_API_KEY:-lk_$(openssl rand -hex 8)}"
API_SECRET="${LIVEKIT_API_SECRET:-$(openssl rand -hex 32)}"
DOMAIN="${LIVEKIT_DOMAIN:-voice.alghaithst.com}"

if [[ ! -f livekit.prod.yaml ]]; then
  sed "s/REPLACE_API_KEY/${API_KEY}/; s/REPLACE_API_SECRET/${API_SECRET}/" \
    livekit.prod.yaml.example > livekit.prod.yaml
fi

# Persist credentials for Railway sync
cat > /root/alghaith-livekit-credentials.env <<EOF
VOICE_PROVIDER=livekit
LIVEKIT_URL=wss://${DOMAIN}
LIVEKIT_API_KEY=${API_KEY}
LIVEKIT_API_SECRET=${API_SECRET}
EOF
chmod 600 /root/alghaith-livekit-credentials.env

apt-get update -y
apt-get install -y docker.io docker-compose-v2 nginx certbot python3-certbot-nginx ufw || \
  apt-get install -y docker.io docker-compose nginx certbot python3-certbot-nginx ufw

systemctl enable --now docker

docker compose -f docker-compose.prod.yml pull
docker compose -f docker-compose.prod.yml up -d

# Nginx site
sed "s/voice.alghaithst.com/${DOMAIN}/g" alghaith-livekit-nginx.conf \
  > /etc/nginx/sites-available/alghaith-livekit
ln -sf /etc/nginx/sites-available/alghaith-livekit /etc/nginx/sites-enabled/alghaith-livekit
nginx -t
systemctl reload nginx

# TLS
certbot --nginx -d "${DOMAIN}" --non-interactive --agree-tos -m support@alghaithst.com --redirect || true
nginx -t && systemctl reload nginx

# Firewall
ufw allow OpenSSH || true
ufw allow 80/tcp || true
ufw allow 443/tcp || true
ufw allow 7881/tcp || true
ufw allow 50000:50100/udp || true
ufw --force enable || true

echo "==== DONE ===="
echo "Credentials written to /root/alghaith-livekit-credentials.env"
echo "Set the same values on Railway, then verify:"
echo "  curl -I https://${DOMAIN}"
cat /root/alghaith-livekit-credentials.env
