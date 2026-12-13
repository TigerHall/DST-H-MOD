# hslot 客机取物掉帧：下一步优化方案

> 日期：2026-12-13
> 现状：hslot 5.9.1（工坊 6.0），A+B+C 已生效；客机取物仍掉帧
> 目标：先出方案，确认后再动手

---

## 一、先纠正一个误判

上一轮我用 `scroll-open ctor=0.00ms` 得出"UI 层已排除、瓶颈在 netvar"——这个推论不成立：`ctor` 测的是**打开面板**的耗时，不是**取物**那一刻。真正能证明取物 UI 路径快的是 `[B] 增量移除 1778 次 / 全量 0 次`，但它没有计时。所以取物帧时间去哪了，目前仍未测准。

---

## 二、调研澄清：简存的"高性能模式"是假开关

- 简存 `modinfo.lua:125-145` 有 `performance`（高性能模式，默认启用，"100+ 容器不卡"）
- 两版源码（工坊 26.02.11 / DST-learn 旧版）全局 grep：`performance` **只在 modinfo.lua 出现**
- `modmain.lua` 只读 `wirelessterminal` / `linkradius` / `tech2`，**从不 `GetModConfigData("performance")`**
- 结论：没有代码分支，关不掉也调不了；"高性能"是假容器架构的固有属性，无可抄开关
- 用户实测：简存也掉帧，只是更轻 → 掉帧是 DST 引擎/网络层固有开销，假容器只能减轻不能根治

---

## 三、新发现：取物有两条路径，第二条没拦

一次取物，客户端其实并行跑两套回调：

| 路径 | 实现 | 现状 |
|---|---|---|
| 一、我们 | `HslotVaultList.onitemlose` → `_IncrementalRemove` → 刷 1 个 cell | A+B+C 已优化，实测 1778 次全命中 |
| 二、官方 | `ContainerWidget:OnItemLose` → `self.inv[slot]:SetTile(nil)`；`OnItemGet` → `ItemTile(item)` 新建 + 飞入动画 + `RefreshButton` | **未拦，仍在跑** |

关键点：

- `hslot_container.lua:89-94` 的 `slotpos` 是满 **160 个**真实坐标（5.5.7 性能测试版留下的），官方 ContainerWidget 会建 160 个 InvSlot
- `HideContents` 只 Hide 可见性，**不摘事件回调**——官方格子藏了，但回调还在跑
- modmain 只 hook 了 `Refresh`（:3314），**没有 hook `OnItemGet` / `OnItemLose`**
- 已核实：整理走服务端 RPC `DoWidgetButtonAction`，**不依赖客户端这两个回调推进** → 拦掉不影响整理

---

## 四、方案（按性价比排序，建议先做 P0+P1）

### P0：拦掉官方 ContainerWidget 的 OnItemGet / OnItemLose（推荐，改动最小）

**做法**：在 `modmain.lua` 的 `AddClassPostConstruct("widgets/containerwidget")` 里，对 `VAULT_THEMES[self.container.prefab] ~= nil` 的容器：

```lua
-- 官方格子已全部隐藏，OnItemGet/OnItemLose 的 SetTile/飞入动画纯属空转
-- 拦掉它们，取物只剩我们的一条路径
local oldOnItemGet = self.OnItemGet
local oldOnItemLose = self.OnItemLose
local function isVault(self)
  return self.container ~= nil and VAULT_THEMES[self.container.prefab] ~= nil
end
self.OnItemGet = function(w, data)
  if isVault(w) then return end
  return oldOnItemGet(w, data)
end
self.OnItemLose = function(w, data)
  if isVault(w) then return end
  return oldOnItemLose(w, data)
end
```

**注意**：事件回调是构造时注册进 `self.inst` 的 `onitemgetfn`/`onitemlosefn`（`containerwidget.lua:122-126`），它们闭包调用 `self:OnItemGet(data)` —— 所以替换 `self.OnItemGet` 方法有效，不用动事件注册。

**收益**：取物时少跑一套 160 格容器的 tile 重建/飞入动画/按钮刷新。
**风险**：低（格子已隐藏，且整理走服务端）；需实测确认 Shift 转移/制作材料识别仍正常。

### P1：给取物加精确计时（验证 P0 是否真的有效）

用 `GetTimeRealSeconds()*1000`（`GetTime()` 同帧不前进，不能用）：

- 在 `onitemlose` 入口打 `t0`
- 在 `_IncrementalRemove` 出口打 `t1`
- 差值 = 我们的 UI 路径耗时；同时观察帧率是否回升

标记 `--DIAG`，验证后按 `[hslot][perf]` 前缀统一删除。

**收益**：一次实测就能判断 P0 是否命中要害；若 UI 仍快但卡依旧，才需要考虑架构级方案。

### P2：减少并发容器的池膨胀（中风险，暂不推荐）

全局 `MAXITEMSLOTS=160` 让**所有** classified 建 160 个 net_entity（官方 20 → ×8）。但：

- `SpawnPrefab("container_classified")` 固定名（`container_replica.lua:23`），构造时 parent 未 attach（:24 才 SetParent），拿不到容器类型
- 两端 netvar 编号须一致，无法按容器类型动态定池
- 唯一动态法 = 复制整个 classified prefab（≈1100 行）改写，升级必失配

**结论**：成本接近假容器重写，收益不确定，暂不做。

### P3：假容器重写（高风险，不建议现在做）

简存式假容器能把池压回 20，但：

- 13+ RPC 胶水层
- 制作识别 hook `inventory_replica:Has` / `builder:EvaluateTechTrees` / opencontainers（`hook.lua:342-460`）
- 皮肤/耐久/湿度手工镜像（`fakeitem.lua:13-74`，游戏新字段会漏）
- 单包大小上限（解析失败弹窗 `ui.lua:198-229`）
- 用户实测简存也掉帧 → 收益不确定

**结论**：为不确定的收益重写整个客户端视图层不划算。

---

## 五、建议执行顺序

1. **P0**：拦官方 OnItemGet/OnItemLose → 升 5.9.2 → 用户实测客机取物
2. **P1**：若还卡，加精确计时定位 → 确认是真 UI 还是引擎/netvar
3. **P2/P3**：只在 P1 证据指向池膨胀时才启动

---

## 七、参考：600 格 MOD（3817537568 Phantom Paged Storage Chest）怎么做到的

刚下载到工坊目录，实读源码：

- **它同样抬池**：`scripts/prefabs/fusion_box.lua:167` `containers.MAXITEMSLOTS = math.max(..., nslots)`，600 格照抬不误，**没有绕开 netvar 池膨胀**。所以 600 格本身不是秘密。
- **600 = 5 页 × 120**：`box_pages.lua` 的 `PAGE_SLOT_COUNT=120`，`PageBounds(page)` / `PageOfSlot(slot)` 做页槽映射；配置 `page_count` 可切 1/3/4/5 页（120/360/480/600 格）。UI 只显示当前页 120 格。
- **四项关键优化（可借鉴）**：
  1. 分页只渲染当前页（`Refresh` 里 `lo,hi = PageBounds(fb_active_page)`，不是 600 格全刷）
  2. **跨页事件短路**：`class.OnItemGet`（:2028）里 `PageOfSlot(data.slot) ~= 当前页` → 直接 return，别页物品变化不处理
  3. **分片渐进刷新**：`FbRefreshPageSlice`（:1856）用游标 `fb_vis_cursor`，每 `FB_PAGE_SLICE_GAP=0.1s` 只刷 `FB_PAGE_SLICE=16` 格，一帧最多 16 格
  4. **缺页批量构建阈值**：切页时 `need_new > 30` 才走 `FbBuildPageTilesBatched`，否则逐格补
- **它 hook 了 `OnItemGet` 但没 hook `OnItemLose`**（全局 grep 无 `class.OnItemLose`）——印证我们 P0 的方向，但要注意它靠"跨页短路 + 分片"分担，不是单纯拦掉。
- **对 hslot 的意义**：我们的 A+B+C 已等价做到①②（单格增量、只刷可见格），缺的是③分片节流（一次性刷可见 80 格仍可能超 16.7ms）和跨页/不可见格的短路。`_IncrementalRemove` 里已经有 `cell_visible=false` 分支却仍改了 data 表——可借鉴它"非当前页直接 return"把不可见格的改动也省掉。
- ⚠️ 它的 600 格真容器同样吃池膨胀代价，只是分页把 UI 帧开销摊薄；不能据此认为"抬池无害"。

---

## 六、验证等级

- P0 改动：客户端 UI/交互 → 需**独立客户端 + 专服**实测（本地 lua lint + 专服启动只能证明不报错）
- 实测重点：客机取物帧率、Shift+左键转移、制作材料识别、整理按钮、四色面板
- 存档/网络：P0 不动服务端与 RPC，无需额外存档测试
