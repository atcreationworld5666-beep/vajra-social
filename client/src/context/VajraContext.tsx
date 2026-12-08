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
