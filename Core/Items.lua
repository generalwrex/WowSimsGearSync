-- Equipment slots, item helpers, and finding items on the character, in the bags and in the bank.

local _, ns = ...
local L = ns.L

-- The sim's item order (EquipmentSpec.items): 1 = head ... 17 = ranged.
-- Shirt and tabard: only for looks. Sets keep them apart from their items (the sim has neither),
-- so they never count in "You have N of M" or go to the sim.
ns.SHIRT_SLOT, ns.TABARD_SLOT = 4, 19

---What you wear in the shirt and tabard slots: { shirt = itemID, tabard = itemID }.
function ns.WornLook()
    return { shirt = GetInventoryItemID("player", 4), tabard = GetInventoryItemID("player", 19) }
end

---A set's (or shared set's) look: { shirt, tabard }, either may be nil.
function ns.LookOf(set)
    return { shirt = set and set.shirt, tabard = set and set.tabard }
end

ns.SLOTS = {
    INVSLOT_HEAD, INVSLOT_NECK, INVSLOT_SHOULDER, INVSLOT_BACK, INVSLOT_CHEST, INVSLOT_WRIST,
    INVSLOT_HAND, INVSLOT_WAIST, INVSLOT_LEGS, INVSLOT_FEET, INVSLOT_FINGER1, INVSLOT_FINGER2,
    INVSLOT_TRINKET1, INVSLOT_TRINKET2, INVSLOT_MAINHAND, INVSLOT_OFFHAND, INVSLOT_RANGED,
}

-- Slots that take the same kind of item, so an item can move between them.
ns.PAIRED = {
    [INVSLOT_FINGER1] = INVSLOT_FINGER2, [INVSLOT_FINGER2] = INVSLOT_FINGER1,
    [INVSLOT_TRINKET1] = INVSLOT_TRINKET2, [INVSLOT_TRINKET2] = INVSLOT_TRINKET1,
    [INVSLOT_MAINHAND] = INVSLOT_OFFHAND, [INVSLOT_OFFHAND] = INVSLOT_MAINHAND,
}

local SLOT_NAMES = {
    [INVSLOT_HEAD] = L["Head"], [INVSLOT_NECK] = L["Neck"], [INVSLOT_SHOULDER] = L["Shoulder"],
    [INVSLOT_BACK] = L["Back"], [INVSLOT_CHEST] = L["Chest"], [INVSLOT_WRIST] = L["Wrist"],
    [INVSLOT_HAND] = L["Hands"], [INVSLOT_WAIST] = L["Waist"], [INVSLOT_LEGS] = L["Legs"],
    [INVSLOT_FEET] = L["Feet"], [INVSLOT_FINGER1] = L["Ring"], [INVSLOT_FINGER2] = L["Ring"],
    [INVSLOT_TRINKET1] = L["Trinket"], [INVSLOT_TRINKET2] = L["Trinket"],
    [INVSLOT_MAINHAND] = L["Main Hand"], [INVSLOT_OFFHAND] = L["Off Hand"], [INVSLOT_RANGED] = L["Ranged"],
}
function ns.SlotName(slotId) return SLOT_NAMES[slotId] or "" end

---Item ID of a link, "item:123" string or number.
---@return integer|nil
function ns.ItemId(item)
    if type(item) == "number" then return item end
    if type(item) ~= "string" then return nil end
    return tonumber(item:match("item:(%-?%d+)"))
end

---Enchant ID and gem item IDs in a link.
---@return integer|nil enchant
---@return integer[] gems
function ns.LinkParts(link)
    local itemString = type(link) == "string" and link:match("item:([%-%d:]*)")
    if not itemString then return nil, {} end
    local parts = { strsplit(":", itemString) }
    local gems = {}
    for i = 3, 6 do
        local gem = tonumber(parts[i] or "")
        if gem and gem > 0 then table.insert(gems, gem) end
    end
    local enchant = tonumber(parts[2] or "")
    return (enchant and enchant > 0) and enchant or nil, gems
end

function ns.EnchantId(link) return (ns.LinkParts(link)) end

---Icon of an item ID (question mark while unknown).
local iconPending, iconAsked, redrawQueued = {}, {}, false

function ns.ItemIcon(id)
    local getIcon = (C_Item and C_Item.GetItemIconByID) or GetItemIcon
    local icon = id and getIcon and getIcon(id)
    if (not icon or icon == 134400) and id and not iconAsked[id] and C_Item and C_Item.RequestLoadItemDataByID then
        -- Not loaded yet (items you've never seen): ask once ever; the window redraws when it arrives.
        iconAsked[id] = true
        iconPending[id] = true
        C_Item.RequestLoadItemDataByID(id)
    end
    return icon or 134400
end

ns.On("GET_ITEM_INFO_RECEIVED", function(_, id, success)
    if not iconPending[id] then return end
    iconPending[id] = nil
    if success == false then return end -- the game doesn't have it
    if redrawQueued then return end
    redrawQueued = true
    C_Timer.After(0.3, function()
        redrawQueued = false
        if ns.RefreshWindow then ns.Safely("item icons", ns.RefreshWindow) end
    end)
end)

---Quality color of an item, nil if not known yet.
---@return table|nil { r, g, b }
function ns.QualityColor(id)
    local quality = C_Item and C_Item.GetItemQualityByID and C_Item.GetItemQualityByID(id)
    if not quality then
        local getInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
        quality = getInfo and select(3, getInfo(id))
    end
    return quality and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality] or nil
end

---Whether an item goes in an equipment slot.
function ns.CanWear(item)
    local getInstant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    if not getInstant then return true end
    local _, _, _, equipLoc = getInstant(item)
    return equipLoc ~= nil and equipLoc ~= "" and equipLoc ~= "INVTYPE_NON_EQUIP_IGNORE"
        and equipLoc ~= "INVTYPE_BAG" and equipLoc ~= "INVTYPE_QUIVER" and equipLoc ~= "INVTYPE_AMMO"
end

---Every item link in the bags (not the bank, not the keyring): { key = "bag:slot", bag, slot, link }.
function ns.BagItems()
    local list = {}
    for bag = 0, NUM_BAG_SLOTS or 4 do
        for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
            local link = C_Container.GetContainerItemLink(bag, slot)
            if link then table.insert(list, { key = bag .. ":" .. slot, bag = bag, slot = slot, link = link }) end
        end
    end
    return list
end

-- Bank ---------------------------------------------------------------------------------------------

ns.bankOpen = false

---The bank's containers on this client: the character bank tabs and the account tabs.
---Never the keyring (-1), which Forever's client still has.
function ns.BankContainers()
    local ids = {}
    local index = Enum and Enum.BagIndex
    if not index then return ids end
    for i = 1, 9 do
        if index["CharacterBankTab_" .. i] then table.insert(ids, index["CharacterBankTab_" .. i]) end
    end
    for i = 1, 9 do
        if index["AccountBankTab_" .. i] then table.insert(ids, index["AccountBankTab_" .. i]) end
    end
    return ids
end

---Read the open bank's wearable items into this character's snapshot.
local function SnapshotBank()
    if not ns.bankOpen then return end
    local links, counts = {}, {}
    for _, bag in ipairs(ns.BankContainers()) do
        local ok, size = pcall(C_Container.GetContainerNumSlots, bag)
        for slot = 1, (ok and tonumber(size)) or 0 do
            local link = C_Container.GetContainerItemLink(bag, slot)
            if link then
                if ns.CanWear(link) then
                    table.insert(links, link)
                else
                    -- Everything else only as counts (consumables for the plan check).
                    local id = ns.ItemId(link)
                    local info = C_Container.GetContainerItemInfo and C_Container.GetContainerItemInfo(bag, slot)
                    if id then counts[id] = (counts[id] or 0) + ((info and info.stackCount) or 1) end
                end
            end
        end
    end
    ns.db.bank[ns.CharacterKey()] = { at = time(), links = links, counts = counts }
end

---How many of a (not wearable) item are in the bank: live while it's open, else from the last visit.
function ns.BankCount(id)
    if ns.bankOpen then SnapshotBank() end
    local snapshot = ns.db.bank[ns.CharacterKey()]
    if not snapshot or not (ns.bankOpen or ns.db.bankMemory) then return 0 end
    return (snapshot.counts and snapshot.counts[id]) or 0
end

---Wearable items in the bank: live while it's open, otherwise from the last visit (setting).
---@return table[] list { key, link }
function ns.BankItems()
    if ns.bankOpen then SnapshotBank() end
    local snapshot = ns.db.bank[ns.CharacterKey()]
    local list = {}
    if snapshot and (ns.bankOpen or ns.db.bankMemory) then
        for i, link in ipairs(snapshot.links or {}) do table.insert(list, { key = "bank" .. i, link = link }) end
    end
    return list
end

local function BankOpened()
    ns.bankOpen = true
    SnapshotBank()
    if ns.RefreshWindow then ns.RefreshWindow() end
end
local function BankClosed()
    if ns.bankOpen then SnapshotBank() end
    ns.bankOpen = false
    if ns.RefreshWindow then ns.RefreshWindow() end
end
ns.On("BANKFRAME_OPENED", BankOpened)
ns.On("BANKFRAME_CLOSED", BankClosed)
-- The newer client also reports the bank through the interaction manager.
local BANKER = Enum and Enum.PlayerInteractionType and Enum.PlayerInteractionType.Banker
ns.On("PLAYER_INTERACTION_MANAGER_FRAME_SHOW", function(_, kind) if BANKER and kind == BANKER then BankOpened() end end)
ns.On("PLAYER_INTERACTION_MANAGER_FRAME_HIDE", function(_, kind) if BANKER and kind == BANKER then BankClosed() end end)

-- Matching -----------------------------------------------------------------------------------------

---Pieces the game upgrades into another item: the tier 0 dungeon sets turn into tier 0.5 by quest
---(you hand the old piece in). Having the upgraded piece covers the set's old one. Same IDs on
---Forever (checked on Wowhead). Set piece -> upgraded piece.
ns.UPGRADED_TO = {
    -- Magister's Regalia -> Sorcerer's Regalia
    [16686] = 22065, [16689] = 22068, [16688] = 22069, [16685] = 22062, [16687] = 22067, [16682] = 22064, [16683] = 22063, [16684] = 22066,
    -- Vestments of the Devout -> Vestments of the Virtuous
    [16693] = 22080, [16695] = 22082, [16690] = 22083, [16696] = 22078, [16694] = 22085, [16691] = 22084, [16697] = 22079, [16692] = 22081,
    -- Dreadmist Raiment -> Deathmist Raiment
    [16698] = 22074, [16701] = 22073, [16700] = 22075, [16702] = 22070, [16699] = 22072, [16704] = 22076, [16703] = 22071, [16705] = 22077,
    -- Shadowcraft Armor -> Darkmantle Armor
    [16707] = 22005, [16708] = 22008, [16721] = 22009, [16713] = 22002, [16709] = 22007, [16711] = 22003, [16710] = 22004, [16712] = 22006,
    -- Wildheart Raiment -> Feralheart Raiment
    [16720] = 22109, [16718] = 22112, [16706] = 22113, [16716] = 22106, [16719] = 22111, [16715] = 22107, [16714] = 22108, [16717] = 22110,
    -- Beaststalker Armor -> Beastmaster Armor
    [16677] = 22013, [16679] = 22016, [16674] = 22060, [16680] = 22010, [16678] = 22017, [16675] = 22061, [16681] = 22011, [16676] = 22015,
    -- The Elements -> The Five Thunders
    [16667] = 22097, [16669] = 22101, [16666] = 22102, [16673] = 22098, [16668] = 22100, [16670] = 22096, [16671] = 22095, [16672] = 22099,
    -- Lightforge Armor -> Soulforge Armor
    [16727] = 22091, [16729] = 22093, [16726] = 22089, [16723] = 22086, [16728] = 22092, [16725] = 22087, [16722] = 22088, [16724] = 22090,
    -- Battlegear of Valor -> Battlegear of Heroism
    [16731] = 21999, [16733] = 22001, [16730] = 21997, [16736] = 21994, [16732] = 22000, [16734] = 21995, [16735] = 21996, [16737] = 21998,
}

---Where each wanted item is: worn, in the bags, in the bank, or missing.
---@param wanted table<integer, table> slotId -> { id, enchant, gems, link }
---@return table[] rows { slotId, id, item, where = "equipped"|"bags"|"bank"|"missing", link }
function ns.MatchItems(wanted)
    local rows, used = {}, {}
    local bagItems = ns.BagItems()
    local bankItems = ns.BankItems()
    local worn = {}
    for _, slotId in ipairs(ns.SLOTS) do
        local link = GetInventoryItemLink("player", slotId)
        if link then worn[slotId] = link end
    end

    local function Pick(list, item, id)
        local pick
        for _, entry in ipairs(list) do
            if not used[entry.key] and ns.ItemId(entry.link) == id then
                if item.link and entry.link == item.link then return entry end
                pick = pick or entry
            end
        end
        return pick
    end

    ---Find one item ID: worn, worn in the paired slot, in the bags, then in the bank.
    local function Find(row, item, id)
        local slotId, paired = row.slotId, ns.PAIRED[row.slotId]
        if worn[slotId] and ns.ItemId(worn[slotId]) == id then
            row.where, row.link = "equipped", worn[slotId]
        elseif paired and worn[paired] and ns.ItemId(worn[paired]) == id and not used["worn" .. paired] then
            -- Worn in the other ring, trinket or hand slot.
            used["worn" .. paired] = true
            row.where, row.link = "equipped", worn[paired]
        else
            -- Prefer the exact link (same enchant and gems), then any copy; bags before the bank.
            local pick, where = Pick(bagItems, item, id), "bags"
            if not pick then pick, where = Pick(bankItems, item, id), "bank" end
            if not pick then return false end
            used[pick.key] = true
            row.where, row.link = where, pick.link
        end
        return true
    end

    for _, slotId in ipairs(ns.SLOTS) do
        local item = wanted[slotId]
        if item and item.id then
            local row = { slotId = slotId, id = item.id, item = item, where = "missing", link = item.link }
            if not Find(row, item, item.id) then
                -- The upgraded piece (tier 0.5 for a tier 0 piece) covers the set's one.
                local upgraded = ns.UPGRADED_TO[item.id]
                if upgraded and Find(row, item, upgraded) then
                    row.haveId = upgraded
                else
                    row.where, row.link = "missing", item.link
                end
            end
            table.insert(rows, row)
        end
    end
    return rows
end

---Counts of rows by where they are.
---@return integer worn, integer bags, integer bank, integer missing
function ns.CountRows(rows)
    local counts = { equipped = 0, bags = 0, bank = 0, missing = 0 }
    for _, row in ipairs(rows) do counts[row.where] = counts[row.where] + 1 end
    return counts.equipped, counts.bags, counts.bank, counts.missing
end

-- Still need ----------------------------------------------------------------------------------------

---Gems the plan wants that the owned item doesn't have.
local function MissingGems(wanted, have)
    local left = {}
    for _, gem in ipairs(have) do left[gem] = (left[gem] or 0) + 1 end
    local missing = {}
    for _, gem in ipairs(wanted or {}) do
        if (left[gem] or 0) > 0 then left[gem] = left[gem] - 1 else table.insert(missing, gem) end
    end
    return missing
end

---What's left to match a plan: items you don't have, and enchants or gems the plan has that yours
---don't. It only compares with the plan; it never judges which gear is better.
---With a plan, also the plan's consumables that aren't in your bags.
---@param rows table[] from ns.MatchItems
---@param plan table|nil set.plan
---@return table[] entries { slotId, id, kind = "item"|"enchant"|"gems"|"consumable", link, gems, had, bank, consumableKind }
function ns.StillNeed(rows, plan)
    local entries = ns.StillNeedGear(rows)
    if plan and ns.Plan then
        for _, row in ipairs(ns.Plan.ConsumableRows(plan)) do
            if row.bags == 0 then
                table.insert(entries, { id = row.id, kind = "consumable", consumableKind = row.kind, bank = row.bank })
            end
        end
    end
    return entries
end

function ns.StillNeedGear(rows)
    local entries = {}
    for _, row in ipairs(rows) do
        local item = row.item or {}
        if row.where == "missing" then
            table.insert(entries, { slotId = row.slotId, id = row.id, kind = "item", link = row.link })
        else
            local enchant, gems = ns.LinkParts(row.link)
            if item.enchant and item.enchant ~= enchant then
                table.insert(entries, { slotId = row.slotId, id = row.id, kind = "enchant", link = row.link, had = enchant })
            end
            local missingGems = MissingGems(item.gems, gems)
            if #missingGems > 0 then
                table.insert(entries, { slotId = row.slotId, id = row.id, kind = "gems", link = row.link, gems = missingGems })
            end
        end
    end
    return entries
end
