// Watches the site and writes down what it sees. Two sensors:
//   1. A hook that runs after every API function, so no other file has to know about monitoring.
//   2. A catch-all function. staticwebapp.config.json sends every address that isn't a real file
//      here (navigationFallback), which is where scanners looking for /.env or /wp-login.php land.
// Each request becomes one row in the TrafficEvents table (dashboard) and one "TRAFFIC {...}" log
// line (Application Insights / Log Analytics, for KQL and the email alert).
// This file is the same in portfolio-site and watchpost-it. Change both together.
const fs = require('fs');
const path = require('path');
const crypto = require('crypto');
const { TableClient, AzureSASCredential } = require('@azure/data-tables');
const { buildEvent, splitUrl } = require('./traffic');

const TABLE = 'TrafficEvents';
const KEEP_DAYS = 30;
const MAX_PER_VISITOR = 60;   // rows a minute, per visitor and server
const MAX_PER_MINUTE = 600;   // rows a minute, per server. A flood must not fill the table.
const WRITE_TIMEOUT = 1500;   // ms. Monitoring must never hold up a visitor.
const FALLBACK = 'trafficCatchAll';
const IGNORE = new Set(['trafficAdmin']); // the dashboard refreshing itself isn't traffic

const dayOf = d => d.toISOString().slice(0, 10);

// Either a full connection string (same storage account) or an add-only SAS link to the one table.
function openTable({ connection, sasUrl }) {
  if (sasUrl) {
    const u = new URL(sasUrl);
    return { table: new TableClient(u.origin, TABLE, new AzureSASCredential(u.search.slice(1))), owner: false };
  }
  if (connection) return { table: TableClient.fromConnectionString(connection, TABLE), owner: true };
  return null;
}

function createRecorder({ site, getStore, now = () => new Date() }) {
  let store, ready, minute = '', perVisitor = new Map(), total = 0, purged = '';

  function allowed(event) {
    const m = event.at.slice(0, 16);
    if (m !== minute) { minute = m; perVisitor = new Map(); total = 0; }
    const n = (perVisitor.get(event.visitor) || 0) + 1;
    perVisitor.set(event.visitor, n);
    return n <= MAX_PER_VISITOR && ++total <= MAX_PER_MINUTE;
  }

  async function purge(table, today) {
    // Once a day per server: drop anything older than KEEP_DAYS (looks back two extra weeks).
    if (purged === dayOf(today)) return;
    purged = dayOf(today);
    const from = dayOf(new Date(today - (KEEP_DAYS + 14) * 86400000)), to = dayOf(new Date(today - KEEP_DAYS * 86400000));
    for await (const e of table.listEntities({ queryOptions: { filter: `PartitionKey ge '${from}' and PartitionKey lt '${to}'`, select: ['partitionKey', 'rowKey'] } })) {
      await table.deleteEntity(e.partitionKey, e.rowKey);
    }
  }

  async function save(event) {
    if (store === undefined) store = getStore() || null;
    if (!store) return;
    if (store.owner) {
      ready ||= store.table.createTable().catch(err => { ready = null; throw err; }); // no-op if it exists
      await ready;
    }
    const at = new Date(event.at);
    const rowKey = String(8640000000000000 - at.getTime()).padStart(16, '0') + '-' + crypto.randomUUID().slice(0, 8);
    await store.table.createEntity({ partitionKey: dayOf(at), rowKey, ...event });
    if (store.owner) purge(store.table, now()).catch(() => { purged = ''; });
  }

  async function record(details, context) {
    try {
      const event = buildEvent({ site, now: now(), ...details });
      if (!allowed(event)) return null;
      context.log('TRAFFIC ' + JSON.stringify(event));
      let timer;
      await Promise.race([
        save(event),
        new Promise((_, no) => { timer = setTimeout(() => no(new Error('timed out')), WRITE_TIMEOUT); }),
      ]).finally(() => clearTimeout(timer));
      return event;
    } catch (err) {
      context.warn(`Traffic record not saved: ${err.message}`); // never break the site over monitoring
      return null;
    }
  }
  return { record };
}

function register(app, { site, getStore }) {
  const { record } = createRecorder({ site, getStore });
  const page = fs.readFileSync(path.join(__dirname, '..', 'data', 'not-found.html'), 'utf8');

  app.hook.postInvocation(async ctx => {
    const request = ctx.inputs?.[0];
    const name = ctx.invocationContext?.functionName;
    if (!request?.headers?.get || IGNORE.has(name)) return;
    await record({
      headers: request.headers,
      method: request.method,
      // Static Web Apps puts the address the visitor really typed in this header.
      url: request.headers.get('x-ms-original-url') || request.url,
      status: ctx.error ? 500 : ctx.result?.status || 200,
      fallback: name === FALLBACK,
    }, ctx.invocationContext);
  });

  app.http(FALLBACK, {
    methods: ['GET', 'HEAD', 'POST', 'OPTIONS'],
    authLevel: 'anonymous',
    route: '{*path}',
    handler: async request => {
      const url = request.headers.get('x-ms-original-url') || request.url;
      const headers = { 'Cache-Control': 'no-store', 'X-Robots-Tag': 'noindex' };
      if (splitUrl(url).path.startsWith('/api/')) {
        return { status: 404, jsonBody: { ok: false, error: 'Not found.' }, headers };
      }
      return { status: 404, body: page, headers: { ...headers, 'Content-Type': 'text/html; charset=utf-8' } };
    },
  });
}

module.exports = { TABLE, KEEP_DAYS, MAX_PER_VISITOR, FALLBACK, openTable, createRecorder, register };
