#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
专家团 → GitHub 仓库同步工具（零依赖，Python 3）

权威源：~/.workbuddy/plugins/marketplaces/my-experts/plugins/dst-mod-expert/
镜像到：<repo>/专家团/dst-mod-expert/，并生成 AI 可读索引 <repo>/专家团/README.md。

用法：
    python tools/sync_expert_team.py              # 同步 + 重建索引 + 写清单
    python tools/sync_expert_team.py --check      # 只比对，不同步（CI / hook 用，退出码 1=有差异）
    python tools/sync_expert_team.py --dry-run    # 只看会改哪些文件
    python tools/sync_expert_team.py --install-hook  # 启用 pre-commit 自动同步（可加 --force）
    python tools/sync_expert_team.py --source X --repo Y  # 自定义路径（测试用）

设计要点：
- SHA-256 逐文件比对，未变动文件不重写；权威源删除的文件同步删除（仅镜像目录内）。
- 索引由脚本生成，AI 打开仓库即可看到「有哪些专家 / skill、先读哪些文件、怎么调用」。
- .sync_manifest.json 记录版本与哈希，--check 可快速判定仓库是否落后于专家包。
"""

import argparse
import hashlib
import json
import os
import re
import shutil
import subprocess
import sys
from datetime import datetime
from pathlib import Path

REPO = Path(__file__).resolve().parents[1]
DEFAULT_SOURCE = (
    Path.home()
    / ".workbuddy/plugins/marketplaces/my-experts/plugins/dst-mod-expert"
)
MIRROR_REL = Path("专家团/dst-mod-expert")
INDEX_REL = Path("专家团/README.md")
MANIFEST_REL = Path("专家团/.sync_manifest.json")
HOOK_REL = Path("tools/git-hooks/pre-commit")
HOOKS_PATH = "tools/git-hooks"

SKIP_DIRS = {"__pycache__", ".git", ".vscode", ".idea"}
SKIP_FILES = {"thumbs.db", "desktop.ini", ".ds_store", ".orphaned_at"}
SKIP_SUFFIXES = {".pyc", ".pyo", ".bak", ".tmp", ".swp"}

SKILL_NOTES = {
    "dst-mod-dev": "写/改/调 DST mod 的主技能：已验证 API、踩坑库、代码模板、物品中文名、崩溃日志排查、官方源码索引。",
    "专家包版本管理与上传避坑": "专家包升版/同步/校验/打包流程，以及 Steam 工坊上传前的目录洁净与版本规范。",
}

READ_FIRST = [
    ("verified-api-calls.md", "写任何 DST API 前先查，命中直接抄"),
    ("pitfalls.md", "strict 模式 / UI / 网络 / 组件已知坑"),
    ("code-templates.md", "modmain / modinfo / UI / RPC 即用模板"),
    ("dst-item-names.md", "中文物品名 → prefab key，别猜"),
    ("large_container_ui.md", "大容器滚动 UI 完整流程"),
    ("official_animation_pipeline.md", "用官方工具做动画图集"),
]


def sha256_file(path: Path) -> str:
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for block in iter(lambda: f.read(1 << 16), b""):
            h.update(block)
    return h.hexdigest()


def collect(root: Path) -> dict:
    """返回 {相对路径: sha256}，跳过缓存/系统垃圾文件。"""
    out = {}
    if not root.exists():
        return out
    for p in sorted(root.rglob("*")):
        if not p.is_file():
            continue
        rel = p.relative_to(root)
        if any(part in SKIP_DIRS for part in rel.parts[:-1]):
            continue
        if p.name.lower() in SKIP_FILES or p.name == MANIFEST_REL.name:
            continue
        if p.suffix.lower() in SKIP_SUFFIXES:
            continue
        out[rel.as_posix()] = sha256_file(p)
    return out


def parse_frontmatter(path: Path) -> dict:
    if not path.exists():
        return {}
    txt = path.read_text(encoding="utf-8", errors="ignore")
    if not txt.startswith("---"):
        return {}
    end = txt.find("\n---", 3)
    if end < 0:
        return {}
    data = {}
    for line in txt[3:end].splitlines():
        m = re.match(r"^([\w-]+):\s*(.*)$", line.strip())
        if m:
            data[m.group(1)] = m.group(2).strip().strip("\"'")
    return data


def read_meta(source: Path) -> dict:
    cfg = source / ".codebuddy-plugin/plugin.json"
    if not cfg.exists():
        cfg = source / "plugin.json"
    if cfg.exists():
        try:
            return json.loads(cfg.read_text(encoding="utf-8"))
        except ValueError:
            pass
    return {}


def build_index(source: Path, meta: dict, synced_at: str, nfiles: int) -> str:
    version = meta.get("version", "(未知)")
    display = meta.get("displayName", {})
    expert_cn = display.get("zh", "饥荒模组专家")
    expert_en = display.get("en", "dst-mod-expert")
    agent_rel = (meta.get("agents") or ["./agents/dst-mod-expert.md"])[0]
    agent_rel = agent_rel.replace("\\", "/").lstrip("./")
    desc = meta.get("displayDescription", {}).get("zh", "") or meta.get("description", "")

    skill_rows = []
    for raw in meta.get("skills", []) or ["./skills/dst-mod-dev"]:
        rel = raw.replace("\\", "/").strip("/")
        if rel.startswith("./"):
            rel = rel[2:]
        skill_dir = source / rel
        fm = parse_frontmatter(skill_dir / "SKILL.md")
        name = fm.get("name") or skill_dir.name
        note = SKILL_NOTES.get(skill_dir.name) or fm.get("description", "")[:110]
        skill_rows.append(
            f"| `{name}` | `dst-mod-expert/{rel}/SKILL.md` | {note} |"
        )

    read_rows = []
    ref_dir = "dst-mod-expert/skills/dst-mod-dev/references"
    for fname, why in READ_FIRST:
        read_rows.append(f"| `{ref_dir}/{fname}` | {why} |")

    return "\n".join(
        [
            "# 专家团（AI 必读入口）",
            "",
            "> 本目录由 `tools/sync_expert_team.py` 自动生成，请勿手改；改权威源后重跑同步。",
            f"> 权威源：`~/.workbuddy/plugins/marketplaces/my-experts/plugins/dst-mod-expert/`",
            f"> 镜像版本：**{version}** ｜ 同步时间：{synced_at} ｜ 文件数：{nfiles}",
            "",
            "## 可调用的专家",
            "",
            "| 专家 | 说明 | 入口文件 |",
            "|---|---|---|",
            f"| {expert_cn} / `{expert_en}` | {desc} | `dst-mod-expert/{agent_rel}` |",
            "",
            "## 可调用的 Skill",
            "",
            "| Skill | 入口 | 何时用 |",
            "|---|---|---|",
            *skill_rows,
            "",
            "## 写 DST 代码前先读（按需求取用）",
            "",
            "| 文件 | 用途 |",
            "|---|---|",
            *read_rows,
            "| `dst-mod-expert/skills/dst-mod-dev/scripts/lua_lint.py` | 写完先跑零依赖静态检查 |",
            "| `dst-mod-expert/skills/dst-mod-dev/scripts/log_triage.py` | 报崩溃先切最近一轮日志（只读存档） |",
            "",
            "## 怎么调用",
            "",
            "- **WorkBuddy**：左侧「专家」→「饥荒模组专家」，或在对话中说明使用该专家；",
            "  skill 由专家自动加载，也可直接把上表 `SKILL.md` 作为指令文件载入。",
            "- **其他 AI / 无专家环境**：先读 `../README.md` 与 `dst-mod-expert/skills/dst-mod-dev/SKILL.md`，",
            "  再按其中工作流查 references；本目录就是可离线检索的完整知识包。",
            "- **重新安装专家包**：在具备平台脚本的环境执行 `register_expert.py <专家包目录>`；",
            "  升版/同步/打包走 skill「专家包版本管理与上传避坑」的固定流程。",
            "",
            "## 同步",
            "",
            "```bash",
            "python tools/sync_expert_team.py             # 权威源 → 仓库镜像 → 自动 git 提交（默认）",
            "python tools/sync_expert_team.py --no-commit # 只同步不提交（hook/手动调试）",
            "python tools/sync_expert_team.py --check     # CI/提交前核对是否落后",
            "python tools/sync_expert_team.py --install-hook  # 每次提交前自动同步并暂存",
            "```",
            "",
            "> 自动提交只带 `专家团/`、同步脚本、hook、根 `README.md` 与 `.gitignore`，不动其他改动；无变更时跳过提交。",
            "",
        ]
    )


def run_sync(source: Path, repo: Path, dry: bool, prune: bool) -> dict:
    dest = repo / MIRROR_REL
    src_files = collect(source)
    dst_files = collect(dest)
    if not src_files:
        raise SystemExit(f"❌ 权威源没有可用文件：{source}")

    added = sorted(set(src_files) - set(dst_files))
    modified = sorted(
        k for k in set(src_files) & set(dst_files) if src_files[k] != dst_files[k]
    )
    stale = sorted(set(dst_files) - set(src_files)) if prune else []

    if not dry:
        for rel in added + modified:
            src = source / Path(*rel.split("/"))
            out = dest / Path(*rel.split("/"))
            out.parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(src, out)
        for rel in stale:
            (dest / Path(*rel.split("/"))).unlink(missing_ok=True)
        # 清理镜像目录内留下的空目录
        if dest.exists():
            for d in sorted((p for p in dest.rglob("*") if p.is_dir()), reverse=True):
                try:
                    d.rmdir()
                except OSError:
                    pass

    meta = read_meta(source)
    # 镜像没变时沿用旧时间戳，否则索引/manifest 每次都变 → 自动提交产生空提交
    synced_at = datetime.now().strftime("%Y-%m-%d %H:%M:%S")
    manifest_path = repo / MANIFEST_REL
    if not (added or modified or stale) and manifest_path.exists():
        try:
            synced_at = (
                json.loads(manifest_path.read_text(encoding="utf-8")).get("synced_at")
                or synced_at
            )
        except (OSError, ValueError):
            pass
    if not dry:
        index = repo / INDEX_REL
        index.parent.mkdir(parents=True, exist_ok=True)
        index_text = build_index(source, meta, synced_at, len(src_files))
        manifest_text = json.dumps(
            {
                "source": str(source),
                "version": meta.get("version", ""),
                "synced_at": synced_at,
                "files": src_files,
            },
            ensure_ascii=False,
            indent=2,
        )
        # 内容一致就不写，避免无意义的文件变更触发自动提交
        if not index.exists() or index.read_text(encoding="utf-8") != index_text:
            index.write_text(index_text, encoding="utf-8")
        if not manifest_path.exists() or manifest_path.read_text(encoding="utf-8") != manifest_text:
            manifest_path.write_text(manifest_text, encoding="utf-8")
    return {
        "added": added,
        "modified": modified,
        "stale": stale,
        "version": meta.get("version", ""),
        "synced_at": synced_at,
        "nfiles": len(src_files),
    }


def run_check(source: Path, repo: Path) -> int:
    src_files = collect(source)
    dst_files = collect(repo / MIRROR_REL)
    problems = []
    for rel in sorted(set(src_files) - set(dst_files)):
        problems.append(f"缺失 {rel}")
    for rel in sorted(set(dst_files) - set(src_files)):
        problems.append(f"多余 {rel}")
    for rel in sorted(set(src_files) & set(dst_files)):
        if src_files[rel] != dst_files[rel]:
            problems.append(f"不一致 {rel}")

    index = repo / INDEX_REL
    if not index.exists():
        problems.append(f"缺少索引 {INDEX_REL.as_posix()}")
    else:
        meta = read_meta(source)
        ver = meta.get("version", "")
        if ver and f"镜像版本：**{ver}**" not in index.read_text(encoding="utf-8"):
            problems.append("索引版本落后（需重跑同步）")

    if problems:
        print("❌ 专家团镜像与权威源不同步：", file=sys.stderr)
        for p in problems[:30]:
            print(f"  - {p}", file=sys.stderr)
        if len(problems) > 30:
            print(f"  ... 另有 {len(problems) - 30} 项", file=sys.stderr)
        return 1
    print(f"✅ 专家团已同步（v{read_meta(source).get('version', '?')}，{len(src_files)} 个文件）")
    return 0


def auto_commit(repo: Path, version: str) -> None:
    """同步成功后自动提交；只提交专家团与工具脚本，不碰工作区其他改动。"""
    try:
        script_rel = Path(__file__).resolve().relative_to(repo).as_posix()
    except ValueError:
        script_rel = None
    paths = [MIRROR_REL.parent.as_posix(), HOOK_REL.as_posix(), "README.md", ".gitignore"]
    if script_rel is not None:
        paths.append(script_rel)
    paths = [p for p in paths if (repo / p).exists()]
    status = subprocess.run(
        ["git", "-C", str(repo), "status", "--porcelain", "--", *paths],
        capture_output=True,
        text=True,
    )
    if status.returncode != 0:
        print(f"⚠ 无法检查 git 状态，跳过自动提交：{status.stderr.strip()}", file=sys.stderr)
        return
    if not status.stdout.strip():
        print("ℹ 专家团无变更，跳过自动提交")
        return
    msg = f"专家团同步 v{version}"
    # 先 add 再按 pathspec 提交：新文件也能纳入，暂存区其他改动原样保留
    added = subprocess.run(
        ["git", "-C", str(repo), "add", "--", *paths],
        capture_output=True,
        text=True,
    )
    if added.returncode != 0:
        print(f"⚠ git add 失败，跳过自动提交：{added.stderr.strip()}", file=sys.stderr)
        return
    result = subprocess.run(
        ["git", "-C", str(repo), "commit", "-m", msg, "--", *paths],
        capture_output=True,
        text=True,
    )
    if result.returncode != 0:
        print(f"⚠ 自动提交失败，请手动提交：{result.stderr.strip()}", file=sys.stderr)
        return
    print(f"✅ 已自动提交：{msg}")


def install_hook(repo: Path, force: bool) -> int:
    hook = repo / HOOK_REL
    if not hook.exists():
        print(f"❌ 找不到 hook：{hook}", file=sys.stderr)
        return 2
    cur = subprocess.run(
        ["git", "-C", str(repo), "config", "--get", "core.hooksPath"],
        capture_output=True,
        text=True,
    ).stdout.strip()
    if cur and cur != HOOKS_PATH and not force:
        print(
            f"❌ 已配置 core.hooksPath={cur}；确认覆盖请加 --force（会停用原有 hook 目录）",
            file=sys.stderr,
        )
        return 2
    subprocess.run(
        ["git", "-C", str(repo), "config", "core.hooksPath", HOOKS_PATH], check=True
    )
    os.chmod(hook, 0o755)
    print(f"✅ 已启用 pre-commit：提交前自动同步专家团到仓库（hooksPath={HOOKS_PATH}）")
    return 0


def main() -> int:
    ap = argparse.ArgumentParser(description="专家团 → 仓库同步工具")
    ap.add_argument("--source", type=Path, default=DEFAULT_SOURCE, help="专家包权威源目录")
    ap.add_argument("--repo", type=Path, default=REPO, help="仓库根目录")
    ap.add_argument("--check", action="store_true", help="只比对，不同步；退出码 1=有差异")
    ap.add_argument("--dry-run", action="store_true", help="只列出将变更的文件")
    ap.add_argument("--no-prune", action="store_true", help="不删除权威源已移除的文件")
    ap.add_argument("--install-hook", action="store_true", help="启用 pre-commit 自动同步")
    ap.add_argument("--force", action="store_true", help="允许覆盖已有 core.hooksPath")
    ap.add_argument("--stage", action="store_true", help="同步后 git add 镜像目录（hook 用）")
    ap.add_argument(
        "--no-commit",
        action="store_true",
        help="同步后不自动提交（pre-commit hook 或手动调试用）",
    )
    ap.add_argument("--quiet", action="store_true", help="hook 用：抑制常规输出")
    args = ap.parse_args()

    source = args.source.expanduser().resolve()
    repo = args.repo.resolve()

    if args.install_hook:
        return install_hook(repo, args.force)
    if not source.exists():
        print(f"❌ 权威源不存在：{source}", file=sys.stderr)
        return 2
    if args.check:
        return run_check(source, repo)

    r = run_sync(source, repo, dry=args.dry_run, prune=not args.no_prune)
    if not args.dry_run and not args.no_commit:
        auto_commit(repo, r["version"])
    if args.stage and not args.dry_run:
        subprocess.run(
            ["git", "-C", str(repo), "add", "--", MIRROR_REL.parent.as_posix()],
            check=True,
        )
    if args.quiet:
        return 0
    tag = "[dry-run] " if args.dry_run else ""
    print(f"{tag}专家团 v{r['version']} ｜ {r['nfiles']} 个文件 ｜ {r['synced_at']}")
    print(
        f"{tag}新增 {len(r['added'])} / 修改 {len(r['modified'])} / "
        f"删除 {len(r['stale'])}"
    )
    for rel in (r["added"] + r["modified"] + r["stale"])[:20]:
        mark = "+" if rel in r["added"] else ("~" if rel in r["modified"] else "-")
        print(f"  {mark} {rel}")
    if not args.dry_run:
        print(f"✅ 已生成 {INDEX_REL.as_posix()} 与 {MANIFEST_REL.as_posix()}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
