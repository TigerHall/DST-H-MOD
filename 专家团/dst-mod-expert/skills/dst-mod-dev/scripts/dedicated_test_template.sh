#!/usr/bin/env bash
# DST 无头专服 + 固定控制台命令脚本模板（Linux）
# 证据等级：专服启动 / 专服定向行为
# 用法：
#   1) 在 $STORAGE/$CLUSTER/ 下放好隔离的 cluster.ini / server.ini / modoverrides.lua
#   2) 先启动本脚本；等 server_log.txt 出现世界初始化完成
#   3) 再把 dedicated_test_commands.txt 里的命令逐行 >> $COMMANDS（tail -n 0 只发新增行）
set -euo pipefail

DST_BIN="${DST_BIN:-$HOME/dst/bin64}"
STORAGE="${STORAGE:-$HOME/dst_test}"
CLUSTER="${CLUSTER:-DST_TEST}"
SHARD="${SHARD:-Master}"
COMMANDS="${COMMANDS:-$(dirname "$0")/dedicated_test_commands.txt}"

mkdir -p "$STORAGE/$CLUSTER/$SHARD"
touch "$COMMANDS"

echo "[verify] starting $SHARD cluster=$CLUSTER storage=$STORAGE"
# tail -n 0 -f: 只把「启动后新追加」的命令送入 -console，避免开局前误触发
tail -n 0 -f "$COMMANDS" | \
  "$DST_BIN/dontstarve_dedicated_server_nullrenderer_x64" \
    -console -cluster "$CLUSTER" -shard "$SHARD" -persistent_storage_root "$STORAGE"

echo "[verify] -- Loading mod / LUA ERROR --"
grep -iE "Loading mod|LUA ERROR" "$STORAGE/$CLUSTER/$SHARD/server_log.txt" || true
