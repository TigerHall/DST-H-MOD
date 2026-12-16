# 从游戏官方图集抽取物品图标（prefab → PNG/WebP）

给 mod 文档 / Wiki 配「官方物品贴图」用。数据源全部来自本机 DST 安装目录，离线、命名即 prefab，可直接和代码、`dst-item-names.md` 对照。比 wiki.gg / 灰机 wiki 更稳（后者 API 反爬或 CDN 限流，见文末）。

## 工具

脚本：`scripts/extract_official_icons.py`（本 skill 内）。
依赖：numpy + Pillow。本机用 `C:/Users/hehu/anaconda3/python.exe`（默认 python 与 tencent-docx venv 都没有 PIL，pip 无网络装不了）。

```bash
PY="C:/Users/hehu/anaconda3/python.exe"
S=".../dst-mod-dev/scripts/extract_official_icons.py"

# 指定 prefab
$PY "$S" --list cane,log,bluegem -o <输出目录>

# 扫描 mod 源码里出现的官方 prefab（推荐：代码涉及什么就抽什么）
$PY "$S" --scan <mod目录1> <mod目录2> -o <输出目录>

# 全部图集 prefab（3460 个，较慢）
$PY "$S" --all -o <输出目录>
```

输出：`<目录>/<prefab>.png` + `<prefab>.webp` + `_index.json`（prefab→中文名/英文名/文件）。中文名来自 `dst-item-names.md` 第 1 节 `STRINGS.NAMES`。

## 数据源

```
<Steam>/steamapps/common/Don't Starve Together/data/databundles/images.zip
  images/inventoryimages.xml + inventoryimages1~4.xml   # UV 表，Element name = prefab.tex
  images/inventoryimages1~4.tex                          # DXT5 图集
<Steam>/.../Don't Starve Together/data/images/inventoryimages.tex  # 基础图集，散装，不在 zip 内
```

`--scan` 会扫描 `.lua` 里所有字符串字面量，与图集 3460 个 prefab 求交集，自动过滤掉配置项、函数名等非物品词。实测 10 个 mod 扫出 854 个字符串、命中 261 个官方 prefab、0 抽取失败。

## 四个必守的坑（写死在脚本里，勿删）

1. **KTEX 必须垂直翻转**：OpenGL 纹理自下而上，解码后 `px[::-1]`。用对照对 `参考代码/参考MOD/饥荒mod/workshop-2081254154/images/Chester_Eyebone.{tex,png}` 验证：翻转后 MAE=0.2、不翻转 MAE=63。
2. **XML 的 V 要取反**：解码翻正后，UV 裁切用 `y0=(1-v2)*h, y1=(1-v1)*h`，否则抽到镜像位置的别的图标。
3. **mip0 数据起点**：不是固定偏移，是「所有 mip 记录之后」，每条记录 10 字节 `w(u16) h(u16) third(u16) size(u32)`，遇到 size=0/w=0 停。
4. **基础图集在 zip 外**：`inventoryimages.tex` 是 `data/images/` 下的散装文件，`images.zip` 里只有 `inventoryimages1~4.tex`。

另外：官方 `TextureConverter.exe` 只能 **PNG→TEX**，不能反解 `.tex`；网上无 Pillow 时纯标准库也能解 DXT5（zlib 内置），但本脚本直接依赖 Pillow 更简单。

## 名字对照

`_index.json` 的中英文名来自 `dst-item-names.md`，只取第 1 节（`## 2.` 之前）——第 2 节是配方描述，会覆盖真名（曾把 `cane` 解成「泰然自若地快步走」）。prefab 大写即 STRINGS key（如 `cane` → `CANE` → 步行手杖 / Walking Cane）。

## 在线图库（备选，不推荐主用）

- `dontstarve.wiki.gg`：MediaWiki API 可按显示名查图，`https://dontstarve.wiki.gg/api.php?action=query&titles=File:Backpack.png&prop=imageinfo&iiprop=url&format=json`。但**图片 CDN 下载约 10 次后被封**（403 Blocked），且文件名是显示名（`Walking Cane` 命中、`Cane` 不命中），要做显示名↔prefab 映射；只适合少量补图。
- 灰机 wiki `dontstarve.huijiwiki.com`：`api.php` 返回反爬验证页，程序化取图不可用。
- 本地参考图库 `参考代码/参考MOD/饥荒mod/workshop-2081254154/images/`（282 文件）：只覆盖 BOSS/UI 等约 91 种，不如下面官方图集全。
