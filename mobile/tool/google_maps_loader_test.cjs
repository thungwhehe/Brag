const { test } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');

const loader = fs.readFileSync(path.join(__dirname, '../web/google_maps_loader.js'), 'utf8');

async function runLoader(mode) {
  const scripts = [];
  const events = [];
  const warnings = [];
  let timer;
  const window = {
    bragFlutterBootstrap: 'flutter_bootstrap.js?map-preview=test',
    dispatchEvent: event => events.push(event.type),
  };
  const context = {
    window, URL, URLSearchParams, Event,
    setTimeout: callback => { timer = callback; return 1; },
    clearTimeout: () => {},
    console: { warn: value => warnings.push(value), error: () => {} },
    fetch: async () => ({
      ok: mode !== 'missing-config',
      json: async () => ({ GOOGLE_MAPS_WEB_API_KEY: 'test-restricted-key' }),
    }),
    document: {
      createElement: () => ({}),
      head: { append: script => {
        scripts.push(script);
        queueMicrotask(() => {
          if (mode === 'network') script.onerror();
          else if (mode === 'timeout') timer();
          else {
            if (mode === 'authorization') window.gm_authFailure();
            window.bragGoogleMapsLoaded();
          }
        });
      } },
      body: { append: script => scripts.push(script) },
    },
  };
  vm.runInNewContext(loader, context);
  await new Promise(resolve => setImmediate(resolve));
  return { window, scripts, events, warnings };
}

test('loads Google Maps with the configured key before starting Flutter', async () => {
  const result = await runLoader('success');
  assert.equal(result.window.bragGoogleMapsError, null);
  assert.equal(result.scripts.length, 2);
  const mapsUrl = new URL(result.scripts[0].src);
  assert.equal(mapsUrl.origin, 'https://maps.googleapis.com');
  assert.equal(mapsUrl.searchParams.get('key'), 'test-restricted-key');
  assert.equal(mapsUrl.searchParams.get('language'), 'vi');
  assert.equal(result.scripts[1].src, result.window.bragFlutterBootstrap);
  assert.equal(result.warnings.length, 0);
});

for (const [mode, reason] of [
  ['missing-config', 'configuration'],
  ['network', 'network'],
  ['timeout', 'timeout'],
  ['authorization', 'authorization'],
]) {
  test(`${mode}: starts the app with a map error instead of a blank page`, async () => {
    const result = await runLoader(mode);
    assert.equal(result.window.bragGoogleMapsError, reason);
    assert.equal(result.scripts.filter(s => s.src === result.window.bragFlutterBootstrap).length, 1);
    assert.ok(result.events.includes('brag-google-maps-status'));
    assert.ok(result.warnings.every(warning => !warning.includes('test-restricted-key')));
  });
}

test('late Google authentication failure updates the running map state', async () => {
  const result = await runLoader('success');
  result.window.gm_authFailure();
  assert.equal(result.window.bragGoogleMapsError, 'authorization');
  assert.ok(result.events.includes('brag-google-maps-status'));
});
