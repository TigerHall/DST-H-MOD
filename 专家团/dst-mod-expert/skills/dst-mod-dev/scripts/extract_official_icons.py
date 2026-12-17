#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
从 DST 官方 inventoryimages 图集按 prefab 名抽取物品图标（PNG + WebP）。

用途：给 mod 文档/Wiki 配官方物品贴图；命名=官方 prefab，便于和代码、dst-item-names.md 对照。
数据源（全部本机、离线）：
  <DST>/data/databundles/images.zip 内 images/inventoryimages{1..4}.xml + .tex
  <DST>/data/images/inventoryimages.tex   (基础图集，散装，不在 zip 内)

依赖：numpy + Pillow（本机 Anaconda python：C:/Users/hehu/anaconda3/python.exe）。
      zip 内 .tex 是 DXT5(KTEX)，本脚本内置解码；官方工具 TextureConverter 只能 PNG→TEX，不能反解。

用法：
  python extract_official_icons.py --list cane,log,bluegem -o OUTDIR
  python extract_official_icons.py --scan <mod目录> [-o OUTDIR]   # 扫描 mod 源码里出现的官方 prefab
  python extract_official_icons.py --all -o OUTDIR               # 抽全部 3460 个（慢，每个要解一次图集）

产出：OUTDIR/<prefab>.png + <prefab>.webp + _index.json（prefab→中文名/英文名/文件）

关键坑（勿删）：
  1. KTEX/OpenGL 数据自下而上，解码后必须 px[::-1] 垂直翻转（用 Chester_Eyebone.tex/png 对照验证 MAE=0.2）。
  2. XML 的 u1/u2/v1/v2 是 OpenGL 坐标；解码翻正后 v 要取反：y0=(1-v2)*h, y1=(1-v1)*h。
  3. mip0 数据起点 = 所有 mip 记录之后（每条 10 字节 w/h/third/size），不是固定偏移。
  4. 基础 inventoryimages.tex 不在 images.zip，要从 data/images/ 读。
"""
import argparse, os, re, sys, json, zipfile, struct
import numpy as np
from PIL import Image

DEFAULT_DST = r"C:/Program Files (x86)/Steam/steamapps/common/Don't Starve Together"
NAMES_MD = None  # 运行时定位：skill 同目录 references/dst-item-names.md


def rgb565(v):
    r=(v>>11)&0x1f; g=(v>>5)&0x3f; b=v&0x1f
    return np.array([r*255//31, g*255//63, b*255//31], dtype=np.int16)


def alpha_tab(a0, a1):
    t=np.empty(8, dtype=np.int16); t[0], t[1]=a0, a1
    if a0 > a1:
        for i in range(2, 8): t[i]=((8-i)*a0+(i-1)*a1)//7
    else:
        for i in range(2, 6): t[i]=((6-i)*a0+(i-1)*a1)//5
        t[6], t[7]=0, 255
    return t


def decode_dxt5(data, w, h):
    # numpy 全向量化：2048 图集有 26 万块，纯 Python 逐像素要 7 分钟，向量化只需秒级。
    # 块布局：16B/块 = a0,a1 + 6B alpha索引 + c0,c1(u16) + 4B color索引
    nbx, nby = (w+3)//4, (h+3)//4
    arr = np.frombuffer(data[:nbx*nby*16], dtype=np.uint8).reshape(nby, nbx, 16)
    a0 = arr[:,:,0].astype(np.int32); a1 = arr[:,:,1].astype(np.int32)
    ab = arr[:,:,2:8].astype(np.uint64)
    alphabits = (ab[:,:,0] | ab[:,:,1]<<8 | ab[:,:,2]<<16 |
                 ab[:,:,3]<<24 | ab[:,:,4]<<32 | ab[:,:,5]<<40)
    c0 = (arr[:,:,8].astype(np.uint16) | arr[:,:,9].astype(np.uint16)<<8).astype(np.int32)
    c1 = (arr[:,:,10].astype(np.uint16) | arr[:,:,11].astype(np.uint16)<<8).astype(np.int32)
    cb = (arr[:,:,12].astype(np.uint32) | arr[:,:,13].astype(np.uint32)<<8 |
          arr[:,:,14].astype(np.uint32)<<16 | arr[:,:,15].astype(np.uint32)<<24)
    # alpha 插值表：nby*nbx*8
    a0b=a0[:,:,None]; a1b=a1[:,:,None]
    idx8=np.arange(8)[None,None,:]
    # ⚠️ 索引 0/1 必须无条件取端点 a0/a1；曾漏掉导致边缘 alpha 错乱=毛刺
    at=np.where(idx8==0,a0b,np.where(idx8==1,a1b,
        np.where(a0b>a1b,((8-idx8)*a0b+(idx8-1)*a1b)//7,
        np.where(idx8<6,((6-idx8)*a0b+(idx8-1)*a1b)//5,
        np.where(idx8==6,0,255))))).astype(np.int32)
    # 颜色插值 4 色
    def c565(v):
        return np.stack([((v>>11)&0x1f)*255//31, ((v>>5)&0x3f)*255//63, (v&0x1f)*255//31], axis=-1)
    P0=c565(c0); P1=c565(c1)
    P2=np.where(c0[:,:,None]>c1[:,:,None],(2*P0+P1)//3,(P0+P1)//2)
    P3=np.where(c0[:,:,None]>c1[:,:,None],(P0+2*P1)//3,0)
    pal=np.stack([P0,P1,P2,P3],axis=-2)  # (nby,nbx,4,3)
    # 16 个像素
    out=np.zeros((nby*4, nbx*4, 4), dtype=np.int16)
    for p in range(16):
        ai=((alphabits>>(np.uint64(3*p)))&np.uint64(7)).astype(np.int32)
        ci=((cb>>(np.uint32(2*p)))&np.uint32(3)).astype(np.int32)
        py,px=divmod(p,4)
        ys=slice(py, nby*4, 4); xs=slice(px, nbx*4, 4)
        out[ys,xs,3]=np.take_along_axis(at, ai[:,:,None], axis=-1)[:,:,0]
        cols=np.take_along_axis(pal, ci[:,:,None,None], axis=-2)[:,:,0,:]
        out[ys,xs,:3]=cols
    out=out[:h,:w]
    return out[::-1]  # KTEX 垂直翻转


class Atlas:
    def __init__(self, dst=DEFAULT_DST):
        self.z=zipfile.ZipFile(os.path.join(dst, 'data', 'databundles', 'images.zip'))
        self.loose=os.path.join(dst, 'data', 'images')
        self.cache={}   # texname -> decoded RGBA ndarray
        self.entries={} # prefab -> (texname, u1,u2,v1,v2)
        for xn in self.z.namelist():
            if not re.match(r'images/inventoryimages\d*\.xml$', xn): continue
            x=self.z.read(xn).decode('utf-8', errors='replace')
            m=re.search(r'<Texture filename="([^"]+)"', x)
            if not m: continue
            texname=m.group(1)
            for e in re.finditer(r'<Element name="([^"]+)" u1="([\d.]+)" u2="([\d.]+)" v1="([\d.]+)" v2="([\d.]+)"', x):
                name=e.group(1).replace('.tex','').lower()
                self.entries.setdefault(name, (texname,)+tuple(float(e.group(i)) for i in (2,3,4,5)))

    def _tex(self, texname):
        if texname in self.cache: return self.cache[texname]
        path='images/'+texname
        if path in self.z.namelist():
            d=self.z.read(path)
        else:
            loose=os.path.join(self.loose, texname)
            if not os.path.exists(loose): return None
            d=open(loose,'rb').read()
        w,h,_,size=struct.unpack_from('<HHHI', d, 8)
        # mip 记录数必须由尺寸推算，不能只靠 size=0 停：
        # 2048 图集有 12 条 mip，第 13 条会读进像素数据且三个字段都非 0，
        # 导致 data_start 多算 10 字节、整张图集解出来全是噪点（seedpouch 曾坏在这）。
        nmip=0; aw,ah=w,h
        while aw>1 or ah>1:
            nmip+=1; aw=max(1,aw//2); ah=max(1,ah//2)
        nmip+=1  # 最后 1x1 那级
        off=8+nmip*10
        self.cache[texname]=decode_dxt5(d[off:off+size], w, h)
        return self.cache[texname]

    def get(self, prefab):
        e=self.entries.get(prefab.lower())
        if not e: return None
        texname,u1,u2,v1,v2=e
        full=self._tex(texname)
        if full is None: return None
        h,w=full.shape[:2]
        x0=int(u1*w); x1=max(x0+1,int(u2*w))
        y0=int((1-v2)*h); y1=max(y0+1,int((1-v1)*h))
        return Image.fromarray(np.clip(full[y0:y1, x0:x1],0,255).astype('uint8'), 'RGBA')


def load_names():
    """prefab 小写 -> (中文, 英文)。从 dst-item-names.md 的 STRINGS.NAMES 表读。"""
    global NAMES_MD
    if not NAMES_MD:
        NAMES_MD=os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'references', 'dst-item-names.md')
    names={}
    if not os.path.exists(NAMES_MD): return names
    # 只读第 1 节 STRINGS.NAMES.*；第 2 节 RECIPE_DESC 是配方描述，会覆盖真名
    for line in open(NAMES_MD, encoding='utf-8'):
        if line.startswith('## 2.'): break
        m=re.match(r'\|\s*([A-Z0-9_]+)\s*\|\s*([^|]*)\|\s*([^|]*)\|', line)
        if m and m.group(1).lower() not in names:
            names[m.group(1).lower()]=(m.group(3).strip(), m.group(2).strip())
    return names


def scan_mod_dirs(dirs):
    hits=set()
    for d in dirs:
        for root,_,files in os.walk(d):
            for f in files:
                if not f.endswith('.lua'): continue
                txt=open(os.path.join(root,f), encoding='utf-8', errors='ignore').read()
                for m in re.finditer(r'''["']([a-z][a-z0-9_]{2,39})["']''', txt):
                    hits.add(m.group(1))
    return sorted(hits)


def main():
    ap=argparse.ArgumentParser()
    ap.add_argument('--dst', default=DEFAULT_DST)
    ap.add_argument('-o','--out', required=True)
    g=ap.add_mutually_exclusive_group(required=True)
    g.add_argument('--list', help='逗号分隔的 prefab 列表')
    g.add_argument('--scan', nargs='+', help='扫描这些 mod 目录里的 prefab 字符串')
    g.add_argument('--all', action='store_true', help='全部图集 prefab（慢）')
    ap.add_argument('--names', default=None, help='dst-item-names.md 路径（默认取 skill references）')
    args=ap.parse_args()
    global NAMES_MD
    if args.names: NAMES_MD=args.names

    at=Atlas(args.dst)
    if args.list:
        prefabs=[s.strip().lower() for s in args.list.split(',') if s.strip()]
    elif args.scan:
        found=scan_mod_dirs(args.scan)
        prefabs=[p for p in found if p in at.entries]
        print('扫描得到 prefab 字符串', len(found), '其中图集命中', len(prefabs))
    else:
        prefabs=sorted(at.entries)

    os.makedirs(args.out, exist_ok=True)
    names=load_names()
    index={}; ok=miss=0
    for p in prefabs:
        im=at.get(p)
        if im is None:
            miss+=1; continue
        im.save(os.path.join(args.out, p+'.png'))
        im.save(os.path.join(args.out, p+'.webp'), 'WEBP', quality=90, method=6, alpha_quality=100, exact=True)
        zh,en=names.get(p, ('',''))
        index[p]={'zh':zh,'en':en,'file':p+'.webp'}
        ok+=1
    json.dump(index, open(os.path.join(args.out,'_index.json'),'w',encoding='utf-8'), ensure_ascii=False, indent=1)
    print(f'抽取完成: 成功 {ok}, 缺失 {miss}, 输出 {args.out}')


if __name__=='__main__':
    main()
