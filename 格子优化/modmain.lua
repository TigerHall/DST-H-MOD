-- 环境设置 使用全局变量
GLOBAL.setmetatable(env, { __index = function(t, k) return GLOBAL.rawget(GLOBAL, k) end })


-- 获取配置项（统一管理配置变量）
local config = {
  -- 腐败/保鲜配置
  preserve_settings = GetModConfigData("preserve_settings"),
  -- 无限堆叠配置
  infinite_stack = GetModConfigData("infinite_stack"),
  -- 强化配置
  pet_strong = GetModConfigData("pet_strong"),
  -- 月眼配置
  moonrockcrater_teleport = GetModConfigData("moonrockcrater_teleport"),
  -- ⭐ 地图官方同款传送动效（标记+吸附+右键单击），与双击传送分离
  map_teleport_fx = GetModConfigData("map_teleport_fx"),
  colormooneye_toggle = GetModConfigData("colormooneye_toggle"),
  mooneye_map_reveal = GetModConfigData("mooneye_map_reveal"),
  -- 眼骨/星空/月眼自动收集（⭐ 4.9.2：合并为单一选项，0=三类全部禁用）
  item_trade_function = GetModConfigData("item_trade_function"),
  auto_collect_range = GetModConfigData("auto_collect_range"), -- 0=三类全部不自动收集
  -- 自动修复配置
  repair_to_full = GetModConfigData("repair_to_full"),
  -- 定时整理配置
  auto_sort_repair = GetModConfigData("auto_sort_repair"),
  -- 快捷键：H 开关蓝月眼空间
  pocket_hotkey = GetModConfigData("pocket_hotkey"),
  -- 切斯特轮盘：HUD 小图标点开六色月眼空间开关
  chester_dial = GetModConfigData("chester_dial"),
  moon_eye_unlock = GetModConfigData("moon_eye_unlock"),
  -- 兼容排查用的诊断日志
  vault_debug = GetModConfigData("vault_debug"),
}

-- ═══════════════════════════════════════════════════════
-- 持久化数据：地图揭示记录（防止重上游戏重复触发）
-- 纯 Lua 字符串序列化，不依赖 json/DataDumper/RunInSandbox
-- ═══════════════════════════════════════════════════════
local REVEALED_DATA = {} -- [userid][key] = true
local REVEALED_SAVE_KEY = "hslot_mooneye_revealed"

-- 序列化格式："uid1=k1,k2|uid2=k1,k2"（纯 Lua 操作，无外部依赖）
local function SerializeRevealed(t)
  local parts = {}
  for uid, keys in pairs(t) do
    local kp = {}
    for k in pairs(keys) do
      table.insert(kp, k)
    end
    table.insert(parts, uid .. "=" .. table.concat(kp, ","))
  end
  return table.concat(parts, "|")
end

local function DeserializeRevealed(str)
  local t = {}
  for entry in str:gmatch("([^|]+)") do
    local uid, keys_str = entry:match("([^=]+)=(.+)")
    if uid and keys_str then
      t[uid] = {}
      for k in keys_str:gmatch("([^,]+)") do
        t[uid][k] = true
      end
    end
  end
  return t
end

local function SaveRevealedData()
  if not TheWorld then return end
  local str = SerializeRevealed(REVEALED_DATA)
  TheSim:SetPersistentString(REVEALED_SAVE_KEY, str, true)
end

local function LoadRevealedData()
  TheSim:GetPersistentString(REVEALED_SAVE_KEY, function(success, str)
    if success and str and #str > 0 then
      local loaded = DeserializeRevealed(str)
      -- 合并到当前内存（避免异步覆盖同时写入）
      for uid, keys in pairs(loaded) do
        REVEALED_DATA[uid] = REVEALED_DATA[uid] or {}
        for k in pairs(keys) do
          REVEALED_DATA[uid][k] = true
        end
      end
    end
  end)
end

-- 世界初始化后加载存档
AddPrefabPostInit("world", function(inst)
  if not TheWorld.ismastersim then return end
  inst:DoTaskInTime(0, LoadRevealedData)
end)

-- ═══════════════════════════════════════════════════════════════
-- 月眼解锁存档（服务端权威）：[userid][container_key] = true
-- 跟世界存档走（照搬上面 REVEALED_DATA 范式）；配置关时不读写、不删记录。
-- ═══════════════════════════════════════════════════════════════
local UNLOCK_DATA = {}           -- [userid][key] = true
local unlock_data_loaded = false -- 全量存盘前必须等 LoadUnlockData 合并完，否则会抹掉旧记录
local UNLOCK_SAVE_KEY = "hslot_mooneye_unlocked"

-- container_key → 月眼 prefab（tex 名即 prefab 名，官方 scrapbookdata 确认）
local KEY_TO_PREFAB = {
  hslot = "bluemooneye",
  rabbitkinghorn = "greenmooneye",
  orange_fish = "orangemooneye",
  yellow_fish = "yellowmooneye",
  purple_fish = "purplemooneye",
  shadow = "redmooneye",
}
-- ⭐ 4.6.1：持有任一「彩虹系」物品 → 直接解锁全部六个月眼空间（切斯特全 UI）。
--    与 hcane 的 GEM_ALL_UNLOCK_PREFABS 对齐：彩虹宝石/虹彩法杖/不朽宝石。
--    opalstaff=官方虹彩法杖（staff.lua:309）；opalpreciousgem=彩虹宝石；immortal_gem=自定义/第三方。
local ALL_UNLOCK_PREFABS = { "opalpreciousgem", "opalstaff", "immortal_gem" }

local function SerializeUnlock(t)
  local parts = {}
  for uid, keys in pairs(t) do
    local kp = {}
    for k in pairs(keys) do table.insert(kp, k) end
    table.insert(parts, uid .. "=" .. table.concat(kp, ","))
  end
  return table.concat(parts, "|")
end

local function DeserializeUnlock(str)
  local t = {}
  for entry in str:gmatch("([^|]+)") do
    local uid, keys_str = entry:match("([^=]+)=(.+)")
    if uid and keys_str then
      t[uid] = {}
      for k in keys_str:gmatch("([^,]+)") do t[uid][k] = true end
    end
  end
  return t
end

local function SaveUnlockData()
  if not TheWorld then return end
  TheSim:SetPersistentString(UNLOCK_SAVE_KEY, SerializeUnlock(UNLOCK_DATA), true)
end

local UnlockedKeysString -- 前置声明：LoadUnlockData 回调里要用（定义在下方）
local SyncUnlockToClient -- 前置声明：LoadUnlockData 回调里要用（定义在下方 186 行）
local ScanUnlockAll      -- ⭐ 4.6.2 前置声明：存档加载完回调里要触发统一扫描（定义在下方 915 行）

local function LoadUnlockData()
  TheSim:GetPersistentString(UNLOCK_SAVE_KEY, function(success, str)
    if success and str and #str > 0 then
      local loaded = DeserializeUnlock(str)
      for uid, keys in pairs(loaded) do
        UNLOCK_DATA[uid] = UNLOCK_DATA[uid] or {}
        for k in pairs(keys) do UNLOCK_DATA[uid][k] = true end
      end
    end
    -- ⭐ 标记"旧记录已并入内存"：自动解锁的 SaveUnlockData 是全量覆盖写，
    --    必须等这一刻之后才允许写盘，否则慢盘/冷启动时旧 key/其他玩家记录会被抹掉。
    unlock_data_loaded = true
    -- 存档加载完，给在线玩家重新同步（玩家 postinit 的同步可能早于这里）
    -- ⚠️ TheNet 没有 GetAllPlayers（审查确认）；服务端用全局 AllPlayers 遍历玩家实体
    if AllPlayers ~= nil then
      for _, player in pairs(AllPlayers) do
        if player ~= nil and player:IsValid() then
          -- ⭐ 用带重试的 SyncUnlockToClient（不要直接 set netvar）：
          --    存档加载回调时 classified 可能还没就绪，直接 set 会静默丢失。
          SyncUnlockToClient(player)
          -- ⭐ 4.6.2：重新进入存档也走统一扫描（彩虹全解锁 + 逐月眼），逻辑只此一份。
          --    此时 unlock_data_loaded 刚置 true，ScanUnlockAll 内部门禁直接放行。
          if ScanUnlockAll ~= nil then ScanUnlockAll(player) end
        end
      end
    end
  end)
end

local function IsUnlocked(uid, key)
  if not config.moon_eye_unlock then return true end -- 配置关=全解锁（但存档记录保留）
  return uid ~= nil and UNLOCK_DATA[uid] ~= nil and UNLOCK_DATA[uid][key] == true
end

-- 序列化某玩家已解锁的 key 串（给 netvar 同步用，格式 "key1,key2"）
UnlockedKeysString = function(uid)
  local keys = UNLOCK_DATA[uid]
  if keys == nil then return "" end
  local list = {}
  for k in pairs(keys) do table.insert(list, k) end
  return table.concat(list, ",")
end

-- 世界初始化后加载解锁存档（放在本模块定义之后，避免前置引用）
AddPrefabPostInit("world", function(inst)
  if not TheWorld.ismastersim then return end
  inst:DoTaskInTime(0, LoadUnlockData) -- 始终加载（配置关时也不删记录）
end)

-- 服务端：把某玩家解锁状态推送到其 player_classified netvar
SyncUnlockToClient = function(player, retry)
  -- 始终同步存档记录（即使配置关），客户端按 config 决定显示；
  -- 这样配置关→开时无需重开也能拿到之前的解锁记录。
  if player == nil or not player:IsValid() then return end
  local classified = player.player_classified
  -- ⚠️ 关键：玩家 postinit 的 DoTaskInTime(0) 可能早于 player_classified 关联，
  --    此时 classified/_hslot_unlock 为 nil。旧代码直接 return 且【不重试】→ 客户端 netvar 永远空，
  --    而服务端 UNLOCK_DATA 有记录 → 客户端点灰眼发 unlock RPC 被服务端"已解锁"忽略 → 死锁。
  --    延迟重试直到 netvar 就绪，保证服务端状态一定能推到客户端。
  if classified == nil or classified._hslot_unlock == nil then
    local tries = retry or 0
    if tries < 30 then -- 最多约 1 秒（30 帧），防止玩家异常时无限重试
      player:DoTaskInTime(0.033, function()
        if player:IsValid() then SyncUnlockToClient(player, tries + 1) end
      end)
    end
    return
  end
  classified._hslot_unlock:set(UnlockedKeysString(player.userid))
end

-- ===== 控制台命令：清空月眼解锁存档（测试/重置用）=====
-- 用法：打开控制台（~键），输入 c_hslot_reset_unlock()
-- 作用：删存档 + 清内存 + 立即同步给所有在线玩家（月眼马上变灰，无需重开）
GLOBAL.c_hslot_reset_unlock = function()
  if not TheWorld.ismastersim then
    print("[hslot][unlock] reset: not host/server, ignore")
    return
  end
  TheSim:SetPersistentString(UNLOCK_SAVE_KEY, "", false)
  for uid in pairs(UNLOCK_DATA) do UNLOCK_DATA[uid] = nil end
  if AllPlayers ~= nil then
    for _, player in pairs(AllPlayers) do
      if player ~= nil and player:IsValid() then SyncUnlockToClient(player) end
    end
  end
  print("[hslot][unlock] RESET DONE - all moon eyes locked again")
end

-- 诊断命令：一次性打印解锁/扫描/容器状态（排查"新存档点不开、扫描不了"）
GLOBAL.c_hslot_unlock_status = function()
  if not TheWorld.ismastersim then
    print("[hslot][diag] not host/server, ignore"); return
  end
  local p = ThePlayer
  if p == nil or not p:IsValid() then
    print("[hslot][diag] ThePlayer nil"); return
  end
  local uid = p.userid
  print("[hslot][diag] config.moon_eye_unlock=" .. tostring(config.moon_eye_unlock)
    .. " userid=" .. tostring(uid))
  local keys = UNLOCK_DATA[uid]
  local owned = {}
  if keys ~= nil then for k in pairs(keys) do table.insert(owned, k) end end
  print("[hslot][diag] UNLOCK_DATA keys=" .. table.concat(owned, ","))
  local cls = p.player_classified
  print("[hslot][diag] netvar=" ..
    tostring(cls ~= nil and cls._hslot_unlock ~= nil and cls._hslot_unlock:value() or "nil"))
  -- 玩家身上有没有月眼（扫描判据）
  local found = {}
  if p.components.inventory ~= nil then
    local seen = {}
    for key, prefab in pairs(KEY_TO_PREFAB) do
      if not seen[prefab] then
        seen[prefab] = true
        if p.components.inventory:FindItem(function(it) return it ~= nil and it.prefab == prefab end) ~= nil then
          table.insert(found, key)
        end
      end
    end
  end
  print("[hslot][diag] inventory mooneye=" .. (table.concat(found, ",") ~= "" and table.concat(found, ",") or "(none)"))
  -- 四色容器是否注册到世界
  local reg = {}
  for _, k in ipairs({ "hslot", "purple_fish", "orange_fish", "yellow_fish" }) do
    table.insert(reg, k .. "=" .. tostring(TheWorld:GetPocketDimensionContainer(k) ~= nil))
  end
  print("[hslot][diag] containers " .. table.concat(reg, " "))
end

-- 说话提示：背包图标 + 物品显示名（自动中英文）+ 灯泡图标
local ICON_BACKPACK = "\243\176\128\158"
local ICON_BULB = "\243\176\128\143"
local ICON_RMB = "\238\132\129" -- 鼠标右键字形（U+E101，strings.lua:1236）

-- 取月眼显示名（临时 SpawnPrefab，自动适配语言）
local function MoonEyeDisplayName(prefab)
  local tmp = SpawnPrefab(prefab)
  if tmp == nil then return prefab end
  local name = tmp:GetDisplayName() or prefab
  tmp:Remove()
  return name
end

-- 解锁成功：玩家说「月眼名 + 三个灯泡」
local function SayUnlockSuccess(player, key)
  if player == nil or not player:IsValid() then return end
  local prefab = KEY_TO_PREFAB[key]
  if prefab == nil then return end
  local name = MoonEyeDisplayName(prefab)
  if player.components.talker ~= nil then
    player.components.talker:Say(name .. " " .. ICON_BULB .. ICON_BULB .. ICON_BULB)
  end
end

local function SayNeedMoonEye(player, key)
  if player == nil or not player:IsValid() then return end
  local prefab = KEY_TO_PREFAB[key]
  if prefab == nil then return end
  local name = MoonEyeDisplayName(prefab)
  if player.components.talker ~= nil then
    -- 右键图标 + 月眼名（提示玩家：要解锁需右键检查对应的月眼实物）
    player.components.talker:Say(ICON_RMB .. " " .. name)
  end
end

-- netvar 挂载：player_classified 两端都要建，否则 netvar 不存在
AddPrefabPostInit("player_classified", function(inst)
  -- ⚠️ 只在这里建 netvar；客户端的 dirty 监听改由 widget 直接挂在【自己的 classified】上
  --    （见 hslot_chester_dial.lua BindUnlockListener），不再经过 ThePlayer 中转——
  --    中转的 me.player_classified ~= inst 判断在客户端引用不一致时会永远跳过，导致 UI 不刷新。
  inst._hslot_unlock = GLOBAL.net_string(inst.GUID, "_hslot_unlock", "hslotUnlockDirty")

  -- 地图传送成功信号（one-shot）：服务端传送成功后 push，客户端收到后关地图。
  -- net_event 专用于一次性触发（netvars.lua:75-99），每次 push 都会触发（内部 set_local+set）。
  inst._hslot_teleport_ok = GLOBAL.net_event(inst.GUID, "hslotTeleportSuccess")

  -- ⚠️ 监听必须两端都注册（对齐官方 RegisterNetListeners_common）：
  --    listen server（自己开房）ismastersim=true，若放在 not ismastersim 分支会漏掉主机 → 传送成功地图不关。
  --    专用服服务端 ThePlayer==nil，下面的判空会自然跳过，无害。
  inst:ListenForEvent("hslotTeleportSuccess", function()
    -- 所有玩家的 classified 都复制到本地，只处理【本地玩家】的（别人传送不该关自己地图）
    local owner = ThePlayer
    if owner == nil or owner.player_classified ~= inst then return end
    if owner.HUD ~= nil and owner.HUD:IsMapScreenOpen() then
      owner.HUD.controls:HideMap() -- 官方 playerhud.lua:547 / controls.lua:990
    end
  end)
end)

-- 玩家进入世界时（服务端）推送一次已解锁记录
-- ⚠️ playeractivated 事件是推给 world 的（官方 clock/caveweather 都从 world 监听），
--    所以直接在 player postinit 里延迟同步，不走事件。
AddPrefabPostInit("player", function(inst)
  if not TheWorld.ismastersim then return end
  inst:DoTaskInTime(0, function()
    if inst:IsValid() then SyncUnlockToClient(inst) end
  end)
end)

-- 月眼地图传送的 UI 字符串
GLOBAL.STRINGS.ACTIONS.TELEPORT_MOONEYE = "传送至此地"

-- 实体/特效引用
PrefabFiles = {
  "hslot_container",
}

-- 注册动画资源（放在 modmain.lua 开头）
Assets = {
  -- 官方 vault_orb 地图旋转光环动画（鼠标悬停高亮用，见 MapScreen hook）
  -- 官方 telebase.lua:6-7 也声明了这两个，重复声明引擎会去重，安全。
  Asset("ANIM", "anim/vaultorbdestination.zip"),
  Asset("MINIMAP_IMAGE", "vaultorbdestination_icon"),
  -- 切斯特月眼轮盘：复用官方切斯特【实体】动画（prefabs/chester.lua:7-8 同款，重复声明安全）
  Asset("ANIM", "anim/chester.zip"),
  Asset("ANIM", "anim/chester_build.zip"),
}


-- 物品交换映射表
-- 格式1：["输入"] = "输出"                   -- 1个换1个
-- 格式2：["输入"] = { "甲", "乙" }            -- 1个换各1个（甲×1 + 乙×1）
-- 注意：给一堆（如5个石头）= 每份各5个（甲×5 + 乙×5），不支持不等份
local TRADE_MAPPING = {
  -- 绝望石 → 彩虹宝石 → 启迪碎片 → 七色宝石
  ["dreadstone"]               = "opalpreciousgem",
  ["opalpreciousgem"]          = "alterguardianhatshard",
  ["alterguardianhatshard"]    = { "yellowgem", "orangegem", "greengem", "purplegem", "redgem", "bluegem" },
  -- 骨片 → 犬牙 → 一角鲸角
  ["boneshard"]                = "houndstooth",
  ["houndstooth"]              = "gnarwail_horn",
  -- 海象牙 → 克劳斯钥匙
  ["walrus_tusk"]              = "klaussackkey",
  -- 龙鳞 → 古树种子
  ["dragon_scales"]            = "ancienttree_seed",
  -- 树汁酱 → 猴王冠
  ["treegrowthsolution"]       = "monkey_mediumhat",
  -- 花瓣 → 暗红花瓣
  ["petals"]                   = "petals_evil",
  -- 海带 → 公牛海带茎
  ["kelp"]                     = "bullkelp_root",

  -- 蝴蝶 → 黄油
  ["butterfly"]                = "butter",

  -- 石果 →岩石 → 燧石 → 硝石 → 大理石 → 月岩 → 盐晶
  ["rock_avocado_fruit"]       = "rocks",
  ["rocks"]                    = "flint",
  ["flint"]                    = "nitre",
  ["nitre"]                    = "marble",
  ["marble"]                   = "moonrocknugget",
  ["moonrocknugget"]           = "saltrock",

  -- 干海带 → 黄金 → 齿轮
  ["kelp_dried"]               = "goldnugget",
  ["goldnugget"]               = "gears",

  -- 灰烬 → 月亮碎片 → 空瓶子 → 瓶中信
  ["ash"]                      = "moonglass",
  ["moonglass"]                = "messagebottleempty",
  ["messagebottleempty"]       = "messagebottle",

  -- 腐烂物 → 粪肥 → 鸟粪 → 腐烂鸟蛋
  ["spoiled_food"]             = "poop",
  ["poop"]                     = "guano",
  ["guano"]                    = "rottenegg",

  -- 无花果 → 格罗姆粘液 → 嗡嗡肥料 → 受潮营养砖
  ["fig"]                      = "glommerfuel",
  ["glommerfuel"]              = "mosquitofertilizer",
  ["mosquitofertilizer"]       = "wx78_foodbrick",

  -- 怪物肉 → 肉 → 猪皮 → 兔绒 → 毛丛 → 兔子
  ["monstermeat"]              = "meat",
  ["meat"]                     = "pigskin",
  ["pigskin"]                  = "manrabbit_tail",
  ["manrabbit_tail"]           = "furtuft",
  ["furtuft"]                  = "rabbit",

  -- 棕榈松果树鳞片 → 棕榈松果树芽
  ["palmcone_scale"]           = "palmcone_seed",
  -- 香蕉 → 香蕉丛
  ["cave_banana"]              = "dug_bananabush",
  -- 荧光果 → 球状光虫
  ["lightbulb"]                = "lightflier",

  -- 种子 → 外壳碎片 → 发光蟹
  ["seeds"]                    = "slurtle_shellpieces",
  ["slurtle_shellpieces"]      = "lightcrab",

  -- 勋章少肝点
  -- 格罗姆精华 → 时空碎片 → 时空灵石 → 时空宝石 → 暗影魔法石 → 本源精华
  ["medal_glommer_essence"]    = "medal_time_slider",
  ["medal_time_slider"]        = "medal_spacetime_lingshi",
  ["medal_spacetime_lingshi"]  = "medal_space_gem",
  ["medal_space_gem"]          = "medal_shadow_magic_stone",
  ["medal_shadow_magic_stone"] = "medal_origin_essence",

  -- 曼德拉果 → 杂草/曼德拉/不朽/包果种子
  ["mandrakeberry"]            = { "mandrake_seeds", "medal_weed_seeds", "immortal_fruit_seed", "medal_gift_fruit_seed" },

  -- 血汗钱 → 弯曲的叉子
  ["toil_money"]               = "trinket_17",

  -- 遗失的藏宝图 → 全部 trinket（1-31）
  ["medal_loss_treasure_map"]  = { "trinket_1", "trinket_2", "trinket_3", "trinket_4", "trinket_5",
    "trinket_6", "trinket_7", "trinket_8", "trinket_9", "trinket_10",
    "trinket_11", "trinket_12", "trinket_13", "trinket_14", "trinket_15",
    "trinket_16", "trinket_17", "trinket_18", "trinket_19", "trinket_20",
    "trinket_21", "trinket_22", "trinket_23", "trinket_24", "trinket_25",
    "trinket_26", "trinket_27", "trinket_28", "trinket_29", "trinket_30",
    "trinket_31" },

  -- 食人花手杖 → 吞噬法杖 → 流星法杖
  ["lureplant_rod"]            = "devour_staff",
  ["devour_staff"]             = "meteor_staff",
  -- 淘气铃铛 → 瓶装灵魂 → 瓶装月光
  ["medal_naughtybell"]        = "bottled_soul",
  ["bottled_soul"]             = "bottled_moonlight",
  -- 血糖 → 黑暗血糖
  ["spice_blood_sugar"]        = "spice_rage_blood_sugar",
}

-- ⭐ 5.0.2：批量交易 = 整摞一次兑换（40 石头 → 40 燧石，不是一个个点）
-- 官方 ACTIONS.GIVE 只在 trader:IsAcceptingStacks() 为真时才把整摞 stacksize
-- 作为 count 传给 AcceptGift；这里再加一层 AcceptGift hook 强制 count=stacksize，
-- 避免任何绕过该 action 的给予路径退化成一次换一个。
local function OnGivenItem(inst, giver, item, count)
  if not giver or not giver.components.inventory then return end

  local mapping = TRADE_MAPPING[item.prefab]
  if not mapping then return end

  local trade_count = count or (item.components.stackable and item.components.stackable.stacksize or 1)

  -- 解析输出列表：支持单字符串或数组
  local output_list = {}
  if type(mapping) == "string" then
    output_list = { mapping }
  elseif type(mapping) == "table" then
    output_list = mapping
  else
    return
  end

  -- 按堆叠数量生成每个输出
  for i = 1, trade_count do
    for _, prefab in ipairs(output_list) do
      local reward = SpawnPrefab(prefab)
      if reward then
        giver.components.inventory:GiveItem(reward, nil, giver:GetPosition())
      end
    end
  end

  -- 交易提示
  if giver.components.talker then
    local names = {}
    for _, prefab in ipairs(output_list) do
      local r = SpawnPrefab(prefab)
      if r then
        table.insert(names, r:GetDisplayName())
        r:Remove()
      end
    end
    giver.components.talker:Say("󰀧 " .. tostring(trade_count) .. "×" .. item:GetDisplayName() .. " 󰀩 " .. table.concat(names, "+"))
  end
end

-- 通用挂载交易组件函数（简化重复代码）
local function AddTradeComponent(inst)
  inst:AddComponent("trader")
  inst.components.trader:SetAcceptStacks()
  inst.components.trader.acceptnontradable = true
  -- 简化验证逻辑：直接内联，省去单独函数
  inst.components.trader:SetAbleToAcceptTest(function(inst, item)
    return item ~= nil and TRADE_MAPPING[item.prefab] ~= nil
  end)
  inst.components.trader.onaccept = OnGivenItem

  -- 双保险：无论哪条给予路径传来的 count，都按整摞兑换
  local oldAcceptGift = inst.components.trader.AcceptGift
  inst.components.trader.AcceptGift = function(self, giver, item, count)
    if item ~= nil and item.components.stackable ~= nil then
      local stacksize = item.components.stackable.stacksize
      if stacksize and stacksize > 1 then count = stacksize end
    end
    return oldAcceptGift(self, giver, item, count)
  end
end

-- 定义自动收集函数（target_key 缺省=兔洞，眼骨/星空走默认；月眼传各自空间 key）
-- ⭐ 4.8.1：月眼自带 donotautopick 标签（官方 mooneye.lua），已在排除列表里 → 不会自收/互收
local function AutoCollectItems(inst, target_key)
  local target = target_key or "rabbitkinghorn"
  local collect_range = config.auto_collect_range or 10.6
  -- 查找收集器周围范围内的可拾取物品
  local x, y, z = inst.Transform:GetWorldPosition()
  local items = TheSim:FindEntities(x, y, z, collect_range,
    { "_inventoryitem" },                                                           -- 包含标签
    { "INLIMBO", "NOCLICK", "catchable", "fire", "irreplaceable", "donotautopick" } -- 排除标签
  )

  -- 标记是否成功收集了物品（用于控制特效只显示一次）
  local has_collected = false

  if #items > 0 then
    -- 获取目标月眼空间容器（眼骨/星空=兔洞，月眼=对应色）
    local target_container = TheWorld:GetPocketDimensionContainer(target)
    if target_container and target_container.components.container then
      local container = target_container.components.container

      -- 尝试将物品放入容器
      for _, item in ipairs(items) do
        -- 校验条件：物品有效 + 未被持有 + 容器有空间
        if item:IsValid()
            and not item.components.inventoryitem:IsHeld()
            and item.prefab ~= "cane"
            and container:CanAcceptCount(item, 1) > 0 then
          container:GiveItem(item)
          has_collected = true -- 只要收集到一个物品就标记为true
        end
      end

      -- 特效生成函数（封装复用）
      local function spawn_fx(name, scale, pos)
        local fx = SpawnPrefab(name)
        if fx then                                  -- 增加空值校验，避免报错
          fx.Transform:SetScale(scale, scale, scale)
          fx.Transform:SetPosition(pos.x, 0, pos.z) -- Y轴设为地面高度
        end
      end

      -- 只有成功收集到物品时，才显示一次特效
      if has_collected then
        spawn_fx("carnival_streamer_fx", 0.66, inst:GetPosition())
      end
    end
  end
end

-- 采集状态 netvar：两端都建（服务端 toggle 写、客户端装备栏 itemtile 按实例读）
local function EnsureMooneyeCollectNetvar(inst)
  if inst._hslot_collect_net == nil then
    inst._hslot_collect_net = GLOBAL.net_bool(inst.GUID, "_hslot_collect_net", "hslotCollectDirty")
  end
end

-- ═══════════════════════════════════════════════════════════════
-- ⭐ 4.9.2：自动拾取开关持久化到「物品本体」
--   状态写进 item 自身的 OnSave/OnPreLoad data（不是世界 persistent string），
--   跟着实体走：换人持有、重进世界都保持上次开/关。
--   gate_fn() 返回配置是否允许；关时即使存档是 on 也不启动任务（配置优先）。
--   start_fn(on) 由调用方决定启停任务 + 炫彩 + netvar 同步。
-- ═══════════════════════════════════════════════════════════════
local COLLECT_SAVE_FIELD = "hslot_collect" -- 独立字段，不与官方 EyeboneState 等冲突

local function AttachCollectSave(inst, gate_fn, start_fn)
  local wanted = false -- 用户开关意图（默认关）

  local function Apply()
    start_fn(config and gate_fn() and wanted == true)
  end

  -- 右键检查：切换用户意图（hook 在检查上，不额外说话提示）
  -- 配置关（auto_collect_range=0）时完全当普通物品：不翻转、不提示、不启动任务
  inst._hslot_toggle_collect = function()
    if not (config and gate_fn()) then
      return
    end
    wanted = not wanted
    Apply()
  end

  -- 包装本体存档：官方 chester_eyebone/hutch_fishbowl 已有 OnSave/OnLoad，必须保留
  local oldOnSave = inst.OnSave
  inst.OnSave = function(inst, data)
    if oldOnSave ~= nil then oldOnSave(inst, data) end
    data[COLLECT_SAVE_FIELD] = wanted
  end
  local oldOnPreLoad = inst.OnPreLoad
  inst.OnPreLoad = function(inst, data)
    if oldOnPreLoad ~= nil then oldOnPreLoad(inst, data) end
    if data ~= nil and data[COLLECT_SAVE_FIELD] ~= nil then
      wanted = data[COLLECT_SAVE_FIELD] == true
    end
    Apply() -- OnPreLoad 早于任务启动，恢复后按「配置门禁 + 存档意图」决定是否启动
  end

  inst._hslot_collect_apply = Apply -- 供初始化/外部强制刷新
  Apply()
end

-- ⭐ 4.8.2：月眼自动采集改为「右键检查切换」——采集/炫彩是独立任务，不绑定空间开关
-- 空间开关有多种触发方式（切斯特轮盘/H键/右键检查），采集只由右键检查月眼切换，二者互不干扰。
-- 月眼自身带 donotautopick 标签（官方 mooneye.lua）→ 收集时自动排除，不会自收/互收。
local function HueToRGB(hue)
  return (math.sin(hue) + 1) / 2,
      (math.sin(hue + 2.094) + 1) / 2,
      (math.sin(hue + 4.189) + 1) / 2
end

local function SetupMooneyeAutoCollect(inst, target_key)
  -- ⭐ 4.9.2：门禁与状态持久化交给 AttachCollectSave 统一处理；
  --   配置关（auto_collect_range=0）时 start_fn(false) 不启动任何任务。
  local collect_task = nil
  local rainbow_task = nil
  local rainbow_time = 0

  local function StopRainbow()
    if rainbow_task ~= nil then
      rainbow_task:Cancel()
      rainbow_task = nil
    end
    if inst.AnimState ~= nil then
      inst.AnimState:SetAddColour(0, 0, 0, 0) -- 还原本色
    end
  end

  local function StartRainbow()
    if rainbow_task ~= nil then return end
    rainbow_time = 0
    -- 月眼是 networked 实体（官方 mooneye.lua），服务端 AnimState 染色会同步客户端
    rainbow_task = inst:DoPeriodicTask(0.05, function()
      rainbow_time = rainbow_time + 0.05
      local phase = (math.sin(rainbow_time * 2 * math.pi / 1.2) + 1) / 2
      local intensity = phase * 0.6
      local cr, cg, cb = HueToRGB(rainbow_time * 2 * math.pi / 1.6)
      if inst.AnimState ~= nil then
        inst.AnimState:SetAddColour(cr * intensity, cg * intensity, cb * intensity, 0)
      end
    end)
  end

  local function start_fn(on)
    if on then
      if collect_task == nil then
        collect_task = inst:DoPeriodicTask(1.6, AutoCollectItems, nil, target_key)
      end
      StartRainbow()
      if inst._hslot_collect_net ~= nil then inst._hslot_collect_net:set(true) end
    else
      if collect_task ~= nil then
        collect_task:Cancel()
        collect_task = nil
      end
      StopRainbow()
      if inst._hslot_collect_net ~= nil then inst._hslot_collect_net:set(false) end
    end
  end

  -- 统一门禁：范围配置 > 0 才允许自动收集
  local function gate_fn()
    return (config.auto_collect_range or 0) > 0
  end
  AttachCollectSave(inst, gate_fn, start_fn)

  -- 月眼消失时清理任务，防泄漏
  inst:ListenForEvent("onremove", function()
    if collect_task ~= nil then
      collect_task:Cancel()
      collect_task = nil
    end
    StopRainbow()
  end)
end

-- ⭐ 4.9.5：眼骨/星空自动收集开关（采集任务 + 本体炫彩 + 本体持久化）
--   与月眼一致：开启时本体 AnimState 炫彩（服务端染色同步客户端）+ netvar 驱动物品栏灯泡。
local function SetupEyeboneAutoCollect(inst)
  local collect_task = nil
  local rainbow_task = nil
  local rainbow_time = 0

  local function StopRainbow()
    if rainbow_task ~= nil then
      rainbow_task:Cancel()
      rainbow_task = nil
    end
    if inst.AnimState ~= nil then
      inst.AnimState:SetAddColour(0, 0, 0, 0) -- 还原本色
    end
  end

  local function StartRainbow()
    if rainbow_task ~= nil then return end
    rainbow_time = 0
    -- 本体是 networked 实体，服务端 AnimState 染色会同步客户端（同月眼）
    rainbow_task = inst:DoPeriodicTask(0.05, function()
      rainbow_time = rainbow_time + 0.05
      local phase = (math.sin(rainbow_time * 2 * math.pi / 1.2) + 1) / 2
      local intensity = phase * 0.6
      local cr, cg, cb = HueToRGB(rainbow_time * 2 * math.pi / 1.6)
      if inst.AnimState ~= nil then
        inst.AnimState:SetAddColour(cr * intensity, cg * intensity, cb * intensity, 0)
      end
    end)
  end

  local function start_fn(on)
    if on then
      if collect_task == nil then
        collect_task = inst:DoPeriodicTask(1.6, AutoCollectItems)
      end
      StartRainbow()
      if inst._hslot_collect_net ~= nil then inst._hslot_collect_net:set(true) end
    else
      if collect_task ~= nil then
        collect_task:Cancel()
        collect_task = nil
      end
      StopRainbow()
      if inst._hslot_collect_net ~= nil then inst._hslot_collect_net:set(false) end
    end
  end
  local function gate_fn()
    return (config.auto_collect_range or 0) > 0
  end
  AttachCollectSave(inst, gate_fn, start_fn)
  inst:ListenForEvent("onremove", function()
    if collect_task ~= nil then
      collect_task:Cancel()
      collect_task = nil
    end
    StopRainbow()
  end)
end

-- ⭐ 5.7.2：容器组件级修复/降级助手 —— 定时任务和彩虹宝石按钮共用同一份逻辑。
-- 旧的两个函数收 inst，这里收 container 组件，避免宝石能力里再抄一遍判定。
local function RepairAllInContainer(container)
  if container == nil then return false end
  local did = false
  for i = 1, container:GetNumSlots() do
    local item = container:GetItemInSlot(i)
    if item and item:IsValid() then
      local repaired = false
      if item.components.finiteuses then
        local pct = item.components.finiteuses:GetPercent()
        if pct > 0.0001 and pct < 0.9999 then
          item.components.finiteuses:SetPercent(1.0); repaired = true
        end
      elseif item.components.fueled then
        local pct = item.components.fueled:GetPercent()
        if pct > 0.0001 and pct < 0.9999 then
          item.components.fueled:SetPercent(1.0); repaired = true
        end
      elseif item.components.armor then
        local pct = item.components.armor:GetPercent()
        if pct > 0.0001 and pct < 0.9999 then
          item.components.armor:SetPercent(1.0); repaired = true
        end
      end
      if item.components.perishable then
        local pct = item.components.perishable:GetPercent()
        if pct > 0.0001 and pct < 0.9999 then
          item.components.perishable:SetPercent(1.0); repaired = true
        end
      end
      if repaired then
        item:PushEvent("repaired")
        did = true
      end
    end
  end
  return did
end

local function DegradeAllInContainer(container)
  if container == nil then return false end
  local did = false
  for i = 1, container:GetNumSlots() do
    local item = container:GetItemInSlot(i)
    if item and item:IsValid() then
      local degraded = false
      if item.components.finiteuses then
        local pct = item.components.finiteuses:GetPercent()
        if pct > 0.0601 then item.components.finiteuses:SetPercent(0.06); degraded = true end
      elseif item.components.fueled then
        local pct = item.components.fueled:GetPercent()
        if pct > 0.0601 then item.components.fueled:SetPercent(0.06); degraded = true end
      elseif item.components.armor then
        local pct = item.components.armor:GetPercent()
        if pct > 0.0601 then item.components.armor:SetPercent(0.06); degraded = true end
      end
      if item.components.perishable then
        local pct = item.components.perishable:GetPercent()
        if pct > 0.0601 then item.components.perishable:SetPercent(0.06); degraded = true end
      end
      if degraded then
        item:PushEvent("repaired")
        did = true
      end
    end
  end
  return did
end

-- 每6秒修复容器内物品：耐久/燃料/护甲/新鲜度恢复至100%（跳过 ≤0.01% 将毁的物品，使用 0.9999 避免浮点精度将 100% 误判）
local function RepairContainerItems(inst)
  if not inst or not inst:IsValid() then return end
  local container = inst.components.container
  if not container then return end
  for i = 1, container:GetNumSlots() do
    local item = container:GetItemInSlot(i)
    if item and item:IsValid() then
      local repaired = false
      -- 耐久/燃料/护甲：跳过 ≤0.01%（接近损坏）和 ≈100%（已满）的物品
      if item.components.finiteuses then
        local pct = item.components.finiteuses:GetPercent()
        if pct > 0.0001 and pct < 0.9999 then
          item.components.finiteuses:SetPercent(1.0)
          repaired = true
        end
      elseif item.components.fueled then
        local pct = item.components.fueled:GetPercent()
        if pct > 0.0001 and pct < 0.9999 then
          item.components.fueled:SetPercent(1.0)
          repaired = true
        end
      elseif item.components.armor then
        local pct = item.components.armor:GetPercent()
        if pct > 0.0001 and pct < 0.9999 then
          item.components.armor:SetPercent(1.0)
          repaired = true
        end
      end
      -- 食物新鲜度恢复至100%（和反鲜机制互补，即时拉满）
      if item.components.perishable then
        local pct = item.components.perishable:GetPercent()
        if pct > 0.0001 and pct < 0.9999 then
          item.components.perishable:SetPercent(1.0)
          repaired = true
        end
      end
      if repaired then
        item:PushEvent("repaired")
      end
    end
  end
end

-- 反修复：将容器内物品耐久/燃料/护甲/新鲜度降低至 6%（红眼暗影空间用）
local function DegradeContainerItems(inst)
  if not inst or not inst:IsValid() then return end
  local container = inst.components.container
  if not container then return end
  for i = 1, container:GetNumSlots() do
    local item = container:GetItemInSlot(i)
    if item and item:IsValid() then
      local degraded = false
      -- 耐久/燃料/护甲：将 > 6% 的物品降到 6%（跳过 ≤ 1% 将毁的物品）
      if item.components.finiteuses then
        local pct = item.components.finiteuses:GetPercent()
        if pct > 0.0601 then
          item.components.finiteuses:SetPercent(0.06)
          degraded = true
        end
      elseif item.components.fueled then
        local pct = item.components.fueled:GetPercent()
        if pct > 0.0601 then
          item.components.fueled:SetPercent(0.06)
          degraded = true
        end
      elseif item.components.armor then
        local pct = item.components.armor:GetPercent()
        if pct > 0.0601 then
          item.components.armor:SetPercent(0.06)
          degraded = true
        end
      end
      -- 食物新鲜度也降到 6%（跳过 ≤ 1% 已腐烂的食物）
      if item.components.perishable then
        local pct = item.components.perishable:GetPercent()
        if pct > 0.0601 then
          item.components.perishable:SetPercent(0.06)
          degraded = true
        end
      end
      if degraded then
        item:PushEvent("repaired")
      end
    end
  end
end

-- ⭐ 安全移除槽位物品：DST 里偶尔会有「已失效但仍占槽」的脏物品
-- （实测洞穴服里 spider_spitter 的 inst valid:false / replica.inventoryitem 为空）。
-- 别的 mod 若 hook 了 inventoryitem.owner 的 setter（实测「丰耘秘境」的
-- _hmr_factory_owner_setter），官方 RemoveItemBySlot → OnRemoved → ClearOwner 会调进
-- 那个 hook 并 index nil 崩服（整个洞穴分片挂掉，玩家再也连不上）。
-- 这里的兜底直接清槽 + 推 itemlose：container_replica.lua 靠 itemlose 同步 netvar，
-- 少走一次 OnRemoved 即可绕开第三方 hook，不影响正常物品。
local function SafeRemoveItemBySlot(container, slot)
  local item = container.slots[slot]
  if item == nil then return nil end

  local can_use_official = item:IsValid()
      and item.components ~= nil and item.components.inventoryitem ~= nil
      and item.replica ~= nil and item.replica.inventoryitem ~= nil
  if can_use_official then
    local ok, removed = pcall(function() return container:RemoveItemBySlot(slot) end)
    if ok then return removed end
    -- ⭐ 官方是在推完 itemlose 之后才崩在 OnRemoved，物品已经脱离槽位。
    --    实体还有效就必须交回 items 让 Step4 重新 GiveItem，否则玩家物品被静默吞掉。
    if item:IsValid() then return item end
  end

  -- 失效物品 / 第三方 hook 报错且实体已无效：跳过 OnRemoved，直接清槽 + 同步。
  -- 官方 RemoveItem_Internal 也是先清 slots / 推 itemlose，再调 OnRemoved；
  -- 若 pcall 失败发生在最后那步，槽已清空，就别重复推 itemlose 了。
  if container.slots[slot] == item then
    container.slots[slot] = nil
    container.inst:PushEvent("itemlose", { slot = slot, prev_item = item })
  end
  return nil
end

-- 一键整理容器：清除空洞 → 合并堆叠 → 按物品名排序
local function ArrangeContainerItems(inst)
  if not inst or not inst:IsValid() then return end
  local container = inst.components.container
  if not container then return end

  container.ignoreoverstacked = true -- 允许整理时保留超上限堆叠

  -- Step 1: 从后往前取出所有物品（脏/失效物品走安全兜底，别把分片搞崩）
  local items = {}
  for i = container:GetNumSlots(), 1, -1 do
    local item = SafeRemoveItemBySlot(container, i)
    if item then
      table.insert(items, item)
    end
  end

  -- Step 2: 堆叠合并（直接 SetStackSize 合并总量，避免 stackable:Put 受 maxsize 限制）
  for i = #items, 1, -1 do
    local src = items[i]
    if src and src.components.stackable then
      local src_size = src.components.stackable:StackSize()
      for j = 1, i - 1 do
        local dst = items[j]
        if dst and dst.components.stackable and dst.prefab == src.prefab then
          local dst_size = dst.components.stackable:StackSize()
          dst.components.stackable:SetStackSize(dst_size + src_size)
          src:Remove()
          table.remove(items, i)
          break
        end
      end
    end
  end

  -- Step 3: ⭐ 5.7.2 按「物品名(prefab) → 唯一 GUID」固定排序。
  -- 旧版还塞了耐久/数量做中间键，线上客机读不到 components → 同名物品顺序漂移；
  -- 去掉中间键，只留名字 + 永远不变的 GUID，任何端/任何次整理结果都一致。
  table.sort(items, function(a, b)
    if a.prefab ~= b.prefab then return a.prefab < b.prefab end
    return (a.GUID or 0) < (b.GUID or 0)
  end)

  -- Step 4: 重新放入容器（同样 pcall：第三方 hook 若连"设 owner 为非 nil"也崩，别把整理变成崩服）
  for _, item in ipairs(items) do
    local ok = pcall(function() return container:GiveItem(item) end)
    if not ok then
      -- 官方可能已写进槽但 itemget 没推出来 → 清掉幽灵槽并同步客户端
      local s = container:GetItemSlot(item)
      if s ~= nil and container.slots[s] == item then
        container.slots[s] = nil
        container.inst:PushEvent("itemlose", { slot = s, prev_item = item })
      end
      -- 宁可掉在容器脚下也别吞玩家物品
      if item:IsValid() then
        local x, y, z = inst.Transform:GetWorldPosition()
        item.Transform:SetPosition(x, y, z)
        if item.components.inventoryitem ~= nil then
          pcall(function() item.components.inventoryitem:OnDropped(true) end)
        end
      end
    end
  end

  container.ignoreoverstacked = false
end

-- 统一的整理逻辑：先排序，再根据容器做修复或降级（按钮和定时任务共用）
-- ⭐ 整体 pcall 护栏：Step1/Step4 虽已保护，但第三方 mod 的 owner setter hook
--    可能在堆叠合并 src:Remove() 等中间环节抛错；不加兜底就会带崩整个洞穴分片。
--    这里只在出错时打印一条（正常路径零开销、不刷屏）。
local function DoSortAndRepair(inst)
  if not inst or not inst:IsValid() then return end
  local ok, err = pcall(function()
    ArrangeContainerItems(inst)
    local prefab = inst.prefab
    if prefab == "rabbitkinghorn_container" then
      RepairContainerItems(inst)
    elseif prefab == "shadow_container" then
      DegradeContainerItems(inst)
    end
  end)
  if not ok then
    print("[hslot][sort] protected failure (third-party hook?): " .. tostring(err))
  end
end

-- 绿/红月眼空间的彩虹宝石增强回调（后面 MakeGemPowerBtn 定义好再赋值）。
-- 定时任务只做 DoSortAndRepair，绝不碰宝石；这里只由按钮点击触发。
local gem_green_btn_fn, gem_red_btn_fn = nil, nil

-- 给两个容器添加原生 buttoninfo 按钮：排序 + 对应空间的修复/降级（一步到位）
local function SetupOneButtonPerContainer()
  if not config.repair_to_full then return end -- 配置关闭则不生成按钮

  local containers = GLOBAL.require("containers")
  local params = containers.params

  -- 统一的按钮回调：先整理，再根据容器做修复/降级；
  -- 绿/红两色再叠加彩虹宝石增强（≥16 颗，仅点击生效）
  local function btn_fn(inst, doer)
    if inst.components.container ~= nil then                                          -- 服务端
      DoSortAndRepair(inst)
      local extra = (inst.prefab == "rabbitkinghorn_container" and gem_green_btn_fn)
          or (inst.prefab == "shadow_container" and gem_red_btn_fn) or nil
      if extra ~= nil then extra(inst, doer) end
    elseif inst.replica.container ~= nil and not inst.replica.container:IsBusy() then -- 客户端
      SendRPCToServer(RPC.DoWidgetButtonAction, nil, inst, nil)
    end
  end

  local function validfn(inst)
    return inst.replica.container ~= nil and not inst.replica.container:IsEmpty()
  end

  if params.shadow_container then
    params.shadow_container.widget.buttoninfo = {
      text = "󰀞 󰀯",
      position = Vector3(0, -190, 0),
      fn = btn_fn,
      validfn = validfn,
    }
  end
  if params.rabbitkinghorn_container then
    params.rabbitkinghorn_container.widget.buttoninfo = {
      text = "󰀞 󰀨",
      position = Vector3(0, -190, 0),
      fn = btn_fn,
      validfn = validfn,
    }
  end
end

-- 打开格子的通用函数
local function TogglePocketDimensionChest(viewer, container_key)
  -- 1. 基础有效性校验
  if not viewer or not viewer:HasTag("player") or not viewer:IsValid() then
    return
  end

  -- 2. 获取目标储物格容器
  local target_chest = TheWorld:GetPocketDimensionContainer(container_key)
  if not target_chest or not target_chest.components.container then
    return -- 容器不存在或无container组件则退出
  end

  -- 3. 切换容器开关状态（仅影响当前玩家）
  local container = target_chest.components.container
  if config.vault_debug then
    -- ⚠️ strict 模式下连 `GLOBAL.containers` 都不能碰：GLOBAL 就是 _G，
    -- 读它的字段会走 strict 的 __index，未声明的全局直接 error
    -- （"variable 'containers' is not declared"，会在打开空间时把 RPC 打断）。
    -- 老老实实用 require 拿一个局部引用。
    local _containers = require("containers")
    print("[hslot][vault] open " .. tostring(container_key)
      .. " prefab=" .. tostring(target_chest.prefab)
      .. " type=" .. tostring(container.type)
      .. " numslots=" .. tostring(container.numslots)
      .. " maxitemslots=" .. tostring(_containers ~= nil and _containers.MAXITEMSLOTS or "?")
      .. " opencount=" .. tostring(container.opencount)
      .. " hastag_chest=" .. tostring(target_chest:HasTag("chest"))
      .. " hastag_container=" .. tostring(target_chest:HasTag("container")))
  end
  if container:IsOpen() and container:IsOpenedBy(viewer) then
    -- 仅关闭当前玩家的界面（关闭不受解锁锁影响，否则异常状态下关不掉）
    container:Close(viewer)
  else
    -- ⭐ 月眼解锁功能锁：只拦【打开】——未解锁不能开对应空间（所有路径走这个总入口）
    --    配置关时 IsUnlocked 恒 true（全解锁，不拦）
    if not IsUnlocked(viewer.userid, container_key) then
      SayNeedMoonEye(viewer, container_key) -- 背包图标 + 物品名 + 灯泡图标
      return
    end
    -- 打开容器，让当前查看者成为打开者
    container:Open(viewer)
  end
end

-- 右键检查【实物】（各色月眼/眼骨/星空等）打开空间：
-- 玩家右键检查的就是月眼本体，实物即凭证 → 未解锁时自动解锁（等同扫描）+ 打开。
-- 这样解锁机制不会误伤原本"右键月眼开空间"的老功能，且顺带点亮 UI。
local function TogglePocketDimensionChestFromItem(viewer, container_key)
  if config.moon_eye_unlock and viewer ~= nil and viewer.userid ~= nil
      and not IsUnlocked(viewer.userid, container_key) then
    UNLOCK_DATA[viewer.userid] = UNLOCK_DATA[viewer.userid] or {}
    UNLOCK_DATA[viewer.userid][container_key] = true
    SaveUnlockData()
    SyncUnlockToClient(viewer)
    SayUnlockSuccess(viewer, container_key) -- 说话：月眼名 + 三个灯泡
  end
  TogglePocketDimensionChest(viewer, container_key)
end

-- ===== 4.8.1：切斯特轮盘 UI 开合 → 关闭全部月眼空间 / 恢复关闭前打开的空间 =====
-- 关闭 UI：记录当前玩家打开了哪几个空间，再逐个 Close（只关本人视图，不影响他人）。
-- 再打开 UI：只重新 Open 记录的那几个（解锁门禁仍生效）；关闭期间用户用其他方式开的空间不动。
local ALL_POCKET_KEYS = { "hslot", "purple_fish", "orange_fish", "yellow_fish", "rabbitkinghorn", "shadow" }
local DIAL_SPACE_SNAPSHOT = {} -- [userid] = { [key] = true }

AddModRPCHandler("hslot_pocket", "ui_close_all", function(player)
  if player == nil or not player:IsValid() or player.userid == nil then return end
  if not TheWorld.ismastersim then return end
  local snapshot = {}
  for _, key in ipairs(ALL_POCKET_KEYS) do
    local chest = TheWorld:GetPocketDimensionContainer(key)
    if chest ~= nil and chest.components.container ~= nil
        and chest.components.container:IsOpenedBy(player) then
      snapshot[key] = true
      chest.components.container:Close(player)
    end
  end
  DIAL_SPACE_SNAPSHOT[player.userid] = snapshot
  if config.vault_debug then
    local cnt = 0
    for _ in pairs(snapshot) do cnt = cnt + 1 end
    print("[hslot][dial] ui_close_all uid=" .. tostring(player.userid) .. " closed=" .. cnt)
  end
end)

AddModRPCHandler("hslot_pocket", "ui_restore", function(player)
  if player == nil or not player:IsValid() or player.userid == nil then return end
  if not TheWorld.ismastersim then return end
  local snapshot = DIAL_SPACE_SNAPSHOT[player.userid]
  if snapshot == nil then return end
  for key in pairs(snapshot) do
    -- 解锁门禁仍生效：关闭期间解锁被清掉的空间不再恢复
    if IsUnlocked(player.userid, key) then
      local chest = TheWorld:GetPocketDimensionContainer(key)
      if chest ~= nil and chest.components.container ~= nil
          and not chest.components.container:IsOpenedBy(player) then
        chest.components.container:Open(player)
      end
    end
  end
  if config.vault_debug then
    print("[hslot][dial] ui_restore uid=" .. tostring(player.userid))
  end
end)

-- 快捷键 H 开关蓝月眼空间（客户端发 RPC，服务端真正开关）。
-- 参考「简易宠物增强 3587643283」modmain.lua:661 的
-- `TheInput:AddKeyDownHandler(key, fn)` + `SendModRPCToServer` 写法。
-- ⚠️ 两端都要 AddModRPCHandler，否则 MOD_RPC 里没有这个 id，客户端发不出去。
-- 注意：这个 RPC 不按 config 拦截 —— 面板底部的「关闭」按钮也走它。
-- 快捷键开关只在客户端注册按键时判断。
AddModRPCHandler("hslot_pocket", "toggle_blue", function(player)
  TogglePocketDimensionChest(player, "hslot")
end)

-- 通用版：带容器 key，紫/橙/黄面板的「关闭」按钮走这个
AddModRPCHandler("hslot_pocket", "toggle", function(player, key)
  if type(key) ~= "string" then
    return
  end
  TogglePocketDimensionChest(player, key)
end)

-- ===== 月眼解锁 RPC：服务端一次验证持有 → 解锁+存盘+同步 =====
-- 持有检测只做一次（服务端权威）：手持 activeitem + 背包槽位
local function PlayerHasMoonEye(player, prefab)
  if player == nil or prefab == nil then return false end
  local inv = player.components.inventory
  if inv == nil then return false end
  -- FindItem 覆盖 物品栏 + 手持 + 已装备背包(overflow)（inventory.lua:623-636）；
  -- 手写槽位遍历会漏掉背包里的月眼。
  return inv:FindItem(function(item)
    return item ~= nil and item.prefab == prefab
  end) ~= nil
end

-- ⭐ 4.6.1：检测玩家是否持有「任一」彩虹系全解锁物品（列表见 ALL_UNLOCK_PREFABS）
local function PlayerHasAllUnlockItem(player)
  if player == nil then return false end
  local inv = player.components.inventory
  if inv == nil then return false end
  return inv:FindItem(function(item)
    if item == nil then return false end
    for _, p in ipairs(ALL_UNLOCK_PREFABS) do
      if item.prefab == p then return true end
    end
    return false
  end) ~= nil
end

-- ⭐ 4.6.2：解锁扫描【唯一入口】——进图自动扫 / 点灰月眼 / 切斯特轮盘开关 全部走这里。
--    彩虹系物品 → 一次全解锁六月眼；否则逐月眼扫随身实物。
--    hint_key: 非 nil 时扫描后按该 key 结果给「成功 / 需要月眼」提示（点灰月眼用）；
--              nil 则静默（进图 / 轮盘开关用，避免刷屏）。
--    返回是否发生新解锁（存档未就绪走重试时返回 false）。
ScanUnlockAll = function(player, retry, hint_key)
  if not config.moon_eye_unlock then return false end
  if player == nil or not player:IsValid() or player.userid == nil then return false end
  -- ⚠️ SaveUnlockData 是全量覆盖写：必须等 LoadUnlockData 把旧记录并进内存再写，
  --    否则慢盘/冷启动时旧 key（或其他玩家）的解锁记录会被这次写入直接抹掉。
  if not unlock_data_loaded then
    local tries = retry or 0
    if tries < 50 then -- 最多约 10 秒
      player:DoTaskInTime(0.2, function()
        if player:IsValid() then ScanUnlockAll(player, tries + 1, hint_key) end
      end)
    end
    return false
  end
  local uid = player.userid
  local changed = false
  if PlayerHasAllUnlockItem(player) then
    -- 彩虹系物品（彩虹宝石/虹彩法杖/不朽宝石）→ 直接全解锁六月眼空间（切斯特全 UI）
    UNLOCK_DATA[uid] = UNLOCK_DATA[uid] or {}
    for key, _ in pairs(KEY_TO_PREFAB) do
      if not IsUnlocked(uid, key) then
        UNLOCK_DATA[uid][key] = true
        changed = true
      end
    end
  else
    for key, prefab in pairs(KEY_TO_PREFAB) do
      if not IsUnlocked(uid, key) and PlayerHasMoonEye(player, prefab) then
        UNLOCK_DATA[uid] = UNLOCK_DATA[uid] or {}
        UNLOCK_DATA[uid][key] = true
        changed = true
      end
    end
  end
  if changed then SaveUnlockData() end
  -- 即便没有新解锁也补推一次：登录时 netvar 同步时序问题在这里兜底
  SyncUnlockToClient(player)
  if hint_key ~= nil then
    if IsUnlocked(uid, hint_key) then
      SayUnlockSuccess(player, hint_key) -- 说话：月眼名 + 三个灯泡
    else
      SayNeedMoonEye(player, hint_key)   -- 没带对应物品 → 说话提示
    end
  end
  return changed
end

AddModRPCHandler("hslot_pocket", "unlock", function(player, key)
  if not config.moon_eye_unlock then return end
  if type(key) ~= "string" or KEY_TO_PREFAB[key] == nil then return end
  if player == nil or not player:IsValid() then return end
  local uid = player.userid
  if IsUnlocked(uid, key) then
    -- ⚠️ 服务端已解锁但客户端却发了 unlock RPC（说明客户端 netvar 还是旧的/空的）→
    --    补推一次同步让客户端状态跟上，否则会卡在"点不开也扫不了"的死锁。
    SyncUnlockToClient(player)
    return
  end
  -- ⭐ 4.6.2：统一扫描入口（点灰月眼 → 带提示），逻辑与进图/轮盘开关共用一份
  ScanUnlockAll(player, nil, key)
end)

-- ⭐ 4.6.2：切斯特轮盘【打开/关闭】时请求后台扫描解锁（彩虹全解锁 + 逐月眼）。
--    客户端只发这个轻量 RPC；逻辑与进图/点灰月眼共用 ScanUnlockAll 一份，静默不刷屏。
--    ⚠️ 两端都要 AddModRPCHandler，否则 MOD_RPC 里没有这个 id，客户端发不出去。
AddModRPCHandler("hslot_pocket", "scan_unlock", function(player)
  ScanUnlockAll(player)
end)

-- 进图 / 切换世界（地表↔洞穴）时自动扫描一次：薄封装，统一走 ScanUnlockAll。
-- persistent string 按 shard 存，换洞穴后服务端没记录 → 用玩家随身实物当凭证点亮。
local function AutoUnlockOwnedMoonEyes(player, retry)
  return ScanUnlockAll(player, retry)
end

AddPrefabPostInit("player", function(inst)
  if not TheWorld.ismastersim then return end
  -- 存档物品是玩家生成后才装进背包的，DoTaskInTime(0) 太早；1 秒足够稳。
  inst:DoTaskInTime(1, function()
    if inst:IsValid() then AutoUnlockOwnedMoonEyes(inst) end
  end)
end)

-- 眼骨
AddPrefabPostInit("chester_eyebone", function(inst)
  EnsureMooneyeCollectNetvar(inst) -- 两端都建采集状态 netvar（本体 itemtile 灯泡用）
  if not TheWorld.ismastersim then
    return inst
  end
  if config.item_trade_function then
    AddTradeComponent(inst)
    inst:AddTag("NOBLOCK")
  end
  -- ⭐ 4.9.2：自动收集改为右键检查切换开关 + 本体持久化（原为无条件启动）
  SetupEyeboneAutoCollect(inst)

  -- 右键检查：切换自动收集开关 + 打开兔子洞空间
  local old_EyeboneGetDesc = inst.components.inspectable.GetDescription
  inst.components.inspectable.GetDescription = function(self, viewer)
    if viewer ~= nil and viewer:HasTag("player") and viewer:IsValid()
        and inst._hslot_toggle_collect then
      inst._hslot_toggle_collect(viewer)
    end
    if config.colormooneye_toggle then
      TogglePocketDimensionChestFromItem(viewer, "rabbitkinghorn")
    end
    return old_EyeboneGetDesc(self, viewer)
  end
end)

-- 星空
AddPrefabPostInit("hutch_fishbowl", function(inst)
  EnsureMooneyeCollectNetvar(inst) -- 两端都建采集状态 netvar（本体 itemtile 灯泡用）
  if not TheWorld.ismastersim then
    return inst
  end
  if config.item_trade_function then
    AddTradeComponent(inst)
    inst:AddTag("NOBLOCK")
  end
  -- ⭐ 4.9.2：自动收集改为右键检查切换开关 + 本体持久化（原为无条件启动）
  SetupEyeboneAutoCollect(inst)

  -- 右键检查：切换自动收集开关 + 打开兔子洞空间
  local old_FishbowlGetDesc = inst.components.inspectable.GetDescription
  inst.components.inspectable.GetDescription = function(self, viewer)
    if viewer ~= nil and viewer:HasTag("player") and viewer:IsValid()
        and inst._hslot_toggle_collect then
      inst._hslot_toggle_collect(viewer)
    end
    if config.colormooneye_toggle then
      TogglePocketDimensionChestFromItem(viewer, "rabbitkinghorn")
    end
    return old_FishbowlGetDesc(self, viewer)
  end
end)


-- 1. 提前定义切斯特状态枚举（和官方代码保持一致，避免冲突）
local ChesterStateNames = {
  "NORMAL",
  "SNOW",
  "SHADOW",
}
local ChesterState = table.invert(ChesterStateNames)

-- 2. 封装切斯特状态获取函数（通用）
local function GetChesterState(inst)
  -- 兼容不存在_chesterstate的情况（比如旧版存档）
  return inst._chesterstate and inst._chesterstate:value() or ChesterState.NORMAL
end

-- 3. 封装切斯特属性更新函数（核心，处理不同状态的属性）
local function UpdateChesterProperties(inst)
  if not TheWorld.ismastersim or not inst then return end

  local current_state = GetChesterState(inst)
  -- 普通/冰雪切斯特的无限堆叠
  if config.infinite_stack and inst.components.container then
    inst.components.container:EnableInfiniteStackSize(true)
  end

  -- ********** 腐烂速率：按状态区分 **********
  -- 先移除原有preserver组件（避免叠加）
  if inst.components.preserver then
    inst:RemoveComponent("preserver")
  end

  if config.preserve_settings then
    if current_state == ChesterState.NORMAL then
      -- 普通切斯特：永久保鲜
      inst:AddComponent("preserver")
      inst.components.preserver:SetPerishRateMultiplier(0)
    elseif current_state == ChesterState.SNOW then
      -- 冰雪切斯特：恢复原生冰箱效果 + 可选反鲜
      inst:AddTag("fridge")
      inst:AddComponent("preserver")
      inst.components.preserver:SetPerishRateMultiplier(-16)
    elseif current_state == ChesterState.SHADOW then
      -- 暗影切斯特：这里不处理，单独在shadow_container中处理
      inst:RemoveTag("fridge")
    end
  end
end

-- 切斯特修改
AddPrefabPostInit("chester", function(inst)
  if not TheWorld.ismastersim then
    return inst
  end
  -- 初始化时执行一次属性更新
  UpdateChesterProperties(inst)

  -- 监听切斯特状态变化事件（形态转换时触发）
  inst:ListenForEvent("chesterstatedirty", function()
    UpdateChesterProperties(inst)
  end)

  -- 兼容切斯特形态转换时的容器切换（比如暗影切斯特的container_proxy）
  inst:ListenForEvent("oncontainerchanged", function()
    UpdateChesterProperties(inst)
  end)
  if config.pet_strong then
    -- 回血和伤害吸收百分比
    if inst.components.health then
      inst.components.health:SetMaxHealth(666)
      inst.components.health:StartRegen(66, 6)
      inst.components.health:SetAbsorptionAmount(0.66)
    end
    if inst.components.locomotor then
      inst.components.locomotor.walkspeed = 10
      inst.components.locomotor.runspeed = 10
    end
  end
end)

-- 哈奇修改
AddPrefabPostInit("hutch", function(inst)
  if not TheWorld.ismastersim then
    return inst
  end
  -- 处理无限堆叠
  if config.infinite_stack and inst.components.container then
    inst.components.container:EnableInfiniteStackSize(true)
  end

  -- 如果开启防腐功能，添加preserver组件并设置速率为0（不腐败）
  if config.preserve_settings then
    inst:AddComponent("preserver")
    inst.components.preserver:SetPerishRateMultiplier(-16)
  end
  if config.pet_strong then
    -- 回血和伤害吸收百分比
    if inst.components.health then
      inst.components.health:SetMaxHealth(666)
      inst.components.health:StartRegen(66, 6)
      inst.components.health:SetAbsorptionAmount(0.66)
    end
    if inst.components.locomotor then
      inst.components.locomotor.walkspeed = 10
      inst.components.locomotor.runspeed = 10
    end
  end
end)

-- ═══════════════════════════════════════════════════════
-- 地图揭示布景位置（模仿 messagebottle 一次性揭示机制）
-- 核心思路：setpiece 布景用 TheWorld.topology 搜房间中心
--           有明确 tag 的实体用 TheSim:FindEntities 兜底
--   每个玩家首次触发时标记，后续不再重复
-- ═══════════════════════════════════════════════════════

-- 通过房间名关键词搜索布景中心（官方调试指令 c_findroom 的方式）
local function FindRoomByKeyword(keyword)
  if not TheWorld or not TheWorld.topology or not TheWorld.topology.nodes then
    return nil
  end
  local lower_kw = string.lower(keyword)
  for i, node in ipairs(TheWorld.topology.nodes) do
    if string.lower(TheWorld.topology.ids[i]):find(lower_kw) then
      return node.cent[1], 0, node.cent[2], TheWorld.topology.ids[i]
    end
  end
  return nil
end

-- 搜索配置格式：{ type="room", keyword="Moonbase", label="月亮石" }
--               { type="entity", prefab="critterlab", label="宠物巢穴" }
local function RevealSetPieceLocation(viewer, search_list)
  -- 1. 基础有效性校验
  if not viewer or not viewer:IsValid() or not viewer:HasTag("player") then
    return false
  end
  if not search_list or type(search_list) ~= "table" or #search_list == 0 then
    return false
  end

  -- 2. 一次性检查：查找第一个未揭示的搜索项
  --     使用持久化数据（类似 messagebottlemanager 的 hermit_has_been_found_by）
  local uid = viewer.userid
  if not uid then
    return false
  end
  REVEALED_DATA[uid] = REVEALED_DATA[uid] or {}
  local player_data = REVEALED_DATA[uid]
  local found_x, found_z, found_label, found_key = nil, nil, nil, nil

  for _, item in ipairs(search_list) do
    local key = item.keyword or item.prefab -- 房间名或 prefab 名作为唯一 key
    if not player_data[key] then
      local x, z, name
      if item.type == "room" then
        -- 按房间名关键词搜拓扑（布景专用）
        x, _, z, name = FindRoomByKeyword(item.keyword)
      elseif item.type == "entity" then
        -- 按实体 tag 搜（critterlab 等有显式 AddTag 的实体）
        local entities = TheSim:FindEntities(0, 0, 0, 9999, { item.prefab })
        if #entities > 0 and entities[1]:IsValid() then
          x, _, z = entities[1].Transform:GetWorldPosition()
          name = item.prefab
        end
      end
      if x then
        found_x, found_z = x, z
        found_label = item.label or name or key
        found_key = key
        break
      end
    end
  end

  -- 3. 未找到或已全部揭示
  if not found_x then
    if viewer.components.talker then
      viewer.components.talker:Say("󰀯 已探索所有区域")
    end
    return false
  end

  -- 4. 标记已揭示（先标记防并发）
  player_data[found_key] = true
  -- 立即写盘（不依赖不可靠的 save 事件）
  SaveRevealedData()

  -- 5. 防护：玩家必须有 player_classified
  if not viewer.player_classified then
    return true
  end

  -- 6. 设置地图标记坐标 → 同步到客户端（打开地图并显示标记）
  viewer.player_classified.revealmapspot_worldx:set(found_x)
  viewer.player_classified.revealmapspot_worldz:set(found_z)
  viewer.player_classified.revealmapspotevent:push()

  -- 7. 4 帧后揭示该区域（移除战争迷雾）
  viewer:DoTaskInTime(4 * FRAMES, function()
    if viewer:IsValid() and viewer.player_classified and viewer.player_classified.MapExplorer then
      viewer.player_classified.MapExplorer:RevealArea(found_x, 0, found_z)
    end
  end)

  -- 8. 玩家说话提示
  if viewer.components.talker then
    viewer.components.talker:Say("󰀏 发现" .. (found_label or "布景"))
  end

  return true
end

-- 通用月眼传送函数（支持传入多个目标，仅传送到第一个有效目标）
local function GenericMoonEyeTeleport(inst, viewer, target_prefabs)
  -- 1. 基础有效性验证
  if not viewer or not viewer:IsValid() or not viewer:HasTag("player") then
    return
  end
  -- 验证目标列表有效性
  if not target_prefabs or type(target_prefabs) ~= "table" or #target_prefabs == 0 then
    if viewer.components.talker then
      viewer.components.talker:Say("󰀯") -- 无传送目标提示
    end
    return
  end

  -- 2. 搜索目标实体（仅取第一个有效目标）
  local target = nil
  for _, prefab in ipairs(target_prefabs) do
    local entities = TheSim:FindEntities(0, 0, 0, 9999, { prefab })
    if #entities > 0 and entities[1]:IsValid() then
      target = entities[1]
      break -- 找到第一个有效目标后立即退出循环
    end
  end

  -- 3. 初始化激活状态（防止重复触发）
  if inst._is_teleport_activated == nil then
    inst._is_teleport_activated = false
  end

  -- 4. 清理任务的通用方法
  local function ClearAllTasks()
    if inst._teleport_task ~= nil then
      inst._teleport_task:Cancel()
      inst._teleport_task = nil
    end
    if inst._talk_task ~= nil then
      inst._talk_task:Cancel()
      inst._talk_task = nil
    end
    inst._is_teleport_activated = false
  end

  -- 5. 防止重复触发
  if inst._is_teleport_activated then
    ClearAllTasks()
    return
  else
    ClearAllTasks()
    inst._is_teleport_activated = true
  end

  -- 6. 执行传送逻辑
  if target then
    -- 玩家说话动画
    inst._talk_task = inst:DoTaskInTime(0.6, function()
      if viewer.components.talker then
        viewer.components.talker:Say("󰀏󰀏󰀏󰀃")
        inst._talk_task = inst:DoTaskInTime(1.0, function()
          viewer.components.talker:Say("󰀏󰀏󰀃")
          inst._talk_task = inst:DoTaskInTime(1.0, function()
            viewer.components.talker:Say("󰀏󰀃")
          end)
        end)
      end
    end)

    -- 延时传送
    inst._teleport_task = inst:DoTaskInTime(3.6, function()
      if viewer and viewer:IsValid() and target and target:IsValid() then
        local x, y, z = target.Transform:GetWorldPosition()
        if viewer.components.talker then
          viewer.components.talker:Say("󰀃")
        end
        -- 执行传送
        if viewer.Physics then
          viewer.Physics:Teleport(x, y, z)
        else
          viewer.Transform:SetPosition(x, y, z)
        end
      end
      ClearAllTasks()
    end)
  else
    -- 未找到任何目标的提示
    inst._talk_task = inst:DoTaskInTime(0.6, function()
      if viewer.components.talker then
        viewer.components.talker:Say("󰀯")
      end
      ClearAllTasks()
    end)
  end
end

-- ═══════════════════════════════════════════════════════
-- 地图点击月眼/玩家传送（左键双击触发 + 纯净黑屏过场）
-- 1. 过场用【服务端】驱动的 ScreenFade（黑屏→传送→渐显），不套用 pocketwatch_warpback
--    （该状态图硬编码了 wanda 怀表特效与声音，不符合“只渐隐”的需求）
--    注意：ScreenFade 只在服务端有该方法，客户端 ThePlayer 无此方法，必须由服务端驱动
-- 2. 左键双击触发（避免误触，不影响右键拖拽地图）
-- 3. 除了月眼，玩家也可以作为传送目标
-- ═══════════════════════════════════════════════════════

-- 给六色月眼 + 月眼建筑加 "mooneye" tag（可搜到的传送目标）
local MOONEYE_PREFABS = { "purplemooneye", "bluemooneye", "redmooneye",
  "orangemooneye", "yellowmooneye", "greenmooneye",
  "sentryward", "moondial", "townportal" }

-- 地标类传送目标：
-- 官方所有"科技/制作"类实体都带 "prototyper" 标签（components/prototyper.lua:7 自动 AddTag，
-- 神龛在 MakePrototyper 里走同一条路），所以科技站、专项制作站、天体锻造台、各色生物神龛
-- 一次 tag 全包，不用逐个列 prefab 名，MOD 新增的制作站也能自动支持。
-- 只有眼骨/星空是物品、没有 prototyper，单独补一个标签
local LANDMARK_TAG = "hslot_landmark"
local EXTRA_LANDMARK_PREFABS = { "chester_eyebone", "hutch_fishbowl" }

-- ⭐ 2026-11-21 扩展常用地标（参考新版T键 3638290455 的 TELEPORT_LANDMARK 列表）。
-- 【筛选原则】只给「地图上真正显示图标」的地标加跳转——地图上不显示的一律不加，
-- 否则玩家在地图上根本看不到可点击目标，加了也没用。
-- 判定标准：prefab 里有 MiniMapEntity:SetIcon / maprevealable / globalmapicon（已逐个核对官方源码）。
-- 猪王/格罗姆雕像走 MiniMapEntity:SetIcon（pigking.png / statueglommer.png），探索后在地图显示图标。
local LANDMARK_PREFABS = {
  "pigking",            -- 猪王（MiniMapEntity:SetIcon ✓）
  "statueglommer",      -- 格罗姆雕像（✓）
  "statuemaxwell",      -- 麦克斯韦雕像（✓）
  "moonbase",           -- 月台（✓）
  "oasislake",          -- 绿洲湖（✓）
  "beequeenhive",       -- 蜂后巢穴（✓；beequeen 本体无图标，不列）
  "antlion",            -- 蚁狮（✓；antlion_spawner 无图标，不列）
  "crabking",           -- 蟹王（✓）
  "walrus_camp",        -- 海象营地（✓）
  "monkeyqueen",        -- 猴子女王（✓）
  "cave_entrance",      -- 洞穴入口（✓）
  "multiplayer_portal", -- 绚丽之门 / 传送机（✓）
  "lunarrift_portal",   -- 天体裂隙门（✓ MiniMapEntity + globalmapicon）
  "wormhole",           -- ⭐ 虫洞（globalmapiconseeable ✓）：点地图虫洞图标 → 跳到该虫洞位置
}
-- 已排除（无地图图标，用户要求不跳转）：moon_fissure / beequeen / dragonfly /
-- dragonfly_spawner / antlion_spawner / hermitcrab
-- 注： Chester/Hutch（眼骨/星空）已在 EXTRA_LANDMARK_PREFABS；哨塔/月晷/传送门
--     已在 MOONEYE_PREFABS（它们有 globalmapicon）。

for _, prefab in ipairs(MOONEYE_PREFABS) do
  AddPrefabPostInit(prefab, function(inst)
    inst:AddTag("mooneye")
  end)
end
local landmark_set = {}
for _, prefab in ipairs(EXTRA_LANDMARK_PREFABS) do landmark_set[prefab] = true end
for _, prefab in ipairs(LANDMARK_PREFABS) do landmark_set[prefab] = true end
for prefab in pairs(landmark_set) do
  AddPrefabPostInit(prefab, function(inst)
    inst:AddTag(LANDMARK_TAG)
  end)
end

-- ⭐ 2026-11-21 简化：不再 spawn globalmapicon / 注入 staticdecorations / 注册 map action。
-- 那套深度 hook 官方内部（GlobalMapIconsDB / staticdecorations / ACTIONS）太脆、易报错。
-- 现在只做「鼠标悬停时目标上显示一个旋转光效环」——纯客户端自绘，见 MapScreen hook。
-- 目标自己的地图小图标（MiniMapEntity）照常显示，双击传送照常工作。

-- ⭐ 5.8.1：可传送目标清单的唯一来源（传送判定 + 地图光环共用，避免两份列表漂移）
local ROOM_KEYWORDS = {
  "DefaultStart", "CaveStart", "Charlie1", "Balatro", "WormholeGrass",
  "CaveExit", "ToadstoolArena", "WalledGarden", "AltarRoom", "MooseNest",
  "AntlionSpawningGround", "MoonbaseOne", "Oasis", "OceanWhirlBigPortal",
  "DefaultPigking", "DeciduousPond",
}

-- 服务端传送核心：搜月眼/地标/房间，黑屏过场 + 传送。RPC 和地图动作共用。
local function DoMapTeleport(player, x, z)
  if not TheWorld.ismastersim then return end
  if not player or not player:IsValid() then return end

  -- 搜索策略（三级，避免"点哪都吸附"）：
  --   1) 20 格内点到月眼 → 传月眼
  --   2) 20 格内点到制作站/神龛（prototyper）/眼骨星空 → 传最近的那个
  --   3) 都没点准 → 放大到 50 格只找月眼/玩家（月眼图标小，保持原来"好点"的手感）
  -- 基地里制作站挨得很近，若一开始就用 50 格，双击地图任何位置都会被吸到某个站上
  local PRECISE_RANGE = 20
  local LOOSE_RANGE = 50

  -- 在指定半径内，按 tag 找离点击点最近的"月眼/地标/玩家"
  local function FindNearest(range, tag)
    local best, best_dist_sq = nil, math.huge

    for _, ent in ipairs(GLOBAL.TheSim:FindEntities(x, 0, z, range, { tag })) do
      -- 排除被拿在手里的物品（眼骨、鱼缸、月眼都可能是物品）
      if ent:IsValid() and not (ent.components.inventoryitem and ent.components.inventoryitem:IsHeld()) then
        local ex, _, ez = ent.Transform:GetWorldPosition()
        local d = (ex - x) * (ex - x) + (ez - z) * (ez - z)
        if d < best_dist_sq then
          best_dist_sq, best = d, ent
        end
      end
    end

    for _, ent in ipairs(GLOBAL.TheSim:FindEntities(x, 0, z, range, { "player" }, { "playerghost" })) do
      -- 排除自己 + 排除鬼魂
      if ent:IsValid() and ent ~= player and not ent:HasTag("playerghost") then
        local ex, _, ez = ent.Transform:GetWorldPosition()
        local d = (ex - x) * (ex - x) + (ez - z) * (ez - z)
        if d < best_dist_sq then
          best_dist_sq, best = d, ent
        end
      end
    end

    return best
  end

  -- 搜索优先级：月眼 > 地标（猪王/格罗姆/虫洞等）> 制作站 > 放宽的月眼。
  -- 地标放在 prototyper 之前：避免点击猪王/格罗姆时被附近基地制作站抢走目标。
  local target = FindNearest(PRECISE_RANGE, "mooneye")
      or FindNearest(PRECISE_RANGE, LANDMARK_TAG)
      or FindNearest(PRECISE_RANGE, "prototyper")
      or FindNearest(LOOSE_RANGE, "mooneye")

  local landx, landz

  if target then
    local tx, _, tz = target.Transform:GetWorldPosition()
    landx, landz = tx, tz
    -- 落点微调：月眼之类是物品（可直接站上去），但制作站/神龛有碰撞体积，
    -- 直接传送到中心会卡在建筑里。这里沿"玩家 → 目标"方向退到目标物理半径之外，
    -- 退出的点若不可通行就退回中心点
    if target.components.inventoryitem == nil and target.Physics ~= nil then
      local px, _, pz = player.Transform:GetWorldPosition()
      local dx, dz = px - tx, pz - tz
      local len = math.sqrt(dx * dx + dz * dz)
      if len > 0.01 then
        local r = target:GetPhysicsRadius(0) + player:GetPhysicsRadius(0) + 0.3
        if r > 0.6 then
          local ox, oz = tx + dx / len * r, tz + dz / len * r
          if TheWorld.Map:IsPassableAtPoint(ox, 0, oz) then
            landx, landz = ox, oz
          end
        end
      end
    end
  else
    -- ⭐ 2026-11-21 布景/房间中心跳转：实体没命中时，看点击点落在哪个 topology 房间，
    -- 房间名命中「地图上有图标的常用布景」清单就跳到该房间中心 node.cent。
    -- 用官方 Map:FindNodeAtPoint(x,0,z)（components/map.lua:902）——按多边形精确判定，
    -- 不会「点哪都吸附」。清单只列用户要求、且地图上有图标的布景。
    -- ROOM_KEYWORDS 已在文件上方 hoist，供传送判定与地图光环列表共用。
    -- 注：绚丽之门(multiplayer_portal)、天体裂隙门(lunarrift_portal)走实体跳转（见上方 LANDMARK_PREFABS），
    -- 它们带 MiniMapEntity 图标，实体位置比房间中心更精确，不需要房间兜底。
    local map = TheWorld.Map
    if map ~= nil and TheWorld.topology ~= nil and TheWorld.topology.nodes ~= nil then
      local node, node_index = map:FindNodeAtPoint(x, 0, z)
      if node ~= nil and node_index ~= nil and node.cent ~= nil then
        local room_id = TheWorld.topology.ids[node_index] or ""
        for _, kw in ipairs(ROOM_KEYWORDS) do
          if string.find(string.lower(room_id), string.lower(kw), 1, true) then
            landx, landz = node.cent[1], node.cent[2]
            break
          end
        end
      end
    end
  end

  if landx == nil then return end

  -- 纯净黑屏过场（关键）：ScreenFade 是 player_common 在【服务端】绑定到玩家实体的方法，
  -- 客户端玩家实体（ThePlayer）根本没有这个方法（之前在客户端调 ThePlayer:ScreenFade 直接崩）。
  -- 服务端调用会 set player_classified.fadetime net var，客户端 replica 监听到后自动执行
  -- 全屏黑屏/渐显，不套用 pocketwatch_warpback 状态图，因此无 wanda 怀表特效与声音。
  -- 先发黑屏信号 → 等客户端黑屏得差不多了再传送+SnapCamera → 渐显，形成顺滑过场。
  player:ScreenFade(false, 0.4)
  player:DoTaskInTime(0.45, function()
    if not player:IsValid() then return end
    if player.Physics then
      player.Physics:Teleport(landx, 0, landz)
    end
    player:SnapCamera()
    -- ⭐ 复用官方 vault_orb 的落点动画 vault_portal_fx（fx.lua:3960，纯视觉无音效）。
    -- 音效已按用户要求去掉（之前的 PlaySound teleport_arrive_FX 不好听）。
    local fx = GLOBAL.SpawnPrefab("vault_portal_fx")
    if fx ~= nil then
      fx.Transform:SetPosition(landx, 0, landz)
    end
    player:ScreenFade(true, 0.4)
    -- ⭐ 传送成功 → 通知客户端关地图（失败在 landx==nil 处已 return，不会触发）。
    -- 用 net_event one-shot：客户端收到才关，没传送成功时地图保持打开供用户继续浏览。
    local classified = player.player_classified
    if classified ~= nil and classified._hslot_teleport_ok ~= nil then
      classified._hslot_teleport_ok:push()
    end
  end)
end

-- ⭐ 5.8.1：收集服务端可传送目标坐标（与 DoMapTeleport 共用 tag / ROOM_KEYWORDS）
local function CollectMapTeleportTargets(player)
  local out = {}
  if not TheWorld.ismastersim then return out end

  local seen = {}
  local function AddPoint(x, z)
    if type(x) ~= "number" or type(z) ~= "number" then return end
    local key = math.floor(x * 4) .. ":" .. math.floor(z * 4)
    if seen[key] then return end
    seen[key] = true
    out[#out + 1] = { x = x, z = z }
  end

  local function AddTagged(tag)
    for _, ent in ipairs(GLOBAL.TheSim:FindEntities(0, 0, 0, 9999, { tag })) do
      if ent:IsValid() and not (ent.components.inventoryitem ~= nil and ent.components.inventoryitem:IsHeld()) then
        local ex, _, ez = ent.Transform:GetWorldPosition()
        AddPoint(ex, ez)
      end
    end
  end

  AddTagged("mooneye")
  AddTagged(LANDMARK_TAG)
  AddTagged("prototyper")

  for _, other in ipairs(GLOBAL.AllPlayers or {}) do
    if other ~= player and other:IsValid() and not other:HasTag("playerghost") then
      local ex, _, ez = other.Transform:GetWorldPosition()
      AddPoint(ex, ez)
    end
  end

  local topology = TheWorld.topology
  if topology ~= nil and topology.nodes ~= nil then
    for i, node in ipairs(topology.nodes) do
      if node.cent ~= nil then
        local room_id = topology.ids[i] or ""
        for _, kw in ipairs(ROOM_KEYWORDS) do
          if string.find(string.lower(room_id), string.lower(kw), 1, true) then
            AddPoint(node.cent[1], node.cent[2])
            break
          end
        end
      end
    end
  end

  print(string.format("[hslot][mapfx][--DIAG] collect targets=%d", #out))
  return out
end

-- 控制台自检：c_hslot_mapfx_targets() 打印服务端目标数（专服/本地房通用）
-- ⚠️ modmain 加载期 TheWorld 可能还是 nil，ismastersim 判定必须放到函数运行时。
GLOBAL.c_hslot_mapfx_targets = function()
  if GLOBAL.TheWorld == nil or not GLOBAL.TheWorld.ismastersim then return {} end
  local list = CollectMapTeleportTargets(GLOBAL.ThePlayer)
  print(string.format("[hslot][mapfx] console targets=%d", #list))
  return list
end

-- RPC：兼容原有地图双击
AddModRPCHandler("hslot_mooneye", "teleport_to_eye", function(player, x, z)
  DoMapTeleport(player, x, z)
end)

-- ⭐ 5.8.1：地图打开时客户端请求权威目标列表，服务端回传坐标串（光环不再依赖客户端实体可见性）
-- 5.8.2 崩溃修复：客户端 RPC handler 必须【两端都注册】，否则专服上
-- CLIENT_MOD_RPC["hslot_mooneye"] 为 nil，GetClientModRPC 会直接崩服（networkclientrpc.lua:1977）。
local map_targets = {}
local _map_targets_rpc = nil

if AddClientModRPCHandler ~= nil then
  AddClientModRPCHandler("hslot_mooneye", "map_targets", function(encoded)
    if GLOBAL.TheNet:IsDedicated() then return end
    map_targets = {}
    if type(encoded) ~= "string" then return end
    for a, b in encoded:gmatch("([^,;]+),([^,;]+)") do
      local x, z = tonumber(a), tonumber(b)
      if x ~= nil and z ~= nil then
        map_targets[#map_targets + 1] = { x = x, z = z }
      end
    end
    print(string.format("[hslot][mapfx][--DIAG] recv targets=%d", #map_targets))
  end)
end

AddModRPCHandler("hslot_mooneye", "request_map_targets", function(player)
  if not TheWorld.ismastersim then return end
  local list = CollectMapTeleportTargets(player)
  local parts = {}
  for _, t in ipairs(list) do
    parts[#parts + 1] = string.format("%.2f,%.2f;", t.x, t.z)
  end
  local encoded = table.concat(parts)
  if _map_targets_rpc == nil then
    -- pcall 兜底：即使对端没注册这个 client RPC，也只跳过本次推送，绝不崩服
    local ok, rpc = pcall(function()
      return GetClientModRPC("hslot_mooneye", "map_targets")
    end)
    _map_targets_rpc = (ok and rpc ~= nil) and rpc or false
  end
  if _map_targets_rpc then
    SendModRPCToClient(_map_targets_rpc, player, encoded)
    print(string.format("[hslot][mapfx][--DIAG] sent bytes=%d", #encoded))
  end
end)


-- 客户端：左键双击触发传送（防拖拽误触）
if not GLOBAL.TheNet:IsDedicated() then
  -- 注：黑屏/渐显过场已由服务端在 teleport_to_eye handler 里通过 player:ScreenFade 驱动
  -- （set player_classified.fadetime net var，客户端自动接收）。客户端玩家实体没有 ScreenFade 方法，
  -- 切勿在客户端调用 ThePlayer:ScreenFade（会报 nil 错误）。

  local _mouse_down_pos = nil
  local _last_click_time = 0  -- 上次左键抬起的时间
  local _last_click_pos = nil -- 上次左键抬起的位置
  local HalfResolution = { x = GLOBAL.RESOLUTION_X / 2, y = GLOBAL.RESOLUTION_Y / 2 }
  local screen_width, screen_height = GLOBAL.TheSim:GetScreenSize()

  local function ScreenPosToWorldPos()
    local screen_w, screen_h = GLOBAL.TheSim:GetPosition()
    local screen_x = (screen_w / screen_width * GLOBAL.RESOLUTION_X - HalfResolution.x) / HalfResolution.x
    local screen_y = (screen_h / screen_height * GLOBAL.RESOLUTION_Y - HalfResolution.y) / HalfResolution.y
    return GLOBAL.TheWorld.minimap.MiniMap:MapPosToWorldPos(screen_x, screen_y, 0)
  end

  local function MouseCallBack(button, down, x, y)
    if button ~= 1000 then return end -- 只处理左键
    if not config.moonrockcrater_teleport then return end

    if down then
      _mouse_down_pos = { x = x, y = y }
      return
    end

    -- 鼠标抬起：检查地图是否打开
    if not GLOBAL.ThePlayer or not GLOBAL.ThePlayer.HUD or not GLOBAL.ThePlayer.HUD:IsMapScreenOpen() then return end

    -- 防止拖拽地图时误触发：鼠标移动超过 20 像素(400)视为拖拽
    if _mouse_down_pos then
      local dx, dy = x - _mouse_down_pos.x, y - _mouse_down_pos.y
      if dx * dx + dy * dy > 400 then return end
    end

    -- 双击检测：两次点击间隔 < 0.5 秒且位置接近（< 40 像素）
    local current_time = GLOBAL.GetTime()
    if _last_click_pos then
      local ddx, ddy = x - _last_click_pos.x, y - _last_click_pos.y
      local time_diff = current_time - _last_click_time
      if time_diff < 0.5 and (ddx * ddx + ddy * ddy) < 1600 then
        -- 双击触发传送
        local targetX, targetZ = ScreenPosToWorldPos()
        -- 黑屏过场由服务端收到 RPC 后通过 player:ScreenFade 驱动，客户端无需也不应调用 ScreenFade
        -- （ThePlayer 在客户端无 ScreenFade 方法）。这里只发 RPC + 关地图。
        GLOBAL.SendModRPCToServer(GLOBAL.MOD_RPC["hslot_mooneye"]["teleport_to_eye"], targetX, targetZ)
        -- ⭐ 不在这里直接关地图：客户端不知道传送成败。改由服务端传送成功后 push net_event
        -- （player_classified 的 hslotTeleportSuccess）→ 客户端监听才 HideMap。
        -- 没传送成功（找不到目标）时地图保持打开，用户可继续浏览。
        _last_click_time = 0
        _last_click_pos = nil
        return
      end
    end

    -- 记录本次点击，作为下次双击检测的基准
    _last_click_time = current_time
    _last_click_pos = { x = x, y = y }
  end

  -- ⚠️ 不能加 `if TheWorld.ismastersim then return end`!
  -- 非专用服务器(玩家自己开房)时 ismastersim 为 true，会跳过注册导致地图点击完全失效。
  -- 外层 `if not IsDedicated()` 已保证“有客户端才进”，专用服务器不会到这里，无需再判断。
  AddPlayerPostInit(function(inst)
    inst:DoTaskInTime(0.1, function()
      GLOBAL.TheInput:AddMouseButtonHandler(MouseCallBack)
    end)
  end)

  -- ═══════════════════════════════════════════════════════
  -- ⭐ 地图悬停旋转光环（纯自绘，极简）：
  -- 不碰官方 staticdecorations / GlobalMapIconsDB / map action（那套深度 hook 易报错）。
  -- 5.8.1 起目标不再来自客户端 FindEntities 真实实体（远处实体不在客户端 sim），
  -- 而是服务端下发的权威坐标列表；光环与双击传送共用同一份目标清单。
  -- 移开就隐藏。目标自己的地图小图标（MiniMapEntity）照常显示，双击传送照常工作。
  -- ═══════════════════════════════════════════════════════
  local UIAnim = GLOBAL.require("widgets/uianim")

  AddClassPostConstruct("screens/mapscreen", function(self)
    if not config.map_teleport_fx then return end

    -- ⭐ 5.8.1：每次打开地图向服务端要一次权威目标坐标（远处实体不在客户端 sim）
    if GLOBAL.MOD_RPC ~= nil and GLOBAL.MOD_RPC["hslot_mooneye"] ~= nil then
      GLOBAL.SendModRPCToServer(GLOBAL.MOD_RPC["hslot_mooneye"]["request_map_targets"])
      print("[hslot][mapfx][--DIAG] request map targets")
    end

    -- 自绘旋转光环（复用官方 vault 地图高亮动画：proximity_pre → proximity_loop）
    -- ⚠️ 必须挂到 self.decorationrootstatic（官方 decoration 的父级），它的父级 decorationroot
    -- 挂在 self.minimap 且 H/V 锚点都是 MIDDLE。挂 self（屏幕中心锚点）会偏到左下角。
    local ring = self.decorationrootstatic:AddChild(UIAnim())
    ring:GetAnimState():SetBank("vaultorbdestination")
    ring:GetAnimState():SetBuild("vaultorbdestination")
    -- ⚠️ UIAnim 没有 SetAlpha 方法（Widget 无此方法）——用 Hide/Show 控制显隐即可。
    -- 曾因 ring:SetAlpha(0) 导致打开地图即崩（modmain.lua:1205）。
    ring:Hide()

    local old_Update = self.OnUpdate
    local fx_timer = 0
    local cur_target = nil
    function self:OnUpdate(dt)
      if old_Update ~= nil then old_Update(self, dt) end
      fx_timer = fx_timer + dt
      if fx_timer < 0.05 then return end -- 20Hz 跟手
      fx_timer = 0

      -- 鼠标屏幕坐标 → 地图坐标 → 世界坐标（照官方 mapscreen 注释示例）
      local sp = GLOBAL.TheInput:GetScreenPosition()
      local wp = self:ScreenPosToWidgetPos(sp)
      local mp = self:WidgetPosToMapPos(wp)
      local wx, wz = self.minimap:MapPosToWorldPos(mp.x, mp.y, 0)

      -- ⭐ 5.8.1：从服务端下发的权威坐标列表里找最近目标（远处依然能显示）
      local best, best_d, best_key = nil, math.huge, nil
      for _, t in ipairs(map_targets) do
        local d = (t.x - wx) ^ 2 + (t.z - wz) ^ 2
        if d < best_d then
          best_d, best = d, t
          best_key = string.format("%.2f:%.2f", t.x, t.z)
        end
      end

      -- 目标判定：必须已探索（CanSeePointOnMiniMap）
      if best ~= nil and self.owner ~= nil and self.owner.CanSeePointOnMiniMap then
        if not self.owner:CanSeePointOnMiniMap(best.x, 0, best.z) then best = nil end
      end

      if best == nil then
        if cur_target ~= nil then
          ring:Hide(); cur_target = nil
        end
        return
      end

      -- 换目标才重播动画（同一目标只更新位置，不打断旋转循环）；坐标串做稳定 key
      if best_key ~= cur_target then
        ring:GetAnimState():PlayAnimation("proximity_pre", false)
        ring:GetAnimState():PushAnimation("proximity_loop", true)
        cur_target = best_key
      end
      -- 光环跟随目标地图位置（官方同款：w,h 取半屏，SetPosition(mx*w, my*h)）
      local mx, my = self.minimap:WorldPosToMapPos(best.x, best.z, 0)
      local w, h = GLOBAL.TheSim:GetScreenSize()
      w, h = w * 0.5, h * 0.5
      ring:SetPosition(mx * w, my * h, 0)
      ring:SetScale(0.9, 0.9, 1)
      ring:Show()
    end
  end)
end

-- 挖孔月岩旧传送逻辑
AddPrefabPostInit("moonrockcrater", function(inst)
  if not TheWorld.ismastersim then return end
  if not inst.components.inspectable then return end

  local old = inst.components.inspectable.GetDescription
  inst.components.inspectable.GetDescription = function(self, viewer)
    if viewer and viewer:HasTag("player") and viewer:IsValid() then
      if config.moonrockcrater_teleport then
        GenericMoonEyeTeleport(self.inst, viewer, { "chester_eyebone", "hutch_fishbowl" })
      end
    end
    return old(self, viewer)
  end
end)

-- 黄色月眼：地图揭示月台/中庭柱子 + 开箱子（可同步触发）
-- 地面 → room:MoonbaseOne（月亮石布景） | 洞穴 → entity:pillar_atrium（中庭柱子）
AddPrefabPostInit("yellowmooneye", function(inst)
  EnsureMooneyeCollectNetvar(inst) -- 两端都建采集状态 netvar（装备栏 itemtile 用）
  if not TheWorld.ismastersim then
    return inst
  end
  SetupMooneyeAutoCollect(inst, "yellow_fish") -- ⭐ 4.8.2：右键检查切换自动采集
  local old_GetDescription = inst.components.inspectable.GetDescription
  inst.components.inspectable.GetDescription = function(self, viewer)
    if viewer and viewer:HasTag("player") and viewer:IsValid() then
      -- ⭐ 4.8.2：右键检查切换自动采集（独立于空间开关，不受 colormooneye_toggle 影响）
      if inst._hslot_toggle_collect then inst._hslot_toggle_collect(viewer) end
      if config.mooneye_map_reveal then
        RevealSetPieceLocation(viewer, {
          { type = "room", keyword = "Moonbase", label = "月亮石[地面]" },
          { type = "room", keyword = "Altar", label = "圣地祭坛[洞穴]" }, -- AltarRoom 布景
        })
      end
      if config.colormooneye_toggle then
        TogglePocketDimensionChestFromItem(viewer, "yellow_fish")
      end
    end
    return old_GetDescription(self, viewer)
  end
end)

-- 橙色月眼：地图揭示宠物巢穴/梦魇疯猪 + 开箱子（可同步触发）
-- entity:critterlab（宠物巢穴）有显式 tag 可靠 | entity:daywalker 梦魇疯猪
AddPrefabPostInit("orangemooneye", function(inst)
  EnsureMooneyeCollectNetvar(inst) -- 两端都建采集状态 netvar（装备栏 itemtile 用）
  if not TheWorld.ismastersim then
    return inst
  end
  SetupMooneyeAutoCollect(inst, "orange_fish") -- ⭐ 4.8.2：右键检查切换自动采集
  local old_GetDescription = inst.components.inspectable.GetDescription
  inst.components.inspectable.GetDescription = function(self, viewer)
    if viewer and viewer:HasTag("player") and viewer:IsValid() then
      -- ⭐ 4.8.2：右键检查切换自动采集（独立于空间开关）
      if inst._hslot_toggle_collect then inst._hslot_toggle_collect(viewer) end
      if config.mooneye_map_reveal then
        RevealSetPieceLocation(viewer, {
          { type = "entity", prefab = "critterlab", label = "宠物巢穴[地面]" },
          { type = "entity", prefab = "daywalker_pillar", label = "梦魇疯猪[洞穴]" },
          { type = "entity", prefab = "daywalker", label = "梦魇疯猪[洞穴]" },
        })
      end
      if config.colormooneye_toggle then
        TogglePocketDimensionChestFromItem(viewer, "orange_fish")
      end
    end
    return old_GetDescription(self, viewer)
  end
end)

-- 紫色月眼：地图揭示格罗姆雕像/猪王/迷宫废墟 + 开箱子（可同步触发）
-- 地面 → room:PigKingdom（猪王布景）→ room:Deciduous（格罗姆池塘）
-- 洞穴 → room:Walled（迷宫废墟）→ room:RuinedCity（远古遗迹）
AddPrefabPostInit("purplemooneye", function(inst)
  EnsureMooneyeCollectNetvar(inst) -- 两端都建采集状态 netvar（装备栏 itemtile 用）
  if not TheWorld.ismastersim then
    return inst
  end
  SetupMooneyeAutoCollect(inst, "purple_fish") -- ⭐ 4.8.2：右键检查切换自动采集
  local old_GetDescription = inst.components.inspectable.GetDescription
  inst.components.inspectable.GetDescription = function(self, viewer)
    if viewer and viewer:HasTag("player") and viewer:IsValid() then
      -- ⭐ 4.8.2：右键检查切换自动采集（独立于空间开关）
      if inst._hslot_toggle_collect then inst._hslot_toggle_collect(viewer) end
      if config.mooneye_map_reveal then
        RevealSetPieceLocation(viewer, {
          { type = "room", keyword = "PigKing", label = "猪王花园[地面]" },
          { type = "room", keyword = "Deciduous", label = "格罗姆池塘[地面]" },
          { type = "room", keyword = "Guarden", label = "围墙花园[洞穴]" }, -- 匹配 RuinedGuarden / LabyrinthGuarden（内含WalledGarden布景）
          { type = "room", keyword = "ToadstoolArena", label = "毒菌蟾蜍竞技场[洞穴]" }, -- 匹配 ToadstoolArenaMud / ToadstoolArenaCave
        })
      end
      if config.colormooneye_toggle then
        TogglePocketDimensionChestFromItem(viewer, "purple_fish")
      end
    end
    return old_GetDescription(self, viewer)
  end
end)

-- 共享空间设置
-- 兔洞格子相关修改（反鲜）
AddPrefabPostInit("rabbitkinghorn_container", function(inst)
  if not TheWorld.ismastersim then
    return inst
  end
  -- 无限堆叠
  if config.infinite_stack and inst.components.container then
    inst.components.container:EnableInfiniteStackSize(true)
  end
  -- 兔洞反鲜
  if config.preserve_settings then
    if inst.components.preserver == nil then
      inst:AddComponent("preserver")
    end
    inst.components.preserver:SetPerishRateMultiplier(-36)
  end
  -- 定时整理修复（每6秒自动排序+修复至100%）
  if config.auto_sort_repair then
    local task = inst:DoPeriodicTask(6, function()
      DoSortAndRepair(inst)
    end)
    inst:ListenForEvent("onremove", function()
      task:Cancel()
    end)
  end
end)

-- 修改暗影格子属性（腐败）
AddPrefabPostInit("shadow_container", function(inst)
  -- 只在主机端执行修改
  if not TheWorld.ismastersim then
    return inst
  end
  -- 无限堆叠
  if config.infinite_stack and inst.components.container then
    inst.components.container:EnableInfiniteStackSize(true)
  end
  -- 腐烂加快
  if config.preserve_settings then
    if inst.components.preserver == nil then
      inst:AddComponent("preserver")
    end
    inst.components.preserver:SetPerishRateMultiplier(36)
  end
  -- 定时整理降级（每6秒自动排序+降级至6%）
  if config.auto_sort_repair then
    local task = inst:DoPeriodicTask(6, function()
      DoSortAndRepair(inst)
    end)
    inst:ListenForEvent("onremove", function()
      task:Cancel()
    end)
  end

  -- 结束
end)

-- 绿色月眼打开兔洞格子
AddPrefabPostInit("greenmooneye", function(inst)
  EnsureMooneyeCollectNetvar(inst) -- 两端都建采集状态 netvar（装备栏 itemtile 用）
  if not TheWorld.ismastersim then
    return inst
  end
  SetupMooneyeAutoCollect(inst, "rabbitkinghorn") -- ⭐ 4.8.2：右键检查切换自动采集
  -- 劫持检查方法，调用通用抽象函数
  local old_GetDescription = inst.components.inspectable.GetDescription
  inst.components.inspectable.GetDescription = function(self, viewer)
    -- ⭐ 4.8.2：右键检查切换自动采集（独立于空间开关）
    if viewer and viewer:HasTag("player") and viewer:IsValid()
        and inst._hslot_toggle_collect then
      inst._hslot_toggle_collect(viewer)
    end
    if config.colormooneye_toggle then
      TogglePocketDimensionChestFromItem(viewer, "rabbitkinghorn")
    end
    return old_GetDescription(self, viewer)
  end
end)

-- 红色月眼打开暗影格子
AddPrefabPostInit("redmooneye", function(inst)
  EnsureMooneyeCollectNetvar(inst) -- 两端都建采集状态 netvar（装备栏 itemtile 用）
  if not TheWorld.ismastersim then
    return inst
  end
  SetupMooneyeAutoCollect(inst, "shadow") -- ⭐ 4.8.2：右键检查切换自动采集
  -- 劫持检查方法，调用通用抽象函数
  local old_GetDescription = inst.components.inspectable.GetDescription
  inst.components.inspectable.GetDescription = function(self, viewer)
    -- ⭐ 4.8.2：右键检查切换自动采集（独立于空间开关）
    if viewer and viewer:HasTag("player") and viewer:IsValid()
        and inst._hslot_toggle_collect then
      inst._hslot_toggle_collect(viewer)
    end
    if config.colormooneye_toggle then
      TogglePocketDimensionChestFromItem(viewer, "shadow")
    end
    return old_GetDescription(self, viewer)
  end
end)

-- 蓝色月眼打开自制格子（古董船 4x4 空间）
AddPrefabPostInit("bluemooneye", function(inst)
  EnsureMooneyeCollectNetvar(inst) -- 两端都建采集状态 netvar（装备栏 itemtile 用）
  if not TheWorld.ismastersim then
    return inst
  end
  SetupMooneyeAutoCollect(inst, "hslot") -- ⭐ 4.8.2：右键检查切换自动采集
  local old_GetDescription = inst.components.inspectable.GetDescription
  inst.components.inspectable.GetDescription = function(self, viewer)
    -- ⭐ 4.8.2：右键检查切换自动采集（独立于空间开关）
    if viewer and viewer:HasTag("player") and viewer:IsValid()
        and inst._hslot_toggle_collect then
      inst._hslot_toggle_collect(viewer)
    end
    if config.colormooneye_toggle then
      TogglePocketDimensionChestFromItem(viewer, "hslot")
    end
    return old_GetDescription(self, viewer)
  end
end)

-- 给 rabbitkinghorn_container 和 shadow_container 添加原生 buttoninfo 按钮
SetupOneButtonPerContainer()

-- 为所有口袋空间添加：注册世界 + 无限堆叠 + 保鲜 + 整理按钮
local POCKET_MAP = {
  hslot_container = "hslot",
  purple_fish_box = "purple_fish",
  orange_fish_box = "orange_fish",
  yellow_fish_box = "yellow_fish",
}
local sortonly_btn_fn = function(inst, doer)
  if inst.components.container ~= nil then
    ArrangeContainerItems(inst)
  elseif inst.replica.container ~= nil and not inst.replica.container:IsBusy() then
    SendRPCToServer(RPC.DoWidgetButtonAction, nil, inst, nil)
  end
end
local sortonly_validfn = function(inst)
  return inst.replica.container ~= nil and not inst.replica.container:IsEmpty()
end

-- ====================================================================
-- ⭐ 5.7.2 彩虹宝石能力统一
-- 四色口袋空间（蓝/紫/橙/黄）：≥16 颗 → 修复至100% + 复制包裹最多6个
-- 绿眼（兔洞）：基础整理修复 + ≥16 颗 → 再叠加 可堆叠+16、复制包裹最多6个
-- 红眼（暗影）：基础整理降级 + ≥16 颗 → 再叠加 可堆叠×2、复制包裹最多6个
-- ⚠️ 绿/红的 6s 定时任务只调 DoSortAndRepair，绝不触发宝石；只有点按钮才生效。
-- ====================================================================
local GEM_MIN = 16
local COPY_MAX = 6

-- 容器内彩虹宝石计数 + 记录消耗槽（堆 >40 时不能直接整堆 RemoveItemBySlot）
local function ScanGems(container)
  local total, slot = 0, nil
  for i = 1, container:GetNumSlots() do
    local item = container:GetItemInSlot(i)
    if item and item:IsValid() and item.prefab == "opalpreciousgem" then
      total = total + (item.components.stackable and item.components.stackable:StackSize() or 1)
      if slot == nil then slot = i end
    end
  end
  return total, slot
end

local function ConsumeOneGem(container, gem_slot)
  local gem = container:GetItemInSlot(gem_slot)
  if gem == nil then return end
  local st = gem.components.stackable
  if st ~= nil and st:StackSize() > 1 then
    -- ⚠️ 不能整堆 RemoveItemBySlot：宝石原上限 40，堆 >40 会被 DropOverstackedExcess 丢地上
    local one = st:Get(1)
    if one ~= nil then one:Remove() end
  else
    local one = container:RemoveItemBySlot(gem_slot)
    if one ~= nil then one:Remove() end
  end
end

-- 可堆叠物品加成：mode="add" 每堆 +amount；mode="mul" 每堆 ×amount（跳过宝石自身）
local function BoostStackables(container, mode, amount)
  local did = false
  for i = 1, container:GetNumSlots() do
    local item = container:GetItemInSlot(i)
    if item and item:IsValid() and item.prefab ~= "opalpreciousgem"
        and item.components.stackable then
      local st = item.components.stackable
      local old = st:StackSize()
      local newsize = (mode == "mul") and (old * amount) or (old + amount)
      if newsize ~= old then
        st:SetStackSize(newsize)
        did = true
      end
    end
  end
  return did
end

-- 深度复制第一个包裹（含内部物品），最多 max 份；空间不够就少复制，绝不硬塞。
local function CopyBundles(container, max)
  local first = nil
  for i = 1, container:GetNumSlots() do
    local item = container:GetItemInSlot(i)
    if item and item:IsValid() and item:HasTag("bundle")
        and item.components.unwrappable and item.components.unwrappable.itemdata then
      first = item
      break
    end
  end
  if first == nil then return 0 end

  local copied = 0
  for _ = 1, max do
    if container:CanAcceptCount(first, 1) <= 0 then break end
    local copy = SpawnPrefab(first.prefab)
    if copy == nil then break end
    local src = first.components.unwrappable
    if src.itemdata and copy.components.unwrappable then
      local itemdata_copy = {}
      for k, v in ipairs(src.itemdata) do itemdata_copy[k] = deepcopy(v) end
      copy.components.unwrappable.itemdata = itemdata_copy
      copy.components.unwrappable.origin = src.origin
      if copy.components.unwrappable.onwrappedfn then
        copy.components.unwrappable.onwrappedfn(copy, #itemdata_copy)
      end
    end
    container:GiveItem(copy)
    copied = copied + 1
  end
  return copied
end

local SHOW_GEM_POWER_SAY = false
local function SayGemPower(doer, text)
  if not SHOW_GEM_POWER_SAY then return end
  if doer and doer.components.talker then doer.components.talker:Say(text) end
end

-- skip_arrange=true：绿/红按钮已在 btn_fn 里做过 DoSortAndRepair，别重复整理。
local function MakeGemPowerBtn(effect_fn, say_text, skip_arrange)
  return function(inst, doer)
    if inst.components.container ~= nil then
      if not skip_arrange then ArrangeContainerItems(inst) end
      local container = inst.components.container
      local total, gem_slot = ScanGems(container)
      if total >= GEM_MIN then
        if effect_fn(container) then
          ConsumeOneGem(container, gem_slot)
          SayGemPower(doer, say_text)
        else
          SayGemPower(doer, "没有需要处理的物品 󰀐")
        end
      else
        SayGemPower(doer, "需要至少 " .. GEM_MIN .. " 颗彩虹宝石 󰀐")
      end
    elseif inst.replica.container ~= nil and not inst.replica.container:IsBusy() then
      SendRPCToServer(RPC.DoWidgetButtonAction, nil, inst, nil)
    end
  end
end

-- 四色统一效果：修复至100% + 复制包裹最多6个
local function CommonGemEffect(container)
  local fixed = RepairAllInContainer(container)
  local copied = CopyBundles(container, COPY_MAX)
  return fixed or copied > 0
end

local common_gem_power_fn = MakeGemPowerBtn(CommonGemEffect, "焕然一新 + 礼尚往来 󰀏󰀏󰀏")
local hslot_btn_fn = common_gem_power_fn    -- 蓝
local purple_power_fn = common_gem_power_fn -- 紫
local orange_power_fn = common_gem_power_fn -- 橙
local yellow_power_fn = common_gem_power_fn -- 黄

-- 绿眼：基础修复100%已在 btn_fn 做；宝石再叠加 可堆叠+16 + 复制最多6个
gem_green_btn_fn = MakeGemPowerBtn(function(container)
  local boosted = BoostStackables(container, "add", 16)
  local copied = CopyBundles(container, COPY_MAX)
  return boosted or copied > 0
end, "堆塔+16 + 礼尚往来 󰀏󰀏󰀏", true)

-- 红眼：基础降级6%已在 btn_fn 做；宝石再叠加 可堆叠×2 + 复制最多6个
gem_red_btn_fn = MakeGemPowerBtn(function(container)
  local boosted = BoostStackables(container, "mul", 2)
  local copied = CopyBundles(container, COPY_MAX)
  return boosted or copied > 0
end, "堆塔翻倍 + 礼尚往来 󰀏󰀏󰀏", true)

local GEM_POWER_BTN_FN = {
  purple_fish_box = purple_power_fn,
  orange_fish_box = orange_power_fn,
  yellow_fish_box = yellow_power_fn,
}
for prefab_name, world_key in pairs(POCKET_MAP) do
  AddPrefabPostInit(prefab_name, function(inst)
    if not TheWorld.ismastersim then return end
    -- 注册到世界（首次创建 + 存档加载时重新注册）
    if TheWorld:GetPocketDimensionContainer(world_key) == nil then
      TheWorld:SetPocketDimensionContainer(world_key, inst)
    end
    -- 给服务端的 container widget 补上按钮回调（text+position 已在 params 中定义）
    if inst.components.container ~= nil and inst.components.container.widget ~= nil then
      inst.components.container.widget.buttoninfo = inst.components.container.widget.buttoninfo or {}
      if prefab_name == "hslot_container" then
        inst.components.container.widget.buttoninfo.fn = hslot_btn_fn
      elseif GEM_POWER_BTN_FN[prefab_name] ~= nil then
        inst.components.container.widget.buttoninfo.fn = GEM_POWER_BTN_FN[prefab_name] -- 紫/橙/黄专属增强
      else
        inst.components.container.widget.buttoninfo.fn = sortonly_btn_fn
      end
      inst.components.container.widget.buttoninfo.validfn = sortonly_validfn
    end
    -- 无限堆叠
    if config.infinite_stack and inst.components.container then
      inst.components.container:EnableInfiniteStackSize(true)
    end
    -- 保鲜
    if config.preserve_settings then
      if inst.components.preserver == nil then
        inst:AddComponent("preserver")
      end
      if prefab_name == "hslot_container" then
        inst:AddTag("fridge")
      end
      inst.components.preserver:SetPerishRateMultiplier(0)
    end
  end)
end

-- 在 container_replica 构造时补上按钮回调（客户端用）
-- params 已有 buttoninfo 结构（含 text/position），但 fn/validfn 需在此补上
AddClassPostConstruct("components/container_replica", function(self)
  if not POCKET_MAP[self.inst.prefab] then return end
  if self.widget and self.widget.buttoninfo and self.widget.buttoninfo.fn == nil then
    self.widget.buttoninfo.fn = sortonly_btn_fn
    self.widget.buttoninfo.validfn = sortonly_validfn
  end
end)

-- ====================================================================
-- 客户端：让口袋维度容器参与「制作时从容器里取材料」
-- ====================================================================
-- 官方链路（DST scripts）：
--   inventory_classified.lua:267-280  Has(prefab, amount, checkallcontainers=true)
--     → inventory_replica:GetOpenContainers()            (inventory_replica.lua:329)
--       → 客户端分支只收 `v.inst.entity:IsVisible()` 的容器 (:335)
--     → container_replica:Has()                          (container_replica.lua:445)
--
-- 而官方的口袋维度容器 prefab（prefabs/pocketdimensioncontainers.lua:40）是
-- `inst.entity:Hide()` 的隐藏实体，本 mod 的 hslot_container 照抄同一套结构，
-- 于是客户端的「已打开容器列表」永远是空的：
--   主机   → 走服务端 components.inventory.opencontainers（无可见性过滤）→ 正常
--   客户端 → 走 HUD.controls.containers 的可见性过滤 → 被跳过 → 只能算背包
-- 红/绿眼（shadow_container / rabbitkinghorn_container）用的就是官方这个
-- prefab 工厂，所以**原版同样有这个限制**，不是本次改造引入的。
--
-- 修法：只放宽「可见性」这一条，其余判断（IsValid / classified / opener /
-- IsReadOnlyContainer / excludefromcrafting）全部保持官方原样。
if not GLOBAL.TheNet:IsDedicated() then
  AddClassPostConstruct("components/inventory_replica", function(self)
    local _GetOpenContainers = self.GetOpenContainers
    function self:GetOpenContainers()
      local oc = _GetOpenContainers(self)
      -- 服务端分支直接返回 components.inventory.opencontainers，不需要补
      if oc == nil or self.inst.components.inventory ~= nil then
        return oc
      end
      local controls = self.inst.HUD ~= nil and self.inst.HUD.controls or nil
      local list = controls ~= nil and controls.containers or nil
      if list ~= nil then
        for k, v in pairs(list) do
          if v ~= nil and k:IsValid() and k:HasTag("pocketdimension_container") then
            oc[k] = true
          end
        end
      end
      return oc
    end
  end)
end

-- 在世界初始化后创建各色口袋空间
AddPrefabPostInit("world", function(inst)
  if not TheWorld.ismastersim then return end
  -- 等 3 帧确保存档实体已恢复，只创建尚不存在的
  local spawn_task
  local frame_count = 0
  spawn_task = inst:DoPeriodicTask(0, function()
    frame_count = frame_count + 1
    if frame_count < 4 then return end -- 前 3 帧不做事，等存档恢复

    local TO_SPAWN = {
      hslot = "hslot_container",
      purple_fish = "purple_fish_box",
      orange_fish = "orange_fish_box",
      yellow_fish = "yellow_fish_box",
    }
    for key, prefab in pairs(TO_SPAWN) do
      if TheWorld:GetPocketDimensionContainer(key) == nil then
        SpawnPrefab(prefab)
      end
    end
    spawn_task:Cancel()
  end)
end)

-- 客户端：调大这两个容器按钮的字体
if not GLOBAL.TheNet:IsDedicated() then
  local HslotVaultList = require("widgets/hslot_vault_list")
  local Image = GLOBAL.require("widgets/image")
  -- ⭐ 5.6.4：四色（含蓝眼）统一回退到 HslotVaultList 滚动面板。
  -- 5.5.6~5.6.3 官方原生 160 格外框/纯色底板/圆角玻璃等方案全部弃用
  --（拖动反复被叠层抢命中 + GetSize 数字坑；且客机卡顿实测与原生无关，是网络延迟）。
  -- OfficialScroll / OfficialFrame 两个原型模块都不再 require。

  -- 月眼仓库：四个口袋空间共用同一套列表界面，只换底色 / 关闭用的 key。
  --   r,g,b   : 9-slice 底色的 RGB —— 取对应**宝石**的色调
  --             （蓝宝石 / 紫宝石 / 橙宝石 / 黄宝石），半透明后正好是同一系的不同色
  --   key     : TheWorld:GetPocketDimensionContainer 的世界 key
  -- 位置不再需要参数：面板默认就是屏幕正中，之后拖动的位置按容器分开记忆。
  -- 已删除任何"右移让位"（面板自身 260 + 官方容器层 300）——会挤到别的格子 UI。
  -- ⭐ 5.6.4：蓝眼回归 HslotVaultList，四色统一同一套滚动 UI。
  -- 5.5.7~5.6.3 把蓝眼临时移出换皮表、改走官方原生 160 格做客机卡顿对照测试，
  -- 实测结论：官方原生在客机【一样卡】→ 卡顿不在我们的 UI，而在网络传输（160 槽 netvar 同步）。
  -- 原生方案还带来右键拖动被叠层抢命中等一连串问题，故回退。
  -- ⚠️ 蓝眼的 fridge tag / 无限堆叠 / 宝石按钮回调在 POCKET_MAP 循环里，和 theme 无关，照常生效。
  local VAULT_THEMES = {
    hslot_container = { r = 0.28, g = 0.52, b = 0.95, key = "hslot" }, -- 蓝宝石（回归）
    purple_fish_box = { r = 0.68, g = 0.34, b = 0.92, key = "purple_fish" }, -- 紫宝石
    orange_fish_box = { r = 1.00, g = 0.58, b = 0.16, key = "orange_fish" }, -- 橙宝石
    yellow_fish_box = { r = 1.00, g = 0.86, b = 0.18, key = "yellow_fish" }, -- 黄宝石
  }

  -- 官方 ContainerWidget 的处置方式：
  --   false（默认/原本形式）= self:Hide()，界面最干净。
  --     ⚠️ 代价：客户端 inventory_replica:GetOpenContainers() 要求 widget 可见，
  --     藏掉之后这个容器不算「已打开」，于是
  --       ① Shift+左键快速转移失效
  --       ② 制作时不会把容器里的材料算进去（能存能取，但做东西用不上）
  --   true = 保持 widget 可见、只藏内容（底图/按钮/槽位），上面两条功能恢复。
  local VAULT_KEEP_WIDGET_VISIBLE = true

  -- ⭐ 5.5.8 --DIAG：记录轮盘点击 → 服务端处理 → 客户端 Open 的端到端延迟（含网络）。
  -- 只在点轮盘时打点，其他方式打开容器没有基准，日志里会标 n/a。
  local PERF_TOGGLE_T = {}
  local function PerfNowMs()
    return GetTimeRealSeconds() * 1000
  end

  -- 快捷键 H：开关切斯特月眼轮盘 UI 的显示（整个图标 Show/Hide，不改变张嘴状态）
  -- 与 chester_dial 配置组合：都关则不创建 UI；dial 关 + H 开则创建但初始隐藏，H 可唤出。
  -- 参考「简易宠物增强 3587643283」modmain.lua:661：AddKeyDownHandler
  if config.pocket_hotkey then
    TheInput:AddKeyDownHandler(KEY_H, function()
      if ThePlayer == nil or not ThePlayer:IsValid() then return end
      local hud = ThePlayer.HUD
      if hud == nil or hud:IsChatInputScreenOpen() or hud:IsPauseScreenOpen()
          or hud:IsConsoleScreenOpen() then
        return
      end
      local active = TheFrontEnd:GetActiveScreen()
      if active ~= nil and active.name ~= "HUD" then return end
      -- ⚠️ dial 挂在 Controls 实例（AddClassPostConstruct 的 self），
      --    而 ThePlayer.HUD 是 PlayerHud，Controls 在 hud.controls 下（不是 hud 本身）。
      local dial = hud.controls ~= nil and hud.controls.hslot_chester_dial or nil
      if dial == nil then return end
      if dial:IsVisible() then
        dial:Hide()
        dial._user_visible = false
        if dial.is_open then dial:Close() end
      else
        dial:Show()
        dial._user_visible = true
      end
    end)
  end

  -- 客户端：给月眼仓库找一个合适的挂载点。
  -- ⚠️ 不要用 self:AddChild（挂到 controls 末尾）：
  --   controls.lua:294 的鼠标跟随层 self.mousefollow 是在 ctor 里建的，
  --   而"手上的物品"（ActiveItem）就渲染在 mousefollow 下面
  --   （inventorybar.lua:1504 `mousefollow:AddChild(ItemTile(item))`）。
  --   末尾追加的 root 会盖住 mousefollow → 拿起物品往仓库里放时看不见手持图标。
  -- ✅ 照搬「简易存储 3383078008」main/ui.lua:10-20 的挂载：
  --   挂到 containerroot.parent（外层 containerroot），自己 SetScale(GetHUDScale())
  --   并 hook SetHUDSize 实时跟随。和简存逐行一致 —— 面板布局既然照抄简存
  --   （680×420 / 15列 / gridroot 0.6 / (0,-30)），挂载也必须同款才能像素级对齐。

  -- ===== 切斯特月眼轮盘（A 版）=====
  -- ⚠️ 必须挂 bottomright_root（Insight 同款 HUD 交互层），自建 root 拿不到鼠标焦点
  --    → ImageButton 不响应点击、像静态 UI。bottomright_root 自带 HUD 缩放（controls.lua:563）。
  -- 创建条件：dial 开 或 H 快捷键开（H 开时即使 dial 关也要创建，才能按 H 唤出）。
  -- 两个都关 → 完全不创建（UI 不显示也没法打开）。
  -- 注意 ~= false：本地测试时配置缓存可能没有新键，GetModConfigData 返回 nil 视为开。
  local create_dial = (config.chester_dial ~= false) or (config.pocket_hotkey ~= false)
  if create_dial then
    local ChesterDial = require("widgets/hslot_chester_dial")

    -- ⭐ 鼠标放在轮盘上不再抢 WASD：不用 SetModFocus（它会把 PlayerController:IsEnabled()
    --    整个关掉，键盘移动也跟着失效）。改为只吞 PRIMARY/SECONDARY 两个鼠标控制，
    --    键盘移动键完全放行；命中和视觉 hover 都复用 widget 的同一套坐标判定。
    AddClassPostConstruct("components/playercontroller", function(self)
      local old_OnControl = self.OnControl
      -- down/up 必须配对：记录"这次按下是否被我们吞掉"，松手时按同一判据放行，
      -- 否则「轮盘外按下→移进轮盘松手」会让官方 OnLeftClick(true) 没有配对的 false。
      self._hslot_dial_swallowed = {}
      function self:OnControl(control, down)
        if control == GLOBAL.CONTROL_PRIMARY or control == GLOBAL.CONTROL_SECONDARY then
          local key = (control == GLOBAL.CONTROL_PRIMARY) and "primary" or "secondary"
          if down then
            local owner = GLOBAL.ThePlayer
            local hud = owner ~= nil and owner.HUD or nil
            local dial = hud ~= nil and hud.controls ~= nil and hud.controls.hslot_chester_dial or nil
            local hit = false
            if dial ~= nil and dial:IsVisible() and dial.HitTest ~= nil then
              local sp = GLOBAL.TheInput:GetScreenPosition()
              hit = dial:HitTest(sp.x, sp.y) ~= nil
            end
            self._hslot_dial_swallowed[key] = hit
            if hit then return true end -- 只挡世界输入，WASD 继续有效
          elseif self._hslot_dial_swallowed[key] then
            self._hslot_dial_swallowed[key] = false
            return true
          end
        end
        return old_OnControl(self, control, down)
      end
    end)

    AddClassPostConstruct("widgets/controls", function(self)
      self.hslot_chester_dial = self.bottomright_root:AddChild(ChesterDial(
        function(key)
          -- ⭐ 5.5.8 --DIAG：轮盘点击打点，量化客机网络往返 + 服务端处理
          PERF_TOGGLE_T[key] = PerfNowMs()
          -- 复用现有通用 RPC：服务端 TogglePocketDimensionChest(player, key)
          SendModRPCToServer(MOD_RPC["hslot_pocket"]["toggle"], key)
        end,
        config.moon_eye_unlock, -- 解锁机制是否启用
        function(key)
          -- 未解锁月眼点击 → 请求服务端扫描解锁（服务端验证持有）
          SendModRPCToServer(MOD_RPC["hslot_pocket"]["unlock"], key)
        end,
        function()
          -- ⭐ 4.6.2：轮盘打开/关闭 → 后台扫描解锁（彩虹全解锁 + 逐月眼），静默
          SendModRPCToServer(MOD_RPC["hslot_pocket"]["scan_unlock"])
        end,
        function()
          -- ⭐ 4.8.1：关闭切斯特轮盘 → 关全部月眼空间并记录快照
          SendModRPCToServer(MOD_RPC["hslot_pocket"]["ui_close_all"])
        end,
        function()
          -- ⭐ 4.8.1：打开切斯特轮盘 → 恢复关闭前打开的那几个空间
          SendModRPCToServer(MOD_RPC["hslot_pocket"]["ui_restore"])
        end
      ))
      local dial = self.hslot_chester_dial
      -- ⚠️ 位置由 widget 构造里统一处理（存档位置优先，默认 -154,110）——
      --    这里绝不能再 SetPosition，否则覆盖存档位置导致记忆失效。

      -- 初始显示：dial 配置开才显示；dial 关（但 H 开）时初始隐藏，等 H 唤出。
      dial._user_visible = (config.chester_dial ~= false)
      if dial._user_visible then dial:Show() else dial:Hide() end

      -- 周期任务只管「鬼魂强制隐藏」，不再每帧 Show（否则覆盖 H 的隐藏意图）。
      -- 复活时恢复到 _user_visible（用户/H 决定的显示状态）。
      local task = self.inst:DoPeriodicTask(0.25, function()
        if not self.inst:IsValid() then return end
        local player = GLOBAL.ThePlayer
        local is_ghost = player ~= nil and player:IsValid() and player:HasTag("playerghost")
        if is_ghost then
          if dial:IsVisible() then dial:Hide() end
        else
          -- 复活：若用户意图是显示但当前隐藏，恢复（但不主动打开已关的轮盘）
          if dial._user_visible and not dial:IsVisible() then dial:Show() end
        end
      end)
      self.inst:ListenForEvent("onremove", function()
        task:Cancel()
      end)
    end)
  end

  -- 外层在 mousefollow 之前建，z 序安全；面板自身不缩放，只有 gridroot 缩 0.6。
  AddClassPostConstruct("widgets/controls", function(self)
    local Widget = GLOBAL.require("widgets/widget")
    local root = self.containerroot.parent -- 外层 containerroot（z 序在 mousefollow 之前）
    self.hslot_vault_root = root:AddChild(Widget("hslot_vault_root"))
    self.hslot_vault_root:SetScale(GLOBAL.TheFrontEnd:GetHUDScale())

    local old_SetHUDSize = self.SetHUDSize
    function self:SetHUDSize(...)
      self.hslot_vault_root:SetScale(GLOBAL.TheFrontEnd:GetHUDScale())
      return old_SetHUDSize(self, ...)
    end
  end)

  AddClassPostConstruct("screens/playerhud", function(self)
    -- ⭐ 2026-11-21：已删除「制作栏开/关时让面板平移 260」的 OpenCrafting/CloseCrafting hook。
    -- 原因：那个让位的 ApplyPos(true) 与中键复位的 ApplyPos(true) 互相打断，
    -- 且制作栏开着时中键"复位"到 260 而非屏幕中心 → 用户感知为复位失效。
    -- 现在面板默认位置恒为屏幕正中，位置只由用户拖动偏移决定，中键永远回中心。

    -- ESC 关闭月眼仓库面板（照搬简存 main/ui.lua:106-118 的 OnControl hook）。
    -- 面板自己不是 screen、吃不到 CONTROL_PAUSE，所以在 playerhud 层拦；
    -- 只在有仓库面板打开时吞掉 ESC，否则交还原版（保留暂停菜单）。
    local old_OnControl = self.OnControl
    function self:OnControl(control, down)
      if control == CONTROL_PAUSE and not down then
        local controls = self.controls
        if controls ~= nil and controls.containers ~= nil then
          for _, w in pairs(controls.containers) do
            local list = w ~= nil and w._hslot_list or nil
            if list ~= nil and list.inst ~= nil and list.inst:IsValid() then
              -- ⚠️ 旧面板叫 DoCloseButton，搬来的简易存储面板叫 DoCloseAction，
              -- 直接写死一个名字会 attempt to call a nil value
              local closefn = list.DoCloseButton or list.DoCloseAction
              if closefn ~= nil then
                closefn(list)
                return true
              end
            end
          end
          -- ⭐ 5.0.1：红/绿官方口袋格子空间也响应 ESC（官方 ESC 只关制作栏/轮盘，不关容器）
          for _, w in pairs(controls.containers) do
            if w ~= nil and w._hslot_official_key ~= nil then
              local rc = w.container ~= nil and w.container.replica ~= nil
                  and w.container.replica.container or nil
              if rc ~= nil then
                rc:Close() -- 官方路径：同步 HUD + 服务端容器
              else
                w:Close()
              end
              return true
            end
          end
        end
      end
      return old_OnControl(self, control, down)
    end
  end)

  -- ⭐ 4.8.4：红/绿官方口袋格子空间的「右键拖动 + 复位」共享状态。
  -- 官方 ContainerWidget:Open 会按 widget.pos=(0,220) 重设位置，
  -- 所以要在我们的 Open hook 里（old_Open 之后）再把用户偏移套回去。
  local OFFICIAL_DRAG = { widget = nil }
  local OFFICIAL_POS_KEYS = {
    shadow_container         = "hslot_official_pos_red",
    rabbitkinghorn_container = "hslot_official_pos_green",
  }
  local OFFICIAL_DEFAULT_Y = 220
  -- ⭐ 5.6.4：蓝眼原生路径撤除（回归 HslotVaultList），对应的默认 Y=0 覆盖项删除。
  local function OfficialDefaultY(key)
    return OFFICIAL_DEFAULT_Y
  end
  local OFFICIAL_OFFSET_CACHE = {}
  local function LoadOfficialOffset(key)
    if OFFICIAL_OFFSET_CACHE[key] ~= nil then return OFFICIAL_OFFSET_CACHE[key] end
    TheSim:GetPersistentString(key, function(ok, data)
      if not ok or type(data) ~= "string" or data == "" then return end
      local sx, sy = string.match(data, "([%-%d%.]+),([%-%d%.]+)")
      if sx == nil or sy == nil then return end
      OFFICIAL_OFFSET_CACHE[key] = Vector3(tonumber(sx), tonumber(sy), 0)
      -- 异步读盘回来时面板可能已经开着 → 给同 key 的所有实例补套一次
      local hud = ThePlayer ~= nil and ThePlayer.HUD or nil
      local containers = (hud ~= nil and hud.controls ~= nil) and hud.controls.containers or nil
      if containers ~= nil then
        for _, w in pairs(containers) do
          if w ~= nil and w._hslot_official_key == key and w.inst ~= nil and w.inst:IsValid()
              and w._hslotApplyOfficialPos ~= nil then
            w:_hslotApplyOfficialPos()
          end
        end
      end
    end)
    return nil
  end
  local function SaveOfficialOffset(key, off)
    OFFICIAL_OFFSET_CACHE[key] = off
    TheSim:SetPersistentString(key, string.format("%.2f,%.2f", off.x, off.y), false)
  end

  AddClassPostConstruct("widgets/containerwidget", function(self)
    -- ⚠️ HslotVaultList 是 Widget（不是 EntityScript），没有 IsValid() 方法。
    -- 之前 self._hslot_list:IsValid() 在开关蓝眼仓库时抛
    -- "attempt to call method 'IsValid' (a nil value)"（modmain.lua:1470）。
    -- 另外官方 Widget:Kill()（widgets/widget.lua:325）不会调用 OnDestroy，
    -- 事件监听必须手动清理，否则反复开关会累积 itemget/itemlose/refresh 回调。
    local function KillHslotList(widget)
      local list = widget._hslot_list
      if list == nil then return end
      widget._hslot_list = nil
      if list.OnDestroy ~= nil then
        list:OnDestroy()
      end
      list:Kill()
    end

    -- ⭐ 5.3 原型：蓝眼官方格子滚动面板的清理（和 HslotVaultList 分开）
    local function KillOfficialScroll(widget)
      local s = widget._hslot_official_scroll
      if s == nil then return end
      widget._hslot_official_scroll = nil
      if s.OnDestroy ~= nil then s:OnDestroy() end
      s:Kill()
    end

    -- ⚠️⚠️ 千万不要 self:Hide() 官方 ContainerWidget！
    -- 客户端判断「哪些容器是打开的」用的是
    --   components/inventory_replica.lua:349 GetOpenContainers()
    --     for k, v in pairs(HUD.controls.containers) do
    --         if v.inst.entity:IsVisible() and k:IsValid() then containers[k] = true end
    -- 把 widget 藏起来，这个容器就不算「已打开」，于是：
    --   * Shift+左键快速转移（widgets/invslot.lua:301 InvSlot:TradeItem）拿不到目标容器
    --   * 制作时 inventory:Has(prefab, n, true) 不会把容器里的材料算进去 → 材料不识别
    -- 正确做法：widget 本身保持可见，只把它的「内容」全部藏起来。
    local function HideContents(w)
      if w.bgimage ~= nil then w.bgimage:Hide() end
      if w.bganim ~= nil then w.bganim:Hide() end
      if w.button ~= nil then w.button:Hide() end
      if w.inv ~= nil then
        for _, slot in pairs(w.inv) do
          if slot ~= nil and slot.Hide ~= nil then slot:Hide() end
        end
      end
    end

    local function RestoreContents(w)
      if w.bgimage ~= nil then w.bgimage:Show() end
      if w.bganim ~= nil then w.bganim:Show() end
      if w.button ~= nil then w.button:Show() end
      if w.inv ~= nil then
        for _, slot in pairs(w.inv) do
          if slot ~= nil and slot.Show ~= nil then slot:Show() end
        end
      end
    end

    -- 「隐藏 widget」模式下要和官方那几处 Show() 对抗：
    --   * Open 内部 self:Show()
    --   * 按钮的 continuefrompause 监听里 self.button:Show()
    -- 所以把 Show 直接拦掉（仅在非 KEEP_VISIBLE 模式）。
    local old_Show = self.Show
    self.Show = function(widget, ...)
      if widget._hslot_suppress and not VAULT_KEEP_WIDGET_VISIBLE then
        return
      end
      return old_Show(widget, ...)
    end

    -- ===== 4.8.4：红/绿官方口袋格子空间加「右键拖动 + 复位」=====
    -- 只给 shadow_container / rabbitkinghorn_container 装；其他容器完全不受影响。
    -- 复位：仅中键整块面板（5.2.1 去掉左键点空白背景复位——取出物品后鼠标下的格子变空白
    --   会误判成点背景 → 面板乱跑；左键现在完全不干预位置）。
    self._hslotRefreshOfficialScale = function(w)
      local old_local = w:GetPosition()
      local old_world = w:GetWorldPosition()
      w:SetPosition(old_local + Vector3(10, 10, 0))
      local new_world = w:GetWorldPosition()
      w:SetPosition(old_local)
      local wx, wy = new_world.x - old_world.x, new_world.y - old_world.y
      w._hslot_ws = Vector3(
        (wx ~= 0) and (10 / wx) or 1,
        (wy ~= 0) and (10 / wy) or 1,
        1
      )
    end

    self._hslotIsOverOfficialPanel = function(w)
      local m = TheInput:GetScreenPosition()
      if w._hslot_ws == nil then w:_hslotRefreshOfficialScale() end
      local wp = w:GetWorldPosition()
      local s = w._hslot_ws
      local lx, ly = (m.x - wp.x) * s.x, (m.y - wp.y) * s.y
      -- ⭐ 5.6.4：蓝眼原生命中分支撤除（只红/绿走这套官方拖动）
      -- 官方 3x4 格中心 ±75/±112.5（widget 局部），按钮在 (0,-190)
      return math.abs(lx) <= 130 and ly <= 150 and ly >= -220
    end

    self._hslotIsOverOfficialBackground = function(w)
      if not w:_hslotIsOverOfficialPanel() then return false end
      local m = TheInput:GetScreenPosition()
      -- 红/绿：格子上右键仍是「查看物品」，Shift 转移保持原生，只有真正空白处才抓来拖。
      for _, slot in pairs(w.inv or {}) do
        if slot ~= nil and slot.HitTest ~= nil and slot:HitTest(m.x, m.y) ~= nil then
          return false
        end
      end
      if w.button ~= nil and w.button.HitTest ~= nil
          and w.button:HitTest(m.x, m.y) ~= nil then
        return false
      end
      return true
    end

    -- ⭐ 5.6.4：蓝眼呼吸/纯色背景随原生路径一起撤除（蓝眼回归 HslotVaultList）。

    self._hslotApplyOfficialPos = function(w)
      local key = w._hslot_official_key
      if key == nil then return end
      local def_y = OfficialDefaultY(key)
      local off = LoadOfficialOffset(key) or Vector3(0, 0, 0)
      w._hslot_official_offset = off
      w:SetPosition(off.x, def_y + off.y, 0)
      -- 出屏兜底：直接回屏幕正中（不回默认位置，避免某些分辨率下照样看不到）
      local wp = w:GetWorldPosition()
      local sw, sh = TheSim:GetScreenSize()
      if wp.x < -20 or wp.x > sw + 20 or wp.y < -20 or wp.y > sh + 20 then
        w._hslot_official_offset = Vector3(0, -def_y, 0)
        w:SetPosition(0, 0, 0)
        SaveOfficialOffset(key, w._hslot_official_offset)
      end
    end

    self._hslotResetOfficialPos = function(w)
      local key = w._hslot_official_key
      if key == nil then return end
      local def_y = OfficialDefaultY(key)
      w._hslot_official_offset = Vector3(0, 0, 0)
      w:SetPosition(0, def_y, 0)
      SaveOfficialOffset(key, w._hslot_official_offset)
    end

    self._hslotStartOfficialDrag = function(w)
      if w._hslot_draghandler ~= nil then return end
      -- ⭐ 5.5.4：去掉跨 widget 的全局互斥。多面板同开时若红眼 widget 残留在
      -- OFFICIAL_DRAG.widget（拖到一半切面板 / 暂停恢复），蓝眼就永远拖不动。
      -- 每个 widget 有自己的 draghandler + move handler，各自更新自己，互不干扰。
      OFFICIAL_DRAG.widget = w
      if w._hslot_ws == nil then w:_hslotRefreshOfficialScale() end
      -- 起始快照法：全程不读实时 GetWorldPosition，避免自反馈抖动
      local m = TheInput:GetScreenPosition()
      local p = w:GetPosition()
      w._hslot_m_start = Vector3(m.x, m.y, 0)
      w._hslot_p_start = Vector3(p.x, p.y, p.z)
      w._hslot_draghandler = TheInput:AddMoveHandler(function(x, y)
        if not TheInput:IsMouseDown(GLOBAL.MOUSEBUTTON_RIGHT) then
          w:_hslotEndOfficialDrag()
          return
        end
        local s = w._hslot_ws
        w:SetPosition(
          w._hslot_p_start.x + (x - w._hslot_m_start.x) * s.x,
          w._hslot_p_start.y + (y - w._hslot_m_start.y) * s.y,
          0
        )
      end)
    end

    self._hslotEndOfficialDrag = function(w)
      if OFFICIAL_DRAG.widget == w then OFFICIAL_DRAG.widget = nil end
      if w._hslot_draghandler ~= nil then
        w._hslot_draghandler:Remove()
        w._hslot_draghandler = nil
      end
      w._hslot_m_start = nil
      w._hslot_p_start = nil
      local key = w._hslot_official_key
      if key == nil then return end
      local def_y = OfficialDefaultY(key)
      local wp = w:GetWorldPosition()
      local sw, sh = TheSim:GetScreenSize()
      if wp.x < -20 or wp.x > sw + 20 or wp.y < -20 or wp.y > sh + 20 then
        w._hslot_official_offset = Vector3(0, -def_y, 0)
        w:SetPosition(0, 0, 0)
      else
        local p = w:GetPosition()
        w._hslot_official_offset = Vector3(p.x, p.y - def_y, 0)
      end
      SaveOfficialOffset(key, w._hslot_official_offset)
    end

    self._hslotRemoveOfficialInput = function(w)
      if w._hslot_mousebtn ~= nil then
        w._hslot_mousebtn:Remove()
        w._hslot_mousebtn = nil
      end
      if w._hslot_draghandler ~= nil then
        w._hslot_draghandler:Remove()
        w._hslot_draghandler = nil
      end
      if OFFICIAL_DRAG.widget == w then OFFICIAL_DRAG.widget = nil end
    end

    self._hslotInstallOfficialInput = function(w)
      w:_hslotRemoveOfficialInput()
      w._hslot_mousebtn = TheInput:AddMouseButtonHandler(function(button, down)
        if w._hslot_official_key == nil then return end
        -- ⭐ 5.2.1：只认右键拖动 + 中键复位；左键完全放行（取出物品左键不再让面板跑掉）
        if button ~= GLOBAL.MOUSEBUTTON_RIGHT and button ~= GLOBAL.MOUSEBUTTON_MIDDLE then
          return
        end
        if down then
          if button == GLOBAL.MOUSEBUTTON_RIGHT then
            -- 格子上右键仍是"查看物品"，只有面板空白区才抓来拖
            if w:_hslotIsOverOfficialPanel() and w:_hslotIsOverOfficialBackground() then
              w:_hslotStartOfficialDrag()
            end
          elseif button == GLOBAL.MOUSEBUTTON_MIDDLE then
            -- ⭐ 5.5.5：照搬最初版本的修复 —— 中键复位不需要命中判定：
            -- 面板开着时 anywhere 按中键都回中心。之前和右键共用 IsOverPanel 门禁，
            -- 命中判定一偏中键就跟着失效（用户实测"不能复原"）。
            w:_hslotResetOfficialPos()
          end
        elseif button == GLOBAL.MOUSEBUTTON_RIGHT and w._hslot_draghandler ~= nil then
          w:_hslotEndOfficialDrag()
        end
      end)
    end

    local old_Open = self.Open
    self.Open = function(self, container, doer)
      -- ⭐ 5.5.8 --DIAG：性能计时（GetTimeReal 真实毫秒，GetTime 是 tick 粒度测不出）。
      -- 5.6.4 起四色统一 HslotVaultList 滚动，保留计时用于观察网络延迟。
      local perf_t0 = PerfNowMs()
      local theme = (container ~= nil) and VAULT_THEMES[container.prefab] or nil
      if theme == nil and self._hslot_suppress then
        -- 切回普通容器：把之前藏起来的内容恢复
        RestoreContents(self)
        self:Show()
      end
      self._hslot_suppress = (theme ~= nil)
      self._hslot_keep_visible = VAULT_KEEP_WIDGET_VISIBLE
      old_Open(self, container, doer)
      local prefab = container and container.prefab
      -- ⭐ 5.6.4：蓝眼原生路径已移除（回归 HslotVaultList，四色统一）。
      -- 轮盘点击 → 服务端 → 客户端 Open 的端到端计时仍保留（诊断网络延迟）。
      if prefab == "hslot_container" then
        local t_click = PERF_TOGGLE_T.hslot
        PERF_TOGGLE_T.hslot = nil
        print(string.format("[hslot][perf] blue-click-to-open=%s",
          (t_click ~= nil) and string.format("%.2fms", PerfNowMs() - t_click) or "n/a"))
      end
      if (prefab == "rabbitkinghorn_container" or prefab == "shadow_container") and self.button then
        self.button:SetTextSize(36)
      end
      -- ⭐ 4.8.4：官方红/绿口袋格子加拖动复位（old_Open 已按 (0,220) 定位，这里套回用户偏移）
      if prefab == "rabbitkinghorn_container" or prefab == "shadow_container" then
        self._hslot_official_key = OFFICIAL_POS_KEYS[prefab]
        self:_hslotApplyOfficialPos()
        self:_hslotInstallOfficialInput()
      end

      -- 四色口袋空间：官方网格只有 16~20 个槽位，但容量已经扩到 160，
      -- 这里把官方网格藏起来，换成类制作栏界面（顶部图标筛选 + 下方滚动网格）
      if theme ~= nil then
        -- ⭐ 5.3.4：蓝眼回退到 HslotVaultList（旧面板 + 官方 ScrollingGrid 滚动条）。
        -- 5.3 原型 OfficialScroll 的 scissor 没裁剪、hover 放大不回缩、滚动整块平移，
        -- 观感异常，已弃用；保留 KillOfficialScroll 兼容旧存档里残留的实例。
        KillOfficialScroll(self)
        if VAULT_KEEP_WIDGET_VISIBLE then
          -- 保可见：只藏内容，容器仍算「已打开」（材料识别 / Shift+左键可用）
          self:Show()
          HideContents(self)
        else
          -- 原本形式：整块藏起来（界面最干净，但上面两个功能会失效）
          self:Hide()
        end
        KillHslotList(self)
        local list = HslotVaultList(self.owner, container, theme)
        list.container_widget = self
        self._hslot_list = list
        -- ⭐ 5.5.8 --DIAG：滚动面板构造（含 RefreshData/SetItemsData）耗时，对照原生格子。
        print(string.format("[hslot][perf] scroll-open prefab=%s ctor=%.2fms",
          tostring(prefab), PerfNowMs() - perf_t0))
        -- 挂到官方容器层，尺寸自适应 + 层级都跟官方容器一致。
        -- ⚠️ 兜底绝不能回退到 self：官方 widget 已被隐藏，挂在它下面会一起隐身
        local vault_root = nil
        if ThePlayer ~= nil and ThePlayer.HUD ~= nil and ThePlayer.HUD.controls ~= nil then
          vault_root = ThePlayer.HUD.controls.hslot_vault_root
              or ThePlayer.HUD.controls.containerroot
        end
        vault_root = vault_root
            or (ThePlayer ~= nil and ThePlayer.HUD)
            or self.parent
        if vault_root ~= nil then
          vault_root:AddChild(list)
          list:MoveToFront()
        end

        -- 诊断（modinfo 里「月眼仓库诊断日志」开关打开时才输出）。
        -- ⚠️ 必须放在 modmain 里读 config：widget 模块不是 mod 的 main chunk，
        -- 在那边调 GetModConfigData 会抛 modutil 的报错。
        if config.vault_debug then
          local rep = container.replica ~= nil and container.replica.container or nil
          local inv = (self.owner ~= nil and self.owner.replica ~= nil)
              and self.owner.replica.inventory or nil
          local oc = inv ~= nil and inv:GetOpenContainers() or nil
          local in_oc = (oc ~= nil and oc[container] == true)
          print("[hslot][vault] client prefab=" .. tostring(container.prefab)
            .. " nums=" .. tostring(rep ~= nil and rep:GetNumSlots() or "nil")
            .. " isopen=" .. tostring(rep ~= nil and rep:IsOpen() or "nil")
            .. " widget_visible=" .. tostring(self.inst ~= nil and self.inst.entity ~= nil
              and self.inst.entity:IsVisible() or "nil")
            .. " in_opencontainers=" .. tostring(in_oc))

          -- 延后 1 秒再查一次：classified / opener 是异步同步的，
          -- 这时候才代表「真正可用」的状态
          local player = self.owner
          local cont = container
          if player ~= nil then
            player:DoTaskInTime(1, function()
              if not player:IsValid() or not cont:IsValid() then return end
              local inv2 = player.replica.inventory
              local rep2 = cont.replica.container
              local oc2 = inv2 ~= nil and inv2:GetOpenContainers() or nil
              local in_oc2 = (oc2 ~= nil and oc2[cont] == true)

              -- opencontainers 里逐个容器的可用性
              local detail = ""
              if oc2 ~= nil then
                for k in pairs(oc2) do
                  local r = k.replica ~= nil and k.replica.container or nil
                  detail = detail .. " [" .. tostring(k.prefab)
                      .. " rep=" .. tostring(r ~= nil)
                      .. " opener=" .. tostring(r ~= nil and r.opener ~= nil)
                      .. " cls=" .. tostring(r ~= nil and r.classified ~= nil)
                      .. " n=" .. tostring(r ~= nil and r:GetNumSlots() or -1) .. "]"
                end
              end
              print("[hslot][vault] +1s in_opencontainers=" .. tostring(in_oc2)
                .. " rep=" .. tostring(rep2 ~= nil)
                .. " opener=" .. tostring(rep2 ~= nil and rep2.opener ~= nil)
                .. " cls=" .. tostring(rep2 ~= nil and rep2.classified ~= nil)
                .. " oc=" .. tostring(oc2 ~= nil and "table" or "nil")
                .. detail)

              -- 直接问「这个容器里到底有没有某个物品」，验证 Has 链路
              if rep2 ~= nil then
                local items = rep2:GetItems()
                local n = 0
                local sample = nil
                for _ in pairs(items) do n = n + 1 end
                for _, it in pairs(items) do
                  sample = it.prefab
                  break
                end
                print("[hslot][vault] +1s items=" .. tostring(n)
                  .. " sample=" .. tostring(sample))
                if sample ~= nil then
                  print("[hslot][vault] +1s Has(" .. sample .. ")="
                    .. tostring(rep2:Has(sample, 1, true)))
                end
              end
            end)
          end
        end
      end
    end

    -- 官方网格的 Refresh 会遍历所有物品去对应 self.inv[k]，槽位超过 16 时 k 会越界崩掉。
    -- ⭐ 5.3.4：四色（含蓝眼）都用 HslotVaultList，官方网格隐藏不用，一律跳过 Refresh。
    local old_Refresh = self.Refresh
    self.Refresh = function(self, ...)
      if self.container ~= nil and VAULT_THEMES[self.container.prefab] ~= nil then
        return
      end
      -- ⭐ 5.6.4：蓝眼已回归 HslotVaultList，四色 Refresh 全部跳过，原生计时撤除。
      return old_Refresh(self, ...)
    end

    -- ⭐ 5.9.2-P0：拦掉官方 OnItemGet/OnItemLose（参考 600 格 MOD 3817537568）。
    -- 官方 containerwidget.lua:252/287 的这两个回调，取物时会做 ItemTile 新建 + 飞入动画
    -- + RefreshButton；我们的 VAULT 格子已全部隐藏（HideContents），这些回调纯属空转，
    -- 却在客机取物那一帧实打实跑 160 槽容器的一套重建。拦掉后取物只剩我们一条增量路径。
    -- ⚠️ 事件回调注册的是 function(inst,data) self:OnItemGet(data) end（官方 :122-126），
    --    闭包调的是 self:OnItemGet → 替换方法即可生效，不用动事件注册。
    -- ⚠️ 判据用 container.prefab（和 Refresh hook 一致）；整理走服务端 DoWidgetButtonAction，
    --    不依赖这两个客户端回调，拦掉不影响整理/存档/6色增强。
    local old_OnItemGet = self.OnItemGet
    local old_OnItemLose = self.OnItemLose
    self.OnItemGet = function(w, data, ...)
      if w.container ~= nil and VAULT_THEMES[w.container.prefab] ~= nil then
        return
      end
      return old_OnItemGet(w, data, ...)
    end
    self.OnItemLose = function(w, data, ...)
      if w.container ~= nil and VAULT_THEMES[w.container.prefab] ~= nil then
        return
      end
      return old_OnItemLose(w, data, ...)
    end

    local old_Close = self.Close
    self.Close = function(self, ...)
      -- ⭐ 4.8.4：红/绿官方格子的拖动/复位输入随关闭一起拆掉，防重复注册
      self:_hslotRemoveOfficialInput()
      self._hslot_official_key = nil
      local was_suppressed = self._hslot_suppress
      self._hslot_suppress = false
      -- ⭐ 5.3 原型：蓝眼的官方格子滚动面板随关闭拆掉（先摘滚轮监听）
      KillOfficialScroll(self)
      if self._hslot_list ~= nil then
        KillHslotList(self)
      end
      if was_suppressed then
        -- 关闭瞬间别让旧底图闪一下
        if self._hslot_keep_visible then
          HideContents(self)
        else
          self:Hide()
        end
      end
      return old_Close(self, ...)
    end

    local old_Kill = self.Kill
    self.Kill = function(w, ...)
      w:_hslotRemoveOfficialInput()
      return old_Kill(w, ...)
    end
  end)
end

-- 客户端：修复 ShowMap 在地图已打开时不居中的问题
-- 官方 Controls:ShowMap 检查 not IsMapScreenOpen()，如果地图已打开直接跳过居中
-- 这里劫持 ShowMap，当有 world_position 参数时（地图揭示），强制关闭再打开以确保居中
if not GLOBAL.TheNet:IsDedicated() then
  AddClassPostConstruct("widgets/controls", function(self)
    local _ShowMap = self.ShowMap
    function self:ShowMap(world_position)
      -- 仅当传入了位置参数时（地图揭示场景），强制关闭地图再重开
      if world_position ~= nil then
        if self.owner ~= nil and self.owner.HUD ~= nil and self.owner.HUD:IsMapScreenOpen() then
          TheFrontEnd:PopScreen() -- 关掉已打开的地图
        end
        -- 调用原版（会重新打开并调用 FocusMapOnWorldPosition 居中）
        _ShowMap(self, world_position)
        return
      end
      -- 无位置参数（常规 ShowMap 调用），走原版逻辑
      _ShowMap(self, world_position)
    end
  end)
end

-- ⭐ 4.8.6：月眼物品格 UI —— 仅在自动采集开启时显示右下角灯泡 + 炫彩；关闭则完全不添加。
--    ⚠️ 月眼没有 equippable 组件，不能用 IsEquipped() 门禁（4.8.5 就是因此一直不显示）。
if not GLOBAL.TheNet:IsDedicated() then
  local Text = GLOBAL.require("widgets/text")
  local NUMBERFONT = GLOBAL.NUMBERFONT
  local GLYPH_BULB = "\243\176\128\143" -- 󰀏 灯泡=开（与手杖 hcane_gem_status 同一字形）

  local MOONEYE_UI =
  {
    yellowmooneye = true,
    orangemooneye = true,
    purplemooneye = true,
    greenmooneye = true,
    redmooneye = true,
    bluemooneye = true,
    chester_eyebone = true, -- ⭐ 4.9.5：眼骨/星空本体同样显示灯泡+炫彩
    hutch_fishbowl = true,
  }

  AddClassPostConstruct("widgets/itemtile", function(self, invitem)
    if invitem == nil or not MOONEYE_UI[invitem.prefab] then return end

    self._hslot_collect_label = self:AddChild(Text(NUMBERFONT, 38))
    self._hslot_collect_label:SetPosition(24, -24, 0) -- 右下角
    self._hslot_collect_label:SetClickable(false)
    self._hslot_collect_label:Hide()

    -- 炫彩跑马灯：与手杖一致，1.6s 一圈；只在采集开启时给灯泡 + 图标上色
    local color_time = 0
    local color_task = nil
    local function StopColor()
      if color_task ~= nil then
        color_task:Cancel()
        color_task = nil
      end
      color_time = 0
      if self.image ~= nil then self.image:SetTint(1, 1, 1, 1) end
    end
    local function StartColor()
      if color_task ~= nil then return end
      color_task = self.inst:DoPeriodicTask(0.05, function()
        color_time = color_time + 0.05
        local cr, cg, cb = HueToRGB(color_time * 2 * math.pi / 1.6)
        if self._hslot_collect_label ~= nil and self._hslot_collect_label.shown then
          self._hslot_collect_label:SetColour(cr, cg, cb, 1)
        end
        if self.image ~= nil then
          self.image:SetTint(cr * 0.4 + 0.6, cg * 0.4 + 0.6, cb * 0.4 + 0.6, 1)
        end
      end)
    end

    local function Refresh()
      if self._hslot_collect_label == nil or self.item == nil then return end
      local on = self.item._hslot_collect_net ~= nil
          and self.item._hslot_collect_net:value() == true or false
      if not on then
        -- 没开自动拾取：什么都不加（无灯泡、无炫彩）
        self._hslot_collect_label:Hide()
        StopColor()
        return
      end
      -- 开：右下角灯泡 + 炫彩
      self._hslot_collect_label:SetString(GLYPH_BULB)
      self._hslot_collect_label:Show()
      StartColor()
    end

    -- 状态纯由 netvar dirty 驱动：官方 itemtile 构造时绑定单个 invitem、不自复用，
    -- 切物品/容器会销毁重建 itemtile → Bind 重新跑，不需要轮询复核（4.9.1 移除 0.5s 轮询）。

    local function Bind(tries)
      tries = tries or 0
      local item = self.item
      if item == nil or item._hslot_collect_net == nil then
        if tries < 60 and self.inst ~= nil and self.inst:IsValid() then
          self.inst:DoTaskInTime(0.1, function() Bind(tries + 1) end)
        end
        return
      end
      self.inst:ListenForEvent("hslotCollectDirty", Refresh, item)
      Refresh()
    end
    Bind()

    self.inst:ListenForEvent("onremove", function()
      StopColor()
      if self._hslot_collect_label ~= nil then
        self._hslot_collect_label:Kill()
        self._hslot_collect_label = nil
      end
    end)
  end)
end
