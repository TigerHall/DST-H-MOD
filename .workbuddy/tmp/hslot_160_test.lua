-- 隔离无头专服行为脚本：验证 hslot 160 格服务端容量与同步开销
-- 由 dst-mod-engineering 的 dst_modtest.py 注入 TEST 环境
local G = GLOBAL
local containers = G.require("containers")

TEST.After(1.0, function()
    local maxslots = containers.MAXITEMSLOTS
    print("[hslot][test] MAXITEMSLOTS=" .. tostring(maxslots))
    assert(maxslots >= 160, "MAXITEMSLOTS not raised to 160")

    local box = G.SpawnPrefab("hslot_container")
    assert(box ~= nil, "hslot_container spawn failed")
    local c = box.components.container
    assert(c ~= nil, "container component missing")
    print("[hslot][test] numslots=" .. tostring(c.numslots))
    assert(c.numslots == 160, "expected 160 slots, got " .. tostring(c.numslots))

    local replica = box.replica.container
    print("[hslot][test] replica_numslots=" ..
        tostring(replica ~= nil and replica:GetNumSlots() or "nil"))

    local cls = replica ~= nil and replica.classified or nil
    local pool = cls ~= nil and cls._items ~= nil and #cls._items or -1
    print("[hslot][test] classified_items_pool=" .. tostring(pool))

    local normal = G.SpawnPrefab("backpack")
    local nrep = normal ~= nil and normal.replica.container or nil
    local ncls = nrep ~= nil and nrep.classified or nil
    local npool = ncls ~= nil and ncls._items ~= nil and #ncls._items or -1
    print("[hslot][test] backpack_pool=" .. tostring(npool) ..
        " ratio=" .. tostring(npool > 0 and (pool / npool) or -1))

    local t0 = G.GetTime()
    local filled = 0
    for i = 1, 160 do
        local item = G.SpawnPrefab("log")
        if item ~= nil then
            if c:GiveItem(item, i) then
                filled = filled + 1
            else
                item:Remove()
            end
        end
    end
    print(string.format("[hslot][test] fill160 filled=%d elapsed=%.3fs", filled, G.GetTime() - t0))
    assert(filled == 160, "failed to fill 160 slots: " .. tostring(filled))

    local t1 = G.GetTime()
    local items = replica:GetItems()
    print(string.format("[hslot][test] GetItems count=%d elapsed=%.4fs",
        items ~= nil and #items or -1, G.GetTime() - t1))

    for i = 1, 160 do
        local it = c:GetItemInSlot(i)
        if it ~= nil then it:Remove() end
    end
    box:Remove()
    TEST.Done("hslot 160 slots server assertions completed")
end)
