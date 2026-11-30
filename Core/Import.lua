-- Reading what's pasted from wowsims.com: Export > JSON (gear plus the plan's talents, professions,
-- consumables and buffs), the sim's saved-data text (several gear sets or talent builds at once),
-- the Batch tab's results CSV (Core/Batch.lua), or the WowSims exporter's text.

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

---Saved-data text: { type = "gear"|"talents", spec, entries = { [name] = value } }.
local function ReadSaved(data)
    if data.type ~= "gear" and data.type ~= "talents" then
        return nil, L["That saved data is %s; only gear sets and talent builds can come in."]:format(tostring(data.type))
    end
    local class = ns.Plan.ClassFrom(data.spec)
    local names = {}
    for name in pairs(data.entries) do table.insert(names, name) end
    table.sort(names)
    local list = {}
    for _, name in ipairs(names) do
        local value = data.entries[name]
        if data.type == "gear" then
            local items, count = ReadEquipment(value)
            if count > 0 then table.insert(list, { name = name, items = items, count = count }) end
        elseif type(value) == "table" and type(value.talentsString) == "string" then
            table.insert(list, { name = name, talents = value.talentsString })
        end
    end
    if #list == 0 then return nil, L["No gear or talents found in that text."] end
    if data.type == "gear" then
        return { kind = "sets", sets = list, class = class }
    end
    return { kind = "builds", builds = list, class = class }
end

---Read pasted text.
---@param text string
---@return table|nil result
---  gear:   { kind = "gear", items = { [slotId] = { id, enchant, gems } }, count, name, plan }
---  sets:   { kind = "sets", sets = { { name, items, count } }, class }
---  builds: { kind = "builds", builds = { { name, talents } }, class }
---  batch:  { kind = "batch", batch = { encounters } } (Core/Batch.lua)
---@return string|nil error
function Import.Read(text)
    text = strtrim(text or "")
    if text == "" then return nil, L["Paste something first."] end
    if ns.Batch.IsBatchCsv(text) then
        local batch, err = ns.Batch.Read(text)
        if not batch then return nil, err end
        return { kind = "batch", batch = batch }
    end
    if ns.Encoding.IsSavedData(text) then
        local json, err = ns.Encoding.Decode(text)
        if not json then return nil, err end
        text = json
    end
    if text:sub(1, 1) ~= "{" then
        return nil, L["That isn't JSON. On wowsims.com use Export, then JSON, and paste all of it."]
    end
    local data, err = ns.Json.Decode(text)
    if type(data) ~= "table" then
        return nil, L["Couldn't read that (%s). Make sure you pasted all of it."]:format(err or "?")
    end
    if data.type and type(data.entries) == "table" then return ReadSaved(data) end

    local equipment, name, plan
    if type(data.player) == "table" then
        -- wowsims.com Export > JSON
        equipment, name = data.player.equipment, data.player.name
        plan = ns.Plan.FromSim(data)
    elseif type(data.gear) == "table" then
        -- the WowSims exporter's text
        equipment, name = data.gear, data.name
        plan = { class = ns.Plan.ClassFrom(data.class), talents = type(data.talents) == "string" and data.talents or nil }
    end
    local items, count = ReadEquipment(equipment)
    if count == 0 then
        if plan and plan.talents then
            return { kind = "builds", builds = { { name = L["From the sim"], talents = plan.talents } }, class = plan.class }
        end
        return nil, L["No gear found in that text."]
    end
    if type(name) ~= "string" or name == "" or name == "Player" then name = L["From the sim"] end
    return { kind = "gear", items = items, count = count, name = name, plan = plan }
end
