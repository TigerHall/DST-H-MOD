# DST Mod Development Pitfalls

Real-world traps discovered during DST mod development. Each entry includes the
symptom, root cause, and solution.

---

## 1. `Text` is nil in modmain.lua

**Symptom:** `Text` global variable is nil when used in modmain.lua.

**Root cause:** `Text` is not a global variable in the mod environment.

**Solution:** Use `GLOBAL.require("widgets/text")` to get the Text widget class.

```lua
-- WRONG: local label = Text(NUMBERFONT, 42)
-- RIGHT:
local Text = GLOBAL.require("widgets/text")
local label = Text(GLOBAL.NUMBERFONT, 42)
```

---

## 2. `SetMultColour` does not color UI icons

**Symptom:** Calling `AnimState:SetMultColour()` on an entity does not change
its inventory/装备栏 icon color.

**Root cause:** ItemTile widgets use their own `Image` widget for rendering,
independent of the entity's `AnimState`.

**Solution:** Use `self.image:SetTint(r, g, b, a)` directly on the ItemTile.

```lua
AddClassPostConstruct("widgets/itemtile", function(self, invitem)
  if invitem.prefab ~= "target" then return end
  self.image:SetTint(1, 0.5, 0.5, 1)  -- pink tint
end)
```

Reference: Insight MOD (workshop ID 2189004162).

---

## 3. `ChangeImageName` does not refresh immediately

**Symptom:** After calling `ChangeImageName` to switch an item's icon, the icon
doesn't update until the item is moved in the inventory.

**Root cause:** ItemTile only rebuilds its Image widget during
`RebuildLayout`, which is triggered by inventory events (move, pickup, etc.),
not by `ChangeImageName` itself.

**Solution:** Trigger a layout rebuild by briefly removing and re-adding the
item, or force-call `RebuildLayout` if accessible.

---

## 4. `ChangeImageName` with same value triggers nothing

**Symptom:** Setting `ChangeImageName` to the same value it already has causes
no event to fire on the client.

**Root cause:** The underlying netvar doesn't change, so no dirty event is
sent.

**Solution:** Use a different approach for state signaling — e.g., a separate
`net_bool` or `net_string` netvar that always toggles to a new value.

---

## 5. net_bool dirty events don't reach Widgets

**Symptom:** Setting a `net_bool` on the server doesn't trigger any event in
the client's Widget.

**Root cause:** `dirty` is an internal networking-layer event. It does not
automatically propagate to the Widget event system.

**Solution:** Either:
1. Use `AddComponentPostInit("inventoryitem_replica", ...)` to intercept the
   dirty event and forward it via `inst:PushEvent("my_custom_event")`, or
2. Use polling (`DoPeriodicTask`) as a simpler fallback.

```lua
-- Polling approach (simpler, recommended for most cases)
local function Update()
  local is_on = self.item and self.item:HasTag("my_tag")
  if is_on == self._last_state then return end  -- skip if unchanged
  self._last_state = is_on
  -- update UI...
end
Update()
local task = self.inst:DoPeriodicTask(0.5, Update)
```

---

## 6. Skin textures overwritten by hardcoded names

**Symptom:** Custom skin textures for an item don't show; the default texture
is used instead.

**Root cause:** The item's image name is hardcoded (e.g., `"cane"` without
skin variant suffix).

**Solution:** Read the image name dynamically from the item:

```lua
local img_name = invitem.imagename or invitem.prefab
-- Use img_name instead of hardcoded "cane"
```

---

## 7. Config toggle doesn't restore icon/name

**Symptom:** When a config option is turned off, the item's custom icon or name
isn't restored to the original.

**Root cause:** The toggle logic wasn't included in the `UpdateAllFeatures`
function, so the change doesn't propagate.

**Solution:** Extract the toggle logic into a standalone function and add it
to the unified update dispatcher.

---

## 8. `HueToRGB` not available on client

**Symptom:** Calling `HueToRGB` on the client throws an error.

**Root cause:** `HueToRGB` is a `local function` defined inside a server-side
closure; it's not accessible from client code.

**Solution:** Copy the function definition to the client-side code:

```lua
local function HueToRGB(h)
  return (math.sin(h)+1)/2, (math.sin(h+2.094)+1)/2, (math.sin(h+4.189)+1)/2
end
```

---

## 9. `self.bg` may be removed by other MODs

**Symptom:** Code relying on `self.bg` crashes because another MOD removed it.

**Root cause:** `self.bg` is not guaranteed to exist; other MODs may remove or
replace it.

**Solution:** Use `self:AddChild` to create your own widget, then manually
adjust z-order:

```lua
local my_widget = self:AddChild(Image("images/hud.xml", "inv_slot.tex"))
-- Manually move below self.image in children array
do
  local c = self.children
  local gi, ii
  for i, ch in ipairs(c) do
    if ch == self.image then ii = i
    elseif ch == my_widget then gi = i end
  end
  if gi and ii and gi > ii then
    table.remove(c, gi)
    table.insert(c, ii, my_widget)
  end
end
```

---

## 10. `finiteuses.Use` has no durability pre-check

**Symptom:** Calling `Use(n)` on a `finiteuses` component causes the item to
break even when it shouldn't have been used yet.

**Root cause:** `Use(n)` directly calls `SetUses(current - n)` without checking
if `current >= n`. The item breaks even if durability was insufficient.

**Solution:** Always check durability before calling `Use`:

```lua
local uses = inst.components.finiteuses:GetUses()
if uses >= required_amount then
  inst.components.finiteuses:Use(required_amount)
else
  -- not enough durability, handle accordingly
end
```

---

## 11. `GLOBAL.locale` triggers strict mode error

**Symptom:** Accessing `GLOBAL.locale` throws "variable 'locale' is not
declared".

**Root cause:** DST's strict mode doesn't recognize `locale` as a declared
global field.

**Solution:** Use `LanguageTranslator` to get the current language:

```lua
local lang = GLOBAL.LanguageTranslator and GLOBAL.LanguageTranslator.defaultlang
-- Returns "zh", "zhr", "zht", "en", etc.
-- Reference: official fonts.lua line 37
```

---

## 12. `GLOBAL.AddXxx` triggers strict error for mod helper APIs

**Symptom:** Calling `GLOBAL.AddPrefabPostInit(...)` or
`GLOBAL.AddAction(...)` throws a strict mode error.

**Root cause:** `AddAction`, `AddPrefabPostInit`, `AddPlayerPostInit`,
`AddClassPostConstruct`, etc. are injected into the **mod environment** (modenv)
as globals, not into the main `GLOBAL` table.

**Solution:** Follow this rule:
- **Mod helper APIs** (Add*): call directly without `GLOBAL.` prefix
- **Game built-in globals** (Action, ACTIONS_MAP_REMAP, TheSim, TheWorld,
  SpawnPrefab, Vector3, BufferedAction, LanguageTranslator): access via
  `GLOBAL.` prefix

```lua
-- CORRECT:
AddPrefabPostInit("cane", function(inst) ... end)
local action = GLOBAL.Action({ ... })
GLOBAL.TheSim:FindEntities(...)
```

---

## 13. `globalmapicon` proxy `_target` is nil on client

**Symptom:** Reading `_target` from a `globalmapicon` entity on the client
always returns nil, causing map-click actions to fail completely.

**Root cause:** `globalmapicon` is a `SetIsProxy(true)` entity. The `_target`
field is only set on the server during `TrackEntity`. On the client, only a
proxy entity is received, and `_target` is always nil.

`maponly_checkvalidpos_fn` and `pointspecialactionsfn` both run on the
**client**.

**Solution:** Don't read `_target`. Instead:
1. `AddTag("my_tag")` on the target entity itself (not the map icon)
2. Use `TheSim:FindEntities(pos, r, {"my_tag"})` to find the entity at the
   click position (works on both client and server)

**Caveat:** Custom tags added via `AddPrefabPostInit` on the server may NOT
sync to the client proxy. Official tags (`globalmapicon`, `CLASSIFIED`) do
sync. Test with:
```lua
-- Run in-game on client to verify tag sync:
print(TheSim:FindEntities(0,0,0,9999,{"my_custom_tag"}))
```

---

## 14. `map_action` vs `map_only` for map-click actions

**Symptom:** A map-click action using `map_action=true` is silently dropped
and never appears in the map action list.

**Root cause:** `GetMapActions` only collects actions with `map_only=true`
into the map action slots. Actions with `map_action=true` (non-`map_only`)
require an additional `ACTIONS_MAP_REMAP` entry and must be triggered via a
normal right-click action.

**Solution:** For pure map-click teleport/actions, use `map_only=true`:

```lua
local MY_ACTION = GLOBAL.Action({
  priority = 10,
  rmb = true,
  mount_valid = true,
  encumbered_valid = true,
  map_only = true,
  map_works_on_unexplored = true,
  closes_map = true,
})
```

---

## 15. `Controls:ShowMap` doesn't center when map is already open

**Symptom:** Calling `player.HUD.controls:ShowMap(pos)` does nothing when the
map screen is already open; the map doesn't center on the revealed position.

**Root cause:** `Controls:ShowMap` line 939 checks
`not self.owner.HUD:IsMapScreenOpen()` — if the map is already open, it
returns immediately without calling `FocusMapOnWorldPosition`.

**Solution:** Override `ShowMap` to close the map first when `world_position`
is provided:

```lua
if not GLOBAL.TheNet:IsDedicated() then
  AddClassPostConstruct("widgets/controls", function(self)
    local _ShowMap = self.ShowMap
    function self:ShowMap(world_position)
      if world_position ~= nil then
        if self.owner ~= nil and self.owner.HUD ~= nil and self.owner.HUD:IsMapScreenOpen() then
          TheFrontEnd:PopScreen()
        end
        _ShowMap(self, world_position)
        return
      end
      _ShowMap(self, world_position)
    end
  end)
end
```

---

## 16. `TheSim:FindEntities` by prefab name is unreliable

**Symptom:** Searching for entities with `TheSim:FindEntities(0,0,0,9999,
{"pigking"})` returns empty, even though the entity exists in the world.

**Root cause:** `TheSim:FindEntities` searches by **tags**, not prefab names.
The prefab name is only automatically added as a tag if the prefab explicitly
calls `inst:AddTag("prefab_name")`. Most prefabs (pigking, statueglommer,
moonbase, etc.) do NOT do this.

**Entities that DO have prefab name as explicit tag:**
- `critterlab` (`inst:AddTag("critterlab")` in critterlab.lua)
- `pillar_atrium` (`inst:AddTag("pillar_atrium")` in atrium_pillar.lua)
- `pillar_ruins` (check pillar_ruins.lua)

**Solution:** For reliable set piece entity finding, use
`TheWorld.topology.nodes` + `TheWorld.topology.ids` (room name matching):

```lua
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
```

Official reference: `consolecommands.lua` `c_findroom` debug command.

---

## 17. `"save"` event does NOT fire on TheWorld entity

**Symptom:** `inst:ListenForEvent("save", SaveFn)` on the world entity never
calls `SaveFn`, so mod data is never persisted.

**Root cause:** DST's save system uses **component** `OnSave`/`OnLoad` methods,
not world-level events. The `"save"` event is NOT pushed on TheWorld.

**Solution:** Call `TheSim:SetPersistentString(key, data, encode)` immediately
after the data changes, rather than relying on a save event:

```lua
local function SaveData()
  if not TheWorld then return end
  TheSim:SetPersistentString("my_mod_data", my_data_str, true)
end

-- Call SaveData() immediately after each modification, not on save event
```

---

## 18. `DataDumper`/`json` may not be in mod global scope

**Symptom:** `DataDumper(...)` or `json.encode(...)` throw nil errors in
modmain.lua, or `pcall(json.decode, str)` silently fails.

**Root cause:** Mod environment has limited globals. `DataDumper` and `json`
are game modules that may not be accessible through the mod's `GLOBAL` chain.

**Solution:** Use pure Lua string serialization for simple data:

```lua
-- Serialize: "uid1=k1,k2|uid2=k1,k3"
local function Serialize(t)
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

-- Deserialize
local function Deserialize(str)
  if not str or #str == 0 then return {} end
  local t = {}
  for entry in str:gmatch("([^|]+)") do
    local uid, ks = entry:match("([^=]+)=(.+)")
    if uid and ks then
      t[uid] = {}
      for k in ks:gmatch("([^,]+)") do
        t[uid][k] = true
      end
    end
  end
  return t
end
```

---

## 19. `player_classified.revealmapspot` works from server side

**Symptom:** Setting `revealmapspot_worldx/z` and calling
`revealmapspotevent:push()` from the server doesn't seem to trigger map
reveal on the client.

**Key fact:** This DOES work — server can push net_events on `player_classified`.
The event handler `OnRevealMapSpotEvent` on the client receives it and shows
the map spot marker.  However see Pitfall #15 for the centering issue when the
map is already open.

```lua
-- Server-side: this works
viewer.player_classified.revealmapspot_worldx:set(x)
viewer.player_classified.revealmapspot_worldz:set(z)
viewer.player_classified.revealmapspotevent:push()

-- Client receives → opens map + shows marker (if map not already open)
-- After 4 frames: RevealArea(x, y, z) removes fog of war
```

---

## 20. `map_only` action won't display for distant entities

**Symptom:** A custom `map_only` action with `maponly_checkvalidpos_fn` works
for near entities but not for far ones. The map action button doesn't appear.

**Root cause:** `maponly_checkvalidpos_fn` runs on the **client**. The client
only has networked copies of entities within a limited range. Entities far from
the player don't exist in the client's entity list, so `TheSim:FindEntities`
returns empty, `maponly_checkvalidpos_fn` returns `false`, and the engine
discards the action.

**Solution:** Two approaches:
1. Use `globalmapicon` entities (always present client-side, `SetCanSleep(false)`)
   with a custom tag replicated from the server
2. Skip the `map_only` system entirely — use a mouse handler + RPC approach
   (see Pitfall #21)

```lua
-- Approach 1: tag globalmapicons on server side
-- Server: inst.icon:AddTag("mooneye_icon")
-- Client mapscreen search: TheSim:FindEntities(pos, r, {"CLASSIFIED","globalmapicon","mooneye_icon"})
```

---

## 21. Custom Map Teleport via MouseHandler + RPC (community pattern)

**Symptom:** The official `map_only` / `pointspecialactionsfn` / `bufferedmapaction`
systems are complex and unreliable for mods. Need a simpler way.

**Root cause:** DST's map action system has many constraints:
- `playeractionpicker` component is server-only (no client replica)
- `maponly_checkvalidpos_fn` can't find far entities
- `PullUpMap` is client-only but `inspectable.GetDescription` runs on server
- `bufferedmapaction` + `SetupMapAction` requires `SpawnPrefab` server-side

**Solution (community proven, see 参考MOD/地图传送/3540476559):**

```lua
-- 1. AddModRPCHandler (global scope, no guards)
AddModRPCHandler("mymod", "teleport", function(player, x, z)
    if not TheWorld.ismastersim then return end
    if player.Physics then player.Physics:Teleport(x, 0, z) end
end)

-- 2. Client-side mouse handler (in !IsDedicated() guard)
if not GLOBAL.TheNet:IsDedicated() then
  local HalfResolution = { x = GLOBAL.RESOLUTION_X / 2, y = GLOBAL.RESOLUTION_Y / 2 }
  local screen_w, screen_h = GLOBAL.TheSim:GetScreenSize()

  local function ScreenToWorld()
    local mx, my = GLOBAL.TheSim:GetPosition()
    local nx = (mx / screen_w * GLOBAL.RESOLUTION_X - HalfResolution.x) / HalfResolution.x
    local ny = (my / screen_h * GLOBAL.RESOLUTION_Y - HalfResolution.y) / HalfResolution.y
    return GLOBAL.TheWorld.minimap.MiniMap:MapPosToWorldPos(nx, ny, 0)
  end

  AddPlayerPostInit(function(inst)
    if TheWorld.ismastersim then return end
    inst:DoTaskInTime(0.1, function()
      GLOBAL.TheInput:AddMouseButtonHandler(function(button, down)
        if button ~= 1001 or down then return end  -- right-click up
        if not GLOBAL.ThePlayer.HUD:IsMapScreenOpen() then return end
        local wx, wz = ScreenToWorld()
        GLOBAL.SendModRPCToServer(GLOBAL.MOD_RPC["mymod"]["teleport"], wx, wz)
      end)
    end)
  end)
end
```

---

## 22. DST right-click = `1001`, left-click = `1000`

**Symptom:** Using wrong button constant in mouse handlers.

**Constants:**
- `MOUSEBUTTON_LEFT = 1000`
- `MOUSEBUTTON_RIGHT = 1001`
- `MOUSEBUTTON_MIDDLE = 1002`

```lua
-- `button ~= 1001` → NOT right click → processes left clicks
-- `button ~= 1001 or down` → right/left click + key down → processes right-click release
-- `button == 1001 and not down` → right click release only
```

---

## 23. `FindItemByName` does NOT work on client inventory replica

**Symptom:** Checking `player.components.inventory:FindItemByName("item")`
on the client always returns `nil`, even when the player has the item.

**Root cause:** The client-side `inventory` component replica doesn't support
`FindItemByName`. Use server-side `inventory:Has("prefab", n, true)` instead.

---

## 24. `TheWorld.minimap.MiniMap:MapPosToWorldPos` for map coordinate conversion

**Symptom:** Using `topscreen:ScreenPosToWidgetPos → WidgetPosToMapPos →
MapPosToWorldPos` for map screen coordinate conversion is unreliable.

**Solution:** Use the HUD's minimap widget directly (community proven approach):

```lua
local function ScreenToWorldPos()
  local mx, my = GLOBAL.TheSim:GetPosition()
  local nx = (mx / screen_w * GLOBAL.RESOLUTION_X - HalfX) / HalfX
  local ny = (my / screen_h * GLOBAL.RESOLUTION_Y - HalfY) / HalfY
  return GLOBAL.TheWorld.minimap.MiniMap:MapPosToWorldPos(nx, ny, 0)
end
```

---

## 25. Drag detection for map click: track mouse down→up distance

**Symptom:** Right-click on map triggers teleport even when the user is
panning the map (click-drag-release).

**Solution:** Record `_mouse_down_pos` on mouse down, check distance on mouse up:

```lua
local _mouse_down_pos = nil
function MouseHandler(button, down, x, y)
  if button ~= 1001 then return end
  if down then _mouse_down_pos = { x = x, y = y }; return end

  -- Distance check: >10px = drag, not click
  if _mouse_down_pos then
    local dx, dy = x - _mouse_down_pos.x, y - _mouse_down_pos.y
    if dx * dx + dy * dy > 100 then return end
  end
  -- Proceed with click action
end
```

---

## 26. `GLOBAL.ArriveAnywhere` is not accessible from mod scope

**Symptom:** `customarrivecheck = GLOBAL.ArriveAnywhere` throws
"variable 'ArriveAnywhere' is not declared" in modmain.lua.

**Root cause:** `ArriveAnywhere` is a `local` function in `actions.lua`, not
exposed to `GLOBAL`. Simply omit it from the Action constructor — `rmb = true`
already allows click-at-distance.

```lua
-- BROKEN:
local ACTION = GLOBAL.Action({ customarrivecheck = GLOBAL.ArriveAnywhere })

-- WORKS:
local ACTION = GLOBAL.Action({ rmb = true, map_only = true, closes_map = true })
```

---

## 27. `inventoryitem.imagename` must NOT include `.tex` — replica auto-appends it

**Symptom:** A custom inventory item shows no icon (blank/transparent) in the
inventory, crafting menu, or on the ground. The atlas XML and Assets are
declared correctly.

**Root cause:** `inventoryitem_replica.lua` line:
```lua
function InventoryItem:SetImage(imagename)
    self.classified.image:set(imagename ~= nil and (imagename..".tex") or 0)
end
```
The replica ALWAYS appends `.tex` to the imagename before storing it. So if
you set `imagename = "myitem.tex"`, the client receives `"myitem.tex.tex"`
which doesn't match any element in the atlas XML.

**Solution:** Set `imagename` WITHOUT the `.tex` extension:

```lua
-- WRONG (client gets "myitem.tex.tex"):
inst.components.inventoryitem.imagename = "myitem.tex"

-- RIGHT (client gets "myitem.tex"):
inst.components.inventoryitem.imagename = "myitem"
```

**For the recipe:** `AddRecipe2`'s `image` parameter does NOT go through
this replica path, so it should include `.tex` to match the XML element:

```lua
AddRecipe2("hsee", {...}, TECH.NONE, {
    atlas = "images/inventoryimages/hsee.xml",
    image = "hsee.tex",  -- recipe icon keeps the .tex
})
```

**Reference:** `components/inventoryitem_replica.lua` lines 2-3.

---

## 28. `WidgetSetup` with nil prefab causes `widget = nil` crash on client

**Symptom:** `containerwidget.lua:32: attempt to index local 'widget' (a nil value)`
when opening a custom container. The server logs show no error.

**Root cause:** `Container:WidgetSetup(nil, data)` on the server calls
`self.inst.replica.container:WidgetSetup(nil, data)`. The replica also calls
`containers.widgetsetup(self, nil, data)` which uses `data` to set up the
widget. **HOWEVER**, the client's `containerwidget.lua:Open(container)` looks
up the widget by `container.prefab` or `container.components.container.type`
in the global `containers.params` table — it does NOT use the raw `widget`
struct from the replica. When neither the prefab name nor the container type
is registered in `containers.params`, `GetWidget()` returns nil.

**Solution:** Register the container in `containers.params` globally from
`modmain.lua`, then use the registered name in `WidgetSetup`. Override
dynamic slot positions by temporarily modifying the global params entry
before calling `WidgetSetup` and restoring it after:

```lua
-- modmain.lua: register globally
containers.params.my_viewer = {
  widget = {
    slotpos = { Vector3(0, 0, 0) },  -- placeholder
    animbank = "ui_fish_box_5x4",
    animbuild = "ui_fish_box_5x4",
    pos = Vector3(0, 220, 0),
  },
  type = "my_viewer",
  itemtestfn = function() return true end,
}

-- prefab: override dynamically
local saved = containers.params.my_viewer.widget
containers.params.my_viewer.widget.slotpos = dynamic_slotpos
pool.components.container:WidgetSetup("my_viewer")  -- use string name!
containers.params.my_viewer.widget = saved
```

---

## 29. `scripts/components/` files do NOT need require

**Symptom:** Using `require("components/mycomponent")` in modmain.lua errors
or doesn't work as expected.

**Root cause:** DST automatically loads all files in `scripts/components/`.
They are available via `inst:AddComponent("mycomponent")` directly.

**Contrast**: `scripts/prefabs/` files DO need to be declared in `PrefabFiles`.

---

## 30. `RegisterInventoryItemAtlas` required for recipe/crock pot icons

**Symptom:** Custom food items don't show their icon in the crock pot recipe
list, even though the inventory icon works fine.

**Root cause:** The crock pot UI looks up item icons through a separate atlas
registration (`GetInventoryItemAtlas`). Custom items are not automatically
registered.

**Solution:** Call `RegisterInventoryItemAtlas(atlas_path, prefab_name)` for
any item that needs to appear in the crock pot or as a recipe ingredient.

```lua
RegisterInventoryItemAtlas("images/inventoryimages/myfood.xml", "myfood")
```

---

## 31. Custom components need `AddReplicableComponent` for client access

**Symptom:** `inst.replica.mycomponent` is nil on the client after defining
a custom component on the server.

**Root cause:** Only officially registered components have replicas synced
to clients. Custom components need explicit registration.

**Solution:** Call `AddReplicableComponent("mycomponent")` in modmain.lua.

---

## 32. `OverrideSymbol` with invalid build name hides the symbol

**Symptom:** A part of the entity visually disappears after calling
`OverrideSymbol`, even when no error is thrown.

**Root cause:** `OverrideSymbol(old, newbuild, newsymbol)` makes the old
symbol invisible when `newbuild` or `newsymbol` do not exist in the loaded
assets. DST uses this behavior intentionally to hide symbols.

**Solution:** Verify that the `newbuild` name has been loaded (e.g., via
`inst.AnimState:AddOverrideBuild(buildname)`) and that both build and symbol
names are spelled correctly. Use intentional nil to hide:
```lua
-- Intentionally hide a symbol by using a non-existent build
inst.AnimState:OverrideSymbol("torso", "non_existent_build", "non_existent_symbol")
```

---

## 33. `characters/` prefabs need special registration for playable characters

**Symptom:** A custom character prefab loads correctly (`c_give("mycharacter")`)
but cannot be selected in the character select screen.

**Root cause:** Playable characters need additional registration beyond
`PrefabFiles` and `AddModCharacter`.

**Solution:**
```lua
-- modinfo.lua
character = { "mycharacter" }

-- modmain.lua
AddModCharacter("mycharacter", "male")  -- register as playable
```

---

## 34. Adding container component before `SetPristine()` crashes the constructor

**Symptom:**
```
container.lua:4: attempt to index field 'container' (a nil value)
```
The error occurs when calling `inst:AddComponent("container")` in a custom
prefab.

**Root cause:** The Container constructor (container.lua line 28-65) sets
`self.canbeopened = true` at line 31, which triggers the DST Class property
setter `oncanbeopened`. This setter calls
`self.inst.replica.container:SetCanBeOpened(true)`. But if `AddComponent` is
called **before** `SetPristine()`, `self.inst.replica.container` may be nil
because the entity's replica system is not yet fully initialized.

**The official pattern** (used by treasurechest, fish_box, backpack, and every
built-in container):

```lua
-- ✅ CORRECT:
inst.entity:AddNetwork()
-- ... other setup ...

inst.entity:SetPristine()

if not TheWorld.ismastersim then
    return inst
end

-- Server-side only — replica is fully ready here
inst:AddComponent("container")
inst.components.container:WidgetSetup("my_widget_name")
```

```lua
-- ❌ WRONG (crash):
inst:AddComponent("container")     -- BEFORE SetPristine!
inst.components.container:WidgetSetup(...)
inst.entity:SetPristine()
```

**Also REQUIRED:** Register the widget params in `containers.params` from
`modmain.lua`, so the client-side replica constructor can find the widget
setup automatically:

```lua
-- modmain.lua
local containers = require("containers")
containers.params.my_widget_name = {
    widget = {
        slotpos = { ... },
        animbank = "ui_chest_3x3",
        animbuild = "ui_chest_3x3",
        pos = Vector3(0, 0, 0),
    },
    type = "chest",
}
```

**Why this works:** On the CLIENT side, `container_replica.lua` constructor
(line 47) calls `containers.widgetsetup(self)`, which looks up
`params[self.inst.prefab]`. If the params are registered globally, the
client finds them automatically. Without this registration, the client's
`replica.widget` is nil and `containerwidget.lua:Open()` crashes.

**Reference:** `treasurechest.lua`, `fish_box.lua`, `krampus_sack.lua` — all
follow the same pattern.

---

## 35. `Container:WidgetSetup` must use a **string** name, not a nil+data table

**Symptom:** Calling `WidgetSetup(nil, { widget = {...}, type = "chest" })`
works on the server but causes `widget = nil` on the client when the container
is opened.

**Root cause:** The server-side `Container:WidgetSetup` calls
`self.inst.replica.container:WidgetSetup(prefab, data)`. The replica's
WidgetSetup also calls `containers.widgetsetup(self, prefab, data)`, which
sets `self.widget` correctly on the **server's replica**. But the **client**'s
replica constructor (`container_replica.lua` line 47) calls
`containers.widgetsetup(self)` **without** arguments — it looks up
`params[self.inst.prefab]`, NOT the data table passed on the server.
Additionally, `containerwidget.lua:Open()` also looks up widget from
`containers.params`, not from the replica's local `widget` field.

**Solution:** Always register params in `containers.params` and use the
registered name in `WidgetSetup`:

```lua
-- modmain.lua: register globally (runs on both server and client)
containers.params.my_container = {
    widget = {
        slotpos = { ... },
        animbank = "ui_chest_3x3",
        animbuild = "ui_chest_3x3",
        pos = Vector3(0, 0, 0),
    },
    type = "chest",
}

-- prefab: use string name
inst.components.container:WidgetSetup("my_container")   -- ✅
-- NOT: WidgetSetup(nil, { widget = {...} })             -- ❌
```

---

## 36. `AddPlayerPostInit` 内 `ismastersim` 守卫会让客户端 hook 静默失效

**Symptom:** 在 `AddPlayerPostInit` / `AddPrefabPostInit` 里注册的客户端输入/鼠标/网络事件 handler（如 `TheInput:AddMouseButtonHandler`），在玩家自己开房（非专用服务器）时完全没反应（左右键/事件均不触发），但在专用服务器客户端下正常。

**Root cause:** 非专用服务器（玩家自己开房）时客户端即主机，`TheWorld.ismastersim == true`。若注册客户端 hook 的函数里写了 `if TheWorld.ismastersim then return end`，会直接跳过注册，handler 永不绑定。该 bug 在专用服务器客户端（`ismastersim == false`）下被掩盖，所以之前"能用"只是假象。

**Solution:** 注册**客户端专属**的 input/hook 时，只依赖外层 `if not GLOBAL.TheNet:IsDedicated() then`（专用服务器无客户端，已被排除）。**不要**在 `AddPlayerPostInit` 内再判断 `ismastersim`：

```lua
-- ❌ 错误：非专用服务器（ismastersim=true）直接 return，客户端输入彻底失效
if not GLOBAL.TheNet:IsDedicated() then
  AddPlayerPostInit(function(inst)
    if TheWorld.ismastersim then return end
    inst:DoTaskInTime(0.1, function()
      GLOBAL.TheInput:AddMouseButtonHandler(MouseCallBack)
    end)
  end)
end

-- ✅ 正确：外层 IsDedicated 已保证有客户端，无需再判 ismastersim
if not GLOBAL.TheNet:IsDedicated() then
  AddPlayerPostInit(function(inst)
    inst:DoTaskInTime(0.1, function()
      GLOBAL.TheInput:AddMouseButtonHandler(MouseCallBack)
    end)
  end)
end
```

**验证链路（确认事件分发本身没问题）：**
- `input.lua:179-184` 的 `Input:OnMouseButton` 中 `self.onmousebutton:HandleEvent(...)` 是**无条件**调用的（不受当前 screen 是否处理影响）。只要 handler 注册了，地图界面下的鼠标事件一定送达回调。
- `constants.lua:394-395`：`MOUSEBUTTON_LEFT = 1000`、`MOUSEBUTTON_RIGHT = 1001`。

---

## 37. SG 组件方法名是 `GoToState`（大写 G），小写 `goToState` 会被当 nil

**Symptom:** 调用 `inst.sg:GoToState("some_state", data)` 想进入状态图（播放动画 / 过场传送），但状态没进入、或走进了 `elseif` 的 fallback（如 `Physics:Teleport`），完全没有预期效果，且**不报错**。

**Root cause:** 在 `if inst.sg and inst.sg.goToState then ... end` 这种写法里，`inst.sg.goToState` 是小写 g，而 Stategraph 组件暴露的方法名是 **`GoToState`（大写 G）**。小写字段不存在（为 nil），`if` 判断永远 false，直接跳过状态进入、落入 fallback。这种笔误静默失效，极难排查。

**Solution:** 判断与调用统一用大写 `GoToState`：

```lua
-- ❌ 错误：小写 goToState 是 nil，判断恒 false，永远走 fallback（静默失效）
if inst.sg and inst.sg.goToState then
    inst.sg:GoToState("pocketwatch_warpback", data)
elseif inst.Physics then
    inst.Physics:Teleport(x, y, z)   -- 实际永远走这里，没有动画
end

-- ✅ 正确（状态名不要随便用 pocketwatch_warpback，见第 38 条）
if inst.sg and inst.sg.GoToState then
    inst.sg:GoToState("some_valid_state", data)
elseif inst.Physics then
    inst.Physics:Teleport(x, y, z)
end
```

**参考：** 能力勋章 `medal_delivery.lua:276` 也是用大写 `GoToState` 调用的。`⚠️ 但不要用 `pocketwatch_warpback` 做你自己的过场，见第 38 条。

## 38. 不要用 `pocketwatch_warpback` 状态图做过场；且 `ScreenFade` **只在服务端**有，客户端调必崩

**Symptom A（特效/声音脏）：** 想给传送加个干净的黑屏过场（参考能力勋章时空符文），结果每次传送都带着**怀表光效**和**wanda 的怀表音效**（"wanda2/characters/wanda/watch/recall"），听起来像"复用了别的音效"，特效也特别多。

**Symptom B（崩溃）：** 在客户端用 `ThePlayer:ScreenFade(false/true, t)` 做黑屏/渐显，运行时直接报
`attempt to call method 'ScreenFade' (a nil value)`。

**Root cause A：** `pocketwatch_warpback` 是 Wanda 怀表回溯的状态图（SGwilson.lua），把三样东西**绑死**，无法只取渐隐：
- `onenter` 里 `SpawnPrefab("pocketwatch_warpback_fx")` —— 怀表蓄力特效（每次必生成）
- `pocketwatch_warpback_pst.onenter` 里 `SpawnPrefab("pocketwatch_warpbackout_fx")` —— 出口特效
- `pocketwatch_warpback_pst` 的 timeline 里 `SoundEmitter:PlaySound("wanda2/characters/wanda/watch/recall")` —— 这就是"复用的声音"，每次必播
- 且渐隐 `ScreenFade` 只在**传送距离 > 30** 时才触发（近距离只有怀表动画、没有黑屏）
- 能力勋章 `medal_spacetime_runes`（medal_delivery.lua:276）**也用了这个状态图**，所以它本身也有 wanda 特效+声音

**Root cause B（关键）：** `ScreenFade` 是 `player_common.lua` 在 **`master_postinit`（即 `ismastersim`）** 里才被 `inst.ScreenFade = fns.ScreenFade` 绑定到玩家实体的方法。函数体里 `if TheWorld.ismastersim then ... set player_classified.fadetime/isfadein ... end`，即它本质是通过 **net var 把黑屏信号同步给客户端**。客户端玩家实体的 `client_postinit` **没有**绑定 `ScreenFade`，所以 `ThePlayer.ScreenFade` 是 nil → 调用必崩。官方 `drownable.lua` / `teleporter.lua` 全都是在**服务端组件**里调它，靠 `player_classified` replica 监听到 `fadetime` 变化后自动执行全屏黑屏/渐显。

**⚠️ 旧版第 38 条写的"客户端驱动纯 ScreenFade"是错误方案**——它让客户端直接 `ThePlayer:ScreenFade`，正是导致崩溃的根因，已勘误。

**Solution（正确）：** 想要"只渐隐"的干净过场，彻底脱离 `pocketwatch_warpback`，并**把 ScreenFade 全部交给服务端驱动**：

```lua
-- 客户端（地图双击/触发传送的瞬间）：只发 RPC + 关地图，绝不要碰 ScreenFade
GLOBAL.SendModRPCToServer(GLOBAL.MOD_RPC["your_mod"]["teleport"], x, z)

-- 服务端 handler：由服务端驱动 ScreenFade（set player_classified.fadetime net var，客户端自动接收黑屏/渐显）
AddModRPCHandler("your_mod", "teleport", function(player, x, z)
    if not TheWorld.ismastersim then return end
    -- ... 找目标 tx,tz ...
    -- 先发黑屏信号，等客户端黑屏得差不多了再传送+SnapCamera→渐显，形成顺滑过场
    player:ScreenFade(false, 0.4)
    player:DoTaskInTime(0.45, function()
        if not player:IsValid() then return end
        if player.Physics then player.Physics:Teleport(tx, 0, tz) end
        player:SnapCamera()
        player:ScreenFade(true, 0.4)
    end)
end)
-- 注意：不要再用 AddClientModRPCHandler("teleport_done") 让客户端调 ScreenFade，同样会崩
```

**Why it works:** 服务端 `player:ScreenFade` 设置 `player_classified.fadetime`（`net_smallbyte`，含 iswhite 位）和 `isfadein` 两个 net var；客户端 `player_classified` replica 监听到 dirty 后自动执行全屏黑屏/渐显。全程无 wanda 特效/声音，且不会崩溃。

**Practice:** 格子优化 MOD 月眼传送已改为此方案（modmain.lua 的 `hslot_mooneye` RPC 段）。

---

## 39. 农作帽的"四角黑边"有两种来源（NutrientOverlay + GogglesOver），去掉都要在客户端 Hook widget

**Symptom:** 给 `plantregistryhat` / `nutrientsgoggleshat` 加了增强后，画面四角出现一圈黑边/暗角边框。想去掉时只 hook 了一个 widget 没生效。

**Root cause（两个独立来源，都要处理）：**

**来源① `NutrientsOver`（营养目镜边框，仅 `nutrientsgoggleshat` 触发）**
- `nutrientsgoggleshat` 在 `hats.lua` 官方自带 `inst:AddTag("nutrientsvision")`（hats.lua:3123）
- `playervision.lua:56` 检测 `EquipHasTag("nutrientsvision")`，变化时 `PushEvent("nutrientsvision")`(:59，仅 `self.inst == ThePlayer`)
- `widgets/nutrientsover.lua:20` 监听 → `ToggleNutrients(true)` → 显示 `images/fx4.xml` 的 `nutrients_over.tex` 全屏边框

**来源② `GogglesOver`（防风沙护目镜边框，两顶帽子都中招，这才是玩家实际看到的"四角黑边"）**
- `playervision:ForceGoggleVision(true)`（`playervision.lua:285`）会 `PushEvent("gogglevision", {enabled=true})`（:289）
- `widgets/gogglesover.lua:22` 监听该事件 → `ToggleGoggles(true)` → 显示 `images/fx3.xml` 的 `goggle_over.tex` 四角黑边
- **关键**：`ForceGoggleVision(true)` 同时是「防风沙/免疫沙暴致盲」的来源（`HasGoggleVision()` 返回 true）。它常被「夜视/护目镜」类功能顺手调用——例如勋章 `ommateum_certificate` 在 `medal_hook.lua:756` 就是 `ForceGoggleVision(true)` + `PushForcedNightVision(...)`，很多 MOD 照搬这个组合。**所以黑边是「防风沙」能力的副作用，绝不能删 `ForceGoggleVision` 这行，只能隐藏边框视觉。**

> ⚠️ **最关键的坑（曾导致修复失效）**：不要用「自定义 tag + `EquipHasTag`」在客户端判定装备！
> `replica.inventory:EquipHasTag`（`inventory_replica.lua:248`）在客户端走 `self.classified:GetEquips()` 分支，靠**服务端同步来的 tag** 判断。`inst:AddTag("htree_cowboy")` 这类**自定义 tag 经 classified 同步到客户端副本时不可靠**，`EquipHasTag` 返回 false → Hook 永不拦截 → 黑边照旧。
> 同理，`GLOBAL.AddPrefabPostInit`（带 `ismastersim` 守卫）只在服务端加 tag，客户端实体没有该 tag。两条旧路线都不可行。
>
> ✅ **可靠做法：直接比对装备头部物品的 prefab 名**（`GetEquippedItem(EQUIPSLOTS.HEAD).prefab`）。prefab 名客户端永远已知、100% 可靠，不依赖任何 tag 同步。

**Solution:** 在**客户端**（包 `if not GLOBAL.TheNet:IsDedicated()`）同时 Hook 两个 widget 的显示方法，装备本 MOD 帽子（prefab 名比对）时 `show` 直接 `return` 跳过边框。

```lua
if not GLOBAL.TheNet:IsDedicated() then
  local COWBOY_PREFABS = {}  -- {"plantregistryhat","nutrientsgoggleshat"}
  for _, v in ipairs(COWBOY_HATS) do COWBOY_PREFABS[v] = true end
  local function IsMyHat(owner)
    local inv = owner ~= nil and (owner.replica.inventory or owner.components.inventory)
    local head = inv ~= nil and inv:GetEquippedItem(EQUIPSLOTS.HEAD) or nil
    return head ~= nil and COWBOY_PREFABS[head.prefab] or false
  end
  -- 来源①：营养目镜边框
  AddClassPostConstruct("widgets/nutrientsover", function(self)
    local _Toggle = self.ToggleNutrients
    self.ToggleNutrients = function(self, show)
      if show and IsMyHat(self.owner) then return end
      return _Toggle(self, show)
    end
  end)
  -- 来源②：防风沙护目镜边框（真正的四角黑边）
  AddClassPostConstruct("widgets/gogglesover", function(self)
    local _Toggle = self.ToggleGoggles
    self.ToggleGoggles = function(self, show)
      if show and IsMyHat(self.owner) then return end  -- 仅隐藏边框，防风沙能力(ForceGoggleVision)不受影响
      return _Toggle(self, show)
    end
  end)
end
```
（注意：`AddClassPostConstruct` 是 MOD API，活在 modenv，**不能加 `GLOBAL.` 前缀**，否则 strict "not declared"；`EQUIPSLOTS` 是真实全局，可裸写或用 `GLOBAL.EQUIPSLOTS`）

**关联坑（必看）：**
1. `NutrientsOver` / `GogglesOver` 都只在客户端构造（视觉 widget），Hook 必须放客户端（`if not IsDedicated()` 包裹），放服务端不会执行到构造。
2. 客户端判断装备物品**必须用 `replica.inventory`**，不要写 `self.owner.components.inventory`（客户端 ThePlayer 没有完整 inventory 组件，会 nil 报错）。
3. **不要用自定义 tag + `EquipHasTag` 在客户端判定装备**（见上方⚠️）。优先 prefab 名。
4. **别混淆黑边来源**：若帽子有「夜视/护目镜」功能且调了 `ForceGoggleVision(true)`（常照搬自 ommateum_certificate 等勋章），四角黑边来自 `GogglesOver`，要 hook `gogglesover`；只 hook `nutrientsover` 是去不掉的（nutrientsgoggleshat 才是 NutrientsOver 来源，且那只是次要边框）。

**Practice:** 水中木优化 MOD 的 `farming_mount` 块（modmain.lua ~554-594）已用 prefab 名方案**同时** hook `nutrientsover` + `gogglesover` 去掉两顶农作帽的四角黑边，保留 cowboy/防电/击退免疫/饥饿下限/看营养数据/恒温/夜视/**防风沙**（ForceGoggleVision 不删，只隐藏边框）等功能。原先用 `EquipHasTag("htree_suppress_nutrients")` 的旧 hook 因自定义 tag 不可靠问题一直无效，已删除。

---

## 40. `AllRecipes` / `Ingredient` / `CRAFTING_FILTERS` 在 modmain 顶层为 nil（recipes 未加载）

**Symptom:** `modmain.lua:XX: attempt to index global 'AllRecipes' (a nil value)`，或 `Ingredient is nil`，或 `AddRecipe2` 内部 `CRAFTING_FILTERS.CRAFTING_STATION.name` 报 nil——只要 modmain 顶层直接调 `AddRecipe2` / 访问 `AllRecipes` / 用 `Ingredient(...)` 就会崩。

**Root cause:** 配方系统由 `recipe.lua`（框架：`Ingredient`、`AllRecipes={}`、`Recipe2`）、`recipes.lua`（数据总表，require 时填充 `AllRecipes` 并在 1541 行 require `recipes_filter.lua`）、`recipes_filter.lua`（定义 `CRAFTING_FILTERS`）三部分组成。`main.lua:226` 的 `require("recipes")` 在 `LoadMods`(392) 之前，但**实际 mod 加载顺序按文件夹名排序**。排在前面的 mod（如 `hpaper`）其 `modmain.lua` 可能在"任何 mod 触发过 `require("recipes")`"之前就执行，此时 `AllRecipes` / `Ingredient` / `CRAFTING_FILTERS` 全为 nil。参考 MOD 里能在 modmain 直接写 `Ingredient(...)` 的，只是因为它们加载时已有别的 mod 触发过 require，纯属"运气好"。

**Solution:** 最稳的做法是**把配方注册放进 `AddGamePostInit`**——此时整个游戏（含 `recipe.lua` / `recipes.lua` / `recipes_filter.lua`）已完全初始化，`AllRecipes` / `Ingredient` / `TECH` / `CRAFTING_FILTERS` 全部 100% 就绪，彻底避开加载顺序坑：

```lua
AddGamePostInit(function()
    for _, v in ipairs(MY_RECIPES) do
        AddRecipe2(v.name, { Ingredient("papyrus", n) }, TECH.LOST, { nounlock = true, ... })
    end
end)
```

若一定要在 modmain 顶层注册，可在访问前主动 `GLOBAL.require("recipes")`（`recipes.lua` 幂等、缓存安全、是 `main.lua:226` 那份）。⚠️ **但实测 `GLOBAL.require("recipes")` 在 hpaper 这种极靠前加载的 mod 上仍可能不生效**（require 后 `AllRecipes` 依旧 nil，原因疑似 mod 沙箱 `_G` 与 `recipe.lua` 顶层赋值的作用域不完全一致）——所以**优先用 `AddGamePostInit`**，别只靠 require。

**Practice:** 制图桌回收 MOD（`制图桌回收/modmain.lua`）最初在顶层循环 `RegisterReissueRecipe` 调 `AddRecipe2`，首行加 `GLOBAL.require("recipes")` 仍崩同一 `AllRecipes` 错；最终改为 `AddGamePostInit` 注册才彻底解决。

---

## 41. 草图只有单一 prefab `"sketch"`，靠 `sketchid` 区分种类（SpawnPrefab 不能用 `chesspiece_xxx_sketch`）

**Symptom:** 想"重制某张具体草图"时，若把配方 `product` 写成 `"chesspiece_rook_sketch"`（或 `SpawnPrefab("chesspiece_rook_sketch")`），会得到 nil / 产出空白，因为该 prefab 根本不存在。

**Root cause:** `sketch.lua` 里**只有 `Prefab("sketch", ...)` 这一个 prefab**（`sketch.lua:174`），所有草图共用它，种类由 `inst.sketchid` 决定（默认 1 = pawn）。`GetSpecificSketchPrefab()` 返回的 `"chesspiece_rook_sketch"` 只是 **craftingstation 的 item key / trinket 名**，不是可 Spawn 的 prefab 名。`SetPrefabName("sketch")`（`sketch.lua:116`）也确认了 prefab 名恒为 `"sketch"`。

**Solution:** 配方 `product = "sketch"`；产出后再补设 `sketchid` + 名字 + 图标，复刻官方 `onload`（`sketch.lua:70-85`）：
- 草图配方**不要**用 `manufactured=true`（那样 builder 直接 return、不发 `builditem`，得自己实现 station 产出，成本高）。用普通配方，builder 正常 `SpawnPrefab("sketch")`（sketchid 默认 1），再在玩家 `builditem` 事件里改实体：
```lua
AddPlayerPostInit(function(inst)
    if not TheWorld.ismastersim then return end
    inst:ListenForEvent("builditem", function(player, data)
        if data.recipe and data.item and data.item.prefab == "sketch" and REISSUE_SKETCH[data.recipe.name] ~= nil then
            ApplySketchID(data.item, REISSUE_SKETCH[data.recipe.name])  -- 设 sketchid/名字/图标
        end
    end)
end)
-- ApplySketchID: inst.sketchid = id; inst.components.named:SetName(subfmt(STRINGS.NAMES.SKETCH,{item=STRINGS.NAMES[string.upper(item.."_builder")]})); inst.components.inventoryitem:ChangeImageName(image)
```
（`builditem` 在 `GiveOrDropItem` 之前触发，改实体即生效。）

**Practice:** 制图桌回收 MOD 的 `reissue_sketch_*` 配方用 `product="sketch"` + builditem 补 `sketchid`（见 modmain.lua `ApplySketchID` / `REISSUE_SKETCH`）。

---

## 42. 制造站菜单靠 `actionstr` 匹配 station 的 `action_str`（TECH.LOST + nounlock 配方要设对）

**Symptom:** 配方用了 `TECH.LOST` + `nounlock=true`、也被 craftingstation `LearnItem` 记住了，但**就是不出现在该制造站的菜单里**。

**Root cause:** 制造站（cartographydesk / sculptingtable 等）在 `recipes.lua` 的 `PROTOTYPER_DEFS` 里各有 `action_str`（制图桌=`"CARTOGRAPHY"`、`recipes.lua:21`；陶轮=`"SCULPTING"`、`recipes.lua:22`）。玩家靠近制造站时，菜单只显示 **`recipe.actionstr` == station `action_str`** 的配方。官方雕塑配方正是靠 `actionstr="SCULPTING"` 才出现在陶轮（`recipes.lua:882`）。漏掉 `actionstr` 就只进通用分类或不显示。

**Solution:** 给 `AddRecipe2` 的 config 加 `actionstr = "CARTOGRAPHY"`（制图桌）/`"SCULPTING"`（陶轮）/ 对应 station 的 `action_str`：
```lua
AddRecipe2(rname, { Ingredient("papyrus", n) }, TECH.LOST,
    { nounlock = true, actionstr = "CARTOGRAPHY", product = ..., image = ..., no_deconstruction = true })
```

**Practice:** 制图桌回收 MOD 所有 `reissue_*` 配方加 `actionstr = "CARTOGRAPHY"`（modmain.lua `RegisterReissueRecipe`）。

---

## #43 制造站配方"显示"机制：`TECH.LOST` 必须靠 `craftingstation` 组件，`nounlock`+`actionstr` 配 station 自身科技即可

**Symptom:** 给制图桌/陶轮类 station 注册 `nounlock` 重制配方，但靠近 station 时制作菜单完全不出现该配方。

**Root cause（已用源码核实）：** DST 里"制造站"有两种完全不同的显示路径，很多人混淆：

1. **`TECH.LOST` + `nounlock` + `actionstr="XXX"`** → 该配方**没有任何 prototyper 提供其科技等级**，必须靠 nearby 实体的 `craftingstation` 组件 `KnowsRecipe(recipe)` 门控才显示（builder.lua:671 第二个条件）。陶轮 `chesspiece_*_builder` 就是这样。→ 需要给 station 实体加 `craftingstation` 组件 + `LearnItem`，且 LearnItem 时机要在 builder 评估前（prototyper TurnOn 内），时机不对就看不到。
2. **`nounlock` + `actionstr="XXX"` + 用 station 自身的科技等级（如 `TECH.CARTOGRAPHY_TWO`）** → 该配方科技等级被 station 的 prototyper 树提供，`CanPrototypeRecipe(recipe.level, desk_trees)` 直接通过（builder.lua:671 第一个条件），**不需要 craftingstation 组件**。官方 `mapscroll`（recipes.lua:816）正是 `TECH.CARTOGRAPHY_TWO + nounlock + actionstr="CARTOGRAPHY"`，自动出现在制图桌菜单。

**关键事实：**
- 制图桌在 recipes.lua:21 被定义为 `is_crafting_station = true, action_str = "CARTOGRAPHY"`，其 prototyper 树 `TUNING.PROTOTYPER_TREES.CARTOGRAPHYDESK = {CARTOGRAPHY = 2}`（tuning.lua:1300）。`TECH.CARTOGRAPHY_TWO = {CARTOGRAPHY = 2}` 定义在 constants.lua:1259。
- `actionstr` 必须 == station 的 `action_str`（"CARTOGRAPHY" / "SCULPTING" / "ORPHANAGE" …），否则不进该 station 菜单。
- `Recipe2` 的 `filter` 字段**无默认值**（recipe.lua:87 `self.filter = more_data.filter`），但 `nounlock`+`actionstr` 配方靠 station 的 `is_crafting_station` 定义自动归类到该 station 标签页，不用显式设 filter（mapscroll 就没设）。

**Solution（最稳、推荐）：** station 类重制配方直接用 station 自身科技 + `nounlock` + `actionstr`，不要用 `TECH.LOST`（除非你确实要 craftingstation 的"学会才显示"门控）：

```lua
AddRecipe2(rname,
    { Ingredient("papyrus", n) },
    TECH.CARTOGRAPHY_TWO,          -- 用 station 自身科技，靠近即显示（同 mapscroll）
    { nounlock = true, actionstr = "CARTOGRAPHY", product = ..., image = ..., no_deconstruction = true })
```

**Practice:** 制图桌回收 MOD step1 用此写法，删掉原 `TECH.LOST` + `craftingstation` 组件门控后配方正常出现在制图桌菜单。

---

## #44 配方"菜单图标/名字"解析：名字取 STRINGS.NAMES[recipe.name]，图标取 recipe.image 或 product..".tex"

**Symptom:** 自定义重制配方在制作菜单里**没有图标**（空白/灰框），且名字显示成泛用的（如所有草图都叫"草图"），而不是原物品的名字。

**Root cause（已用源码核实）：**
- **名字**：`widgets/redux/craftingmenu_details.lua:253` → `local namestr = STRINGS.NAMES[string.upper(recipe.nameoverride or recipe.name)] or STRINGS.NAMES[string.upper(recipe.product)]`。即**优先取 `STRINGS.NAMES[配方名]`**，取不到才退回 `recipe.product` 的名字。配方名起成 `reissue_xxx` 又没注册对应 `STRINGS.NAMES`，就会回落到 `product`（草图 product="sketch" → 全显示"草图"）。
- **图标**：`widgets/recipetile.lua:89` → `image = recipe.imagefn and recipe.imagefn() or recipe.image`；`recipe.lua:106` → `self.image = self.imagefn == nil and image or (self.product..".tex")`。即**没写 image 时图标 = `product..".tex"**；图集 `recipe:GetAtlas()` 默认 `"images/inventoryimages.xml"`。
- **草图真实结构（已用源码纠正，之前误判！）**：草图**不是**单一 prefab。官方 `sketch.lua:173-186` 注册了 `Prefab("sketch", ...)` **外加**每种一个 `Prefab(item.."_sketch", MakeSketchPrefab(i), ...)`（如 `chesspiece_rook_sketch`）。每个 `item.."_sketch"` prefab 在自己的 `MakeSketchPrefab(i)` 里**已经设好 `sketchid` + 名字 + 图标**（`sketch.lua:161-167`），所以 `product = "chesspiece_rook_sketch"` 直接产出正确的具体草图，**无需** `builditem` + `ChangeImageName` 的 hack。带自定义图标的种类（如 `chesspiece_clayhound_sketch`）prefab 自带 `Asset("INV_IMAGE", v.image)`，其 `<prefab>.tex` 真实存在于库存图集。⚠️ 无自定义图标的种类（如 `chesspiece_rook_sketch`）没有 INV_IMAGE，`<prefab>.tex` 不存在 → 配方菜单图标若用 `product..".tex"` 会缺失，需给配方 `image="sketch"` 回退通用图标。

**Solution（最稳、推荐，对照 krampus_sack 官方 mod 写法）：**
1. **复用官方名字+图标**：配方名直接 = 真实 prefab 名（`AddRecipe2("blueprint", ...)`），`product` 默认 = prefab → 自动用 `<prefab>.tex` + `STRINGS.NAMES.<PREFAB>`。无需写 `image`/`atlas`。
   ```lua
   AddRecipe2("blueprint", { Ingredient("papyrus", n) }, TECH.CARTOGRAPHY_TWO,
       { nounlock = true, actionstr = "CARTOGRAPHY", no_deconstruction = true })
   ```
2. **草图**：`product = "item..'_sketch'"`（真实独立 prefab，自带正确种类），配方名也用 `item.."_sketch"`。菜单显示名需注册 `STRINGS.NAMES[大写prefab]`（`craftingmenu_details.lua:253` 优先取 `STRINGS.NAMES[recipe.name]`，官方无此 prefab 条目）= `subfmt(STRINGS.NAMES.SKETCH, { item = STRINGS.NAMES[string.upper(item.."_builder")] })`（SKETCH 格式 `"{item}草图"`）。图标：`v.image` 有则传 `v.image`，无则传 `"sketch"`（通用图标，避免 `<prefab>.tex` 缺失）。
3. **绝不要**用 `product="sketch"` + `builditem` 补设 sketchid 的笨办法（之前这么写既冗余又易错）；直接用独立 prefab 产品最干净。

**Practice:** 制图桌回收 MOD step1 最终版：非草图纸配方名==prefab（krampus 模式）；草图配方 `product="chesspiece_xxx_sketch"` + 注册 `STRINGS.NAMES[CHESSPIECE_XXX_SKETCH]` = 原名 + 图标回退 `"sketch"`。

---

## #45 modmain 顶层执行时 `Prefabs` 表为空（main.lua:288 在 LoadMods 前重置）→ 靠 `Prefabs[prefab]` 守卫会跳过配方注册

**Symptom:** modmain 里用 `if Prefabs[prefab] == nil then return end` 保护配方注册，结果**部分配方（尤其非草图纸如 blueprint/广告）根本不出现在制作菜单**，而没加此守卫的配方（如草图）正常出现。

**Root cause（已用源码核实）：** `main.lua:288` 在 `ModManager:LoadMods()`（main.lua:392）**之前**执行了 `Prefabs = {}`，把 Prefabs 表重置为空。也就是说 `modmain.lua` 顶层代码运行时，`Prefabs` 表还是空的（所有 prefab 文件要等 LoadMods 之后才被 require 进表）。于是 `Prefabs[prefab] == nil` 对所有 prefab 都成立 → 守卫把配方注册全跳过。草图没加此守卫 → 照常注册 → 只有草图出现。

**Solution：**
- **不要在 modmain 顶层用 `Prefabs[prefab]` 做存在性守卫**来跳过 `AddRecipe2`。`AddRecipe2` 只注册配方数据、不实例化实体，prefab 在产品被制作时（运行时）一定已加载，不会崩。直接注册即可。
- 若确实需要避免重复注册，用「是否已注册过同名配方」判断：`if GLOBAL.AllRecipes[prefab] ~= nil then return end`（AllRecipes 在 require("recipes") 后存在），或用一个本地 `registered` 集合去重——而非查 `Prefabs`。
- 同理，`modmain` 顶层也不要依赖 `Prefabs[xxx]` 做任何「是否存在」的分支逻辑。

**Practice:** 制图桌回收 MOD 删掉 `RegisterPaperRecipe` 里的 `if GLOBAL.Prefabs[prefab] == nil then return end` 后，蓝图/广告等全部正常出现在制图桌菜单。

---

## #46 可擦纸/可重制物品是「带配置的容器」，重制配方产品不能是泛用 prefab

**Symptom:** 想做"擦除某张纸后可在制图桌重制该具体纸"的功能，但：
- 蓝图重制出来是**随机**蓝图（不是擦掉的那张）；
- 只出现**一个**泛用蓝图制作项，而非每张具体蓝图一个；
- 食谱卡/广告的菜单名显示成原始格式串 `{item}食谱卡`、`{item}广告`；
- 草图菜单图标空白。

**Root cause（已用源码核实，制图桌回收 MOD 实战）：** 蓝图/草图/食谱卡/广告都不是"一个固定内容的物品"，而是**容器**，内容在 spawn 时由字段决定：

1. **`blueprint`**（blueprint.lua）：`Prefab("blueprint", MakeAnyBlueprint)` 是**随机**的（`MakeAnyBlueprint` 在 spawn 时随机挑一个科技配方）。但蓝图.lua:240 已为**每个科技配方**注册了专用 prefab `string.lower(recipe).."_blueprint"`（如 `axe_blueprint`），其 `MakeSpecificBlueprint(recipe)` 用 `inst.components.teacher:SetRecipe(recipe)` 设成**具体**蓝图。→ 重制具体蓝图要用 `product = recipe.."_blueprint"`，绝不用泛用 `"blueprint"`。
2. **`cookingrecipecard`**（cookingrecipecard.lua）：`fn` 里 `PickRandomRecipe(inst)` 在 spawn 时随机；只有 `SetRecipe(inst, recipe_name, cooker_name)`（local 函数，无专用 prefab）能定具体内容。→ 重制具体食谱卡：产品用泛用 `"cookingrecipecard"`，但在玩家 `builditem` 事件里（`builder.lua:739` 推送 `{item=prod, recipe=recipe}`）对做出来的 item 调 `item.recipe_name=...; item.cooker_name=...; item.components.named:SetName(subfmt(STRINGS.NAMES.COOKINGRECIPECARD,{item=...}))` 补配。
3. **`temp_beta_msg`**（广告）：只有一种，spawn 即固定（`ver="rifts6"`），产品用 `"temp_beta_msg"` 即可；但它用 `mapscroll` 的库存图（实体 `ChangeImageName("mapscroll")`），菜单图标要设 `image="mapscroll"`。
4. **`sketch`**（sketch.lua:183）：每种草图有独立 prefab `item.."_sketch"`，自带 sketchid/名/图 → 产品用 `item.."_sketch"`；但菜单图标取 `product..".tex"` 在默认图集找不到（`chesspiece_rook_sketch.tex` 在 sketch 自己图集），**统一设 `image="sketch"`** 最稳。
5. **菜单名回落到格式串**：`STRINGS.NAMES.COOKINGRECIPECARD = "{item}食谱卡"`、`STRINGS.NAMES.TEMP_BETA_MSG = "{item}广告"` 是**运行时由 `named` 组件填 `{item}` 的格式串**，不是成品名。重制配方若 `name` 回落到 `STRINGS.NAMES[product]` 就会显示成原样 `{item}食谱卡`。→ 必须给重制配方注册独立的 `STRINGS.NAMES[配方大写名]`（用 `subfmt` 把 `{item}` 填成具体内容）。

**Solution（动态「擦除→记具体内容→生成配方」模式）：**
- 擦除时（hook `papereraser:DoErase`，**调原逻辑前**取内容，paper 随后被 `Remove`）：
  - sketch → `paper:GetSpecificSketchPrefab()` 得 `item.."_sketch"`，剥出 `item`
  - blueprint → `paper.recipetouse`（或 `paper.components.teacher.recipe`）得具体配方名
  - cookingrecipecard → `paper.recipe_name` + `paper.cooker_name`
  - temp_beta_msg / 简单纸 → 直接 prefab 名
- 把上述内容存进「擦除记忆」组件（挂在 TheWorld，带 OnSave/OnLoad 持久化），每条结构化 `{kind, key}`。
- `LearnItem` 时**立即** `AddRecipe2` 生成对应重制配方（玩家就在桌边，菜单立刻出现）；`OnLoad` 时遍历存储**重新生成全部配方** → 这就是"每次读取列表生成对应制作配方"。
- 产品按上面 1-4 映射；名字按 5 注册独立 STRINGS。

**Practice:** 制图桌回收 MOD（制图桌回收/modmain.lua + scripts/components/erasedlibrary.lua）即用此模式，蓝图精确、草图图标统一、食谱卡/广告名字正确。

---

## #47 容器扩容超过 20 格：必须手动抬高 `containers.MAXITEMSLOTS`（否则读档崩 `wrong number of arguments to 'insert'`）

**Symptom:** 自定义容器 `widget.numslots = 160`（或任意 > 20），进世界/读档时崩，堆栈：

```
[string "scripts/prefabs/container_classified.lua"]:15: wrong number of arguments to 'insert'
  container_classified.lua:15 in (method) InitializeSlots   numslots=160, curslots=0, i=21
  container_replica.lua:235 in (method) WidgetSetup
  ../mods/xxx/scripts/prefabs/xxx_container.lua in (field) fn
  SpawnSaveRecord → gamelogic.lua:619 PopulateWorld
```

报错文本极具误导性，看起来像自己 `table.insert` 参数写错了，实际是**网络变量槽位池耗尽**。

**Root cause（官方源码核实）：**

1. `scripts/containers.lua:2498-2500` 在**文件加载末尾**遍历 `params` 一次性算出
   `containers.MAXITEMSLOTS = math.max(..., v.widget.numslots or #v.widget.slotpos ...)`，
   官方容器最大槽位 = **20**。
2. MOD 的 `params.my_container` 是 `require("containers")` **之后**才注册的，
   这次遍历早已结束 → `MAXITEMSLOTS` 仍是 20。
3. `prefabs/container_classified.lua:1053-1059` 在 prefab fn 里按 `MAXITEMSLOTS`
   预建 `net_entity` 池 `inst._itemspool`，且在 `entity:SetPristine()` **之前**：
   ```lua
   for i = 1, containers.MAXITEMSLOTS do
       table.insert(inst._itemspool, net_entity(inst.GUID, "container._items["..i.."]", "items["..i.."]dirty"))
   end
   ```
4. `Container:WidgetSetup` → `classified:InitializeSlots(numslots)`（`container_replica.lua:235`）
   → `container_classified.lua:15` 的 `table.insert(inst._items, table.remove(inst._itemspool, 1))`。
   前 20 次成功；第 21 次池已空，**Lua 5.1 的 `table.remove` 在空表时返回 0 个值**
   （`ltablib.c` 的 `tremove` 在 `e == 0` 时 `return 0`，不是返回 `nil`），
   于是外层 `table.insert` 只收到 1 个参数 → `wrong number of arguments to 'insert'`。

**Solution:** 在 **MOD 加载阶段**（任何 `container_classified` 被 SpawnPrefab 之前）手动抬高上限，
并把容量抽成单一常量，避免两处不同步：

```lua
-- scripts/prefabs/my_container.lua 顶层（服务端/客户端共享加载）
local MY_SLOTS = 160
local containers = require("containers")
containers.MAXITEMSLOTS = math.max(containers.MAXITEMSLOTS, MY_SLOTS)

containers.params.my_container = {
    widget = { slotpos = { ... }, numslots = MY_SLOTS, ... },
    type = "my_type",
}
```

**Constraints（必须遵守）：**

- **两端一致**：服务端和客户端的 `MAXITEMSLOTS` 必须相同，否则 netvar 编号错位、
  物品同步全乱。写进 prefab 文件**顶层**（不要放进 `ismastersim` 分支）即可，两端都会 require 它。
- **不能用 `AddPrefabPostInit("container_classified", ...)` 事后补池子**：
  `net_entity` 必须在 `entity:SetPristine()` 之前创建，PostInit 回调跑在 SetPristine 之后，
  客户端不会创建对应 netvar（个别社区 MOD 这么写，只在 listen server 上碰巧能跑）。
- **运行中改没用 / 必须重启**：`container_classified` 实体在世界加载时已 spawn、池子已固化，
  而且 mod 脚本只在进程启动时 require 一次。改磁盘代码或控制台改变量都不会热重载。
  → **必须重启游戏进程**（至少退出世界回主菜单重进，建议完全退出客户端；
  专用服务器重启服务端、客户端同步更新到同一版本）。
  **不需要删档 / 新建世界**：崩溃发生在读档 `PopulateWorld` 阶段，存档未被改写；
  `SetNumSlots` 只允许变大，旧档里 ≤20 格的物品照常恢复。

**Cost（重要）：** `MAXITEMSLOTS` 是全局的，抬到 160 会让**世界里每一个**
`container_classified` 都预建 160 个 `net_entity`（官方机制，无法只给单个容器扩容）。
50 个箱子 = 8000 个 netvar，客户端还会为每个槽位注册 `items[i]dirty` 监听。
实测卡顿时优先把 `MY_SLOTS` 降到 80~100，或改用分页 / 虚拟容器方案。

**Community reference:** 可升级箱子 2484725102、储藏室 2784048339、
棱镜 1392778117、生活质量更新 3454347475、workshop-936440913（分页容器）
都用了 `containers.MAXITEMSLOTS = math.max(...)`。

**Practice:** 格子优化 hslot v3.5.3：蓝色月眼 160 格列表仓库读档崩溃，
在 `scripts/prefabs/hslot_container.lua` 顶层加这一行修复（version 3.5.2 → 3.5.3）。

---

## #48 自定义全屏面板跑到左下角：HUD 默认左下角原点，必须设 MIDDLE 锚点

**Symptom:** `ThePlayer.HUD:AddChild(MyWidget(...))` 创建的面板出现在屏幕**左下角**，
左半 / 下半被裁掉；内部子控件按 (0,0) 居中排布却完全看不到。

**Root cause:** DST 的 `Screen` / HUD 默认以**屏幕左下角**为坐标原点，
`SetPosition(0,0,0)` 不等于屏幕中心。官方居中容器都显式设了锚点
（`screens/playerhud.lua:122-123` 的 vig、`widgets/controls.lua:261-262` 的 containerroot）。

**Solution A（最小，推荐）** — 给面板自身设锚点，与父节点是谁无关：
```lua
Widget._ctor(self, "MyPanel")
self:SetHAnchor(ANCHOR_MIDDLE)
self:SetVAnchor(ANCHOR_MIDDLE)
self:SetPosition(0, 0, 0)
```

**Solution B（需要跟随 HUD 缩放时）** — 仿「简易存储 3383078008」`main/ui.lua:7-20,50`：
```lua
AddClassPostConstruct("widgets/controls", function(self)
    local root = self.containerroot.parent          -- controls 本身
    self.myroot = root:AddChild(Widget("myroot"))
    self.myroot:SetScale(TheFrontEnd:GetHUDScale())
    local old = self.SetHUDSize
    function self:SetHUDSize()
        self.myroot:SetScale(TheFrontEnd:GetHUDScale())
        return old(self)
    end
end)
-- 打开时：self.controls.myroot:AddChild(MyWidget(owner))
```
自建 root 而不是复用 `containerroot`，可避免与官方容器 UI 的显隐逻辑耦合。

**Note:** `ANCHOR_MIDDLE = 0`、`ANCHOR_LEFT = 1`（`constants.lua:77-78`）。
子控件坐标不用改——锚点只移动根 widget 的原点。若面板在高 DPI / 自定义 HUD 缩放下
大小不对，再补 Solution B 的 `SetScale(TheFrontEnd:GetHUDScale())`。

**Practice:** 格子优化 hslot v3.5.6：月眼仓库列表界面挂在 `ThePlayer.HUD` 下且未设锚点，
进游戏后面板贴在左下角、分类按钮与列表被裁切；加两行 MIDDLE 锚点即居中。

---

## #49 TrueScrollList 的 create_widgets_fn / update_fn 签名（做网格必看）

**Symptom:** 滚动列表/网格创建出来了，但格子全空、物品图标不显示；
只看到空槽框和行背景，hover 时反而能借官方 InvSlot tooltip 看到物品名。

**Root cause:** 官方 `widgets/truescrolllist.lua:58`：
```lua
self.widgets_to_update, self.widgets_per_row, self.row_height, self.visible_rows, self.end_offset
    = create_widgets_fn(context, list_root, self)
```
`create_widgets_fn` 返回**多个值**，不是 table。`truescrolllist.lua:453`：
```lua
self.update_fn(self.context, self.widgets_to_update[i], self.items[start_index + i], start_index + i)
```
第二个参数是**单个 widget**，不是 widgets 数组。写成 `widgets[index]` 恒为 nil，
所有格子直接 return、从不 SetTile/SetString。

**Key fact:** 每个 widget 对应**一个数据项**（`items_per_view = #widgets_to_update`），
`widgets_per_row` 只用于滚动一格跨一行、以及焦点上下移动。
所以做网格时要在 `create_widgets_fn` 里创建 `COLS*ROWS` 个独立格子，
自己 `cell:SetPosition(col_x, row_y)` 摆成网格，再返回
`return widgets, COLS, CELL_H, ROWS, 0`。第一行 y 取 `((ROWS-1)*CELL_H)/2`，
逐行减 CELL_H，和 scissor `(-GRID_W/2, -GRID_H/2, GRID_W, GRID_H)` 对齐。

**Other gotchas:**
- `SetItemsData(items)` 内部会调 `RefreshView()`，不用手动刷新。
- 第 10 个构造参数 `scrollbar_height_offset` 是**高度增量**，传 0；
  误传一整个 scissor_height 会让滚动条变成两倍高。
- 无数据的格子要 `cell:Hide()`；空格子也要保留 `slot.num`，拖物品才能存入对应槽。
- `ItemTile(item)` 构造参数就是物品实体；`ItemSlot:SetTile(nil)` 会 Kill 旧 tile。

**Practice:** 格子优化 hslot v3.5.7 修 `widgets[index]` 后物品正常显示；
v3.5.8 按此签名把 1 列列表改成 6×4 网格。

---

## #50 自定义 HUD 面板：图标 hover 撑爆 + 滚轮连动相机缩放

**Symptom A:** 鼠标移到分类图标上，图标变巨大且不恢复，盖住整个面板。

**Root cause A:** `ImageButton` 构造默认 `scale_on_focus = true`。当
`image_focus == image_normal` 时，`OnGainFocus` 调 `self.image:SetScale(1.2)`，
`OnLoseFocus` 调 `SetScale(1,1,1)`（`widgets/imagebutton.lua:121-156`）。
这会**覆盖 `ForceImageSize` 内部的 `ScaleToSize`**，把图标还原成贴图原始尺寸
（`filter_*.tex` 远大于按钮尺寸），而且再也不会缩回去。

**Solution A:** `btn.scale_on_focus = false`（最稳）；或设
`btn.ignore_standard_scaling = true` 走 `ScaleToSize` 分支，可保留 hover 放大且正确回弹。

**Symptom B:** 自定义面板里滚轮滚动列表时，游戏镜头同时放大/缩小。

**Root cause B:** `components/playercontroller.lua:4463` 靠
`self.inst.HUD.controls.craftingmenu.focus` 判断滚轮是否该缩放相机；
自定义面板不在官方 craftingmenu 体系里，判断恒为 false → 列表和镜头都响应。

**Solution B:** 面板打开期间 hook `TheCamera:ZoomIn` / `ZoomOut` /
`ContinuousZoomDelta` 直接 return。开关要用**活动面板实例的 `inst:IsValid()`**，
不要用裸布尔：面板被直接 Kill 而没走 OnDestroy 时，`Widget:Kill()` 会 Remove inst，
IsValid 变 false 可自动恢复缩放，不会永久锁死。切世界 `TheCamera` 会重建，
所以记录 hook 过的 camera 对象，每次打开检查并重新 hook。

**Sizing:** 官方制作栏尺寸 = `widgets/redux/craftingmenu_hud.lua:10 HEIGHT = 600`
+ `craftingmenu_widget.lua:55 MakeFrame(500, height)`，即约 500×600；
自定义面板按这个量级做即可。

**Practice:** 格子优化 hslot v3.5.9：关掉 `scale_on_focus`、hook 相机缩放、
面板由 520×504 放大到 612×600（格子 76→92、分类图标 46→56）。

---

## #51 用 CRAFTING_FILTERS 做物品分类会漏掉所有采集物 / 原料

**Symptom:** 自定义仓库的「食物」「工具」等分类点开几乎空白，
但容器里明明有肉、浆果、蔬菜、木头、宝石。

**Root cause:** `CRAFTING_FILTERS[id].recipes` + `AllRecipes[rname].product`
只能反查**可制作的成品**。采集、掉落、烹饪产物、农作物、战利品
大量物品根本不在任何配方里，按 prefab 查表恒为 nil。

**Solution（参考「简易存储 3383078008」`scripts/ss_util/terminalfn.lua:100-183`）：**
以**物品自身 tag** 为主，配方产物只作补充：

| 分类 | 判定 |
|---|---|
| 工具 | `item:HasTag("tool")` |
| 武器 | `item:HasTag("weapon")`，并排除同时是工具/园艺的物品（斧头、锄头） |
| 食物 | 遍历官方 `FOODTYPE`，`item:HasTag("edible_"..foodtype)`；补 `cookable` / `preparedfood` / `fertilizer` |
| 装备 | `item.replica.equippable:EquipSlot() ~= EQUIPSLOTS.HANDS` |
| 魔法 | `gem` / `bookcabinet_item` / prefab 含 `staff` 或 `amulet` |
| 材料 | REFINE 配方的 `product` **+ `ingredient.type`（原料）** + 常见原料白名单 |

客户端物品实体有 `HasTag` 和 `replica.equippable`，但**没有 `components`**，
不要用组件判断分类。

**Also（尺寸）：** 面板显示尺寸受 HUD 缩放影响，逻辑 612px 实测只显示约 300px
（同屏官方制作栏约 470px）。对齐时用 `self:SetScale(PANEL_SCALE)` 整体补偿，
不要逐个改内部坐标。官方制作栏尺寸依据：
`widgets/redux/craftingmenu_hud.lua:10 HEIGHT = 600` +
`craftingmenu_widget.lua:55 MakeFrame(500, height)`。

**Practice:** 格子优化 hslot v3.5.10：食物分类由空变为正确显示；面板整体放大 1.55 倍。

---

## #52 自定义 HUD 面板必须走官方 PROPORTIONAL root + 缩放系数

**Symptom:** 面板在当前屏幕上大小合适，换分辨率或玩家改「HUD 大小 / 制作栏大小」
设置后明显偏小或偏大。给面板写死 `SetScale(1.55)` 只能凑合当前环境。

**Root cause:** 官方 UI 不是固定像素：
- `frontend.lua:1233 GetHUDScale()` = `easing.linear(Profile:GetHUDSize(), .75, .35, 10) * res_scale`
- `frontend.lua:1248 GetCraftingMenuScale()` = 同上但 `.6 ~ 1.15`（分屏另算）
- 两者都乘 `res_scale = min(w/1920, h/1200)`（最小 1），高分辨率自动放大
- 控件挂在设了 `SetScaleMode(SCALEMODE_PROPORTIONAL)` 的 root 下负责分辨率适配，
  内层由 `Controls:SetHUDSize()` 设缩放系数，设置变化时统一刷新
  （`widgets/controls.lua:261-265, 556`）
- 官方制作栏挂 `controls.left_root` 用 `GetCraftingMenuScale()`；
  容器 UI 挂 `controls.containerroot` 用 `GetHUDScale()`
- 直接 `ThePlayer.HUD:AddChild(widget)` 这两层都没有 → **完全不自适应**

**Solution:** 复刻 `containerroot` 双层写法：
```lua
AddClassPostConstruct("widgets/controls", function(self)
    local Widget = GLOBAL.require("widgets/widget")
    local outer = self:AddChild(Widget("my_root_outer"))
    outer:SetHAnchor(GLOBAL.ANCHOR_MIDDLE)
    outer:SetVAnchor(GLOBAL.ANCHOR_MIDDLE)
    outer:SetScaleMode(GLOBAL.SCALEMODE_PROPORTIONAL)
    outer:SetMaxPropUpscale(GLOBAL.MAX_HUD_SCALE)
    self.my_root = outer:AddChild(Widget("my_root"))
    self.my_root:SetScale(GLOBAL.TheFrontEnd:GetCraftingMenuScale())
    local old = self.SetHUDSize
    function self:SetHUDSize()
        self.my_root:SetScale(GLOBAL.TheFrontEnd:GetCraftingMenuScale())
        return old(self)
    end
end)
```
面板挂到 `ThePlayer.HUD.controls.my_root`，**不要在面板自身再 SetScale**。
想跟制作栏同步用 `GetCraftingMenuScale()`，想跟箱子/背包同步用 `GetHUDScale()`。

**Note:** 不同分辨率下「物理像素大小」不同，但**占屏幕比例一致** ——
官方 UI 保证的是后者，不是绝对像素。

**Practice:** 格子优化 hslot v3.5.11：移除硬编码 `PANEL_SCALE = 1.55`，
改挂自建双层 root + `GetCraftingMenuScale()`。

---

## #53 自定义面板盖住手持物品 + 官方 ContainerWidget 只 Hide 一次会复活

**Symptom A:** 点开自定义面板后左键拿起物品，手持图标（跟随鼠标那个）看不见，
被面板压在下面，无法判断要放到哪一格。

**Root cause A:** DST 的「手持物品」不是独立浮层，而是挂在
`widgets/controls.lua:294 self.mousefollow = self:AddChild(Widget("follower"))` 下
（`inventorybar.lua:1504 mousefollow:AddChild(ItemTile(item))`）。
`mousefollow` 是 controls 在 ctor 里较早创建的节点；任何
`controls:AddChild(自定义root)` 追加在末尾的节点都会盖在它上面。

**Solution A:** 把面板挂到 `controls.containerroot` —— 官方容器 UI 的家：
```lua
AddClassPostConstruct("widgets/controls", function(self)
    local Widget = GLOBAL.require("widgets/widget")
    self.hslot_vault_root = self.containerroot:AddChild(Widget("hslot_vault_root"))
end)
```
`containerroot` 自带 `MIDDLE` 锚点 + `SCALEMODE_PROPORTIONAL` + `MAX_HUD_SCALE`
（controls.lua:261-264），缩放由 `Controls:SetHUDSize` 统一设成 `GetHUDScale()`
（controls.lua:563），而且**层级低于 mousefollow**。
一次性解决：锚点、分辨率自适应、HUD 缩放、z 序。
比「自建 outer root + 手动 SetScale/SetHUDSize hook」简单，也不用写死倍率。

**Symptom B:** 把官方 `ContainerWidget` 藏起来换自己的界面后，
旧的容器底图（`bganim`）和它的图标按钮还会时不时冒出来。

**Root cause B:** `ContainerWidget` 有多处会重新 `Show()`：
- `ContainerWidget:Open` 内部 `self:Show()`（containerwidget.lua:111）；
- 按钮的 `continuefrompause` 监听里 `self.button:Show()`（containerwidget.lua:105/213）；
- `Inv:OnNewContainerWidget` 还会 `SetScale`。
所以「Open 之后 Hide 一次」挡不住。

**Solution B:** 在 Open 之前置位，并连 `Show` 一起拦：
```lua
local old_Show = self.Show
self.Show = function(widget, ...)
    if widget._hslot_suppress then return end
    return old_Show(widget, ...)
end

local old_Open = self.Open
self.Open = function(widget, container, doer)
    widget._hslot_suppress = (container ~= nil and container.prefab == "my_container")
    old_Open(widget, container, doer)      -- 内部 Show 会被吞掉
    if widget._hslot_suppress then
        if widget.button  then widget.button:Hide()  end
        if widget.bgimage then widget.bgimage:Hide() end
        if widget.bganim  then widget.bganim:Hide()  end
        widget:Hide()
    end
end
```
注意 `_hslot_suppress` 必须在 `old_Open` **之前**赋值。
另外官方 `ContainerWidget:Close` 自己**不会** `Hide()`（靠 `should_close_widget` 延后 Kill），
所以 Close 时也要手动 `self:Hide()`，否则关闭瞬间旧底图会闪一下。

**代价:** 官方 widget 被整体屏蔽后，原来挂在它 `buttoninfo` 上的按钮（整理等）也没了。
按钮功能可以用自己的 `ImageButton` 复刻，点击只发
`SendRPCToServer(RPC.DoWidgetButtonAction, nil, inst, nil)`，
服务端仍走 `widget.buttoninfo.fn`（networkclientrpc.lua:528 会校验 IsOpenedBy + validfn），
业务逻辑不用重写。

**Practice:** 格子优化 hslot v3.5.12：月眼仓库 6 列 × 5 行网格面板，
挂到 `controls.containerroot` 后手持物品正常显示、旧 4x4 底图不再冒出来，
底部整理按钮（含彩虹宝石强化）用自有按钮接回同一条 RPC。

---

## #54 合并堆叠不推 itemget：自定义容器面板收不到事件

**Symptom:** 自定义容器界面（滚动网格）里，放**可堆叠**物品进去时
完全没反应——数量不更新、也不会滚动到物品所在格；
放不可堆叠物品则一切正常。

**Root cause:** `components/container.lua:483-518` 的合并分支：
```lua
-- try to burn off stacks if we're just dumping it in there
if item.components.stackable ~= nil and self.acceptsstacks then
    ...
    item = other_item.components.stackable:Put(item, src_pos)
    if item == nil then
        return true          -- ← 直接返回，没有 PushEvent("itemget")
    end
end
```
合并成功时只改了目标物品的 **stacksize 网络变量**，容器本身不推
`itemget` / `itemlose` / `refresh`。所以 `ListenForEvent("itemget", ...)`
这条最常见的「放进去就跳过去」路径对堆叠物完全失效。

**Solution（两层都要）：**

1. **低频轮询签名**，让界面至少能刷新（放在 `Widget:OnUpdate`，0.3s 一次）：
```lua
function MyPanel:ContainerSignature()
    local items = self.container:GetItems()
    local n, s = 0, 0
    for _, item in pairs(items) do
        n = n + 1
        s = s + (item.replica.stackable and item.replica.stackable:StackSize() or 1)
    end
    return n * 100003 + s
end
-- OnUpdate: sig 变了就 QueueRefresh()
```

2. **前后快照找"刚放进来"的槽位**（因为事件里拿不到 slot）：
```lua
local added
for slot = 1, numslots do
    local item, stack = items[slot], StackOf(items[slot])
    local p = self._snap and self._snap[slot]
    if item ~= nil and (p == nil or p.item == nil or p.item ~= item or stack > p.stack) then
        added = added or slot
    end
    snap[slot] = { item = item, stack = stack }
end
self._snap = snap   -- 首次为 nil，避免开面板瞬间乱跳
```
拿到 slot 后换算成当前过滤列表的 index，`IsItemFullyVisible(i)` 为 false 才
`ScrollToDataIndex(i)`（官方 `truescrolllist.lua:362`，会把该行贴到可视区底部）。

**Note:** 客户端 `item.replica.stackable:StackSize()` 是同步好的，可以直接读；
不用 `components`（客户端没有）。首次构建快照必须跳过跳转，否则一开面板就乱滚。

**Practice:** 格子优化 hslot v3.5.13：月眼仓库网格面板放入堆叠物现在会自动跳到对应格。

---

## #55 自定义面板：右键拖动 + 滚动列表多建一行防露白

**需求 A：面板能用右键拖动。**
参考「能力勋章 1909182187」`scripts/medal_globalfn.lua:512-585`：

```lua
-- ① 让背景可点击（否则鼠标落在空白处时它根本不是 hover 目标）
self.bg:SetClickable(true)
self.bg.OnControl = function(widget, control, down)
    if control ~= CONTROL_SECONDARY then return false end   -- 右键
    if down then self:StartDrag() else self:EndDrag() end
    return true
end

function MyPanel:StartDrag()
    local m = TheInput:GetScreenPosition()
    self._mouse0 = Vector3(m.x, m.y, 0)
    self._pos0 = self:GetPosition()
    self._handler = TheInput:AddMoveHandler(function(x, y)
        if not TheInput:IsMouseDown(MOUSEBUTTON_RIGHT) then   -- 松开自动结束
            self:EndDrag(); return
        end
        local s = self:GetScale()          -- ⚠️ 累计缩放（含父级 HUD 缩放）
        self:SetPosition(self._pos0.x + (x - self._mouse0.x) / s.x,
                          self._pos0.y + (y - self._mouse0.y) / s.y, 0)
    end)
end
```

要点：
- `CONTROL_SECONDARY` 是右键控制码；`MOUSEBUTTON_RIGHT = 1001`
  （`TheInput:IsMouseDown(MOUSEBUTTON_RIGHT)` → `TheSim:GetMouseButtonState`）
- 屏幕像素增量必须 **除以 `self:GetScale()`**（`Widget:GetScale` 会累乘父级），
  否则面板挂在 `controls.containerroot` 这类带 HUD 缩放的 root 下会"手比鼠标快/慢"
- `AddMoveHandler` 不会自己停，必须自己判断鼠标是否还按着；`OnDestroy` 里 `:Remove()`
- 拖动抓取面要 **可点击**，但要让 `Text` / 装饰 `Image` 保持 `SetClickable(false)`，
  否则它们会在局部挡住抓取面
- 注意副作用：`ItemSlot` 自己吃 `CONTROL_SECONDARY`（右键查看），
  所以格子上的右键不会被面板接走 —— 拖动只能从空白处/标题区抓，这是合理分工

**Note：TrueScrollList 滚动时会露白。**
`widgets/truescrolllist.lua:472` 滚动是靠 `list_root:SetPosition(0, row_offset * row_height)`，
而 `row_offset ∈ [0,1)`。如果只创建"正好可见"的格子，滑动过程中窗口底部就是空白，
最后一行看起来像"突然刷出来"。
**解决：多建 1 行格子**（`COLS * (ROWS + 1)` 个），`visible_rows` 仍然传 `ROWS`，
多出来那行落在窗口下方，滑动时正好从底部升上来（多建 2 行没用，最大露出就 1 行）。

⚠️ 同时 `create_widgets_fn` 的**第 5 个返回值 `end_offset` 必须填多建的行数**：
`end_pos = total_rows - visible_rows + end_offset`（truescrolllist.lua:278）。
填 0 会让滚动行程少一行 → **最后一行永远滚不上来**（实测 bug）。
例：16 行数据、5 行可视、多建 1 行 → end_offset 传 1，end_pos = 16-5+1 = 12 才对。

**Practice:** 格子优化 hslot v3.5.14：月眼仓库面板右键拖动；
6×4 → 10×4 网格并多渲一行，滚动不再露白。

---

## #56 拖拽面板「不跟手」：屏幕坐标→局部坐标不能只除 GetScale()

**Symptom:** 自定义面板右键拖动时，面板移动速度跟不上鼠标（像有阻尼/慢半拍），
拖得越远偏得越多。

**Root cause:** 面板挂在 `controls.containerroot` 这类带
`SetScaleMode(SCALEMODE_PROPORTIONAL)` 的 root 下时，
**引擎级的比例缩放不会出现在 `Widget:GetScale()` 里**。
用「屏幕增量 ÷ GetScale()」换算，比例永远是错的 → 累积偏差 = 不跟手。

**Solution（2885137047 `common.lua:52-76`，源自「蘑菇慕斯」的写法）：**

```lua
-- 鼠标屏幕坐标 → widget 父级局部坐标
local function GetMouseLocalPos(ui, mouse)
    local g_s = ui:GetScale()                 -- 累计缩放（含父级）
    local lx, ly = ui:GetLooseScale()         -- 自身缩放（三个返回值）
    local sx = (lx ~= 0) and (g_s.x / lx) or 1
    local sy = (ly ~= 0) and (g_s.y / ly) or 1

    local pos = ui:GetPosition()
    local world = ui:GetWorldPosition()
    -- ⚠️ 设过锚点后，GetWorldPosition 返回的是「相对锚点」的坐标，
    --    必须先换算回以屏幕左下角为原点的绝对坐标
    if (ui.v_anchor and ui.v_anchor ~= ANCHOR_BOTTOM)
        or (ui.h_anchor and ui.h_anchor ~= ANCHOR_LEFT) then
        local sw, sh = TheSim:GetScreenSize()
        if ui.v_anchor and ui.v_anchor ~= ANCHOR_BOTTOM then
            world.y = (ui.v_anchor == ANCHOR_MIDDLE) and (sh/2 + world.y) or (sh - world.y)
        end
        if ui.h_anchor and ui.h_anchor ~= ANCHOR_LEFT then
            world.x = (ui.h_anchor == ANCHOR_MIDDLE) and (sw/2 + world.x) or (sw - world.x)
        end
    end

    -- 用「真实世界坐标」反推父级原点：每帧都重算，误差会被反馈修正
    local origin_x = world.x - pos.x * sx
    local origin_y = world.y - pos.y * sy
    return Vector3((mouse.x - origin_x) / sx, (mouse.y - origin_y) / sy, 0)
end
```

拖动时记录一次「抓取点相对面板原点」的偏移，之后每帧
`SetPosition(local + offset)`，**不要用增量累加**（增量会把误差一路累积下去）。

**Note:** 用了锚点的 widget 自己要记 `self.h_anchor / self.v_anchor`
（官方没接口查，2885137047 的做法是劫持 `SetHAnchor/SetVAnchor` 记下来；
我们自己的面板直接在 ctor 里赋一次值更省事）。

**Practice:** 格子优化 hslot v3.5.16：月眼仓库面板换成这套换算后拖拽完全跟手。

## #57 客户端制作不认「隐藏口袋维度容器」里的材料（主机却正常）

**Symptom:** 自建/扩容的口袋空间容器（`entity:Hide()` 的隐藏维度容器）里放着木头，
主机（房间主）能直接在制作栏做东西，**纯客户端不行**（图标灰 / 点了做出不来），
但 Shift+左键把物品塞进去、右键取出都正常 → 说明容器本身通了，只是「制作取材料」这条路断了。

**Root cause（官方链条，逐层看）:**

1. `components/inventory_classified.lua:267-280`
   `Has(prefab, amount, checkallcontainers=true)` 会遍历
   `self._parent.replica.inventory:GetOpenContainers()` 里每个容器算 count。
2. `components/inventory_replica.lua:329` `GetOpenContainers()` 两个分支：
   - 服务端（`inst.components.inventory ~= nil`）→ 直接返回 `inventory.opencontainers`，**无过滤**
   - 客户端 → 遍历 `HUD.controls.containers`，条件是
     `v ~= nil and v.inst.entity:IsVisible() and k:IsValid()`
3. `prefabs/pocketdimensioncontainers.lua:40`（官方红/绿眼容器工厂）第一件事就是
   `inst.entity:Hide()` → 客户端 `IsVisible()` = false → **被过滤掉**，
   客户端眼里「没打开任何容器」，只有背包里的材料算数。

所以这是**官方隐藏维度容器的通病**（红眼 `shadow_container`、绿眼
`rabbitkinghorn_container` 原版同样如此），不是自己写错了。
自己照抄官方模板做的容器也会中招。

**Fix（只放宽可见性这一条，其余判断保持官方）:**

```lua
if not GLOBAL.TheNet:IsDedicated() then
  AddClassPostConstruct("components/inventory_replica", function(self)
    local _GetOpenContainers = self.GetOpenContainers
    function self:GetOpenContainers()
      local oc = _GetOpenContainers(self)
      -- 服务端分支返回的是真实 opencontainers，不用补
      if oc == nil or self.inst.components.inventory ~= nil then
        return oc
      end
      local controls = self.inst.HUD ~= nil and self.inst.HUD.controls or nil
      local list = controls ~= nil and controls.containers or nil
      if list ~= nil then
        for k, v in pairs(list) do
          -- 口袋维度容器是隐藏实体，可见性判断对它不成立
          if v ~= nil and k:IsValid() and k:HasTag("pocketdimension_container") then
            oc[k] = true
          end
        end
      end
      return oc
    end
  end)
end
```

用 tag 圈定范围，别把 `IsVisible` 判断整个删掉 —— 原版还有别的隐藏容器
不该参与制作。

**排查要点:** `container_replica:Has()`（container_replica.lua:445）要求
`self.classified ~= nil and self.opener ~= nil` 才返回真实值，否则恒
`return amount <= 0, 0`。用「面板能不能显示容器里的物品」就能快速区分：
能显示 → classified/opener 都就绪，问题一定在 opencontainers 的可见性过滤上。

**Practice:** 格子优化 hslot v3.7.2：蓝/紫/橙/黄月眼仓库 + 官方红/绿眼空间
一次性修好，客户端制作可直接取容器材料。

## #58 自定义 HUD 面板「强行缩放」：不要自己按屏幕比例算，靠 PROPORTIONAL 父级 + 一个固定常数

**Symptom:** 自定义面板在 4K 上调好尺寸后，换 1080p 就巨大（或反过来），
怎么调都有一档分辨率不对劲，观感像"被硬拉伸"。

**Root cause:** 自己写了一层「目标占屏比例」的缩放（实测两点算 k、再 `SetScale(目标像素/当前像素)`）。
父级本来就带 `SCALEMODE_PROPORTIONAL`，引擎已经按设计分辨率缩过一次，
再叠一层自算比例等于**双重换算**，任何 HUD 设置/分辨率/res_scale 变化都放大成偏差。

**正解（「简易存储 3383078008」的做法）:**

1. 面板挂在带 `SCALEMODE_PROPORTIONAL` 的官方 root 下
   （`controls.containerroot`，见 `widgets/controls.lua:261-264`；
   或者像简易存储那样挂同级再 `SetScale(GetHUDScale())`，见 `main/ui.lua:10-13`）。
2. 面板**只套一个固定常数**当设计缩放（简易存储是内部 grid `SetScale(0.6)`，
   `terminalwidget.lua:813`），不要再按屏幕算。
3. 位置永远是 `SetPosition(0,0)` —— 自己设 `SetHAnchor/SetVAnchor(ANCHOR_MIDDLE)` 后
   `0,0` 就是屏幕正中（简易存储 `terminalwidget.lua:43-51`）。
4. 要给制作栏让位：hook `playerhud:OpenCrafting/CloseCrafting`，
   `MoveTo(260,0)` / `MoveTo(0,0)`（`ui.lua:88-104`）。

**为什么要连拖动位置记忆一起改:** 位置记忆如果存屏幕绝对坐标，
「打开制作栏右移 260」就会把记忆写歪。改成存**相对默认位置的偏移**
（`实际位置 = 默认位置 + offset`），让位和用户微调就能共存。

**调参口诀:** 只有一个数要调 —— 固定缩放常数。目标屏高比例 ÷ 该分辨率下
引擎比例 × 设计高度，先估一个，实测再微调，别再引入第二层换算。

**Practice:** 格子优化 hslot v3.7.3：删掉 MeasureScale/FitPanelSize 那套，
`PANEL_SCALE = 0.79` + 居中，4K/1080p 一致。

---

## #59 冒号后直接跟比较运算符 = 语法错，块检查抓不到

**Symptom:** 开游戏直接崩，`client_log.txt` 很短（几十 KB），
最后是 `Disabling <mod> because it had an error` + `dmp written`。

**读到的报错:**
```
error loading module 'hspace/datastore' from file '...datastore.lua':
	[string "..."]:141: function arguments expected near '~='
```

**Root cause:** 把「判空」写成了方法调用形式：

```lua
-- ❌ 冒号是方法调用的语法糖，后面必须跟参数列表
if recharge:GetRechargeTime ~= nil then
-- ✅ 判空要拿函数值本身，用点
if recharge.GetRechargeTime ~= nil then
```

冒号后面跟 `~=` / `==` / `and` / `or` / `then` 一律语法错，
报错文本是 `function arguments expected near '~='`，很容易被误读成运算符问题。

**Why block checkers miss it:** 块配平（`function/if/for/while/do` ↔ `end/until`）、
括号配平、字符串闭合**全部正常** —— 这是纯 token 级错误。只查结构的脚本查不出来。

**Solution:** 用 `scripts/lua_lint.py`，它专门有一条规则：
冒号后必须是 `(` / `"` / `'` / `{`，否则报「冒号后不是方法调用」。

```bash
python scripts/lua_lint.py <file.lua> [more.lua ...]
```

**Case:** 格子优化 hslot v3.8.14，`scripts/hspace/datastore.lua:141`，
导致整个 mod 加载失败并触发 dmp。v3.8.15 修复。

**Bonus trap (写这条规则时踩的):** 用正则 `:\s*(\w*)\s*([^\s(])` 判断会因
`\w*` 回溯把 `s:gmatch(` 拆成 `gmatc`+`h`，误报一大片。
正确做法是先匹配 `:\s*(\w+)`，再手动跳过空白看下一个字符。

---

## #60 `local function X` 写在闭包之后 → 闭包里拿到的是全局 nil

**Symptom:** 某段逻辑（如自动迁移、延迟任务）**不执行、也不报错**，
没有任何日志痕迹。

**Root cause:** Lua 在**编译期**决定一个名字是 local 还是全局：

```lua
AddGamePostInit(function()
    HSpaceMigrate("hslot")      -- 编译时 HSpaceMigrate 还不是 local → 编成全局访问
end)

local function HSpaceMigrate(id) -- 声明得太晚
    ...
end
```

运行时 `_G.HSpaceMigrate` 是 nil → `attempt to call a nil value`，
如果外面还套了 pcall，就连报错都看不到。

**Solution:** 闭包要用到的 local 函数，先前向声明再赋值：

```lua
local HSpaceMigrate            -- ⚠️ 必须在闭包创建之前

AddGamePostInit(function()
    if HSpaceMigrate ~= nil then HSpaceMigrate("hslot") end
end)

HSpaceMigrate = function(id)
    ...
end
```

**Case:** 格子优化 hslot v3.8.13，旧容器自动迁移一直不触发。

---

## #61 `require` 加载的模块不在 modmain env，AddModRPCHandler 等包装函数不可见

**Symptom:** `scripts/xxx.lua` 里写 `AddModRPCHandler(...)` 报
`attempt to call a nil value`，但同样代码放在 modmain.lua 里完全正常。

**Root cause:** `modmain.lua` 的 `env` 上有 modutil 注入的一层包装
（`modutil.lua:857-880` 的 `env.AddModRPCHandler` / `env.AddClientModRPCHandler`）。
`require("scripts/xxx")` 加载的模块跑在 **_G**，看不到这层包装；
裸调全局版本又依赖 `networkrpc` / `networkclientrpc` 的加载时序。

**Solution:** 模块只**导出**处理函数，注册动作放回 modmain：

```lua
-- scripts/hspace/rpc.lua
local API = {}
API.ServerHandlers = { pull = OnPull, take = OnTake }
API.ClientHandlers = { snapshot = OnSnapshot }
return API
```

```lua
-- modmain.lua（执行期间注册才有效，不能拖到运行时）
local RPC = require("hspace/rpc")
for name, fn in pairs(RPC.ServerHandlers) do
    AddModRPCHandler("hspace", name, fn)
end
if not GLOBAL.TheNet:IsDedicated() and AddClientModRPCHandler ~= nil then
    for name, fn in pairs(RPC.ClientHandlers) do
        AddClientModRPCHandler("hspace", name, fn)
    end
end
```

⚠️ 专用服务器没有 `AddClientModRPCHandler`，必须判空。

**Case:** 格子优化 hslot v3.8.14 的 hspace 数据层。

---

## #62 鼠标键位有两套常量，`CONTROL_*` 和 `MOUSEBUTTON_*` 不能混用

**Symptom:** strict 模式报 `variable 'CONTROL_MIDDLE' is not declared`；
或者给 Widget 写了中键逻辑但永远不触发。

**Root cause:** DST 有两套**互不相通**的键位体系：

| 体系 | 值 | 谁在用 |
|------|-----|--------|
| `CONTROL_*` | 0 ~ 200 的小整数 | `Widget:OnControl(control, down)` 的参数 |
| `MOUSEBUTTON_*` | 1000+ | `TheInput:AddMouseButtonHandler(fn(button, down))` 的参数 |

```lua
-- ❌ 不存在，constants.lua 里搜 "CONTROL_MIDDLE" 是 0 个结果
self.panel.OnControl = function(self, control, down)
    if control == CONTROL_MIDDLE then ... end
end

-- ✅ 中键必须走鼠标 handler
self._mousebtn = TheInput:AddMouseButtonHandler(function(button, down)
    if button == MOUSEBUTTON_MIDDLE and down then
        self:ResetToDefaultPos()
    end
end)
```

**关键差异：**

- `Widget:OnControl` 能收到 `CONTROL_PRIMARY / SECONDARY / ACCEPT / CANCEL /
  SCROLLBACK / SCROLLFWD`，但**收不到中键**——没有对应常量。
- `AddMouseButtonHandler` 能收到全部 5 个鼠标键（左/右/中/滚上/滚下），
  但**收不到滚轮之外的控制键**，而且是**全局注册**。

**必做清理：** `AddMouseButtonHandler` 注册在全局 `TheInput` 上，
不 Remove 的话关掉面板后右键/中键仍然响应，甚至会去操作已销毁的 widget：

```lua
function MyPanel:OnDestroy()
    if self._mousebtn ~= nil then
        self._mousebtn:Remove()
        self._mousebtn = nil
    end
end
```

**常用常量对照（constants.lua）：**

| CONTROL_* | 值 | 含义 | MOUSEBUTTON_* | 值 |
|---|---|---|---|---|
| `CONTROL_PRIMARY` | 0 | 左键 | `MOUSEBUTTON_LEFT` | 1000 |
| `CONTROL_SECONDARY` | 1 | 右键 | `MOUSEBUTTON_RIGHT` | 1001 |
| `CONTROL_INSPECT` | 3 | 检查 | `MOUSEBUTTON_MIDDLE` | 1002 |
| `CONTROL_ACTION` | 4 | 动作 | `MOUSEBUTTON_SCROLLUP` | 1003 |
| `CONTROL_ACCEPT` | 29 | 确认/点击 | `MOUSEBUTTON_SCROLLDOWN` | 1004 |
| `CONTROL_CANCEL` | 30 | 取消/ESC | | |
| `CONTROL_SCROLLBACK` | 31 | 滚轮上 | | |
| `CONTROL_SCROLLFWD` | 32 | 滚轮下 | | |
| `CONTROL_FORCE_TRADE` | 40 | Ctrl | | |
| `CONTROL_FORCE_STACK` | 41 | Shift | | |

⚠️ 注意 `CONTROL_SCROLLBACK/FWD` 和 `MOUSEBUTTON_SCROLLUP/DOWN` 是**两套不同的东西**：
前者是"滚动这个动作"（滚轮/手柄肩键都能触发），后者是"滚轮物理键"。
`TrueScrollList` 用的是前者。

**Case:** 格子优化 hslot v3.8.21，重写面板时把旧 `AddMouseButtonHandler` 版拖动
改成了 `OnControl` 版，中键复位丢掉；补了个 `CONTROL_MIDDLE` 直接崩。
v3.8.22 恢复成 `MOUSEBUTTON_MIDDLE` + `AddMouseButtonHandler`。

---

## #63 Widget 没有 `DoTaskInTime` / `IsValid`——那是 EntityScript 的方法

`AddClassPostConstruct("widgets/containerwidget", ...)` 里 `self` 是 **Widget**，
不是 EntityScript。**Widget 没有 `DoTaskInTime` / `IsValid`**，只有 `self.inst`（EntityScript）才有：

```lua
-- ❌ 崩：attempt to call method 'DoTaskInTime' (a nil value)
self:DoTaskInTime(0.5, function() if not self:IsValid() then return end ... end)

-- ✅ 正确：走 self.inst
self.inst:DoTaskInTime(0.5, function()
  if not self.inst:IsValid() then return end ...
end)
```

⚠️ **更隐蔽的触发条件**：这类 bug 平时不发作——只要调用链里没有别的 MOD 改写 `Open`，
`self` 的绑定方式恰好能兜住。一旦有第三方 MOD（如船容器 `container_widget_boat`）先
`AddClassPostConstruct` 劫持了 `Open`，再用闭包转发调用，`self` 就变成纯 Widget，立即崩。
**所以"我测了没事"不等于安全，多 MOD 环境下必须按类型用对方法。**

**Case:** 格子优化 hslot v3.8.4，打开蓝眼空间崩在 `modmain.lua:1767`：
`attempt to call method 'DoTaskInTime' (a nil value)`。根因是之前加的"一次性尺寸诊断"代码
用了 `self:DoTaskInTime` + `self:IsValid()`，注释还写着"抓完即可删"却一直留着；
它被 `workshop-2986194136` 的船容器补丁转发调用后暴露。v3.8.5 删除整段诊断代码修复。

---

## #64 自定义面板挂在 `containerroot.parent` 后，抄来的锚点换算法会让拖动/命中失效

面板挂载从 `self.containerroot`（内层，无锚点）改成 `self.containerroot.parent`（外层，
`SetHAnchor/VAnchor(MIDDLE)` + `SCALEMODE_PROPORTIONAL`）后，之前抄「UI拖拽缩放」的
`GetMouseLocalPos`（按 `ui.h_anchor`/`v_anchor` 手算屏幕偏移）前提不再成立：
算出的鼠标局部坐标整体偏移 → `IsMouseOverPanel()` 恒 false → 右键拖动、中键复位全部被吞，
而且**不报任何错**（纯功能回归，日志干净）。

**正解（照搬简存 terminalwidget.lua:967-993）**：用 world_scale 动态测量——
临时把 widget 挪 10 单位，看 `GetWorldPosition()` 变化多少，得到「局部/世界」比例，
之后 `局部 = (鼠标屏幕坐标 - GetWorldPosition()) × world_scale`。不依赖任何锚点假设：

```lua
function Panel:RefreshWorldScale()
    local old_local = self:GetPosition()
    local old_world = self:GetWorldPosition()
    self:SetPosition(old_local + Vector3(10,10,0))
    local new_world = self:GetWorldPosition()
    self:SetPosition(old_local)
    local wx, wy = new_world.x-old_world.x, new_world.y-old_world.y
    self._world_scale = Vector3((wx~=0) and 10/wx or 1, (wy~=0) and 10/wy or 1, 1)
end
-- 命中判定/拖动统一用 GetMouseLocal(mouse_pos)，不再按锚点换算
```

⚠️ `TheInput:GetScreenPosition()` 返回**一个 Vector3**，别写成 `local mx,my = ...`。

**Case:** hslot v3.8.5 打开蓝眼空间后右键拖动/中键复位失效（v3.8.6 用 world_scale 法修复）。
触发背景：为照抄简存的 z 序把 hslot_vault_root 从 containerroot 改挂 containerroot.parent，
却保留了旧的锚点坐标换算。

---

## #65 拖动抖动：别在 move 循环里读实时 GetWorldPosition（用起始快照差值）

拖动面板时若每次 `AddMoveHandler` 回调都读 `GetWorldPosition()` 再算新位置，
会形成「读自己刚 SetPosition 写的值」的反馈环（同帧世界矩阵未刷新）→ 面板抖动。

**正解（能力勋章 medal_globalfn.lua:540-568）**：按下瞬间存快照，move 时只用位移差：

```lua
-- StartDrag
self._m_start = TheInput:GetScreenPosition()  -- 鼠标起始
self._p_start = self:GetPosition()            -- 面板起始
handler = AddMoveHandler(function(x,y)
  self:SetPosition(self._p_start.x + (x - self._m_start.x) * world_scale.x,
                   self._p_start.y + (y - self._m_start.y) * world_scale.y, 0)
end)
```

全程不读实时世界坐标 → 无反馈抖动。world_scale 用 #64 的动态测量法，开局测一次缓存。

**附带**：存档里的旧偏移可能把面板拖出屏幕（用户测试存档就遇到，打开后完全看不见）。
加 `IsCenterOffScreen()`：面板中心世界坐标超出 [0,screen] 就 `ResetToDefaultPos()` 回中心；
在打开首帧（延迟 1 帧等世界矩阵刷新）和松手时各查一次，别在 move 里查（同样会抖）。

---

## #66 别给可拖动面板引入第二个位置变量（制作栏让位 vs 中键复位打架）

面板位置若同时受「用户拖动偏移 `_offset`」和「外部状态默认位置（如制作栏开→+260 让位）」
两个变量控制，中键复位会失效：制作栏开着时 `ResetToDefaultPos()` 回到的是让位后的 260，
不是屏幕中心；且 OpenCrafting/CloseCrafting hook 的 `ApplyPos(true)` 与中键的
`ApplyPos(true)` 补间互相打断。

**正解：位置状态单一化** —— 默认位置恒为 (0,0)，只有一个 `_offset` 变量。
删除所有外部状态触发的 ApplyPos hook，`DefaultPos()` 不读 `IsCraftingOpen()`。
中键 = `_offset` 清零 + `ApplyPos(true)`，永远回正中。

**Case:** hslot v3.8.9 删除制作栏让位 hook，中键复位恢复正常。

---

## #67 改了 GetMouseLocal 的返回语义，却忘了改命中判定（中键/右键只有局部区域响应）

把 `GetMouseLocal()` 从「鼠标在父级的绝对坐标」改成「鼠标相对面板中心的偏移」
（`m - GetWorldPosition`，面板中心=原点）后，`IsMouseOverPanel()` 里残留的
`math.abs(loc.x - pos.x)`（pos = self:GetPosition()）就变成**重复减位置**：
面板居中(pos≈0)时碰巧对；拖到右上角(pos=+300,+200)后命中区被整体推到左上，
中键复位/右键拖动只有特定角落才响应——看起来像"负数问题"，实为偏移重复相减。

**两条铁律：**
1. 局部偏移语义下命中判定直接用 `abs(loc.x) <= 半宽`，**不再减 `self:GetPosition()`**。
   改坐标函数的返回语义时，必须全局 grep 所有调用方逐一核对。
2. 中键复位这类"面板开着就该生效"的操作**不要套 IsMouseOverPanel 门禁**：
   鼠标稍出面板就失效，还把命中判定的 bug 传导过来。让中键分支独立于命中判定。

**Case:** hslot v3.8.10 修复中键只有面板拖到右上角才响应（v3.8.6 改 world_scale 时遗留）。

---

## #68 peek_percent 覆盖 peek_height：想严格显示 N 行就别传 peek_percent

官方 `TEMPLATES.ScrollingGrid`（templates.lua:1970）：
```lua
if opts.peek_percent then peek_height = opts.widget_height * opts.peek_percent end
```
`peek_percent` 存在时会**覆盖** `peek_height`。简存传 `peek_percent=1 + peek_height=-5`
在它自己的 TrueScrollList 拷贝里没问题；照抄到官方 ScrollingGrid 则 peek=80（整整一行），
于是「6 行可见 + 1 行 peek = 视觉 7 行」，最后一行压住底部按钮。

**正解：严格 N 行只传 `peek_height=0`（0 是真值，or 不会取默认 20），不传 peek_percent。**
改 peek 会影响第一行位置（templates.lua:1996 `grid:SetPosition(..., (rows-1)/2×h + peek/2)`）：
peek 80→0 让 grid 上移 (80/2)×scale；要「第一行不动」必须同步补偿 GRID_Y。

**Case:** hslot v3.8.11 从 15列×7行 改 10列×6行，删 peek_percent、peek=0、GRID_Y -30→-6。

---

## #69 UIAnim / Widget 没有 SetAlpha 方法，用 Hide/Show

DST 的 `Widget`（及 `UIAnim`）**没有 `SetAlpha()`**——调用会报
`attempt to call method 'SetAlpha' (a nil value)`，打开界面即崩。
要控制显隐用 `widget:Hide()` / `widget:Show()`；要改颜色/透明度用
`widget.image:SetTint(r,g,b,a)`（Image）或 AnimState 的颜色方法。

**Case:** hslot v3.8.20 地图光环 `ring:SetAlpha(0)` 导致打开地图即崩，v3.8.21 改 Hide/Show 修复。

---

## #70 SetModFocus 防穿透会连 WASD 一起禁掉（HUD 轮盘只吞鼠标控制）

`PlayerHud:SetModFocus()` 让 `HasInputFocus()` 为真（playerhud.lua:1111），
`PlayerController:IsEnabled()` 随即返回 false（playercontroller.lua:494）→
移动、攻击、拾取全部停。用它做「鼠标 hover 常驻 HUD 图标防穿透」的副作用就是
「鼠标放在轮盘上人物不走」。

**正解**：不用 SetModFocus；劫持 `PlayerController:OnControl`，仅当
`CONTROL_PRIMARY(0)` / `CONTROL_SECONDARY(1)` 且鼠标坐标命中 UI 时 `return true` 吞事件，
其余交回原方法。命中用 widget 的 world_scale 坐标判定（4K 下 ImageButton 焦点不可靠），
down/up 都要吞。见 verified-api-calls.md §15。

**Case:** hslot v4.4 切斯特轮盘，玩家报告鼠标放上去 WASD 失效；v4.4.1 改 OnControl hook。

---

## #71 整理容器遇到失效物品会崩整个分片（第三方 owner setter hook）

`container:RemoveItemBySlot` → `OnRemoved` → `ClearOwner` 会写 `inventoryitem.owner`；
若别的 mod hook 了这个 setter（实测「丰耘秘境」的 `_hmr_factory_owner_setter`），
而槽里物品已 `valid:false` / `replica.inventoryitem==nil`（实测 spider_spitter），
hook 内调官方 `onowner`（inventoryitem.lua:10 `self.inst.replica.inventoryitem:SetOwner()`）
就 index nil 崩服——洞穴分片直接挂掉，玩家掉线再也连不上（客户端日志反而零报错）。

**正解**：整理前逐槽判 `item:IsValid() and item.replica.inventoryitem`；不满足就跳过
`RemoveItemBySlot`，直接 `container.slots[slot]=nil` + `PushEvent("itemlose",{slot=slot})`
（container_replica.lua 靠 itemlose 同步 netvar）。有效物品也用 pcall 兜住第三方 hook。
见 verified-api-calls.md §15。

**Case:** hslot 4.4 洞穴整理月眼空间崩 caves_server_log，v4.4.1 修。
⚠️ pcall 失败发生在官方推完 itemlose 之后，物品已脱离槽位；**必须把仍有效的 item 返回给
整理列表重新 GiveItem**，否则静默吞玩家物品。GiveItem 侧同样要 pcall（第三方 hook 可能
连设非空 owner 也崩），失败时清幽灵槽 + 推 itemlose + 放到地上，宁可掉落别吞。

---

## #72 全量覆盖写存档不能抢在异步读盘回调前（自动解锁抹记录）

`SetPersistentString(key, Serialize(all_data), true)` 是全量覆盖；若读盘 `GetPersistentString`
回调还没回来就先写（如登录 1 秒后的自动解锁），新串只含当前内存数据，回调随后到只并内存
不写盘 → 磁盘上其他 key/玩家的记录被抹掉，下次启动才暴露。

**正解**：加 `data_loaded` 标志，读盘回调（含 success=false 的空串分支）里置 true；
写盘方未加载完就 0.2s 延迟重试，等标志再写。

**Case:** hslot 4.4.1 进图自动解锁月眼，为此加 `unlock_data_loaded`。

---

## 整理容器只保护 RemoveItemBySlot 仍会崩分片

**坑**：第三方 mod 的 owner setter hook 在物品 `OnRemoved → ClearOwner` 时抛错。上一轮
只给 `RemoveItemBySlot` / `GiveItem` 加了 pcall，但整理中间环节 `src:Remove()`（堆叠合并）、
修复/降级函数仍可能触发同一 hook → 分片带崩。

**正解**：按钮和定时任务共用的整理入口（如 `DoSortAndRepair`）整体 pcall 包一层，
出错只打一条 log，正常路径零开销不刷屏。

**Case:** hslot 4.5.1 洞穴整理掉线（4.5 已保护 RemoveItem 侧仍复现，补整体护栏）。

---

## 日志归档命名陷阱：文件名≠真实局次，别误判"日志被覆盖"

**坑**：两条都会导致把存在的日志误判成"被覆盖"而放弃排查：
1. `backup/client_log/client_log_<时间戳>.txt` 的文件名时间戳是**归档时刻**（下一局启动时
   搬过来改名），内容是**上一局**。曾把 `client_log_2026-11-26-21-36-38.txt` 当昨晚日志，
   实际内部 `Current time: Wed Nov 25 22:45:44`，是 11-25 那局。
2. 云存档集群根目录 `{caves,master}_server_log.txt` 每次开服覆盖、无 backup，但**只在真
   又开服时才覆盖**。曾断言"昨晚日志被覆盖"，实际当前文件 `Current time: Thu Nov 26
   22:44:33` 正是昨晚那局，全文仅 1 个 Current time（单会话），完整保留。

**正解**：先读文件内 `Current time:` 行（不是文件名）对出事那晚；`grep -c "Current time:"`
数会话数。别急着说"被覆盖"。

## 客户端 SILENT_DISCONNECT ≠ 崩溃

**坑**：`Received ID_DST_SHARD_SILENT_DISCONNECT` 前面若紧跟 `[Shard] Starting LAN
migration...` + `SetMigrationInfo`，是**正常换图**，master 有 `migration #N Completed`。
曾据此误判洞穴分片崩溃。

**正解**：判崩溃看服务端 LUA ERROR + master 侧 `Secondary shard ... disconnected` /
`Waiting to reconnect`，别只看客户端断连行。


---

## 动态改过的三维上限重登会丢（必须仿 WX78 手动存 current）

**坑**：`health/hunger/sanity` 组件只存 current，mod 运行时直接改 `maxhealth/max` 不落盘；
组件 OnLoad 又按默认上限 clamp current。于是"装备高级物品加血上限"重登就回默认。

**正解**：`AddPrefabPostInit("player")` 包装实体 OnSave/OnLoad：存 base/mult/current，
实体 OnLoad 里先直接恢复 max（不用 SetMaxHealth，它会重置 current），再写回 current。
Case: hcane 5.6.1。

---

## useableitem 无条件注册 → 关掉多功能仍有右键 Use

**坑**：官方 cane 没有 useableitem，mod 无条件 AddComponent 后，即使关掉多功能开关，
右键 Use 动作仍在，做不出"纯加速+攻击"手杖。

**正解**：新增独立配置 gate 住 useableitem/named/OnUseFn/OnSave(all_active) 整块；关闭时
强制 all_active=false 并初始化同步一次。Case: hcane 5.6.1。

---

## AddPrefabPostInit("player") 永不触发：DST 没有 "player" 预制体

**坑**：DST 的角色都是独立 prefab（wilson/wx78/wendy...，`MakePlayerCharacter(name,...)` 用
传入 name 注册），**没有名为 "player" 的 prefab**（scripts.zip 里 0 个 `Prefab("player")`）。
写 `AddPrefabPostInit("player", fn)` 不报错但**永不执行**，导致 OnSave/OnLoad 包装、登录扫描
等整段变成死代码，排查还很难发现（不报错、无 log）。

**正解**：用官方 `modutil.lua:586` 的 `AddPlayerPostInit(fn)`：
```lua
AddPlayerPostInit(function(inst)
  if not TheWorld.ismastersim then return end  -- 客机也会触发，服务端逻辑要守卫
  ...
end)
```
它内部是 `AddPrefabPostInitAny(function(inst) if inst and inst:HasTag("player") then fn(inst) end end)`。

**⚠️ 项目内 hslot 也用了 AddPrefabPostInit("player")（modmain.lua 约 922 行进图自动解锁），
同样永不触发——待用户确认后修。**

Case: hcane 5.6.1 → 5.6.2（三维持久化整段 dead code，审查发现）。

---

## 三维上限快照跨存档会覆盖角色自身机制

**坑**：存了"原始上限 base × 倍率"再读档，若角色机制（WX78 电路 / Wolfgang 饥饿上限）
在组件 OnLoad 后已合法改过上限，直接 `max = base * mult` 会把角色机制的值覆盖成旧快照。

**正解**：读档时取 `math.max(角色当前 max, 存档 base)` 作为新 base，再乘倍率；既不降低
上限，又能恢复 mod 增益。同时 `_original_*` 也更新成这个 baseline，保证后续重算一致。

**配套**：`ondropped` 清 `_original_*` 时必须**连同 `_health_mult/_hunger_mult/_sanity_mult`
一起清**，否则 OnSave 守卫只看 `_original_*` 会出现"未装备也把 buff 存档"的不对称。
Case: hcane 5.6.2。

## modinfo 新配置键必须同时在 modmain config 表 GetModConfigData
Case: hcane 5.6.3。modinfo 加了 `enable_gem_abilities` / `gem_unlock_required`，
modmain 的 `local config = {...}` 忘了加对应键 → `config.enable_gem_abilities` 恒 nil，
`nil ~= false` 恒 true → 玩家关开关也不生效，所有 `if not GEM_ENABLED` 成死代码。
**每次新增配置键，逐字核对 modinfo 的 key 与 modmain config 表的键名。**

## local function 前向引用：捕获全局 nil（RPC handler 与普通函数都会中）
Case: hcane 5.6.3。`set_active` RPC（213 行）调 `SyncCaneSpellAvailability`（429 行才定义），
不在顶部 `local SyncCaneSpellAvailability` 前置声明 → 闭包捕获全局 nil，玩家点击时才崩
（开服不报错，极易漏测）。修法：顶部 `local F`，定义处改 `F = function(...) end`。
Case: hcane 5.6.5→5.6.6。同一坑发生在普通函数：`SyncMultiStateToClient`（166 行）调
191 行才定义的 `FindItemAnywhere` → 进图首帧即崩 `attempt to call global 'FindItemAnywhere' (a nil value)`。
**Lua 块配平检查抓不到**。提交前扫一遍：`local function X` 定义行必须早于任何 `X(` 调用行
（除非有前向 `local X` 声明）；修法是定义提前，或顶部前向声明 + 定义处改 `X = function(...)`。

## 普攻 onattack 路径用 attacker 判施法者，别用 GetGrandOwner
Case: hcane 5.6.7。红宝石照抄官方 onattack_red 时判据写成
`inst.components.inventoryitem:GetGrandOwner()._hcane_active_gem=="red"`，点燃完全不触发：
攻击帧手杖处于 activeitem / 快速卸装中间态，`GetGrandOwner()` 会短暂失效。
官方 `onattack_red` 与 `weapon:DoAttack` 都传 `attacker`（combat owner）。
**规则：普攻 / weapon.onattack / onprojectilelaunched 用 `attacker` 参数；
右键 / UI 等物品主动作才用 `inventoryitem:GetGrandOwner()`。**
另：`staff_common.fns.red` 会覆盖 weapon 的 damage/range/projectile（king_cane 靠它切模式），
给已有武器加"红宝石能力"时只照抄 `onattack_red` 函数体，别直接调 `fns.red(inst)`，否则破坏原武器。

## 配置 gate 别挡住状态同步路径
Case: hcane 5.6.3。轮盘 `RefreshStateFromNetvar()` 开头 `if not self.unlock_enabled then return end`
→ 关闭"点击解锁"时激活态 netvar 也不读，宝石点亮无反馈。
**配置开关只 gate 功能可用性（_GemUsable），不要 gate netvar → 本地字段的同步。**

## hover 复位别覆盖 active 项视觉；world_scale 缓存要随 HUD 缩放失效
Case: hcane 5.6.3。① `_ApplyHover` 的 else 分支把激活项 +8 外移清掉 → 鼠标划过抖动，
修法是 active 判定优先于 hover。② world_scale 存实例字段永久缓存，玩家改 UI 缩放后
命中/拖动错位，修法是在 widget 的 `OnShow` 里 `self._world_scale = nil`。

## 新建 Widget 必查：Widget 没有 DoTaskInTime / IsValid（hcane 5.6.4 再犯）
Case: hcane 5.6.4。`hcane_gem_dial.lua:191` 在自定义 Widget 的 `_ctor` 里写
`self:DoTaskInTime(0, ...)` → 进图时 `attempt to call method 'DoTaskInTime' (a nil value)`，
Controls 构造中断，连锁导致 `inventory.lua:2045 ... self.inst.HUD.controls:ShowCraftingAndInventory()`
（controls 为 nil）——**两个报错看起来无关，实际同一个根因**。
修法：`self.inst:DoTaskInTime(...)`，闭包里用 `self.inst:IsValid()`。
**写完新 Widget 立刻 grep `self:DoTaskInTime|self:DoPeriodicTask|self:IsValid`，全改成 self.inst。**

## 新功能与旧扫描共用同一个组件 → 互相 Add/Remove 拆台
Case: hcane 5.6.8。六色 UI 的橙宝石能力照抄官方 blinkstaff：`ApplyGemAbility` 里
`AddComponent("blinkstaff")`；但扫描 15 格的 `DoAutotask` 橙宝石分支也在 Add/Remove
同一个组件（每 0.36s 跑一次）。结果 UI 挂上去下一轮被扫描拆掉，闪烁持续失效。
修法：**新功能避开共用组件**——橙色改走 `spellcaster.canuseonpoint`（自写简化 blink），
与扫描的 blinkstaff 完全隔离。教训：给已有多套逻辑的 prefab 加新能力时，
先 grep 目标组件名，确认没有第二套系统在同一组件上做 Add/Remove。

## ItemTile 构造时 HUD.controls 可能还是 nil（锚点写不进去）
Case: hcane 5.6.17。在 `AddClassPostConstruct("widgets/itemtile", ...)` 里直接写
`GLOBAL.ThePlayer.HUD.controls.hcane_gem_anchor = ...` → Controls:ctor 尚未返回时
`HUD.controls == nil`，锚点永远没写入，轮盘只能待在兜底位置。
修法：`self.inst:DoTaskInTime(0.1, retry)` 延迟重试（限次 20）；itemtile 的 onremove
里用 `controls.hcane_gem_anchor == self.hcane_gem_status` 判断只清自己的锚点，
避免 ItemTile 重建时误清新 tile 的锚点。

**7 等分轮盘布局坑**：从正上开始 7 等分时第 4/5 项落在正下方两侧，R=76 会盖住手杖图标；
本项目把 R 提到 88、中心热区从 34 缩到 26（热区只盖状态图标，不吞下方手杖格左键）。
另外轮盘中心若再画一遍手杖图标会和状态格重叠 → 中心只留透明 tooltip 热区。

## cannotuse 一刀切禁掉右键 use 开关（紫/橙法杖挤掉 use 组件）
Case: hcane 5.6.17→5.6.18。上一版为了"让右键给法杖"，写成
`if 激活任意宝石 then inst:AddTag("cannotuse") end`，结果紫/橙激活后
右键物品栏手杖格的 use 开关完全失效。根因：useableitem 的 USEITEM 在
INVENTORY 上下文收集，门控条件正是 `not HasAnyTag("inuse","cannotuse")`。
而法杖能力在 USEITEM/EQUIPPED/POINT 上下文，**本来就分离**，无需 cannotuse。
修法：`inst:RemoveTag("cannotuse")`；只有 §16 那种真同上下文竞争才按需加。
**判断依据看 componentactions.lua 的 action handler 属于哪张上下文表，别凭直觉。**

## 轮盘被物品栏盖住 + Text 误用 SetTint 崩溃
Case: hcane 5.6.18。① 轮盘 root 挂 `containerroot.parent`，而 `bottom_root`（物品栏）
在 controls.lua:508 才创建 → 物品栏渲染在上层，宝石被盖住。修法：
`self.hcane_gem_root:MoveToFront()`（widget.lua:68 官方方法）。
② 轮盘 none 项改用 `Text` 字形后仍调 `SetTint`/`SetBlendMode` → 崩，
因为 Text 继承 Widget 而非 Image。修法：分派 `SetColour` / `SetTint`（见 verified §22）。
③ 巨大 tooltip 图会盖住宝石，改成一行短提示即可。

## 状态能力门禁只看 inst.all_active 会漏刷新（绿杖拆解）
Case: hcane 5.6.19。`want_green = gem=="green" and inst.all_active==true` 加门禁后，
若只在 set_active 时算 spellcaster，则总开关切换/存档恢复后拆解 still 挂或 still 清空。
修法：ToggleCaneActive 改完 all_active 立刻 `ApplyGemAbility(inst)`；equipped 事件也补一次。
概念：**能力门禁 = 状态变更处都要重算**，不是只在选择能力处算。

## 调试清除存档要清内存 + 落盘 + 同步三件
Case: hcane 5.6.19。`hcane_cleargems()` 若只清 `GEM_UNLOCK_DATA` 不落盘，
重启存档回来；只落盘不推 netvar，UI 还显示已解锁。
正确：`for uid in pairs(GEM_UNLOCK_DATA) do GEM_UNLOCK_DATA[uid]=nil end`
→ `SaveGemUnlockData()` → 对每个玩家 `SyncGemStateToClient(player)`。
用 `rawset(GLOBAL, "hcane_cleargems", fn)` 暴露控制台命令（strict 模式安全）。

## 轮盘 hover 放大失效：_SetExpanded 早退导致视觉不刷新
Case: hcane 5.6.20。5.6.19 为「hover 不放大」在 RefreshVisual 里写死 `SetScale(GEM_SCALE)`；
5.6.20 恢复放大后，若只在 `_SetExpanded` 里刷视觉，expanded 状态已是 true 时换 hover 项会早退，
放大看不到。修法：`_ApplyHover` 改完 `_hover_kind/_hover_idx` 后直接 `self:RefreshVisual()`。

## 单字形 none 项误用 Widget 容器包双 Text 会残留旧字符
Case: hcane 5.6.20。原来 none 项是 `Widget` 容器 + ghost/bulb 两个子 Text，改成单个 Text 后，
若仍调 `img._ghost/_bulb` 会崩（字段不存在）。修法：none 项直接 `Text(NEWFONT, size, glyph)`，
`_is_text=true`，`RefreshVisual` 用 `img:SetString(target)` + `img:SetColour()`，glow 层同步 SetString。

## 非等分扇区边界判定方向写反
Case: hcane 5.6.21。FAN_BOUNDS 是「下边界」降序数组，deg 从正右 0 增到正左 180。
判定必须 `if deg >= FAN_BOUNDS[i] then idx = i; break end` 从高到低找第一个满足的；
若写成 `deg > FAN_BOUNDS[i]` 且数组含 180/0 端点，边缘项永远匹配不到或全落最后一项。

## 两段式点击别让服务端"重复取消"抢先
Case: hcane 5.6.21。服务端 set_active 有 `key == active → 清空` 分支（5.6.17 加的）。
客户端改成「已在该状态 → toggle_multi」后就不会再发重复 set_active，
否则第二次点击会先清空宝石再 toggle，状态分叉。新增两段式逻辑时要同步检查服务端去重分支。

## 双环布局别改角度扇区判定
Case: hcane 5.6.22。轮盘改内外双环后，FAN_BOUNDS 的角度边界与 idx 映射完全不动——
命中只看 atan2 角度，半径差异只影响图标画在哪，不影响扇区归属。
若误把 FAN_OUTER_RADIUS 设成内圈半径(62)，外圈 4 项会点不到。R_OUT+余量才对。

## 解锁态差距靠"已解锁提亮"而非"未解锁压黑"
Case: hcane 5.6.22。5.6.20 曾把未解锁压到 0.22 被反馈"清空后 UI 都没了"；
0.5 又被反馈"和解锁差距太小"。正解：未解锁留 0.32 可辨轮廓，
已解锁叠常驻白光(0.3)+选中/hover(0.8)，对比差在已解锁侧做，不在未解锁侧压黑。

## 轮盘双环视觉与角度扇区错位
Case: hcane 5.6.22→5.6.23。把 7 项拆成内外两圈后，图标画在 R=62/108，
但 hit_test 仍按 atan2 角度分扇区，玩家点图标时命中的是"该角度对应的项"而非"看到的项"，
选取像乱的。小半径轮盘别做双环，单环视觉与角度一一对应。

## tooltip 只在 hover 变化时更新 → 点击激活后文案不刷新
Case: hcane 5.6.23。`_ApplyHover` 有早退（hover 未变直接 return），
点击激活宝石后 active 变了但鼠标没动 → tooltip 仍显示"左键+宝石名"，
用户反馈"激活的也显示宝石名"。修法：RefreshVisual 末尾无条件重刷 tooltip。

## 半圆轮盘"向内放大"观感差
Case: hcane 5.6.23→5.6.24。hover/选中把图标位置乘 0.8 往圆心收，用户反馈"看着太怪"。
半圆布局没有下方图标需要避让，向外放大（固定 base 位置、只放大 scale）更自然；
半径从 82 加到 104 后，最边缘两项放大也不会碰到手杖格。

## per-inst netvar 复用普通字段同名 → 能力逻辑全失效
Case: hcane 5.6.26。`inst._hcane_active_gem` 本来是服务端普通字符串字段（能力逻辑读 `== "red"`），
若把 netvar 起名成同名，字段变成 netvar 对象，所有比较失效。修法：netvar 用独立名字
（如 `_hcane_gem_net`）+ sync 函数把普通字段 set 进 netvar。

## 扇区超出上半圆时角度判定顺序写反
Case: hcane 5.6.26。红/橙扇区各超出 15°，橙超出部分 atan2 返回负值 wrap 成 345..360。
若先判 `deg >= 180`（想抓红超出 180..195），会把橙的 345..360 也吞进去 → 橙超出区点不到。
修法：先判 `deg >= 345` 给橙，再判 `deg <= 195` 给上半圆+红。

## 解锁按 userid 改按物品后，全局 UI 读不到
Case: hcane 5.6.26。解锁改存 cane inst 后，全局轮盘只有一个、无物品实例引用，
不能直接读 cane netvar。修法：保留玩家级 classified netvar 作为「当前物品状态镜像」，
服务端在解锁/装备切换时把当前 cane 的解锁串/active/multi 推到镜像，轮盘继续读镜像。

## 全局 UI 只读玩家级镜像 → 多物品时显示错位/全黑（对 5.6.26 结论的更正）
Case: hcane 5.6.27。5.6.26 曾建议"全局轮盘保留 classified 镜像、继续读镜像"。
实测多手杖时镜像只反映**装备栏那把**：轮盘视觉挂在物品栏 A 上，解锁却显示装备栏 B；
点一次 set_active 把 B 的空解锁串推到镜像 → 整圈全黑。
更正：全局 UI 必须按 `Ents[guid]` 直接读**焦点物品自己的 netvar**，并监听该实体的 dirty；
玩家级镜像只作进图首帧实体未就绪的回退。GUID 由锚点 itemtile 写入 controls，随 RPC 回传，
服务端按 GUID 精确定位目标（校验 owner 防伪造）。另：两个重叠开关配置应合并成一个，
两个入口（use 组件/UI）都调同一个 Toggle 函数。

## 删除配置项后残留引用
Case: hcane 5.6.27。删 modinfo 的 `enable_cane_toggle` 后，必须同时清 modmain 的
`config` 表读取、`passive_only` 派生变量、以及 `if config.xxx ~= false then ... else ... end`
整段分支（把 if 分支内容上提、删 else）。漏清会取到 nil 或把原"纯被动"逻辑残留。


## 更正：5.6.27 GUID 焦点方案在「仅装备栏可操作」需求下应回退（hcane 5.6.28）
用户反馈焦点机制"有点奇怪"并要求简化。5.6.27 的 `focus_guid`/`_BindFocusCane`/RPC 带 GUID
在需求收敛为「只有装备栏手杖可改宝石」后是多余复杂度，且多手杖视觉锚点仍易漂移。
5.6.28 改回：RPC/镜像固定装备栏手杖；轮盘只读 classified；`IsEquipped()` 才写锚点，
0.5s 周期复核装备状态；角标贴图与锚点拆成两个 child。经验：设计前先问"UI 服务哪件物品"，
别默认上 GUID 焦点。


## 装备切换瞬间镜像为空 → 轮盘全黑（hcane 5.6.29）
Case: hcane 5.6.29。仅靠 `ListenForEvent("equipped", SyncGemStateToClient)` 不够：
事件触发顺序/owner 归属可能让镜像推成旧装备或空解锁，客户端首帧读镜像即整圈黑。
补法：客户端缓存 hands GUID，变化才发 `refresh_state` RPC 请求服务端重推；
服务端装备事件后 0.1s 再补推一次；客户端 0.15s/0.5s 主动重刷显示。
另：双角标需求（物品格左上角宝石贴图 + 装备栏原中心宝石/鬼魂灯泡）用同一个状态 Widget
构造参数 `corner_mode` 区分——角标无宝石留空，中心无宝石显示鬼魂/灯泡，数据源共用实例 netvar。


## 状态已走 netvar 后残留的卸装重建导致全栏闪烁（hcane 5.6.30）
Case: hcane 5.6.30。ToggleCaneActive 早期为刷新图标/名字用 Unequip+Equip 触发 ItemTile 重建。
后来状态格/角标/轮盘都改走 per-inst netvar dirty，但这段无门禁的卸装重建没删——
切总开关时整个物品栏 ItemTile 重建，视觉上"整个 UI 刷一遍"。
修法：给卸装重建加门禁，仅当 `enable_tool_toggle_icon`/`enable_tool_toggle_rename`
真开启（这两项才改 ItemTile 渲染内容、必须重建）时才做；默认两项 false 时不重建。
经验：把状态刷新迁移到 netvar 后，回头清一遍旧的"靠重建/轮询刷新 UI"代码，否则留着白耗性能+闪烁。


## 误把冰杖 coldness 当冻结时长（hcane 5.6.31）
Case: hcane 5.6.31。用户反馈"冰冻效果没之前强，要比 icestaff3 强"，一度以为是冷度 16 太小。
查证：官方 icestaff3 冷度才 3、冻结时长默认 10s；hcane 冷度 16 已远超，但时长同样是 10s。
根因认知差：`AddColdness(coldness, freezetime)` 第 1 参只管越抗性门槛、第 2 参才管时长。
用户明确要 16+16（=32 冷度），即提升"一次冻住高抗性目标"的能力，不改时长。
经验：调冰杖强度前先分清"冻不住"vs"冻得短"，前者加 coldness、后者加 freezetime，别混。


## AddColdness 参数别写成冷度累加：用户说的 16,16 是冷度+时长（hcane 5.6.32）
Case: hcane 5.6.32。用户诉求"冰冻比 icestaff3 强"，笔者先理解成"冷度翻倍"写了
`AddColdness(16+16)`，用户纠正为 `AddColdness(16, 16)`。教训：读数值需求时先确认
是同一参数累加、还是第二个参数；`AddColdness(coldness, freezetime)` 的第 2 参才是时长。


## 解锁材料扩展别逐 key 扫背包（hcane 5.6.33）
Case: hcane 5.6.33。解锁从单宝石扩到四类同色物品 + 彩虹全解锁时，若沿用旧
`PlayerHasGem_prefab(player, prefabs)` 对每个 key 各扫一次背包，会变成 6 次线性扫描。
改为 `CollectHeldPrefabs` 一次 FindItems 建集合 + O(1) 查找。另：新功能挂到已有
`ToggleCaneActive` 单一入口，右键/轮盘两个入口自动共用，别在两个 RPC 里各写一遍。

## 解耦配置门禁时误删总开关门禁：自动耕地不再受右键控制（hcane 6.1.1）
**现象**：6.0 大改后右键/轮盘总开关关掉，3x3 自动耕地仍在跑；15 格自动播种照常（这条是设计如此，用户明确要求不受总开关）。
**根因**：6.0 把 `UpdateAutoFarm` 的 `should_run` 里 `and inst.all_active` 删了，注释还写成「独立任务，不受右键总开关」。
5.x 原版是 `范围>0 and inst.all_active and 已装备` 三个条件，6.0 那个大提交里 `git show` 可见唯一删除的 `and inst.all_active` 就是这行。
**排查方法**：`git show <大改提交> -- modmain.lua | grep -E '^[-+].*all_active'` 直接看门禁增删；
再对比 5.x 版所有 `all_active` 出现位置，确认哪些受控功能被解耦掉。
**教训**：把「配置项门禁」（如 tool_enable 只管 use 组件注册）和「总开关门禁」（all_active）解耦时，
只移前者、保留后者；别顺手把 all_active 一起删。改完用 `UpdateAllFeatures()` 逐项核对每个 Update 函数的门禁。


## 本地 mod + 工坊同一份 mod 同时启用 → netvar 重名 native 崩溃（hslot 4.8.4 / workshop-3619535489 4.7）
**现象**：读档进世界瞬间闪退，client_log.txt 里 `LUA ERROR` 为 0，但尾部有
`Registering duplicate lua network variable 819345884 in entity player_classified[100204]`
→ `Break at: ..\source\simlib\Entity.cpp(399)` → 写出 `donotstarvetogether_client.dmp` + 启动 CrashReporter。
Lua 栈指向 `workshop-3619535489/modmain.lua:317 in net_string` / `player_common.lua:2645`（SendResumeRequestToServer）。
**根因**：同一 mod 的本地目录版 `hslot` 4.8.4 与工坊订阅版 `workshop-3619535489` 4.7 同时启用，
两者都在 `AddPrefabPostInit("player_classified")` 注册同名 netvar：
`GLOBAL.net_string(inst.GUID, "_hslot_unlock", "hslotUnlockDirty")`（本地 318 行 / 工坊 317 行）与
`GLOBAL.net_event(inst.GUID, "hslotTeleportSuccess")`。同一实体重复注册同名 netvar → 引擎 native assert，
不是 Lua 错误，log_triage 抓不到。日志还伴随 `component trader already exists on entity chester_eyebone!`（两份重复加组件）。
**排查铁律**：client_log 零 LUA ERROR 但仍崩溃 → 直接看日志尾部 100 行找 `Break at:` /
`duplicate lua network variable` / `CrashReporter launched`，别只跑 log_triage（它只抓 LUA ERROR）。
**修法**：同一 mod 只能留一份——模组列表/服端 `modoverrides.lua` 禁用 `workshop-3619535489`（工坊 4.7），
保留本地 `hslot` 4.8.4（或反过来），重启。
**别想着代码兜底**：后加载的工坊版没有 `if inst._hslot_unlock == nil then` 门禁，本地版单方面加 guard 挡不住它重复注册；只能二选一禁用。


## 新增配置项没写进旧存档 modoverrides.lua → 功能「没实现」（hslot 4.8.1+）
**现象**：代码里功能完整（`SetupMooneyeAutoCollect` + 各月眼 `inspectable.GetDescription` 劫持都在），但游戏里右键月眼无采集/炫彩，看起来像没实现。
**根因**：`mooneye_auto_collect` 在 `modinfo.lua` 默认 `false`；旧世界的 `modoverrides.lua` 的 `hslot.configuration_options` 里没有这个 key（4.8.1 之前建的世界），
DST 直接采用默认值 false → `SetupMooneyeAutoCollect` 第一行 `if not config.mooneye_auto_collect then return end` 提前返回，
`inst._hslot_toggle_collect` 从未赋值 → 右键检查时 `if inst._hslot_toggle_collect then` 永远跳过。
日志证据：`Overriding mod hslot's option mooneye_auto_collect with value false`。
**排查顺序**：先查 `modmain.lua` 顶部 `local config` 的 `GetModConfigData` + `modinfo.lua` 的 default + 该世界 `modoverrides.lua` 有没有这个 key；别先怀疑 GetDescription 劫持。
**修法**：游戏内模组设置把「月眼自动拾取」打开（DST 写回 modoverrides.lua），或在对应世界 Master/Caves 的 modoverrides.lua `hslot.configuration_options` 里加 `mooneye_auto_collect=true` 后重启。
**经验**：新增 Boolean 配置项后，旧存档不会自动写入新 key，会沿用 default；默认关闭的新功能必须明确告知用户去开，或 default 改 true（需升版本）。

## UI 多状态发光门禁写成 `a and b or c` → 关状态仍叠白光（hcane 6.2.1）
**现象**：把轮盘 none 项从「目标态字形」改成「当前态灯泡亮/暗」后，关灯时字是暗的但仍有 Additive 白光叠层，看起来还是亮的。
**根因**：`glow_on = img._is_none and self._multi_active or active` 中 `and` 先于 `or`；
none 项在没有选中宝石时 `active=true`，于是 `(false) or true = true`，绕过 `multi_active` 门禁。
**修法**：拆成互斥分支 `glow_on = img._is_none and self._multi_active or (not img._is_none and active)`。
**经验**：DST UI 里同一 widget 兼顾多种语义时，别用 `a and b or c` 混写状态门禁；显式写 `a and b or (not a and c)` 或用 if/else。

## itemtile 状态 UI 三连坑（hcane 6.2.2 / hslot 4.8.6）
1. **月眼不是可装备物**：`item.replica.equippable:IsEquipped()` 恒 false，拿它当 UI 门禁 → 灯泡/炫彩永远不显示；状态 UI 只读自身 netvar 即可。
2. **字形 Text 的亮/暗不可靠**：`Text:SetColour` 做明暗区分视觉上不明显且受字体/混合影响；改用 Image 贴图（`opalpreciousgem.tex`）+ `SetTint` / Additive glow。
3. **刷新挂在别人的 dirty 上**：itemtile 状态只在 `GEM_ENABLED` 的 `hcaneCaneMultiDirty` 回调里刷新，六色宝石关闭后开关切换不更新 → 灯泡一直留着。
   ⚠️ 别用轮询兜底：宝石关闭时 item netvar 根本没建，服务端 `caneon` Tag 也不复制到客户端，轮询读不到真值。
   正解是回退到**无条件同步的玩家级 classified netvar**（如 `_hcane_multi_active`）并监听其 dirty，带重试绑定。

## 批量交易需求误解：整摞兑换被做成包裹整包兑换（hslot 5.0.2）
- **需求原意**：手持 40 石头给眼骨 → 一次换出 40 燧石；「批量」指**同一物品整摞一次兑换**。
- **踩坑**：5.0.1 照搬勋章 mod 的打包纸 `unwrappable.itemdata` 整包兑换方案，把需求理解成「包裹一次兑换」，
  玩家手持散装整摞石头时仍是一个个换，功能等于没做。
- **修法**：删掉 bundle 分支；`SetAcceptStacks()` + hook `AcceptGift` 强制 `count=stacksize`，
  `onaccept` 按 count 循环发奖。仅靠 `SetAcceptStacks()` 不够——绕过 `ACTIONS.GIVE` 的给予路径
  （如 GIVETOPLAYER）仍传 count=1。
- **通病**：用户说「批量/整包/一次」时先确认是「堆叠整摞」还是「容器包裹」，两者实现完全不同。

## 击退事件不判 locomotor：mod 生物被拍飞即崩服（hcane 6.3.1）
- **现象**：服务端 master 日志 `commonstates.lua:3211 attempt to index field 'locomotor' (a nil value)`，
  栈里 `sg="spider", state="knockback"`。
- **根因**：官方 `onknockback` 只按 `sg:HasState("knockback")` 判断，而 knockback 状态 onenter
  直接 `inst.components.locomotor:StopMoving()`；mod 自定义生物（zxspider 等）复用 SGspider
  但 prefab 没 AddComponent("locomotor") → 我们 PushEvent("knockback") 把它送进状态就崩。
- **修法**：推送前判 `target.components.locomotor ~= nil`，没有就完全跳过（官方事件 + 物理 fallback 都跳）。
- **通病**：任何「对任意目标 PushEvent 官方状态事件」的逻辑，先确认目标 prefab 有该状态依赖的组件；
  SG 有状态 ≠ 实体有组件（mod 复用 SG 时经常漏组件）。

## 事件驱动 UI 重进失效：存档恢复不重推 equip（hcane 6.4.1）
- **现象**：重进后轮盘只剩贴图、点击无效；重新装备手杖才恢复；切斯特 UI 正常。
- **根因**：`_has_cane` 只在 Widget 构造时读一次 inventory replica（那时还没同步完 → 空），
  之后靠 equip 事件刷新；但存档恢复的装备**不触发服务端 `Equip()`**，事件不重放 → 永远 false，
  `hit_test` 首行直接 return nil 吞掉全部点击。
- **修法**：构造末尾直接挂 equip/unequip 监听（别放进有重试的绑定函数里，会丢事件）+ 有限次启动补查
  （0.2/0.5/1.0/2.0s，读到即停，非常驻轮询）。
- **通病**：事件驱动替代轮询时，必须补「初始状态」路径——事件只在状态**变化**时推，
  而重进/读档是「状态已存在但未变化」，没有事件。

## 冻结布局补洞从尾部取洞：放入物品跑到最后（hslot 5.2.1）
- **现象**：月眼空间取出物品留洞后，往某个空位放东西，服务端存对了槽位，界面却显示到最后一个洞。
- **根因**：_display_guids 身份序列冻结布局，新物品补洞用 `table.remove(holes)` 从洞列表尾部取，
  多个洞时就补到了最后那个洞。
- **修法**：优先补到物品真实 slot 对应的显示位（`_display_guids[slot]==nil` 时），
  被占才取最前的洞 `table.remove(holes,1)`。
- **通病**：冻结布局/虚拟序列类 UI，新元素插入位置要和"用户操作对应的真实位置"一致，
  别图省事从列表一端弹——视觉位置和玩家预期会错位。

## 事件风暴全量刷新卡顿：世界单例容器多面板同开（hslot 5.2.1）
- **现象**：几个月眼空间一起打开，明显卡顿，不如官方红绿眼格子流畅。
- **根因**：容器世界单例，itemget/轮询反复触发，每次都全量 SetItemsData(160格) 重建格子。
- **修法**：数据指纹（每槽 GUID+堆叠）门禁，指纹没变跳过全量；手动操作（筛选/整理/首次）force 绕过。
- **通病**：事件驱动的 UI 刷新要做去重门禁，尤其世界单例/多消费者场景；
  注意区分"数据没变但布局要重排"的 force 场景，别一律挡掉。

## 大容器刷新优化别加对账轮询：合并堆叠不需要刷 UI（hslot 5.2.2）
- 做数据层镜像时容易过度保守，加一个低频轮询读真实容器和镜像对账，防「漏事件」。
- **其实不需要**：合并堆叠虽不推 itemget，但物品引用没变、只是 stacksize 变；
  官方 ItemTile 自带 stacksizechange 监听刷数字，镜像存引用的话 StackOf 现读也自动对。
  会改变格子归属的操作全推 itemget/itemlose，事件驱动是完备的。
- **通病**：优化刷新时先分清「数据变化」和「显示变化」——有些变化（堆叠数）由官方控件自己负责显示，
  我们不要重复刷。加轮询反而把 netvar 读取又引回来了。

## 大容器滚动不等于换皮：官方 slot 映射与坐标可解耦（hslot 5.3.1）
- 做 160 格空间时容易默认「官方格子放不下 → 必须换皮自绘 ScrollingGrid → 自己管刷新」。
- 其实官方 `ContainerWidget.inv[slot]` 是固定映射，增量刷新 `OnItemGet` 只操作 tile 不看坐标，
  把 slot 改挂到 scissor 容器平移即可实现滚动，官方交互全保留。
- **关键点**：`widget.slotpos` 的数量决定官方建几个 InvSlot（不是 numslots），要给满 160。
- **通病**：判断能否复用官方实现时，先分清「数据映射」（slot→inv，通常固定可复用）
  和「显示坐标」（可自由改）——两者解耦后很多「必须重写」其实只需改后者。

## require 加载的 widget 文件里不能用 `GLOBAL.` 前缀（hslot 5.3.2）
- 打开蓝眼原型崩溃：`hslot_official_scroll.lua:87: variable 'GLOBAL' is not declared`。
- **根因**：`GLOBAL` 只是 modmain 的 env 注入的别名；`scripts/widgets/*.lua` 经 `require()`
  加载后走标准环境，`_G` 里没有 `GLOBAL` 这个 key，strict 模式直接报错。
  游戏内建全局（`TheInput`/`CONTROL_SCROLLBACK`/`BUTTONFONT`）和 mod API
  （`SendModRPCToServer`/`MOD_RPC`）在这些文件里都能直接用，不要加 `GLOBAL.` 前缀。
- **修法**：`TheInput:AddControlHandler(CONTROL_SCROLLBACK, fn)`，去掉前缀即可。
- **通病**：从 modmain 拷代码到独立 widget 文件时，别把 `GLOBAL.` 习惯一起带过去。

## StartUpdating 没配 OnUpdate：FrontEnd 每帧 nil 崩溃（hslot 5.3.3）
- 打开蓝眼构造滚动面板后每帧崩：`scripts/frontend.lua:894: attempt to call method 'OnUpdate' (a nil value)`。
- **根因**：`Widget:StartUpdating()` 把 self 注册进 `TheFrontEnd.updating_widgets`，
  FrontEnd 每帧调 `k:OnUpdate(dt)`；面板只写了滚轮事件 handler、没定义 OnUpdate。
- **修法**：纯事件驱动（滚轮 handler 直接 SetPosition）的面板**删掉 `StartUpdating()`**；
  确实需要每帧才定义 `OnUpdate(dt)` 并在销毁时 `StopUpdating()`。
- **通病**：从「需要跟随物品格」的模板（hcane 轮盘）拷构造代码时，会把
  `StartUpdating()` 一起带来；先想清楚这个面板到底需不需要每帧回调。

## 官方 InvSlot 改挂 scissor 做滚动：实测三个观感坑（hslot 5.3.4 回退）
- 把 `ContainerWidget.inv[slot]` 改挂到带 `SetScissor` 的容器再平移，理论上复用官方增量刷新，
  实机不可用：① scissor 没裁剪，160 格全露；② 滚动是整块平移，看起来 UI 跟着动且无滚动条；
  ③ InvSlot 改挂后 hover 放大不回缩。
- **结论**：大容器滚动直接用 `TEMPLATES.ScrollingGrid`（内部 TrueScrollList，自带滚动条、
  scissor 和 6 行裁剪），别自己拿官方格子拼滚动。
- **通病**：官方组件的「数据映射」可复用，但「显示层」（焦点/裁剪/滚动条）是配套的，
  拆开改挂会丢掉一整套交互。


### 计时坑：`GetTime()` 同帧不走，测性能全是 0.00ms（5.5.7 实测）
- **现象**：`[hslot][perf] native-open oldOpen=0.00ms` / `native-refresh 0.00ms`，
  明明客机明显卡顿，日志却显示零耗时。
- **根因**：`GetTime()` = `TheSim:GetTick()*ticktime`，一帧内 tick 不变 → 差值恒 0。
- **正确写法**：`GetTimeRealSeconds()*1000`（= `TheSim:GetRealTime()/1000`）才是毫秒。
- **教训**：任何"测 UI 构建/RPC 往返耗时"的埋点都要用真实时钟，别用模拟 tick。

## 官方原生 160 格 vs 自绘滚动：客机卡顿的归属（hslot 5.5.7~5.6.4 完整结论）
- **背景**：怀疑 HslotVaultList 虚拟滚动（TEMPLATES.ScrollingGrid）在客机打开慢，
  于是把蓝眼临时切回官方 ContainerWidget 原生 160 格做对照（5.5.7~5.6.3）。
- **实测结论**：官方原生在客机【一样卡】→ 卡顿不在我们的 UI 层，而在
  **网络传输**：160 槽 netvar 同步到客机需要时间，与显示方式无关。
- **中间踩的坑（原生路线一路翻车，不要重走）**：
  1. 官方 160 格外框 widget：多次崩客户端，弃用。
  2. OfficialScroll scissor/拖动原型：scissor 没裁剪、hover 放大不回缩、滚动整块平移，弃用。
  3. 纯色 bgimage 底板（830×1280 拉大）：官方 bganim 贴图被拉变形。
  4. 圆角玻璃层 `roundbox_white.tex` 叠在 bgimage 上：**抢走通用拖动 mod 的鼠标命中**
     （它只认 bganim/bgimage 的 OnMouseButton），右键拖动直接失效。
  5. 通用拖动 mod（ModDragZoomUI 2885137047）代理了 `ui.SetPosition`，
     不用 `allowpostion=true` 会吞掉我们自己的 SetPosition。
- **最终决策（5.6.4）**：回归 HslotVaultList，四色统一一套滚动 UI。
  判断套路：客机打开卡先做「原生 vs 自绘」对照；原生也卡 → 查网络/netvar，别再优化 UI。

## 计数挂目标 = 高伤害下永远触发不了（hcane 6.7.2 实测排查）
- **现象**：一柱擎天配了独立开关、代码也在，线上打怪六下却什么都没有；日志无报错。
- **根因**：`target.hcane_pillar_hit` 是目标实体上的普通字段。伤害倍率高时目标 2~3 下就死，
  实体销毁 → 计数清零；换目标又从头数。本地低伤害/木桩看着正常，线上高伤害就失效。
- **通病**：凡是「命中 N 次触发」的效果，计数要挂**持久的施法者/武器**，
  不要挂会被打死的受击目标（神话书说原版伤害低所以挂目标没事）。
- **二次坑**：再叠 `all_active` 总开关门禁时，玩家没注意总开关默认关 → 同样表现「功能没开」。
  独立配置项本身就是门禁，不要再多层嵌套。
- **排查顺序**：上传后先看服务端日志有无 `[hcane][pillar] server config ...`
  和 `hit=n/6` / `TRIGGER`：没有配置行=没加载新版；只有配置行没 hit=没命中/onattack 被别的 mod 覆盖；
  有 TRIGGER 没特效=粒子 prefab 或客户端资源问题。

## 召唤物堆叠 + 飞行目标困不住的根因（hcane 6.7.3）
- **现象**：绿杖连续打同一目标，脚下层层叠 ivy_snare；空中目标完全不进 startle。
- **根因 1**：每次 onhit 都无脑 SpawnPrefab，没有目标级去重。
- **根因 2**：`snared` 事件只有 3 个 SG 处理且是 startle；不是通用硬控，飞行 SG 无此 handler。
- **修法**：目标字段去重 + `freezable:AddColdness(ResolveResistance()+1, 6)` 走官方 frozen（飞行 SG 也吃），
  locomotor 速度 0 + 周期性 SetVel(0,0,0) 兜底无 freezable 的 mod 生物；视觉用 shadow_trap_debuff_fx。
- **通用经验**：DST 没有 universal root 组件；「困住所有目标」最接近官方且跨 SG 的方案就是 frozen 状态。

## 展开态当命中门禁 = UI 彻底点不动（hcane 6.7.4）
- **现象**：手杖轮盘贴图/状态都在，但鼠标移上去不展开、无 tooltip、点击无反应，日志零报错。
- **根因**：为修「事件丢失假死」把 hit_test 门禁换成 `wheel:IsVisible()`，
  然而 wheel 只有 hover 命中后才 Show → 自己等自己，典型的循环依赖。
- **通病**：任何「hover 才展开」的 UI，其命中判定必须有一个不依赖展开态的锚点区（中心/热区），
  否则展开永远无法被触发。
- **修法**：门禁改为整体可用态；事件丢失用鼠标移动时的节流按需校验补，别用常驻轮询，也别用展开态。

## 用 freezable 做通用定身 = 绿眼攻击冒冰（hcane 6.7.5 更正）
- **现象**：绿宝石攻击目标被冰住，和"暗影囚牢"预期不符。
- **根因**：为控制飞行目标借了官方 frozen 状态，它自带蓝色 tint + swap_frozen 冰雕。
- **通病**：`frozen` 是"冰系视觉"，不能当通用 root 用；任何非冰主题的控制都应避免。
- **修法**：locomotor 速度倍率 0 + 每帧清物理速度，跨飞行 SG 且零冰系视觉。

## 官方小虚影换色 = 只染 body 不够（hcane 6.7.7）
- **现象**：想给 alterguardianhat_projectile 叠成黄色，postinit 里 `AnimState:SetMultColour` 后 head 仍是月白。
- **根因**：`transparentonsanity` 组件每帧用 `onalphachangedfn` 调 `blobhead.AnimState:OverrideMultColour(1,1,1,alpha)`，
  把头部颜色刷回白色；且 AnimState 颜色不走网络复制，服务端改客户端无效。
- **修法**：postinit 两端本地执行 + hook `onalphachangedfn` 一并 tint（保留传入 alpha）。
- **召唤**：官方启蒙帽虚影 AI 完整（飞向目标+combat 攻击），直接 SpawnPrefab 复用，别自己写飞行/攻击。

## 召唤物共享越战越强的两个坑（hcane 6.7.8）
- **重复累加**：武器 onattack 已 Tick 一次，召唤物若也 Tick 会让加成涨速翻倍。
  正确做法：武器 Tick、召唤物只读 Bonus。
- **local 定义顺序**：共享函数写在文件中间、调用它的函数写在上面 → 运行期 nil 崩溃。
  模块级工具函数一律前置到第一个调用者之前。
- **官方固定伤害的 prefab**（落雷等）：改不了 TUNING 就别硬改 prefab，
  在落点附近补一次 GetAttacked 更稳（带 stimuli 防递归）。

## 只放大落柱却改了手杖常驻粒子（hcane 6.7.9）
- **现象**：为让一柱擎天落柱星光更粗，直接把 `cane_hh_fx` / `cane_shadow_fx` 参数 ×1.5，
  结果手杖平时常驻/攻击粒子也一起变粗变密。
- **根因**：落柱只是 SpawnPrefab 复用常驻粒子 prefab，二者同一实例源，改 prefab = 改所有用途；
  且 VFX 粒子世界坐标发射，`Transform:SetScale` 救不了按实例放大。
- **修法**：常驻粒子恢复 6.7.7 参数；新建 `cane_pillar_hh_fx` / `cane_pillar_shadow_fx`
  放大副本（envelope 名必须独立），落柱 SpawnPrefab 改指副本，PrefabFiles 注册。
- **通病**：一个 prefab 被多处复用时，「只改一个场景」必须先拆 prefab，不能直接改参数。

## 刀光错开后标签清理太早 = 重复命中（hcane 6.7.10）
- 原来 6 道刀光同一帧结算，`hcane_pillar_struck` 用 0.1s 清理就够。
- 改成逐道错开 0.075s（共 0.375s）后，0.1s 清标签会让后面的刀光再次命中同一目标。
- **修法**：清理延迟改为 `刀数 * 错开间隔 + 0.25`，搜索半径覆盖所有刀光延伸范围。
- **配套**：伤害与视觉用同一个 `DoTaskInTime` 延迟，别只错开动画、伤害仍瞬时结算。

## 配置项把召唤物增益一起关掉了（hcane 6.7.11）
- **现象**：关闭「越战越强」后四色召唤物完全没有加成，玩家以为叠加无效。
- **根因**：`HcaneRampageTick` / `HcaneRampageBonus` 都写了 `if not config.extra_damage then return 0 end`，
  且 Tick 只在 onattack 的 `if config.extra_damage then` 里调用 → 关配置时 extra_damage 永远是 0。
- **修法**：Tick/Bonus 不 gate；只把「手杖本体 SetDamage(+bonus)」放进配置分支，
  召唤物读 Bonus 恒有效；配置说明同步写清「只控制手杖本体」。

## 粒子渐隐别往 scale envelope 里塞（hcane 6.7.12）
- **需求**：彩色呼吸的绽放花瓣「往外飞的时候逐渐变淡」。
- **误区**：只改 scale envelope 让粒子变小——看起来是缩不是淡；VFX 粒子也没有 Widget:SetAlpha。
- **修法**：在 colour envelope 每个 keyframe 的 alpha 上乘 `fade = 1 - t`
  （t = keyframe 归一化时间），颜色循环保留、亮度随寿命线性降到 0；末尾仍显式补 `{1, alpha=0}`。
- **配套**：刀光由「逐道错开」改回「同帧齐出」后，`hcane_pillar_struck` 清理延迟要同步从
  `刀数*间隔+0.25` 简化为 0.25，否则白白多等；反之若又加错开必须重新累加延迟。

## 慢放动画的兜底回收没跟着延长（hcane 6.7.13）
- **现象**：把 `AnimState:SetDeltaTimeMultiplier(0.55 → 0.4)` 后刀光仍一闪而过。
- **根因**：服务端 `DoTaskInTime(2.5, inst.Remove)` 是按真实秒数走的，与动画播放速度无关；
  倍率降下来后动画时长变 1.375 倍，兜底回收可能早于动画尾帧。
- **修法**：慢放倍率一改，`DoTaskInTime` 兜底必须按 `原时长 / 倍率` 同步放大（2.5 → 4s）。
- **上色**：世界实体 AnimState 可用 SetMultColour 做彩色呼吸；但 UI 的 Image 控件不行（需 SetTint），
  两处 API 同名、作用对象不同，别混用。
- **再次验证**：0.4 → 0.3 倍速时同样把兜底 4 → 5s；这个坑每次调慢放都会复现，改倍率先查兜底。

## 熄灭放在多阶段结算最后要查 IsValid（hcane 6.7.17）
- **需求**：落柱落地后「最后」熄灭范围内所有火焰。
- **坑**：前面的主循环已 `workable:Destroy` 掉营火/火坑等实体，FindEntities 最后一次快照里
  这些实体可能已失效，直接 `fire.components.burnable` 会踩 nil/失效对象。
- **修法**：熄灭循环内补 `fire:IsValid()` 门禁，再取 `components.burnable:Extinguish(true, 0)`。

## 去掉召唤物时漏删全局染色 hook（hcane 6.7.18）
- **现象**：黄宝石从官方虚影改成纯 FX 刀光后，玩家戴启蒙帽召唤的官方虚影仍被染成黄色。
- **根因**：曾经的 `AddPrefabPostInit("alterguardianhat_projectile")` 是**全局**的，
  改功能时只换了 SpawnPrefab 目标，忘了删 hook，污染了官方物品行为。
- **修法**：替换/删除召唤物时同步搜 `AddPrefabPostInit("<prefab>")` 并移除；
  纯 FX 刀光无 combat，伤害要在生成处直接 `GetAttacked`，别指望 FX 自己打人。

## 缩短动画时长忘了同步步长（hcane 6.7.21）
- **需求**：`PILLAR.FALL_TIME 0.55 → 0.16`（光柱下落 + 落地结算共用）。
- **坑**：原 `STEP=0.055` 是 10 步，缩到 0.16 后只剩 2 步会明显跳帧；
  但把 STEP 设得更小（如 0.02）也没用——DST `DoTaskInTime` 最小粒度是 1 tick（≈0.033s），
  任务会排队到 8 tick ≈ 0.267s，光柱还没落完伤害就已结算。
- **修法**：STEP 取 `FALL_TIME / 目标步数` 且≥1 tick（本次 0.032 ≈ 1 tick，5 步 ≈ 0.167s 对齐）。

## 给官方召唤物「补伤害」前先看它到底怎么伤害（hcane 6.7.23）
- **现象**：以为 `sharkboi_icespike` 自带伤害/冻结，直接接越战越强增益后 mob 血量没变化。
- **根因**：官方 `DoDamage` 只 `workable:Destroy` / `pickable:Pick` / 玩家 knockback / 抛物品，
  全函数**没有 GetAttacked**，所以不存在可供加成的"伤害值"。
- **修法**：自己补一次范围 `GetAttacked(attacker, base+bonus, ...)`，bonus 触发瞬间读一次固定；
  任务挂武器 inst，不要挂短命的冰刺实体。
- **配套**：调用方 `local function Foo` 定义在 `HcaneRampageBonus` 之前却引用它 → 运行期 nil；
  必须在调用方上方 `local HcaneRampageBonus` 前置声明 + 定义处改成赋值式。

## 想放宽官方避让清单别改局部表（hcane 6.7.23）
- `Map:CanTillSoilAtPoint` 用文件局部 `TILLSOIL_IGNORE_TAGS`，mod 无法 append；
  只能复刻 `IsFarmableSoilAtPoint + IsDeployPointClear(..., custom_ignore_tags)` 判定。
- glommer / friendlyfruitfly / chester 靠 `companion` tag 挡耕地，补进自定义忽略表即可；
  **别移除 `player`**，否则玩家自己会挡住脚下耕地。
- ⚠️ 别以为"跟随玩家的小动物都带 companion"：普通鸟只有 `bird` tag，漏掉就继续挡耕地；
  改避让清单前先去官方 prefab 搜 `AddTag` 确认，不要按常识猜。
- **别逐个 prefab 列避让**：`companion` 一个 tag 就覆盖全部跟随伙伴，列一串具体名字既冗余又漏新的；
  只有确实不带统一 tag 的（如普通鸟的 `bird`）才单独补。

## 击杀特效别照抄客户端逐帧轮询（hcane 6.7.26）
- 参考工坊 MOD 用客户端 `DoPeriodicTask(FRAMES)` 监视 death 动画 + 最近攻击表判击杀，
  那是因为它要做 PVP 客户端本地 FX；服务端 mod 有更直接的入口，别照搬。
- 正解：`weapon.onattack` 里 `target.components.health:IsDead()`（官方 combat.lua:680 已判死、
  1218 后才调 onattack），配合 0.25s 节流即可，不要动画名表 / KILLFX_RECENT_ATK / 5s 冷却。
- ⚠️ 击杀特效复用落柱粒子时只生成 FX：**不要**顺手调 `HcanePillarImpact`，
  否则目标已死还会再吃 160 伤害、周围 workable 被毁、火焰被灭，属于越界副作用。
- 生成多次 FX 时任务挂在**手杖 inst** 上，别挂 target——目标死亡/回收会连带取消任务。

## 忽略同类实体优先找共同 tag（hcane 6.7.27）
- stafflight / staffcoldlight / emberlight 都由官方 `stafflight.lua` 一个 `makestafflight` 生成，
  有共同的 `staffstar` tag；补这一个 tag 就全覆盖，别按 prefab 名一个个列。
- 判断"为什么挡耕地"：去官方 prefab 搜 `SetPhysicsRadiusOverride` / physics——有物理体积才会被
  `IsDeployPointClear` 判为占位；FX tag 版本就在官方忽略表里，不用管。

## 击杀 FX 别只挂 weapon.onattack（hcane 6.7.28）
- `weapon.onattack` 仅由 `combat:DoAttack` 触发；mod 自己调的 `GetAttacked`（刀光/冰刺/落雷补伤/
  落柱主伤害等）不走这条链。把击杀判定只写在 onattack → 这些伤害源击杀时特效必然不触发。
- 正解：每种直接伤害点都在 `GetAttacked` **前**留坐标+health 引用，伤害后判 `IsDead()` 就地触发。
- ⚠️ 别在伤害**后**才读 `target.Transform`：小怪死亡瞬间被移除，`IsValid()` 变 false，
  坐标读取失败 → 表现为「有时触发有时不触发」的玄学问题。
- onattack 路径拿不到前置坐标时用 `pcall(function() return target.Transform:GetWorldPosition() end)` 兜底。

## 下落特效别用固定步长算出错位的落地时刻（hcane 6.7.34）
- `steps=floor(FALL_TIME/0.032)`、`DoTaskInTime(0.032*k)` 实际总时长 = steps*0.032 ≠ FALL_TIME，
  最后一段会和 prefab 内部按 FALL_TIME 触发的「落地爆闪/涟漪」错开零点几秒，肉眼看到星星还没落地就炸了。
- 正解：固定步数 N、`step_time=FALL_TIME/N`，最后一步精确落在 FALL_TIME。

## 图标 SetTint 染色对暗色物品看不清 → 改轮廓发光层（hcane 6.8.1）
- `self.image:SetTint(cr*0.4+0.6, ...)` 混白提亮对本身很暗的图标仍不明显，
  用户实测「有些物品比较黑，闪烁看不出来」。
- 正解：不要改原图 tint，垫一层放大的同款图标 Additive 发光层（见 verified §90），
  发光层自己发亮 → 与底图明暗无关；原图盖中间、只露边缘一圈，像描边光。
- ⚠️ 发光层要 `SetClickable(false)`，否则挡住原图的鼠标事件（tooltip/右键）。

## 图标轮廓光晕别用放大图标（会变重影），要做格子边框灯（hcane 6.8.2）
- 「复制同款图标放大 + Additive 垫底」看着像贴着物品的重影，用户明确否掉。
- 用户要的是手机边缘跑马灯那种「围着格子边缘一圈」的灯 → 在格子四边排小灯段，
  颜色按周长相位错开 + 时间轮转；图标本身保持原色（别 SetTint 染色）。

## 跑马灯别用整块 UIAnim/贴图（只能纯色）；位置要在格子外侧（hcane 6.8.6）
- `wet_meter` UIAnim / `inv_slot.tex` 整块上色 = 整圈同色，没有流动感，用户实测「就是纯色，没有跑马灯」。
- 跑马灯必须分段（每边 ~30 段）+ 光头拖尾算法；且光带位置要落在格子边框**外面**（半径 > 格子半宽），
  垫在格子内/图标下会被误认为「格子里的光」而不是目标效果。

## 跑马灯「虚/分段/缺角」三因（hcane 6.8.7）
- 虚：用 Additive + 低 alpha 拖尾把远处段压到 0.12 → 像半透明光。要实色（像潮湿度）用 Normal + alpha≈0.9。
- 分段：相邻段亮度差太大（光头 1、暗段 0.12）→ 一格一格。改成整圈 alpha 恒定、只靠光头往白提亮。
- 缺角：横竖条平头在四角不接 → 四角补同色小方块；段长留 overlap 消段间缝。
- 别想用「一整张渐变贴图」偷懒：DST Image 无 UV 滚动/渐变，渐变只能靠加密分段。

## BLENDMODE 没有 Normal！用 AlphaBlended（hcane 6.8.8 启动崩溃）
- `GLOBAL.BLENDMODE.Normal` 是 **nil**（官方 constants.lua:1510 的 BLENDMODE 只有
  `Disabled/AlphaBlended/Additive/Premultiplied/InverseAlpha/AlphaAdditive/VFXTest`）。
- 写给 `Image:SetBlendMode(BLENDMODE.Normal)` 会在 itemtile 构造时崩：
  `calling 'SetBlendMode' on bad self (number expected, got nil)`，堆栈 postfn→RebuildLayout→启动崩。
- 正解：普通实色混合 = `BLENDMODE.AlphaBlended`（=1），这也是 Image 默认值（想实色可以直接不调用）。

## 全局抬高 containers.MAXITEMSLOTS 会放大所有容器的 netvar 池（hslot 160 格实测）
- hslot 必须把 `containers.MAXITEMSLOTS` 从 20 抬到 160 才能让 160 槽容器初始化；
  但官方 `prefabs/container_classified.lua:1057` 是按这个**全局上限**给每个 container_classified
  建 `net_entity`，`RegisterNetListeners`(:407-418) 也按同样数量注册 dirty 监听。
- 实测：hslot 容器 classified 池 160；普通 backpack（8 槽）的池也变成 160（正常应为 8）→ 20× 复制结构。
- 160 格填充与 `GetItems()` 服务端均约 0.000s → **卡顿不是 Lua 逻辑**，是网络同步/内存被全局放大。
- 只换 UI（原生网格/滚动面板）不会改善；根治需避免全局抬上限（专用容器独立 netvar 池/分片同步或压缩表示）。

## 无头专服两个启动坑（2026-12-08 实测）
- 从非游戏 `bin64` 工作目录启动 nullrenderer → `Could not load lua file scripts/main.lua`；
  必须先进入 `bin64` 再执行 exe。
- cluster.ini 写 `offline_mode=true` **不够**，仍报 `E_INVALID_TOKEN`；必须加 `-offline` 参数并配
  `lan_only_cluster=true` / `offline_cluster=true` / `shard_enabled=false`，server.ini 加 `[ACCOUNT] dedicated_lan_server=true`。
- `-persistent_storage_root` 下会自动追加 `DoNotStarveTogether/`，配置放错层级会静默不生效。
- 服务端 `components.container` 无 `GetItems()`，只有 `replica.container:GetItems()`；行为脚本里别调错。

## modmain 加载期 TheWorld 可能是 nil（hslot 5.8.1 启动崩溃）
- 在 modmain **顶层**写 `if GLOBAL.TheWorld.ismastersim then ... end` 会报
  `attempt to index field 'TheWorld' (a nil value)` → `Error loading mod!`；专服日志堆栈指向 modmain 主块。
- 官方 `mods.lua` 在 TheWorld 就绪前执行 modmain；端别判定必须放进**函数/回调运行时**，不能放加载期顶层。
- 正例：控制台命令无条件定义，函数内部先 `if GLOBAL.TheWorld == nil or not GLOBAL.TheWorld.ismastersim then return end`；
  `AddModRPCHandler` 的回调里再判 `TheWorld.ismastersim` 也可以。
- `lua_lint.py` 只查块/括号配平，查不出这类时序错误；改完必须跑一次专服加载看日志。

## 客户端 RPC handler 只注册在客户端 → 专服 GetClientModRPC 崩服（hslot 5.8.1）
- 把 `AddClientModRPCHandler(ns, name, fn)` 写在 `if not TheNet:IsDedicated()` 块里，专服上
  `CLIENT_MOD_RPC[ns]` 就不会建；服务端随后调 `GetClientModRPC(ns, name)` 会在
  `networkclientrpc.lua:1977` 报 `attempt to index field '?' (a nil value)`，直接崩服/掉线。
- 现象：客户端日志只看到自己发的 RPC 请求（`[--DIAG] request ...`），随后
  `Dedicated server process terminated prematurely`；**客户端 client_log 常无 LUA ERROR**，
  必须查 `master_server_log.txt` 才能看到堆栈。
- 正解：`AddClientModRPCHandler` **两端都注册**（加 `if AddClientModRPCHandler ~= nil` 判空），
  handler 内部用 `if TheNet:IsDedicated() then return end` 跳过客户端逻辑；`GetClientModRPC`
  再用 `pcall` 兜底，拿不到就只跳过本次推送，绝不崩服。
- 对应 `AddModRPCHandler` 同理：两端都注册，handler 内用 `TheWorld.ismastersim` 门禁。

## 落柱/AOE 顺手 Destroy workable 会误拆建筑与船平台（hcane 6.9.1）
- 神话书说/官方 groundpounder 的宽判据（`CanBeWorked` + 非 NET，无 ONEOF 白名单）只排除
  `player/FX/NOCLICK/DECOR/wall` 等，**不含 `structure` 与 `ignorewalkableplatforms`**，
  蜂箱/科学机器/木箱等建筑、船与海上平台照样被 `workable:Destroy` 拆掉——基地附近是灾难。
- 无头实测对照：同样半径内，`beebox`(structure)/`boat`(ignorewalkableplatforms) 在旧宽判据下
  old=true 会被拆；换熊皮 CANT/ONEOF 后 new=false 保住，`rock1`(MINE_workable) 两者都放行。
- 正解：AOE 拆 workable 单独一遍 `FindEntities`，抄官方熊大 `bearger.lua:231-232` 的
  `CANT={insect,INLIMBO,structure,wall,ignorewalkableplatforms,ancienttree}` +
  `ONEOF={CHOP_workable,DIG_workable,HAMMER_workable,MINE_workable}`；
  **不要**复用主伤害循环的 exclude 表当 CANT（它通常遗漏 structure/平台）。
- 用户口径若从「啥都拆」改成「像熊皮一样」，先确认这是行为变更（建筑/平台从此安全），
  同步改 modinfo 配置说明与版本，别只改代码。


## 展示克隆体只 brain:Stop() 会被唤醒重启并崩服（2026-12-13 无头实测）
- 现象：`SpawnPrefab("oceanfish_small_8")` 后 `e.brain:Stop()` + 拆 `knownlocations`，
  无头专服 READY 后立刻 `scripts/brains/oceanfishbrain.lua:188 attempt to index field
  'knownlocations' (nil)`，RESULT: FAIL；堆栈 `mainfunctions.lua:739 →
  entityscript.lua:1168 _EnableBrain_Internal → brain.lua:210`。
- 根因：`Brain:Stop()` 只标记停止；实体唤醒时官方 `_EnableBrain_Internal()` 会再起 brain。
- 正解：展示体直接 `inst:SetBrain(nil)`，从根上没有 brainfn/brain；须在拆组件前调用。
- 验证：改后同样断言 16/16 PASS。


## modmain 直接 MakePlacer 报 nil（2026-12-13 无头实测）
- `MakePlacer` 在 `prefabutil.lua:1`，modmain 阶段全局还没有它；`setmetatable(env,{__index=GLOBAL})`
  也救不了。无头日志：`attempt to call global 'MakePlacer' (a nil value)`，MOD ERROR 加载失败。
- 正解：调用前 `GLOBAL.require("prefabutil")`。
- 同一轮确认：`AddRecipe2` 可以直接给官方成品 prefab 加配方，绕开官方 TECH.LOST 工地版；
  测试用 `AllRecipes["hermithotspring"] ~= nil` 断言即可。


## 复用 fish_box UI 时 itemtestfn 签名写错崩服（2026-12-13 无头实测）
- 现象：把 `function(item) return item:IsValid() end` 直接当 itemtestfn，
  `GiveItem` 时报 `attempt to call method 'IsValid' (a nil value)`。
- 根因：官方签名是 `(container, item, slot)`，第一个参数是 container 组件。
- 正解：包一层 `function(container, item, slot) return CanStore(item) end`；
  且 WidgetSetup 后 itemtestfn 是 readonly，必须先浅拷贝官方 params 再传给
  `WidgetSetup("fish_box", data)`。


## 大展示池加物理会关容器 / 库存鱼版做实体展示（2026-12-13 无头实测）
- `MakeObstaclePhysics(inst, 5.5)` 把玩家挡在交互距离外，容器打开立刻关闭；
  展示池不需要玩家碰撞，直接不挂 Physics，改用配方 testfn 做占地排他检查。
- 活海鱼展示会有剪影 + brain 坑；改用库存 `oceanfish_*_inv` 本体播 `idle_loop`/
  `flop_loop` 即可获得彩色实体鱼和扑腾，不需要活体 prefab。
- 无头断言等待 0.6s 太早，展示实体 `IsValid()` 偶发 false；改 1.2s 稳定。


## 库存鱼实体展示会出影子剪影 / 地面池 placer 少传 onground（2026-12-13 无头实测）
- `oceanfish_*_inv` 直接生成展示会看到深色鱼形影子和落地铁扑腾，不是理想水中效果；
  正解是自建 `scale_o_matic` + `fish_idle` + `AddOverrideBuild(鱼build)` FX，并关 DynamicShadow。
- `MakePlacer` 第 5 参 onground 必须 true、第 9 参 fixedcameraoffset=90（勋章 pond_l_mud 同款），
  否则地面池放置动画不对、放置失败。


## AddOverrideBuild 记重器会带出底座 / modmain 加载时 TheWorld 为 nil（2026-12-13）
- 用 scale_o_matic+AddOverrideBuild(鱼build) 做自由实体会把记重器/玻璃鱼缸底座一起画出来；
  自由展示应回退活体鱼 prefab，只强制去剪影层。
- AddPrefabPostInitAny 里判客户端不能在 modmain 顶层读 `GLOBAL.TheWorld`（加载时 nil），
  要在回调运行时判：`if GLOBAL.TheWorld == nil or GLOBAL.TheWorld.ismastersim then return end`。


## 活鱼去剪影漏 SetTwoFaced 会直接不可见（2026-12-13）
- 只 `SetLayer(LAYER_WORLD)+SetSortOrder(0)` 不改朝向，六面鱼完全看不见；
  必须照官方 SetBreaching(true) 同时 `Transform:SetTwoFaced()`。
- 客户端持续压制也要带 TwoFaced，否则 breach 结束后又消失。


## 自定义 tag 客户端不同步导致展示逻辑失效（2026-12-13）
- SetPristine 后 AddTag 的 `hh_display` 在客户端代理上不存在，客户端压制被跳过，
  只有 SG 自己切层时鱼才短暂可见。用 SetPristine 前就加的 tag（如 prefab 里的 `hh_pond`）
  按距离识别实体。另：SpawnPrefab 后必须显式 SetPosition 到池子附近。


## 建筑用 SetPrefabNameOverride 改不了名（2026-12-13）
- `SetPrefabNameOverride("grotto_pool_big")` 只会显示官方名"玻璃绿洲"；
  自定义建筑改名要写 `STRINGS.NAMES.HH_POND` 并删掉 nameoverride。
- 放置判定别只查 structure/wall，照勋章 pond_l_mud 用 IsLandTile + 排除标签 + _dd_rad.placer 圆距排他。


## 自建建筑完全放不下 / 定期 dobreach 让鱼跑远（2026-12-13）
- 放置排他别把普通物体也算进去，只挡 structure 与同类建筑；加 always_allow_buffered_placer。
- `dobreach` 官方是 nibbling 偶发，自加 3~5 秒定时会让鱼跳出池塘，删掉即可。


## 展示鱼被 herdmember 带出池塘（2026-12-13）
- herdmember 会让 brain 用 herd_offset 当游动目标且把距离固定 2，鱼跑出池子后
  客户端近池层压制失效，又变回深色剪影。展示鱼删 herdmember + home/herd_offset 都设池心。
- 服务端也要 0.2s 持续 ForceSolid，别只靠客户端。


## placer 空地能放、实机放不下（2026-12-13）
- min_spacing=0 仍有默认 IsDeployPointClear，草/小石头会挡；用
  overridecandeployrecipeatpointfn 返回 true 跳过（前提是自己 testfn 已挡建筑）。
- brain 会把展示鱼带出池子并恢复剪影；必须加 0.5s 硬 leash 拉回池心边界。


## 自定义配方 testfn 客户端预览失效（2026-12-13）
- 服务端 testfn 全通过、DoBuild 正常，但客户端预览出现又消失；直接去掉 testfn，
  用 overridecandeployrecipeatpointfn 跳过默认判定最稳。


## SetStateGraph(nil) 会报错 + 展示鱼直接清 SG（2026-12-13）
- 清状态图用 `inst:ClearStateGraph()`，`SetStateGraph(nil)` 会 LoadStateGraph(nil) 崩。
- 官方 SG/brain 反复切回剪影层，客户端压不住；展示实体直接清 SG/brain，层固定实体。
- 建造配方别自作聪明加判定字段，最简配置反而能放。


## 展示鱼官方 Wander 接入坑（2026-12-13）
- brain/wander 模块返回 true，类在全局；SetBrain 要传函数不是实例；
  海鱼 aquatic locomotor 在陆地不会 FindWalkableOffset，要改 pathcaps={}。
- 服务端清 SG 不够，客户端本地 SG 也要清，否则剪影切不回来。

## 库存鱼做展示体必须清 on_landed，否则自我替换成活体鱼/重启扑腾（2026-12-19）
- 用 `oceanfish_*_inv` 库存版当展示鱼（彩色实心、无剪影），但 inv_common 挂了 `on_landed→OnInventoryLanded`（oceanfish.lua:54-72,568）。展示体带 inventoryitem 物理落地时：可通行→重启 flop_task（落地扑腾）；不可通行→生成活体鱼并 Remove，活体鱼带 LAYER_WIP_BELOW_OCEAN 剪影层 → 又变剪影。
- 正解：spawn 后 `e:RemoveAllEventCallbacks()` + 取消 `e.flop_task` + `canbepickedup=false`；展示体靠脚本 task + GUID 表管理，无需官方事件回调。
- 无头 nullrenderer 不渲染，剪影/layer 视觉问题无头测不出——只能验证实体层状态等合约，最终仍需实机截图确认。

## 圈养官方生物：StopTracking 会恢复 persists、SG 状态会改 canbepickedup、海鱼 pathcaps 需改陆地（2026-12-19）
- birdspawner/butterflyspawner 的 StopTrackingFn 会把 StartTracking 时记录的 `persists==true` 恢复回去 → 展示体 `persists=false` 必须放在 StopTracking 之后最后设置。
- 官方 SGwobsterland 落地 stunned onenter 会设 `inventoryitem.canbepickedup=true`；FX 标签（playercontroller TARGET/PICKUP_TARGET_EXCLUDE_TAGS）才是防拾取主保证，周期任务补锁字段兜底。
- SGbird glide 状态 onexit 会 RemoveTag("NOCLICK")/("NOBLOCK")，展示体需周期补回；鸟群 SGbird 自播 flyaway 可包 `e.sg.GoToState` 重定向为 hop 防飞走。
- 官方海鱼 locomotor.pathcaps={allowocean=true,ignoreLand=true} 使 Wander 走 FindSwimmableOffset（陆地找不到点）→ 陆地鱼塘展示必须 `locomotor.pathcaps=nil` 才能用官方 Wander 游起来。
- 无头测试把鱼塘放在原点时若原点为海/虚空，带 drownable 的官方生物（carrat 等）会被移除，表现为 display invalid；测试须先找陆地再放物品。

## 自制 build/anim 资源与鱼帧偏移（2026-12-19）
- `scale_o_matic` 的 fish_idle 动画坐标里鱼在原点上方 ~3.3 单位（矩阵 ty≈-333，动画单位=1/100 世界，负 y=画面上方）；直接拿来当池塘展示会飘在池塘外。要么按组减均值平移居中建新 bank，要么不用它。
- 官方 medium 鱼 idle_loop/walk_loop 引用 build 的蓝色剪影帧（同符号不同 framenum 帧），OverrideSymbol 无效；改 build 把蓝色帧顶点替换为同符号彩色帧（bbox 最近）并改名 SetBuild 即可就地彩色、保持官方动画/位置。
- mod 生成的动画 build zip 内贴图条目名必须与 build.bin atlases 字段逐字一致（官方为 atlas-0.tex），否则启动即日志刷 `Material file failed to load: <zip>:<build>'s <atlas>`。
- Klei strhash（改 bank 名用）：h=0; for c: c=tolower(c); h=int32(c + (h<<6) + (h<<16) - h)（溢出截断 32 位）。build.bin/anim.bin 可解析后原样序列化（roundtrip 字节一致）安全改字段。

## 官方 medium 鱼水下剪影帧与彩色帧不可互换（2026-12-19）
- `oceanfish_medium_N` build 的 `shoal_*` 符号中，水下 idle/walk/run 引用的 BLUE 帧与离水彩色帧是两套不同姿态（部件朝向/比例不同，不是一一对应），按 bbox/IoU 替换会拼出错位的鱼（花锦鲤等 medium_6/7 最明显）。medium_6/7/8 build 甚至缺 head 23/24 帧（官方静帧实际只用 head8）。
- 想要中鱼彩色展示时，用官方计重器 `scale_o_matic` 的 `fish_idle`（它引用同一 build 的彩色帧并正确组装：shoal_head 17/3/18、body 18/7、fin 6/11/8），配居中 bank `hh_fish_swim` + `AddOverrideBuild(真实 build)`；本体 hide 掉原符号即可单鱼显示。
- 用 ktex 采样校验帧颜色时，uv 的 v 映射到贴图行直接用 `y=int(v*h)`（不要 1-v 翻转），否则会把帧采到镜像区域误判彩色/剪影。

## 别 RemoveComponent("playerprox") 来让官方 prefab 常亮（2026-12-19）
- 官方 fireflies.lua 的 `updatelight` 在 `DoTaskInTime`/playerprox 回调里会访问 `inst.components.playerprox:IsPlayerClose()`；移除 playerprox 后夜晚必崩 `fireflies.lua:126: attempt to index field 'playerprox' (a nil value)`。
- 正解：保留 playerprox 组件，置空 `onnear/onfar` 并 `Stop()` 其任务，仅让 `IsPlayerClose()` 可调用；再用周期守卫压回常亮状态（取消 `_fadetask/_disableworktask`、Light on/intensity、swarm_loop、workable false、NOCLICK）。

## 世界实体 AnimState 的半透明/水下滤镜（2026-12-19）
- `AnimState:SetMultColour(r,g,b,a)` 对世界实体有效（a<1 真实半透明）；`AnimState:GetMultColour()` 返回 r,g,b,a 四值。
- 给鱼加水下感：淡蓝乘色 + alpha~0.8 直接乘到同一张贴图上，比另起一层同形状实体简单且无重影/不同步。

## 放大世界建筑/鱼塘：Transform:SetScale + 摆放参数同步（2026-12-19）
- 建筑 prefab 在 fn 顶部（AddTransform 后、SetPristine 前）`inst.Transform:SetScale(s,s,s)` 即可双端放大渲染；Light radius、_dd_rad、SetDeploySmartRadius、摆放预览 prefab（AddPrefabPostInit 同 scale）、摆放净空检测半径、生物活动/生成范围都要同倍率提升，否则出现鱼游出池外/预览与实际不符/只能贴在空地上。

## 生物触边不要直接 Teleport（2026-12-20）
- 池塘限界把 `Physics:Teleport`/硬转向改为 `locomotor:GoToPoint(Vector3(target), nil, false)`（目标=自身扇区锚点，夹在池内 ≤0.72R），官方 SG 会自动播 walk/run 动画与脚步声走回；加 1.4s 冷却防每 tick 重设路径。
- 配黄金角扇区锚点（`_hh_home` 绕池分散、局部 maxdist 0.36R）可从根上避免聚在池心与频繁触边；展示体槽位用 pond 自增计数（mod 槽位不随删除重置）。
- 测试数字断言浮点倍率（2.6*1.5）注意 `3.9000000000000004 ~= 3.9`，用 `math.abs(x-y)<1e-6`。

## 鱼塘范围/透明度调参记录（2026-12-20）
- 1.5x 池塘水内缘实际比 2.6*1.5 估算大；活动范围取 3.5*POND_SCALE（鱼 5.25）/3.9*POND_SCALE（飞 5.85）才铺满水面。
- 锚点外移（0.42~0.74R）+ 绝对局部巡游（0.32R/0.24R）可避免鱼群缩在池心；边界靠 GoToPoint 自然回游承接越界。
- `FISH_WATER_TINT` alpha 0.64 太透，0.76 兼顾水下蒙版与鱼身颜色；蓝调乘色 {0.52,0.76,1.0}。
