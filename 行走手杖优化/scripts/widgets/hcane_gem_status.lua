-- H-手杖宝石状态 UI（6.2.2 双实例）
--   ① corner_mode=true：格子左上角角标，只显示宝石贴图，无宝石留空。
--   ② corner_mode=false：装备栏手杖中心 UI，有宝石显示该宝石贴图，无宝石显示彩虹宝石贴图。
--   总开关开=炫彩（色相循环）；关=普通贴图无炫彩。不再用鬼魂/灯泡字形。
-- 数据源：手杖实例 _hcane_gem_net / _hcane_multi_net（itemtile 按实例读并 SetGem/SetMulti）。
-- ⚠️ Widget 用 StartUpdating()+OnUpdate(dt) 每帧钩子（frontend.lua:894），不是 Update()。

local Widget = require("widgets/widget")
local Image = require("widgets/image")

local GEM_VIEW =
{
    red    = "redgem.tex",
    orange = "orangegem.tex",
    yellow = "yellowgem.tex",
    green  = "greengem.tex",
    blue   = "bluegem.tex",
    purple = "purplegem.tex",
}

local RAINBOW_GEM_TEX = "opalpreciousgem.tex"  -- 彩虹宝石（官方 inventoryimages.xml）

local HcaneGemStatus = Class(Widget, function(self, owner, corner_mode)
    Widget._ctor(self, "HcaneGemStatus")
    self.owner = owner
    self.corner_mode = (corner_mode == true)
    self._key = nil
    self._multi = false
    self._hue_time = 0

    -- 宝石图标（选中宝石显示对应宝石；无宝石的中心 UI 显示彩虹宝石）
    self.gem = self:AddChild(Image("images/inventoryimages.xml", "redgem.tex"))
    self.gem:SetScale(1.0)
    self.gem:SetPosition(0, 0, 0)
    self.gem:SetClickable(false)
    self.gem:Hide()

    -- 炫彩叠层：总开关开时 Additive 叠加，色相随时间循环
    self.glow = self:AddChild(Image("images/inventoryimages.xml", "redgem.tex"))
    self.glow:SetScale(1.0)
    self.glow:SetPosition(0, 0, 0)
    self.glow:SetBlendMode(BLENDMODE.Additive)
    self.glow:SetTint(1, 1, 1, 1)
    self.glow:SetClickable(false)
    self.glow:Hide()

    self:StartUpdating()
    self.inst:ListenForEvent("onremove", function()
        self:StopUpdating()
    end)
    self:Refresh()
end)

-- 官方每帧钩子：总开关开时给当前贴图跑色相循环（1.6s 一圈）
function HcaneGemStatus:OnUpdate(dt)
    if not self._multi then return end
    if self.gem == nil or not self.gem:IsVisible() then return end
    self._hue_time = self._hue_time + dt
    local h = self._hue_time * 2 * math.pi / 1.6
    local r = (math.sin(h) + 1) / 2
    local g = (math.sin(h + 2.094) + 1) / 2
    local b = (math.sin(h + 4.189) + 1) / 2
    self.gem:SetTint(r * 0.4 + 0.6, g * 0.4 + 0.6, b * 0.4 + 0.6, 1)
    self.glow:SetTint(r, g, b, 1)
end

function HcaneGemStatus:Refresh()
    local key = self._key
    -- 角标无宝石留空；中心 UI 无宝石改用彩虹宝石贴图（不再是鬼魂/灯泡字形）
    if self.corner_mode and key == nil then
        self.gem:Hide()
        self.glow:Hide()
        return
    end
    local tex = GEM_VIEW[key] or RAINBOW_GEM_TEX
    local atlas = (GetInventoryItemAtlas ~= nil and GetInventoryItemAtlas(tex))
        or "images/inventoryimages.xml"
    self.gem:SetTexture(atlas, tex)
    self.glow:SetTexture(atlas, tex)
    self.gem:Show()
    if self._multi == true then
        self.glow:Show()       -- 开=炫彩由 OnUpdate 接管
    else
        self.gem:SetTint(1, 1, 1, 1)
        self.glow:Hide()       -- 关=普通贴图，无炫彩
    end
end

function HcaneGemStatus:SetGem(key)
    if self._key == key then return end
    self._key = key
    self._hue_time = 0
    self:Refresh()
end

function HcaneGemStatus:SetMulti(on)
    on = (on == true)
    if self._multi == on then return end
    self._multi = on
    self._hue_time = 0
    self:Refresh()
end

return HcaneGemStatus
