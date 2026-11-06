#!/usr/bin/env python3
"""Serve the Google Maps Flutter web build on localhost without stale assets."""

import argparse
import hashlib
import json
import re
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from urllib.parse import urlsplit

from brag.mobile.tool.build_web import read_maps_config

WEB_ROOT = Path(__file__).resolve().parents[1] / 'build' / 'web'


def load_preview_assets():
    main = (WEB_ROOT / 'main.dart.js').read_bytes()
    loader = (WEB_ROOT / 'google_maps_loader.js').read_bytes()
    version = hashlib.sha256(main + loader).hexdigest()[:12]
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
        'src="google_maps_loader.js"',
        f'src="google_maps_loader.js?map-preview={version}"',
    )
    index = index.replace(
        '</head>',
        f'<script>window.bragFlutterBootstrap = "flutter_bootstrap.js?map-preview={version}";</script>\n</head>',
    )
    return {
        '/': ('text/html; charset=utf-8', index.encode()),
        '/index.html': ('text/html; charset=utf-8', index.encode()),
        '/main.dart.js': ('application/javascript; charset=utf-8', main),
        '/flutter_bootstrap.js': ('application/javascript; charset=utf-8', bootstrap.encode()),
        '/google_maps_loader.js': ('application/javascript; charset=utf-8', loader),
        '/maps-config.json': ('application/json', json.dumps({**read_maps_config(), 'DEV_DIAGNOSTICS': True}).encode()),
    }


class PreviewHandler(SimpleHTTPRequestHandler):
    assets = {}

    def do_POST(self):
        if urlsplit(self.path).path != '/maps-status':
            self.send_error(404)
            return
        try:
            length = int(self.headers.get('Content-Length', '0'))
        except ValueError:
            self.send_error(400)
            return
        if not 0 < length <= 256:
            self.send_error(400)
            return
        try:
            report = json.loads(self.rfile.read(length))
            status = report.get('status')
            code = report.get('code')
        except (ValueError, AttributeError):
            self.send_error(400)
            return
        if status not in {'configuration', 'network', 'timeout', 'authorization', 'ready'}:
            self.send_error(400)
            return
        allowed_codes = {
            'ApiNotActivatedMapError', 'ApiTargetBlockedMapError', 'BillingNotEnabledMapError',
            'InvalidKeyMapError', 'ExpiredKeyMapError', 'RefererNotAllowedMapError',
            'RefererDeniedMapError', 'ProjectDeniedMapError', 'DeletedApiProjectMapError',
            'OverQuotaMapError', 'ApiProjectMapError',
        }
        if code is not None and code not in allowed_codes:
            self.send_error(400)
            return
        self.log_message('Google Maps browser status: %s (%s)', status, code or 'unspecified')
        self.send_response(204)
        self.end_headers()

    def __init__(self, *args, **kwargs):
        super().__init__(*args, directory=str(WEB_ROOT), **kwargs)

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
    args = parser.parse_args()
    PreviewHandler.assets = load_preview_assets()
    server = ThreadingHTTPServer(('127.0.0.1', args.port), PreviewHandler)
    print(f'Brag frontend with Google Maps: http://localhost:{args.port}', flush=True)
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        pass
    finally:
        server.server_close()
