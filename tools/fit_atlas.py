#!/usr/bin/env python3
"""Reduce los atlas de sprites que pasen de 4096 px (límite seguro de textura en móviles)."""
import json, os, sys
from PIL import Image

REPO = sys.argv[1]
LIMIT = 4096
for jf in ["sprites.json", "sprites_player.json"]:
    path = os.path.join(REPO, "data", "gen", jf)
    if not os.path.exists(path):
        continue
    meta = json.load(open(path))
    for key, m in meta.items():
        fn = os.path.join(REPO, "assets", "sprites", key + ".webp")
        if not os.path.exists(fn):
            continue
        im = Image.open(fn)
        cell = m["cell"]
        rows = im.height // cell
        if im.width <= LIMIT and im.height <= LIMIT:
            continue
        new_cell = int(min(LIMIT / rows, LIMIT / 8))
        f = new_cell / cell
        im = im.resize((new_cell * 8, new_cell * rows), Image.LANCZOS)
        im.save(fn, lossless=True)
        m["cell"] = new_cell
        m["anchor"] = [new_cell / 2, new_cell / 2]
        m["px_per_unit"] = m["px_per_unit"] * f
        print(key, cell, "->", new_cell)
    json.dump(meta, open(path, "w"), indent=1)
