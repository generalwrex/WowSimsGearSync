-- Reading the sim's Batch results (the Batch tab's CSV button, wowsims-batch-results.csv): every
-- ranked result with its DPS, the difference from your current gear, talents and the full gear set.
-- The sim did the ranking; Gear Sync only shows it and helps you put it on.
--
-- Columns (from the sim's own code): encounter, duration, variation, rank, current_gear, dps,
-- dps_margin_95, diff, diff_pct, talents, talents_string, gear_set, changed_enchants, rotation,
-- settings, bundle, then per slot (in the game's slot order) "<Slot>", "<Slot> wowhead",
-- "<Slot> item id", "<Slot> enchant id". Slot names are in the site's language, so slots are found
-- by the "item id" / "enchant id" endings, in order.
--
-- WowSimsGearSyncDB.batch = { at, encounters = { { name, results = { row, ... } } } }  (the last import)

local _, ns = ...
local L = ns.L

local Batch = {}
ns.Batch = Batch

local MAX_ROWS = 60 -- per encounter

---Split CSV text into rows of fields: quoted fields may hold commas, quotes ("") and line breaks.
local function ParseCsv(text)
    local rows, row, field = {}, {}, {}
    local i, n, quoted = 1, #text, false
    while i <= n do
        local c = text:sub(i, i)
        if quoted then
            if c == '"' then
                if text:sub(i + 1, i + 1) == '"' then
                    table.insert(field, '"')
                    i = i + 1
                else
                    quoted = false
                end
            else
                table.insert(field, c)
            end
        elseif c == '"' then
            quoted = true
        elseif c == "," then
            table.insert(row, table.concat(field))
            field = {}
        elseif c == "\n" or c == "\r" then
            if c == "\r" and text:sub(i + 1, i + 1) == "\n" then i = i + 1 end
            table.insert(row, table.concat(field))
            field = {}
            if #row > 1 or row[1] ~= "" then table.insert(rows, row) end
            row = {}
        else
            table.insert(field, c)
        end
        i = i + 1
    end
    if #field > 0 or #row > 0 then
        table.insert(row, table.concat(field))
        table.insert(rows, row)
    end
    return rows
end
Batch.ParseCsv = ParseCsv

---Text cells the sim wrote for spreadsheets may start with an apostrophe (so "-..." isn't a formula).
local function Text(value)
    value = strtrim(value or "")
    if value:sub(1, 1) == "'" then value = value:sub(2) end
    return value
end

function Batch.IsBatchCsv(text)
    return type(text) == "string" and text:match("^%s*encounter,duration,") ~= nil
end

---Read the CSV into encounters with their ranked results.
---@return table|nil batch { encounters = { { name, results } } }
---@return string|nil error
function Batch.Read(text)
    local rows = ParseCsv(strtrim(text or ""))
    local header = rows[1]
    if not header or header[1] ~= "encounter" then return nil, L["That isn't the sim's Batch results CSV."] end
    local col = {}
    for i, name in ipairs(header) do col[name] = col[name] or i end
    for _, needed in ipairs({ "rank", "dps", "diff", "diff_pct", "talents_string", "gear_set" }) do
        if not col[needed] then return nil, L["That Batch CSV is missing the %s column."]:format(needed) end
    end
    -- Slots in order: the Nth "... item id" column is the Nth slot of the sim (head ... ranged).
    local slotCols = {}
    for i, name in ipairs(header) do
        if name:match(" item id$") then table.insert(slotCols, { item = i }) end
    end
    local enchantIndex = 0
    for i, name in ipairs(header) do
        if name:match(" enchant id$") then
            enchantIndex = enchantIndex + 1
            if slotCols[enchantIndex] then slotCols[enchantIndex].enchant = i end
        end
    end
    if #slotCols == 0 then return nil, L["That Batch CSV has no gear columns."] end

    local encounters, byName = {}, {}
    for r = 2, #rows do
        local row = rows[r]
        local encounterName = Text(row[col.encounter]) ~= "" and Text(row[col.encounter]) or L["Encounter"]
        local encounter = byName[encounterName]
        if not encounter then
            encounter = { name = encounterName, duration = tonumber(row[col.duration] or ""), results = {} }
            byName[encounterName] = encounter
            table.insert(encounters, encounter)
        end
        local items, count = {}, 0
        for index, cols in ipairs(slotCols) do
            local slotId = ns.SLOTS[index]
            local id = tonumber(row[cols.item] or "")
            if slotId and id and id > 0 then
                local enchant = cols.enchant and tonumber(row[cols.enchant] or "")
                items[slotId] = { id = id, enchant = (enchant and enchant > 0) and enchant or nil }
                count = count + 1
            end
        end
        if count > 0 and #encounter.results < MAX_ROWS then
            local talents = Text(row[col.talents_string])
            table.insert(encounter.results, {
                rank = tonumber(row[col.rank] or "") or (#encounter.results + 1),
                current = Text(row[col.current_gear]) == "yes",
                dps = tonumber(row[col.dps] or "") or 0,
                margin = tonumber(row[col.dps_margin_95] or ""),
                diff = tonumber(row[col.diff] or "") or 0,
                diffPct = tonumber(row[col.diff_pct] or "") or 0,
                talentsLabel = col.talents and Text(row[col.talents]) or nil,
                talents = talents:match("^[%d%-]+$") and talents ~= "" and talents or nil,
                gearSet = Text(row[col.gear_set]),
                enchants = col.changed_enchants and Text(row[col.changed_enchants]) or nil,
                rotation = col.rotation and Text(row[col.rotation]) or nil,
                bundle = col.bundle and Text(row[col.bundle]) or nil,
                items = items, count = count,
            })
        end
    end
    if #encounters == 0 then return nil, L["No results found in that Batch CSV."] end
    for _, encounter in ipairs(encounters) do
        table.sort(encounter.results, function(a, b) return a.rank < b.rank end)
    end
    return { encounters = encounters }
end

---Keep the last import, so it can be opened again later.
function Batch.Save(batch)
    batch.at = time()
    ns.db.batch = batch
end

function Batch.Last() return ns.db and ns.db.batch end

---A name for a result, for a gear set or a title: "Fire build", or "Batch #3".
function Batch.Name(result)
    if result.gearSet and result.gearSet ~= "" then return result.gearSet end
    if result.bundle and result.bundle ~= "" then return result.bundle end
    if result.current then return L["Your current gear"] end
    return L["Batch #%d"]:format(result.rank)
end
