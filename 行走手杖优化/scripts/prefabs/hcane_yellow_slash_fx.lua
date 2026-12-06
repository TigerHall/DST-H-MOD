-- 黄宝石攻击：白色小刀光切过目标（6.7.19）
-- 复用官方 rocky_boss 的 snip_line_fx（零新增资产），纯视觉 FX：
-- 伤害由服务端在生成时直接对目标 GetAttacked，不走 combat AI，也不用官方虚影。
-- 与落柱的五道彩色大刀光拉开差距：更小、纯白、抬到弹道高度、角度随机。
-- AnimState 不随 netvar 同步 → 缩放/颜色都在两端本地设置。
local assets =
{
  Asset("ANIM", "anim/rocky_boss.zip"),
}

local function fn()
  local inst = CreateEntity()

  inst:AddTag("NOCLICK")
  inst:AddTag("FX")
  inst.persists = false

  inst.entity:AddTransform()
  inst.entity:AddAnimState()
  inst.entity:AddNetwork()

  inst.AnimState:SetBank("rocky")
  inst.AnimState:SetBuild("rocky_boss")
  inst.AnimState:PlayAnimation("snip_line_fx")
  inst.AnimState:SetBloomEffectHandle("shaders/anim.ksh")
  inst.AnimState:SetOrientation(ANIM_ORIENTATION.OnGround)
  inst.AnimState:SetSortOrder(1)
  -- 官方 CreateLineFx 同款抵消 rocky_boss 缩放；6.7.19 再 ×0.6 缩小，与落柱大刀光区分
  local s = 0.6 / TUNING.ROCKY_BOSS_SCALE
  inst.AnimState:SetScale(s, s)
  -- 纯白（落柱刀光才用彩色呼吸）
  inst.AnimState:SetMultColour(1, 1, 1, 1)
  -- 比落柱刀光(0.3)快得多：0.16s 节流下不会堆成一团
  inst.AnimState:SetDeltaTimeMultiplier(0.7)

  inst.entity:SetPristine()
  inst:ListenForEvent("animover", inst.Remove)

  if not TheWorld.ismastersim then
    return inst
  end

  inst:DoTaskInTime(1.2, inst.Remove)
  return inst
end

return Prefab("hcane_yellow_slash_fx", fn, assets)
