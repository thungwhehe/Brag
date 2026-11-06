"""Generate the code-native route mark for Flutter platform icons. Requires Pillow."""
from pathlib import Path
import json
from PIL import Image, ImageDraw

root = Path(__file__).resolve().parents[1]
image = Image.new('RGB', (1024, 1024), '#087F5B')
draw = ImageDraw.Draw(image)
draw.line([(300, 690), (300, 350), (510, 350), (510, 680), (720, 680), (720, 340)], fill='white', width=40, joint='curve')
for x, y in [(300, 690), (720, 340)]:
    draw.ellipse((x-68, y-68, x+68, y+68), fill='white')
    draw.ellipse((x-32, y-32, x+32, y+32), fill='#087F5B')

def save(file, size):
    file.parent.mkdir(parents=True, exist_ok=True)
    image.resize((size, size), Image.Resampling.LANCZOS).save(file)

save(root / 'web/favicon.png', 32)
for size in (192, 512):
    for prefix in ('Icon-', 'Icon-maskable-'):
        save(root / f'web/icons/{prefix}{size}.png', size)
for density, size in [('mdpi',48),('hdpi',72),('xhdpi',96),('xxhdpi',144),('xxxhdpi',192)]:
    save(root / f'android/app/src/main/res/mipmap-{density}/ic_launcher.png', size)
icons = root / 'ios/Runner/Assets.xcassets/AppIcon.appiconset'
for item in json.loads((icons / 'Contents.json').read_text())['images']:
    size = round(float(item['size'].split('x')[0]) * float(item['scale'].rstrip('x')))
    save(icons / item['filename'], size)
print('Generated Brag icons for Android, iOS and web')
