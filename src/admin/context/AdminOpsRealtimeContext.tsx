import React, {
  createContext,
  useCallback,
  useContext,
  useEffect,
  useMemo,
  useRef,
  useState,
} from 'react';
import { io, type Socket } from 'socket.io-client';
import { useAdminToken } from './AuthContext';

export type AdminLiveOpsEvent = {
  type?: string;
  orderId?: string;
  orderNumber?: string;
  requestNumber?: string;
  id?: string;
  subject?: string;
  body?: string;
  title?: string;
  threadId?: string;
  senderPhone?: string;
  senderName?: string;
  preview?: string;
};

type Listener = (event: AdminLiveOpsEvent) => void;

type AdminOpsRealtimeState = {
  connected: boolean;
  subscribe: (listener: Listener) => () => void;
};

const AdminOpsRealtimeContext = createContext<AdminOpsRealtimeState | null>(null);

function realtimeAuth(url: string, token: string): { token?: string } {
  try {
    const endpoint = new URL(url);
    if (endpoint.protocol === 'https:' && ['alghaith-realtime.alghaithapp.workers.dev', 'realtime.alghaithst.com'].includes(endpoint.hostname)) {
      return { token };
    }
  } catch { /* Keep the legacy connection without a token. */ }
  return {};
}

export function AdminOpsRealtimeProvider({ children }: { children: React.ReactNode }) {
  const token = useAdminToken();
  const [connected, setConnected] = useState(false);
  const listenersRef = useRef(new Set<Listener>());
  const socketRef = useRef<Socket | null>(null);

  const subscribe = useCallback((listener: Listener) => {
    listenersRef.current.add(listener);
    return () => {
      listenersRef.current.delete(listener);
    };
  }, []);

  useEffect(() => {
    if (!token) return undefined;

    const url =
      (import.meta.env.VITE_SOCKET_URL as string | undefined) ||
      'https://socket.alghaithst.com';
    const socket = io(url, {
      transports: ['websocket', 'polling'],
      auth: realtimeAuth(url, token),
      upgrade: true,
      timeout: 12000,
      reconnection: true,
      reconnectionAttempts: Infinity,
      reconnectionDelay: 400,
      reconnectionDelayMax: 4000,
    });
    socketRef.current = socket;

    socket.on('connect', () => {
      setConnected(true);
      socket.emit('join', 'admin:ops');
    });
    socket.on('disconnect', () => setConnected(false));
    socket.on('connect_error', () => setConnected(false));
    socket.on('live:ops', (payload: AdminLiveOpsEvent) => {
      const event = payload && typeof payload === 'object' ? payload : {};
      listenersRef.current.forEach((listener) => {
        try {
          listener(event);
        } catch {
          // ignore listener errors
        }
      });
    });

    const onVisible = () => {
      if (document.visibilityState === 'visible' && !socket.connected) {
        socket.connect();
      }
    };
    document.addEventListener('visibilitychange', onVisible);
    window.addEventListener('focus', onVisible);

    return () => {
      document.removeEventListener('visibilitychange', onVisible);
      window.removeEventListener('focus', onVisible);
      socket.disconnect();
      socketRef.current = null;
      setConnected(false);
    };
  }, [token]);

  const value = useMemo(
    () => ({
      connected,
      subscribe,
    }),
    [connected, subscribe],
  );

  return (
    <AdminOpsRealtimeContext.Provider value={value}>{children}</AdminOpsRealtimeContext.Provider>
  );
}

export function useAdminOpsRealtime(): AdminOpsRealtimeState {
  const ctx = useContext(AdminOpsRealtimeContext);
  if (!ctx) {
    throw new Error('useAdminOpsRealtime must be used within AdminOpsRealtimeProvider');
  }
  return ctx;
}
