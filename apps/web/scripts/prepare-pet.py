"""Derive transparent Web sprites; never modify approved source artwork."""
from pathlib import Path
from PIL import Image, ImageDraw
import numpy as np

ROOT = Path(__file__).resolve().parents[3]
OUTPUT = ROOT / 'apps/web/src/assets/pet'
STATES = ['idle', 'focus', 'happy', 'celebrate', 'tired', 'encourage']

def prepare(source):
    rgb = np.asarray(Image.open(source).convert('RGB')).astype(np.float32)
    neutral = (rgb.min(axis=2) >= 220) & (rgb.max(axis=2) - rgb.min(axis=2) < 20)
    mask = Image.fromarray(np.where(neutral, 255, 0).astype(np.uint8)).copy()
    width, height = mask.size
    for point in [(0, 0), (width-1, 0), (0, height-1), (width-1, height-1)]:
        if mask.getpixel(point) == 255:
            ImageDraw.floodfill(mask, point, 128)
    alpha = np.where(np.asarray(mask) == 128, 0, 255).astype(np.uint8)
    rgba = Image.fromarray(np.dstack([rgb.astype(np.uint8), alpha]))
    sprite = rgba.crop(Image.fromarray(alpha).getbbox())
    sprite.thumbnail((440, 420), Image.Resampling.LANCZOS)
    canvas = Image.new('RGBA', (512, 512))
    canvas.alpha_composite(sprite, ((512-sprite.width)//2, 466-sprite.height))
    return canvas

def main():
    OUTPUT.mkdir(parents=True, exist_ok=True)
    preview = Image.new('RGB', (512*6, 512*2))
    for index, state in enumerate(STATES):
        name = 'master' if state == 'idle' else state
        sprite = prepare(ROOT / f'assets/pets/slow-otter-{name}-v1.png')
        sprite.save(OUTPUT / f'{state}.png', optimize=True)
        for row, color in enumerate(['#f7f3ec', '#292c2c']):
            tile = Image.new('RGBA', sprite.size, color)
            tile.alpha_composite(sprite)
            ImageDraw.Draw(tile).text((20, 15), state, fill='#b18c6c')
            preview.paste(tile.convert('RGB'), (index*512, row*512))
    preview.save(OUTPUT / 'preview.jpg', quality=90)

if __name__ == '__main__':
    main()
