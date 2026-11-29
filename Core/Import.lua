-- Reading gear pasted from wowsims.com (Export > JSON) or from the WowSims exporter.

local _, ns = ...
local L = ns.L

local Import = {}
ns.Import = Import

---Items of an EquipmentSpec ({ items = [ {id, enchant, ...}, ... ] }), by slot ID.
local function ReadEquipment(equipment)
    local items, count = {}, 0
    if type(equipment) ~= "table" or type(equipment.items) ~= "table" then return items, 0 end
    for index, item in pairs(equipment.items) do
        local slotId = type(index) == "number" and ns.SLOTS[index]
        local id = type(item) == "table" and tonumber(item.id)
        if slotId and id and id > 0 then
            local enchant = tonumber(item.enchant)
            local gems = {}
            for _, gem in pairs(type(item.gems) == "table" and item.gems or {}) do
                if tonumber(gem) and tonumber(gem) > 0 then table.insert(gems, tonumber(gem)) end
            end
            items[slotId] = { id = id, enchant = (enchant and enchant > 0) and enchant or nil,
                gems = #gems > 0 and gems or nil }
            count = count + 1
        end
    end
    return items, count
end

---Read pasted text.
---@param text string
---@return table|nil result { items = { [slotId] = { id, enchant } }, count, name }
---@return string|nil error
function Import.Read(text)
    text = strtrim(text or "")
    if text == "" then return nil, L["Paste something first."] end
    if text:sub(1, 1) ~= "{" then
        return nil, L["That isn't JSON. On wowsims.com use Export, then JSON, and paste all of it."]
    end
    local data, err = ns.Json.Decode(text)
    if type(data) ~= "table" then
        return nil, L["Couldn't read that (%s). Make sure you pasted all of it."]:format(err or "?")
    end

    local equipment, name
    if type(data.player) == "table" then
        -- wowsims.com Export > JSON
        equipment, name = data.player.equipment, data.player.name
    elseif type(data.gear) == "table" then
        -- the WowSims exporter's text
        equipment, name = data.gear, data.name
    end
    local items, count = ReadEquipment(equipment)
    if count == 0 then
        return nil, L["No gear found in that text."]
    end
    if type(name) ~= "string" or name == "" or name == "Player" then name = L["From the sim"] end
    return { items = items, count = count, name = name }
end
