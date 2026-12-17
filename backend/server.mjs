import http from 'node:http';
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
const sargalayModel = process.env.SARGALAY_MODEL || 'deepseek/deepseek-v4-flash-0731';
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

async function body(request) {
  let value = '';
  for await (const chunk of request) value += chunk;
  return value ? JSON.parse(value) : {};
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
  return { routes, statusMessage: 'Live walking route supplied by Geoapify.' };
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
  const response = await fetch('https://api.sargalay.com/v1/chat/completions', {
    method: 'POST',
    headers: { 'content-type': 'application/json', authorization: `Bearer ${sargalayKey}` },
    body: JSON.stringify({ model: sargalayModel, messages: input.messages || [], max_tokens: 120, temperature: 0.1 }),
  });
  if (!response.ok) throw new Error(`Sargalay assistant failed: ${response.status}`);
  const data = await response.json();
  return { model: sargalayModel, response: data.choices?.[0]?.message?.content || '' };
}

const server = http.createServer(async (request, response) => {
  try {
    const url = new URL(request.url, `http://${request.headers.host}`);
    if (request.method === 'OPTIONS') return json(response, 204, {});
    if (request.method === 'GET' && url.pathname === '/health') return json(response, 200, { ok: true, yangonBounds: yangon });
    if (request.method === 'GET' && url.pathname === '/search') return json(response, 200, await search(url));
    if (request.method === 'POST' && url.pathname === '/route') return json(response, 200, await route(request));
    if (request.method === 'GET' && url.pathname === '/night') return json(response, 200, await night(url));
    if (request.method === 'POST' && url.pathname === '/assistant') return json(response, 200, await assistant(request));
    return json(response, 404, { error: 'Not found' });
  } catch (error) {
    return json(response, 502, { error: error.message || 'Backend request failed' });
  }
});

server.listen(port, () => console.log(`SafeReach backend listening on :${port}`));
