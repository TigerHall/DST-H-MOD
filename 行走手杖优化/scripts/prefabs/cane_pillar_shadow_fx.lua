-- 一柱擎天「落柱」专用暗影粒子：cane_shadow_fx 的放大彩色副本（6.7.11）
-- ⚠️ VFX 粒子在世界坐标发射，Transform:SetScale 对粒子无效 → 只能单独做放大版 prefab
-- ⚠️ envelope 名必须独立于 cane_shadow_fx，否则 EnvelopeManager 同名互相覆盖
local SPARKLE_TEXTURE = "fx/pocketwatch.tex"
local ADD_SHADER = "shaders/vfx_particle_add.ksh"

local COLOUR_ENVELOPE_NAME = "cane_pillar_shadow_colourenvelope"
local SCALE_ENVELOPE_NAME = "cane_pillar_shadow_scaleenvelope"

local assets =
{
  Asset("IMAGE", SPARKLE_TEXTURE),
  Asset("SHADER", ADD_SHADER),
}

--------------------------------------------------------------------------

local function IntColour(r, g, b, a)
  return { r / 255, g / 255, b / 255, a / 255 }
end

local RAINBOW = {
  { 255, 120, 120 }, { 255, 195, 100 }, { 255, 245, 130 }, { 140, 240, 140 },
  { 120, 210, 255 }, { 145, 145, 255 }, { 215, 130, 255 }, { 255, 130, 205 },
}

local function InitEnvelope()
  local envs = {}
  local n = #RAINBOW
  local dt = 1 / n
  for i = 1, n do
    local c = RAINBOW[i]
    local t = (i - 1) * dt
    table.insert(envs, { t, IntColour(c[1], c[2], c[3], 180) })
    table.insert(envs, { t + dt * .5, IntColour(c[1], c[2], c[3], 90) })
  end
  local last = RAINBOW[1]
  table.insert(envs, { 1, IntColour(last[1], last[2], last[3], 0) })
  EnvelopeManager:AddColourEnvelope(COLOUR_ENVELOPE_NAME, envs)

  -- 落柱暗影粒子：原手杖粒子 .8 → 1.2（×1.5）
  local shadow_max_scale = 1.2
  EnvelopeManager:AddVector2Envelope(
    SCALE_ENVELOPE_NAME,
    {
      { 0,  { shadow_max_scale * .4, shadow_max_scale * .4 } },
      { .3, { shadow_max_scale, shadow_max_scale } },
      { .7, { shadow_max_scale * .8, shadow_max_scale * .8 } },
      { 1,  { shadow_max_scale * .3, shadow_max_scale * .3 } },
    }
  )

  InitEnvelope = nil
  IntColour = nil
end

--------------------------------------------------------------------------
-- 6.7.11：粒子寿命拉长
local MAX_LIFETIME = 2.4

local function emit_shadow_fn(effect, sphere_emitter)
  local vx, vy, vz = .008 * UnitRand(), .015 + .005 * UnitRand(), .008 * UnitRand()
  local lifetime = MAX_LIFETIME * (.7 + UnitRand() * .3)
  local px, py, pz = sphere_emitter()

  local angle = math.random() * 360
  local uv_offset = math.random(0, 4) * .2
  local ang_vel = (UnitRand() - 1) * 6

  effect:AddRotatingParticleUV(
    0,
    lifetime,         -- lifetime
    px, py + 1.8, pz, -- position
    vx, vy, vz,       -- velocity
    angle, ang_vel,   -- angle, angular_velocity
    uv_offset, 0      -- uv offset
  )
end

local function fn()
  local inst = CreateEntity()

  inst.entity:AddTransform()
  inst.entity:AddNetwork()

  inst:AddTag("FX")

  inst.entity:SetPristine()

  inst.persists = false

  if TheNet:IsDedicated() then
    return inst
  elseif InitEnvelope ~= nil then
    InitEnvelope()
  end

  local effect = inst.entity:AddVFXEffect()
  effect:InitEmitters(1)

  effect:SetRenderResources(0, SPARKLE_TEXTURE, ADD_SHADER)
  effect:SetRotationStatus(0, true)
  effect:SetUVFrameSize(0, .2, 1)
  effect:SetMaxNumParticles(0, 64)
  effect:SetMaxLifetime(0, MAX_LIFETIME)
  effect:SetColourEnvelope(0, COLOUR_ENVELOPE_NAME)
  effect:SetScaleEnvelope(0, SCALE_ENVELOPE_NAME)
  effect:SetBlendMode(0, BLENDMODE.AlphaBlended)
  effect:EnableBloomPass(0, false)
  effect:SetSortOrder(0, 0)
  effect:SetSortOffset(0, 1)
  effect:SetDragCoefficient(0, .05)

  -----------------------------------------------------

  local tick_time = TheSim:GetTickTime()

  local sparkle_desired_pps_low = 3
  local sparkle_desired_pps_high = 8
  local low_per_tick = sparkle_desired_pps_low * tick_time
  local high_per_tick = sparkle_desired_pps_high * tick_time
  local num_to_emit = 0

  local sphere_emitter = CreateSphereEmitter(.3)
  inst.last_pos = inst:GetPosition()

  EmitterManager:AddEmitter(inst, nil, function()
    local dist_moved = inst:GetPosition() - inst.last_pos
    local move = dist_moved:Length()
    move = math.clamp(move * 6, 0, 1)

    local per_tick = Lerp(low_per_tick, high_per_tick, move)

    inst.last_pos = inst:GetPosition()

    num_to_emit = num_to_emit + per_tick * math.random() * 3
    while num_to_emit > 1 do
      emit_shadow_fn(effect, sphere_emitter)
      num_to_emit = num_to_emit - 1
    end
  end)

  return inst
end

return Prefab("cane_pillar_shadow_fx", fn, assets)
