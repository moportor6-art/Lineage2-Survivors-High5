"""Renderizador por software (numpy) de mallas esqueléticas de L2 a sprites 2D.

Pose con el esqueleto de la animación, vista 3/4 desde arriba, 8 direcciones,
luz direccional sencilla y textura real del cliente.
"""
import math
import numpy as np
from PIL import Image


# ---------------------------------------------------------------- matemáticas (convención de UE Viewer)

def quat_to_axis(q):
    x, y, z, w = q
    x2, y2, z2 = x * 2, y * 2, z * 2
    xx, xy, xz = x * x2, x * y2, x * z2
    yy, yz, zz = y * y2, y * z2, z * z2
    wx, wy, wz = w * x2, w * y2, w * z2
    return np.array([
        [1 - (yy + zz), xy - wz, xz + wy],
        [xy + wz, 1 - (xx + zz), yz - wx],
        [xz - wy, yz + wx, 1 - (xx + yy)],
    ], np.float64)


def rotator_to_axis(pitch, yaw, roll):
    p, y, r = [a * math.pi / 32768.0 for a in (pitch, yaw, roll)]
    sp, cp, sy, cy, sr, cr = math.sin(p), math.cos(p), math.sin(y), math.cos(y), math.sin(r), math.cos(r)
    forward = np.array([cp * cy, cp * sy, -sp])
    right = np.array([-sr * sp * cy + cr * sy, -sr * sp * sy - cr * cy, -sr * cp])
    up = np.array([cr * sp * cy + sr * sy, cr * sp * sy - sr * cy, cr * cp])
    ax = np.array([forward, -right, up])
    ax[0][2] *= -1
    ax[1][2] *= -1
    ax[2][0] *= -1
    ax[2][1] *= -1
    return ax


def slerp(q1, q2, t):
    q1 = np.asarray(q1, np.float64)
    q2 = np.asarray(q2, np.float64)
    d = float(np.dot(q1, q2))
    if d < 0:
        q2 = -q2
        d = -d
    if d > 0.9995:
        q = q1 + (q2 - q1) * t
        return q / np.linalg.norm(q)
    th = math.acos(d)
    return (math.sin((1 - t) * th) * q1 + math.sin(t * th) * q2) / math.sin(th)


# ---------------------------------------------------------------- esqueleto

class Skeleton:
    def __init__(self, mesh, names):
        self.bones = mesh.bones
        self.names = [names[b["name"]].lower() for b in mesh.bones]
        ax = rotator_to_axis(*mesh.rot)
        ax = ax * np.array(mesh.scale)[:, None]
        self.base_axis = ax
        self.base_origin = -np.array(mesh.origin) @ ax
        self.ref = self.compose([b["p"] for b in self.bones], [b["q"] for b in self.bones])
        self.ref_inv = []
        for o, a in self.ref:
            ai = np.linalg.inv(a)
            self.ref_inv.append((o, ai))

    def compose(self, positions, quats):
        out = []
        for i, b in enumerate(self.bones):
            q = np.asarray(quats[i], np.float64)
            if i == 0:
                q = q * np.array([-1.0, -1.0, -1.0, 1.0])   # Unreal 2: la raíz va conjugada
            a = quat_to_axis(q)
            o = np.array(positions[i], np.float64)
            if i == 0:
                o = self.base_origin + o @ self.base_axis
                a = a @ self.base_axis
            else:
                po, pa = out[b["parent"]]
                o = po + o @ pa
                a = a @ pa
            out.append((o, a))
        return out

    def pose(self, anim, seq_index, frame):
        """Posiciones y rotaciones locales de cada hueso en un fotograma."""
        seq = anim.seqs[seq_index]
        move = anim.moves[seq_index]
        nframes = max(seq["frames"], 1)
        tscale = nframes / move["time"] if move["time"] > 0 else 1.0
        bmap = self._anim_map(anim)
        pos, quats = [], []
        for i, b in enumerate(self.bones):
            p, q = b["p"], b["q"]
            ai = bmap[i]
            if ai is not None and ai < len(move["tracks"]):
                kq, kp, kt = move["tracks"][ai]
                kt = kt * tscale
                if len(kq):
                    q = self._sample(kq, kt, frame, quat=True)
                if len(kp):
                    p = self._sample(kp, kt, frame, quat=False)
            pos.append(p)
            quats.append(q)
        return self.compose(pos, quats)

    def _anim_map(self, anim):
        """Hueso de la malla -> pista de la animación. Por nombre; con nombres duplicados
        (pasa en el cliente) se elige el de índice más cercano; sin nombre, el mismo índice."""
        key = id(anim)
        if getattr(self, "_map_key", None) == key:
            return self._map
        by = {}
        for j, (n, _, _) in enumerate(anim.bones):
            by.setdefault(n.lower(), []).append(j)
        used = set()
        res = []
        for i, n in enumerate(self.names):
            c = [j for j in by.get(n, []) if j not in used]
            if c:
                j = min(c, key=lambda j: abs(j - i))
            elif i < len(anim.bones) and i not in used:
                j = i
            else:
                j = None
            if j is not None:
                used.add(j)
            res.append(j)
        self._map_key, self._map = key, res
        return res

    @staticmethod
    def _sample(keys, times, frame, quat):
        if len(keys) == 1 or len(times) <= 1:
            return keys[0]
        j = int(np.searchsorted(times, frame, side="right")) - 1
        j = max(0, min(j, len(keys) - 1))
        k = min(j + 1, len(keys) - 1)
        if k == j or times[k] <= times[j]:
            return keys[j]
        t = (frame - times[j]) / (times[k] - times[j])
        t = min(max(t, 0.0), 1.0)
        if quat:
            return slerp(keys[j], keys[k], t)
        return keys[j] + (keys[k] - keys[j]) * t

    def skin(self, coords, pos, bones, weights):
        # vértice en espacio de malla -> espacio base -> local del hueso (ref) -> pose
        v = self.base_origin + pos.astype(np.float64) @ self.base_axis
        out = np.zeros_like(v)
        for j in range(4):
            w = weights[:, j]
            mask = w > 1e-6
            if not mask.any():
                continue
            for bi in np.unique(bones[mask, j]):
                sel = mask & (bones[:, j] == bi)
                ro, rai = self.ref_inv[bi]
                local = (v[sel] - ro) @ rai
                o, a = coords[bi]
                out[sel] += (o + local @ a) * w[sel][:, None]
        return out


# ---------------------------------------------------------------- rasterizado

def render(verts, uv, tris, tex, size=128, yaw=0.0, elev=40.0, scale=None, center=None, light=(0.4, -0.5, 0.8)):
    """Proyección ortográfica en 3/4. Devuelve imagen RGBA."""
    ss = 2
    S = size * ss
    cy, sy = math.cos(math.radians(yaw)), math.sin(math.radians(yaw))
    # giro del modelo alrededor de Z (dirección), luego inclinación de la cámara
    R = np.array([[cy, -sy, 0], [sy, cy, 0], [0, 0, 1]])
    v = verts @ R.T
    e = math.radians(elev)
    # pantalla: x = Y del mundo (derecha), y = hacia abajo, profundidad hacia la cámara
    sx = v[:, 1]
    sy_ = -(v[:, 2] * math.cos(e) - v[:, 0] * math.sin(e))
    depth = v[:, 2] * math.sin(e) + v[:, 0] * math.cos(e)
    if center is None:
        center = ((sx.min() + sx.max()) / 2, (sy_.min() + sy_.max()) / 2)
    if scale is None:
        ext = max(sx.max() - sx.min(), sy_.max() - sy_.min())
        scale = 0.9 * size / max(ext, 1e-3)
    px = (sx - center[0]) * scale * ss + S / 2
    py = (sy_ - center[1]) * scale * ss + S / 2
    zbuf = np.full((S, S), -1e9)
    col = np.zeros((S, S, 4), np.float32)
    tw, th = tex.shape[1], tex.shape[0]
    L = np.array(light, np.float64)
    L /= np.linalg.norm(L)
    for t in tris:
        a, b, c = t
        x0, y0, x1, y1, x2, y2 = px[a], py[a], px[b], py[b], px[c], py[c]
        minx = max(int(min(x0, x1, x2)), 0)
        maxx = min(int(max(x0, x1, x2)) + 1, S - 1)
        miny = max(int(min(y0, y1, y2)), 0)
        maxy = min(int(max(y0, y1, y2)) + 1, S - 1)
        if minx > maxx or miny > maxy:
            continue
        den = (y1 - y2) * (x0 - x2) + (x2 - x1) * (y0 - y2)
        if abs(den) < 1e-9:
            continue
        gx, gy = np.meshgrid(np.arange(minx, maxx + 1) + 0.5, np.arange(miny, maxy + 1) + 0.5)
        w0 = ((y1 - y2) * (gx - x2) + (x2 - x1) * (gy - y2)) / den
        w1 = ((y2 - y0) * (gx - x2) + (x0 - x2) * (gy - y2)) / den
        w2 = 1 - w0 - w1
        inside = (w0 >= -1e-4) & (w1 >= -1e-4) & (w2 >= -1e-4)
        if not inside.any():
            continue
        z = w0 * depth[a] + w1 * depth[b] + w2 * depth[c]
        zs = zbuf[miny:maxy + 1, minx:maxx + 1]
        m = inside & (z > zs)
        if not m.any():
            continue
        u = w0 * uv[a, 0] + w1 * uv[b, 0] + w2 * uv[c, 0]
        vv = w0 * uv[a, 1] + w1 * uv[b, 1] + w2 * uv[c, 1]
        tx = (np.mod(u, 1.0) * tw).astype(int).clip(0, tw - 1)
        ty = (np.mod(vv, 1.0) * th).astype(int).clip(0, th - 1)
        texel = tex[ty, tx]
        n = np.cross(verts[b] - verts[a], verts[c] - verts[a]) @ R.T
        nl = np.linalg.norm(n)
        shade = 0.55 + 0.45 * abs(float(n @ L) / nl) if nl > 0 else 0.8
        alpha_ok = texel[..., 3] > 0.35
        m = m & alpha_ok
        zs[m] = z[m]
        cs = col[miny:maxy + 1, minx:maxx + 1]
        cs[m, :3] = texel[m, :3] * shade
        cs[m, 3] = 1.0
    img = Image.fromarray((col * 255).clip(0, 255).astype(np.uint8), "RGBA")
    return img.resize((size, size), Image.LANCZOS), scale, center


def raster_into(verts, uv, tris, tex, zbuf, col, S, yaw, elev, scale, center, ss, light=(0.35, -0.45, 0.82)):
    """Rasteriza una malla en buffers compartidos (z-buffer común entre partes)."""
    cy, sy = math.cos(math.radians(yaw)), math.sin(math.radians(yaw))
    R = np.array([[cy, -sy, 0], [sy, cy, 0], [0, 0, 1]])
    v = verts @ R.T
    e = math.radians(elev)
    sx = v[:, 1]
    sy_ = -(v[:, 2] * math.cos(e) - v[:, 0] * math.sin(e))
    depth = v[:, 2] * math.sin(e) + v[:, 0] * math.cos(e)
    px = (sx - center[0]) * scale + S / 2
    py = (sy_ - center[1]) * scale + S / 2
    th, tw = tex.shape[0], tex.shape[1]
    L = np.array(light, np.float64)
    L /= np.linalg.norm(L)
    for t in tris:
        a, b, c = t
        x0, y0, x1, y1, x2, y2 = px[a], py[a], px[b], py[b], px[c], py[c]
        minx = max(int(min(x0, x1, x2)), 0)
        maxx = min(int(max(x0, x1, x2)) + 1, S - 1)
        miny = max(int(min(y0, y1, y2)), 0)
        maxy = min(int(max(y0, y1, y2)) + 1, S - 1)
        if minx > maxx or miny > maxy:
            continue
        den = (y1 - y2) * (x0 - x2) + (x2 - x1) * (y0 - y2)
        if abs(den) < 1e-9:
            continue
        gx, gy = np.meshgrid(np.arange(minx, maxx + 1) + 0.5, np.arange(miny, maxy + 1) + 0.5)
        w0 = ((y1 - y2) * (gx - x2) + (x2 - x1) * (gy - y2)) / den
        w1 = ((y2 - y0) * (gx - x2) + (x0 - x2) * (gy - y2)) / den
        w2 = 1 - w0 - w1
        inside = (w0 >= -1e-4) & (w1 >= -1e-4) & (w2 >= -1e-4)
        if not inside.any():
            continue
        z = w0 * depth[a] + w1 * depth[b] + w2 * depth[c]
        zs = zbuf[miny:maxy + 1, minx:maxx + 1]
        m = inside & (z > zs)
        if not m.any():
            continue
        u = w0 * uv[a, 0] + w1 * uv[b, 0] + w2 * uv[c, 0]
        vv = w0 * uv[a, 1] + w1 * uv[b, 1] + w2 * uv[c, 1]
        tx = (np.mod(u, 1.0) * tw).astype(int).clip(0, tw - 1)
        ty = (np.mod(vv, 1.0) * th).astype(int).clip(0, th - 1)
        texel = tex[ty, tx]
        n = np.cross(v[b] - v[a], v[c] - v[a])
        nl = np.linalg.norm(n)
        shade = 0.5 + 0.5 * abs(float(n @ L) / nl) if nl > 0 else 0.8
        m = m & (texel[..., 3] > 0.35)
        zs[m] = z[m]
        cs = col[miny:maxy + 1, minx:maxx + 1]
        cs[m, :3] = texel[m, :3] * shade
        cs[m, 3] = 1.0
