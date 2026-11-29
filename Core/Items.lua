-- Equipment slots, item helpers, and finding items on the character and in the bags.

local _, ns = ...

-- The sim's item order (EquipmentSpec.items): 1 = head ... 17 = ranged.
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

---Item ID of a link, "item:123" string or number.
---@return integer|nil
function ns.ItemId(item)
    if type(item) == "number" then return item end
    if type(item) ~= "string" then return nil end
    return tonumber(item:match("item:(%-?%d+)"))
end

---Enchant ID in a link, nil when there's none.
function ns.EnchantId(link)
    local enchant = type(link) == "string" and tonumber(link:match("item:%-?%d+:(%-?%d*)") or "")
    return (enchant and enchant > 0) and enchant or nil
end

---Icon of an item ID (question mark while unknown).
function ns.ItemIcon(id)
    local getIcon = (C_Item and C_Item.GetItemIconByID) or GetItemIcon
    return (id and getIcon and getIcon(id)) or 134400
end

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

---Where each wanted item is: worn, in the bags, or missing.
---@param wanted table<integer, table> slotId -> { id, enchant, link }
---@return table[] rows { slotId, id, enchant, where = "equipped"|"bags"|"missing", link }
function ns.MatchItems(wanted)
    local rows, used = {}, {}
    local bagItems = ns.BagItems()
    local worn = {}
    for _, slotId in ipairs(ns.SLOTS) do
        local link = GetInventoryItemLink("player", slotId)
        if link then worn[slotId] = link end
    end

    for _, slotId in ipairs(ns.SLOTS) do
        local item = wanted[slotId]
        if item and item.id then
            local row = { slotId = slotId, id = item.id, enchant = item.enchant, where = "missing", link = item.link }
            local paired = ns.PAIRED[slotId]
            if worn[slotId] and ns.ItemId(worn[slotId]) == item.id then
                row.where, row.link = "equipped", worn[slotId]
            elseif paired and worn[paired] and ns.ItemId(worn[paired]) == item.id and not used["worn" .. paired] then
                -- Worn in the other ring, trinket or hand slot.
                used["worn" .. paired] = true
                row.where, row.link = "equipped", worn[paired]
            else
                -- Prefer the exact link (same enchant), then any copy of the item.
                local pick
                for _, bagItem in ipairs(bagItems) do
                    if not used[bagItem.key] and ns.ItemId(bagItem.link) == item.id then
                        if item.link and bagItem.link == item.link then pick = bagItem break end
                        pick = pick or bagItem
                    end
                end
                if pick then
                    used[pick.key] = true
                    row.where, row.link = "bags", pick.link
                end
            end
            table.insert(rows, row)
        end
    end
    return rows
end

---Counts of rows by where they are.
---@return integer worn, integer bags, integer missing
function ns.CountRows(rows)
    local worn, bags, missing = 0, 0, 0
    for _, row in ipairs(rows) do
        if row.where == "equipped" then worn = worn + 1
        elseif row.where == "bags" then bags = bags + 1
        else missing = missing + 1 end
    end
    return worn, bags, missing
end
