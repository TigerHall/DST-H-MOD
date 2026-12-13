# DST-H-MOD

《饥荒联机版》(Don't Starve Together) 模组开发仓库：9 个自研 mod 的 Lua 源码、官方源码与工坊参考索引，以及一份随仓库同步的「饥荒模组专家」知识包（`专家团/`）。AI 打开仓库即可从 `AGENTS.md` → 本文件 → `专家团/README.md` 找到可用专家、skill 和全部参考路径。

## 仓库用途

- **维护自研 mod**：`modinfo.lua`（元数据/配置）+ `modmain.lua`（钩子/逻辑）+ `scripts/`（prefab / component / widget）。
- **沉淀可复用知识**：踩坑库、已验证 API、代码模板、官方中文物品名、官方源码索引、90+ 工坊参考 MOD。
- **专家团随包走**：权威专家包更新后同步进仓库，离线也能查到完整专家/skill 文档。

## 目录速览

| 路径 | 内容 | AI 先看 |
|---|---|---|
| `专家团/` | 专家包镜像 + AI 索引（自动生成） | `专家团/README.md` |
| `行走手杖优化/` 等 9 个目录 | 可直接进游戏的 mod 目录 | 对应 `modmain.lua` |
| `docs/` | UI 设计对比、实现记录、工坊介绍 | 按文件名取用 |
| `参考代码/` | 官方源码索引、工坊 MOD 名单与同步脚本 | `参考代码说明.md`、`MOD名单.md` |
| `tools/animation/` | 动画图集生成器与产物（不进 mod 目录） | `OFFICIAL_TOOLS_EXPERIENCE.md` |
| `tools/sync_expert_team.py` | 专家团 → 仓库同步工具 | `--help` |
| `.workbuddy/memory/` | 项目长期笔记与按日日志 | `MEMORY.md` |

> `setup-junctions.ps1` 用于把 mod 目录联接到游戏 `mods/`；改仓库即改游戏侧，无需手工复制。

## 专家与 Skill（AI 可调用）

| 类型 | 名称 | 入口 | 用途 |
|---|---|---|---|
| 专家 | 饥荒模组专家 `dst-mod-expert` v2.2.4 | `专家团/dst-mod-expert/agents/dst-mod-expert.md` | API 速查、踩坑避雷、验证等级选型、崩溃排查 |
| Skill | `dst-mod-dev` | `专家团/dst-mod-expert/skills/dst-mod-dev/SKILL.md` | 写/改/调 mod 的主工作流与全部 references |
| Skill | `专家包版本管理与上传避坑` | `专家团/dst-mod-expert/skills/专家包版本管理与上传避坑/SKILL.md` | 专家包升版同步、工坊上传核对 |

**调用方式**

- WorkBuddy：左侧「专家」→「饥荒模组专家」，或在对话中指定该专家；skill 由专家自动加载。
- 其他 AI / 无专家环境：把上表 `SKILL.md` 当作指令文件载入，按其中工作流检索 `references/`；`专家团/` 已是完整离线副本。
- 重新安装专家包：在具备平台脚本的环境执行 `register_expert.py <专家包目录>`；升版/打包按维护 skill 的固定流程走。

> ⚠️ **仓库铁律**：写任何 DST API 前先查 `verified-api-calls.md`；改 `modinfo.lua` 必升 `version`，AI 改动只升三段式第三段（诊断改动也升）；`~/Documents/Klei/DoNotStarveTogether/` 只读；mod 目录不留脚本/备份/预览图；写完先跑 `lua_lint.py`；按改动行为选最低足够的验证等级，存档必须实际保存并重启隔离存档。

## 现有 Mod 与示例定位

| 目录 | 版本 | 功能一句话 | 示例定位 |
|---|---|---|---|
| `行走手杖优化/` | 6.9 | 手杖强化：移速/吸血/六色宝石轮盘/自动采摘 | `modmain.lua`；`scripts/widgets/hcane_gem_dial.lua`；`scripts/prefabs/*_fx.lua`（特效 prefab） |
| `格子优化/` | 5.8 | 无限格子、六色月眼口袋容器、大容器滚动 UI、地图传送 | `modmain.lua`（RPC ≈1225 行、地图跳 ≈1722 行）；`scripts/widgets/hslot_*`；`scripts/prefabs/hslot_container.lua` |
| `背包优化/` | 1.9 | 背包兼护甲/反伤/保暖回SAN、自动拾取、无限堆叠 | `modinfo.lua`（双语长 description 范本）；`modmain.lua` |
| `零食优化/` | 0.2 | 冬季/万圣节零食属性翻倍 | `modinfo.lua`（最小 mod 起点）；`modmain.lua` |
| `水中木优化/` | 2.8 | 水中木发光、作物夜长、恒温回SAN、粘液施肥 | `modmain.lua`；`scripts/prefabs/OceanTree_light.lua` |
| `茶几优化/` | 1.6 | 茶几防 BOSS 破坏、鸟笼永久、舔盐块无限耐久 | `modmain.lua` |
| `离线物品回收/` | 1.0 | 玩家离线托管物品，超期生成归还箱 | `scripts/prefabs/hh_offlinevault.lua`、`hh_returnchest.lua` |
| `制图桌回收/` | 2.1 | 擦除纸张解锁重制配方、随机蓝图 | `scripts/components/hmod_carto_erased.lua` |
| `让我看看/` | 0.9.2 | HSee 便携查看器：右键目标查看并交换其装备/物品（图标为 cutless 猴子短刀实体；mods 目录联接名 hsee） | `scripts/prefabs/hsee.lua`；`modmain.lua`（containers.params.hsee） |
| `实验代码/` | 0.9.1 | 测试用 mod，`modinfo.lua` 内置 PUA 图标速查表（HSee 的原始实验记录，保留） | `modinfo.lua`；`scripts/prefabs/hsee.lua` |

## 写新 mod：结构与参考

**最小骨架**（生成器/工具一律放 `tools/`，不放 mod 目录）：

```
新Mod/
├── modinfo.lua    # name / version / api_version / dst_compatible / 配置项
├── modmain.lua    # env → config → PrefabFiles/Assets → PostInit → RPC
├── modicon.tex / modicon.xml
└── scripts/       # prefabs/ · components/ · widgets/
```

**典型调用结构**（服务端逻辑用 `ismastersim` 隔开，客户端 UI 用 `AddClassPostConstruct`）：

```lua
GLOBAL.setmetatable(env, { __index = function(t, k) return GLOBAL.rawget(GLOBAL, k) end })
local config = { feature = GetModConfigData("feature") }

AddPrefabPostInit("cane", function(inst)
    if not TheWorld.ismastersim then return inst end
    -- 已验证 API 从 references/verified-api-calls.md 直接抄
end)
```

**按需求查参考**（路径均相对 `专家团/dst-mod-expert/skills/dst-mod-dev/`）：

| 要做的事 | 先读 | 仓库里的现成例子 |
|---|---|---|
| 配置项 / 双语 description | `references/code-templates.md` | `零食优化/modinfo.lua`、`背包优化/modinfo.lua` |
| API 调用 / 常量 | `references/verified-api-calls.md` → `api-quick-reference.md` | `格子优化/modmain.lua` |
| UI 图标、文字叠加 | `code-templates.md`、`dst-icon-glyphs.md`、`dst-pua-glyphs.md` | `行走手杖优化/scripts/widgets/`、`实验代码/modinfo.lua` |
| 大容器滚动 UI | `references/large_container_ui.md` | `格子优化/scripts/widgets/hslot_official_scroll.lua` |
| RPC / 服务端验证 | `references/code-templates.md` | `格子优化/modmain.lua` 月眼解锁 RPC |
| 地图点击传送 | `references/verified-api-calls.md`（`map_only`） | `格子优化/modmain.lua` ≈1722 行 |
| 崩溃排查 | `client-log-triage.md` + `scripts/log_triage.py` | 只读 DST 日志，先核对 Version |
| 写完静态检查 | `static-check.md` + `scripts/lua_lint.py` | 任意 `modmain.lua` |
| 按改动选验证等级 | `references/verification-ladder.md` | `scripts/dedicated_test_template.bat` / `.sh` + `dedicated_test_commands.txt`（专家团内，无头专服/固定命令） |
| 地图图标 / 选点 / 光环远近 | `references/map-markers-and-selection.md` | `格子优化/modmain.lua` 悬停光环 + 服务端 `DoMapTeleport` |
| 动画图集 | `official_animation_pipeline.md` | `tools/animation/` |

```bash
# 写完自检（零依赖）
python 专家团/dst-mod-expert/skills/dst-mod-dev/scripts/lua_lint.py <mod>/modmain.lua
```

## 同步专家团

权威源是本机 `~/.workbuddy/plugins/marketplaces/my-experts/plugins/dst-mod-expert/`。修改专家包后：

```bash
python tools/sync_expert_team.py            # 镜像到 专家团/、重建索引，并自动 git 提交
python tools/sync_expert_team.py --no-commit # 只同步不提交（hook / 手动调试用）
python tools/sync_expert_team.py --check    # 提交前/CI 核对是否落后（退出码 1=有差异）
python tools/sync_expert_team.py --install-hook  # 可选：每次提交前自动同步并暂存
```

自动提交只带 `专家团/`、同步脚本、hook、根 `README.md` 与 `.gitignore`，**不动工作区其他改动**；无变更时跳过提交。
pre-commit hook 调用时带 `--no-commit`，不会在提交过程里递归提交。

`专家团/README.md` 与 `专家团/.sync_manifest.json` 由脚本生成，不要手改；hook 通过 `core.hooksPath=tools/git-hooks` 启用。

## 其他工具

- `参考代码/update_official_source.py`：从游戏 `scripts.zip` 同步官方源码（大文件不入库，按需重拉）。
- `参考代码/sync_workshop_mods.py`：工坊 MOD 只读索引/按需复制；用 `MOD名单.md` 查 ID。
- `参考代码/DST-MOD-ENGINEERING-参考.md` + `dst_modtest.py`：外部工程知识库索引与隔离无头专服测试器快照（含出处/许可）。
- `tools/animation/`：TextureConverter/Viewer 流程与序列帧生成（产物进 mod/anim，工具留此处）。
- `.workbuddy/memory/MEMORY.md`：跨会话必守的项目结论与踩坑记录。
