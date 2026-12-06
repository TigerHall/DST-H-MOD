-- 一柱擎天落地「绽开」：6 瓣彩色星光从落点向外展开，像花开放（6.7.11）
-- ⚠️ 独立 envelope 名，避免与 cane_hh_fx / cane_pillar_hh_fx 互相覆盖
local SPARKLE_TEXTURE = resolvefilepath("images/fx/hh.tex")
local ADD_SHADER = "shaders/vfx_particle_add.ksh"

local COLOUR_ENVELOPE_NAME = "cane_pillar_bloom_colourenvelope"
local SCALE_ENVELOPE_NAME = "cane_pillar_bloom_scaleenvelope"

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
    -- 6.7.12：保留彩色呼吸，但整体随粒子外扩（lifetime 推进）逐渐变淡
    local fade = 1 - t
    table.insert(envs, { t, IntColour(c[1], c[2], c[3], 255 * fade) })
    table.insert(envs, { t + dt * .5, IntColour(c[1], c[2], c[3], 120 * fade) })
  end
  local last = RAINBOW[1]
  table.insert(envs, { 1, IntColour(last[1], last[2], last[3], 0) })
  EnvelopeManager:AddColourEnvelope(COLOUR_ENVELOPE_NAME, envs)

  EnvelopeManager:AddVector2Envelope(
    SCALE_ENVELOPE_NAME,
    {
      -- 6.7.17：回到整齐花瓣，只把叶片加大（原 .65/1.55/.25 → .75/1.75/.3）
      { 0,   { .75, .75 } },
      { .25, { 1.75, 1.75 } },
      { 1,   { .3, .3 } },
    }
  )

  InitEnvelope = nil
  IntColour = nil
end

--------------------------------------------------------------------------

local PETALS = 6
local OPEN_TIME = 1.1     -- 6.7.11：绽放放慢，原 0.55
local EMIT_STOP = 1.3     -- 停止发射
local MAX_LIFETIME = 1.8  -- 粒子寿命拉长，原 1.0

local function fn()
  local inst = CreateEntity()

  inst.entity:AddTransform()
  inst.entity:AddNetwork()

  inst:AddTag("FX")
  inst.entity:SetPristine()
  inst.persists = false
  inst:DoTaskInTime(2.8, inst.Remove) -- 原 1.6，留足观赏时间

  if TheNet:IsDedicated() then
    return inst
  end
  if InitEnvelope ~= nil then
    InitEnvelope()
  end

  local effect = inst.entity:AddVFXEffect()
  effect:InitEmitters(1)
  effect:SetRenderResources(0, SPARKLE_TEXTURE, ADD_SHADER)
  effect:SetRotationStatus(0, true)
  effect:SetUVFrameSize(0, .25, 1)
  effect:SetMaxNumParticles(0, 320) -- 6.7.17：回整齐花瓣（6.7.13 曾加密到 512）
  effect:SetMaxLifetime(0, MAX_LIFETIME)
  effect:SetColourEnvelope(0, COLOUR_ENVELOPE_NAME)
  effect:SetScaleEnvelope(0, SCALE_ENVELOPE_NAME)
  effect:SetBlendMode(0, BLENDMODE.Additive)
  effect:EnableBloomPass(0, true)
  effect:SetSortOrder(0, 0)
  effect:SetSortOffset(0, 3)

  local tick_time = TheSim:GetTickTime()
  local elapsed = 0

  EmitterManager:AddEmitter(inst, nil, function()
    if elapsed > EMIT_STOP then
      return
    end
    elapsed = elapsed + tick_time
    local p = math.clamp(elapsed / OPEN_TIME, 0, 1)
    local eased = p * p               -- 先慢后快，像花瓣张开
    local r = Lerp(.25, 3.0, eased) -- 6.7.17：回整齐花瓣的外扩半径

    for i = 0, PETALS - 1 do
      local theta = (i / PETALS) * 2 * math.pi + eased * .5 -- 轻微旋转
      local cs, sn = math.cos(theta), math.sin(theta)
      for _ = 1, 2 do -- 6.7.17：回每瓣 2 粒，6 瓣轮廓清晰
        local vx = cs * (.25 + .5 * p)
        local vy = .08
        local vz = -sn * (.25 + .5 * p)
        effect:AddRotatingParticleUV(
          0,
          MAX_LIFETIME * (.7 + UnitRand() * .3),
          cs * r, .25, -sn * r,
          vx, vy, vz,
          math.random() * 360, (UnitRand() - .5) * 90,
          math.random(0, 3) * .25, 0
        )
      end
    end
  end)

  return inst
end

return Prefab("cane_pillar_bloom_fx", fn, assets)
