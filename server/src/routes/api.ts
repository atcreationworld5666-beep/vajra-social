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
  const { rows } = await pool.query('SELECT * FROM users WHERE 
