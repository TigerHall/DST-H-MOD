# DST API Quick Reference

Based on official DST source code: 815 components, 1583 prefabs, 183 widgets,
63 screens. This file lists the most commonly used APIs for mod development.

---

## Core Scripts (root level)

| File | Purpose |
|------|---------|
| `tuning.lua` | All balance constants (damage, speed, hunger rates, etc.) |
| `actions.lua` | All player actions (CHOP, MINE, EAT, etc.) + map action helpers |
| `recipes.lua` | All crafting recipes and their ingredients |
| `constants.lua` | Game constants (slot counts, stack sizes, etc.) |
| `containers.lua` | Container layouts (inventory, backpack, chest, etc.) |
| `prefablist.lua` | Master list of all prefabs |
| `strings.lua` | All in-game text strings (names, descriptions, actions) |
| `events.lua` | Event name constants |
| `modutil.lua` | Mod API functions (AddPrefabPostInit, AddAction, etc.) |
| `modindex.lua` | Mod loading system |
| `netvars.lua` | Network variable system (net_bool, net_string, etc.) |
| `networking.lua` | Networking core |
| `entityscript.lua` | Entity system core (inst:ListenForEvent, inst:AddComponent, etc.) |
| `stategraph.lua` | State graph system (animation states) |
| `cooking.lua` | Cooking recipes and food values |
| `preparedfoods.lua` | Prepared food definitions |
| `prefabutil.lua` | Prefab utility functions (SpawnPrefab, etc.) |
| `techtree.lua` | Tech tree levels (Science Machine, Alchemy Engine, etc.) |
| `standardcomponents.lua` | Standard component setup patterns |

---

## Most-Used Components

### Item/Inventory

| Component | Key Methods | Notes |
|-----------|-------------|-------|
| `inventoryitem` | `GetOwner()`, `SetOwner()`, `SetImageName()`, `ChangeImageName()` | Item in inventory |
| `inventory` | `GetItems()`, `GetEquippedItem()`, `GiveItem()`, `Has()` | Player inventory |
| `equippable` | `walkspeedmult`, `SetOnEquip()`, `SetOnUnequip()`, `IsEquipped()` | Equippable items |
| `stackable` | `GetStackSize()`, `SetStackSize()`, `Stack()`, `CanBeStacked()` | Stackable items |
| `finiteuses` | `GetUses()`, `SetUses()`, `Use(n)`, `SetMaxUses()` | Durable items. **Use(n) has no pre-check!** |
| `perishable` | `GetPercent()`, `SetPercent()`, `StartPerishing()`, `StopPerishing()` | Food spoilage |
| `fuel` | `SetDepletedFn()`, `GetFuel()`, `GetMaxFuel()` | Fuel system |
| `insulator` | `SetInsulation()`, `SetSummerInsulation()` | Temperature protection |

### Combat

| Component | Key Methods | Notes |
|-----------|-------------|-------|
| `combat` | `SetAttackPeriod()`, `SetDamage()`, `SetRange()`, `DoAttack()` | Combat system |
| `health` | `GetPercent()`, `SetMaxHealth()`, `DoDelta()`, `SetInvincible()` | Health |
| `weapon` | `SetDamage()`, `SetRange()`, `SetOnAttack()` | Weapon |
| `armor` | `SetAbsorption()`, `SetCondition()` | Damage absorption |
| `planardamage` | `SetBaseDamage()` | Planar damage (post-Rifts) |

### Tools/Work

| Component | Key Methods | Notes |
|-----------|-------------|-------|
| `tool` | `EnableTool(action, efficiency)` | Multi-tool support |
| `workable` | `SetWorkLeft()`, `SetWorkAction()`, `Destroy()` | Resource nodes |
| `harvestable` | `SetProduce()`, `Harvest()` | Plants, creatures |
| `pickable` | `SetOnPickedFn()`, `MakeEmpty()`, `MakeFull()` | Pickable items |
| `deploayable` | `SetDeployMode()`, `SetDeploySpacing()` | Placeable items |
| `farmplantable` | `SetFertilizer()`, `SetGrowthRate()` | Farm plants |
| `cookable` | `SetOnCookedFn()` | Cookable items |

### World/Environment

| Component | Key Methods | Notes |
|-----------|-------------|-------|
| `light` | `Enable(bool)`, `SetRadius()`, `SetColour()` | Light source |
| `follower` | `SetLeader()`, `StopFollowing()` | Following entities |
| `knownlocations` | `RememberLocation()`, `GetLocation()` | Location memory |
| `areaaware` | `GetCurrentArea()`, `StartExistingPositionWatcher()` | Area detection |
| `maprevealable` | `SetIconPrefab()` | Map icon display |
| `globalmapicon` | (via `maprevealable`) | Map icon entity (proxy on client!) |

### Player/Character

| Component | Key Methods | Notes |
|-----------|-------------|-------|
| `hunger` | `GetPercent()`, `DoDelta()`, `SetMax()` | Hunger |
| `sanity` | `GetPercent()`, `DoDelta()`, `SetMax()` | Sanity |
| `temperature` | `GetCurrent()`, `SetTemperature()` | Body temperature |
| `moisture` | `GetMoisture()`, `SetMoisture()` | Wetness |
| `beaverness` | `SetPercent()`, `DoDelta()` | Weregoose (Woodie) |
| `age` | `GetAge()` | Age (respawn cost) |
| `builder` | `AddRecipe()`, `KnowsRecipe()` | Crafting |
| `worker` | `DoWork()` | Work action executor |

---

## Key Prefabs (by category)

### Items/Tools

`axe`, `pickaxe`, `shovel`, `hammer`, `cane`, `spear`, `hambat`, `boomerang`,
`torch`, `lantern`, `magnifying_glass`, `fishingrod`, `bugnet`, `trap`,
`fertilizer`, `seeds`, `wateringcan`, `waterproj`

### Equipment/Wearables

`armorwood`, `armormarble`, `armor_sanity`, `footballhat`, `beefalohat`,
`bushhat`, `tophat`, `raincoat`, `rainhat`, `eyebrellahat`,
`amulet` (life amulet), `deserthat`, `catcoonhat`, `strawhat`, `watermelonhat`

### Containers

`backpack`, `icepack`, `piggyback`, `treasurechest`, `cookpot`, `icebox`,
`preservingstation`, `saltbox`, `chester`, `hutch`, `packim`

### Plants/Farm

`berrybush`, `berrybush_juicy`, `sapling`, `grass`, `reeds`, `farm_plant`,
`farm_soil`, `farm_plant_crops`, `wormlightplant`, `moon_tree`

### Structures

`researchlab` (Science Machine), `researchlab2` (Alchemy Engine),
`cookpot`, `firepit`, `coldfirepit`, `slow_farmplot`, `fast_farmplot`,
`birdcage`, `pighouse`, `rabbithole`, `beefalo_herd`

### Creatures

`rabbit`, `mole`, `bird`, `crow`, `robin`, `pigman`, `pigking`, `spider`,
`hound`, `beefalo`, `koalefant`, `walrus`, `leif`, `deerclops`, `dragonfly`,
`bearger`, `moose`, `klaus`, `beequeen`, `antlion`, `toadstool`,
`shadow_knight`, `shadow_bishop`

### Special/Mechanics

`globalmapicon` (map icon entity — proxy on client!), `mooneye` (auto
globalmapicon), `moonrockcrater` (light source), `lightning`, `rain`,
`collapse_small`, `statue_transition`

---

## UI Widgets

### Most-Modified Widgets

| Widget | Path | Common Use |
|--------|------|------------|
| `itemtile` | `widgets/itemtile` | Inventory item icon + text overlay |
| `equipslot` | `widgets/equipslot` | Equipment slot icon |
| `inventorybar` | `widgets/inventorybar` | Inventory bar container |
| `containerwidget` | `widgets/containerwidget` | Container UI |
| `badge` | `widgets/badge` | Status badges (health, hunger, sanity) |
| `button` | `widgets/button` | Generic button |
| `image` | `widgets/image` | Image widget |
| `text` | `widgets/text` | Text widget |
| `statusdisplays` | `widgets/statusdisplays` | Player status UI |

### Widget Construction Hook

```lua
AddClassPostConstruct("widgets/itemtile", function(self, invitem)
  -- self = the ItemTile widget instance
  -- invitem = the entity (inventory item)
  -- self.image = the Image widget rendering the icon
  -- self:AddChild(widget) = add child widget
end)
```

---

## Screens

Common screens for UI modifications:

| Screen | Purpose |
|--------|---------|
| `mapscreen` | Full map view |
| `craftingmenu` | Crafting menu |
| `inventoryscreen` | Inventory (controller) |
| `playerhud` | Main HUD |
| `cookbookpopupscreen` | Cookbook |
| `chatinputscreen` | Chat input |

### Screen Hook

```lua
AddClassPostConstruct("screens/playerhud", function(self)
  -- self = the PlayerHUD instance
  -- self.controls = the controls widget
  -- self.overlay = the overlay root
end)
```

---

## Mod API Functions (modutil.lua)

These are available directly in modmain.lua (NO `GLOBAL.` prefix needed):

| Function | Purpose |
|----------|---------|
| `AddPrefabPostInit(prefab, fn)` | Run code after prefab creation |
| `AddComponentPostInit(component, fn)` | Run code after component init |
| `AddClassPostConstruct(class, fn)` | Hook widget construction |
| `AddPlayerPostInit(fn)` | Run code after player creation |
| `AddAction(action)` | Register custom action |
| `AddActionHandler(stategraph, action, handler)` | Add state graph handler |
| `AddRecipe(name, ingredients, ...) ` | Add crafting recipe |
| `AddRecipe2(name, config)` | Newer recipe API |
| `AddMinimapAtlas(path)` | Register minimap atlas |
| `AddStategraphPostInit(sg, fn)` | Hook state graph |
| `AddPrefabFiles(...)` | Register custom prefabs |
| `AddAsset(asset)` | Register asset |

**Game built-in globals** (need `GLOBAL.` prefix):

`Action`, `ACTIONS`, `ACTIONS_MAP_REMAP`, `TheSim`, `TheWorld`, `ThePlayer`,
`SpawnPrefab`, `Vector3`, `BufferedAction`, `LanguageTranslator`,
`GetTime`, `GetSeasonManager`, `GetClock`, `TUNING`, `STRINGS`, `FRAMES`,
`SECONDS`, `NUMBERFONT`, `TALKINGFONT`, `DEFAULTFONT`

---

## TUNING Common Values

```lua
TUNING.CANE_SPEED_MULT         -- 1.25 (vanilla cane speed)
TUNING.SPEAR_DAMAGE            -- 34
TUNING.HAMBAT_DAMAGE           -- 59.5
TUNING.ARMORWOOD_ABSORPTION    -- 0.6
TUNING.ABIGAIL_DAMAGE          -- varies by level
TUNING.STACK_SIZE_LARGEITEM    -- 40 (max stack for many items)
TUNING.STACK_SIZE_MEDITEM      -- 20
TUNING.STACK_SIZE_SMALLITEM    -- 10
TUNING.HEALING_MED             -- 20
TUNING.HEALING_LARGE           -- 40
TUNING.HUNGER_MED              -- 12.5
TUNING.SANITY_MED              -- 15
```

## Input / Key Constants

两套**互不相通**的常量，混用是 strict 模式报错的常见来源（详见 `pitfalls.md` #62）。

### CONTROL_* — Widget 事件

`Widget:OnControl(control, down)` / `TheInput:IsControlPressed(ctrl)`

| 常量 | 值 | 含义 |
|------|----|------|
| `CONTROL_PRIMARY` | 0 | 左键 |
| `CONTROL_SECONDARY` | 1 | 右键 |
| `CONTROL_INSPECT` | 3 | 检查 |
| `CONTROL_ACTION` | 4 | 动作 |
| `CONTROL_ACCEPT` | 29 | 确认 / 左键点击 |
| `CONTROL_CANCEL` | 30 | 取消 / ESC |
| `CONTROL_SCROLLBACK` | 31 | 滚动上（滚轮或肩键） |
| `CONTROL_SCROLLFWD` | 32 | 滚动下 |
| `CONTROL_FORCE_INSPECT` | 38 | Alt |
| `CONTROL_FORCE_TRADE` | 40 | Ctrl |
| `CONTROL_FORCE_STACK` | 41 | Shift |
| `CONTROL_CONTROLLER_ACTION` | 57 | 手柄 A |

⚠️ **没有 `CONTROL_MIDDLE`**，中键不在这个体系里。

### MOUSEBUTTON_* — 全局鼠标回调

`TheInput:AddMouseButtonHandler(fn(button, down))`

| 常量 | 值 |
|------|----|
| `MOUSEBUTTON_LEFT` | 1000 |
| `MOUSEBUTTON_RIGHT` | 1001 |
| `MOUSEBUTTON_MIDDLE` | 1002 |
| `MOUSEBUTTON_SCROLLUP` | 1003 |
| `MOUSEBUTTON_SCROLLDOWN` | 1004 |

```lua
-- 注册（全局，记得在 OnDestroy 里 Remove）
self._mousebtn = TheInput:AddMouseButtonHandler(function(button, down)
    if button ~= MOUSEBUTTON_RIGHT and button ~= MOUSEBUTTON_MIDDLE then
        return
    end
    if down then
        if button == MOUSEBUTTON_RIGHT then
            self:StartDrag()
        else
            self:ResetToDefaultPos()
        end
    else
        self:EndDrag()
    end
end)

-- 清理
self._mousebtn:Remove()
self._mousebtn = nil
```

### 其他输入

| API | 用途 |
|-----|------|
| `TheInput:AddKeyHandler(fn(key, down))` | 键盘（全局） |
| `TheInput:AddKeyDownHandler(key, fn)` | 单个按键按下 |
| `TheInput:AddMoveHandler(fn(x, y))` | 鼠标移动 |
| `TheInput:GetScreenPosition()` | 返回 **Vector3**，不是两个数字 |
| `TheInput:GetWorldEntityUnderMouse()` | 鼠标下的世界实体 |
| `TheInput:GetLocalizedControl(device, control)` | 控件名称的本地化文本 |
