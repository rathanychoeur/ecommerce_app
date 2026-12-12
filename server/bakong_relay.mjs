// Lightweight Cambodia-hosted Bakong Open API Relay
// Forwards ONLY POST /v1/check_transaction_by_md5 from Supabase Edge Functions
// to https://api-bakong.nbc.gov.kh/v1/check_transaction_by_md5 so NBC's
// CloudFront geo-filter receives requests from a Cambodian IP.
// Holds NO Bakong API tokens or database credentials itself.

import http from 'node:http';

const PORT = Number(process.env.PORT ?? 8787);
const RELAY_SECRET = process.env.BAKONG_RELAY_SECRET ?? '';
const BAKONG_TARGET = 'https://api-bakong.nbc.gov.kh/v1/check_transaction_by_md5';

const server = http.createServer(async (req, res) => {
  if (req.method === 'GET' && req.url === '/health') {
    res.writeHead(200, { 'Content-Type': 'application/json' });
    res.end(JSON.stringify({ ok: true, service: 'bakong-relay' }));
    return;
  }

  if (req.method !== 'POST' || req.url !== '/v1/check_transaction_by_md5') {
    res.writeHead(404, { 'Content-Type': 'application/json' });
    res.end(JSON.stringify({ error: 'Not found' }));
    return;
  }

  if (RELAY_SECRET && req.headers['x-relay-secret'] !== RELAY_SECRET) {
    res.writeHead(401, { 'Content-Type': 'application/json' });
    res.end(JSON.stringify({ error: 'Unauthorized relay request' }));
    return;
  }

  const authHeader = req.headers['authorization'];
  if (!authHeader) {
    res.writeHead(401, { 'Content-Type': 'application/json' });
    res.end(JSON.stringify({ error: 'Missing Authorization header' }));
    return;
  }

  try {
    const chunks = [];
    for await (const chunk of req) chunks.push(chunk);
    const rawBody = Buffer.concat(chunks).toString('utf8');

    const upstream = await fetch(BAKONG_TARGET, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        'Accept': 'application/json',
        'Authorization': authHeader,
      },
      body: rawBody,
    });

    const text = await upstream.text();
    res.writeHead(upstream.status, {
      'Content-Type': upstream.headers.get('content-type') ?? 'application/json',
    });
    res.end(text);
  } catch (err) {
    res.writeHead(502, { 'Content-Type': 'application/json' });
    res.end(JSON.stringify({ error: String(err) }));
  }
});

server.listen(PORT, '127.0.0.1', () => {
  console.log(`Bakong Cambodia Relay listening on http://127.0.0.1:${PORT}`);
});
