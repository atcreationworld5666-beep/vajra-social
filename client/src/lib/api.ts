import { io, Socket } from 'socket.io-client';
export const API_BASE = import.meta.env.VITE_API_URL || 'http://localhost:4000';
export function resolveMediaUrl(url?: string | null): string {
  if (!url) return '';
  if (url.startsWith('http') || url.startsWith('blob:') || url.startsWith('data:')) return url;
  return `${API_BASE}${url}`;
}
export async function apiFetch<T>(path: string, options: RequestInit = {}): Promise<T> {
  const token = localStorage.getItem('vajra_token');
  const headers: Record<string, string> = { ...(options.headers as Record<string, string>) };
  if (!(options.body instanceof FormData)) headers['Content-Type'] = 'application/json';
  if (token) headers['Authorization'] = `Bearer ${token}`;
  const res = await fetch(`${API_BASE}/api${path}`, { ...options, headers });
  const data = await res.json().catch(() => ({}));
  if (!res.ok) throw new Error(data.error || `Request failed (${res.status})`);
  return data as T;
}
export async function uploadAssetToBackend(file: File | Blob, filename = 'media.webm') {
  const fd = new FormData();
  fd.append('file', file, filename);
  return apiFetch<{ asset: { id: string; original_url: string; media_type: 'image' | 'video' | 'audio' } }>('/media/upload', { method: 'POST', body: fd });
}
export function createSocket(userId?: string): Socket {
  return io(API_BASE, { auth: { userId }, autoConnect: true });
}
