-- 击杀特效「陨石坠下 + 落地爆闪 + 涟漪散开」（6.7.34）
-- 阶段1 陨石：大星星加速砸下（下落插值在 modmain 用 p^2 做重力加速），带向上飘的火花拖尾
-- 阶段2 爆闪：落地瞬间一圈径向大粒子冲击波 + 中心超大闪光
-- 阶段3 涟漪：小星星一圈圈向外扩散
-- ⚠️ VFX 粒子在世界坐标发射，Transform:SetScale 无效 → 单独做 prefab
-- ⚠️ envelope 名必须独立，避免与其他粒子互相覆盖
-- ⚠️ FALL_TIME 必须与 modmain 的 KILL_STAR_FALL_TIME 同步（都设 0.7）
local SPARKLE_TEXTURE = resolvefilepath("images/fx/hh.tex")
local ADD_SHADER = "shaders/vfx_particle_add.ksh"

local METEOR_COLOUR = "cane_kill_star_meteor_colour"
local METEOR_SCALE  = "cane_kill_star_meteor_scale"
local TRAIL_COLOUR  = "cane_kill_star_trail_colour"
local TRAIL_SCALE   = "cane_kill_star_trail_scale"
local BURST_COLOUR  = "cane_kill_star_burst_colour"
local BURST_SCALE   = "cane_kill_star_burst_scale"
local RIPPLE_COLOUR = "cane_kill_star_ripple_colour"
local RIPPLE_SCALE  = "cane_kill_star_ripple_scale"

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
  -- 陨石本体：白 → 暖金 → 淡出
  EnvelopeManager:AddColourEnvelope(
    METEOR_COLOUR,
    {
      { 0,    IntColour(255, 255, 255, 255) },
      { .6,   IntColour(255, 252, 235, 255) },
      { .85,  IntColour(255, 210, 120, 255) },
      { 1,    IntColour(255, 160, 55, 0) },
    }
  )
  -- 陨石本体：一出现就最大（0.08 处到 28），缓慢缩到 17 —— 实心陨石感
  EnvelopeManager:AddVector2Envelope(
    METEOR_SCALE,
    {
      { 0,    { 9, 9 } },
      { .08,  { 28, 28 } },
      { 1,    { 17, 17 } },
    }
  )

  -- 拖尾火花：金橙 → 暗红淡出
  EnvelopeManager:AddColourEnvelope(
    TRAIL_COLOUR,
    {
      { 0,   IntColour(255, 245, 185, 255) },
      { .5,  IntColour(255, 185, 75, 200) },
      { 1,   IntColour(255, 110, 25, 0) },
    }
  )
  EnvelopeManager:AddVector2Envelope(
    TRAIL_SCALE,
    {
      { 0,   { 7, 7 } },
      { .4,  { 4, 4 } },
      { 1,   { 1, 1 } },
    }
  )

  -- 落地爆闪：白 → 金 → 淡出（短寿命，冲击那一瞬）
  EnvelopeManager:AddColourEnvelope(
    BURST_COLOUR,
    {
      { 0,   IntColour(255, 255, 255, 255) },
      { .3,  IntColour(255, 248, 205, 255) },
      { 1,   IntColour(255, 175, 55, 0) },
    }
  )
  EnvelopeManager:AddVector2Envelope(
    BURST_SCALE,
    {
      { 0,    { 4, 4 } },
      { .25,  { 26, 26 } },
      { 1,    { 2, 2 } },
    }
  )

  -- 涟漪小星星：彩虹 + 随外扩渐隐
  local envs = {}
  local n = #RAINBOW
  local dt = 1 / n
  for i = 1, n do
    local c = RAINBOW[i]
    local t = (i - 1) * dt
    table.insert(envs, { t, IntColour(c[1], c[2], c[3], 255) })
    table.insert(envs, { t + dt * .5, IntColour(c[1], c[2], c[3], 140) })
  end
  local last = RAINBOW[1]
  table.insert(envs, { 1, IntColour(last[1], last[2], last[3], 0) })
  EnvelopeManager:AddColourEnvelope(RIPPLE_COLOUR, envs)
  EnvelopeManager:AddVector2Envelope(
    RIPPLE_SCALE,
    {
      { 0,   { .5, .5 } },
      { .2,  { 2.5, 2.5 } },
      { 1,   { .6, .6 } },
    }
  )

  InitEnvelope = nil
  IntColour = nil
end

--------------------------------------------------------------------------
local FALL_TIME       = 0.7   -- 与 modmain KILL_STAR_FALL_TIME 同步
local RIPPLE_TIME     = 1.5   -- 涟漪扩散时长
local METEOR_LIFETIME = 0.35  -- 陨石粒子寿命
local TRAIL_LIFETIME  = 0.4   -- 拖尾火花寿命
local BURST_LIFETIME  = 0.45  -- 落地爆闪寿命
local RIPPLE_LIFETIME = 1.0   -- 涟漪粒子寿命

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
  effect:InitEmitters(4)

  -- emitter 0：陨石本体
  effect:SetRenderResources(0, SPARKLE_TEXTURE, ADD_SHADER)
  effect:SetRotationStatus(0, true)
  effect:SetUVFrameSize(0, .25, 1)
  effect:SetMaxNumParticles(0, 32)
  effect:SetMaxLifetime(0, METEOR_LIFETIME)
  effect:SetColourEnvelope(0, METEOR_COLOUR)
  effect:SetScaleEnvelope(0, METEOR_SCALE)
  effect:SetBlendMode(0, BLENDMODE.Additive)
  effect:EnableBloomPass(0, true)
  effect:SetSortOrder(0, 0)
  effect:SetSortOffset(0, 6)

  -- emitter 1：拖尾火花
  effect:SetRenderResources(1, SPARKLE_TEXTURE, ADD_SHADER)
  effect:SetRotationStatus(1, true)
  effect:SetUVFrameSize(1, .25, 1)
  effect:SetMaxNumParticles(1, 120)
  effect:SetMaxLifetime(1, TRAIL_LIFETIME)
  effect:SetColourEnvelope(1, TRAIL_COLOUR)
  effect:SetScaleEnvelope(1, TRAIL_SCALE)
  effect:SetBlendMode(1, BLENDMODE.Additive)
  effect:EnableBloomPass(1, true)
  effect:SetSortOrder(1, 0)
  effect:SetSortOffset(1, 5)

  -- emitter 2：落地爆闪 + 冲击波
  effect:SetRenderResources(2, SPARKLE_TEXTURE, ADD_SHADER)
  effect:SetRotationStatus(2, true)
  effect:SetUVFrameSize(2, .25, 1)
  effect:SetMaxNumParticles(2, 80)
  effect:SetMaxLifetime(2, BURST_LIFETIME)
  effect:SetColourEnvelope(2, BURST_COLOUR)
  effect:SetScaleEnvelope(2, BURST_SCALE)
  effect:SetBlendMode(2, BLENDMODE.Additive)
  effect:EnableBloomPass(2, true)
  effect:SetSortOrder(2, 0)
  effect:SetSortOffset(2, 7)

  -- emitter 3：涟漪小星星
  effect:SetRenderResources(3, SPARKLE_TEXTURE, ADD_SHADER)
  effect:SetRotationStatus(3, true)
  effect:SetUVFrameSize(3, .25, 1)
  effect:SetMaxNumParticles(3, 400)
  effect:SetMaxLifetime(3, RIPPLE_LIFETIME)
  effect:SetColourEnvelope(3, RIPPLE_COLOUR)
  effect:SetScaleEnvelope(3, RIPPLE_SCALE)
  effect:SetBlendMode(3, BLENDMODE.Additive)
  effect:EnableBloomPass(3, true)
  effect:SetSortOrder(3, 0)
  effect:SetSortOffset(3, 4)

  -----------------------------------------------------

  local tick_time = TheSim:GetTickTime()
  local elapsed = 0
  local meteor_tick = 0
  local impact_done = false

  EmitterManager:AddEmitter(inst, nil, function()
    elapsed = elapsed + tick_time

    if elapsed <= FALL_TIME then
      -- 陨石本体：每 3 tick 一颗，跟随实体加速下落（scale 28 停留约 10 帧）
      meteor_tick = meteor_tick + 1
      if meteor_tick % 3 == 0 then
        effect:AddRotatingParticleUV(
          0, METEOR_LIFETIME,
          0, 0, 0,
          0, 0, 0,
          math.random() * 360, 0,
          math.random(0, 3) * .25, 0
        )
      end
      -- 拖尾火花：粒子以世界坐标发射（不跟随实体，见技能库 §74），给一个向上的速度；
      --   实体急速下落、火花在原地缓缓上飘消散 → 沿坠落路径拉出一条燃烧尾迹
      for _ = 1, 2 do
        effect:AddRotatingParticleUV(
          1, TRAIL_LIFETIME * (.7 + UnitRand() * .3),
          (UnitRand() - .5) * 1.4, (UnitRand() - .5) * 1.4, (UnitRand() - .5) * 1.4,
          0, 7 + UnitRand() * 5, 0,
          math.random() * 360, (UnitRand() - .5) * 180,
          math.random(0, 3) * .25, 0
        )
      end
    elseif not impact_done then
      -- 落地爆闪：12 颗径向冲出的大粒子（冲击波）+ 中心一颗超大闪光
      impact_done = true
      for i = 0, 11 do
        local theta = (i / 12) * 2 * math.pi
        local cs, sn = math.cos(theta), math.sin(theta)
        effect:AddRotatingParticleUV(
          2, BURST_LIFETIME,
          0, .3, 0,
          cs * 10, UnitRand() * 3, -sn * 10,
          math.random() * 360, 0,
          math.random(0, 3) * .25, 0
        )
      end
      effect:AddRotatingParticleUV(
        2, BURST_LIFETIME,
        0, .5, 0,
        0, 0, 0,
        math.random() * 360, 0,
        math.random(0, 3) * .25, 0
      )
    end

    if elapsed > FALL_TIME and elapsed <= FALL_TIME + RIPPLE_TIME then
      -- 涟漪：半径随时间从 0.5 扩到 6，每 tick 6 颗小星星一圈
      local t = (elapsed - FALL_TIME) / RIPPLE_TIME
      local r = Lerp(.5, 6, t)
      local twist = t * 1.2
      for i = 0, 5 do
        local theta = (i / 6) * 2 * math.pi + twist
        local cs, sn = math.cos(theta), math.sin(theta)
        effect:AddRotatingParticleUV(
          3,
          RIPPLE_LIFETIME * (.7 + UnitRand() * .3),
          cs * r, .25, -sn * r,
          cs * .8, .05, -sn * .8,
          math.random() * 360, (UnitRand() - .5) * 90,
          math.random(0, 3) * .25, 0
        )
      end
    end
  end)

  return inst
end

return Prefab("cane_kill_star_fx", fn, assets)
