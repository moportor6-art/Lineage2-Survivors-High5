"""Lector de mallas esqueléticas (SkeletalMesh) y animaciones (MeshAnimation) de Lineage II
(Unreal Engine 2, versión de paquete 123 / licencia 37).

Escrito a partir de la documentación del formato que hay en el código fuente de UE Viewer
(gildor2/UEViewer, UnMesh2.cpp / UnAnim2.cpp), solo como referencia de lectura.
"""
import struct
import numpy as np
from upkg import R

LIC = 37


def tarray(r, fn):
    n = r.ci()
    return [fn(r) for _ in range(n)]


def vec(r):
    return struct.unpack_from("<3f", r.d, r.advance(12)) if hasattr(r, "advance") else _vec(r)


def _vec(r):
    v = struct.unpack_from("<3f", r.d, r.p)
    r.p += 12
    return v


def _quat(r):
    v = struct.unpack_from("<4f", r.d, r.p)
    r.p += 16
    return v


def lazy(r, fn):
    r.i32()  # posición de salto
    return tarray(r, fn)


def raw_array(r, size):
    """TArray de elementos de tamaño fijo, devuelto como bytes."""
    n = r.ci()
    b = r.d[r.p:r.p + n * size]
    r.p += n * size
    return n, b


class SkelMesh:
    def __init__(self, pkg, idx):
        e = pkg.exports[idx]
        self.name = e["name"]
        r = R(pkg.data, e["off"])
        self.end = e["off"] + e["size"]
        pkg.props(r)
        # UPrimitive
        _vec(r); _vec(r); r.u8()              # BoundingBox
        _vec(r); r.f32()                      # BoundingSphere
        # ULodMesh
        self.version = r.i32()
        r.i32()                               # VertexCount
        raw_array(r, 4)                       # Verts (FMeshVert)
        if self.version <= 1:
            raw_array(r, 0)
        self.textures = tarray(r, lambda r: r.ci())
        self.scale = _vec(r)
        self.origin = _vec(r)
        self.rot = (r.i32(), r.i32(), r.i32())
        if self.version <= 1:
            raw_array(r, 2)
        raw_array(r, 2)                       # FaceLevel
        raw_array(r, 8)                       # Faces
        raw_array(r, 2)                       # CollapseWedgeThus
        raw_array(r, 10)                      # Wedges (iVertex + UV float)
        self.materials = tarray(r, lambda r: (r.u32(), r.i32()))
        r.f32()                               # MeshScaleMax
        r.f32(); r.f32(); r.i32(); r.f32(); r.f32()  # LODHysteresis, Strength, MinVerts, Morph, ZDisplace
        if self.version >= 3:
            r.u32(); r.ci()                   # HasImpostor, SpriteMaterial
            _vec(r); r.i32(); r.i32(); r.i32(); _vec(r); r.u32()  # ImpLocation, ImpRotation, ImpScale, ImpColor
            r.i32(); r.i32(); r.i32()         # ImpSpaceMode, DrawMode, LightMode
        if self.version >= 4:
            r.f32()                           # SkinTesselationFactor
        if self.version >= 5:
            r.i32()
            if self.version >= 6:
                r.p += 1
        # USkeletalMesh
        tarray(r, _vec)                       # Points2
        self.bones = tarray(r, self._bone)
        self.anim_ref = r.ci()
        r.i32()                               # SkeletalDepth
        tarray(r, lambda r: (raw_array(r, 2), r.i32()))  # WeightIndices
        raw_array(r, 4)                       # BoneInfluences
        self.attach_aliases = tarray(r, lambda r: r.ci())
        self.attach_bones = tarray(r, lambda r: r.ci())
        n, b = raw_array(r, 48)
        self.attach_coords = np.frombuffer(b, "<f4").reshape(-1, 4, 3) if n else np.zeros((0, 4, 3), "<f4")
        self.lods = tarray(r, self._lod)

    def _bone(self, r):
        name = r.ci()
        flags = r.u32()
        q = _quat(r)
        p = _vec(r)
        r.f32(); _vec(r)                      # Length, Size
        nchild = r.i32()
        parent = r.i32()
        return {"name": name, "q": q, "p": p, "parent": parent}

    def _section(self, r):
        vals = struct.unpack_from("<9H", r.d, r.p)
        r.p += 18
        bmap = tarray(r, lambda r: r.i32())
        return {"mat": vals[0], "bone": vals[5], "first": vals[7], "num": vals[8], "bmap": bmap}

    def _lod(self, r):
        lod = {}
        raw_array(r, 4)                       # SkinningData
        raw_array(r, 16)                      # SkinPoints (FVector + FMeshNorm)
        r.i32()                               # NumSoftWedges
        lod["soft"] = tarray(r, self._section)
        lod["rigid"] = tarray(r, self._section)
        n, b = raw_array(r, 2); r.i32()
        lod["soft_idx"] = np.frombuffer(b, dtype="<u2")
        n, b = raw_array(r, 2); r.i32()
        lod["rigid_idx"] = np.frombuffer(b, dtype="<u2")
        r.i32(); r.i32(); r.i32()             # VertexStream: Revision, f18, f1C
        n, b = raw_array(r, 32)               # FAnimMeshVertex: Pos, Norm, UV
        lod["rigid_verts"] = np.frombuffer(b, dtype="<f4").reshape(-1, 8) if n else np.zeros((0, 8), "<f4")
        r.i32(); raw_array(r, 8)              # VertInfluences (lazy)
        r.i32(); raw_array(r, 10)             # Wedges (lazy)
        r.i32(); raw_array(r, 8)              # Faces (lazy)
        r.i32(); raw_array(r, 12)             # Points (lazy)
        r.f32(); r.f32(); r.i32(); r.i32(); r.i32(); r.i32()
        r.i32()                               # UseNewWedges
        n, b = raw_array(r, 52)               # FLineageWedge: Point, Normal, UV, Bones[4], Weights[4]
        lod["lw"] = b
        lod["lw_n"] = n
        return lod

    def geometry(self, lod_index=0):
        """Devuelve (posiciones Nx3, uvs Nx2, huesos Nx4, pesos Nx4, triángulos Mx3, material por triángulo)."""
        lod = self.lods[lod_index]
        n = lod["lw_n"] + len(lod["rigid_verts"])
        mx = 0
        for key in ("soft_idx", "rigid_idx"):
            if len(lod[key]):
                mx = max(mx, int(lod[key].max()) + 1)
        n = max(n, mx)
        pos = np.zeros((n, 3), np.float32)
        uv = np.zeros((n, 2), np.float32)
        bones = np.zeros((n, 4), np.int32)
        weights = np.zeros((n, 4), np.float32)
        section_of = [None] * n
        tris, mats = [], []
        for sec in lod["soft"]:
            idx = lod["soft_idx"][sec["first"] * 3:(sec["first"] + sec["num"]) * 3].reshape(-1, 3)
            tris.append(idx)
            mats += [sec["mat"]] * len(idx)
            for w in np.unique(idx):
                section_of[w] = sec
        for sec in lod["rigid"]:
            idx = lod["rigid_idx"][sec["first"] * 3:(sec["first"] + sec["num"]) * 3].reshape(-1, 3)
            tris.append(idx)
            mats += [sec["mat"]] * len(idx)
            for w in np.unique(idx):
                section_of[w] = sec
        if lod["lw_n"]:
            dt = np.dtype([("p", "<f4", 3), ("n", "<f4", 3), ("uv", "<f4", 2), ("b", "u1", 4), ("w", "<f4", 4)])
            lw = np.frombuffer(lod["lw"], dtype=dt)
            pos[:len(lw)] = lw["p"]
            uv[:len(lw)] = lw["uv"]
            lw = lw[:n]
            for i in range(len(lw)):
                sec = section_of[i]
                bm = sec["bmap"] if sec else []
                for j in range(4):
                    b = int(lw["b"][i][j])
                    if b != 255 and b < len(bm):
                        bones[i, j] = bm[b]
                        weights[i, j] = lw["w"][i][j]
        rv = lod["rigid_verts"]
        if len(rv):
            o = lod["lw_n"]
            k = min(len(rv), n - o)
            pos[o:o + k] = rv[:k, 0:3]
            uv[o:o + k] = rv[:k, 6:8]
            for i in range(k):
                sec = section_of[o + i]
                bones[o + i, 0] = sec["bone"] if sec else 0
                weights[o + i, 0] = 1.0
        tri = np.concatenate(tris).astype(np.int32) if tris else np.zeros((0, 3), np.int32)
        return pos, uv, bones, weights, tri, np.array(mats, np.int32)


class MeshAnim:
    def __init__(self, pkg, idx):
        e = pkg.exports[idx]
        self.name = e["name"]
        r = R(pkg.data, e["off"])
        pkg.props(r)
        r.i32()                               # Version
        self.bones = tarray(r, lambda r: (pkg.names[r.ci()], r.u32(), r.i32()))
        # TRoughArray de MotionChunk (L2)
        r.i32()
        n = r.ci()
        self.moves = []
        for _ in range(n):
            r.i32()
            self.moves.append(self._chunk(r))
        self.seqs = tarray(r, lambda r: self._seq(r, pkg))

    def _track(self, r):
        r.u32()
        n, b = raw_array(r, 16)
        q = np.frombuffer(b, "<f4").reshape(-1, 4)
        n, b = raw_array(r, 12)
        p = np.frombuffer(b, "<f4").reshape(-1, 3)
        n, b = raw_array(r, 4)
        t = np.frombuffer(b, "<f4")
        return (q, p, t)

    def _chunk(self, r):
        _vec(r)
        track_time = r.f32()
        r.i32(); r.u32()
        tarray(r, lambda r: r.i32())          # BoneIndices
        tracks = tarray(r, self._track)
        self._track(r)                        # RootTrack
        return {"time": track_time, "tracks": tracks}

    def _seq(self, r, pkg):
        r.f32()                               # f28
        name = pkg.names[r.ci()]
        tarray(r, lambda r: r.ci())           # Groups
        start = r.i32()
        nframes = r.i32()
        tarray(r, lambda r: (r.f32(), r.ci(), r.ci()))  # Notifys
        rate = r.f32()
        r.i32(); r.i32(); r.i32(); r.ci(); r.i32(); r.i32()
        # FLineageUnk4 (licencia >= 0x1B)
        r.u8()
        tarray(r, lambda r: (r.i32(), r.i32()))
        tarray(r, lambda r: (r.i32(), tarray(r, lambda r: (r.i32(), r.i32()))))
        r.i32(); r.i32()
        tarray(r, lambda r: (r.i32(), r.i32()))
        return {"name": name, "frames": nframes, "rate": rate}
