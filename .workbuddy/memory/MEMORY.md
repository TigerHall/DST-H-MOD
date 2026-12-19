# DST-H-MOD 项目记忆

## 铁律（跨会话必守）

### DST API 调用
- 写任何 DST API 前先查 `~/.workbuddy/skills/dst-mod-dev/references/verified-api-calls.md`（已验证写法），命中直接抄；查不到再翻 `api-quick-reference.md`
- **新写的 API 一律用无头端测试**（用户 2026-12-13 明确要求）：凡新增/改动 API 调用，写完先用 `参考代码/dst_modtest.py` 跑无头专服 TEST 断言，不要只靠 lua_lint/源码核对交付；测试脚本放 `.workbuddy/tmp/`，断言覆盖入口+关键分支，通过后再回写文档
- 每验证成功一个新 API、每踩一个新坑 → 当场回写 `verified-api-calls.md` + `pitfalls.md`（技能三副本同步）。专家 agent 定义与三份 SKILL.md 均已写入此规则

### 版本管理
- 改 `modinfo.lua` 必须升 `version`，否则玩家不同步
- **AI 改动一律三段式只升第三段**（2.4→2.4.1，6.0.1→6.0.2）；两段式仅用户上传前手动收尾，AI 不得写两段式
- 整体功能升档才动第二段（需用户明确指示）
- **排查/诊断改动也要升版本**（用户明确要求）：否则日志里分不清加载的是哪版代码，无法确认诊断是否生效。每次改完都升，重开后先用 `log_triage` 核对 `Loading mod: ... Version:` 与磁盘一致

### 数据只读
- `~/Documents/Klei/DoNotStarveTogether/` 是存档/用户数据根目录，**只读**，不得写/移/删；排查结论写项目 `.workbuddy/memory/`

### 诊断日志工作流（用户 2026-12-19 明确要求）
- **诊断开关默认保持打开**：AI 测试/排查时直接打开诊断（如 `HH_FORCE_DIAG=true`），不要让用户自己去改代码开关
- **日志 AI 自己读**：诊断输出由 AI 直接读 `client_log.txt` / server log，不要让用户复制日志发来；用户只负责"测试 + 反馈现象（截图/症状）"
- **存档上传时才关**：只有当用户明确说"要存档/上传"时，才把诊断开关关掉（避免诊断输出污染正式版）
- 诊断输出要节流（如每 2s 一次）+ 带版本标记（如 `LO=1`），防止刷屏（曾一次刷 19 万条）

### modinfo description 风格（用户强制，所有 mod 通用）
- **第一行只放版本号**（`V`..version），独占一行；**换行后**每行以 PUA 饥荒图标开头 + 简短功能点（一行一个功能）
- 中英双语 `L and (英文) or (中文)`，两边版本号 + 同一套图标；图标用 U+F0000 段（查 `dst-icon-glyphs.md`，不猜）
- ⚠️ Lua 长字符串 `[[` 后紧跟的第一个换行**会被忽略** → 想让版本号独占一行必须显式拼 `"\n"`：
  `("V"..version.."\n"..[[\n󰀁 ...]])`，否则版本号会和第一行图标挤在一起
- 收尾常用两行：`所有功能均可单独开关 󰀏` / `所有能力都有饥饿代价 󰀎`（按 mod 实际取舍）
- **单行长度控制（用户强制）**：DST 模组详情面板窄，功能点一行只写简短介绍即可，**中文 ≤ 20 字 / 英文 ≤ 45 字符**；超长会折行成两三行很难看。细节删掉或拆成第二条短句，别堆在一行（如「右键检查眼骨/星空/月眼：切换自动拾取+右下角灯泡炫彩，存本体重登保持」过长 → 「右键月眼/眼骨/星空：自动拾取，存本体」）

## 项目结构
- GitHub ↔ DST `mods/` 用 `mklink /J` 联接，改即同步
- **⭐ mod 目录保持干净（用户强制）**：Steam 创意工坊上传会打包整个 mod 文件夹。
  生成器/脚本/预览图/中间产物/zip 备份**一律不放 mod 目录**，统一放项目根通用工具区
  `tools/animation/`（动画图集相关：make_rainbow_border.py、OFFICIAL_TOOLS_EXPERIENCE.md、
  rainbow_out/、backups/）。mod 目录只留游戏实际加载的资源（anim/*.zip、images/、scripts/、modinfo/modmain）。
  hcane 已于 6.8.16 后把 tools/ 与 anim/*.bak 全部抽离到 `tools/animation/`。
- **官方工具做动画图集**：流程/参数/UV 提取/Python vs CSS 结论见技能
  `references/official_animation_pipeline.md`（三副本同步），做动画前先读。
- 模块：`hcane`=行走手杖 | `hslot`=格子优化 | `hfood`=零食 | `htree`=水中木 | `htable`=茶几 | `hpack`=背包 | `hh`=实验 | `hreturn`=离线回收 | `hpaper`=制图桌回收
- 代码风格：`AddPrefabPostInit`+闭包、`local config={...}`、定时任务 `onremove` 清理
- 配置项仅 Boolean（`addConfig()`）/ Multi-option（`options`）；改配置必升 version

## 技能 / 专家 / 工具
- 技能 `dst-mod-dev`（用户级 `~/.workbuddy/skills/dst-mod-dev/`）：`pitfalls.md`（用户级 72 / 市场包 41 / 缓存 37 条，3 套编号）、`code-templates.md`、`api-quick-reference.md`、`mod-patterns.md`、`verified-api-calls.md`（15 节）、`dst-icon-glyphs.md`、`large_container_ui.md`（9 章）、`dst-item-names.md`（官方中文对照：2841 物品名 + 970 配方描述）、`client-log-triage.md`、`scripts/log_triage.py`
- **遇到未知物品中文名先查 `references/dst-item-names.md`**（grep 中文找 key / grep key 找中文），不要猜；已写进专家定义 + 三份 SKILL.md
- 三副本：用户级主库 / 市场包 `my-experts/plugins/dst-mod-expert/skills/` / 缓存 `plugins/cache/my-experts/dst-mod-expert/1.0.0/skills/`
- 专家 `dst-mod-expert`：`~/.workbuddy/plugins/marketplaces/my-experts/plugins/dst-mod-expert/`，左侧「专家」入口
- **专家包版本管理**（参照 doc-studio 的「专家团更新与导出避坑」skill）：`dst-mod-expert` 现有 skill
  「专家包版本管理与上传避坑」（专家自身 2.0.0，2026-12-07 从 1.0.0 major 升版新增）。
  铁律：改权威源→升 plugin.json 版本（新增 skill=major）→README 版本表加行→全量同步 cache 新版本目录
  （md5 核对）→validate→register→package→核验 zip。新增 skill 必须登记 plugin.json 的 skills 数组。
  平台质检扫描文档里的 `.js`/`.css` 资源引用要求真实存在（本地 validate 不查这项）；`.py` 命令名不受此限。
  权威源只改 marketplaces/my-experts，cache 同步到 `plugins/cache/my-experts/dst-mod-expert/<版本>/`。
- **崩溃排查**：报崩溃先跑 `python scripts/log_triage.py [--mod hslot] [--all]` 切最近一轮会话，别修已修复的旧 bug
- 日志两处：`client_log.txt` + `backup/client_log/client_log_<时间戳>.txt`（DST 启动归档上一份）；专用服务器 `Cluster_N/Master|Caves/server_log.txt`；本地开服另有 `~/Documents/Klei/DoNotStarveTogether/{master,caves}_server_log.txt`（掉线先查 caves 日志，客户端可能零报错）
- 官方源码更新：`scripts/update_official_source.py`（CRC 比对 scripts.zip，只同步 .lua，自动备份/回滚）
- 工坊参考：只读 `C:/Program Files (x86)/Steam/steamapps/workshop/content/322330/<ID>/`，名单 `参考代码/MOD名单.md`；`--id <ID> --copy` 才复制。地标传送优先查 workshop `3638290455`

## hslot 核心技术（v3.8.10，实测稳定）
- **月眼空间开关**：客户端 `SendModRPCToServer(MOD_RPC["hslot_pocket"]["toggle"], key)` → 服务端 `TogglePocketDimensionChest(player,key)`（`container:Open/Close(viewer)`）；蓝眼专用 `toggle_blue`
- **大容器 UI**：完整流程见技能 `references/large_container_ui.md`（9 章）。扩容抬 `containers.MAXITEMSLOTS`（两端顶层、SetPristine 前）
- 挂载链：`containerroot.parent` → `hslot_vault_root`（`SetScale(GetHUDScale())` + hook `SetHUDSize`）→ 面板（不设锚点不缩放）→ gridroot(0.6)
- 换皮：劫持 `ContainerWidget.Open`，**绝不 Hide widget**（否则 Shift 转移/制作材料失效），只藏内容；格子用官方 `InvSlot`（ItemTile 空格会崩）
- 布局：面板 440×420（10列×6行）；`peek_height=0` 且**绝不传 `peek_percent`**；gridroot (0,-6)；`scrollbar_height_offset=-50`
- **拖动三件套**：① world_scale 动态测量（临时挪 10 单位量差值）② 起始快照 delta×world_scale ③ 命中判定直接 `abs(loc.x)`，不再减 `GetPosition()`
- 中键复位：用 `IsMouseOverPanel()` 命中判定复位鼠标所在面板；⚠️ 别用 `active_list==self` 门禁（多面板同开时只认最后打开的，别的面板按中键没反应=失效）
- **UI 出屏处理铁律（用户强制，所有 UI 通用）**：`IsCenterOffScreen()` 检出后**直接回屏幕正中 (0,0)**，不回默认/象限位置（默认位置在某些分辨率也可能看不到）；存盘偏移 = `0 - DefaultPos()` 保证下次打开仍在正中。检出时机=打开首帧 + EndDrag 松手各查一次，不在 move 里查
- **月眼地图揭示**：`player_classified.revealmapspot_*` + `OnRevealMapSpotEvent` → `MapExplorer:RevealArea`；room 型用 `TheWorld.topology`，entity 型用 `TheSim:FindEntities`（仅显式 AddTag）
- **地图传送**：`map_only` action + `maponly_checkvalidpos_fn`（客户端 GetActionPoint+FindEntities，绝不读 `globalmapicon._target`）；客户端 `ScreenFade` + 服务端 RPC 直接 Teleport；弃用 `pocketwatch_warpback`
- **UIAnim 坑**：Widget/UIAnim 无 `SetAlpha`/`DoTaskInTime`/`IsValid`，显隐只用 `Show/Hide`，用 `self.inst`；图标着色用 `image:SetTint()`，`AnimState:SetMultColour` 对 UI 无效
- **HUD 轮盘防穿透（v4.4.1）**：绝不用 `SetModFocus`（连 WASD 一起禁）；hook `PlayerController:OnControl` 只在鼠标命中轮盘时吞 PRIMARY/SECONDARY，见 verified-api-calls.md §15
- **hcane 落柱 workable 判据（6.9.1）**：熊皮同款 CANT(含 structure/ignorewalkableplatforms/ancienttree)+ONEOF(CHOP/DIG/HAMMER/MINE)，独立一遍 FindEntities，别塞主伤害循环；神话书说宽判据会误拆建筑/船平台（无头对照实证），见 verified-api-calls.md §65
- **整理容器防崩服（v4.4.1）**：`RemoveItemBySlot` 会经 ClearOwner 触发第三方 owner setter hook；失效物品（`valid:false` / `replica.inventoryitem==nil`）跳过 OnRemoved，直接清槽 + `PushEvent("itemlose")`，有效物品 pcall 兜底
- **进图自动解锁（v4.4.1）**：服务端 `AddPrefabPostInit("player")` 延迟 1 秒扫描 `inventory:FindItem` 命中的实物月眼，自动写 UNLOCK_DATA + 同步 netvar，不用点灰宝石
- 内置图标字形有**两套**：`dst-icon-glyphs.md`（`\243\176\128\xxx` U+F0000 段，50 条物品图标）+ `dst-pua-glyphs.md`（`\238\xxx\xxx` U+E000-E51B，179 条控制图标，strings.lua；鼠标左/右/中键=E100/E101/E102）。都三副本同步；「图标+数字」拼同一个 Text

## 仓库文档 / 专家团镜像（2026-12-08 建立）
- 根目录 `AGENTS.md`（AI 必读入口）→ `README.md` → `专家团/README.md`（自动生成索引）三级发现链
- 权威专家包 `~/.workbuddy/plugins/marketplaces/my-experts/plugins/dst-mod-expert/` → `tools/sync_expert_team.py` → 仓库 `专家团/dst-mod-expert/`；SHA-256 清单 `.sync_manifest.json`，`--check` 退出码 1=落后
- 专家包现为 **v2.2.4**：新增验证等级 `references/verification-ladder.md`、地图图标选点 `map-markers-and-selection.md`、无头/固定命令专服模板；`verified-api-calls.md` §102 记录免 token 无头启动。写/测 mod 按改动行为选最低足够验证级，存档须实际保存并重启隔离存档
- **客户端 RPC handler 必须两端注册**（hslot 5.8.1 崩服坑）：只写在 `if not IsDedicated()` 里会让专服 `CLIENT_MOD_RPC[ns]` 为 nil，服务端 `GetClientModRPC` 在 networkclientrpc.lua:1977 崩服；正解 = 判空后两端注册 + handler 内判端别 + pcall 兜底。客户端日志常无 LUA ERROR，必须查 master_server_log.txt
- **本机无头测试可用**：`bin64/dontstarve_dedicated_server_nullrenderer_x64.exe -offline -console ...`，必须工作目录 bin64 + `offline_cluster=true` + `dedicated_lan_server=true`；`offline_mode=true` 不够（E_INVALID_TOKEN）。隔离测试器 `参考代码/dst_modtest.py`（来自 dst-mod-engineering，非商业许可）可快照 mod/跑 TEST 断言/自动清理
- **hslot 160 格根因**：容量与 Lua 正常（实测填满 160 格 ~0.000s）；全局抬 `containers.MAXITEMSLOTS` 到 160 使每个 `container_classified` 的 net_entity 池从 8 变 160（20×），客户端卡顿来自复制结构膨胀，不是 UI；根治需避免全局抬上限
- 地图传送光环远距离消失：客户端按 prefab 名 `TheSim:FindEntities` 找真实实体，远处实体不在客户端 sim；官方用 must tags `CLASSIFIED/globalmapicon/vaultorbteleportdestinationtrackericon` 的 classified 图标实体（mapscreen.lua:15/1142）。推荐修法是地图打开时服务端下发可传送目标坐标列表，客户端只按坐标画环（顺便消除两份目标清单漂移）；`MiniMapEntity:GetIcon()` 未在 scripts.zip 暴露，别盲写
- 专家包 skill 有 2 个（`dst-mod-dev`、`专家包版本管理与上传避坑`），agent frontmatter 已补齐两者声明
- 改专家包后跑 `python tools/sync_expert_team.py`：默认同步后**自动 git 提交**（只带专家团/脚本/hook/README/.gitignore，无变更跳过）；`--no-commit` 只同步不提交；hook 已带该参数防递归。可选 `--install-hook` 启用提交前同步+暂存（本机尚未启用）
- `专家团/` 与 `专家团/README.md` 都是生成物，不要手改；README/AGENTS.md 是手写

- **hh 鱼塘 v0.9.47（2026-12-20）**：展示体=官方 prefab 本体不改尺寸（不 SetScale）、FX 标签防拾取；保留官方 SG 音效/动画，用 `GLOBAL.Class(GLOBAL.Brain)`+官方 `Wander` 限界小脑 + 官方 locomotor 驱动（海鱼必须 `pathcaps=nil`）；鸟 SGbird 包 `sg.GoToState` 拦 flyaway；鱼彩色单鱼（层 LAYER_BACKGROUND sort2）：小鱼 OverrideSymbol *_water→彩色符号（缺件借 oceanfish_small_1/9）；中鱼水下帧只有蓝色剪影（彩色帧是离水姿态，换帧必错位）→ HideSymbol 隐藏本体渲染 + `hh_pond_fishfx`（居中 bank `hh_fish_swim` 的 fish_idle + AddOverrideBuild 真实 build）0.05s 跟随；淡水鱼/鳗同用 `hh_fish_swim` fish_idle。生成器 `tools/animation/hh_fish_assets_gen.py` 只产 `hh_fish_swim.zip`。萤火虫必须保留 playerprox（只清回调+Stop，0.25s 守卫压回常亮），移除会崩 fireflies.lua:126。鱼身统一加淡蓝半透明水下滤镜（SetMultColour 0.70/0.86/1.0/0.80，覆盖小鱼本体+中鱼 fx+淡水鱼 fx，`HH_POND.FISH_WATER_TINT` 可调）；池塘本体 Transform scale=1.5（Light 1.35/_dd_rad 6.9/DeploySmart 3/摆放预览 scale1.5），活动范围 DISPLAY 5.25/AIR 5.85、摆放净空 6.9，生物实体尺寸仍不变；蒙版 FISH_WATER_TINT={0.52,0.76,1.0,0.76}（alpha 0.64→0.76 减透明）；展示体按黄金角扇区锚点分散（锚点 0.42~0.74R）、局部巡游（Wander home=锚点, maxdist .32R, wander_dist .24R）；触边改用 locomotor:GoToPoint 自然走回（不瞬移，官方 walk/run 动画音效）。细节见 verified-api-calls §144-§151。

## 详细历史
- 日志见 `.workbuddy/memory/2026-*.md`（按日归档），本文件只保留跨会话必用结论。
