local function en_zh(en, zh)
  return (locale == "zh" or locale == "zhr" or locale == "zht") and zh or en
end

name = en_zh("H-Pond", "H-生态缸")
version = "0.9.47"

local ver_line = "V" .. version .. "\n"
local en_desc = ver_line .. [[
󰀅 Raise fish in hot spring
󰀂 Official creatures, zero resize
]]
local zh_desc = ver_line .. [[
󰀅 温泉可圈养鱼虾鳗
󰀂 官方生物原样入住
]]
description = en_zh(en_desc, zh_desc)

author = "hehu"
api_version = 10
dst_compatible = true
all_clients_require_mod = true
server_only_mod = false

icon_atlas = "modicon.xml"
icon = "modicon.tex"

server_filter_tags = { "pond", "生态缸" }

configuration_options = {}
