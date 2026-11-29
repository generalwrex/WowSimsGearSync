-- Working with the WowSims exporter when it's installed (never required).
-- "Sim it" puts a set on, then has the exporter export what you're wearing, ready to paste
-- into wowsims.com. The exporter is an AceAddon, so we find it through AceAddon's registry.

local _, ns = ...
local L = ns.L

---The exporter addon object, or nil when it isn't loaded.
function ns.Exporter()
    local ace = LibStub and LibStub("AceAddon-3.0", true)
    local exporter = ace and ace:GetAddon("WowSimsExporter", true)
    if exporter and type(exporter.CreateWindow) == "function" then return exporter end
end

local function Export()
    local exporter = ns.Exporter()
    if not exporter then
        ns.Print(L["Install the WowSims exporter to send gear to the sim from here."], true)
        return
    end
    exporter:CreateWindow(true, false)
end

---Equip rows (from ns.MatchItems), then export what's worn with the exporter.
function ns.SimRows(rows, label)
    if not ns.Exporter() then
        Export()
        return
    end
    ns.Sets.EquipRows(rows, label, function()
        -- Give the server a moment to finish the last swap before reading the gear.
        C_Timer.After(0.5, function() ns.Safely("export", Export) end)
    end)
end
