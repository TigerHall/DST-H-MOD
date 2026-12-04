-- 六色宝石弹道：复用官方 staff_projectile 的动画/物理，只换颜色。
-- 红/蓝直接用官方 fire_projectile / ice_projectile（自带点燃/熄灭命中特效），
-- 这里补绿/紫/橙/黄四色，纯视觉，命中后的能力仍走手杖 onattack。
local assets =
{
  Asset("ANIM", "anim/staff_projectile.zip"),
}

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

return MakeProjectile("hcane_green_projectile",  { 0.20, 1.00, 0.20 }),
       MakeProjectile("hcane_purple_projectile", { 0.65, 0.25, 1.00 }),
       MakeProjectile("hcane_orange_projectile", { 1.00, 0.45, 0.05 }),
       MakeProjectile("hcane_yellow_projectile", { 1.00, 0.95, 0.20 })
