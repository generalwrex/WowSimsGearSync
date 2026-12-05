-- Talent builds you keep (and share, when sharing is on): a name, a talent string, an optional
-- description. Per character, like gear sets.
--
-- WowSimsGearSyncDB.builds["First Surname-Realm"][name] = { talents, class, description, saved, rev, shareId, private }

local _, ns = ...
local L = ns.L

local Builds = {}
ns.Builds = Builds

function Builds.All()
    return ns.Table(ns.Table(ns.db, "builds"), ns.CharacterKey())
end

function Builds.Names()
    local names = {}
    for name in pairs(Builds.All()) do table.insert(names, name) end
    table.sort(names, function(a, b) return a:lower() < b:lower() end)
    return names
end

---Save a build (replacing one of the same name).
---@return string|nil name
function Builds.Save(name, talents, class, description, private)
    -- Letters, numbers, apostrophes and spaces only (they're shared with other players).
    name = ns.CleanName(name)
    if name == "" then
        ns.Print(L["Type a name for the build first."], true)
        return nil
    end
    if type(talents) ~= "string" or talents == "" then
        ns.Print(L["There are no talents to save."], true)
        return nil
    end
    local old = Builds.All()[name]
    description = description and strtrim(description) or ""
    Builds.All()[name] = {
        talents = talents, class = class or select(2, UnitClass("player")),
        description = description ~= "" and description:sub(1, 200) or nil,
        saved = time(), rev = time(), shareId = old and old.shareId,
    }
    if private == nil then private = old and old.private end
    Builds.All()[name].private = private and true or nil
    ns.Print((old and L["Replaced the build \"%s\"."] or L["Saved the build \"%s\"."]):format(name))
    if ns.Share then ns.Share.BuildChanged(name) end
    return name
end

function Builds.Delete(name)
    local build = Builds.All()[name]
    if not build then return end
    Builds.All()[name] = nil
    ns.Print(L["Deleted the build \"%s\"."]:format(name))
    if ns.Share then ns.Share.BuildRemoved(build) end
end

---Builds named before the name rule get clean names, once per character (see Sets.CleanOldNames).
function Builds.CleanOldNames()
    local all = Builds.All()
    local renames = {}
    for name in pairs(all) do
        if ns.CleanName(name) ~= name then renames[#renames + 1] = name end
    end
    table.sort(renames)
    for _, old in ipairs(renames) do
        local build = all[old]
        all[old] = nil
        local new = ns.FreeNameIn(all, old, L["Talent build"])
        all[new] = build
        build.rev = time()
        if ns.Share then ns.Share.BuildChanged(new) end
    end
    return #renames
end

-- Old names get cleaned once this character is in the world (the Equipment Manager is ready then).
ns.On("PLAYER_LOGIN", function()
    local sets = ns.Sets.CleanOldNames()
    local builds = Builds.CleanOldNames()
    if sets + builds > 0 then
        ns.Print(L["Renamed %d gear set(s) and %d build(s): names can only have letters, numbers, apostrophes and spaces now."]:format(sets, builds), true)
    end
end)

---A build name that isn't taken yet.
function Builds.FreeName(name)
    return ns.FreeNameIn(Builds.All(), name, L["Talent build"])
end

---Keep a build to yourself (true) or share it when sharing is on (false).
function Builds.SetPrivate(name, private)
    local build = Builds.All()[name]
    if not build then return end
    build.private = private and true or nil
    if ns.Share then ns.Share.BuildChanged(name) end
end
