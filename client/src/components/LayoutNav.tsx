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
