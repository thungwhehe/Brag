#!/usr/bin/env python3
"""Build the Google Maps web app without putting API keys in tracked sources."""

import argparse
import json
import os
import shutil
import subprocess
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]


def read_maps_config():
    path = ROOT / '.env.local.json'
    try:
        config = json.loads(path.read_text())
        key = config.get('GOOGLE_MAPS_WEB_API_KEY', '').strip()
    except (OSError, ValueError, AttributeError):
        raise SystemExit('Create mobile/.env.local.json using .env.example.json first.') from None
    if not key:
        raise SystemExit('Set GOOGLE_MAPS_WEB_API_KEY in mobile/.env.local.json first.')
    return {'GOOGLE_MAPS_WEB_API_KEY': key}


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--flutter', default=os.environ.get('FLUTTER_BIN') or shutil.which('flutter'))
    args = parser.parse_args()
    config = read_maps_config()
    if not args.flutter:
        raise SystemExit('Flutter is not on PATH; pass --flutter /path/to/flutter/bin/flutter.')
    subprocess.run([args.flutter, 'build', 'web', '--no-web-resources-cdn'], cwd=ROOT, check=True)
    output = ROOT / 'build' / 'web' / 'maps-config.json'
    output.write_text(json.dumps(config) + '\n')
    output.chmod(0o600)
    print('Google Maps web build ready. Start: python3 tool/serve_web.py')
