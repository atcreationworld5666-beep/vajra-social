#!/usr/bin/env bash
set -e
mkdir -p client/src/lib client/src/context

cat << 'VAJRA_EOF' > client/src/types.ts
export type NavPage = 'home' | 'explore' | 'reels' | 'videos' | 'video-editor' | 'photo-editor' | 'music' | 'live' | 'messages' | 'notifications' | 'creator' | 'admin' | 'profile';
export interface UserAccount { id: string; email: string; username: string; display_name: string; bio: string; avatar_url: string; cover_url: string; website: string; account_type: 'personal' | 'creator' | 'professional'; role: 'user' | 'moderator' | 'admin'; is_private: boolean; is_verified: boolean; theme_preference: 'dark' | 'light'; }
export interface ContentItem { id: string; author_id: string; username: string; display_name: string; avatar_url: string; is_verified: boolean; kind: 'post' | 'reel' | 'video' | 'community'; title?: string; caption: string; media_urls: { type: 'image' | 'video'; url: string }[]; thumbnail_url?: string; category: string; location?: string; music_attribution?: string; privacy: 'public' | 'followers' | 'private'; status: 'published' | 'draft' | 'scheduled' | 'removed'; views_count: number; likes_count: number; saves_count: number; comments_count: number; created_at: string; }
export interface MusicTrack { id: string; title: string; artist: string; category: string; region: string; audio_url?: string; duration_sec: number; license_type: 'royalty_free' | 'licensed_partner' | 'original_user'; attribution_text: string; }
export interface StagedPublish { url: string; type: 'image' | 'video'; targetKind: 'post' | 'reel' | 'video'; musicAttribution?: string; }
VAJRA_EOF

cat << 'VAJRA_EOF' > client/src/lib/api.ts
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
VAJRA_EOF

cat << 'VAJRA_EOF' > client/src/context/VajraContext.tsx
import React, { createContext, useContext, useEffect, useState } from 'react';
import { Socket } from 'socket.io-client';
import { apiFetch, createSocket } from '../lib/api';
import { ContentItem, MusicTrack, NavPage, StagedPublish, UserAccount } from '../types';

interface VajraContextValue {
  user: UserAccount | null; setUser: (u: UserAccount | null) => void;
  page: NavPage; setPage: (p: NavPage) => void;
  viewedProfileId: string | null; openProfile: (id: string) => void;
  theme: 'dark' | 'light'; toggleTheme: () => void;
  toast: string | null; notify: (msg: string) => void;
  socket: Socket | null; onlineUserIds: string[];
  createOpen: boolean; setCreateOpen: (v: boolean) => void;
  stagedPublish: StagedPublish | null; setStagedPublish: (s: StagedPublish | null) => void;
  editorAudioAsset: MusicTrack | null; setEditorAudioAsset: (t: MusicTrack | null) => void;
  shareTargetContent: ContentItem | null; setShareTargetContent: (c: ContentItem | null) => void;
  logout: () => void;
}
const VajraContext = createContext<VajraContextValue | null>(null);

export const VajraProvider: React.FC<{ children: React.ReactNode }> = ({ children }) => {
  const [user, setUser] = useState<UserAccount | null>(null);
  const [page, setPage] = useState<NavPage>('home');
  const [viewedProfileId, setViewedProfileId] = useState<string | null>(null);
  const [theme, setTheme] = useState<'dark' | 'light'>(() => (localStorage.getItem('vajra_theme') as 'dark' | 'light') || 'dark');
  const [toast, setToast] = useState<string | null>(null);
  const [socket, setSocket] = useState<Socket | null>(null);
  const [onlineUserIds, setOnlineUserIds] = useState<string[]>([]);
  const [createOpen, setCreateOpen] = useState(false);
  const [stagedPublish, setStagedPublish] = useState<StagedPublish | null>(null);
  const [editorAudioAsset, setEditorAudioAsset] = useState<MusicTrack | null>(null);
  const [shareTargetContent, setShareTargetContent] = useState<ContentItem | null>(null);

  const notify = (msg: string) => { setToast(msg); setTimeout(() => setToast((c) => (c === msg ? null : c)), 3200); };
  useEffect(() => { document.documentElement.setAttribute('data-theme', theme); localStorage.setItem('vajra_theme', theme); }, [theme]);
  useEffect(() => {
    if (!localStorage.getItem('vajra_token')) return;
    apiFetch<{ user: UserAccount }>('/auth/me').then((r) => setUser(r.user)).catch(() => {});
  }, []);
  useEffect(() => {
    if (!user) return;
    const s = createSocket(user.id);
    s.on('presence:update', (ids: string[]) => setOnlineUserIds(ids));
    setSocket(s);
    return () => { s.disconnect(); };
  }, [user?.id]);

  return (
    <VajraContext.Provider value={{
      user, setUser, page, setPage, viewedProfileId,
      openProfile: (id) => { setViewedProfileId(id); setPage('profile'); },
      theme, toggleTheme: () => setTheme((t) => (t === 'dark' ? 'light' : 'dark')),
      toast, notify, socket, onlineUserIds, createOpen, setCreateOpen,
      stagedPublish, setStagedPublish, editorAudioAsset, setEditorAudioAsset,
      shareTargetContent, setShareTargetContent,
      logout: () => { localStorage.removeItem('vajra_token'); setUser(null); socket?.disconnect(); },
    }}>
      {children}
    </VajraContext.Provider>
  );
};
export const useVajra = () => { const c = useContext(VajraContext); if (!c) throw new Error('useVajra missing'); return c; };
VAJRA_EOF

echo "Patch core2 done!"
