# AGENTS.md — AI 必读

本仓库是《饥荒联机版》(DST) 模组开发仓库。处理任何 mod 代码前按此顺序读：

1. [README.md](README.md) → [专家团/README.md](专家团/README.md)：仓库用途、目录、可调用的专家/skill 与入口文件。
2. 写任何 DST API 前先查 `专家团/dst-mod-expert/skills/dst-mod-dev/references/verified-api-calls.md`，再查同目录 `pitfalls.md` / `code-templates.md`。
3. 不确定物品中文名 → `references/dst-item-names.md`（不要猜 prefab key）。
4. 报崩溃先跑 `python 专家团/dst-mod-expert/skills/dst-mod-dev/scripts/log_triage.py --all-logs`，核对日志 `Version:` 与磁盘一致；`~/Documents/Klei/DoNotStarveTogether/` **只读**。
5. 写完先跑 `python 专家团/dst-mod-expert/skills/dst-mod-dev/scripts/lua_lint.py <文件>`（零依赖）。
6. 改 `modinfo.lua` 必升 `version`：AI 改动只升三段式第三段，诊断改动同样升。
7. mod 目录保持干净：生成器、脚本、备份、预览图放 `tools/animation/`，不要放进 mod 目录。
8. 按改动行为选最低足够的验证等级：`专家团/dst-mod-expert/skills/dst-mod-dev/references/verification-ladder.md`；存档要实际保存并重启隔离存档，Windows 控制台 stdin 管道需实测。
9. 专家包更新后跑 `python tools/sync_expert_team.py`；提交前 `--check` 确认镜像未落后。

可用专家：`dst-mod-expert`（饥荒模组专家）；可用 Skill：`dst-mod-dev`、`专家包版本管理与上传避坑`。调用方式详见 `专家团/README.md`。
