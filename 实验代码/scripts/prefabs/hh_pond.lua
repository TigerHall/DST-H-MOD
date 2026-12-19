require("prefabutil")

local assets = {
    Asset("ANIM", "anim/moonglasspool_tile.zip"),
    Asset("MINIMAP_IMAGE", "grotto_pool_big"),
}

local LIGHT_R, LIGHT_G, LIGHT_B = 227 / 255, 227 / 255, 227 / 255
-- 池塘整体放大倍数（原版与 2 倍之间取中间值 1.5；鱼活动范围同步放大）
local POND_SCALE = 1.5

local function fn()
    local inst = CreateEntity()

    inst.entity:AddTransform()
    inst.entity:AddAnimState()
    inst.entity:AddSoundEmitter()
    inst.entity:AddMiniMapEntity()
    inst.entity:AddLight()
    inst.entity:AddNetwork()

    inst.Transform:SetScale(POND_SCALE, POND_SCALE, POND_SCALE)

    -- 只复用官方大洞穴池的池底水面，不带上面的月岩/玻璃碎片子物体
    inst.AnimState:SetBank("moonglasspool_tile")
    inst.AnimState:SetBuild("moonglasspool_tile")
    inst.AnimState:PlayAnimation("idle", true)
    inst.AnimState:SetOrientation(ANIM_ORIENTATION.OnGround)
    -- 照搬勋章澄澈泥泉层序（constructs_legion.lua:694-695）：
    -- 池底 sort1、鱼 sort2、水面特效 sort3、人物波纹 sort4
    inst.AnimState:SetLayer(LAYER_BACKGROUND)
    inst.AnimState:SetSortOrder(1)
    inst.AnimState:SetLightOverride(0.25)

    inst.MiniMapEntity:SetIcon("grotto_pool_big.png")

    inst.Light:SetColour(LIGHT_R, LIGHT_G, LIGHT_B)
    inst.Light:SetIntensity(0.5)
    inst.Light:SetFalloff(0.6)
    inst.Light:SetRadius(0.9 * POND_SCALE)

    inst:AddTag("structure")
    inst:AddTag("hh_pond")
    inst:AddTag("ignoremouseover") -- 摆放时鼠标压在池面上不挡放置
    -- 名字用 STRINGS.NAMES.HH_POND（modmain 里设为「鱼塘」），不再冒充玻璃绿洲
    inst._dd_rad = { placer = 4.6 * POND_SCALE } -- 勋章 pond_l_mud 同款：给摆放排他检测用（随池塘放大）
    inst:SetDeploySmartRadius(2 * POND_SCALE)
    -- 不要物理碰撞：玩家可以走到池边打开容器；建筑不叠放交给配方 testfn 判定
    MakeSnowCoveredPristine(inst)

    inst.entity:SetPristine()
    if not TheWorld.ismastersim then
        return inst
    end

    inst:AddComponent("inspectable")

    MakeSnowCovered(inst)

    return inst
end

-- 淡水鱼/鳗彩色视觉层：居中版 fish_idle bank（hh_fish_swim，mod 生成，鱼身画在实体原点），
-- 真实鱼 build 由 AddOverrideBuild 叠入；仅作视觉展示（FX 标签），位置由展示逻辑驱动。
local fx_assets = {
    Asset("ANIM", "anim/hh_fish_swim.zip"),
}

local function fishfx_fn()
    local inst = CreateEntity()

    inst.entity:AddTransform()
    inst.entity:AddAnimState()
    inst.entity:AddNetwork()

    inst.AnimState:SetBank("hh_fish_swim")
    inst.AnimState:SetBuild("scale_o_matic")
    inst.AnimState:PlayAnimation("fish_idle", true)
    inst.AnimState:SetLayer(LAYER_BACKGROUND)
    inst.AnimState:SetSortOrder(2)
    inst.Transform:SetTwoFaced()

    inst:AddTag("FX")
    inst:AddTag("NOCLICK")
    inst:AddTag("NOBLOCK")
    inst:AddTag("notarget")
    inst:AddTag("untrappable")
    inst:AddTag("hh_pond_fishfx")

    inst.entity:SetPristine()
    if not TheWorld.ismastersim then
        return inst
    end

    inst.persists = false
    inst.entity:SetCanSleep(false)

    return inst
end

-- 用最初能正常放置的官方 hermithotspring placer（bank/build/anim 全同），
-- 只把 prefab 产物换成我们的 hh_pond
return Prefab("hh_pond", fn, assets),
    Prefab("hh_pond_fishfx", fishfx_fn, fx_assets),
    MakePlacer("hh_pond_placer", "hermithotspring", "hermithotspring", "placer",
        true, nil, nil, nil, 90)
