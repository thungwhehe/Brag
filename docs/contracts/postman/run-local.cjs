// From the repo root: npm install --prefix build/tv4-tooling --no-save newman@6.2.3
// Run once against a fresh local seed. This script never resets the database.
const fs = require('node:fs');
const path = require('node:path');
const build = path.resolve(__dirname, '../../../build');
const newman = require(path.join(build, 'tv4-tooling/node_modules/newman'));
const collection = require('./Brag.postman_collection.json');
const environment = require('./Brag.local.postman_environment.json');
const base = new URL(process.env.BRAG_CHECK_URL || 'http://127.0.0.1:8088');
if (!['localhost', '127.0.0.1'].includes(base.hostname) || base.protocol !== 'http:') {
  throw Error('Use a disposable local HTTP backend.');
}

// Export only case names, HTTP statuses and counts. The Newman JSON reporter
// also contains credentials, session tokens and personal data.
const cases = collection.item.filter(f => /^0[1-8] /.test(f.name))
  .flatMap(f => f.item.map((item, i) => ({
    id: 'PM-' + f.name.slice(0, 2) + '-' + String(i + 1).padStart(2, '0'),
    name: item.name,
  })));
newman.run({
  collection, environment, ignoreRedirects: true,
  envVar: [{key: 'baseUrl', value: base.origin}],
}, (error, summary) => {
  if (error) throw error;
  const {executions, failures, stats} = summary.run;
  const sent = executions.filter(e => e.request && e.response);
  let passed = 0;
  const rows = cases.map(({id, name}, i) => {
    const e = sent[i];
    const checks = e?.assertions || [];
    const ok = e?.item.name === name && checks.length > 0 &&
      checks.every(a => !a.error && !a.skipped);
    if (ok) passed++;
    return `| ${id} | ${name} | ${e?.response.code ?? '—'} | ${checks.length} | ${ok ? 'Đạt' : 'Lỗi'} |`;
  });
  const ok = !failures.length && passed === cases.length &&
    sent.length === cases.length && stats.requests.total === cases.length;
  const result = `${passed}/${cases.length} request đạt, ${stats.assertions.total} assertion, ${failures.length} lỗi.`;
  const report = [
    '# Kết quả Postman trên Spring Boot và PostgreSQL 16',
    '', `Newman ${require(path.join(build, 'tv4-tooling/node_modules/newman/package.json')).version}. ${result}`,
    '', 'Chạy một vòng với seed mới. HTTP 4xx ở ca âm là kết quả mong đợi. Thư mục 09 dành cho V3 và không gửi request.',
    '', '| Mã | Thao tác | HTTP | Assertion | Kết quả |', '|---|---|---:|---:|---|',
    ...rows, '',
  ];
  const output = path.join(build, 'postman-run.md');
  fs.writeFileSync(output, report.join('\n'));
  console.log(result, output);
  if (!ok) {
    for (const failure of failures) console.error(failure.source?.name, failure.error?.test);
    process.exitCode = 1;
  }
});
