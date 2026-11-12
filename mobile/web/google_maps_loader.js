// Runtime configuration is generated from .env.local.json by tool/build_web.py.
// A browser API key is delivered only to the browser; restrict it to this website.
(() => {
  window.bragGoogleMapsError = null;
  let authenticationFailed = false;
  let diagnostics = false;
  const setError = (reason, code) => {
    window.bragGoogleMapsError = reason;
    window.dispatchEvent(new Event('brag-google-maps-status'));
    if (diagnostics) {
      fetch('maps-status', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ status: reason, code }),
      }).catch(() => {});
    }
  };
  const mapsErrorCodes = [
    'ApiNotActivatedMapError', 'ApiTargetBlockedMapError', 'BillingNotEnabledMapError',
    'InvalidKeyMapError', 'ExpiredKeyMapError', 'RefererNotAllowedMapError',
    'RefererDeniedMapError', 'ProjectDeniedMapError', 'DeletedApiProjectMapError',
    'OverQuotaMapError', 'ApiProjectMapError',
  ];
  // Report only Google's documented error code to the local preview server.
  // Never send raw console messages, request URLs, or API keys to diagnostics.
  for (const method of ['error', 'warn']) {
    const original = console[method];
    console[method] = (...args) => {
      original.apply(console, args);
      const code = mapsErrorCodes.find(value => args.some(
        arg => typeof arg === 'string' && arg.includes(value),
      ));
      if (code) setError('authorization', code);
    };
  }
  window.gm_authFailure = () => {
    authenticationFailed = true;
    setError('authorization');
  };

  async function loadGoogleMaps() {
    const response = await fetch('maps-config.json', { cache: 'no-store' });
    if (!response.ok) throw new Error('configuration');
    const config = await response.json();
    diagnostics = config.DEV_DIAGNOSTICS === true;
    const key = config.GOOGLE_MAPS_WEB_API_KEY?.trim();
    if (!key) throw new Error('configuration');
    await new Promise((resolve, reject) => {
      const timeout = setTimeout(() => reject(new Error('timeout')), 20000);
      window.bragGoogleMapsLoaded = () => {
        clearTimeout(timeout);
        delete window.bragGoogleMapsLoaded;
        if (authenticationFailed) reject(new Error('authorization'));
        else resolve();
      };
      const url = new URL('https://maps.googleapis.com/maps/api/js');
      url.search = new URLSearchParams({
        key,
        callback: 'bragGoogleMapsLoaded',
        loading: 'async',
        libraries: 'marker',
        v: 'weekly',
        language: 'vi',
        region: 'VN',
      });
      const script = document.createElement('script');
      script.src = url.href;
      script.async = true;
      script.onerror = () => {
        clearTimeout(timeout);
        reject(new Error('network'));
      };
      document.head.append(script);
    });
  }

  loadGoogleMaps()
    .catch((error) => {
      const reason = ['configuration', 'network', 'timeout', 'authorization'].includes(error.message)
        ? error.message : 'network';
      setError(reason);
      console.warn(`Brag: Google Maps unavailable (${reason}).`);
    })
    .finally(() => {
      const script = document.createElement('script');
      script.src = window.bragFlutterBootstrap || 'flutter_bootstrap.js';
      document.body.append(script);
    });
})();
