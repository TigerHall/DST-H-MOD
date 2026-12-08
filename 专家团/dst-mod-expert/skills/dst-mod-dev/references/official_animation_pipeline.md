# DST 官方 Mod Tools 动画图集制作全流程（实战记录）

来源：hcane 彩虹边框 rainbow_tile.zip 重做，2026-12-07（6.8.11 → 6.8.16）。
这套流程适用于**任何需要重画/新建 DST 预渲染动画图集**的场景（UI 特效、物品边框、粒子序列等）。
结论先行：**思路用 CSS/canvas 想，落地用 Python 生成像素 + 官方工具转 KTEX**，两者结合最省事。

---

## 1. 官方工具在哪、怎么用

### 目录
```
C:/Program Files (x86)/Steam/steamapps/common/Don't Starve Mod Tools/mod_tools/
├── tools/bin/
│   ├── TextureConverter.exe   # PNG -> KTEX（贴图转换）
│   └── TextureViewer.exe      # 打开 .tex 直接看（验证利器）
├── buildtools/windows/Python27/   # 官方内置 Py27 + PIL
└── tools/scripts/buildanimation.py
```

### TextureConverter —— 正确参数（关键！）
```bash
TextureConverter.exe --format argb --platform opengl \
  -i atlas-0.png -o atlas-0.tex --mipmap --premultiply
```
- `--format argb` = 无损 RGBA8888，输出 `spec=0xfffd6240`、11 级 mip，和官方工具链一致。
- ⚠️ **不要加 `--swizzle`**：`bc3 + --swizzle` 组合会 AccessViolation 崩溃（之前误以为官方工具不能用，其实是参数错）。
- ⚠️ `--format bc3` 虽能出 DXT5 但有损；想要清晰就用 argb。DST 支持 RGBA 动画 atlas（工坊有 36 个先例：campfire_fire_colorable 等）。

### TextureViewer —— 验证必备
```bash
TextureViewer.exe atlas-0.tex
```
- GUI 打开，显示 Width/Height/NumMips/Format/Swizzled，并能逐帧看动画。
- **每次生成后用它打开产物，和参考动画截图对比**，这是找"闪烁/糊/错位/颜色不对"最快的方式。
- 可直接打开 zip 里解出的 atlas-0.tex，也可以打开官方参考 mod 的 tex 采样颜色。

---

## 2. 动画 zip 结构与 UV 提取

一个动画 zip = `build.bin` + `anim.bin` + `atlas-0.tex`（+ 可能多张 atlas）。

### KTEX 格式（atlas-0.tex）
- 头：`KTEX` + spec(u32) + 每 mip 一条 10 字节记录 `w(u16) h(u16) 0(u16) size(u32)` + mip0 像素在前。
- spec 位域：platform(bit0-3) / pixelFormat(bit4-8) / textureType(bit9-12) / mipmapCount(bit13-17)。
- pixelFormat: 0=DXT1 1=DXT3 2=DXT5 4=RGBA 5=RGB。argb 输出是 4。
- ⚠️ **原 atlas 是 1024x512，不是 1024x1024**。build.bin 的 U 乘 1024、**V 乘 512**，得到正好 78x78 的 UV 矩形。之前误乘 1024/1024 得到 156 高，导致 V 拉伸一倍 → 闪烁错位。

### build.bin 顶点提取（拿真实 UV 排布）
```python
# 顶点数据起点 0x7DB；每帧 24 顶点 × 24 字节；只用前 23 个（最后一个是打包残留）
# 顶点布局 (x, y, u, v, z, w)，第 3/4 个 float 是归一化 UV
off = 0x7DB + f * 24 * 24 + i * 24
u = struct.unpack_from('<f', data, off + 8)[0] * 1024
v = struct.unpack_from('<f', data, off + 12)[0] * 512
```
- ⚠️ 帧在 atlas 里的排布**可能是打乱的**（不是从左到右行列顺序）。必须逐帧从 build.bin 提取真实 UV 框 `frame_uvs.json`，别假设行列。
- 提取脚本见 `make_rainbow_border.py:extract_frame_uvs()`。

---

## 3. 序列帧生成：Python vs HTML/CSS 的结论

**问：用 Python 是不是比 HTML/CSS 更方便？**

不是"谁更方便"，而是分工不同，本项目验证下来是**两者结合最优**：

| 维度 | HTML/CSS/canvas | Python（PIL + 数学） |
|---|---|---|
| 想效果/调色 | ★★★ 渐变、滤镜、动画直观，浏览器即时看 | ★★ 要跑脚本才看到 |
| 像素级精确控制 | ★ 难对齐 UV、难以确定性输出每帧 | ★★★ 精确控制每个像素 RGBA、60 帧确定性 |
| 按真实 UV 排布绘制 | ★ 几乎做不到（UV 打乱、V 方向翻转） | ★★★ 直接算 img_x/img_y |
| 对接官方工具链 | ★ 导出帧要额外桥接 | ★★★ 直接写 PNG → TextureConverter |
| 可复现/版本管理 | ★★ | ★★★ 一个脚本 + 参数 |

- **结论**：CSS 适合"设计阶段快速目视调参"（比如渐变方向、高光宽度）；一旦要产出**最终资源**，Python 更方便——因为 DST 要的是"按打乱 UV 排布的像素级 RGBA 图集"，这是 Python 的主场，CSS 只能给思路（本项目正是：用 CSS 的渐变+掏空+高光思路，用 Python 落地）。
- 若以后做**新的动画**（粒子、UI 特效、图标序列），沿用同一套路：CSS 想效果 → Python 按 UV 生成 60 帧 → 官方 TextureConverter 转 tex → 打包 zip → TextureViewer 验证 → 实机看。

---

## 4. 完整工作流（可复用模板）

1. **定位参考动画**：从单机版/工坊 mod 找效果好的 zip（如欧皇模拟器单机版 3.92 的 `rainbow_tile.zip`）。
2. **TextureViewer 打开参考 tex**：截图，采样关键颜色/观察帧变化（这是"目标长什么样"的唯一真相）。
3. **解包 + 提取 UV**：`extract_frame_uvs()` 从 build.bin 拿 60 帧真实 UV 框 → `frame_uvs.json`。
4. **Python 生成序列帧**：用 SDF（圆角矩形 `abs(d)-w/2` 掏空中间）或 canvas 思路画每帧，按 UV 排布写入 1024x512 RGBA buffer。
5. **官方工具转 tex**：`TextureConverter --format argb --platform opengl --mipmap --premultiply`。
6. **打包 zip**：保留原 build.bin/anim.bin，只替换 atlas-0.tex。
7. **验证**：TextureViewer 打开产物对比参考 → 生成 contact_sheet/GIF 看动画 → 替换 mod/anim → 进游戏实机看。
8. **回写知识库**：新坑/新 API 当场写 verified-api-calls.md + pitfalls.md（三副本同步）。

### 本次踩坑速查
- `BLENDMODE.Normal` 不存在 → 用 `GLOBAL.BLENDMODE.AlphaBlended`。
- DXT1 压缩糊 → 改 `--format argb` 无损。
- UV 1024/1024 误判 → V 必须乘 512。
- 白光锁死固定色相 → 高光中心也要随 phase 独立移动（`WHITE_SPEED`）。
- 高光细窄/偏暗 → 加宽 `WHITE_WIDTH`、降 `WHITE_POW`、提 `hue2rgb` 饱和度。

### 可复用脚本
- **通用工具区** `tools/animation/`（项目根，跨 mod 复用；刻意不放 mod 目录，保证创意工坊上传干净）：
  - `make_rainbow_border.py`（生成器，参数都在顶部，运行后自动安装到 `行走手杖优化/anim/rainbow_tile.zip`）
  - `OFFICIAL_TOOLS_EXPERIENCE.md`（本文件）
  - `rainbow_out/`：`frame_uvs.json`、`atlas-0.png`、`atlas-0.tex`、`rainbow_tile.zip`、preview GIF/contact sheet
  - `backups/`：旧版 zip 备份（`.dxt1.bak` / `.prev.bak`），也不放 mod 目录
- ⚠️ **铁律**：生成器、预览图、中间产物、备份一律放通用工具区，mod 目录只留游戏实际加载的资源
  （`anim/*.zip`、`images/`、`scripts/` 等）。Steam 工坊上传会打包整个 mod 文件夹，工具/备份混进去会白传且难维护。
