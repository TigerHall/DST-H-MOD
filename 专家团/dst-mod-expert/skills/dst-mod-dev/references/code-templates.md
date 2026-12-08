# DST Mod Code Templates

Production-ready templates extracted from a real-world DST mod (2000+ lines
modmain.lua, 7 functional modules). Copy and adapt as needed.

---

## 1. modmain.lua Skeleton

```lua
-- ===== Environment Setup =====
GLOBAL.setmetatable(env, { __index = function(t, k)
  return GLOBAL.rawget(GLOBAL, k)
end })

-- ===== Config Table =====
local config = {
  feature_a = GetModConfigData("feature_a"),
  feature_b = GetModConfigData("feature_b"),
  -- Group all GetModConfigData calls here for centralized access
}

-- ===== Custom Prefabs =====
PrefabFiles = {
  "my_custom_fx",
  "my_custom_item",
}

-- ===== Assets =====
Assets = {
  Asset("IMAGE", "images/inventoryimages/my_icon.tex"),
  Asset("ATLAS", "images/inventoryimages/my_icon.xml"),
  -- Asset("ANIM", "anim/my_anim.zip"),
  -- Asset("SOUND", "sound/my_sound.fsb"),
  -- Asset("SHADER", "shaders/myshader.ksh"),
}

-- ===== String Overrides =====
STRINGS.NAMES.MY_CUSTOM_ITEM = "My Item"
STRINGS.RECIPE_DESC.MY_CUSTOM_ITEM = "A custom item."

-- ===== Main Logic: AddPrefabPostInit =====
AddPrefabPostInit("target_prefab", function(inst)
  -- Server-only guard
  if not TheWorld.ismastersim then return inst end

  -- Read config
  if config.feature_a then
    -- modify component
    if inst.components.equippable then
      inst.components.equippable.walkspeedmult = 1.25
    end
  end

  -- Event listeners with cleanup
  local function onRemove(inst)
    if inst._light then
      inst._light:Remove()
      inst._light = nil
    end
  end
  inst:ListenForEvent("onremove", onRemove)
end)
```

---

## 2. modinfo.lua Config Option Helpers

### Boolean config helper (`addConfig`)

```lua
-- Language detection (place at top of modinfo.lua)
local L = locale ~= "zh" and locale ~= "zhr"

local function addConfig(name, ch_label, en_label, default,
    ch_hover, en_hover, ch_on_hover, en_on_hover, ch_off_hover, en_off_hover)
  return {
    name = name,
    label = L and en_label or ch_label,
    hover = L and en_hover or ch_hover,
    options = {
      {
        description = L and "On" or "开启",
        data = true,
        hover = L and en_on_hover or ch_on_hover
      },
      {
        description = L and "Off" or "禁用",
        data = false,
        hover = L and en_off_hover or ch_off_hover
      }
    },
    default = default
  }
end
```

### Section title helper (`addTitle`)

```lua
local function addTitle(title)
  return {
    name = title:upper(),
    label = title,
    hover = nil,
    options = { { description = "", data = 0 } },
    default = 0,
    tags = { "ignore" }
  }
end
```

### Multi-option config (direct)

```lua
{
  name = "damage_value",
  label = L and "Damage" or "伤害",
  hover = L and "Attack damage value" or "攻击伤害值",
  options = {
    { description = "10", data = 10, hover = L and "Low" or "低" },
    { description = "36", data = 36, hover = L and "Medium" or "中" },
    { description = "66", data = 66, hover = L and "High" or "高" },
  },
  default = 36
}
```

### Full modinfo.lua template

```lua
local L = locale ~= "zh" and locale ~= "zhr"

-- addConfig and addTitle helpers here --

name = L and "My Mod" or "我的模组"
version = "1.0"
description = "Mod description"
author = "Your Name"
api_version = 10
dst_compatible = true
all_clients_require_mod = true

icon_atlas = "modicon.xml"
icon = "modicon.tex"
server_filter_tags = { "tag1", "tag2" }
priority = -16

configuration_options = {
  addTitle("Basic Settings"),
  addConfig("feature_a", "功能A", "Feature A", true, "desc", "desc", "on_desc", "on_desc", "off_desc", "off_desc"),
  {
    name = "level",
    label = L and "Level" or "等级",
    options = {
      { description = "1", data = 1 },
      { description = "2", data = 2 },
    },
    default = 1
  },
}
```

---

## 3. UI Icon Coloring + Text Overlay

```lua
if not GLOBAL.TheNet:IsDedicated() then
  local Text = GLOBAL.require("widgets/text")
  local Image = GLOBAL.require("widgets/image")
  local NUMBERFONT = GLOBAL.NUMBERFONT

  AddClassPostConstruct("widgets/itemtile", function(self, invitem)
    if invitem.prefab ~= "target_prefab" then return end

    -- Icon tinting
    self.image:SetTint(1, 0.5, 0.5, 1)

    -- Text overlay (positioned like stack count)
    local label = self:AddChild(Text(NUMBERFONT, 42))
    label:SetPosition(0, -20, 0)

    -- Polling for state changes (skip unchanged frames)
    local function Update()
      local is_on = self.item and self.item:HasTag("my_tag")
      if is_on == self._last_state then return end
      self._last_state = is_on

      if is_on then
        label:SetString("ON")
        label:SetColour(0, 1, 0, 1)
      else
        label:SetString("OFF")
        label:SetColour(0.5, 0.5, 0.5, 1)
      end
    end
    Update()

    -- Cleanup
    local task = self.inst:DoPeriodicTask(0.5, Update)
    self.inst:ListenForEvent("onremove", function()
      if task then task:Cancel() end
      if label then label:Kill() end
    end)
  end)
end
```

---

## 4. Right-Click Toggle Pattern

```lua
-- Make item right-clickable with toggle behavior
AddPrefabPostInit("target_item", function(inst)
  if not TheWorld.ismastersim then return inst end

  -- Add useableitem component for right-click
  if not inst:HasTag("useableitem") then
    inst:AddComponent("useableitem")
  end

  local is_on = true  -- default state

  inst.components.useableitem:SetOnUseFn(function(inst, doer)
    is_on = not is_on

    if is_on then
      inst:AddTag("my_feature_on")
      -- enable features
    else
      inst:RemoveTag("my_feature_on")
      -- disable features
    end

    -- For icon switching: use a netvar that always changes
    -- (ChangeImageName with same value won't trigger client update)
    if inst.replica.inventoryitem then
      -- Toggle a net_bool to signal client
      inst.replica.inventoryitem:SetImageName(is_on and "on_icon" or "off_icon")
    end
  end)
end)
```

---

## 5. Event Listener + Cleanup Pattern

```lua
AddPrefabPostInit("target", function(inst)
  if not TheWorld.ismastersim then return inst end

  -- Store task references for cleanup
  local tasks = {}

  -- Periodic task
  tasks.glow = inst:DoPeriodicTask(0.05, function()
    -- periodic logic
  end)

  -- Event listeners
  inst:ListenForEvent("equipped", function(inst, data)
    -- handle equip
  end)
  inst:ListenForEvent("unequipped", function(inst, data)
    -- handle unequip
  end)

  -- World state watch (day/night, temperature, etc.)
  inst:WatchWorldState("isnight", function(inst, isnight)
    -- handle day/night transition
  end)

  -- Cleanup on remove
  inst:ListenForEvent("onremove", function(inst)
    for _, task in pairs(tasks) do
      if task then task:Cancel() end
    end
    if inst._light and inst._light:IsValid() then
      inst._light:Remove()
    end
  end)
end)
```

---

## 6. Breathing Glow Effect (z-order manipulation)

```lua
-- Add a glow layer beneath the item icon
self._glow = self:AddChild(Image("images/hud.xml", "inv_slot.tex"))
self._glow:SetTint(1, 1, 1, 0.4)

-- Manually move glow below image in children array (z-order)
do
  local c = self.children
  local gi, ii
  for i, ch in ipairs(c) do
    if ch == self.image then ii = i
    elseif ch == self._glow then gi = i end
  end
  if gi and ii and gi > ii then
    table.remove(c, gi)
    table.insert(c, ii, self._glow)
  end
end

-- Sine wave breathing alpha
local bt
local function StartBreathing()
  if bt then bt:Cancel() end
  local t0 = GLOBAL.GetTime()
  bt = self.inst:DoPeriodicTask(0.04, function()
    if not self._glow or not self._glow.shown then
      bt:Cancel()
      bt = nil
      return
    end
    self._glow:SetTint(1, 1, 1, 0.1 + 0.4 * math.sin((GLOBAL.GetTime() - t0) * 3))
  end)
end
```

---

## 7. Text Marquee Color Cycling

```lua
-- HueToRGB must be locally defined on client (not available from server)
local function HueToRGB(h)
  return (math.sin(h)+1)/2, (math.sin(h+2.094)+1)/2, (math.sin(h+4.189)+1)/2
end

local ct = 0
local COLOR_CYCLE_SPEED = 4.0
local task = inst:DoPeriodicTask(0.05, function()
  ct = ct + 0.05
  if label and label.shown then
    local hue = ct * 2 * math.pi / COLOR_CYCLE_SPEED
    label:SetColour(HueToRGB(hue))
  end
end)
```

---

## 8. Map Click Teleport Pattern

```lua
-- Define map-only action
local MY_ACTION = GLOBAL.Action({
  priority = 10,
  rmb = true,
  mount_valid = true,
  encumbered_valid = true,
  map_only = true,
  map_works_on_unexplored = true,
  closes_map = true,
})
MY_ACTION.id = "MY_ACTION"
MY_ACTION.str = "Teleport"
MY_ACTION.fn = function(act)
  -- Re-run checkvalidpos to get target on server side
  local valid, reason, x, z = MY_ACTION.maponly_checkvalidpos_fn(act)
  if not valid then return false end
  local doer = act.doer
  if doer and doer.Physics then
    doer.Physics:Teleport(x, 0, z)
  end
  return true
end

-- Client-side validation (runs on client, NOT server)
MY_ACTION.maponly_checkvalidpos_fn = function(act)
  local pos = act:GetActionPoint()
  if not pos then return false end

  -- DO NOT read globalmapicon._target — it's nil on client!
  -- Instead, search for tagged entities at the click position
  local entities = GLOBAL.TheSim:FindEntities(pos.x, 0, pos.z, 10, {"my_target_tag"})
  if #entities == 0 then return false end

  local target = entities[1]
  return true, nil, target.Transform:GetWorldPosition()
end

-- Hook into player's map action picker
AddPlayerPostInit(function(inst)
  if not TheWorld.ismastersim then
    -- Store old function and wrap
    local old_fn
    inst:DoTaskInTime(0, function()
      if inst.components.playeractionpicker then
        old_fn = inst.components.playeractionpicker.pointspecialactionsfn
        inst.components.playeractionpicker.pointspecialactionsfn =
          function(player, pos, useitem, right)
            if right and useitem == nil and player.checkingmapactions then
              -- Check if there's a target nearby
              local entities = GLOBAL.TheSim:FindEntities(pos.x, 0, pos.z, 10, {"my_target_tag"})
              if #entities > 0 then
                return { MY_ACTION }
              end
            end
            if old_fn then return old_fn(player, pos, useitem, right) end
            return {}
          end
      end
    end)
    return
  end
end)

-- Register action
AddAction(MY_ACTION)
```

---

## 9. DST Built-in Icon Codes in Text

Use these byte sequences to insert DST's built-in icons into text strings:

```lua
local STAR_ICON = "\239\129\128\143"   -- 󰀏 (star/important icon)
local CHECK_ICON = "\239\129\128\156"  -- 󰀜 (checkmark icon)

-- Usage in STRINGS or UI text:
STRINGS.NAMES.MY_ITEM = STAR_ICON .. " My Item"
```

---

## 10. Multi-Tool Component Addition Pattern

Add multiple tool components to a single item (axe + pickaxe + shovel + hammer):

```lua
AddPrefabPostInit("cane", function(inst)
  if not TheWorld.ismastersim then return inst end

  if config.tool_enable then
    -- Add tool component with multiple actions
    if not inst.components.tool then
      inst:AddComponent("tool")
    end
    inst.components.tool:EnableTool(ACTIONS.CHOP, config.tool_efficiency)
    inst.components.tool:EnableTool(ACTIONS.MINE, config.tool_efficiency)
    inst.components.tool:EnableTool(ACTIONS.DIG, config.tool_efficiency)
    inst.components.tool:EnableTool(ACTIONS.HAMMER, config.tool_efficiency)

    -- Add weapon component if damage > 0
    if config.damage > 0 then
      if not inst.components.weapon then
        inst:AddComponent("weapon")
      end
      inst.components.weapon:SetDamage(config.damage)
      inst.components.weapon:SetRange(config.range_attack, config.range_attack + 2)
    end
  end
end)
```
