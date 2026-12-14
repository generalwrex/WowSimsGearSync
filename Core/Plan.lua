-- What a plan from wowsims.com has besides gear: class, talents, professions, consumables and the
-- buffs the sim assumed. Also the check for enchants and gems missing on what you wear. Nothing here
-- judges which gear is better, and nothing goes back to the sim (the WowSims exporter does that).
--
-- set.plan = {
--     class = "MAGE", race = "Undead",
--     talents = "2--0530303311010011",
--     professions = { "Tailoring", "Enchanting" },
--     consumables = { { kind = "flask", id = 13512 }, ... },
--     buffs = { "Arcane Intellect", ... },
-- }

local _, ns = ...
local L = ns.L

local Plan = {}
ns.Plan = Plan

local CLASSES = { "DRUID", "HUNTER", "MAGE", "PALADIN", "PRIEST", "ROGUE", "SHAMAN", "WARLOCK", "WARRIOR" }

-- Words the sim sends in English that show up in game: professions and races. Shown as L[word];
-- listed here so every language file has them (the locale check reads this list).
ns.SIM_WORDS = {
    "Alchemy", "Blacksmithing", "Enchanting", "Engineering", "Herbalism", "Leatherworking", "Mining", "Skinning",
    "Tailoring", "Cooking", "First Aid", "Fishing",
    "Human", "Dwarf", "Night Elf", "Gnome", "Orc", "Undead", "Tauren", "Troll",
}

-- Professions by skill line, under the English names the sim and the WowSims Exporter read. The game
-- shows them in your language, and wowsims.com rejects an import over a name it can't read.
local PROFESSIONS = {
    [171] = "Alchemy", [164] = "Blacksmithing", [333] = "Enchanting", [202] = "Engineering", [182] = "Herbalism",
    [165] = "Leatherworking", [186] = "Mining", [393] = "Skinning", [197] = "Tailoring",
    [185] = "Cooking", [129] = "First Aid", [356] = "Fishing",
}
-- Secondary skills: kept on sets, but the sim has no use for them.
local SECONDARY = { Cooking = true, ["First Aid"] = true, Fishing = true }

---A profession's English name, from its English name or the one the game shows in your language.
---Nil for anything else.
function Plan.EnglishProfession(name)
    if type(name) ~= "string" or name == "" then return nil end
    local displayName = C_TradeSkillUI and C_TradeSkillUI.GetTradeSkillDisplayName
    for skillLine, english in pairs(PROFESSIONS) do
        if name == english or (displayName and name == displayName(skillLine)) then return english end
    end
end

---The English name and the level of the profession at a GetProfessions() index, or nil.
function Plan.ProfessionAt(index)
    if not (index and GetProfessionInfo) then return nil end
    local ok, name, _, level, _, _, _, skillLine = pcall(GetProfessionInfo, index)
    if not ok then return nil end
    local english = PROFESSIONS[skillLine] or Plan.EnglishProfession(name)
    if english then return english, tonumber(level) or 0 end
end

---The professions of a list the sim reads, in English: names, or { name, level } entries. Sets
---saved before their names were kept in English hold the names the game showed.
function Plan.SimProfessions(list)
    local out = {}
    for _, profession in ipairs(type(list) == "table" and list or {}) do
        local isEntry = type(profession) == "table"
        local english = Plan.EnglishProfession(isEntry and profession.name or profession)
        if english and not SECONDARY[english] then
            out[#out + 1] = isEntry and { name = english, level = profession.level } or english
        end
    end
    return out
end

---Class from the sim's names: "ClassMage", "SpecBalanceDruid", "mage" -> "MAGE".
function Plan.ClassFrom(value)
    if type(value) ~= "string" then return nil end
    local upper = value:upper()
    for _, class in ipairs(CLASSES) do
        if upper == class or upper:sub(-#class) == class then return class end
    end
end

---Localized class name ("MAGE" -> "Mage").
function Plan.ClassName(class)
    local names = LOCALIZED_CLASS_NAMES_MALE or {}
    return names[class] or (class:sub(1, 1) .. class:sub(2):lower())
end

---Whether a plan is for a class other than yours.
function Plan.OtherClass(plan)
    return plan and plan.class and plan.class ~= select(2, UnitClass("player")) or false
end

---"arcaneIntellect" -> "Arcane Intellect".
local function Words(key)
    return (key:gsub("(%l)(%u)", "%1 %2"):gsub("^%l", string.upper))
end

-- What each consumable field is, by the start of its key.
local KINDS = {
    { "flask", L["Flask"] }, { "battleElixir", L["Elixir"] }, { "guardianElixir", L["Elixir"] },
    { "elixir", L["Elixir"] }, { "food", L["Food"] }, { "petFood", L["Pet food"] },
    { "mhImbue", L["Main hand"] }, { "ohImbue", L["Off hand"] }, { "mhWeaponImbue", L["Main hand"] },
    { "ohWeaponImbue", L["Off hand"] }, { "resourcePot", L["Potion"] }, { "pot", L["Potion"] },
    { "conjured", L["Conjured"] }, { "explosive", L["Explosive"] }, { "scroll", L["Scroll"] },
}

function Plan.KindName(kind)
    for _, entry in ipairs(KINDS) do
        if kind == entry[1] then return entry[2] end
    end
    return L["Consumable"]
end

local function KindOf(key)
    local base = key:gsub("Ids?$", "")
    for _, entry in ipairs(KINDS) do
        if base == entry[1] then return entry[1] end
    end
    return base
end

---Consumable item IDs from the sim's "consumables" (or older "consumes") object, in a stable order.
local function ReadConsumables(object)
    local list, seen = {}, {}
    if type(object) ~= "table" then return list end
    local keys = {}
    for key in pairs(object) do table.insert(keys, key) end
    table.sort(keys)
    local function Add(key, value)
        local id = tonumber(value)
        if id and id > 0 and not seen[id] then
            seen[id] = true
            table.insert(list, { kind = KindOf(key), id = id })
        end
    end
    for _, key in ipairs(keys) do
        local value = object[key]
        if type(value) == "table" then
            for _, id in ipairs(value) do Add(key, id) end
        elseif key:find("Ids?$") then
            Add(key, value)
        end
    end
    return list
end

local function ReadProfessions(player)
    local names = {}
    for _, key in ipairs({ "profession1", "profession2" }) do
        local value = player[key]
        if type(value) == "string" then
            value = value:gsub("^Profession", ""):gsub("^PROFESSION_", "")
            if value ~= "" and value:lower() ~= "unknown" then
                table.insert(names, value:sub(1, 1):upper() .. value:sub(2):lower())
            end
        end
    end
    return names
end

local function ReadBuffs(data)
    local names = {}
    for _, object in ipairs({ data.raidBuffs, data.partyBuffs, data.player.buffs, data.debuffs }) do
        if type(object) == "table" then
            local keys = {}
            for key, value in pairs(object) do
                if value and value ~= 0 and value ~= "TristateEffectMissing" then table.insert(keys, key) end
            end
            table.sort(keys)
            for _, key in ipairs(keys) do table.insert(names, Words(key)) end
        end
    end
    return names
end

---The extras of the sim's JSON export (data.player present).
---@return table plan
function Plan.FromSim(data)
    local player = data.player
    local race = type(player.race) == "string" and Words((player.race:gsub("^Race", ""))) or nil
    return {
        class = Plan.ClassFrom(player.class) or Plan.ClassFrom(player.spec),
        race = race,
        talents = type(player.talentsString) == "string" and player.talentsString ~= "" and player.talentsString or nil,
        professions = ReadProfessions(player),
        consumables = ReadConsumables(player.consumables or player.consumes),
        buffs = ReadBuffs(data),
    }
end

---Your own class, talents and professions, kept on sets saved from what you wear.
function Plan.Mine()
    local professions = {}
    if GetProfessions and GetProfessionInfo then
        local first, second = GetProfessions()
        for _, index in ipairs({ first, second }) do
            local name = Plan.ProfessionAt(index)
            if name then table.insert(professions, name) end
        end
    end
    return {
        class = select(2, UnitClass("player")),
        talents = ns.Talents and ns.Talents.StringOf("player") or nil,
        professions = professions,
    }
end

---Your primary professions by lower-cased name.
function Plan.MyProfessions()
    local have = {}
    for _, name in ipairs(Plan.Mine().professions) do have[name:lower()] = true end
    return have
end

-- Consumables on hand ------------------------------------------------------------------------------

---How many of an item are in your bags, and in the bank (live, or as of the last visit).
function Plan.Count(id)
    local bags = 0
    for _, entry in ipairs(ns.BagItems()) do
        if ns.ItemId(entry.link) == id then
            local info = C_Container.GetContainerItemInfo and C_Container.GetContainerItemInfo(entry.bag, entry.slot)
            bags = bags + ((info and info.stackCount) or 1)
        end
    end
    local bank = ns.BankCount and ns.BankCount(id) or 0
    return bags, bank
end

---Each consumable of a plan with how many you have.
---@return table[] rows { kind, id, bags, bank }
function Plan.ConsumableRows(plan)
    local rows = {}
    for _, entry in ipairs(plan and plan.consumables or {}) do
        local bags, bank = Plan.Count(entry.id)
        table.insert(rows, { kind = entry.kind, id = entry.id, bags = bags, bank = bank })
    end
    return rows
end

-- Enchants and gems missing on worn gear -------------------------------------------------------------

-- Slots that take an enchant on Forever. The off hand only counts for weapons and shields.
local ENCHANTABLE = { INVSLOT_BACK, INVSLOT_CHEST, INVSLOT_WRIST, INVSLOT_HAND, INVSLOT_FEET, INVSLOT_MAINHAND, INVSLOT_OFFHAND }
local OFFHAND_ENCHANTABLE = { INVTYPE_WEAPON = true, INVTYPE_WEAPONOFFHAND = true, INVTYPE_SHIELD = true }

local function EquipLoc(link)
    local getInstant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    if not getInstant then return nil end
    return select(4, getInstant(link))
end

---Worn items with no enchant or with empty sockets, in slot order.
---@return table[] problems { slotId, link, noEnchant, emptySockets }
function Plan.WornProblems()
    local bySlot = {}
    local function Get(slotId, link)
        bySlot[slotId] = bySlot[slotId] or { slotId = slotId, link = link, noEnchant = false, emptySockets = 0 }
        return bySlot[slotId]
    end
    for _, slotId in ipairs(ENCHANTABLE) do
        local link = GetInventoryItemLink("player", slotId)
        if link and (slotId ~= INVSLOT_OFFHAND or OFFHAND_ENCHANTABLE[EquipLoc(link) or ""]) then
            if not ns.EnchantId(link) then Get(slotId, link).noEnchant = true end
        end
    end
    local getStats = (C_Item and C_Item.GetItemStats) or GetItemStats
    for _, slotId in ipairs(ns.SLOTS) do
        local link = GetInventoryItemLink("player", slotId)
        local ok, stats = pcall(getStats or function() end, link or "")
        if link and ok and type(stats) == "table" then
            local sockets = 0
            for key, count in pairs(stats) do
                if type(key) == "string" and key:find("^EMPTY_SOCKET_") then sockets = sockets + count end
            end
            local _, gems = ns.LinkParts(link)
            if sockets > #gems then Get(slotId, link).emptySockets = sockets - #gems end
        end
    end
    local problems = {}
    for _, slotId in ipairs(ns.SLOTS) do
        if bySlot[slotId] then table.insert(problems, bySlot[slotId]) end
    end
    return problems
end

---One line about worn gear: "No enchant: Chest, Wrist. Empty sockets: 1." or nil when all is fine.
function Plan.WornProblemsText()
    local names, sockets = {}, 0
    for _, problem in ipairs(Plan.WornProblems()) do
        if problem.noEnchant then table.insert(names, ns.SlotName(problem.slotId)) end
        sockets = sockets + problem.emptySockets
    end
    local parts = {}
    if #names > 0 then table.insert(parts, L["No enchant: %s."]:format(table.concat(names, ", "))) end
    if sockets > 0 then table.insert(parts, L["Empty sockets: %d."]:format(sockets)) end
    if #parts == 0 then return nil end
    return table.concat(parts, " ")
end
