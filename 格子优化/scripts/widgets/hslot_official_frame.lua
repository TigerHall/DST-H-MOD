-- 蓝眼官方 160 格的外框 UI：背景框 + 顶部容量统计 + 底部两按钮（整理 / 关闭）。
-- ⭐ 5.5.3：只做装饰，不碰官方格子本身——格子仍是官方 ContainerWidget.inv，
-- 右键查看 / Shift 转移 / 制作材料 / 飞入动画全部保持原生。
-- 挂载层级（由 modmain 负责）：frame 沉到格子下 → 官方格子 → info / 按钮浮在格子上。
--
-- ⚠️ require 加载的 widget 文件里不能用 GLOBAL. 前缀（strict 模式未声明）；
--    按钮回调由 modmain 传入，本文件不碰任何 mod RPC。

local Text = require("widgets/text")
local ImageButton = require("widgets/imagebutton")
local NineSlice = require("widgets/nineslice")

local ICON_CHEST = "\243\176\128\130"     -- 宝箱 U+F0002
local ICON_BACKPACK = "\243\176\128\158"  -- 背包 U+F001E：整理
local ICON_WORMHOLE = "\243\176\128\175"  -- 虫洞 U+F002F：关闭

-- ⚠️ 5.5.3 修复：TEMPLATES.RectangleWindow 内部把 sizeY clamp 到 620，
-- 罩不住 16 行格子（实测只覆盖一小条）。改用 NineSlice 直接 SetSize，无 clamp。
-- 官方格子 widget 局部坐标（ContainerWidget 自带 scale 0.6）：
-- 10 列 × 16 行、间距 75 → x ±337.5、y ±562.5，格子本身再占约 ±30；
-- 外框四周留边距、底部再留按钮区。这些是**局部坐标**，不额外缩放。
local FRAME_W = 780
local FRAME_H = 1380
local FRAME_Y = -60

local BUTTON_W, BUTTON_H = 190, 70   -- 乘 widget 0.6 后屏幕约 114×42
local SORT_X, CLOSE_X = -140, 140
local BOTTOM_Y = -640

local function MakeButton(icon, x, cb)
    local btn = ImageButton(
        "images/global_redux.xml",
        "button_carny_long_normal.tex",
        "button_carny_long_hover.tex",
        "button_carny_long_disabled.tex",
        "button_carny_long_down.tex"
    )
    btn.scale_on_focus = false
    btn:ForceImageSize(BUTTON_W, BUTTON_H)
    btn:SetText(icon)
    btn:SetTextSize(44)
    btn:SetPosition(x, BOTTOM_Y)
    btn:SetOnClick(cb)
    return btn
end

local function MakeHslotOfficialFrame(on_sort, on_close)
    -- 和三色面板同款贴图，九宫格拉伸到任意尺寸（不受 RectangleWindow 的 clamp）
    local frame = NineSlice("images/dialogrect_9slice.xml")
    frame:SetSize(FRAME_W, FRAME_H)
    frame:SetPosition(0, FRAME_Y)
    frame.mid_center:SetTint(0.28, 0.52, 0.95, 0.30) -- 蓝宝石色半透明底

    local info = Text(NEWFONT_OUTLINE, 40, "")
    info:SetRegionSize(300, 60)
    info:SetHAlign(ANCHOR_RIGHT)
    info:SetPosition(340, 590)
    info:SetClickable(false)
    info:SetString(string.format("%s %d/%d", ICON_CHEST, 0, 160))

    local parts = {
        frame = frame,
        info = info,
        btn_sort = MakeButton(ICON_BACKPACK, SORT_X, on_sort),
        btn_close = MakeButton(ICON_WORMHOLE, CLOSE_X, on_close),
    }
    function parts:SetCount(used, total)
        self.info:SetString(string.format("%s %d/%d", ICON_CHEST, used, total or 160))
    end
    return parts
end

return MakeHslotOfficialFrame
