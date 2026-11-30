-- MortarStack by generalwrex. Created 2026-11-29.
-- Read the LICENSE file before using any of this code.
--
-- Core: small things every WoW Forever addon needs, learned the hard way.
--   Core.Try(fn, ...)            call a game function that may be missing or refuse; nil on failure
--   Core.Known(value)            the value, or nil when the game made it "secret"
--   Core.PlayerFullName()        "First Surname" on Forever (UnitName gives the two parts apart)
--   Core.CharacterKey()          "First Surname-Realm", for per-character saved data
--   Core.InCombat()
--   Core.BagContainers()         0..4 (never the keyring, -1 on Forever)
--   Core.BankContainers(account) character bank tabs (6..14 on Forever), plus account tabs if asked
--   Core.FactionOfRace(race), Core.FactionOfGUID(guid)
--   Core.Table(parent, key)      a subtable, created when missing
--   Core.Events(safely)          an event hub: hub.On(event, fn) with handlers run through safely

local Core = MortarStack:Define("Core", 1)
if not Core then return end

function Core.Try(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, a, b, c, d, e, f, g = pcall(fn, ...)
    if ok then return a, b, c, d, e, f, g end
    return nil
end

-- The game can hand addons "secret" values (in combat, instances, some unit checks) that may
-- not be tested or compared: doing so is an error.
function Core.Known(value)
    if issecretvalue and value ~= nil and issecretvalue(value) then return nil end
    return value
end

-- Forever characters have a first name and a surname, and UnitName("player") gives them as two
-- values ("Test", "Sheep"). Elsewhere the second value is empty (or the realm).
function Core.PlayerFullName()
    local first, last = UnitName("player")
    if type(last) == "string" and last ~= "" and last ~= (GetRealmName and GetRealmName()) then
        return first .. " " .. last
    end
    return first
end

function Core.CharacterKey()
    return (Core.PlayerFullName() or "?") .. "-" .. ((GetRealmName and Core.Try(GetRealmName)) or "")
end

function Core.InCombat()
    return InCombatLockdown and InCombatLockdown() or false
end

---Your bags: 0 (backpack) to 4. Forever's client still has a keyring at -1: never a bag or the bank.
function Core.BagContainers()
    local list = {}
    for bag = 0, NUM_BAG_SLOTS or 4 do list[#list + 1] = bag end
    return list
end

---The bank's containers. On Forever (newer client): CharacterBankTab_1.. (6 to 14), and with
---`account` also AccountBankTab_1.. (15 to 23). Older clients: the bank (-1) and its bags.
function Core.BankContainers(account)
    local index = Enum and Enum.BagIndex
    local list = {}
    if index and index.CharacterBankTab_1 then
        for i = 1, 12 do
            if index["CharacterBankTab_" .. i] then list[#list + 1] = index["CharacterBankTab_" .. i] end
        end
        if account then
            for i = 1, 12 do
                if index["AccountBankTab_" .. i] then list[#list + 1] = index["AccountBankTab_" .. i] end
            end
        end
    else
        list[1] = BANK_CONTAINER or -1
        local first = (NUM_TOTAL_EQUIPPED_BAG_SLOTS or ((NUM_BAG_SLOTS or 4) + (NUM_REAGENTBAG_SLOTS or 0))) + 1
        for bag = first, first + (NUM_BANKBAGSLOTS or 7) - 1 do list[#list + 1] = bag end
    end
    return list
end

local RACE_FACTION = {
    Human = "Alliance", Dwarf = "Alliance", NightElf = "Alliance", Gnome = "Alliance",
    Draenei = "Alliance", Worgen = "Alliance", VoidElf = "Alliance", LightforgedDraenei = "Alliance",
    DarkIronDwarf = "Alliance", KulTiran = "Alliance", Mechagnome = "Alliance",
    Orc = "Horde", Scourge = "Horde", Tauren = "Horde", Troll = "Horde", BloodElf = "Horde",
    Goblin = "Horde", Nightborne = "Horde", HighmountainTauren = "Horde", MagharOrc = "Horde",
    ZandalariTroll = "Horde", Vulpera = "Horde",
    Pandaren = "either", Dracthyr = "either", EarthenDwarf = "either",
}

---"Horde", "Alliance", "either" or nil.
function Core.FactionOfRace(englishRace) return RACE_FACTION[englishRace or ""] end

---A character's faction from its ID ("Horde"/"Alliance"), or nil when the game can't tell.
function Core.FactionOfGUID(guid)
    if type(guid) ~= "string" or not GetPlayerInfoByGUID then return nil end
    local ok, _, _, _, englishRace = pcall(GetPlayerInfoByGUID, guid)
    local faction = ok and RACE_FACTION[englishRace or ""]
    if faction == "Horde" or faction == "Alliance" then return faction end
    return nil
end

function Core.Table(parent, key)
    if type(parent[key]) ~= "table" then parent[key] = {} end
    return parent[key]
end

---An event hub. hub.On(event, fn) adds a handler (fn gets the event's arguments, not its name);
---several handlers per event. Events this client doesn't have are skipped. Unit events have
---secret values replaced by nil, so plain comparisons never error.
---@param safely fun(label: string, fn: function, ...)|nil runs each handler (e.g. Errors' Safely)
function Core.Events(safely)
    safely = safely or function(_, fn, ...) return pcall(fn, ...) end
    local frame = CreateFrame("Frame")
    local handlers = {}
    local unpack = unpack or table.unpack
    local function Unsecret(...)
        local count = select("#", ...)
        if count == 0 or not issecretvalue then return ... end
        local args = { ... }
        for i = 1, count do
            if args[i] ~= nil and issecretvalue(args[i]) then args[i] = nil end
        end
        return unpack(args, 1, count)
    end
    frame:SetScript("OnEvent", function(_, event, ...)
        local list = handlers[event]
        if not list then return end
        if event:sub(1, 5) == "UNIT_" or event == "PARTY_INVITE_REQUEST" then
            for i = 1, #list do safely(event, list[i], Unsecret(...)) end
            return
        end
        for i = 1, #list do safely(event, list[i], ...) end
    end)
    local hub = {}
    function hub.On(event, fn)
        if C_EventUtils and C_EventUtils.IsEventValid and not C_EventUtils.IsEventValid(event) then return end
        if not handlers[event] then
            handlers[event] = {}
            pcall(frame.RegisterEvent, frame, event)
        end
        table.insert(handlers[event], fn)
    end
    return hub
end
