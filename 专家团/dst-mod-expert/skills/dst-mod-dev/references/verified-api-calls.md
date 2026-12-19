# 实战验证成功的 DST API 调用清单

> 只记录**实际调用成功 / 踩坑后确认可用**的官方 API，实战中直接抄这里的写法。
> 与 `api-quick-reference.md`（官方源码索引）互补：那份查"有没有"，这份查"怎么用才对"。
> 来源：DST-H-MOD 格子优化 hslot 2026-11-21 地图传送 / 大容器 UI 迭代实测。

---

## 1. 世界坐标 / 地图坐标转换

```lua
-- 鼠标屏幕坐标 → 地图世界坐标（MapScreen 内，官方注释示例 mapscreen.lua:1434）
local sp = TheInput:GetScreenPosition()
local wp = self:ScreenPosToWidgetPos(sp)      -- MapScreen 方法
local mp = self:WidgetPosToMapPos(wp)         -- MapScreen 方法
local wx, wz = self.minimap:MapPosToWorldPos(mp.x, mp.y, 0)  -- 返回 x, z 两个值！
-- 反向：世界 → 地图位置（画 UI 标记时用）
local mx, my = self.minimap:WorldPosToMapPos(ex, ez, 0)
local widget_x, widget_y = mx * RESOLUTION_X * 0.5, my * RESOLUTION_Y * 0.5
-- 或 GetScreenSize()*0.5：官方 decoration 用 w,h = screen*0.5，SetPosition(mx*w, my*h)
```

⚠️ `MapPosToWorldPos` 返回 **x, z**（不是 x,y,z 三个），用 `local wx, wz = ...` 接。

## 2. 找实体（服务端 + 客户端通用）

```lua
-- 签名：FindEntities(x, y, z, radius, must_tags, exclude_tags)
TheSim:FindEntities(x, 0, z, 20, { "mooneye" })                    -- 按 tag
TheSim:FindEntities(x, 0, z, 18, nil, { "FX", "NOCLICK" })         -- 排除标签
TheSim:FindEntities(x, 0, z, 12, { "player" }, { "playerghost" })  -- 玩家排除鬼魂
-- 客户端判定优先用 prefab 名：自定义 tag 服务端 AddTag 后不同步到客户端代理！
for _, ent in ipairs(TheSim:FindEntities(wx,0,wz,18,nil,{"FX","NOCLICK"})) do
  if MY_PREFAB_SET[ent.prefab] then ... end
end
```

## 3. topology 房间（布景中心 / 点击点所在房间）

```lua
-- ① 按房间名关键词找中心（c_findroom 方式）
for i, node in ipairs(TheWorld.topology.nodes) do
  if string.lower(TheWorld.topology.ids[i]):find(string.lower(kw), 1, true) then
    return node.cent[1], 0, node.cent[2]   -- cent 就是世界坐标
  end
end

-- ② 点击世界点在哪个房间（按多边形精确判定，官方 map.lua:902）
local node, idx = TheWorld.Map:FindNodeAtPoint(x, 0, z)
if node and idx and node.cent then
  local room_id = TheWorld.topology.ids[idx]
  -- node.cent[1]/[2] = 房间中心世界坐标，可直接传送
end

-- 点是否在多边形内
TheSim:WorldPointInPoly(x, z, node.poly)
```

## 4. 地图探索判断（未探索区不显示标记）

```lua
-- ⭐ 玩家方法（player_common_extensions.lua:951），内部走 MapExplorer:IsTileSeeable
if owner:CanSeePointOnMiniMap(x, 0, z) then ... end   -- 已探索
-- 底层：TheWorld.Map:GetTileXYAtPoint(x,0,z) → tx,ty；player_classified.MapExplorer:IsTileSeeable(tx,ty)
```

⚠️ UI 层自绘标记（UIAnim 挂 widget）**不走 MiniMapEntity 的迷雾裁剪**，必须自己用这个判断。

## 5. 黑屏传送过场（ScreenFade）

```lua
-- ⭐ ScreenFade 只在【服务端】玩家实体上有；客户端 ThePlayer 没有，调用会崩！
player:ScreenFade(false, 0.4)          -- 黑屏
player:DoTaskInTime(0.45, function()
  if not player:IsValid() then return end
  player.Physics:Teleport(x, 0, z)
  player.SnapCamera()
  player:ScreenFade(true, 0.4)         -- 渐显
end)
-- 服务端调 ScreenFade 会 set player_classified.fadetime netvar，客户端 replica 自动执行。
-- ❌ 不要用 pocketwatch_warpback 状态图做纯净过场（硬编码 wanda 特效/声音）。
```

## 6. 落点传送特效（复用官方 vault_orb）

```lua
-- 资源全是官方通用，零资源依赖（fx.lua:3960 / vault_orb_refined.lua:17-29）
local fx = SpawnPrefab("vault_portal_fx")
if fx ~= nil then fx.Transform:SetPosition(x, 0, z) end
player.SoundEmitter:PlaySound("rifts6/vault_portal/teleport_arrive_FX")
-- 若要用动画源码：Asset("ANIM", "anim/vaultorbdestination.zip")（telebase.lua:6 同款，重复声明安全）
```

## 7. UIAnim 地图旋转光环（悬停高亮，纯自绘）

```lua
local UIAnim = require("widgets/uianim")
local ring = screen:AddChild(UIAnim())
ring:GetAnimState():SetBank("vaultorbdestination")
ring:GetAnimState():SetBuild("vaultorbdestination")
ring:Hide()                                    -- ⚠️ Widget/UIAnim 没有 SetAlpha！
-- 悬停命中：
ring:GetAnimState():PlayAnimation("proximity_pre", false)
ring:GetAnimState():PushAnimation("proximity_loop", true)  -- 循环旋转
ring:Show()
local w, h = GetScreenSize(); w, h = w * 0.5, h * 0.5
ring:SetPosition(mx * w, my * h, 0)   -- ⭐ 官方同款
ring:SetScale(0.9, 0.9, 1)
-- 移开：ring:Hide()
```
⚠️ **挂载点是关键**：光环必须挂 `screen.decorationrootstatic`（官方 decoration 的父级，
其父 `decorationroot` 挂 `self.minimap` 且 H/V 锚点 MIDDLE）。挂 `self`（屏幕中心锚点）
用同样坐标会偏到**左下角**。`decorationrootstatic` 在 AddClassPostConstruct 时已存在，可直接 AddChild。

⚠️ **UIAnim / Widget 没有 `SetAlpha()`**——调用即崩 `attempt to call method 'SetAlpha' (a nil value)`。
显隐只用 `Hide()/Show()`；要透明度用 `widget.image:SetTint(r,g,b,a)`（Image）。
UI 图标着色：`AnimState:SetMultColour` 对 UI 图标无效，用 `self.image:SetTint()`。

## 8. 地图 map_only 动作（若必须用，深度 hook）

```lua
-- actions.lua:458 wortox BLINK_MAP 无 closes_map → 传送成功地图不关；要关地图才加 closes_map=true
local ACT = Action({ rmb=true, map_only=true, map_works_on_unexplored=true, closes_map=true, priority=10 })
ACT.maponly_checkvalidpos_fn = function(act)   -- 客户端跑
  local p = act:GetActionPoint(); if p==nil then return false end
  local x,y,z = p:Get()
  local ent = TheSim:FindEntities(x,y,z,12,{"CLASSIFIED","globalmapicon"})[1]
  if ent==nil then return false,"NOTARGET" end
  local ex,_,ez = ent.Transform:GetWorldPosition()
  return true,nil,ex,ez,ent
end
ACT.fn = function(act) ... end                 -- 服务端跑；mapent._target 仅服务端有
GLOBAL.ACTIONS.MY_ACTION = ACT
-- 挂接：pointspecialactionsfn(inst, pos, useitem, right, usereticulepos) → 返回 actions 表
-- BufferedAction(doer, target, action, invobject, pos) —— pos 是【第5参】！
-- 官方 GetMapActions(playercontroller.lua:5177) 收集所有 map_only 动作，按 rmb 分配到右键槽。
-- 不要判断 right 参数：官方调用 GetPointSpecialActions(position, nil, true)，第3参是 useitem。
```

⚠️ 这套要 spawn globalmapicon + 注入 staticdecorations + 处理迷雾（EntityHasRestriction），
**深度 hook 官方内部、版本升级易碎**。hslot 最终放弃，改用第 7 节纯自绘（用户只要悬停光环时优先自绘）。

## 9. globalmapicon 标记（若必须用）

```lua
local icon = SpawnPrefab("globalmapicon")
icon:AddTag("my_icon_tag")
icon.MiniMapEntity:SetPriority(MINIMAP_DECORATION_PRIORITY or 0)
icon:TrackEntity(target_inst, nil, nil)   -- ⚠️ restriction 传 nil！
-- restriction 非 nil → mapscreen.lua:650 EntityHasRestriction(owner.GUID) 为 false → 标记全隐藏
-- 官方靠给玩家加 tracker tag 才显示；常驻显示就不能设 restriction
-- icon 第3参传 nil → CopyIcon 复制目标自己的地图图标（globalmapicon.lua:18-20）
```

⚠️ 全局图标（`SetDrawOverFogOfWar(true)`）会穿透迷雾 → 未探索区也显示；需配合 `CanSeePointOnMiniMap`。

## 10. ScrollingGrid peek 参数（严格 N 行）

```lua
TEMPLATES.ScrollingGrid({}, {
  widget_width=80, widget_height=80, num_visible_rows=6, num_columns=10,
  peek_height=0,    -- ⭐ 严格 6 行就设 0；绝不传 peek_percent
  scrollbar_offset=8, scrollbar_height_offset=-50, end_offset=1,
})
-- ⚠️ peek_percent 会覆盖 peek_height（templates.lua:1970）：
--    if opts.peek_percent then peek_height = widget_height * peek_percent end
-- 抄简存的 peek_percent=1 + peek_height=-5 到官方 ScrollingGrid → peek=80 整整一行 → 显示7行。
-- 改 peek 会影响第一行位置（templates.lua:1996 grid:SetPosition(..., (rows-1)/2*h + peek/2)）：
-- peek 80→0 让 grid 上移 (80/2)*scale；保持第一行不动要同步补偿 GRID_Y。
```

## 11. 可拖动面板坐标（锚点无关）

```lua
-- world_scale 动态测量（不依赖锚点假设）
local p = self:GetPosition()
local w0 = self:GetWorldPosition()
self:SetPosition(p + Vector3(10,10,0))
local w1 = self:GetWorldPosition()
self:SetPosition(p)
local dx,dy = w1.x-w0.x, w1.y-w0.y
self._world_scale = Vector3((dx~=0) and 10/dx or 1, (dy~=0) and 10/dy or 1, 1)
-- 鼠标→本 widget 局部偏移（面板中心=原点）
local m = TheInput:GetScreenPosition()
local w = self:GetWorldPosition()
local loc = Vector3((m.x-w.x)*self._world_scale.x, (m.y-w.y)*self._world_scale.y, 0)
-- ⚠️ 命中判定直接用 abs(loc.x)<=半宽，**绝不再减 self:GetPosition()**（重复减位置→只有角落响应）
-- 防抖：StartDrag 存鼠标/面板起点，move 只用 delta×world_scale，全程不读实时世界坐标
```

## 12. strict 模式 / mod 环境

```lua
-- mod API 不加 GLOBAL. 前缀直接调用：AddPrefabPostInit / AddPlayerPostInit / AddModRPCHandler 等
-- 游戏内建全局才要 GLOBAL.：GLOBAL.TheSim / GLOBAL.SpawnPrefab / GLOBAL.Action 等
-- locale 判断用 GLOBAL.LanguageTranslator.defaultlang（GLOBAL.locale 非法）
-- Text / Image 类要 GLOBAL.require("widgets/text") / GLOBAL.require("widgets/image")
-- Widget 没有 DoTaskInTime / IsValid —— 用 self.inst:DoTaskInTime / self.inst:IsValid
```

## 13. 常驻 HUD 小图标 + 官方切斯特 UI 动画（2026-11-22 hslot 切斯特轮盘，源码确认）

```lua
-- 挂载点：controls.bottomright_root（自带 HUD 缩放！controls.lua:563 SetHUDSize 里 SetScale(scale)，
--   不用自己 hook SetHUDSize；和 containerroot.parent 那套手动缩放不同）
AddClassPostConstruct("widgets/controls", function(self)
  local dial = self.bottomright_root:AddChild(MyDial())
  dial:SetPosition(-230, 40)  -- 避开 Insight 菜单按钮(-154,40)、地图按钮(-60,70)
end)

-- ⚠️ 切斯特动画有两个完全不同的东西，别搞混：
--   ① ui_chester_shadow_3x4 = 切斯特【容器 UI 背景】，只有一个空白格子框 + open/close 两帧
--      —— 在 HUD 里画出来是个空容器，不是切斯特本体！（实测踩坑）
--   ② chester / chester_build = 切斯特【实体动画】，才是那只会张嘴的切斯特玩具
local anim = self:AddChild(UIAnim())
anim:GetAnimState():SetBank("chester")
anim:GetAnimState():SetBuild("chester_build")
anim:GetAnimState():PlayAnimation("idle_loop")   -- 待机闭嘴
anim:SetScale(0.55)
anim:SetPosition(0, 18)                           -- 实体 pivot 在脚底，UI 里要上移补偿
-- 张嘴（官方 SGchester.lua:166,207 同款）：open 一次性动作 → idle_loop_open 循环保持张嘴
anim:GetAnimState():PlayAnimation("open")
anim:GetAnimState():PushAnimation("idle_loop_open", true)
-- 闭嘴：PlayAnimation("closed")
-- Asset：Asset("ANIM", "anim/chester.zip") + Asset("ANIM", "anim/chester_build.zip")（prefabs/chester.lua:7-8）

-- ⚠️ UIAnim 自身不响应鼠标 → 套透明 ImageButton 当热区
local hit = self:AddChild(ImageButton("images/ui.xml", "blank.tex"))
hit.image:SetTint(1,1,1,0)     -- 全透明
hit:ForceImageSize(60, 60)     -- ⭐ 用这个而非 image:SetSize：它同时设 size_x/y（GetSize 命中判定用）+ 贴图缩放

-- 宝石图标：GetInventoryItemAtlas("bluegem.tex") 自动找 atlas（官方物品已注册），兜底 inventoryimages1.xml
local atlas = GetInventoryItemAtlas("bluegem.tex") or "images/inventoryimages1.xml"
```

⚠️ 六色月眼空间的**世界 key**（不是宝石名！）：蓝 `hslot`、紫 `purple_fish`、橙 `orange_fish`、
黄 `yellow_fish`、绿 `rabbitkinghorn`、红 `shadow`。都走 `MOD_RPC["hslot_pocket"]["toggle"]` 通用 RPC。
⚠️ **HUD 自定义图标点不动的根因**：叠在热区上的 UIAnim/装饰层会抢走鼠标 focus
（`FrontEnd:DoHoverFocusUpdate` 取 `GetAllEntitiesUnderMouse()[1]`），ImageButton:OnControl 要求
`self.focus` 才响应。修法：非交互层 `anim:SetClickable(false)`（官方 controls.lua:90 同款）。
透明热区本身可用（`image:SetTint(1,1,1,0)` 官方注释 "invisible, but clickable!"）。
`ImageButton` 没有 `SetOnDown`/`SetWhileDown`（Insight 自封装）；官方只有 `ondown` 字段（按下调一次），
连续拖动用 `TheInput:AddMoveHandler(fn)` + `TheInput:IsMouseDown(1000)`（左键），
返回值是 EventHandler、清理用 `handler:Remove()`（没有 RemoveMoveHandler）。
**终极方案：ImageButton 焦点死活不触发（鼠标放上去无 hover、像静态 UI）时，绕开焦点系统**，
用全局鼠标事件 + 世界坐标命中（项目已验证，最可靠）：
```lua
-- mouse button 回调签名 (button, down, x, y)，x/y 左下原点屏幕坐标，与 GetWorldPosition 同系
TheInput:AddMouseButtonHandler(function(button, down, x, y)
  if button ~= 1000 or not self:IsVisible() then return end
  local w = self:GetWorldPosition()
  local lx, ly = (x - w.x) * self._wx, (y - w.y) * self._wy  -- world_scale 见 §11 测量法
  -- lx/ly 相对 widget 中心；命中半径直接 abs(lx-px)<=r（p=子控件 GetPosition()）
end)
-- 拖动的 move delta 同样乘 world_scale：SetPosition(cur.x + dx*wx, cur.y + dy*wy)
```
⚠️ 全局 handler 会收到所有点击，靠「命中半径很小 + IsVisible + active 界面判断」隔离误触。
**⚠️ 上面全局左键方案会穿透（点图标同时让人物移动/攻击），不要用于常驻 HUD 图标！** 正确做法（Insight + hslot 大容器双验证）：
- **挂载层是关键**：图标必须挂 `controls.bottomright_root`（HUD 交互层），
  自建 `self:AddChild(Widget)` root 虽能显示但**拿不到鼠标焦点** → ImageButton 不响应、像静态 UI。
  Insight `uioverrides.lua:278` 原版就挂 bottomright_root。
- **左键点击**：标准 ImageButton + SetOnClick（挂对层后焦点正常，且 HUD 吃掉点击不穿透到世界）。
- **右键拖动**：`TheInput:AddMouseButtonHandler` 里**只处理 MOUSEBUTTON_RIGHT(1001)**，
  左键一律不碰 → 不穿透；拖动用起始快照法（见 large_container_ui.md），world_scale 测量同 §11。
- 常量：MOUSEBUTTON_LEFT=1000 / RIGHT=1001 / MIDDLE=1002（constants.lua:396-398）。
**⭐ 解决「HUD 图标点得到但穿透到世界（人物乱动）」的官方正解：`PlayerHud:SetModFocus()`**
（playerhud.lua:1114，playercontroller.lua:494 HasInputFocus 读 `hud.modfocus`）：
```lua
-- 鼠标 hover 命中图标时用 move handler 的坐标判定（可靠），设 focus 禁用世界输入；移开清掉
local hud = ThePlayer ~= nil and ThePlayer.HUD or nil
if hud and hud.SetModFocus then hud:SetModFocus("mymod", "mywidget", isHovering) end
```
⚠️ 4K 下 ImageButton 的 hover/focus/OnControl 可能**完全不触发**（实测 OnGainFocus 只来 1 次、
OnControl 从未到达），别死磕焦点系统——左键点击也用坐标判定（和右键拖动同套 AddMouseButtonHandler），
配合 SetModFocus 防穿透即可，全部走可靠的 world_scale 坐标路径。
⚠️ **但 SetModFocus 会连 WASD 一起禁掉**（HasInputFocus → PlayerController:IsEnabled() 返回 false，
键盘移动也停）。需要「点 UI 不穿到世界、但键盘照常走」时别用它，改 §15 的只吞鼠标控制方案。
**动画循环**：UIAnim `PlayAnimation("idle_loop", true)` 第二参 true = 循环（如切斯特呼吸待机）；
张嘴动作 `PlayAnimation("open")` + `PushAnimation("idle_loop_open", true)` 保持张嘴循环。
**UIAnim 跑马灯炫彩**：UIAnim 底层是 `inst:AddAnimState()`（uianim.lua:5），官方 DebugDraw 直接读
`GetAddColour/GetMultColour` → **AnimState:SetAddColour 对 UIAnim 有效**！
（注意区分：`AnimState:SetMultColour` 对 **Image** 控件无效、要用 image:SetTint；但 UIAnim 走 AnimState 路径有效。）
手杖同款跑马灯可直接搬：
```lua
local phase = (math.sin(t*2*math.pi/BREATH_SPEED)+1)/2
local intensity = phase * 0.6
local hue = t*2*math.pi/1.6
local cr,cg,cb = (math.sin(hue)+1)/2, (math.sin(hue+2.094)+1)/2, (math.sin(hue+4.189)+1)/2
uianim:GetAnimState():SetAddColour(cr*intensity, cg*intensity, cb*intensity, 0)
-- 停：Cancel task + SetAddColour(0,0,0,0)
```
切斯特动画帧：待机/关闭回 `idle_loop`、张嘴 `open`→`idle_loop_open`、闭嘴动作 `closed`、
拖动 `walk_loop`（都在 anim/chester.zip，SGchester.lua 同款）。
**官方轮盘 hover 放大/吸附**（widgets/wheel.lua:43-64，Waxwell 魔法书/spellwheel 同款）：
`SetItems(dataset, radius, focus_radius)` 给每项算 `pos = pos_dir*radius`（常态）、
`focus_pos = pos_dir*focus_radius`（选中态，半径更大=往外弹）；鼠标 hover 靠 ImageButton 的
`focus_scale=1.2` 放大。自己实现坐标版时：hover 命中的项 `SetScale(base*1.3)` +
`SetPosition(base + dir*out)`，其余复位，就有吸附感。
**出屏回位**（hslot_vault_list.lua:854）：`GetWorldPosition()` vs 屏幕 `±20` 判 IsCenterOffScreen，
松手时若出屏则 `ResetToDefaultPos()`；中键复原不放命中门禁（任何位置都响应）。
**UI widget 播音效**：UI widget 没有自己的 SoundEmitter（UIAnim.inst 也不一定有），用
`TheFrontEnd:GetSound():PlaySound(path)`——GetSound 返回 `gameinterface.SoundEmitter`（frontend.lua:564），
官方 ImageButton/button.lua:68 同款，可播任意音效路径（不限 dontstarve/HUD/*）。
眼面具(eyemaskhat)吃东西音效 = `terraria1/eyemask/eat`（官方 hats.lua:2338 eyemask_oneatfn）。
⚠️ **但 `TheFrontEnd:GetSound():PlaySound("terraria1/...")` 会静默失败（没报错却没声音）**——
前端 SoundEmitter 不认这类实体音效路径。要播就用玩家实体：`ThePlayer.SoundEmitter:PlaySound(path)`。
**官方带鼠标图标的 tooltip**（hslot_vault_list.lua:446-454）：透明抓取层
`Image("images/global.xml","square.tex")` + `SetTint(1,1,1,0.001)` + `SetClickable(true)` +
`SetTooltip(ICON_MOUSE_LEFT.." 打开")`。图标 PUA 字节（strings.lua:1235-1237）：
LMB=`"\238\132\128"` RMB=`"\238\132\129"` MMB=`"\238\132\130"`。
⚠️ **UI Image:SetTint 的 >1 值会被 clamp 到 1**：想做"变亮呼吸"用 `1+c` 无效（看不出变化）。
正确做法：平时设偏暗 base（如 0.65），选中时在 base↔1.0 呼吸 `b=b+(1-b)*phase`，再叠色相。
**轮盘/扇形命中**（widgets/wheel.lua 思路）：圆心相对坐标 dx,dy → `math.atan2(dy,dx)` →
`sector = floor((π/2-ang)/(π/3)+0.5)%6+1`（正上方起顺时针 6 扇区）；配内外半径排除中心。
**让 UI Image 真正发光**：SetTint 是乘法且 >1 被 clamp，贴图本身暗时乘 1.0 仍暗。
用 Additive 发光层：同 atlas/tex 加子 Image，`glow:SetBlendMode(BLENDMODE.Additive)`，
默认 Hide；发光时 `glow:Show()` + `glow:SetTint(cr*i, cg*i, cb*i, 1)`（i=强度，彩色叠加提亮）。
⚠️ **HUD 层引用路径**：`AddClassPostConstruct("widgets/controls")` 的 self 是 Controls 实例，
从玩家访问要 `ThePlayer.HUD.controls.xxx`（不是 `ThePlayer.HUD.xxx`）——playerhud.lua:936。
写错路径时 handler 静默 return、日志无报错，表现为"快捷键按了没反应"。
**widget 显示时要重算位置相关状态（朝向/坐标）**：别在 ctor 里算——那时 widget 还没
AddChild/SetPosition，`GetWorldPosition()` 是错的。用 `OnShow` 钩子：`Widget:Show()` 无条件调
`self:OnShow(was_hidden)`（widget.lua:322），重写它即可覆盖初次显示/再次呼出/复活所有路径：
```lua
function MyWidget:OnShow(was_hidden)
    self._base.OnShow(self, was_hidden)  -- 官方写法 pethungerbadge.lua:19
    self:UpdateFacing()  -- 此时位置已设好
end
```

## 服务端解锁状态 + netvar 同步（DST 常见模式，踩过 5 个坑）
**按 userid 存服务端存档**：照搬项目 REVEALED_DATA 范式——`UNLOCK_DATA[uid][key]=true`，
序列化 `"uid=k1,k2|uid2=k3"`，`TheSim:SetPersistentString(key, str, true)` + `GetPersistentString` 回调加载。
**⚠️ 坑1：Lua local 前置引用**——modmain 顶部 `AddPrefabPostInit` 若引用下方才 `local function` 定义的函数，
取到的是全局 nil（env 元表回退 GLOBAL.rawget），开服报错+回调永不执行+存档永远读不回。
修法：把调用处的 postinit 注册移到函数定义之后（最干净），或用 `local F` 前置声明 + 后面 `F = function() end`。
**netvar 同步到客户端**：两端 `AddPrefabPostInit("player_classified")` 都建
`inst._x = GLOBAL.net_string(inst.GUID, "_x", "xDirty")`；服务端 `classified._x:set(str)`；
客户端监听 `inst:ListenForEvent("xDirty", fn)`。
**⚠️ 坑2：多人串号**——每个玩家的 classified 都复制到本地客户端，脏监听必须过滤
`if ThePlayer == nil or ThePlayer.player_classified ~= inst then return end`，否则别人状态覆盖本地 UI。
**⚠️ 坑3：服务端遍历在线玩家**用全局 `AllPlayers`（main.lua:334 正式 global 声明，异步回调里可用），
**`TheNet:GetAllPlayers()` 不存在**。
**检查玩家是否持有物品**：⚠️ 旧记录说"`FindItem` 覆盖装备"是**错的**（hcane 5.6.5 审查推翻）。
官方 `inventory.lua:623` 的 `FindItem` 只扫 `itemslots + activeitem + overflow 容器`，
**不扫 `equipslots`**；`FindItems(fn)`（:638）才含装备栏。物品常年装备在手上时
`FindItem` 会"装备着却找不到"。统一用 `inv:FindItems(fn)[1]`（或先查 `GetEquippedItem`）。
手写 `GetItemInSlot` 循环同样会漏背包/装备，别用。
**⚠️ 坑4：功能锁别放 toggle 总入口顶部**——会把"关闭容器"也拦住（异常状态下关不掉）；
只放进 else（打开）分支。
**⚠️ 坑5：功能锁在总入口会误伤"实物凭证"路径**——如右键检查月眼本体/眼骨打开空间，
玩家右键的就是实物（等价于持有），却被纯 UI 的解锁锁拦住。
修法：区分入口——纯 UI 点击走带锁函数，"右键实物"走 `XxxFromItem` 包装：先自动解锁
（存盘+netvar 同步+说话反馈）再调原函数打开。别让一个总入口的锁统治所有调用路径。

**服务端→客户端 one-shot 信号（如"传送成功后关地图"）**：用 `net_event`——
`inst._sig = GLOBAL.net_event(inst.GUID, "eventName")`（只 2 参，第2参即事件名，netvars.lua:85-99），
服务端 `inst._sig:push()`（内部 set_local(true)+set(true)，每次都触发，专用于一次性事件），
客户端 `inst:ListenForEvent("eventName", fn)` 收到。
**关地图 API**：`ThePlayer.HUD.controls:HideMap()`（controls.lua:990，内部 IsMapScreenOpen+PopScreen）。
**容器互斥机制**：官方 `components/container.lua` 的 `Container:Open` 会关掉
`k.prefab == self.inst.prefab or k.components.container.type == self.type` 的已开容器。
多个自定义容器要**互斥**就共用同一 `params[type].type`；要**共存同时开**就各用独立 type。
⚠️ 别用 "chest" 当 type（inventory.lua 的 CloseAllChestContainers 会连带关）。

**⚠️ 坑8：容器从"互斥"改"共存"是系统性改动**——改完 type 只是第一步，必须连带检查：
① 位置：原本互斥不会叠，共存后要按 key 给不同默认位置错开（面板可见尺寸约 440x0.7=308）；
② 每个 widget 实例各自注册的全局鼠标处理器（TheInput:AddMouseButtonHandler）会多份并存——
   中键复位加"只作用于最后打开的实例"门禁，右键拖动加模块级全局锁（同时只一个在拖）；
③ 单实例引用（active_list 之类）改按打开顺序的有序数组，IsVaultOpen/回调遍历、销毁回退次新；
④ Control 拖拽松手分支加"我是否真的在拖"门禁，否则会在别的实例 MoveTo 动画中写假位置到存档；
⑤ 位置存档 key 升版（如 pos2→pos3）让老偏移作废。审查时逐条对照官方源码才挖得全。

**⚠️ 坑9：netvar 初始化时序 + 解锁状态死锁**——player postinit 的 `DoTaskInTime(0)` 可能早于
`player_classified` 关联，此时 `player.player_classified` / 自定义 netvar 为 nil。
往 classified netvar 写值的同步函数**必须"未就绪则延迟重试"**（如 0.033s 重试最多 30 帧），
不能 `if classified==nil then return end` 静默放弃——否则客户端 netvar 永远空、服务端数据有值，
形成死锁：客户端显示未解锁→发解锁 RPC，服务端认为已解锁→直接 return 忽略→玩家既打不开也扫不了，
只有手动清服务端存档（reset）才恢复。
修法：①同步函数带 retry 参数、未就绪延迟重试；②存档加载后的补偿同步也调这个带重试的函数
（别直接 set netvar）；③解锁 RPC 遇到"服务端已解锁"时补推一次同步让客户端跟上，别单纯 return。
另：若回调（定义在 A 行）要调用定义在下方的 local 函数（B 行），需 `local fn` 前向声明 +
`fn = function...` 赋值，否则闭包捕获到全局 nil。

**⚠️ 坑10：同一 mod 本地版 + 工坊版同时启用 → netvar 重名 native 崩溃**——两份 mod 都在
`AddPrefabPostInit("player_classified")` 建同名 netvar：`net_string(inst.GUID, "_hslot_unlock", "hslotUnlockDirty")`
（hslot 本地 4.8.4:318 / 工坊 3619535489 4.7:317）与 `net_event(inst.GUID, "hslotTeleportSuccess")`。
读档时 `Registering duplicate lua network variable ... in entity player_classified` → `Entity.cpp(399)` Break，
client_log **没有 LUA ERROR**；栈指向后加载那份的 `net_string`。修法只能在模组列表/`modoverrides.lua` 二选一禁用，
别试图只在本地版加 nil guard（工坊版无 guard，照样重复注册）。

**⚠️ 新增配置项旧存档不回填**：hslot `mooneye_auto_collect` 在 modinfo 默认 `false`，旧世界 modoverrides.lua
没有该 key → `SetupMooneyeAutoCollect` 第一行 `if not config.mooneye_auto_collect then return end` 提前返回，`inst._hslot_toggle_collect` 不赋值，
右键检查月眼的 `if inst._hslot_toggle_collect then` 永远跳过 → 功能看着像没写。日志会有
`Overriding mod hslot's option mooneye_auto_collect with value false`。修法：模组设置里打开该选项，或 modoverrides.lua 的 hslot.configuration_options 加 `mooneye_auto_collect=true` 重启。

## 44. 物品自身 net_bool + itemtile 状态 UI（月眼装备栏「开」字+炫彩，hslot 4.8.5）
**状态从服务端实例同步到客户端 itemtile**（手杖同款模式，但只用一个 bool）：
- 服务端 + 客户端**两端**在 `AddPrefabPostInit(prefab)` 里建：`inst._x = GLOBAL.net_bool(inst.GUID, "_x", "xDirty")`
  （必须在 `if not TheWorld.ismastersim then return end` **之前**建，否则客户端没有 netvar）。
- 服务端 toggle 时 `inst._x:set(true/false)`；客户端 itemtile `AddClassPostConstruct("widgets/itemtile")`
  按 `self.item._x:value()` 读，并 `self.inst:ListenForEvent("xDirty", Refresh, item)`（事件源传 item）。
- item 实例/netvar 可能晚到 → `Bind(tries)` 0.1s 重试上限 60 次；装备/卸下不一定重建 itemtile →
  额外 0.5s 轮询 `self.item.replica.equippable:IsEquipped()` 决定显示/隐藏。
- **炫彩**：`self.inst:DoPeriodicTask(0.05, ...)` 里 `HueToRGB(t*2π/1.6)` → `label:SetColour()` + `self.image:SetTint()`；
  onremove 必须 Cancel task + Kill label，否则切格子泄漏。
- 字形用字节转义 `\243\176\128\143`（U+F000F 灯泡），别直接写 PUA 字符进 Lua 文件。

**容器物品消耗（超堆坑）**：别用 `RemoveItemBySlot(slot)` 整堆取出再 `SetStackSize(n-1)`
来"只消耗一个"——物品有原上限（宝石/小物品 `TUNING.STACK_SIZE_SMALLITEM=40`），
堆 >40 时容器移除会触发 `DropOverstackedExcess` 把超出部分丢到实体位置（隐藏容器拿不到）。
正确做法：`local one = item.components.stackable:Get(1); if one then one:Remove() end`
（Get(1) 从堆里分离一颗，原堆自动减 1，不经过容器移除逻辑）；单颗才用 RemoveItemBySlot。
**容器增强按钮统一模式**：`MakeGemPowerBtn(min, effect_fn, say)` = 排序→数消耗品→达门槛
→effect_fn 返回 true 才消耗+说话。`effect_fn` 里每件物品用循环内独立 fixed 标记（别用循环外变量，
否则没处理的也 PushEvent），且只对 `GetPercent() < 0.9999` 的处理（已满跳过，避免"没变化还扣材料"）。
检查玩家是否持有用 inv:FindItem；服务端按钮 fn 由 `buttoninfo.fn(inst,doer)` 提供 doer 可说话。

**⚠️ 坑7：世界单例容器的视觉反馈别用容器事件直接触发**——如口袋空间（一个 container 全服共用），
A 放入物品 → `itemget` 广播给所有打开者，B 客户端也收到。若用容器 `itemget` 或"快照对比 added"
触发 ScrollToDataIndex/闪烁/高亮，B 的界面会跟着跳（实测同步影响别的玩家）。
判据：用**本地玩家** `ThePlayer:ListenForEvent("itemlose", ...)`（只在本人客户端触发）设时间窗，
窗口内收到的 itemget 才算自己操作；别人操作只刷新数据、不做视觉反馈。
自动滚动在单例容器下难可靠做成纯客户端效果时，干脆取消滚动，只保留本地闪烁。

**⚠️ 坑6：listen server 漏监听**——"客户端监听"别无条件包在 `if not TheWorld.ismastersim` 里！
自己开房时 ismastersim=true，包了就漏掉主机（自己传送成功地图不关）。对齐官方
`RegisterNetListeners_common`：两端都注册，专用服服务端 `ThePlayer==nil` 判空自然跳过。
（项目老坑：非专用服 ismastersim=true，见 modmain 相关注释。）

**mod 加控制台命令（测试/重置用）**：DST mod 里直接 `GLOBAL.c_xxx = function() ... end`
即可在游戏控制台（~键）调用 `c_xxx()`（Klei 官方论坛确认写法）。加 `TheWorld.ismastersim` 守卫，
命令名要独特防和别的 mod 冲突。例：清空存档命令里 `SetPersistentString(key,"",false)` + 清内存表 +
遍历 AllPlayers 重新同步 netvar，可即时生效不用重开。
**存盘功能测试注意**：按 userid 存盘的进度（如解锁）在多次测试间会残留——看到"一下子全解锁/全完成"
先查是不是历史测试写入的存档，从日志看有没有本轮 RPC/状态变更记录来区分"新解锁"vs"存档恢复"。
**客户端 widget 监听玩家事件**：`self.inst:ListenForEvent(ev, fn, ThePlayer)`，事件源传实体本身
（skilltreewidget.lua:180），配合 `ThePlayer:PushEvent(ev, data)`，回调 `function(_, data)` 取参。

---

## 14. 跨 mod 适配：物品优先存入别的 mod 的容器（背包自动采集 → 六色月眼，hpack v1.7.1 验证）

**场景**：A mod 的自动拾取/收集要把物品优先塞进 B mod 开的容器（如 hpack 采集 → hslot 六色月眼），
B 没打开就兜底回 A 自己的容器；触发条件仍由 A 自己的状态决定（背包里有该物品且未满堆叠）。

**核心 API（都是官方内建，跨 mod 不用 RPC / 不用 require B 的模块）**：
- `TheWorld:GetPocketDimensionContainer(key)` —— 官方 world.lua:621 暴露，拿到世界单例的口袋容器实体。
  B mod 若没装，四色自建 key 返回 nil → 自然跳过；绿 `rabbitkinghorn` / 红 `shadow` 是官方自带容器。
- `container:IsOpenedBy(player)` —— 官方 container.lua:727，`self.openlist[player]` 查该玩家是否打开，
  **世界单例容器用它精确判查看者，不会串号**（A 打开不影响 B 的判定）。
- 六色月眼 key（与 hslot POCKET_MAP 一致）：蓝 `hslot`、紫 `purple_fish`、橙 `orange_fish`、
  黄 `yellow_fish`、绿 `rabbitkinghorn`、红 `shadow`。

**⚠️ 坑：存放前必须 `CanAcceptCount` 预检，别盲目 `GiveItem`**：
`container:GiveItem` 容器满/拒收时会 `DropOverstackedExcess` 并把物品丢在**容器所在位置**
（container.lua 末尾，drop_on_fail 默认 true）。口袋容器是隐藏实体（`inst.entity:Hide()`），
掉在那里玩家根本看不见＝丢东西。正确写法：
```lua
local take = math.min(ent.components.stackable:StackSize(), targets[ent.prefab])
local taken_item = ent.components.stackable:Get(take)
if pocket ~= nil and taken_item ~= nil and taken_item:IsValid()
    and pocket:CanAcceptCount(taken_item, take) >= take then
  pocket:GiveItem(taken_item)   -- 装得下整叠 → 存月眼
else
  own_container:GiveItem(taken_item)  -- 兜底回自己容器（targets 由它算过，必定装得下）
end
```
`CanAcceptCount(item, maxcount)` 返回该容器最多能接收的数量，传 `take` 判 `>= take`＝能整叠装下。

**设计要点**：触发清单（targets）仍由 A 自己的容器未满堆叠决定，不受"优先存别处"影响——
物品存进 B 容器后自己容器那格仍没满，下轮继续捡，直到地上没了或 B 装满，自然收敛。
**跨 mod 弱耦合**：不 require B、不读 B 的 netvar，只用官方 `TheWorld:GetPocketDimensionContainer`
+ `IsOpenedBy`，B 不存在时 key 查不到 → 全走兜底，A 单独运行行为不变。

---

## 15. HUD 轮盘只吞鼠标点击（保留 WASD）+ 整理脏槽位 + 进图自动解锁（hslot v4.4.1）

`PlayerHud:SetModFocus` 会让 `PlayerController:IsEnabled()` 整个返回 false
（playerhud.lua:1094-1132 → playercontroller.lua:491-502）——hover 时连 WASD 一起停。
要「点 UI 不穿到世界、键盘照常走」就劫持 `OnControl`，按鼠标命中只吞左右键：

```lua
AddClassPostConstruct("components/playercontroller", function(self)
  local old_OnControl = self.OnControl
  function self:OnControl(control, down)
    if control == GLOBAL.CONTROL_PRIMARY or control == GLOBAL.CONTROL_SECONDARY then
      local hud = GLOBAL.ThePlayer ~= nil and GLOBAL.ThePlayer.HUD or nil
      local dial = hud ~= nil and hud.controls ~= nil and hud.controls.hslot_chester_dial or nil
      if dial ~= nil and dial:IsVisible() and dial.HitTest ~= nil then
        local sp = GLOBAL.TheInput:GetScreenPosition()
        if dial:HitTest(sp.x, sp.y) ~= nil then
          return true   -- 吞点击；键盘移动完全不受影响
        end
      end
    end
    return old_OnControl(self, control, down)
  end
end)
```
`CONTROL_PRIMARY=0` / `CONTROL_SECONDARY=1`（constants.lua:109-110）。down/up 都要吞，否则按键状态卡住。
4K 下别指望 ImageButton 焦点，命中一律复用 §11 的 world_scale 坐标判定。

**整理容器别让脏物品打挂服务器**：`container:RemoveItemBySlot` → `OnRemoved` → `ClearOwner`
会触发其它 mod hook 的 inventoryitem.owner setter；槽里若有 `valid:false` 且
`replica.inventoryitem==nil` 的残留物品（实测 spider_spitter），别的 mod 的 setter 里
`inst.replica.inventoryitem:SetOwner()` 直接崩整个分片。兜底：
```lua
local item = container.slots[slot]
local safe = item:IsValid() and item.components.inventoryitem ~= nil
    and item.replica ~= nil and item.replica.inventoryitem ~= nil
if safe then
  local ok, removed = pcall(function() return container:RemoveItemBySlot(slot) end)
  if ok then return removed end
end
-- 跳过 OnRemoved，只清槽+同步（container_replica.lua:28-45 靠 itemlose 调 classified:SetSlotItem）
if container.slots[slot] == item then
  container.slots[slot] = nil
  container.inst:PushEvent("itemlose", { slot = slot, prev_item = item })
end
```
**pcall 失败后必须 `return item`**（若实体仍有效）：官方是推完 itemlose 才崩在 OnRemoved，
物品已脱离槽位但没进整理列表，直接 return nil = 静默吞玩家物品；交回列表让 Step4 重新 GiveItem。
GiveItem 侧也要 pcall（第三方 hook 可能连"设 owner 非空"也崩），失败时清幽灵槽 +
推 itemlose + 把物品 SetPosition 到容器脚下宁可掉落也别吞。重复推 itemlose 用槽判等避免。

**进入存档自动解锁**：`SetPersistentString` 按 shard 存，换地表/洞穴读不到另一边的解锁记录。
服务端 `AddPrefabPostInit("player")` 里 `DoTaskInTime(1, ...)`（等存档物品装配完）扫描
`player.components.inventory:FindItem(fn)` 命中的实物月眼 → 写 UNLOCK_DATA + Save +
SyncUnlockToClient，不必让玩家点灰宝石触发 unlock RPC。同步函数遇到 classified/netvar
未就绪要延迟重试（否则「客户端空 ↔ 服务端已解锁」死锁）。
⚠️ `SaveUnlockData` 是**全量覆盖写**：必须加 `unlock_data_loaded` 标志，等异步
`GetPersistentString` 回调把旧记录并进内存后才允许写；否则冷启动/慢盘时自动解锁先写盘，
回调后到只并内存不写盘 → 其他 key/玩家的旧解锁记录被抹掉。加载未完成就 0.2s 重试再写。
⚠️ `OnControl` 吞点击要记录 down 时是否被吞，up 按同一标记配对放行；只看 up 时命中会漏配对。

### 整理整条链路也要 pcall 包住（防第三方 hook 带崩分片）

只保护 `RemoveItemBySlot` / `GiveItem` 还不够：整理中间环节（堆叠合并的 `src:Remove()`、
`RepairContainerItems`/`DegradeContainerItems`）同样会触发 `OnRemoved → ClearOwner →
第三方 owner setter hook`。给按钮和定时任务共用的入口整体加一层 pcall：

```lua
local function DoSortAndRepair(inst)
  if not inst or not inst:IsValid() then return end
  local ok, err = pcall(function()
    ArrangeContainerItems(inst)
    if inst.prefab == "rabbitkinghorn_container" then RepairContainerItems(inst)
    elseif inst.prefab == "shadow_container" then DegradeContainerItems(inst) end
  end)
  if not ok then print("[hslot][sort] protected failure: " .. tostring(err)) end
end
```

只在出错时打一条，正常零开销不刷屏。Case: hslot 4.5.1。

### 日志归档命名陷阱：文件名是归档时刻，内容才是真实局次

**别再误判"日志被覆盖"**（hslot 4.5.1 踩过）：
- `backup/client_log/client_log_<时间戳>.txt` 的文件名时间戳 = **归档时刻**（下一局启动时
  把上一份搬过来改名），内容是**上一局**。要看真实局次必须读文件内 `Current time: ...`
  行，不能看文件名。例：`client_log_2026-11-26-21-36-38.txt` 内部是 `Current time:
  Wed Nov 25 22:45:44` → 那是 11-25 那局。
- 当前 `client_log.txt` / `caves_server_log.txt` / `master_server_log.txt` 各含**完整一局**，
  内部 `Current time:` 是开局时刻；`grep -c "Current time:"` 可数会话数。昨晚那局即便
  跨天也仍在当前文件里，别急着说"被覆盖了"。
- 云存档集群（`CloudSaves/<id>`，命令行 `-cluster CloudSaves/...`）根目录 server_log 每次
  开服覆盖、无 backup/server_log 归档（只有 `Cluster_N/{Master,Caves}/backup/server_log/`
  本地专用服才有）。但**覆盖只在真的又开了一次服时发生**——先看 `Current time:` 对不对得上
  出事那晚，再下结论。

### 客户端 SILENT_DISCONNECT 不一定是崩溃

`Received ID_DST_SHARD_SILENT_DISCONNECT` 前面若紧跟 `[Shard] Starting LAN migration...`
+ `SetMigrationInfo`，那是**正常换图**（进/出洞穴），master 日志会有对应
`migration #N ... Completed`。判定崩溃要看服务端有没有 LUA ERROR / 分片是否真的掉线
（master 侧 `Secondary shard ... disconnected` / `Waiting to reconnect`），别只看客户端断连行。

### 玩家三维上限的跨登录持久化（仿 WX78，不用 SetMaxHealth）

官方 `health/hunger/sanity` 组件只存 current（health 的 `save_maxhealth` 默认 false），
实体 `OnLoad` 晚于组件 `OnLoad`：组件先按**默认上限**把 current clamp 掉，所以 mod 动态
改过的 max 会丢。照抄 `prefabs/wx78.lua` 的做法：

```lua
AddPrefabPostInit("player", function(inst)
  if not TheWorld.ismastersim then return end
  local oldOnSave = inst.OnSave
  inst.OnSave = function(inst, data)
    if oldOnSave then oldOnSave(inst, data) end
    data.my_stats = { base = ..., mult = ..., current = {...} }
  end
  local oldOnLoad = inst.OnLoad
  inst.OnLoad = function(inst, data)
    if oldOnLoad then oldOnLoad(inst, data) end
    -- ① 先直接恢复上限：health.maxhealth = base * mult（别用 SetMaxHealth，
    --    它会把 current 重置成满值）；hunger.max / sanity.max 同理
    -- ② 再写回 current：health:SetCurrentHealth(v) / hunger:SetCurrent(v, true) /
    --    sanity:SetCurrent(v)，最后 health:ForceUpdateHUD(true) 刷客户端。
    --    别用 hunger/sanity:DoDelta(0)：登录瞬间 invincible/is_teleporting 会挡掉，
    --    current 写了但不推 netvar。
  end
end)
```

字段要和运行时计算倍率用的**完全同名**，否则读档后定时任务重算会二次改上限。
Case: hcane 5.6.1（装备高级物品加血上限，重登回默认）。

### 纯被动模式：useableitem 必须按配置注册

官方 `cane.lua` 只有 weapon/inspectable/inventoryitem/equippable，**没有 useableitem**。
mod 若无条件 `AddComponent("useableitem")`，即使关掉多功能，右键 Use 动作依然存在。
要做"纯加速+攻击"手杖，按配置整块 gate：

```lua
if config.enable_cane_toggle ~= false then
  inst:AddComponent("useableitem")
  inst:AddComponent("named")
  inst.components.useableitem:SetOnUseFn(...)
  -- OnSave/OnPreLoad 里的 all_active 也放这里
else
  inst.all_active = false   -- 旧档可能存过 true，强制关
end
UpdateAllFeatures()          -- 初始化同步一次，OnPreLoad/equipped 可能更晚
```

Case: hcane 5.6.1。

## 16. 物品同时挂 useableitem + spellcaster：拆解右键被 USEITEM 抢走（hcane 5.6.3 源码确认）

官方 action 优先级：`USEITEM priority=1`（actions.lua:447）、`CASTSPELL priority=-1`（actions.lua:455）。
同一物品同时挂 `useableitem` 和 `spellcaster` 时，右键建筑先命中 USEITEM（切总开关），
拆解分支永远走不到。用官方 `cannotuse` 标签解决（componentactions.lua:3055-3056）：

```lua
-- 绿能力激活：关掉 useableitem 的 action 收集，同时挂 castonrecipes
inst:AddTag("cannotuse")
sc.canuseontargets = true
sc.canonlyuseonrecipes = true
-- 取消激活：原右键开关完全恢复
inst:RemoveTag("cannotuse")
sc.canuseontargets = false
sc.canonlyuseonrecipes = false
```
服务端 `AddTag/RemoveTag` 会同步到客户端（官方 hats.lua:4831 就用 `RemoveTag("cannotuse")`
控制客户端 action），只改标签不动组件逻辑，非破坏性。

**`canuseontargets` / `canonlyuseonrecipes` 是带 ondefine 的字段**（spellcaster.lua:89-99）：
直接赋值会触发 `oncancast`，自动维护 `castontargets` / `castonrecipes` 标签；
componentactions.lua:1786-1788 只读标签，**别手动 AddTag**（会被 ondefine 覆盖）。

**⚠️ 对"普通目标"施法（不限建筑/玩家）必须挂 `can_cast_fn`，否则动作显示但施法被拒**（hcane 5.6.9）：
`CastSpell` 先走 `CanCast`（spellcaster.lua:152-199）。目标分支要求
`canuseontargets and (canonlyuseonrecipes... or locomotorspvp... or workable... or combat... or can_cast_fn...)`，
即五个子条件至少一个为真。`canuseontargets=true` 只让客户端收集右键动作（标签），
真正放行靠 `can_cast_fn`。官方 `SetCanCastFn(fn)`（spellcaster.lua:126-128，reskin_tool/wurt 用）：
签名为 `fn(doer, target, pos, inst)`，返回 true 放行。

```lua
local function CanCastAny(doer, target, pos, inst)
  return doer ~= nil and doer:IsValid() and target ~= nil and target:IsValid()
end
sc.canuseontargets = true
sc:SetCanCastFn(CanCastAny)   -- 放行任意普通目标
-- 切到其它能力时必须清空，否则带偏 point/其它分支：
sc:SetCanCastFn(nil)
```
绿杖靠 `canonlyuseonrecipes=true`、紫杖靠 `canonlyuseonlocomotorspvp=true` 通过门禁；
红蓝点燃/冰冻这种"对任意目标"的能力只能用 `can_cast_fn`。源码前半段（179-187 行）
已统一校验 limbo/死亡/flight/invisible/nospellcasting，`can_cast_fn` 不用重复这些。

官方绿杖还有配套（staff_common.lua:780-783），拆解 itemmimic 伪装目标时强制先揭示：

```lua
if not inst.components.itemmimicconfig then
  inst:AddComponent("itemmimicconfig")
end
inst.components.itemmimicconfig:AddActionForceMimicReveal(ACTIONS.CASTSPELL)
```

Case: hcane 5.6.3。

## 17. 给武器加官方弹道且复用现有 onattack（零重复效果代码，hcane 5.6.10 源码确认）

想让普攻从近战变弹道、且命中效果（伤害/点燃/冰冻/自定义）完全复用现有
`weapon.onattack` 钩子，**只改一个字段**即可，不要在新弹道里重写任何效果：

```lua
inst.components.weapon:SetProjectile("fire_projectile")  -- 或 ice_projectile
-- 取消时 SetProjectile(nil) 恢复近战
```

命中链路（逐行验证）：`combat:DoAttack` 见 `weapon:CanRangedAttack()` →
`weapon:LaunchProjectile(attacker, target)` → `Projectile:Throw(weapon_inst, target, attacker)`
→ 命中 `Projectile:Hit`：`attacker=self.owner=武器`，因武器无 combat 有 weapon+inventoryitem，
回退 `weapon=武器`、`attacker=weapon.components.inventoryitem.owner=玩家` →
`combat:DoAttack(target, 武器, 弹体)` → `weapon:OnAttack(玩家, target, 弹体)` →
`onattack(武器, 玩家, target)`。**现有 onattack 钩子原样收到正确参数，伤害/点燃/冰冻全复用。**

- `fire_projectile`/`ice_projectile`（staff_projectile.lua）无 weapon 组件、`has_damage_set=nil`，
  不会替换武器伤害；`projectile~=nil` 使 combat 跳过 LaunchProjectile 分支，不递归不重复伤害。
- `CanRangedAttack()` 只被左键 ATTACK 读；spellcaster/useableitem/BLINK 都不受影响。
- 弹道自带 `fire_fail_fx` / `shatter` 命中特效；官方 SetRange(8,10)，
  弹道射程跟随本武器 `attackrange`（本 mod 默认 16，比官方远）。
- 想要**无伤害**弹道则要另建无 combat 的 owner 代理；有伤害弹道用上面写法最简单。

Case: hcane 5.6.10。

## 18. 照抄官方传送时伪造的 loctarget 必须有 IsValid（hcane 5.6.10）

官方 `teleport_end`（staff_common.lua:283）首行 `loctarget:IsValid()`：
没有传送台、用地图房间中心当落点时若伪造 `{ GetPosition = fn }` 普通 table，
约 4 秒后（forcetele→continue 3s→end 1s）崩 `attempt to call a nil value (IsValid)`，
玩家卡黑屏。修法：假对象补齐 `IsValid = function() return true end`，`onteleto` 留 nil 自然跳过。

```lua
loctarget = {
  GetPosition = function() return Point(x, 0, z) end,
  IsValid = function() return true end,
}
```

另：官方 `oncancast` 的 `spell==nil` 分支漏 `RemoveTag("castonpointwater")`，
切到无 spell 的能力（如走原生 blinkstaff）时要手动补 RemoveTag，否则海面残留 CASTSPELL。

Case: hcane 5.6.10。

## 19. 简约传送（ScreenFade 直传）+ 物品栏上方状态格（hcane 5.6.11）

**简约传送**：不想照抄官方紫杖 teleport_start/continue/end 三件套（落雷/湿度/地震/forcetele 3s+1s，易卡黑屏），
直接用 §5 的 ScreenFade 管线即可，只保留落点选择 + 黑屏 + 直传 + 渐显：

```lua
-- 落点：官方全局 FindNearestActiveTelebase（telebase.lua:84 定义为 global），
--       没有传送台则退地图房间中心。strict 环境用 GLOBAL. 前缀（官方全局函数）。
local findbase = GLOBAL.FindNearestActiveTelebase
if findbase ~= nil then
  local loctarget = findbase(x, y, z, nil, 1, "purplegem")
  if loctarget ~= nil and loctarget.GetPosition ~= nil then
    local px, _, pz = loctarget:GetPosition():Get()   -- GetPosition() 返回 Vector3
    dest_x, dest_z = px, pz
    if loctarget.onteleto ~= nil then loctarget:onteleto() end
  end
end
-- 禁传判定也是官方全局：GLOBAL.IsTeleportLinkingPermittedFromPoint(componentutil.lua)
target:ScreenFade(false, 0.4)
target:DoTaskInTime(0.45, function()
  if not target:IsValid() then return end
  target.Physics:Teleport(dest_x, 0, dest_z)   -- 非玩家目标无 ScreenFade，走 else 直接 Teleport
  target:SnapCamera()
  target:ScreenFade(true, 0.4)
end)
```
⚠️ 不要加 `sg:GoToState("forcetele")`：那是官方三件套的起手，配合 0.45s 直传会导致状态卡住，
ScreenFade 本身就是过场，无需状态机。

**物品栏上方"状态格"**（仿官方 wx78_inventorycontainer 单物品格）：
- 官方物品格底图是 `images/hud.xml` 的 **`inv_slot.tex`**（不是 `slot_bg.tex`，那个不存在）。
- 挂载点 `controls.bottom_root`：VAnchor=BOTTOM / HAnchor=MIDDLE，(0,0)=屏幕底边正中，自带 HUD 缩放，
  物品栏 inv 就在 (0,-16)*0.6；状态格放 (0,58) scale 0.8 不压装备栏。
- 客户端 widget 文件里**不能用 `GLOBAL.` 前缀**（require 进的是全局环境）：`BODYTEXTFONT` / `ANCHOR_MIDDLE` 直接写。
- widget 读 netvar 监听：`self.inst:ListenForEvent("xxxDirty", fn, classified)`，事件源传自己的
  `ThePlayer.player_classified`，classified 晚建就 DoTaskInTime 带重试（上限 60 次）。

**六色能力统一触发源**：把"背包实物触发"改成"active_gem 法杖状态触发"时，
DoAutotask 各色块把 `HasTargetItem(items, {...})` 换成 `inst._hcane_active_gem == "色"` 即可；
同时 onattack 里删掉旧的 `_has_xgem` 简化点燃/冰冻分支，只保留官方完整版
（内部已判 active_gem），否则两套并存会重复音效 + 重复 AddColdness(16+16)。

Case: hcane 5.6.11。

### 20. "右键点燃不是施法"：rangedlighter 标签走官方 ATTACK（hcane 5.6.13）
想让武器右键目标**点燃**但不要 spellcaster 的"施放法术"动作/准星，正解是抄官方火魔杖：
- `combat:CanLightTarget(target, weapon)`（combat.lua:1044）要求 `weapon:HasTag("rangedlighter")`
  + `target.components.burnable.canlight` + 未燃烧 + 非 burnt。
- `componentactions.lua:2535-2543`（weapon action）里：
  `right and CanLightTarget(...)` → 收集 `ACTIONS.ATTACK`（**不是 CASTSPELL**）。
  ATTACK → `weapon:SetProjectile("fire_projectile")` → 命中 onattack 点燃。
- 熄灭同理是 `extinguisher` 标签 + `CanExtinguishTarget`（但只在目标已燃烧/闷烧时）。
- ⚠️ 切走该色必须 `RemoveTag("rangedlighter")`，否则残留右键仍点燃。
- ⚠️ 这类右键**不打怪物**：CanLightTarget 只认可燃物，右键怪物无 action，与官方火杖一致。
- 同时清 `sc.canuseontargets=false` + `SetCanCastFn(nil)` + 不设 spellFn，
  否则 spellcaster 抢占成 CASTSPELL；也别加 `cannotuse`（要让 USEITEM 能切总开关）。

**黄/opal 造光区分**：官方 `staff_common.lua:789` = `staff.prefab=="opalstaff" and "staffcoldlight" or "stafflight"`。
极光=staffcoldlight（蓝紫），普通黄光=stafflight。可 gameplay 里按总开关切换两者。

**状态格跟随物品格**（antlionhat/wx78_inventorycontainer 式）：别挂 controls.bottom_root 固定坐标，
直接在已有的 `AddClassPostConstruct("widgets/itemtile")` 钩子（判 `invitem.prefab`）里
`self:AddChild(StatusWidget)`——itemtile 每次 Refresh 重建，自动跟随物品所在格子（装备栏/任意背包格），
零坐标换算。netvar dirty 监听仍走 `ThePlayer.player_classified` + 重试上限。

**蓝法杖扑灭燃烧物必须 `extinguisher` 标签**（hcane 5.6.15）：
- `combat:CanHitTarget`（combat.lua:1059）对**无 combat 组件的燃烧物**（篝火 campfire、燃烧箱子）放行，
  唯一路径是 `CanExtinguishTarget(target, weapon)`（:1037-1042）——
  要求 `weapon:HasTag("extinguisher")` + 目标 `burnable:IsBurning()/IsSmoldering()`。
  没有该标签 → 弹道不发射 → onattack 里的 `Extinguish()` 永远跑不到（即使写了也无效）。
- `componentactions.lua:2540`：`CanExtinguishTarget(target, inst)` **无 right 门禁**，
  `right and CanLightTarget(...)` 才有 → 加 `extinguisher` 后**左右键点燃烧物都会扑灭**（官方冰杖行为），
  对普通目标仍无 action。若只要左键扑灭，需另 hook OnControl，易冲突，不推荐。
- onattack 里照抄官方 `onattack_blue`：`Extinguish()` / `SmotherSmolder()` + `AddColdness(16)` + ShatterFX。
- 客户端 action 收集读 `doer.replica.combat:CanExtinguishTarget`，其有 `components.combat` 时
  转发到服务端组件（combat_replica.lua:224-227），所以**只需服务端手杖加标签**；
  服务端 AddTag 会同步到客户端代理（§622 已验证，官方 hats.lua:4831 同款）。

**召唤闪电（book_brimstone 式，hcane 5.6.16）**：
- 核心就一句 `TheWorld:PushEvent("ms_sendlightningstrike", pos)`（books.lua:367），
  官方 weather.lua:630 监听 → 找落点 40 内最近实体重定向 → `StrikeLightningAtPoint`
  （componentutil.lua:1065）对范围内非电免实体 `LightningStrikeAttack` 伤害 + 点燃可燃物 + 生成 lightning prefab FX。
- 连续落雷写法（照抄 books.lua:362-370）：
  `attacker:StartThread(function() for ... PushEvent(...); GLOBAL.Sleep(0.08+math.random()*0.12) end end)`。
  ⚠️ mod 环境用 `GLOBAL.Sleep` / `GLOBAL.Vector3`，`math.pi` 代替裸 `PI`。
- ⚠️ 闪电会 redirected 劈到最近的实体（可能是玩家自己）→ 官方 teleport_end 的防点燃 hack：
  `local preventburning = burnable and not burnable.burning; burnable.burning = true; PushEvent; burnable.burning = false`。
- 攻击特效场景务必加冷却标志（1.5s），否则连击每帧起一个 coroutine 刷屏。

**HUD 图标视觉尺寸对齐**：挂 itemtile 内的 widget 视觉缩放 =
`inventorybar(0.6) × slot(equip 0.8 / inv 1.0) × widget_scale × 内部 img_scale`。
轮盘宝石是 `0.62` 相对 HUD 根；要让 itemtile 内图标等大，widget_scale 需补偿 ÷0.6(÷0.8装备栏)。
纯显图标不要底框/文字时，无状态直接 `Hide()` 不占位。

Case: hcane 5.6.13/5.6.14/5.6.15/5.6.16。

## 21. UI 跟随物品格：StartUpdating/OnUpdate + 空槽贴图 + 右键动作冲突（hcane 5.6.17 源码确认）

**每帧钩子只有 `StartUpdating()` + `OnUpdate(dt)`**（widget.lua:485-491 / frontend.lua:888-897）：
- Widget 里的 `Update(dt)` 实现整段被 `--[[ ]]` 注释掉（widget.lua:493-504），**不要覆写 `Widget:Update`**；
- 正确写法：构造里 `self:StartUpdating()`，定义 `function Cls:OnUpdate(dt) ... end`，
  FrontEnd 每帧调注册过的 `k:OnUpdate(dt)`；`onremove` 里 `self:StopUpdating()`。
- ⚠️ **必须成对**：只调 `StartUpdating()` 而没定义 `OnUpdate(dt)` 会每帧崩
  `scripts/frontend.lua:894: attempt to call method 'OnUpdate' (a nil value)`（hslot 5.3.2）。
  纯事件驱动的 UI 根本不要调 `StartUpdating()`。
- 让 HUD 根上的 widget 跟随物品格：每帧读 `ThePlayer.HUD.controls.<anchor>` 的
  `GetWorldPosition()`，换算回父级本地坐标 `(p.x - pp.x) * (1 / world_scale)`，
  其中 `1/world_scale` 用"临时挪 10 单位测 GetWorldPosition 差值"得到。
  这样不用改父级/缩放，命中判定仍在同一坐标系。

**空槽图标** = `Image("images/hud.xml", "inv_slot.tex")`（官方 inventorybar.lua:199；
`HUD_ATLAS = "images/hud.xml"` 见 constants.lua:1900）。`images/inventoryimages.xml` 不是槽位图集，
`slot_bg.tex` 也不存在。

**右键总开关 vs 法杖动作冲突的干净解法**：`cannotuse` 标签按"是否有激活能力"统一加——
有激活宝石时右键完全交给官方动作（rangedlighter/extinguisher 的 ATTACK / blinkstaff 的 BLINK /
spellcaster 的 CASTSPELL），无宝石时右键仍是 useableitem 总开关；
另给总开关一个独立左键入口（状态图标单击），任何颜色下都能切，不再依赖右键。

Case: hcane 5.6.17。

## 22. cannotuse 只门控 INVENTORY 的 USEITEM；法杖动作在别的上下文（hcane 5.6.18 修复）

**给物品加 `cannotuse` 会禁掉右键物品格的 use 开关**（componentactions.lua:3055-3063）：
```lua
useableitem = function(inst, doer, actions)
    if not inst:HasAnyTag("inuse", "cannotuse") and
        inst.replica.equippable ~= nil and inst.replica.equippable:IsEquipped() and
        doer.replica.inventory ~= nil and doer.replica.inventory:IsOpenedBy(doer) then
        table.insert(actions, ACTIONS.USEITEM)
    end
end,
```
- `useableitem` handler 在 **INVENTORY** 上下文（componentactions.lua 表起点 2571），
  即右键**物品栏里的物品格**才收集；别的行为在别的上下文：
  - spellcaster 对目标 = USEITEM 表（1038）/ EQUIPPED 表（2239）；
  - spellcaster 从物品栏施法 = INVENTORY 表（2954，靠 `castfrominventory` 标签）；
  - blinkstaff = POINT 表（2026，右键地面）。
- 官方 action 优先级：`USEITEM priority=1` > `CASTSPELL priority=-1`，
  所以即使紫杖 `canusefrominventory=true`（INVENTORY 里同时有 CAST 与 USEITEM），
  右键物品格仍是 USEITEM 赢。
- ⚠️ 结论：**use 开关（右键物品格）与法杖能力（右键世界目标/地面）天然分离，
  不需要也不能用 cannotuse 去"让路"**。给激活宝石全局加 cannotuse 只会把开关禁掉
  （5.6.17 踩坑：紫/橙激活后右键 use 组件失效）。正确做法：`inst:RemoveTag("cannotuse")`。
- 例外：绿杖拆解这类"USEITEM 与 CASTSPELL 真的在同一上下文竞争"的场景才需要
  cannotuse（见 §16），且要按具体能力加，不能按"是否激活任意宝石"一刀切。

**Text ≠ Image（hcane 5.6.18）**：`widgets/text.lua` 的 `Text = Class(Widget, ...)`，
**不是 `Class(Image,...)`** —— 没有 `SetTint` / `SetBlendMode`，只有 `SetColour(r,g,b,a)`。
轮盘里 Image 宝石项与 Text 字形项混排时，统一着色入口要分派：
```lua
local function set_item_tint(w, r, g, b, a)
    if w._is_text then w:SetColour(r, g, b, a) else w:SetTint(r, g, b, a) end
end
```
Additive 发光层对 Text 用不了 `SetBlendMode`，改为同字形叠一层 + `SetColour(1,1,1,1)`。

**PUA 字形做状态字符**：灯泡 `£~
8c`(U+F000F)=开、鬼魂 `£~
8_`(U+F0009)=关/熄灭，
用 `Text(NEWFONT, size, glyph)` 显示（`NEWFONT` 等 fallback 字体支持 PUA），
比空格子贴图 `inv_slot.tex` 语义更清楚。

Case: hcane 5.6.18。

## 23. 上半圆扇形命中 / 动态 tooltip / 状态门禁刷新链（hcane 5.6.19 源码确认）

**扇形命中（不用 widget 焦点）**：轮盘中心为原点，鼠标屏幕坐标先换算到 widget 本地
`(x - w.x) * (1/world_scale)`，再：
```lua
local c2 = lx*lx + ly*ly
if c2 <= CENTER^2 then return "center" end
if expanded and ly >= 0 and c2 <= OUTER^2 then
    local ang = math.atan2(ly, lx)        -- 0=正右, pi=正左; 上半圆 0..pi
    if ang < 0 then ang = ang + 2*math.pi end
    local idx = math.floor((math.pi - ang) / (math.pi/(N-1)) + 0.5) + 1
    return "gem", idx
end
```
`ly >= 0` 门禁保证下半圆（手杖物品格方向）永不吞点击。
N 项均分 180°：N=7 → 30° 一档，i=1 正左、i=4 正上、i=7 正右。

**切斯特式 tooltip**（官方 itemtile.lua:526）：
`TheInput:GetLocalizedControl(TheInput:GetControllerID(), CONTROL_PRIMARY/SECONDARY)`
返回带鼠标图标的本地化按键串，拼上中文说明即官方提示格式。
动态提示要在 hover handler 里对承载 tooltip 的透明 Image 反复 `SetTooltip(str)`；
该 Image 需 `SetClickable(true)` 且覆盖整个触发区（否则鼠标不在图标上就没提示）。

**Widget 容器也没有 SetTint/SetColour**：none 项用 `Widget` 容器包两个 Text 时，
着色必须下发给子 Text（`img._ghost:SetColour(...)`），不能对容器本身调。

**状态门禁刷新链**（能力受总开关控制时）：
`ToggleCaneActive → ApplyGemAbility(inst) → SyncCaneSpellAvailability(inst)`。
总开关改 `inst.all_active` 后必须调 `ApplyGemAbility`，否则 spellcaster 标签是旧值。
另两处也要补：① `equipped` 事件（存档恢复 all_active 可能晚于 active_gem 落地）；
② set_active RPC 写完手杖字段后。UI netvar 由 `SyncMultiStateToClient` 独立推。

Case: hcane 5.6.19。

## 24. 状态格/轮盘「当前状态 vs 目标状态」反向显示 + hover 放大钩子（hcane 5.6.20）

**语义分工别混**：同一个开关在两处 UI 显示相反含义是刻意的——
- 手杖格上的状态格（中心）= **当前状态**：有选中宝石就显示该宝石（总开关开=炫彩/关=白亮），
  无宝石才显示单字形（开=灯泡 󰀏 / 关=鬼魂 󰀉）。
- 轮盘顶部 none 项 = **目标状态**（点它后会变成的状态）：当前开→鬼魂（示意点变关），
  当前关→灯泡（示意点变开）。用 `Text(NEWFONT, size, glyph)` + `SetString()` 动态切。

**hover 放大钩子**：`_ApplyHover(kind, idx)` 里改完 hover 状态后必须显式调一次 `RefreshVisual()`，
否则 `_SetExpanded` 在 expanded 未变时不刷新视觉 → hover 放大不生效。缩放只改 `SetScale`，
位置 `SetPosition` 保持不变，免得扇形命中与视觉错位。

**「清空解锁后宝石 UI 消失」**：未解锁 tint 别设 0.08（深色背景几乎全黑看不见），
设 0.22 暗灰保留图标轮廓，玩家才知道这里可点解锁。

**无宝石 + 切开关合并入口**：none 项与轮盘中心左键共用 `_ClearGemAndToggle()`：
先 `on_activate("none")` 发 `set_active` RPC 清 active gem，再 `on_toggle_multi()` 切总开关；
服务端 `set_active` 的 `key=="none"` 分支无需解锁直达（见 modmain 277-307）。

Case: hcane 5.6.20。

## 25. 轮盘「首次切状态 / 再次切总开关」两段式点击 + 非等分扇区（hcane 5.6.21）

**两段式点击**（宝石与鬼魂项逻辑一致，总开关独立）：
```lua
if self._active ~= target then
    on_activate(target)        -- 第一下：切状态，不动总开关（鬼魂=set_active("none")）
else
    on_toggle_multi()          -- 已在该状态：切该状态下的总开关
end
```
- 总开关是独立 netvar：开的状态下红换蓝仍是开（on_activate 不碰 multi_active）。
- 轮盘中心单独入口 `_ToggleCenterOnly()`：只切总开关，绝不改法杖状态。
- 服务端 `set_active` 原有「再次点当前项 → 清空」分支不再由客户端触发（客户端改用 toggle），保留兼容。

**非等分扇区**：等分 7 项时最边缘红/橙只有半档角度（ly>=0 砍掉下半），容易脱手收起。
改用下边界数组（度，从正右 0 到正左 180）：
```lua
local FAN_BOUNDS = { 146, 123.6, 101.2, 78.8, 56.4, 34 }  -- 前6项下边界，末尾默认第7项
local deg = math.deg(ang)
local idx = #GEMS
for i = 1, #FAN_BOUNDS do
    if deg >= FAN_BOUNDS[i] then idx = i; break end
end
```
边缘项各 34°、中间 5 项各 22.4°；外半径 +22→+34、ly 门禁 0→-14 进一步防收起
（手杖格在中心下方约 100 单位，-14 仍不吞）。

**解锁态提亮**：未解锁 tint 0.5 / 已解锁未选中 0.85 / 选中 1 + Additive 纯白同图叠层；
hover 0.62→0.9。解锁白光层 `img._shine` 与激活 glow `img._glow` 分离，各自 Show/Hide。

Case: hcane 5.6.21。

## 26. 交错双环轮盘 / 解锁态对比 / tooltip 两类规整（hcane 5.6.22）

**交错双环布局**：7 项按 ring 字段分内外两圈，同一角度扇区判定不变（命中按角度不按半径）：
- GEMS 每项加 `ring = "in"|"out"`；构造时 `radius = (gem.ring=="in") and R_IN or R_OUT`，
  `x,y = dx*radius, dy*radius`。
- 本项目：蓝/none/绿 内圈 R=62，红/紫/黄/橙 外圈 R=108，`FAN_OUTER_RADIUS = R_OUT + 34`。
- 好处：内圈填中间空白、内外交错让每项扇区不挤；命中判定只看角度，双环不影响扇形逻辑。

**解锁态视觉差距**：光调单项 tint 不够——未解锁别压到 0.2 以下（深色背景看不见、被误判 UI 消失），
配合"已解锁满亮 + 常驻白光 Additive 叠层"拉开对比：
```lua
r,g,b = usable and 1 or 0.32
img._shine:SetTint(active or hovered and 0.8 or 0.3, ...)  -- 已解锁常驻 0.3，选中/hover 0.8
```
未解锁 `shine:Hide()`。已解锁未选中也常驻弱白光，一眼可辨。

**tooltip 类型规整**：DST tooltip 文本别堆语义说明；本项目只留两类——
未激活宝石=`左键图标 + 宝石名`，已激活/none/中心/无命中=只左键图标。
UI 本身就是宝石图标，激活态不必再重复名字。

Case: hcane 5.6.22。

## 27. 双环回退单环 + 「向内放大」+ tooltip 随状态刷新（hcane 5.6.23）

**交错双环的坑**：GEMS 按 ring 分内外圈后，图标画在半径 62/108 两圈，但命中扇区仍按
atan2 角度均分——视觉位置与角度扇区对不上，玩家感觉"选取是乱的"。
7 项小半径轮盘不要做双环；恢复单环 `GEM_RADIUS`（本项目 82）让视觉和扇区一一对应。

**「向内放大」而非向外**：hover/选中时 `scale 0.68→0.9` 若只改 scale，图标向外顶到手杖格。
正解：放大同时把位置向圆心收——
```lua
local k = enlarged and 0.80 or 1
img:SetPosition(base.x * k, base.y * k)   -- dx/dy 方向不变，角度扇区命中不受影响
```
`base.x/base.y` 是原始 (dx*R, dy*R)，乘 k 只缩半径不改角度。

**tooltip 随状态刷新的隐藏坑**：tooltip 只在 `_ApplyHover` 里更新，而 `_ApplyHover` 开头有
`if hover_kind==kind and hover_idx==idx then return end` 早退。玩家点击激活宝石后 hover 位置没变，
tooltip 停在旧的"左键+宝石名"，看起来像"激活态也显示名字"。
修法：在 `RefreshVisual()` 末尾调 `_UpdateTooltip(self._hover_kind, self._hover_idx)`，
保证 active/unlock 变化后即使鼠标不动也重刷。

Case: hcane 5.6.23。

## 28. 轮盘半径调整只动 R 与外边界，角度扇区不动（hcane 5.6.24）

**加大半圆轮盘半径**：只改 `GEM_RADIUS`（本项目 82→104）与 `FAN_OUTER_RADIUS = GEM_RADIUS + 余量`，
`FAN_BOUNDS` 角度边界与 `atan2` 命中映射**完全不动**——半径只决定图标画在哪，
扇区归属只看角度，所以放大后仍是一一对应的扇形命中。

**hover 放大方向**：`scale 0.68→0.9` 时——
- 向外放大（本项目最终选择）：只 `SetScale`，`SetPosition(base.x, base.y)` 固定原半径；
- 向内放大：位置乘收拢系数 `k`（如 0.8）。用户反馈视觉怪（图标挤向中心、与状态格重叠感），
  半圆轮盘推荐向外放大 + 半径足够大（104）让边缘项自然避开手杖格。

Case: hcane 5.6.24。

## 29. tooltip 极简：只左键图标 + 未激活项附 prefab 代码（hcane 5.6.25）

轮盘这类"图标本身就是说明"的 UI，tooltip 别堆中文描述：
- 默认/已激活/none/中心/无命中 → 只 `local_control(CONTROL_PRIMARY)` 左键图标；
- 仅未激活宝石项 → 左键图标 + prefab 代码（`gem.tex:match("(.+)%.tex$")`，如 redgem/bluegem）。
比中文名更短，也不会因激活态文案不刷新而被误判为"tooltip 没更新"。

Case: hcane 5.6.25。

## 30. 状态按物品实例记忆（per-inst netvar）+ 均分扇区（hcane 5.6.26）

**per-inst 状态同步范式**（多把同类物品各自记忆 active/multi/unlock）：
在 `AddPrefabPostInit(prefab)` 里建 netvar，**必须放在 `if not TheWorld.ismastersim then return end`
之前**（否则客户端没有该 netvar，`:value()` 崩）：
```lua
inst._gem_net = net_string(inst.GUID, "_gem_net", "CaneGemDirty")
inst._multi_net = net_bool(inst.GUID, "_multi_net", "CaneMultiDirty")
inst._unlock_net = net_string(inst.GUID, "_unlock_net", "CaneUnlockDirty")
```
- ⚠️ **不能复用服务端普通字段同名**（如 `inst._hcane_active_gem` 是字符串，能力逻辑读它；
  覆盖成 netvar 对象会让 `== "red"` 全失效）。用独立名字 + 一个 `sync_net()` 函数统一推送。
- 所有改状态入口都调 `sync_net()`；客户端 itemtile 从 `self.item.<netvar>:value()` 读并监听
  `<event>Dirty`（事件源 = self.item），不再依赖"装备时快速卸装重建 ItemTile"那种只对装备生效的刷新。
- **玩家级 classified netvar 保留为「当前选中物品状态镜像」**：全局 UI（只有一个、无实例引用）
  继续读它；服务端在状态变化/装备切换时把当前物品状态推到镜像。两条路并行不冲突。
- 存档：`OnSave/OnPreLoad` 把状态写到物品自身 data（不是世界 persistent string），
  换人持有照样恢复。解锁表序列化为逗号串。

**均分扇区 + 边缘超出上半圆**：7 项图标中心 180°..0°（每档 30°），边界取相邻中点
`{165,135,105,75,45,15}`；红/橙中心在端点，扇区一半超出上半圆 15°：
```lua
local deg = math.deg(math.atan2(ly, lx)); if deg < 0 then deg = deg + 360 end
if deg >= 345 then idx = 7                       -- 橙超出
elseif deg <= 195 then lookup_bounds(deg)        -- 上半圆 + 红超出
end                                              -- 195..345 不命中（避免吞下方物品格）
```
⚠️ 判定顺序：先判 `deg >= 345`（橙超出），再判 `deg <= 195`；若先判 `deg >= 180`
会把 345..360 误吞（atan2 负值 wrap 到 345+）。

Case: hcane 5.6.26。

## 31. 全局 UI 按 GUID 绑定目标物品 + 直接读其 netvar（hcane 5.6.27）

**问题场景**：一个全局 UI（如轮盘）视觉锚定在某件物品 A 上，但状态/操作却走"玩家级镜像"
或"装备栏优先 / FindItems 第一件"→ 多件同类物品时，看 A、改 B，且镜像推 B 的空解锁
会让整圈图标全黑。

**修法三件套**：
1. **客户端锚点写 GUID**：itemtile 写 `controls.hcane_gem_anchor` 时同步写
   `controls.hcane_gem_focus_guid = self.item.GUID`（同一函数内写，保证两者指向同一件）。
2. **RPC 带 GUID**：widget 回调取 focus guid → `SendModRPCToServer(RPC, key, guid)`；
   服务端 `AddModRPCHandler("ns","evt", function(player, key, guid)
     local item = GetItemByGUID(player, guid) or fallback
   end)`。
3. **UI 直接读目标物品 netvar**：`Ents[guid]` 取实体，读 `item._xxx_net:value()`，
   监听以该实体为事件源的 dirty；焦点切换时 `RemoveEventCallback` 解绑旧的再绑新的
   （在 OnUpdate 里每帧只比对实体引用，不变则早退）。玩家级 classified 镜像降级为
   "实体未就绪时的首帧回退"。

按 GUID 取实体（两端通用，官方 chathistory.lua:68 / entityscript.lua:178）：
```lua
local item = Ents ~= nil and Ents[guid] or nil
if item == nil or not item:IsValid() or item.prefab ~= "cane" then return nil end
-- ⚠️ 服务端必须校验归属，防伪造 GUID 操作别人的物品
local owner = item.components.inventoryitem and item.components.inventoryitem:GetGrandOwner() or nil
if owner ~= player then return nil end
```
注意：netvar 用物品自身 GUID 建，所以客户端 `item.GUID` 与服务端实体 GUID 天然一致，
可直接跨 RPC 传。

**配置合并**：当"总开关"和"右键开关"两个配置语义重叠时，删掉其中一个（保留功能开关），
把两个入口（use 组件 + UI 点击）都指向同一个 `ToggleXxx` 函数，函数内用功能开关门禁，
状态自然分叉不了。删配置时记得清 `config` 表读取 + 所有引用 + modinfo 选项。

Case: hcane 5.6.27。


## 31b. 更正：全局 UI 若只服务「装备栏物品」，优先简化而非 GUID 焦点（hcane 5.6.28）
§31 的 GUID 焦点方案适用于「UI 可锚定任意同类物品」的场景。若需求收敛为
**只有装备栏那件可操作**，GUID 传递/实体监听属于过度设计，5.6.28 已移除：
- 服务端镜像/三个 RPC 一律固定 `GetEquippedCane(player)`（装备栏优先，回退第一把）；
- 客户端轮盘只读玩家级 classified 镜像，`_BindNetListeners` 只监听 classified dirty；
- itemtile 用官方 `item.replica.equippable:IsEquipped()` 判定是否写 `controls.hcane_gem_anchor`，
  并用 0.5s 周期任务复核（装备/卸下不一定重建 ItemTile），卸下即清锚点；
- 轮盘 `OnUpdate` 每 0.5s `_CheckHasCane` 只看 hands 槽，未装备则整体隐藏；
- 物品角标与轮盘锚点拆开：角标（宝石贴图）放格子左上角，锚点用独立隐形 Widget 固定在格子正上方。
结论：**先确认 UI 的服务范围再选同步方案**；范围=装备栏时镜像足够，范围=任意物品才上 GUID。


## 32. 装备切换后全局 UI 全黑：客户端主动请求服务端补推镜像（hcane 5.6.29）
**症状**：多件同类装备切换时，UI 读玩家级 classified 镜像，切换瞬间镜像还是空的/旧件的，
宝石轮盘整圈全黑；服务端虽有 `equipped` 事件同步，但事件顺序/owner 归属可能晚于 UI 首帧。
**修法**：
1. 新增轻量 RPC：`AddModRPCHandler("ns","refresh_state", function(player)
     SyncXxxStateToClient(player) end)`；
2. 客户端 UI 的周期检查（如 0.5s `_CheckHasCane`）缓存当前装备实体 GUID，
   **只在 GUID 变化**时发一次 `SendModRPCToServer(MOD_RPC["ns"]["refresh_state"])`；
3. 随后 `DoTaskInTime(0.15/0.5, 刷新本地显示)` 吃掉晚到的 netvar dirty；
4. 服务端装备事件同步后加 `DoTaskInTime(0.1, 再同步一次)`，避开 owner 归属未稳定窗口。
注意：GUID 变化检测只在客户端做（企图片段）/不需要跨 RPC 传，避免 5.6.27 那种焦点链路复杂度。


## 33. 冰冻强度：coldness（越抗性门槛）与 freezetime（冻结时长）是两个参数（hcane 5.6.31）
官方冰杖冰魔杖 `staff.lua`：icestaff=冷度1 / icestaff2=2 / icestaff3=3，
`staff_common.lua:201` 统一 `AddColdness(inst.icestaff_coldness or 1)` —— **都不传 freezetime**。
`freezable.lua:137 AddColdness(coldness, freezetime, nofreeze)`：
- 第 1 参 coldness = 累积冷度，只用来越过目标 `ResolveResistance()` 触发冻结；越高越能一次冻住高抗性/boss。
- 第 2 参 freezetime = 冻结时长；**不传则用 `wearofftime` 默认 10 秒**（freezable.lua:44），
  `Freeze(freezetime)` → `StartWearingOff(freezetime or wearofftime)`。
- ⚠️ 所以"冰杖不够强"若指冻住时长短，加 coldness 无效，必须传第 2 参；若指冻不住高抗性怪，才加 coldness。
hcane 5.6.31：`AddColdness(16+16)`=32（主目标 + 群攻），远超 icestaff3 的 3，保证一次冻住高抗性目标；
冻结时长仍默认 10s（与官方一致，用户本次只要冷度提升）。
**递减机制**：同一目标反复被冻，`extraresist` 累加（`Freeze` 里 +resistance*0.25，上限 resistance*2.5），
`ResolveWearOffTime` 会按比例缩短时长（最低 10%）——连冻会越来越难，设计上防止无限控。


## 33b. 更正：hcane 冰杖最终写法是 AddColdness(16, 16) 而非 16+16（5.6.32）
§33 曾记"hcane 5.6.31 用 AddColdness(16+16)=32 冷度"，用户随后明确更正为
**`AddColdness(16, 16)`**：第 1 参 coldness=16（越抗性门槛，强于 icestaff3 的 3），
第 2 参 freezetime=16 秒（冻结时长，强于默认 10 秒）——两个维度都更强。
记法：逗号是"冷度+时长"，加号是"冷度累加"，别混。主目标与群攻两处都要一致改。


## 34. 批量扫描解锁：一次 FindItems + prefab 集合，避免逐 key 重复扫背包（hcane 5.6.33）
**场景**：解锁条件从「持有单颗对应宝石」扩到「持有同色宝石/月眼/护符/法杖任一」，
外加「持有彩虹/不朽宝石解锁全部」。若对每个 key 各调一次背包查找 = 6 次线性扫描。
**做法**：`inv:FindItems(function() return true end)` 一次取全部（含装备栏），
建 `prefab→true` 集合，再对每个 key 的 prefab 列表做 O(1) 查找；
"全解锁宝石"单独一个列表，命中即把所有未解锁 key 一次写入。
**开销**：一次 15 格+装备槽扫描，只在「点灰宝石 / 开关手杖」手动操作时跑，非每帧，可忽略。
**触发点合并**：右键 use 与轮盘 UI toggle 都走同一个 `ToggleCaneActive`，在里面挂一次
`AutoUnlockGemsOnToggle(player, cane)`，两个入口自动共用，无需各写一遍。
**prefab 名核对**（官方源码）：月眼 `colour.."mooneye"`（mooneye.lua:90）、
护符 `red/blue/purple/orange/green/yellowamulet`（amulet.lua:625-631）、
法杖 `firestaff/icestaff/icestaff2/icestaff3/telestaff/orangestaff/greenstaff/yellowstaff`（staff.lua:301-309）。


## 34b. 虹彩法杖 opalstaff 与彩虹宝石同为「全解锁材料」（hcane 5.6.34）
`opalstaff` 是官方 prefab（`staff.lua:309` 的 `Prefab("opalstaff", opal, ...)`，月台解锁的虹彩法杖），
不在 `dst-item-names.md` 对照表里但确实存在（`moonbase.lua:21 MORPHED_STAFF = "opalstaff"`）。
hcane 全解锁材料表：`GEM_ALL_UNLOCK_PREFABS = { "opalpreciousgem", "opalstaff", "immortal_gem" }`，
持有任一直接解锁六色。注意区分：opalpreciousgem=彩虹宝石（不可装备的材料），opalstaff=虹彩法杖（可装备武器）。


## 35. hslot 月眼解锁同样支持「彩虹系物品全解锁」（4.6.1）
hslot 六月眼解锁存 `UNLOCK_DATA[userid][container_key]`，netvar `_hslot_unlock` 同步给轮盘 UI。
4.6.1 加 `ALL_UNLOCK_PREFABS = { "opalpreciousgem", "opalstaff", "immortal_gem" }`（与 hcane 对齐）
+ `PlayerHasAllUnlockItem`（inv:FindItem 匹配列表），两个入口都挂：
1. `hslot_pocket.unlock` RPC：持有任一彩虹物品 → 点任意灰月眼把 KEY_TO_PREFAB 全部 key 写 true；
2. `AutoUnlockOwnedMoonEyes`（进图/换世界自动扫）：彩虹物品命中则一次全解锁，否则逐月眼扫。
⚠️ hslot 版本原本是两段式 4.6，AI 改动按铁律升三段式 4.6.1（两段式留用户上传前手动收尾）。


## 36. 解锁扫描统一单入口 + 多触发点（hslot 4.6.2）
**模式**：把"扫描并解锁"抽成唯一函数 `ScanUnlockAll(player, retry, hint_key)`，
内部统一处理：unlock_data_loaded 门禁（全量覆盖写前必须等旧记录并入）→ 彩虹物品全解锁 /
逐月眼扫实物 → 存盘 → SyncUnlockToClient → 可选提示（hint_key 非 nil 才 Say，避免刷屏）。
**多个触发点全部调它**（逻辑只有一份）：
- 进图/换世界：`AutoUnlockOwnedMoonEyes(player, retry)` = 薄封装 `return ScanUnlockAll(player, retry)`；
- 点灰月眼 unlock RPC：`ScanUnlockAll(player, nil, key)`（带提示）；
- 切斯特轮盘 Open/Close：widget 构造加 `on_scan` 回调 → 发 `scan_unlock` RPC → 服务端 `ScanUnlockAll(player)`（静默）；
- 重新进入存档：`LoadUnlockData` 回调置 `unlock_data_loaded=true` 后，遍历 AllPlayers 调 `ScanUnlockAll(player)`。
⚠️ 前置声明坑：`LoadUnlockData` 在文件前部（148 行），`ScanUnlockAll` 定义在 924 行——
必须先 `local ScanUnlockAll`（147 行），定义处改为 `ScanUnlockAll = function(...)`，
否则回调里引用到全局 nil。回调是 DoTaskInTime 后跑，那时已赋值，安全。
⚠️ 两端都要 AddModRPCHandler（新 RPC id 才能从客户端发出）。

## 37. 无敌护盾 + 反伤（铥矿皇冠 forcefield + 骨头盔甲反伤混合，水中木 2.6.1）
**来源**：官方 `hats.lua` 的 `fns.ruins`（ruinshat）源码确认 + 项目背包强化 mod 反伤写法。
**官方 forcefield 机制**（不是给 health 加 invincible）：
```lua
inst:AddTag("forcefield")
inst._fx = SpawnPrefab("forcefieldfx")          -- 护盾特效
inst._fx.entity:SetParent(owner.entity)
inst._fx.Transform:SetPosition(0, 0.2, 0)
inst.components.armor:SetAbsorption(TUNING.FULL_ABSORPTION)  -- 关键：护甲全额吸收
inst._task = inst:DoTaskInTime(duration, unproc)
-- unproc：RemoveTag("forcefield") + kill_fx + SetAbsorption(原吸收率) + Cancel task
```
**关键事实（combat.lua GetAttacked 源码确认）**：
- `health:IsInvincible()` 为真 → 推 `blocked` 事件、不死扣血、返回 false；
- 护甲 FULL_ABSORPTION 只是吸收伤害不设 invincible → 仍推 `attacked` 事件（damage 可能为 0）。
- 所以「护盾期间反伤」要同时监听 `attacked` + `blocked` 两个事件，否则某些免伤源下收不到。
**反伤（照背包强化 mod）**：`attacker.components.combat:GetAttacked(attacker, dmg, inst, stimuli)`
（第一参是受害者=攻击者自己），过滤标签：bramble_resistant/INLIMBO/FX/invisible/wall/
notarget/noattack/flight/playerghost/NOCLICK + `owner.components.combat:IsAlly(attacker)` 排除友军。
音效 `dontstarve/common/together/armor/cactus`。
**⚠️ 玩家互殴无限递归崩服**：两个同款反伤装备的玩家对打，A 反伤 B → B 反伤 A 循环。
修法：反伤时给 `GetAttacked` 第 4 参传 `stimuli="xxx_reflect"`，
handler 开头 `if data.stimuli == "xxx_reflect" then return end` 断链——反伤伤害不再触发反伤/续盾。
**护盾刷新**：每次 roll 命中就 `Cancel` 旧 task 再 `DoTaskInTime(duration)` 重置到满时长
（不叠加），可无限续盾；触发概率 `math.random() < chance`，跳过 `data.redirected`。
**挂载**：equippable.onequipfn/onunequipfn 里 ListenForEvent/RemoveEventCallback(owner)，
onunequip 与 OnRemoveEntity 都要调 ShieldEnd 清理 task/fx/吸收率，防泄漏。

## 37b. 更正：要物理+位面全免必须用 resistance 组件，不是 armor FULL_ABSORPTION（水中木 2.6.2）
**踩坑**：§37 用 `armor:SetAbsorption(TUNING.FULL_ABSORPTION)` 做无敌盾——只能挡物理。
位面伤害 spdamage 在 `inventory:ApplyDamage` 里走另一条 `SpDamageUtil.GetSpDefenseForType`
路径，armor 吸收率管不到 → 玩家照样掉血。
**正解（照官方 armorskeleton armor_skeleton.lua）**：给装备加 `resistance` 组件：
```lua
inst:AddComponent("resistance")
inst.components.resistance:SetShouldResistFn(function(shield_inst)
    return shield_inst:HasTag("forcefield")  -- 仅护盾期抵抗
end)
-- 护盾期不必 AddResistance/_Remove：官方是常驻 tags + ShouldResistFn 门禁
-- 本例用 ShouldResistFn 门禁即可，tags 可一开始就加好或按状态增删
local RESIST = { "_combat", "explosive", "quakedebris", "lunarhaildebris",
                 "caveindebris", "trapdamage", "rock_tree" }
```
`_combat` 标签匹配所有带 combat 组件的攻击者（含位面攻击者），是物理+位面全免的核心。
**源码链路确认**：
- `inventory:ApplyDamage` 扫描**所有装备槽**，命中 resistance 且与 armor 是 `if/elseif` →
  `ResistDamage()` 后直接 `return 0, nil`（物理 damage=0 且 spdamage=nil，一起归零）。
- `combat:GetAttacked` 收到 damage=0/spdamage=nil → 走 `blocked=true` 分支 →
  推 `"blocked"` 事件（data 带 attacker，**无 stimuli 字段**），不推 `"attacked"`。
**⚠️ 反伤要挂 `blocked` 事件**：resistance 全免时推 blocked 不推 attacked，
只听 attacked 会漏反伤；应同时听 attacked+blocked（背包强化 mod 双监听就是这个原因）。
**⚠️ 断链不能用 stimuli**：blocked 事件无 stimuli 字段，用 stimuli 标记断链会失效 →
两个同款装备玩家互殴无限递归崩服。改用闭包共享 `local reflecting` flag：
反伤前置 true、调完 `GetAttacked` 置 false，handler 开头 `if reflecting then return end`。

## 37c. 更正：resistance 必须 AddResistance 才生效 + 硬直免疫真相 + shadow_shield 特效（水中木 2.6.3）
**踩坑（实测防护没生效）**：§37b 只定义了 `SHIELD_RESISTANCES` 标签表 + SetShouldResistFn，
但**漏了 `AddResistance(tag)`** → `HasResistance()` 遍历空 tags 永远返回 nil →
ApplyDamage 里 resistance 分支不命中 → 伤害照旧走 armor 36/66 吸收。
**正解**：护盾开启时逐个 `AddResistance(tag)`，结束时 `RemoveResistance(tag)`（成对！）。
ShouldResistFn 用私有 `shield_active` 标志门禁，别用官方 forcefield tag（避免语义冲突）。
**硬直免疫真相（SGwilson.lua 源码确认）**：玩家受击硬直只由 `"attacked"` 事件触发
（`inst.sg:GoToState("hit", ...)`）。resistance 生效 → combat 推 `"blocked"` 不推 attacked
→ 根本不进 hit → **硬直自动免疫，无需额外代码**。armorskeleton 本身就没硬直免疫代码。
**shadow_shield 特效（fx.lua / prefabs/fx.lua 确认）**：
- prefab 名 `shadow_shield1`~`6`，bank/build=`stalker_shield`，anim=`idle1/2/3`，
  4~6 是 3~6 的水平镜像；由 MakeFx 生成，约 1s 后 `animover` 或 `DoTaskInTime(1)` 自动 Remove。
- ⚠️ 清理用 `fx:Remove()`，**不是** forcefieldfx 那种 `kill_fx()`。
- 官方 PickShield：主盾(3/6)带 1.2s 冷却，随机 `flipoffset=0或3`，避免全是主盾。
- 持续护盾要 `DoPeriodicTask(0.9, spawn)` 周期刷新视觉；每次抵挡再闪一次给反馈。

## 38. 右键 use 组件与轮盘开关解耦：不注册 useableitem = 右键恢复官方卸装备（hcane 6.0.1）
**需求**：配置「禁用右键开关」后，右键装备栏物品应恢复成官方默认（卸下装备），
但轮盘中心点击仍要能切换同一个总开关。
**机制确认**：DST 里装备栏物品右键行为由 `useableitem` 组件决定——
- 有 `useableitem` 且 SetOnUseFn → 右键被 use 抢走（触发切换逻辑）；
- **没有 useableitem → 右键走官方默认：从装备栏卸下（Unequip）**。
所以「禁用右键开关」的正确实现是**条件注册**：`if config.tool_enable then inst:AddComponent("useableitem") ... end`，
而不是注册后靠 onusefn 里 return false 或让总开关门禁拦（那样右键仍被吞，无法卸装备）。
**解耦要点**：配置一旦只负责"是否注册右键 use"，就必须移除它在其它逻辑里的门禁，
否则轮盘切了 total switch 也不生效：
- 总开关函数 `ToggleCaneActive` 内不得再 `if not config.tool_enable then return end`；
- 工具组件 `AddToolComponents` / `UpdateToolState` 只认 `inst.all_active`，不叠加 tool_enable 门禁。
**轮盘侧**：轮盘 UI 与 toggle_multi RPC 只受独立的「轮盘显示」配置(GEM_ENABLED)控制，
不碰右键配置 → 天然两条独立入口，共用 all_active + netvar 镜像同步即可。

## 39. forcefieldfx（铥矿皇冠护盾）正确用法 + 呼吸灯叠加（水中木 2.6.4）
**forcefieldfx prefab 源码确认**（prefabs/forcefieldfx.lua）：
- networked 实体（AddNetwork + SetPristine）：bank/build=`forcefield`，anim=`open`→`idle_loop`(循环)。
  带 Light + SoundEmitter(loop 音)，`_lightframe`/`_islighton` 是 netvar 驱动光圈明暗。
- **持续特效**，不是 shadow_shield 那种 1s 消失的 MakeFx → 只需 spawn 一次常驻，
  不要 DoPeriodicTask 周期重刷（会和 kill_fx 的 close 动画打架闪烁）。
- 清理必须调官方 `inst.kill_fx()`：播 `close` 动画 + 关灯渐暗 + DoTaskInTime(0.6, Remove)；
  **不能直接 Remove()**（会硬消失没有渐隐）。kill_fx 只在服务端存在（SetPristine 后赋值）。
- spawn 后 `fx.entity:SetParent(owner.entity)` + `fx.Transform:SetPosition(0, 0.2, 0)`（官方做法）。
**叠加呼吸灯**：networked 实体的 `AnimState:SetAddColour` 服务端设置会同步客户端（同手杖呼吸灯），
用 `DoPeriodicTask(0.05)` + HueToRGB 色相循环 + sin 呼吸亮度：`SetAddColour(cr*i, cg*i, cb*i, 0)`。
**换 shadow_shield → forcefieldfx 要一并删除的旧逻辑**：PickShield 随机变体(1~6)、
shadow_shield 的 0.9s 周期 `DoPeriodicTask` 刷新、受击时重新 SpawnShieldFx 闪盾——
forcefieldfx 常驻 + 呼吸灯本身就是持续反馈，这些全多余且会造成闪烁。
**续盾**：只重置 shield_task 时长，不重建 fx（`if shield_fx==nil or not shield_fx:IsValid() then spawn end`）。

## 40. 轮盘 UI 开合记忆空间状态 + 月眼自动拾取到对应空间（hslot 4.8.1）
**需求A：关闭切斯特轮盘 → 关全部月眼空间；再打开 → 恢复关闭前打开的那几个。**
**实现**：客户端 widget 的 `Open()/Close()` 各发一个轻量 RPC，服务端做实际开关：
- `ui_close_all`：遍历六色 key（`hslot/purple_fish/orange_fish/yellow_fish/rabbitkinghorn/shadow`），
  `container:IsOpenedBy(player)` 为真才记录 key + `container:Close(player)`（只关本人视图，不影响他人）；
  快照存 `DIAL_SPACE_SNAPSHOT[userid]`。
- `ui_restore`：读快照，逐个 `IsUnlocked` 门禁 + `not IsOpenedBy` 检查后 `container:Open(player)`。
- 关闭期间用户用其他方式新开的空间不在快照里 → restore 不碰它（符合"重新open之前的即可"）。
**接线**：`ChesterDial` 构造多传两个回调 `on_close_all`/`on_restore`，在 `Close()`/`Open()` 里调用。
**需求B：地上月眼像眼骨一样自动拾取周边物品到对应空间。**
**关键事实（官方 mooneye.lua 源码确认）**：月眼 prefab 带 `donotautopick` 标签！
现成的 `AutoCollectItems` 排除列表已含 `donotautopick` → 月眼不会自收/互收，无需额外过滤。
**实现**：把 `AutoCollectItems(inst)` 泛化为 `AutoCollectItems(inst, target_key)`，
`target = target_key or "rabbitkinghorn"`（眼骨/星空走默认不变）；
`TheWorld:GetPocketDimensionContainer(target)` 拿目标容器。
月眼 postinit 里 `if config.mooneye_auto_collect and auto_get_range>0 then
  inst:DoPeriodicTask(1.6, AutoCollectItems, nil, target_key) end`
（⚠️ DoPeriodicTask 第4参起才是传给 fn 的额外参数，第3参 nil 是 initialdelay）。
**月眼→空间 key 映射**（与各月眼开箱 RPC 一致）：绿=`rabbitkinghorn`、红=`shadow`、
蓝=`hslot`、紫=`purple_fish`、橙=`orange_fish`、黄=`yellow_fish`。

### 40b. DoPeriodicTask 额外参数透传（scheduler.lua 源码确认）
`inst:DoPeriodicTask(period, fn, initialdelay, ...)`：fn 第1参自动是 inst（entityscript 把 self 塞进 ... 首位），
之后才是你传的额外参数。`Periodic.arg = toarrayornil(...)` → 执行时 `k.fn(unpack(k.arg))`。
所以 `inst:DoPeriodicTask(1.6, AutoCollectItems, nil, key)` → `AutoCollectItems(inst, key)`。
⚠️ 想传额外参数必须占掉第3参 initialdelay（传 nil），不能直接写第3参当参数。

## 41. 右键检查切换实体状态：采集任务 + 炫彩与空间开关解耦（hslot 4.8.2）
**需求**：地上月眼像眼骨一样自动拾取，但改成「右键检查月眼」触发——开空间的同时开采集+炫彩，
再检查一次关采集；空间开关有多种入口（轮盘/H键/右键检查），采集必须只受右键检查控制，二者独立。
**实现要点**：
- 常驻 `DoPeriodicTask` 改为挂在实例上的 `inst._hslot_toggle_collect = function(viewer) ... end` 闭包，
  闭包内维护 `collect_task`/`rainbow_task` 局部引用，toggle 时 Cancel/重启。
- **挂载位置**：各色月眼 postinit 的 `inspectable.GetDescription` 劫持里调用 toggle，
  不套 `config.colormooneye_toggle`（那是空间开关配置）：采集只在右键检查时切，与空间开关彻底解耦。
- **炫彩**：月眼是 networked 实体（官方 mooneye.lua 有 AddNetwork+SetPristine），
  服务端 `inst.AnimState:SetAddColour` 同步客户端；用 `DoPeriodicTask(0.05)` + HueToRGB +
  `sin(t*2π/1.2)` 呼吸亮度，停止时 Cancel + `SetAddColour(0,0,0,0)` 还原本色。
- **防泄漏**：`ListenForEvent("onremove")` 里 Cancel 两个 task；眼骨/星空原本的常驻采集任务保留不动。
- 月眼自带 `donotautopick` 标签（官方源码确认），不会自收/互收。

## 42. 四色月眼增强按钮的彩虹宝石门槛统一化（hslot 4.8.3）
**背景**：蓝/紫/橙/黄四色口袋空间的 buttoninfo 按钮各自绑定一个 `fn`：
- 蓝 `hslot_btn_fn`（内联实现）：可堆叠物 +16 + 深度复制第一个 bundle（含 unwrappable.itemdata）
- 紫/橙/黄 `MakeGemPowerBtn(min_gems, effect_fn, say_text)` 工厂：耐久修满/堆叠×2/新鲜度修满
**门槛统一**：用户要求四色触发门槛都改成 16 颗 `opalpreciousgem`（彩虹宝石）：
- 蓝：`if gem_total > 10` → `>= 16`
- 紫/橙/黄：`MakeGemPowerBtn(5/15/5, ...)` → 全部 `16`
⚠️ 门槛只改"需要持有多少颗"，实际消耗仍是每次 1 颗（`ConsumeOneGem` / 蓝眼的 RemoveItemBySlot 减 1）。
⚠️ 四色 `fn` 都在服务端 `inst.components.container.widget.buttoninfo.fn`；
客户端 `container_replica` 只补 `sortonly_btn_fn` 发 `RPC.DoWidgetButtonAction`，由服务端执行真正 fn。

## 43. 客户端独立排序显示（按 GUID 冻结）+ 官方口袋容器拖动复位（hslot 4.8.4）
**需求A：点排序只改自己界面；别的玩家顺序不变；重新打开才同步空间当前顺序。**
**核心难点**：DST 容器槽位是服务端同步的，服务端 `ArrangeContainerItems` 会把物品搬到别的槽。
原 UI 用「槽位号冻结」（`_view_slots` 列表）→ 别人一整理，同一批物品换个槽，我这边显示就跟着变了。
**正解**：显示顺序按**物品身份 GUID**冻结，而不是槽位号：
- `self._display_guids[i]` = 固定长度(= numslots) 的身份数组，空格留洞；
  取走物品原位留洞（保留"冻结布局"手感），服务端换槽时按 GUID 找回新槽位。
- `self._guid_slot[GUID]` 每次刷新重建（GUID → 当前槽位），`RebuildViewSlots` 按身份数组顺序
  把 GUID 映射回槽位；`_display_guids` 只在自己点整理时才改。
- 首次打开 `_display_guids == nil` → 照服务端当前槽位顺序建序列 → 重新打开自动同步空间原本顺序。
- 点整理：`SortDisplayLocal()` 本地按 prefab 排 `_display_guids`，**仍发原 RPC**（服务端负责合并堆叠
  + 彩虹宝石增强），所以功能是"显示本地化、数据照旧同步"。
- ⚠️ 服务端整理是「全部取出→再放回」，物品会短暂不在容器里 → 必须给 1.5s 宽限期
  （`_guid_last_seen[GUID]`）才判定为移除，否则同一批物品会被补到别的显示位 → 顺序错位。
**需求B：红/绿官方口袋格子（shadow_container / rabbitkinghorn_container）加移动复位。**
- 官方 `ContainerWidget:Open` 有 `if widget.pos then self:SetPosition(widget.pos) end`
  （这两容器默认 `(0,220)`）→ 必须在我们的 Open hook 里 `old_Open` **之后**套回用户偏移。
- 同样用 world_scale 动态测量 + 起始快照法做右键拖动；命中判定 `abs(lx)<=130, -220<=ly<=150`；
  `TheInput:AddMouseButtonHandler` 里左键复位要排除 invslot / button 的 `HitTest`
  （否则抢走取物和按钮点击）；中键整块面板复位。
- 位置按容器 key 存 `TheSim:GetPersistentString/SetPersistentString`；
  Close / Kill hook 里 `Remove()` 掉 mouse/move handler 防重复注册。

## 45. itemtile 状态 UI 三处坑 + 彩虹宝石贴图（hcane 6.2.2 / hslot 4.8.6）
- 彩虹宝石贴图：`opalpreciousgem.tex` 在官方 `images/inventoryimages.xml`（不是 inventoryimages1.xml）；
  写法 `(GetInventoryItemAtlas(tex) or "images/inventoryimages.xml")` → `Image:SetTexture(atlas, tex)`。
  开=色相循环 `SetTint` + Additive glow 层；关=重置 `(1,1,1,1)` 并隐藏 glow。
- ⚠️ 月眼没有 `equippable` 组件：`item.replica.equippable:IsEquipped()` 永远 false，
  拿它当 itemtile UI 门禁 → 灯泡/炫彩永远不出现。状态 UI 直接按 `item._xxx_net:value()` 显示。
- ⚠️ 字形 `Text:SetColour` 做「亮/暗」区分视觉不可靠 → 状态开关改用 Image 贴图 + `SetTint` / Additive glow。
- ⚠️ itemtile 状态若只挂在其它系统的 dirty 回调上，关掉那个系统（如六色宝石）后开关切换不再刷新。
  修法不是轮询：用**无条件存在的玩家级 classified netvar**（如 `cls._hcane_multi_active`）+ 监听其 dirty
  （`hcaneMultiActiveDirty`，带 0.1s×60 重试绑定）。`caneon` 之类服务端 Tag 不会同步到客户端，轮询也读不到真值。

## 46. 状态检测型轮询一律改事件驱动（hcane 6.2.4 / hslot 4.9.1）
**判据**：`DoPeriodicTask(N, fn)` 里 fn 只是「读某个状态 → 决定显隐/锚点」而无累计/动画/定时功能 → 多余，改事件。
视觉动画（0.05s 炫彩/呼吸/SetTint 循环）和功能定时（拾取/采集/整理/温控/耕地）不算，保留。
- **装备状态** → 监听 `ThePlayer` 的 `equip` / `unequip`：官方 `prefabs/inventory_classified.lua`
  在 `equips[<eslot>]dirty` 落地后才 `inst._parent:PushEvent("equip"/"unequip", {item=..., eslot=...})`
  （L665/678），事件到达时 `GetEquippedItem` 已是新值，无时序问题。widget 侧写法：
  `self.inst:ListenForEvent("equip", fn, ThePlayer)`（第 3 参数 source=ThePlayer）。
  itemtile 里要按 `data.item == self.item` 过滤，避免别人的换装触发本 tile。
- 客户端 `replica.equippable:IsEquipped()` **没有专用 netvar**，是 `inventoryitem:IsHeld()` +
  `ThePlayer.replica.inventory:GetEquippedItem(self:EquipSlot()) == self.inst` 算出来的（官方 equippable_replica.lua:22）。
- **itemtile 不复用**：构造时 `self.item = invitem` 绑定单个实例（官方 widgets/itemtile.lua:79），
  切物品/容器会销毁重建 → 状态 UI 靠 netvar dirty + Bind 重试即可，不需要 0.5s 轮询复核。
- 删轮询时同步删 onremove 里对应的 `task:Cancel()`，并保留一次初始主动刷新（事件/设备可能晚于 UI 首帧）。

## 47. 开关状态存物品本体 + 配置三合一（hslot 4.9.2）
**场景**：多个 prefab 共用一类开关（眼骨/星空/各色月眼的自动拾取），状态要跟物品走、重上线保持。
- **存本体而非世界 persistent string**：包装实体 `OnSave`/`OnPreLoad`，写进 item 自身 data：
  ```lua
  local oldOnSave = inst.OnSave
  inst.OnSave = function(inst, data)
    if oldOnSave then oldOnSave(inst, data) end
    data.hslot_collect = wanted
  end
  local oldOnPreLoad = inst.OnPreLoad
  inst.OnPreLoad = function(inst, data)
    if oldOnPreLoad then oldOnPreLoad(inst, data) end
    if data ~= nil and data.hslot_collect ~= nil then wanted = data.hslot_collect == true end
    Apply()  -- 恢复后按「配置门禁 && wanted」启停任务
  end
  ```
  ⚠️ 官方已有 hook 必须包装保留：`chester_eyebone.lua:186/196`、`hutch_fishbowl.lua:148/157` 的
  OnSave/OnLoad（存 EyeboneState/respawntime）；用独立字段名避免冲突。
- `OnPreLoad` 早于 `OnLoad` 和任务首次执行，此处 `DoPeriodicTask` 只挂任务、1.6s 后才跑，Transform 已就绪。
- **配置门禁优先于存档意图**：`start_fn(gate_fn() and wanted)`；配置关时即使存档是 on 也不启动任务。
- **配置关时当普通物品**：toggle 入口第一行 `if not (config and gate_fn()) then return end`——不翻转意图、
  不启动任务/炫彩/UI；配置重新打开后存档意图仍在，自动恢复。
- **hook 在检查上就别加说话提示**：`GetDescription` 劫持里的 toggle 只切内部状态，
  `viewer.components.talker:Say(...)` 一律不加（开/关/配置关三种提示全删）——右键检查本就是无感切换。
- **空间消失不报错**：`AutoCollectItems` 里 `target_container = TheWorld:GetPocketDimensionContainer(target)` 后
  必须判 `target_container and target_container.components.container`，再逐件判 `container:CanAcceptCount(item,1) > 0`；
  空间关掉/不存在时直接跳过，不拾取也不崩（眼骨/星空的兔洞官方空间仍在，其他空间没了不影响）。
- 多 prefab 共用：`AttachCollectSave(inst, gate_fn, start_fn)` 抽象掉存档/切换，各 prefab 只提供 start_fn
  （任务启停 + 炫彩/netvar 同步）。右键检查 `GetDescription` 劫持里调 `inst._hslot_toggle_collect(viewer)`，
  带 `viewer:HasTag("player") and viewer:IsValid()` 门禁。
- **多个 prefab 共用同一反馈时别漏接**：hslot 4.9.5 眼骨/星空最初只接了采集任务
  （`SetupEyeboneAutoCollect` 没接炫彩/netvar），月眼却有全套 → 用户看到"右键没炫彩、没灯泡、像一直开着"。
  修法：把月眼的 `StartRainbow/StopRainbow`（0.05s `AnimState:SetAddColour` 色相循环）+ `net_bool` set
  一并搬进 `start_fn(on)`，并在这些 prefab 的 `AddPrefabPostInit` 里**两端都建 netvar**、
  itemtile 的 `MOONEYE_UI` 白名单加入对应 prefab 名。
  ⚠️ 玩家右键检查的可能是本体（chester_eyebone/hutch_fishbowl）而非跟随宠物（chester/hutch），先确认 hook 挂哪个。
- 配置项合并：删旧 key、改 `auto_get_range`→`auto_collect_range`，0=全禁、>0=半径；
  modinfo 里同步删旧 addConfig、改新项 label/hover/default，description 也要跟着改。

## 48. 整摞批量交易 + ESC 关自定义容器（hslot 5.0.2）

**批量交易 = 整摞一次兑换（40 石头 → 40 燧石），不是打包纸整包兑换**：
- ⚠️ 需求澄清：用户说的「批量交易」指**手持一摞同种物品一次全换**，不是 bundle 包裹整包兑换。
  5.0.1 曾按勋章 mod 的 bundle 思路实现整包兑换，方向跑偏 → 5.0.2 删除该分支。
- 官方 `ACTIONS.GIVE.fn`（actions.lua L2303-2326）：只有 `trader:IsAcceptingStacks()` 为真时，
  才把 `act.invobject.components.stackable.stacksize`（或目标 inventory 的 `CanAcceptCount`）
  作为 `count` 传给 `AcceptGift`；否则 `AcceptGift(giver,item,1)` → 一次只换一个。
- 整摞兑换两件套：
  ① `inst.components.trader:SetAcceptStacks()`；
  ② hook `AcceptGift` 强制 `count = stacksize`，防止 GIVETOPLAYER 等绕过 GIVE 传 1 的路径退化：
  ```lua
  local old = inst.components.trader.AcceptGift
  inst.components.trader.AcceptGift = function(self, giver, item, count)
    if item ~= nil and item.components.stackable ~= nil then
      local n = item.components.stackable.stacksize
      if n and n > 1 then count = n end
    end
    return old(self, giver, item, count)
  end
  ```
  ⚠️ 必须成对保留原方法调用（`old(self, ...)`），别整个替换丢掉官方 AbleToAccept/删除逻辑。
- `onaccept(inst, giver, item, count)` 里按 `count` 循环 `SpawnPrefab` + `GiveItem` 一次发完；
  ⚠️ 用 `count` 参数，别读 `item.components.stackable.stacksize` —— `AcceptGift` 先 `item:Remove()`
  再调 onaccept（trader.lua L143-152），此时 stacksize 可能已失真。
- `SetAbleToAcceptTest` 只认 `TRADE_MAPPING[item.prefab]`；bundle 不在表里自然被拒，不会吞杂物。
- 批量交易提示带数量：`"󰀧 " .. tostring(trade_count) .. "×" .. item:GetDisplayName() .. " 󰀩 " .. names`。

**ESC 关自定义容器面板**：
- 官方 `PlayerHud:OnControl` 的 `CONTROL_PAUSE` 分支只关制作栏/法术轮盘/AOE，**不关容器**
  （playerhud.lua L1466-1503）。自定义面板想在 ESC 时关闭，需在 `AddClassPostConstruct("screens/playerhud")`
  hook 里拦 `CONTROL_PAUSE and not down`，遍历 `self.controls.containers`。
- 红/绿官方口袋格子空间：`w._hslot_official_key ~= nil` 作为判定标记（我们 Open hook 里打的），
  关时用 `w.container.replica.container:Close()` 走官方路径（container_replica.lua L515：会调
  `ThePlayer.HUD:CloseContainer` → ContainerWidget:Close → 我们的 Close hook 清理拖动输入），
  无 replica 时回退 `w:Close()`。
- ⚠️ 只关带标记的容器，别把所有 `controls.containers` 都关掉（背包/冰箱等应保持官方行为）。

## 49. 击退事件必须判 locomotor + 大容器满仓刷新优化（hcane 6.3.1 / hslot 5.1.1）

**PushEvent("knockback") 崩服坑**：
- 官方 `onknockback`（commonstates.lua:3108-3127）按 `sg:HasState("knockback")` 切状态，
  knockback 状态 onenter 第一行 `inst.components.locomotor:StopMoving()`（L3211），**不判空**。
- 部分 mod 自定义生物（如「建家党狂喜」zxspider 系列）复用官方 SG 却没挂 locomotor 组件，
  我们对它 `PushEvent("knockback")` → 进状态 → L3211 崩服。栈：`commonstates.lua:3211 onenter`
  ← `stategraph.lua:591 GoToState` ← `commonstates.lua:3124 fn`。
- 修法：`DoPillowKnockback` 里 `if target.components.locomotor ~= nil then PushEvent(...) end`；
  物理 fallback 推力本来也要求 locomotor，一并跳过，不留半截效果。
- 排查法：`log_triage --log <master_server_log.txt> --all`，看崩溃栈里 `sg="xxx", state="knockback"`。

**大容器（160 格）满仓卡顿优化**：
- `ContainerSignature()` 轮询遍历全部槽位读 `StackSize()` netvar：4 个 160 空间 ×0.3s
  = 每秒 2000+ 次 netvar 读取。合并堆叠不推 itemget，只需低频兜底 → POLL_INTERVAL 0.3→1.0。
- `_SyncDisplayOrder` 的 FillHole 每个新物品从 1 扫到 numslots 找洞 = O(n²)，
  满仓整理时（全部物品短暂离槽再放回）跑 160×160 次 → 改成一次收集所有洞，O(1) 弹出，整体 O(n)。
- `RebuildViewSlots` 内层「找第一个没用过的空槽」同为 O(n²) → 预收集 free_slots + 游标，O(1) 推进。
- ⚠️ 这些 O(n²) 在空/半仓时不明显，满仓 + 整理那波才放大；用户反馈「以前不卡现在卡」时优先查这类循环。

## 50. 客户端 Widget 事件驱动漏「重进初始状态」——有限次启动补查（hcane 6.4.1）

**现象**：重进游戏后手杖轮盘只有贴图、点不动；重新装备手杖才恢复。切斯特 UI 无此问题。

**根因**：
- 轮盘显隐靠 `_has_cane`，`hit_test` 首行 `if not self._has_cane then return nil end` 吞掉全部点击。
- `_has_cane` 只在 Widget 构造时读一次 `ThePlayer.replica.inventory:GetEquippedItem()`，
  之后靠 `equip`/`unequip` 事件刷新；构造那一刻 inventory replica 尚未同步完 → 读到空 → 永远 false。
- **存档恢复的装备不会重推 `equip` 事件**：官方 `inventory.lua:1377` 的 `PushEvent("equip")`
  只在 `Equip()` 主动调用时触发；客户端 `inventory_classified.lua:506/665` 也只在 netvar dirty 落地时推，
  重进时若 Widget 构造晚于 dirty 落地，事件已经错过。
- 手杖格上的状态贴图走另一条路（`itemtile` hook 读 `item.replica.equippable:IsEquipped()`），
  那条能读对 → 所以「贴图在、轮盘死」。
- 切斯特 UI 每次打开容器即时创建，创建时数据已就绪，不依赖「启动时一次性读 + 后续事件」。

**修法（不用常驻轮询）**：
```lua
-- 构造末尾：监听直接挂，不等 _BindNetListeners 的重试（重试期间会丢事件）
local _owner = ThePlayer
if _owner ~= nil then
  self.inst:ListenForEvent("equip", OnEquipChanged, _owner)
  self.inst:ListenForEvent("unequip", OnEquipChanged, _owner)
end
self:_CheckHasCane()
-- 有限次启动补查：读到手杖即停，非常驻轮询
for _, delay in ipairs({ 0.2, 0.5, 1.0, 2.0 }) do
  self.inst:DoTaskInTime(delay, function()
    if self.inst ~= nil and self.inst:IsValid() and not self._has_cane then
      self:_CheckHasCane()
    end
  end)
end
```
- ⚠️ 事件监听别放在有重试的 `_BindNetListeners` 里——netvar 未就绪时它 0.2s×60 重试，
  期间到达的 equip 事件全丢。监听要在构造末尾无条件先挂。

**适用面**：任何「客户端 Widget 按玩家装备/状态显隐」的逻辑——重进、换角色、传送后存档恢复，
都要考虑「事件不重放 + 构造时数据未就绪」，补一次有限次启动轮询兜底。

## 51. 击飞受总开关门禁 + 冻结布局补洞修正 + 数据指纹门禁（hcane 6.4.2 / hslot 5.2.1）

**击飞随手杖总开关**：`DoPillowKnockback` 的两处调用点（群攻 ent + 主目标）都改成
`if PILLOW_KNOCKBACK.enabled and inst.all_active then`——配置开关与运行时总开关双门禁，
关闭后完全不击飞。⚠️ `inst.all_active` 是手杖实例字段（服务端 ToggleCaneActive 切），别读玩家级 netvar。

**冻结布局补洞"放入跑最后"**：
- 大容器 UI 用 `_display_guids` 身份序列冻结布局（取物留洞、后面物品不往前挤）。
- 新物品补洞旧写法 `table.remove(holes)` 从洞列表【尾部】取 → 多个洞时用户放进第10格空位、
  服务端也存进 slot10，界面却显示到最后一个洞 = "跑最后面"（用户原话：只是显示问题，服务端对的）。
- 修法：新物品优先补到 `self._display_guids[slot] == nil` 的【真实槽位对应显示位】（所见即所得），
  该位被占才 `table.remove(holes, 1)` 取最前的洞。洞列表一次收集复用，保持 O(n)。

**数据指纹门禁降卡顿**：
- 世界单例容器 + 多空间同开：itemget/轮询反复触发全量 `SetItemsData(160格)` = 明显卡顿。
- 加 `ContainerFingerprint()`（每槽 `GUID_stack` 拼接，比 ContainerSignature 严格，能区分换位/增减/堆叠），
  `RefreshData(force)` 入口比对：指纹没变且非强制 → 直接 return，跳过全量重建。
- ⚠️ force=true 的调用点：首次打开、切筛选、点整理（刚改 `_display_guids` 数据没变但要重排）、
  数据未就绪重试。`QueueRefresh`（事件/轮询触发）不 force —— 那正是要被门禁挡的。
- 门禁跳过时清 `_pending_slot`，避免自身上传闪烁标记残留到下次真刷新误闪。
- 红绿眼官方容器用增量刷新（itemget 只刷那个 slot），我们是 ScrollingGrid 全量 → 架构差异，
  指纹门禁是低风险范围内的最大改善；要追平官方得改真增量，风险大。

## 52. 大容器 UI 数据层增量镜像：纯事件驱动，不用对账轮询（hslot 5.2.2）

**动机**：`container:GetItems()` 走 `classified` netvar，RefreshData/指纹/签名遍历 160 槽，
多面板同开 ×4 = 卡顿。改成本地镜像后，刷新只读镜像，netvar 读取降为「事件驱动 1 槽」。

**关键结论：不需要对账轮询，也不需要监听 stacksizechange**。
- 会改变「格子归属」的操作（放入/取出/整理换位）**全部推 itemget/itemlose**（container.lua:538/547/1047），
  事件自带 `data.slot` → 镜像增量改一格即可。
- 合并堆叠 `stackable:Put` 不推 itemget（container.lua:494/511 直接 return），但**物品引用没变、只是
  stacksize 变了**：官方 `ItemTile` 自带 `stacksizechange` 监听刷数字（itemtile.lua:239），
  我们的镜像存 **item 引用**，`StackOf()` 现读 `replica.stackable:StackSize()` → 数字自动对，无需刷新。
- ⚠️ 镜像必须存**引用**不存数量快照——存快照就要处理合并，存引用则天然跟随 netvar。

**实现要点**：
- `self._items[slot] = item`（真实 item 引用）。首次打开 `GetItems()` 全量建；
  itemget/itemlose 按 `data.slot` 增量写/清；refresh 事件或容量变化时全量重建。
- `RefreshData`/`ContainerFingerprint`/`SortDisplayLocal`/`RebuildViewSlots` 全部改读镜像。
- ⚠️ `ContainerFingerprint` 门禁仍保留（挡重复 itemget 广播），但读镜像算。
- ⚠️ 保留 OnUpdate 里的「藏官方底图内容」轮询——那是 UI 兜底（防别的 MOD 调 Show），与数据刷新无关。
- `OnDestroy` 摘掉 itemget/itemlose/refresh 三组监听（事件源是容器 inst，不挂在物品上 → 无僵尸监听风险）。

**简存对比**：简存 fakeitem 是真实物品的一次性 JSON 快照 + 真实 GUID，客户端靠元表伪装 replica，
操作时用 GUID + 13 个 RPC 反查真身。我们客户端拿到的本来就是 netvar 同步的真实 item 实体，
引用即真身，零 RPC、零序列化——这是真容器方案的天然优势。

## 53. 大容器「不换皮 + 真滚动」原型：官方格子改挂 scissor 容器（hslot 5.3.1）

**思路**：大容器滚动不一定要换皮（自绘 ScrollingGrid）。官方 `ContainerWidget` 的
`self.inv[slot]` 是固定映射、不回收，且 `OnItemGet/OnItemLose` 只做
`self.inv[data.slot]:SetTile(tile)`（**与坐标无关**）→ 可保留官方格子原生增量刷新，
只把 160 个 InvSlot 改挂到带 `SetScissor` 的滚动容器、平移实现滚动。

**关键实现**：
- `containers.params[prefab].widget.slotpos` 数量决定官方建几个 InvSlot——原占位 16 个不够，
  要填满 160（坐标随意，后续重排）。`numslots` 是容量、不控制建格数，别混。
- `listroot:AddChild(slot)` 会自动把 slot 从官方 ContainerWidget 脱离；改挂后
  `self.inv[data.slot]` 引用不变 → 官方 OnItemGet/OnItemLose/飞入动画/右键/Shift/材料识别照常。
- 滚动 = `self.scrollroot:SetScissor(-W/2,-H/2,W,H)` + `listroot:SetPosition(0, offset*CELL, 0)`；
  只显示可见行，格子对象全留（不回收，无虚拟滚动的 slot→widget 映射问题）。
- ⚠️ `Close()` 里官方 `for k,v in pairs(self.inv) do v:Kill() end` 会销毁已改挂的 slot，OK。
- ⚠️ Refresh hook 原本对大容器一律跳过（怕超 16 越界），原型必须放行官方 Refresh
  （合并堆叠的 `refresh` 事件靠它刷数字），否则改回旧行为。
- 滚轮：`TheInput:AddControlHandler(CONTROL_SCROLLBACK/FWD, fn)`（**真名**不是 SCROLLUP/DOWN），
  handler 用 `:Remove()` 清理；必须加「鼠标在面板内」门禁，否则吞掉全局滚轮缩放。
  ⚠️ 在 `require()` 加载的 `scripts/widgets/*.lua` 里**不能写 `GLOBAL.CONTROL_SCROLLBACK`**——
  strict 模式下 `'GLOBAL' is not declared`（GLOBAL 只在 modmain 的 env 里存在）。
  直接用游戏全局名 `CONTROL_SCROLLBACK/FWD`；`TheInput` / `SendModRPCToServer(MOD_RPC...)` 在 widget 里可直用。
- 保留官方 `buttoninfo.fn` 作整理按钮 + 自建关闭按钮发 `toggle_blue` RPC。

**收益**：官方增量刷新（1 格）替代自绘全量刷新；冻结布局天然（slot 号即固定坐标）；
右键/Shift/制作材料/飞入动画全免费；代码量大减。

**代价**：失去筛选；格子对象 160 个全建（内存换正确）；滚动输入需自制。

**⚠️ 实机结论：原型已回退，不要照抄（5.3.4）。** ① `scrollroot:SetScissor` 实际没裁剪，
16 行 160 格全露出来；② 滚动是 `listroot:SetPosition` 整块平移，视觉上整个 UI 跟着动，
没有滚动条；③ InvSlot 改挂后鼠标 hover 放大不回缩。最终回到 `HslotVaultList`
（官方 `TEMPLATES.ScrollingGrid` 自带滚动条 + 严格 6 行裁剪），蓝眼只隐藏筛选行和计数。

### 53b. 正确做法：保留 ScrollingGrid，只去掉映射层（hslot 5.4.1 蓝眼原型）
- 想「格子不映射 + 真实槽位直连」时，**不要动官方格子/自己搭 scissor**，
  只要让 `RefreshData` 直接按 slot 灌 `data[i] = { slot = i, item = items[i] }`，
  跳过 `_display_guids` / `RebuildViewSlots` / `SortDisplayLocal` 整套冻结布局。
- ScrollingGrid 照旧 10×6 + 滚动条 + scissor + 官方 InvSlot 交互，全部免费。
- 配套：整理按钮在该分支跳过本地映射排序（只发 RPC），靠 itemget/itemlose 事件
  增量改镜像后按真实槽位刷新；筛选按钮隐藏（但控件不删，`info:SetString` 仍要用）。
- **收益**：显示位=真实槽位，所见即所得；代码路径反而更短。
  **代价**：没有筛选，也没有「自己点整理后显示顺序冻结」的手感（服务端一整理就按槽位变）。

### 53c. 简存式排序按钮（hslot 5.4.2 蓝眼）：字母序 / 数量序
- 参考「简易存储 3383078008」`terminalwidget.lua:36-40` SORTMODE + `597-672` SortGridData：
  **一个**按钮 toggle 两态（`SORT_ALPHA=1` 按 prefab / `SORT_QTY=2` 按 stacksize 降序），
  文字「排序: 字母」/「排序: 数量」，`TheSim:GetPersistentString/SetPersistentString` 记忆。
- 排序判据（照抄简存，先主后次再 GUID）：
  - 数量序：`qty降 → prefab升 → GUID升`
  - 字母序：`prefab升 → qty降 → GUID升`
- **关键：排序只改本地显示顺序，`data[i].slot` 必须仍是真实槽位**，
  `VaultApply` 用 `data.slot` 设 `cell.slot.num` → 拖放/右键/Shift/制作材料全走官方。
- 排序后**末尾补齐空格 widget**（`data[#data+1]={slot=空slot,item=nil}`，长度=numslots），
  否则压缩视图没有空格可拖入；简存压缩显示会丢这个能力。
- `_pending_slot` 闪烁反查按 `data[i].slot == target_slot`，排序后仍成立，不用改。
- 异步读盘的回调里要 `list.scrolllist ~= nil` 门禁（面板可能还没构造完），
  并遍历 `active_lists` 同步按钮文字 + `RefreshData(true)`。

### 53d. 让某个容器退回官方原生格子显示（hslot 5.5.1 蓝眼测试版）
- 官方 `ContainerWidget:Open`（containerwidget.lua:134-158）**按 `widget.slotpos` 数组数量建 InvSlot**，
  并逐个 `slot:SetPosition(v)`；`Refresh` 遍历 `self.inv` 对应 `items[k]`（同索引）。
- 所以「官方格子扩容到 N 格」的两个必要条件：
  ① `containers.MAXITEMSLOTS >= N`（两端顶层、SetPristine 前抬，见 §大容器 UI）；
  ② `slotpos` 必须有 **N 个真实不同坐标**——全填 `Vector3(0,0,0)` 会叠成一格看不见。
- **退出换皮只需把该 prefab 从自定义 theme 表移除**：Open 不 HideContents、Refresh 自动放行官方、
  Close 不误藏；fridge tag / 无限堆叠 / buttoninfo.fn 等挂在 POCKET_MAP 循环里的不受影响。
- 官方 Refresh 遍历 `self.inv` 和 `items` 同长度，槽位多不会越界（越界只发生在 inv 少于 items 时）。
- 布局：10 列×16 行、间距 75（官方 fish_box 标准），widget scale 0.6 → 屏幕间距约 45；
  背景贴图/按钮位置不随之改 -> 格子会溢出背景框，仅作功能验证用。

### 53e. 给「退回官方格子」的容器套外框 + 拖动（hslot 5.5.2 蓝眼）
- **核心：外框作为官方 ContainerWidget 的子节点挂载，才会随 widget 一起拖动/复位**：
  ① `frame = TEMPLATES.RectangleWindow(...)` → `self:AddChild(frame)` → `frame:MoveToBack()`（沉到格子下）；
  ② 统计 Text / 底部按钮后 AddChild（浮在格子上）。
- **官方小底图/按钮单独 Hide，绝不 `self:Hide()`**：`self.bgimage/bganim/button:Hide()`，
  widget 本身仍可见 → `GetOpenContainers`（inventory_replica.lua:349）才算「已打开」，Shift/材料不失效。
  官方 `continuefrompause` 监听会把 button Show 回来 → Refresh hook 里再压一次 `self.button:Hide()`。
- 命中判定要按面板尺寸分支：官方 3x4 是 `|lx|<=130, -220<=ly<=150`；
  蓝眼 10x16 是 `|lx|<=380, -770<=ly<=620`（lx/ly = (screen-wp)*world_scale，widget 局部坐标）。
- **统计已用槽位直接数 `self.inv[i].tile ~= nil`**（官方格子已刷好），不要再调 `rep:GetItems()`——
  那会重读 classified netvar，是旧版换皮卡顿的根源。
- 按钮回调转发：整理 `SendRPCToServer(RPC.DoWidgetButtonAction, nil, inst, nil)`（服务端仍走原 fn）；
  关闭 `SendModRPCToServer(MOD_RPC[...]["toggle_blue"])`。
- require 加载的 widget 文件只放纯 UI + 回调参数，不碰 mod RPC / `GLOBAL.`（strict 无该 upvalue，见 §53）。

### 53f. RectangleWindow 尺寸被 clamp + 全铺格子面板的拖动（hslot 5.5.3 修复）
- ⚠️ **坑**：`TEMPLATES.RectangleWindow`（templates.lua:1814-1817）内部
  `sizeX=clamp(sizeX,90,1190)`、`sizeY=clamp(sizeY,50,620)`，再 `SetScale(0.7)`。
  想罩住 16 行格子传 sizeY=2000 会被砍到 620 → 只覆盖顶部一小条。
  **解法**：改用 `NineSlice("images/dialogrect_9slice.xml")`，`frame:SetSize(W,H)` 无 clamp，
  染底用 `frame.mid_center:SetTint(r,g,b,a)`（别用 SetTint 整块，边框也会被染色）。
- **全铺格子面板拖不动的根因**：拖动门禁 `_hslotIsOverOfficialBackground` 遍历 `inv` 做
  `slot:HitTest(m.x,m.y)`；格子铺满时鼠标几乎总命中某格 → 永远判「不在空白区」。
  格子多的面板直接**跳过格子排除**（像三色换皮面板那样整块可拖），右键查看由格子自己消费。
- 大面板默认 Y 要单独设（官方 3x4 用 220 会让 16 行整体上移被裁）：
  `OFFICIAL_DEFAULT_Y_BY[key] = 0` + `OfficialDefaultY(key)` 替换 Apply/Reset/EndDrag 里的常量。

### 53g. 多面板同开时官方格子拖不动/不复原（hslot 5.5.4 修复）
- ⚠️ **坑 1：手写坐标换算命中判定会整体偏移**。
  `_hslotIsOverOfficialPanel` 用 `(m.x - wp.x)*ws.x` 换算局部坐标，多面板同开 +
  自定义 HUD scale 下这套值会偏 → 判定恒 false → 右键拖不动、中键不复原。
  ~~解法：用 mid_center:HitTest~~ ← **此解法错误，见 53h：DST 的 Widget/Image
  根本没有 HitTest 方法**。正确解法见 53h（外框 mid_center 动态测 world_scale + 半尺寸）。
- ⚠️ **坑 2：跨 widget 的全局拖动锁**。多个 ContainerWidget 各注册一个
  `TheInput:AddMouseButtonHandler`，却共享一个 `OFFICIAL_DRAG.widget` 锁：
  一个面板拖动残留（切面板/暂停恢复）占住锁 → 另一个面板永远拖不动。
  **解法**：去掉跨 widget 互斥，每个 widget 有自己的 `_hslot_draghandler` +
  move handler，各自更新自己，互不干扰。
- **诊断顺序**：先跑 `log_triage --mod hslot` 确认无 LUA ERROR；无报错就说明是判定/
  锁的逻辑问题，别再改格子坐标或 scissor。


### 53h. ⚠️ DST 的 Widget/Image 没有 HitTest 方法（hslot 5.5.5 最终定位）
- **官方 `widgets/` 全库无 `HitTest` 定义**（`grep -rn "function .*HitTest"` 零结果）。
  DST 的鼠标命中走 `inst.entity:SetClickable(true)` + `OnControl`/focus 机制，
  不是 Widget 层的 `HitTest(x,y)`。所以任何 `widget.HitTest ~= nil and widget:HitTest(x,y)`
  的判定都恒 false，只会走 fallback —— 别再照抄这种写法（含 53g 的错误解法）。
- **可靠的面板命中判定**（等价于最初 HslotVaultList 已验证的 `GetMouseLocal`）：
  对外框子 Image（如 NineSlice 的 `mid_center`）：
  1) `c = mc:GetWorldPosition()`（引擎维护的屏幕绝对坐标，含全部父级缩放/位移）
  2) 动态测 world_scale：临时 `mc:SetPosition(ol + Vector3(10,10,0))` 看
     `GetWorldPosition` 变化 → `ws = Vector3(10/wx, 10/wy, 1)`，测完还原
  3) `lx,ly = (m.x-c.x)*ws.x, (m.y-c.y)*ws.y`（鼠标相对世界中心的局部坐标）
  4) `return abs(lx) <= sz.x/2 and abs(ly) <= sz.y/2`，`sz = mc:GetSize()`
  - ⚠️ 中心就是原点，**绝不再减 `GetPosition()`**（最初版本踩过的坑：拖到边上就偏）。
  - ⚠️ 不能用 `GetLooseScale()` 代替动态测量——它只返回本 widget 自身
    `UITransform:GetScale()`，不含父级累积缩放。
- **中键复位不要命中门禁**：最初 HslotVaultList 明确修过——中键 anywhere 都回中心，
  和右键共用 `IsOverPanel` 门禁时，判定一偏中键就跟着失效（用户实测"不能复原"）。
- **诊断手法**：在 `AddMouseButtonHandler` 里对目标面板首次按键打一次性日志
  `btn/down/over/offkey/mouse`，下一轮日志直接确认 handler 是否触发、判定值多少，
  避免反复盲改。


### 53i. 官方原生 160 格做月眼仓库：彻底失败，回归 HslotVaultList（hslot 5.5.6 定论）
连续 5.5.1~5.5.5 五版尝试让蓝眼走官方 ContainerWidget 原生 160 格（10×16 + 外框 + 红绿那套拖动），
**全部失败**，5.5.6 整套回退。不要再走这条路。失败链：
- 5.5.1 给 slotpos 160 个真实坐标 → 官方网格显示 10×16，但溢出屏幕、无外框、右键不能拖。
- 5.5.2 套 NineSlice 外框（RectangleWindow 有 sizeY clamp 620，必须用 NineSlice 自拼大框），
  外框作为 ContainerWidget 子节点沉底、按钮浮上层；统计不读 netvar（数 self.inv[i].tile）。
  但拖动仍不响应。
- 5.5.3 `_hslotIsOverOfficialBackground` 遍历 160 格 HitTest → 鼠标永远命中某格 → 判"不在空白区"
  → 拖不动；改蓝眼跳过格子排除。
- 5.5.4 去掉跨 widget 全局拖动锁 OFFICIAL_DRAG（多面板同开时先开的占住锁）；改用 mid_center:HitTest
  → 但 DST Widget 压根没有 HitTest（见 53h）。
- 5.5.5 改用 `GetSize()` + 动态 world_scale → **崩客户端**：
  `modmain.lua:2944 attempt to index local 'sz' (a number value)`——某些 widget 的
  `GetSize()` 返回的是数字/非 Vector3，`sz.x` 直接报错（右键一按就崩）。
- **根因总结**：官方 ContainerWidget 有多层 anchor/scale/HUD scale 链，手工坐标换算永远算不准；
  每次修命中判定都引出新问题（HitTest 不存在 / GetSize 返回值不定 / 多面板互斥）。
- **最终正确做法**：大容器仓库就用自研 `HslotVaultList`（古董船换皮面板 + `TEMPLATES.ScrollingGrid`）：
  - 显示层用官方 ScrollingGrid，10×6 可见 + 滚动条 + 6 行裁剪，格子是虚拟映射的 InvSlot。
  - 拖动/复位用它自带的 `IsMouseOverPanel()`（GetMouseLocal 矩形）+ `StartDrag/ResetToDefaultPos`，
    `DRAG_EXCLUDE_GRID=false` → 整块面板（含格子）都能右键拖，中键 anywhere 复位。这套从 519171c 起实测稳定。
  - 蓝眼在 VAULT_THEMES 里（和紫橙黄同路径），排序按钮 5.4.2 加的，保留。
  - slotpos 恢复 16 个占位即可（官方网格被 HideContents 藏了，HslotVaultList 只读 GetNumSlots=160）。
- **通病**：想"不换皮、直接用官方格子 + 滚动"很诱人，但 DST 官方容器的显示层是配套的封闭系统，
  拆开改挂必然丢交互；自研虚拟网格 + 官方 ScrollingGrid 才是正解。


### 53j. 大容器卡顿定位：原生格子 vs 虚拟滚动的性能对照测试（hslot 5.5.7）
- **场景**：客机打开 160 格月眼仓库明显卡顿，怀疑 HslotVaultList 虚拟滚动（ScrollingGrid）
  自身有性能问题。要做对照实验：蓝眼临时走官方原生 160 格，紫橙黄保持虚拟滚动，
  两边埋计时日志量化对比。
- **实现方式**（最小测试版，避开 5.5.x 崩）：
  1. 蓝眼移出 `VAULT_THEMES` → Open hook 的 `theme==nil`，官方 ContainerWidget 原生显示。
  2. `slotpos` 给 160 个真实坐标（10×16，间距 75），官方按数量建 InvSlot。
  3. **不加外框/不加自定义拖动/不加排序** —— 5.5.x 五版全崩在自绘外框的命中判定
     （GetSize 返回数字、HitTest 不存在、多面板锁），纯测性能就别碰这些。
  4. ⚠️ 计时 API **必须**用 `GetTimeRealSeconds()*1000`（官方 mainfunctions.lua:611 →
     `TheSim:GetRealTime()/1000`，毫秒精度）；`GetTime()` 是 `TheSim:GetTick()*ticktime`，
     **同一帧内不前进**，实测三次全是 `0.00ms`，完全测不出 UI 构建耗时（5.5.7 踩坑）。
     `print("[hslot][perf] ...")` 埋在：`print("[hslot][perf] ...")` 埋在：
     - 原生：`old_Open` 后（建 160 InvSlot 的耗时）+ `Refresh` 里（全量遍历 160 槽耗时）
     - 滚动：HslotVaultList 构造后（含 RefreshData/SetItemsData）
- **对照判读**：
  - 原生 open/refresh 明显快 → 瓶颈在虚拟滚动的数据准备/SetItemsData/映射层，优化那边。
  - 原生也慢（一样卡）→ 瓶颈不在显示层，是 netvar/GetItems 或服务器同步，别再改 UI。
  - 两者都快但客机仍顿 → 顿在别处（加载/存档/网络），需另抓日志。
- **诊断 log 铁律**：测试完根据结论删掉 `--DIAG` 的 `[hslot][perf]` print，只留正式开关控制的日志。


### 54. 官方 160 格容器「纯色底板 + 外延边距」拖动（hslot 5.5.8）
- **场景**：蓝眼走官方原生 160 格后，hover 放大会填满格子间缝隙，右键找不到空白处拖面板。
- **做法**：
  1. `ContainerWidget` 的 `AddClassPostConstruct` 里 `self:AddChild(Image("images/ui.xml", "white.tex"))`，
     `SetTint(0.10, 0.35, 0.85, 0.60)` + `SetSize(930,1380)`（10×16 间距 75 → 格子区 ±375/±600，
     每边外扩 90 留拖动边），`MoveToBack()` 沉到官方 `bganim/bgimage` **之下**——官方背景留在上面，
     外围露蓝边供拖。⚠️ 不要 Hide 官方背景图（用户明确要保留）。
  2. `_hslotIsOverOfficialPanel` 蓝眼分支：`abs(lx)<=465 and abs(ly)<=690`（底板整块）。
     `_hslotIsOverOfficialBackground` 蓝眼分支：`abs(lx)<=385 and abs(ly)<=610` → false（格子区不抢右键），
     其余边距 → true（可拖）。官方 3×4 那套 ±130/±150/-220 只给红绿用。
  3. 复用红绿的 `OFFICIAL_POS_KEYS`/`OFFICIAL_DEFAULT_Y_BY_KEY` 机制：`hslot_container` 注册
     `hslot_official_pos_blue`，默认 Y = 0（红绿仍 220），Open 后 `ApplyOfficialPos + InstallOfficialInput`，
     Close 时 `RemoveOfficialInput` + 底板 `Hide()`。
  4. **不要**再用全局拖动锁 `OFFICIAL_DRAG.widget`（多面板同开会互斥导致蓝眼永远拖不动）。
- **局部→屏幕坐标**：`_hslotRefreshOfficialScale` 临时挪 10 单位测 world_scale，
  `lx=(screen.x-world.x)*s.x`，全程不读实时 `GetWorldPosition`（自反馈抖动）。
- **端到端延迟**：轮盘 on_gem_click 里 `PERF_TOGGLE_T[key] = GetTimeRealSeconds()*1000`，
  Open 里取差打 `blue-click-to-open`，可区分「本地 UI 慢」vs「网络+服务端慢」。


### 55. 通用拖动 mod 冲突：容器 UI 不能自建拖动（hslot 5.5.9）
- **现象**：蓝眼官方 160 格铺了纯蓝 Image 底板，右键拖不动；中键复位也失效。
- **根因**：用户装了 `ModDragZoomUI`（workshop 2885137047），默认右键拖动 / 中键复位：
  1. `modmain.lua:177` 对容器只注册 `acttargets = {self.bganim, self.bgimage}` —— 自建 Image 底板不认。
  2. `ui.lua:215` 代理了 `ContainerWidget:SetPosition` / `SetScale`，默认拦截外部写入
     （只有 `ui._DragZoomUIMod.allow == true` 或 `allowpostion` 才放行）→ 我们自己的
     `_hslotApplyOfficialPos` / 中键复位写的位置全被吞掉。
- **正确做法**：把官方 `bganim` 放大到覆盖整块（4x4 原始约 330×330，`SetScale(930/330, 1380/330, 1)`），
  让通用拖动 mod 能命中官方背景；**撤掉本 mod 对蓝眼的 ApplyOfficialPos/InstallOfficialInput**，
  拖动/复位/存盘全交给它。但 `_hslot_official_key` 仍要设（playerhud 的 ESC 关闭靠它识别）。
- **按钮位置**：prefab 的 `widget.buttoninfo.position` 随格子行数改（4x4 是 (0,-190)，
  10x16 下移到 (0,-650)）；ImageButton 独立于 bganim，不被通用拖动命中，点击正常。
- **排查套路**：客机 UI 拖不动先看日志有没有 `ModDragZoomUI存储数据 <prefab>` ——
  有就说明位置被该 mod 接管，别再自己写拖动。


### 56. 能力勋章能力移植到手杖宝石（hcane 6.5.1）
- **包果自动拆**：勋章 `medal_gift_fruit` 掉落**必须**调实体自己的 `fruit:GetGift(doer)`
  （内部 PickGift + 宿命），不要复制权重表。`stackable:Get(1):Remove()` 扣一个；
  产物 `OnDropped(true,.5)` 后走本 mod 的 GiveItemToPlayer（口袋优先）。
- **快采**：`owner:AddTag("medal_fastpicker")` + `owner.quickpickmedal = true` 即可，
  勋章 MOD 自己劫持 PICK/HARVEST/TAKEITEM 动作时长、晾肉架/晾干快采；切色/卸装成对移除。
- **引雷**：官方 `weather.lua` 只把落雷重定向给带 `lightningrod` 标签的实体，
  并对该实体 `PushEvent("lightningstrike")`；玩家身上加这个标签就等价于避雷针等级。
  雷击回血监听同一事件，回血后 `SpawnPrefab("electricchargedfx"):SetTarget(doer)`。
- **电攻**：官方 `buff_electricattack`（`prefabs/foodbuffs.lua`）等价于 voltgoatjelly：
  `doer:AddDebuff("hcane_electricattack", "buff_electricattack")`，内部自动 AddComponent("electricattacks")
  并挂 onattackother 电火花；移除用同名 RemoveDebuff，别自己管理组件生命周期。
- **潮湿不掉san**：`sanity.no_moisture_penalty = true`（milestones: sanity.lua:526 直接跳过湿度降 san）。
- **减伤**：`health.externalabsorbmodifiers:SetModifier(key, TUNING.WATHGRITHR_ABSORPTION * mult)`，
  `mult` 参照勋章：已有 absorb 时 0.5，否则 1；用固定 key，切换时 RemoveModifier。
- **防过热/过冷**：不要每帧 `SetTemperature`；直接外移阈值更稳：
  `temperature.overheattemp = TUNING.MAX_ENTITY_TEMP + 10`（红）、`temperature.mintemp = 1`（蓝），
  切走时还原保存的原值，避免和自动温控任务互相拉扯。
- **沙刺**：照抄官方 `SGantlion_angry.lua` 的 `SPIKE_SIZES/SPIKE_RADIUS + CanSpawnSpikeAt`，
  优先 tall→med→short，Prefab 名 `sandspike_tall/med/short`；
  冷却按「整次攻击」用一个 0 秒清标志实现，主目标 + AOE 同批出刺，连击不刷屏。
- **清理铁律**：所有加到玩家身上的 tag / listener / modifier / debuff 都要在
  `unequipped` 和 `onremove` 里成对清掉，且只清自己打过标记的，别误删其他 mod 的状态。


### 57. 手杖六色弹道/免疫与官方 ivy_snare（hcane 6.5.2）
- **自制彩色弹道**：复制官方 `staff_projectile.lua` 的 `common()` 骨架即可——
  `Asset("ANIM","anim/staff_projectile.zip")` + `SetBank("projectile")` + `SetBuild("staff_projectile")` +
  `PlayAnimation("fire_spin_loop",true)`，只改 `AnimState:SetMultColour(r,g,b,1)`；
  `MakeInventoryPhysics + RemovePhysicsColliders + AddTag("projectile")`，master 端加 `projectile` 组件
  （speed 50，OnHit/OnMiss=Remove）。红/蓝保留官方 `fire_projectile`/`ice_projectile` 的命中特效。
- **免燃**：`inst:AddTag("fireimmune")` 让 `Burnable:Ignite`/`StartWildfire`/`Propagator` 全部跳过（官方 burnable.lua:354）；
  额外 `health.externalfiredamagemultipliers:SetModifier(key, 0)` 兜住火焰 DoT。
- **免冻**：`freezable:SetResistance(math.huge)`，`AddColdness` 里 `coldness < ResolveResistance()` 恒成立 → 不冻结；
  切色/卸装务必还原 `resistance` 原值。
- **免疫催眠**：`doer:AddDebuff("hcane_sleepimmunity","buff_sleepimmunity")`
  → 官方 `grogginess:AddImmunitySource`，不需要勋章 MOD。
- **ivy_snare 缠绕**：照抄 `weed_defs.lua` 的 `SpawnSnare`：目标半径 `GetPhysicsRadius + (largecreature and 1.4 or 0.4)`，
  6/12 根环形摆放 + `IsPassableAtPoint` 避让；`snare.owner/target/target_max_dist` + `RestartSnare(delay)`；
  0.25s 后 `target.components.combat:GetAttacked(inst, TUNING.WEED_IVY_SNARE_DAMAGE)` +
  `PushEvent("snared", {attacker=inst, announce="ANNOUNCE_SNARED_IVY"})` 触发 SGwilson startle 定身。
  ✅ `ivy_snare` **自带** `validate_task` 周期检测（目标死亡/离开范围自动 `KillOff`，
  `persists=false`），手杖**不需要**维护 snare 列表或手动 8 秒清场（6.5.4 更正，此前判断有误）。
- **女武神减伤无勋章依赖**：只用官方 `health.externalabsorbmodifiers:SetModifier(key, TUNING.WATHGRITHR_ABSORPTION)`，
  `SourceModifierList` 是官方组件，完全不需要勋章 MOD；勋章只是参考了它的系数算法。


### 58. ivy_snare 群攻必须每目标独立，别批次化（hcane 6.5.4）
- **现象**：绿宝石只有主目标出现缠绕，群攻目标没有。
- **根因**：`weapon.onattack` 的群攻循环只调了橙沙刺，漏了绿缠绕调用。
- **错误方案（6.5.3，已废弃）**：用 `_hcane_ivy_same_hit` 把主目标+群攻目标合并成一批共享 snare 列表。
  实测仍只留最后一个目标 —— 凡是“每次命中清上一批”的写法，群攻逐目标调用时必然互相清场，
  批次化只是把“互相清”换成“共享”，并不能让每个目标各有各的藤蔓。
- **正确做法**：查官方 `ivy_snare.lua:113` —— `inst.validate_task = inst:DoPeriodicTask(1.0, ValidateTarget, ...)`，
  `ValidateTarget` 在目标死亡/离开范围时自动 `KillOff`，且 `inst.persists = false`。
  所以**完全不要手动清场**：每个目标直接 `SpawnPrefab("ivy_snare")` 一套（6/12 根），
  不维护列表、不挂 8 秒任务、不在 onremove 清；群攻循环里直接对每个 ent 调一次即可。
- **通用结论**：移植官方 prefab 特效前先读它自己的生命周期实现。像 `sandspike` / `ivy_snare`
  这类自带 `persists=false` + 定时校验的实体，本 mod 只管生成，别自作聪明加清理。


### 59. 官方容器背景纯色化：换 bgimage 而不是拉 bganim（hslot 5.6.1）
- **场景**：蓝眼官方 160 格把 bganim 拉高后古董船贴图被拉伸变形，要改成纯色半透明。
- **关键类型**：`ContainerWidget` 构造时 `bganim = UIAnim()`、`bgimage = Image()`（官方 containerwidget.lua:19-20）。
  UIAnim **没有** `SetTexture/SetSize/SetTint/SetAlpha`，只有 AnimState；Image 有全套 —— 纯色只能走 bgimage。
- **做法**（视觉与紫/橙/黄三色的 `RectangleWindow:SetBackgroundTint` 一致）：
  ```lua
  self.bganim:SetScale(1,1,1); self.bganim:Hide()   -- 还原缩放 + 藏掉拉伸图案
  self.bgimage:SetTexture("images/ui.xml", "white.tex")
  self.bgimage:SetSize(W, H)
  self.bgimage:SetTint(r, g, b, 0.60)
  self.bgimage:Show()
  ```
- **拖动不能丢**：ModDragZoomUI 的 `acttargets = {bganim, bgimage}`，bgimage 换贴图后仍被劫持
  `OnMouseButton` → 右键拖 / 中键复位照常生效；不要自建 Image 底板（它不认）。
- **还原坑**：切回普通容器时 `bgimage.texture` 仍是 `white.tex`，官方 `ContainerWidget:Open:113`
  会因 texture 非 nil 强制 `bgimage:Show()` → 纯蓝残留。必须在 Open 后手动
  `bgimage:Hide(); bganim:Show()`（用 `_hslot_blue_bg_on` 标志判断）。
- **三色对比**：紫/橙/黄走 `HslotVaultList`：`TEMPLATES.RectangleWindow(440,420)` +
  `SetBackgroundTint(r,g,b,alpha)` 纯色 + `square.tex` 全透明命中层 + `ScrollingGrid` 10×6，
  挂 `hslot_vault_root` 自己管拖动/复位 —— 本来就没有拉伸贴图。


### 60. 轮盘位置重进丢失：异步读盘与默认定位竞态（hslot 5.6.2）
- **现象**：切斯特轮盘拖到新位置，重进游戏又回到默认 (-154,110)。
- **根因**：构造函数写法
  ```lua
  local cached_pos = LoadDialPos()   -- GetPersistentString 异步，首次返回 nil
  self:SetPosition(cached_pos or DefaultPos())  -- 立刻写默认位置
  ```
  读盘回调回来后虽然 `active_dial:SetPosition(saved)`，但：
  1. 回调可能同步触发 → 回调写的 saved 位置被紧随其后的 DefaultPos 覆盖；
  2. `active_dial` 是模块级单例，HUD 重建时旧实例 onremove 可能晚于新实例构造 → 把新实例的 active_dial 清掉，回调找不到目标。
- **修法**：默认位置先落，读盘用闭包回调直接写回当前 self（不依赖 active_dial）：
  ```lua
  self:SetPosition(self:DefaultPos())
  LoadDialPos(function(pos) if pos then self:SetPosition(pos); self:UpdateFacing() end end)
  ```
  `LoadDialPos` 改为接受 onLoaded 回调；已加载分支也要同步调一次（模块缓存命中时）。
- **通用结论**：任何 `GetPersistentString` + 默认定位的组合，都要用回调闭环，别指望「读一次返回缓存」；
  异步读盘回调里别用模块级单例找 widget，直接闭包捕获 self。

### 61. 纯色面板圆角 + 呼吸玻璃（hslot 5.6.2）
- **圆角贴图**：官方 `images/9slice.xml` 的 `roundbox_white.tex`（UV 0.496×0.992，近正方形、四角自带圆角），
  `Image(atlas, tex)` 配 `SetSize(w,h)` 直接拉伸即可，圆角随比例轻微变形但可用；`SetTint` 上色。
  ⚠️ 它是 9slice 图集里的单张，不能塞给 `NineSlice()` 组件（缺 top/bottom 元素）。
- **双层结构**：bgimage 保持 Image 类型 + white.tex（ModDragZoomUI 的 acttargets 只认 bganim/bgimage，
  官方 Open 还会调 `bgimage:SetTexture`），上面叠圆角层做视觉，圆角层 `SetClickable` 默认 false 不抢命中。
- **呼吸灯**：`self.inst:DoPeriodicTask(0.05, fn)` 线性来回改 `SetTint(r,g,b,alpha)` 的 alpha
  （0.30↔0.52、每 tick ±0.012），Close 与 onremove 两处 Cancel 清理。
- **边距取舍**：10×16 格核心区 x±375/y±600，底板每边只留 40 → 830×1280；
  留太少 hover 放大会盖满导致无空白区可拖（通用拖动 mod 靠 bgimage 命中）。

### 62. 圆角层抢走通用拖动命中 → 改回自管拖动 + 视觉/命中分离（hslot 5.6.3）
- **坑**：§61 的圆角玻璃层叠在 bgimage 之上后，右键拖动完全失效。通用拖动 mod
  （ModDragZoomUI 2885137047）的 `acttargets={bganim,bgimage}` 只 hook 这两个控件的
  `OnMouseButton`，任何新叠层/clickable 变化都会让它收不到鼠标 → 拖动失效。
  依赖第三方 mod 的命中层 = 脆弱，别把拖动命中的命脉交给它。
- **正解**：改用本 mod 自己的全局 `TheInput:AddMouseButtonHandler`（红/绿口袋那套，已验证），
  不依赖任何 widget 命中。同时在 Open 里主动创建并禁用通用 mod 的接管：
  ```lua
  if self._DragZoomUIMod == nil then self._DragZoomUIMod = {} end
  self._DragZoomUIMod.init = true          -- processUI 见 init 直接 return
  self._DragZoomUIMod.disabledrag = true
  self._DragZoomUIMod.allowpostion = true  -- 自己的 SetPosition 不被它代理吞掉
  self.bgimage:SetClickable(false)         -- 它的 OnMouseButton hook 收不到
  ```
  ⚠️ 必须**主动建表**：若通用 mod 尚未 processUI 过该 widget，表不存在，不建的话它随后
  processUI 会照常 hook 抢走拖动。切回普通容器时 `SetClickable(true)` 恢复。
- **视觉/命中分离**：用户要「不要边距」时，把 bgimage 缩到贴合格子（750×1200，视觉零边距），
  但命中判定用独立的更大矩形（±415/±640，每边 40px 透明余量）——看不见但右键有地方抓。
  别为了拖动保留可见边距，也别为了好看把命中区砍到和视觉一样大。
- **呼吸改到 bgimage 本身**：去掉圆角层后，`DoPeriodicTask(0.05)` 直接改 bgimage 的
  `SetTint(0.10,0.35,0.85,alpha)`（0.22↔0.44），Close + onremove 两处 Cancel。
  一个控件同时承担视觉 + 呼吸 + 数据命中，比多层叠加更稳。

### 63. 大容器 UI 客机卡顿归属 + 延迟渲染 + 稳定排序（hslot 5.6.4）
> ⚠️ §62 的蓝眼原生 UI 方案已被 5.6.4 取代：实测官方原生 160 格在客机【一样卡】，
> 卡顿在网络(netvar 同步)不在 UI → 蓝眼回归 HslotVaultList，四色统一。§62 仅作历史踩坑留档。
- **先出 UI 后灌数据**：ctor 里别同步跑 `_RebuildMirror()`(GetItems 读 netvar) + `RefreshData()`。
  改成先用 `item=nil` 的空 data 灌 `scrolllist:SetItemsData(skeleton)`（VaultApply 里空 data 也会
  `cell:Show()` → 画出空格子框架），再 `inst:DoTaskInTime(0, ...)` 下一帧读数据 + `RefreshData(true)`。
  玩家先看到面板、数据到了再填格子，消除客机「卡一下才出界面」。
- **默认排序稳定键**：同名不同耐久的物品（10 把耐久不同的镐子）只按 prefab 排会乱序
  （table.sort 不稳定 + 取出顺序浮动）。追加「耐久降序」做第二键 + GUID 兜底：
  ```lua
  local function DurabilityOf(item) -- 客户端 item 确实带 components（itemtile.lua:397-407）
    local c = item.components
    if c == nil then return 0 end
    if c.finiteuses then return c.finiteuses:GetPercent() or 0 end
    if c.armor then return c.armor:GetPercent() or 0 end
    if c.fueled then return c.fueled:GetPercent() or 0 end
    if c.perishable then return c.perishable:GetPercent() or 0 end
    return 0
  end
  -- table.sort: prefab → 耐久降序 → 数量降序 → GUID
  ```
  服务端 `ArrangeContainerItems` 的 sort 也要同样加耐久键，否则整理按钮每次排出的槽位不同。
- **排序按钮用 PUA 图标组合**：背包 `\243\176\128\158`(U+F001E)=按名字、箱子
  `\243\176\128\130`(U+F0002)=按数量；两个 `Text` 子控件挂 ImageButton 上，当前模式
  `SetColour(1,1,1,1)` 点亮、另一个压暗 `0.32`。别用 ImageButton:SetText 拼字符串（换模式要重设文字）。
  ⚠️ 图标子 Text 要 `SetClickable(false)`，否则挡按钮点击。
- **中键复位加命中门**：全局 `AddMouseButtonHandler` 里中键复位别无条件执行，
  必须先用和拖动相同的 `hit_test(x,y) ~= nil` 判定在面板内，否则点别处也复位（用户实测误触）。

### 64. 容器背景呼吸灯 + 按空间复制包裹（hslot 5.6.5）
- **RectangleWindow 背景呼吸**：`SetBackgroundTint(r,g,b,a)` 内部只给 elements[4]/[5]/mid_center
  三块 `SetTint`（templates.lua:1870），可以每帧调，不用额外控件或定时器。
  做法：复用面板已有的 `StartFlash` 0.05s periodic task，用 `math.sin(t*2π/speed)` 把 alpha
  在 MIN↔MAX 间起伏；`StopFlash` 里复位到基础 alpha，避免停在中间态。
  ⚠️ 别再叠一层 Image 做呼吸——叠层会抢走通用拖动 mod 的 bgimage 命中（见 §62）。
- **按剩余空间复制包裹 N 份**：循环里**每次重新判断** `container:CanAcceptCount(src, 1) > 0`
  （GiveItem 后空间会变），不够就 break，绝不硬塞。`SpawnPrefab(src.prefab)` 后要深复制
  `src.components.unwrappable.itemdata`（逐项 `deepcopy`）+ 复制 `origin`，再调
  `onwrappedfn(copy, #itemdata)` 刷新包裹外观。返回 `copied > 0` 交给上层决定是否消耗宝石
  （「复制≥1 个就消耗」语义）。

### 65. 神话书说「一柱擎天」复刻口径（hcane 6.6.1，来源 3810038043 + 1699194522）
- **半径 8 全毁判据**（神话书说 patch263_skillgates.lua:338-341，明文可读）：
  ```lua
  for _, v in ipairs(TheSim:FindEntities(x,0,z,8,nil,{"player","playerghost","abigail",
      "INLIMBO","companion","laozi","FX","NOCLICK","DECOR"})) do
    if v:IsValid() and v.components.workable ~= nil
        and v.components.workable:CanBeWorked()
        and v.components.workable.action ~= ACTIONS.NET then
      v.components.workable:Destroy(inst) -- 官方 Destroy 通道=直接摧毁+掉落+碎裂特效
    end
  end
  ```
  ⚠️ 要 `workable:Destroy`（一次完成），**不是** `WorkedBy(inst, 999)`（官方 groundpounder.lua:88-90
  原版口径），后者推进工数遇到 `SetRequiresToughWork(true)` 的奇型岩会被 toughwork 闸挡成 0。
- **6.9.1 熊皮判据变体（排除建筑/船平台，实测通过）**：神话书说原版宽判据（只 `CanBeWorked`
  + 非 NET）会连建筑(`structure`)、船/海上平台(`ignorewalkableplatforms`)、墙、远古树一起拆，
  基地附近误拆严重。改走官方熊大口径（`bearger.lua:231-232`）：
  ```lua
  local CANT = { "insect", "INLIMBO", "structure", "wall", "ignorewalkableplatforms", "ancienttree" }
  local ONEOF = { "CHOP_workable", "DIG_workable", "HAMMER_workable", "MINE_workable" }
  for _, v in ipairs(TheSim:FindEntities(x, 0, z, radius, nil, CANT, ONEOF)) do
    if v:IsValid() and v.components.workable ~= nil
        and v.components.workable:CanBeWorked()
        and v.components.workable.action ~= ACTIONS.NET then
      v.components.workable:Destroy(attacker)
    end
  end
  ```
  ⚠️ 必须**独立一遍 FindEntities**，别塞进主伤害循环：主循环的 exclude 表通常不含
  `structure`/`ignorewalkableplatforms`，塞进去照样误拆。无头实测（hcane 6.9.1）：
  `beebox`(structure)/`boat`(ignorewalkableplatforms) 新判据 new=false、旧宽判据 old=true；
  `rock1`(MINE_workable) 两者都 true → 修复有效且未误伤可拆物。
- **敌对判定**：`attacker.components.combat:IsValidTarget(v)` + `v.components.health:IsDead()`
  排除；伤害用 `v.components.combat:GetAttacked(attacker, dmg, nil, "stimuli")`。
- **6 向 striker 刀光**：官方 `rocky_snip_fx`（rocky_boss.lua Prefab 已注册，零资产），
  `SpawnPrefab("rocky_snip_fx")` + `Transform:SetPosition/SetRotation`，每 60° 一道；
  SGrocky.lua:1042/1327 是官方用法。伤害 stimuli 用 `"mk_striker"` 防自定义 onhitotherfn 递归
  （神话书说 patch254_sageheavy.lua:53 同款）。
- **神话书说源码可读性**：人物包 `1699194522` 的 `scripts/components/mk_jgb_pillar.lua`
  和 `scripts/prefabs/mk_jgb_pillar.lua` **被加密（55B/10KB 乱码）不可直接读**；
  蟠桃会包 `3810038043` 的 patch*.lua 是明文，`patch263_skillgates.lua` 里有 DoDamage 同款口径。

### 66. 大容器四色 UI 统一：映射路径 + 底部按钮做排序切换（hslot 5.6.6）
- **决策**：蓝眼不再走 is_direct 本地直连排序（`data[i].slot`=真实槽位），和其他三色
  统一走 `_display_guids` 映射 + `RebuildViewSlots`。四色顶部都是 5 个筛选按钮，UI 一致。
- **排序切换挪到底部整理按钮**：`btn_sort:SetText()` 动态切图标（背包 U+F001E=ID/名字序、
  箱子 U+F0002=数量降序）；点击同时 `ToggleSortMode()`（切模式+SortDisplayLocal+RefreshData）
  和 `DoSortButton()`（发 DoWidgetButtonAction RPC 合并堆叠）。别再单独做顶部排序按钮——
  叠顶部会占掉筛选行，和四色 UI 一致性冲突。
- **映射路径本地排序**：`SortDisplayLocal()` 里读 `item.components.stackable.stacksize`
  做数量键，稳定排序链：ID 序=`prefab→耐久降→数量降→GUID`；数量序=`数量降→prefab→耐久降→GUID`。
  只重排 `_display_guids`，不动真实槽位 → 别人界面顺序不变。
- **LoadSortMode 异步回调**：别再按 `container_key` 过滤，四色面板都要 `SortDisplayLocal()+RefreshData()`，
  否则存盘的排序模式只对某一色生效。

### 67. 客机排序失效根因 + 手杖 UI 鲁棒化/闲置半透明（hslot 5.7.1 / hcane 6.7.1）
- **客机排序失效根因（高价值坑）**：客户端物品实体【只有 replica，没有真实 components】。
  `item.components.stackable.stacksize` / `item.components.finiteuses:GetPercent()` 在客机全读不到 →
  qty 恒为 1、耐久恒 0 → 数量排序完全失效，而本地主机测试正常（主机有 components）。
  这正是「本地测试功能在、上传连服后不在」的典型表现。
  修法：数量用 `item.replica.stackable:StackSize()`（官方 itemtile.lua:392 客户端同款）；
  耐久在客机无法读（靠 percentusedchange 事件推送），退化 0 + GUID 兜底仍稳定。
  官方 itemtile.lua:394 `if self.ismastersim` 才是读 components 的分支 —— 记住这条分界线。
- **简存大数据流利的本质**：不是自绘，是 `TEMPLATES.ScrollingGrid`/TrueScrollList
  ——只创建 `visible_rows` 行 widget（6 可见 + 2 缓冲），`SetItemsData` 只换数据不重建控件。
  排序在【显示数据数组】上做：`SortGridData(griddata, sortmode)` → `MakeInvGrid()` → `SetItemsData`。
  我们走 `_display_guids` 身份映射是另一种等价做法，但排序键必须两端通用（见上）。
- **HUD 轮盘假死根因**：轮盘位置跟随 itemtile 子 widget（anchor），切箱子回来 itemtile 重建 →
  onremove 清了 anchor，但没有新的 equip 事件 → anchor 永久 nil；旧代码 `_used_fallback` 锁死，
  轮盘停在默认位置看起来「贴图在但点不动」。
  修法三件套：① `hit_test` 门禁从 `_has_cane` 状态变量改为 `wheel:IsVisible()`（状态变量会因事件丢失
  卡在 false）；② OnUpdate 每 0.5s `_CheckHasCane()` 从 replica 实时兜底自检；③ anchor 有效就每帧跟随、
  失效才回默认，恢复后自动跟上（别用一次性 `_used_fallback` 锁死）。
- **Widget 整体半透明**：Widget 无 SetAlpha（只有 Image:SetTint rgba）。多 Image 组合控件要整体
  变暗，用一个 `_Alpha()` 系数贯穿所有 `SetTint(..., a)` 调用点，dim 切换时调一次 RefreshVisual；
  不要试图读回当前 tint（Image 没有 GetTint），让每个着色点自己乘系数。

### 68. 官方旋转加载圈 + UI 事件化 + 同名稳定排序 + 六连击计数坑（hslot 5.7.2 / hcane 6.7.2）
- **官方加载旋转圈**（playerbadge.lua:117 同款）：`Image("images/avatars.xml","loading_indicator.tex")`
  + `img:RotateTo(0,-360,1,dorotate)` 递归循环；停时 `CancelRotateTo()` + `Hide()`。
  `SetClickable(false)` 防抢格子/拖动命中。用于「数据还没到」的空框架，别让用户以为没东西。
- **状态型轮询改事件**：装备状态别常驻 `OnUpdate` 每 0.5s 查 replica ——
  用官方 `equip`/`unequip`（source=ThePlayer）+ 自己写锚点时推的自定义事件
  （`owner:PushEvent("hcane_gem_anchor_changed", anchor)`，widget 侧 `ListenForEvent(..., owner)`）。
  切箱子回来 ItemTile 重建导致 equip 事件丢失时，锚点事件补上即可。
  闲置变暗也别每帧 `GetTime()` 差值：`_NoteInteract()` 里取消旧 `DoTaskInTime` 再重挂 30s。
  炫彩只在 `_expanded`（轮盘可见）时算色相，收起时零开销。
- **同名物品固定排序**：排序键只留 `prefab → GUID`，别掺耐久/数量做中间键 ——
  客机读不到 components 耐久恒 0、堆叠数量会变，中间键浮动导致线上同名乱序。
  数量序只在最前面插 `qty(用 replica.stackable:StackSize()) → prefab → GUID`。
  服务端整理（`ArrangeContainerItems`）同样按 prefab → GUID，两端结果一致。
- **六连击特效「什么都没有」根因**：计数挂在 `target.hcane_pillar_hit`（目标实体字段）上，
  高伤害配置下目标 2~3 下就死，计数器随目标消失，永远攒不到 6。
  修：计数挂武器自身 `inst.hcane_pillar_hits`，每 6 次命中（主目标+群攻）落柱；
  独立开关 `monkey_pillar` 自己就是门禁，不必再叠 `all_active`（会让玩家以为功能没开）。
  服务端 `print("[hcane][pillar] server config monkey_pillar="...)` 一次 + 每次 hit/TRIGGER 日志，
  上传后先看日志区分「配置没开」「没打中」「触发但看不到特效」。

### 69. 通用硬控：冻结覆盖飞行 SG + 每目标单层去重（hcane 6.7.3）
- `ivy_snare` 的 `PushEvent("snared")` **只有 SGwilson / SGhermitcrab / SGwx78_possessedbody 三个 SG 有 EventHandler**，
  且动作是 `GoToState("startle")`，不是硬控；飞行目标（SGbird/SGbutterfly/SGbeequeen）根本不响应。
- 通用定身：`target.components.freezable:AddColdness(fr:ResolveResistance() + 1, duration)`。
  `freezable:Freeze()` → `PushEvent("freeze")` → `CommonHandlers.OnFreeze` → SG 进 `frozen` 状态；
  `commonstates.AddFrozenStates` 被绝大多数 SG 注册（含飞行），所以空中目标也停住。
  ⚠️ 目标已 `IsFrozen()` 时别再 AddColdness，否则会把别人更长的冻结时长刷短。
- 无 freezable / SG 带 nofreeze 的 mod 生物兜底：
  `loco:SetExternalSpeedMultiplier(target, KEY, 0)` + `loco:StopMoving()` + 每 0.1s `target.Physics:SetVel(0,0,0)`；
  到期 `RemoveExternalSpeedMultiplier(target, KEY)`，并清理视觉 prefab（`KillOff`/`KillFX`）。
- 「一个目标只保持一个」用**目标实体字段**做去重（如 `target._hcane_prison = state`），
  到期/目标 onremove 清掉字段；重复攻击直接 return，别刷新计时（避免无限续控 + 重复伤害）。

### 70. 可展开 UI 的命中门禁不能依赖展开态（hcane 6.7.4 完全失效）
- `hit_test` 的门禁只能用「整体可用」状态（`self:IsVisible()` + `_has_cane`），
  **绝不能**用 `wheel:IsVisible()`：wheel 的 Show 由 `_SetExpanded(true)` 驱动，
  而展开又由 `hit_test(kind~=nil) → _ApplyHover` 触发 → 循环依赖，轮盘永远展不开。
- 正确分层：①可用性门禁 ②中心区始终可命中（用来触发展开）③扇形区仅在 `_expanded` 时命中。
- 事件丢失兜底用「按需节流校验」：在 MoveHandler 里仅当 `_has_cane==false`
  且 `GetTime()-_last_cane_check>0.5` 才 `_CheckHasCane()`；鼠标静止零开销，
  既不等事件死等，也不回到每帧轮询。

### 71. 更正 §69：通用定身别用 freezable（绿眼冰冻视觉来源）
- §69 的 `freezable:AddColdness(ResolveResistance()+1, duration)` 虽能跨飞行 SG，
  但官方 frozen **必然带蓝色冰雕**：`freezable:UpdateTint` 推 `FREEZE_COLOUR`，
  SG `frozen` 状态 `OverrideSymbol("swap_frozen","frozen","frozen")` → 绿眼看起来在冰冻。
- 暗影/藤蔓类定身要无冰视觉，直接用：
  `target.components.locomotor:SetExternalSpeedMultiplier(target, KEY, 0)` + `StopMoving()`，
  再挂 `TheWorld:DoPeriodicTask(FRAMES, ...)` 每帧 `StopMoving()` + `target.Physics:SetVel(0,0,0)`；
  到期 `RemoveExternalSpeedMultiplier` + Cancel task。飞行 SG 靠速度倍率+清速度也能钉住。
- 目标级去重字段（如 `target._hcane_prison`）应保存**一圈**对象的列表（state.snares），
  到期统一清理；"每目标一个"指一层圈，不是一根藤蔓。

### 72. 启蒙帽小虚影召唤 + AnimState/透明头本地染色（hcane 6.7.7）
- 官方 `alterguardianhat_projectile`（定义于 prefabs/gestalt_alterguardian_projectile.lua，
  prefablist 注册名是脚本名不是 prefab 名）：自带 emerge→`SetTargetPosition` 飞向目标→
  `find_attack_victim`（hitrange 0.75）→`combat:DoAttack` 完整 AI。召唤写法抄 hats.lua:3524：
  `SpawnPrefab("alterguardianhat_projectile")` → 目标周围 `r=3~5` 随机角 → `SetPosition` +
  `ForceFacePoint(target)` + `SetTargetPosition(Vector3(tpos))`（仅服务端有该方法，需判 nil）+
  `components.follower:SetLeader(doer)`（用 leader 判敌我，避免误伤）。
- **AnimState 颜色不随 netvar 同步**：服务端 `SetMultColour` 不会复制到客户端实体。
  要给官方 prefab 换色必须 `AddPrefabPostInit(name, fn)` 在**两端各自本地**执行染色。
- **透明头陷阱**：gestalt 的 `blobhead` 由 `transparentonsanity:onalphachangedfn` 每帧
  `OverrideMultColour(1,1,1,alpha)` 覆盖 → 只改 body 颜色头还是白的；
  必须同时把 `onalphachangedfn` hook 成自己的 tint（保留 alpha 参数）。
- 每次命中都召唤会刷屏：用武器实体上的 cd 字段 + `DoTaskInTime` 清零做节流（主目标+群攻共享一次）。

### 73. 通用越战越强（武器+召唤物共享）与召唤物伤害注入（hcane 6.7.8）
- 把「越战越强」抽成模块级两个函数：`HcaneRampageTick(inst)` 每次命中调一次负责累加
  （16% 概率 +1~6，**无上限**，66s 未攻击归零并恢复武器基础伤害）；
  `HcaneRampageBonus(inst)` 只读当前加成，供召唤物叠加，**不要在召唤物里再 Tick**（否则涨速翻倍）。
- 召唤物伤害注入按 prefab 能力分三类：
  - 有 combat 的实体（沙刺/虚影）：`SpawnPrefab` 后 `components.combat:SetDefaultDamage(官方base + bonus)`；
    官方 base 查 TUNING：SANDSPIKE.DAMAGE.SHORT/MED/TALL=100/150/200，ALTERGUARDIANHAT_GESTALT_DAMAGE≈wilson*1.25。
  - 自己造成伤害的手杖一次性伤害：`GetAttacked(inst, TUNING.WEED_IVY_SNARE_DAMAGE + bonus)`。
  - 天气/系统 prefab 伤害固定不可改（落雷 LIGHTNING_DAMAGE=10）：在落点附近
    `FindEntities` + `IsValidTarget` 补一次 `GetAttacked(attacker, bonus, nil, stimuli)`。
- ⚠️ Lua local 作用域：通用函数模块必须定义在**所有调用它的召唤物函数之前**，
  否则写在后面的 local 在前面的函数体里是 nil（运行期报 attempt to call a nil value）。
- ⚠️ 排除表：`PILLAR_NO_TAGS` 这类文件下方才定义的 local 不能在上方函数引用，需就地内联。

### 74. VFX 粒子缩放：Transform:SetScale 无效，需独立放大 prefab（hcane 6.7.9）
- `cane_hh_fx` / `cane_shadow_fx` 这类 `AddVFXEffect` + `EmitterManager:AddEmitter` 粒子，
  粒子坐标由 `AddRotatingParticleUV` 以世界坐标写入，`fx.Transform:SetScale()` 只缩放实体节点，
  **不影响已发射粒子** → 不能靠 SetScale 做「某个用途放大」。
- 正确做法：复制一份 prefab 做专用放大版（如 `cane_pillar_hh_fx`），在 `InitEnvelope` 里放大
  scale envelope / pps / 发射半径 / `SetMaxNumParticles`，注册进 `PrefabFiles`，调用处按用途选 prefab。
- ⚠️ `EnvelopeManager:AddColourEnvelope/AddVector2Envelope` 按名字全局注册，复制 prefab 必须改
  `COLOUR_ENVELOPE_NAME` / `SCALE_ENVELOPE_NAME`，否则同名 envelope 互相覆盖，原版也跟着变。
- 常驻粒子与一次性特效共用 prefab 时，「只放大其中一种用途」一律拆 prefab，不要直接改常驻参数。

### 75. 落地绽放 / 慢放刀光 / 五角星摆位（hcane 6.7.10）
- 动画慢放用 `AnimState:SetDeltaTimeMultiplier(0.55)`（官方 ivy_snare / sleepbomb 等大量在用）。
  ⚠️ AnimState 不随 netvar 同步 → 必须在 prefab fn 两端本地设置，别在服务端 spawn 后单独调。
- 官方 `rocky_snip_fx` 是「网络代理 + 客户端本地 CreateLineFx(snip_line_fx)」两段式；
  要自定义时长/颜色直接写自己的 networked fx prefab：
  `SetBank("rocky")/SetBuild("rocky_boss")/PlayAnimation("snip_line_fx")/
  SetOrientation(ANIM_ORIENTATION.OnGround)/SetBloomEffectHandle("shaders/anim.ksh")`。
- 五角星（pentagram）摆位：5 顶点 `-90 + k*72`，边取 `k → k+2`，
  方向角 `atan2(-(vz2-vz1), vx2-vx1)/DEGREES`（DST `SetRotation` 正方向对应 `(cos, -sin)` 的 x/z）。
  得到 72/144/-144/-72/0 五条线，第 6 道可竖直贯穿中心。
- 粒子「花开放」：不能靠 Transform:SetScale（见 §74），
  用自定义 emitter 在 0.55s 内把 6 瓣发射半径从 `.25` Lerp 到 `3.0`（ease-in `p*p`）即可。

### 76. 呼吸灯彩色粒子 / 镂空五角星偏移 / 加成与配置项解耦（hcane 6.7.11）
- 呼吸灯彩色星光：`EnvelopeManager:AddColourEnvelope` 里按 8 色循环写 keyframe，
  每色两段（alpha 高→低）模拟脉动；单颗粒子 lifetime 走完一轮即呈彩色呼吸。
  ⚠️ keyframe 的 t 必须递增，末尾显式补 `{ 1, alpha=0 }`；envelope 名按 prefab 独立。
- 镂空五角星摆位：5 条边不从中心起画，刀光放到**边的中点**
  `ox=(x1+x2)/2, oz=(z1+z2)/2`（顶点半径 R=2.2），旋转沿边方向；
  中间留空肉眼才看得出五角星，第 6 道仍走中心。伤害判定同步用偏移位置。
- 越战越强与配置项解耦：Tick 恒累加、Bonus 恒返回，配置只 gate「手杖本体是否吃加成」。
  ⚠️ 若把 Tick 也放进 `if config.extra_damage`，关配置后召唤物永远拿不到增益。
- 概率/幅度：`RAMPAGE_CHANCE=0.66` + `math.random(1,16)`，无上限、66s 归零。

### 77. 粒子渐隐 / 五刀齐出（hcane 6.7.12）
- 彩色呼吸 + 向外渐隐兼容写法：colour envelope 每段 alpha 乘 `fade = 1 - t`
  （t = keyframe 归一化时间 0~1），越到粒子寿命后段越淡，仍保留 8 色循环。
  ⚠️ 别把 fade 写进 scale envelope（只是变小不淡），也别用 `Widget:SetAlpha` 那套（VFX 无此 API）。
- 花瓣「加粗」：调 scale envelope 的三个 keyframe（如 `.35/.9/.15 → .5/1.25/.2`），
  比加粒子数更直接，且与 `SetMaxNumParticles` 无关。
- 五角星摆位放大：顶点半径 `R` 从 2.2 提到 3.2，边中点 `ox=(x1+x2)/2, oz=(z1+z2)/2`
  自动跟着外移；只留 5 条边时不要补第 6 道中心刀光。
- 刀光「同帧齐出」：直接 `for` 里 SpawnPrefab + GetAttacked，不再 `DoTaskInTime` 错开；
  此时临时标签清理只需固定 0.25s，不必按 `刀数 * 错开间隔` 累加。

### 78. 世界实体 AnimState 彩色呼吸 / 绽放散开（hcane 6.7.13）
- 世界实体（非 UI）AnimState 上色：`inst.AnimState:SetMultColour(r,g,b,1)` 有效
  （UI 的 Image 控件无效、要用 image:SetTint；此处是实体 AnimState，不冲突）。
  ⚠️ AnimState 不随 netvar 同步 → 两端本地各跑一份，`if not TheNet:IsDedicated()` 门禁，
  用 `EmitterManager:AddEmitter` 每 tick 插值 8 色 + `sin` 亮度脉动。
- 慢放刀光动画用 `AnimState:SetDeltaTimeMultiplier(0.4)`；⚠️ `animover` 触发时间随之变长，
  服务端兜底 `DoTaskInTime` 要从 2.5 提到 4s，否则动画没播完就被回收。
- 粒子「散开感」：每粒独立随机角度抖动（在花瓣 theta 上加 `(UnitRand()-.5)*.55`）
  + 速度/垂直分量各自 UnitRand + 独立旋转角速度，而不是整瓣共用同一 theta/速度。
  密度用「每瓣粒子数 × MaxNumParticles」一起调（2→3 粒、320→512）。
- 粒子渐隐与彩色呼吸可叠加：colour envelope 每色 alpha 乘 `fade=1-t`（见 §77），不互相覆盖。

### 79. 特效伤害挂越战越强 / VFX 粒子做命中判定（hcane 6.7.14）
- 一次性特效伤害吃越战越强：`GetAttacked(attacker, BASE + HcaneRampageBonus(inst), ...)`，
  **只读 Bonus 不 Tick**（Tick 由武器 onattack 负责，特效再 Tick 会涨速翻倍）。
  ⚠️ 调用链每层都要透传手杖 inst（如 OnHit → Impact → Strikers），否则取不到 extra_damage。
- VFX 粒子（AddRotatingParticleUV）是无碰撞的纯视觉：**服务端无实体**，无法直接给粒子挂伤害。
  要做「扩散路上命中」，只能在服务端按同一发射曲线定时 FindEntities 扫掠：
  bloom 的半径曲线 `Lerp(.25, 3.3, p*p)`（p=elapsed/OPEN_TIME）+ tag 去重（每目标本次只吃一次）。
  ⚠️ 视觉端按客户端 tick、伤害端按服务端 tick，会有小幅不同步，只能近似对齐、做不到逐粒子精确。
- 扫掠伤害建议同样只读 `HcaneRampageBonus(inst)`，复用武器累计的加成，别各自维护计数。
  ⚠️ bonus 在触发瞬间读一次存局部变量固定（别每 tick 重读，否则扫掠途中加成变化会让伤害不一致）。

### 80. 官方 book_fire 熄灭火焰（hcane 6.7.16）
- 熄灭范围内所有火焰（含闷烧）照抄官方 `books.lua:623-638`：
  ```lua
  local FIRE_CANT_TAGS = { "INLIMBO", "lighter" }
  local FIRE_ONEOF_TAGS = { "fire", "smolder" }
  for _, fire in ipairs(TheSim:FindEntities(x, 0, z, radius, nil, FIRE_CANT_TAGS, FIRE_ONEOF_TAGS)) do
    if fire.components.burnable ~= nil then fire.components.burnable:Extinguish(true, 0) end
  end
  ```
- `Burnable:Extinguish(resetpropagator, heatpct, smotherer)`：`(true, 0)` = 连 smolder 一起灭 +
  propagator 热量重置到 0（官方注释：reset the propagator to a heat of .2 是旧注释，实参传 0）。
- ⚠️ 用 `oneof_tags` 而不是普通 tag 参数，才能同时匹配 `fire` 和 `smolder` 两类；
  别用 `{"fire"}` 单个 tag 过滤，否则闷烧中的物体漏掉。
- ⚠️ 若熄灭放在「先 Destroy workable」之后（hcane 6.7.17 结算最后扫尾），
  必须补 `fire:IsValid()`：被 Destroy 的营火/火坑已从世界移除，直接取 `components.burnable` 会踩失效实体。

### 81. 花瓣「整齐」与「散开」的取舍（hcane 6.7.17）
- 整齐花瓣（用户最终采用）：每瓣固定 2 粒、统一方向 `theta=(i/PETALS)*2π + eased*.5`、
  统一速度 `cs*(.25+.5*p) / vy=.08 / -sn*(.25+.5*p)`、独立旋转角速度 ±90°。
- 散开版（曾试、被否）：逐粒加 ±.55rad 角度抖动 + 速度/垂直扰动 + 每瓣 3 粒，
  轮廓糊成一团，肉眼不成花瓣。要"大"优先放大 scale envelope，不要加抖动。
- ⚠️ 视觉半径一改，服务端星光扫掠伤害的 `Lerp(.25, R, p*p)` 必须同步同一 R（6.7.17：3.3→3.0），
  否则敌人会在花瓣到达前掉血。

### 82. 用纯 FX 刀光替代官方召唤物（hcane 6.7.18）
- 黄宝石从 `alterguardianhat_projectile`（自带 emerge + combat AI + follower）改为纯视觉刀光：
  新 prefab 复用 `rocky_boss/snip_line_fx`，`SetDeltaTimeMultiplier(0.7)` + EmitterManager 每 tick `SetMultColour` 彩色呼吸。
- 纯 FX 没有 combat 组件，伤害必须在生成处直接结算：
  `target.components.combat:GetAttacked(doer, base + HcaneRampageBonus(inst), nil, "hcane_yellow_slash")`。
- 朝向用 `doer:GetAngleToPoint(tx,ty,tz)`（已验证 API）+ `slash.Transform:SetRotation(deg)`，
  无需 `ForceFacePoint` / `SetTargetPosition`。
- ⚠️ 去掉召唤物时记得删掉伴随它的全局 `AddPrefabPostInit("<prefab>")` 染色 hook，
  否则玩家用官方物品（启蒙帽）召唤的同类实体也会被染色，属于越界污染。
- 6.7.19 差异化（与落柱大彩刀拉开差距）：scale 再 ×0.6、纯白 `SetMultColour(1,1,1,1)`、
  生成高度 `ty + 1.3`、角度 `math.random()*360`。
  官方 `staff_projectile` 类弹道**实体 y=0**（无 launchoffset），动画视觉中心约 1.3；
  要"和弹道一样高"指这个视觉高度，不是实体 y。

### 83. 无宝石也能发射弹道 + 炫彩弹道（hcane 6.7.20）
- 无宝石默认弹道：`local proj = PROJECTILE_MAP[gem] or "hcane_rainbow_projectile"`，
  别再让 gem=nil 走到 `SetProjectile(nil)`（那会退回近战）。
- 炫彩实现：在 `hcane_gem_projectile.lua` 里追加第 5 个 prefab，结构复制 `MakeProjectile`，
  只把固定 `SetMultColour` 换成 `EmitterManager:AddEmitter` 每 tick 插值 8 色
  （`RAINBOW_CYCLE=0.18` ≈ 弹道飞行时长，一轮刚好走完）；`if not TheNet:IsDedicated()` 门禁照旧。
- ⚠️ `PrefabFiles` 只需列文件名 `hcane_gem_projectile`：一个文件 `return Prefab(...), Prefab(...)` 多个返回值
  会被 mod 加载器全部注册，不需要为每个弹道名各写一行。

### 84. 官方 sharkboi_icespike 当环形地刺用（hcane 6.7.22）
- `SpawnPrefab("sharkboi_icespike")` + `Transform:SetPosition(x, 0, z)` 即是一根从地面冒出的冰刺：
  prefab 自带 `spike1_pre → spike1` 动画、`groundspike`/`frozen` 标签、`MakeObstaclePhysics`、
  `DoDamage`（半径 0.8+0.5：**只**摧毁 CHOP/DIG/HAMMER/MINE_workable、摘 pickable、玩家 knockback、抛飞物品；
  **不调用 GetAttacked、不扣血量**，详见 §85）、ice 掉落。
- `inst:SetVariation(1~3)` 可选形态，`4` = 大号（官方 `NUM_VARIATIONS+1`）。
- 摆放前用 `TheWorld.Map:IsPassableAtPoint(x, 0, z)` 过滤（官方 `sharkboi_icespike.lua:440` 同款写法）。
- 官方 prefab 直接 `SpawnPrefab` 即可，**不要**写进 mod 的 `PrefabFiles`（那是给 mod 自己的 prefab 用的）。
- 环形布局：`phase = math.random()*2π` + `theta = phase + i/N*2π`，`x=tx+cos(theta)*R, z=tz-sin(theta)*R`。

### 85. 冰刺补伤 + 耕地避让自定义（hcane 6.7.23）
- 给 `sharkboi_icespike` 加伤害：自己补 `GetAttacked(attacker, base+bonus, nil, "hcane_icespike")`，
  半径沿用官方口径 `RADIUS .8 + PADDING .5 = 1.3`；`struck` 表在整轮 6 根之间共享，每个目标只吃一次。
- ⚠️ 补伤任务挂在**手杖 inst** 上 `DoTaskInTime(0.15, ...)`，不要挂 spike——冰刺被提前敲掉，挂它身上的任务就没了。
- 越战越强 bonus 在触发瞬间读一次固定；若调用方函数定义在 `HcaneRampageBonus` 之前，
  必须在调用方上方 `local HcaneRampageBonus` 前置声明，并把定义处改成 `HcaneRampageBonus = function(inst)`，
  否则 Lua 编译期解析为全局 nil（旧坑复发）。
- 官方 `Map:CanTillSoilAtPoint(x,y,z,false)` 的避让来自文件局部 `TILLSOIL_IGNORE_TAGS`：
  `DEPLOY_IGNORE_TAGS{NOBLOCK, player, FX, INLIMBO, DECOR, walkableplatform, walkableperipheral, isdead}` + `soil` + `merm`，
  mod 无法 append。要放宽就复刻判定：
  `IsFarmableSoilAtPoint(x,0,z) and IsDeployPointClear(Vector3(x,0,z), nil, GetFarmTillSpacing(), nil, nil, nil, CUSTOM_IGNORE_TAGS)`。
- glommer 有 `companion`/`glommer` tag，friendlyfruitfly 有 `companion`/`friendlyfruitfly` tag，
  chester 有 `companion` + `NOBLOCK`（官方表里已有 NOBLOCK，本就不该挡），
  补进自定义忽略表即不再挡耕地；**不要**移除 `player`，否则玩家自己会挡住脚下耕地。
- ⚠️ 普通鸟（crow/robin/pigeon/seagull，`birds.lua`）**没有 companion**，只有 `bird` + `smallcreature`，
  必须单独把 `bird` 加进忽略表；`tallbird` 是敌对生物，不带 `bird`，故意保留挡耕地。
- 查 tag 的快捷法：`scripts/prefabs/<name>.lua` 里搜 `AddTag`，没有对应文件就按关键词列 `scripts/prefabs/` 找。
- 避让清单优先用**统一 tag** 而非逐个 prefab：`companion` 覆盖所有跟随伙伴（切斯特/格罗姆/友好果蝇/伯尼/Woby/小鸟），
  补一个 tag 即可，别列一串具体名字（6.7.25 收敛）。

## §86 击杀特效的服务端判定（6.7.26，参考工坊 3815976284）
- 官方 `combat.lua:678-687`：`health:DoDelta(-damage)` 之后立刻判 `health:IsDead()`，
  是则 `attacker:PushEvent("killed", { victim, attacker, from_doattack })` + `onkilledbyother`。
- `combat.lua:1218` 先 `GetAttacked_Internal`，`:1224` 才 `weapon.components.weapon:OnAttack`
  → `weapon.lua:107` 调 `self.onattack`，所以回调里 `health:IsDead()` 已是准确击杀结果。
- 比参考 MOD 的客户端逐帧轮询（`IsCurrentAnimation("death")` + `replica.health:IsDead()` +
  最近攻击表 + 5s 冷却）简单可靠：无动画名表、无 netvar 延迟、服务端权威。
- 5 方向汇聚光柱：`phase=math.random()*2π` + `theta=phase+i/5*2π`，
  起点 `sx=x+cos(theta)*R, sz=z-sin(theta)*R, sy=y+HEIGHT`；
  每步 `p=k/steps`，位置 `x+(sx-x)*(1-p), y+HEIGHT*(1-p), z+(sz-z)*(1-p)` → 斜射汇聚杀点。
- 复用落柱粒子时只生成 FX，不调 `HcanePillarImpact`，避免击杀后又打一次 160 伤害/毁 workable/灭火。

## §87 极光球不挡耕地（6.7.27）
- 官方 `stafflight.lua` 的 `makestafflight` 一次生成 4 种光球：`stafflight`(heatstar/daylight)、
  `staffcoldlight`(coldstar，极光)、`staffcoldlightfx`(FX 版)、`emberlight`，统一带 `staffstar` tag
  （官方注释：刻意避开通用 `star`，并要求宿主有 ForceExtinguish）。
- 非 FX 版有 `SetPhysicsRadiusOverride(.5)` → 会被 `IsDeployPointClear` 当成占位实体挡耕地；
  补 `staffstar` 到自定义忽略表即全部放行，不要逐个列 prefab 名。
- 查证法：一个 prefab 文件 `return Prefab(...), Prefab(...)` 多个实例时，找它们的**共同** `AddTag`
  作为忽略 tag，比按 prefab 名列举稳（新增同类实体自动覆盖）。

## §88 击杀 FX 要覆盖所有直接 GetAttacked 路径（hcane 6.7.28）
- ⚠️ `weapon.onattack` **只在 `combat:DoAttack` 的武器命中里调**（combat.lua:1224）；
  自己写的 `v.components.combat:GetAttacked(...)`（刀光/冰刺/补伤/召唤物）**完全绕过 onattack**，
  把击杀判定只挂 onattack 会导致这些伤害源击杀时特效永远不触发（用户实测「刀光击杀没特效」）。
- 修法：特效拆两层——`BurstAt(inst, x, y, z)` 按坐标生成（含节流） + `Burst(inst, attacker, target)`
  判定死亡后取坐标；**每个直接伤害点**在 `GetAttacked` 前留 `local kx,ky,kz = v.Transform:GetWorldPosition()`
  和 `local vhealth = v.components.health`，伤害后 `if vhealth:IsDead() then BurstAt(...) end`。
- ⚠️ 坐标必须在伤害**前**留：部分小怪死亡瞬间从 sim 移除，伤害后 `v:IsValid()` 变 false、
  `v.Transform:GetWorldPosition()` 取不到（「普攻有时没特效」）。onattack 路径可 `pcall` 兜底读坐标。
- 前置声明要放在**最早的直接伤害点之前**（本例 hcane 冰刺 629 行），不能放在中途的刀光函数旁；
  否则更早的冰刺/黄刀光/落雷引用到全局 nil。

## §89 陨石坠落特效：加速插值 + 局部坐标反向速度拖尾（hcane 6.7.34）
- 「陨石砸下力量感」三要素：① 下落用 `p^2` 缓入（前半慢蓄势、后半急速）——
  步数固定 N、`step_time = FALL_TIME / N` 精确对齐，别用 `floor(FALL/0.032)*0.032`
  （会有零点几秒偏差，导致落地与落地爆闪事件错位）。
  ② 拖尾：VFX 粒子以**世界坐标**发射、不跟随实体（§74），让 FX 实体向下移动的同时，
  给拖尾 emitter 一个**反向（向上）速度**，火花相对实体上飘 → 视觉上拉出燃烧尾迹。
  ③ 落地爆闪：在下落结束的下一 tick 用一次性标志发 12 向径向粒子 + 中心大闪光。
- 多 emitter prefab：`effect:InitEmitters(N)` 后逐个 `SetRenderResources/SetRotationStatus/
  SetUVFrameSize/SetMaxNumParticles/SetMaxLifetime/SetColourEnvelope/SetScaleEnvelope/
  SetBlendMode/EnableBloomPass/SetSortOrder/SetSortOffset`，发射时 `AddRotatingParticleUV(emitter_idx,...)`。
  ⚠️ 每个用途独立 envelope 名（全局注册，同名会互相覆盖）。

## §90 贴图标轮廓的炫彩跑马灯光晕 / 官方新鲜度机制（hcane 6.8.1）
- **官方新鲜度**（widget itemtile.lua:569 SetPerishPercent）：`self.spoilage` 是 UIAnim，
  `self.spoilage:GetAnimState():OverrideSymbol("meter"/"frame", "spoiled_meter",
  "meter_green"/"meter_yellow")` 换绿/黄色，再 `SetPercent("anim", 1-percent)` 画环形表盘；
  50%/20% 边界处靠 `HasTag("fresh"/"stale")` 校正网络近似值。是「贴图背后表盘」不是炫彩光。
- **贴轮廓一圈光晕**（暗色图标染色看不清的正解）：复制同款图标做 Additive 发光层——
  `glow = self:AddChild(Image(self.image.atlas, self.image.texture))`；
  `glow:SetScale(1.28)`（放大才从原图边缘露出一圈）；`glow:SetBlendMode(BLENDMODE.Additive)`；
  `glow:SetClickable(false)`；**垫在 self.image 下面**（用 pitfalls #9 的 children 数组 z-order 调整）——
  原图盖住中间、只有放大的边缘露彩色，正好贴着物品形状。
- ⚠️ 发光层贴图要同步：跑马灯 task 里检测 `self.image.texture ~= glow._hcane_tex` 就
  `glow:SetTexture(self.image.atlas, self.image.texture)`（皮肤 ChangeImageName 换图标场景）。
- ⚠️ 发光层 `SetTint` 用完整 `(cr,cg,cb,1)` 即可——Additive 叠加不受「>1 被 clamp」限制
  （那条限制针对想靠 tint 提亮暗贴图本身，见 §发光层）。
- **实体周围一圈跑马灯**：单 emitter 每 tick 沿水平圆环发射短寿命彩虹粒子，
  角度 `elapsed*spin + slot/N*2π + 小抖动`（槽位均匀保证整圈连续）；`entity:SetParent(inst.entity)`
  跟随实体。⚠️ 物品进背包会 `RemoveFromScene()`（inventoryitem.lua:348 OnPutInInventory），
  挂在实体上的粒子自动不渲染 → 天然「地上/手持有光环、背包/箱子靠 UI 光晕」分工。

## §91 格子边框跑马灯（手机边缘灯）/ 放大图标做光晕的坑（hcane 6.8.2）
- ⚠️ **别用「放大同款图标 + Additive」做图标轮廓光**：用户实测贴着物品图案、看着像「重影」，
  且原图 `SetTint` 混白对暗色图标仍不明显。要「一圈炫彩灯」应做在**格子边框**上，不碰图标。
- 边框跑马灯正解：沿 itemtile 四边排 N 小段 `Image("images/global.xml","square.tex")`，
  `SetSize(段长, 厚度)` 拉成细条、`SetBlendMode(Additive)`、`SetClickable(false)`；
  每段记录周长相位 `phase=(side*N+i)/(4*N)`；跑马灯 task 里
  `HueToRGB(hue + phase*2π)` → 色相沿边框连续过渡、随时间轮转，像一道光绕边框转圈。
  `AddChild` 到 itemtile 自身（不调 z-order，边框本就该压在图标边缘上）。
- 尺寸参考：格子边长 ~64，灯圈半径取 31、厚度 3、每边 7 段（共 28），段长 `62/7≈8.86`，
  `SetSize(段长+0.5, 厚度)` 留一点重叠避免接缝断光。

## §92 分段边框灯「一格一格」的成因 + 整块背景呼吸灯（hcane 6.8.3）
- 沿边框排 N 个独立纯色小方块、各取一个色相 → 段间是硬跳变，看到的是「一格的色块」而非连续渐变；
  想变平滑只能加段数（接近连续但仍分段），真正的连续光带需要渐变贴图/shader。
- 整块背景呼吸灯：Additive `square.tex` SetSize 铺满格子、z-order 垫在 self.image 下（同 §90 调整 children），
  整块统一色相 + alpha 做明暗呼吸 `0.18+0.22*(sin(t*2π/1.1)*0.5+0.5)`。低 alpha 不盖图标。
  与分段边框可叠加让用户对比；显隐要和新层一起 Show/Hide。

## §93 用镂空边框贴图做「整块渐变边框灯」（hcane 6.8.4）
- 分段小方块灯条（沿四边排 N 段各自 tint）必然「一格一格」。要连续渐变的一圈边框，正解是：
  **一张现成的镂空边框贴图整块染色**——官方格子边框 `Image("images/hud.xml","inv_slot.tex")`
  中间天然镂空，Additive + `SetTint(HueToRGB(hue), alpha)` 就是「一整块渐变裁掉中间 = 边框渐变」。
- 层级：官方新鲜度 `self.spoilage`（itemtile.lua:112）在 `self.image`（159）**之前** AddChild → 在图标下方。
  模仿就用 z-order 把发光层挪到 self.image 之下（§90 的 children 数组调整），别留在顶层压图标。
- alpha 呼吸用 `math.sin(hue)` 直接和色相同步即可，不必另设周期；`breathe=0.25+0.35*(sin(hue)*.5+.5)`。
- 常驻 VFX 粒子「少而大」：同时调 scale envelope 峰值（.5→.8）和 pps（20/82→8/34）；
  暗影版同理（.56→.9 / 2/5→1.5/3.5）。落柱爆发粒子是另一套（cane_pillar_*），别误改。

## §94 用官方潮湿度 UIAnim（wet_meter）做实心格子边框呼吸灯（hcane 6.8.5）
- 官方 itemtile.lua:121 的 `self.wetness` 是 UIAnim：`SetBank/SetBuild("wet_meter")`、`PlayAnimation("idle")`、
  `AnimateWhilePaused(false)`、`SetClickable(false)`，展示为格子一圈**实心纯色边框**（潮湿度）。
- 复用做炫彩呼吸灯：`local UIAnim=GLOBAL.require("widgets/uianim")` → AddChild(UIAnim()) →
  上面四行初始化 → z-order 垫在 self.image 下（同官方层级）。上色用
  `uianim:GetAnimState():SetAddColour(cr*b, cg*b, cb*b, 0)`（§7 UIAnim 的 AnimState 着色有效），
  `b=0.55+0.45*(sin(hue)*.5+.5)` 做明暗呼吸；停时 `SetAddColour(0,0,0,0)`。
- ⚠️ 比「Image + inv_slot.tex + Additive」更实心、不像半透明贴图； wet_meter 资源在 hud.lua:90
  已声明 Asset，客户端直接可用，无需自己加资源。

## §95 真正的跑马灯：格子外圈加密分段 + 光头拖尾（hcane 6.8.6）
- ⚠️ **整块 UIAnim / 整张边框贴图做不出跑马灯**：`wet_meter` UIAnim 的 `SetAddColour`、
  `inv_slot.tex` 的 `SetTint` 都是给**整圈上同一个颜色** → 只能做整圈纯色呼吸，
  没有「一道光沿边框流动」。要实现流动必须**分段**。
- 正解：沿格子四边排 N 段（每边 30、共 120 段，`seg_len+0.4` 留重叠 → 看不出接缝），
  半径取格子半宽之外（BORDER_HALF=36 > 32）让光在格子**外侧**。
  每 tick `light_head=(t/CYCLE)%1`，段相位 `phase=side/N+i/(4N)`，
  `d=min(|phase-head|, 1-|phase-head|)`（环形最短距），
  `brightness = d<TRAIL and 1-d/TRAIL or 0`，`SetTint(segHueRGB, 0.12+0.88*brightness)`。
  → 光头处亮、后方线性拖尾，色相按段位置取 → 一道彩虹光沿边框转圈。

## §96 实色渐变边框灯：普通混合+高 alpha+连续色相（hcane 6.8.7）
- 官方潮湿度「实色」原理：`wet_meter` 是**预烘焙实心边框贴图 + BLENDMODE.Normal 不透明**，
  整圈一色→看着实。用 `square.tex` + **Additive** + 低 alpha 拖尾（远处压到 0.12）→ 虚+分段。
- DST `Image` **不支持单图渐变 / UV 滚动**，要做「颜色沿边框渐变流动」只能加密分段模拟：
  相邻段色相差 = 2π/N（N=120 时 3°）→ 肉眼连续、首尾相接无缝；别让相邻段亮度差太大。
- 实色条带三要素：① `SetBlendMode(BLENDMODE.Normal)`；② alpha 恒高（`0.9+0.1*brightness`，
  别压暗远处）；③ 色相按周长 `hue+phase*2π` 连续分布。跑马灯流动靠「光头往白提亮」
  `tint=min(1, segRGB+0.28*brightness)` 而非靠拉大明暗对比。
- ⚠️ 横竖条平头在四角会留缺口：四角各补一块 `BORDER_THICK+overlap` 的同色方块（phase 取角位置）；
  段长 `seg_len+overlap`（overlap≈1.2）消段间缝。

## §97 BLENDMODE 正确常量表 + 欧皇模拟器「实色彩虹格子边框」参考（hcane 6.8.8）
- BLENDMODE（constants.lua:1510）：Disabled=0, AlphaBlended=1(默认/实色), Additive=2,
  Premultiplied=3, InverseAlpha=4, AlphaAdditive=5, VFXTest=6。**无 Normal**。
- 工坊 3273001012 欧皇模拟器 `main/client/luckySimulatorWeaponFrames.lua`（爆破弹/法杖特殊物品边框）：
  AddClassPostConstruct itemtile → 子 `Widget("...frame")`；特判 prefab；
  每边 4 段 square.tex（共 16 段），位置 ±30、段 15×2；**不设混合**（默认 AlphaBlended 实色）；
  alpha .95；色相 `phase + (i-1)*π/8` 连续分布；`frame:OnUpdate=self 更新 phase+dt*1.6` +
  `frame:StartUpdating()` 每帧驱动（独立子控件，不碰原版 charge/fuel 更新标志）。
  → 关键结论：实色/整块感来自「AlphaBlended + 高 alpha + 连续色相」，与段数无关。

## §98 边框跑马灯"格子感"元凶：段宽高比，不是段数（hcane 6.8.9）
- 想让边框像"一条连续带"而非"一格一格"，关键是**段做成细长条（宽高比 ~7:1）首尾相接**，
  不是把段数加密。近正方形段（如 3.6×4）即使 120 段也一眼看出是方块拼的；
  再加"光头提亮/亮度拖尾"造成相邻段亮度突变，格子感更重。
- 抄欧皇 3273001012 的成品参数：每边 4 段共 16 段、每段 15×2、位置 ±30、
  AlphaBlended + alpha 恒定 0.95、色相 `.65+.35*sin(hue+(i-1)*π/8)`（16 段 ×π/8 = 一圈）、
  `Widget:StartUpdating()` + OnUpdate(phase+=dt*1.6) 每帧驱动（比 DoPeriodicTask 平滑）。

## §99 整块渐变 UI 特效正解：移植预渲染动画（单机版 rainbow_tile → DST，hcane 6.8.10）
- ⚠️ 想要「一整块连续渐变的光带/边框」，**别再用分段拼接**（再密也是方块拼的）：
  正解是做一个**预渲染的循环动画**（zip 里画好渐变），用 UIAnim 播放。
- 实例：欧皇模拟器单机版 3.92 (`Downloads/3.92`) 的 `anim/rainbow_tile.zip`（699KB atlas），
  `scripts/modmain_iai.lua:257`：`AddClassPostConstruct("widgets/itemtile",...)` →
  `UIAnim()` → `SetBank/SetBuild("rainbow_tile")` → `PlayAnimation("idle", true)`（循环）→
  `SetDeltaTimeMultiplier(1.5)` → `SetClickable(false)`；按物品 tag 决定显隐。
- **单机版(DS) 动画可直接移植到联机版(DST)**：验证 build.bin 头 `BUILD\x06...`、anim.bin 头
  `ANIM\x04...` 与 DST 官方/工坊动画完全一致（BUILD v6 / ANIM v4）。
  步骤：复制 zip 到 mod 的 anim/ → `Assets` 加 `Asset("ANIM", "anim/xxx.zip")` → UIAnim 播放。
- 调试：真机不显示先查日志 "Couldn't find build"；确认 zip 内 build.bin 里的 rig 名 == SetBank/SetBuild 名、anim 名 == PlayAnimation 名。

## §100 KTEX 格式与官方 TextureConverter（hcane 6.8.12 修正）
- **KTEX spec 位域（u32 @ offset4）**：platform(bit0-3) / pixelFormat(bit4-8) /
  textureType(bit9-12) / mipmapCount(bit13-17) / flags(bit18-19) / fill(bit20-31)。
  pixelFormat：**0=DXT1, 1=DXT3, 2=DXT5, 4=RGBA(无损), 5=RGB**。
- **多 mip 头**：`KTEX` + spec + 每 mip 一条 10 字节 `w(u16) h(u16) 0(u16) size(u32)` + mip0 像素。
- **DST 支持 RGBA 动画 atlas**：工坊有 36 个 pf=4 先例（campfire_fire_colorable 等）。
- ⚠️ 6.8.11 的旧结论「UV 高 156→V 方向 2:1 拉伸」是**错的**：那是把 build.bin 的 V 误乘 1024 造成的。
  原 atlas 实际是 **1024x512**，V 必须乘 **512**，提取出的 UV 矩形正好是 78x78，无需任何拉伸。
- ⚠️ 旧结论「自写 KTEX 比官方工具必要」也不准确：TextureConverter.exe 在本机可用，只要用
  `--format argb --platform opengl --premultiply --mipmap`（别加 `--swizzle`），输出 spec `0xfffd6240`，
  与官方工具链一致；不要用之前崩过的 bc3+swizzle 组合。

## §101 闭合渐变环重做（hcane 6.8.13）
- 官方 TextureViewer 截图确认：目标是**闭合圆角矩形彩虹渐变环，中间掏空**，不是四角 L 形。
  用户原话：“用一个完整的渐变色然后中间掏空的方式弄”“直接复刻模拟器 mod 的效果”。
- 画法（CSS/canvas 思路）：78x78 显示坐标里，圆角矩形 SDF 中心 (39,39)、半宽 37、圆角 9；
  环 = `abs(roundedRectSDF) - 线宽/2`（线宽 4），抗锯齿 1px；色相按
  `atan2(y-cy,x-cx)/(2π) + 帧相位 + PHASE_OFFSET(0.875)` 取，得到完整连续渐变，
  第 0 帧左上红、上边橙黄、右上绿，贴近官方截图。
- **6.8.14/15 补「白色高光带」（动感来源）**：官方 TextureViewer 截图对比发现，纯彩虹环偏暗死板，
  官方原图在环上有**一段白色高光**随帧旋转。实现：色相参数 `u=(t+phase+PHASE_OFFSET)%1`，
  到固定 `WHITE_POS(0.37)` 的环形距离 `dw=min(|u-pos|, 1-|u-pos|)`，
  `dw<WHITE_WIDTH` 时 `k=(1-dw/W)^WHITE_POW` 把 RGB 向白色插值。
  高光在 u 空间固定、随 phase 转 → 屏幕上逐帧移动，产生流动动感。
  ⚠️ 6.8.14 用 `W=0.10, pow=1.5` + 柔和 `hue2rgb(0.65+0.35sin)` → 截图对比高光细窄偏粉、整体偏暗。
  **6.8.15 定稿**：`W=0.14, pow=0.6`（更宽更纯白）+ `hue2rgb` 改 `0.50+0.50sin`（满饱和）。
  官方采样：高光中心 (255,255,255)，非高光段 (255,89,132)/(189,255,148) 近满饱和。
- **6.8.16 白光独立于色相跑**：用户反馈白光锁死在固定色相区（因为中心 u 固定，
  只随底色一起转）。改为白光中心 `white_center=(WHITE_POS-(WHITE_SPEED-1)*phase)%1`，
  `WHITE_SPEED=3` → 屏幕位置 t=WHITE_POS-WHITE_SPEED*phase-offset 以 3 倍速转，
  快速掠过红橙黄绿青蓝紫不同色域；底色仍 60 帧一圈。想更慢/快只调 WHITE_SPEED。
- build.bin 顶点提取：顶点数据起点 `0x7DB`，每帧 24 顶点 × 24 字节；**只用前 23 个**
  （最后一个是打包残留）。顶点第 3/4 个 float 是 u/v，`u*=1024, v*=512`，得到 78x78 UV。
- 生成器：`行走手杖优化/tools/make_rainbow_border.py`，官方 TextureConverter 转 argb。
  产物 `tools/rainbow_out/rainbow_tile.zip` → 复制到 `anim/`，build/anim.bin 原样保留。
- 诊断：若实机闪烁/错位，先核对 atlas 第一 mip 是否 1024x512、UV 是否 78x78；
  1024x1024 + 156 高 UV 基本可断定是旧脚本。

## §102 离线无头专服（Windows 免 token）与隔离测试器（2026-12-08 实测）
- 启动（工作目录必须是游戏 `bin64`）：
  `dontstarve_dedicated_server_nullrenderer_x64.exe -offline -console -persistent_storage_root <ASCII目录> -conf_dir DME -cluster Cluster -shard Master -port 11018`
  从仓库根启动会 `Could not load lua file scripts/main.lua`。
- `-persistent_storage_root` 下会再套一层 `DoNotStarveTogether/`；cluster 配置放
  `<root>/DoNotStarveTogether/DME/Cluster/`。只写 `offline_mode=true` 仍 `E_INVALID_TOKEN`；
  必须 `-offline` + cluster.ini `lan_only_cluster=true` / `offline_cluster=true` / `shard_enabled=false`
  + server.ini `[ACCOUNT] dedicated_lan_server=true`。
- 参考实现：本仓库 `参考代码/dst_modtest.py`（来源 dst-mod-engineering，非商业许可）。
  它快照 mod 到游戏 `mods/` 的唯一名字副本、写隔离 cluster、跑 TEST 断言、结束清理；证据在 `--out/<run_id>/`。
- TEST 契约：`TEST.After(秒, fn)` 捕获回调错误；`TEST.Fail(reason)` 显式失败；
  所有断言结束后**只调一次** `TEST.Done(detail)`。只认本轮 run_id 的 READY/DONE，默认 grace=3s。
- 服务端 `components.container` **没有** `GetItems()`；`replica.container:GetItems()` 才有（本轮踩坑）。
- hslot 160 实测：`MAXITEMSLOTS=160` / `numslots=160` / `replica_numslots=160`；
  填满 160 格与 `GetItems()` 均约 0.000s；`container_classified._items` 池为 160，对照 backpack 8 → 20×。

## §103 大容器取物掉帧：简存四招 + hslot 5.9.1 增量改造
- **客机取物掉帧根因**（不是单一遍历）：一次 itemlose 触发全量链 ≈ 1600+ 次迭代 —— 指纹
  `ContainerFingerprint` 160 槽 × `StackOf()` 读 netvar + 统计 160 + `_SyncDisplayOrder` ~640
  + `RebuildViewSlots` 320 + data 构建 320 + 官方 `RefreshView` 全量 apply ~80 格（且 tile.item
  变就 `SetTile(ItemTile(item))` 新建 widget，最重）。
- **简存（3383078008）四招**（terminalwidget.lua / terminalscrolllist.lua，逐行实读）：
  ① `RefreshSingleItem(:476)` 事件带 slot → 只改 itempool 一项；
  ② `RefreshGridData(:568)` 同 prefab+skin 合并，`overridequantity` 记总数，遍历量 N→种类数；
  ③ `GridInvCtor(:698)` 构造时 `SetTile(ItemTile())` 建一次空 tile，`GridInvSetData(:727)` 只改
     `tile.fakeitem` 字段 + 条件 `Refresh`，从不 new（hslot 不能照抄：官方 ItemTile 传 nil 在
     itemtile.lua:94 崩，空格只能不设 tile）；
  ④ 自拷 TrueScrollList，`RefreshView(:421)` 加 `need_refresh = force or 起始行变 or items 表引用变`。
- **hslot 5.9.1 落地（A+B+C）**：A 指纹只拼 GUID 序列，去掉 160 次 netvar 读（堆叠数由
  ItemTile 自带 stacksizechange 刷，itemtile.lua:239/391，不需要全量）；B 单格增量
  `_IncrementalRemove(slot)`：镜像清格后原地改缓存 data 表对应位 item=nil，只刷那一个可见
  cell（`widgets_to_update[idx - displayed_start_index]`）+ 更新计数文本，跳过全量；
  C 门禁**不拷官方 677 行**（避免升级失配），包装实例 `RefreshView`、
  `need` 为真走 base，否则临时把 `update_fn` 换 noop 再调 base —— 滚动条 marker / 行内偏移
  照常更新，只省掉每帧 ~80 次 apply。
- ⚠️ **B 的硬边界**：只在 `filter=="ALL"` 走增量。筛选视图是压缩的（index≠slot，取物后物品前移
  补位），增量无法维护压缩顺序 → 必须回退全量。增量命中时同步 `_last_fp`，否则下次事件被门禁
  误判"没变"跳过。留洞语义：只清 item 不动 `_view_slots`（冻结布局，后面物品不前挤）。
- ⚠️ `SetItemsData` 每次传新 data 表 → items 引用变 → C 门禁 need=true 放行，符合预期；
  取物走 B 原地改表、引用不变 → 门禁挡住无谓 apply。两者靠"表引用是否变化"协同。
- 诊断：临时 `[hslot][perf]` log（C 每 200 次跳过 / B 增量命中 / B 全量兜底），实测确认后
  `grep "[hslot][perf]"` 逐条删除并移除 `PERF_DIAG` 块。

## §104 容器内物品的世界展示：OverrideSymbol 贴图 vs 克隆实体（2026-12-13 工坊源码实证）
- **棱镜** `[DST] 棱镜`(1392778117) `chest_whitewood_big`：箱子动画自带 `slot1..slot8` /
  `slotbg1..slotbg8` symbol，`shownum_l=8`（大柜）/3（小台）。服务端 `itemget`/`itemlose`
  → `SetSlotImg(inst, data.slot)`，只处理 `slot <= shownum_l`。
  `SetSlotImg` 从 `container.slots[slot]` 取图标：`item.drawimageoverride` →
  `components.inventoryitem.imagename` → `prefab`；atlas 取 `inventoryitem.atlasname`，
  **mod 物品必须 `resolvefilepath_soft(atlas)`**，内置物品走 `INVLIST`/`INVBUILDS` build override，
  兜底 `GetInventoryItemAtlas(image..".tex")`；`inv_image_bg` 可覆盖 `slotbg`，空槽 `ClearOverrideSymbol`。
  换皮肤 `pas.InitShowSlot_chest` 只补绘新增槽。源码 `scripts/prefabs/constructs_legion.lua:1577-1628, 1800-1875`、
  `scripts/tools_sk_legion.lua:598-605`。
- **景熹家居** `jx_bookcase`(3597024951)：6 格 cooker 容器（`acceptsstacks=false`，只收 `preparedfood`）。
  预生成 6 个 `jx_decor_bookcase` 代理实体：`SetParent(inst.entity)` +
  `Follower:FollowSymbol(inst.GUID, "swap_img"..i)` + `SetFinalOffset(1)`，`persists=false`。
  `itemget` → `AddDecor`：`SpawnPrefab(data.item.prefab)` 克隆，`SetScale(.5)`、`SetFinalOffset(1)`、
  `SetParent(decor.entity)`，加 `FX/NOCLICK/INLIMBO/outofreach`，`perishable:StopPerishing()` + `sg:Stop()`；
  `itemlose` 只删克隆、真品留容器。源码 `scripts/prefabs/jx_bookcase.lua:18-56, 149-216`、
  `scripts/jxmain/jx_containers.lua:1053-1079`。
- **读档自动重绘**：官方 `Container:OnLoad`(:996-1005) 对每格 `GiveItem` → 推 `itemget{slot,item}`
  （`GiveItem` :538/:547），两方案都不需要在 `OnLoad` 手动重建展示。
- **取舍**：OverrideSymbol 零额外实体、只显示库存图标（不显示堆叠数，受 symbol 数量限制）；
  克隆实体显示真实模型/动画，但每格 2 实体、必须清标签防拾取/腐败/AI，且只复制 prefab、
  不复制腐烂阶段/皮肤等状态。两者都受 #54「已有物品叠加数变化不推 itemget」限制。
- **任意物品 3D 展示的通用去副作用层**（官方源码实证）：`SpawnPrefab(item.prefab)` 后依次做
  `Physics:ClearCollisionMask()`（官方 volume/fx 用法）；`persists=false` + `FX/NOCLICK/INLIMBO/outofreach`；
  `inventoryitem.canbepickedup=false` + `islockedinslot=true`（防第三方扫描掉出真物，参考工坊 mk_clone）；
  `perishable:StopPerishing()`；`sg:Stop()`；`brain:Stop()`（brain.lua:239）；
  `locomotor:StopMoving()`；`CancelAllPendingTasks()`（entityscript.lua:1494，清 prefab 自带周期任务）；
  按需 `RemoveComponent("container"/"burnable"/"propagator"/"hauntable"/"workable"/"cookable"/"fuel"/"trap"/"light")`。
  外观同步用 `copy.AnimState:SetBuild(item.AnimState:GetBuild())`（`GetBuild()` 官方大量使用，含皮肤/熟食/腐烂 build）。
  ⚠️ 克隆体不复制堆叠数；`itemget` 只在新格放入时推（#54），换皮/改数量需自己刷 build。

## §105 活鱼展示：库存鱼 vs 活体鱼是两个 prefab（2026-12-13 官方源码实证）
- 官方 `prefabs/oceanfish.lua:597-598`：活体 `oceanfish_small_1` 与库存 `oceanfish_small_1_inv`
  **是两个不同 prefab**。容器里 `item.prefab` 以 `_inv` 结尾；要做"会游的鱼"必须
  `SpawnPrefab(item.prefab:gsub("_inv$", ""))` 生成活体，否则只能得到 `flop_pst` 静态库存鱼。
  `pondfish`/`eel` 只有库存版（`prefabs/pondfish.lua:195`），没有活体游动 prefab，只能静态展示。
- 活体鱼自带 `brain`（`brains/oceanfishbrain.lua`）：`Wander(self, WanderTarget, getWanderDist(inst), ...)`
  默认离 home **16** 单位；`getWanderData` 读 `inst.fish_def.wander_seek_dist`，
  `getWanderDist` 读 `inst.fish_def.herdless_wander_dist`（都可在 brain 启动前改小）；
  `OnInitializationComplete` 用 `knownlocations:RememberLocation("home", inst:GetPosition(), true)`。
  `Wander:Visit` 用 `locomotor:GoToPoint`（`behaviours/wander.lua:43-194`），依赖地图寻路/水域，
  陆地上不可控 → **展示柜建议停 brain、保留 SG 的 `idle_loop`，自己用周期任务改 Transform 限界移动**。
- 活体鱼 `AnimState:SetSortOrder(ANIM_SORT_ORDER_BELOW_GROUND.UNDERWATER)` +
  `SetLayer(LAYER_WIP_BELOW_OCEAN)`（`oceanfish.lua:328-329`），陆地展示必须复位
  `SetSortOrder(0)` + `SetLayer(LAYER_WORLD)`（官方 `boatleak.lua:161-163` 同款），否则被地面遮住。
- 活体鱼还需剥掉 `oceanfishable`（防鱼钩）、`timer`、`herdmember`、`knownlocations`、`eater`、
  `weighable` 等；**不能调 `sg:Stop()`**，否则没有 `idle_loop` 游动动画。
- 父实体坐标是局部坐标：`SetParent` 后 `Transform:SetPosition(x,0,z)` 是相对父体
  （官方 `abigailforcefield.lua:13-14` 实证），所以限界框可直接写成相对展示台的局部范围。

## §106 水族箱式游动展示：通用 FX + AddOverrideBuild + FollowSymbol（工坊 3592711432 源码实证）
- 该 mod 源码混淆：`scripts/bigxian/bigxian_1.lua` 是 `DW_000xxx` 字符串字典，
  `prefabs/bigxian_aquarium.lua` 里所有 `bigxian["DW_000"..(a+b)]` 都要查表替换才能读。
- **核心不是 SpawnPrefab 活鱼**，而是自建极简 FX：`bigxian_aquarium_fx` 只有
  Transform/Network/Follower/AnimState，bank/build=`bigxian_aquarium`，播 `fish_idle` /
  `fish_idlel`，`FX/NOCLICK/NOBLOCK`、`persists=false`（源码 :270-290）。彻底绕开活鱼的
  brain/物理/水下层级/鱼钩坑，比 §105 的"停 brain 留 SG"更干净。
- 喂鱼走 `trophyscale` 的 `Compare` 回调（:149-165）：记下
  `{prefab, build=item.AnimState:GetBuild(), guid, weight, owner...}`，**真物品 Remove()**，
  再 `SpawnPrefab("bigxian_aquarium_fx")`；首次 `move`（:254-261）做
  `fx.AnimState:AddOverrideBuild(data.build)` + `SetParent(owner.entity)`，
  然后 `fx.Follower:FollowSymbol(owner.GUID, "glass", x, y, 0, true, nil, 4)`。
  动画包实证：`anim/bigxian_aquarium.zip` 的 build.bin 含 `fish_body/fish_eye/fish_fin/
  fish_head/fish_mouth/fish_tail/glass`，anim.bin 含 `fish_idle/fish_idlel` —— 鱼 build 提供
  同名 symbol，所以 override 后就是"鱼在游"。
- 限界游动：随机目标 `x=math.random(-345,345)`、`y=math.random(100,560)`（**动画单位，
  1=1/100 世界单位**，即约 ±3.45 / 1~5.6 世界单位），10 秒换一次目标（:112, :115-118）；
  0.1 秒周期任务（:93-109）按 `speed=random(20,50)*0.1` 线性插值 x/y 并实时
  `FollowSymbol(...,"glass",x,y,...)`；方向靠播 `fish_idle` 或 `fish_idlel` 切换；
  全部鱼到位后自动 `Cancel()` 游动任务省 CPU。`idx=4` 是同名 `glass` symbol 的第 4 个索引。
- 存档只存 `bigxian_item_datas`，`OnLoad` 重建 FX；拆水箱走 `SpawnItemFromData + Launch2`
  把真鱼丢回地面；只保留最后 50 条（:73 `max(#datas-50+1,1)`）。
- **可复用结论**：想要"任意物品的动画展示"，优先做"自建带符号动画 + `AddOverrideBuild(物品build)`"
  的 FX，而不是克隆 prefab；前提是物品 build 里有与动画符号同名的 symbol。鱼的 build 天然有
  `fish_*` 符号，普通物品没有 → 静态展示可退化为棱镜式 `OverrideSymbol` 库存图标。
- **"无限格子保鲜"真相**（同 mod :149-174, :238, :121-138）：鱼缸**没有 container 组件**，
  自维护普通 Lua 数组 `components.trophyscale.bigxian_item_datas`，`OnSave/OnLoad` 存整表；
  展示窗口只取最后 50 条（`QG00QGO = max(#datas-50+1,1)`），更早的只存不显示 → 存储无上限。
  喂入时真物品 `Remove()`，只留 `{prefab, build, guid, weight, owner...}` 纯数据快照，
  没有 perishable 实体在世界上 → 不会腐烂；取回走 `SpawnItemFromData`，官方只恢复
  `weighable`（`components/trophyscale.lua:96-113`），**perishable 是新 prefab 满新鲜重开**
  （`oceanfish.lua:490-492`）→ 实际是"返鲜"而非原样保留。
- **锤子行为**：挂在 `workable.workmultiplierfn`（官方 `components/workable.lua:132-133`
  `numworks = numworks * fn(inst, worker, numworks)`）。有鱼时每次 `table.remove` 最后一条、
  删对应 FX、`SpawnItemFromData` + `Launch2` 丢回地面，然后 **`return 0`** → numworks=0，
  缸不掉血；无鱼时若戴帽/有装饰先 `UnequipHat`/`DropAllDecor`，之后 **`return 1`** →
  `workleft=9` 一锤打碎。鱼全吐完时 Cancel `_task` 与 `_swimtask`。

## §107 发光活物圈养：真实 prefab + 限界 Brain vs 鱼缸 FX（2026-12-13 实证）
- 建家党狂喜(2928810007) 的 `zxlightcrab` 走**真实生物**路线：`zxfarm:AddAnimal`
  （`components/zxfarm.lua:132-152`）`SpawnPrefab(animal)` + `zxbindable:Bind(bindId)` +
  `zxanimal:SetFarmPosition(x,y,z)`；`brains/zxanimalbrain.lua` 只挂一个 `LimitWander`
  节点，home 取 `ZxGetFarmHost(inst):GetPosition()`。
  `behaviours/zxwander.lua:46-56` 在 home 周围取随机 `dx,dz ∈ [min,max]`（带随机正负），
  用 `locomotor:GoToPoint(point)` 移动；`lightcrab` 的范围随 `zxupgradable:GetLv()` 放大
  （`max=3.5+lv, min=1+lv`），其他动物乘 `ZXTUNING.FARM_AREA`。删 host 时 `zxbindable`
  会一并移除绑定动物。这就是"指定范围圈养"的成熟实现。
- **发光是实体自带的 `Light`**：官方 `prefabs/lightflier.lua:416,432-436`
  （半径1.8/强度.5/衰减.7/色237,237,209）、`prefabs/lightcrab.lua:36,52-56`
  （半径1/强度.75/衰减.5/色125,125,125）、`prefabs/lightbulb.lua:19,31-35`
  （半径.5/强度.5/衰减.7/色237,237,209）。真实生物 prefab 保留 Light 即天然发光；
  ⚠️ `lightbulb.lua:10-12,76-77` 的 `OnPutInInventory` 会 `Light:Enable(false)`，
  所以从"已放进容器"的物品读 `Light:IsEnabled()` 会得到 false，别据此判定它不发光。
- **鱼缸 FX 覆写对光虫/光蟹不直接生效**：官方 anim 包 `lightcrab` 的 build 符号是
  `body/shell/eye`，`lightflier` 是 `body_full/leye/lightbulb`，与鱼缸动画的 `fish_body...`
  不同名 → `AddOverrideBuild` 找不到对应 symbol。`AddOverrideBuild` 前提是
  **物品 build 与展示动画 symbol 同名**（鱼恰好满足）。要套鱼缸方案必须自制带这些符号的动画。
- **选型**：要保留原生发光+原生走动动画 → 用 zxhouse 式真实生物 + 自定义限界 Brain；
  鱼缸 FX 式适合鱼/静态物品且可完全控制范围，但发光要自己给 FX `entity:AddLight()`
  并从预设表抄参数（半径/强度/衰减/颜色），光会跟随挂点移动。

## §105 简存「高性能模式」是假开关 + 客机掉帧架构定位（2026-12-13）
- ⚠️ **别被 modinfo 宣传误导**：简易存储 3383078008 的 `performance`（高性能模式，默认启用，
  "100+ 容器不卡"）是**纯展示配置项**——两版源码（workshop 26.02.11 / DST-learn 旧版）全局
  grep `performance` 只在 modinfo.lua 出现；modmain.lua 只读 `wirelessterminal`/`linkradius`/
  `tech2`，**从不 `GetModConfigData("performance")`**。没有代码分支，关不掉也调不了。所谓
  "高性能"是假容器架构本身的属性，不是某个可抄的开关。
- **客机取物掉帧定位法**：先看 `[hslot][perf]` 类诊断——若增量命中率 100%（本例 1778 次增量 /
  0 次全量）且 UI 构造 0ms，则 UI 层已到极限，瓶颈在引擎 netvar 层，继续压 UI 是无效劳动。
  与历史对照实验互证：蓝眼退回官方原生 160 格（不换皮）客机一样卡 → 卡顿与显示层无关。
- **hslot 池膨胀铁律复述**：`hslot_container.lua` 全局抬 `containers.MAXITEMSLOTS=160`，
  官方 `container_classified.lua:1057` 在 SetPristine 前按该常量给**每个** classified 建池
  （官方默认 20 → ×8）。全服所有带 container 的实体都受影响，这是客机复制结构膨胀的根。
- **"只给大容器扩池"走不通**：`SpawnPrefab("container_classified")` 是固定名
  （`container_replica.lua:23`），构造时 parent 还没 attach（:24 才 SetParent），拿不到容器类型；
  两端 netvar 编号须严格一致，无法按容器类型动态定池大小。唯一动态法 = 复制整个 classified
  prefab（≈1100 行）改写，升级必失配，成本接近假容器重写。
- **取舍结论**：假容器（简存式）能把池压回 20、减轻但**不能根治**（用户实测简存也掉帧，只是更轻），
  代价是 13+ RPC、制作识别 hook（`hook.lua:342-460`）、皮肤/耐久/湿度手工镜像
  （`fakeitem.lua:13-74`，游戏新增字段会漏）、单包大小上限（解析失败弹窗 `ui.lua:198-229`）。
  在 UI 已到位的前提下，优先选"保留真容器 + 最小减负"，不要为不确定的收益重写整个视图层。

## §107 雕塑台式「按需复制蓝图」：craftingstation + nounlock 配方（2026-12-13 无头实测 PASS）
**需求形态**（区别于 jx_typewriter 开箱按钮）：手持蓝图交给工作站 → 制作栏只出现这一张的复制配方
→ 点一下消耗材料做一张。解决旧版「擦除→UnlockRecipe(nounlock=false)→全服制作栏堆几百个配方」。
- **核心机制**（官方 `builder.lua:277-296`）：靠近 prototyper 时，只把 `recipe.nounlock==true`
  且被该 prototyper 的 `craftingstation:LearnItem(item,recipe)` 认领的配方加进 `self.station_recipes`
  （注释原文 "only nounlock recipes can be unlocked via crafting station"）。所以复制配方必须
  `nounlock=true` + `actionstr="CARTOGRAPHY"` + 靠 LearnItem 认领 → 每张桌只显示自己放入的蓝图，
  离开桌子就消失，不堆制作栏。可制作判定见 `builder.lua:674`/`:980`（KnowsRecipe 放行）。
- **蓝图复制保真**：产品用通用 `blueprint`，`builditem` 事件里灌 `data={recipetouse=recipe,
  is_rare=(recipe.level 有 >=10)}`，调 `newbp.OnLoad(newbp,data)`（`blueprint.lua:11-27` 读这俩字段，
  设 teacher/名字/稀有 bank）。不要在放入时动态注册配方——见下方坑。
- **trader 收蓝图**：`AddPrefabPostInit` 加 `craftingstation`+`trader`（`acceptnontradable=true`），
  两端加 `trader`/`alltrader` tag（客户端 GIVE 才显示）；`SetAbleToAcceptTest(inst,item,giver,count)`、
  `onaccept(inst,giver,item)`（源码 `trader.lua:104/129` 确认签名）；onaccept 里
  `cs:LearnItem(tpl_prefab, rname)` + `giver.components.builder:EvaluateTechTrees()`（方法存在，builder.lua:235）。
- **砸桌/烧毁掉模板**：hook `workable.onfinish`（字段名确认，workable.lua:30/177）先掉后清，
  `ListenForEvent("onburnt")` 同样处理；`cs:GetItems()`（craftingstation.lua:24，服务端有！区别 §102
  的 container 没有 GetItems）逐个 `SpawnLootPrefab` 后 `ForgetAllItems`。
  ⚠️ 模板 prefab 用 `xxx_blueprint`（自带 recipetouse，掉出保真）；通用 `blueprint` 掉出会随机。
- **⚠️ 坑1（无头实测）**：配方注册**不能**放在 `AddGamePostInit` 里——专服/WORLDGEN 的 env 与最终 sim
  不一致，注册进的 AllRecipes 在 sim 测试里读不到（candidate 能匹配 343 个但最终 AllRecipes dupcount=0）。
  改在 modmain **顶层**（加载期）注册才进最终 AllRecipes。
- **⚠️ 坑2（无头实测）**：顶层注册时**别判断 `Prefabs["xxx_blueprint"]`**——专属蓝图 prefab 由
  blueprint.lua 在 prefab 加载阶段（更晚）动态生成，顶层时机还没注册→候选恒为 0。产品用通用
  blueprint + builditem 灌数据，本就不依赖专属 prefab，改用「`recipe.level` 有 >0」判断普通配方即可
  （顶层实测注册 343 个）。
- **验证**：`参考代码/dst_modtest.py --dst <game> <mod> --script <lua>`，TEST 契约见 §102；
  本例 16 条断言全 PASS（配方 nounlock/product/cost、desk 组件、trader 认领、OnLoad 保真、砸桌掉出），
  日志无 LUA ERROR、Version 与磁盘一致。GIVE 交互/客户端 UI 属客户端级，无头不覆盖。

## §108 官方活鱼：游动 / 扑腾 / 发光（oceanfish 源码实证）
- 活体 `oceanfish_small_8` 自带 SG `SGoceanfish`：`idle` 状态播 `idle_loop`（循环游动）；
  `PushEvent("dobreach")` → `breach` 状态（`SGoceanfish.lua:15-19,263-306`），播
  `breach_pre` + `breach`、生成 `fish_def.breach_fx` 水花、`Physics:SetMotorVelOverride(1.5,0,0)`，
  动画播完清 motor 回 idle —— 这就是官方"扑腾/跃出水面"。
- 库存 `*_inv` 的扑腾是 `Flop()`：`flop_pre` → `flop_loop`×1~4 → `flop_pst`，
  并在特定帧播 `dontstarve/common/fishingpole_fishland`（`oceanfish.lua:23-48`）。
- 发光来自 `fish_def.light`：`oceanfish_small_8` 在 `oceanfishdef.lua:552` 定义
  `r=0.6, i=0.5, f=1, c={235/255,165/255,12/255}`。⚠️ 活体出生时
  `Light:Enable(false)`（`oceanfish.lua:283-290`），只有被抛射出水才 Enable(true)
  （`oceanfish.lua:120-133`）→ **展示用活体必须手动 `Light:Enable(true)`**；
  库存 `*_inv` 建了 Light 但不显式 Enable（默认开启）。
- 圈养选型：要"官方游动 + 官方扑腾 + 发光"就用**真实活体 + 限界 Brain**（§107 套路），
  保留 SG/Light/Physics/locomotor、只换 brain，周期 `PushEvent("dobreach")`；
  复位 `SetLayer(LAYER_WORLD)` + `SetSortOrder(0)` 防被地面遮挡。鱼缸 FX 式（§106）
  范围最可控，但扑腾动画要自建、发光要自己 AddLight。

## §109 水下鱼剪影的根源与陆地水池方案（2026-12-13 官方源码实证）
- 剪影不是贴图问题，是**渲染层级**：官方活体鱼默认
  `AnimState:SetSortOrder(ANIM_SORT_ORDER_BELOW_GROUND.UNDERWATER)` +
  `SetLayer(LAYER_WIP_BELOW_OCEAN)`（`oceanfish.lua:328-329`）；
  `LAYER_WIP_BELOW_OCEAN=2`、`LAYER_WORLD=6`（`constants.lua:60-68`），
  水面覆盖层夹在中间 → 鱼被水色/暗化遮成剪影。
- 官方自己在跃出水面时切实体：`SGoceanfish.lua:50-66` 的 `SetBreaching(inst, true)` 做
  `Transform:SetTwoFaced()` + `SetSortOrder(0)` + `SetLayer(LAYER_WORLD)` + `Light:Enable(true)`；
  落回水里再切回 sixfaced/UNDERWATER/BELOW_OCEAN/Light off。
  ⚠️ **`dobreach` 的 `breach` 状态会自己调用 `SetBreaching(true)`→`false`**，
  所以展示池里如果希望鱼一直实体，必须在 `breach` 结束后再强制切回
  `LAYER_WORLD` + 开灯（可用 `PushEvent("dobreach")` 包一层 `DoTaskInTime` 复位）。
- **陆地水池做法**：池子放在非 ocean 地形，鱼照样 `SpawnPrefab(活体)`，
  强制 `SetTwoFaced()` + `SetSortOrder(0)` + `SetLayer(LAYER_WORLD)` + `Light:Enable(true)`；
  因为地形没有 ocean overlay，鱼就是实心彩色。前方玻璃/池沿若要挡住鱼，
  给池沿更高 sort order 或让鱼 `FollowSymbol` 到池体符号（同 §106 鱼缸思路）。
- 活鱼 `locomotor.pathcaps = {allowocean=true, ignoreLand=true}`（`oceanfish.lua:345`），
  陆地上官方寻路不适用；水池展示建议用脚本限界插值（§106）或自写 `LimitWander`
  且不要依赖 `FindSwimmableOffset`，别直接套官方 oceanfishbrain。

## §110 官方池子与陆地圈养清单（2026-12-13 源码实证）
- **官方池子都没有展示格**：`grotto_pool_big`（`prefabs/grotto_pool_big.lua`）只有
  `watersource` + 子物体（瀑布/月岩） + 注册水声；`hermithotspring` 有 `bathingpool`/
  `bathbombable`/`watersource`/`heater`；`hotspring` 同样 `bathingpool`+`watersource`
  （`prefabs/hotspring.lua:373-396`）。都不是 container，要展示必须自己加容器 +
  展示实体管理。玻璃池体是 `moonglasspool_tile`，`LAYER_BACKGROUND` + sort order 3。
- ⚠️ **活海鱼睡觉会消失**：`oceanfish.lua:181-189` 的 `HandleEntitySleep` 在没有
  `homeseeker.home` 时直接 `inst:Remove()`；`OnEntitySleep` 延迟 0.1s 调用它。
  陆地水池展示必须 `inst.entity:SetCanSleep(false)`（官方 `prefabutil.lua:9` 等大量用法），
  否则玩家走远后鱼被删。
- **pondeel 只有库存版**：`pondfish.lua:191-196` 的 `pondeel` 走 `commonfn`，
  只有 `flop_task`（:153）定时扑腾，没有活体游动 prefab → 水池里只能静态/扑腾展示。
- **wobster 两种变体**：`wobster_sheller` 是水里版（默认 UNDERWATER 层 + `brain_water`
  + `pathcaps ignoreLand`，`wobster.lua:97-98,185-186,204,215-216`）；
  `wobster_sheller_land` 是陆地版（sort 0 + `LAYER_WORLD` + `SGwobsterland` +
  `brain_land`，`wobster.lua:119-120,406-407`）→ **陆地水池优先用 land 版**，无剪影问题。
- 小动物（lightcrab/lightflier）沿用 §107 真实生物 + `LimitWander`；同样建议
  `SetCanSleep(false)` 防展示体被休眠逻辑处理。
- 补充：`wobster_moonglass` 同样有 land 版 `wobster_moonglass_land`
  （`wobster.lua:428,535-537`），陆地水池用它；`pondfish`/`pondeel` 是纯库存淡水鱼
  （`pondfish.lua:174-196`），只有 `flop_task` 扑腾、没有活体游动 prefab → 池里只能
  静态/扑腾展示，但它们不设 UNDERWATER 层，所以没有 ocean overlay 剪影问题。

## §111 展示生物防捕捉 / 动画保留（2026-12-13 官方源码实证）
- 捕虫网 `ACTIONS.NET` 的目标筛选（`playercontroller.lua:2083,2152-2162`）：
  `FindEntity(inst, 5, ValidateBugNet, {"_health","net_workable"}, TARGET_EXCLUDE_TAGS)`，
  其中 `TARGET_EXCLUDE_TAGS = {"FX","NOCLICK","DECOR","INLIMBO","stealth"}`。
  → 展示体加 **`FX/NOCLICK/INLIMBO`** 任一即可让捕虫网搜不到；也可拆 `workable`
  组件或把 work action 改掉，去掉 `net_workable` 标签。
- 陷阱 `components/trap.lua:184-206`：`CanTargetBeTrapped` 要求
  `inventoryitem.trappable` 或 `lootdropper.trappable`；搜索排除
  `TRAP_NO_TAGS = {"INLIMBO","untrappable"}` → **INLIMBO 或 `untrappable` 标签**挡住陷阱。
- 玩家拾取/敲击同样用 `TARGET_EXCLUDE_TAGS`（`playercontroller.lua:2083-2091`），
  所以 FX/NOCLICK/INLIMBO 一并防止活捉、拆除、敲击。
- **动画保留**：展示用真实生物只要**不调 `sg:Stop()`**、不拆 `animstate`，
  原 SG 的 `idle`/`walk`/`eat`/`stunned` 等动画全部照常播（`SGlightcrab.lua:38-175`）；
  换 `LimitWander` Brain 只改移动决策，不改动画。`Transform:SetTwoFaced()` 是给海鱼
  强制实体层时用的（官方 breach 同款）；光蟹/光虫**保持原 facing**，别乱改。

## §112 官方 trophyscale_fish 展示原理（2026-12-13 源码实证）
- **不生成鱼实体**：和 §106 鱼缸同源技巧——`inst.AnimState:AddOverrideBuild(data_new.build)`
  + 自身动画 `fish_idle`（`trophyscale_fish.lua:127-156`）。鱼 build 的 `fish_*` 符号对上
  `scale_o_matic` 动画，所以秤上就是那条鱼的模型；播 `placefish`/`replacefish` 过渡后
  `PushAnimation("fish_idle", true)` 循环。换鱼时 `ClearOverrideBuild(旧build)` 再 Add 新的。
- **单槽 trophy**：`trophyscale` 组件只有 `item_data` 一个（`components/trophyscale.lua`），
  `Compare` 只允许**更重**的鱼替换旧的（:57-90）；旧鱼经 `DropItem` + `Launch2` 丢回地面。
  鱼缸 mod 是把它改成数组才做到无限格。
- **官方保留新鲜度**：`comparepostfn`（`trophyscale_fish.lua:172-176`）把
  `perishable:GetPercent()` 存进 `item_data.perish_percent`；`onspawnitemfromdata`（:87-93）
  取回时 `SetPercent(存的值)`。鱼缸 mod 没抄这两条，所以是"返鲜"。
- 其他：`SetDigits` 用 `OverrideSymbol("column"..i, "scale_o_matic", "number"..digit..色)`（:72-85）；
  `accepts_items=false` 在称重动画期间挡住连续投喂；`SetItemCanBeTaken(false)` 禁普通取物；
  拆/烧/砸都 `SpawnItemFromData`+`Launch2` 返还。`onload`（:268-288）重新
  `fish_idle`+`AddOverrideBuild`+`SetDigits`，不需要额外同步 netvar。

## §106 大容器取物：拦官方 ContainerWidget 回调的正确姿势 + 600格MOD分页优化（2026-12-13）
- **漏网点**：hslot 大容器换皮后只 hook 了 `ContainerWidget:Refresh`，但官方 `OnItemGet/OnItemLose`
  （containerwidget.lua:252/287）仍在取物时跑 `ItemTile(item)` 新建 + 飞入动画 + `RefreshButton`；
  `HideContents` 只藏可见性、不摘事件回调。取物那一帧两套回调并行跑，是 A+B+C 之外的残留开销。
- **正确拦法**（hslot 6.0.1 P0）：在 `AddClassPostConstruct("widgets/containerwidget")` 里替换方法即可：
  ```lua
  local old_OnItemGet = self.OnItemGet
  self.OnItemGet = function(w, data, ...)
      if w.container ~= nil and VAULT_THEMES[w.container.prefab] ~= nil then return end
      return old_OnItemGet(w, data, ...)
  end
  -- OnItemLose 同构
  ```
  ⚠️ 官方事件注册的是 `function(inst,data) self:OnItemGet(data) end`（:122-126），闭包调 self 方法 →
  替换方法生效，不用动 ListenForEvent。判据用 container.prefab（与 Refresh hook 一致）。
  ⚠️ 整理走服务端 `DoWidgetButtonAction`，不依赖这两个客户端回调，拦掉不影响整理/存档/6色增强。
- **600 格 MOD 3817537568（Phantom Paged Storage Chest）实现真相**：
  - 也抬池：`scripts/prefabs/fusion_box.lua:167` `MAXITEMSLOTS = max(..., 600)`，没绕开 netvar 膨胀；
    "600 格"不是黑科技。
  - 600 = 5 页 ×120（`box_pages.lua` `PAGE_SLOT_COUNT=120`，`PageBounds`/`PageOfSlot` 映射，
    `page_count` 配 1/3/4/5 页）。
  - 四招：①分页只刷当前页；②`class.OnItemGet`(:2028) 跨页 slot 直接 return；③`FbRefreshPageSlice`(:1856)
    游标分片，每 `FB_PAGE_SLICE_GAP=0.1s` 刷 `FB_PAGE_SLICE=16` 格；④切页 `need_new>30` 才批量建 tile。
  - 它 hook 了 OnItemGet 但**没** hook OnItemLose。
  - 对 ScrollingGrid 架构：①②我们已等价具备（只刷可见格 / cell_visible 短路）；③分片需在引擎
    `RefreshView` 内插游标，不复刻 677 行做不到，且取物已单格增量（只刷 1 格）→ 分片对取物无益，
    仅为首开/切筛选服务，收益边界有限，不要为此引入高风险复刻。


## §113 展示实体停 Brain 必须用 SetBrain(nil)（无头实测 2026-12-13）
- `Brain:Stop()`（`brain.lua:239`）只是 `inst:StopBrain(reason)`；实体后续唤醒时
  `mainfunctions.lua:739` → `entityscript.lua:1168 _EnableBrain_Internal()` 会重新
  `_Start_Internal()` brain，`stopped=true` 也拦不住。
- 若同时拆掉 brain 依赖的组件（如活海鱼的 `knownlocations`），重启的 `oceanfishbrain`
  在 `OnStart` 读 `inst.components.knownlocations:GetLocation` 直接刷 LUA ERROR。
- 展示克隆体彻底停 AI 用 `inst:SetBrain(nil)`（`entityscript.lua:1129`，同时清 brainfn/brain），
  不要只 `brain:Stop()`。无头实测：改前 RESULT: FAIL，改后 16 条断言全 PASS。
- 配套：活海鱼展示还要 `entity:SetCanSleep(false)`（否则 `HandleEntitySleep` 无 home 直接 Remove）、
  `LAYER_WORLD` + `SetSortOrder(0)` 去剪影、`FX/NOCLICK/INLIMBO` 防捕虫网/陷阱。


## §114 modmain 里 MakePlacer 需要先 require prefabutil（无头实测 2026-12-13）
- 现象：modmain 直接 `MakePlacer(...)` 报 `attempt to call global 'MakePlacer' (a nil value)`，
  mod 加载失败；即使文件开头有 `setmetatable(env,{__index=GLOBAL})` 也一样。
- 根因：`MakePlacer` 定义在 `prefabutil.lua:1`，modmain 执行时该脚本尚未进入全局环境。
- 正解：调用前 `GLOBAL.require("prefabutil")`，再 `MakePlacer(name, bank, build, anim)`。
- 配套：给官方成品 prefab 加可建配方时，若官方只有 `TECH.LOST/nounlock` 的工地版
  （如 `hermithotspring_constr`），可以直接 `AddRecipe2("hermithotspring", ...)` 绕过工地，
  用 mod icon 当 atlas/image，placer 指向自建 `hh_pond_placer`。


## §115 复用官方容器 widget 并替换 itemtestfn（无头实测 2026-12-13）
- 官方 `itemtestfn` 签名是 `(container, item, slot)`（`containers.lua:1309` 的 fish_box），
  不是 `(item)`。把只收 item 的谓词直接赋给 `container.itemtestfn` 会在 GiveItem 时
  `attempt to call method 'IsValid' (a nil value)`（container 组件没有 IsValid）。
  正解包一层：`local function fn(container, item, slot) return CanStore(item) end`。
- `Container:WidgetSetup` 会把 itemtestfn 设为 readonly（`components/container.lua:73-96`），
  WidgetSetup 之后不能改。复用官方 UI 要做浅拷贝再传 data：
  `local d={}; for k,v in pairs(containers.params.fish_box) do d[k]=v end; d.itemtestfn=fn;
   inst.components.container:WidgetSetup("fish_box", d)`。
- `grotto_pool_big` 的池底可单独复用：`Asset("ANIM","anim/moonglasspool_tile.zip")`
  + `SetBank/SetBuild("moonglasspool_tile")` + `PlayAnimation("idle",true)` +
  `SetOrientation(ANIM_ORIENTATION.OnGround)` + `LAYER_BACKGROUND` + sort 3，
  不带 `grotto_moonglass_*` 子物体就不会有玻璃碎片；永远是满水状态。
  `TUNING.GROTTO_POOL_BIG_RADIUS = 5.5`（tuning.lua:5700）。


## §116 展示池交互 / 实体鱼 / 返鲜（hh_pond 无头实测 2026-12-13）
- **展示鱼用库存版 prefab**：`oceanfish_*_inv` 与活体共用同一 bank，动画里有
  `idle_loop`（游动）和 `flop_loop`（扑腾）。直接 `SpawnPrefab(item.prefab)` 后
  `AnimState:PlayAnimation("idle_loop", true)` + 周期切 `flop_loop→idle_loop`，
  就是彩色实体鱼，彻底绕开活体的水下剪影层 / brain / knownlocations 坑（§105/§113）。
- **大池子不要物理碰撞**：`MakeObstaclePhysics(inst, 5.5)` 或 `MakePondPhysics` 大半径
  会把玩家挡在容器交互距离外，表现为"打开马上关"。展示池不挂 Physics；
  建筑不叠放交给配方 `testfn`：
  `TheSim:FindEntities(x,0,z,4.5,nil,{"FX","NOCLICK","INLIMBO","player"})`
  里有 `structure`/`wall` 就返回 false，同时检查 `Map:IsAboveGroundAtPoint`。
- **返鲜**：`preserver:SetPerishRateMultiplier(-2)`（与景熹大餐桌 refresh 档一致），
  不是 0（只停腐烂）；无头断言 `GetPerishRateMultiplier() == -2`。
- 配方图标别用 modicon 大图：用 5KB 的 64×64 inventory tex/xml（勋章 pond_l_mud 同款规格），
  `atlas="images/inventoryimages/hh_pond.xml", image="hh_pond.tex"`；
  实体显示名用 `inst:SetPrefabNameOverride("grotto_pool_big")`，否则 MISSING NAME。
- 无头 TEST 等待至少 1.2s：0.6s 时展示实体可能尚未完全激活，`IsValid()` 偶发 false。


## §117 实体鱼 FX 与地面池 placer（hh_pond 无头实测 2026-12-13）
- 库存 `oceanfish_*_inv` 在展示池里会出现深色影子/像剪影的鱼，且 `flop_loop` 是落地铁扑腾，
  不适合水中展示。改用**自建 FX**：bank/build `scale_o_matic`、动画 `fish_idle`、
  `AddOverrideBuild(item.AnimState:GetBuild())` —— 与官方 trophyscale_fish 同源，
  直接显示彩色实体鱼；再 `DynamicShadow:Enable(false)` 去掉深色影子。
- 跃出水面：scale_o_matic 没有 breach，但 `fish_hit` 是短促扑腾；每 3~5 秒
  `PlayAnimation("fish_hit",false)+PushAnimation("fish_idle",true)`，并做 0.35 秒
  Y=0.7 的小跃迁，比落地铁扑腾自然。移动插值需保留当前 y，别把跃迁压回 0。
- 地面池 placer 照抄勋章 pond_l_mud：`MakePlacer(name, bank, build, anim, true, nil, nil, nil, 90)`，
  第 5 参 onground=true、第 9 参 fixedcameraoffset=90；缺 onground 会导致放置动画朝向错误/放不下。
- 展示范围翻倍：`DISPLAY_RANGE` 2.2→4.4，目标点仍偏中心（0.15~0.6 倍半径）。


## §118 展示活体鱼：只去剪影，保留原生逻辑（无头实测 2026-12-13）
- `AddOverrideBuild(鱼build)` 不能直接套在 `scale_o_matic` 上做自由实体：base build 会把
  记重器/玻璃鱼缸底座一起画出来（截图实证）。要自由展示鱼，回退到活体 `oceanfish_*`
  prefab，保留官方 SG/brain 的游动与 `dobreach` 跃出逻辑。
- 活体鱼展示只拆交互组件（combat/health/workable/harvestable/catchable/sleeper/timer/
  firedetector/wateryprotection），**必须保留** `knownlocations`/`herdmember`/
  `oceanfishable`/`eater`，否则官方 brain 报 knownlocations nil（§113）。
  把 `fish_def.herdless_wander_dist`/`wander_seek_dist` 改小并用
  `knownlocations:RememberLocation("home", pool_center, true)` 限制活动范围。
- 剪影压制要**两端都做**：服务端 SetLayer 可能被 `breach` 的 onexit 切回；
  用 `AddPrefabPostInitAny` 在客户端对带 `hh_display` tag 的鱼每 0.2s 强制
  `SetSortOrder(0)+SetLayer(LAYER_WORLD)`。⚠️ modmain 加载时 `GLOBAL.TheWorld` 还是 nil，
  判端要放在回调里 `if GLOBAL.TheWorld == nil or GLOBAL.TheWorld.ismastersim then return end`。
- 所有展示实体统一 `Transform:SetScale(0.65,0.65,0.65)`；测试用 `Transform:GetScale()` 断言。


## §119 活鱼去剪影必须同时切 TwoFaced（2026-12-13 无头实证）
- 官方 `SGoceanfish.lua:50-66` 的 `SetBreaching(true)` 是四件事一起做：
  `Transform:SetTwoFaced()` + `SetSortOrder(0)` + `SetLayer(LAYER_WORLD)` + `Light:Enable(true)`。
- 只改 Layer/SortOrder 而漏掉 `SetTwoFaced()`，六面活鱼在 LAYER_WORLD 上会**完全不可见**
  （用户实测："没有剪影但鱼也看不见了"）；剪影→实体贴图的关键就是同时切朝向。
- 服务端初始化和客户端 0.2s 持续压制都要带 `SetTwoFaced()`，否则 `breach` onexit 切回
  SixFaced 后又会消失。


## §120 SetPristine 后加的自定义 tag 不同步客户端（2026-12-13 无头实证）
- 服务端在 `MakeDisplay` 里 `e:AddTag("hh_display")`，客户端代理上 `HasTag("hh_display")` 是 false：
  SetPristine 之后再 AddTag 的自定义 tag 不会同步到客户端（与 §2 一致）。
  结果客户端的剪影压制逻辑整段被跳过，平时看不见鱼，只有官方 SG 触发 breach 时才可见。
- 正解：用 prefab fn 里 **SetPristine 之前**就加好的 tag（本例 `hh_pond`）做客户端识别：
  `FindEntities(x,0,z,6,{"hh_pond"})` 命中才压制，避开自定义 tag 同步问题。
- 生成展示实体必须显式 `Transform:SetPosition(pool_center + 小偏移)`；`SpawnPrefab` 不会自动
  放到容器附近，漏掉会表现为"放进去位置很遥远"。


## §121 建筑改名与勋章同款放置判定（2026-12-13 无头实证）
- 自定义建筑别用 `SetPrefabNameOverride("官方prefab")`，那会显示官方名（玻璃绿洲）；
  直接在 modmain 写 `STRINGS.NAMES.<大写PREFAB> = "鱼塘"` 和 `STRINGS.RECIPE_DESC...`，
  同时删掉 prefab 里的 nameoverride，才是"改名"。
- 勋章 pond_l_mud 的放置判定要点（`recipes_legion.lua:44-141`）：
  `TileGroupManager:IsLandTile(map:GetTileAtPoint(x,0,z))` 且排除 `MONKEY_DOCK`；
  再 `FindEntities(x,0,z,rad+7.5,nil,{"NOBLOCK","NOCLICK","player","FX","INLIMBO","DECOR",
  "walkableplatform","walkableperipheral","isdead"})`，逐个用
  `v._dd_rad.placer or v:GetPhysicsRadius(0)` 算圆距排他。
  在自建池 prefab 里设 `inst._dd_rad = { placer = 4.6 }` 即可被这套逻辑识别。


## §122 建造入口放不下与跃出频率（2026-12-13 无头实证）
- 完全照抄勋章 pond_l_mud 的全实体圆距排他会让普通草/树/石头都挡住，表现为"完全放不下"；
  展示池可放宽为只挡 `structure` + `hh_pond`：
  `FindEntities(x,0,z,5.5,{"structure","hh_pond"},{"FX","NOCLICK","INLIMBO","player"})`。
- 配方加 `always_allow_buffered_placer = true`，避免未学会配方时连缓冲摆放都不能做。
- 官方 `dobreach` 只在 brain 的 nibbling 成功动作里偶发（`oceanfishbrain.lua:127`），
  不是定时事件；自己加 3~5 秒 `PushEvent("dobreach")` 会让鱼越跳越远、长期停在水上层。
  要默认行为就把这个定时 task 删掉。


## §123 展示鱼跑出池塘 = 剪影残留（2026-12-13 无头实证）
- 截图里满地深色鱼形是活体鱼跑出池塘后，客户端"近池压制"（按 hh_pond tag 6 半径）
  不再命中，于是恢复 LAYER_WIP_BELOW_OCEAN 的剪影渲染。剪影不是独立贴图，
  是同一 sprite 在水下层叠加水色后的效果；变实体就是 `TwoFaced + LAYER_WORLD + SortOrder0`，
  不需要换资源。
- 活动范围偏大的根因：`herdmember` 让 `oceanfishbrain.getWanderDist` 固定返回 2，
  且 `WanderTarget` 优先用 `herd_offset`，鱼会被群体目标带远。展示鱼要删 `herdmember`，
  并把 `knownlocations` 的 `home` 与 `herd_offset` 都设为池心，
  `fish_def.herdless_wander_dist/wander_seek_dist` 设成 1.2 / 0.72。
- 服务端也加 0.2s `ForceSolid`（TwoFaced+Layer+SortOrder+Light）压制 SG onexit 回切。
- 无头断言：herdmember==nil、wander dist==1.2、落位距池心<=2。


## §124 实机放不下与硬 leash（2026-12-13 无头实证）
- `Map:CanDeployRecipeAtPoint` 即使 `min_spacing=0` 仍会跑 `IsDeployPointClear`，
  草/小石头等普通物体也会挡住，基地里几乎放不下。自建池已有 `testfn` 挡建筑时，
  配方加 `overridecandeployrecipeatpointfn = function() return true end` 跳过默认判定。
- 只改 `fish_def` 游动距离仍拦不住官方 brain 追食物/herd 带偏；加硬 leash：
  每 0.5s 检查实体到池心距离，超过 `DISPLAY_RANGE*1.2` 就拉回边界。
  这样鱼始终在客户端"近池压制"范围内，不会重新变成水下剪影。
- 诊断脚本可逐个陆地采样点调用 `AllRecipes[name].testfn(Vector3(...))`，
  空地全通过说明 testfn 本身没问题，问题在默认 IsDeployPointClear。


## §125 placer 预览出现又消失：移除自定义 testfn（2026-12-13 无头实证）
- 无头逐点诊断：服务端 `testfn` 在 77/77 陆地采样点通过，`DoBuild` 也能生成实体，
  但实机客户端预览仍出现又消失 → 问题在客户端对自定义 testfn 的判定/同步，不在服务端逻辑。
- 对"空地必须能放"的展示建筑，最稳做法：配方**不注册 testfn**，只加
  `overridecandeployrecipeatpointfn = function() return true end` 跳过默认 IsDeployPointClear，
  由 Map 自身的陆地/可通行判定兜底。
- 诊断脚本：`.workbuddy/tmp/hh_build_test.lua`（逐点 testfn + DoBuild 全链路）。


## §126 展示鱼彻底固定实体层与极简建造配方（2026-12-13 无头实证）
- 官方 SG/brain 会持续把鱼切回水下剪影层，客户端强制压不住；展示鱼直接
  `ClearStateGraph()` + `SetBrain(nil)`，层/朝向固定在 TwoFaced + LAYER_WORLD + SortOrder0，
  再也不敢剪影。⚠️ 不能用 `SetStateGraph(nil)`，会 `LoadStateGraph(nil)` 报错；用 `ClearStateGraph()`。
- 移动改统一平滑目标插值：目标点始终在池内 `0.25~0.9 * DISPLAY_RANGE`，
  步长 `min(dist, 0.04 + dist*0.14)`，近了减速远处加速，不会"撞边弹回"；范围改 2.0。
- 跃出用动画 `breach_pre → breach → idle_loop`，10~18 秒一次，不依赖 SG。
- 建造配方恢复最简：`atlas/image/placer/numtogive` 四字段，不加 testfn、
  min_spacing、always_allow、override 等任何额外字段——用户实机证明最初这种配置能放。


## §127 复用官方 Wander 做展示鱼游动（2026-12-13 无头实证）
- `require("brain")`/`require("behaviours/wander")` 都返回 `true`，`Brain`/`Wander` 是全局类，
  要用 `GLOBAL.Brain`/`GLOBAL.Wander`（先 require 保证加载）。
- `EntityScript:SetBrain` 收的是 **brainfn 函数**，不是实例：
  `inst:SetBrain(function() return MyBrain(inst, home) end)`。
- 官方 `Wander` 依赖 `locomotor` 寻路；海鱼默认 aquatic 只会 FindSwimmableOffset，
  陆地上要 `locomotor.pathcaps = {}` + 降 walkspeed/runspeed，才能用 FindWalkableOffset 绕池心游。
- 自建小脑只放一个 `Wander(inst, home, max_dist, times, nil,nil,nil,
  {wander_dist=max_dist*0.6, ignore_walls=true})`，避开官方 OceanFishBrain 的追食物/herd。
- 服务端清 SG 不够：**客户端本地也会建 SG**，必须在 client postinit 里也 `ClearStateGraph()`，
  否则官方水下层设置持续覆盖实体层，鱼一直是剪影。
- 放置回到最初能用的 placer：`MakePlacer("hh_pond_placer","hermithotspring","hermithotspring","placer",true,nil,nil,nil,90)`，
  只换产物 prefab，不改 placer 素材。

## §128 鱼塘展示鱼根治剪影：用库存版 inv + 清 on_landed（2026-12-19 无头实证）
- **根因复盘**：14 轮"无头 PASS 但仍剪影"是因无头 nullrenderer 不渲染，layer/twofaced/剪影这类视觉断言根本测不出；改活体鱼+两端强制升层是在跟官方 SG 打竞态，永远压不干净。
- **正解**：展示载体改用**库存版 `oceanfish_*_inv`**。`MakeFish`（oceanfish.lua:578）让库存版与活体版共用同一 bank/build，idle_loop/breach 符号齐全；但 `inv_common`（:415-440）天生 `SetTwoFaced()` + 不设 UNDERWATER 层 + 无 SG/brain → **彩色实心，零剪影**。GetDisplayPrefab 别把 `_inv` gsub 掉。
- ⚠️ **库存版落地会自我替换**：inv_common 挂了 `on_landed→OnInventoryLanded`（:54-72,568），展示体带 inventoryitem 物理落地时触发：可通行→重启 flop_task，不可通行→`SpawnPrefab(活体鱼)`+`Remove()`（那条活体鱼才是剪影来源）。正解：spawn 后 `e:RemoveAllEventCallbacks()` 切断该路径，再 `Cancel` 初始 flop_task、`canbepickedup=false`，播 `idle_loop` 循环。
- 库存版无 locomotor/brain，游动统一走脚本限界插值（目标点 0.25~0.9*R，步长 min(dist,0.04+dist*0.14)），不要再 SetBrain/碰 locomotor。
- **验证**：dst_modtest 16 条断言 PASS，含 layer==LAYER_WORLD、sort==0、sg==nil、brain==nil、flop_task==nil、prefab 仍是 `_inv`、近池落位、itemlose 清理。

## §129 鱼塘剪影排查转折：layer 确诊无罪 + ReturnToScene 重置影子（2026-12-19）
- **14121 条实机诊断铁证**：展示鱼 layer 全程=6（LAYER_WORLD）、near=true、MAKE+1s 仍 6，从未掉回剪影层 2。→ DST 里"水下剪影=layer 2"的经典假设在本 case 不成立；前 16 轮强制 layer 全是无用功。排查渲染问题第一件事应是**实机诊断读真值**，别靠无头（nullrenderer 不渲染，layer/twofaced/影子这类视觉断言无头测不出）。
- ⚠️ `EntityScript:ReturnToScene()`（entityscript.lua:396-397）会 `DynamicShadow:Enable(true)` 重新开影子；与之配对 `RemoveFromScene()`（:368-369）才 Enable(false)。所以只调一次 `Enable(false)` 会被后续 scene 切换重置 → 水下又出现大片暗色影子（半透明、模糊、成片，极易误认成"剪影"）。
- **正解**：`DynamicShadow:SetSize(0,0)` + `Enable(false)` 一起用。SetSize 不受 ReturnToScene 重置（它只重置 enable），影子尺寸归零后永久不可见。服务端 spawn 时 + 客户端 postinit 周期都要设。
- 抬 Y 想脱离水面覆盖无效：库存鱼 `MakeInventoryPhysics` 有重力，`SetPosition(px,0.55,pz)` 下一帧被拉回 ~0。要抬 Y 必须先移除 physics 或设 `Physics:SetActive(false)`（但 INLIMBO 展示体可能已经在 limbo）。
- 本地游戏（听服）`TheWorld.ismastersim=true`，AddPrefabPostInitAny 只在服务端实体触发（POSTINIT 全 ismastersim=true）；客户端渲染副本是否走 postinit 无法从日志确认。服务端实体 SetSize 在同进程通常直接影响渲染。

## §130 鱼塘剪影终极根因：动画帧引用 *_water 符号，OverrideSymbol 换彩色（2026-12-19 图集实证）
- **18 轮排查的终极结论**：水下剪影既不是 layer（诊断全程=6）、也不是影子（SetSize 0 无效）、也不是光照（SetLightOverride 1 无效）——是**动画帧引用的符号本身**。官方 build 里有两套符号：`smol_bod`/`smol_head`/`smol_fin`/`smol_fin_back`/`smol_tail`（彩色）vs `smol_*_water`（水下剪影）。`idle_loop` 是水下帧引用 *_water，`flop_pst`/`breach` 引用彩色符号 → 解释了"layer 全对但 idle_loop 黑、flop_pst 彩色"。
- 官方 `SGoceanfish.SetBreaching`（:50-66）只切 layer/sort/twofaced/light，**不切符号**；靠 LAYER_WIP_BELOW_OCEAN 让引擎给 *_water 符号加水下着色。把 layer 提到 LAYER_WORLD 但符号仍 *_water → 引擎不再加着色，但贴图本身就是剪影色的。
- **正解**：`e.AnimState:OverrideSymbol("smol_bod_water", build, "smol_bod")`（5 个符号全覆盖），build 用 `e.AnimState:GetBuild()` 动态取。small 鱼符号前缀 `smol_`；**medium 鱼用 `shoal_body`/`shoal_fin`/`shoal_head` 无 _water 版本，不用覆盖**。覆盖后播 idle_loop 就是彩色游动。
- 动画图集位置：`<DST>/data/anim/oceanfish_small.zip`(anim.bin=动画名/帧) + `oceanfish_small_N.zip`(build.bin/符号表 + atlas-0.tex)。`trophyscale_fish.lua:150` 用 `AddOverrideBuild(data.build)`+`fish_idle` 显示彩色鱼，印证彩色符号路线。
- OverrideSymbol 签名：`AnimState:OverrideSymbol(symbol, build, new_symbol)`；清除 `ClearOverrideSymbol(symbol)`。无 getter，无头只能验证"可调用"，实际颜色必须实机看。

## §131 鱼塘部分鱼仍黑：不同鱼 build 符号集不同，改用 idle_ground 通用彩色帧（2026-12-19 图集实证）
- 解析全部 18 个 oceanfish build.bin，**符号集按鱼种类不同**：
  - `oceanfish_small_1~5`：完整 10 符号 `smol_bod/head/fin/fin_back/tail` + 各自 `_water` 版
  - `oceanfish_small_6/7/9`：符号缺失/变体（如 `smol_heado`、`smol_bod_waterh`）
  - `oceanfish_small_8`：仅 5 符号（`smol_bod/bod_water/head/head_water/fin_water`），无 fin/tail
  - `oceanfish_medium_1~9`：仅 `shoal_body/shoal_fin/shoal_head`，**无 _water 版本**
- 所以"对 idle_loop 用固定 5 个 OverrideSymbol 覆盖 *_water→彩色"对不同鱼种类列不全 → 部分鱼仍黑。
- **正解**：改用 `idle_ground` 动画帧。它天然引用彩色符号（官方 antchovies.lua:23 彩色地面小鱼同款），small/medium 两 bank 都有（anim.bin 确认），不依赖任何符号覆盖。诊断/断言用 `IsCurrentAnimation("idle_ground")`。
- 经验：DST 同系列 prefab 的 build 符号集可能因变体而异，别假设统一；需要"通用彩色帧"优先找官方已在用的非水下帧（idle_ground/flop_pst），而非水下帧 + 符号覆盖。
- ~~水下隔水彩色：鱼层设 `LAYER_WIP_BELOW_OCEAN(2)`（池面 `LAYER_BACKGROUND(4)` 之下）~~ ⚠️ **此结论 2026-12-19 实机证伪，见 §132**：池面是不透明普通 sprite，层 2 会被整张挡住，一条鱼都看不见。正解见 §132。
- 舒展游动：spawn 分散 0.15~0.9R（别挤池心 0.25R）+ `SetRotation(math.atan2(-dz,dx)*RADIANS)` 朝向移动方向 + 平滑转向 `heading += diff*0.15`。

## §132 鱼塘"隔水看彩色鱼"过渡方案：LAYER_WORLD_BACKGROUND(5)（2026-12-19，已被 §133 取代）
- **背景**：用户要鱼在池水里隔水看彩色、不要浮在水面上。先后试 layer=2/4/6 全踩坑。
- **层常量全表**（constants.lua:60-70）：`BACKDROP=0 / BELOW_OCEAN=1 / BELOW_GROUND=2 / GROUND=3 / BACKGROUND=4 / WORLD_BACKGROUND=5 / WORLD=6 / WORLD_DEBUG=7 / FRONTEND=8`。
- ❌ **layer=2（LAYER_WIP_BELOW_OCEAN）**：池面 `moonglasspool_tile` 是 `LAYER_BACKGROUND(4)+sort3` 的**不透明普通 sprite**，不是海洋水体 shader。层 2 在池面下 → 整张被挡，**一条鱼都看不见**（用户截图实证）。
- ❌ **layer=4（LAYER_BACKGROUND）**：sort 被引擎**钳制**，手动 `SetSortOrder(4)` 立刻读回 3（无头实测），只能和池面同 sort=3 靠创建顺序压上去，不稳。
- ✅ **layer=5（LAYER_WORLD_BACKGROUND）**：正好在池面(4)之上、角色 LAYER_WORLD(6)之下。鱼贴着池面可见、角色能挡在鱼前面 → 视觉上"沉在池里"。无头实测 MAKE/+1s 均 layer=5、sort=0 稳定，18 条断言 PASS。
- **隔水色调**：`AnimState:SetMultColour(0.82,0.94,1.0,0.88)`（官方 fx.lua:多处同款半透明用法）叠淡蓝微透明，模拟隔着水看彩色鱼。跃出时临时 `SetMultColour(1,1,1,1)` 恢复全彩不透明 + 抬 `LAYER_WORLD`，2.2s 后回 5 + 重刷色调。
- ⚠️ **跃出必须打 `_hh_breaching` 标记**：`ForceSolidFish` 的 0.2s 周期强制会把 breach 的 LAYER_WORLD 拉回池面层，彩色跃出被闪断。跃出期间周期任务 `return` 跳过。
- ⚠️ **移除 inventoryitem 组件**：库存鱼 `_inv` 落地时 `inventoryitem` 物理回调会把 AnimState sort 重置（实测和保层任务打拉锯）。展示体不需要拾取/物理，`e:RemoveComponent("inventoryitem")` 最彻底。
- ⚠️ **保层任务要挂在展示体自己身上**：`AddPrefabPostInitAny` 的周期强制在专用服/无头被 `TheNet:IsDedicated()` 跳过；展示体 `DoTaskInTime(0.1)+DoPeriodicTask(0.2,ForceSolidFish)`，两端一致，ClearDisplay 时 Cancel 任务。
- **通用经验**：DST 的"水面下"效果只有当覆盖物是**海洋水体 shader** 时才靠 layer 2 透视；自建池面用普通 sprite 时，要"隔水看实体"用 `LAYER_WORLD_BACKGROUND(5)` + 半透明色调模拟，别硬塞 layer 2。

## §133 鱼塘定案：照搬勋章层序 + 官方 idle_loop 彩色（2026-12-19 用户拍板）
- **用户诉求**：彩色游动像"死鱼贴图"（idle_ground 是摆拍帧）；澄澈泥泉也复用水面光影、鱼应在光影后。拍板：①照搬勋章层序+加气泡FX ②复用官方鱼动画只改彩色。
- **勋章层序铁证**（workshop 1392778117 `constructs_legion.lua:694-695` 注释）：`LAYER_BACKGROUND` 同层靠 sort 分层 —— 池底 sort1、**鱼 sort2**、水面特效 sort3、人物波纹 sort4。勋章池面也是 `moonglasspool_tile` bank/build。
- ⚠️ **探针实测 sort 钳制**（无头）：`LAYER_BACKGROUND` 下 `SetSortOrder(1/2)` 稳定、**设 4 读回 3**（该层 sort 上限=3）；`LAYER_WORLD` 下 sort2 稳定。我之前用 sort4 撞上限才失败，sort2 完全可用。
- **定案**：池面 prefab `SetSortOrder(1)`；鱼 `LAYER_BACKGROUND+sort2`；自建 `hh_pond_fx` prefab（官方 `crater_steam.zip` bank/build、anim steam1/2/3）`LAYER_BACKGROUND+sort3` 半透明雾气盖在鱼上 → 鱼在光影后。
- ⚠️ **自建 FX prefab，别 spawn 官方通用 `crater_steam_fx1`**：官方通用 FX 工厂产物可能**没有 AnimState**（无头实测 `attempt to index field 'AnimState' (a nil value)` 崩服）。自己 `CreateEntity+AddAnimState+SetBank/SetBuild/PlayAnimation` 最稳。
- ⚠️ **PrefabFiles 陷阱**：`hh_pond.lua` 同文件 `return Prefab("hh_pond"), Prefab("hh_pond_fx"), MakePlacer(...)` 时，`PrefabFiles` 只写 `"hh_pond"`。若写 `"hh_pond_fx"` 会去找独立 `scripts/prefabs/hh_pond_fx.lua` 报 `Error loading file prefabs/hh_pond_fx`。
- **官方动画+彩色正解**：播 `idle_loop`（官方 `SGoceanfish` idle 状态的循环游动帧，被捕食时 `struggle_loop`），把 build 里 `*_water` 符号 OverrideSymbol 成彩色符号。
- ⚠️ **符号名带变体，必须逐 build 精确映射**（从 18 个 `oceanfish_*_N.zip` build.bin 提取）：small_1~5 是 `smol_head_water→smol_head`/`smol_bod_waterh→smol_bod`/`smol_fin_back_watero→smol_fin_back`/`smol_tail_water→smol_tail`/`smol_fin_water→smol_fin`；small_6/7 用 `smol_heado`；small_9 用 `smol_heads`；small_8 是 `smol_bod_water→smol_bod`/`smol_head_watero→smol_head`（`smol_fin_water` 无彩色对应，跳过）。**medium 鱼只有 `shoal_body/fin/head` 三个彩色符号、无 _water → 天然彩色无需覆盖**。固定 5 符号覆盖列不全正是前几轮"部分鱼黑"的根因。
- **建造判定照搬勋章 `Test_pond`**（recipes_legion.lua:120-143）：用官方 `Map:IsSurroundedByLandNoDocks(x,0,z,radius)` + 半径排他（FindEntities 按 `_dd_rad.placer` 或 `GetPhysicsRadius` + 池半径判重叠）。`AddRecipe2` 的 config 里要传 `testfn=function(pt,rot) return CanPlacePond(pt) end`，否则判定函数是孤函数不生效。
- **澄澈泥泉放不了与本 mod 无关**：client_log 大量 `qNaN detected` 报错链是 `Geometric Placement(3343140219)` + `ActionQueue(2873533916)` + `Too Many Items(3638290455)` 在 `placer.lua:585` 的冲突，排查建造问题先看报错 mod id 别背锅。
- **验证**：dst_modtest PASS，无头 MAKE/+1s 均 layer=4 sort=2，FX sort=3，idle_loop 动画 + 符号覆盖标记齐全。

## §134 鱼塘符号覆盖终极修正：OverrideSymbol 第1参数必须是【动画引用名】非 build 变体名（2026-12-19 实机截图实证）
- **症状**：照 §133 用"逐 build 精确映射"后，用户截图出现"部分鱼彩色头+剪影身/剪影尾"，比全彩更糟。
- **根因**：`AnimState:OverrideSymbol(symbol, build, new_symbol)` 的**第 1 参数 `symbol` 是动画文件里引用的符号名**，不是当前 build 里的符号名。所有 small 鱼共用 `oceanfish_small.zip` 的 anim.bin，其末尾符号表（约 offset 128449）里 idle_loop 固定引用这 5 个 water 符号：`smol_head_water` / `smol_bod_waterh` / `smol_fin_water` / `smol_fin_back_watero` / `smol_tail_water`。我错填成各 build 的变体名（small_8 是 `smol_head_watero`/`smol_bod_water`、small_9 是 `smol_tail_waterh`），与动画引用名对不上 → OverrideSymbol 静默失效 → 那些部件仍是剪影。small_1~5 的 build 变体名恰好等于动画引用名，所以只有它们全彩。
- **正解**：第 1 参数统一用上面 5 个**固定动画引用名**；第 3 参数 `new_symbol` 才是该 build 里实际存在的彩色符号名（逐 build 从 build.bin 提取）：small_1~5 全 `smol_head/smol_bod/smol_fin/smol_fin_back/smol_tail`；small_6 `smol_heado`（缺 fin）；small_7 `smol_heado`（缺 fin_back）；small_8 只有 `smol_head/smol_bod`；small_9 `smol_heads` 等。
- **缺部件兜底**：某 build 缺某部件彩色符号时（如 small_8 缺 tail/fin），用 `OverrideSymbol(water_sym, "oceanfish_small_1", "smol_tail")` 跨 build 借 small_1 的彩色符号顶上——symbol 名是 build 间通用插槽名，跨 build 覆盖合法，杜绝剪影残留。代价是兜底部件颜色可能与鱼本身略有差异（需实机确认），但绝不再剪影。
- **解析方法**：`oceanfish_small.zip` 里只有 anim.bin（共享动画），各 `oceanfish_small_N.zip` 里只有 build.bin（各鱼符号集）。用 Python `re.findall(rb'smol_[a-z0-9_]+', data)` 分别从两个 bin 提取符号名即可，别混淆两者角色。
- **用户要求去掉蒸汽**：删掉自建 `hh_pond_fx` prefab + spawn/清理逻辑，鱼直接贴池面之上（LAYER_BACKGROUND sort2）可见。§133 的"加气泡FX"方案作废。
- **验证**：dst_modtest PASS，无头 layer=4/sort=2、无 LUA ERROR。版本 0.9.28→0.9.29。

## §135 鱼塘符号覆盖"部分剪影"终极定案：一次性覆盖会被冲掉 + 逐 build 映射勿猜（2026-12-19）
- **症状**：v0.9.29 按 §134 逐 build 精确映射后，用户截图仍是"头彩色、身剪影"（不是全黑，是部分部件剪影）。用户拍板："直接全部彩色，先显示正常再说，其他先去掉，能用官方动画游动"。
- **决定性解析**（Python 解 anim.bin + build.bin）：
  - `anim.bin` 符号表在末尾约 offset 128449，格式 = 4字节长度 + 字符串。**长度是真实符号名长度**，后面紧跟的字母是下一字段 hash 的低位字节——例 `smol_bodP`：长度字段=8，真实名是 `smol_bod`（8字符），`P` 不是名字一部分！别被正则骗了。
  - 彩色符号真名：`smol_head`/`smol_bod`/`smol_fin`/`smol_fin_back`/`smol_tail`；water 剪影符号真名：`smol_head_water`/`smol_bod_waterh`/`smol_fin_water`/`smol_fin_back_watero`/`smol_tail_water`。
  - 共享 `oceanfish_small.zip` 只有 anim.bin（动画引用这10个符号）；各 `oceanfish_small_N.zip` 只有 build.bin+atlas（各鱼符号集不同，如 small_8 只有 smol_head/smol_bod+3个water变体）。
  - `OverrideSymbol(symbol, build, new_symbol)` 语义经官方 `custombuildmanager.lua:13` 证实：第1参数=动画插槽名（water 符号），第3参数=build 里的符号名（彩色符号）。custombuildmanager 用同名 `OverrideSymbol(sym, build, sym)`。
- **根因（双因）**：①逐 build 映射里第1参数混入了 build 变体名（如动画引用 `smol_bod_waterh`，但 small_8 build 是 `smol_bod_water`）——动画插槽名应统一用 anim.bin 里那5个固定名。②覆盖只做一次（MakeDisplay + 客户端标记 `_hh_syms_overridden`），**动画/装备/皮肤重建会冲掉一次性覆盖** → 部分部件残留剪影。
- **正解**：①`ALL_WATER_SLOTS` 每个部件列出所有可能插槽名变体（`smol_bod_water`/`_waterh`/`_watero`/`_waters`），全部 OverrideSymbol 一遍——对动画里不存在的插槽调用是**静默无害**的，必命中真实引用。②`ForceSolidFish` 的 0.2s 周期里**每次都重刷覆盖**（去掉一次性标记门禁），OverrideSymbol 幂等、开销极小，动画重建后自动恢复彩色。③`anim:GetBuild()` 实测返回 `oceanfish_small_N`（不带 `_inv`），COLOR_SYMS 表可直接命中。
- **用户要求去掉其他**：删掉跃出 breach 动画整段（DoPeriodicTask 播 breach_pre→breach），只留 `idle_loop` 官方游动 + 脚本位移游动。
- **验证**：lua_lint OK，dst_modtest PASS，无头 layer=4/sort=2、无 LUA ERROR。版本 0.9.29→0.9.30。**视觉仍需实机确认**（无头不渲染，符号覆盖无法在无头验证颜色）。

## §137 medium 鱼"大鱼剪影"真相：idle_loop 帧 tint + 从没走符号覆盖；同名覆盖清 tint（2026-12-19，推翻 §131-§136 的"medium 天然彩色无需覆盖"）
- **现象**：用户实机截图——池里 small 鱼全彩色（太阳鱼/粉白/条纹），但 3 条**大鱼（medium）仍是灰紫剪影**。client_log 诊断证实所有鱼 layer=4/sort=2/near=true，**层序完全正确**，排除层序问题。
- **决定性解析（长度前缀解析 anim.bin/build.bin）**：`oceanfish_medium.zip` 的 anim.bin 符号表只有 `shoal_body`/`shoal_fin`/`shoal_head` 三个符号，**无 `_water` 剪影版**；`oceanfish_medium_1~9.zip` build.bin 也只有这三个彩色符号。small 符号表才有 `smol_*_water`（剪影）+ `smol_*`（彩色）两套。
- **根因**：官方 `water_common` 用 `SetLayer(LAYER_WIP_BELOW_OCEAN)` 让 medium 鱼水下渲染成剪影，这是**引擎层特效**（非符号）；`idle_loop` 动画帧还带水下暗色 tint。small 鱼因为我们做了 `smol_*_water → smol_*` 覆盖，**顺带重置了帧 tint** 才彩色；medium 鱼代码里 `if build:find("small")==nil then return end` 直接跳过 → 从没覆盖 → 保留暗色 tint → 剪影。之前"medium 天然彩色无需覆盖"（§131/§135）是**只看符号表、没看帧 tint 的错误结论**。
- **正解**：`OverrideFishSymbols` 增加 medium 分支——`anim:OverrideSymbol(sym, build, sym)` 对 `shoal_body/shoal_fin/shoal_head` 做**同名覆盖**（symbol 与 new_symbol 相同），OverrideSymbol 会清掉该符号的动画帧 tint → idle_loop 变彩色。build 用 `anim:GetBuild()` 动态取（返回 `oceanfish_medium_N`）。保留 0.2s 周期重刷。
- **游动调慢**：step `0.06+dist*0.12` → `0.02+dist*0.04`（约 1/3 速度），换目标周期 `1.5~3.5s` → `4~8s`，转向系数 `0.15` → `0.08`。用户嫌原先游太快。
- **跃出动画复用**：照搬官方 `SGoceanfish.lua` SetBreaching——`SetTwoFaced()` + `SetSortOrder(0)` + `SetLayer(LAYER_WORLD)` + `Light:Enable(true)`，播 `breach_pre`(false) → `PushAnimation("breach",false)`，约 1.8s 后恢复水下 `SetSixFaced()` + `FISH_LAYER` + sort2 + 重刷符号 + `idle_loop`。触发用 `DoTaskInTime(12+random*25)` 偶发；跃出期 `_hh_breaching=true` 让 ForceSolidFish 跳过（否则 0.2s 周期把 LAYER_WORLD 拉回池面层），游动位移 task 也跳过该标记。
- **验证**：lua_lint OK，dst_modtest PASS（含 medium 同名覆盖可调用 + breach 帧存在断言）。版本 0.9.31→0.9.32。**视觉仍需实机确认**（无头不渲染，tint 清除后颜色测不出）。

## §138 medium 鱼剪影终极方案：放弃 idle_loop 符号覆盖，改计重器 fish_idle + AddOverrideBuild（2026-12-19，推翻 §137）
- **现象**：v0.9.32 给 medium 做同名 `OverrideSymbol("shoal_body",build,"shoal_body")` 后，用户实机截图——medium 变"不显示/灰紫剪影"，且跃出落下卡静止帧。client_log 铁证：所有 medium `syms=true layer=4 sort=2 idle=?`，与 small 完全一致 → **不是层序、不是覆盖没跑到**。
- **根因（推翻 §137 的"同名覆盖清 tint"假设）**：medium build 只有 `shoal_body/shoal_fin/shoal_head` 三个彩色符号，**无 `_water` 剪影版**；`idle_loop` 帧对这些符号带水下暗色 tint。`OverrideSymbol` 只换图，**不清动画帧的 tint**——同名覆盖(sym→sym)等于什么都没换，所以 v0.9.32 仍剪影。small 之所以彩色，是因为它把 `smol_*_water` 换成 `smol_*`（异名，换了图），跟 tint 无关。§137"同名覆盖清 tint"是错误推断。
- **三方案评估（用户要求）**：
  - A `idle_loop`+符号覆盖：small 可以（有 _water 双符号），medium 无解（只有一套符号+tint）→ 放弃。
  - B `fish_idle`+AddOverrideBuild：**推荐**。scale_o_matic anim.bin 天然含 `shoal_/smol_/fish_/eel_` 四套符号，`fish_idle` 是所有鱼种通用的彩色游动帧（计重器里鱼一直摆尾游）；叠真实鱼 build 即彩色，无需任何符号覆盖。
  - C `idle_ground`：全鱼彩色但摆拍无游动，用户嫌"死鱼贴图"→ 已否决。
- **参考实现**：棱镜白木展示柜 `whitewoods.lua:479-515` 用 `OverrideSymbol("slotN", invAtlas, icon)` 展示物品**静态图标**（非活体）；建家/鱼缸 mod（工坊 3592711432）`bigxian_aquarium.lua` 自建 FX + `AddOverrideBuild` + `FollowSymbol` + `fish_idle`/`fish_idlel` 脚本限界游动——是方案 B 的成熟范本（见 §106）。
- **正解代码（v0.9.33）**：`SetupFishVisual(e)`：切 bank/build 前先存 `e._hh_fish_build = e.AnimState:GetBuild()`，然后 `SetBank("scale_o_matic")+SetBuild("scale_o_matic")+AddOverrideBuild(fish_build)`，`HideSymbol` 藏掉 build.bin 全集底座符号（`scale_o_matic/bowl/cave_water/machine_parts/number0-9_{black,white}/spin_{black,white}`），`PlayAnimation("fish_idle",true)`。朝向改 `SetTwoFaced()`（fish_idle 是侧视帧，非六面 idle_loop）。发光：真实 inv 实体自带 Light，天然保留。
- **跃出移除**：用户反馈"跃起落下有静止帧"→ 删除 `schedule_breach` 整段 + `_hh_breaching` 相关判断。
- **注意**：切 bank 后可能有 `Could not find anim [flop_pst] in bank [scale_o_matic]` 警告（inv_common 残留 flop 请求），不影响最终 fish_idle（测试断言 IsCurrentAnimation("fish_idle") 通过）。
- **验证**：lua_lint OK，dst_modtest PASS（含 fish_idle、AddOverrideBuild、HideSymbol、twofaced、无 breach 断言）。版本 0.9.32→0.9.33。**视觉仍需实机确认**：HideSymbol 能否藏净底座、fish_idle 帧是否真彩色、medium 是否显示。

## §139 圈养器分层：圆柱体限界 + 高度带 + 朝向180偏移 + 悬浮半透明 + 原生动画（2026-12-19，鱼塘 v0.9.34）
- **用户诉求**：① 鱼全挤在同一高度 → 各有上下；做成"虚空游"，圈定圆柱体范围在里面游。② 鱼头朝左却往右移（朝向与移动反向）。③ 龙虾在最底部合适，但只会平移不动 → 用原生陆地动画。④ 扩展成圈养器：以后能放寄居蟹（地面）、发光飞虫（空中），设置各自高度。⑤ 悬浮实体加半透明和实心生物区分。⑥ 所有东西复用官方动画，只换显示位置。
- **圆柱体限界 + 高度带**：`HEIGHT_BAND` 按 prefab 分类——fish/pondfish/pondeel `{0.55,1.75}`（水中层）、wobster/lightcrab `{0.02,0.12}`（底部贴地）、fireflies/lightflier `{2.2,3.0}`（空中）。每只实体 spawn 时在带内随机一个 `base_y`（`_hh_base_y`），目标点 `ty=base_y±0.12` 起伏 → 视觉错落不挤。XZ 用 `DISPLAY_RANGE=2.6` 圆柱，越界把目标拉回 `半径*0.6`。
- **⚠️ 抬 Y 必须先关物理（§3004 复现实证）**：库存鱼 `MakeInventoryPhysics` 带重力，`SetPosition(px, base_y>0, pz)` 下一帧被拉回 ~0（无头实测 base_y=0.93 但 dy=0.002）。修法：展示体 `e.Physics:SetActive(false)` 后再 SetPosition。关物理后实测 dy==base_y，高度分层生效。
- **朝向 180 偏移根因**：`fish_idle`（scale_o_matic twofaced 侧视帧）鱼头默认朝左，而 DST 标准公式 `atan2(-dz,dx)*RADIANS` 假设模型正面朝 +X → 差 180° → "头朝左却往右移"。修法：鱼 `facing_offset=180`；官方 fourfaced 生物（龙虾/蟹/飞虫）正面本就朝 +X，偏移 0。**别对所有实体强制 `SetTwoFaced()`**——fourfaced 生物被强制 twofaced 会朝向错乱；只有鱼用 twofaced。
- **悬浮半透明**：`AnimState:SetMultColour(1,1,1,FLOAT_ALPHA=0.62)` 世界实体有效（§2192）；服务端上色不同步客户端 → MakeDisplay + ForceSolidFish 两端都设。FLOAT 类（鱼/萤火虫/飞虫）半透明 0.62，GROUND 类（龙虾/蟹）不透明 1。
- **原生动画复用（非鱼）**：清掉 SG 后原生动画不自循环→"只会平移不动"。修法 `SetupNativeVisual`：fireflies→`swarm_loop`、lightflier→`idle_loop`、wobster/lightcrab→`idle`，全部 `PlayAnimation(anim, true)` 显式循环。不改 bank/build，只换显示位置。龙虾 land 版（`wobster_*_land` bank=lobster build=lobster_sheller）原生 idle 循环。
- **新可存物种**：`lightcrab`（发光蟹，地面，自带 Light，inventoryitem canbepickedupalive）、`lightflier`（发光飞虫，空中，fourfaced，自带 Light radius1.8）、`fireflies`（萤火虫群，空中，swarm_loop）。⚠️ 原版无可捕捉的"寄居蟹"prefab（`hermitcrab` 是 NPC 商店老板，非 inventoryitem）→ 用 lightcrab 作为"地面蟹类"代表；真寄居蟹需第三方 mod 物品才能映射。
- **验证**：lua_lint OK，dst_modtest PASS（新增类别/高度带/原生动画判定/半透明/圆柱半径断言，无头实测 dy==base_y）。版本 0.9.33→0.9.34。**视觉仍需实机确认**：朝向 180 偏移是否对准、半透明度是否合适、各层高度是否错落、原生动画是否循环。

## §140 鱼塘 v0.9.35：用户实机反馈翻转朝向、取消半透明、发光飞虫崩溃双因（2026-12-19）
- **用户反馈**：① 鱼仍倒着游（v0.9.34 的 `facing_offset=180` 恰好调反）→ 改 0；② 龙虾移动方向也反了（fourfaced 原来 0）→ 改 180；③ 不要半透明（"更不好看"）→ 所有展示生物统一 `SetMultColour(1,1,1,1)`；④ 荧光飞虫放入圈养器直接炸；⑤ 保留当前彩色 `fish_idle` 动画和圆柱体/高度分层，不重新设计。
- **朝向修正**：新增 `GetFacingOffset(prefab,is_fish)`：鱼 0、GROUND（龙虾/蟹）180、空中飞虫/萤火虫 0。角度公式仍是官方 `GetAngleToPoint` 同款 `atan2(-dz,dx)*RADIANS`，只翻转偏移。无头断言覆盖四类。
- **飞虫崩溃根因 1（LUA ERROR）**：`client_log.txt:520168` → `[string "scripts/prefabs/lightflier.lua"]:389: attempt to index field 'inventoryitem' (a nil value)`。官方 `OnEntityWake`（lightflier.lua:382-392）无条件 `inst.components.inventoryitem:IsHeld()`；展示体为压 sort 重置而移除 `inventoryitem` 后必崩。修法：`MakeDisplay` 里对展示体覆盖 `e.OnEntityWake/e.OnEntitySleep = function() end`，并取消官方任务 `_find_target_task`/`_hometask`/`flop_task`；同时移除 `formationfollower/formationleader/locomotor/homeseeker/follower/stackable/tradable/hauntable` 等飞虫专属组件，避免任务继续跑。
- **飞虫崩溃根因 2（动画名不存在）**：同一日志上一行 `Could not find anim [idle_loop] in bank [lightflier]`。解包 `anim/lightflier.zip/anim.bin` 用 4 字节长度前缀解析，动画名全集只有 `walk_pre/walk_loop/walk_pst/sleep_*/hit/death/attack_*/...`，**没有 `idle_loop`**；官方 `SGlightflier.lua:53` 的 `idle_loop` 是无效引用。修法：`SetupNativeVisual` 中 lightflier 改播官方真实存在的 `walk_loop`（fourfaced 原生飞行动画），fireflies 仍 `swarm_loop`，wobster/lightcrab 仍 `idle`。
- **顺带压制日志刷屏**：`ForceSolidFish` 的 0.2s 周期里也取消客户端副本的 `flop_task`，并在当前动画不是 `fish_idle` 时重播 `fish_idle`，避免切 bank 后残留的 `flop_pst` 覆盖彩色游动帧。
- **验证**：lua_lint OK；dst_modtest PASS（v0.9.35，新增鱼 0/龙虾 180/蟹 180/飞虫 0 朝向断言、飞虫展示体 `walk_loop` 与无 inventoryitem 断言、全不透明断言）。版本 0.9.34→0.9.35。视觉（朝向/不透明）仍需实机确认；无头不渲染。

## §141 鱼塘 v0.9.37：原生动画复用扩展物种 + 六面朝向修正 + 水面薄膜 + 飞行半径（2026-12-19）
- **用户定案**：① 发光飞虫/寄居蟹/龙虾基本没问题，但寄居蟹偶尔乱爬（方向不对）；② 鱼动画保持现状，希望看起来在池塘水里游；③ 增加蝴蝶、蜘蛛、鸟、蜜蜂、萤火虫、月蛾、胡萝卜鼠；④ **所有生物只用各自原生动画，效果一模一样，只限制活动范围；飞行生物范围可稍大**。
- **寄居蟹乱爬根因**：`lightcrab.lua:45` 和 `carrat.lua:676` 都是 `Transform:SetSixFaced()`，不是 fourfaced。v0.9.35 把 GROUND 一律 +180 导致六面朝向跳变。修法：`FACING_OFFSET` 只保留 wobster_*_land=180（用户实机确认），lightcrab/carrat/其它新生物统一 0（官方 `GetAngleToPoint` 同款角度）。
- **通用防炸**：`MakeDisplay` 在移除 `inventoryitem` 前先 `e:CancelAllPendingTasks()` + `e.worldstatewatching = nil`。官方 prefab 的 spawn 期任务（flop / fireflies `updatelight` / bee `OnWake` / carrat 等）常持有 inventoryitem 引用，清任务比逐个取消字段更彻底；之后再覆盖 `OnEntityWake/OnEntitySleep` 为空。
- **新增物种映射**：`DISPLAY_PREFABS` 增加 butterfly、moonbutterfly、bee、killerbee、carrat、spider 全家（warrior/hider/spitter/dropper/moon/healer/water）、crow、robin、robin_winter、canary、bird_mutant、bird_mutant_spitter。鸟笼机制（birdcage.lua）确认这些鸟都是 `inventoryitem.canbepickedupalive=true`，所以池塘容器用同一 `itemtestfn` 即可收录，不用复刻鸟笼 trader。
- **原生动画表（全部来自官方 anim.bin / SG）**：butterfly/moonbutterfly=`flight_cycle`、bee=`idle`、killerbee=`idle_angry`、carrat=`idle1`、bird=`flap_loop`、spider=`idle`、fireflies=`swarm_loop`、lightflier=`walk_loop`、lightcrab/wobster=`idle`。`SetupNativeVisual` 只 `PlayAnimation(anim,true)`，不改 bank/build —— 严格满足用户"效果一模一样"。
- **高度层**：新增地面 carrat/spider `{0.02,0.12}`（spider 变体走 `^spider` 兜底），空中蝴蝶/月蛾/蜜蜂/鸟 `{2.2,3.0}`；鱼仍 `{0.55,1.75}`。
- **水面薄膜（让鱼在水里）**：新增 `hh_pond_surface` prefab（与 hh_pond 同文件返回，不要列进 PrefabFiles，否则重复加载报错）。复用 `moonglasspool_tile`，`SetOrientation(OnGround)`、`LAYER_BACKGROUND` sort3、`SetMultColour(0.75,0.9,1.0,0.32)`、`SetLightOverride(0.35)`；池底 sort1、鱼 sort2、水面 sort3、人物波纹 sort4。只着色不加蒸汽/粒子。
- **活动半径**：用户要求飞行稍大 → `DISPLAY_RANGE=2.6`（地面/水中）、`AIR_RANGE=3.1`；`GetDisplayRange(prefab)` 按高度带 `band[1]>2.0` 选 AIR_RANGE。spawn 半径、目标点、越界拉回全部改用每实体 `range`，不再写死 DISPLAY_RANGE。
- **验证**：lua_lint OK；dst_modtest PASS（v0.9.37，新增 19 个物种映射、类别/高度带/原生动画、六面 offset 0、水面 prefab+sort3、飞行半径断言，8 个新物种实际入池无 LUA ERROR）。版本 0.9.35→0.9.37。无头仍有一条 spawn 期 `flop_pst` 警告，不影响最终 fish_idle。视觉（朝向、水面薄膜透明度、飞行半径观感）仍需实机确认。

## §142 鱼塘 v0.9.38：崩溃根因修正（保留 inventoryitem）+ 删虚影 + 鱼贴池面 + 侧视泳道防抖（2026-12-19）
- **用户反馈**：① 虚影盖在鱼塘上不好看（v0.9.37 的 `hh_pond_surface`）；② 鱼像萤火虫一样飞在空中，要"在池塘水里游"；③ 鱼抖得搞笑；④ 刚刚崩溃了。
- **崩溃根因（`client_log.txt:564276`）**：`[string "scripts/prefabs/fireflies.lua"]:126: attempt to index field 'inventoryitem' (a nil value)`。官方 `fireflies.lua` 的 `updatelight(inst)` 无条件访问 `inst.components.inventoryitem.owner`（第126行），由 `playerprox:SetOnPlayerNear/Far(updatelight)`（第240-241行）+ `WatchWorldState("isnight", OnIsNight)`（第246行）触发，堆栈是 `scheduler.lua OnTick` 的 `DoTaskInTime(2+rand, updatelight)`。v0.9.35~37 为压 sort 重置而移除 `inventoryitem`，玩家靠近/夜晚切换必崩。lightflier/bee/carrat 的唤醒回调同理。
- **修法（关键范式）**：**绝不为展示体移除 `inventoryitem`**。改为保留组件 + `canbepickedup=false` + `canbepickedupalive=false` + `SetOnDroppedFn(function() end)` / `SetOnPutInInventoryFn(function() end)` 空回调（防 fireflies ondropped 访问已移除的 workable）。物理已 `SetActive(false)` 不会落地 → 落地/ReturnToScene 回调不再触发 → sort 由 `ForceSolidFish` 0.2s 周期压住即可。**sort 重置不该靠删组件解决，删组件会炸官方回调**。
- **删虚影**：完全移除 `hh_pond_surface` prefab（hh_pond.lua 的 surface_fn + 注册）和 modmain 的 SpawnPrefab / onremove 清理。不再有半透明水面层。
- **鱼贴池面**：`HEIGHT_BAND.fish/pondfish/pondeel` 从 `{0.55,1.75}` 降到 `{0.06,0.26}`，配合层序在池底 tile(sort1) 之上 → 视觉上在池塘浅水层游，不再飞在空中。飞行/地面层不变。
- **鱼抖动根因**：`fish_idle` 是计重器 **twofaced 侧视帧**，原圆形 360° 游动 + 平滑转向会经过 90°/270°（背对相机）角度触发 twofaced 镜像翻面 → 视觉上"抖得搞笑"/倒游。
- **防抖修法**：鱼改走独立分支——沿固定 Z 泳道（`cz ± 0.45*range`）水平来回游，X 端点 `cx ± 0.75*range`；朝向**瞬时吸附**到 `0/180 + facing_offset`，绝不进入 90°/270° 翻面区，无平滑插值；到达端点 dist<0.25 立即掉头，避免停住像死鱼。其它生物（fourfaced 原生）保留圆形 + 平滑转向。
- **验证**：lua_lint OK；dst_modtest PASS（v0.9.38，新增"保留 inventoryitem 且不可拾取"、"surface prefab 必须不存在"、"鱼高度带浅水 <0.4"断言，全部通过）。版本 0.9.37→0.9.38。无头仍有一条 spawn 期 `flop_pst` 警告（不渲染，不影响）；实机视觉（贴池面观感、抖动是否消除、崩溃是否复现）待确认。

## §143 鱼塘 v0.9.39：鱼沉到池面以下 + 恢复整圆四方向游动 + 鱼尺寸 0.36（2026-12-19）
- **用户反馈**：① 鱼还是在鱼塘"上面"游、比龙虾还高、视觉奇怪；② 移动范围都在圆心上半部分、不往下面走、不是圆形、不向四方向游、"远离人的某个方向"；③ 鱼尺寸缩到 0.36。
- **问题1 高度**：v0.9.38 鱼带 `{0.06,0.26}` 比龙虾 `{0.02,0.12}` 高 → 鱼看着飘在龙虾上方。修法：fish/pondfish/pondeel 带改 `{0.01,0.05}`，低于龙虾上限，贴池面沉在水里。
- **问题2 四方向（v0.9.38 引入的回归）**：v0.9.38 为防 twofaced 翻面抖动，把鱼锁进"固定 Z 泳道 `lane_z=cz±0.45R` + 只沿 X 端点来回"→ 鱼汇聚到池心一条窄带、只横着飘，覆盖不了整个圆（尤其不往靠近玩家的下半圆走）。修法：删掉 lane_z/swim_sign 那套，抽 `PickCircleTarget(cx,cz,range,base_y)` 用 `a=0~2π` 全角度 + `r=0.15~0.9R` 整圆随机目标，游动/XZ 越界拉回/到达换新目标都用整圆。鱼朝向仍瞬时吸附 0/180 防翻面抖动，但加死区 `|dx| > dist*0.2` 才更新（纯 Z 移动保持原朝向，避免来回乱翻）。无头测试新增"整圆目标覆盖 4 象限各 >20 次"断言。
- **问题3 尺寸**：新增 `FISH_SCALE=0.36`（鱼单独），其它生物保持 `DISPLAY_SCALE=0.65`。MakeDisplay 里 `UseFishIdle(prefab) and FISH_SCALE or DISPLAY_SCALE`。测试断言鱼 scale=0.36。
- **测试稳定性**：无头测试 8 物种批量入池的 `TEST.After` 从 0.4s 放宽到 0.8s（0.4s 偶发 carrat 展示体未建好导致 flaky FAIL，放宽后连续两次 PASS）。
- **验证**：lua_lint OK；dst_modtest PASS ×2（v0.9.39，新增高度低于龙虾断言、4 象限覆盖断言、fish scale 0.36 断言）。版本 0.9.38→0.9.39。实机视觉（鱼是否沉在池面、四方向散布、尺寸观感）待确认。

## §144 鱼塘 v0.9.40：官方 prefab 本体 + 官方 SG/动画/声效 + FX 标记 + 鱼彩色层/半透明剪影（2026-12-19）
- 用户新口径：所有放入实体不改大小（不 SetScale）；全部复用官方动画和声效；直接把官方小动物放进鱼塘范围；不可自动拾取只标 FX；鱼要彩色，可叠半透明剪影（把剪影设半透明即可）。
- 架构：删掉旧“清 SG/brain + 脚本插值 + HEIGHT_BAND/DISPLAY_SCALE”整套。每件容器物品 SpawnPrefab 官方原版 prefab（海鱼 `_inv` 去后缀用活体；wobster 用 land 版；其余本体）。加 FX/NOCLICK/NOBLOCK/notarget/untrappable；保留 inventoryitem 但 canbepickedup/alive=false（`FX` 已被 playercontroller TARGET_EXCLUDE_TAGS/PICKUP_TARGET_EXCLUDE_TAGS 排除，是防拾取主保证）；health:SetInvincible；perishable:StopPerishing；sleeper 睡/醒测试改 false/true；workable:SetWorkable(false)；combat:SetDefaultDamage(0)；移除 trader/periodicspawner/sanityaura/halloweenmoonmutable/occupier/propagator/acidinfusible/homeseeker/formationfollower/formationleader；取消 flop/_find_target/_hometask/_gas*/_spread_stats/_planted_ruffle/_fadetask/_disableworktask/remove_task。
- 官方 SG 保留（动画+时间轴音效全照常）：限界小脑 `GLOBAL.Class(GLOBAL.Brain)` + `Wander(inst, home_fn, max_fn, times, nil,nil,nil,{wander_dist=fn,should_run=false})`，用官方 locomotor 驱动 → SG 收到 locomote 播 walk/idle/run（lightcrab 走路 loop 声/idle2/3 声、wobster land 跑动脚步、carrat emerge/脚步、spider walk 声、lightflier 嗡鸣循环等）。海鱼官方 pathcaps {allowocean,ignoreLand} 会让 Wander 走 FindSwimmableOffset（陆地无点）→ 展示体 `locomotor.pathcaps=nil`。边界守卫 0.5s 超 1.15R 拉回 0.75R。
- 鸟（crow/robin/robin_winter/canary）：SGbird 自带 idle→随机 idle/switch/peck/hop/flyaway/caw（官方自播 + chirp/takeoff 声）；`SetBrain(nil)` + 包 `e.sg.GoToState` 把 flyaway 改成 hop 防飞走，0.35s 周期补回 NOCLICK/NOBLOCK（glide onexit 会摘）并近边界转向池心。bird_mutant/spitter 仍走小脑（SGbird_mutant walk/glide）。
- 萤火虫无 SG/brain/locomotor：RemoveAllEventCallbacks + 删 playerprox + 取消 _fadetask + Light:EnableClientModulation(false):SetIntensity(.5):Enable(true) + PlayAnimation("swarm_loop",true) 常亮（官方 updatelight 在玩家近/白天会淡出，展示体不要）。
- 鱼彩色（用户方案：彩色 + 半透明剪影）：
  - A=官方活体鱼本体：SGoceanfish/brain 保留（idle_loop/walk/run + breach 水花），修 OnEntitySleep 删鱼（SetCanSleep(false)+覆盖 Wake/Sleep）；删 oceanfishable/herdmember/weighable/eater/knownlocations/timer/firedetector/wateryprotection；Light:Enable(true)（太阳鱼发光）；层 `LAYER_WORLD_BACKGROUND(5)` sort0（彩色层上方、人物下方）；`AnimState:SetSymbolMultColour(水下剪影符号,1,1,1,0.45)` 设半透明（small: smol_head_water/smol_bod_water/smol_fin_water/smol_fin_back_water/smol_tail_water；medium: shoal_head/shoal_body/shoal_fin）；jumping 状态恢复 alpha1 且不抢官方 LAYER_WORLD。
  - B=彩色层 `hh_pond_fishfx`（同 hh_pond.lua 返回，PrefabFiles 仍只写 hh_pond）：bank/build=scale_o_matic + `AddOverrideBuild(真实鱼 build)` + HideSymbol 计重器底座符号 + PlayAnimation("fish_idle",true)、TwoFaced、LAYER_BACKGROUND+sort2；0.05s 跟随 A 位置/朝向。淡水域 pondfish/pondeel 只有库存版，直接用 B(build=fish/eel) + 脚本缓慢圆形漂移。
- 踩坑（实测）：
  - `birdspawner/butterflyspawner:StopTracking` 会恢复记录的旧 persists → **persists=false 必须在 StopTracking 之后最后再设**。
  - `SGwobsterland` 落地 on_landed→stunned 5s，onenter 把 `inventoryitem.canbepickedup=true`；FX 标签才是防拾取保证，另加 0.1s 周期锁 canbepickedup/alive=false 兜底。
  - 无头测试鱼塘要放真实陆地（原点可能是海/虚空，carrat 等带 drownable 生物会被官方移除 → display invalid）。
- 验证：lua_lint OK；dst_modtest 两批全 PASS（第一批 14 种、第二批满格 20 种，覆盖全部映射物种；无 LUA ERROR / 无 Could not find anim；断言 FX/scale=1（官方 spider_moon 1.25）/persists=false/官方 SG+brain/半透明 alpha/鱼彩色层跟随/限界移动/取出清理）。版本 0.9.39→0.9.40。⚠️ 无头不渲染，剪影半透明观感与整体实机效果待用户截图确认。

## §145 鱼塘 v0.9.41：去掉剪影双影，彩色鱼身回到池内原位（官方活鱼就地换色 + 自制居中资源）（2026-12-19）
- **用户反馈（截图）**：池里有水下剪影（官方活鱼本体在池塘位置），上面又飘着彩色鱼身（计重器 fish_idle 层）——只要彩色鱼身，且位置要在剪影处（池内）。
- **根因**：`scale_o_matic fish_idle` 帧内鱼符号矩阵平移 ty≈-333（动画坐标 1/100 世界单位，负 y = 画面向上），鱼被画在实体原点上方 ~3.3 单位 → 彩色层整体飘到池塘外；官方活鱼本体渲染成半透明剪影留在池内 → 双影。
- **新方案（不再叠层，单个官方活鱼实体就地彩色）**：
  - 官方活鱼本体保留官方 SG/brain/动画/音效，层 `LAYER_BACKGROUND` sort2（池底1之上、人物6之下），LightOverride(1)，太阳鱼 Light 保持开启；0.2s 周期固化层/排序/OverrideSymbol（jumping 即官方 breach 跃出时让官方自己抬 LAYER_WORLD 不抢）。移除 `_hh_color_fx` 彩色跟随层与 `SetSymbolMultColour` 剪影半透明整套。
  - **小鱼（oceanfish_small_N）**：运行时 `AnimState:OverrideSymbol(slot, build, color)` 把 5 个 `*_water` 剪影槽换成本 build 彩色符号；build 缺彩色件时跨 build 借（`SMALL_FISH_COLOR_SYMS`：small_6 缺 fin→借 oceanfish_small_9.smol_fin（2帧 0/1）；small_7 缺 fin_back、small_8 只有 head/bod→借 oceanfish_small_1；Assets 显式加 oceanfish_small_1.zip / oceanfish_small_9.zip）。
  - **中鱼（oceanfish_medium_N）**：官方 idle_loop/walk_loop 帧引用的是 build 里的 BLUE 剪影帧（同一符号的多帧 UV），OverrideSymbol 换不了；改为 `SetBuild("hh_fish_medium_N")` — mod 生成的彩色帧 build（`tools/animation/hh_fish_assets_gen.py`：解析 build.bin，把每个符号的 BLUE 帧顶点/bbox 替换为同符号 bbox 最近的彩色帧，build 改名 hh_fish_medium_N；zip 条目 `build.bin + atlas-0.9.tex(官方图集原名)`）。离线渲染验证：idle_loop frame 渲染出居中彩色整鱼，位置/大小与官方剪影一致。
  - **淡水鱼/鳗（pondfish/pondeel）**：官方只有库存版；保留 `hh_pond_fishfx`(scale_o_matic fish_idle+AddOverrideBuild fish/eel)，但 bank 换成 mod 生成 `hh_fish_swim`（同 generator：取 scale_o_matic anim.bin 的 fish_idle 帧，按 smol_/shoal_/fish_/eel_ 四组各自减均值平移 (tx,ty) 使鱼群居中到原点，bank 改名 hh_fish_swim=Klei strhash('hh_fish_swim')，只留 fish_idle 并裁剪 hash 表）。鱼身大小与官方动画尺度一致（fish_idle 矩阵均值 scale 0.99/0.78/0.80/0.71 ≈ 官方 idle_loop 0.97/0.82）。
- **资产/工具**：`实验代码/anim/hh_fish_medium_1..9.zip` + `hh_fish_swim.zip`（共 ~840KB）；生成器 `tools/animation/hh_fish_assets_gen.py`（含 build/anim 二进制解析+序列化，roundtrip 字节一致校验；DXT5 解码采样判彩色/剪影帧）。`Assets` 在 modmain 顶层全部注册（10 个 zip + oceanfish_small_1/9、fish/eel/scale_o_matic）。
- **踩坑**：mod 生成的 build zip 内图集条目名必须与 build.bin 的 atlases 字段逐字一致（官方条目与字段均为 `atlas-0.tex`）；曾误写 `atlas-0.9.tex` 导致启动日志刷 `Material file failed to load: <zip>:<build>'s atlas-0.9.tex`，照抄官方 zip 条目名即无警告。
- **验证**：lua_lint OK；dst_modtest 两批全 PASS（small_8/medium_1 断言彩色模式/换 build/无叠层/无剪影字段/层 sort2/scale1；日志无 LUA ERROR、无 Material failed、无 Could not find anim/build）。测试辅助：鱼塘测试点须选四周 3.6 半径都非海的陆地点（否则靠岸生成物落水被官方移除→display invalid flaky）。版本 0.9.40→0.9.41。离线渲染预览图见 `.workbuddy/tmp/animinspect/`（非交付物）。

## §146 鱼塘 v0.9.42：中鱼贴图错位根因与修正（官方 fish_idle 彩色组装帧跟随本体）（2026-12-19）
- **用户反馈**：花锦鲤（海鱼 medium_6）等大部分中大型鱼贴图对应错误（拼出来的鱼身错位/怪形），动画正常；小鱼正常。
- **根因**：官方 `oceanfish_medium_N` build 的 `shoal_head/shoal_body/shoal_fin` 同一符号内混放两套帧：水下 `idle_loop/walk_loop/run_loop` 只引用 BLUE 剪影帧（如 head8、body17、fin7/12、body12、fin3），离水/跃出才用彩色帧；两套帧不是同姿态一一对应（彩色帧是 breach/flop 姿态，bbox/朝向/部件比例都不同）。v0.9.41 把蓝色帧按 bbox 最近替换成彩色帧 → 姿态错配（medium_6/7 最明显），并非贴图/UV 错。且 medium_6/7/8 连 head 23/24 帧都缺省，官方静帧实际只靠 head8。
- **修正（不再改 build 帧）**：
  - 中鱼仍生成官方活体 prefab，但本体仅保留 SG/brain/locomotor/声效/光照，用 `AnimState:HideSymbol("shoal_head"/"shoal_body"/"shoal_fin")` 隐藏剪影渲染（0.2s 周期再压一次）。
  - 复用官方计重器 `scale_o_matic` 的 `fish_idle` 彩色组装帧（元素引用彩色帧：shoal_head 17/3/18、body 18/7、fin 6/11/8；40 帧轻微摆动），用已有的居中 bank `hh_fish_swim` + `AddOverrideBuild(oceanfish_medium_N)` 生成 `hh_pond_fishfx`，0.05s 跟随本体位置/朝向，`LAYER_BACKGROUND` sort2。视觉=官方彩色鱼身，无剪影/双影，实体 scale=1。
  - 删除 9 个 `实验代码/anim/hh_fish_medium_*.zip` 与生成器中 medium build 分支（生成器现在只产 `hh_fish_swim.zip`）。
- **验证**：离线渲染 medium_1..9 `fish_idle` 全部为完整彩色鱼（花锦鲤/金锦鲤/暹罗斗鱼等无误）；lua_lint OK；dst_modtest 两批 PASS，无 LUA ERROR / Material failed / 缺动画警告；断言中鱼保留官方 build、fx 为 hh_pond_fishfx+fish_idle+真实 build override、层/sort/scale/跟随位置、清理。版本 0.9.41→0.9.42。
- **渲染工具注意**：本机离线渲染 unzip 的 ktex 采样时 UV 的 v 直接用 `y=int(v*h)`（不翻转），翻转会把某些帧采到蓝色剪影区导致误判。

## §147 鱼塘 v0.9.43：萤火虫 playerprox 崩溃修复（v0.9.41 实机日志 fireflies.lua:126）（2026-12-19）
- **日志**：client_log.txt v0.9.41 会话 `[06:28:56] scripts/prefabs/fireflies.lua:126: attempt to index field 'playerprox' (a nil value)`，栈：`fireflies.lua:125-131 updatelight` ← scheduler（创建时 `OnIsNight` 的 `DoTaskInTime(2+random, updatelight)` 残留，夜晚时访问 `inst.components.playerprox`）。
- **根因**：v0.9.41 `SetupFireflies` 为“常亮”`RemoveComponent("playerprox")`，但官方 `updatelight` 的延迟任务/回调仍会执行并访问 `components.playerprox`；夜晚触发即崩。
- **修复（v0.9.43）**：`SetupFireflies` **保留 playerprox 组件**（`SetOnPlayerNear(nil)`/`SetOnPlayerFar(nil)`/`prox:Stop()`，只留可安全调用的 `IsPlayerClose()`）；同时在 0.25s 周期守卫里：取消 `_fadetask/_disableworktask`、`Light:EnableClientModulation(false):SetIntensity(0.5):Enable(true)`、动画非 `swarm_loop` 则重播、`workable:SetWorkable(false)`、补回 `NOCLICK`。这样即使官方残留 `updatelight` 执行 fadein/fadeout，也不会崩、且被压回常亮不可工作。
- **验证**：lua_lint OK；dst_modtest 主测试 PASS（新增断言 playerprox 保留/回调为 nil/IsPlayerClose 可调用/inventoryitem.owner 可读/Light enabled；并模拟 fadeout：播 swarm_pst + Light off + workable true + 摘 NOCLICK，0.5s 后守卫恢复 swarm_loop/Light/workable=false/NOCLICK）；第二批 PASS（偶发 spider_dropper 出生过远 3.548>3.51，重跑 PASS，非本次改动）；日志无 LUA ERROR。版本 0.9.42→0.9.43。

## §148 鱼塘 v0.9.44：鱼身叠淡蓝半透明水下滤镜（SetMultColour 乘色+alpha）（2026-12-19）
- 用户要求：彩色鱼再叠一层半透明，有在水里的感觉。
- 实现：`FISH_WATER_TINT = {0.70, 0.86, 1.0, 0.80}`，`ApplyFishWaterTint(AnimState)` 调 `SetMultColour(r,g,b,a)`（世界实体 AnimState 的 alpha 真实生效：颜色乘上冷蓝色 + 20% 透明，池底透出、无第二个实体/无重影/无需同步动画）。
  - 覆盖三处：`SetupOceanFish` 对本体的设置与 0.2s 固化任务（小鱼本体直接用）、`SetupFishFx`（中鱼彩色 fx 与淡水鱼/鳗 fx 共用）。
  - 对外导出 `GLOBAL.HH_POND.FISH_WATER_TINT` 便于测试/微调；想更淡/更浓只改这一个表。
- 验证：`GetMultColour()` 返回 4 值（r,g,b,a）可读；lua_lint OK；dst_modtest 两批 PASS（断言 tint 冷蓝且 0<a<1，小鱼本体、中鱼 fx、淡水鱼 fx 的 GetMultColour 与 tint 一致）；日志无 LUA ERROR。版本 0.9.43→0.9.44。

## §149 鱼塘 v0.9.45：池塘整体放大 1 倍（2 倍尺寸），活动范围/摆放/灯光同步（2026-12-19）
- 用户：鱼塘直接放大1倍，鱼活动范围更大更舒展。
- 改动：
  - `hh_pond.lua`：`POND_SCALE=2`，prefab fn 里 `inst.Transform:SetScale(2,2,2)`（AddTransform 后、SetPristine 前，双端生效）；`Light:SetRadius(0.9*2=1.8)`；`_dd_rad.placer=4.6*2=9.2`；`SetDeploySmartRadius(2*2=4)`；池底 AnimState 不变（自然放大贴图）。鱼/小动物实体**不 SetScale**（仍 1，官方 spider_moon 1.25 原样）。
  - `modmain.lua`：`POND_SCALE=2`；`DISPLAY_RANGE=2.6*2=5.2`、`AIR_RANGE=3.1*2=6.2`（生成半径/游动距/边界守卫/鸟转向全按 range 比例自动放大）；`POND_PLACE_RADIUS=4.6*2=9.2`；`AddPrefabPostInit("hh_pond_placer")` 把摆放预览同步 `Transform:SetScale(2,2,2)`；导出 `POND_SCALE/POND_PLACE_RADIUS`。
- 验证：lua_lint OK；dst_modtest 两批 PASS（新增 pond scale=2、_dd_rad=9.2、placer scale=2、DISPLAY_RANGE=5.2/AIR_RANGE=6.2/POND_PLACE_RADIUS=9.2 断言；测试找陆地净空 3.6→7.2 以适配大摆放尺寸；生物 scale=1/1.25 断言保持；日志无 LUA ERROR）。版本 0.9.44→0.9.45。

## §150 鱼塘 v0.9.46：池塘 1.5 倍、蒙版加强、扇区分散巡游、触边自然走回（2026-12-19/20）
- 用户：贴图范围太大改原版与2倍的中间值；鱼游动分散点；叠加蒙版再强一点；发光飞虫/发光蟹触边瞬移改为复用动画自然往回。
- 改动：
  - `POND_SCALE=1.5`（hh_pond.lua 与 modmain）：池塘 Transform scale 1.5、Light 1.35、_dd_rad.placer=6.9、DeploySmartRadius 3、摆放预览 scale1.5；`DISPLAY_RANGE=3.9`、`AIR_RANGE=4.65`、`POND_PLACE_RADIUS=6.9`。
  - 蒙版加强：`FISH_WATER_TINT = {0.52, 0.76, 1.0, 0.64}`（更蓝更透，覆盖小鱼本体/中鱼 fx/淡水鱼 fx）。
  - 分散巡游：展示体按 pond `_hh_display_slot` 递增取黄金角扇区 `GetSectorAnchor`（角度 slot*2.39996+0.55，半径 0.46~0.70R，出生 jitter ±0.06R）；每条 `_hh_home`=扇区锚点，Wander 局部范围 `_hh_range=range*0.36`、`_hh_wander_dist=range*0.28`；淡水鱼 drift 围绕扇区锚点局部游（半径 0.06~0.30R，夹在 0.86R）；小鸟/萤火虫出生位置同样黄金角分散。
  - 触边自然返回：`SetupBoundaryGuard` 删去 `Physics:Teleport`+硬转向；每 0.35s 检查，出 `range*1.02` 时 `locomotor:GoToPoint(Vector3(扇区锚点/最多0.72R), nil, false)`，1.4s 冷却；官方 SG 收 locomote 播 walk/run 动画与音效（lightflier/SGlightflier AddWalkStates、lightcrab/SGlightcrab AddWalkStates+脚步循环）自然走回。
- 验证：lua_lint OK；dst_modtest 三套全 PASS：主测试（新增 1.5x 缩放/范围/摆放、扇区锚点覆盖池塘四象限断言）、边界专项 test4（把发光蟹/发光飞虫挪到 1.10R：0.12s 后仍在 >1.02R 不瞬移；1.3s 后自然走回 <1.10R-0.05）、第二批全物种；日志无 LUA ERROR。版本 0.9.45→0.9.46。

## §151 鱼塘 v0.9.47：活动范围扩大（5.25/5.85）、鱼蒙版减透明（alpha 0.64→0.76）（2026-12-20）
- 用户（截图：1.5x 池塘约 6 地皮，鱼挤在池心、太透明）：贴图大小保持；鱼别太透明；鱼和其他生物活动范围太小。
- 改动（modmain）：
  - `DISPLAY_RANGE = 3.5 * POND_SCALE = 5.25`、`AIR_RANGE = 3.9 * POND_SCALE = 5.85`（原先 3.9/4.65），贴近池水内缘；边界守卫/生成/巡游/鸟转向都按 range 自动放大。
  - `FISH_WATER_TINT` 蓝调乘色保持 {0.52,0.76,1.0}，alpha 0.64→**0.76**（减少透底，仍保留半透明水下蒙版）。
  - 扇区锚点半径 0.46+0.24x → **0.42+0.32x**（0.42~0.74R），出生 jitter 0.06R→0.05R；Wander 局部 `_hh_range=0.36R→0.32R`、`_hh_wander_dist=0.28R→0.24R`（绝对距离随 R 增大：局部 1.68 / 步长 1.26），鱼分布更靠池子外圈并覆盖全池。
- 验证：lua_lint OK；dst_modtest 主测试/边界 test4/第二批全 PASS（范围数值 5.25/5.85、tint alpha>=0.70、四象限锚点、触边自然走回）；日志无 LUA ERROR。版本 0.9.46→0.9.47。
