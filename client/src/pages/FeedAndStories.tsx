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
