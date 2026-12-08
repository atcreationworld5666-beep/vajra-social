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
