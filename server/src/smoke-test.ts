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
