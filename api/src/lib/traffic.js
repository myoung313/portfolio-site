// Traffic monitor: decides whether a request looks normal or like someone testing the locks.
// Pure functions only (no storage, no network), so every rule is covered by test/traffic.test.js.
// This file is the same in portfolio-site and watchpost-it. Change both together.
const crypto = require('crypto');

// Levels, lowest to highest. "flagged" means odd or worse.
const LEVELS = ['normal', 'odd', 'probe', 'attack'];

// Each category is one "door" on the admin dashboard.
const CATEGORIES = {
  injection: 'Tried to sneak code or database commands into a request',
  traversal: 'Tried to climb out of the website folder to read server files',
  secrets: 'Looked for files that hold passwords, keys or backups',
  wordpress: 'Looked for WordPress or PHP pages (this site has neither)',
  panels: 'Looked for an admin panel or server control page',
  locked: 'Tried a locked door: an admin or client page without permission',
  scanner: 'Used a known attack scanning tool',
  flood: 'Sent requests too fast and was slowed down',
  missing: 'Asked for a page that does not exist',
};

// Checked in order; the first match wins, so the most serious rules come first.
const RULES = [
  ['injection', 'attack', /\bunion\b[\s\S]{0,40}\bselect\b|\bor\b\s+['"]?\d+['"]?\s*=\s*['"]?\d|\b(?:sleep|benchmark|pg_sleep|xp_cmdshell)\s*[('\s]|information_schema|;\s*drop\s+table/i],
  ['injection', 'attack', /<\s*script|\bonerror\s*=|\bonload\s*=|javascript:/i],
  ['injection', 'attack', /\$\{\s*(?:jndi|lower|upper|env|::-)|[;|`]\s*(?:wget|curl|bash|sh|nc|powershell|cat|id|whoami)\b|\$\((?:wget|curl|id|whoami|cat)\b|php:\/\/|auto_prepend_file|allow_url_include/i],
  ['traversal', 'attack', /(?:^|[\\/=])\.\.(?:[\\/]|$)|\/etc\/(?:passwd|shadow|hosts)|\bwin\.ini\b|\bboot\.ini\b|\/proc\/self/i],
];
// These look at the path only.
const PATH_RULES = [
  ['secrets', 'probe', /\/\.(?:env|git|svn|hg|aws|ssh|azure|docker|kube|npmrc|htpasswd|htaccess|ds_store|vscode|idea|bash_history)(?:[./_-]|$)|\/(?:id_rsa|credentials|secrets?|docker-compose|appsettings|web\.config|local\.settings|config)(?:\.(?:json|ya?ml|xml|ini|bak|old|txt|js|config|env))$|\/(?:id_rsa|credentials|web\.config)$|\.(?:sql|bak|old|swp|pem|key|pfx|kdbx|tar|tgz|gz|rar|7z)$|\/(?:backup|dump|db)s?(?:\.zip|\/|$)/i],
  ['wordpress', 'probe', /\/(?:wp-|wordpress|wp\/|xmlrpc)|\.(?:php\d?|phtml|asp|aspx|jsp|cgi|cfm)(?:\/|$)/i],
  ['panels', 'probe', /\/(?:phpmyadmin|pma|adminer|administrator|admin|cpanel|webmail|manager\/html|actuator|server-status|server-info|cgi-bin|solr|jenkins|hudson|console|telescope|_ignition|_profiler|hnap1|boaform|owa|ecp|autodiscover|remote\/login|vendor\/phpunit|swagger|graphql|v2\/_catalog)(?:[./?]|$)/i],
];
const SCANNER_UA = /sqlmap|nikto|nuclei|nmap|masscan|zgrab|wpscan|gobuster|feroxbuster|\bffuf\b|dirbuster|dirb\b|acunetix|nessus|openvas|wfuzz|hydra|w3af|havij|jaeles|metasploit/i;
// Browsers, phones and search engines ask for these on their own.
const HARMLESS_MISSING = /^\/(?:favicon\.ico|robots\.txt|sitemap[\w-]*\.xml|(?:app-)?ads\.txt|humans\.txt|browserconfig\.xml|manifest\.json|site\.webmanifest|apple-touch-icon[\w-]*\.png|\.well-known\/.*)$/i;

// Undo URL encoding (twice, because double encoding is a common way to hide).
function decode(s) {
  let out = String(s || '');
  for (let i = 0; i < 2; i++) {
    const next = out.replace(/%([0-9a-f]{2})/gi, (_, h) => String.fromCharCode(parseInt(h, 16)));
    if (next === out) break;
    out = next;
  }
  return out;
}

// Splits by hand: new URL() would quietly tidy "/../" away, which is the thing we want to see.
function splitUrl(raw) {
  const rest = String(raw || '/').replace(/^[a-z][a-z0-9+.-]*:\/\/[^/?#]*/i, '').split('#')[0] || '/';
  const q = rest.indexOf('?');
  const path = q < 0 ? rest : rest.slice(0, q);
  return { path: path.startsWith('/') ? path : '/' + path, query: q < 0 ? '' : rest.slice(q + 1) };
}

function classify({ url, status, userAgent, fallback }) {
  const { path, query } = splitUrl(url);
  const p = decode(path);
  const all = `${p}?${decode(query.replace(/\+/g, ' '))}`;
  for (const [category, level, re] of RULES) if (re.test(all)) return { category, level };
  if (SCANNER_UA.test(userAgent || '')) return { category: 'scanner', level: 'attack' };
  // From here on only requests that did not reach a real feature can be suspicious.
  if (fallback) {
    for (const [category, level, re] of PATH_RULES) if (re.test(p)) return { category, level };
    if (HARMLESS_MISSING.test(p)) return { category: 'missing', level: 'normal' };
    return { category: 'missing', level: 'odd' };
  }
  if (status === 401 || status === 403) return { category: 'locked', level: 'probe' };
  if (status === 429) return { category: 'flood', level: 'odd' };
  return { category: '', level: 'normal' };
}

const isFlagged = level => LEVELS.indexOf(level) > 0;
const clean = (s, max) => String(s || '').replace(/[\u0000-\u001f\u007f]/g, ' ').slice(0, max);

function clientIp(headers) {
  const raw = headers.get('x-azure-clientip') || headers.get('x-forwarded-for') || '';
  const first = raw.split(',')[0].trim();
  // "1.2.3.4:5678" and "[2001:db8::1]:5678" both carry a port; a bare IPv6 address does not.
  return first.replace(/^\[([^\]]+)\](?::\d+)?$/, '$1').replace(/^(\d+\.\d+\.\d+\.\d+):\d+$/, '$1').slice(0, 45);
}

// The record that gets stored. Privacy rule: the real IP address, browser and query string are
// kept only when a request is flagged. Everyone else is just a scrambled code.
function buildEvent({ site, headers, method, url, status, fallback, now = new Date() }) {
  const userAgent = headers.get('user-agent') || '';
  const verdict = classify({ url, status, userAgent, fallback });
  const flagged = isFlagged(verdict.level);
  const { path, query } = splitUrl(url);
  const ip = clientIp(headers);
  return {
    at: now.toISOString(),
    site,
    method: clean(method, 10),
    path: clean(path, 200),
    status: Number(status) || 0,
    level: verdict.level,
    category: verdict.category,
    visitor: crypto.createHash('sha256').update('traffic:' + (ip || 'unknown')).digest('hex').slice(0, 16),
    ip: flagged ? clean(ip, 45) : '',
    // Queries can carry private values (invite codes), so only keep one that is itself the attack.
    query: verdict.level === 'attack' ? clean(query, 300) : '',
    userAgent: flagged ? clean(userAgent, 200) : '',
  };
}

// Turns stored rows into what the dashboard shows.
function summarize(rows, { now = new Date(), hours = 24, site = '' } = {}) {
  const daily = hours > 48;
  const step = daily ? 86400000 : 3600000;
  const count = daily ? Math.round(hours / 24) : hours;
  const start = (Math.floor(now.getTime() / step) - count + 1) * step;
  const buckets = Array.from({ length: count }, (_, i) => ({ at: new Date(start + i * step).toISOString(), normal: 0, flagged: 0 }));
  const categories = Object.fromEntries(Object.keys(CATEGORIES).map(k => [k, 0]));
  const sources = new Map();
  const visitors = new Set();
  const totals = { requests: 0, flagged: 0, attacks: 0 };
  const latest = [];

  const wanted = rows.filter(r => (!site || r.site === site) && Date.parse(r.at) >= start && Date.parse(r.at) <= now.getTime())
    .sort((a, b) => String(b.at).localeCompare(String(a.at)));
  for (const r of wanted) {
    const flagged = isFlagged(r.level);
    totals.requests++;
    visitors.add(r.visitor);
    const b = buckets[Math.floor((Date.parse(r.at) - start) / step)];
    if (b) b[flagged ? 'flagged' : 'normal']++;
    if (!flagged) continue;
    totals.flagged++;
    if (r.level === 'attack') totals.attacks++;
    if (r.category in categories) categories[r.category]++;
    const s = sources.get(r.visitor) || { visitor: r.visitor, ip: r.ip, count: 0, attacks: 0, last: r.at, categories: {}, sites: {} };
    s.count++;
    if (r.level === 'attack') s.attacks++;
    s.categories[r.category] = (s.categories[r.category] || 0) + 1;
    s.sites[r.site] = true;
    sources.set(r.visitor, s);
    if (latest.length < 150) latest.push({ id: r.id, at: r.at, site: r.site, method: r.method, path: r.path, query: r.query, status: r.status, level: r.level, category: r.category, ip: r.ip, userAgent: r.userAgent });
  }
  return {
    totals: { ...totals, visitors: visitors.size },
    unit: daily ? 'day' : 'hour',
    buckets,
    categories,
    sources: [...sources.values()].sort((a, b) => b.count - a.count).slice(0, 8)
      .map(s => ({ ...s, categories: Object.keys(s.categories).sort((a, b) => s.categories[b] - s.categories[a]), sites: Object.keys(s.sites) })),
    latest,
  };
}

module.exports = { LEVELS, CATEGORIES, classify, splitUrl, decode, clientIp, buildEvent, isFlagged, summarize };
