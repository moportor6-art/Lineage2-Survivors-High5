#!/usr/bin/env python3
"""Genera assets/world (mapa del mundo) y assets/terrain (suelo de cada zona) desde el cliente de L2.

Uso: python3 tools/build_world.py <carpeta del cliente> <repo>
Necesita SysTextures/L2_RadarMap.utx, Textures/T_xx_yy.utx, T_New_Speaking.utx y Terrain2.utx.
"""
import json, os, sys
from PIL import Image, ImageChops, ImageFilter

sys.path.insert(0, os.path.dirname(__file__))
from l2dec import decode
from upkg import Package, texture_image

CLIENT, REPO = sys.argv[1], sys.argv[2]
WORLD_OUT = os.path.join(REPO, "assets", "world")
TERRAIN_OUT = os.path.join(REPO, "assets", "terrain")
os.makedirs(WORLD_OUT, exist_ok=True)
os.makedirs(TERRAIN_OUT, exist_ok=True)


def textures(pkg_path):
    p = Package(decode(pkg_path))
    out = {}
    for i, e in enumerate(p.exports):
        if p.classname(e) != "Texture":
            continue
        img, _ = texture_image(p, i)
        if img is not None:
            out[p.exports[i]["name"]] = img
    return out


# ------------------------------------------------------------ mapa del mundo
# 20 piezas de 1024 px en 5 columnas x 4 filas. Coordenadas: px = (x/32768 + 9.5) * 256
CROP = (1300, 560, 4300, 4096)   # zona con tierra
SCALE = 0.5
radar = textures(os.path.join(CLIENT, "SysTextures", "L2_RadarMap.utx"))
names = sorted(radar, key=lambda n: int("".join(c for c in n if c.isdigit())))
world = Image.new("RGB", (5 * 1024, 4 * 1024))
for k, n in enumerate(names):
    world.paste(radar[n].convert("RGB"), ((k % 5) * 1024, (k // 5) * 1024))
world = world.crop(CROP)
world = world.resize((int(world.width * SCALE), int(world.height * SCALE)), Image.LANCZOS)
world.save(os.path.join(WORLD_OUT, "world_map.jpg"), quality=88)
meta = {"crop": CROP[:2], "scale": SCALE, "px_per_tile": 256, "offset": [9.5, 7.5], "size": [world.width, world.height]}

# ------------------------------------------------------------ terreno por zona
# capas: [máscara del tile, textura (paquete, nombre)] en el orden en que el shader las mezcla
ZONES = {
    "talking_island": {
        "tile": "17_25", "sea": True, "base": ("T_New_Speaking", "respgrass02"),
        "layers": [
            ("17_25_G", ("T_New_Speaking", "respgrass01")),
            ("17_25_G1", ("T_New_Speaking", "7thgrass01")),
            ("17_25_G2", ("T_New_Speaking", "respgrass08")),
            ("17_25_S", ("T_New_Speaking", "respgrass10")),
            ("17_25_S2", ("T_New_Speaking", "respgrass09")),
            ("17_25_S3", ("T_New_Speaking", "respgrass03")),
            ("17_25_R", ("Terrain2", "SC_RiverBed")),
            ("17_25_C", ("T_New_Speaking", "spdstoneside")),
            ("17_25_WR", ("T_New_Speaking", "respTR")),
        ],
        # Aldea de la Isla Parlante (-84176, 243120) dentro del tile 17_25
        "world": [-84176, 243120],
    },
    "ruins_of_agony": {
        "tile": "18_21", "sea": False, "base": ("Terrain2", "AW-Cr_Earth"),
        "layers": [
            ("18_21_G1_C", ("Terrain2", "MossyGrit")),
            ("18_21_G2", ("Terrain2", "Clover2")),
            ("18_21_G_C", ("Terrain2", "AW-GreenRocks1")),
            ("18_21_S1_C", ("Terrain2", "SC-SlateRockGrass")),
            ("18_21_S2", ("Terrain2", "river_basin5")),
            ("18_21_S3", ("Terrain2", "RockWall2")),
            ("18_21_ST", ("Terrain2", "SC-SlateRock")),
            ("18_21_S_C", ("Terrain2", "SC-SlateRock2")),
            ("18_21_r", ("Terrain2", "SC_RiverBed")),
        ],
        "world": [-41248, 122848],
    },
}

pkgs = {}


def tex(pkg, name):
    if pkg not in pkgs:
        pkgs[pkg] = textures(os.path.join(CLIENT, "Textures", pkg + ".utx"))
    return pkgs[pkg][name]


meta["zones"] = {}
for zid, z in ZONES.items():
    masks = textures(os.path.join(CLIENT, "Textures", "T_%s.utx" % z["tile"]))
    chans = []
    for mname, _ in z["layers"]:
        m = masks[mname].convert("L")
        if m.size != (1024, 1024):
            m = m.resize((1024, 1024), Image.BILINEAR)
        chans.append(m)
    # máscara de tierra: los huecos sin capa son pasto base, solo las zonas grandes vacías son mar
    land = chans[0]
    for m in chans[1:]:
        land = ImageChops.lighter(land, m)
    land = land.point(lambda v: 255 if v > 20 else 0).filter(ImageFilter.GaussianBlur(10))
    land = land.point(lambda v: 255 if v > 40 else int(v * 6)).filter(ImageFilter.GaussianBlur(2))
    while len(chans) < 9:
        chans.append(Image.new("L", (1024, 1024), 0))
    chans = chans[:9] + [land]
    while len(chans) % 4:
        chans.append(Image.new("L", (1024, 1024), 0))
    mask_files = []
    for i in range(0, len(chans), 4):
        img = Image.merge("RGBA", chans[i:i + 4])
        fn = "%s_m%d.png" % (zid, i // 4 + 1)
        img.save(os.path.join(TERRAIN_OUT, fn), optimize=True)
        mask_files.append(fn)
    layer_names = []
    for pkg, name in [z["base"]] + [l[1] for l in z["layers"]]:
        fn = "%s.png" % name
        if not os.path.exists(os.path.join(TERRAIN_OUT, fn)):
            tex(pkg, name).convert("RGB").save(os.path.join(TERRAIN_OUT, fn))
        layer_names.append(name)
    tx, ty = [int(v) for v in z["tile"].split("_")]
    wx, wy = z["world"]
    local = [(wx - (tx - 20) * 32768) / 32.0, (wy - (ty - 18) * 32768) / 32.0]
    meta["zones"][zid] = {"masks": mask_files, "base": layer_names[0], "layers": layer_names[1:],
                          "sea": z["sea"], "start": local,
                          "map": [((wx / 32768 + 9.5) * 256 - CROP[0]) * SCALE, ((wy / 32768 + 7.5) * 256 - CROP[1]) * SCALE]}
    print(zid, "start", local)

with open(os.path.join(REPO, "data", "gen", "world.json"), "w") as f:
    json.dump(meta, f, indent=1)
print("listo", meta["size"])
