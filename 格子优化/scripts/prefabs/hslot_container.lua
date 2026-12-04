-- scripts/prefabs/hslot_container.lua
-- 口袋空间容器合集：hslot（蓝）+ 紫/橙/黄月眼，四个各 160 格，共用列表界面

local function OnAnyOpenStorage(inst, data)
  if inst.components.container.opencount > 1 then
    inst.Network:SetClassifiedTarget(nil)
  else
    inst.Network:SetClassifiedTarget(data.doer)
  end
end

local function OnAnyCloseStorage(inst, data)
  local opencount = inst.components.container.opencount
  if opencount == 0 then
    inst.Network:SetClassifiedTarget(inst)
  elseif opencount == 1 then
    local opener = next(inst.components.container.openlist)
    inst.Network:SetClassifiedTarget(opener)
  end
end

-- 蓝色月眼仓库的真实容量（列表界面按这个值遍历槽位）
-- ⚠️ 必须和下面的 containers.MAXITEMSLOTS 保持同步，改这里就要改那里
local HSLOT_VAULT_SLOTS = 160

local containers = require("containers")
local params = containers.params

-- ⚠️ 踩坑：官方 containers.lua 在文件末尾（第 2498 行）一次性算出
-- containers.MAXITEMSLOTS（官方最大 20），而我们的 params 是在 require 之后
-- 才注册的，不会被统计进去。container_classified.lua:1057 按这个值预建
-- net_entity 池 _itemspool，且必须在 entity:SetPristine() 之前完成，
-- 所以事后用 AddPrefabPostInit 补池子是无效的（客户端不会创建对应 netvar）。
-- 不抬高的话 InitializeSlots(160) 取到第 21 格时池子已空，Lua 5.1 的
-- table.remove(空表, 1) 返回 0 个值，外层 table.insert 只收到 1 个参数
-- → "wrong number of arguments to 'insert'"（报错文本很误导，实际是池子耗尽）。
-- 这行必须在任何 container_classified 被 SpawnPrefab 之前执行，且服务端/客户端
-- 都要执行（prefab 文件顶层是两端共享的），否则 netvar 编号错位、物品同步全乱。
containers.MAXITEMSLOTS = math.max(containers.MAXITEMSLOTS, HSLOT_VAULT_SLOTS)

-- ====================================================================
-- 容器 type：四个月眼仓库【各自独立】，可同时打开
-- ====================================================================
-- components/container.lua:504 的 Container:Open 里：
--     for k in pairs(inventory.opencontainers) do
--         if k.prefab == self.inst.prefab
--             or k.components.container.type == self.type then
--             k.components.container:Close(doer)
--         end
--     end
-- 即「同 prefab 或同 type」的容器会被自动关掉（互斥）。
-- ⭐ 2026-11-23 改：蓝/紫/橙/黄四个仓库改成四个不同 type → 不再互斥，可四个同时打开；
--   代价是面板会叠在一起，所以用「四象限默认位置」错开（见 hslot_vault_list.DefaultPos）。
--   红/绿眼（shadow/rabbitkinghorn_container）仍用官方 type 互斥，不在此列，保持原样。
-- ⚠️ 不要用 "chest"，inventory.lua:1921 CloseAllChestContainers 会连带关掉它们。

-- ====================================================================
-- hslot：古董船 4x4（蓝色月眼）
-- ====================================================================
params.hslot_container = {
  widget = {
    slotpos = {},
    -- ⭐ 5.3 原型：蓝眼改用官方格子 + 滚动（hslot_official_scroll），
    -- 必须让官方 ContainerWidget 真正建出 160 个 InvSlot —— slotpos 数量决定官方建几个格子。
    -- （原来只留 16 个占位是因为界面换成 HslotVaultList、官方网格被隐藏；
    --   现在原型走官方网格，必须给满 160，否则 17~160 槽的物品无格子显示。）
    numslots = HSLOT_VAULT_SLOTS,
    animbank = "ui_boat_ancient_4x4",
    animbuild = "ui_boat_ancient_4x4",
    -- ⭐ 5.5.8：蓝眼官方格子默认位置改为屏幕正中 (0,0)，拖动偏移仍单独存盘。
    pos = Vector3(0, 0, 0),
    buttoninfo = {
      text = "󰀞",
      -- ⭐ 5.5.9：10×16 格子底部在 y≈-562，按钮从 4x4 的 (0,-190) 下移到底边外
      position = Vector3(0, -650, 0),
    },
  },
  type = "hslot_type",   -- 蓝色：独立 type（四色可同时开，不再互斥）
  itemtestfn = function(inst, item, slot)
    return not item:HasTag("irreplaceable")
  end
}

-- ⭐ 5.5.7 性能测试版：蓝眼走官方 ContainerWidget 原生 160 格，必须给真实坐标。
-- 官方 containerwidget.lua:134-158 按 slotpos 数量建 InvSlot 并逐个 SetPosition(v)。
-- 10 列 ×16 行，间距 75（官方 fish_box 标准）；widget 自带 SetScale(0.6)，屏幕间距约 45。
-- 5.5.8：官方格子自带 4x4 背景框装不下 160 格，modmain 会在格子底下铺一层纯蓝 Image
-- 并向外扩边距（右键拖这块底板即可移动面板，不抢格子本身右键看物品）。
for i = 1, HSLOT_VAULT_SLOTS do
  local col = (i - 1) % 10
  local row = math.floor((i - 1) / 10)
  table.insert(params.hslot_container.widget.slotpos,
    Vector3(75 * (col - 4.5), 75 * (7.5 - row), 0))
end

-- ====================================================================
-- 月眼鱼箱 5x4（紫/橙/黄色月眼，复用 fish_box 贴图）
-- ====================================================================
-- 共用同一套 widget 配置，但每个月眼独立的世界 key
local MOONEYE_FISH_COLOURS = { "purple", "orange", "yellow" }

-- 每个月眼容器在不同位置，避免重叠
-- 上下再分开一些
local FISH_POSITIONS = {
  purple = Vector3(350, 240, 0),
  orange = Vector3(-350, -60, 0),
  yellow = Vector3(350, -60, 0),
}

for _, colour in ipairs(MOONEYE_FISH_COLOURS) do
  local param_name = colour .. "_fish_box"
  params[param_name] = {
    widget = {
      slotpos = {},
      -- 和蓝月眼一样扩到 160 格（界面已换成滚动列表，slotpos 只留 20 个占位）
      numslots = HSLOT_VAULT_SLOTS,
      animbank = "ui_fish_box_5x4",
      animbuild = "ui_fish_box_5x4",
      pos = FISH_POSITIONS[colour],
      side_align_tip = 160,
      buttoninfo = {
        text = "󰀞",
        position = Vector3(0, -190, 0),
      },
    },
    -- ⭐ 每色独立 type → 四色仓库可同时打开（不再互斥）；面板用四象限默认位置错开
    type = "hslot_" .. colour .. "_type",
    itemtestfn = function(inst, item, slot)
      return not item:HasTag("irreplaceable")
    end,
  }

  -- 5x4 格子布局（同 fish_box）
  for y = 2.5, -0.5, -1 do
    for x = -1, 3 do
      table.insert(params[param_name].widget.slotpos, Vector3(75 * x - 75 * 2 + 75, 75 * y - 75 * 2 + 75, 0))
    end
  end
end

-- ====================================================================
-- Prefab 工厂函数
-- ====================================================================
local function MakePocketContainer(prefab_name, widget_name, world_key, anim_asset)
  return Prefab(prefab_name, function()
    local inst = CreateEntity()

    if TheWorld.ismastersim then
      inst.entity:AddTransform()
    end

    inst.entity:AddNetwork()
    inst.entity:AddServerNonSleepable()
    inst.entity:SetCanSleep(false)
    inst.entity:Hide()

    inst:AddTag("CLASSIFIED")
    inst:AddTag("irreplaceable")
    inst:AddTag("pocketdimension_container")

    inst.entity:SetPristine()

    if not TheWorld.ismastersim then
      return inst
    end

    inst.Network:SetClassifiedTarget(inst)

    inst:AddComponent("container")
    inst.components.container:WidgetSetup(widget_name)

    inst.components.container.skipclosesnd = true
    inst.components.container.skipopensnd = true
    inst.components.container.skipautoclose = true
    inst.components.container.onanyopenfn = OnAnyOpenStorage
    inst.components.container.onanyclosefn = OnAnyCloseStorage

    TheWorld:SetPocketDimensionContainer(world_key, inst)

    return inst
  end, { Asset("ANIM", anim_asset) })
end

-- ====================================================================
-- 导出所有 Prefab
-- ====================================================================
return
-- 1. 蓝色月眼：古董船 4x4
    MakePocketContainer("hslot_container", "hslot_container", "hslot", "anim/ui_boat_ancient_4x4.zip"),
    -- 2. 紫色月眼：鱼箱 5x4
    MakePocketContainer("purple_fish_box", "purple_fish_box", "purple_fish", "anim/ui_fish_box_5x4.zip"),
    -- 3. 橙色月眼：鱼箱 5x4
    MakePocketContainer("orange_fish_box", "orange_fish_box", "orange_fish", "anim/ui_fish_box_5x4.zip"),
    -- 4. 黄色月眼：鱼箱 5x4
    MakePocketContainer("yellow_fish_box", "yellow_fish_box", "yellow_fish", "anim/ui_fish_box_5x4.zip")
