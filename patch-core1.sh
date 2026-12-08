#!/usr/bin/env bash
set -e
mkdir -p server/src client/src

cat << 'VAJRA_EOF' > server/src/index.ts
import http from 'node:http';
import express from 'express';
import cors from 'cors';
import helmet from 'helmet';
import dotenv from 'dotenv';
import { Server } from 'socket.io';
import { initDatabase, pool } from './db.js';
import { apiLimiter } from './middleware/auth.js';
import { apiRouter } from './routes/api.js';
import { UPLOAD_DIR } from './services/media.js';

dotenv.config();
const app = express();
const server = http.createServer(app);
const io = new Server(server, { cors: { origin: process.env.CLIENT_ORIGIN || 'http://localhost:5173', credentials: true } });

app.use(helmet({ crossOriginResourcePolicy: { policy: 'cross-origin' } }));
app.use(cors({ origin: process.env.CLIENT_ORIGIN || 'http://localhost:5173', credentials: true }));
app.use(express.json({ limit: '10mb' }));
app.use('/uploads', express.static(UPLOAD_DIR));
app.use('/api', apiLimiter, apiRouter);

app.get('/health', async (_req, res) => {
  try { await pool.query('SELECT 1'); res.json({ status: 'ok', database: 'connected' }); }
  catch { res.status(500).json({ status: 'error', database: 'disconnected' }); }
});

const onlineUsers = new Set<string>();
io.on('connection', (socket) => {
  const userId = socket.handshake.auth?.userId as string | undefined;
  if (userId) { onlineUsers.add(userId); socket.join(`user:${userId}`); io.emit('presence:update', Array.from(onlineUsers)); }
  socket.on('chat:join', (convId: string) => socket.join(`conv:${convId}`));
  socket.on('chat:typing', ({ convId, username }: { convId: string; username: string }) => socket.to(`conv:${convId}`).emit('chat:typing', { convId, username }));
  socket.on('chat:send', async (p: { convId: string; senderId: string; body: string; mediaUrl?: string; mediaType?: string; replyToId?: string }) => {
    const { rows } = await pool.query(
      `INSERT INTO messages (conversation_id, sender_id, body, media_url, media_type, reply_to_id) VALUES ($1, $2, $3, $4, $5, $6) RETURNING *`,
      [p.convId, p.senderId, p.body, p.mediaUrl || null, p.mediaType || null, p.replyToId || null]
    );
    io.to(`conv:${p.convId}`).emit('chat:message', rows[0]);
  });
  socket.on('chat:edit', async ({ convId, msgId, body, senderId }: { convId: string; msgId: string; body: string; senderId: string }) => {
    const { rows } = await pool.query(`UPDATE messages SET body = $1, is_edited = TRUE WHERE id = $2 AND sender_id = $3 RETURNING *`, [body, msgId, senderId]);
    if (rows[0]) io.to(`conv:${convId}`).emit('chat:updated', rows[0]);
  });
  socket.on('chat:delete', async ({ convId, msgId, senderId }: { convId: string; msgId: string; senderId: string }) => {
    const { rows } = await pool.query(`UPDATE messages SET body = 'Message deleted', is_deleted = TRUE WHERE id = $1 AND sender_id = $2 RETURNING *`, [msgId, senderId]);
    if (rows[0]) io.to(`conv:${convId}`).emit('chat:updated', rows[0]);
  });
  socket.on('live:join', (streamId: string) => socket.join(`live:${streamId}`));
  socket.on('live:chat', ({ streamId, username, text }: { streamId: string; username: string; text: string }) => io.to(`live:${streamId}`).emit('live:chat', { id: Date.now(), username, text }));
  socket.on('call:offer', (d: { toUserId: string; fromUserId: string; fromName: string; offer: unknown; video: boolean }) => io.to(`user:${d.toUserId}`).emit('call:incoming', d));
  socket.on('call:answer', (d: { toUserId: string; answer: unknown }) => io.to(`user:${d.toUserId}`).emit('call:answered', d));
  socket.on('call:ice', (d: { toUserId: string; candidate: unknown }) => io.to(`user:${d.toUserId}`).emit('call:ice', d));
  socket.on('call:end', (d: { toUserId: string }) => io.to(`user:${d.toUserId}`).emit('call:ended'));
  socket.on('disconnect', () => { if (userId) { onlineUsers.delete(userId); io.emit('presence:update', Array.from(onlineUsers)); } });
});

const PORT = Number(process.env.PORT) || 4000;
initDatabase().then(() => server.listen(PORT, () => console.log(`VAJRA SOCIAL backend on :${PORT}`))).catch((err) => { console.error(err); process.exit(1); });
VAJRA_EOF

cat << 'VAJRA_EOF' > server/src/smoke-test.ts
const BASE = process.env.TEST_API_URL || 'http://localhost:4000';
async function run() {
  const h = await fetch(`${BASE}/health`);
  if (!h.ok) throw new Error(`Health failed: ${h.status}`);
  const suffix = Date.now();
  const reg = await fetch(`${BASE}/api/auth/register`, {
    method: 'POST', headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ email: `qa_${suffix}@vajrasocial.in`, password: 'Password123!', username: `qa_${suffix}`, displayName: 'QA' }),
  }).then((r) => r.json()) as { token?: string };
  if (!reg.token) throw new Error('Register failed');
  const auth = { 'Content-Type': 'application/json', Authorization: `Bearer ${reg.token}` };
  const post = await fetch(`${BASE}/api/content`, {
    method: 'POST', headers: auth,
    body: JSON.stringify({ kind: 'post', caption: 'Smoke #vajra', media_urls: [{ type: 'image', url: '/uploads/a.jpg' }] }),
  }).then((r) => r.json()) as { item: { id: string } };
  await fetch(`${BASE}/api/content/${post.item.id}`, { method: 'PATCH', headers: auth, body: JSON.stringify({ caption: 'Updated' }) });
  await fetch(`${BASE}/api/content/${post.item.id}`, { method: 'DELETE', headers: auth });
  console.log('ALL SMOKE TESTS PASSED!');
}
run().catch((e) => { console.error(e); process.exit(1); });
VAJRA_EOF

cat << 'VAJRA_EOF' > client/package.json
{
  "name": "vajra-social-client",
  "version": "1.1.0",
  "private": true,
  "type": "module",
  "scripts": { "dev": "vite", "build": "tsc && vite build", "preview": "vite preview" },
  "dependencies": { "lucide-react": "^0.454.0", "react": "^18.3.1", "react-dom": "^18.3.1", "socket.io-client": "^4.8.1" },
  "devDependencies": { "@types/react": "^18.3.12", "@types/react-dom": "^18.3.1", "@vitejs/plugin-react": "^4.3.3", "autoprefixer": "^10.4.20", "postcss": "^8.4.47", "tailwindcss": "^3.4.14", "typescript": "^5.6.3", "vite": "^5.4.10" }
}
VAJRA_EOF

cat << 'VAJRA_EOF' > client/tsconfig.json
{
  "compilerOptions": { "target": "ES2020", "useDefineForClassFields": true, "lib": ["ES2020", "DOM", "DOM.Iterable"], "module": "ESNext", "skipLibCheck": true, "moduleResolution": "bundler", "allowImportingTsExtensions": true, "resolveJsonModule": true, "isolatedModules": true, "noEmit": true, "jsx": "react-jsx", "strict": true },
  "include": ["src"]
}
VAJRA_EOF

cat << 'VAJRA_EOF' > client/vite.config.ts
import { defineConfig } from 'vite';
import react from '@vitejs/plugin-react';
export default defineConfig({ plugins: [react()] });
VAJRA_EOF

cat << 'VAJRA_EOF' > client/postcss.config.js
export default { plugins: { tailwindcss: {}, autoprefixer: {} } };
VAJRA_EOF

cat << 'VAJRA_EOF' > client/tailwind.config.js
export default {
  content: ['./index.html', './src/**/*.{js,ts,jsx,tsx}'],
  theme: { extend: { fontFamily: { sans: ['Plus Jakarta Sans', 'system-ui', 'sans-serif'], serif: ['Cormorant Garamond', 'serif'] } } },
  plugins: [],
};
VAJRA_EOF

cat << 'VAJRA_EOF' > client/vercel.json
{ "rewrites": [{ "source": "/(.*)", "destination": "/index.html" }] }
VAJRA_EOF

cat << 'VAJRA_EOF' > client/.env.example
VITE_API_URL=http://localhost:4000
VITE_TURN_URL=
VITE_TURN_USER=
VITE_TURN_PASS=
VAJRA_EOF

cat << 'VAJRA_EOF' > client/index.html
<!doctype html>
<html lang="en">
  <head>
    <meta charset="UTF-8" />
    <meta name="viewport" content="width=device-width, initial-scale=1.0" />
    <title>VAJRA SOCIAL — Create. Connect. Share. Inspire.</title>
    <link href="https://fonts.googleapis.com/css2?family=Cormorant+Garamond:wght@600;700&family=Plus+Jakarta+Sans:wght@400;500;600;700;800&display=swap" rel="stylesheet" />
  </head>
  <body><div id="root"></div><script type="module" src="/src/main.tsx"></script></body>
</html>
VAJRA_EOF

cat << 'VAJRA_EOF' > client/src/vite-env.d.ts
/// <reference types="vite/client" />
VAJRA_EOF

cat << 'VAJRA_EOF' > client/src/index.css
@tailwind base;
@tailwind components;
@tailwind utilities;
:root, [data-theme='dark'] { --v-bg: #17131C; --v-surface: #211B29; --v-card: #2A2135; --v-border: rgba(213, 172, 105, 0.24); --v-text: #F6F0E8; --v-muted: #C2B5BF; }
[data-theme='light'] { --v-bg: #F6F0E8; --v-surface: #FFFFFF; --v-card: #EFE5DA; --v-border: rgba(118, 45, 75, 0.22); --v-text: #17131C; --v-muted: #5C4B56; }
body { background-color: var(--v-bg); color: var(--v-text); font-family: 'Plus Jakarta Sans', system-ui, sans-serif; }
.vajra-grad { background: linear-gradient(135deg, #762D4B 0%, #C13B70 50%, #F04F67 100%); }
.vajra-gold-grad { background: linear-gradient(135deg, #D5AC69 0%, #F04F67 100%); }
.vajra-panel { background-color: var(--v-surface); border: 1px solid var(--v-border); }
.vajra-card { background-color: var(--v-card); border: 1px solid var(--v-border); }
VAJRA_EOF

echo "Patch core1 done!"
