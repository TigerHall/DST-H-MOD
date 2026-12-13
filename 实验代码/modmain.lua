GLOBAL.setmetatable(env, { __index = function(t, k) return GLOBAL.rawget(GLOBAL, k) end })

local Vector3 = GLOBAL.Vector3
local SpawnPrefab = GLOBAL.SpawnPrefab
local Class = GLOBAL.Class
local Brain = GLOBAL.Brain -- brain.lua 返回 true，Brain 是全局类
require("behaviours/wander") -- 返回 true，Wander 是全局类
local Wander = GLOBAL.Wander

-- 官方 Wander 行为 + 自建小脑子：复用官方游走节奏，但只绕池心转，
-- 不使用官方 OceanFishBrain（它会追食物/herd，还会依赖水下 SG）
local HH_FISH_WANDER = {}
local HHFishBrain = Class(Brain, function(self, inst, center)
    Brain._ctor(self, inst)
    self.center = center
end)
function HHFishBrain:OnStart()
    self.bt = GLOBAL.BT(self.inst, Wander(self.inst, self.center,
        HH_FISH_WANDER.max_dist,
        { minwalktime = 1.2, randwalktime = 1.0, minwaittime = 0.4, randwaittime = 0.8 },
        nil, nil, nil,
        { wander_dist = HH_FISH_WANDER.wander_dist, ignore_walls = true }))
end

PrefabFiles = { "hh_pond" }

Assets = {
    -- 小尺寸物品图标（参考勋章 pond_l_mud 的 5KB 图集），别用 modicon 大图
    Asset("ATLAS", "images/inventoryimages/hh_pond.xml"),
    Asset("IMAGE", "images/inventoryimages/hh_pond.tex"),
}

----------------------------------------------------------------------
-- 展示 prefab 映射
--   库存鱼   oceanfish_small_8_inv  -> 活体 oceanfish_small_8
--   淡水鱼   pondfish / pondeel      -> 只有库存版，脚本限界 + 自带 flop
--   虾       wobster_* (水/陆)       -> 陆地版 wobster_*_land
----------------------------------------------------------------------
local DISPLAY_PREFABS = {
    pondfish = "pondfish",
    pondeel = "pondeel",
    wobster_sheller = "wobster_sheller_land",
    wobster_sheller_land = "wobster_sheller_land",
    wobster_moonglass = "wobster_moonglass_land",
    wobster_moonglass_land = "wobster_moonglass_land",
}

local function GetDisplayPrefab(prefab)
    if prefab == nil then
        return nil
    end
    if DISPLAY_PREFABS[prefab] ~= nil then
        return DISPLAY_PREFABS[prefab]
    end
    if prefab:find("^oceanfish_") ~= nil then
        -- 回到活体鱼：保留官方 SG/brain 的游动与跃出动画，只去掉剪影层
        return prefab:gsub("_inv$", "")
    end
    return nil
end

local function CanPondStore(item)
    return item ~= nil and item:IsValid() and GetDisplayPrefab(item.prefab) ~= nil
end

-- 官方 itemtestfn 签名是 (container, item, slot)，别把 container 当 item 传进去
local function PondItemTest(container, item, slot)
    return CanPondStore(item)
end

----------------------------------------------------------------------
-- 展示实体
--   池子用 grotto_pool_big 的池底（半径 5.5），展示范围缩小
----------------------------------------------------------------------
local DISPLAY_RANGE = 2.6
local DISPLAY_SCALE = 0.65
HH_FISH_WANDER.max_dist = DISPLAY_RANGE
HH_FISH_WANDER.wander_dist = DISPLAY_RANGE * 0.6
local TAG_LIST = { "FX", "NOCLICK", "INLIMBO", "outofreach", "notarget", "untrappable" }

-- 服务端改 AnimState layer 不一定压得住官方 breach 的 onexit；客户端也持续压制
AddPrefabPostInitAny(function(inst)
        -- modmain 加载时 TheWorld 还不存在，必须运行时判端
        if GLOBAL.TheWorld == nil or GLOBAL.TheWorld.ismastersim then
            return
        end
        if inst.prefab == nil or not inst.prefab:find("^oceanfish_") or inst.prefab:find("_inv$") ~= nil then
            return
        end
        -- 客户端也会本地创建官方 SG/brain，服务端 ClearStateGraph 管不到；
        -- 必须在客户端也清掉，否则它持续把鱼切回水下剪影层
        inst:SetBrain(nil)
        if inst.sg ~= nil then
            inst:ClearStateGraph()
        end
        local function NoSilhouette(fish)
            if not fish:IsValid() then
                return
            end
            local x, _, z = fish.Transform:GetWorldPosition()
            if #GLOBAL.TheSim:FindEntities(x, 0, z, 6, { "hh_pond" }) == 0 then
                return
            end
            fish.Transform:SetTwoFaced()
            fish.AnimState:SetSortOrder(0)
            fish.AnimState:SetLayer(GLOBAL.LAYER_WORLD)
            if fish.Light ~= nil then
                fish.Light:Enable(true)
            end
        end
        inst:DoTaskInTime(0.1, NoSilhouette)
        inst:DoPeriodicTask(0.1, NoSilhouette)
end)

local function MakeDisplay(inst, item)
    local prefab = GetDisplayPrefab(item.prefab)
    if prefab == nil then
        return nil
    end

    local ok, e = pcall(SpawnPrefab, prefab)
    if not ok or e == nil then
        return nil
    end

    -- 展示体不进存档、不休眠（活海鱼休眠 0.1s 后会被官方删掉）
    e.persists = false
    e.entity:SetCanSleep(false)
    e:AddTag("hh_display")
    for _, tag in ipairs(TAG_LIST) do
        e:AddTag(tag)
    end
    e.Transform:SetScale(DISPLAY_SCALE, DISPLAY_SCALE, DISPLAY_SCALE)

    if e.components.perishable ~= nil then
        e.components.perishable:StopPerishing()
    end

    local cx, cy, cz = inst.Transform:GetWorldPosition()
    local is_fish = prefab:find("^oceanfish_") ~= nil

    -- 活体鱼 SpawnPrefab 不会自动放到池子附近，必须显式落位
    local spawn_angle = math.random() * math.pi * 2
    local px = cx + math.cos(spawn_angle) * DISPLAY_RANGE * 0.25
    local pz = cz + math.sin(spawn_angle) * DISPLAY_RANGE * 0.25
    e.Transform:SetPosition(px, 0, pz)

    -- 官方水下 SG 会在 breach 结束把鱼切回剪影层，展示体清 SG；
    -- brain 换成只做 Wander 的小脑子（鱼）/ 直接移除（虾鳗）
    if not is_fish then
        e:SetBrain(nil)
    end
    e:ClearStateGraph() -- SetStateGraph(nil) 会去 LoadStateGraph(nil) 报错
    for _, c in ipairs({
        "combat", "health", "workable", "harvestable", "catchable", "sleeper",
        "timer", "firedetector", "wateryprotection", "oceanfishable",
        "eater", "herdmember", "knownlocations",
    }) do
        if e.components[c] ~= nil then
            e:RemoveComponent(c)
        end
    end
    if e.DynamicShadow ~= nil then
        e.DynamicShadow:Enable(false)
    end
    e.Transform:SetTwoFaced()
    e.AnimState:SetSortOrder(0)
    e.AnimState:SetLayer(GLOBAL.LAYER_WORLD)
    if e.Light ~= nil then
        e.Light:Enable(true)
    end

    if is_fish then
        -- 官方 Wander 用 FindWalkableOffset，海鱼默认 aquatic 只找水域；
        -- 改成陆地寻路 + 慢速，就能在陆地池子里按官方节奏游
        if e.components.locomotor ~= nil then
            e.components.locomotor.pathcaps = {}
            e.components.locomotor.walkspeed = 0.8
            e.components.locomotor.runspeed = 1.2
        end
        local home = Vector3(cx, 0, cz)
        e:SetBrain(function() return HHFishBrain(e, home) end)
        e.AnimState:PlayAnimation("idle_loop", true)
        e:DoPeriodicTask(10 + math.random() * 8, function(ent)
            if ent:IsValid() then
                ent.AnimState:PlayAnimation("breach_pre", false)
                ent.AnimState:PushAnimation("breach", false)
                ent.AnimState:PushAnimation("idle_loop", true)
            end
        end)
    else
        -- 虾/鳗鱼没有合适的官方水中 brain，用平滑目标插值
        local tx, tz = px, pz
        e:DoPeriodicTask(2 + math.random() * 3, function()
            local a = math.random() * math.pi * 2
            local r = DISPLAY_RANGE * (0.25 + 0.65 * math.random())
            tx, tz = cx + math.cos(a) * r, cz + math.sin(a) * r
        end)
        e:DoPeriodicTask(0.1, function(ent)
            if not ent:IsValid() then
                return
            end
            local x, y, z = ent.Transform:GetWorldPosition()
            local dx, dz = tx - x, tz - z
            local dist = math.sqrt(dx * dx + dz * dz)
            if dist > 0.03 then
                local step = math.min(dist, 0.04 + dist * 0.14)
                ent.Transform:SetPosition(x + dx / dist * step, y, z + dz / dist * step)
            end
        end)
    end

    return e
end

----------------------------------------------------------------------
-- 给自建池塘挂容器与展示管理
-- UI 直接复用官方鱼箱 fish_box（5x4 = 20 格），只替换 itemtestfn
----------------------------------------------------------------------
AddPrefabPostInit("hh_pond", function(inst)
    if not GLOBAL.TheWorld.ismastersim then
        return
    end

    local containers = require("containers")
    local ui_data = {}
    for k, v in pairs(containers.params.fish_box) do
        ui_data[k] = v
    end
    ui_data.itemtestfn = PondItemTest

    inst:AddComponent("container")
    inst.components.container:WidgetSetup("fish_box", ui_data)
    -- 和锡鱼罐/大餐桌返鲜模式一样：负倍率让食物逐渐恢复新鲜，不是只停腐烂
    inst:AddComponent("preserver")
    inst.components.preserver:SetPerishRateMultiplier(-2)

    inst._hh_pond_displays = {}
    inst._hh_pond_refresh_task = nil

    local function ClearDisplay(guid)
        local d = inst._hh_pond_displays[guid]
        if d == nil then
            return
        end
        if d.ent ~= nil and d.ent:IsValid() then
            d.ent:Remove()
        end
        inst._hh_pond_displays[guid] = nil
    end

    local function Refresh()
        inst._hh_pond_refresh_task = nil
        if not inst:IsValid() then
            return
        end
        local container = inst.components.container
        if container == nil then
            return
        end

        local keep = {}
        for slot, item in pairs(container.slots) do
            if item ~= nil and item:IsValid() then
                keep[item.GUID] = true
                if inst._hh_pond_displays[item.GUID] == nil then
                    local ent = MakeDisplay(inst, item)
                    if ent ~= nil then
                        inst._hh_pond_displays[item.GUID] = { ent = ent, slot = slot }
                    end
                end
            end
        end
        for guid in pairs(inst._hh_pond_displays) do
            if not keep[guid] then
                ClearDisplay(guid)
            end
        end
    end

    local function QueueRefresh()
        if inst._hh_pond_refresh_task == nil then
            inst._hh_pond_refresh_task = inst:DoTaskInTime(0, Refresh)
        end
    end

    inst:ListenForEvent("itemget", QueueRefresh)
    inst:ListenForEvent("itemlose", QueueRefresh)
    inst:ListenForEvent("onremove", function()
        if inst._hh_pond_refresh_task ~= nil then
            inst._hh_pond_refresh_task:Cancel()
            inst._hh_pond_refresh_task = nil
        end
        for guid in pairs(inst._hh_pond_displays) do
            ClearDisplay(guid)
        end
    end)

    local old_OnLoad = inst.OnLoad
    inst.OnLoad = function(inst, data)
        if old_OnLoad ~= nil then
            old_OnLoad(inst, data)
        end
        QueueRefresh()
    end
end)

----------------------------------------------------------------------
-- 名字：鱼塘（不再显示玻璃绿洲 / MISSING NAME）
----------------------------------------------------------------------
do
    local lang = GLOBAL.LanguageTranslator and GLOBAL.LanguageTranslator.defaultlang or "en"
    local is_zh = lang == "zh" or lang == "zhr" or lang == "zht"
    GLOBAL.STRINGS.NAMES.HH_POND = is_zh and "鱼塘" or "Fish Pond"
    GLOBAL.STRINGS.RECIPE_DESC.HH_POND = is_zh and "圈养鱼虾鳗的池塘" or "A pond for fish and shrimp"
end

----------------------------------------------------------------------
-- 建造入口（placer 在 scripts/prefabs/hh_pond.lua 里注册）
-- 放置判定照抄勋章 pond_l_mud：陆地地皮 + 半径内无可摆放物
----------------------------------------------------------------------
local function CanPlacePond(pt)
    local x, _, z = pt:Get()
    local map = GLOBAL.TheWorld.Map
    local tile = map:GetTileAtPoint(x, 0, z)
    if tile == GLOBAL.WORLD_TILES.MONKEY_DOCK or not GLOBAL.TileGroupManager:IsLandTile(tile) then
        return false
    end
    -- 只挡建筑和已有鱼塘，别把草、树、石头等普通物体也算进去导致完全放不下
    for _, v in ipairs(GLOBAL.TheSim:FindEntities(x, 0, z, 5.5, { "structure", "hh_pond" },
            { "FX", "NOCLICK", "INLIMBO", "player" })) do
        if v.entity:IsVisible() and v.components.placer == nil and v.entity:GetParent() == nil then
            local r = v._dd_rad ~= nil and v._dd_rad.placer or 0
            local vx, _, vz = v.Transform:GetWorldPosition()
            if (x - vx) ^ 2 + (z - vz) ^ 2 <= (4.6 + r) ^ 2 then
                return false
            end
        end
    end
    return true
end

AddRecipe2(
    "hh_pond",
    {
        GLOBAL.Ingredient("log", 4),
        GLOBAL.Ingredient("cutgrass", 4),
        GLOBAL.Ingredient("rocks", 3),
    },
    GLOBAL.TECH.SCIENCE_ONE,
    {
        atlas = "images/inventoryimages/hh_pond.xml",
        image = "hh_pond.tex",
        placer = "hh_pond_placer",
        numtogive = 1,
    },
    { "STRUCTURES", "CONTAINERS" }
)

-- 调试 / 无头测试用入口
GLOBAL.HH_POND = {
    GetDisplayPrefab = GetDisplayPrefab,
    CanStore = CanPondStore,
    GetDisplays = function(inst)
        return inst ~= nil and inst._hh_pond_displays or nil
    end,
}
