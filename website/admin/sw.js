/* Alghaith admin — Service Worker for mobile/desktop system notifications */
const ICON_URL = 'https://www.alghaithst.com/logo.png';

self.addEventListener('install', (event) => {
  event.waitUntil(self.skipWaiting());
});

self.addEventListener('activate', (event) => {
  event.waitUntil(self.clients.claim());
});

self.addEventListener('message', (event) => {
  const data = event.data && typeof event.data === 'object' ? event.data : {};
  if (data.type !== 'SHOW_NOTIFICATION') return;

  const title = String(data.title || 'الغيث — لوحة الإدارة').trim() || 'الغيث';
  const options = {
    body: String(data.body || '').trim(),
    icon: data.icon || ICON_URL,
    badge: data.badge || ICON_URL,
    tag: data.tag || `alghaith-admin-${Date.now()}`,
    requireInteraction: true,
    renotify: true,
    silent: false,
    vibrate: [220, 120, 220, 120, 360],
    data: {
      href: String(data.href || '/admin/').trim() || '/admin/',
    },
  };

  event.waitUntil(self.registration.showNotification(title, options));
});

self.addEventListener('notificationclick', (event) => {
  event.notification.close();
  const href =
    (event.notification.data && event.notification.data.href) || '/admin/';

  event.waitUntil(
    (async () => {
      const all = await self.clients.matchAll({
        type: 'window',
        includeUncontrolled: true,
      });
      for (const client of all) {
        try {
          if ('focus' in client) await client.focus();
          if ('navigate' in client && typeof client.navigate === 'function') {
            await client.navigate(href);
          } else {
            client.postMessage({ type: 'ADMIN_NOTIFICATION_CLICK', href });
          }
          return;
        } catch {
          // try next client
        }
      }
      if (self.clients.openWindow) {
        await self.clients.openWindow(href);
      }
    })(),
  );
});
