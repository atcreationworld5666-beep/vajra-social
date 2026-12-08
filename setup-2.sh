#!/usr/bin/env bash
set -e

cat << 'VAJRA_EOF' > client/src/components/VajraLogo.tsx
import React from 'react';
export const VajraLogo: React.FC<{ size?: number; showTagline?: boolean }> = ({ size = 36, showTagline = false }) => (
  <div className="inline-flex items-center gap-2.5 select-none">
    <svg width={size} height={size} viewBox="0 0 64 64" fill="none" aria-label="VAJRA SOCIAL Logo">
      <defs>
        <linearGradient id="vajraRoyal" x1="6" y1="6" x2="58" y2="58" gradientUnits="userSpaceOnUse">
          <stop offset="0%" stopColor="#F04F67" /><stop offset="55%" stopColor="#C13B70" /><stop offset="100%" stopColor="#D5AC69" />
        </linearGradient>
      </defs>
      <rect x="4" y="4" width="56" height="56" rx="16" fill="#17131C" stroke="url(#vajraRoyal)" strokeWidth="2.5" />
      <path d="M16 17L29.5 48H34.5L48 17H40L32 36L24 17H16Z" fill="url(#vajraRoyal)" />
      <path d="M34 13L27.5 29H33.5L29.5 43L40.5 25H33.5L34 13Z" fill="#F6F0E8" />
    </svg>
    <div className="leading-none">
      <div className="font-serif font-bold text-lg sm:text-xl tracking-wide bg-gradient-to-r from-[#F6F0E8] via-[#D5AC69] to-[#F04F67] bg-clip-text text-transparent">
        VAJRA SOCIAL
      </div>
      {showTagline && <div className="text-[10px] tracking-[0.18em] uppercase text-[#D5AC69] mt-0.5">Create. Connect. Share. Inspire.</div>}
    </div>
  </div>
);
VAJRA_EOF

cat << 'VAJRA_EOF' > client/src/components/AuthScreen.tsx
import React, { useState } from 'react';
import { Lock, Mail, Sparkles, User } from 'lucide-react';
import { apiFetch } from '../lib/api';
import { useVajra } from '../context/VajraContext';
import { UserAccount } from '../types';
import { VajraLogo } from './VajraLogo';

export const AuthScreen: React.FC = () => {
  const { setUser, notify } = useVajra();
  const [mode, setMode] = useState<'login' | 'register' | 'recover'>('login');
  const [email, setEmail] = useState('');
  const [password, setPassword] = useState('');
  const [username, setUsername] = useState('');
  const [displayName, setDisplayName] = useState('');
  const [error, setError] = useState<string | null>(null);
  const [busy, setBusy] = useState(false);

  const submit = async (e: React.FormEvent) => {
    e.preventDefault();
    setError(null); setBusy(true);
    try {
      if (mode === 'recover') {
        const res = await apiFetch<{ message: string }>('/auth/recover', { method: 'POST', body: JSON.stringify({ email }) });
        notify(res.message); setMode('login');
      } else if (mode === 'register') {
        const res = await apiFetch<{ token: string; user: UserAccount }>('/auth/register', { method: 'POST', body: JSON.stringify({ email, password, username, displayName }) });
        localStorage.setItem('vajra_token', res.token); setUser(res.user);
      } else {
        const res = await apiFetch<{ token: string; user: UserAccount }>('/auth/login', { method: 'POST', body: JSON.stringify({ email, password }) });
        localStorage.setItem('vajra_token', res.token); setUser(res.user);
      }
    } catch (err: unknown) { setError(err instanceof Error ? err.message : 'Auth error'); }
    finally { setBusy(false); }
  };

  return (
    <div className="min-h-screen flex items-center justify-center p-4 bg-[#17131C] text-[#F6F0E8]">
      <div className="w-full max-w-md vajra-panel rounded-3xl p-7 shadow-2xl space-y-6">
        <div className="text-center flex flex-col items-center">
          <VajraLogo size={48} showTagline />
          <p className="text-xs text-[#C2B5BF] mt-3">Unified account for Social, Reels, Videos, Studios, Live & Messaging.</p>
        </div>
        <div className="flex gap-1.5 p-1 rounded-2xl vajra-card text-xs font-semibold">
          {(['login', 'register', 'recover'] as const).map((m) => (
            <button key={m} onClick={() => setMode(m)} className={`flex-1 py-2 rounded-xl capitalize ${mode === m ? 'vajra-grad text-white' : 'opacity-70'}`}>{m}</button>
          ))}
        </div>
        {error && <div className="p-3 rounded-xl bg-[#F04F67]/20 border border-[#F04F67] text-xs">{error}</div>}
        <form onSubmit={submit} className="space-y-3">
          {mode === 'register' && (
            <>
              <div className="flex items-center gap-2 px-3.5 py-2.5 rounded-xl vajra-card"><Sparkles className="w-4 h-4 text-[#D5AC69]" /><input value={displayName} onChange={(e) => setDisplayName(e.target.value)} placeholder="Display Name" className="bg-transparent w-full text-sm outline-none" required /></div>
              <div className="flex items-center gap-2 px-3.5 py-2.5 rounded-xl vajra-card"><User className="w-4 h-4 text-[#D5AC69]" /><input value={username} onChange={(e) => setUsername(e.target.value)} placeholder="Username" className="bg-transparent w-full text-sm outline-none" required /></div>
            </>
          )}
          <div className="flex items-center gap-2 px-3.5 py-2.5 rounded-xl vajra-card"><Mail className="w-4 h-4 text-[#D5AC69]" /><input type="email" value={email} onChange={(e) => setEmail(e.target.value)} placeholder="Email" className="bg-transparent w-full text-sm outline-none" required /></div>
          {mode !== 'recover' && <div className="flex items-center gap-2 px-3.5 py-2.5 rounded-xl vajra-card"><Lock className="w-4 h-4 text-[#D5AC69]" /><input type="password" value={password} onChange={(e) => setPassword(e.target.value)} placeholder="Password (min 6)" className="bg-transparent w-full text-sm outline-none" required /></div>}
          <button disabled={busy} type="submit" className="w-full py-3 rounded-xl vajra-grad text-white font-semibold text-sm">{busy ? 'Please wait...' : mode === 'login' ? 'Sign In' : mode === 'register' ? 'Create Account' : 'Recover'}</button>
        </form>
      </div>
    </div>
  );
};
VAJRA_EOF

cat << 'VAJRA_EOF' > client/src/components/LayoutNav.tsx
import React, { useState } from 'react';
import { Bell, Compass, Film, Home, Image, LogOut, Menu, MessageCircle, Moon, Music, PlusSquare, Radio, Scissors, Shield, Sun, TrendingUp, User, Video, X } from 'lucide-react';
import { useVajra } from '../context/VajraContext';
import { NavPage } from '../types';
import { VajraLogo } from './VajraLogo';

export const LayoutNav: React.FC<{ children: React.ReactNode }> = ({ children }) => {
  const { user, page, setPage, openProfile, theme, toggleTheme, setCreateOpen, logout, toast } = useVajra();
  const [drawer, setDrawer] = useState(false);

  const items: { id: NavPage; label: string; icon: React.ReactNode; adminOnly?: boolean }[] = [
    { id: 'home', label: 'Home', icon: <Home className="w-5 h-5" /> },
    { id: 'explore', label: 'Explore', icon: <Compass className="w-5 h-5" /> },
    { id: 'reels', label: 'Reels', icon: <Film className="w-5 h-5" /> },
    { id: 'videos', label: 'Videos', icon: <Video className="w-5 h-5" /> },
    { id: 'video-editor', label: 'Video Editor', icon: <Scissors className="w-5 h-5" /> },
    { id: 'photo-editor', label: 'Photo Editor', icon: <Image className="w-5 h-5" /> },
    { id: 'music', label: 'Music Library', icon: <Music className="w-5 h-5" /> },
    { id: 'live', label: 'Live Streaming', icon: <Radio className="w-5 h-5 text-[#F04F67]" /> },
    { id: 'messages', label: 'Messages', icon: <MessageCircle className="w-5 h-5" /> },
    { id: 'notifications', label: 'Notifications', icon: <Bell className="w-5 h-5" /> },
    { id: 'creator', label: 'Creator Studio', icon: <TrendingUp className="w-5 h-5 text-[#D5AC69]" /> },
    { id: 'admin', label: 'Admin Dashboard', icon: <Shield className="w-5 h-5" />, adminOnly: true },
  ];
  const visible = items.filter((i) => !i.adminOnly || user?.role === 'admin' || user?.role === 'moderator');
  const go = (id: NavPage) => { if (id === 'profile' && user) openProfile(user.id); else setPage(id); setDrawer(false); };

  return (
    <div className="min-h-screen flex flex-col lg:flex-row">
      <aside className="hidden lg:flex lg:w-64 fixed inset-y-0 left-0 vajra-panel border-r p-4 flex-col z-30">
        <div className="mb-5 cursor-pointer" onClick={() => go('home')}><VajraLogo size={34} showTagline /></div>
        <button onClick={() => setCreateOpen(true)} className="w-full py-2.5 px-3 mb-3 rounded-xl vajra-grad text-white text-sm font-semibold flex items-center justify-center gap-2"><PlusSquare className="w-4 h-4" /> Create</button>
        <nav className="flex-1 space-y-1 overflow-y-auto">
          {visible.map((it) => (
            <button key={it.id} onClick={() => go(it.id)} className={`w-full flex items-center gap-3 px-3 py-2.5 rounded-xl text-sm font-medium ${page === it.id ? 'vajra-grad text-white' : 'hover:bg-white/5 opacity-85'}`}>
              {it.icon}<span>{it.label}</span>
            </button>
          ))}
        </nav>
        <div className="pt-3 border-t border-[var(--v-border)] flex items-center justify-between">
          <button onClick={() => user && openProfile(user.id)} className="flex items-center gap-2 text-left min-w-0">
            <div className="w-8 h-8 rounded-full vajra-gold-grad flex items-center justify-center text-xs font-bold text-[#17131C] shrink-0">{user?.display_name?.[0] || 'V'}</div>
            <div className="min-w-0"><p className="text-xs font-semibold truncate">{user?.display_name}</p><p className="text-[11px] opacity-65 truncate">@{user?.username}</p></div>
          </button>
          <button onClick={toggleTheme} className="p-2 rounded-lg vajra-card">{theme === 'dark' ? <Sun className="w-4 h-4 text-[#D5AC69]" /> : <Moon className="w-4 h-4" />}</button>
          <button onClick={logout} className="p-2 rounded-lg vajra-card text-[#F04F67]"><LogOut className="w-4 h-4" /></button>
        </div>
      </aside>
      <header className="lg:hidden sticky top-0 z-30 vajra-panel border-b px-4 h-14 flex items-center justify-between">
        <button onClick={() => setDrawer(true)} className="p-2 -ml-2"><Menu className="w-5 h-5" /></button>
        <VajraLogo size={28} />
        <div className="flex items-center gap-2">
          <button onClick={toggleTheme} className="p-1.5 rounded-lg vajra-card">{theme === 'dark' ? <Sun className="w-4 h-4 text-[#D5AC69]" /> : <Moon className="w-4 h-4" />}</button>
          <button onClick={() => go('notifications')} className="p-1.5"><Bell className="w-5 h-5" /></button>
        </div>
      </header>
      {drawer && (
        <div className="fixed inset-0 z-50 lg:hidden flex">
          <div className="fixed inset-0 bg-black/70" onClick={() => setDrawer(false)} />
          <div className="relative w-72 vajra-panel p-4 flex flex-col z-10 overflow-y-auto">
            <div className="flex justify-between items-center mb-4"><VajraLogo size={30} /><button onClick={() => setDrawer(false)}><X className="w-5 h-5" /></button></div>
            <div className="space-y-1 flex-1">{visible.map((it) => (<button key={it.id} onClick={() => go(it.id)} className={`w-full flex items-center gap-3 px-3 py-2.5 rounded-xl text-sm ${page === it.id ? 'vajra-grad text-white' : ''}`}>{it.icon}<span>{it.label}</span></button>))}</div>
            <button onClick={logout} className="mt-4 py-2 rounded-xl vajra-card text-[#F04F67] text-sm font-semibold">Logout</button>
          </div>
        </div>
      )}
      <main className="flex-1 lg:pl-64 pb-20 lg:pb-8">{children}</main>
      <nav className="lg:hidden fixed bottom-0 inset-x-0 z-40 vajra-panel border-t h-16 px-2 flex items-center justify-around text-[11px]">
        <button onClick={() => go('home')} className={`flex flex-col items-center ${page === 'home' ? 'text-[#F04F67]' : 'opacity-70'}`}><Home className="w-5 h-5" />Home</button>
        <button onClick={() => go('explore')} className={`flex flex-col items-center ${page === 'explore' ? 'text-[#F04F67]' : 'opacity-70'}`}><Compass className="w-5 h-5" />Explore</button>
        <button onClick={() => setCreateOpen(true)} className="w-11 h-11 rounded-2xl vajra-grad text-white flex items-center justify-center"><PlusSquare className="w-5 h-5" /></button>
        <button onClick={() => go('reels')} className={`flex flex-col items-center ${page === 'reels' ? 'text-[#F04F67]' : 'opacity-70'}`}><Film className="w-5 h-5" />Reels</button>
        <button onClick={() => go('profile')} className={`flex flex-col items-center ${page === 'profile' ? 'text-[#F04F67]' : 'opacity-70'}`}><User className="w-5 h-5" />Profile</button>
      </nav>
      {toast && <div className="fixed top-16 lg:top-4 right-4 z-50 px-4 py-2.5 rounded-xl vajra-grad text-white text-xs font-semibold shadow-xl">{toast}</div>}
    </div>
  );
};
VAJRA_EOF

cat << 'VAJRA_EOF' > client/src/pages/FeedAndStories.tsx
import React, { useEffect, useState } from 'react';
import { Bookmark, ChevronLeft, ChevronRight, Edit3, Flag, Heart, MapPin, MessageCircle, Music, Plus, Repeat2, Send, Share2, Trash2, X } from 'lucide-react';
import { apiFetch, resolveMediaUrl, uploadAssetToBackend } from '../lib/api';
import { useVajra } from '../context/VajraContext';
import { ContentItem } from '../types';

interface StoryRow { id: string; author_id: string; username: string; display_name: string; media_url?: string; text_overlay?: string; bg_color: string; }
interface CommentRow { id: string; parent_id: string | null; username: string; body: string; created_at: string; }

export const FeedAndStories: React.FC = () => {
  const { user, openProfile, createOpen, setCreateOpen, stagedPublish, setStagedPublish, setShareTargetContent, setPage, notify } = useVajra();
  const [posts, setPosts] = useState<ContentItem[]>([]);
  const [stories, setStories] = useState<StoryRow[]>([]);
  const [slideMap, setSlideMap] = useState<Record<string, number>>({});
  const [activeStory, setActiveStory] = useState<StoryRow | null>(null);
  const [storyComposer, setStoryComposer] = useState(false);
  const [storyText, setStoryText] = useState('');
  const [storyFile, setStoryFile] = useState<File | null>(null);
  const [openCommentsId, setOpenCommentsId] = useState<string | null>(null);
  const [comments, setComments] = useState<CommentRow[]>([]);
  const [commentInput, setCommentInput] = useState('');
  const [replyingTo, setReplyingTo] = useState<CommentRow | null>(null);
  const [editingPostId, setEditingPostId] = useState<string | null>(null);
  const [editCaption, setEditCaption] = useState('');

  const loadFeed = async () => {
    try {
      const [f, s] = await Promise.all([apiFetch<{ items: ContentItem[] }>('/content?kind=post'), apiFetch<{ stories: StoryRow[] }>('/stories')]);
      setPosts(f.items); setStories(s.stories);
    } catch {}
  };
  useEffect(() => { loadFeed(); }, []);

  const react = async (id: string, reaction: 'like' | 'save' | 'repost') => {
    const res = await apiFetch<{ active: boolean }>(`/content/${id}/react`, { method: 'POST', body: JSON.stringify({ reaction }) });
    setPosts((prev) => prev.map((p) => (p.id !== id ? p : reaction === 'like' ? { ...p, likes_count: p.likes_count + (res.active ? 1 : -1) } : reaction === 'save' ? { ...p, saves_count: p.saves_count + (res.active ? 1 : -1) } : p)));
  };

  const loadComments = async (id: string) => {
    if (openCommentsId === id) { setOpenCommentsId(null); setReplyingTo(null); return; }
    const res = await apiFetch<{ comments: CommentRow[] }>(`/content/${id}/comments`);
    setComments(res.comments); setOpenCommentsId(id); setReplyingTo(null);
  };

  const submitComment = async (id: string) => {
    if (!commentInput.trim()) return;
    await apiFetch(`/content/${id}/comments`, { method: 'POST', body: JSON.stringify({ body: commentInput, parent_id: replyingTo?.id }) });
    setCommentInput(''); setReplyingTo(null);
    const res = await apiFetch<{ comments: CommentRow[] }>(`/content/${id}/comments`);
    setComments(res.comments);
  };

  return (
    <div className="max-w-2xl mx-auto p-4 space-y-5">
      <div className="flex items-center gap-3 overflow-x-auto pb-2">
        <button onClick={() => setStoryComposer(true)} className="flex flex-col items-center gap-1 shrink-0">
          <div className="w-16 h-16 rounded-full vajra-card border-2 border-dashed border-[#D5AC69] flex items-center justify-center"><Plus className="w-6 h-6 text-[#D5AC69]" /></div>
          <span className="text-[11px]">Add Story</span>
        </button>
        {stories.map((st) => (
          <button key={st.id} onClick={() => setActiveStory(st)} className="flex flex-col items-center gap-1 shrink-0">
            <div className="p-[2px] rounded-full vajra-gold-grad"><div className="w-14 h-14 rounded-full bg-[#17131C] flex items-center justify-center text-sm font-bold overflow-hidden">{st.media_url ? <img src={resolveMediaUrl(st.media_url)} alt="" className="w-full h-full object-cover" /> : st.display_name[0]}</div></div>
            <span className="text-[11px] max-w-[64px] truncate">@{st.username}</span>
          </button>
        ))}
      </div>

      {posts.length === 0 ? (
        <div className="vajra-panel rounded-3xl p-8 text-center space-y-3">
          <p className="font-serif text-xl">Welcome to VAJRA SOCIAL</p>
          <p className="text-xs opacity-75">Create a post, carousel, reel, or edit media in Studio.</p>
          <button onClick={() => setCreateOpen(true)} className="px-5 py-2.5 rounded-xl vajra-grad text-white text-xs font-semibold">+ Create Post</button>
        </div>
      ) : posts.map((p) => {
        const slide = slideMap[p.id] || 0;
        const total = p.media_urls.length;
        const cur = p.media_urls[slide] || p.media_urls[0];
        const isOwner = user?.id === p.author_id;
        return (
          <article key={p.id} className="vajra-panel rounded-3xl overflow-hidden shadow-lg">
            <div className="p-4 flex items-center justify-between">
              <button onClick={() => openProfile(p.author_id)} className="flex items-center gap-3 text-left">
                <div className="w-10 h-10 rounded-full vajra-grad flex items-center justify-center text-white font-bold">{p.display_name[0]}</div>
                <div>
                  <p className="text-sm font-semibold">{p.display_name} {p.is_verified && <span className="text-[#D5AC69]">★</span>}</p>
                  <p className="text-[11px] opacity-70 flex items-center gap-2">@{p.username}{p.location && <span className="inline-flex items-center gap-0.5"><MapPin className="w-3 h-3" />{p.location}</span>}</p>
                </div>
              </button>
              <div className="flex items-center gap-1">
                {isOwner && (
                  <>
                    <button onClick={() => { setEditingPostId(p.id); setEditCaption(p.caption); }} className="p-2"><Edit3 className="w-4 h-4 text-[#D5AC69]" /></button>
                    <button onClick={async () => { await apiFetch(`/content/${p.id}`, { method: 'DELETE' }); setPosts((x) => x.filter((i) => i.id !== p.id)); notify('Deleted'); }} className="p-2"><Trash2 className="w-4 h-4 text-[#F04F67]" /></button>
                  </>
                )}
                <button onClick={async () => { await apiFetch('/reports', { method: 'POST', body: JSON.stringify({ target_type: 'content', target_id: p.id, reason: 'Report' }) }); notify('Reported'); }} className="p-2 opacity-70"><Flag className="w-4 h-4" /></button>
              </div>
            </div>
            {cur && (
              <div className="relative bg-black max-h-[540px] flex items-center justify-center overflow-hidden">
                {cur.type === 'video' ? <video src={resolveMediaUrl(cur.url)} controls className="w-full max-h-[540px]" /> : <img src={resolveMediaUrl(cur.url)} alt="Post" loading="lazy" className="w-full object-co
