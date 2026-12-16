---
name: dst-mod-dev
description: "Don't Starve Together (DST) mod development skill. Provides DST mod coding patterns, API quick reference, pitfall database, and code templates extracted from real-world mod development. This skill should be used when the user asks to create, modify, or debug a DST mod, write Lua code for DST, work with DST components/prefabs/actions, customize UI icons or inventory tiles, handle DST networking (net_bool/net_string), create mod configuration options, or reference official DST source code. Triggers: DST mod, 饥荒 mod, Don't Starve Together, modmain, modinfo, AddPrefabPostInit, AddClassPostConstruct, GetModConfigData, TUNING, component, prefab, client_log.txt, crash log triage."
agent_created: true
---

# DST Mod Development

## Overview

This skill provides specialized knowledge for developing Don't Starve Together
(DST) mods in Lua. It bundles a pitfall database, code templates, API reference,
and mod pattern catalog — all extracted from a real-world DST mod project with
7 functional modules and 90+ reference MODs.

## When to Use

Trigger this skill when the user:

- Creates, modifies, or debugs a DST mod (modmain.lua, modinfo.lua)
- Writes Lua code interacting with DST components, prefabs, or actions
- Customizes UI elements (inventory icons, item tiles, text overlays)
- Handles DST client/server networking (net_bool, net_string, dirty events)
- Creates mod configuration options
- Needs to reference official DST source code or community MOD patterns
- Works with DST animations, assets, or skin systems

## DST Mod Architecture

```
modinfo.lua          -- Mod metadata, config options, compatibility flags
modmain.lua          -- Main logic: hooks, component modifications, UI changes
  |-- env setup      -- GLOBAL.setmetatable(env, {__index = ...})
  |-- config table   -- local config = { key = GetModConfigData("key"), ... }
  |-- PrefabFiles    -- Custom prefabs (FX, items, etc.)
  |-- Assets         -- Textures, animations, atlases
  |-- PostInit hooks -- AddPrefabPostInit / AddComponentPostInit / AddClassPostConstruct
  |-- Actions        -- AddAction / AddActionHandler
  |-- Recipes        -- AddRecipe / Recipe2
scripts/             -- Custom prefabs (if any)
```

## Key Conventions

### Environment Setup

```lua
-- modmain.lua first line: expose GLOBAL to mod env
GLOBAL.setmetatable(env, { __index = function(t, k) return GLOBAL.rawget(GLOBAL, k) end })
```

### Config Table Pattern

```lua
local config = {
  feature_a = GetModConfigData("feature_a"),
  feature_b = GetModConfigData("feature_b"),
}
```

### Server/Client Guard

```lua
AddPrefabPostInit("target_prefab", function(inst)
  if not TheWorld.ismastersim then return inst end
  -- Server-side modifications only
end)
```

### modinfo.lua Essentials

```lua
name = "Mod Name"
version = "1.0"           -- MUST increment on config changes
api_version = 10
dst_compatible = true
all_clients_require_mod = true  -- if mod affects gameplay
priority = -16            -- lower = loads later
```

**Versioning rule (ALL AI edits):** any change made by an AI must bump `version` to a
three-part form and increment only the third number (`major.minor.patch`, e.g. 2.4.1 → 2.4.2).
If the current version is two-part (e.g. `2.4`), complete it to three-part with patch 1 (`2.4.1`).
Two-part versions (`major.minor`) are reserved for the user's manual finalization before upload —
never write a two-part version yourself.
**Diagnostic/debugging edits must bump the version too** (e.g. adding logs, temporary widgets, or
position tweaks). Otherwise the log cannot tell which code revision was loaded, so you cannot trust
the diagnostic result. After relaunch, cross-check the logged `Loading mod: ... Version:` against the
on-disk `modinfo.lua` before interpreting any diagnostic output.

## Workflow

### 1. New Feature Development

1. Check `references/pitfalls.md` for known traps related to the feature
   - ⭐ **Unknown item name? Look it up first, don't guess**: `references/dst-item-names.md`
     (official `languages/chinese_s.po` extraction: 2841 item names + 970 recipe descriptions;
     columns = KEY / English / Chinese). `grep -i "中文名" references/dst-item-names.md` to find
     the prefab key, or grep the KEY to get the Chinese name. E.g. 眼面具 → `EYEMASKHAT` →
     its eat sound lives in `hats.lua` (`terraria1/eyemask/eat`).
   - ⭐ **Need official item icons for docs/wiki? Extract from the game atlas**:
     `references/official-item-icons.md` + `scripts/extract_official_icons.py`.
     `--scan <mod dirs>` extracts every official prefab referenced in code (PNG+WebP+name index),
     offline from `inventoryimages*.tex`. Never hotlink wiki.gg/huiji for bulk images.
2. Find a matching code template in `references/code-templates.md`
3. Look up relevant components/prefabs in `references/api-quick-reference.md`
   ⭐ For verified DST API call syntax, check `references/verified-api-calls.md`
   ⭐ Keep it fresh: append any newly verified API call or pitfall back to
   `verified-api-calls.md` / `pitfalls.md` (sync all 3 copies) after implementing.
4. Search reference MODs for similar implementations in
   `references/mod-patterns.md`
5. Implement using `AddPrefabPostInit` + closure pattern
   - ⭐ **写新功能时同步埋诊断 log**（用户强制要求）：新功能/复杂逻辑一上手就在关键节点打 log，
     - **统一前缀**便于 grep，推荐 `print("[hslot][<feature>] ...")`，如 `[hslot][unlock]`、`[hslot][rpc]`。
     - 打点覆盖：入口参数、分支判定结果、RPC 收发、状态变更、netvar set/dirty、存档读写。
     - **收工前（功能验证通过后）统一删除这些测试 log**（用前缀 grep 一次性清干净），只保留正式诊断
       （受 config 开关控制的，如 `vault_debug`）。
     - 目的：出 bug 时能直接从日志还原执行链路，不用回头补 log 再重跑一轮。
6. Add config options to modinfo.lua (increment version!)
7. Choose the LOWEST sufficient evidence tier for the change and test there —
   see `references/verification-ladder.md`. Static lint alone proves no API correctness.

### 2. Debugging

1. **When the user reports a crash, READ (never write) the DST log files and find
   the MOST RECENT error** — see `references/client-log-triage.md`, or run
   `python scripts/log_triage.py --all-logs`. Check BOTH `client_log.txt` AND
   `backup/client_log/client_log_<timestamp>.txt`; the whole `DoNotStarveTogether/`
   tree (saves included) is READ-ONLY. A pasted stack trace is often from an OLD
   session or archived file; cross-check the logged `Version:` and stack line
   numbers against the files on disk before fixing anything.
2. Check `references/pitfalls.md` — the issue may already be documented
3. Common debug commands:
   - `c_select()` — select entity under cursor
   - `c_sel().components` — inspect components
   - `print(TheSim:FindEntities(0,0,0,9999,{"tag"}))` — find entities by tag
4. Client/server mismatch? Check if the code runs in the correct context
5. UI not updating? See "ChangeImageName not refreshing" pitfall

### 2.5 ⭐ 验证等级（按行为选证据，不过度验证）

先判断改动是否真的解决问题、是否易维护，再按行为选最低足够的一级；覆盖正常入口 + 关键边界即可交付。
完整阶梯（源码 → 静态 → Lua 合约 → 专服启动 → 专服定向行为 → 独立客户端+专服 → 视听）
及各级「能证明 / 不能替代」见 `references/verification-ladder.md`。

- 纯规则/数值 → Lua 合约级；prefab 注册/资源 → 至少专服启动级。
- **⭐ 新写/改动的 API 一律无头端实测**（用户 2026-12-13 强制）：不信 lua_lint/源码核对，用
  `参考代码/dst_modtest.py --dst <game> <mod> --script <test.lua>` 跑无头专服 TEST 断言，覆盖入口+关键分支；
  TEST 契约（After/Fail/Done 只调一次）见 `references/verified-api-calls.md` §102，实例见 §107。
- 服务端 RPC / 存档 → 专服定向行为 + **实际保存并重启隔离存档**（手调 OnSave/OnLoad 只算合约）。
- UI / 操作手感 → 独立客户端 + 主机/专服；视听只对测过的分辨率/设备负责。
- 无头专服：`dontstarve_dedicated_server_nullrenderer_x64 -console -cluster <cluster> -shard Master`；
  固定命令模板在 `scripts/dedicated_test_commands.txt`，启动模板在 `scripts/dedicated_test_template.bat` / `.sh`。
- Windows 下 stdin 管道喂命令**先实测**，不行就在 `-console` 窗口逐行粘贴；隔离存档，用户存档目录只读。

### 3. UI Modification

1. Read the UI template section in `references/code-templates.md`
2. Key rule: `AnimState:SetMultColour()` does NOT affect inventory UI icons
3. Use `AddClassPostConstruct("widgets/itemtile", ...)` for icon modifications
4. Use `self.image:SetTint()` for icon coloring, not entity-level color
5. For network state changes, use polling (0.5s) as fallback

### 4. Input / Mouse Buttons（两套常量，不能混用）

| 场景 | 用哪套 | 说明 |
|------|--------|------|
| `Widget:OnControl(control, down)` | `CONTROL_*`（0~200） | **没有 `CONTROL_MIDDLE`** |
| `TheInput:AddMouseButtonHandler(fn(button, down))` | `MOUSEBUTTON_*`（1000~1004） | 全局注册，必须 `:Remove()` |

```lua
-- WRONG: CONTROL_MIDDLE does not exist (0 matches in constants.lua)
if control == CONTROL_MIDDLE then ... end

-- RIGHT: middle click only via the mouse handler
self._mousebtn = TheInput:AddMouseButtonHandler(function(button, down)
    if button == MOUSEBUTTON_MIDDLE and down then
        self:ResetToDefaultPos()
    end
end)
```

Full table: `references/api-quick-reference.md` → "Input / Key Constants".
Details: `pitfalls.md` #31.

## Resources

### references/pitfalls.md

Database of real-world DST mod development pitfalls with solutions. Always
check this file before implementing a feature — it contains hard-won knowledge
about DST's strict mode, UI rendering, networking, and component behaviors.

Search patterns: "nil", "strict", "UI", "icon", "network", "dirty", "finite",
"locale", "globalmapicon", "tag"

### references/verification-ladder.md

⭐ 7 级证据阶梯（源码 → 静态 → Lua 合约 → 专服启动 → 专服定向行为 → 独立客户端+专服 → 视听），
每级「能证明 / 不能替代」+ DST 落地做法 + 选级原则。存档要实际保存重启隔离存档；
死亡/SG 测试先排夹具错误。配套 `scripts/dedicated_test_template.bat` / `.sh` /
`dedicated_test_commands.txt` 是无头专服与固定控制台命令模板（Windows stdin 管道需实测）。

### references/map-markers-and-selection.md

地图图标与选点契约：光标/世界坐标互转、确认只发 X,Z 由服务端复验；长期地图标记由权威端生成
联网 `globalmapicon`（CLASSIFIED/globalmapicon + 专用 tracker icon tags）。用于诊断「地图悬停光环
远处消失、但双击传送仍可用」这类**服务端全图能力在、客户端可见性不足**的问题；含三种修法与客户端实测要求。

### references/large_container_ui.md

End-to-end guide: turning an official large container (numslots > 20) into a
draggable scroll-list UI. Covers three capacity approaches, raising MAXITEMSLOTS,
hijacking ContainerWidget.Open (keep visible, hide contents only), mount point +
GetHUDScale chain, ScrollingGrid peek params, world_scale drag math + start-snapshot
anti-jitter, off-screen auto-recenter, refresh/cleanup. From hslot v3.8.x;
see pitfalls #63/#64/#65.

### references/official_animation_pipeline.md

⭐ 用官方 Mod Tools 做/重画 DST 动画图集的完整流程（hcane rainbow_tile 实战）。
何时用：要新建动画、重画序列帧、替换 atlas，或想知道 TextureConverter/TextureViewer 怎么调。
涵盖：TextureConverter 正确参数（--format argb --platform opengl --mipmap --premultiply，
千万别加 --swizzle）、TextureViewer 验证法、动画 zip 结构、build.bin 顶点 UV 提取
（起点 0x7DB、U*1024/V*512、帧排布打乱）、KTEX 位域、Python 生成序列帧 vs HTML/CSS 的分工结论
（CSS 想效果、Python 落地像素）、完整 8 步工作流与踩坑速查。做动画前先读这份。

### references/official-item-icons.md

⭐ 从游戏自带 `inventoryimages*.tex` 图集按 prefab 抽官方物品图标（PNG+WebP），给 mod 文档/Wiki 配图。
配套 `scripts/extract_official_icons.py`：`--list` 指定 prefab / `--scan <mod目录>` 扫描代码里涉及的官方 prefab / `--all` 全抽。
涵盖 KTEX/DXT5 解码、UV 裁切、四个必守坑（垂直翻转、V 取反、mip 数据起点、基础图集在 zip 外）、
中英文名取自 `dst-item-names.md` 第 1 节。做图文文档/ Wiki 配图前先读。

### references/dst-icon-glyphs.md

DST's built-in icon glyphs (PUA U+F0000+): backpack, chest, gems, arrows, etc.
They render through the font fallback chain, so they work in any `Text`
(`HEADERFONT`/`NEWFONT`/`UIFONT`) and mix with CJK on one line. Contains the
50-entry name -> codepoint -> Lua byte-escape table plus usage notes.

### references/client-log-triage.md

Crash-log triage workflow (READ-ONLY): the `DoNotStarveTogether/` tree holds
saves — never write, move or delete anything in it. Check BOTH the current
`client_log.txt` AND archived `backup/client_log/client_log_<timestamp>.txt`,
find the newest error by timestamp (not just the last session), cross-check the
logged `Version:` and stack line numbers against disk, and de-duplicate Insight's
repeated LUA ERROR output. Includes the hslot 3.5.2 -> 3.5.5 case.

### scripts/log_triage.py

Prints the newest error blocks (newest first) from all DST log locations, read-only:

```bash
python scripts/log_triage.py --all-logs            # current + archived logs (START HERE)
python scripts/log_triage.py --list-logs           # list every log candidate
python scripts/log_triage.py --log <path>          # full stack from one file
python scripts/log_triage.py --pattern BODYDEPTH   # filter error blocks
python scripts/log_triage.py --session             # last session only
```

### scripts/update_official_source.py

Sync the project's `参考代码/官方源码/` with the game's `scripts.zip`.
**Run before citing official source line numbers/functions** — Klei changes internals each update.
CRC-based per-file comparison, no full extraction, second-level:

```bash
python scripts/update_official_source.py            # detect only (read-only)
python scripts/update_official_source.py --update   # extract & overwrite only if changed (auto-backup)
python scripts/update_official_source.py --force-update  # force full re-extract
```

- Built-in `DEST = C:/Users/hehu/Documents/GitHub/DST-H-MOD/参考代码/官方源码` (absolute, works from any cwd).
- Only `.lua` files are synced; local non-lua assets (e.g. `fx/*.tex`) are preserved.
- Writes `.source_manifest.json` baseline (game_revision / zip_sha256 / known_extra) so local
  leftovers are not repeatedly reported as "deleted". Auto-rollback on failure.

### scripts/sync_workshop_mods.py

Reference MOD index / on-demand copier. **Reads workshop sources in place by default** —
no full copy (124 mods ≈ 5GB). `参考代码/MOD名单.md` is the ID→name table (99 valid mods, 2s to build).

```bash
python scripts/sync_workshop_mods.py                       # refresh MOD名单.md (read-only)
python scripts/sync_workshop_mods.py --list                # list ID + name
python scripts/sync_workshop_mods.py --id 1909182187 --info    # inspect one mod
python scripts/sync_workshop_mods.py --id 1909182187 --copy    # copy on demand to 参考MOD_ID/<ID>/
python scripts/sync_workshop_mods.py --id 1909182187 --update  # check/update that copy
python scripts/sync_workshop_mods.py --update-all           # update all local copies
```

To read a reference mod's source, read `workshop/content/322330/<ID>/*.lua` directly —
look up the ID in MOD名单.md. Only `--copy` when you need a long-lived/editable copy.
Names are parsed from modinfo.lua (`isCh and "CN" or "EN"`, `L and "EN" or "CN"`,
ChooseTranslationTable, etc.); empty mod dirs are skipped.

### ⭐ scripts/lua_lint.py — 改完代码先跑这个

**零依赖**（纯 Python 3），不需要 lua 解释器，也不需要 pip 装任何东西。
DST 的 Lua 编进 exe，机器上没有独立解释器，这是唯一能"写完立刻自检"的手段。

```bash
python scripts/lua_lint.py modmain.lua
python scripts/lua_lint.py modmain.lua scripts/hspace/*.lua   # 批量
# 退出码 0=全过，1=有问题
```

查三类问题：

1. **块配平** — `function/if/for/while/repeat/do` ↔ `end/until`
   （`for ... do` 的 `do` 不额外计层）
2. **括号与字符串配平** — `(){}[]`、`"..."`、`[[ ]]`
3. **冒号后必须是方法调用** — `obj:Method ~= nil` 直接语法错，报
   `function arguments expected near '~='`。
   ⚠️ 这一类块配平/括号检查全过也照样漏，是 hslot v3.8.14 整包加载失败的元凶。

完整规则、局限与案例见 `references/static-check.md`。

### references/static-check.md

静态检查说明：两个脚本分工、`lua_lint.py` 三条规则、查不出什么
（运行时 nil、API 签名、作用域陷阱、require 环境差异）、
"写完 → 静态检查 → 进游戏 → 读日志"工作流。


### references/code-templates.md

Ready-to-use code templates extracted from a 2000-line production modmain.lua:

- modmain.lua skeleton (env setup → config → PrefabFiles → Assets → PostInit)
- modinfo.lua config option helpers (`addConfig`, `addTitle`)
- UI icon coloring + text overlay (AddClassPostConstruct on itemtile)
- Right-click toggle pattern (useableitem.SetOnUseFn)
- Event listener + cleanup pattern (ListenForEvent + onremove)
- Breathing glow effect (z-order manipulation)
- Text marquee color cycling
- Map click teleport pattern (map_only action + pointspecialactionsfn)

### references/api-quick-reference.md

Quick reference for DST's official source code (815 components, 1583 prefabs,
183 UI widgets, 63 screens). Includes:

- Most-used components with key methods
- Core scripts (tuning.lua, actions.lua, recipes.lua, etc.)
- UI widget hierarchy
- Prefab categories (items, creatures, structures, plants, etc.)

### references/verified-api-calls.md

⭐ Battle-tested DST API calls — only APIs actually called successfully or
confirmed after pitfalls. Copy these forms directly. Covers map/world coords,
FindEntities, topology rooms, explored-tile check, server-only ScreenFade,
vault FX, UIAnim hover ring (no SetAlpha!), map_only actions, ScrollingGrid peek.

### references/mod-patterns.md

Catalog of 90+ community reference MODs organized by category, plus 7
self-developed module patterns with implementation summaries.

⭐ Landmark/teleport targets: check MOD 3638290455 (New T-key) FIRST —
`TMIR/debug_commands/debug_commands_teleport_landmark.lua` has the full
forest/cave landmark list (pig king, glommer, wormholes, etc.).

Categories: UI/Display, Combat, Farming, Container, Tools, Character, World,
Quality of Life, Transport, Magic/Supernatural.
