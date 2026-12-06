# Lector mínimo de paquetes Unreal Engine 2 (Lineage II) ya descifrados.
import struct, io

class R:
    def __init__(s, data, pos=0): s.d=data; s.p=pos
    def u8(s): v=s.d[s.p]; s.p+=1; return v
    def i16(s): v=struct.unpack_from("<h",s.d,s.p)[0]; s.p+=2; return v
    def u16(s): v=struct.unpack_from("<H",s.d,s.p)[0]; s.p+=2; return v
    def i32(s): v=struct.unpack_from("<i",s.d,s.p)[0]; s.p+=4; return v
    def u32(s): v=struct.unpack_from("<I",s.d,s.p)[0]; s.p+=4; return v
    def f32(s): v=struct.unpack_from("<f",s.d,s.p)[0]; s.p+=4; return v
    def raw(s,n): v=s.d[s.p:s.p+n]; s.p+=n; return v
    def ci(s):
        b0=s.u8(); neg=b0&0x80; v=b0&0x3f
        if b0&0x40:
            sh=6
            while True:
                b=s.u8(); v|=(b&0x7f)<<sh; sh+=7
                if not b&0x80: break
        return -v if neg else v
    def fstr(s):
        n=s.ci()
        if n==0: return ""
        if n>0: return s.raw(n)[:-1].decode("latin1")
        return s.raw(-n*2)[:-2].decode("utf-16le")

class Package:
    def __init__(s, data):
        r=R(data); s.data=data
        assert r.u32()==0x9E2A83C1
        s.ver=r.u16(); s.lic=r.u16(); r.u32()
        nc,no,ec,eo,ic,io_=[r.i32() for _ in range(6)]
        r.p=no; s.names=[]
        for _ in range(nc):
            s.names.append(r.fstr()); r.u32()
        r.p=io_; s.imports=[]
        for _ in range(ic):
            cp=r.ci(); cn=r.ci(); pk=r.i32(); on=r.ci()
            s.imports.append({"class":s.names[cn],"name":s.names[on],"pkg":pk})
        r.p=eo; s.exports=[]
        for _ in range(ec):
            cl=r.ci(); su=r.ci(); pk=r.i32(); on=r.ci(); fl=r.u32(); size=r.ci(); off=r.ci() if size>0 else 0
            s.exports.append({"cls":cl,"name":s.names[on],"pkg":pk,"flags":fl,"size":size,"off":off})
    def objname(s, ref):
        if ref==0: return "None"
        if ref<0: return s.imports[-ref-1]["name"]
        return s.exports[ref-1]["name"]
    def classname(s, e): return s.objname(e["cls"]) if e["cls"] else "Class"
    def fullname(s, idx):
        # nombre con grupos: Grupo.Nombre
        parts=[]; e=s.exports[idx]
        while True:
            parts.append(e["name"])
            if e["pkg"]<=0: break
            e=s.exports[e["pkg"]-1]
        return ".".join(reversed(parts))
    def props(s, r):
        out={}
        while True:
            name=s.names[r.ci()]
            if name=="None": break
            info=r.u8(); t=info&0xF; sc=(info>>4)&7; arr=info&0x80
            struct_name=None
            if t==10: struct_name=s.names[r.ci()]
            size=[1,2,4,12,16][sc] if sc<5 else None
            if sc==5: size=r.u8()
            elif sc==6: size=r.u16()
            elif sc==7: size=r.i32()
            idx=0
            if arr and t!=3:
                b=r.u8()
                if b&0x80==0: idx=b
                elif b&0x40==0: idx=((b&0x7f)<<8)|r.u8()
                else: idx=((b&0x3f)<<24)|(r.u8()<<16)|(r.u8()<<8)|r.u8()
            start=r.p
            if t==1: val=r.u8()
            elif t==2: val=r.i32()
            elif t==3: val=bool(arr); size=0
            elif t==4: val=r.f32()
            elif t==5: val=r.ci()
            elif t==6: val=s.names[r.ci()]
            else: val=None
            r.p=start+size
            key=name if idx==0 else "%s[%d]"%(name,idx)
            out[key]=val
        return out

def _ci_bytes(n):
    out=bytearray(); v=abs(n); b0=(v&0x3f)|(0x80 if n<0 else 0)
    v>>=6
    if v: b0|=0x40
    out.append(b0)
    while v:
        b=v&0x7f; v>>=7
        if v: b|=0x80
        out.append(b)
    return bytes(out)

def tex_datasize(fmt,w,h):
    bw=max(1,(w+3)//4); bh=max(1,(h+3)//4)
    return {0:w*h,3:bw*bh*8,5:w*h*4,7:bw*bh*16,8:bw*bh*16}.get(fmt)

def texture_image(pkg, idx):
    """Devuelve una imagen PIL RGBA de la textura (mip 0) o None."""
    from PIL import Image
    e=pkg.exports[idx]; d=pkg.data; r=R(d,e['off'])
    pr=pkg.props(r)
    fmt=pr.get('Format',0); w=pr.get('USize'); h=pr.get('VSize')
    if not w or not h: return None, pr
    n=tex_datasize(fmt,w,h)
    if n is None: return None, pr
    pat=_ci_bytes(n)
    end=e['off']+e['size']; start=r.p
    pos=d.find(pat,start,end)
    while pos!=-1:
        q=pos+len(pat)+n
        if q+8<=end and struct.unpack_from('<ii',d,q)==(w,h):
            break
        pos=d.find(pat,pos+1,end)
    if pos==-1: return None, pr
    buf=d[pos+len(pat):pos+len(pat)+n]
    if fmt==3: img=Image.frombuffer('RGBA',(w,h),buf,'bcn',1)
    elif fmt==7: img=Image.frombuffer('RGBA',(w,h),buf,'bcn',2)
    elif fmt==8: img=Image.frombuffer('RGBA',(w,h),buf,'bcn',3)
    elif fmt==5:
        img=Image.frombuffer('RGBA',(w,h),buf,'raw','BGRA',0,1)
    elif fmt==0:
        pal_ref=pr.get('Palette',0)
        pal=palette(pkg,pal_ref)
        if pal is None: return None, pr
        img=Image.frombuffer('P',(w,h),buf,'raw','P',0,1)
        img.putpalette(pal,'RGBA'); img=img.convert('RGBA')
    return img, pr

def palette(pkg, ref):
    if ref<=0: return None
    e=pkg.exports[ref-1]; r=R(pkg.data,e['off']); pkg.props(r)
    n=r.ci()
    if n<=0 or n>256: return None
    return bytes(pkg.data[r.p:r.p+n*4])
