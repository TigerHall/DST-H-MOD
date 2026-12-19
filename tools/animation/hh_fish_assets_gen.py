# -*- coding: utf-8 -*-
"""生成鱼塘彩色鱼展示用的居中鱼游动 bank：
   anim/hh_fish_swim.zip = 取官方计重器 scale_o_matic 的 fish_idle 帧（中鱼/淡水鱼通用的
   官方彩色鱼组装帧），按 smol_/shoal_/fish_/eel_ 四组各自减均值平移使鱼身居中到实体原点，
   bank 改名为 hh_fish_swim，只保留 fish_idle，并裁剪 hash 表。

   用法：python tools/animation/hh_fish_assets_gen.py <mod的anim目录>
"""
import zipfile, os, struct, sys, io

BASE = r"C:/Program Files (x86)/Steam/steamapps/common/Don't Starve Together/data/anim"


class R:
    def __init__(self, d): self.d = d; self.p = 0
    def u32(self): v = struct.unpack_from('<I', self.d, self.p)[0]; self.p += 4; return v
    def u8(self): v = self.d[self.p]; self.p += 1; return v
    def f32(self): v = struct.unpack_from('<f', self.d, self.p)[0]; self.p += 4; return v
    def lstr(self):
        n = self.u32(); s = self.d[self.p:self.p + n].decode('latin1'); self.p += n; return s


def p_lstr(s):
    b = s.encode('latin1'); return struct.pack('<I', len(b)) + b


def strhash(s):
    h = 0
    for ch in s:
        c = ord(ch.lower()) if 'A' <= ch <= 'Z' else ord(ch)
        h = (c + (h << 6) + (h << 16) - h) & 0xffffffff
    return h


def parse_anim(data):
    r = R(data); assert data[:4] == b'ANIM'
    r.p = 4; ver = r.u32(); assert ver == 4, ver
    numel = r.u32(); numfr = r.u32(); numev = r.u32(); numanim = r.u32()
    anims = []
    for _ in range(numanim):
        name = r.lstr(); facing = r.u8(); bank = r.u32(); fps = r.f32(); nf = r.u32()
        frames = []
        for _ in range(nf):
            bbox = (r.f32(), r.f32(), r.f32(), r.f32())
            ne = r.u32(); evs = [r.u32() for _ in range(ne)]
            nel = r.u32(); els = []
            for _ in range(nel):
                h = r.u32(); bf = r.u32(); lh = r.u32()
                m = tuple(r.f32() for _ in range(6)); z = r.f32()
                els.append(dict(hash=h, bf=bf, lh=lh, m=m, z=z))
            frames.append(dict(bbox=bbox, evs=evs, els=els))
        anims.append(dict(name=name, facing=facing, bank=bank, fps=fps, frames=frames))
    htsize = r.u32(); htab = []
    for _ in range(htsize):
        h = r.u32(); s = r.lstr(); htab.append((h, s))
    assert r.p == len(data), (r.p, len(data))
    return dict(ver=ver, anims=anims, htab=htab)


def write_anim(a):
    out = bytearray()
    numel = sum(len(fr['els']) for an in a['anims'] for fr in an['frames'])
    numfr = sum(len(an['frames']) for an in a['anims'])
    numev = sum(len(fr['evs']) for an in a['anims'] for fr in an['frames'])
    out += b'ANIM' + struct.pack('<IIIII', 4, numel, numfr, numev, len(a['anims']))
    for an in a['anims']:
        out += p_lstr(an['name'])
        out += struct.pack('<B', an['facing'])
        out += struct.pack('<If', an['bank'], an['fps'])
        out += struct.pack('<I', len(an['frames']))
        for fr in an['frames']:
            out += struct.pack('<4f', *fr['bbox'])
            out += struct.pack('<I', len(fr['evs']))
            for ev in fr['evs']: out += struct.pack('<I', ev)
            out += struct.pack('<I', len(fr['els']))
            for e in fr['els']:
                out += struct.pack('<III', e['hash'], e['bf'], e['lh'])
                out += struct.pack('<7f', *(tuple(e['m']) + (e['z'],)))
    out += struct.pack('<I', len(a['htab']))
    for h, s in a['htab']:
        out += struct.pack('<I', h) + p_lstr(s)
    return bytes(out)


def make_center_swim_bank():
    raw = open(os.path.join(BASE, "scale_o_matic.zip"), 'rb').read()
    z = zipfile.ZipFile(io.BytesIO(raw))
    anim_data = z.read('anim.bin')
    a = parse_anim(anim_data)
    assert write_anim(a) == anim_data, "anim roundtrip mismatch"
    names = {h: s for h, s in a['htab']}
    fi = [an for an in a['anims'] if an['name'] == 'fish_idle']
    assert len(fi) == 1
    an = fi[0]
    groups = ['smol_', 'shoal_', 'fish_', 'eel_']
    centers = {}
    for g in groups:
        xs = []; ys = []
        for fr in an['frames']:
            for e in fr['els']:
                nm = names.get(e['hash'], '')
                if nm.startswith(g):
                    xs.append(e['m'][4]); ys.append(e['m'][5])
        if xs:
            centers[g] = (sum(xs) / len(xs), sum(ys) / len(ys))
    print("centers:", centers)
    for fr in an['frames']:
        for e in fr['els']:
            nm = names.get(e['hash'], '')
            for g in groups:
                if nm.startswith(g) and g in centers:
                    cx, cy = centers[g]
                    m = list(e['m']); m[4] -= cx; m[5] -= cy
                    e['m'] = tuple(m)
                    break
    new_bank = "hh_fish_swim"
    new_hash = strhash(new_bank)
    an['bank'] = new_hash
    used = {new_hash}
    for fr in an['frames']:
        for ev in fr['evs']: used.add(ev)
        for e in fr['els']:
            used.add(e['hash']); used.add(e['lh'])
    htab = [(new_hash, new_bank)]
    for h in sorted(used):
        if h == new_hash: continue
        if h in names: htab.append((h, names[h]))
        else: print("WARN missing name for hash", hex(h))
    out_a = dict(ver=4, anims=[an], htab=htab)
    out_bytes = write_anim(out_a)
    outzip = io.BytesIO()
    with zipfile.ZipFile(outzip, 'w', zipfile.ZIP_DEFLATED) as zo:
        zo.writestr('anim.bin', out_bytes)
    return out_bytes, outzip.getvalue()


if __name__ == '__main__':
    outdir = sys.argv[1] if len(sys.argv) > 1 else '.'
    os.makedirs(outdir, exist_ok=True)
    anim_bytes, zdata = make_center_swim_bank()
    fn = os.path.join(outdir, "hh_fish_swim.zip")
    open(fn, 'wb').write(zdata)
    print("wrote", fn, len(zdata), "bytes (anim.bin raw", len(anim_bytes), ")")
