---
name: 专家包版本管理与上传避坑
description: 饥荒模组专家包（dst-mod-expert）自身的维护与导出避坑清单。当需要修改专家包内的 agent/skill 文档、新增或删除技能、升版、同步 cache、执行校验/注册/打包，或要把 DST mod 上传到 Steam 创意工坊时使用。要点：改权威源→升版→全量同步 cache→validate→register→package 的固定顺序；新增 skill 按 major 升版；平台质检会扫描文档引用的资源文件并要求真实存在；DST 工坊上传会打包整个 mod 文件夹，工具/预览/备份必须抽离到项目通用区。参照长文档编纂台（doc-studio）的「专家团更新与导出避坑」skill 建立。
agent_created: true
---

# 专家包版本管理与上传避坑

## 适用范围

两类维护场景：

1. **专家包自身维护**：改 agent / skill 文档、技能增减、版本号决策、cache 同步、校验注册打包。
2. **DST mod 上传工坊**：mod 目录洁净度、版本与 description 规范、上传前核对。

参照 doc-studio 的「专家团更新与导出避坑」skill 建立，规则对齐平台质检口径。

---

## 第一部分：专家包版本迭代控制

### 1) 版本号规则（写进 `.codebuddy-plugin/plugin.json` 的 `version`）

- `patch`：纠错、措辞调整、小修，行为与包结构不变。例：修一处过时注释、补一条参考链接。
- `minor`：向后兼容的新增能力。例：既有 skill 扩充内容、新增 reference 文档、一组 bugfix。
- `major`：不兼容变更或结构级新增。**新增或删除 skill / agent 一律按 major**。
- 本次新增本 skill，专家版本从 `1.0.0` 升到 `2.0.0`。

### 2) 标准维护流程（顺序固定，不可跳过）

1. **改权威源**：只改 `~/.workbuddy/plugins/marketplaces/my-experts/plugins/dst-mod-expert/` 下的文件，不要先改 cache。
2. **升版**：改 `.codebuddy-plugin/plugin.json` 的 `version`，README「版本记录」表同步加一行（版本/日期/变更/依据）。
3. **同步 cache**：新建 `~/.workbuddy/plugins/cache/my-experts/dst-mod-expert/<新版本>/`，从改后权威源完整拷入；
   用关键文件 md5 核对权威源 / cache 一致。cache 旧标记文件（`.orphaned_at` 等）属缓存机制产物，不要拷。
4. **同步仓库镜像并提交**：在项目根跑 `python tools/sync_expert_team.py`；脚本把权威源镜像到
   `专家团/`、重建 AI 索引，并**默认自动 git 提交**（只带 `专家团/`、同步脚本、hook 三个路径，
   不动工作区其他改动，无变更跳过）。用 `--no-commit` 可只同步不提交（pre-commit hook 已带此参数，
   避免提交过程递归）；提交前用 `--check` 核对镜像是否落后。
5. **validate**：`validate_expert.py <权威源>` 必须 ✅ 且退出码 0。
6. **register**：`register_expert.py <权威源>` 必须 ✅；`marketplace.json` 的版本号由 register 自动写入，不手改。
7. **package**：`package_expert.py <权威源> <输出目录>` 导出 zip。
8. **核验 zip**：拆包确认 `plugin.json` 是新版本、新增 skill 目录与 `SKILL.md` 在内、无幽灵资源引用。

> 脚本 `validate_expert.py` / `register_expert.py` / `package_expert.py` 由平台侧提供，
> 本机未必有副本；找不到时按上述顺序在具备脚本的环境执行，或用 README 里记录的
> 手工 `zip -r` 兜底，但必须自行完成 validate 的人工核对项（见下）。

### 3) 平台质检坑（本地 validate 不一定覆盖）

- **文档里的资源引用必须真实存在**：平台质检会扫描文档中出现的 `.js` / `.css` / 脚本文件名并要求包内存在同名文件。
  引用不存在的文件 → 判「内置文件缺失」拒绝通过，即使功能从不需要它。本地 `validate_expert.py` 通常不查这项，
  **本地全绿 ≠ 提交通过**。写文档提到资产文件名前，先 `grep` 全包确认文件真实存在。
- **幽灵引用处置口径**：能力只停留在文档、文件从未落地 → **删引用、如实标注「待实现」，不要为凑数新建空脚本**
  （空脚本会成永久维护负担）。删一处后必须全包检索同类表述，agent 文档 / README / references / 代码注释同步改完。
- **只改权威源不建新版本 cache**：会话仍按旧版本目录加载，看到的是旧内容，误判「改了没生效」。必须建 `cache/<新版本>/` 全量副本。
- **`plugin.json` 的 `skills` 数组漏登记**：新 skill 目录存在也不会被加载；登记后确认目录里有合规 `SKILL.md`
  （frontmatter 至少含 `name`、`description`、`agent_created: true`）。
- **手改 `marketplace.json` 版本号**：register 会覆盖，以 register 输出为准。
- **package 前未 validate**：带错的包也能打出 zip，错误被推到平台质检阶段暴露。顺序固定 validate → register → package。

### 4) 本专家的三副本知识库（改任何参考文档都要同步）

技能 `dst-mod-dev` 的参考文档有三份副本，修改必须三处一致（用 md5 核对）：

1. 用户级主库：`~/.workbuddy/skills/dst-mod-dev/references/`
2. 市场包：`~/.workbuddy/plugins/marketplaces/my-experts/plugins/dst-mod-expert/skills/dst-mod-dev/references/`
3. 缓存：`~/.workbuddy/plugins/cache/my-experts/dst-mod-expert/<版本>/skills/dst-mod-dev/references/`

---

## 第二部分：DST mod 上传 Steam 创意工坊注意事项

### 5) mod 目录必须干净（用户强制铁律）

- **工坊上传会打包整个 mod 文件夹**。生成器、脚本、预览图、中间产物、zip 备份一律不放 mod 目录，
  否则白传且难维护。
- 统一放项目根通用工具区：`tools/animation/`（动画图集相关：`make_rainbow_border.py`、
  `OFFICIAL_TOOLS_EXPERIENCE.md`、`rainbow_out/`、`backups/`）。
- **mod 目录只留游戏实际加载的资源**：`anim/*.zip`、`images/`、`scripts/`、`shaders/`、
  `modinfo.lua`、`modmain.lua`、图标（`modicon.*`）。
- 生成器加 `INSTALL_ZIP` 常量，运行后自动把产物复制到 mod/anim，工具本体留通用区。

### 6) mod 版本管理（改代码必升，否则玩家不同步）

- 改 `modinfo.lua` 必须升 `version`；**AI 改动一律三段式只升第三段**（6.8.16 → 6.8.17），
  两段式仅用户上传前手动收尾，AI 不得写两段式；整体功能升档才动第二段（需用户明确指示）。
- 排查/诊断改动也要升版本：否则日志里分不清加载的是哪版代码。每次改完重开后用
  `log_triage` 核对 `Loading mod: ... Version:` 与磁盘一致。
- `modinfo.description` 风格（用户强制）：第一行只放版本号 `V`..version 独占一行（注意 Lua 长字符串
  `[[` 后第一个换行会被忽略，须显式拼 `"\n"`）；换行后每行以 PUA 饥荒图标开头 + 简短功能点；
  中英双语 `L and (英文) or (中文)`；单行中文 ≤20 字 / 英文 ≤45 字符（详情面板窄，超长会折行）。

### 7) 上传前核对清单

- [ ] mod 目录无 `tools/`、无 `*.bak`、无预览 PNG/GIF、无测试贴图
- [ ] `modinfo.lua` 的 `version` 已升且与本次改动匹配
- [ ] `description` 首行版本号独占、图标短句合规、中英双语一致
- [ ] `anim/*.zip` 是最终产物（哈希与生成器产物一致）
- [ ] 若涉及动画：已用官方 TextureViewer 打开 tex 验证、已进游戏实机看过
- [ ] 新踩的坑 / 新验证的 API 已回写技能库三副本（`verified-api-calls.md` + `pitfalls.md`）
- [ ] 项目日志 `.workbuddy/memory/YYYY-MM-DD.md` 已记录本次改动
