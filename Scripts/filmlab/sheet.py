"""Foglio di confronto: ogni foto accanto alle pellicole di films.json.
Uso: python3 Scripts/filmlab/sheet.py [--films=ektar100,hp5] <uscita.jpg> <foto> [foto ...]   (richiede numpy e Pillow)"""
import sys
import numpy as np
from PIL import Image, ImageDraw, ImageFont
import filmlab as F

H, GAP = 1000, 10
chosen = [a[8:].split(",") for a in sys.argv if a.startswith("--films=")]
sys.argv = [a for a in sys.argv if not a.startswith("--films=")]
films = F.load_films(chosen[0] if chosen else None)
rows = []
for path in sys.argv[2:]:
    im = Image.open(path).convert("RGB")
    im = im.resize((round(im.width * H / im.height), H), Image.LANCZOS)
    a = np.asarray(im) / 255
    rows.append([("Originale", a)] + [(f.spec["name"], f.render(a)) for f in films])
sheet = Image.new("RGB", (max(sum(x.shape[1] + GAP for _, x in r) for r in rows), len(rows) * (H + GAP)), (18, 18, 18))
draw = ImageDraw.Draw(sheet)
font = ImageFont.truetype("/System/Library/Fonts/Helvetica.ttc", 32)
for i, row in enumerate(rows):
    x = 0
    for title, a in row:
        sheet.paste(Image.fromarray(np.round(a * 255).astype("u1")), (x, i * (H + GAP)))
        draw.text((x + 14, i * (H + GAP) + 12), title, fill="white", font=font, stroke_width=2, stroke_fill="black")
        x += a.shape[1] + GAP
sheet.save(sys.argv[1], quality=92)
