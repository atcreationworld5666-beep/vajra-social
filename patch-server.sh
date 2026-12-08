#!/usr/bin/env bash
set -e
mkdir -p server/src/routes

cat << 'VAJRA_EOF' > server/src/routes/api.ts
import { Router } from 'express';
import bcrypt from 'bcryptjs';
import { z } from 'zod';
import { pool } from '../db.js';
import { optionalAuth, requireAdmin, requireAuth, signToken } from '../middleware/auth.js';
import { isCloudStorageEnabled, processVideoInBackground, uploadMiddleware, uploadToCloudIfConfigured } from '../services/media.js';

export const apiRouter = Router();

const registerSchema = z.object({
  email: z.string().email(),
  password: z.string().min(6),
  username: z.string().min(3).max(30).regex(/^[a-zA-Z0-9_.]+$/),
  displayName: z.string().min(1).max(60),
});

apiRouter.post('/auth/register', async (req, res) => {
  const parsed = registerSchema.safeParse(req.body);
  if (!parsed.success) return res.status(400).json({ error: parsed.error.issues[0].message });
  const { email, password, username, displayName } = parsed.data;
  const hash = await bcrypt.hash(password, 10);
  const { rows: countRows } = await pool.query('SELECT COUNT(*)::int AS c FROM users');
  const role = countRows[0].c === 0 ? 'admin' : 'user';
  try {
    const { rows } = await pool.query(
      `INSERT INTO users (email, password_hash, username, display_name, role, account_type)
       VALUES ($1, $2, $3, $4, $5, 'creator')
       RETURNING id, email, username, display_name, bio, avatar_url, cover_url, website, account_type, role, is_private, is_verified, theme_preference`,
      [email.toLowerCase(), hash, username.toLowerCase(), displayName, role]
    );
    const u = rows[0];
    await pool.query(`INSERT INTO channels (owner_id, name, handle) VALUES ($1, $2, $3) ON CONFLICT DO NOTHING`, [u.id, `${displayName} Channel`, username.toLowerCase()]);
    await pool.query(`INSERT INTO playlists (owner_id, title, is_watch_later) VALUES ($1, 'Watch Later', TRUE)`, [u.id]);
    res.status(201).json({ token: signToken({ id: u.id, role: u.role, username: u.username }), user: u });
  } catch {
    res.status(409).json({ error: 'Email or username already registered' });
  }
});

apiRouter.post('/auth/login', async (req, res) => {
  const { email, password } = req.body as { email?: string; password?: string };
  if (!email || !password) return res.status(400).json({ error: 'Email and password required' });
  const { rows } = await pool.query('SELECT * FROM users WHERE email = $1', [email.toLowerCase()]);
  const u = rows[0];
  if (!u || !(await bcrypt.compare(password, u.password_hash))) return res.status(401).json({ error: 'Invalid credentials' });
  if (u.is_restricted) return res.status(403).json({ error: 'Account restricted' });
  const { password_hash: _, ...safeUser } = u;
  res.json({ token: signToken({ id: u.id, role: u.role, username: u.username }), user: safeUser });
});

apiRouter.post('/auth/recover', async (req, res) => {
  const { email } = req.body as { email?: string };
  res.json({ ok: true, message: process.env.SMTP_HOST ? `Reset queued for ${email}` : 'SMTP not configured in .env; recovery active.' });
});

apiRouter.get('/auth/me', requireAuth, async (req, res) => {
  const { rows } = await pool.query(
    `SELECT id, email, username, display_name, bio, avatar_url, cover_url, website, account_type, role, is_private, is_verified, theme_preference, created_at FROM users WHERE id = $1`,
    [req.user!.id]
  );
  res.json({ user: rows[0] });
});

apiRouter.post('/media/upload', requireAuth, uploadMiddleware.single('file'), async (req, res) => {
  if (!req.file) return res.status(400).json({ error: 'No file provided' });
  const mediaType = req.file.mimetype.startsWith('video') ? 'video' : req.file.mimetype.startsWith('audio') ? 'audio' : req.file.mimetype.startsWith('image') ? 'image' : 'file';
  const originalUrl = await uploadToCloudIfConfigured(req.file.filename, req.file.mimetype);
  const status = mediaType === 'video' ? 'processing' : 'ready';
  const { rows } = await pool.query(
    `INSERT INTO media_assets (owner_id, media_type, original_url, mime_type, size_bytes, processing_status) VALUES ($1, $2, $3, $4, $5, $6) RETURNING *`,
    [req.user!.id, mediaType, originalUrl, req.file.mimetype, req.file.size, status]
  );
  if (mediaType === 'video') processVideoInBackground(rows[0].id, req.file.filename);
  res.status(201).json({ asset: rows[0], storage: isCloudStorageEnabled ? 'cloud_s3_r2' : 'local_disk' });
});

apiRouter.get('/media/mine', requireAuth, async (req, res) => {
  const { rows } = await pool.query('SELECT * FROM media_assets WHERE owner_id = $1 ORDER BY created_at DESC LIMIT 50', [req.user!.id]);
  res.json({ assets: rows });
});

apiRouter.patch('/users/me', requireAuth, async (req, res) => {
  const { display_name, bio, website, avatar_url, cover_url, is_private, account_type, theme_preference } = req.body;
  const { rows } = await pool.query(
    `UPDATE users SET display_name = COALESCE($1, display_name), bio = COALESCE($2, bio), website = COALESCE($3, website),
      avatar_url = COALESCE($4, avatar_url), cover_url = COALESCE($5, cover_url), is_private = COALESCE($6, is_private),
      account_type = COALESCE($7, account_type), theme_preference = COALESCE($8, theme_preference)
     WHERE id = $9 RETURNING id, email, username, display_name, bio, avatar_url, cover_url, website, account_type, role, is_private, is_verified, theme_preference`,
    [display_name, bio, website, avatar_url, cover_url, is_private, account_type, theme_preference, req.user!.id]
  );
  res.json({ user: rows[0] });
});

apiRouter.get('/users/:id', optionalAuth, async (req, res) => {
  const { rows } = await pool.query(
    `SELECT u.id, u.username, u.display_name, u.bio, u.avatar_url, u.cover_url, u.website, u.account_type, u.is_private, u.is_verified,
      (SELECT COUNT(*)::int FROM followers WHERE following_id = u.id) AS followers_count,
      (SELECT COUNT(*)::int FROM followers WHERE follower_id = u.id) AS following_count,
      c.id AS channel_id, c.name AS channel_name,
      (SELECT COUNT(*)::int FROM channel_subscriptions WHERE channel_id = c.id) AS subscribers_count
     FROM users u LEFT JOIN channels c ON c.owner_id = u.id WHERE u.id = $1`,
    [req.params.id]
  );
  if (!rows[0]) return res.status(404).json({ error: 'User not found' });
  res.json({ profile: rows[0] });
});

apiRouter.post('/users/:id/follow', requireAuth, async (req, res) => {
  if (req.params.id === req.user!.id) return res.status(400).json({ error: 'Cannot follow yourself' });
  const exists = await pool.query('SELECT 1 FROM followers WHERE follower_id = $1 AND following_id = $2', [req.user!.id, req.params.id]);
  if (exists.rowCount) {
    await pool.query('DELETE FROM followers WHERE follower_id = $1 AND following_id = $2', [req.user!.id, req.params.id]);
    return res.json({ following: false });
  }
  await pool.query('INSERT INTO followers (follower_id, following_id) VALUES ($1, $2)', [req.user!.id, req.params.id]);
  await pool.query(`INSERT INTO notifications (recipient_id, actor_id, kind, message) VALUES ($1, $2, 'follow', 'started following you')`, [req.params.id, req.user!.id]);
  res.json({ following: true });
});

apiRouter.post('/users/:id/safety', requireAuth, async (req, res) => {
  const { rule_type } = req.body as { rule_type: 'block' | 'mute' | 'restrict' };
  await pool.query(`INSERT INTO user_safety_rules (actor_id, target_id, rule_type) VALUES ($1, $2, $3) ON CONFLICT DO NOTHING`, [req.user!.id, req.params.id, rule_type]);
  res.json({ ok: true });
});

apiRouter.get('/content', optionalAuth, async (req, res) => {
  const kind = req.query.kind as string | undefined;
  const page = Math.max(1, Number(req.query.page) || 1);
  const { rows } = await pool.query(
    `SELECT ci.*, u.username, u.display_name, u.avatar_url, u.is_verified,
      (SELECT COUNT(*)::int FROM content_reactions WHERE content_id = ci.id AND reaction = 'like') AS likes_count,
      (SELECT COUNT(*)::int FROM content_reactions WHERE content_id = ci.id AND reaction = 'save') AS saves_count,
      (SELECT COUNT(*)::int FROM comments WHERE content_id = ci.id) AS comments_count
     FROM content_items ci JOIN users u ON u.id = ci.author_id
     WHERE ci.status = 'published' AND ($1::text IS NULL OR ci.kind = $1)
       AND (ci.privacy = 'public' OR ci.author_id = $2)
       AND NOT EXISTS (SELECT 1 FROM user_safety_rules s WHERE s.actor_id = $2 AND s.target_id = ci.author_id AND s.rule_type IN ('block', 'mute'))
     ORDER BY ci.created_at DESC LIMIT 20 OFFSET $3`,
    [kind || null, req.user?.id || null, (page - 1) * 20]
  );
  res.json({ items: rows });
});

apiRouter.post('/content', requireAuth, async (req, res) => {
  const { kind, title, caption, media_urls, thumbnail_url, category, location, music_attribution, privacy, status, scheduled_for, allow_duet } = req.body;
  const { rows: ch } = await pool.query('SELECT id FROM channels WHERE owner_id = $1', [req.user!.id]);
  const { rows } = await pool.query(
    `INSERT INTO content_items (author_id, channel_id, kind, title, caption, media_urls, thumbnail_url, category, location, music_attribution, privacy, status, scheduled_for, allow_duet)
     VALUES ($1, $2, $3, $4, $5, $6::jsonb, $7, $8, $9, $10, $11, $12, $13, $14) RETURNING *`,
    [req.user!.id, ch[0]?.id || null, kind, title || null, caption || '', JSON.stringify(media_urls || []), thumbnail_url || null, category || 'General', location || null, music_attribution || null, privacy || 'public', status || 'published', scheduled_for || null, allow_duet ?? true]
  );
  const tags = ((caption || '').match(/#[a-zA-Z0-9_]+/g) || []).map((t: string) => t.slice(1).toLowerCase());
  for (const tag of tags) {
    await pool.query(`INSERT INTO hashtags (tag, usage_count) VALUES ($1, 1) ON CONFLICT (tag) DO UPDATE SET usage_count = hashtags.usage_count + 1`, [tag]);
    await pool.query(`INSERT INTO content_hashtags (content_id, tag) VALUES ($1, $2) ON CONFLICT DO NOTHING`, [rows[0].id, tag]);
  }
  res.status(201).json({ item: rows[0] });
});

apiRouter.patch('/content/:id', requireAuth, async (req, res) => {
  const { title, caption, privacy } = req.body as { title?: string; caption?: string; privacy?: string };
  const { rows } = await pool.query(
    `UPDATE content_items SET title = COALESCE($1, title), caption = COALESCE($2, caption), privacy = COALESCE($3, privacy)
     WHERE id = $4 AND author_id = $5 RETURNING *`,
    [title ?? null, caption ?? null, privacy ?? null, req.params.id, req.user!.id]
  );
  if (!rows[0]) return res.status(404).json({ error: 'Not found or unauthorized' });
  res.json({ item: rows[0] });
});

apiRouter.delete('/content/:id', requireAuth, async (req, res) => {
  const isAdmin = req.user!.role === 'admin' || req.user!.role === 'moderator';
  const { rowCount } = await pool.query(
    isAdmin ? 'DELETE FROM content_items WHERE id = $1' : 'DELETE FROM content_items WHERE id = $1 AND author_id = $2',
    isAdmin ? [req.params.id] : [req.params.id, req.user!.id]
  );
  if (!rowCount) return res.status(404).json({ error: 'Not found or unauthorized' });
  res.json({ deleted: true });
});

apiRouter.post('/content/:id/react', requireAuth, async (req, res) => {
  const { reaction } = req.body as { reaction: 'like' | 'save' | 'repost' };
  const exists = await pool.query('SELECT 1 FROM content_reactions WHERE content_id = $1 AND user_id = $2 AND reaction = $3', [req.params.id, req.user!.id, reaction]);
  if (exists.rowCount) {
    await pool.query('DELETE FROM content_reactions WHERE content_id = $1 AND user_id = $2 AND reaction = $3', [req.params.id, req.user!.id, reaction]);
    return res.json({ active: false });
  }
  await pool.query('INSERT INTO content_reactions (content_id, user_id, reaction) VALUES ($1, $2, $3)', [req.params.id, req.user!.id, reaction]);
  res.json({ active: true });
});

apiRouter.post('/content/:id/view', optionalAuth, async (req, res) => {
  const seconds = Math.max(0, Number(req.body?.seconds) || 0);
  await pool.query('UPDATE content_items SET views_count = views_count + 1, watch_time_seconds = watch_time_seconds + $1 WHERE id = $2', [seconds, req.params.id]);
  if (req.user) {
    await pool.query(
      `INSERT INTO watch_history (user_id, content_id, watched_seconds) VALUES ($1, $2, $3)
       ON CONFLICT (user_id, content_id) DO UPDATE SET watched_seconds = watch_history.watched_seconds + $3, watched_at = NOW()`,
      [req.user.id, req.params.id, seconds]
    );
  }
  res.json({ ok: true });
});

apiRouter.get('/content/:id/comments', async (req, res) => {
  const { rows } = await pool.query(
    `SELECT c.*, u.username, u.display_name, u.avatar_url FROM comments c JOIN users u ON u.id = c.author_id WHERE c.content_id = $1 ORDER BY c.created_at ASC`,
    [req.params.id]
  );
  res.json({ comments: rows });
});

apiRouter.post('/content/:id/comments', requireAuth, async (req, res) => {
  const { body, parent_id } = req.body as { body: string; parent_id?: string };
  if (!body?.trim()) return res.status(400).json({ error: 'Comment body required' });
  const { rows } = await pool.query(
    `INSERT INTO comments (content_id, author_id, parent_id, body) VALUES ($1, $2, $3, $4) RETURNING *`,
    [req.params.id, req.user!.id, parent_id || null, body.trim()]
  );
  res.status(201).json({ comment: rows[0] });
});

apiRouter.get('/playlists', requireAuth, async (req, res) => {
  const { rows } = await pool.query(
    `SELECT p.*, COALESCE((SELECT json_agg(pi.content_id) FROM playlist_items pi WHERE pi.playlist_id = p.id), '[]'::json) AS item_ids
     FROM playlists p WHERE p.owner_id = $1 ORDER BY p.is_watch_later DESC, p.created_at DESC`,
    [req.user!.id]
  );
  res.json({ playlists: rows });
});

apiRouter.post('/playlists', requireAuth, async (req, res) => {
  const { title } = req.body as { title: string };
  const { rows } = await pool.query('INSERT INTO playlists (owner_id, title) VALUES ($1, $2) RETURNING *', [req.user!.id, title.trim()]);
  res.status(201).json({ playlist: rows[0] });
});

apiRouter.post('/playlists/:id/toggle', requireAuth, async (req, res) => {
  const { content_id } = req.body as { content_id: string };
  const exists = await pool.query('SELECT 1 FROM playlist_items WHERE playlist_id = $1 AND content_id = $2', [req.params.id, content_id]);
  if (exists.rowCount) {
    await pool.query('DELETE FROM playlist_items WHERE playlist_id = $1 AND content_id = $2', [req.params.id, content_id]);
    return res.json({ saved: false });
  }
  await pool.query('INSERT INTO playlist_items (playlist_id, content_id) VALUES ($1, $2)', [req.params.id, content_id]);
  res.json({ saved: true });
});

apiRouter.get('/watch-history', requireAuth, async (req, res) => {
  const { rows } = await pool.query(
    `SELECT ci.*, u.username, u.display_name, wh.watched_at FROM watch_history wh
     JOIN content_items ci ON ci.id = wh.content_id JOIN users u ON u.id = ci.author_id
     WHERE wh.user_id = $1 ORDER BY wh.watched_at DESC LIMIT 30`,
    [req.user!.id]
  );
  res.json({ items: rows });
});

apiRouter.get('/stories', async (_req, res) => {
  const { rows } = await pool.query(`SELECT s.*, u.username, u.display_name, u.avatar_url FROM stories s JOIN users u ON u.id = s.author_id WHERE s.expires_at > NOW() ORDER BY s.created_at DESC`);
  res.json({ stories: rows });
});

apiRouter.post('/stories', requireAuth, async (req, res) => {
  const { media_url, text_overlay, bg_color } = req.body;
  const { rows } = await pool.query(`INSERT INTO stories (author_id, media_url, text_overlay, bg_color) VALUES ($1, $2, $3, $4) RETURNING *`, [req.user!.id, media_url || null, text_overlay || '', bg_color || '#762D4B']);
  res.status(201).json({ story: rows[0] });
});

apiRouter.get('/music', async (req, res) => {
  const q = `%${(req.query.q as string) || ''}%`;
  const { rows } = await pool.query(`SELECT * FROM music_tracks WHERE title ILIKE $1 OR artist ILIKE $1 ORDER BY usage_count DESC LIMIT 50`, [q]);
  res.json({ tracks: rows });
});

apiRouter.post('/music', requireAuth, async (req, res) => {
  const { title, artist, category, region, audio_url, duration_sec, license_type, attribution_text } = req.body;
  const { rows } = await pool.query(
    `INSERT INTO music_tracks (uploader_id, title, artist, category, region, audio_url, duration_sec, license_type, attribution_text)
     VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9) RETURNING *`,
    [req.user!.id, title, artist, category, region || 'Global', audio_url, duration_sec || 120, license_type || 'original_user', attribution_text || `Original audio by @${req.user!.username}`]
  );
  res.status(201).json({ track: rows[0] });
});

apiRouter.get('/projects', requireAuth, async (req, res) => {
  const { rows } = await pool.query('SELECT * FROM editing_projects WHERE owner_id = $1 ORDER BY updated_at DESC', [req.user!.id]);
  res.json({ projects: rows });
});

apiRouter.post('/projects', requireAuth, async (req, res) => {
  const { id, project_type, title, project_json } = req.body;
  if (id) {
    const { rows } = await pool.query(`UPDATE editing_projects SET title = $1, project_json = $2::jsonb, updated_at = NOW() WHERE id = $3 AND owner_id = $4 RETURNING *`, [title, JSON.stringify(project_json), id, req.user!.id]);
    return res.json({ project: rows[0] });
  }
  const { rows } = await pool.query(`INSERT INTO editing_projects (owner_id, project_type, title, project_json) VALUES ($1, $2, $3, $4::jsonb) RETURNING *`, [req.user!.id, project_type, title, JSON.stringify(project_json)]);
  res.status(201).json({ project: rows[0] });
});

apiRouter.get('/live', async (_req, res) => {
  const { rows } = await pool.query(`SELECT l.*, u.username, u.display_name, u.avatar_url FROM live_streams l JOIN users u ON u.id = l.host_id WHERE l.status IN ('live', 'scheduled') ORDER BY l.created_at DESC`);
  res.json({ streams: rows });
});

apiRouter.post('/live', requireAuth, async (req, res) => {
  const { title, category, status, scheduled_for } = req.body;
  const { rows } = await pool.query(`INSERT INTO live_streams (host_id, title, category, status, scheduled_for) VALUES ($1, $2, $3, $4, $5) RETURNING *`, [req.user!.id, title, category || 'General', status || 'live', scheduled_for || null]);
  res.status(201).json({ stream: rows[0] });
});

apiRouter.get('/conversations', requireAuth, async (req, res) => {
  const { rows } = await pool.query(
    `SELECT c.*, cm.is_request,
      (SELECT json_agg(json_build_object('id', u.id, 'username', u.username, 'display_name', u.display_name, 'avatar_url', u.avatar_url))
       FROM conversation_members cm2 JOIN users u ON u.id = cm2.user_id WHERE cm2.conversation_id = c.id) AS members
     FROM conversations c JOIN conversation_members cm ON cm.conversation_id = c.id WHERE cm.user_id = $1`,
    [req.user!.id]
  );
  res.json({ conversations: rows });
});

apiRouter.post('/conversations', requireAuth, async (req, res) => {
  const { member_ids, title, is_group } = req.body as { member_ids: string[]; title?: string; is_group?: boolean };
  const allMembers = Array.from(new Set([req.user!.id, ...(member_ids || [])]));
  const { rows } = await pool.query(`INSERT INTO conversations (is_group, title) VALUES ($1, $2) RETURNING *`, [Boolean(is_group), title || null]);
  for (const uid of allMembers) await pool.query(`INSERT INTO conversation_members (conversation_id, user_id) VALUES ($1, $2)`, [rows[0].id, uid]);
  res.status(201).json({ conversation: rows[0] });
});

apiRouter.get('/conversations/:id/messages', requireAuth, async (req, res) => {
  const { rows } = await pool.query(`SELECT m.*, u.username, u.display_name FROM messages m JOIN users u ON u.id = m.sender_id WHERE m.conversation_id = $1 ORDER BY m.created_at ASC`, [req.params.id]);
  res.json({ messages: rows });
});

apiRouter.get('/search', async (req, res) => {
  const q = `%${(req.query.q as string) || ''}%`;
  const [users, content, hashtags, music] = await Promise.all([
    pool.query(`SELECT id, username, display_name, avatar_url, is_verified FROM users WHERE username ILIKE $1 OR display_name ILIKE $1 LIMIT 15`, [q]),
    pool.query(`SELECT id, kind, title, caption, thumbnail_url, views_count FROM content_items WHERE status = 'published' AND (title ILIKE $1 OR caption ILIKE $1) LIMIT 20`, [q]),
    pool.query(`SELECT tag, usage_count FROM hashtags WHERE tag ILIKE $1 ORDER BY usage_count DESC LIMIT 15`, [q]),
    pool.query(`SELECT * FROM music_tracks WHERE title ILIKE $1 OR artist ILIKE $1 LIMIT 15`, [q]),
  ]);
  res.json({ users: users.rows, content: content.rows, hashtags: hashtags.rows, music: music.rows });
});

apiRouter.get('/notifications', requireAuth, async (req, res) => {
  const { rows } = await pool.query(`SELECT n.*, u.username AS actor_username FROM notifications n LEFT JOIN users u ON u.id = n.actor_id WHERE n.recipient_id = $1 ORDER BY n.created_at DESC LIMIT 40`, [req.user!.id]);
  res.json({ notifications: rows });
});

apiRouter.post('/notifications/read-all', requireAuth, async (req, res) => {
  await pool.query('UPDATE notifications SET is_read = TRUE WHERE recipient_id = $1', [req.user!.id]);
  res.json({ ok: true });
});

apiRouter.get('/creator/analytics', requireAuth, async (req, res) => {
  const uid = req.user!.id;
  const [followers, stats, topContent] = await Promise.all([
    pool.query('SELECT COUNT(*)::int AS count FROM followers WHERE following_id = $1', [uid]),
    pool.query(
      `SELECT COUNT(*)::int AS total_posts, COALESCE(SUM(views_count), 0)::bigint AS total_views,
        COALESCE(SUM(watch_time_seconds), 0)::bigint AS total_watch_seconds, COALESCE(SUM(shares_count), 0)::bigint AS total_shares,
        (SELECT COUNT(*)::int FROM content_reactions cr JOIN content_items ci2 ON ci2.id = cr.content_id WHERE ci2.author_id = $1 AND cr.reaction = 'like') AS total_likes,
        (SELECT COUNT(*)::int FROM comments cm JOIN content_items ci3 ON ci3.id = cm.content_id WHERE ci3.author_id = $1) AS total_comments
       FROM content_items WHERE author_id = $1`,
      [uid]
    ),
    pool.query(`SELECT id, kind, title, caption, views_count, watch_time_seconds, status, created_at FROM content_items WHERE author_id = $1 ORDER BY views_count DESC LIMIT 10`, [uid]),
  ]);
  res.json({ followers: followers.rows[0].count, summary: stats.rows[0], topContent: topContent.rows });
});

apiRouter.post('/reports', requireAuth, async (req, res) => {
  const { target_type, target_id, reason } = req.body;
  const { rows } = await pool.query(`INSERT INTO reports (reporter_id, target_type, target_id, reason) VALUES ($1, $2, $3, $4) RETURNING *`, [req.user!.id, target_type, target_id, reason]);
  res.status(201).json({ report: rows[0] });
});

apiRouter.get('/admin/overview', requireAuth, requireAdmin, async (_req, res) => {
  const [counts, storage, reports, users, logs] = await Promise.all([
    pool.query(`SELECT (SELECT COUNT(*)::int FROM users) AS users_count, (SELECT COUNT(*)::int FROM content_items) AS content_count, (SELECT COUNT(*)::int FROM reports WHERE status = 'open') AS open_reports`),
    pool.query(`SELECT COALESCE(SUM(size_bytes), 0)::bigint AS total_bytes FROM media_assets`),
    pool.query(`SELECT r.*, u.username AS reporter FROM reports r LEFT JOIN users u ON u.id = r.reporter_id ORDER BY r.created_at DESC LIMIT 30`),
    pool.query(`SELECT id, username, email, role, is_restricted, is_verified, created_at FROM users ORDER BY created_at DESC LIMIT 30`),
    pool.query(`SELECT * FROM admin_logs ORDER BY created_at DESC LIMIT 20`),
  ]);
  res.json({ stats: counts.rows[0], storageBytes: Number(storage.rows[0].total_bytes), reports: reports.rows, users: users.rows, logs: logs.rows });
});

apiRouter.post('/admin/moderate', requireAuth, requireAdmin, async (req, res) => {
  const { action, target_id, report_id } = req.body as { action: 'restrict_user' | 'unrestrict_user' | 'remove_content' | 'dismiss_report'; target_id: string; report_id?: string };
  if (action === 'restrict_user') await pool.query('UPDATE users SET is_restricted = TRUE WHERE id = $1', [target_id]);
  if (action === 'unrestrict_user') await pool.query('UPDATE users SET is_restricted = FALSE WHERE id = $1', [target_id]);
  if (action === 'remove_content') await pool.query(`UPDATE content_items SET status = 'removed' WHERE id = $1`, [target_id]);
  if (report_id) await pool.query(`UPDATE reports SET status = 'resolved' WHERE id = $1`, [report_id]);
  await pool.query(`INSERT INTO admin_logs (admin_id, action, target_id) VALUES ($1, $2, $3)`, [req.user!.id, action, target_id]);
  res.json({ ok: true });
});
VAJRA_EOF

echo "Patch server done!"
