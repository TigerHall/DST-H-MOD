-- 月眼仓库：蓝色月眼口袋空间的「类制作栏」界面
-- 打开蓝眼空间后弹出：顶部一行数字 + 背包图标，下面官方分类图标筛选，再下面是滚动网格。
-- 容器仍是官方 container，同步/存档/交互全部沿用；每格内嵌官方 InvSlot，
-- 点击、右键、拖入都走原版 ItemSlot 逻辑，不用自己写 RPC。
-- 参考：官方 widgets/redux/craftingmenu_widget.lua 的 MakeFilterButton 写法、
--       「简易存储 3383078008」scripts/widgets/terminalwidget.lua 的图标筛选 + 网格。
-- 图标字形用的是 DST 字体自带的 PUA 图标（见技能 references/dst-icon-glyphs.md）。

local Widget = require("widgets/widget")
local Image = require("widgets/image")
local Text = require("widgets/text")
local ImageButton = require("widgets/imagebutton")
local InvSlot = require("widgets/invslot")
local ItemTile = require("widgets/itemtile")
-- 滚动网格改用官方 TEMPLATES.ScrollingGrid（内部就是 TrueScrollList），不再直接 require
local TEMPLATES = require("widgets/redux/templates")

-- ====================================================================
-- 尺寸 —— ⭐ 完全照搬「简易存储 3383078008」terminalwidget.lua 的设计
-- ====================================================================
-- 简存原文：
--   · 面板 RectangleWindow(680, 420)（InitPanel:109）
--   · 网格 row_w=64 + row_spacing=16 = 80 间距，15 列 × 6 行（MakeInvGrid:693/784-785）
--   · 网格层 gridroot 挂 self.root，SetScale(0.6)，SetPosition(0,-30)（813-816）
--   · 筛选行 y=175，分隔线 y=144（134/142）
--   · 搜索框 186×40，数量文字 x=292（153/159）
-- 面板自身不缩放；只有 gridroot 缩 0.6。这样格子屏幕尺寸/排布和简存逐像素一致。
-- ⭐ 2026-11-21 调整：15列×7行 → 10列×6行。
-- 原来的「7行」= 6 行可见 + peek 露出的第 7 行（peek_percent=1 覆盖了 peek_height=-5，
-- 实际 peek=80 整整一行）。现在去掉 peek，严格 6 行；第一行位置保持不变。
local COLS = 10
local ROWS = 6                      -- 可视行数（严格 6 行，无 peek）
local EXTRA_ROWS = 1                -- 额外渲染的行数（滚动时从底部滑上来，不会突现）
local CELL = 80                     -- 格子设计间距（gridroot 内部坐标 = 简存 row_w64+spacing16）
local GRID_SCALE = 0.6              -- ⭐ 网格层缩放，和简存 gridroot 的 0.6 同值
local GRID_W = COLS * CELL          -- gridroot 内部尺寸 800（原 1200）
local GRID_H = ROWS * CELL          --                  480
local SCR_W, SCR_H = GRID_W, GRID_H -- TrueScrollList 裁剪区（gridroot 内部坐标）
local SCROLLBAR_GAP = 8             -- 简存 scrollbar_offset=8

-- 面板设计尺寸：宽度按 10 列收窄 680→440（少 5 格 ×80×0.6=240），高度 420 不变。
-- 网格屏幕尺寸 = GRID_W×0.6=480 宽（仍比面板宽 40，两侧各溢出 20，和原比例一致）、
--               GRID_H×0.6=288 高。
local PANEL_W = 440
local PANEL_H = 420
local GRID_CX = 0
-- GRID_Y：原 -30（peek=80 时第一行位置）。去掉 peek 后 grid 整体上移 (80/2)×0.6=24px，
-- 为保持第一行不动，这里补偿 +24 → -6。
local GRID_Y = -6
-- 默认位置恒为屏幕正中（0,0 = 屏幕中心，父级自带 MIDDLE 锚点）。
-- 曾照简存做「制作栏打开右移 260 让位」，但该让位与中键复位互相打断，
-- 2026-11-21 已去掉：位置只由用户拖动偏移 _offset 决定，中键永远回正中。

-- 垂直排布（照抄简存，面板 420 高、半高 210）：
--   筛选行 y=175、分隔线 y=144、网格中心 y=-30（占 -30±144）
--   底部按钮走 RectangleWindow actions（不是独立 ImageButton）。
local FILTER_ICON = 39       -- 简存 button_size=39
local FILTER_GAP = 48        -- 简存 pos_x 每格 +48
local FILTER_SCALE_ON = 1.15 -- 选中时整个按钮放大
local FILTER_Y = 175         -- ⭐ 简存 filterpanel y=175（垂直不变）
-- 横向按面板收窄 240 各内收 120：筛选起始 -336→-216，数量文字 292→172
local FILTER_X0 = -216
local INFO_SIZE = 30 -- 简存 text_size 30
local INFO_W = 160
local NUM_X = 172
-- 底部两个按钮（面板底部，RectangleWindow 下沿内侧）
local BUTTON_W, BUTTON_H = 116, 46
local BOTTOM_Y = -178 -- 面板半高 210，按钮区在底部（第7行位置，保持不变）
local SORT_X, CLOSE_X = -70, 70
local EDGE = 2
-- 筛选按钮底衬（filterslot_bg.tex）：false = 透明，只留按钮边框和图标
local FILTER_BG_VISIBLE = false

-- 底色：这里只是兜底值（蓝宝石色）；四种颜色由 modmain 的
-- VAULT_THEMES 传入 theme.r/g/b 覆盖。
-- 直接染在 9-slice 的底上 ——
-- 金边里面整片都是绿底，不会露出原本的黑色内衬。
-- ⚠️ 绿色只有这一层：TEMPLATES.RectangleWindow 的 SetBackgroundTint
-- （templates.lua:1863）只染 mid_left / mid_right / mid_center 三块同一材质，
-- 它们是并排不重叠的；面板上另有一层 alpha 0.001 的 Image，只是用来接
-- tooltip 的不可见抓取层，不参与观感。
-- 想更透就调小这个值（0.15 已经很淡），0 就是全透明只剩金边。
local BG_R, BG_G, BG_B = 0.28, 0.52, 0.95 -- 蓝宝石色（兜底；实际由 theme 传入）
local FRAME_BG_ALPHA = 0.22
-- ⭐ 5.6.5：四色半透明背景呼吸灯（复用选中图标的 0.05s task，不另起定时器）
--   alpha 在 MIN↔MAX 间起伏，中心 ≈ 原 0.22 不动观感；周期比跑马灯慢更舒缓。
local FRAME_BG_ALPHA_MIN = 0.13
local FRAME_BG_ALPHA_MAX = 0.33
local BG_BREATH_SPEED = 2.4

-- 选中分类图标的手杖同款跑马灯（0.05 秒一帧，1.6 秒一圈色相）
local FLASH_STEP = 0.05
local FLASH_SPEED = 1.6

-- 右键拖动是否排除格子区域：
--   false = 整块面板都能按住右键拖（和「UI拖拽缩放」参考 MOD 一致，手感最省事）
--   true  = 格子区不响应（那里的右键留给「查看物品」），只能从四周空白/筛选行/按钮行抓
local DRAG_EXCLUDE_GRID = false

local REFRESH_INTERVAL = 0.12
-- ⭐ 5.2.2：数据刷新已改纯事件驱动，这个轮询只用于「藏官方底图内容」的 UI 兜底
-- （防别的途径 Show 出来），跟数据无关，1s 足够。
local POLL_INTERVAL = 1.0

-- ⭐ 5.9.1 --DIAG：性能诊断开关。验证取物掉帧修复后，grep "[hslot][perf]" 统一删除本块
-- 及三处 print（C 门禁跳过 / B 增量命中 / B 全量兜底）。
local PERF_DIAG = true
local perf_skip_count = 0
local perf_full_count = 0
local function PerfLog(tag, fmt, ...)
    if PERF_DIAG then
        print("[hslot][perf][" .. tag .. "] " .. string.format(fmt, ...))
    end
end

-- 面板由 modmain 挂到 hslot_vault_root（controls 下，GetHUDScale 跟随）。
-- 面板自身不缩放；只有 gridroot 缩 0.6，和简存的分层完全一致。

-- ⚠️ 面板打开期间屏蔽相机缩放。
-- 官方靠 playercontroller.lua:4463 的 HUD.controls.craftingmenu.focus 来阻止
-- 滚轮同时缩放镜头，我们的自定义面板不在那套机制里，只能直接在相机层拦。
local active_list = nil   -- 最后打开的面板（中键复位只作用于它）
local active_lists = {}   -- ⭐ 四色可同时打开：所有存活面板（按打开顺序的数组）
local dragging_list = nil -- ⭐ 四开时全局只允许一个面板在拖（防重叠区多面板同拖）
local hooked_camera = nil

local function IsVaultOpen()
    -- 任意一个面板还活着就算开着（四开时关掉最后一个，其余还在 → 仍需屏蔽滚轮）
    for _, list in pairs(active_lists) do
        if list.inst ~= nil and list.inst:IsValid() then return true end
    end
    return false
end

local function HookCameraZoom()
    local cam = TheCamera
    if cam == nil or cam == hooked_camera then
        return
    end
    hooked_camera = cam
    for _, name in ipairs({ "ZoomIn", "ZoomOut", "ContinuousZoomDelta" }) do
        local old = cam[name]
        if type(old) == "function" then
            cam[name] = function(self, ...)
                if IsVaultOpen() then
                    return
                end
                return old(self, ...)
            end
        end
    end
end

-- ⚠️ strict 模式坑：fonts.lua 里只有 BODYTEXTFONT / HEADERFONT / UIFONT，
-- 没有 BODYDEPTH（曾导致打开仓库直接崩）。中文用 UIFONT 的 fallback 最稳。
local BODY_FONT = UIFONT

-- DST 字体自带的图标字形（PUA），走 fallback 字体渲染，
-- HEADERFONT 里和中文混排没问题。背包 = U+F001E。
local ICON_BACKPACK = "\243\176\128\158" -- 背包（U+F001E）
local ICON_CHEST = "\243\176\128\130"    -- 宝箱（U+F0002），筛选时用这个
local ICON_WORMHOLE = "\243\176\128\175" -- 虫洞/黑洞（U+F002F），关闭按钮用
-- 鼠标示意图标（U+E0101 右键 / U+E0100 左键），字体 fallback 里有，
-- 来源：2885137047 modinfo.lua:35-42 的 INPUTS 表
local ICON_MOUSE_RIGHT = "\238\132\129"
local ICON_MOUSE_MIDDLE = "\238\132\130"

-- 图标名来自官方 recipes_filter.lua:28 CRAFTING_FILTER_DEFS
local FILTER_DEFS = {
    { id = "ALL", label = "全部", icon = "filter_none.tex" },
    -- 武器 + 防具合并成一个分区，用防具图标表示（不再单列「工具」）
    { id = "GEAR", label = "武器/防具", icon = "filter_armour.tex" },
    { id = "COOKING", label = "食物", icon = "filter_cooking.tex" },
    { id = "MAGIC", label = "魔法", icon = "filter_skull.tex" },
    { id = "REFINE", label = "材料", icon = "filter_refine.tex" },
}

-- ⚠️ 分类判定参考「简易存储」scripts/ss_util/terminalfn.lua。
-- 官方 CRAFTING_FILTERS[id].recipes 只列出**可制作的成品**，
-- 采集物 / 掉落物 / 原料（肉、浆果、蔬菜、木头、宝石…）全都不在里面，
-- 所以只靠配方反查时「食物」这类分类几乎永远是空的。
-- 正确做法：配方产物 + 物品自身 tag + 少量原料白名单，三者叠加。
local RECIPE_PRODUCTS = {}
for _, def in ipairs(FILTER_DEFS) do
    if def.id ~= "ALL" then
        local set = {}
        local filter = CRAFTING_FILTERS ~= nil and CRAFTING_FILTERS[def.id] or nil
        if filter ~= nil and filter.recipes ~= nil then
            for _, rname in ipairs(filter.recipes) do
                local recipe = AllRecipes ~= nil and AllRecipes[rname] or nil
                if recipe ~= nil and recipe.product ~= nil then
                    set[recipe.product] = true
                end
            end
        end
        RECIPE_PRODUCTS[def.id] = set
    end
end

-- GEAR 还要覆盖「工具」：TOOLS 已不是一个独立分区了，单独把它的配方产物捞出来
local TOOL_PRODUCTS = {}
local tools_filter = CRAFTING_FILTERS ~= nil and CRAFTING_FILTERS.TOOLS or nil
if tools_filter ~= nil and tools_filter.recipes ~= nil then
    for _, rname in ipairs(tools_filter.recipes) do
        local recipe = AllRecipes ~= nil and AllRecipes[rname] or nil
        if recipe ~= nil and recipe.product ~= nil then
            TOOL_PRODUCTS[recipe.product] = true
        end
    end
end

-- 魔法分区额外收进来的东西：六色月眼 + 带孔月岩
local MAGIC_PREFABS = {
    purplemooneye = true,
    bluemooneye = true,
    redmooneye = true,
    orangemooneye = true,
    yellowmooneye = true,
    greenmooneye = true,
    moonrockcrater = true,
}

-- 材料：REFINE 配方的产物 + 该配方的原料（ingredient.type）+ 常见原料白名单
local REFINE_MATERIALS = {}
local refine_filter = CRAFTING_FILTERS ~= nil and CRAFTING_FILTERS.REFINE or nil
if refine_filter ~= nil and refine_filter.recipes ~= nil then
    for _, rname in ipairs(refine_filter.recipes) do
        local recipe = AllRecipes ~= nil and AllRecipes[rname] or nil
        if recipe ~= nil then
            if recipe.product ~= nil then
                REFINE_MATERIALS[recipe.product] = true
            end
            if recipe.ingredients ~= nil then
                for _, ing in ipairs(recipe.ingredients) do
                    if ing.type ~= nil then
                        REFINE_MATERIALS[ing.type] = true
                    end
                end
            end
        end
    end
end
for _, p in ipairs({
    "twigs", "flint", "charcoal", "gears", "thulecite", "moonglass",
    "horrorfuel", "purebrilliance", "dreadstone", "boneshard", "houndstooth",
    "stinger", "spidergland", "pigskin", "beefalowool", "beardhair",
    "tentaclespots", "walrus_tusk", "dragon_scales", "fossil_piece",
    "slurtle_shellpieces", "cookiecuttershell", "goose_feather", "feather_crow",
    "feather_robin", "feather_robin_winter", "feather_canary", "manrabbit_tail",
    "slurper_pelt", "steelwool", "shroom_skin", "lightninggoathorn",
    "lunarplant_husk", "voidcloth", "wagpunk_bits", "driftwood_log",
    "townportaltalisman",
}) do
    REFINE_MATERIALS[p] = true
end

local function MatchesFilter(item, filter)
    if filter == nil or filter == "ALL" then
        return true
    end
    if item == nil then
        return false
    end

    local prefab = item.prefab
    local products = RECIPE_PRODUCTS[filter] or {}

    if filter == "GEAR" then
        -- 工具 + 武器 + 防具（含帽子/背包等非手部装备）合并成一个分区
        if products[prefab] or TOOL_PRODUCTS[prefab] then
            return true
        end
        if item:HasTag("tool") or item:HasTag("weapon")
            or item:HasTag("armor") or item:HasTag("hat") then
            return true
        end
        local eq = item.replica ~= nil and item.replica.equippable or nil
        if eq ~= nil then
            local slot = eq:EquipSlot()
            if slot ~= nil then
                return slot ~= EQUIPSLOTS.HANDS
            end
        end
        return false
    elseif filter == "COOKING" then
        -- 有新鲜度的物品（肉/菜/果/料理/种子…）一律算食物：
        -- 客户端物品实体没有 components，但有 replica.perishable
        if item.replica ~= nil and item.replica.perishable ~= nil then
            return true
        end
        -- 官方给所有可食用物打 edible_<FOODTYPE> tag，采集物和料理都覆盖
        for _, foodtype in pairs(FOODTYPE) do
            if item:HasTag("edible_" .. foodtype) then
                return true
            end
        end
        return products[prefab] == true
            or item:HasTag("cookable")
            or item:HasTag("preparedfood")
            or item:HasTag("fertilizer")
    elseif filter == "MAGIC" then
        if MAGIC_PREFABS[prefab] then
            return true
        end
        return products[prefab] == true
            or item:HasTag("gem")
            or item:HasTag("bookcabinet_item")
            or string.find(tostring(prefab), "staff") ~= nil
            or string.find(tostring(prefab), "amulet") ~= nil
    elseif filter == "REFINE" then
        return products[prefab] == true or REFINE_MATERIALS[prefab] == true
    end

    return false
end

local function StackOf(item)
    if item == nil then
        return 0
    end
    local st = item.replica ~= nil and item.replica.stackable or nil
    return st ~= nil and st:StackSize() or 1
end

-- ⭐ 5.6.4：物品「新旧/耐久」稳定排序键（0~1，越新越大）。
-- 同名物品（如 10 把耐久不同的镐子）只按 prefab 排时顺序不固定 —— 每次刷新
-- GUID 顺序/取出顺序都会变。追加这个固有属性作为第二排序键后顺序稳定。
-- ⚠️ 5.6.7 重要：官方 itemtile.lua:394 的 `if self.ismastersim` 才是读 components
-- 的分支 —— 即【只有主机】有真实 components。客机耐久靠 percentusedchange 事件推送，
-- 这里读不到 components → 返回 0，同名物品顺序退回 GUID 兜底（GUID 恒定仍稳定）。
-- 数量排序才是用户要的两种模式，耐久只做「主机上新的在前」的锦上添花。
local function DurabilityOf(item)
    if item == nil then return 0 end
    local c = item.components
    if c == nil then return 0 end -- 客机无真实 components，正常退化
    if c.finiteuses ~= nil then return c.finiteuses:GetPercent() or 0 end
    if c.armor ~= nil then return c.armor:GetPercent() or 0 end
    if c.fueled ~= nil then return c.fueled:GetPercent() or 0 end
    if c.perishable ~= nil then return c.perishable:GetPercent() or 0 end
    return 0
end

-- ⭐ 官方 ScrollingGrid 的两个回调（templates.lua:1961）。
-- 官方 Grid:FillGrid 会自动摆放格子，这里只建结构、不 SetPosition。
-- item_ctor_fn(context, index) 返回单个格子 widget。
local function VaultItemCtor(context, index)
    local cell = Widget("vaultcell")
    -- ⭐ 官方 InvSlot，**不碰 scale** —— invslot.lua:466-467 构造末尾自带
    -- base_scale=1.5，这就是「真实格子」尺寸（和官方红/绿眼空间同款）。
    -- ⚠️ 不要照抄简存的 SetTile(ItemTile())：简存用魔改 terminal_itemtile 支持
    -- invitem=nil；官方 ItemTile 在 itemtile.lua:94 会索引 nil 直接崩。
    -- 空格子不设 tile，等 VaultApply 拿到真实 item 再 SetTile(ItemTile(item))。
    local slot = InvSlot(1, "images/hud.xml", "inv_slot.tex", context.owner, context.container)
    cell.slot = cell:AddChild(slot)
    return cell
end

-- apply_fn(context, widget, data, index) 给单个格子填数据。
-- context 用 opts.scroll_context 传进来，带 owner/container。
local function VaultApply(context, cell, data, index)
    if cell == nil then
        return
    end
    if data == nil then
        cell.slot.num = nil
        cell.slot:SetTile(nil)
        cell:Hide()
        return
    end
    cell:Show()

    -- 空格子也要有槽位号，拖物品上去才能存进对应 slot
    cell.slot.num = data.slot
    local item = data.item
    if item == nil then
        cell.slot:SetTile(nil)
    elseif cell.slot.tile == nil or cell.slot.tile.item ~= item then
        cell.slot:SetTile(ItemTile(item))
    elseif cell.slot.tile.Refresh ~= nil then
        cell.slot.tile:Refresh()
    end
end

-- ====================================================================
-- 拖动偏移记忆（关掉面板/再打开还在同一处）
-- ====================================================================
-- ⚠️ 存的是「相对默认位置的偏移」，不是屏幕绝对坐标：
--   默认位置会随「制作栏开关」变化（居中 ↔ 右移 260），
--   存偏移的话面板会跟着让位，用户拖过的那一点微调也不会丢。
-- ⚠️ 还要**按容器分开存**：四个月眼空间各有自己的默认位，
--   共用一个 key 的话，把蓝月眼拖到某处后紫月眼也会跑过去。
-- key 带 v2：v1 存的是屏幕绝对坐标，语义完全不同，换名让它自然作废。
local SAVE_KEY = "hslot_vault_pos4" -- pos4：象限偏移按用户手动拖的截图调整（横向拉开，中间留绿眼空间），老偏移作废
local saved_pos = {}                -- [container_key] = Vector3 偏移（相对默认位置）
local saved_pos_loaded = {}

-- ====================================================================
-- ⭐ 5.4.2 蓝眼排序模式（照抄「简易存储 3383078008」terminalwidget.lua:38 SORTMODE）
-- 单按钮切换「按物品 id(prefab) 字母序」/「按堆叠数量降序」，跨打开记忆。
-- 排序只作用于本地显示顺序，data[i].slot 仍是真实槽位 → 拖放/右键全走官方。
-- ====================================================================
local SORT_ALPHA = 1  -- 字母序（prefab 名，即物品 id）
local SORT_QTY = 2    -- 数量降序（stackable.stacksize）
local SORT_SAVE_KEY = "hslot_vault_sortmode"
local cached_sortmode = nil
local sortmode_loaded = false

local function LoadSortMode()
    if sortmode_loaded then
        return cached_sortmode or SORT_ALPHA
    end
    sortmode_loaded = true
    cached_sortmode = SORT_ALPHA
    TheSim:GetPersistentString(SORT_SAVE_KEY, function(ok, data)
        if not ok or data == nil or data == "" then return end
        local n = tonumber(data)
        if n == SORT_ALPHA or n == SORT_QTY then
            cached_sortmode = n
            -- 面板已经开着的话，把按钮图标和显示顺序一起更新（四色都要）
            for _, list in pairs(active_lists) do
                if list.scrolllist ~= nil then
                    list.sortmode = n
                    list:_UpdateSortIcons()
                    list:SortDisplayLocal()
                    list:RefreshData(true)
                end
            end
        end
    end)
    return cached_sortmode
end

local function SaveSortMode(mode)
    cached_sortmode = mode
    TheSim:SetPersistentString(SORT_SAVE_KEY, tostring(mode), false)
end

local function PosKeyOf(key)
    return key or "hslot"
end

local function LoadSavedPos(key)
    key = PosKeyOf(key)
    if saved_pos_loaded[key] then
        return saved_pos[key]
    end
    saved_pos_loaded[key] = true
    TheSim:GetPersistentString(SAVE_KEY .. "_" .. key, function(ok, data)
        if not ok or data == nil or data == "" then
            return
        end
        local sx, sy = string.match(data, "([%-%d%.]+),([%-%d%.]+)")
        if sx == nil or sy == nil then
            return
        end
        saved_pos[key] = Vector3(tonumber(sx), tonumber(sy), 0)
        -- 面板已经开着、而且是同一个容器的话，直接把位置搬过去
        -- ⭐ 四开时可能多个面板同时首次读盘：给所有匹配 key 的实例都应用
        for _, list in pairs(active_lists) do
            if list.inst ~= nil and list.inst:IsValid()
                and PosKeyOf(list.container_key) == key then
                list._offset = saved_pos[key]
                list:ApplyPos()
            end
        end
    end)
    return saved_pos[key]
end

local HslotVaultList = Class(Widget, function(self, owner, container_inst, theme)
    Widget._ctor(self, "HslotVaultList")

    -- theme（由 modmain 的 VAULT_THEMES 传进来）：
    --   r/g/b    底色
    --   key      容器世界 key（关闭按钮按它发 RPC）
    -- 位置不再需要主题参数：默认就是屏幕正中（见 DefaultPos）
    theme = theme or {}
    self.theme = theme
    self.bg_r = theme.r or BG_R
    self.bg_g = theme.g or BG_G
    self.bg_b = theme.b or BG_B
    self.container_key = theme.key

    active_list = self               -- 最后打开的（中键复位用）
    table.insert(active_lists, self) -- ⭐ 按打开顺序加入存活数组（四开共存）
    HookCameraZoom()

    -- ⭐⭐ 关键修复：不设 SetHAnchor/SetVAnchor！
    -- 3.10 的 hspace_panel 和简存 TerminalWidget 都不设锚点，UI 尺寸才正常。
    -- 之前这里设了 ANCHOR_MIDDLE，子 widget 在带 SCALEMODE_PROPORTIONAL 的父层下
    -- 再设 MIDDLE 锚点，会导致 4K 下缩放被按不同基准计算 → 面板/格子偏小一半。
    -- 父层 containerroot 自带 MIDDLE 锚点，子 widget 位置 (0,0) 就是屏幕正中，
    -- 不需要、也不应该自己再设锚点。
    -- 保留 h_anchor/v_anchor 字段仅供其他代码读取（如某些 MOD 的 tooltip 定位），
    -- 不调用 SetHAnchor/SetVAnchor。鼠标换算现在用 world_scale 动态测量，不看锚点。
    self.h_anchor = ANCHOR_MIDDLE
    self.v_anchor = ANCHOR_MIDDLE
    -- ⭐ 面板本身不缩放（照搬简存：TerminalWidget 无 SetScale）。
    -- 分辨率自适应交给父级 hslot_vault_root（GetHUDScale 跟随）；
    -- 只有下方的网格层 gridroot 单独缩 GRID_SCALE，和简存 gridroot 同款。

    -- 用户手动拖动留下的偏移（相对默认位置），(0,0) = 屏幕正中
    self._offset = Vector3(0, 0, 0)
    -- 读上次的位置（按容器分开存）。
    -- ⚠️ BUG 修复：LoadSavedPos 命中缓存时会直接 return saved_pos[key]，
    -- 但异步读盘的回调只在「首次打开」把值写进 active_list._offset；
    -- 关掉再开时走缓存支路、回调不再触发，旧代码丢弃返回值 → _offset 回到 (0,0,0)
    -- → 面板又弹回正中。这里必须显式接收返回值。
    local cached_offset = LoadSavedPos(self.container_key)
    if cached_offset ~= nil then
        self._offset = cached_offset
    end

    self.owner = owner
    self.container_inst = container_inst
    self.container = container_inst.replica.container
    self.filter = "ALL"

    -- ⭐ 5.2.2：数据层增量镜像 slot → item（真实引用，非数量快照）。
    -- 动机：container:GetItems() 走 classified netvar，遍历 160 槽 × 每轮 3 次（签名/指纹/刷新）
    -- × 多面板同开 = 卡顿。改成本地 Lua 表后，刷新只读镜像，netvar 读取降为「事件驱动 1 槽」。
    -- ⚠️ 存引用不存数量：堆叠合并（stackable:Put）不推 itemget，但官方 ItemTile
    --    自己监听 item 的 stacksizechange 刷数字（itemtile.lua:239），
    --    StackOf() 也是现读 replica → 镜像里的引用自动反映新数量，无需我们干预。
    self._items = {}
    self._mirror_numslots = 0

    -- ⚠️ 不要在这里调 GetModConfigData：widget 模块不是 mod 的 main chunk 环境，
    -- 会抛 "modname must be supplied manually if calling GetModConfigData
    -- from an environment other than the mod's main chunk"（新档直接报错）。
    -- 诊断日志统一在 modmain 的 Open hook 里打（那边有 config）。

    -- ⭐ 窗口外框：官方 TEMPLATES.RectangleWindow，**完全保留模板原生缩放**
    -- （templates.lua:1813 自带 SetScale(0.7)）——简存 InitPanel:109 就是这么用的，
    -- 从不覆盖。之前 SetScale(1,1,1) 覆盖了官方 0.7，破坏了官方缩放链。
    self.frame = self:AddChild(TEMPLATES.RectangleWindow(PANEL_W, PANEL_H, ""))
    -- 金边里面整片染成主题色（蓝/紫/橙/黄）
    self.frame:SetBackgroundTint(self.bg_r, self.bg_g, self.bg_b, FRAME_BG_ALPHA)

    -- 悬停提示用的抓取层：铺满整块面板、几乎全透明（alpha 0.001，肉眼不可见）。
    -- 拖动/复原的命中判定走 IsMouseOverPanel() 的矩形计算，不依赖这个 widget，
    -- 所以它只负责「显示 tooltip」这一件事，不会再露出可见的边框。
    self.panel = self:AddChild(Image("images/global.xml", "square.tex"))
    self.panel:SetSize(PANEL_W - 6, PANEL_H - 6)
    self.panel:SetTint(1, 1, 1, 0.001)
    self.panel:SetClickable(true)
    -- 悬停提示：鼠标示意图标 + 极简文字（U+E0101 = 右键，U+E0102 = 中键）
    self.panel:SetTooltip(ICON_MOUSE_RIGHT .. " 拖动   " .. ICON_MOUSE_MIDDLE .. " 复原")
    -- 悬停提示必须能盖住格子：格子自己不带 tooltip，这里统一由面板兜底

    -- 右上角：宝箱图标 + 数量，一条 Text 搞定（参考简易存储的「容量: x/y」）。
    -- 字体用 NEWFONT_OUTLINE（官方黑描边版），在绿色底上更清楚。
    -- 全部时白字 n/N，筛选后整条变红 x/N。
    -- ⚠️ Text 的 region 以 position 为中心，右对齐要把 position 放在 region 中心。
    self.info = self:AddChild(Text(NEWFONT_OUTLINE, INFO_SIZE, ""))
    self.info:SetRegionSize(INFO_W, 44)
    self.info:SetHAlign(ANCHOR_RIGHT)
    self.info:SetPosition(NUM_X, FILTER_Y) -- ⭐ 简存 numslots_text x=292
    self.info:SetClickable(false)

    -- ⭐ 分隔线：简存 InitPanel:133-136，y=144、700×5、白色 alpha0.4
    self.line = self:AddChild(Image("images/ui.xml", "line_horizontal_white.tex"))
    self.line:SetPosition(0, 144)
    self.line:SetTint(1, 1, 1, 0.4)
    self.line:ScaleToSize(PANEL_W - 20, 5) -- 原 700（面板680）；随面板收窄到 420
    self.line:SetClickable(false)

    -- 顶部一行分类图标：用官方制作栏的 filterslot_frame / filterslot_bg
    -- （craftingmenu_widget.lua:736 MakeFilterButton 同款），选中态用官方 select 贴图
    self.filter_buttons = {} -- button（Select/Unselect/tint 用）
    self.filter_roots = {}   -- 外层 w（位置/整体缩放用）
    self.filter_icons = {}
    self.filter_glows = {}
    -- ⭐ 简存 pos_x 从 -336 起、每格 +48（InitPanel:144-150）
    local x0 = FILTER_X0
    for i, def in ipairs(FILTER_DEFS) do
        -- ⭐ 逐行照抄简存 MakeFilterButton（terminalwidget.lua:184-226）：
        -- 外层 w → scalingroot:SetScale(39/64) → ImageButton(原图不缩放)，
        -- 图标 ScaleToSize(54,54) 再被 scalingroot 缩成 54×0.609≈33。
        -- 之前用 ForceImageSize(40)+图标(16) 导致图标只有简存的一半。
        local w = self:AddChild(Widget("filter_" .. def.id))
        local scalingroot = w:AddChild(Widget("ScalingRoot"))
        scalingroot:SetScale(FILTER_ICON / 64)

        local btn = scalingroot:AddChild(ImageButton(
            CRAFTING_ATLAS,
            "filterslot_frame.tex",
            "filterslot_frame_highlight.tex",
            nil,
            nil,
            "filterslot_frame_select.tex"
        ))
        btn:SetTooltip(def.label)
        btn:SetOnClick(function()
            self:SetFilter(def.id)
        end)
        w:SetPosition(x0 + (i - 1) * FILTER_GAP, FILTER_Y)

        local bg = btn:AddChild(Image(CRAFTING_ATLAS, "filterslot_bg.tex"))
        bg:SetTint(1, 1, 1, FILTER_BG_VISIBLE and 1 or 0)
        bg:SetClickable(false)

        local icon = btn:AddChild(Image(CRAFTING_ICONS_ATLAS, def.icon))
        icon:ScaleToSize(54, 54) -- 简存同款，再经 scalingroot 缩

        -- 白光叠加层：官方高亮框再复制一份，选中时做透明度呼吸
        local glow = btn:AddChild(Image(CRAFTING_ATLAS, "filterslot_frame_highlight.tex"))
        glow:ScaleToSize(70, 70)
        glow:SetTint(1, 1, 1, 0)
        glow:SetClickable(false)

        self.filter_buttons[def.id] = btn
        self.filter_roots[def.id] = w
        self.filter_icons[def.id] = icon
        self.filter_glows[def.id] = glow
    end

    -- ⭐ 5.6.6：四色 UI 完全一致 —— 顶部统一是 5 个分类筛选按钮，
    -- 不再给蓝眼单独藏筛选行 / 加排序按钮。排序切换挪到底部整理按钮上。
    -- 排序模式四色共用，任何颜色点底部按钮都能切 ID序 / 数量序。
    self.sortmode = LoadSortMode()

    -- ⭐ 网格专用缩放层（照搬简存 terminalwidget.lua:813-815）：
    -- gridroot 只包住网格，SetScale(0.6)；面板边框/筛选/按钮都在 self 上不缩放。
    self.gridroot = self:AddChild(Widget("GridRoot"))
    self.gridroot:SetScale(GRID_SCALE)
    self.gridroot:SetPosition(GRID_CX, GRID_Y)

    -- ⭐ 官方 ScrollingGrid（templates.lua:1961）：和简存 TerminalScrolllist 同源，
    -- 缩放链完全交给官方模板。scissor 由 widget_width×列数 自动算，不再手算。
    -- 数据稍后由 RefreshData 用 SetItemsData 灌入。
    self.scrolllist = self.gridroot:AddChild(TEMPLATES.ScrollingGrid({}, {
        context = {},
        scroll_context = { owner = owner, container = self.container },
        widget_width = CELL,
        widget_height = CELL,
        -- ⭐ 2026-11-21 去掉第 7 行：严格 6 行，不留 peek。
        -- 原抄简存写了 peek_percent=1 + peek_height=-5，但官方 templates.lua:1970
        -- `if opts.peek_percent then peek_height = widget_height * peek_percent` ——
        -- peek_percent 覆盖 peek_height，-5 根本没生效，实际 peek=80（整整一行），
        -- 所以视觉上 6 行 + 1 行 peek = 7 行。
        -- 现在两个都不传：peek_height 取默认 widget_height*0.25=20？——不行，
        -- 显式 peek_height=0 保证严格 6 行（0 是真值，or 短路不会取默认）。
        peek_height = 0,
        num_visible_rows = ROWS,
        num_columns = COLS,
        item_ctor_fn = VaultItemCtor,
        apply_fn = VaultApply,
        scrollbar_offset = SCROLLBAR_GAP,
        scrollbar_height_offset = -50, -- 简存 :789 = -50
        end_offset = 1,
    }))
    self.scrolllist:SetPosition(0, 0)

    -- ⭐ 5.9.1-C：RefreshView 门禁（简存 terminalscrolllist.lua:421 同款 need_refresh）。
    -- 官方 truescrolllist.lua:445 的 RefreshView 无条件对 items_per_view 个 widget
    -- 全量调 update_fn；滚动每一帧 OnUpdate 都调 RefreshView → 每帧全量 apply。
    -- 简存自拷了一份 TrueScrollList，加 need_refresh = force or 起始行变 or items 表换。
    -- 这里不复刻官方函数体（避免升级失配），改为临时把 update_fn 换成 noop：
    --   · 数据真变（SetItemsData 换表）/ 跨行滚动（start_index 变）→ 放行全量 apply
    --   · 同一行内滚动（只有 row_offset 变）→ update_fn 走 noop，
    --     但官方 RefreshView 其余逻辑（滚动条 marker、list_root 行内偏移）照常跑。
    -- 收益：滚动时省掉每帧 ~80 次 VaultApply，且滚动手感与官方逐像素一致。
    local noop_apply = function() end
    local base_refreshview = self.scrolllist.RefreshView
    self.scrolllist.RefreshView = function(slf, force)
        local start_index = slf:GetIndexOfFirstVisibleWidget()
        local need = force
            or (start_index ~= slf.displayed_start_index)
            or (slf.displayed_items ~= slf.items)
        if need then
            base_refreshview(slf)
            slf.displayed_items = slf.items
        else
            -- ⭐ --DIAG：每 200 次跳过打一条，确认门禁在滚动/取物时真的生效
            perf_skip_count = perf_skip_count + 1
            if perf_skip_count % 200 == 1 then
                PerfLog("C", "RefreshView 跳过 apply 累计=%d start=%d", perf_skip_count, start_index)
            end
            local real_apply = slf.update_fn
            slf.update_fn = noop_apply
            base_refreshview(slf)
            slf.update_fn = real_apply
        end
    end

    -- ⭐ 5.7.2：数据未到时的加载动画 —— 复用官方 playerbadge 的旋转圆圈
    -- （images/avatars.xml::loading_indicator.tex + Widget:RotateTo 0→-360 循环）。
    -- 放在网格正中央、SetClickable(false) 不抢拖动/格子点击；数据一到就 CancelRotateTo+Hide。
    self.loading_icon = self:AddChild(Image("images/avatars.xml", "loading_indicator.tex"))
    self.loading_icon:SetPosition(0, GRID_Y)
    self.loading_icon:SetScale(1.6)
    self.loading_icon:SetClickable(false)
    self.loading_icon:Hide()

    -- 底部按钮：用官方 carny 系列贴图（简易存储/官方弹窗底部那套），
    -- 图标取自 DST 字体（背包 = 整理，黑洞 = 关闭），不再带任何文字。
    local function MakeBottomButton(icon, x, cb)
        local btn = self:AddChild(ImageButton(
            "images/global_redux.xml",
            "button_carny_long_normal.tex",
            "button_carny_long_hover.tex",
            "button_carny_long_disabled.tex",
            "button_carny_long_down.tex"
        ))
        btn.scale_on_focus = false
        btn:ForceImageSize(BUTTON_W, BUTTON_H)
        btn:SetText(icon)
        btn:SetTextSize(34) -- 图标别太大
        btn:SetPosition(x, BOTTOM_Y)
        btn:SetOnClick(cb)
        return btn
    end
    -- ⭐ 5.6.6：底部按钮 = 排序切换 + 合并堆叠整理（四色统一）。
    --   图标即排序模式：背包=ID/名字序、箱子=数量序；点一下切模式，
    --   同时照旧发官方 DoWidgetButtonAction RPC 做合并堆叠 + 彩虹宝石增强。
    self.btn_sort = MakeBottomButton(ICON_BACKPACK, SORT_X, function()
        self:ToggleSortMode()  -- 切显示顺序（背包 ID序 / 箱子 数量序）
        self:DoSortButton()    -- 合并堆叠整理（服务端 RPC）
    end)
    self:_UpdateSortIcons()
    -- 关闭：复用同一个 mod RPC 把容器关掉（打开状态下 toggle 就是关闭）
    self.btn_close = MakeBottomButton(ICON_WORMHOLE, CLOSE_X, function()
        self:DoCloseButton()
    end)

    -- 右键拖动面板：鼠标落在空白背景上时由 panel 接住，落在格子上仍走格子自己的
    -- 右键（查看物品），互不抢。（参考「能力勋章 1909182187」
    -- scripts/medal_globalfn.lua:512-585 的 MakeMedalDragableUI）
    self.panel.OnControl = function(widget, control, down)
        return self:HandleDragControl(control, down)
    end

    -- 右键：拖动面板。**格子区域不响应**（右键在格子上是「查看物品」），
    --       要抓就从格子周围的空白、标题行、按钮区下手。
    -- 中键：位置复原，整块面板都生效（没别的功能占用中键）。
    -- 只在鼠标落在面板范围内时响应，避免抢占别处的点击。
    self._mousebtn = TheInput:AddMouseButtonHandler(function(button, down)
        if button ~= MOUSEBUTTON_RIGHT and button ~= MOUSEBUTTON_MIDDLE then
            return
        end
        if down then
            -- ⭐ 中键复位：鼠标在哪个面板上就复位哪个（命中判定），四色象限不重叠 → 只有命中的那个响应。
            --    ⚠️ 别用 active_list==self 门禁：那只认"最后打开的面板"，鼠标停在别的面板上按中键会没反应，
            --       四开时表现为"中键失效"。命中判定在 2026-11-21 已修好（GetMouseLocal 直接比 abs），可靠。
            if button == MOUSEBUTTON_MIDDLE then
                if self:IsMouseOverPanel() then
                    self:ResetToDefaultPos()
                end
                return
            end
            -- 右键拖动才要求鼠标在面板内（避免抢占别处的右键查看物品）
            if not self:IsMouseOverPanel() then
                return
            end
            -- DRAG_EXCLUDE_GRID 为 true 时，格子区不接右键拖动
            if not (DRAG_EXCLUDE_GRID and self:IsMouseOverGrid()) then
                self:StartDrag(button)
            end
        elseif self._drag_button == button then
            self:EndDrag()
        end
    end)

    -- ⭐ 5.2.2：全量重建镜像（仅 refresh 事件 / 容量变化时；正常存取走增量）
    self.onrebuildmirror = function()
        self:_RebuildMirror()
        self:QueueRefresh()
    end
    -- 容器变化时刷新（0.12 秒合并一次，160 格频繁存取也不刷屏）
    self.onchanged = function()
        self:QueueRefresh()
    end
    -- ⚠️ 世界单例坑：口袋容器全服共用，A 放入物品 → itemget 广播给所有打开者，
    -- B 客户端也会收到。之前靠"快照对比 added"做自动滚动/闪烁，导致 B 的界面跟着跳。
    -- 已取消自动滚动；闪烁只认【本地玩家自己上传】：
    -- 判据 = "本地玩家背包刚失去物品"后短时间内收到的 itemget（itemlose 只 push 给本人，
    -- 别的玩家失物不会同步过来，可靠区分操作者）。别人上传只刷新数据、不闪不滚。
    self._my_put_until = 0
    self.onplayeritemlose = function()
        self._my_put_until = GetTime() + 0.5
    end
    if ThePlayer ~= nil then
        ThePlayer:ListenForEvent("itemlose", self.onplayeritemlose)
    end

    -- ⭐ 5.2.2：增量维护镜像 —— 事件自带 slot，直接改一格，不再全量读 netvar。
    -- 记录自己上传的槽位（仅自己上传时；非堆叠物品时容器会带 data.slot）→ 用于闪烁提示
    self.onitemget = function(_, data)
        if data ~= nil then
            if data.slot ~= nil then
                self._items[data.slot] = data.item
                if GetTime() <= (self._my_put_until or 0) then
                    self._pending_slot = data.slot
                    self._my_put_until = 0 -- 一次失物只对应一次闪烁，避免连闪
                end
            else
                -- data.item 有但无 slot（合并堆叠等）：按 GUID 反查镜像，保险起见重建
                self:_RebuildMirror()
            end
        end
        self:QueueRefresh()
    end
    self.onitemlose = function(_, data)
        if data ~= nil and data.slot ~= nil then
            self._items[data.slot] = nil
            -- ⭐ 5.9.1-B：客机取物主路径 —— 单格增量，跳过全量刷新链。
            -- 增量成功时同步指纹（GUID 序列已变），避免下一次事件被门禁误判为"没变"。
            if self:_IncrementalRemove(data.slot) then
                self._last_fp = self:ContainerFingerprint()
                return
            end
            -- 增量不适用（筛选态/未就绪）→ 全量兜底
            -- ⭐ --DIAG：确认哪些取物退化成全量（应为 0 或仅筛选态）
            perf_full_count = perf_full_count + 1
            PerfLog("B", "全量兜底 slot=%s filter=%s 累计=%d", tostring(data.slot), self.filter, perf_full_count)
            self:QueueRefresh()
        else
            self:_RebuildMirror()
            self:QueueRefresh()
        end
    end
    container_inst:ListenForEvent("itemget", self.onitemget)
    container_inst:ListenForEvent("itemlose", self.onitemlose)
    container_inst:ListenForEvent("refresh", self.onrebuildmirror)

    -- 位置：四色各归自己象限（DefaultPos），有记忆偏移时叠上去
    self:ApplyPos()
    self:UpdateFilterButtons()
    -- ⭐ 5.6.4：先出 UI 骨架，下一帧再灌数据（客机网络延迟优化）。
    -- 原本这里同步 _RebuildMirror()（GetItems 读 netvar 走网络）+ RefreshData（建 160 格），
    -- 客机打开时会「卡一下才看到面板」。现在先用空 data 铺出可见的空格子框架，
    -- 数据读取/填格子延到下一帧 —— 玩家先看到面板，数据到了再逐渐填充。
    self:_RefreshDeferred()
    self:StartFlash()
    self:StartUpdating()
end)

-- ⭐ 5.7.2：官方加载旋转圆圈（playerbadge.lua:117 同款写法）。
-- 只显示到第一批真实数据落地，之后 CancelRotateTo 收掉，不常驻占用 uianim。
function HslotVaultList:StartLoading()
    if self.loading_icon == nil or self._loading then return end
    self._loading = true
    self.loading_icon:Show()
    local function dorotate()
        if not self._loading then return end
        self.loading_icon:RotateTo(0, -360, 1, dorotate)
    end
    self.loading_icon:CancelRotateTo()
    dorotate()
end

function HslotVaultList:StopLoading()
    self._loading = false
    if self.loading_icon == nil then return end
    self.loading_icon:CancelRotateTo()
    self.loading_icon:Hide()
end

-- ⭐ 5.6.4：延迟数据渲染 —— UI（面板/按钮/空格子框架）先可见，真实数据下一帧再灌。
-- ⭐ 5.7.2：空框架期间叠官方旋转加载圈，避免用户把「空界面」误当成没东西。
function HslotVaultList:_RefreshDeferred()
    self:StartLoading()
    local numslots = self.container ~= nil and self.container:GetNumSlots() or 0
    if numslots > 0 then
        local skeleton = {}
        for i = 1, numslots do
            skeleton[i] = { slot = i, item = nil }
        end
        self.scrolllist:SetItemsData(skeleton)
        self.info:SetString(string.format("%s …/%d", ICON_CHEST, numslots))
    end
    -- 下一帧：读 netvar 建镜像 + 灌真实数据（事件驱动刷新会自动跟上后续变动）
    self.inst:DoTaskInTime(0, function()
        if not self.inst:IsValid() or self.container == nil then
            self:StopLoading()
            return
        end
        self:_RebuildMirror()
        self:RefreshData(true) -- 首次灌数据，绕过数据指纹门禁
        self:StopLoading()     -- 数据到位 → 收起加载圈
    end)
end

-- 选中分类图标的跑马灯（手杖图标同款：色相循环 + 混白提亮 + 白光呼吸）
function HslotVaultList:StartFlash()
    if self._flashtask ~= nil then
        return
    end
    local t = 0
    self._flashtask = self.inst:DoPeriodicTask(FLASH_STEP, function()
        t = t + FLASH_STEP
        local hue = t * 2 * math.pi / FLASH_SPEED
        -- 40% 颜色 + 60% 白，暗色图标也看得清（和 hcane 完全一致）
        local r = (math.sin(hue) + 1) / 2 * 0.4 + 0.6
        local g = (math.sin(hue + 2.094) + 1) / 2 * 0.4 + 0.6
        local b = (math.sin(hue + 4.189) + 1) / 2 * 0.4 + 0.6
        local id = self.filter
        local btn = self.filter_buttons[id]
        if btn ~= nil then
            btn.image:SetTint(r, g, b, 1)
        end
        local icon = self.filter_icons[id]
        if icon ~= nil then
            icon:SetTint(r, g, b, 1)
        end
        -- 白光叠加层同步呼吸：0.1 ~ 1.0，让选中态更扎眼
        local glow = self.filter_glows[id]
        if glow ~= nil then
            local a = 0.1 + 0.9 * (math.sin(t * 2 * math.pi / FLASH_SPEED) + 1) / 2
            glow:SetTint(1, 1, 1, a)
        end
        -- ⭐ 5.6.5：四色半透明背景呼吸灯，复用这条 0.05s task（不另起定时器）。
        -- SetBackgroundTint 内部只是给 3 块 mid/elements 改 SetTint（templates.lua:1870），
        -- 每帧 3 次 tint，四开也才 12 次，开销可忽略；周期 2.4s 比跑马灯更缓。
        if self.frame ~= nil then
            local ba = FRAME_BG_ALPHA_MIN + (FRAME_BG_ALPHA_MAX - FRAME_BG_ALPHA_MIN)
                * (math.sin(t * 2 * math.pi / BG_BREATH_SPEED) + 1) / 2
            self.frame:SetBackgroundTint(self.bg_r, self.bg_g, self.bg_b, ba)
        end
    end)
end

function HslotVaultList:StopFlash()
    if self._flashtask ~= nil then
        self._flashtask:Cancel()
        self._flashtask = nil
    end
    -- ⭐ 5.6.5：停呼吸时把背景 alpha 复位到基础值，别停在中间态
    if self.frame ~= nil then
        self.frame:SetBackgroundTint(self.bg_r, self.bg_g, self.bg_b, FRAME_BG_ALPHA)
    end
end

function HslotVaultList:UpdateFilterButtons()
    for id, btn in pairs(self.filter_buttons) do
        local root = self.filter_roots[id]
        if id == self.filter then
            btn:Select()
            if root ~= nil then root:SetScale(FILTER_SCALE_ON) end -- 选中整体放大
        else
            btn:Unselect()
            if root ~= nil then root:SetScale(1) end
            -- 复位上一轮跑马灯留下的颜色和白光
            btn.image:SetTint(1, 1, 1, 1)
            local icon = self.filter_icons[id]
            if icon ~= nil then
                icon:SetTint(1, 1, 1, 1)
            end
            local glow = self.filter_glows[id]
            if glow ~= nil then
                glow:SetTint(1, 1, 1, 0)
            end
        end
    end
end

-- ====================================================================
-- 右键拖动面板
-- ====================================================================
-- 只在「按下/松开右键」时判断，移动过程交给 TheInput:AddMoveHandler。
function HslotVaultList:HandleDragControl(control, down)
    if control ~= CONTROL_SECONDARY then
        return false
    end
    if down then
        -- DRAG_EXCLUDE_GRID 为 true 时，格子区的右键归格子自己「查看物品」
        if DRAG_EXCLUDE_GRID and self:IsMouseOverGrid() then
            return false
        end
        self:StartDrag(MOUSEBUTTON_RIGHT)
    else
        -- ⭐ 只在自己真正在拖时才收尾（四开时别的面板松手事件也会到这里，
        --    无条件 EndDrag 会在 MoveTo 动画中间读到假位置写进存档）
        if self._drag_button == MOUSEBUTTON_RIGHT then
            self:EndDrag()
        end
    end
    return true
end

-- ====================================================================
-- 拖动 / 命中判定 / 复原位置
-- ====================================================================
-- ⭐ 2026-11-21 重写：改用「简易存储 3383078008」terminalwidget.lua:967-993
-- 的 world_scale 动态测量法，替代原先抄「UI拖拽缩放」的那套锚点换算。
--
-- 原因：面板改挂 hslot_vault_root（containerroot.parent + SetScale(GetHUDScale)）
-- 后，旧 GetMouseLocalPos 里按 ui.h_anchor/v_anchor 做的屏幕换算前提不成立，
-- 算出的鼠标局部坐标整体偏移 → IsMouseOverPanel() 恒 false → 右键/中键被吞。
-- 简存同款挂载结构下它的拖动一直正常，直接照搬它的坐标 scheme。
--
-- 做法：临时把 widget 挪 10 单位，看 GetWorldPosition 变化多少 → 得到
-- world_scale（世界坐标 / 局部坐标 的比例），之后用它双向换算，不依赖锚点假设。

-- 动态测量本 widget 的「世界坐标/局部坐标」比例（结果缓存）
function HslotVaultList:RefreshWorldScale()
    local old_local = self:GetPosition()
    local old_world = self:GetWorldPosition()
    self:SetPosition(old_local + Vector3(10, 10, 0))
    local new_world = self:GetWorldPosition()
    self:SetPosition(old_local)
    local wx = new_world.x - old_world.x
    local wy = new_world.y - old_world.y
    self._world_scale = Vector3(
        (wx ~= 0) and (10 / wx) or 1, -- 局部 / 世界
        (wy ~= 0) and (10 / wy) or 1,
        1
    )
end

-- 鼠标屏幕坐标 → 本 widget 局部坐标（和 GetPosition 同一坐标系）
-- mouse_pos 可传入（MoveHandler 给的 x,y），不传则用 TheInput 当前位置
function HslotVaultList:GetMouseLocal(mouse_pos)
    if self._world_scale == nil then
        self:RefreshWorldScale()
    end
    local m = mouse_pos or TheInput:GetScreenPosition() -- 一个 Vector3，不是两个数字
    local w = self:GetWorldPosition()
    local s = self._world_scale
    return Vector3(
        (m.x - w.x) * s.x,
        (m.y - w.y) * s.y,
        0
    )
end

-- ====================================================================
-- 拖动（照搬「能力勋章 1909182187」medal_globalfn.lua:540-568 的起始快照法）
-- ====================================================================
-- ⭐ 防抖关键：只记录「按下瞬间」的鼠标/面板坐标，之后每次 move 用
--   newpos = p_start + (鼠标 - m_start) × world_scale
--   全程**不再读实时 GetWorldPosition()**。旧版每次 move 都 GetMouseLocal →
--   读 GetWorldPosition，而它基于刚 SetPosition 的值（同帧未必刷新），
--   形成「读自己写的结果」的反馈环 → 面板抖动。
function HslotVaultList:StartDrag(button)
    if self._draghandler ~= nil then
        return
    end
    -- ⭐ 四开防干扰：已有别的面板在拖就不再启动（重叠区右键只拖最先命中的那个）
    if dragging_list ~= nil and dragging_list ~= self then
        return
    end
    dragging_list = self
    if self._world_scale == nil then
        self:RefreshWorldScale()
    end
    self._drag_button = button or MOUSEBUTTON_RIGHT
    -- 起始快照（勋章 m_startpos / p_startpos）
    local m = TheInput:GetScreenPosition()
    self._m_start = Vector3(m.x, m.y, 0)
    local p = self:GetPosition()
    self._p_start = Vector3(p.x, p.y, p.z)

    self._draghandler = TheInput:AddMoveHandler(function(x, y)
        if not TheInput:IsMouseDown(self._drag_button) then
            self:EndDrag()
            return
        end
        local s = self._world_scale
        self:SetPosition(
            self._p_start.x + (x - self._m_start.x) * s.x,
            self._p_start.y + (y - self._m_start.y) * s.y,
            0
        )
    end)
end

-- ====================================================================
-- 位置：四色默认各归一个象限（小幅偏移），其它情况回屏幕正中
-- ====================================================================
-- 父级 controls.containerroot 自带 MIDDLE 锚点 + SCALEMODE_PROPORTIONAL
-- （controls.lua:261-264），所以位置 (0,0) 就是屏幕正中，不需要自己按屏幕比例去推算。
-- 四色另外加象限基准偏移（见 DEFAULT_QUADRANTS），避免同时打开时叠在一起。
-- （main/ui.lua:10-13：挂到 containerroot 同级，只套一个 GetHUDScale，
--  面板自己永远 SetPosition(0,0)）。之前那套 MeasureScale / FitPanelSize
-- 是「先按屏幕比例硬算一遍」，屏幕一变就整体走形，已删除。
-- ⭐ 2026-11-23：四色容器改成独立 type 可同时打开 → 默认位置按象限错开。
--    偏移按用户手动拖好的截图反推（widget 单位）：横向 ±230、纵向 ±164。
--    四色面板可见约 308 宽 → 左右内侧边缘 ±76 → 中间空隙约 152，正好放绿眼/切斯特面板（约 123 宽）。
--    纵向面板高约 294，±164 时上下边缘接近屏幕顶/底但不越界（与截图一致）。
--    用户日后拖动过的仍叠自己的 _offset（存 pos4）。
local DEFAULT_QUADRANTS = {
    hslot       = Vector3(-386, 260, 0),  -- 蓝：左上
    purple_fish = Vector3(386, 260, 0),   -- 紫：右上
    orange_fish = Vector3(-386, -230, 0), -- 橙：左下
    yellow_fish = Vector3(386, -230, 0),  -- 黄：右下
}
function HslotVaultList:DefaultPos()
    -- 基准位置：按容器 key 分到四象限；未知 key（红/绿眼等复用本面板）仍回正中
    return DEFAULT_QUADRANTS[self.container_key] or Vector3(0, 0, 0)
end

-- 实际位置 = 默认位置(0,0) + 用户拖动留下的偏移
-- smooth = true 时用 0.25 秒补间（中键复位/出画面回中心时用）
function HslotVaultList:ApplyPos(smooth)
    local base = self:DefaultPos()
    local o = self._offset or Vector3(0, 0, 0)
    local target = Vector3(base.x + o.x, base.y + o.y, 0)
    if smooth and self.inst ~= nil and self.inst:IsValid() then
        self:MoveTo(self:GetPosition(), target, 0.25)
    else
        self:SetPosition(target.x, target.y, 0)
    end
end

-- 面板中心是否已跑出画面（世界坐标 vs 屏幕尺寸）。
-- 测试存档里旧偏移可能把面板拖到屏幕外，打开后完全看不到 → 用这个判定自动回中心。
-- 只在「打开时 / 松手时」各查一次，不在 move 里查，避免反馈抖动。
function HslotVaultList:IsCenterOffScreen()
    local w = self:GetWorldPosition()
    local sw, sh = TheSim:GetScreenSize()
    -- 留一点容差：中心至少要在屏幕内（含 20px 边缘余量）
    local margin = 20
    return w.x < -margin or w.x > sw + margin
        or w.y < -margin or w.y > sh + margin
end

-- 若中心出画面则【直接回屏幕正中 (0,0)】并清偏移；返回是否真的重置了。
-- ⚠️ 不回 DefaultPos()（四象限基准）：基准位置在某些分辨率/缩放下也可能看不到，
--    出屏兜底必须回真正的屏幕中心，保证面板一定能看见。
--    存盘偏移 = 0 - DefaultPos()，使下次打开 ApplyPos(base+offset) 仍落在 (0,0)。
function HslotVaultList:EnsureCenterOnScreen()
    if self:IsCenterOffScreen() then
        local base = self:DefaultPos()
        self._offset = Vector3(-base.x, -base.y, 0)
        self:ApplyPos(true)
        local key = PosKeyOf(self.container_key)
        saved_pos[key] = self._offset
        TheSim:SetPersistentString(SAVE_KEY .. "_" .. key,
            string.format("%.2f,%.2f", self._offset.x, self._offset.y), false)
        return true
    end
    return false
end

-- 中键复原：偏移清零 → 回默认位置（四色各归自己象限 / 其它回正中）并写盘
function HslotVaultList:ResetToDefaultPos()
    self._offset = Vector3(0, 0, 0)
    self:ApplyPos(true)
    local key = PosKeyOf(self.container_key)
    saved_pos[key] = Vector3(0, 0, 0)
    TheSim:SetPersistentString(SAVE_KEY .. "_" .. key, "0.00,0.00", false)
end

-- ====================================================================
-- 鼠标命中判定
-- ====================================================================
-- ⭐ 2026-11-21 修复：GetMouseLocal() 现在返回的是「鼠标相对面板中心的偏移」
-- （m - GetWorldPosition，面板中心=原点），**不是**旧版的父级绝对坐标。
-- 所以这里直接用 loc.x/loc.y 跟半宽比，**绝不能再减 self:GetPosition()**——
-- 旧代码 loc - pos 在面板居中(pos≈0)时碰巧对，一旦拖到右上角(pos=+300,+200)
-- 就把命中区整体推到左上，导致中键/右键只有特定区域才响应。
function HslotVaultList:IsMouseOverPanel()
    local loc = self:GetMouseLocal()
    local lx, ly = self:GetLooseScale()
    lx = (lx ~= nil and lx ~= 0) and lx or 1
    ly = (ly ~= nil and ly ~= 0) and ly or 1
    return math.abs(loc.x) <= PANEL_W / 2 * lx
        and math.abs(loc.y) <= PANEL_H / 2 * ly
end

-- 鼠标是否落在格子（滚动列表可视区）里。
-- loc 已是相对面板中心的偏移；网格在 gridroot 内（位置 GRID_CX/GRID_Y，缩放 GRID_SCALE），
-- 所以减掉 gridroot 偏移即可（同样不再减 self:GetPosition()）。
function HslotVaultList:IsMouseOverGrid()
    local loc = self:GetMouseLocal()
    local dx = loc.x - GRID_CX
    local dy = loc.y - GRID_Y
    return math.abs(dx) <= (GRID_W / 2) * GRID_SCALE
        and math.abs(dy) <= (GRID_H / 2) * GRID_SCALE
end

function HslotVaultList:EndDrag()
    if dragging_list == self then dragging_list = nil end -- ⭐ 释放全局拖动锁
    if self._draghandler ~= nil then
        self._draghandler:Remove()
        self._draghandler = nil
    end
    self._m_start = nil
    self._p_start = nil
    self._drag_button = nil
    -- 出画面则回中心（松手时查一次；拖到屏幕外不合法）
    if self:EnsureCenterOnScreen() then
        return
    end
    -- 记住这次拖到哪了（存「相对默认位置的偏移」，按容器分开），下次打开还在原地
    local key = PosKeyOf(self.container_key)
    local base = self:DefaultPos()
    local pos = self:GetPosition()
    self._offset = Vector3(pos.x - base.x, pos.y - base.y, 0)
    saved_pos[key] = self._offset
    TheSim:SetPersistentString(SAVE_KEY .. "_" .. key,
        string.format("%.2f,%.2f", self._offset.x, self._offset.y), false)
end

function HslotVaultList:SetFilter(id)
    if self.filter == id then
        return
    end
    self.filter = id
    self._pending_slot = nil
    -- 切筛选：丢掉冻结布局，强制按新筛选重排，并回到顶部
    self._view_slots = nil
    self._view_set = nil
    self._scroll_top_until = GetTime()
    self:UpdateFilterButtons()
    self:RefreshData(true) -- 筛选变了必须重排，绕过数据指纹门禁
end

-- ⭐ 5.6.6：底部按钮图标 = 当前排序模式（背包=ID/名字序、箱子=数量序）。
function HslotVaultList:_UpdateSortIcons()
    if self.btn_sort == nil then return end
    self.btn_sort:SetText((self.sortmode == SORT_QTY) and ICON_CHEST or ICON_BACKPACK)
end

function HslotVaultList:ToggleSortMode()
    self.sortmode = (self.sortmode == SORT_QTY) and SORT_ALPHA or SORT_QTY
    SaveSortMode(self.sortmode)
    self:_UpdateSortIcons()
    self._scroll_top_until = GetTime() -- 切排序回顶
    -- 映射路径下排序体现在 _display_guids；重排显示身份序列再刷布局。
    self:SortDisplayLocal()
    self:RefreshData(true)             -- 排序变了必须重排，绕过数据指纹门禁
end

-- 整理按钮：先做「本地显示排序」，再照旧发官方 RPC。
-- ⭐ 4.8.4：显示顺序按物品身份(GUID)冻结，不按槽位号。服务端整理只是搬槽位，
--    别的玩家的 _display_guids 没变 → 看到的顺序不变；自己点整理才改自己的序列。
-- （networkclientrpc.lua:528 会校验 IsOpenedBy + validfn，再调用服务端 hslot_btn_fn）
function HslotVaultList:DoSortButton()
    local inst = self.container_inst
    if inst == nil or not inst:IsValid() then
        return
    end
    local rep = inst.replica.container
    if rep == nil or rep:IsBusy() then
        return
    end
    -- ⭐ 5.6.6：四色统一走映射路径 —— 本地只发 RPC，服务端负责合并堆叠 +
    -- 彩虹宝石增强（蓝+16/复制、紫×2、橙修复、黄复制×6）；显示顺序由
    -- ToggleSortMode → SortDisplayLocal 按当前 sortmode 重排（不走真实槽位）。
    -- 整理是服务端异步做的，会连续来好几波物品变动事件。
    -- 用时间窗盖住整段过程：期间每次刷新都回顶、也不跟着物品乱跳
    self._scroll_top_until = GetTime() + 1.2
    SendRPCToServer(RPC.DoWidgetButtonAction, nil, inst, nil)
end

-- ⭐ 4.8.4：把当前显示身份序列按当前排序模式重排（只改本地 _display_guids）。
-- ⭐ 5.6.6：四色统一，支持两种模式 —— 背包=ID/名字序、箱子=数量降序。
-- 同名物品用耐久降序 + GUID 兜底，保证顺序稳定不跳。
function HslotVaultList:SortDisplayLocal()
    if self.container == nil then return end
    local items = self._items or {}
    local numslots = self.container:GetNumSlots() or 0
    self:_SyncDisplayOrder(items, numslots)
    local order = {}
    for i = 1, numslots do
        local guid = self._display_guids[i]
        local slot = (guid ~= nil) and self._guid_slot[guid] or nil
        local item = slot ~= nil and items[slot] or nil
        if item ~= nil then
            -- ⭐ 5.6.7：数量必须走 replica —— 客机(客户端)物品实体只有 replica，
            -- 没有真实 components；用 item.components.stackable 时 qty 恒为 1，
            -- 数量排序在客机完全失效（本地主机测试正常，线上连服就废）。
            -- 官方 itemtile.lua:392 客户端也是读 replica.stackable:StackSize()。
            order[#order + 1] = {
                guid = guid,
                prefab = item.prefab or "",
                qty = StackOf(item),   -- replica.stackable:StackSize()（两端通用）
            }
        end
    end
    local mode = self.sortmode or SORT_ALPHA
    -- ⭐ 5.7.2：线上同名乱序的根因是中间键（耐久客机恒 0 / 数量变动）让比较结果浮动。
    -- 现在只保留「物品名 → 唯一 GUID」两条铁律；数量模式仅在第一位插数量降序。
    table.sort(order, function(a, b)
        if mode == SORT_QTY and a.qty ~= b.qty then
            return a.qty > b.qty
        end
        if a.prefab ~= b.prefab then
            return a.prefab < b.prefab
        end
        return (a.guid or 0) < (b.guid or 0)
    end)
    self._display_guids = {}
    self._display_set = {}
    for i = 1, numslots do
        local e = order[i]
        local guid = (e ~= nil) and e.guid or nil
        self._display_guids[i] = guid
        if guid ~= nil then self._display_set[guid] = true end
    end
    -- 强制下一帧按新序列重建冻结布局
    self._view_slots = nil
    self._view_set = nil
end

-- ⭐ 5.2.2：全量重建镜像 —— 只在首次打开 / refresh 事件 / 容量变化 / 事件缺 slot 时调用。
-- 正常存取走 itemget/itemlose 增量写，不读 netvar。
function HslotVaultList:_RebuildMirror()
    if self.container == nil then return end
    local numslots = self.container:GetNumSlots() or 0
    local real = self.container:GetItems() or {}
    local mirror = self._items or {}
    for slot = 1, numslots do
        mirror[slot] = real[slot]
    end
    -- 缩容/换容器时清掉尾部残留（扩容时新槽为 nil，天然是洞）
    for slot = numslots + 1, #mirror do
        mirror[slot] = nil
    end
    self._items = mirror
    self._mirror_numslots = numslots
end

function HslotVaultList:QueueRefresh()
    if self._refreshtask ~= nil then
        return
    end
    self._refreshtask = self.inst:DoTaskInTime(REFRESH_INTERVAL, function()
        self._refreshtask = nil
        if self.inst:IsValid() then
            self:RefreshData()
        end
    end)
end

function HslotVaultList:OnUpdate(dt)
    -- 首次更新时才套默认位置：ctor 阶段还没 AddChild 到父级，
    -- GetScale() 拿不到父级缩放，算出来的屏幕半宽是错的
    if not self._pos_applied then
        self._pos_applied = true
        -- ctor 时父级可能还没挂上、锚点还没生效，这里再套一次位置兜底。
        -- 位置 = 默认位置（居中 / 制作栏右侧）+ 上次拖动留下的偏移。
        self:ApplyPos()
        -- 存档里的旧偏移可能把面板拖出画面（测试存档就遇到过）→ 检测并回中心。
        -- ⚠️ 延迟一帧：同一帧内 SetPosition 后 GetWorldPosition 可能还没刷新，
        -- 下一帧世界矩阵更新后再读才准。
        self.inst:DoTaskInTime(0, function()
            if self.inst:IsValid() then
                self:EnsureCenterOnScreen()
            end
        end)
    end

    -- 兜底：官方的底图/按钮/槽位被任何途径（refresh、暂停恢复、别的 MOD 调 Show）
    -- 重新显示时再藏回去。
    -- ⚠️ 只藏「内容」，绝不藏 widget 本身 —— widget 不可见会让客户端认为容器没打开，
    -- 导致 Shift+左键转移、制作时材料识别全部失效（见 modmain 里的详细注释）。

    -- ⭐ 5.2.2：数据刷新已改纯事件驱动（itemget/itemlose/refresh 增量维护镜像），
    --    不再轮询签名。合并堆叠虽不推 itemget，但物品引用没变、只是 stacksize 变了：
    --    官方 ItemTile 自带 stacksizechange 监听刷数字（itemtile.lua:239），
    --    我们的镜像存引用、StackOf() 现读 netvar → 数字自动对，无需刷新。
    --    下面这段轮询【只做藏内容兜底】，跟数据刷新无关，不能删：
    --    别的途径（refresh / 暂停恢复 / 第三方 MOD 调 Show）让官方底图重显时要再藏回去。
    --    ⚠️ 只藏「内容」，绝不藏 widget 本身 —— widget 不可见会让客户端认为容器没打开，
    --    导致 Shift+左键转移、制作材料识别全部失效。
    self._poll = (self._poll or 0) + dt
    if self._poll >= POLL_INTERVAL then
        self._poll = 0
        local w = self.container_widget
        if w ~= nil and w.inst ~= nil and w.inst:IsValid() then
            if w._hslot_keep_visible then
                -- 保可见模式：只藏内容，widget 本身必须 visible（否则容器不算已打开）
                if w.bgimage ~= nil and w.bgimage.shown then w.bgimage:Hide() end
                if w.bganim ~= nil and w.bganim.shown then w.bganim:Hide() end
                if w.button ~= nil and w.button.shown then w.button:Hide() end
                if w.inv ~= nil then
                    for _, slot in pairs(w.inv) do
                        if slot ~= nil and slot.shown then slot:Hide() end
                    end
                end
            elseif w.shown then
                w:Hide()
            end
        end
    end
end

-- ⭐ 5.2.1：完整数据指纹（槽位号 + GUID + 堆叠），读本地镜像。
-- 世界单例容器 + 多空间同开时，重复的 itemget / 无效广播会触发一堆 QueueRefresh，
-- 每次都全量 SetItemsData(160 格) = 明显卡顿。数据指纹没变就跳过全量重建。
-- 物品换位/增减/堆叠变化 → 指纹变 → 照常刷；耐久/新鲜度由官方 ItemTile 自己监听 dirty，不靠这里。
function HslotVaultList:ContainerFingerprint()
    local items = self._items
    local numslots = self.container ~= nil and self.container:GetNumSlots() or 0
    if items == nil or numslots <= 0 then return "nil" end
    local parts = {}
    -- ⭐ 5.9.1：轻量指纹 —— 只拼 GUID 序列，不再每槽 StackOf() 读 netvar。
    -- 客机取物会走这里，原写法 160 次 replica.stackable:StackSize()（netvar 读）
    -- 叠在全量刷新链上。指纹的职责只是判断「物品增减/换位」：GUID 序列足够。
    -- 堆叠数变化不推 itemget，但 ItemTile 自带 stacksizechange 监听会自己刷数字
    -- （itemtile.lua:239 / Refresh :391），不需要靠这里触发全量 SetItemsData。
    for slot = 1, numslots do
        local item = items[slot]
        parts[#parts + 1] = (item ~= nil and item.GUID ~= nil) and tostring(item.GUID) or "0"
    end
    return table.concat(parts, ",")
end

-- ⭐ 5.9.1-B：单格增量移除 —— 客机取物的主路径。
-- 取物事件自带 slot，只需：① 镜像清格（调用方已做）② 把缓存 data 对应位的 item 置空
-- ③ 只刷那一个可见 cell ④ 更新计数文本。全程不跑指纹/统计/映射/SetItemsData 全量链。
-- ⚠️ 只在 "全部" 筛选下走增量：筛选视图是压缩的（index ≠ slot，取物后物品会前移补位），
--    增量无法正确维护压缩顺序 → 筛选态回退全量 RefreshData。
-- ⚠️ 留洞语义：这里只清 item、不重排 _view_slots（和冻结布局一致，后面的物品不往前挤）。
function HslotVaultList:_IncrementalRemove(slot)
    if self.filter ~= "ALL" or self._last_data == nil or self._data_slot_index == nil then
        return false
    end
    local idx = self._data_slot_index[slot]
    if idx == nil or self._last_data[idx] == nil then
        return false -- 该 slot 不在当前视图（如筛选态/未就绪），交回全量
    end
    local entry = self._last_data[idx]
    if entry.item == nil then
        return true -- 已空，无需刷
    end
    entry.item = nil -- 原地改：data 表引用不变 → 配合 5.9.1-C 门禁不触发全量 apply

    -- 只刷当前可见的那一格（ idx → widget 下标 = idx - displayed_start_index ）
    local list = self.scrolllist
    local start = list.displayed_start_index or 0
    local cell = list.widgets_to_update and list.widgets_to_update[idx - start]
    if cell ~= nil then
        VaultApply(list.context, cell, entry, idx)
    end
    -- ⭐ --DIAG：确认取物走的是单格增量（slot→idx→可见 cell 命中）
    PerfLog("B", "增量移除 slot=%d → idx=%d cell_visible=%s", slot, idx, tostring(cell ~= nil))

    -- 更新计数文本（沿用 RefreshData 的格式，避免两套格式漂移）
    self._used_count = math.max(0, (self._used_count or 0) - 1)
    local numslots = self.container ~= nil and (self.container:GetNumSlots() or 0) or 0
    self.info:SetString(string.format("%s %d/%d", ICON_CHEST, self._used_count, numslots))
    return true
end

function HslotVaultList:RefreshData(force)
    if self.container == nil or self.container_inst == nil or not self.container_inst:IsValid() then
        return
    end

    -- ⭐ 5.2.1：数据指纹门禁 —— 指纹没变且非强制时直接跳过全量重建。
    -- 世界单例容器 + 多空间同开时 itemget/轮询会反复触发，原样每次都跑 160 格 FillGrid。
    -- 打开/整理/切筛选/自身上传走 force=true 绕过（那些要重建布局或闪格）。
    local fp = self:ContainerFingerprint()
    if not force and fp == self._last_fp then
        self._pending_slot = nil -- 数据没变，别把闪烁标记留到下次真刷新时误闪
        return
    end
    self._last_fp = fp

    local numslots = self.container:GetNumSlots() or 0
    if numslots <= 0 then
        -- 容器数据还没同步到位，稍后重试几次
        self._retry = (self._retry or 0) + 1
        if self._retry <= 5 then
            self.inst:DoTaskInTime(0.2, function()
                if self.inst:IsValid() then
                    self:RefreshData(true) -- 数据刚同步到位，绕过门禁
                end
            end)
        end
        return
    end
    self._retry = nil

    -- ⭐ 5.2.2：容器扩容后镜像要补新槽（正常槽位由事件增量维护，这里只兜容量变化）
    if numslots ~= self._mirror_numslots then
        self:_RebuildMirror()
    end
    local items = self._items or {}
    local data = {}
    local used = 0
    local shown = 0

    -- ⚠️ 已删除"快照对比 added → 自动滚动/闪烁"：口袋容器是世界单例，别人放入物品时
    --    这里也会算出 added，导致自己的界面跟着滚（实测同步影响另一个玩家）。
    --    现在只有【本地玩家自己上传】（_pending_slot，由 itemlose 判据确认）才做视觉提示。

    -- 统计：已用槽位 / 当前筛选命中数
    for slot = 1, numslots do
        local item = items[slot]
        if item ~= nil then
            used = used + 1
            if MatchesFilter(item, self.filter) then
                shown = shown + 1
            end
        end
    end

    -- ⭐ 5.6.6：四色统一走映射路径（蓝眼不再直连排序）。
    -- ⭐ 4.8.4：每次都按「身份序列 → 当前槽位」重算映射。
        -- 服务端整理 / 别的玩家取物会把物品搬到别的槽位，不重算的话我这边同一批物品
        -- 就跟着换位了。_display_guids 本身只在自己点整理时才变，
        -- 取走物品原位留洞 → 保留原来的「冻结布局」手感（后面的物品不会缩上来）。
        self:RebuildViewSlots(items, numslots)

        for i = 1, #self._view_slots do
            local slot = self._view_slots[i]
            local item = items[slot]
            if item ~= nil and MatchesFilter(item, self.filter) then
                data[#data + 1] = { slot = slot, item = item }
            else
                -- 被拿走 / 不再匹配：格子留着，空着（和箱子一致）
                data[#data + 1] = { slot = slot, item = nil }
            end
        end

        -- 新放进来的匹配物品：追加到末尾（冻结布局不回头填洞）
        for slot = 1, numslots do
            local item = items[slot]
            if item ~= nil and not self._view_set[slot] and MatchesFilter(item, self.filter) then
                self._view_slots[#self._view_slots + 1] = slot
                self._view_set[slot] = true
                data[#data + 1] = { slot = slot, item = item }
            end
        end

        -- 底部左侧信息：n/N 固定；筛选时后面追加「宝箱图标 + 命中数」，并标红
        -- 右上角：宝箱图标固定在前；全部 = 白字「已用/总数」，筛选后 = 红字「命中/总数」
        if self.filter == "ALL" then
            self.info:SetString(string.format("%s %d/%d", ICON_CHEST, used, numslots))
            self.info:SetColour(1, 1, 1, 1)
        else
            self.info:SetString(string.format("%s %d/%d", ICON_CHEST, shown, numslots))
            self.info:SetColour(1, 0.32, 0.26, 1)
        end

    self.scrolllist:SetItemsData(data)

    -- ⭐ 5.9.1-B：缓存本次灌入的 data 表（原地引用，不再新建）+ slot→显示位映射，
    -- 供 onitemlose 走单格增量。∀ display 位 i，data[i].slot 唯一（RebuildViewSlots 保证）。
    self._last_data = data
    self._data_slot_index = {}
    for i = 1, #data do
        local s = data[i].slot
        if s ~= nil and self._data_slot_index[s] == nil then
            self._data_slot_index[s] = i
        end
    end
    self._used_count = used
    self._shown_count = shown

    if self._scroll_top_until ~= nil and GetTime() <= self._scroll_top_until then
        -- 点了整理 / 切了筛选：直接回顶（本地操作，保留）
        self._pending_slot = nil
        self.scrolllist:ResetScroll()
    else
        -- ⭐ 取消"上传后自动滚动到该物品"（ScrollToDataIndex）：世界单例容器下会同步影响别的玩家。
        --    只保留闪烁提示，且仅当【本地玩家自己上传】（_pending_slot 由 itemlose 判据确认）时触发。
        local target_slot = self._pending_slot
        self._pending_slot = nil
        if target_slot ~= nil then
            -- 列表是压缩过的，index ≠ slot，按 slot 反查；只闪当前可见格，不滚列表
            for i = 1, #data do
                if data[i].slot == target_slot then
                    self:FlashDataIndex(i)
                    break
                end
            end
        end
    end
end

-- ⭐ 4.8.4：显示顺序按「物品身份 GUID」冻结，不按槽位号。
-- 服务端整理会把物品搬到别的槽位；按槽位号冻结的话，别人一整理，
-- 我这边同一批物品就跟着换位了。改成记 GUID 后，物品换槽也能找回原显示位置。
-- _display_guids 是「固定长度 = numslots」的身份数组，空格留洞：
--   · 取走物品 → 原位留洞，后面的物品不往前挤（保留原来的冻结布局手感）
--   · 服务端换槽 → 按 GUID 找回新槽位，显示位置不变
-- 首次打开 = 照服务端当前槽位顺序建身份序列（即"重新打开同步空间原本的顺序"）。
function HslotVaultList:_SyncDisplayOrder(items, numslots)
    self._guid_slot = {}
    self._guid_last_seen = self._guid_last_seen or {}
    local now = GetTime()
    for slot = 1, numslots do
        local item = items[slot]
        if item ~= nil and item.GUID ~= nil then
            self._guid_slot[item.GUID] = slot
            self._guid_last_seen[item.GUID] = now
        end
    end

    if self._display_guids == nil then
        self._display_guids = {}
        self._display_set = {}
        for slot = 1, numslots do
            local item = items[slot]
            local guid = (item ~= nil and item.GUID ~= nil) and item.GUID or nil
            self._display_guids[slot] = guid
            if guid ~= nil then self._display_set[guid] = true end
        end
        return
    end

    -- 被取走 / 被合并掉的留洞；新出现的按服务端槽位顺序补进前面的洞。
    -- ⚠️ 服务端整理是「全部取出→再放回」，中途物品会短暂不在容器里：
    --    给 1.5s 宽限期，否则那一瞬会被当成"取走了"而留洞，放回时补到别的位 → 顺序错位。
    for i = 1, numslots do
        local guid = self._display_guids[i]
        if guid ~= nil and self._guid_slot[guid] == nil
            and now - (self._guid_last_seen[guid] or 0) > 1.5 then
            self._display_guids[i] = nil
            self._display_set[guid] = nil
        end
    end
    -- ⭐ 5.2.1：新物品补洞修正 —— 优先补到它【真实槽位对应的显示位】（放入哪就显示哪）。
    -- 旧写法 table.remove(holes) 从洞列表【尾部】取：多个洞时（取走过好几个物品），
    -- 用户把东西放进第10格空位、服务端也存进 slot10，界面却显示到最后一个洞 → "跑最后面"。
    -- 服务端入槽本来就是对的（用户说得对：只是显示问题），这里只改客户端映射。
    -- 同时保留 5.1.1 的 O(n) 洞列表（一次收集，不重复扫描）。
    local holes = nil
    local function get_holes()
        if holes == nil then
            holes = {}
            for i = 1, numslots do
                if self._display_guids[i] == nil then
                    holes[#holes + 1] = i
                end
            end
        end
        return holes
    end
    for slot = 1, numslots do
        local item = items[slot]
        if item ~= nil and item.GUID ~= nil and not self._display_set[item.GUID] then
            local hole = nil
            if self._display_guids[slot] == nil then
                -- 真实槽位本身就是洞 → 直接补到原位（所见即所得）
                hole = slot
                local hs = get_holes()
                for k, h in ipairs(hs) do
                    if h == slot then table.remove(hs, k); break end
                end
            else
                -- 该显示位被冻结布局里别的物品占着 → 退而取最前面的洞（不再取尾部）
                hole = table.remove(get_holes(), 1)
            end
            if hole ~= nil then
                self._display_guids[hole] = item.GUID
                self._display_set[item.GUID] = true
            end
        end
    end
    -- 容器扩容时新下标天然为 nil（洞），无需补表；也不用 # 取长度（有洞时不可靠）
end

-- 重建「冻结布局」：按身份序列 → 当前槽位，得到当前筛选下要显示的槽位列表
-- ⚠️ 「全部」要把 160 个槽位全列出来（空格也要有格子，才能直接往里拖），
-- 只有真正的筛选才压缩成「仅匹配物品」。
function HslotVaultList:RebuildViewSlots(items, numslots)
    items = items or self._items or {}
    numslots = numslots or (self.container ~= nil and self.container:GetNumSlots()) or 0
    self:_SyncDisplayOrder(items, numslots)
    self._view_slots = {}
    self._view_set = {}
    local used = {}
    -- ⭐ 5.1.1：预先收集空槽队列 + 游标，替代原来「每个洞都从 1 扫到 numslots」
    -- 的 O(n²) 内层循环。满仓整理那一波能省掉上万次迭代。
    local free_slots = {}
    for s = 1, numslots do
        if items[s] == nil then
            free_slots[#free_slots + 1] = s
        end
    end
    local free_cursor = 1
    for i = 1, numslots do
        local guid = self._display_guids[i]
        local slot = (guid ~= nil) and self._guid_slot[guid] or nil
        if slot == nil then
            -- 洞：优先用同序号空槽，被占就从队列取下一个没用过的空槽 O(1)
            if items[i] == nil and not used[i] then
                slot = i
            else
                while free_cursor <= #free_slots and used[free_slots[free_cursor]] do
                    free_cursor = free_cursor + 1
                end
                if free_cursor <= #free_slots then
                    slot = free_slots[free_cursor]
                    free_cursor = free_cursor + 1
                end
            end
        end
        if slot ~= nil then
            used[slot] = true
            local item = items[slot]
            if self.filter == "ALL" or (item ~= nil and MatchesFilter(item, self.filter)) then
                self._view_slots[#self._view_slots + 1] = slot
                self._view_set[slot] = true
            end
        end
    end
end

-- 关闭按钮：容器现在是打开的，走同一个 mod RPC 的 toggle 就是关闭
-- 关闭按钮：按容器自己的 key 走通用 toggle（蓝= hslot，紫/橙/黄= *_fish）
function HslotVaultList:DoCloseButton()
    local key = self.container_key
    if key == nil then
        SendModRPCToServer(MOD_RPC["hslot_pocket"]["toggle_blue"])
        return
    end
    SendModRPCToServer(MOD_RPC["hslot_pocket"]["toggle"], key)
end

-- ====================================================================
-- 跳转到某格后的「放大 + 跑马灯」提示
-- ====================================================================
function HslotVaultList:FlashDataIndex(index)
    local list = self.scrolllist
    if list == nil or list.widgets_to_update == nil then
        return
    end
    -- 数据 index → 当前可见的格子 widget index
    local wi = index - (list.displayed_start_index or 0)
    local cell = list.widgets_to_update[wi]
    if cell ~= nil then
        self:FlashCell(cell)
    end
end

function HslotVaultList:FlashCell(cell)
    self:StopCellFlash()
    self._flashcell = cell
    local t = 0
    cell:SetScale(1.22)
    self._cellflashtask = self.inst:DoPeriodicTask(FLASH_STEP, function()
        t = t + FLASH_STEP
        -- 跑马灯着色（同 hcane：40% 颜色 + 60% 白）
        local hue = t * 2 * math.pi / 0.8
        local r = (math.sin(hue) + 1) / 2 * 0.4 + 0.6
        local g = (math.sin(hue + 2.094) + 1) / 2 * 0.4 + 0.6
        local b = (math.sin(hue + 4.189) + 1) / 2 * 0.4 + 0.6
        local img = (cell.slot ~= nil and cell.slot.tile ~= nil) and cell.slot.tile.image or nil
        if img ~= nil and img.inst ~= nil and img.inst:IsValid() then
            img:SetTint(r, g, b, 1)
        end
        -- 0.4 秒内缩回原尺寸
        local k = math.min(t / 0.4, 1)
        cell:SetScale(1 + 0.22 * (1 - k))
        if t >= 1 then
            if img ~= nil and img.inst ~= nil and img.inst:IsValid() then
                img:SetTint(1, 1, 1, 1)
            end
            cell:SetScale(1)
            self:StopCellFlash()
        end
    end)
end

function HslotVaultList:StopCellFlash()
    if self._cellflashtask ~= nil then
        self._cellflashtask:Cancel()
        self._cellflashtask = nil
    end
    local cell = self._flashcell
    self._flashcell = nil
    if cell ~= nil and cell.inst ~= nil and cell.inst:IsValid() then
        cell:SetScale(1)
    end
end

function HslotVaultList:OnDestroy()
    -- ⭐ 从有序数组移除自己
    for i, list in ipairs(active_lists) do
        if list == self then
            table.remove(active_lists, i)
            break
        end
    end
    if active_list == self then
        -- 最后打开的关了 → 回退到「次新打开的」（数组最后一个），符合直觉
        active_list = active_lists[#active_lists]
    end
    self:StopFlash()
    self:StopCellFlash()
    self:StopLoading()
    self:EndDrag()
    if self._mousebtn ~= nil then
        self._mousebtn:Remove()
        self._mousebtn = nil
    end
    if self._refreshtask ~= nil then
        self._refreshtask:Cancel()
        self._refreshtask = nil
    end
    if ThePlayer ~= nil and self.onplayeritemlose ~= nil then
        ThePlayer:RemoveEventCallback("itemlose", self.onplayeritemlose)
        self.onplayeritemlose = nil
    end
    if self.container_inst ~= nil and self.container_inst:IsValid() then
        self.container_inst:RemoveEventCallback("itemget", self.onitemget)
        self.container_inst:RemoveEventCallback("itemlose", self.onitemlose)
        self.container_inst:RemoveEventCallback("refresh", self.onrebuildmirror)
    end
    self._items = nil
end

return HslotVaultList
