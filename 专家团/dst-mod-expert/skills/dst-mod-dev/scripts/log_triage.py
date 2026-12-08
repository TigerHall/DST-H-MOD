#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""DST crash-log triage — find the MOST RECENT error, across ALL log locations.

Two traps this tool exists for:

1. A stack trace the user pastes is often from an OLD session — same file,
   earlier `[MM:SS]`. Do not stop at the first grep hit.
2. DST archives old logs to `backup/client_log/client_log_<timestamp>.txt`,
   so the error may be in a DIFFERENT FILE than the current `client_log.txt`.
   Always check BOTH locations.

Usage:
  python scripts/log_triage.py                        # current log, newest error first
  python scripts/log_triage.py --all-logs             # scan current + archived logs
  python scripts/log_triage.py --list-logs            # list every log candidate
  python scripts/log_triage.py --log <path>           # one specific file
  python scripts/log_triage.py --pattern BODYDEPTH    # filter error blocks
  python scripts/log_triage.py --session              # only the last session
  python scripts/log_triage.py --mod hslot            # show that mod's version per error
"""

import argparse
import re
import sys
from datetime import datetime
from pathlib import Path

if hasattr(sys.stdout, "reconfigure"):
    sys.stdout.reconfigure(encoding="utf-8", errors="replace")

ANCHOR_RE = re.compile(r"Loading mod:.*Version:")
FRONTEND_ANCHOR_RE = re.compile(r"Fontend-Loading mod:")
TS_RE = re.compile(r"^\[(\d+:\d+(?::\d+)?)\]")
ERR_HEAD_RE = re.compile(r"^\[[^\]]+\]:\s*\[string .*?\]:\d+:")
LUA_ERROR_RE = re.compile(r"LUA ERROR stack traceback")


def candidate_logs():
    """Every place DST keeps a client log, newest first."""
    base = Path.home() / "Documents" / "Klei" / "DoNotStarveTogether"
    out = []
    for name in ("client_log.txt", "client_log.cr.txt"):
        p = base / name
        if p.is_file():
            out.append(p)
    bdir = base / "backup" / "client_log"
    if bdir.is_dir():
        out += sorted(
            bdir.glob("client_log_*.txt"),
            key=lambda p: p.stat().st_mtime,
            reverse=True,
        )
    if base.is_dir():
        servers = sorted(
            base.glob("*/Cluster_*/Master/server_log.txt"),
            key=lambda p: p.stat().st_mtime,
            reverse=True,
        )
        out += servers[:3]
    return out


def msg_key(line):
    """Normalise an error line for de-duplication (Insight prints it 3x)."""
    s = TS_RE.sub("", line, count=1).strip()
    return re.sub(r"\[string .*?\]:\d+:\s*", "", s)


def ts_of(line):
    m = TS_RE.match(line)
    return m.group(1) if m else ""


def owning_session(lines, i, world_anchors, mod):
    """Which `Loading mod:` round does this error belong to?"""
    prev = [j for j in world_anchors if j <= i]
    if not prev:
        return "(无加载锚点)"
    ts = ts_of(lines[prev[-1]])
    group = [j for j in world_anchors if ts_of(lines[j]) == ts]
    picked = group[0]
    if mod:
        for j in group:
            if mod in lines[j]:
                picked = j
                break
    return lines[picked].strip()[:120]


def analyze(path, args, pat, brief=False):
    lines = path.read_text(encoding="utf-8", errors="replace").splitlines()
    mtime = datetime.fromtimestamp(path.stat().st_mtime).strftime("%m-%d %H:%M:%S")

    anchors = [
        i for i, l in enumerate(lines)
        if ANCHOR_RE.search(l) and (args.mod is None or args.mod in l)
    ]
    world = [i for i in anchors if not FRONTEND_ANCHOR_RE.search(lines[i])]
    start = 0
    if world:
        last_ts = ts_of(lines[world[-1]])
        start = [i for i in world if ts_of(lines[i]) == last_ts][0]
    elif anchors:
        start = anchors[-1]

    # DEFAULT: search the WHOLE file for the newest errors.
    # Using only the last session hides errors that happened one round earlier —
    # exactly what happened with the 3.5.3 BODYDEPTH crash in an archived log.
    scan_from = start if args.session else 0

    if brief:
        print(f"\n### {path.name}  [{mtime}]  {len(lines)} 行")
        print(f"    最近一轮: {lines[start].strip()[:110] if start else '(无锚点)'}")

    raw = []
    for i in range(scan_from, len(lines)):
        line = lines[i]
        if ERR_HEAD_RE.match(line):
            raw.append(i)
        elif LUA_ERROR_RE.search(line):
            # Insight re-prints the same error inside its "Text:" block, so a
            # bare "LUA ERROR stack traceback:" is usually a duplicate. Skip it
            # whenever a [string ...]:N: title is nearby; keep it only for
            # genuine errors that have no such title.
            near = "\n".join(lines[max(scan_from, i - 4):i])
            if not re.search(r"\[string .*?\]:\d+:", near):
                raw.append(i)

    latest = {}
    for i in raw:
        latest[msg_key(lines[i])] = i
    hits = sorted(latest.values())
    if pat:
        hits = [i for i in hits if pat.search("\n".join(lines[i:i + args.context]))]

    if brief:
        print(f"    报错 {len(hits)} 处（去重）", end="")
        if hits:
            print(f" | 最近: L{hits[-1] + 1} {lines[hits[-1]].strip()[:110]}")
        else:
            print()
        return len(hits)

    print(f"日志: {path}")
    print(f"修改时间: {mtime}   总行数: {len(lines)}")
    print(f"扫描范围: 第 {scan_from + 1} 行起"
          + ("（仅最后一轮 --session）" if args.session else "（全文，最新报错优先）"))
    if start:
        print(f"最近一轮加载: {lines[start].strip()[:150]}")

    timeline, seen = [], set()
    for i in anchors:
        key = (ts_of(lines[i]), "FE" if FRONTEND_ANCHOR_RE.search(lines[i]) else "W")
        if key not in seen:
            seen.add(key)
            timeline.append(i)
    print("\n--- 会话锚点时间线（最近 12 轮）---")
    for i in timeline[-12:]:
        print(f"  L{i + 1:<6} {lines[i].strip()[:130]}")
    if not timeline:
        print("  (无 Loading mod 锚点)")

    print(f"\n--- 报错：{len(hits)} 处（去重后，最新在前）---")
    if not hits:
        print("  无 LUA ERROR。若问题仍在：--all-logs 查归档日志，或 --log 指定 server_log.txt。")
        print("  也要确认磁盘 modinfo.lua 的 version 与日志里的版本一致。")
        return 0

    for n, i in enumerate(reversed(hits[-args.max:]), 1):
        print(f"\n===== [{n}] 第 {i + 1} 行 · {lines[i].strip()[:140]} =====")
        print(f"  所属会话: {owning_session(lines, i, world, args.mod)}")
        print("\n".join(lines[max(0, i - 2): min(len(lines), i + args.context)]))
    return len(hits)


def main():
    ap = argparse.ArgumentParser(description="DST crash log triage (newest error first, all log locations)")
    ap.add_argument("--log", help="explicit log path")
    ap.add_argument("--all-logs", action="store_true", help="scan current + archived client logs")
    ap.add_argument("--list-logs", action="store_true", help="list log candidates with mtime/size")
    ap.add_argument("--max-logs", type=int, default=6, help="how many files --all-logs scans")
    ap.add_argument("--mod", help="filter/show this mod's Loading mod version")
    ap.add_argument("--pattern", help="only show error blocks matching this regex")
    ap.add_argument("--session", action="store_true", help="only the last session (default: whole file)")
    ap.add_argument("--context", type=int, default=32, help="lines printed after each error")
    ap.add_argument("--max", type=int, default=12, help="max error blocks to print")
    ap.add_argument("--all", action="store_true", help="deprecated; whole-file scan is now the default")
    args = ap.parse_args()

    logs = candidate_logs()
    if not logs:
        print("找不到任何 DST 日志。用 --log <路径> 指定。")
        print("预期位置: ~/Documents/Klei/DoNotStarveTogether/client_log.txt")
        print("       和 ~/Documents/Klei/DoNotStarveTogether/backup/client_log/")
        return 1

    if args.list_logs:
        print("=== DST 日志候选（新 → 旧）===")
        for p in logs:
            st = p.stat()
            mt = datetime.fromtimestamp(st.st_mtime).strftime("%Y-%m-%d %H:%M:%S")
            print(f"  {mt}  {st.st_size:>9} B  {p}")
        return 0

    pat = re.compile(args.pattern, re.I) if args.pattern else None

    if args.all_logs:
        print(f"=== 扫描最近 {min(args.max_logs, len(logs))} 个日志文件（当前 + 归档）===")
        for p in logs[:args.max_logs]:
            analyze(p, args, pat, brief=True)
        print("\n看某个文件的完整堆栈：python scripts/log_triage.py --log <路径>")
        print("只找特定错误：加 --pattern <关键词>")
        return 0

    if args.log:
        p = Path(args.log)
        if not p.is_file():
            print(f"文件不存在: {p}")
            return 1
        target = p
    else:
        target = logs[0]
        print(f"提示: 默认只读当前日志 {target.name}；报错也可能在归档日志里，"
              f"用 --all-logs 或 --list-logs 检查另一处。\n")

    analyze(target, args, pat)
    return 0


if __name__ == "__main__":
    sys.exit(main())
