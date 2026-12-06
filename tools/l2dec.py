# Descifra archivos Lineage2Ver413 (.dat) y Ver111/121 (paquetes Unreal).
import sys, zlib
N413 = int("97df398472ddf737ef0a0cd17e8d172f0fef1661a38a8ae1d6e829bc1c6e4c3cfc19292dda9ef90175e46e7394a18850b6417d03be6eea274d3ed1dde5b5d7bde72cc0a0b71d03608655633881793a02c9a67d9ef2b45eb7c08d4be329083ce450e68f7867b6749314d40511d09bc5744551baa86a89dc38123dc1668fd72d83",16)
E413 = 0x35
def header(raw): return raw[:28].decode("utf-16le")
def dec413(raw):
    body = raw[28:-20]
    out = bytearray()
    for i in range(0, len(body), 128):
        m = pow(int.from_bytes(body[i:i+128],"big"), E413, N413).to_bytes(128,"big")
        size = int.from_bytes(m[:4],"big")
        pad = (-size) & 3
        out += m[128-size-pad:128-pad]
    usize = int.from_bytes(out[:4],"little")
    data = zlib.decompress(bytes(out[4:]))
    assert len(data)==usize, (len(data),usize)
    return data
def dec_xor(raw, ver, name=""):
    body = raw[28:]
    if ver == 111: key = 0xAC
    elif ver == 121:
        # la llave sale del nombre del archivo en minúsculas
        s = 0
        for ch in name.lower(): s += ord(ch)
        k = s & 0xff
        key = k | (k<<8) | (k<<16) | (k<<24)
        key = k
    else: raise ValueError(ver)
    return bytes(b ^ key for b in body)
def decode(path):
    raw = open(path,"rb").read()
    h = header(raw)
    if not h.startswith("Lineage2Ver"): return raw
    ver = int(h[11:])
    if ver == 413: return dec413(raw)
    import os
    return dec_xor(raw, ver, os.path.basename(path))
if __name__=="__main__":
    d = decode(sys.argv[1]); open(sys.argv[2],"wb").write(d); print(len(d), d[:16].hex())
