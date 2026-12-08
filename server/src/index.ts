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
