const ENABLED_KEY = 'alghaith-admin-browser-alerts';
const MUTED_KEY = 'alghaith-admin-order-alerts-muted';
const ICON_URL = 'https://www.alghaithst.com/logo.png';

type AudioContextCtor = typeof AudioContext;

let audioCtx: AudioContext | null = null;

export function notificationSupported() {
  return typeof window !== 'undefined' && 'Notification' in window;
}

export function getNotificationPermission(): NotificationPermission | 'unsupported' {
  if (!notificationSupported()) return 'unsupported';
  return Notification.permission;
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

export async function requestBrowserNotificationPermission(): Promise<
  NotificationPermission | 'unsupported'
> {
  if (!notificationSupported()) return 'unsupported';
  const result = await Notification.requestPermission();
  setBrowserAlertsEnabled(result === 'granted');
  if (result === 'granted') {
    setOrderAlertsMuted(false);
    unlockAlertAudio();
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

export function showDesktopNotification(options: {
  title: string;
  body: string;
  tag?: string;
  href?: string;
}) {
  if (!notificationSupported()) return;
  if (Notification.permission !== 'granted') return;
  if (!isBrowserAlertsEnabled()) return;

  try {
    const notification = new Notification(options.title, {
      body: options.body,
      icon: ICON_URL,
      badge: ICON_URL,
      tag: options.tag || `alghaith-admin-${Date.now()}`,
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
    // Safari / Windows policy
  }
}
