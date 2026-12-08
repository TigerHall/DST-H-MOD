# 专家团（AI 必读入口）

> 本目录由 `tools/sync_expert_team.py` 自动生成，请勿手改；改权威源后重跑同步。
> 权威源：`~/.workbuddy/plugins/marketplaces/my-experts/plugins/dst-mod-expert/`
> 镜像版本：**2.2.3** ｜ 同步时间：2026-12-08 21:28:41 ｜ 文件数：28

## 可调用的专家

| 专家 | 说明 | 入口文件 |
|---|---|---|
| 饥荒模组专家 / `DST Mod Expert` | 精通饥荒模组开发，掌握815组件源码与90+社区MOD，提供API速查、踩坑避雷与代码模板。 | `dst-mod-expert/agents/dst-mod-expert.md` |

## 可调用的 Skill

| Skill | 入口 | 何时用 |
|---|---|---|
| `dst-mod-dev` | `dst-mod-expert/skills/dst-mod-dev/SKILL.md` | 写/改/调 DST mod 的主技能：已验证 API、踩坑库、代码模板、物品中文名、崩溃日志排查、官方源码索引。 |
| `专家包版本管理与上传避坑` | `dst-mod-expert/skills/专家包版本管理与上传避坑/SKILL.md` | 专家包升版/同步/校验/打包流程，以及 Steam 工坊上传前的目录洁净与版本规范。 |

## 写 DST 代码前先读（按需求取用）

| 文件 | 用途 |
|---|---|
| `dst-mod-expert/skills/dst-mod-dev/references/verified-api-calls.md` | 写任何 DST API 前先查，命中直接抄 |
| `dst-mod-expert/skills/dst-mod-dev/references/pitfalls.md` | strict 模式 / UI / 网络 / 组件已知坑 |
| `dst-mod-expert/skills/dst-mod-dev/references/code-templates.md` | modmain / modinfo / UI / RPC 即用模板 |
| `dst-mod-expert/skills/dst-mod-dev/references/dst-item-names.md` | 中文物品名 → prefab key，别猜 |
| `dst-mod-expert/skills/dst-mod-dev/references/large_container_ui.md` | 大容器滚动 UI 完整流程 |
| `dst-mod-expert/skills/dst-mod-dev/references/official_animation_pipeline.md` | 用官方工具做动画图集 |
| `dst-mod-expert/skills/dst-mod-dev/scripts/lua_lint.py` | 写完先跑零依赖静态检查 |
| `dst-mod-expert/skills/dst-mod-dev/scripts/log_triage.py` | 报崩溃先切最近一轮日志（只读存档） |

## 怎么调用

- **WorkBuddy**：左侧「专家」→「饥荒模组专家」，或在对话中说明使用该专家；
  skill 由专家自动加载，也可直接把上表 `SKILL.md` 作为指令文件载入。
- **其他 AI / 无专家环境**：先读 `../README.md` 与 `dst-mod-expert/skills/dst-mod-dev/SKILL.md`，
  再按其中工作流查 references；本目录就是可离线检索的完整知识包。
- **重新安装专家包**：在具备平台脚本的环境执行 `register_expert.py <专家包目录>`；
  升版/同步/打包走 skill「专家包版本管理与上传避坑」的固定流程。

## 同步

```bash
python tools/sync_expert_team.py             # 权威源 → 仓库镜像 → 自动 git 提交（默认）
python tools/sync_expert_team.py --no-commit # 只同步不提交（hook/手动调试）
python tools/sync_expert_team.py --check     # CI/提交前核对是否落后
python tools/sync_expert_team.py --install-hook  # 每次提交前自动同步并暂存
```

> 自动提交只带 `专家团/`、同步脚本、hook、根 `README.md` 与 `.gitignore`，不动其他改动；无变更时跳过提交。
