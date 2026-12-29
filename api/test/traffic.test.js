const test = require('node:test');
const assert = require('node:assert');
const fs = require('fs');
const path = require('path');
const { classify, buildEvent, clientIp, summarize } = require('../src/lib/traffic');
const { createRecorder, openTable, MAX_PER_VISITOR } = require('../src/lib/traffic-recorder');

const H = o => new Headers({ 'x-azure-clientip': '203.0.113.9', 'user-agent': 'Mozilla/5.0', ...o });
const miss = url => classify({ url, status: 404, userAgent: 'Mozilla/5.0', fallback: true });

for (const [url, category, level] of [
  ['/.env', 'secrets', 'probe'], ['/.git/config', 'secrets', 'probe'], ['/backup.sql', 'secrets', 'probe'], ['/%2eenv', 'secrets', 'probe'],
  ['/api/.env', 'secrets', 'probe'], ['/config.json', 'secrets', 'probe'], ['/.env.production', 'secrets', 'probe'],
  ['/wp-login.php', 'wordpress', 'probe'], ['/index.php', 'wordpress', 'probe'], ['/blog/wp-admin/', 'wordpress', 'probe'], ['/xmlrpc.php', 'wordpress', 'probe'],
  ['/phpmyadmin/', 'panels', 'probe'], ['/admin', 'panels', 'probe'], ['/actuator/health', 'panels', 'probe'],
  ['/x?id=1%20UNION%20SELECT%20password', 'injection', 'attack'], ["/x?id=1'+OR+1=1", 'injection', 'attack'],
  ['/?q=%3Cscript%3Ealert(1)', 'injection', 'attack'], ['/?x=${jndi:ldap://a/b}', 'injection', 'attack'], ['/?x=;wget http://a', 'injection', 'attack'],
  ['/../../etc/passwd', 'traversal', 'attack'], ['/%252e%252e%252fetc%252fpasswd', 'traversal', 'attack'], ['/static/..%2f..%2fwin.ini', 'traversal', 'attack'],
  ['/old-page', 'missing', 'odd'], ['/favicon.ico', 'missing', 'normal'], ['/.well-known/security.txt', 'missing', 'normal'], ['/robots.txt', 'missing', 'normal'],
]) test(`missing page ${url} is ${category}/${level}`, () => assert.deepEqual(miss(url), { category, level }));

test('ordinary use of real features is normal', () => {
  for (const [url, status] of [['/api/contact', 200], ['/api/checkup?domain=select-union.com', 200], ['/api/ratings', 400], ['/api/leaderboard', 200], ['/api/visits', 500]]) {
    assert.equal(classify({ url, status, userAgent: 'Mozilla/5.0' }).level, 'normal', url);
  }
});
test('locked doors, floods and scanning tools on real features are flagged', () => {
  assert.equal(classify({ url: '/api/clients/admin', status: 403 }).category, 'locked');
  assert.equal(classify({ url: '/api/ask', status: 429 }).category, 'flood');
  assert.deepEqual(classify({ url: '/api/checkup', status: 200, userAgent: 'sqlmap/1.8' }), { category: 'scanner', level: 'attack' });
});

test('normal visitors keep their privacy: no IP, browser or query stored', () => {
  const e = buildEvent({ site: 's', headers: H(), method: 'GET', url: 'https://a.b/api/portal?token=secret', status: 200 });
  assert.equal(e.ip, ''); assert.equal(e.userAgent, ''); assert.equal(e.query, '');
  assert.ok(!JSON.stringify(e).includes('203.0.113.9') && !JSON.stringify(e).includes('secret'));
});
test('a flagged request keeps the IP, but a probe never stores its query', () => {
  const e = buildEvent({ site: 's', headers: H(), method: 'GET', url: '/api/clients/admin?token=secret', status: 403 });
  assert.equal(e.ip, '203.0.113.9'); assert.equal(e.query, '');
  const a = buildEvent({ site: 's', headers: H(), method: 'GET', url: '/x?id=1 union select 2\nTRAFFIC {}', status: 404, fallback: true });
  assert.equal(a.level, 'attack'); assert.ok(!/[\n\r]/.test(a.query));
});
test('client IP drops ports and handles IPv6', () => {
  const ip = v => clientIp(new Headers({ 'x-forwarded-for': v }));
  assert.equal(ip('198.51.100.7:4433, 10.0.0.1'), '198.51.100.7');
  assert.equal(ip('[2001:db8::1]:443'), '2001:db8::1');
  assert.equal(ip('2001:db8::1'), '2001:db8::1');
});

const quiet = () => { const lines = []; return { lines, log: m => lines.push(m), warn: m => lines.push('WARN ' + m) }; };
const details = { headers: H(), method: 'GET', url: '/.env', status: 404, fallback: true };

test('recorder saves a row and a log line', async () => {
  const rows = [], ctx = quiet();
  const r = createRecorder({ site: 's', getStore: () => ({ owner: false, table: { createEntity: async e => rows.push(e) } }) });
  await r.record(details, ctx);
  assert.equal(rows.length, 1); assert.equal(rows[0].category, 'secrets');
  assert.equal(JSON.parse(ctx.lines[0].replace('TRAFFIC ', '')).path, '/.env');
});
test('one visitor cannot flood the table', async () => {
  const rows = [], now = new Date('2026-12-27T00:00:00Z');
  const r = createRecorder({ site: 's', now: () => now, getStore: () => ({ owner: false, table: { createEntity: async e => rows.push(e) } }) });
  for (let i = 0; i < MAX_PER_VISITOR + 40; i++) await r.record(details, quiet());
  assert.equal(rows.length, MAX_PER_VISITOR);
});
test('broken or missing storage never throws', async () => {
  const ctx = quiet();
  await createRecorder({ site: 's', getStore: () => ({ owner: false, table: { createEntity: async () => { throw new Error('down'); } } }) }).record(details, ctx);
  assert.match(ctx.lines.at(-1), /WARN .*down/);
  await createRecorder({ site: 's', getStore: () => null }).record(details, quiet());
  assert.equal(openTable({}), null);
});

test('summary counts by hour, category and source, and filters by site', () => {
  const now = new Date('2026-12-27T12:30:00Z');
  const row = (min, o) => ({ id: String(min), at: new Date(now - min * 60000).toISOString(), site: 'a', visitor: 'v1', ip: '1.1.1.1', level: 'normal', category: '', ...o });
  const rows = [row(1), row(5, { level: 'probe', category: 'secrets' }), row(70, { level: 'attack', category: 'injection' }), row(2, { site: 'b', visitor: 'v2' }), row(60 * 30)];
  const s = summarize(rows, { now });
  assert.deepEqual(s.totals, { requests: 4, flagged: 2, attacks: 1, visitors: 2 });
  assert.equal(s.buckets.length, 24); assert.deepEqual([s.buckets[23].normal, s.buckets[23].flagged, s.buckets[22].flagged], [2, 1, 1]);
  assert.equal(s.sources[0].count, 2); assert.equal(s.latest[0].category, 'secrets');
  assert.equal(summarize(rows, { now, site: 'b' }).totals.requests, 1);
  assert.equal(summarize(rows, { now, hours: 168 }).buckets.length, 7);
});

test('the 404 page the API serves is the same as site/404.html', () => {
  const root = path.resolve(__dirname, '..', '..');
  assert.equal(fs.readFileSync(path.join(root, 'api/src/data/not-found.html'), 'utf8'), fs.readFileSync(path.join(root, 'site/404.html'), 'utf8'),
    'Run: cp site/404.html api/src/data/not-found.html');
});
test('the site config sends unknown addresses to the catch-all', () => {
  const c = JSON.parse(fs.readFileSync(path.resolve(__dirname, '../../site/staticwebapp.config.json'), 'utf8'));
  assert.equal(c.navigationFallback.rewrite, '/api/not-found');
});
