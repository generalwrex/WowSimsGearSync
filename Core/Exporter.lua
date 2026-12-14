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

---What a plan from wowsims.com says about the character, for the export (race, talents, professions).
---set (optional): its saved professions are used when the plan has none.
function ns.ExportInfoFromPlan(plan, set)
    local saved = type(set) == "table" and type(set.professions) == "table" and #set.professions > 0 and set.professions or nil
    if type(plan) ~= "table" then return saved and { professions = saved } or nil end
    local professions = plan.professions
    if not (type(professions) == "table" and #professions > 0) then professions = saved end
    return { race = plan.race, talents = plan.talents, professions = professions }
end

---Open the exporter with a set's gear on your character, or on the set owner's character when info
---says who (name, level, race, faction, talents, professions: only what's given replaces yours).
---@param items table<integer, table> slotId -> { id, enchant, gems, link }
---@param label string the set's name, for messages
---@param info table|nil
function ns.ExportItems(items, label, info)
    local exporter = ns.Exporter()
    if not exporter then
        ExportWorn()
        return
    end
    if type(exporter.ExportGear) == "function" then
        if info and info.professions then
            -- With none left, the export keeps the professions it has.
            local professions = ns.Plan.SimProfessions(info.professions)
            info.professions = #professions > 0 and professions or nil
        end
        if exporter:ExportGear(items, info) == false then
            ns.Print(L["The WowSims Exporter doesn't support your class yet."], true)
        end
        return
    end
    -- An older exporter: put the set on, then export what's worn.
    ns.Sets.EquipRows(ns.MatchItems(items), label, function()
        C_Timer.After(0.5, function() ns.Safely("export", ExportWorn) end)
    end)
end
