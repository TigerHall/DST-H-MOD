# 饥荒模组专家（dst-mod-expert）

Agent 型专家，专注《饥荒联机版》（DST）模组开发：Lua 代码、官方源码对照、社区 MOD 参考、
已验证 API 速查、踩坑库、代码模板，以及用官方 Mod Tools 制作动画图集的完整流程。

## 版本记录

版本号在 `.codebuddy-plugin/plugin.json` 的 `version`，按「大改 major / 新能力 minor / 纠错 patch」升位，
每次修改文件必须升版并同步 cache（详见 skill「专家包版本管理与上传避坑」）。

| 版本 | 日期 | 变更 |
|---|---|---|
| 2.0.0 | 2026-12-07 | **major：新增「专家包版本管理与上传避坑」skill**。参照长文档编纂台 doc-studio 的同名避坑 skill 建立，含两部分：①专家包版本迭代控制（major/minor/patch 规则、改权威源→升版→同步 cache→validate→register→package 固定流程、平台质检幽灵引用坑、三副本知识库同步）；②DST mod 上传工坊注意事项（mod 目录必须干净、三段式升版、description 规范、上传前核对清单）。沉淀本轮 rainbow_tile 动画重绘与 tools 抽离实战。 |
| 1.0.0 | 初始 | 首个版本：DST 模组开发专家 + `dst-mod-dev` 技能（踩坑库、API 速查、代码模板、物品中文名对照等）。 |

## 类型

Agent 型（单个 AI 专家）

## 功能

- 写 / 改 DST mod 的 `modmain.lua`、`modinfo.lua`，严格模式合规
- 查已验证 API（`references/verified-api-calls.md`），命中直接抄，避免 UIAnim / peek 参数等已踩坑
- 查踩坑库（`references/pitfalls.md`）、代码模板（`code-templates.md`）、社区 MOD 模式（`mod-patterns.md`）
- 查物品中文名（`references/dst-item-names.md`，2841 条官方对照），不猜 prefab key
- 崩溃排查：`scripts/log_triage.py` 切最近一轮会话，只读日志
- 用官方 Mod Tools 做动画图集：`references/official_animation_pipeline.md`（TextureConverter/TextureViewer、build.bin UV 提取、Python 序列帧）
- 专家包自身维护与工坊上传：`skills/专家包版本管理与上传避坑/`

## 使用示例

- 「帮我给月眼容器加一个自动整理按钮」
- 「这个 UI 图标切换状态后不刷新，怎么解决？」
- 「彩虹边框动画太糊，用官方工具重做一版」
- 「把 tools 从 mod 目录抽走，准备上传工坊」

## 头像

头像在 `avatars/expert.png`。替换要求：PNG/JPG、512×512 px、单张 ≤500KB。

## 安装

放到专家目录：

```
C:\Users\hehu\.workbuddy\plugins\marketplaces\my-experts\plugins\dst-mod-expert\
```

然后注册：

```bash
python3 scripts/register_expert.py <expert-dir>
```

## 打包分享

```bash
zip -r dst-mod-expert.zip dst-mod-expert/
```

打包前务必按 skill「专家包版本管理与上传避坑」走 validate → register → package，并核验 zip 内容。
