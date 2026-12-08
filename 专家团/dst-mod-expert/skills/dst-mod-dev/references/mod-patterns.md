# MOD Pattern Catalog

Index of 90+ community reference MODs and 7 self-developed modules, organized
by category for quick lookup during development.

---

## Self-Developed Modules (DST-H-MOD Project)

| Module | Dir Name | Trigger | Key Features |
|--------|----------|---------|--------------|
| Walking Cane Enhancement | `行走手杖优化` | Right-click cane (`useableitem.SetOnUseFn`) | Speed buff, damage, AOE, life drain, multi-tool, glow, map teleport |
| Slot Scan | `格子优化` | Right-click inspect (`inspectable.GetDescription`) | Scan inventory slots for items, unlock features by item type. **v2.4**: Moon eye map reveal — replace teleport with map spot reveal via `player_classified.revealmapspot`. Room topology search for set pieces. Pure Lua persistent data saving. |
| Snack Optimization | `零食优化` | Pure stat changes | Food value adjustments |
| Water Tree Optimization | `水中木优化` | Pure stat changes | Moon tree growth/buff adjustments |
| Tea Table Optimization | `茶几优化` | Pure stat changes | Coffee table functionality |
| Backpack Optimization | `背包优化` | Equip/unequip events | Backpack slot/feature enhancements |
| Experimental Code | `实验代码` | Various | Testing ground for new features |

### Common Patterns Across Modules

1. **Config-driven**: All features toggleable via `local config = { ... }`
2. **Server-guarded**: `if not TheWorld.ismastersim then return inst end`
3. **Clean cleanup**: All tasks/listeners removed on `onremove`
4. **No keyboard shortcuts**: All interactions via right-click or auto-trigger
5. **Bilingual config**: `local L = locale ~= "zh" and locale ~= "zhr"` for
   Chinese/English switching in modinfo.lua

---

## Reference MOD Catalog

### UI / Display

| MOD | Workshop ID | Key Technique |
|-----|-------------|---------------|
| Insight | 2189004162 | ItemTile icon tinting, tooltip system, UI overlay patterns |
| 箱子的菜单 | 3589904780 | Container widget modification, context menu |
| 能力勋章 | 1909182187 | Custom panel UI, status display |
| 警告表暗影攻击特效 | 3410278643 | Attack effect visualization |
| 攻击特效 | 3416809327 | Combat visual effects |

### Combat / Damage

| MOD | Workshop ID | Key Technique |
|-----|-------------|---------------|
| 为爽而虐 | 2886753796 | Damage scaling, combat enhancement |
| 为爽而虐 物品加强 | 3312240794 | Item stat boosting |
| 无敌伍迪有破坏 | 3607539409 | Invincibility + destruction |
| 十二符咒 | 3270651318 | Custom ability system |

### Farming / Agriculture

| MOD | Workshop ID | Key Technique |
|-----|-------------|---------------|
| 高效农场 | 2303894106 | Farm plot optimization |
| 不枯萎 | 3359637342 | Plant wilt prevention |
| 丰耘秘境 | 3609964985 | Farm ecosystem |
| 施肥不寄生 | 3308203173 | Fertilizer behavior modification |
| 欢乐浇水壶 | 3601658619 | Watering can enhancement |
| 快速工作模组 | 3520072440 | Work speed acceleration |
| 采集越来越快 | 3527936502 | Progressive gathering speed |

### Container / Inventory

| MOD | Workshop ID | Key Technique |
|-----|-------------|---------------|
| 可升级箱子 | 2484725102 | Upgradable container slots |
| 自动入箱 | 3350516404 | Auto-sorting into containers |
| 自动整理 | 3485622209 | Inventory auto-organization |
| 切斯特 | (local) | Chester companion modification |
| 拒马 | (local) | Defensive structure |

### Food / Cooking

| MOD | Workshop ID | Key Technique |
|-----|-------------|---------------|
| 冰箱反鲜 | 2371484058 | Anti-spoil in icebox |
| 吃不完 | 2973779728 | Infinite food / food preservation |
| 菜谱 | 2794070924 | Custom cooking recipes |
| 食物增益 | 3438455539 | Food buff system |

### Character / Abilities

| MOD | Workshop ID | Key Technique |
|-----|-------------|---------------|
| 棱镜 | 1392778117 | Character ability system (large MOD) |
| 七七 | 2606274649 | Custom character |
| 哆啦A梦 | 2669302154 | Custom character with items |
| 全能力 | 3366313760 | All-in-one ability mod |
| 启迪之冠增强 | 2661284136 | Enlightened Crown enhancement |

### World / Environment

| MOD | Workshop ID | Key Technique |
|-----|-------------|---------------|
| 永不妥协 | 2039181790 | Hardcore world modification |
| 崩溃别介意 | 3377689002 | World/resource management |
| 生活质量更新 | 3454347475 | QoL improvements |
| 死亡不掉落 免疫猴子诅咒 | 3551293930 | Death penalty + curse immunity |

### Tools / Equipment

| MOD | Workshop ID | Key Technique |
|-----|-------------|---------------|
| 装备修复 | 2947252461 | Equipment repair system |
| 装备加速给牛 | 3618107245 | Equipment speed buff to beefalo |
| 进化鞍具 | 3442103826 | Upgradable saddle |
| 曼德拉系列 | 3138086996 | Mandrake-based item series |

### Quality of Life

| MOD | Workshop ID | Key Technique |
|-----|-------------|---------------|
| 批量交易 | 3046339764 | Bulk trading |
| 仆从物品到主人任务栏 | 3336492397 | Follower item management |
| 简易宠物增强 | 3587643283 | Pet enhancement |
| 永恒暖暖 | 3620146358 | Dress-up / cosmetic system |
| 一些修改 | 2832779375 | Misc tweaks collection |
| 愉快游戏 | 2832779375 | Gameplay improvements |
| 322330 | 322330 | Misc modifications |

### ⭐ 地标 / 传送跳转参考（优先查看）

| MOD | Workshop ID | 关键查看文件 |
|-----|-------------|--------------|
| Too Many Items Rearranged（新版 T 键） | 3638290455 | `scripts/TMIR/debug_commands/debug_commands_teleport_landmark.lua` |

**查看方式**（只读，无需复制）：
```bash
MOD="C:/Program Files (x86)/Steam/steamapps/workshop/content/322330/3638290455"
# 常用跳转点清单（森林/洞穴两套默认地标顺序）：
grep -n "DEFAULT_FOREST_ORDER\|DEFAULT_CAVE_ORDER\|TELEPORT_LANDMARK" \
  "$MOD/scripts/TMIR/debug_commands/debug_commands_teleport_landmark.lua"
```
- `DEFAULT_FOREST_ORDER` / `DEFAULT_CAVE_ORDER`：全部常用跳转地标名（猪王 pigking、格罗姆雕像
  statueglommer、月台 moonbase、绿洲 oasislake、虫洞 wormhole、蜂后 beequeenhive、龙蝇、蚁狮、
  寄居蟹、海象营地等），分地面/洞穴两套。
- `TELEPORT_LANDMARK`：多 prefab 合并条目（如 cave_entrance 含 open/closed 两种、beequeen 含 hive/grown）。
- 传送实现 `gotoswitch()`：按 GUID 排序轮转跳转（同一地标多个实体时依次循环）。

### 官方 vault_orb 传送动效（可复用）

| 资源 | 位置 | 用法 |
|------|------|------|
| `vault_portal_fx` | `fx.lua:3960`（bank/build=同名，anim=activate） | `SpawnPrefab("vault_portal_fx").Transform:SetPosition(x,y,z)` 落点特效 |
| `teleport_arrive_FX` 音效 | `vault_orb_refined.lua:29` | `doer.SoundEmitter:PlaySound("rifts6/vault_portal/teleport_arrive_FX")` |
| 目标地图标记 | `components/vaultorbteleportdestination.lua` | `globalmapicon` + `TrackEntity(target, restriction, "vaultorbdestination_icon.png")` |

两者都是官方通用资源，所有客户端自带、零资源依赖，服务端可直接 SpawnPrefab/PlaySound。

**地图 hover 预览模式**（解决"用户不知道哪些能传送"）：
官方 `screens/mapscreen.lua:1434-1462` 有个**被注释掉的** `NearestEntToCursor()` 示例——
用 `ScreenPosToWidgetPos` → `WidgetPosToMapPos` → `minimap:MapPosToWorldPos` 把鼠标位置转世界坐标，
`TheSim:FindEntities` 找最近目标，显示 `hovertext`。照它实现：`AddClassPostConstruct("screens/mapscreen")`
劫持 `OnUpdate`，0.1s 节流，挂一个 `Text(HEADERFONT, 22)` 在鼠标位置显示「双击传送到 XXX」。
⚠️ 自定义 tag 不同步到客户端代理 → 预览按 **prefab 名**判断；房间布景用 `Map:FindNodeAtPoint`
（map.lua:902，按多边形判定）。Text 必须先 `SetRegionSize` 再 `SetHAlign` 才居中。

⚠️ 参考其**地标清单**即可；它的传送走 debug console 命令（需 admin），我们 hslot 走 map 双击 + RPC，
实现不同。判断某地标能否做地图跳转，看该 prefab 是否有 `MiniMapEntity:SetIcon` / `globalmapicon`。

### Official Documentation (in 参考MOD/)

| File | Content |
|------|---------|
| `MAKING_MODS.txt` | Official modding guide |
| `INSTALLING_MODS.txt` | Mod installation guide |
| `modsettings.lua` | Mod settings template |
| `dedicated_server_mods_setup.lua` | Server mod setup template |

---

## How to Use This Catalog

1. **Find a similar feature** in the category that matches your goal
2. **Read the MOD's modmain.lua** for implementation patterns
3. **Cross-reference** with `pitfalls.md` to avoid known traps
4. **Use code templates** from `code-templates.md` as starting point

### Source Code Location

```
参考代码/
├── 官方源码/          -- 815 components, 1583 prefabs, 183 widgets
│   ├── components/    -- Component source code
│   ├── prefabs/       -- Prefab definitions
│   ├── widgets/       -- UI widget source code
│   ├── screens/       -- Screen definitions
│   ├── *.lua          -- Core scripts (tuning, actions, recipes, etc.)
│   └── 根目录核心脚本/  -- Additional core scripts
└── 参考MOD/           -- 90+ community MODs (full source)
```

### ⭐⭐ 常驻地图可传送标记 + 吸附 + 单击（深度 hook 官方地图系统）

用户要"官方 vault_orb 那种地图标记 + 鼠标吸附 + 点击传送"时，完整链路（hslot v3.8.16）：

1. **Asset**：`Asset("ANIM", "anim/vaultorbdestination.zip")` + `Asset("MINIMAP_IMAGE", "vaultorbdestination_icon")`（官方 telebase.lua:6-7 同款，重复声明安全）。
2. **给每个可传送目标 spawn globalmapicon**（服务端，DoTaskInTime(0)）：
   `icon:TrackEntity(inst, nil, "vaultorbdestination_icon.png")`（⚠️ restriction **必须传 nil**！
   传 tracker tag 会让 mapscreen.lua:650 `EntityHasRestriction(owner.GUID)` 为 false → 标记全隐藏；
   官方 vault 靠给玩家加 tracker tag 才显示，我们要常驻显示就不能设 restriction）。
   进 `GlobalMapIconsDB.prefabs["globalmapicon"]`。
3. **注入可见动画标记**：`AddClassPostConstruct("screens/mapscreen")` hook `ProcessStaticDecorations`，
   遍历 GlobalMapIconsDB，⚠️**不要用自定义 tag 判断**（客户端不同步），改用 icon 位置附近
   `FindEntities` 找目标 prefab 判断；命中则注入 `UIAnim`（bank/build=vaultorbdestination，idle），
   写进 `self.decorationdata.staticdecorations[key]`。字段：`ent=icon, decoration, minzoomscale=0.18,
   maxzoomscale=0.55, overallzoomscaler=3.6, zoomradius=12, animgainfocus={"proximity_pre","proximity_loop"},
   animlosefocus={"proximity_pst","idle"}`。位置用 `minimap:WorldPosToMapPos` × 半屏宽高。
   **吸附由官方 `AutoAimToStaticDecorations`（mapscreen.lua:1210）自动完成**，无需自己算。
4. **注册 map_only 动作**：`GLOBAL.Action({rmb=true, map_only=true, map_works_on_unexplored=true, closes_map=true, priority=10})`，
   `maponly_checkvalidpos_fn`（客户端）用 `TheSim:FindEntities(x,y,z,12,{"CLASSIFIED","globalmapicon"})`
   ⚠️ **不能加自定义 tag**——客户端代理不同步服务端 AddTag 的自定义 tag，会找不到 icon；
   服务端 `fn` 读 `mapent._target`（仅服务端有）拿真实目标，再验证有效性。
5. **挂动作到地图**：`pointspecialactionsfn(inst, pos, useitem, right, usereticulepos)` 返回 actions 表，
   `table.insert(ret, BufferedAction(inst, nil, action, nil, pos))`（⚠️ pos 是**第5参**，第4是 invobject）。
   官方 `GetMapActions`（playercontroller.lua:5177-5218）会收集所有 `map_only` 动作、按
   `maponly_checkvalidpos_fn` 算距离选最近，`rmb=true` → 右键槽。**不要判断 right 参数**——
   官方调用是 `GetPointSpecialActions(position, nil, true)`，第3参是 useitem。

⚠️ 风险：深度 hook 官方内部（staticdecorations / GlobalMapIconsDB / ACTIONS），版本升级易碎；
必须实机验证标记显示、吸附、动作触发三环节。**`_target` 客户端恒 nil**——只服务端读。

**实测补齐（v3.8.18）两个必备条件：**
1. **未探索区隐藏**：UIAnim decoration 挂 UI 层不走 MiniMapEntity 迷雾裁剪，必须给 decorationdata 加
   `shouldhidefn = function(owner, e) return not owner:CanSeePointOnMiniMap(ex,ey,ez) end`
   （`CanSeePointOnMiniMap` 是玩家方法，player_common_extensions.lua:951 → MapExplorer:IsTileSeeable）。
   否则未探索区域也会出现标记。
2. **吸附高亮动效**：官方只在 `ProcessRMBDecorations` 里认 ACTIONS.VAULTORBTELEPORT_MAP 才播
   animgainfocus；自定义动作名不触发。需 hook `ProcessRMBDecorations` 加自己动作分支，
   并在 OnUpdate 里加悬停兜底（0.1s 节流，鼠标世界坐标附近 12 格内播
   `proximity_pre`+`proximity_loop` 并设 `mapfocus = TheSim:GetStep()`；`UpdateStaticDecorations`
   会在 mapfocus 过期后播 animlosefocus 复位）。
3. **restriction 必须 nil**：`TrackEntity(inst, nil, icon)`，不能传 tracker tag，否则
   `EntityHasRestriction(owner.GUID)` 为 false → 标记全隐藏（官方靠给玩家加 tag 才显示）。


**悬停高亮的干净实现（v3.8.19，用户只要"鼠标放上去才亮"）：**
- 不要依赖官方 `mapfocus`——官方 `UpdateStaticDecorations` 每帧会清过期 mapfocus，导致高亮闪烁。
- 自己维护 `hover_deco`：`OnUpdate`（0.05s 节流）把鼠标屏幕坐标转世界坐标，找 12 格内的标记：
  - 命中且与 `hover_deco` 不同 → 旧 `SetAlpha(0)`，新的播 `animgainfocus` + `SetAlpha(1)`；
  - 未命中 → `ClearHover()` 把当前 `SetAlpha(0)`。
- `decoration:SetAlpha(0)` 初始隐藏 vault 中心标记，只留目标自己的 MiniMapEntity 图标
  （`TrackEntity(inst, nil, nil)` → CopyIcon）。这样平时地图干净，悬停才出现光圈。
- **双击传送不要主动 PopScreen**：官方 wortox 的 BLINK_MAP（actions.lua:458）无 closes_map，
  传送成功也保持地图打开；黑屏 ScreenFade 由服务端驱动，与地图层不冲突。
- 官方动效与双击传送分离：加独立配置项 `map_teleport_fx`，只包住 globalmapicon 注入、
  map action、MapScreen hook；双击逻辑不受它影响。


### ⭐ 最终简化版：只要「悬停旋转光环」就别碰官方地图系统（v3.8.20）

用户实测那套深度 hook（globalmapicon 注入 + staticdecorations + map action + 迷雾判断）易出问题，
最终简化为**纯自绘光环**，不碰官方任何内部系统：
```lua
local UIAnim = require("widgets/uianim")
-- MapScreen hook 里：
local ring = self:AddChild(UIAnim())
ring:GetAnimState():SetBank("vaultorbdestination")   -- 官方旋转光圈动画
ring:GetAnimState():SetBuild("vaultorbdestination")
ring:SetAlpha(0); ring:Hide()
-- OnUpdate(0.05s)：鼠标屏幕→widget→map→世界坐标；FindEntities 按 prefab 名找附近可传送实体；
-- 已探索(owner:CanSeePointOnMiniMap)才显示；命中→PlayAnimation("proximity_pre")+Push("proximity_loop")
-- 旋转循环；WorldPosToMapPos→mx*半宽 定位；移开 Hide。
```
要点：①按 **prefab 名**判断（不用自定义 tag，客户端不同步）；②只换目标才重播动画，
同一目标只更新位置（不打断旋转循环）；③目标自己的 MiniMapEntity 图标照常显示，不用 spawn globalmapicon；
④双击传送照常，光环纯视觉。**经验：地图交互优先自绘，深度 hook 官方系统是last resort。**
