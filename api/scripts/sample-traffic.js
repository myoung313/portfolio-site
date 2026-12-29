// Sends a handful of harmless "attack-looking" requests to YOUR OWN sites so you can watch the
// traffic monitor light up. Nothing here can break in: each one asks for a page that isn't there.
//   node api/scripts/sample-traffic.js https://cloudshiftlabs.net
const ALLOWED = ['cloudshiftlabs.net', 'www.cloudshiftlabs.net', 'watchpostit.com', 'www.watchpostit.com', 'localhost'];
const base = new URL(process.argv[2] || 'https://cloudshiftlabs.net');
if (!ALLOWED.includes(base.hostname)) {
  console.error(`Only for your own sites: ${ALLOWED.join(', ')}`);
  process.exit(1);
}
const TESTS = [
  ['Secret files', '/.env'],
  ['Secret files', '/backup.sql'],
  ['WordPress', '/wp-login.php'],
  ['Admin panels', '/phpmyadmin/'],
  ['Code injection', '/products?id=1%20UNION%20SELECT%20password'],
  ['Path climbing', '/files?name=..%2f..%2fetc%2fpasswd'],
  ['Odd pages', '/this-page-does-not-exist'],
];
(async () => {
  for (const [door, path] of TESTS) {
    const res = await fetch(base.origin + path, { redirect: 'manual', headers: { 'User-Agent': 'Mozilla/5.0 (traffic monitor self-test)' } });
    await res.text();
    // The monitor's own 404 carries this header. Without it, Azure answered and nothing was recorded.
    const ok = res.status === 404 && res.headers.get('x-robots-tag') === 'noindex';
    console.log(`${ok ? 'OK  ' : 'LOOK'} ${door.padEnd(15)} ${path} -> ${res.status}`);
    if (!ok) process.exitCode = 1;
    await new Promise(r => setTimeout(r, 400));
  }
  console.log(process.exitCode ? 'LOOK = the monitor did not see that request. Send Claude this output.' : 'Done. Open /admin-portal/traffic/ and look for the lit doors.');
})();
