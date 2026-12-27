const { app } = require('@azure/functions');
const { TableClient } = require('@azure/data-tables');
const { isAdmin } = require('../lib/admin');
const { summarize } = require('../lib/traffic');
const { TABLE, openTable, register } = require('../lib/traffic-recorder');

// Sensors for this site. watchpostit.com writes to the same table with an add-only link.
register(app, {
  site: 'cloudshiftlabs.net',
  getStore: () => openTable({ connection: process.env.CONTACT_STORAGE_CONNECTION_STRING }),
});

// Admin view (/admin-portal/traffic/): both sites, last 24 hours or 7 days.
const SITES = ['cloudshiftlabs.net', 'watchpostit.com'];
const MAX_ROWS = 20000;
const json = (status, body) => ({ status, jsonBody: body, headers: { 'Cache-Control': 'no-store' } });

app.http('trafficAdmin', {
  methods: ['GET'],
  authLevel: 'anonymous',
  route: 'traffic/admin',
  handler: async (request, context) => {
    if (!request.headers.get('x-ms-client-principal')) return json(401, { ok: false, error: 'Please sign in.' });
    if (!isAdmin(request)) return json(403, { ok: false, notAdmin: true, error: 'This account is not on the admin list.' });
    const hours = request.query.get('hours') === '168' ? 168 : 24;
    const site = SITES.includes(request.query.get('site')) ? request.query.get('site') : '';
    try {
      const conn = process.env.CONTACT_STORAGE_CONNECTION_STRING;
      if (!conn) throw new Error('CONTACT_STORAGE_CONNECTION_STRING is not set');
      const now = new Date();
      const from = new Date(now - hours * 3600000).toISOString().slice(0, 10);
      const rows = [];
      try {
        const table = TableClient.fromConnectionString(conn, TABLE);
        // Newest day first, so if there is ever too much to read, the oldest rows are the ones left out.
        for (let d = new Date(now.toISOString().slice(0, 10)); d.toISOString().slice(0, 10) >= from && rows.length < MAX_ROWS; d = new Date(d - 86400000)) {
          for await (const e of table.listEntities({ queryOptions: { filter: `PartitionKey eq '${d.toISOString().slice(0, 10)}'` } })) {
            rows.push({ ...e, id: e.rowKey });
            if (rows.length >= MAX_ROWS) break;
          }
        }
      } catch (err) { if (err.statusCode !== 404) throw err; } // no table yet = nothing recorded yet
      return json(200, { ok: true, sites: SITES, hours, truncated: rows.length >= MAX_ROWS, ...summarize(rows, { now, hours, site }) });
    } catch (err) {
      context.error('Traffic admin failed', err);
      return json(500, { ok: false, error: 'Could not load traffic. Please try again.' });
    }
  },
});
