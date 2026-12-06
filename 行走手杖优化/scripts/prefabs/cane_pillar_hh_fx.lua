-- 一柱擎天「落柱」专用星光：cane_hh_fx 的放大彩色副本（6.7.11）
-- ⚠️ VFX 粒子在世界坐标发射，Transform:SetScale 对粒子无效 → 只能单独做放大版 prefab
-- ⚠️ envelope 名必须独立于 cane_hh_fx，否则 EnvelopeManager 同名互相覆盖
local SPARKLE_TEXTURE = resolvefilepath("images/fx/hh.tex")

local ADD_SHADER = "shaders/vfx_particle_add.ksh"

local COLOUR_ENVELOPE_NAME = "cane_pillar_hh_colourenvelope"
local SCALE_ENVELOPE_NAME = "cane_pillar_hh_scaleenvelope"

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
        table.insert(envs, { t + dt * .5, IntColour(c[1], c[2], c[3], 140) })
    end
    local last = RAINBOW[1]
    table.insert(envs, { 1, IntColour(last[1], last[2], last[3], 0) })
    EnvelopeManager:AddColourEnvelope(COLOUR_ENVELOPE_NAME, envs)

    -- 落柱星光：原手杖粒子 .85 → 1.275（×1.5）
    local sparkle_max_scale = 1.275
    EnvelopeManager:AddVector2Envelope(
        SCALE_ENVELOPE_NAME,
        {
            { 0, { sparkle_max_scale, sparkle_max_scale } },
            { 1, { sparkle_max_scale * .5, sparkle_max_scale * .5 } },
        }
    )

    InitEnvelope = nil
    IntColour = nil
end

--------------------------------------------------------------------------
-- 6.7.11：粒子寿命拉长，落地后不再一闪而过
local MAX_LIFETIME = 2.4

local function emit_sparkle_fn(effect, sphere_emitter)
    local vx, vy, vz = .012 * UnitRand(), .016 * UnitRand(), .012 * UnitRand()
    local lifetime = MAX_LIFETIME * (.7 + UnitRand() * .3)
    local px, py, pz = sphere_emitter()

    local angle = math.random() * 360
    local uv_offset = math.random(0, 3) * .25
    local ang_vel = (UnitRand() - 1) * 5

    effect:AddRotatingParticleUV(
        0,
        lifetime,                             -- lifetime
        px, py + math.random(1.56, 1.66), pz, -- position
        vx, vy, vz,                           -- velocity
        angle, ang_vel,                       -- angle, angular_velocity
        uv_offset, 0                          -- uv offset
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
    effect:SetMaxNumParticles(0, 512)
    effect:SetMaxLifetime(0, MAX_LIFETIME)
    effect:SetColourEnvelope(0, COLOUR_ENVELOPE_NAME)
    effect:SetScaleEnvelope(0, SCALE_ENVELOPE_NAME)
    effect:SetBlendMode(0, BLENDMODE.Additive)
    effect:EnableBloomPass(0, true)
    effect:SetSortOrder(0, 0)
    effect:SetSortOffset(0, 2)

    -----------------------------------------------------

    local tick_time = TheSim:GetTickTime()

    local sparkle_desired_pps_low = 36
    local sparkle_desired_pps_high = 132
    local low_per_tick = sparkle_desired_pps_low * tick_time
    local high_per_tick = sparkle_desired_pps_high * tick_time
    local num_to_emit = 0

    local sphere_emitter = CreateSphereEmitter(.75)
    inst.last_pos = inst:GetPosition()

    EmitterManager:AddEmitter(inst, nil, function()
        local dist_moved = inst:GetPosition() - inst.last_pos
        local move = dist_moved:Length()
        move = math.clamp(move * 6, 0, 1)

        local per_tick = Lerp(low_per_tick, high_per_tick, move)

        inst.last_pos = inst:GetPosition()

        num_to_emit = num_to_emit + per_tick * math.random() * 3
        while num_to_emit > 1 do
            emit_sparkle_fn(effect, sphere_emitter)
            num_to_emit = num_to_emit - 1
        end
    end)

    return inst
end

return Prefab("cane_pillar_hh_fx", fn, assets)
