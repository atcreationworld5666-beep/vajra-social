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
