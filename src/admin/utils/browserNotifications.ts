const ENABLED_KEY = 'alghaith-admin-browser-alerts';
const MUTED_KEY = 'alghaith-admin-order-alerts-muted';
const ICON_URL = 'https://www.alghaithst.com/logo.png';

type AudioContextCtor = typeof AudioContext;

let audioCtx: AudioContext | null = null;
let nativeGranted: boolean | null = null;
let serviceWorkerReady: Promise<ServiceWorkerRegistration | null> | null = null;

export function isRunningInTauri() {
  if (typeof window === 'undefined') return false;
  const w = window as Window & { isTauri?: boolean; __TAURI_INTERNALS__?: unknown };
  return Boolean(w.isTauri || w.__TAURI_INTERNALS__);
}

export function isLikelyMobileBrowser() {
  if (typeof navigator === 'undefined') return false;
  return /Android|iPhone|iPad|iPod|Mobile/i.test(navigator.userAgent || '');
}

export function notificationSupported() {
  if (typeof window === 'undefined') return false;
  return isRunningInTauri() || 'Notification' in window;
}

export function getNotificationPermission(): NotificationPermission | 'unsupported' {
  if (nativeGranted === true) return 'granted';
  if (typeof window !== 'undefined' && 'Notification' in window) {
    return Notification.permission;
  }
  if (isRunningInTauri()) return nativeGranted === false ? 'denied' : 'default';
  return 'unsupported';
}

export function isBrowserAlertsEnabled() {
  if (getNotificationPermission() !== 'granted') return false;
  try {
    return localStorage.getItem(ENABLED_KEY) !== '0';
  } catch {
    return true;
  }
}

export function isOrderAlertsMuted() {
  try {
    return localStorage.getItem(MUTED_KEY) === '1';
  } catch {
    return false;
  }
}

export function setOrderAlertsMuted(muted: boolean) {
  try {
    localStorage.setItem(MUTED_KEY, muted ? '1' : '0');
  } catch {
    // ignore
  }
}

export function setBrowserAlertsEnabled(enabled: boolean) {
  try {
    localStorage.setItem(ENABLED_KEY, enabled ? '1' : '0');
  } catch {
    // ignore
  }
}

/** تسجيل Service Worker لإظهار إشعارات النظام على أندرويد/كروم (والـ PWA على iOS). */
export function ensureAdminServiceWorker(): Promise<ServiceWorkerRegistration | null> {
  if (typeof window === 'undefined' || !('serviceWorker' in navigator)) {
    return Promise.resolve(null);
  }
  if (!serviceWorkerReady) {
    const swUrl = `${import.meta.env.BASE_URL}sw.js`;
    serviceWorkerReady = navigator.serviceWorker
      .register(swUrl, { scope: import.meta.env.BASE_URL })
      .then(async (reg) => {
        await navigator.serviceWorker.ready;
        return reg;
      })
      .catch(() => null);
  }
  return serviceWorkerReady;
}

export async function syncNativeNotificationPermission(): Promise<
  NotificationPermission | 'unsupported'
> {
  if (!isRunningInTauri()) {
    void ensureAdminServiceWorker();
    return getNotificationPermission();
  }
  try {
    const { isPermissionGranted } = await import('@tauri-apps/plugin-notification');
    nativeGranted = await isPermissionGranted();
  } catch {
    nativeGranted = null;
  }
  return getNotificationPermission();
}

export async function requestBrowserNotificationPermission(): Promise<
  NotificationPermission | 'unsupported'
> {
  if (isRunningInTauri()) {
    try {
      const { isPermissionGranted, requestPermission } = await import(
        '@tauri-apps/plugin-notification'
      );
      let granted = await isPermissionGranted();
      if (!granted) {
        granted = (await requestPermission()) === 'granted';
      }
      nativeGranted = granted;
      const result: NotificationPermission = granted ? 'granted' : 'denied';
      setBrowserAlertsEnabled(granted);
      if (granted) {
        setOrderAlertsMuted(false);
        unlockAlertAudio();
        void ensureAdminServiceWorker();
      }
      return result;
    } catch {
      // fall through to browser API
    }
  }

  if (typeof window === 'undefined' || !('Notification' in window)) return 'unsupported';
  void ensureAdminServiceWorker();
  const result = await Notification.requestPermission();
  setBrowserAlertsEnabled(result === 'granted');
  if (result === 'granted') {
    setOrderAlertsMuted(false);
    unlockAlertAudio();
    void ensureAdminServiceWorker();
  }
  return result;
}

export function unlockAlertAudio() {
  if (typeof window === 'undefined') return;
  const Ctor = (window.AudioContext ||
    (window as Window & { webkitAudioContext?: AudioContextCtor }).webkitAudioContext) as
    | AudioContextCtor
    | undefined;
  if (!Ctor) return;
  if (!audioCtx) audioCtx = new Ctor();
  if (audioCtx.state === 'suspended') {
    void audioCtx.resume();
  }
}

export function vibrateAlert(pattern: number | number[] = [220, 120, 220, 120, 360]) {
  try {
    if (typeof navigator !== 'undefined' && typeof navigator.vibrate === 'function') {
      navigator.vibrate(pattern);
    }
  } catch {
    // ignore
  }
}

export function playAlertSound() {
  try {
    unlockAlertAudio();
    if (!audioCtx) return;
    const ctx = audioCtx;
    const now = ctx.currentTime;
    const osc = ctx.createOscillator();
    const gain = ctx.createGain();
    osc.type = 'sine';
    osc.frequency.setValueAtTime(880, now);
    osc.frequency.setValueAtTime(1174, now + 0.11);
    gain.gain.setValueAtTime(0.0001, now);
    gain.gain.exponentialRampToValueAtTime(0.16, now + 0.02);
    gain.gain.exponentialRampToValueAtTime(0.0001, now + 0.38);
    osc.connect(gain);
    gain.connect(ctx.destination);
    osc.start(now);
    osc.stop(now + 0.4);
  } catch {
    // autoplay blocked until a click
  }
}

/** صوت أقوى لطلبات التكسي (عدة نغمات). */
export function playTaxiAlertSound() {
  try {
    unlockAlertAudio();
    if (!audioCtx) return;
    const ctx = audioCtx;
    const now = ctx.currentTime;
    const beep = (start: number, freq: number) => {
      const osc = ctx.createOscillator();
      const gain = ctx.createGain();
      osc.type = 'square';
      osc.frequency.setValueAtTime(freq, start);
      gain.gain.setValueAtTime(0.0001, start);
      gain.gain.exponentialRampToValueAtTime(0.18, start + 0.02);
      gain.gain.exponentialRampToValueAtTime(0.0001, start + 0.24);
      osc.connect(gain);
      gain.connect(ctx.destination);
      osc.start(start);
      osc.stop(start + 0.24);
    };
    beep(now, 980);
    beep(now + 0.28, 1240);
    beep(now + 0.56, 980);
  } catch {
    // ignore
  }
}

export function showDesktopNotification(options: {
  title: string;
  body: string;
  tag?: string;
  href?: string;
}) {
  if (!isBrowserAlertsEnabled()) return;
  vibrateAlert();
  void showDesktopNotificationAsync(options);
}

async function showDesktopNotificationAsync(options: {
  title: string;
  body: string;
  tag?: string;
  href?: string;
}) {
  if (isRunningInTauri()) {
    try {
      const { sendNotification, isPermissionGranted } = await import(
        '@tauri-apps/plugin-notification'
      );
      if (await isPermissionGranted()) {
        sendNotification({
          title: options.title,
          body: options.body,
        });
        return;
      }
    } catch {
      // use browser toast below
    }
  }

  if (typeof window === 'undefined' || !('Notification' in window)) return;
  if (Notification.permission !== 'granted') return;

  const href = options.href || '/admin/';
  const tag = options.tag || `alghaith-admin-${Date.now()}`;
  const payload = {
    type: 'SHOW_NOTIFICATION' as const,
    title: options.title,
    body: options.body,
    tag,
    href,
    icon: ICON_URL,
    badge: ICON_URL,
  };

  // على الموبايل (خصوصاً Android Chrome) يجب استخدام Service Worker.showNotification
  // لأن new Notification() من الصفحة غالباً لا يظهر إشعار نظام.
  try {
    const reg = await ensureAdminServiceWorker();
    if (reg) {
      const worker = reg.active || navigator.serviceWorker.controller;
      if (worker) {
        worker.postMessage(payload);
        return;
      }
      await reg.showNotification(options.title, {
        body: options.body,
        icon: ICON_URL,
        badge: ICON_URL,
        tag,
        requireInteraction: true,
        renotify: true,
        silent: false,
        // @ts-expect-error vibrate is supported on mobile Chromium
        vibrate: [220, 120, 220, 120, 360],
        data: { href },
      });
      return;
    }
  } catch {
    // fall through
  }

  try {
    const notification = new Notification(options.title, {
      body: options.body,
      icon: ICON_URL,
      badge: ICON_URL,
      tag,
      requireInteraction: true,
      silent: false,
    });
    notification.onclick = () => {
      window.focus();
      if (options.href) {
        window.location.assign(options.href);
      }
      notification.close();
    };
  } catch {
    // Safari / Windows / locked-down mobile policies
  }
}
