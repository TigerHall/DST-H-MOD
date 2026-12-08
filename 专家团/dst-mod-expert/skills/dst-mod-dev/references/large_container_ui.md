# 大容量容器 UI 与可拖动面板：完整实现流程

> 来源：hslot 月眼仓库 v3.8.x 实战（2026-11-21）。
> 适用：把官方容器（numslots > 20）换成「类制作栏」滚动列表 + 可拖动面板。
> 关联踩坑：pitfalls #63（Widget 无 DoTaskInTime）/ #64（锚点换算出画面）/ #65（拖动抖动）。

## 0. 三种扩容路线（先选对路线）

| 路线 | 做法 | 评价 |
|------|------|------|
| A 静态抬池（本项目） | `containers.MAXITEMSLOTS = 160`，官方真容器 + 换 UI | ✅ 推荐：原版交互全保留、零 RPC |
| B 动态扩池 + 翻页 | hook `InitializeSlots` + 轮转 slots（workshop-936440913） | ❌ 搬真实物品、多人竞态、700 行 classified 补丁 |
| C 假容器 | FakeContainer/FakeItem + JSON/RPC（简易存储） | 适合跨箱聚合，但 13+ RPC 胶水 |

三者共同硬门槛：`container_classified._itemspool`（net_entity 池）默认只建 20 个，
必须在任何 container_classified 生成前（两端、文件顶层）抬高，事后补无效。

## 1. 容器侧（真容器）

```lua
-- prefabs/hslot_container.lua 顶层（两端都执行！）
local containers = require("containers")
containers.MAXITEMSLOTS = math.max(containers.MAXITEMSLOTS, 160)

-- params 注册：numslots 用真实容量，slotpos 只留少量占位
params.hslot_container = {
  widget = { numslots = 160, slotpos = { /* 16 个占位 */ },
             animbank = "ui_boat_ancient_4x4", animbuild = "...",
             pos = Vector3(-350,240,0) },
  type = "hslot_type",  -- 四个仓库共用 type → 官方 Open 里同 type 自动互斥
}
```

⚠️ 不要用 `type="chest"`：`inventory.lua:1921 CloseAllChestContainers` 会连带关掉。

## 2. UI 换皮（劫持 ContainerWidget.Open）

`AddClassPostConstruct("widgets/containerwidget")`，在 `Open` 里：

1. 判断 `VAULT_THEMES[container.prefab]` 命中 → 是我们的仓库
2. **绝不 `self:Hide()` 官方 ContainerWidget**（`inventory_replica.lua:349 GetOpenContainers()` 靠
   `widget.inst.entity:IsVisible()` 判断容器打开；藏了 → Shift+左键转移、制作材料识别全失效）
   → 正解：**只藏内容**（bgimage/bganim/button/inv 各自 Hide），widget 本身保持可见
3. `KillHslotList(self)` 销毁旧面板（Widget:Kill 不调 OnDestroy，要手动调）
4. 建 `HslotVaultList` 挂到 `hslot_vault_root`

## 3. 挂载点与缩放链（最容易错）

```
controls.containerroot.parent   ← 外层：有 MIDDLE 锚点 + SCALEMODE_PROPORTIONAL
  └─ hslot_vault_root           ← 我们：SetScale(GetHUDScale())，hook SetHUDSize 跟随
       └─ HslotVaultList        ← 面板：不设锚点、不缩放（0,0=屏幕中心）
            ├─ frame (RectangleWindow 680×420)
            ├─ filter/info/line
            ├─ gridroot           ← 只这一层 SetScale(0.6)
            │    └─ ScrollingGrid
            └─ 底部按钮
```

- 面板自身**不设** SetHAnchor/SetVAnchor（设了会在 4K 下按不同基准缩放 → 面板偏小一半）
- 面板自身**不缩放**；分辨率自适应交给 `hslot_vault_root` 的 GetHUDScale
- 只有 `gridroot` 缩 `GRID_SCALE=0.6`（对齐简存 terminalwidget.lua:813-816）

## 4. 滚动网格参数（peek 的坑，务必看清）

```lua
self.gridroot:SetScale(0.6)
self.gridroot:SetPosition(0, GRID_Y)   -- 按 peek 补偿，见下
TEMPLATES.ScrollingGrid({}, {
  widget_width = 80, widget_height = 80,
  num_visible_rows = 6, num_columns = 10,
  peek_height = 0,     -- ⭐ 严格 6 行就设 0；想留"第7行"露一点才用正值
  scrollbar_offset = 8, scrollbar_height_offset = -50, end_offset = 1,
  item_ctor_fn = ..., apply_fn = ...,
})
```

⚠️ **`peek_percent` 会覆盖 `peek_height`**（`templates.lua:1970`）：
```lua
if opts.peek_percent then peek_height = opts.widget_height * opts.peek_percent end
```
简存写了 `peek_percent=1 + peek_height=-5`，但简存用的是自己的 TrueScrollList 拷贝；
在官方 `TEMPLATES.ScrollingGrid` 里照抄这组参数 → 实际 peek=80（整整一行）→
**6 行可见 + 1 行 peek = 视觉 7 行**，最后一行压住底部按钮。**要严格 N 行就只传 `peek_height=0`，绝不传 peek_percent。**

`templates.lua:1996`：`grid:SetPosition(..., widget_height*(rows-1)/2 + peek_height/2)`——
peek 直接决定网格 y 偏移。若把 peek 从 80 改成 0，grid 上移 `(80/2)×0.6=24px`；
要"第一行不动"就把 `GRID_Y` 补偿 +24（本项目 -30 → -6）。改 peek 必须同步算 GRID_Y。

横向收窄面板时：面板宽 = 列数×80×0.6 + 40（两侧各溢出 20）；筛选起始 x、数量文字 x、
分隔线宽都要同步内收，否则元素跑出面板。

格子用官方 `InvSlot`（不是 ItemTile——官方 ItemTile 空格会索引 nil 崩）：
空格 `SetTile(nil)` 安全，点击/右键/拖入全走原版逻辑，零 RPC。
`cell.slot.num = data.slot` 即使空格也要留槽位号（否则拖不进去）。

## 5. 拖动（坐标换算 + 防抖，两个独立坑）

### 5.1 坐标换算：world_scale 动态测量（锚点无关）

面板挂在 `containerroot.parent` 后，抄「UI拖拽缩放」的按 anchor 手算屏幕偏移会失效
（IsMouseOverPanel 恒 false，右键/中键被吞且不报错）。改用简存 terminalwidget.lua:967-993：

```lua
function Panel:RefreshWorldScale()
  local p = self:GetPosition()
  local w0 = self:GetWorldPosition()
  self:SetPosition(p + Vector3(10,10,0))
  local w1 = self:GetWorldPosition()
  self:SetPosition(p)
  local dx, dy = w1.x-w0.x, w1.y-w0.y
  self._world_scale = Vector3((dx~=0) and 10/dx or 1, (dy~=0) and 10/dy or 1, 1)
end
function Panel:GetMouseLocal(mouse_pos)
  local m = mouse_pos or TheInput:GetScreenPosition()  -- 一个 Vector3！不是两个数字
  local w = self:GetWorldPosition()
  return Vector3((m.x-w.x)*self._world_scale.x, (m.y-w.y)*self._world_scale.y, 0)
end
```

### 5.2 防抖：只用起始快照差值（别在 move 里读实时世界坐标）

move 回调里每次 `GetWorldPosition()` 会读到刚 `SetPosition` 的值（同帧矩阵未刷新）→ 抖动。
照搬能力勋章 medal_globalfn.lua:540-568：

```lua
function Panel:StartDrag()
  local m = TheInput:GetScreenPosition()
  self._m_start = Vector3(m.x, m.y, 0)   -- 鼠标起始
  local p = self:GetPosition()
  self._p_start = Vector3(p.x, p.y, p.z) -- 面板起始
  self._draghandler = TheInput:AddMoveHandler(function(x, y)
    if not TheInput:IsMouseDown(MOUSEBUTTON_RIGHT) then self:EndDrag(); return end
    local s = self._world_scale
    self:SetPosition(self._p_start.x + (x-self._m_start.x)*s.x,
                     self._p_start.y + (y-self._m_start.y)*s.y, 0)
  end)
end
```

### 5.3 命中判定必须与 GetMouseLocal 的语义一致（最易漏的中键 bug）

`GetMouseLocal()` 返回的是「鼠标相对面板中心的偏移」（面板中心=原点，见 5.1），
**不是**旧版的父级绝对坐标。因此命中判定直接用 `abs(loc.x)`，**绝不能再减 `self:GetPosition()`**：

```lua
function Panel:IsMouseOverPanel()
  local loc = self:GetMouseLocal()   -- 相对面板中心的偏移
  return math.abs(loc.x) <= PANEL_W/2 and math.abs(loc.y) <= PANEL_H/2
end
function Panel:IsMouseOverGrid()
  local loc = self:GetMouseLocal()
  return math.abs(loc.x - GRID_CX) <= (GRID_W/2)*GRID_SCALE
     and math.abs(loc.y - GRID_Y) <= (GRID_H/2)*GRID_SCALE
end
```

⚠️ 若残留 `abs(loc.x - self:GetPosition().x)`，面板居中(pos≈0)时碰巧对，
拖到右上角(pos=+300,+200)后命中区整体反推到左上 → 中键/右键只有特定角落响应，
表象像"负数问题"，实为**偏移重复相减**。**改任何坐标函数的返回语义，都要 grep 全部调用方核对。**

### 5.4 中键复位独立于命中判定

中键是"面板开着就该生效"的全局操作，**不要套 `IsMouseOverPanel()` 门禁**——
否则鼠标稍出面板就失效，还会把命中判定的 bug 传导过来。`AddMouseButtonHandler` 里
中键分支放在判定之前；右键拖动才要求命中：

```lua
TheInput:AddMouseButtonHandler(function(button, down)
  if button == MOUSEBUTTON_MIDDLE and down then self:ResetToDefaultPos(); return end
  if button == MOUSEBUTTON_RIGHT and down then
    if self:IsMouseOverPanel() then self:StartDrag(button) end
  elseif self._drag_button == button then self:EndDrag() end
end)
```

OnDestroy 里 Remove handler + 清事件/定时器。

## 6. 出画面自动回中心

测试存档的旧偏移可能把面板拖出屏幕（打开后完全看不见）。加：

```lua
function Panel:IsCenterOffScreen()
  local w = self:GetWorldPosition()
  local sw, sh = TheSim:GetScreenSize()
  return w.x < -20 or w.x > sw+20 or w.y < -20 or w.y > sh+20
end
```

两个检测时机（**不在 move 里**，否则又抖）：
- 打开首帧：`OnUpdate` 里 `_pos_applied` 首次分支，`self.inst:DoTaskInTime(0, ...)` 延迟 1 帧（等矩阵刷新）
- 松手时：EndDrag 里

命中就 `ResetToDefaultPos()`（偏移清零 + ApplyPos(true) 补间回中心 + 写盘）。

## 7. 刷新与清理

- 事件：`container_inst:ListenForEvent("itemget"/"itemlose"/"refresh")` → QueueRefresh（0.12s 合帧）
- 合并堆叠不推 itemget（container.lua:494/511 直接 return）→ `OnUpdate` 里 0.3s 轮询
  `ContainerSignature()`（物品数×100003 + 堆叠总量签名）
- 多玩家同时打开：口袋容器是世界单例，A 放入时 B 也收到 itemget → 只有本地玩家背包刚失物
  （`ThePlayer:ListenForEvent("itemlose")`）才滚动到对应格，避免跟随别人的操作乱跳
- OnDestroy：`_mousebtn:Remove()`、`_draghandler:Remove()`、StopFlash/StopCellFlash、
  移除所有 ListenForEvent、`_refreshtask:Cancel()`、`active_list = nil`

## 8. 版本管理铁律

改 modinfo.lua 必升版本；AI 改动一律三段式只递增第三段（3.8.7 → 3.8.8）。
两段式只由用户手动收尾。

---

## 9. 位置状态机（2026-11-21 定稿）

面板位置**只有一个状态变量** `_offset`（用户拖动偏移，按容器 key 存盘），
默认位置恒为屏幕正中 (0,0)。所有移动都是它的函数：

| 触发 | 动作 | 是否改 _offset |
|------|------|----------------|
| 打开面板 | ctor `ApplyPos()` + 首帧兜底 `ApplyPos()` | 否（读盘） |
| 异步读盘命中 | `_offset = saved` + `ApplyPos()` | 否（赋值） |
| 右键拖动 move | `SetPosition(p_start + delta×world_scale)` | 否（实时） |
| 松手 EndDrag | `_offset = pos - (0,0)` + 写盘 | **是** |
| 中键 ResetToDefaultPos | `_offset=0` + `ApplyPos(true)` + 写盘，**无命中门禁**（开着就响应） | **是（清零）** |
| 出画面 EnsureCenterOnScreen | 调 ResetToDefaultPos | 是（清零） |

⚠️ **不要再引入第二个位置变量**（如"制作栏开时 +260 让位"）。hslot 曾这样做：
`DefaultPos()` 按 `IsCraftingOpen()` 在 0↔260 跳，OpenCrafting/CloseCrafting hook 的
`ApplyPos(true)` 与中键复位的 `ApplyPos(true)` 互相打断，制作栏开着时中键"复位"到 260
而非中心 → 用户感知为复位失效。v3.8.9 删除整套让位 hook，`DefaultPos()` 恒返回 (0,0)，
中键永远回正中。**位置状态越单一，越不容易出竞态。**
