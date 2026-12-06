-- 击杀特效专用「超粗密集落柱」（6.7.30）：一道从高空垂直砸下的彩色光柱
-- 基于 cane_pillar_hh_fx 放大：粒子 scale ×2.7、发射率 ×3、发射半径 ×2.4、上限 ×2.3
-- ⚠️ VFX 粒子在世界坐标发射，Transform:SetScale 无效 → 单独做 prefab
-- ⚠️ envelope 名必须独立，避免与 cane_hh_fx / cane_pillar_hh_fx 互相覆盖
local SPARKLE_TEXTURE = resolvefilepath("images/fx/hh.tex")
local ADD_SHADER = "shaders/vfx_particle_add.ksh"

local COLOUR_ENVELOPE_NAME = "cane_kill_pillar_colourenvelope"
local SCALE_ENVELOPE_NAME = "cane_kill_pillar_scaleenvelope"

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
    table.insert(envs, { t, IntColour(c[1], c[2], c[3], 255) })
    table.insert(envs, { t + dt * .5, IntColour(c[1], c[2], c[3], 200) })
  end
  local last = RAINBOW[1]
  table.insert(envs, { 1, IntColour(last[1], last[2], last[3], 0) })
  EnvelopeManager:AddColourEnvelope(COLOUR_ENVELOPE_NAME, envs)

  -- 超粗：原落柱 1.275 → 3.4（×2.7）
  local s = 3.4
  EnvelopeManager:AddVector2Envelope(
    SCALE_ENVELOPE_NAME,
    {
      { 0,  { s, s } },
      { .6, { s * .9, s * .9 } },
      { 1,  { s * .4, s * .4 } },
    }
  )

  InitEnvelope = nil
  IntColour = nil
end

--------------------------------------------------------------------------
local MAX_LIFETIME = 2.0

local function emit_fn(effect, sphere_emitter)
  local vx, vy, vz = .02 * UnitRand(), .02 * UnitRand(), .02 * UnitRand()
  local lifetime = MAX_LIFETIME * (.75 + UnitRand() * .25)
  local px, py, pz = sphere_emitter()

  local angle = math.random() * 360
  local uv_offset = math.random(0, 3) * .25
  local ang_vel = (UnitRand() - 1) * 8

  effect:AddRotatingParticleUV(
    0,
    lifetime,
    px, py + 1.6, pz,
    vx, vy, vz,
    angle, ang_vel,
    uv_offset, 0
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
  effect:SetUVFrameSize(0, .25, 1)
  effect:SetMaxNumParticles(0, 1200) -- 原 512 → 1200，密度翻倍
  effect:SetMaxLifetime(0, MAX_LIFETIME)
  effect:SetColourEnvelope(0, COLOUR_ENVELOPE_NAME)
  effect:SetScaleEnvelope(0, SCALE_ENVELOPE_NAME)
  effect:SetBlendMode(0, BLENDMODE.Additive)
  effect:EnableBloomPass(0, true)
  effect:SetSortOrder(0, 0)
  effect:SetSortOffset(0, 4)

  -----------------------------------------------------

  local tick_time = TheSim:GetTickTime()
  -- 密集：低 36→180（×5），高 132→480（×3.6）
  local low_per_tick = 180 * tick_time
  local high_per_tick = 480 * tick_time
  local num_to_emit = 0

  local sphere_emitter = CreateSphereEmitter(1.8) -- 原 .75 → 1.8，柱体更粗
  inst.last_pos = inst:GetPosition()

  EmitterManager:AddEmitter(inst, nil, function()
    local dist_moved = inst:GetPosition() - inst.last_pos
    local move = dist_moved:Length()
    move = math.clamp(move * 6, 0, 1)

    local per_tick = Lerp(low_per_tick, high_per_tick, move)

    inst.last_pos = inst:GetPosition()

    num_to_emit = num_to_emit + per_tick * math.random() * 3
    while num_to_emit > 1 do
      emit_fn(effect, sphere_emitter)
      num_to_emit = num_to_emit - 1
    end
  end)

  return inst
end

return Prefab("cane_kill_pillar_fx", fn, assets)
