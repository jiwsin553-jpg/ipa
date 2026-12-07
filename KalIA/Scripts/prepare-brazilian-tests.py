"""Extract weighed main courses for the optional Brazilian meal benchmark.
Input: manual_emei.pdf (São Paulo), SHA-256 pinned. No published photos in the app.
"""
import hashlib
import sys
from pathlib import Path

import pypdfium2 as pdfium

source, target = map(Path, sys.argv[1:])
if hashlib.sha256(source.read_bytes()).hexdigest() != "bc55fb226cbbe99c368c7ac8136ddc91aad6b13b05702c455b7100d023c4825f":
    raise ValueError("Unexpected edition of the meal manual")
doc = pdfium.PdfDocument(source)
target.mkdir(exist_ok=True, parents=True)
for page, x, y in [(52,149,83), (56,150,84), (53,110,83), (55,115,83), (57,110,84), (58,149,84),
                   (59,110,84), (61,113,84), (62,146,84)]:
    image = doc[page-1].render(scale=2).to_pil()
    scale = image.width / 215
    box = tuple(round(v * scale) for v in (x-18.5, y-20, x+18.5, y+16))
    image.crop(box).save(target / f"emei-{page}.png")
