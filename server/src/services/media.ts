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
