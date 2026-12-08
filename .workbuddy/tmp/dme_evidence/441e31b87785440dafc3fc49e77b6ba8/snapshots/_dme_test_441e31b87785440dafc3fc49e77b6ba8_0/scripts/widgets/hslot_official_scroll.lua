-- ====================================================================
-- 原型（5.3）：蓝眼空间 = 官方 ContainerWidget 格子 + 滚动
-- ====================================================================
-- 目的：验证「不换皮、只用官方格子 + 滚动」能否替代 HslotVaultList。
-- 原理：官方 OnItemGet/OnItemLose 只操作 self.inv[data.slot]（增量、与坐标无关），
--       所以 160 个 InvSlot 改挂到 scissor 容器、平移滚动，官方刷新/右键/Shift/材料识别全保留。
-- 仅挂蓝眼（hslot_container）；其他三色仍走 HslotVaultList。
-- ====================================================================

local Widget = require("widgets/widget")
local Image = require("widgets/image")
local ImageButton = require("widgets/imagebutton")

local COLS = 10
local ROWS = 6                 -- 可见 6 行
local CELL = 48                -- 屏幕上格子间距（官方 InvSlot 基准 68，缩放 0.7≈48）
local SLOT_SCALE = 0.7
local GRID_W = COLS * CELL     -- 480
local GRID_H = ROWS * CELL     -- 288
local TOTAL_SLOTS = 160
local TOTAL_ROWS = math.ceil(TOTAL_SLOTS / COLS) -- 16 行

local SORT_ICON_ATLAS = "images/inventoryimages/opalpreciousgem.xml"
local SORT_ICON_TEX = "opalpreciousgem.tex"

local HslotOfficialScroll = Class(Widget, function(self, owner, container_widget, container)
    Widget._ctor(self, "HslotOfficialScroll")
    self.owner = owner
    self.cw = container_widget
    self.container = container

    -- 挂载点：和 HslotVaultList 一样挂 hslot_vault_root（HUD 缩放链统一）
    local root = nil
    if ThePlayer ~= nil and ThePlayer.HUD ~= nil and ThePlayer.HUD.controls ~= nil then
        root = ThePlayer.HUD.controls.hslot_vault_root or ThePlayer.HUD.controls.containerroot
    end
    self.parent_root = root or (ThePlayer ~= nil and ThePlayer.HUD) or container_widget.parent
    if self.parent_root ~= nil then
        self.parent_root:AddChild(self)
    end

    -- 底框（纯装饰，用 global_redux 的通用框）
    self.bg = self:AddChild(Image("images/global.xml", "square.tex"))
    self.bg:SetTint(0.35, 0.55, 0.95, 0.85)
    self.bg:ScaleToSize(GRID_W + 40, GRID_H + 92)
    self.bg:SetPosition(0, -18, 0)

    -- 滚动裁剪根：只显示 6 行
    self.scrollroot = self:AddChild(Widget("hslot_scrollroot"))
    self.scrollroot:SetScissor(-GRID_W / 2, -GRID_H / 2, GRID_W, GRID_H)
    self.listroot = self.scrollroot:AddChild(Widget("hslot_listroot"))

    -- 把官方 160 个 InvSlot 改挂进 listroot，坐标改成 10 列 × 16 行
    self.scroll_offset = 0
    self:_RelayoutSlots()

    -- 底部两按钮：整理（走官方 buttoninfo.fn）+ 关闭（走 toggle_blue RPC）
    self.sortbtn = self:AddChild(ImageButton("images/ui.xml", "button_small.tex",
        "button_small_over.tex", "button_small_disabled.tex"))
    self.sortbtn.image:SetScale(0.8)
    self.sortbtn:SetPosition(-70, -GRID_H / 2 - 34, 0)
    self.sortbtn:SetText("整理")
    self.sortbtn:SetFont(BUTTONFONT)
    self.sortbtn:SetTextSize(24)
    self.sortbtn:SetOnClick(function()
        local inst = self.container
        local widget_cfg = inst ~= nil and inst.replica ~= nil and inst.replica.container ~= nil
            and inst.replica.container:GetWidget() or nil
        local fn = widget_cfg ~= nil and widget_cfg.buttoninfo ~= nil and widget_cfg.buttoninfo.fn or nil
        if fn ~= nil and inst ~= nil and self.owner ~= nil then
            fn(inst, self.owner)
        end
    end)

    self.closebtn = self:AddChild(ImageButton("images/ui.xml", "button_small.tex",
        "button_small_over.tex", "button_small_disabled.tex"))
    self.closebtn.image:SetScale(0.8)
    self.closebtn:SetPosition(70, -GRID_H / 2 - 34, 0)
    self.closebtn:SetText("关闭")
    self.closebtn:SetFont(BUTTONFONT)
    self.closebtn:SetTextSize(24)
    self.closebtn:SetOnClick(function()
        SendModRPCToServer(MOD_RPC["hslot_pocket"]["toggle_blue"])
    end)

    -- 滚轮滚动（只在鼠标位于面板内时吞事件）
    -- ⚠️ strict 模式下 require 加载的 widget 文件里没有 GLOBAL 这个 upvalue
    -- （GLOBAL 只存在于 modmain 的 env），滚轮常量直接用游戏全局名。
    self._wheel_up = TheInput:AddControlHandler(CONTROL_SCROLLBACK, function()
        if self:_IsMouseOver() then self:_Scroll(1) end
    end)
    self._wheel_down = TheInput:AddControlHandler(CONTROL_SCROLLFWD, function()
        if self:_IsMouseOver() then self:_Scroll(-1) end
    end)

    -- ⚠️ 不要 StartUpdating()：FrontEnd 每帧会调 k:OnUpdate(dt)，
    -- 本面板纯事件驱动（滚轮 handler 直接 SetPosition），没有 OnUpdate → 崩
    -- scripts/frontend.lua:894 attempt to call method 'OnUpdate' (a nil value)。
end)

function HslotOfficialScroll:_RelayoutSlots()
    local inv = self.cw ~= nil and self.cw.inv or nil
    if inv == nil then return end
    for slot_i, slot in pairs(inv) do
        if slot ~= nil and slot.SetScale ~= nil then
            -- 改挂：AddChild 会自动从原 parent（官方 ContainerWidget）移除
            self.listroot:AddChild(slot)
            slot:SetScale(SLOT_SCALE)
            local col = (slot_i - 1) % COLS
            local row = math.floor((slot_i - 1) / COLS)
            slot:SetPosition((col - (COLS - 1) / 2) * CELL, ((TOTAL_ROWS - 1) / 2 - row) * CELL, 0)
        end
    end
end

function HslotOfficialScroll:_Scroll(dir)
    local max_rows = math.max(0, TOTAL_ROWS - ROWS)
    local new_offset = math.max(0, math.min(max_rows, self.scroll_offset + dir))
    if new_offset == self.scroll_offset then return end
    self.scroll_offset = new_offset
    self.listroot:SetPosition(0, new_offset * CELL, 0)
end

function HslotOfficialScroll:_IsMouseOver()
    local wp = self:GetWorldPosition()
    local m = TheInput:GetScreenPosition()
    return math.abs(m.x - wp.x) <= GRID_W / 2 + 20
        and math.abs(m.y - (wp.y - 10)) <= GRID_H / 2 + 60
end

function HslotOfficialScroll:OnDestroy()
    if self._wheel_up ~= nil then self._wheel_up:Remove() self._wheel_up = nil end
    if self._wheel_down ~= nil then self._wheel_down:Remove() self._wheel_down = nil end
    -- 官方 Close() 会 Kill self.inv 里的 slot（已改挂到 listroot，Kill 仍作用于对象本身）
    self.listroot = nil
    self.cw = nil
    self.container = nil
end

return HslotOfficialScroll
