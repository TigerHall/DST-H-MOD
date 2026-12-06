-- 六色宝石弹道：复用官方 staff_projectile 的动画/物理，只换颜色。
-- 红/蓝直接用官方 fire_projectile / ice_projectile（自带点燃/熄灭命中特效），
-- 这里补绿/紫/橙/黄四色，纯视觉，命中后的能力仍走手杖 onattack。
local assets =
{
  Asset("ANIM", "anim/staff_projectile.zip"),
}

-- 6.7.20 无宝石时的炫彩弹道：8 色快速循环，飞行途中就能看完整一轮彩虹
local RAINBOW = {
  { 1.00, 0.35, 0.35 }, { 1.00, 0.75, 0.30 }, { 1.00, 0.98, 0.40 }, { 0.45, 0.95, 0.45 },
  { 0.35, 0.80, 1.00 }, { 0.50, 0.50, 1.00 }, { 0.80, 0.45, 1.00 }, { 1.00, 0.45, 0.80 },
}
local RAINBOW_CYCLE = 0.18 -- 弹道飞行约 0.2s，一轮刚好走完

local function MakeProjectile(name, colour)
  local function fn()
    local inst = CreateEntity()

    inst.entity:AddTransform()
    inst.entity:AddAnimState()
    inst.entity:AddNetwork()

    MakeInventoryPhysics(inst)
    RemovePhysicsColliders(inst)

    inst.AnimState:SetBank("projectile")
    inst.AnimState:SetBuild("staff_projectile")
    inst.AnimState:PlayAnimation("fire_spin_loop", true)
    inst.AnimState:SetMultColour(colour[1], colour[2], colour[3], 1)
    inst.AnimState:SetBloomEffectHandle("shaders/anim.ksh")
    inst.AnimState:SetLightOverride(1)

    inst:AddTag("projectile")
    inst.entity:SetPristine()

    if not TheWorld.ismastersim then
      return inst
    end

    inst.persists = false

    inst:AddComponent("projectile")
    inst.components.projectile:SetSpeed(50)
    inst.components.projectile:SetOnHitFn(inst.Remove)
    inst.components.projectile:SetOnMissFn(inst.Remove)

    return inst
  end

  return Prefab(name, fn, assets)
end

-- 无宝石默认弹道：结构与四色弹道一致，只是颜色每 tick 走彩虹循环（AnimState 不随 netvar 同步，
-- 两端本地各跑一份；专用服无渲染直接跳过）。
local function MakeRainbowProjectile(name)
  local function fn()
    local inst = CreateEntity()

    inst.entity:AddTransform()
    inst.entity:AddAnimState()
    inst.entity:AddNetwork()

    MakeInventoryPhysics(inst)
    RemovePhysicsColliders(inst)

    inst.AnimState:SetBank("projectile")
    inst.AnimState:SetBuild("staff_projectile")
    inst.AnimState:PlayAnimation("fire_spin_loop", true)
    inst.AnimState:SetMultColour(RAINBOW[1][1], RAINBOW[1][2], RAINBOW[1][3], 1)
    inst.AnimState:SetBloomEffectHandle("shaders/anim.ksh")
    inst.AnimState:SetLightOverride(1)

    inst:AddTag("projectile")
    inst.entity:SetPristine()

    if not TheNet:IsDedicated() then
      local tick_time = TheSim:GetTickTime()
      local elapsed = 0
      EmitterManager:AddEmitter(inst, nil, function()
        elapsed = elapsed + tick_time
        local f = (elapsed / RAINBOW_CYCLE) * #RAINBOW
        local idx = math.floor(f) % #RAINBOW + 1
        local nxt = idx % #RAINBOW + 1
        local mix = f - math.floor(f)
        local c1, c2 = RAINBOW[idx], RAINBOW[nxt]
        inst.AnimState:SetMultColour(
          c1[1] + (c2[1] - c1[1]) * mix,
          c1[2] + (c2[2] - c1[2]) * mix,
          c1[3] + (c2[3] - c1[3]) * mix,
          1
        )
      end)
    end

    if not TheWorld.ismastersim then
      return inst
    end

    inst.persists = false

    inst:AddComponent("projectile")
    inst.components.projectile:SetSpeed(50)
    inst.components.projectile:SetOnHitFn(inst.Remove)
    inst.components.projectile:SetOnMissFn(inst.Remove)

    return inst
  end

  return Prefab(name, fn, assets)
end

return MakeProjectile("hcane_green_projectile",  { 0.20, 1.00, 0.20 }),
       MakeProjectile("hcane_purple_projectile", { 0.65, 0.25, 1.00 }),
       MakeProjectile("hcane_orange_projectile", { 1.00, 0.45, 0.05 }),
       MakeProjectile("hcane_yellow_projectile", { 1.00, 0.95, 0.20 }),
       MakeRainbowProjectile("hcane_rainbow_projectile")
