#!/usr/bin/env python3
"""Genera atlas de sprites (8 direcciones) desde los modelos 3D reales del cliente de L2.

Uso: python3 tools/build_sprites.py <carpeta del cliente> <repo> [solo_estos...]
Salida: assets/sprites/<clave>.webp y data/gen/sprites.json
"""
import json, math, os, pickle, re, struct, sys, time
import numpy as np
from PIL import Image

sys.path.insert(0, os.path.dirname(__file__))
from l2dec import decode
from upkg import Package, texture_image
import l2mesh, l2render

CLIENT, REPO = sys.argv[1], sys.argv[2]
ONLY = set(sys.argv[3:])
OUT = os.path.join(REPO, "assets", "sprites")
os.makedirs(OUT, exist_ok=True)
CACHE = "/tmp/l2pkgcache"
os.makedirs(CACHE, exist_ok=True)

PX_PER_UNIT = 1.7     # píxeles del sprite por unidad de L2
ELEV = 42.0           # inclinación de la cámara
DIRS = 8

_pkgs = {}


def pkg(path):
    if path in _pkgs:
        return _pkgs[path]
    cp = os.path.join(CACHE, os.path.basename(path) + ".pkl")
    if os.path.exists(cp):
        p = pickle.load(open(cp, "rb"))
    else:
        p = Package(decode(path))
        pickle.dump(p, open(cp, "wb"))
    p.index = {p.exports[i]["name"].lower(): i for i in range(len(p.exports))}
    _pkgs[path] = p
    return p


# ---------------------------------------------------------------- texturas
_tex_index = None


def tex_index():
    global _tex_index
    if _tex_index is not None:
        return _tex_index
    cp = os.path.join(CACHE, "tex_index.json")
    if os.path.exists(cp):
        _tex_index = json.load(open(cp))
        return _tex_index
    idx = {}
    sysd = os.path.join(CLIENT, "SysTextures")
    for f in sorted(os.listdir(sysd)):
        if not f.endswith(".utx") or not re.match(r"(Lineage|MFighter|FFighter|LineageWeapons)", f):
            continue
        p = pkg(os.path.join(sysd, f))
        for i, e in enumerate(p.exports):
            if p.classname(e) == "Texture":
                idx.setdefault(p.exports[i]["name"].lower(), os.path.join(sysd, f))
    json.dump(idx, open(cp, "w"))
    _tex_index = idx
    return idx


def load_tex(name):
    """Busca una textura por nombre (prueba también sufijos _ori/_sp)."""
    idx = tex_index()
    n = name.lower().split(".")[-1]
    for cand in [n, n + "_ori", n + "_sp", n.replace("_ori", ""), n.replace("_sp", "")]:
        if cand in idx:
            p = pkg(idx[cand])
            img, _ = texture_image(p, p.index[cand])
            if img is not None:
                return np.asarray(img.convert("RGBA"), np.float32) / 255.0
    return None


GRAY = np.full((4, 4, 4), 0.6, np.float32)


# ---------------------------------------------------------------- Npcgrp: malla y textura de cada NPC
def npcgrp():
    d = decode(os.path.join(CLIENT, "system", "Npcgrp.dat"))
    return d


def read_str(d, p):
    n = struct.unpack_from("<I", d, p)[0]
    s = d[p + 4:p + 4 + n].decode("utf-16le", "replace").rstrip("\x00")
    return s, p + 4 + n


def npc_look(d, npc_id):
    pat = struct.pack("<I", npc_id)
    start = 4
    while True:
        k = d.find(pat, start)
        if k < 0:
            return None
        try:
            cls, p = read_str(d, k + 4)
            if cls.startswith("Lineage") and "." in cls:
                mesh, p = read_str(d, p)
                n = struct.unpack_from("<I", d, p)[0]
                p += 4
                texs = []
                for _ in range(min(n, 8)):
                    t, p = read_str(d, p)
                    texs.append(t)
                return {"mesh": mesh, "tex": texs}
        except Exception:
            pass
        start = k + 1


# ---------------------------------------------------------------- render de un modelo
class Part:
    def __init__(self, p, mesh_name, tex_names=None, attach_bone=None, opaque=False):
        self.mesh = l2mesh.SkelMesh(p, p.index[mesh_name.lower()])
        self.names = p.names
        self.geo = self.mesh.geometry(0)
        mats = self.mesh.textures
        default = [p.objname(t) for t in mats]
        self.tex = []
        names = tex_names if tex_names else default
        for i in range(max(len(names), 1)):
            t = load_tex(names[i]) if i < len(names) and names[i] else None
            if t is None and i < len(default):
                t = load_tex(default[i])
            if t is not None and opaque:
                t = t.copy()
                t[..., 3] = 1.0      # el alfa de las texturas _sp es brillo, no transparencia
            self.tex.append(t if t is not None else GRAY)
        self.attach_bone = attach_bone
        self.skel = l2render.Skeleton(self.mesh, p.names)


def anim_of(p, mesh):
    return l2mesh.MeshAnim(p, mesh.anim_ref - 1) if mesh.anim_ref > 0 else None


def find_seq(anim, wanted):
    names = [s["name"].lower() for s in anim.seqs]
    for w in wanted:
        for i, n in enumerate(names):
            if n == w.lower():
                return i
    for w in wanted:
        for i, n in enumerate(names):
            if n.startswith(w.lower()):
                return i
    return None


def pose_parts(main, parts, anim, seq, frame):
    """Vértices en mundo de todas las partes para un fotograma."""
    coords = main.skel.pose(anim, seq, frame) if anim is not None and seq is not None else main.skel.ref
    # quitar el desplazamiento horizontal de la raíz (el juego mueve al personaje, no la animación)
    delta = coords[0][0] - main.skel.ref[0][0]
    delta[2] = 0.0
    coords = [(o - delta, a) for o, a in coords]
    out = []
    for part in parts:
        pos, uv, b, w, tri, mats = part.geo
        if part.attach_bone is not None:
            # arma: se pega al hueso de la mano del cuerpo
            bi = main.skel.names.index(part.attach_bone) if part.attach_bone in main.skel.names else None
            v = part.skel.skin(part.skel.ref, pos, b, w)
            if bi is not None:
                o, a = coords[bi]
                v = o + v @ a
        elif part is main:
            v = main.skel.skin(coords, pos, b, w)
        else:
            # pieza de armadura: mismo esqueleto que el cuerpo (por nombre de hueso)
            v = part.skel.skin(_remap(part, main, coords), pos, b, w)
        out.append((v, uv, tri, mats, part.tex))
    return out


def _remap(part, main, coords):
    # mismo esqueleto (mismos padres): usar los huesos por índice (algunas mallas traen nombres erróneos)
    if len(part.skel.bones) == len(main.skel.bones) and all(
            a["parent"] == b["parent"] for a, b in zip(part.skel.bones, main.skel.bones)):
        return coords
    res = []
    for i, n in enumerate(part.skel.names):
        if n in main.skel.names:
            res.append(coords[main.skel.names.index(n)])
        else:
            res.append(part.skel.ref[i])
    return res


def project_bounds(verts, yaw):
    """Extensión proyectada (percentil 1-99 para ignorar vértices sueltos)."""
    cy, sy = math.cos(math.radians(yaw)), math.sin(math.radians(yaw))
    R = np.array([[cy, -sy, 0], [sy, cy, 0], [0, 0, 1]])
    v = verts @ R.T
    e = math.radians(ELEV)
    sx = v[:, 1]
    syy = -(v[:, 2] * math.cos(e) - v[:, 0] * math.sin(e))
    a, b = np.percentile(sx, [1, 99])
    c, d = np.percentile(syy, [1, 99])
    return a, b, c, d


def render_frame(posed, cell, scale, center, yaw):
    """Renderiza todas las partes compartiendo z-buffer."""
    ss = 2
    S = cell * ss
    zbuf = np.full((S, S), -1e9)
    col = np.zeros((S, S, 4), np.float32)
    for v, uv, tri, mats, texs in posed:
        for mi in np.unique(mats) if len(mats) else []:
            t = tri[mats == mi]
            tex = texs[mi] if mi < len(texs) else texs[0]
            l2render.raster_into(v, uv, t, tex, zbuf, col, S, yaw, ELEV, scale * ss, center, ss)
    img = Image.fromarray((col * 255).clip(0, 255).astype(np.uint8), "RGBA")
    return img.resize((cell, cell), Image.LANCZOS)


def bake(key, main, parts, anim, plan, cell_override=None):
    """plan: lista de (nombre, [secuencias candidatas], n_fotogramas, fps, loop)."""
    seqs = []
    for name, cands, n, fps, loop in plan:
        s = find_seq(anim, cands) if anim else None
        if s is None:
            continue
        seqs.append((name, s, n, fps, loop))
    # tamaño de celda según la extensión del modelo en todas las poses de muestra
    xs, ys = [], []
    for name, s, n, fps, loop in seqs:
        total = max(anim.seqs[s]["frames"] - 1, 1)
        for k in range(n):
            fr = total * k / max(n - (0 if loop else 1), 1)
            posed = pose_parts(main, parts, anim, s, fr)
            allv = np.concatenate([p[0] for p in posed])
            for d in range(DIRS):
                b = project_bounds(allv, 90 - d * 45)
                xs += [b[0], b[1]]
                ys += [b[2], b[3]]
    xs = np.percentile(xs, [3, 97])
    ys = np.percentile(ys, [3, 97])
    ext = max(max(xs) - min(xs), max(ys) - min(ys), 1.0)
    # centro: el origen (pies) proyectado queda en el ancla
    cx, cy = 0.0, 0.0
    half = max(abs(xs[0]), abs(xs[1]), abs(ys[0]), abs(ys[1])) * 1.08 + 2
    cell = cell_override or int(min(256, max(48, math.ceil(2 * half * PX_PER_UNIT / 8) * 8)))
    scale = cell / (2 * half)
    rows = sum(n for _, _, n, _, _ in seqs)
    atlas = Image.new("RGBA", (cell * DIRS, cell * rows), (0, 0, 0, 0))
    meta = {"cell": cell, "anchor": [cell / 2, cell / 2], "px_per_unit": scale, "anims": {}}
    row = 0
    for name, s, n, fps, loop in seqs:
        total = max(anim.seqs[s]["frames"] - 1, 1)
        meta["anims"][name] = {"row": row, "n": n, "fps": fps, "loop": loop}
        for k in range(n):
            fr = total * k / max(n - (0 if loop else 1), 1)
            posed = pose_parts(main, parts, anim, s, fr)
            for d in range(DIRS):
                img = render_frame(posed, cell, scale, (cx, cy), 90 - d * 45)
                atlas.alpha_composite(img, (d * cell, row * cell))
            row += 1
    atlas.save(os.path.join(OUT, key + ".webp"), lossless=True, quality=90)
    return meta


MON_PLAN = [
    ("wait", ["wait", "atkwait"], 4, 5, True),
    ("run", ["run", "walk"], 6, 10, True),
    ("atk", ["atk01", "atk"], 6, 10, False),
    ("death", ["death"], 6, 9, False),
]


def bake_monster(key, npc_id, grp):
    look = npc_look(grp, npc_id)
    if not look:
        print("sin datos de aspecto", key, npc_id)
        return None
    pkg_name, mesh_name = look["mesh"].split(".", 1)
    path = os.path.join(CLIENT, "Animations", pkg_name + ".ukx")
    if not os.path.exists(path):
        print("sin paquete", path)
        return None
    p = pkg(path)
    if mesh_name.lower() not in p.index:
        print("sin malla", mesh_name)
        return None
    main = Part(p, mesh_name, look["tex"])
    anim = anim_of(p, main.mesh)
    meta = bake(key, main, [main], anim, MON_PLAN)
    meta["mesh"] = look["mesh"]
    return meta


def main():
    zones = json.load(open(os.path.join(REPO, "data", "zones.json")))
    sprites_path = os.path.join(REPO, "data", "gen", "sprites.json")
    meta_all = json.load(open(sprites_path)) if os.path.exists(sprites_path) else {}
    grp = npcgrp()
    ids = set()
    for z in zones.values():
        for w in z["waves"]:
            ids.update(int(i) for i in w["npcs"])
        for k in ("miniboss", "boss"):
            if k in z:
                ids.add(int(z[k]["npc"]))
    for nid in sorted(ids):
        key = "npc_%d" % nid
        if ONLY and key not in ONLY:
            continue
        t = time.time()
        try:
            m = bake_monster(key, nid, grp)
        except Exception as ex:
            print("error en", key, ex, flush=True)
            m = None
        if m:
            meta_all[key] = m
            print(key, m["mesh"], "celda", m["cell"], "%.1fs" % (time.time() - t), flush=True)
        json.dump(meta_all, open(sprites_path, "w"), indent=1)




# ---------------------------------------------------------------- Human Fighter (jugador)
# aspecto -> (tNN del set, malla del torso) ; piernas/guantes/botas del mismo set si existen
PLAYER_LOOKS = {
    "ng_light": "01",   # Squire's Shirt (inicial)
    "ng_heavy": "34",   # Bronze Breastplate
    "d_light": "13",    # Reinforced Leather Shirt
    "d_heavy": "43",    # Brigandine
}
# grupo de armas -> (sufijo de animación, malla del arma, hueso)
PLAYER_GROUPS = {
    "1hs": ("1HS", "long_sword_m00_wp", "weapon_r_bone"),
    "2hs": ("2HS", "claymore_m00_wp", "weapon_r_bone"),
    "pole": ("Pole", "glaive_m00_wp", "weapon_r_bone"),
    "bow": ("Bow", "bow_m00_wp", "weapon_l_bone"),
    "hand": ("Hand", None, None),
}


def armor_part(tnn, letter):
    """Malla y textura del Human Fighter para una pieza (u/l/g/b) del set tNN."""
    idx = tex_index()
    rx = re.compile(r"mfighter_m(\d+)_t%s_%s(_sp|_ori)?$" % (tnn, letter))
    for name in sorted(idx):
        m = rx.match(name)
        if m:
            return "MFighter_m%s_%s" % (m.group(1), letter), name
    return None


def bake_player(key, look, group):
    fp = pkg(os.path.join(CLIENT, "Animations", "Fighter.ukx"))
    tnn = PLAYER_LOOKS[look]
    parts_def = []
    for letter in "ulgb":
        pr = armor_part(tnn, letter) or armor_part("01", letter)
        parts_def.append(pr)
    main = Part(fp, parts_def[0][0], [parts_def[0][1]], opaque=True)
    parts = [main]
    for mesh, tex in parts_def[1:]:
        parts.append(Part(fp, mesh, [tex], opaque=True))
    parts.append(Part(fp, "MFighter_m000_f", ["MFighter_m000_t01_f"], opaque=True))
    parts.append(Part(fp, "MFighter_m000_m00_ah", ["MFighter_m000_t00_m00_ah"]))
    suffix, wmesh, wbone = PLAYER_GROUPS[group]
    if wmesh:
        wp = pkg(os.path.join(CLIENT, "Animations", "LineageWeapons.ukx"))
        wtex = wmesh.replace("_m00_wp", "_t00_wp")
        parts.append(Part(wp, wmesh, [wtex], attach_bone=wbone))
    anim = l2mesh.MeshAnim(fp, fp.index["mfighter_anim"])
    plan = [
        ("wait", ["Wait_%s_MFighter" % suffix], 4, 5, True),
        ("run", ["Run_%s_MFighter" % suffix], 6, 11, True),
        ("atk", ["Atk01_%s_MFighter" % suffix], 6, 12, False),
        ("skill", ["SpAtk01_%s_MFighter" % suffix, "Atk02_%s_MFighter" % suffix], 6, 12, False),
        ("death", ["Death_MFighter"], 6, 9, False),
    ]
    return bake(key, main, parts, anim, plan)


def main_player():
    sprites_path = os.path.join(REPO, "data", "gen", "sprites_player.json")
    meta_all = json.load(open(sprites_path)) if os.path.exists(sprites_path) else {}
    for look in PLAYER_LOOKS:
        for group in PLAYER_GROUPS:
            key = "hf_%s_%s" % (look, group)
            if ONLY and key not in ONLY:
                continue
            t = time.time()
            meta_all = json.load(open(sprites_path)) if os.path.exists(sprites_path) else {}
            meta_all[key] = bake_player(key, look, group)
            json.dump(meta_all, open(sprites_path, "w"), indent=1)
            print(key, "celda", meta_all[key]["cell"], "%.1fs" % (time.time() - t), flush=True)


if __name__ == "__main__":
    if os.environ.get("PLAYER"):
        main_player()
    else:
        main()
