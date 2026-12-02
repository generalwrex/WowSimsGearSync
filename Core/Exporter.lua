-- Working with the WowSims Exporter when it's installed (never required). Gear Sync never exports
-- anything itself: "Export" opens the exporter's own window with your character wearing the set
-- (nothing gets equipped), ready to paste into wowsims.com. An exporter without that ("ExportGear")
-- gets the old way: the set goes on, then the exporter exports what you wear.
-- The exporter is an AceAddon, so we find it through AceAddon's registry.

local _, ns = ...
local L = ns.L

---The exporter addon object, or nil when it isn't loaded.
function ns.Exporter()
    local ace = LibStub and LibStub("AceAddon-3.0", true)
    local exporter = ace and ace:GetAddon("WowSimsExporter", true)
    if exporter and type(exporter.CreateWindow) == "function" then return exporter end
end

local function ExportWorn()
    local exporter = ns.Exporter()
    if not exporter then
        ns.Print(L["Install the WowSims Exporter to send gear to the sim from here."], true)
        return
    end
    exporter:CreateWindow(true, false)
end

---Open the exporter with a set's gear on your character.
---@param items table<integer, table> slotId -> { id, enchant, gems, link }
---@param label string the set's name, for messages
function ns.ExportItems(items, label)
    local exporter = ns.Exporter()
    if not exporter then
        ExportWorn()
        return
    end
    if type(exporter.ExportGear) == "function" then
        if exporter:ExportGear(items) == false then
            ns.Print(L["The WowSims Exporter doesn't support your class yet."], true)
        end
        return
    end
    -- An older exporter: put the set on, then export what's worn.
    ns.Sets.EquipRows(ns.MatchItems(items), label, function()
        C_Timer.After(0.5, function() ns.Safely("export", ExportWorn) end)
    end)
end
