// Run Postman folder 07 against a disposable local backend. Never logs tokens.
// npm install --prefix ../build/tv4-tooling --no-save newman (from mobile/)
const fs = require('node:fs');
const path = require('node:path');
const root = path.resolve(__dirname, '../..');
const newman = require(path.join(root, 'build/tv4-tooling/node_modules/newman'));
const baseUrl = process.env.BRAG_CHECK_URL || 'http://localhost:8088';
if (!['localhost', '127.0.0.1'].includes(new URL(baseUrl).hostname)) {
  throw Error('This seed/demo check only runs against a local backend.');
}
async function login(email) {
  const response = await fetch(`${baseUrl}/api/v1/auth/login`, {
    method: 'POST', headers: {'Content-Type': 'application/json'},
    body: JSON.stringify({email, password: 'Brag@123'}),
  });
  if (!response.ok) throw Error(`Login failed: HTTP ${response.status}`);
  return (await response.json()).accessToken;
}
(async () => {
  const [passengerToken, driverToken, adminToken] = await Promise.all([
    login('khach1@brag.local'), login('taixe1@brag.local'), login('admin@brag.local'),
  ]);
  const collection = JSON.parse(fs.readFileSync(path.join(root, 'docs/contracts/postman/Brag.postman_collection.json'), 'utf8'));
  newman.run({collection, folder: '07 Xe ghép (TV4)', reporters: ['cli'],
    envVar: Object.entries({baseUrl, passengerToken, driverToken, adminToken}).map(([key, value]) => ({key, value})),
  }, (error, summary) => {
    if (error) { console.error(error.message); process.exitCode = 1; return; }
    if (summary.run.failures.length) process.exitCode = 1;
    const result = {requests: summary.run.stats.requests, assertions: summary.run.stats.assertions,
      failures: summary.run.failures.map(f => ({test: f.error.test, message: f.error.message}))};
    fs.writeFileSync(path.join(root, 'build/tv4-postman-result.json'), JSON.stringify(result, null, 2));
  });
})().catch(e => { console.error(e.message); process.exitCode = 1; });
