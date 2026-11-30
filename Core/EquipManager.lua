-- The game's Equipment Manager (C_EquipmentSet): each Gear Sync set gets a matching equipment set,
-- so Equip swaps everything in one go and the set can sit on an action bar (one press to change).
-- The game's sets save what you're wearing, so a set gets its equipment set the first time it's
-- equipped (or saved from what you wear), and is saved again whenever its gear changed.
-- Clients without the Equipment Manager keep Gear Sync's own piece-by-piece equip.
--
-- WowSimsGearSyncDB.emSets["First Surname-Realm"][set name] = { id, key }   key = the gear when saved

local _, ns = ...
local L = ns.L

local EM = {}
ns.EM = EM

local NAME_MAX = 16 -- the game's limit for equipment set names

function EM.Available()
    return C_EquipmentSet ~= nil and C_EquipmentSet.CreateEquipmentSet ~= nil and C_EquipmentSet.UseEquipmentSet ~= nil
end

function EM.On() return EM.Available() and ns.db.equipManager ~= false end

local function Links() return ns.Table(ns.Table(ns.db, "emSets"), ns.CharacterKey()) end

---The game's equipment set for a Gear Sync set, if it still exists.
function EM.IdFor(name)
    local link = Links()[name]
    if not link or not link.id then return nil end
    local ok, emName = pcall(C_EquipmentSet.GetEquipmentSetInfo, link.id)
    if not ok or not emName then
        Links()[name] = nil
        return nil
    end
    return link.id, link
end

---A name the game takes (16 letters at most, not used by another equipment set).
local function FreeName(name, mine)
    local base = strtrim(name):sub(1, NAME_MAX)
    local try, n = base, 1
    while true do
        local id = C_EquipmentSet.GetEquipmentSetID and C_EquipmentSet.GetEquipmentSetID(try)
        if not id or id == mine then return try end
        n = n + 1
        local suffix = " " .. n
        try = base:sub(1, NAME_MAX - #suffix) .. suffix
    end
end

local function IconFor(set)
    for _, slotId in ipairs({ INVSLOT_CHEST, INVSLOT_HEAD, INVSLOT_MAINHAND }) do
        local item = set.items and set.items[slotId]
        if item and item.id then return ns.ItemIcon(item.id) end
    end
    return 134400
end

local function Key(set) return ns.Dps.Key(set.items, set.plan and set.plan.talents) end

---Save what you're wearing now as the set's equipment set (made the first time).
function EM.SaveWorn(name)
    if not EM.On() or InCombatLockdown() then return nil end
    local set = ns.Sets.All()[name]
    if not set then return nil end
    local id = EM.IdFor(name)
    local icon = IconFor(set)
    local ok = pcall(function()
        if id then
            C_EquipmentSet.SaveEquipmentSet(id, icon)
        else
            local emName = FreeName(name)
            C_EquipmentSet.CreateEquipmentSet(emName, icon)
            id = C_EquipmentSet.GetEquipmentSetID(emName)
        end
    end)
    if ok and id then
        Links()[name] = { id = id, key = Key(set) }
        return id
    end
end

---Whether the set's equipment set is still the same gear as the set.
function EM.UpToDate(name)
    local id, link = EM.IdFor(name)
    local set = ns.Sets.All()[name]
    return id ~= nil and set ~= nil and link.key == Key(set)
end

---Equip a set through its equipment set (everything in one go). False when it can't.
function EM.Equip(name)
    if not EM.On() or not EM.UpToDate(name) then return false end
    local id = EM.IdFor(name)
    local ok, result = pcall(C_EquipmentSet.UseEquipmentSet, id)
    return ok and result ~= false
end

---Put the set's equipment set on the cursor, to drop on an action bar.
function EM.Pickup(name)
    local id = EM.IdFor(name)
    if not id or not C_EquipmentSet.PickupEquipmentSet then return false end
    ClearCursor()
    return (pcall(C_EquipmentSet.PickupEquipmentSet, id))
end

function EM.Rename(old, new)
    local id = EM.IdFor(old)
    local links = Links()
    if not id then return end
    links[new], links[old] = links[old], nil
    local set = ns.Sets.All()[new]
    pcall(C_EquipmentSet.ModifyEquipmentSet, id, FreeName(new, id), set and IconFor(set) or nil)
end

function EM.Delete(name)
    local id = EM.IdFor(name)
    if id then pcall(C_EquipmentSet.DeleteEquipmentSet, id) end
    Links()[name] = nil
end
