GLOBAL.setmetatable(env, { __index = function(t, k) return GLOBAL.rawget(GLOBAL, k) end })

local SpawnPrefab = GLOBAL.SpawnPrefab

PrefabFiles = { "hh_pond" }

Assets = {
    -- 小尺寸物品图标
    Asset("ATLAS", "images/inventoryimages/hh_pond.xml"),
    Asset("IMAGE", "images/inventoryimages/hh_pond.tex"),
    -- 鱼视觉资源（mod 生成，见 tools/animation/hh_fish_assets_gen.py）：
    --   hh_fish_swim     = 官方计重器 fish_idle 帧居中后的鱼游动 bank（中鱼/淡水鱼用）
    --   scale_o_matic/fish/eel/官方小鱼 build = 鱼帧符号来源
    Asset("ANIM", "anim/scale_o_matic.zip"),
    Asset("ANIM", "anim/fish.zip"),
    Asset("ANIM", "anim/eel.zip"),
    Asset("ANIM", "anim/hh_fish_swim.zip"),
    Asset("ANIM", "anim/oceanfish_small_1.zip"),
    Asset("ANIM", "anim/oceanfish_small_9.zip"),
}

----------------------------------------------------------------------
-- 展示 prefab 映射：直接生成【官方原版 prefab】（不改尺寸、不改动画/声效）
--   海鱼      oceanfish_small_8_inv -> 官方活体 oceanfish_small_8（官方 SG/brain/音效）
--   淡水鱼    pondfish / pondeel    -> 只有库存版（官方无活体），用官方计重器鱼帧展示
--   龙虾      wobster_*            -> 官方陆地版 wobster_*_land（官方 SG/brain/音效）
--   其余小动物 -> 官方 prefab 本体
----------------------------------------------------------------------
local DISPLAY_PREFABS = {
    pondfish = "pondfish",
    pondeel = "pondeel",
    wobster_sheller = "wobster_sheller_land",
    wobster_sheller_land = "wobster_sheller_land",
    wobster_moonglass = "wobster_moonglass_land",
    wobster_moonglass_land = "wobster_moonglass_land",
    lightcrab = "lightcrab",   -- 发光蟹（寄居蟹）：官方 SG 含 walk/idle 音效与 Light
    fireflies = "fireflies",   -- 萤火虫：无 SG，官方 swarm_loop + Light
    lightflier = "lightflier", -- 发光飞虫：官方 SG + 持续嗡鸣
    butterfly = "butterfly",
    moonbutterfly = "moonbutterfly",
    bee = "bee",
    killerbee = "killerbee",
    carrat = "carrat",
    spider = "spider",
    spider_warrior = "spider_warrior",
    spider_hider = "spider_hider",
    spider_spitter = "spider_spitter",
    spider_dropper = "spider_dropper",
    spider_moon = "spider_moon",
    spider_healer = "spider_healer",
    spider_water = "spider_water",
    crow = "crow",
    robin = "robin",
    robin_winter = "robin_winter",
    canary = "canary",
    bird_mutant = "bird_mutant",
    bird_mutant_spitter = "bird_mutant_spitter",
}

local function GetDisplayPrefab(prefab)
    if prefab == nil then
        return nil
    end
    if DISPLAY_PREFABS[prefab] ~= nil then
        return DISPLAY_PREFABS[prefab]
    end
    if prefab:find("^oceanfish_") ~= nil then
        -- 展示用官方活体鱼；物品是 _inv 库存版，去掉后缀
        return (prefab:gsub("_inv$", ""))
    end
    return nil
end

local function CanPondStore(item)
    return item ~= nil and item:IsValid() and GetDisplayPrefab(item.prefab) ~= nil
end

-- 官方 itemtestfn 签名是 (container, item, slot)
local function PondItemTest(container, item, slot)
    return CanPondStore(item)
end

----------------------------------------------------------------------
-- 鱼 / 小动物展示参数
--   活动范围：地面/水中 DISPLAY_RANGE，飞行 AIR_RANGE（飞行稍大）
--   尺寸：不调用 SetScale —— 全部保持官方原始大小
--   不交互：FX 标签即被 playercontroller 的目标筛选排除（拾取/攻击/捕虫网/陷阱都搜不到）
----------------------------------------------------------------------
-- 池塘整体放大（取原版与 2 倍的中间值 1.5 倍）：活动/生成/游动距离随池塘一起放大
local POND_SCALE = 1.5
-- 活动范围加大到贴近池水边缘（鱼 5.25 / 飞行 5.85），水里更舒展不挤在池心
local DISPLAY_RANGE = 3.5 * POND_SCALE
local AIR_RANGE = 3.9 * POND_SCALE
local FX_TAGS = { "FX", "NOCLICK", "NOBLOCK", "notarget", "untrappable" }

-- 层序（照搬勋章澄澈泥泉）：池底 sort1 / 彩色鱼 sort2 / 人物波纹 sort4
local FISH_LAYER = GLOBAL.LAYER_BACKGROUND
local FISH_SORT = 2

-- 水下蒙版：给彩色鱼贴图叠一层更明显的蓝调 + 半透明（SetMultColour 直接乘到鱼贴图像素：
-- 颜色偏冷、alpha<1 让池底透出来）；小鱼本体 / 中鱼彩色 fx / 淡水鱼 fx 统一用
local FISH_WATER_TINT = { 0.52, 0.76, 1.0, 0.76 }
local function ApplyFishWaterTint(animstate)
    animstate:SetMultColour(FISH_WATER_TINT[1], FISH_WATER_TINT[2], FISH_WATER_TINT[3], FISH_WATER_TINT[4])
end

-- 淡水鱼只有库存 prefab（官方无活体）：用官方 fish/eel build 在计重器帧上展示彩色鱼
local FISHFX_BUILD = {
    pondfish = "fish",
    pondeel = "eel",
}

-- 官方鸟（SGbird 自循环 idle/peck/hop/caw）：只拦 flyaway，保持官方行为与叫声
local BIRD_PREFABS = {
    crow = true,
    robin = true,
    robin_winter = true,
    canary = true,
}

-- 飞行生物（活动范围稍大）
local FLYING_PREFABS = {
    butterfly = true,
    moonbutterfly = true,
    bee = true,
    killerbee = true,
    lightflier = true,
}

local function GetDisplayKind(prefab)
    if FISHFX_BUILD[prefab] ~= nil then
        return "fishfx"
    end
    if prefab:find("^oceanfish_") ~= nil then
        return "oceanfish"
    end
    if prefab == "fireflies" then
        return "fireflies"
    end
    if BIRD_PREFABS[prefab] then
        return "bird"
    end
    return "wanderer"
end

local function GetDisplayRange(prefab)
    if FLYING_PREFABS[prefab] then
        return AIR_RANGE
    end
    return DISPLAY_RANGE
end

-- 计重器底座符号（scale_o_matic build.bin 全集，HideSymbol 藏掉，只留鱼）
local SCALE_BASE_SYMS = {
    "scale_o_matic", "bowl", "cave_water", "machine_parts",
    "spin_black", "spin_white",
    "number0_black", "number0_white", "number1_black", "number1_white",
    "number2_black", "number2_white", "number3_black", "number3_white",
    "number4_black", "number4_white", "number5_black", "number5_white",
    "number6_black", "number6_white", "number7_black", "number7_white",
    "number8_black", "number8_white", "number9_black", "number9_white",
}

-- 官方小鱼水下剪影符号槽位 → 同 build 的彩色符号名（anim.bin 实证：idle/walk/run 引用 *_water 槽）
local SMALL_FISH_SLOTS = {
    { slot = "smol_head_water", color = "smol_head", fallback = "oceanfish_small_1" },
    { slot = "smol_bod_water", color = "smol_bod", fallback = "oceanfish_small_1" },
    { slot = "smol_fin_water", color = "smol_fin", fallback = "oceanfish_small_9" },
    { slot = "smol_fin_back_water", color = "smol_fin_back", fallback = "oceanfish_small_1" },
    { slot = "smol_tail_water", color = "smol_tail", fallback = "oceanfish_small_1" },
}
-- 各 small build 自带的彩色符号（缺件用 fallback build 借符号；small_6 缺 fin、small_7 缺 fin_back、small_8 只有 head/bod）
local SMALL_FISH_COLOR_SYMS = {
    oceanfish_small_1 = { smol_head = true, smol_bod = true, smol_fin = true, smol_fin_back = true, smol_tail = true },
    oceanfish_small_2 = { smol_head = true, smol_bod = true, smol_fin = true, smol_fin_back = true, smol_tail = true },
    oceanfish_small_3 = { smol_head = true, smol_bod = true, smol_fin = true, smol_fin_back = true, smol_tail = true },
    oceanfish_small_4 = { smol_head = true, smol_bod = true, smol_fin = true, smol_fin_back = true, smol_tail = true },
    oceanfish_small_5 = { smol_head = true, smol_bod = true, smol_fin = true, smol_fin_back = true, smol_tail = true },
    oceanfish_small_6 = { smol_head = true, smol_bod = true, smol_fin_back = true, smol_tail = true },
    oceanfish_small_7 = { smol_head = true, smol_bod = true, smol_fin = true, smol_tail = true },
    oceanfish_small_8 = { smol_head = true, smol_bod = true },
    oceanfish_small_9 = { smol_head = true, smol_bod = true, smol_fin = true, smol_fin_back = true, smol_tail = true },
}
local function ApplySmallFishColor(e, build)
    local has = SMALL_FISH_COLOR_SYMS[build]
    for _, pair in ipairs(SMALL_FISH_SLOTS) do
        if has ~= nil and has[pair.color] then
            e.AnimState:OverrideSymbol(pair.slot, build, pair.color)
        else
            e.AnimState:OverrideSymbol(pair.slot, pair.fallback, pair.color)
        end
    end
end

-- 官方 medium 鱼 build 符号全集（水下 idle/walk/run 只引用其中的蓝色剪影帧；
-- 官方的彩色帧是离水/跃出姿态，直接换帧会错位，因此中鱼改为隐藏本体渲染 +
-- 用官方计重器 fish_idle 的彩色组装帧（hh_fish_swim + AddOverrideBuild 真实 build）跟随展示）
local MEDIUM_FISH_SYMS = { "shoal_head", "shoal_body", "shoal_fin" }

-- 官方 prefab 自带的延迟任务字段（不需要的：落地扑腾/找编队/回家/燃气/比赛统计/萤火虫淡入淡出等）
local CANCEL_TASK_FIELDS = {
    "flop_task", "_find_target_task", "_hometask", "_gasuptask", "_gasdowntask",
    "_spread_stats_task", "_planted_ruffle_task", "_fadetask", "_disableworktask",
    "remove_task",
}

-- 展示体不需要的官方组件（交互/刷物品/光环/变种替换/领地/热源等副作用）
local REMOVE_COMPONENTS = {
    "trader", "periodicspawner", "sanityaura", "halloweenmoonmutable",
    "occupier", "propagator", "acidinfusible",
    "homeseeker", "formationfollower", "formationleader",
}

local function AddDisplayTask(e, task)
    e._hh_tasks = e._hh_tasks or {}
    table.insert(e._hh_tasks, task)
    return task
end

local function CancelDisplayTasks(e)
    if e ~= nil and e._hh_tasks ~= nil then
        for _, t in ipairs(e._hh_tasks) do
            if t ~= nil and t.Cancel ~= nil then
                t:Cancel()
            end
        end
        e._hh_tasks = nil
    end
end

-- 黄金角分散：每条展示体按槽位落在池塘不同方位的扇区，出生点和巡游锚点都分散开，
-- 避免全部挤在池心；每个扇区只在自己的局部范围巡游。
local GOLDEN_ANGLE = math.pi * (3 - math.sqrt(5))
local function GetSectorAnchor(cx, cz, range, slot)
    local s = slot or 1
    local a = s * GOLDEN_ANGLE + 0.55
    local r = range * (0.42 + 0.32 * (((s * 0.61803398875) % 1)))
    return cx + math.cos(a) * r, cz + math.sin(a) * r
end
local function PickSpawnPos(cx, cz, range, slot)
    local ax, az = GetSectorAnchor(cx, cz, range, slot)
    local jitter = range * 0.05
    local x = ax + (math.random() * 2 - 1) * jitter
    local z = az + (math.random() * 2 - 1) * jitter
    local dx, dz = x - cx, z - cz
    local d = math.sqrt(dx * dx + dz * dz)
    local maxr = range * 0.86
    if d > maxr and d > 0 then
        x, z = cx + dx / d * maxr, cz + dz / d * maxr
    end
    return x, z, ax, az
end

----------------------------------------------------------------------
-- 官方 Wander 限界小脑：只用官方 locomotor 在池心周围走动/飞行/游动，
-- 触发官方 SG 的 walk/idle/run 状态 → 官方动画 + 官方动作音效全部照常播放。
----------------------------------------------------------------------
local POND_BRAIN_CLASS = nil
local function GetPondBrainClass()
    if POND_BRAIN_CLASS ~= nil then
        return POND_BRAIN_CLASS
    end
    GLOBAL.require("brain")
    GLOBAL.require("behaviours/wander")
    local BrainClass = GLOBAL.Brain
    local Wander = GLOBAL.Wander
    local PriorityNode = GLOBAL.PriorityNode
    local BT = GLOBAL.BT
    POND_BRAIN_CLASS = GLOBAL.Class(BrainClass, function(self, inst)
        BrainClass._ctor(self, inst)
    end)
    function POND_BRAIN_CLASS:OnStart()
        local inst = self.inst
        local root = PriorityNode({
            Wander(inst,
                function() return inst._hh_home end,
                function() return inst._hh_range or DISPLAY_RANGE end,
                { minwalktime = 1.2, randwalktime = 1.8, minwaittime = 0.3, randwaittime = 1.2 },
                nil, nil, nil,
                { wander_dist = function() return inst._hh_wander_dist or 1.0 end, should_run = false }
            ),
        }, 0.25)
        self.bt = BT(inst, root)
    end
    return POND_BRAIN_CLASS
end

-- 边界守卫：碰到池边不瞬移，改用官方 locomotor:GoToPoint 走回自己的扇区锚点
-- （官方 SG 收 locomote 事件自动播 walk/run 动画和脚步声，自然往回走）
local function SetupBoundaryGuard(e, cx, cz, range)
    local edge = range * 1.02
    AddDisplayTask(e, e:DoPeriodicTask(0.35, function(ent)
        if not ent:IsValid() then
            return
        end
        local x, _, z = ent.Transform:GetWorldPosition()
        local dx, dz = x - cx, z - cz
        local d2 = dx * dx + dz * dz
        local now = GLOBAL.GetTime()
        if d2 > edge * edge then
            if ent._hh_return_at ~= nil and now < ent._hh_return_at then
                return
            end
            local tx, tz = cx, cz
            if ent._hh_home ~= nil then
                tx, tz = ent._hh_home.x, ent._hh_home.z
            end
            -- 回家目标若还贴边，收回到池内 0.72R 处，保证往池内走
            local hdx, hdz = tx - cx, tz - cz
            local hd = math.sqrt(hdx * hdx + hdz * hdz)
            local max_home = range * 0.72
            if hd > max_home and hd > 0 then
                tx, tz = cx + hdx / hd * max_home, cz + hdz / hd * max_home
            end
            local loco = ent.components.locomotor
            if loco ~= nil and loco.GoToPoint ~= nil then
                loco:GoToPoint(GLOBAL.Vector3(tx, 0, tz), nil, false)
                ent._hh_return_at = now + 1.4
            elseif d2 > 0 then
                -- 无 locomotor 理论不会走到这：保底回池内
                local d = math.sqrt(d2)
                ent.Transform:SetPosition(cx + dx / d * range * 0.6, 0, cz + dz / d * range * 0.6)
            end
        else
            ent._hh_return_at = nil
        end
    end))
end

local function SetupConfinedBrain(e, cx, cz, range, home_x, home_z)
    -- 官方海鱼/飞虫默认 pathcaps 只允许海洋寻路；展示在陆地池子上改成陆地寻路
    if e.components.locomotor ~= nil then
        e.components.locomotor.pathcaps = nil
    end
    e._hh_home = GLOBAL.Vector3(home_x or cx, 0, home_z or cz)
    e._hh_range = range * 0.32
    e._hh_wander_dist = range * 0.24
    e:SetBrain(GetPondBrainClass())
    SetupBoundaryGuard(e, cx, cz, range)
end

----------------------------------------------------------------------
-- 淡水鱼/鳗彩色视觉层：官方计重器 fish_idle 帧（居中版 bank hh_fish_swim）
-- + AddOverrideBuild(真实鱼 build)——鱼身画在实体原点（不再偏离到池塘外）
----------------------------------------------------------------------
local function SetupFishFx(fx, fish_build)
    fx.AnimState:SetBank("hh_fish_swim")
    fx.AnimState:SetBuild("scale_o_matic")
    fx.AnimState:AddOverrideBuild(fish_build)
    for _, sym in ipairs(SCALE_BASE_SYMS) do
        fx.AnimState:HideSymbol(sym)
    end
    fx.AnimState:PlayAnimation("fish_idle", true)
    fx.AnimState:SetLayer(FISH_LAYER)
    fx.AnimState:SetSortOrder(FISH_SORT)
    fx.AnimState:SetLightOverride(1)
    ApplyFishWaterTint(fx.AnimState)
    fx.Transform:SetTwoFaced()
    fx._hh_fish_build = fish_build
end

-- 淡水鱼/鳗（官方只有库存版）：彩色 fish_idle + 脚本缓慢游动（围绕自己的扇区锚点）
local function SetupFishDrift(fx, cx, cz, range, home_x, home_z)
    home_x = home_x or cx
    home_z = home_z or cz
    local function pick()
        local a = math.random() * math.pi * 2
        local r = range * (0.06 + 0.24 * math.random())
        local x, z = home_x + math.cos(a) * r, home_z + math.sin(a) * r
        local dx, dz = x - cx, z - cz
        local d = math.sqrt(dx * dx + dz * dz)
        local maxr = range * 0.86
        if d > maxr and d > 0 then
            x, z = cx + dx / d * maxr, cz + dz / d * maxr
        end
        return x, z
    end
    local tx, tz = pick()
    local heading = 0
    fx.Transform:SetRotation(0)
    AddDisplayTask(fx, fx:DoPeriodicTask(3 + math.random() * 3, function(ent)
        tx, tz = pick()
    end))
    AddDisplayTask(fx, fx:DoPeriodicTask(0.1, function(ent)
        if not ent:IsValid() then
            return
        end
        local x, _, z = ent.Transform:GetWorldPosition()
        local dx, dz = tx - x, tz - z
        local dist = math.sqrt(dx * dx + dz * dz)
        if dist < 0.15 then
            tx, tz = pick()
            dx, dz = tx - x, tz - z
            dist = math.sqrt(dx * dx + dz * dz)
        end
        local ox, oz = x - cx, z - cz
        local orad = math.sqrt(ox * ox + oz * oz)
        if orad > range then
            tx, tz = cx + ox / orad * range * 0.6, cz + oz / orad * range * 0.6
            dx, dz = tx - x, tz - z
            dist = math.sqrt(dx * dx + dz * dz)
        end
        if dist > 0.05 then
            if math.abs(dx) > dist * 0.2 then
                local want = dx > 0 and 0 or 180
                if want ~= heading then
                    heading = want
                    ent.Transform:SetRotation(heading)
                end
            end
            local step = math.min(dist, 0.06 + dist * 0.06)
            ent.Transform:SetPosition(x + dx / dist * step, 0, z + dz / dist * step)
        end
        ent.AnimState:SetLayer(FISH_LAYER)
        ent.AnimState:SetSortOrder(FISH_SORT)
    end))
end

----------------------------------------------------------------------
-- 官方活鱼展示：
--   官方 prefab 本体（官方 SG/brain 经限界小脑驱动：idle_loop/walk/run/breach + 水花）
--   小鱼：OverrideSymbol 把 *_water 剪影槽换成同 build 彩色符号（缺件从官方 build 借）
--   中鱼：水下帧官方只有蓝色剪影（彩色帧是离水姿态，直接换帧会错位）→
--         本体渲染隐藏，由官方计重器 fish_idle 的彩色组装帧（hh_fish_swim +
--         AddOverrideBuild(真实鱼 build)）跟随本体位置/朝向展示
--   层序：LAYER_BACKGROUND + sort2（池底之上、人物之下），只显示一个彩色鱼身
----------------------------------------------------------------------
local function SetupOceanFish(e, prefab, cx, cz, range, home_x, home_z)
    -- 官方活鱼睡觉（OnEntitySleep）会被官方删掉；展示体不休眠并覆盖回调
    e.OnEntityWake = function() end
    e.OnEntitySleep = function() end
    -- 先换掉官方大脑（它已在 prefab 里启动），再移除大脑/展示不用的组件
    e._hh_home = GLOBAL.Vector3(home_x or cx, 0, home_z or cz)
    e._hh_range = range * 0.32
    e._hh_wander_dist = range * 0.24
    e:SetBrain(GetPondBrainClass())
    for _, c in ipairs({
        "oceanfishable", "herdmember", "weighable", "eater", "knownlocations",
        "timer", "firedetector", "wateryprotection",
    }) do
        if e.components[c] ~= nil then
            e:RemoveComponent(c)
        end
    end
    if e.components.locomotor ~= nil then
        e.components.locomotor.pathcaps = nil
    end

    local build = e.AnimState:GetBuild()
    e._hh_orig_build = build
    if build:find("^oceanfish_medium") ~= nil then
        -- 中鱼：官方水下帧只有蓝色剪影；本体只保留 SG/brain/移动/声效，渲染隐藏，
        -- 由官方计重器 fish_idle 的彩色组装帧（真实 build 经 AddOverrideBuild）跟随展示
        e._hh_fish_color = "medium_fx"
        e._hh_fish_build = build
        for _, sym in ipairs(MEDIUM_FISH_SYMS) do
            e.AnimState:HideSymbol(sym)
        end
        local ok, fx = pcall(SpawnPrefab, "hh_pond_fishfx")
        if ok and fx ~= nil then
            fx.persists = false
            fx.entity:SetCanSleep(false)
            SetupFishFx(fx, build)
            local x, _, z = e.Transform:GetWorldPosition()
            fx.Transform:SetPosition(x, 0, z)
            fx.Transform:SetRotation(e.Transform:GetRotation())
            e._hh_color_fx = fx
            -- 彩色鱼身跟随官方本体位置/朝向
            AddDisplayTask(e, e:DoPeriodicTask(0.05, function(ent)
                if not ent:IsValid() then
                    return
                end
                local fx2 = ent._hh_color_fx
                if fx2 == nil or not fx2:IsValid() then
                    return
                end
                local fx_x, _, fx_z = ent.Transform:GetWorldPosition()
                fx2.Transform:SetPosition(fx_x, 0, fx_z)
                fx2.Transform:SetRotation(ent.Transform:GetRotation())
                fx2.AnimState:SetLayer(FISH_LAYER)
                fx2.AnimState:SetSortOrder(FISH_SORT)
            end))
        end
    else
        e._hh_fish_color = "small_override"
        e._hh_fish_build = build
        ApplySmallFishColor(e, build)
    end
    e.AnimState:SetLightOverride(1)
    ApplyFishWaterTint(e.AnimState)
    if e.Light ~= nil then
        e.Light:Enable(true)
    end

    -- 视觉固化：平时保持彩色鱼在池塘层；官方 breach 跃出时按官方自己抬层（jumping 不抢）
    AddDisplayTask(e, e:DoPeriodicTask(0.2, function(ent)
        if not ent:IsValid() then
            return
        end
        if ent.sg ~= nil and ent.sg:HasStateTag("jumping") then
            return
        end
        ent.AnimState:SetLightOverride(1)
        ApplyFishWaterTint(ent.AnimState)
        if ent.Light ~= nil then
            ent.Light:Enable(true)
        end
        if ent._hh_fish_color == "small_override" then
            ent.AnimState:SetLayer(FISH_LAYER)
            ent.AnimState:SetSortOrder(FISH_SORT)
            ApplySmallFishColor(ent, ent._hh_orig_build)
        elseif ent._hh_fish_color == "medium_fx" then
            -- 本体渲染保持隐藏（改由彩色 fx 展示）
            for _, sym in ipairs(MEDIUM_FISH_SYMS) do
                ent.AnimState:HideSymbol(sym)
            end
        end
    end))

    SetupBoundaryGuard(e, cx, cz, range)
end

----------------------------------------------------------------------
-- 官方鸟（crow/robin/robin_winter/canary）：
--   SGbird 自带 idle/peck/hop/caw 随机循环（动画+叫声全是官方的），
--   只把会飞走的 flyaway 重定向成 hop，并加边界转向/拉回。
----------------------------------------------------------------------
local function SetupBird(e, cx, cz, range)
    e:SetBrain(nil)
    if e.sg ~= nil and e.sg.GoToState ~= nil then
        local old_goto = e.sg.GoToState
        e.sg.GoToState = function(self, name, ...)
            if name == "flyaway" then
                name = "hop"
            end
            return old_goto(self, name, ...)
        end
    end
    AddDisplayTask(e, e:DoPeriodicTask(0.35, function(ent)
        if not ent:IsValid() then
            return
        end
        -- 官方 glide 状态 onexit 会摘掉 NOCLICK/NOBLOCK，展示体补回来
        if not ent:HasTag("NOCLICK") then
            ent:AddTag("NOCLICK")
        end
        if not ent:HasTag("NOBLOCK") then
            ent:AddTag("NOBLOCK")
        end
        local x, _, z = ent.Transform:GetWorldPosition()
        local dx, dz = x - cx, z - cz
        local d2 = dx * dx + dz * dz
        if d2 > (range * 0.72) ^ 2 then
            ent.Transform:SetRotation(math.atan2(-(cz - z), (cx - x)) * GLOBAL.RADIANS)
        end
        local lim = range * 1.15
        if d2 > lim * lim then
            local d = math.sqrt(d2)
            local nx, nz = cx + dx / d * range * 0.75, cz + dz / d * range * 0.75
            if ent.Physics ~= nil then
                ent.Physics:Teleport(nx, 0, nz)
            else
                ent.Transform:SetPosition(nx, 0, nz)
            end
            ent.Transform:SetRotation(math.atan2(-(cz - nz), (cx - nx)) * GLOBAL.RADIANS)
        end
    end))
    local bs = GLOBAL.TheWorld ~= nil and GLOBAL.TheWorld.components ~= nil
        and GLOBAL.TheWorld.components.birdspawner or nil
    if bs ~= nil and bs.StopTracking ~= nil then
        pcall(bs.StopTracking, bs, e)
    end
end

-- 发光飞虫：官方持续嗡鸣声（prefab OnEntity_Init 同款），停掉找玩家编队任务
local function SetupLightFlier(e)
    e.OnEntityWake = function() end
    e.OnEntitySleep = function() end
    if e._find_target_task ~= nil then
        e._find_target_task:Cancel()
        e._find_target_task = nil
    end
    if e.SoundEmitter ~= nil then
        e.buzzing = true
        e.SoundEmitter:PlaySound("grotto/creatures/light_bug/fly_LP", "loop")
    end
end

-- 萤火虫：无 SG/brain/locomotor，官方设计是夜里原地 swarm_loop + Light；
-- 展示在池里固定亮起（不因玩家靠近/白天淡出），保留官方 swarm_loop 动画与 Light
local function SetupFireflies(e)
    e:RemoveAllEventCallbacks()
    -- ⚠️ 不能 RemoveComponent("playerprox")：官方 fireflies.lua 的 updatelight
    -- （DoTaskInTime 残留 / playerprox 回调）还会访问 inst.components.playerprox，
    -- 移除后曾崩 fireflies.lua:126 attempt to index field 'playerprox' (nil)。
    -- 保留组件但停掉定时与回调，只留 IsPlayerClose 方法可安全调用。
    local prox = e.components.playerprox
    if prox ~= nil then
        prox:SetOnPlayerNear(nil)
        prox:SetOnPlayerFar(nil)
        if prox.Stop ~= nil then
            prox:Stop()
        end
    end
    for _, taskname in ipairs({ "_fadetask", "_disableworktask" }) do
        if e[taskname] ~= nil then
            e[taskname]:Cancel()
            e[taskname] = nil
        end
    end
    e.Light:EnableClientModulation(false)
    e.Light:SetIntensity(0.5)
    e.Light:Enable(true)
    e.AnimState:PlayAnimation("swarm_loop", true)

    -- 官方 updatelight 残留仍可能触发 fadein/fadeout（改亮度/动画/workable/NOCLICK），
    -- 周期压回常亮 + swarm_loop，避免偶发变暗/变熄或重新可交互。
    AddDisplayTask(e, e:DoPeriodicTask(0.25, function(ent)
        if not ent:IsValid() then
            return
        end
        for _, taskname in ipairs({ "_fadetask", "_disableworktask" }) do
            if ent[taskname] ~= nil then
                ent[taskname]:Cancel()
                ent[taskname] = nil
            end
        end
        if ent.Light ~= nil then
            ent.Light:EnableClientModulation(false)
            ent.Light:SetIntensity(0.5)
            ent.Light:Enable(true)
        end
        if ent.AnimState ~= nil and not ent.AnimState:IsCurrentAnimation("swarm_loop") then
            ent.AnimState:PlayAnimation("swarm_loop", true)
        end
        if ent.components.workable ~= nil then
            ent.components.workable:SetWorkable(false)
        end
        if not ent:HasTag("NOCLICK") then
            ent:AddTag("NOCLICK")
        end
    end))
end

----------------------------------------------------------------------
-- 通用保护：不可拾取/不可攻击/不腐烂/不睡觉/不死/无副作用组件
----------------------------------------------------------------------
local function ApplyProtection(e)
    for _, taskname in ipairs(CANCEL_TASK_FIELDS) do
        if e[taskname] ~= nil and e[taskname].Cancel ~= nil then
            e[taskname]:Cancel()
            e[taskname] = nil
        end
    end
    if e.components.health ~= nil then
        e.components.health:SetInvincible(true)
    end
    if e.components.perishable ~= nil then
        e.components.perishable:StopPerishing()
    end
    if e.components.inventoryitem ~= nil then
        e.components.inventoryitem.canbepickedup = false
        e.components.inventoryitem.canbepickedupalive = false
    end
    if e.components.workable ~= nil then
        e.components.workable:SetWorkable(false)
    end
    if e.components.sleeper ~= nil then
        e.components.sleeper:SetSleepTest(function() return false end)
        e.components.sleeper:SetWakeTest(function() return true end)
    end
    if e.components.combat ~= nil then
        e.components.combat:SetDefaultDamage(0)
    end
    for _, c in ipairs(REMOVE_COMPONENTS) do
        if e.components[c] ~= nil then
            e:RemoveComponent(c)
        end
    end
end

local function MakeDisplay(inst, item)
    local prefab = GetDisplayPrefab(item.prefab)
    if prefab == nil then
        return nil
    end
    local kind = GetDisplayKind(prefab)
    local cx, _, cz = inst.Transform:GetWorldPosition()
    local range = GetDisplayRange(prefab)
    inst._hh_display_slot = (inst._hh_display_slot or 0) + 1
    local slot = inst._hh_display_slot
    local px, pz, ax, az = PickSpawnPos(cx, cz, range, slot)

    -- 淡水鱼/鳗：官方只有库存版，用彩色计重器鱼帧展示
    if kind == "fishfx" then
        local ok, fx = pcall(SpawnPrefab, "hh_pond_fishfx")
        if not ok or fx == nil then
            return nil
        end
        fx.persists = false
        fx.entity:SetCanSleep(false)
        SetupFishFx(fx, FISHFX_BUILD[prefab])
        fx.Transform:SetPosition(px, 0, pz)
        SetupFishDrift(fx, cx, cz, range, ax, az)
        return fx
    end

    local ok, e = pcall(SpawnPrefab, prefab)
    if not ok or e == nil then
        return nil
    end
    e.entity:SetCanSleep(false)
    for _, tag in ipairs(FX_TAGS) do
        e:AddTag(tag)
    end
    ApplyProtection(e)
    e.Transform:SetPosition(px, 0, pz)
    if prefab == "butterfly" then
        local bs = GLOBAL.TheWorld ~= nil and GLOBAL.TheWorld.components ~= nil
            and GLOBAL.TheWorld.components.butterflyspawner or nil
        if bs ~= nil and bs.StopTracking ~= nil then
            pcall(bs.StopTracking, bs, e)
        end
    end

    if kind == "oceanfish" then
        SetupOceanFish(e, prefab, cx, cz, range, ax, az)
    elseif kind == "fireflies" then
        SetupFireflies(e)
    elseif kind == "bird" then
        SetupBird(e, cx, cz, range)
    else
        if prefab == "lightflier" then
            SetupLightFlier(e)
        end
        SetupConfinedBrain(e, cx, cz, range, ax, az)
    end
    -- 世界管理器（birdspawner/butterflyspawner）的 StopTracking 会恢复旧 persists，最后再压 false
    e.persists = false
    -- 官方 SG 个别状态（如陆地龙虾落地 stunned）会临时打开 canbepickedup，展示体持续锁死
    if e.components.inventoryitem ~= nil then
        AddDisplayTask(e, e:DoPeriodicTask(0.1, function(ent)
            if ent:IsValid() and ent.components.inventoryitem ~= nil then
                local inv = ent.components.inventoryitem
                if inv.canbepickedup or inv.canbepickedupalive then
                    inv.canbepickedup = false
                    inv.canbepickedupalive = false
                end
            end
        end))
    end
    return e
end

----------------------------------------------------------------------
-- 给自建池塘挂容器与展示管理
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
        local ent = d.ent
        if ent ~= nil then
            CancelDisplayTasks(ent)
            local fx = ent._hh_color_fx
            if fx ~= nil then
                CancelDisplayTasks(fx)
                if fx:IsValid() then
                    fx:Remove()
                end
                ent._hh_color_fx = nil
            end
            if ent:IsValid() then
                ent:Remove()
            end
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
-- 名字：鱼塘
----------------------------------------------------------------------
do
    local lang = GLOBAL.LanguageTranslator and GLOBAL.LanguageTranslator.defaultlang or "en"
    local is_zh = lang == "zh" or lang == "zhr" or lang == "zht"
    GLOBAL.STRINGS.NAMES.HH_POND = is_zh and "鱼塘" or "Fish Pond"
    GLOBAL.STRINGS.RECIPE_DESC.HH_POND = is_zh and "圈养鱼虾鳗的池塘" or "A pond for fish and shrimp"
end

----------------------------------------------------------------------
-- 建造入口
----------------------------------------------------------------------
local POND_PLACE_RADIUS = 4.6 * POND_SCALE
local function CanPlacePond(pt)
    local x, _, z = pt:Get()
    local map = GLOBAL.TheWorld.Map
    if not map:IsAboveGroundAtPoint(x, 0, z) then
        return false
    end
    local search_r = POND_PLACE_RADIUS + 7.5
    for _, v in ipairs(GLOBAL.TheSim:FindEntities(x, 0, z, search_r, nil,
            { "FX", "NOCLICK", "INLIMBO", "player", "placer" })) do
        if v.entity:IsVisible() and v.components.placer == nil and v.entity:GetParent() == nil then
            local r
            if v._dd_rad ~= nil and v._dd_rad.placer ~= nil then
                r = v._dd_rad.placer + POND_PLACE_RADIUS
            else
                r = v:GetPhysicsRadius(0) + POND_PLACE_RADIUS
            end
            local vx, _, vz = v.Transform:GetWorldPosition()
            if (x - vx) ^ 2 + (z - vz) ^ 2 <= r * r then
                return false
            end
        end
    end
    return map:IsSurroundedByLandNoDocks(x, 0, z, POND_PLACE_RADIUS)
end

-- 摆放预览（官方 hermithotspring placer）同步放大，预览大小与实际池塘一致
AddPrefabPostInit("hh_pond_placer", function(inst)
    if inst.Transform ~= nil then
        inst.Transform:SetScale(POND_SCALE, POND_SCALE, POND_SCALE)
    end
end)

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
        testfn = function(pt, rot)
            return CanPlacePond(pt)
        end,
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
    GetDisplayKind = GetDisplayKind,
    GetDisplayRange = GetDisplayRange,
    IsBird = function(prefab)
        return BIRD_PREFABS[prefab] == true
    end,
    IsFlying = function(prefab)
        return FLYING_PREFABS[prefab] == true
    end,
    POND_SCALE = POND_SCALE,
    POND_PLACE_RADIUS = POND_PLACE_RADIUS,
    DISPLAY_RANGE = DISPLAY_RANGE,
    AIR_RANGE = AIR_RANGE,
    FX_TAGS = FX_TAGS,
    FISH_LAYER = FISH_LAYER,
    FISH_SORT = FISH_SORT,
    FISH_WATER_TINT = FISH_WATER_TINT,
    FISHFX_BUILD = FISHFX_BUILD,
    MEDIUM_FISH_SYMS = MEDIUM_FISH_SYMS,
}
