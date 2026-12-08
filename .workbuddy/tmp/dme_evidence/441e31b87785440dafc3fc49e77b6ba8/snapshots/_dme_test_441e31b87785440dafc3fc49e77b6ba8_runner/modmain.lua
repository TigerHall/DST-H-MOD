local G = GLOBAL
local token = "441e31b87785440dafc3fc49e77b6ba8"
local function mark(kind, detail)
    G.print("[DME:" .. token .. ":" .. kind .. "] " .. G.tostring(detail or ""))
end
AddSimPostInit(function()
    if not G.TheWorld.ismastersim then return end
    G.TheWorld:DoTaskInTime(2, function()
        for _, key in G.ipairs({"_dme_test_441e31b87785440dafc3fc49e77b6ba8_0"}) do
            local mod = G.ModManager:GetMod(key)
            if mod == nil or mod.modinfo.failed or not G.KnownModIndex:IsModCompatibleWithMode(key) then
                mark("FAIL", "requested mod not loaded/compatible: " .. key)
                return
            end
            if mod.modinfo.client_only_mod then
                mark("FAIL", "client-only mod requires a real client; unsupported by this harness: " .. key)
                return
            end
            mark("LOADED:" .. key)
        end
        mark("READY")
        local failed = false
        local finished = false
        local test = {}
        function test.Fail(reason)
            failed = true
            mark("FAIL", reason)
        end
        function test.Done(detail)
            if not failed and not finished then
                finished = true
                mark("DONE", detail)
            end
        end
        function test.After(seconds, fn)
            return G.TheWorld:DoTaskInTime(seconds, function()
                local ok, err = G.xpcall(fn, G.tostring)
                if not ok then test.Fail(err) end
            end)
        end
        local fn = G.kleiloadlua(MODROOT .. "test_script.lua")
        if G.type(fn) ~= "function" then test.Fail(fn) return end
        local environment = G.setmetatable({GLOBAL=G, TEST=test}, {__index=G})
        G.setfenv(fn, environment)
        local ok, err = G.xpcall(fn, G.tostring)
        if not ok then test.Fail(err) end
    end)
end)
