import React, { createContext, useCallback, useContext, useEffect, useMemo, useRef, useState } from 'react';
import type { AdminPermissions } from '../../admin-types';
import { DEFAULT_ADMIN_PERMISSIONS } from '../../admin-types';
import { ApiError, loadMyAdminRole } from '../../admin-api';

const SESSION_KEY = 'alghaith-admin-session-v1';

function readStoredToken(): string | null {
  try {
    const fromLocal = localStorage.getItem(SESSION_KEY);
    if (fromLocal) return fromLocal;

    // ترحيل جلسة قديمة من sessionStorage (كانت تُمسح عند إغلاق التبويب).
    const fromSession = sessionStorage.getItem(SESSION_KEY);
    if (fromSession) {
      localStorage.setItem(SESSION_KEY, fromSession);
      sessionStorage.removeItem(SESSION_KEY);
      return fromSession;
    }
  } catch {
    // private mode / storage blocked
  }
  return null;
}

function writeStoredToken(token: string | null) {
  try {
    if (token) {
      localStorage.setItem(SESSION_KEY, token);
    } else {
      localStorage.removeItem(SESSION_KEY);
    }
    sessionStorage.removeItem(SESSION_KEY);
  } catch {
    // private mode / storage blocked
  }
}

interface AuthState {
  token: string | null;
  role: string | null;
  permissions: AdminPermissions | null;
  isLoading: boolean;
  authError: string | null;
  setToken: (token: string | null) => void;
  refreshRole: () => Promise<void>;
  hasPermission: (key: keyof AdminPermissions) => boolean;
}

const AuthContext = createContext<AuthState | null>(null);

export function AuthProvider({ children }: { children: React.ReactNode }) {
  const [token, setTokenState] = useState<string | null>(() => readStoredToken());
  const [role, setRole] = useState<string | null>(null);
  const [permissions, setPermissions] = useState<AdminPermissions | null>(null);
  const [isLoading, setIsLoading] = useState(Boolean(token));
  const [authError, setAuthError] = useState<string | null>(null);
  const requestVersion = useRef(0);

  const refreshRole = useCallback(async () => {
    const version = ++requestVersion.current;
    if (!token) {
      setRole(null);
      setPermissions(null);
      setIsLoading(false);
      return;
    }
    setIsLoading(true);
    setAuthError(null);
    try {
      const data = await loadMyAdminRole(token);
      if (version !== requestVersion.current) return;
      setRole(data.role || null);
      setPermissions(data.permissions || null);
      if (!data.role) {
        requestVersion.current += 1;
        writeStoredToken(null);
        setTokenState(null);
        setAuthError('هذا الرقم غير مخوّل لدخول لوحة الإدارة.');
        setIsLoading(false);
      }
    } catch (error) {
      if (version !== requestVersion.current) return;
      const status = error instanceof ApiError ? error.status : 0;
      let message =
        error instanceof Error && error.message.trim()
          ? error.message
          : 'تعذّر التحقق من صلاحية الإدارة.';

      if (status === 429 || /too many requests/i.test(message)) {
        message = 'الخادم مشغول مؤقتاً (طلبات كثيرة). انتظر لحظات ثم أعد المحاولة.';
      }

      // امسح الجلسة فقط عند توكن باطل/ملغى — أخطاء الشبكة تُعرض مع إعادة المحاولة.
      if (status === 401 || status === 403) {
        requestVersion.current += 1;
        writeStoredToken(null);
        setTokenState(null);
        setRole(null);
        setPermissions(null);
        setAuthError(message || 'هذا الرقم غير مخوّل لدخول لوحة الإدارة.');
        setIsLoading(false);
      } else {
        setAuthError(message);
      }
    } finally {
      if (version === requestVersion.current) setIsLoading(false);
    }
  }, [token]);

  useEffect(() => {
    void refreshRole();
    return () => { requestVersion.current += 1; };
  }, [refreshRole]);

  // إعادة محاولة تلقائية مرة واحدة عند 429 حتى لا تُغلق اللوحة بسبب ضغط مؤقت.
  const rateLimitRetryRef = useRef(false);
  useEffect(() => {
    if (!token) {
      rateLimitRetryRef.current = false;
      return;
    }
    if (role || !authError) return;
    if (!/طلبات كثيرة|Too many requests/i.test(authError)) return;
    if (rateLimitRetryRef.current) return;
    rateLimitRetryRef.current = true;
    const timer = window.setTimeout(() => {
      void refreshRole();
    }, 2500);
    return () => window.clearTimeout(timer);
  }, [token, role, authError, refreshRole]);

  const setToken = useCallback((next: string | null) => {
    requestVersion.current += 1;
    writeStoredToken(next);
    setRole(null);
    setPermissions(null);
    setAuthError(null);
    setIsLoading(Boolean(next));
    setTokenState(next);
  }, []);

  const hasPermission = useCallback(
    (key: keyof AdminPermissions) => {
      if (role === 'super_admin') return true;
      if (permissions?.[key]) return true;
      if ((role === 'admin' || role === 'moderator') && !permissions) {
        return Boolean(DEFAULT_ADMIN_PERMISSIONS[key]);
      }
      return false;
    },
    [permissions, role],
  );

  const value = useMemo(
    () => ({
      token,
      role,
      permissions,
      isLoading,
      authError,
      setToken,
      refreshRole,
      hasPermission,
    }),
    [token, role, permissions, isLoading, authError, setToken, refreshRole, hasPermission],
  );

  return <AuthContext.Provider value={value}>{children}</AuthContext.Provider>;
}

export function useAuth() {
  const ctx = useContext(AuthContext);
  if (!ctx) throw new Error('useAuth outside AuthProvider');
  return ctx;
}

export function useAdminToken() {
  const { token } = useAuth();
  if (!token) throw new Error('Not authenticated');
  return token;
}
