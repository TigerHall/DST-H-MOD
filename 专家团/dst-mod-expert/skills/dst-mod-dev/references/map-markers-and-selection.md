# 地图图标与地图选点（Map markers & selection）

> 来源：本地 `参考代码/dst-mod-engineering-main/references/ui-screen-input.md`
> 「地图选点、取消与附近玩家的定向提示」，上游 <https://github.com/Zechariah0121/dst-mod-engineering>
> `v2026.12.06.2`（非商业许可），DST 行号按本机 765779 源码补充。

## 坐标与确认

- 光标 → 世界：`MapScreen:GetWorldPositionAtCursor()` 把鼠标像素换成以屏幕中心为原点的归一化坐标，
  再经 `MapWidget:MapPosToWorldPos(u,v,0)` 得 `(x,0,z)`；反向画回地图用 `WorldPosToMapPos(x,z,0)`
  再乘屏幕半宽/半高（`mapscreen.lua:82-97,774-804,1281-1368`）。
- 拖图：左键按下只登记点击，移动超阈值后 `OnMinimapMoved` 撤销抬键确认资格；合法抬键才重取点。
- 确认：原版地图动作只把世界 X、Z 发服务端，服务端重建并复验目标、可见、地形条件
  （`playercontroller.lua:5125-5155,5275-5322`）；自定义确认可用 `SendModRPCToServer` + `AddModRPCHandler`，
  服务端必须校验坐标为有限值、点在本世界、符合探索/地形范围。
- 给附近玩家发提示：权威端 `FindPlayersInRange(x,0,z,radius)` + `SendModRPCToClient`；
  跨端别传数字 GUID（各进程自行分配）。

## 长期地图标记（关键）

- 权威端从实体生成**联网 `globalmapicon`** 来让旁人/后来加入者看见地图实体：
  `sentryward.lua:55-75,119-125`、`globalmapicon.lua:1-68`。
- `globalmapicon` 带 `globalmapicon` + `CLASSIFIED` tag；`MiniMapEntity:SetIsProxy(true)` /
  `SetCanUseCache(false)`；图标 `persists = false`，持久性由目标实体和重建入口承担；
  `TrackEntity` 让它跟随目标位置，目标移除时自动 `Remove()`。
- 地图选点官方用的**不是真实世界实体**，而是这些 classified 图标实体：
  - `MAP_SELECT_WORMHOLE_MUST = {"CLASSIFIED","globalmapicon","wormholetrackericon"}`
  - `MAP_SELECT_VAULTORBDESTINATION_MUST = {"CLASSIFIED","globalmapicon","vaultorbteleportdestinationtrackericon"}`
  （`mapscreen.lua:14-15`、`1140-1143`）

## DST 落地：地图悬停光环远距离消失

- 现象：功能在（双击能传送），但鼠标悬停的旋转光环在远离人物时消失。
- 根因：客户端 hook 用 `TheSim:FindEntities(wx,0,wz,18,nil,{"FX","NOCLICK"})` 按 prefab 名找**真实世界实体**；
  客户端 sim 只复制玩家附近的实体，远处目标不在客户端 → 找不到 → `Hide()`。
- 两条链路本来就是分开的：客户端只发坐标 RPC，服务端用权威全图按 tag 找目标 + topology 房间兜底，
  所以传送不受影响；光环纯客户端表现，自然跟着客户端可见性走。
- 另一个隐患：光环的 prefab 白名单和服务端真正可传的 tag/房间清单是两份独立列表，容易漂移。
- 修复方向（按推荐度）：
  1. **服务端下发可传送目标坐标列表**：地图打开时请求一次（或服务端推送），客户端只按坐标画环，
     彻底摆脱客户端实体可见性，同时消除两份清单漂移。
  2. **图标实体回退**：`FindEntities` 加 must tags `CLASSIFIED/globalmapicon`（专用目标再加
     `wormholetrackericon` 等），用图标实体位置画环。简单，但客户端如何把 icon 映射回 prefab
     在 Lua 源码里没有明确 API（`GetIcon` 未在 scripts.zip 暴露），需实测，且可能误命中不可传送图标。
  3. 保持现状但明确「光环只是近处提示」，不要当成远处目标是否可传的依据。
- 验证：无头专服只能证明服务端列表/RPC 正确；光环必须**独立客户端 + 专服**实测远近两处才算过关。
