#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
重做 rainbow_tile 彩虹边框动画（hcane 6.8.13）

对照官方 Mod Tools 与单机版 3.92 原动画（TextureViewer 截图）后修正：
  1. 原 atlas 是 1024x512，不是 1024x1024；build.bin 的 UV 第三/四列要分别乘 1024/512，
     旧脚本误乘 1024/1024，导致 V 被拉伸一倍、取样错位、看起来闪烁。
  2. 目标图案是**闭合圆角矩形渐变环，中间掏空**（官方截图确认），不是四角 L 形；
     按 CSS/canvas 思路用完整渐变画一圈，再用 SDF 掏空中心。
  3. 贴图改用官方 TextureConverter.exe 以 --format argb --premultiply --mipmap 转换，
     不再手写 KTEX；输出 spec 0xfffd6240，和官方工具链一致。

用法：python make_rainbow_border.py
输出：rainbow_out/atlas-0.png（预览）、atlas-0.tex、rainbow_tile.zip
"""
import os
import math
import json
import struct
import zlib
import zipfile
import subprocess

HERE = os.path.dirname(os.path.abspath(__file__))          # 通用工具区 tools/animation
PROJECT = os.path.dirname(os.path.dirname(HERE))           # 项目根 DST-H-MOD
SRC_ZIP = os.path.join("C:/Users/hehu/Downloads/3.92", "anim", "rainbow_tile.zip")
OUT_DIR = os.path.join(HERE, "rainbow_out")
# 产物安装目标（mod/anim）。注意：生成器本身不放在 mod 目录，保持创意工坊上传干净。
INSTALL_ZIP = os.path.join(PROJECT, "行走手杖优化", "anim", "rainbow_tile.zip")
TOOL = ("C:/Program Files (x86)/Steam/steamapps/common/Don't Starve Mod Tools/"
        "mod_tools/tools/bin/TextureConverter.exe")

# 原版 atlas / 动画规格
ATLAS_W, ATLAS_H = 1024, 512
FRAMES = 60
DISPLAY = 78.0          # bbox -39..39
VERT_START = 0x7DB      # build.bin 中第一帧顶点数据起点
VERTS_PER_FRAME = 24
USE_VERTS = 23          # 最后一枚是打包残留顶点，原脚本一直跳过

# 闭合圆角矩形渐变环参数（显示坐标，单位像素）
RING_INSET = 2.0        # 外沿距画幅边
BORDER_W = 4.0          # 线宽
RING_CORNER_R = 9.0     # 圆角半径
PHASE_OFFSET = 0.875    # 让第 0 帧左上红/上边橙黄/右上绿，贴近官方截图
SOFT = 1.0

# 官方 TextureViewer 截图确认：彩虹环上有一段「白色高光带」随帧旋转，
# 这是动感的来源；只有纯彩虹会显得死板。高光在色相参数 u 空间固定位置，
# 随 phase 一起转，于是屏幕位置逐帧移动。
WHITE_POS = 0.37        # 第 0 帧高光落在左边中段（u = t(0.5)+offset(0.875) mod 1）
WHITE_WIDTH = 0.14      # 高光半宽（u 空间）；截图对比官方约 1/5 周长的宽白带
WHITE_POW = 0.6         # 衰减指数，越小高光越接近纯白、越宽（官方中心 (255,255,255)）
WHITE_SPEED = 3.0       # 白光相对色相的转速倍数。色相仍 60 帧一圈；
                        # 白光中心 u = WHITE_POS - (WHITE_SPEED-1)*phase，
                        # 每帧扫过 (SPEED-1)/60 色相 → 快速穿过红橙黄绿青蓝紫不同色域。
SAT_BASE, SAT_AMP = 0.50, 0.50   # 官方采样非高光段接近满饱和，0.50+0.50sin


def clamp01(v):
    return 0.0 if v < 0.0 else (1.0 if v > 1.0 else v)


def hue2rgb(h):
    """官方采样段接近满饱和；6.8.15 起用 0.50+0.50sin（旧 0.65+0.35sin 偏暗）。"""
    a = h * 2.0 * math.pi
    return (SAT_BASE + SAT_AMP * math.sin(a),
            SAT_BASE + SAT_AMP * math.sin(a + 2.094),
            SAT_BASE + SAT_AMP * math.sin(a + 4.189))


def extract_frame_uvs():
    """从 build.bin 顶点提取 60 帧真实 UV（像素，V 自下往上）。"""
    with zipfile.ZipFile(SRC_ZIP, "r") as z:
        data = z.read("build.bin")
    count = struct.unpack_from("<I", data, 0x37)[0]
    assert count == FRAMES, "Unexpected frame count: %d" % count
    uvs = []
    for f in range(count):
        pts = []
        for i in range(USE_VERTS):
            off = VERT_START + f * VERTS_PER_FRAME * 24 + i * 24
            vals = struct.unpack_from("<6f", data, off)
            # 顶点布局 (x, y, u, z, v, w)：第 3/4 个 float 是归一化 UV
            u = vals[2] * ATLAS_W
            v = vals[3] * ATLAS_H
            pts.append((u, v))
        u0 = round(min(p[0] for p in pts))
        u1 = round(max(p[0] for p in pts))
        v0 = round(min(p[1] for p in pts))
        v1 = round(max(p[1] for p in pts))
        uvs.append([u0, v0, u1, v1])
    assert all(u1 - u0 == 78 and v1 - v0 == 78 for u0, v0, u1, v1 in uvs), \
        "UV rect is not 78x78; parser needs update"
    return uvs


def segment_distance(px, py, ax, ay, bx, by):
    dx, dy = bx - ax, by - ay
    length2 = dx * dx + dy * dy
    if length2 == 0.0:
        return math.hypot(px - ax, py - ay)
    t = clamp01(((px - ax) * dx + (py - ay) * dy) / length2)
    return math.hypot(px - (ax + t * dx), py - (ay + t * dy))


def rounded_rect_sdf(px, py, cx, cy, hw, hh, r):
    """到圆角矩形边界的有符号距离（负=内部）。"""
    qx = abs(px - cx) - (hw - r)
    qy = abs(py - cy) - (hh - r)
    return math.hypot(max(qx, 0.0), max(qy, 0.0)) + min(max(qx, qy), 0.0) - r


def ring_distance(px, py, cx, cy):
    """闭合圆角矩形环：完整渐变画一圈，中间用 abs(distance) 掏空。"""
    hw = DISPLAY / 2.0 - RING_INSET
    d = rounded_rect_sdf(px, py, cx, cy, hw, hw, RING_CORNER_R)
    return abs(d) - BORDER_W / 2.0


def build_atlas(uvs):
    buf = bytearray(ATLAS_W * ATLAS_H * 4)
    center = DISPLAY / 2.0
    for f, (u0, v0, u1, v1) in enumerate(uvs):
        phase = f / float(FRAMES)
        for iy in range(int(v1 - v0)):
            py = iy + 0.5
            for ix in range(int(u1 - u0)):
                px = ix + 0.5
                d = ring_distance(px, py, center, center)
                if d > SOFT:
                    continue
                a = clamp01((SOFT - d) / (2.0 * SOFT))
                ang = math.atan2(py - center, px - center)
                t = (ang / (2.0 * math.pi)) % 1.0
                u = (t + phase + PHASE_OFFSET) % 1.0
                r, g, b = hue2rgb(u)
                # 白色高光带：中心在色相空间以 WHITE_SPEED 独立移动，
                # 相对底色更快扫过不同色域（6.8.16：白光不再锁死在固定色相区）。
                white_center = (WHITE_POS - (WHITE_SPEED - 1.0) * phase) % 1.0
                dw = abs(u - white_center)
                dw = min(dw, 1.0 - dw)
                if dw < WHITE_WIDTH:
                    k = (1.0 - dw / WHITE_WIDTH) ** WHITE_POW
                    r = r + (1.0 - r) * k
                    g = g + (1.0 - g) * k
                    b = b + (1.0 - b) * k
                img_x = int(u0) + ix
                img_y = ATLAS_H - 1 - (int(v0) + iy)
                if 0 <= img_x < ATLAS_W and 0 <= img_y < ATLAS_H:
                    o = (img_y * ATLAS_W + img_x) * 4
                    buf[o] = int(r * 255 + 0.5)
                    buf[o + 1] = int(g * 255 + 0.5)
                    buf[o + 2] = int(b * 255 + 0.5)
                    buf[o + 3] = int(a * 255 + 0.5)
    return buf


def write_png(path, w, h, rgba):
    def chunk(tag, payload):
        return (struct.pack(">I", len(payload)) + tag + payload
                + struct.pack(">I", zlib.crc32(tag + payload) & 0xFFFFFFFF))
    raw = bytearray()
    for y in range(h):
        raw.append(0)
        raw += rgba[y * w * 4:(y + 1) * w * 4]
    png = (b"\x89PNG\r\n\x1a\n"
           + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 6, 0, 0, 0))
           + chunk(b"IDAT", zlib.compress(bytes(raw), 6))
           + chunk(b"IEND", b""))
    with open(path, "wb") as fp:
        fp.write(png)


def convert_with_official_tool(png_path, tex_path):
    """官方 Mod Tools 转无损 RGBA KTEX（带预乘 alpha 与完整 mip 链）。"""
    if not os.path.exists(TOOL):
        raise RuntimeError("TextureConverter.exe not found: " + TOOL)
    cmd = [TOOL, "--format", "argb", "--platform", "opengl",
           "-i", png_path, "-o", tex_path, "--mipmap", "--premultiply"]
    print("  ", " ".join('"%s"' % c if " " in c else c for c in cmd))
    subprocess.check_call(cmd)


def pack_zip(dst_zip, new_tex):
    os.makedirs(os.path.dirname(dst_zip), exist_ok=True)
    with zipfile.ZipFile(SRC_ZIP, "r") as zin, \
            zipfile.ZipFile(dst_zip, "w", zipfile.ZIP_DEFLATED) as zout:
        for item in zin.infolist():
            data = zin.read(item.filename)
            if item.filename == "atlas-0.tex":
                data = new_tex
            zout.writestr(item, data)


def main():
    os.makedirs(OUT_DIR, exist_ok=True)
    uvs = extract_frame_uvs()
    with open(os.path.join(OUT_DIR, "frame_uvs.json"), "w") as fp:
        json.dump(uvs, fp)
    print("提取 %d 帧 UV（1024x512 atlas，78x78/帧）" % len(uvs))

    rgba = build_atlas(uvs)
    png_path = os.path.join(OUT_DIR, "atlas-0.png")
    write_png(png_path, ATLAS_W, ATLAS_H, rgba)
    print("  预览 PNG:", png_path)

    tex_path = os.path.join(OUT_DIR, "atlas-0.tex")
    convert_with_official_tool(png_path, tex_path)
    print("  官方 TEX:", tex_path, os.path.getsize(tex_path), "bytes")

    dst = os.path.join(OUT_DIR, "rainbow_tile.zip")
    pack_zip(dst, open(tex_path, "rb").read())
    print("  重建 ZIP:", dst)
    # 直接安装到 mod/anim（工具本体留在通用区，不污染工坊上传）
    import shutil
    os.makedirs(os.path.dirname(INSTALL_ZIP), exist_ok=True)
    shutil.copy2(dst, INSTALL_ZIP)
    print("  已安装到:", INSTALL_ZIP)
    print("完成。生成器与预览都在通用工具区，mod 目录只保留动画 zip。")


if __name__ == "__main__":
    main()
