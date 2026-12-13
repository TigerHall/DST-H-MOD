require("prefabutil")

local assets = {
    Asset("ANIM", "anim/moonglasspool_tile.zip"),
    Asset("MINIMAP_IMAGE", "grotto_pool_big"),
}

local LIGHT_R, LIGHT_G, LIGHT_B = 227 / 255, 227 / 255, 227 / 255

local function fn()
    local inst = CreateEntity()

    inst.entity:AddTransform()
    inst.entity:AddAnimState()
    inst.entity:AddSoundEmitter()
    inst.entity:AddMiniMapEntity()
    inst.entity:AddLight()
    inst.entity:AddNetwork()

    -- 只复用官方大洞穴池的池底水面，不带上面的月岩/玻璃碎片子物体
    inst.AnimState:SetBank("moonglasspool_tile")
    inst.AnimState:SetBuild("moonglasspool_tile")
    inst.AnimState:PlayAnimation("idle", true)
    inst.AnimState:SetOrientation(ANIM_ORIENTATION.OnGround)
    inst.AnimState:SetLayer(LAYER_BACKGROUND)
    inst.AnimState:SetSortOrder(3)
    inst.AnimState:SetLightOverride(0.25)

    inst.MiniMapEntity:SetIcon("grotto_pool_big.png")

    inst.Light:SetColour(LIGHT_R, LIGHT_G, LIGHT_B)
    inst.Light:SetIntensity(0.5)
    inst.Light:SetFalloff(0.6)
    inst.Light:SetRadius(0.9)

    inst:AddTag("structure")
    inst:AddTag("hh_pond")
    inst:AddTag("ignoremouseover") -- 摆放时鼠标压在池面上不挡放置
    -- 名字用 STRINGS.NAMES.HH_POND（modmain 里设为「鱼塘」），不再冒充玻璃绿洲
    inst._dd_rad = { placer = 4.6 } -- 勋章 pond_l_mud 同款：给摆放排他检测用
    inst:SetDeploySmartRadius(2)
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

-- 用最初能正常放置的官方 hermithotspring placer（bank/build/anim 全同），
-- 只把 prefab 产物换成我们的 hh_pond
return Prefab("hh_pond", fn, assets),
    MakePlacer("hh_pond_placer", "hermithotspring", "hermithotspring", "placer",
        true, nil, nil, nil, 90)
