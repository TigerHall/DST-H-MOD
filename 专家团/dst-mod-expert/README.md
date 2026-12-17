# 饥荒模组专家（dst-mod-expert）

Agent 型专家，专注《饥荒联机版》（DST）模组开发：Lua 代码、官方源码对照、社区 MOD 参考、
已验证 API 速查、踩坑库、代码模板，以及用官方 Mod Tools 制作动画图集的完整流程。

## 版本记录

版本号在 `.codebuddy-plugin/plugin.json` 的 `version`，按「大改 major / 新能力 minor / 纠错 patch」升位，
每次修改文件必须升版并同步 cache（详见 skill「专家包版本管理与上传避坑」）。

| 版本 | 日期 | 变更 |
|---|---|---|
| 2.3.2 | 2026-12-17 | **patch：DXT5 alpha 边缘毛刺修复**。向量化解码的 alpha 插值表漏对索引 0/1 取端点 a0/a1，导致图标边缘半透明像素错乱=毛刺；修后用 Chester_Eyebone tex/png 对照验证 MAE=0.218，全量重抽 268 图标边缘干净。 |
| 2.3.1 | 2026-12-17 | **patch：官方图标抽取正确性修复**。`extract_official_icons.py` 修三处：mip 数按尺寸推算（2048 图集多读 10 字节导致整图集噪点，种子袋曾坏在此）、DXT5 解码 numpy 向量化（2048 图集从 7 分钟降到 0.26 秒）、mip 循环终止条件修正（1x1 时曾死循环）。全量重抽 261 图标验证通过。 |
| 2.3.0 | 2026-12-16 | **minor：官方物品图标抽取能力**。新增 `references/official-item-icons.md` + `scripts/extract_official_icons.py`：从游戏自带 `inventoryimages*.tex` 按 prefab 抽 PNG/WebP + 中英名索引，`--scan <mod目录>` 自动扫代码涉及的官方 prefab（实测 10 mod 命中 261 个、0 失败）；记录 KTEX 垂直翻转、UV 的 V 取反、mip 数据起点、基础图集在 zip 外四个坑，中英名只取 `dst-item-names.md` 第 1 节。SKILL.md 工作流与资源索引已接入。 |
| 2.2.4 | 2026-12-08 | **patch：落柱/AOE 误拆建筑坑**。`verified-api-calls.md` §65 增熊皮判据变体（CANT 含 structure/ignorewalkableplatforms + CHOP/DIG/HAMMER/MINE ONEOF），`pitfalls.md` 记录宽判据误拆建筑与船平台、必须独立一遍 FindEntities；hcane 6.9.1 无头实测对照证据。 |
| 2.2.3 | 2026-12-08 | **patch：仓库镜像自动提交闭环**。维护 skill 的固定流程新增「同步仓库镜像并提交」步骤：`python tools/sync_expert_team.py` 默认同步后自动 git 提交（只带专家团/同步脚本/hook/README），`--no-commit` 供 hook 防递归，`--check` 核对落后。 |
| 2.2.2 | 2026-12-08 | **patch：客户端 RPC 注册坑**。`pitfalls.md` 记录 `AddClientModRPCHandler` 只写在客户端块会导致专服 `CLIENT_MOD_RPC[ns]` 缺失、服务端 `GetClientModRPC` 在 `networkclientrpc.lua:1977` 崩服；正解是两端注册 + handler 内判端别 + pcall 兜底。含 hslot 5.8.1 → 5.8.2 真实崩溃与回归证据。 |
| 2.2.1 | 2026-12-08 | **patch：新增加载期时序坑**。`pitfalls.md` 记录 modmain 顶层访问 `GLOBAL.TheWorld.ismastersim` 会崩（hslot 5.8.1 实测），端别判定必须放到函数/回调运行时；该坑静态配平检查查不出，必须跑专服加载。 |
| 2.2.0 | 2026-12-08 | **minor：新增地图图标与选点参考**。吸收用户下载的 dst-mod-engineering 全文库：`references/map-markers-and-selection.md`（光标/世界坐标互转、确认只发 X,Z 服务端复验、权威端 `globalmapicon` 长期标记与 CLASSIFIED/tracker icon must tags），用于诊断「服务端全图可传送、客户端光环远处消失」，给出三种修法与客户端实测门槛；SKILL resources 接入。 |
| 2.1.1 | 2026-12-08 | **patch：吸收 dst-mod-engineering 实测结论**。`verified-api-calls.md` §102 记录 Windows 免 token 无头专服启动（`-offline` + `offline_cluster` + `dedicated_lan_server`、工作目录必须 bin64）、TEST 脚本契约、服务端 container 无 GetItems；`pitfalls.md` 新增「全局抬高 MAXITEMSLOTS 把每个容器 netvar 池放大 20×」与无头启动两坑。hslot 160 格实测确认容量与 Lua 逻辑正常，卡顿源于复制结构膨胀。 |
| 2.1.0 | 2026-12-08 | **minor：新增验证等级与专服测试模板**。`dst-mod-dev` 增加 `references/verification-ladder.md`（7 级证据表：源码/静态/Lua 合约/专服启动/专服定向行为/独立客户端+专服/视听，各级能证明与不能替代、DST 落地映射、选级原则）与 `scripts/dedicated_test_template.bat` / `.sh` / `dedicated_test_commands.txt`（无头专服启动 + 固定控制台命令）。SKILL/agent 工作流接入按行为选级、存档实测重启、用户存档只读；agent frontmatter 补齐两个 skill 声明。 |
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
- 按改动行为选验证等级（源码/静态/合约/专服/客户端/视听），附无头专服与固定命令模板
- 地图图标与选点：区分服务端全图能力与客户端可见性，诊断悬停光环远处消失、传送仍可用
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
