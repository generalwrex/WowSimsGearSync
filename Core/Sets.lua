-- Gear sets per character, and equipping them. Sets live only in the saved variables (this
-- computer); nothing is sent to other players.
--
-- WowSimsGearSyncDB.sets["First Surname-Realm"][setName] = {
--     saved = time(),
--     source = "worn"|"sim",                          -- what it was saved from
--     description = "Raid night, fire build",          -- optional, the player's own note
--     items = { [slotId] = { id, enchant, gems, link } }, -- link only when the item was in the game
--     plan = { class, talents, professions, consumables, buffs }, -- see Core/Plan.lua; worn sets keep yours
--     rev = time(), shareId = "a1b2c3", private = true|nil,        -- sharing (Core/Share.lua)
-- }

local DESCRIPTION_MAX = 200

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
    -- Letters, numbers, apostrophes and spaces only (they're shared with other players).
    name = ns.CleanName(name)
    if name == "" then
        ns.Print(L["Type a name for the set first."], true)
        return nil
    end
    return name
end

local function CleanDescription(text)
    text = text and strtrim(text) or ""
    if text == "" then return nil end
    return text:sub(1, DESCRIPTION_MAX)
end

-- The shopping list (if it's open) shows a set picker and its contents: redraw it.
local function ListsChanged()
    if ns.RefreshShopping then ns.RefreshShopping() end
end

---Save what's worn now as a set, replacing one of the same name.
---@return string|nil name
---Your professions now: { { name = "Tailoring", level = 126 }, ... } (primary and secondary).
function ns.MyProfessions()
    local list = {}
    if not (GetProfessions and GetProfessionInfo) then return list end
    local indexes = { GetProfessions() }
    for i = 1, 6 do
        local index = indexes[i]
        if index then
            local ok, name, _, level = pcall(GetProfessionInfo, index)
            if ok and type(name) == "string" and name ~= "" then
                list[#list + 1] = { name = name, level = tonumber(level) or 0 }
            end
        end
    end
    return list
end

function Sets.SaveWorn(name, description, private)
    name = CleanName(name)
    if not name then return nil end
    local items, count = {}, 0
    for _, slotId in ipairs(ns.SLOTS) do
        local link = GetInventoryItemLink("player", slotId)
        if link then
            local enchant, gems = ns.LinkParts(link)
            items[slotId] = { id = ns.ItemId(link), enchant = enchant, gems = #gems > 0 and gems or nil, link = link }
            count = count + 1
        end
    end
    local replaced = Sets.All()[name] ~= nil
    local old = Sets.All()[name]
    local look = ns.WornLook()
    Sets.All()[name] = { saved = time(), source = "worn", items = items, description = CleanDescription(description),
        plan = ns.Plan and ns.Plan.Mine() or nil, shareId = old and old.shareId, shirt = look.shirt, tabard = look.tabard,
        professions = ns.MyProfessions() }
    if private == nil then private = old and old.private end
    Sets.All()[name].private = private and true or nil
    ns.Print((replaced and L["Replaced \"%s\" (%d items)."] or L["Saved \"%s\" (%d items)."]):format(name, count))
    if ns.Share then ns.Share.SetChanged(name) end
    -- What you wear is the set: its Equipment Manager set can be saved right away.
    if ns.EM then ns.Safely("equipment set", ns.EM.SaveWorn, name) end
    ListsChanged()
    return name
end

---Save items from elsewhere (the sim) as a set.
---@param items table<integer, table> slotId -> { id, enchant, link }
---@return string|nil name
---@param plan table|nil the plan's extras (Core/Plan.lua)
function Sets.SaveItems(name, items, source, description, plan, private)
    name = CleanName(name)
    if not name then return nil end
    local copy, count = {}, 0
    for slotId, item in pairs(items) do
        local gems = item.gems and { unpack(item.gems) } or nil
        copy[slotId] = { id = item.id, enchant = item.enchant, gems = gems, link = item.link }
        count = count + 1
    end
    local replaced = Sets.All()[name] ~= nil
    local old = Sets.All()[name]
    Sets.All()[name] = { saved = time(), source = source or "sim", items = copy, description = CleanDescription(description),
        plan = plan, shareId = old and old.shareId }
    if private == nil then private = old and old.private end
    Sets.All()[name].private = private and true or nil
    ns.Print((replaced and L["Replaced \"%s\" (%d items)."] or L["Saved \"%s\" (%d items)."]):format(name, count))
    if ns.Share then ns.Share.SetChanged(name) end
    ListsChanged()
    return name
end

function Sets.Delete(name)
    local set = Sets.All()[name]
    if set then
        Sets.All()[name] = nil
        ns.Print(L["Deleted \"%s\"."]:format(name))
        if ns.Share then ns.Share.SetRemoved(set) end
        if ns.EM then ns.Safely("equipment set", ns.EM.Delete, name) end
        ListsChanged()
    end
end

---Set (or clear, with no value) the DPS the sim reported for a set. A number that's the same as
---before keeps where it came from (the sim's Batch stays Batch).
---@return boolean ok, string|nil why not
function Sets.SetDps(name, value, fight, source, duration)
    local set = Sets.All()[name]
    if not set then return false end
    local old = set.dps
    if old and tonumber(value) and math.floor(tonumber(value) + 0.5) == math.floor(old.value + 0.5)
        and strtrim(tostring(fight or "")) == (old.fight or "") then
        return true
    end
    if value == nil or strtrim(tostring(value)) == "" then
        if set.dps then
            set.dps = nil
            if ns.Share then ns.Share.SetChanged(name) end
        end
        return true
    end
    local dps, why = ns.Dps.Make(value, fight, source, set.items, set.plan and set.plan.talents, duration)
    if not dps then return false, why end
    set.dps = dps
    if ns.Share then ns.Share.SetChanged(name) end
    return true
end

---Keep a set to yourself (true) or share it when sharing is on (false).
function Sets.SetPrivate(name, private)
    local set = Sets.All()[name]
    if not set then return end
    set.private = private and true or nil
    if ns.Share then ns.Share.SetChanged(name) end
end

---Change a set's name and description. Returns the (new) name, or nil if it can't.
function Sets.Edit(old, new, description, private)
    new = CleanName(new)
    local all = Sets.All()
    if not new or not all[old] then return nil end
    if new ~= old and all[new] then
        ns.Print(L["There's already a set called \"%s\"."]:format(new), true)
        return nil
    end
    local set = all[old]
    set.description = CleanDescription(description)
    if private ~= nil then set.private = private and true or nil end
    if new ~= old then
        all[new], all[old] = set, nil
        if ns.EM then ns.Safely("equipment set", ns.EM.Rename, old, new) end
        if ns.db.shopSet == old then ns.db.shopSet = new end
    end
    ListsChanged()
    if ns.Share then ns.Share.SetChanged(new) end
    return new
end

---A clean name that isn't taken yet in `list`: "Name", else "Name 2", "Name 3"...
---@param list table name -> anything
---@param name string|nil
---@param fallback string used when nothing of the name is left after cleaning
function ns.FreeNameIn(list, name, fallback)
    name = ns.CleanName(name)
    if name == "" then name = ns.CleanName(fallback) end
    local free, n = name, 1
    while list[free] do
        n = n + 1
        local suffix = " " .. n
        -- Room for the number: shorten long names (a cut letter's leftover bytes get cleaned away).
        local base = name
        if #base + #suffix > ns.NAME_MAX then base = ns.CleanName(base:sub(1, ns.NAME_MAX - #suffix)) end
        free = base .. suffix
    end
    return free
end

---A name that isn't taken yet: "Name", else "Name 2", "Name 3"...
function Sets.FreeName(name)
    return ns.FreeNameIn(Sets.All(), name, L["Gear set"])
end

---Give names from before the name rule (anything but letters, numbers, apostrophes and spaces)
---clean ones, once per character. Two that clean to the same name: the second gets a number.
function Sets.CleanOldNames()
    local all = Sets.All()
    local renames = {}
    for name in pairs(all) do
        if ns.CleanName(name) ~= name then renames[#renames + 1] = name end
    end
    table.sort(renames)
    for _, old in ipairs(renames) do
        local set = all[old]
        all[old] = nil
        local new = ns.FreeNameIn(all, old, L["Gear set"])
        all[new] = set
        if ns.EM then ns.Quietly("equipment set", ns.EM.Rename, old, new) end
        if ns.db.shopSet == old then ns.db.shopSet = new end
        if ns.Share then ns.Share.SetChanged(new) end
    end
    if #renames > 0 then ListsChanged() end
    return #renames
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
---@param onDone function|nil runs once the set is on (also when it already was)
function Sets.EquipRows(rows, label, onDone)
    if InCombatLockdown() then
        ns.Print(L["You can't change gear in combat."], true)
        return
    end
    if running then return end

    local queue, missing, inBank = {}, {}, 0
    for _, row in ipairs(rows) do
        if row.where == "bank" then inBank = inBank + 1 end
        if row.where == "bags" or (row.where == "equipped" and GetInventoryItemLink("player", row.slotId) ~= row.link) then
            table.insert(queue, row)
        elseif row.where == "missing" then
            table.insert(missing, row.link or ("item:" .. row.id))
        end
    end
    if inBank > 0 then
        ns.Print(L["%d item(s) are in your bank. Take them out to equip them."]:format(inBank), true)
    end
    if #queue == 0 then
        if onDone then
            -- Nothing to swap: carry on with what's worn.
            ns.Safely("after equip", onDone)
        elseif inBank > 0 then
            return
        elseif #missing > 0 then
            ns.Print(L["Nothing to equip for \"%s\": the rest isn't in your bags."]:format(label), true)
        else
            ns.Print(L["You're already wearing \"%s\"."]:format(label))
        end
        return
    end

    running = true
    local used = {}
    local function Finish(message, completed)
        running = false
        ns.Print(message, true)
        if ns.RefreshWindow then ns.RefreshWindow() end
        if completed and onDone then ns.Safely("after equip", onDone) end
    end
    local function Step(index)
        if index > #queue then
            if #missing > 0 then
                Finish(L["Equipped \"%s\". Not in your bags: %d item(s)."]:format(label, #missing), true)
            else
                Finish(L["Equipped \"%s\"."]:format(label), true)
            end
            return
        end
        if InCombatLockdown() then
            Finish(L["Stopped equipping: you entered combat."])
            return
        end
        local row = queue[index]
        -- haveId: the upgraded piece you have in place of the set's (tier 0.5 for tier 0).
        local id = row.haveId or row.id
        ns.Safely("equip", function()
            local current = GetInventoryItemLink("player", row.slotId)
            if current and ns.ItemId(current) == id then return end
            ClearCursor()
            -- Find it again: earlier steps may have moved things around.
            local pick
            for _, bagItem in ipairs(ns.BagItems()) do
                if not used[bagItem.key] and ns.ItemId(bagItem.link) == id then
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
            elseif pairedLink and ns.ItemId(pairedLink) == id then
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

---Take worn items off into free bag slots, all at once, out of combat.
---@param slots integer[]|nil slot IDs; nil takes off everything you wear
---@param label string|nil the set's name, for the messages
function Sets.Unequip(slots, label)
    if InCombatLockdown() then
        ns.Print(L["You can't change gear in combat."], true)
        return
    end
    if running then return end
    local queue = {}
    for _, slotId in ipairs(slots or ns.SLOTS) do
        if GetInventoryItemLink("player", slotId) then table.insert(queue, slotId) end
    end
    if #queue == 0 then
        ns.Print(label and L["You're not wearing anything from \"%s\"."]:format(label) or L["You're not wearing anything to take off."], true)
        return
    end
    -- All in one go, like the game's own Equipment Manager: each piece to its own free bag slot.
    local free = {}
    for bag = 0, NUM_BAG_SLOTS or 4 do
        -- Only normal bags take gear (not a quiver, soul or profession bag).
        local count, family = 0, 0
        if C_Container.GetContainerNumFreeSlots then count, family = C_Container.GetContainerNumFreeSlots(bag) end
        if (family or 0) == 0 and (count or 0) > 0 then
            for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
                if not C_Container.GetContainerItemLink(bag, slot) then table.insert(free, { bag = bag, slot = slot }) end
            end
        end
    end
    local done = 0
    ns.Safely("unequip", function()
        for _, slotId in ipairs(queue) do
            local spot = free[done + 1]
            if not spot then break end
            local locked = IsInventoryItemLocked and IsInventoryItemLocked(slotId)
            if GetInventoryItemLink("player", slotId) and not locked then
                ClearCursor()
                PickupInventoryItem(slotId)
                C_Container.PickupContainerItem(spot.bag, spot.slot)
                ClearCursor()
                done = done + 1
            end
        end
    end)
    if done < #queue and #free < #queue then
        ns.Print(L["Your bags are full: took off %d of %d items."]:format(done, #queue), true)
    else
        ns.Print(label and L["Took off \"%s\" (%d items)."]:format(label, done) or L["Took off %d items."]:format(done), true)
    end
    if ns.RefreshWindow then C_Timer.After(0.3, ns.RefreshWindow) end
end

---Take off the pieces of a set you're wearing.
function Sets.UnequipSet(name)
    local set = Sets.All()[name]
    if not set then return end
    local slots = {}
    for _, row in ipairs(Sets.Rows(name)) do
        if row.where == "equipped" then
            -- Rings, trinkets and weapons can be worn in the other slot of the pair.
            local paired = ns.PAIRED[row.slotId]
            if GetInventoryItemLink("player", row.slotId) == row.link then
                table.insert(slots, row.slotId)
            elseif paired and GetInventoryItemLink("player", paired) == row.link then
                table.insert(slots, paired)
            end
        end
    end
    if #slots == 0 then
        ns.Print(L["You're not wearing anything from \"%s\"."]:format(name), true)
        return
    end
    Sets.Unequip(slots, name)
end

---Equip a set: through its Equipment Manager set when it has an up-to-date one (everything at once),
---else piece by piece, and then (when every piece was found) it gets its Equipment Manager set.
function Sets.Equip(name, onDone)
    if not Sets.All()[name] then return end
    if InCombatLockdown() then
        ns.Print(L["You can't change gear in combat."], true)
        return
    end
    if ns.EM and ns.EM.Equip(name) then
        ns.Print(L["Equipped \"%s\"."]:format(name))
        C_Timer.After(0.5, function()
            if ns.RefreshWindow then ns.RefreshWindow() end
            if onDone then ns.Safely("after equip", onDone) end
        end)
        return
    end
    local rows = Sets.Rows(name)
    local complete = true
    for _, row in ipairs(rows) do
        if row.where == "missing" or row.where == "bank" then complete = false end
    end
    Sets.EquipRows(rows, name, function()
        if complete and ns.EM then
            C_Timer.After(0.3, function() ns.Safely("equipment set", ns.EM.SaveWorn, name) end)
        end
        if onDone then ns.Safely("after equip", onDone) end
    end)
end
