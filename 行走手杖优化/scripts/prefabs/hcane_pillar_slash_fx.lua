-- 一柱擎天刀光：复刻官方 rocky_snip_fx 的地面线条（snip_line_fx）
-- 与官方不同点：动画慢放（SetDeltaTimeMultiplier），便于五角星错开摆位看清轨迹
-- ⚠️ 必须在 prefab fn 两端本地设置 AnimState 参数（AnimState 不随 netvar 同步）
local assets =
{
  Asset("ANIM", "anim/rocky_boss.zip"),
}

-- 6.7.13：刀光彩色呼吸（8 色循环 + 亮度脉动），与星光同色系叠加
local RAINBOW = {
  { 255, 120, 120 }, { 255, 195, 100 }, { 255, 245, 130 }, { 140, 240, 140 },
  { 120, 210, 255 }, { 145, 145, 255 }, { 215, 130, 255 }, { 255, 130, 205 },
}
local TINT_CYCLE = 1.2 -- 一轮 8 色 1.2 秒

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
  -- 官方 CreateLineFx 同款：抵消 rocky_boss 的 Transform 缩放
  inst.AnimState:SetScale(1 / TUNING.ROCKY_BOSS_SCALE, 1 / TUNING.ROCKY_BOSS_SCALE)
  -- 6.7.17：0.3 倍速（原 0.4），刀光再慢一点、停留更久
  inst.AnimState:SetDeltaTimeMultiplier(0.3)

  inst.entity:SetPristine()
  inst:ListenForEvent("animover", inst.Remove)

  -- 逐帧彩色呼吸：AnimState 不随 netvar 同步 → 两端本地各跑一份（客户端才可见，服务端无渲染）
  if not TheNet:IsDedicated() then
    local tick_time = TheSim:GetTickTime()
    local elapsed = 0
    EmitterManager:AddEmitter(inst, nil, function()
      elapsed = elapsed + tick_time
      local f = (elapsed / TINT_CYCLE) * #RAINBOW
      local idx = math.floor(f) % #RAINBOW + 1
      local nxt = idx % #RAINBOW + 1
      local mix = f - math.floor(f)
      local c1, c2 = RAINBOW[idx], RAINBOW[nxt]
      local pulse = 0.75 + 0.25 * math.sin(elapsed * 10)
      inst.AnimState:SetMultColour(
        (c1[1] + (c2[1] - c1[1]) * mix) / 255 * pulse,
        (c1[2] + (c2[2] - c1[2]) * mix) / 255 * pulse,
        (c1[3] + (c2[3] - c1[3]) * mix) / 255 * pulse,
        1
      )
    end)
  end

  if not TheWorld.ismastersim then
    return inst
  end

  -- 服务端兜底回收（0.3 倍速后动画更长，4→5s；客户端本地 animover 也会各自移除）
  inst:DoTaskInTime(5, inst.Remove)
  return inst
end

return Prefab("hcane_pillar_slash_fx", fn, assets)
