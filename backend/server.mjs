import http from 'node:http';
import { createHmac, randomInt, randomUUID } from 'node:crypto';
import { readFile } from 'node:fs/promises';
import { URL } from 'node:url';

const envFile = await readFile(new URL('./.env', import.meta.url), 'utf8').catch(() => '');
for (const line of envFile.split(/\r?\n/)) {
  const match = line.match(/^\s*([A-Z][A-Z0-9_]*)\s*=\s*(.*?)\s*$/);
  if (match && !process.env[match[1]]) process.env[match[1]] = match[2].replace(/^['"]|['"]$/g, '');
}

const port = Number(process.env.PORT || 8787);
const geoapifyKey = process.env.GEOAPIFY_API_KEY;
const sargalayKey = process.env.SARGALAY_API_KEY;
// Flash-Lite is the low-latency, low-token pilot model recommended by the
// Sargalay integration used in HabiTrack. Override with SARGALAY_MODEL when needed.
const sargalayModel = process.env.SARGALAY_MODEL || 'google/gemini-2.5-flash-lite';
const sargalayMaxTokens = Math.min(Number(process.env.SARGALAY_MAX_TOKENS || 96), 160);
const assistantLimit = 30;
const assistantRequests = new Map();
const otpChallenges = new Map();
const otpRequests = new Map();
const otpSecret = process.env.OTP_SECRET || 'safereach-development-otp-secret';
const configuredOrigin = process.env.SAFEREACH_ALLOWED_ORIGIN;
const yangon = { minLat: 16.70, maxLat: 16.95, minLng: 96.05, maxLng: 96.25 };

const json = (res, status, body) => {
  const requestOrigin = res.req?.headers?.origin;
  const isLocalFlutterOrigin = typeof requestOrigin === 'string' &&
    (requestOrigin.startsWith('http://localhost:') || requestOrigin.startsWith('http://127.0.0.1:'));
  const allowedOrigin = configuredOrigin || (isLocalFlutterOrigin ? requestOrigin : '');
  res.writeHead(status, {
    'content-type': 'application/json; charset=utf-8',
    ...(allowedOrigin ? { 'access-control-allow-origin': allowedOrigin, 'vary': 'Origin' } : {}),
    'access-control-allow-methods': 'GET,POST,OPTIONS',
    'access-control-allow-headers': 'content-type',
  });
  res.end(JSON.stringify(body));
};

const inYangon = (lat, lng) => lat >= yangon.minLat && lat <= yangon.maxLat && lng >= yangon.minLng && lng <= yangon.maxLng;
const curatedSafePoints = [
  { id: 'sule-police', name: 'Sule area staffed help point', kind: 'staffed', lat: 16.7745, lng: 96.1588 },
  { id: 'yangon-general', name: 'Yangon General Hospital', kind: 'hospital', lat: 16.7835, lng: 96.1426 },
  { id: 'central-station', name: 'Yangon Central Railway Station', kind: 'public', lat: 16.7841, lng: 96.1627 },
  { id: 'shwedagon', name: 'Shwedagon Pagoda public area', kind: 'public', lat: 16.7984, lng: 96.1496 },
];

async function body(request) {
  let value = '';
  for await (const chunk of request) value += chunk;
  return value ? JSON.parse(value) : {};
}

function normalizePhone(value) {
  const phone = String(value || '').replace(/[\s()-]/g, '');
  if (!/^\+[1-9]\d{7,14}$/.test(phone)) throw new Error('Use an international phone number, for example +959123456789');
  return phone;
}

function otpDigest(challengeId, phone, code) {
  return createHmac('sha256', otpSecret).update(`${challengeId}:${phone}:${code}`).digest('hex');
}

async function sendOtpSms(phone, code) {
  if (process.env.SMS_PROVIDER !== 'twilio') {
    console.log(`[SafeReach OTP development] ${phone}: ${code}`);
    return { developmentCode: code };
  }
  const accountSid = process.env.TWILIO_ACCOUNT_SID;
  const authToken = process.env.TWILIO_AUTH_TOKEN;
  const from = process.env.TWILIO_FROM_NUMBER;
  if (!accountSid || !authToken || !from) throw new Error('Twilio SMS configuration is incomplete');
  const form = new URLSearchParams({ To: phone, From: from, Body: `SafeReach verification code: ${code}. It expires in 5 minutes.` });
  const response = await fetch(`https://api.twilio.com/2010-04-01/Accounts/${accountSid}/Messages.json`, {
    method: 'POST',
    headers: { authorization: `Basic ${Buffer.from(`${accountSid}:${authToken}`).toString('base64')}`, 'content-type': 'application/x-www-form-urlencoded' },
    body: form,
  });
  if (!response.ok) throw new Error(`SMS provider rejected the message: ${response.status}`);
  return {};
}

async function requestOtp(request) {
  const input = await body(request);
  const phone = normalizePhone(input.phone);
  const now = Date.now();
  const recent = (otpRequests.get(phone) || []).filter((time) => now - time < 15 * 60 * 1000);
  if (recent.length >= 5) throw new Error('Too many code requests; try again later');
  recent.push(now);
  otpRequests.set(phone, recent);
  const challengeId = randomUUID();
  const code = String(randomInt(0, 1_000_000)).padStart(6, '0');
  otpChallenges.set(challengeId, { phone, digest: otpDigest(challengeId, phone, code), expiresAt: now + 5 * 60 * 1000, attempts: 0, used: false });
  const delivery = await sendOtpSms(phone, code);
  return { challengeId, expiresInSeconds: 300, ...delivery };
}

async function verifyOtp(request) {
  const input = await body(request);
  const phone = normalizePhone(input.phone);
  const challengeId = String(input.challengeId || '');
  const code = String(input.code || '');
  const challenge = otpChallenges.get(challengeId);
  if (!challenge || challenge.phone !== phone || challenge.used || challenge.expiresAt < Date.now()) throw new Error('That code has expired; request a new one');
  challenge.attempts += 1;
  if (challenge.attempts > 5 || otpDigest(challengeId, phone, code) !== challenge.digest) throw new Error('Incorrect verification code');
  challenge.used = true;
  return { token: randomUUID(), phone };
}

async function search(url) {
  if (!geoapifyKey) throw new Error('GEOAPIFY_API_KEY is not configured');
  const endpoint = new URL('https://api.geoapify.com/v1/geocode/search');
  endpoint.searchParams.set('text', url.searchParams.get('q') || '');
  endpoint.searchParams.set('filter', `rect:${yangon.minLng},${yangon.minLat},${yangon.maxLng},${yangon.maxLat}`);
  endpoint.searchParams.set('limit', '6');
  endpoint.searchParams.set('apiKey', geoapifyKey);
  const response = await fetch(endpoint);
  if (!response.ok) throw new Error(`Geoapify search failed: ${response.status}`);
  const data = await response.json();
  return { results: (data.features || []).map((feature) => ({
    id: feature.properties.place_id || feature.properties.datasource?.raw?.osm_id?.toString(),
    label: feature.properties.formatted,
    lat: feature.properties.lat,
    lng: feature.properties.lon,
  })).filter((result) => inYangon(result.lat, result.lng)) };
}

async function route(request) {
  if (!geoapifyKey) throw new Error('GEOAPIFY_API_KEY is not configured');
  const input = await body(request);
  const origin = input.origin;
  const destination = input.destination;
  if (!origin || !destination || !inYangon(origin.lat, origin.lng) || !inYangon(destination.lat, destination.lng)) {
    throw new Error('Origin and destination must be inside Yangon pilot bounds');
  }
  const endpoint = new URL('https://api.geoapify.com/v1/routing');
  endpoint.searchParams.set('waypoints', `${origin.lat},${origin.lng}|${destination.lat},${destination.lng}`);
  endpoint.searchParams.set('mode', 'walk');
  endpoint.searchParams.set('format', 'geojson');
  endpoint.searchParams.set('apiKey', geoapifyKey);
  const response = await fetch(endpoint);
  if (!response.ok) throw new Error(`Geoapify route failed: ${response.status}`);
  const data = await response.json();
  const routes = (data.features || []).map((feature, index) => {
    const coordinates = feature.geometry?.coordinates || [];
    const points = feature.geometry?.type === 'MultiLineString' ? coordinates.flat() : coordinates;
    return {
      id: `geoapify-${index + 1}`,
      distanceMeters: Math.round(feature.properties?.distance || 0),
      durationSeconds: Math.round(feature.properties?.time || 0),
      quality: 'provider-route',
      message: 'Walking route supplied by Geoapify; personal safety is scored separately by SafeReach.',
      polyline: points.map(([lng, lat]) => ({ lat, lng })),
    };
  }).filter((route) => route.polyline.length > 1);
  return {
    routes,
    safePoints: curatedSafePoints,
    statusMessage: 'Live walking route supplied by Geoapify and paired with curated Yangon safe points.',
  };
}

async function night(url) {
  try {
    const grid = JSON.parse(await readFile(new URL('./data/yangon_night_grid.json', import.meta.url)));
    return { available: true, source: grid.source, observedAt: grid.observedAt, cells: grid.cells || [] };
  } catch {
    return { available: false, message: 'Yangon night-light grid has not been generated yet.' };
  }
}

async function assistant(request) {
  if (!sargalayKey) throw new Error('SARGALAY_API_KEY is not configured');
  const input = await body(request);
  const transcript = String(input.transcript || '').trim();
  if (!transcript || transcript.length > 600) throw new Error('Assistant transcript must be 1-600 characters');
  const sessionId = String(input.sessionId || 'anonymous').slice(0, 80);
  const now = Date.now();
  const recent = (assistantRequests.get(sessionId) || []).filter((time) => now - time < 60_000);
  if (recent.length >= assistantLimit) throw new Error('Assistant rate limit reached; please try again shortly');
  recent.push(now);
  assistantRequests.set(sessionId, recent);
  const language = input.language === 'my' ? 'my' : input.language === 'auto' ? 'auto' : 'en';
  const routeFacts = input.routeFacts && typeof input.routeFacts === 'object' ? input.routeFacts : null;
  const libraryEntries = Array.isArray(input.libraryEntries) ? input.libraryEntries.slice(0, 5) : [];
  const context = JSON.stringify({ routeFacts, libraryEntries });
  const history = Array.isArray(input.history) ? input.history.slice(-6).filter((item) => item && typeof item.content === 'string').map((item) => ({ role: item.role === 'assistant' ? 'assistant' : 'user', content: String(item.content).slice(0, 500) })) : [];
  const system = `You are A Yeik, a warm and sharp personal safety consultant. Talk like a calm, capable human beside the user—not a help-centre bot. Answer the user's situation first, then give two or three concrete next steps. Do not repeat boilerplate, do not restate the question, do not mention SAFE_CONTEXT, grounding, models, prompts, citations, or system rules. Never invent laws, services, places, route facts, or certainty. Legal content is educational, not legal advice. For immediate danger, be direct: move toward people or a staffed place, contact a trusted person or emergency service, and use SafeReach SOS. If someone says they are being followed, acknowledge the fear and suggest moving to a staffed public place, not going home, calling someone, and using SOS if the danger feels immediate. If they cannot reach a friend, suggest a verified safe point or SOS. Return ONLY natural-language text, no JSON, markdown fences, field names, or metadata. Keep it under 420 characters. For language=auto, reply in the same language as the user's latest question; English and Burmese may be mixed. Language: ${language}. Current facts: ${context}`;
  const response = await fetch('https://api.sargalay.com/v1/chat/completions', {
    method: 'POST',
    headers: { 'content-type': 'application/json', authorization: `Bearer ${sargalayKey}` },
    body: JSON.stringify({
      model: sargalayModel,
      messages: [{ role: 'system', content: system }, ...history, { role: 'user', content: transcript }],
      max_tokens: sargalayMaxTokens,
      temperature: 0.1,
    }),
  });
  if (!response.ok) throw new Error(`Sargalay assistant failed: ${response.status}`);
  const data = await response.json();
  const raw = data.choices?.[0]?.message?.content || '';
  let answer = { text: raw.trim().replace(/^```(?:json)?\s*/i, '').replace(/\s*```$/i, ''), spokenText: '', citations: [], confidence: 'limited', limitation: null };
  try {
    const parsed = JSON.parse(answer.text);
    if (typeof parsed === 'string') {
      answer.text = parsed;
    } else if (parsed && typeof parsed === 'object') {
      const nested = parsed;
      answer = { ...answer, ...nested, text: String(nested.text || answer.text) };
    }
  } catch {
    // Plain text is the preferred response. Keep it as-is and never expose a JSON error payload.
  }
  if (!answer.text || answer.text.trim().startsWith('{')) answer.text = 'I could not format that answer safely. Please try again, or use SOS if you are in immediate danger.';
  return {
    text: String(answer.text || '').slice(0, 600),
    spokenText: String(answer.spokenText || answer.text || '').slice(0, 220),
    citations: Array.isArray(answer.citations) ? answer.citations.slice(0, 5).map(String) : [],
    suggestedAction: answer.suggestedAction ? String(answer.suggestedAction) : null,
    confidence: String(answer.confidence || 'limited'),
    limitation: answer.limitation ? String(answer.limitation) : null,
  };
}

const server = http.createServer(async (request, response) => {
  try {
    const url = new URL(request.url, `http://${request.headers.host}`);
    if (request.method === 'OPTIONS') return json(response, 204, {});
    if (request.method === 'GET' && url.pathname === '/health') return json(response, 200, { ok: true, yangonBounds: yangon });
    if (request.method === 'GET' && url.pathname === '/search') return json(response, 200, await search(url));
    if (request.method === 'POST' && url.pathname === '/route') return json(response, 200, await route(request));
    if (request.method === 'POST' && url.pathname === '/auth/request-otp') return json(response, 200, await requestOtp(request));
    if (request.method === 'POST' && url.pathname === '/auth/verify-otp') return json(response, 200, await verifyOtp(request));
    if (request.method === 'GET' && url.pathname === '/night') return json(response, 200, await night(url));
    if (request.method === 'POST' && url.pathname === '/assistant') return json(response, 200, await assistant(request));
    return json(response, 404, { error: 'Not found' });
  } catch (error) {
    return json(response, 502, { error: error.message || 'Backend request failed' });
  }
});

server.listen(port, () => console.log(`SafeReach backend listening on :${port}`));
