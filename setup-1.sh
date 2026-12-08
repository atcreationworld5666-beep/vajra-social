#!/usr/bin/env bash
set -e

mkdir -p server/sql server/src/middleware server/src/services server/src/routes
mkdir -p client/src/lib client/src/context client/src/components client/src/pages

cat << 'VAJRA_EOF' > .gitignore
node_modules/
dist/
uploads/
.env
setup-1.sh
setup-2.sh
VAJRA_EOF

cat << 'VAJRA_EOF' > server/package.json
{
  "name": "vajra-social-server",
  "version": "1.1.0",
  "private": true,
  "type": "module",
  "scripts": {
    "dev": "tsx watch src/index.ts",
    "build": "tsc",
    "start": "node dist/index.js",
    "test:smoke": "tsx src/smoke-test.ts"
  },
  "dependencies": {
    "@aws-sdk/client-s3": "^3.700.0",
    "bcryptjs": "^2.4.3",
    "cors": "^2.8.5",
    "dotenv": "^16.4.5",
    "express": "^4.21.1",
    "express-rate-limit": "^7.4.1",
    "fluent-ffmpeg": "^2.1.3",
    "helmet": "^8.0.0",
    "jsonwebtoken": "^9.0.2",
    "multer": "^1.4.5-lts.1",
    "pg": "^8.13.1",
    "socket.io": "^4.8.1",
    "zod": "^3.23.8"
  },
  "devDependencies": {
    "@types/bcryptjs": "^2.4.6",
    "@types/cors": "^2.8.17",
    "@types/express": "^5.0.0",
    "@types/fluent-ffmpeg": "^2.1.27",
    "@types/jsonwebtoken": "^9.0.7",
    "@types/multer": "^1.4.12",
    "@types/node": "^22.9.0",
    "tsx": "^4.19.2",
    "typescript": "^5.6.3"
  }
}
VAJRA_EOF

cat << 'VAJRA_EOF' > server/tsconfig.json
{
  "compilerOptions": {
    "target": "ES2022",
    "module": "NodeNext",
    "moduleResolution": "NodeNext",
    "outDir": "dist",
    "rootDir": "src",
    "strict": true,
    "esModuleInterop": true,
    "skipLibCheck": true
  },
  "include": ["src"]
}
VAJRA_EOF

cat << 'VAJRA_EOF' > server/.env.example
PORT=4000
CLIENT_ORIGIN=http://localhost:5173
DATABASE_URL=postgresql://postgres:postgres@localhost:5432/vajra_social
JWT_SECRET=replace_with_64_char_random_secret
UPLOAD_DIR=./uploads
MAX_UPLOAD_MB=250
S3_BUCKET=
S3_REGION=auto
S3_ENDPOINT=
S3_PUBLIC_URL=
S3_ACCESS_KEY_ID=
S3_SECRET_ACCESS_KEY=
SMTP_HOST=
LIVEKIT_API_KEY=
LIVEKIT_API_SECRET=
VAJRA_EOF

cat << 'VAJRA_EOF' > server/sql/001_schema.sql
CREATE EXTENSION IF NOT EXISTS "pgcrypto";

CREATE TABLE IF NOT EXISTS users (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  email TEXT UNIQUE NOT NULL,
  password_hash TEXT NOT NULL,
  username TEXT UNIQUE NOT NULL,
  display_name TEXT NOT NULL,
  bio TEXT DEFAULT '',
  avatar_url TEXT DEFAULT '',
  cover_url TEXT DEFAULT '',
  website TEXT DEFAULT '',
  account_type TEXT NOT NULL DEFAULT 'personal' CHECK (account_type IN ('personal', 'creator', 'professional')),
  role TEXT NOT NULL DEFAULT 'user' CHECK (role IN ('user', 'moderator', 'admin')),
  is_private BOOLEAN DEFAULT FALSE,
  is_verified BOOLEAN DEFAULT FALSE,
  email_verified BOOLEAN DEFAULT FALSE,
  is_restricted BOOLEAN DEFAULT FALSE,
  theme_preference TEXT DEFAULT 'dark',
  created_at TIMESTAMPTZ DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS followers (
  follower_id UUID REFERENCES users(id) ON DELETE CASCADE,
  following_id UUID REFERENCES users(id) ON DELETE CASCADE,
  created_at TIMESTAMPTZ DEFAULT NOW(),
  PRIMARY KEY (follower_id, following_id)
);

CREATE TABLE IF NOT EXISTS user_safety_rules (
  actor_id UUID REFERENCES users(id) ON DELETE CASCADE,
  target_id UUID REFERENCES users(id) ON DELETE CASCADE,
  rule_type TEXT NOT NULL CHECK (rule_type IN ('block', 'mute', 'restrict')),
  created_at TIMESTAMPTZ DEFAULT NOW(),
  PRIMARY KEY (actor_id, target_id, rule_type)
);

CREATE TABLE IF NOT EXISTS channels (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  owner_id UUID UNIQUE REFERENCES users(id) ON DELETE CASCADE,
  name TEXT NOT NULL,
  handle TEXT UNIQUE NOT NULL,
  description TEXT DEFAULT '',
  banner_url TEXT DEFAULT '',
  logo_url TEXT DEFAULT '',
  created_at TIMESTAMPTZ DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS channel_subscriptions (
  subscriber_id UUID REFERENCES users(id) ON DELETE CASCADE,
  channel_id UUID REFERENCES channels(id) ON DELETE CASCADE,
  created_at TIMESTAMPTZ DEFAULT NOW(),
  PRIMARY KEY (subscriber_id, channel_id)
);

CREATE TABLE IF NOT EXISTS media_assets (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  owner_id UUID REFERENCES users(id) ON DELETE CASCADE,
  media_type TEXT NOT NULL CHECK (media_type IN ('image', 'video', 'audio', 'file')),
  original_url TEXT NOT NULL,
  processed_url TEXT,
  thumbnail_url TEXT,
  mime_type TEXT NOT NULL,
  size_bytes BIGINT DEFAULT 0,
  duration_sec NUMERIC DEFAULT 0,
  processing_status TEXT DEFAULT 'ready' CHECK (processing_status IN ('pending', 'processing', 'ready', 'failed')),
  created_at TIMESTAMPTZ DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS content_items (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  author_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  channel_id UUID REFERENCES channels(id) ON DELETE SET NULL,
  kind TEXT NOT NULL CHECK (kind IN ('post', 'reel', 'video', 'community')),
  title TEXT,
  caption TEXT DEFAULT '',
  media_urls JSONB NOT NULL DEFAULT '[]'::jsonb,
  thumbnail_url TEXT,
  category TEXT DEFAULT 'General',
  location TEXT,
  music_track_id UUID,
  music_attribution TEXT,
  privacy TEXT NOT NULL DEFAULT 'public' CHECK (privacy IN ('public', 'followers', 'private')),
  status TEXT NOT NULL DEFAULT 'published' CHECK (status IN ('published', 'draft', 'scheduled', 'removed')),
  scheduled_for TIMESTAMPTZ,
  allow_duet BOOLEAN DEFAULT TRUE,
  views_count BIGINT DEFAULT 0,
  watch_time_seconds BIGINT DEFAULT 0,
  shares_count BIGINT DEFAULT 0,
  is_demo BOOLEAN DEFAULT FALSE,
  created_at TIMESTAMPTZ DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS hashtags (
  tag TEXT PRIMARY KEY,
  usage_count BIGINT DEFAULT 1
);

CREATE TABLE IF NOT EXISTS content_hashtags (
  content_id UUID REFERENCES content_items(id) ON DELETE CASCADE,
  tag TEXT REFERENCES hashtags(tag) ON DELETE CASCADE,
  PRIMARY KEY (content_id, tag)
);

CREATE TABLE IF NOT EXISTS content_reactions (
  content_id UUID REFERENCES content_items(id) ON DELETE CASCADE,
  user_id UUID REFERENCES users(id) ON DELETE CASCADE,
  reaction TEXT NOT NULL CHECK (reaction IN ('like', 'save', 'repost')),
  created_at TIMESTAMPTZ DEFAULT NOW(),
  PRIMARY KEY (content_id, user_id, reaction)
);

CREATE TABLE IF NOT EXISTS comments (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  content_id UUID NOT NULL REFERENCES content_items(id) ON DELETE CASCADE,
  author_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  parent_id UUID REFERENCES comments(id) ON DELETE CASCADE,
  body TEXT NOT NULL,
  created_at TIMESTAMPTZ DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS playlists (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  owner_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  title TEXT NOT NULL,
  is_watch_later BOOLEAN DEFAULT FALSE,
  created_at TIMESTAMPTZ DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS playlist_items (
  playlist_id UUID REFERENCES playlists(id) ON DELETE CASCADE,
  content_id UUID REFERENCES content_items(id) ON DELETE CASCADE,
  added_at TIMESTAMPTZ DEFAULT NOW(),
  PRIMARY KEY (playlist_id, content_id)
);

CREATE TABLE IF NOT EXISTS watch_history (
  user_id UUID REFERENCES users(id) ON DELETE CASCADE,
  content_id UUID REFERENCES content_items(id) ON DELETE CASCADE,
  watched_seconds INT DEFAULT 0,
  watched_at TIMESTAMPTZ DEFAULT NOW(),
  PRIMARY KEY (user_id, content_id)
);

CREATE TABLE IF NOT EXISTS stories (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  author_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  media_url TEXT,
  text_overlay TEXT,
  bg_color TEXT DEFAULT '#762D4B',
  expires_at TIMESTAMPTZ DEFAULT (NOW() + INTERVAL '24 hours'),
  created_at TIMESTAMPTZ DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS music_tracks (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  uploader_id UUID REFERENCES users(id) ON DELETE SET NULL,
  title TEXT NOT NULL,
  artist TEXT NOT NULL,
  category TEXT NOT NULL,
  region TEXT DEFAULT 'Global',
  audio_url TEXT,
  duration_sec INT DEFAULT 120,
  license_type TEXT NOT NULL DEFAULT 'original_user' CHECK (license_type IN ('royalty_free', 'licensed_partner', 'original_user')),
  attribution_text TEXT NOT NULL,
  usage_count BIGINT DEFAULT 0,
  created_at TIMESTAMPTZ DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS editing_projects (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  owner_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  project_type TEXT NOT NULL CHECK (project_type IN ('video', 'photo')),
  title TEXT NOT NULL,
  project_json JSONB NOT NULL,
  updated_at TIMESTAMPTZ DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS live_streams (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  host_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  title TEXT NOT NULL,
  category TEXT DEFAULT 'General',
  status TEXT NOT NULL DEFAULT 'live' CHECK (status IN ('scheduled', 'live', 'ended')),
  scheduled_for TIMESTAMPTZ,
  viewer_count INT DEFAULT 0,
  recording_url TEXT,
  created_at TIMESTAMPTZ DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS conversations (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  is_group BOOLEAN DEFAULT FALSE,
  title TEXT,
  created_at TIMESTAMPTZ DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS conversation_members (
  conversation_id UUID REFERENCES conversations(id) ON DELETE CASCADE,
  user_id UUID REFERENCES users(id) ON DELETE CASCADE,
  is_request BOOLEAN DEFAULT FALSE,
  is_muted BOOLEAN DEFAULT FALSE,
  PRIMARY KEY (conversation_id, user_id)
);

CREATE TABLE IF NOT EXISTS messages (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  conversation_id UUID NOT NULL REFERENCES conversations(id) ON DELETE CASCADE,
  sender_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  body TEXT NOT NULL,
  media_url TEXT,
  media_type TEXT,
  shared_content_id UUID REFERENCES content_items(id) ON DELETE SET NULL,
  reply_to_id UUID REFERENCES messages(id) ON DELETE SET NULL,
  reactions JSONB DEFAULT '{}'::jsonb,
  read_by JSONB DEFAULT '[]'::jsonb,
  is_edited BOOLEAN DEFAULT FALSE,
  is_deleted BOOLEAN DEFAULT FALSE,
  created_at TIMESTAMPTZ DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS notifications (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  recipient_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  actor_id UUID REFERENCES users(id) ON DELETE SET NULL,
  kind TEXT NOT NULL,
  entity_id UUID,
  message TEXT NOT NULL,
  is_read BOOLEAN DEFAULT FALSE,
  created_at TIMESTAMPTZ DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS reports (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  reporter_id UUID REFERENCES users(id) ON DELETE SET NULL,
  target_type TEXT NOT NULL CHECK (target_type IN ('user', 'content', 'comment', 'live', 'copyright')),
  target_id UUID NOT NULL,
  reason TEXT NOT NULL,
  status TEXT DEFAULT 'open' CHECK (status IN ('open', 'reviewed', 'resolved', 'dismissed')),
  created_at TIMESTAMPTZ DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS admin_logs (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  admin_id UUID REFERENCES users(id) ON DELETE SET NULL,
  action TEXT NOT NULL,
  target_id TEXT,
  details TEXT,
  created_at TIMESTAMPTZ DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_content_kind_created ON content_items(kind, status, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_messages_conv ON messages(conversation_id, created_at ASC);
CREATE INDEX IF NOT EXISTS idx_notifications_recipient ON notifications(recipient_id, is_read, created_at DESC);
VAJRA_EOF

cat << 'VAJRA_EOF' > server/src/db.ts
import { Pool } from 'pg';
import fs from 'node:fs';
import path from 'node:path';
import dotenv from 'dotenv';

dotenv.config();

export const pool = new Pool({
  connectionString: process.env.DATABASE_URL || 'postgresql://postgres:postgres@localhost:5432/vajra_social',
});

export async function initDatabase(): Promise<void> {
  const schemaPath = path.resolve(process.cwd(), 'sql/001_schema.sql');
  if (fs.existsSync(schemaPath)) {
    const sql = fs.readFileSync(schemaPath, 'utf-8');
    await pool.query(sql);
  }
}
VAJRA_EOF

cat << 'VAJRA_EOF' > server/src/middleware/auth.ts
import { NextFunction, Request, Response } from 'express';
import jwt from 'jsonwebtoken';
import rateLimit from 'express-rate-limit';
import { pool } from '../db.js';

export interface AuthUser {
  id: string;
  role: 'user' | 'moderator' | 'admin';
  username: string;
}

declare global {
  namespace Express {
    interface Request {
      user?: AuthUser;
    }
  }
}

const JWT_SECRET = process.env.JWT_SECRET || 'dev_vajra_secret_change_in_prod';

export function signToken(user: AuthUser): string {
  return jwt.sign(user, JWT_SECRET, { expiresIn: '7d' });
}

export async function requireAuth(req: Request, res: Response, next: NextFunction) {
  const header = req.headers.authorization;
  if (!header?.startsWith('Bearer ')) return res.status(401).json({ error: 'Authentication token required' });
  try {
    const decoded = jwt.verify(header.slice(7), JWT_SECRET) as AuthUser;
    const { rows } = await pool.query('SELECT id, role, username, is_restricted FROM users WHERE id = $1', [decoded.id]);
    if (!rows[0]) return res.status(401).json({ error: 'Account not found' });
    if (rows[0].is_restricted) return res.status(403).json({ error: 'Account is restricted' });
    req.user = { id: rows[0].id, role: rows[0].role, username: rows[0].username };
    next();
  } catch {
    return res.status(401).json({ error: 'Invalid or expired token' });
  }
}

export function optionalAuth(req: Request, _res: Response, next: NextFunction) {
  const header = req.headers.authorization;
  if (header?.startsWith('Bearer ')) {
    try { req.user = jwt.verify(header.slice(7), JWT_SECRET) as AuthUser; } catch { req.user = undefined; }
  }
  next();
}

export function requireAdmin(req: Request, res: Response, next: NextFunction) {
  if (!req.user || (req.user.role !== 'admin' && req.user.role !== 'moderator')) {
    return res.status(403).json({ error: 'Admin or moderator role required' });
  }
  next();
}

export const apiLimiter = rateLimit({ windowMs: 60_000, max: 180, standardHeaders: true, legacyHeaders: false });
VAJRA_EOF

cat << 'VAJRA_EOF' > server/src/services/media.ts
import fs from 'node:fs';
import path from 'node:path';
import multer from 'multer';
import ffmpeg from 'fluent-ffmpeg';
import { PutObjectCommand, S3Client } from '@aws-sdk/client-s3';
import { pool } from '../db.js';

export const UPLOAD_DIR = path.resolve(process.cwd(), process.env.UPLOAD_DIR || 'uploads');
fs.mkdirSync(UPLOAD_DIR, { recursive: true });

export const isCloudStorageEnabled = Boolean(
  process.env.S3_BUCKET && process.env.S3_ACCESS_KEY_ID && process.env.S3_SECRET_ACCESS_KEY
);

const s3Client = isCloudStorageEnabled
  ? new S3Client({
      region: process.env.S3_REGION || 'auto',
      endpoint: process.env.S3_ENDPOINT || undefined,
      credentials: { accessKeyId: process.env.S3_ACCESS_KEY_ID!, secretAccessKey: process.env.S3_SECRET_ACCESS_KEY! },
    })
  : null;

const ALLOWED_MIMES = new Set([
  'image/jpeg', 'image/png', 'image/webp', 'image/gif',
  'video/mp4', 'video/webm', 'video/quicktime',
  'audio/mpeg', 'audio/wav', 'audio/ogg', 'audio/webm',
]);

export const uploadMiddleware = multer({
  storage: multer.diskStorage({
    destination: (_req, _file, cb) => cb(null, UPLOAD_DIR),
    filename: (_req, file, cb) => cb(null, `${Date.now()}-${Math.random().toString(36).slice(2, 8)}-${file.originalname.replace(/[^a-zA-Z0-9._-]/g, '_')}`),
  }),
  limits: { fileSize: (Number(process.env.MAX_UPLOAD_MB) || 250) * 1024 * 1024 },
  fileFilter: (_req, file, cb) => {
    if (ALLOWED_MIMES.has(file.mimetype)) cb(null, true);
    else cb(new Error(`Unsupported file type: ${file.mimetype}`));
  },
});

export async function uploadToCloudIfConfigured(localFilename: string, mimeType: string): Promise<string> {
  if (!s3Client || !process.env.S3_BUCKET) return `/uploads/${localFilename}`;
  const key = `media/${localFilename}`;
  await s3Client.send(
    new PutObjectCommand({ Bucket: process.env.S3_BUCKET, Key: key, Body: fs.createReadStream(path.join(UPLOAD_DIR, localFilename)), ContentType: mimeType })
  );
  const baseUrl = (process.env.S3_PUBLIC_URL || `https://${process.env.S3_BUCKET}.s3.amazonaws.com`).replace(/\/$/, '');
  return `${baseUrl}/${key}`;
}

export function processVideoInBackground(assetId: string, filename: string): void {
  const inputPath = path.join(UPLOAD_DIR, filename);
  const thumbName = `${path.parse(filename).name}-thumb.jpg`;
  const transcodeName = `${path.parse(filename).name}-720p.mp4`;
  const transcodePath = path.join(UPLOAD_DIR, transcodeName);

  ffmpeg(inputPath)
    .screenshots({ count: 1, timemarks: ['1'], filename: thumbName, folder: UPLOAD_DIR, size: '640x?' })
    .on('end', () => {
      ffmpeg(inputPath)
        .outputOptions(['-vf scale=-2:720', '-c:v libx264', '-preset fast', '-crf 23', '-c:a aac'])
        .save(transcodePath)
        .on('end', async () => {
          const processedUrl = await uploadToCloudIfConfigured(transcodeName, 'video/mp4');
          const thumbUrl = await uploadToCloudIfConfigured(thumbName, 'image/jpeg');
          await pool.query(`UPDATE media_assets SET processed_url = $1, thumbnail_url = $2, processing_status = 'ready' WHERE id = $3`, [processedUrl, thumbUrl, assetId]);
        })
        .on('error', async () => {
          const thumbUrl = await uploadToCloudIfConfigured(thumbName, 'image/jpeg');
          await pool.query(`UPDATE media_assets SET thumbnail_url = $1, processing_status = 'ready' WHERE id = $2`, [thumbUrl, assetId]);
        });
    })
    .on('error', async () => {
      await pool.query(`UPDATE media_assets SET processing_status = 'ready' WHERE id = $1`, [assetId]);
    });
}
VAJRA_EOF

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
  const { rows } = await pool.query('SELECT * FROM users WHERE 
