-- Gear sets per character, and equipping them.
--
-- WowSimsGearDB.sets["First Surname-Realm"][setName] = {
--     saved = time(),
--     source = "worn"|"sim",                          -- what it was saved from
--     items = { [slotId] = { id, enchant, link } },   -- link only when the item was in the game
-- }

local _, ns = ...
local L = ns.L

local Sets = {}
ns.Sets = Sets

local EQUIP_STEP_DELAY = 0.3 -- seconds between items, so the server keeps up

---Sets of the logged in character.
function Sets.All()
    return ns.Table(ns.db.sets, ns.CharacterKey())
end

---Set names, sorted.
function Sets.Names()
    local names = {}
    for name in pairs(Sets.All()) do table.insert(names, name) end
    table.sort(names, function(a, b) return a:lower() < b:lower() end)
    return names
end

local function CleanName(name)
    name = name and strtrim(name) or ""
    if name == "" then
        ns.Print(L["Type a name for the set first."], true)
        return nil
    end
    return name
end

---Save what's worn now as a set, replacing one of the same name.
---@return string|nil name
function Sets.SaveWorn(name)
    name = CleanName(name)
    if not name then return nil end
    local items, count = {}, 0
    for _, slotId in ipairs(ns.SLOTS) do
        local link = GetInventoryItemLink("player", slotId)
        if link then
            items[slotId] = { id = ns.ItemId(link), enchant = ns.EnchantId(link), link = link }
            count = count + 1
        end
    end
    local replaced = Sets.All()[name] ~= nil
    Sets.All()[name] = { saved = time(), source = "worn", items = items }
    ns.Print((replaced and L["Replaced \"%s\" (%d items)."] or L["Saved \"%s\" (%d items)."]):format(name, count))
    return name
end

---Save items from elsewhere (the sim) as a set.
---@param items table<integer, table> slotId -> { id, enchant, link }
---@return string|nil name
function Sets.SaveItems(name, items, source)
    name = CleanName(name)
    if not name then return nil end
    local copy, count = {}, 0
    for slotId, item in pairs(items) do
        copy[slotId] = { id = item.id, enchant = item.enchant, link = item.link }
        count = count + 1
    end
    local replaced = Sets.All()[name] ~= nil
    Sets.All()[name] = { saved = time(), source = source or "sim", items = copy }
    ns.Print((replaced and L["Replaced \"%s\" (%d items)."] or L["Saved \"%s\" (%d items)."]):format(name, count))
    return name
end

function Sets.Delete(name)
    if Sets.All()[name] then
        Sets.All()[name] = nil
        ns.Print(L["Deleted \"%s\"."]:format(name))
    end
end

---Rename a set. Returns the new name, or nil if it can't.
function Sets.Rename(old, new)
    new = CleanName(new)
    local all = Sets.All()
    if not new or not all[old] or new == old then return nil end
    if all[new] then
        ns.Print(L["There's already a set called \"%s\"."]:format(new), true)
        return nil
    end
    all[new], all[old] = all[old], nil
    return new
end

---Where each item of a set is now.
function Sets.Rows(name)
    local set = Sets.All()[name]
    return set and ns.MatchItems(set.items) or {}
end

-- Equipping -------------------------------------------------------------------

local running -- the equip in progress, so a second click doesn't start another

---Equip the found rows one item at a time, out of combat only. Rows come from ns.MatchItems.
---@param rows table[]
---@param label string shown in the messages
function Sets.EquipRows(rows, label)
    if InCombatLockdown() then
        ns.Print(L["You can't change gear in combat."], true)
        return
    end
    if running then return end

    local queue, missing = {}, {}
    for _, row in ipairs(rows) do
        if row.where == "bags" or (row.where == "equipped" and GetInventoryItemLink("player", row.slotId) ~= row.link) then
            table.insert(queue, row)
        elseif row.where == "missing" then
            table.insert(missing, row.link or ("item:" .. row.id))
        end
    end
    if #queue == 0 then
        if #missing > 0 then
            ns.Print(L["Nothing to equip for \"%s\": the rest isn't in your bags."]:format(label), true)
        else
            ns.Print(L["You're already wearing \"%s\"."]:format(label))
        end
        return
    end

    running = true
    local used = {}
    local function Finish(message)
        running = false
        ns.Print(message, true)
        if ns.RefreshWindow then ns.RefreshWindow() end
    end
    local function Step(index)
        if index > #queue then
            if #missing > 0 then
                Finish(L["Equipped \"%s\". Not in your bags: %d item(s)."]:format(label, #missing))
            else
                Finish(L["Equipped \"%s\"."]:format(label))
            end
            return
        end
        if InCombatLockdown() then
            Finish(L["Stopped equipping: you entered combat."])
            return
        end
        local row = queue[index]
        ns.Safely("equip", function()
            local current = GetInventoryItemLink("player", row.slotId)
            if current and ns.ItemId(current) == row.id then return end
            ClearCursor()
            -- Find it again: earlier steps may have moved things around.
            local pick
            for _, bagItem in ipairs(ns.BagItems()) do
                if not used[bagItem.key] and ns.ItemId(bagItem.link) == row.id then
                    if bagItem.link == row.link then pick = bagItem break end
                    pick = pick or bagItem
                end
            end
            local paired = ns.PAIRED[row.slotId]
            local pairedLink = paired and GetInventoryItemLink("player", paired)
            if pick then
                used[pick.key] = true
                C_Container.PickupContainerItem(pick.bag, pick.slot)
                EquipCursorItem(row.slotId)
            elseif pairedLink and ns.ItemId(pairedLink) == row.id then
                PickupInventoryItem(paired)
                EquipCursorItem(row.slotId)
            else
                table.insert(missing, row.link or ("item:" .. row.id))
            end
            ClearCursor()
        end)
        C_Timer.After(EQUIP_STEP_DELAY, function() Step(index + 1) end)
    end
    Step(1)
end

function Sets.Equip(name)
    if Sets.All()[name] then Sets.EquipRows(Sets.Rows(name), name) end
end
