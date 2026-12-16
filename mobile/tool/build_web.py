#!/usr/bin/env python3
"""Build Brag web with Goong keys from the ignored local configuration."""
import argparse
import json
import os
import shutil
import subprocess
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]


def read_maps_config():
    try:
        config = json.loads((ROOT / '.env.local.json').read_text())
        values = {name: config.get(name, '').strip() for name in ('GOONG_API_KEY', 'GOONG_MAPTILES_KEY')}
    except (OSError, ValueError, AttributeError):
        raise SystemExit('Create mobile/.env.local.json using .env.example.json first.') from None
    for name, value in values.items():
        if not value:
            raise SystemExit(f'Set {name} in mobile/.env.local.json first.')
    return values


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--flutter', default=os.environ.get('FLUTTER_BIN') or shutil.which('flutter'))
    parser.add_argument('--driver-simulation', action='store_true',
                        help='Enable driver position simulation in the local preview.')
    args = parser.parse_args()
    maps = read_maps_config()
    if not args.flutter:
        raise SystemExit('Flutter is not on PATH; pass --flutter /path/to/flutter/bin/flutter.')
    command = [
        args.flutter, 'build', 'web', '--no-web-resources-cdn',
        '--dart-define=BRAG_SHARED_PREVIEW=true',
    ]
    if args.driver_simulation:
        command.append('--dart-define=BRAG_DRIVER_SIMULATION=true')
    # Never pass the complete local configuration to the Flutter compiler.
    with tempfile.TemporaryDirectory() as directory:
        safe = Path(directory) / 'maps.json'
        safe.write_text(json.dumps(maps))
        command.append(f'--dart-define-from-file={safe}')
        subprocess.run(command, cwd=ROOT, check=True)
    # Remove artifacts from earlier Google Maps builds.
    for name in ('maps-config.json', 'google_maps_loader.js'):
        (ROOT / 'build' / 'web' / name).unlink(missing_ok=True)
    print('Goong web build ready. Start: python3 tool/serve_web.py')
