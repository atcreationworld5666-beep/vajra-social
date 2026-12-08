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
