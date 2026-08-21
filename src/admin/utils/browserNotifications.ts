const ENABLED_KEY = 'alghaith-admin-browser-alerts';
const MUTED_KEY = 'alghaith-admin-order-alerts-muted';
const ICON_URL = 'https://www.alghaithst.com/logo.png';

type AudioContextCtor = typeof AudioContext;

let audioCtx: AudioContext | null = null;
let nativeGranted: boolean | null = null;

export function isRunningInTauri() {
  if (typeof window === 'undefined') return false;
  const w = window as Window & { isTauri?: boolean; __TAURI_INTERNALS__?: unknown };
  return Boolean(w.isTauri || w.__TAURI_INTERNALS__);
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

export async function syncNativeNotificationPermission(): Promise<
  NotificationPermission | 'unsupported'
> {
  if (!isRunningInTauri()) return getNotificationPermission();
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
      }
      return result;
    } catch {
      // fall through to browser API
    }
  }

  if (typeof window === 'undefined' || !('Notification' in window)) return 'unsupported';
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
      gain.gain.exponentialRampToValueAtTime(0.0001, start + 0.22);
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
