#!/usr/bin/env python3
"""Serve the Goong Flutter web build on localhost without stale assets."""

import argparse
import hashlib
import re
import shutil
import signal
import subprocess
from urllib.error import HTTPError, URLError
from urllib.request import Request, urlopen
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from urllib.parse import urlsplit


WEB_ROOT = Path(__file__).resolve().parents[1] / 'build' / 'web'


def load_preview_assets():
    main = (WEB_ROOT / 'main.dart.js').read_bytes()
    version = hashlib.sha256(main).hexdigest()[:12]
    bootstrap = (WEB_ROOT / 'flutter_bootstrap.js').read_text()
    bootstrap, count = re.subn(
        r'"mainJsPath"\s*:\s*"main.dart.js"',
        f'"mainJsPath":"main.dart.js?map-preview={version}"', bootstrap,
    )
    if count != 1:
        raise SystemExit('Unexpected Flutter bootstrap. Rebuild using tool/build_web.py.')
    # Serve the current build instead of installing an offline service worker.
    start = bootstrap.rfind('_flutter.loader.load(')
    if start < 0:
        raise SystemExit('Unexpected Flutter loader. Rebuild using tool/build_web.py.')
    bootstrap = bootstrap[:start] + '_flutter.loader.load();\n'
    index = (WEB_ROOT / 'index.html').read_text().replace(
        'src="flutter_bootstrap.js"',
        f'src="flutter_bootstrap.js?map-preview={version}"',
    )
    return {
        '/': ('text/html; charset=utf-8', index.encode()),
        '/index.html': ('text/html; charset=utf-8', index.encode()),
        '/main.dart.js': ('application/javascript; charset=utf-8', main),
        '/flutter_bootstrap.js': ('application/javascript; charset=utf-8', bootstrap.encode()),
    }


class PreviewHandler(SimpleHTTPRequestHandler):
    assets = {}
    api_url = None

    def __init__(self, *args, **kwargs):
        super().__init__(*args, directory=str(WEB_ROOT), **kwargs)

    def do_POST(self):
        if self.path != '/preview-api':
            self.send_error(404)
            return
        try:
            size = int(self.headers.get('Content-Length', '0'))
        except ValueError:
            size = 0
        if not 0 < size <= 16384:
            self.send_error(400)
            return
        request = Request(self.api_url, data=self.rfile.read(size), headers={
            'Content-Type': 'application/json',
            'Authorization': self.headers.get('Authorization', ''),
        })
        try:
            with urlopen(request, timeout=5) as result:
                status, body = result.status, result.read()
        except HTTPError as error:
            status, body = error.code, error.read()
        except (URLError, TimeoutError):
            status, body = 503, b'{"error":"Preview API unavailable"}'
        self.send_response(status)
        self.send_header('Content-Type', 'application/json')
        self.send_header('Cache-Control', 'no-store')
        self.send_header('Content-Length', str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def do_GET(self):
        asset = self.assets.get(urlsplit(self.path).path)
        if asset is None:
            super().do_GET()
            return
        content_type, body = asset
        self.send_response(200)
        self.send_header('Content-Type', content_type)
        self.send_header('Content-Length', str(len(body)))
        self.send_header('Cache-Control', 'no-store')
        self.send_header('X-Content-Type-Options', 'nosniff')
        self.end_headers()
        self.wfile.write(body)


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--port', type=int, default=5173)
    default_dart = Path.home() / '.cache/tooling/flutter-3.47.8/bin/dart'
    parser.add_argument('--dart', default=shutil.which('dart') or str(default_dart))
    args = parser.parse_args()
    PreviewHandler.assets = load_preview_assets()
    server = ThreadingHTTPServer(('127.0.0.1', args.port), PreviewHandler)
    signal.signal(signal.SIGTERM, signal.default_int_handler)
    api = subprocess.Popen([args.dart, str(Path(__file__).with_name('preview_api.dart'))],
                           stdout=subprocess.PIPE, text=True)
    try:
        api_port = int(api.stdout.readline())
        PreviewHandler.api_url = f'http://127.0.0.1:{api_port}/preview-api'
        print(f'Brag frontend with Goong: http://localhost:{args.port}', flush=True)
        server.serve_forever()
    except KeyboardInterrupt:
        pass
    finally:
        server.server_close()
        api.terminate()
        api.wait(timeout=5)
