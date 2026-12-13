-- 中英双语支持
local function en_zh(en, zh)
  return (locale == "zh" or locale == "zhr" or locale == "zht") and zh or en
end

-- 开关配置函数（中英文）
local function addConfig(
    name,
    label_en, label_zh,
    default,
    hover_en, hover_zh,
    on_hover_en, on_hover_zh,
    off_hover_en, off_hover_zh)
  return {
    name = name,
    label = en_zh(label_en, label_zh),
    hover = en_zh(hover_en, hover_zh),
    options = {
      {
        description = en_zh("On", "开启"),
        data = true,
        hover = en_zh(on_hover_en, on_hover_zh)
      },
      {
        description = en_zh("Off", "禁用"),
        data = false,
        hover = en_zh(off_hover_en, off_hover_zh)
      }
    },
    default = default
  }
end

-- 添加分段标题（标题文本直接通过en_zh传入）
local function addTitle(title_en, title_zh)
  return {
    name = en_zh(title_en, title_zh):upper(),
    label = en_zh(title_en, title_zh),
    hover = nil,
    options = {
      { description = "", data = 0 }
    },
    default = 0,
    tags = { "ignore" }
  }
end

--  基础信息
name = en_zh("HSee", "HSee 查看器")
version = "1.0"

-- 动态版本号展示
local ver_line = "V" .. version .. "\n"
local en_desc = ver_line .. [[
󰀅 Right-click a target to inspect its items
󰀞 5x5 container: gear row + inventory slots
󰀮 Drag to take or give, synced both ways
󰀫 Item icon glows with a breathing rainbow
All features can be toggled individually 󰀏
]]
local zh_desc = ver_line .. [[
󰀅 右键目标查看其装备与物品
󰀞 5×5 容器：首行装备，其余物品栏
󰀮 拖拽取放，与目标双向实时同步
󰀫 物品图标带彩色呼吸光
所有功能均可单独开关 󰀏
]]
description = en_zh(en_desc, zh_desc)
author = "hehu"

api_version = 10
dst_compatible = true
all_clients_require_mod = true

icon_atlas = "modicon.xml"
icon = "modicon.tex"

server_filter_tags = { "hsee", "查看器" }

configuration_options = {
  -- 基础配置项
  addTitle("󰀯Basic Function Configurations", "󰀯基本功能"),
  addConfig(
    "hsee_enable",
    "HSee Item Enable Switch", "󰀯HSee物品启用开关",
    true,
    "Control whether to enable the HSee viewing item", "󰀭控制是否启用HSee查看器物品",
    "Enabled: HSee can be crafted with Science Machine", "☀已开启：HSee可在科学二本中制作",
    "Disabled: HSee recipe is hidden", "☁已禁用：HSee配方隐藏"
  ),
}
