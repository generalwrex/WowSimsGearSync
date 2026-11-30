-- The DPS the sim reported for a set. Gear Sync never works out DPS itself: players type what the
-- sim said (or it comes with Batch results). Behind the scenes, sets with the same gear, talents and
-- fight are compared: a number far off the others is pointed out on your own set and left out of the
-- Gear Finder for everyone else's. Nothing can prove a number; comparing makes a wrong one stand out.
--
-- set.dps = { value, source = "typed"|"batch", fight = "Patchwerk, 3 min", duration = 180,
--             key = "<gear and talents when entered>", at = time() }

local _, ns = ...
local L = ns.L

local Dps = {}
ns.Dps = Dps

local MATCH = 0.05   -- within 5% of the others' middle number: matches
local FAR = 0.15     -- more than 15% off: doesn't match

---The same gear (items and enchants) with the same talents gives the same key.
function Dps.Key(items, talents)
    local parts = {}
    for _, slotId in ipairs(ns.SLOTS) do
        local item = items and items[slotId]
        if item and item.id then
            local id = tonumber(item.id)
            -- Rings and trinkets: either slot of the pair, so sort those two by id.
            table.insert(parts, ("%d:%d"):format(id, tonumber(item.enchant) or 0))
        end
    end
    table.sort(parts)
    return table.concat(parts, ",") .. "|" .. tostring(talents or "")
end

---"Patchwerk, 3 min" and "patchwerk,  3 MIN" are the same fight.
function Dps.Fight(text)
    return (tostring(text or ""):lower():gsub("%s+", " "):gsub("^ ", ""):gsub(" $", ""))
end

---A clean DPS entry from what was typed or imported, or nil (with why) when it can't be right.
function Dps.Make(value, fight, source, items, talents, duration)
    value = tonumber(value)
    if not value then return nil end
    if value <= 0 or value > 100000 then return nil, L["That DPS can't be right (0 to 100000)."] end
    fight = strtrim(tostring(fight or "")):sub(1, 40)
    return { value = math.floor(value * 10 + 0.5) / 10, source = source or "typed", fight = fight ~= "" and fight or nil,
        duration = tonumber(duration), key = Dps.Key(items, talents), at = time() }
end

local function Median(list)
    table.sort(list)
    local n = #list
    if n == 0 then return nil end
    if n % 2 == 1 then return list[(n + 1) / 2] end
    return (list[n / 2] + list[n / 2 + 1]) / 2
end

---Every DPS we know for a gear-and-talents key and fight: your sets and what others share.
---@return number[] values, string[] who
local function Others(key, fight, skip)
    local values, who = {}, {}
    local function Add(dps, name, items, talents, token)
        if not dps or token == skip then return end
        if Dps.Key(items, talents) ~= key or Dps.Fight(dps.fight) ~= fight then return end
        table.insert(values, dps.value)
        table.insert(who, name)
    end
    for name, set in pairs(ns.Sets.All()) do
        Add(set.dps, name, set.items, set.plan and set.plan.talents, set)
    end
    if ns.Share and ns.Share.SharedSets then
        for _, set in ipairs(ns.Share.SharedSets()) do
            Add(set.dps, set.owner, set.items, set.talents, set.token)
        end
    end
    return values, who
end

---How a set's DPS compares with everyone else's for the same gear, talents and fight.
---@param dps table the set's dps entry
---@param items table the set's items now
---@param talents string|nil the set's talents now
---@param token any what identifies this set itself, so it isn't compared with itself
---@return table|nil verdict { kind = "alone"|"matches"|"higher"|"lower"|"close", count, middle, stale }
function Dps.Compare(dps, items, talents, token)
    if not dps then return nil end
    local key = Dps.Key(items, talents)
    local verdict = { stale = dps.key ~= nil and dps.key ~= key }
    local values = Others(key, Dps.Fight(dps.fight), token)
    verdict.count = #values
    verdict.middle = Median(values)
    if not verdict.middle then
        verdict.kind = "alone"
    else
        local off = (dps.value - verdict.middle) / verdict.middle
        if math.abs(off) <= MATCH then
            verdict.kind = "matches"
        elseif off > FAR then
            verdict.kind = "higher"
        elseif off < -FAR then
            verdict.kind = "lower"
        else
            verdict.kind = "close"
        end
    end
    return verdict
end

---Whether a DPS looks wrong next to what others have for the same gear, talents and fight (the
---comparing happens quietly: only a wrong-looking number is ever pointed out).
function Dps.LooksWrong(dps, items, talents, token)
    local verdict = Dps.Compare(dps, items, talents, token)
    return verdict ~= nil and (verdict.kind == "higher" or verdict.kind == "lower")
end

---Your own set's DPS line: "1523 DPS (Patchwerk, 3 min), from the sim's Batch", with a note when the
---gear changed since, or when it doesn't look right for this gear.
function Dps.Text(dps, items, talents, token)
    if not dps then return "" end
    local number = math.floor(dps.value + 0.5)
    local parts = { ("|cffffffff%s|r %s"):format(BreakUpLargeNumbers and BreakUpLargeNumbers(number) or tostring(number), L["DPS"]) }
    if dps.fight then parts[1] = parts[1] .. " |cff9d9d9d(" .. dps.fight .. ")|r" end
    if dps.source == "batch" then table.insert(parts, "|cff66b3ff" .. L["from the sim's Batch"] .. "|r") end
    local verdict = Dps.Compare(dps, items, talents, token)
    if verdict.stale then table.insert(parts, "|cffffd100" .. L["from older gear: sim it again"] .. "|r") end
    if verdict.kind == "higher" or verdict.kind == "lower" then
        table.insert(parts, "|cffff4040" .. L["doesn't look right for this gear: check it on wowsims.com"] .. "|r")
    end
    return table.concat(parts, ", ")
end

---Someone else's shared set: their DPS, or nothing when it looks wrong (quietly left out).
function Dps.SharedText(dps, items, talents, token)
    if not dps or Dps.LooksWrong(dps, items, talents, token) then return nil end
    local number = math.floor(dps.value + 0.5)
    local text = ("%s %s"):format(BreakUpLargeNumbers and BreakUpLargeNumbers(number) or tostring(number), L["DPS"])
    if dps.fight then text = text .. " |cff9d9d9d(" .. dps.fight .. ")|r" end
    return text
end
