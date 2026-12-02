-- MortarStack by generalwrex. Created 2026-11-29.
-- Read the LICENSE file before using any of this code.
--
-- Core: small things every WoW Forever addon needs, learned the hard way.
--   Core.Try(fn, ...)            call a game function that may be missing or refuse; nil on failure
--   Core.Known(value)            the value, or nil when the game made it "secret"
--   Core.PlayerFullName()        "First Surname" on Forever (UnitName gives the two parts apart)
--   Core.UseSaved(table)         a saved (account-wide) table where Core remembers realms and rulesets
--   Core.Realm()                 this character's realm; the last good one when the game gives ""
--   Core.CharacterKey()          "First Surname-Realm", for per-character saved data
--   Core.RealmRuleset(realm)     "PvE", "PvP", "RP", "RP-PvP", "Hardcore" from a realm name, or nil
--   Core.Ruleset()               your ruleset (remembered per character), or nil
--   Core.RulesetOf(who)          someone's ruleset from a character ID or "Name-Realm", or nil
--   Core.SameRuleset(realm)      true when you can whisper/mail there (realm numbers are layers)
--   Core.ContactName(name, realm) the name to whisper or mail: plain on your ruleset
--   Core.InCombat()
--   Core.BagContainers(noReagent) 0..4 and the reagent bag (5) (never the keyring, -1 on Forever)
--   Core.EscapeCloses(frame, onClose) Escape closes it, even with secure buttons inside
--   Core.ChatInsert(text)        put text in the chat box, only if it's already open
--   Core.BankContainers(account) character bank tabs (6..14 on Forever), plus account tabs if asked
--   Core.FactionOfRace(race), Core.FactionOfGUID(guid)
--   Core.Table(parent, key)      a subtable, created when missing
--   Core.Events(safely)          an event hub: hub.On(event, fn) with handlers run through safely

local Core = MortarStack:Define("Core", 2)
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

-- Saved tables handed in by addons (several addons can share one Core). Each keeps
-- realmOf[fullName] = realm and rulesetOf[characterID] = "pve"...
local saved = {}

---Give Core a saved table (account-wide) to remember realms and rulesets in. Safe to call more
---than once and from several addons; what one remembers, all read.
function Core.UseSaved(tbl)
    if type(tbl) ~= "table" then return end
    for _, known in ipairs(saved) do if known == tbl then return end end
    saved[#saved + 1] = tbl
end

local function Remember(field, key, value)
    for _, tbl in ipairs(saved) do
        if type(tbl[field]) ~= "table" then tbl[field] = {} end
        tbl[field][key] = value
    end
end

local function Recall(field, key)
    for _, tbl in ipairs(saved) do
        local list = tbl[field]
        if type(list) == "table" and list[key] ~= nil then return list[key] end
    end
end

-- Forever sometimes gives an empty realm name for a whole session, so the last good one is
-- remembered per character.
local lastRealm
function Core.Realm()
    local realm = Core.Known(GetRealmName and Core.Try(GetRealmName))
    local name = Core.Known(Core.PlayerFullName())
    if type(realm) == "string" and realm ~= "" then
        if name and Recall("realmOf", name) ~= realm then Remember("realmOf", name, realm) end
        lastRealm = realm
        return realm
    end
    return lastRealm or (name and Recall("realmOf", name)) or ""
end

function Core.CharacterKey()
    return (Core.PlayerFullName() or "?") .. "-" .. Core.Realm()
end

-- Rulesets ------------------------------------------------------------------------------------
-- Forever has rulesets (PvE, PvP, RP, RP-PvP), each made of numbered realms ("... Realm 1 PvE",
-- "... Realm 2 PvE") that are layers of one server: whispers, mail and groups work across them.
local LABELS = { pve = "PvE", pvp = "PvP", rp = "RP", rppvp = "RP-PvP", hardcore = "Hardcore" }
local function Plain(text) return (tostring(text or ""):gsub("[%s%-]", "")):lower() end
local function KindOf(realm)
    if type(realm) ~= "string" then return nil end
    local plain = Plain(realm)
    if plain == "" then return nil end
    for _, kind in ipairs({ "hardcore", "hc", "rppvp", "pvp", "rp", "pve" }) do
        if plain:sub(-#kind) == kind then return kind == "hc" and "hardcore" or kind end
    end
end

---"PvE", "PvP", "RP", "RP-PvP" or "Hardcore" from the end of a realm name, or nil.
function Core.RealmRuleset(realm)
    local kind = KindOf(realm)
    return kind and LABELS[kind]
end

---Your ruleset ("PvE"...), or nil when the realm name doesn't say and it was never seen.
function Core.Ruleset()
    local kind = KindOf(Core.Realm())
    if not kind and GetNormalizedRealmName then kind = KindOf(Core.Known(Core.Try(GetNormalizedRealmName))) end
    local guid = UnitGUID and Core.Known(Core.Try(UnitGUID, "player"))
    if type(guid) == "string" then
        if kind then
            if Recall("rulesetOf", guid) ~= kind then Remember("rulesetOf", guid, kind) end
        else
            kind = Recall("rulesetOf", guid)
        end
    end
    return kind and LABELS[kind]
end

local function RealmOfGUID(guid)
    if not GetPlayerInfoByGUID then return nil end
    local ok, _, _, _, _, _, _, realm = pcall(GetPlayerInfoByGUID, guid)
    realm = ok and Core.Known(realm)
    return type(realm) == "string" and realm or nil
end

---Someone's ruleset from their character ID ("Player-...") or their sender name ("Name-Realm").
---No realm at all means your own realm. nil when nobody can tell.
function Core.RulesetOf(who)
    who = Core.Known(who)
    if type(who) ~= "string" or who == "" then return nil end
    local realm
    if who:sub(1, 7) == "Player-" then
        realm = RealmOfGUID(who)
        if realm == "" then return Core.Ruleset() end
    else
        realm = who:match("%-([^%-]+)$")
        if not realm then return Core.Ruleset() end
    end
    return Core.RealmRuleset(realm)
end

---Can you whisper/mail someone on this realm? Your own realm or the same ruleset. A realm whose
---name doesn't say its ruleset counts as reachable (better kept than hidden).
function Core.SameRuleset(realm)
    realm = Core.Known(realm)
    if type(realm) ~= "string" or realm == "" or Plain(realm) == Plain(Core.Realm()) then return true end
    if GetNormalizedRealmName and Plain(realm) == Plain(Core.Known(Core.Try(GetNormalizedRealmName))) then return true end
    local theirs, mine = KindOf(realm), Core.Ruleset()
    if not theirs or not mine then return true end
    return LABELS[theirs] == mine
end

---The name to whisper or mail someone by: the plain name on your ruleset (realm numbers there
---are layers, and "Name-Realm2PvE" can fail), "Name-Realm" for another ruleset. Takes
---("Name", "Realm") or ("Name-Realm").
function Core.ContactName(name, realm)
    name = Core.Known(name)
    if type(name) ~= "string" or name == "" then return nil end
    local plain, fromName = name:match("^([^%-]+)%-(.+)$")
    if plain then name, realm = plain, realm or fromName end
    if type(realm) == "string" and realm ~= "" and not Core.SameRuleset(realm) then
        return name .. "-" .. realm:gsub("[%s%-]", "")
    end
    return name
end

function Core.InCombat()
    return InCombatLockdown and InCombatLockdown() or false
end

---Your bags: 0 (backpack) to 4, then the reagent bag (5 on Forever, where players use it like a
---normal bag) unless noReagent. Forever's client still has a keyring at -1: never a bag or the bank.
function Core.BagContainers(noReagent)
    local list = {}
    local last = NUM_BAG_SLOTS or 4
    for bag = 0, last do list[#list + 1] = bag end
    if not noReagent then
        local reagent = Enum and Enum.BagIndex and Enum.BagIndex.ReagentBag
        if type(reagent) ~= "number" and (NUM_REAGENTBAG_SLOTS or 0) > 0 then reagent = last + 1 end
        if type(reagent) == "number" and reagent > last then list[#list + 1] = reagent end
    end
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

-- Escape --------------------------------------------------------------------------------------
-- A window holding secure buttons can't go on UISpecialFrames: the game hides those on Escape,
-- and hiding it in combat is blocked. So a small stand-in that's shown with the window goes on
-- the list instead: when Escape hides it, the window closes too (out of combat; in a fight Escape
-- leaves it, and the stand-in comes back after the fight). Fine for plain windows too.
local escapes = 0
---@param frame table the window
---@param onClose fun()|nil called after Escape closed it (e.g. remember it's hidden)
function Core.EscapeCloses(frame, onClose)
    if not (frame and frame.HookScript and UISpecialFrames) or rawget(frame, "msEscape") then return end
    escapes = escapes + 1
    local name = ((frame.GetName and frame:GetName()) or ("MortarStackWindow" .. escapes)) .. "MSEscape"
    local escape = CreateFrame("Frame", name, UIParent)
    escape:Hide()
    table.insert(UISpecialFrames, name)
    frame.msEscape = escape
    local following = false
    local function Follow(show)
        following = true
        if show then escape:Show() else escape:Hide() end
        following = false
    end
    escape:SetScript("OnHide", function()
        if following or not frame:IsShown() or Core.InCombat() then return end
        frame:Hide()
        if onClose then pcall(onClose) end
    end)
    frame:HookScript("OnShow", function() Follow(true) end)
    frame:HookScript("OnHide", function() Follow(false) end)
    escape:RegisterEvent("PLAYER_REGEN_ENABLED")
    escape:SetScript("OnEvent", function()
        if frame:IsShown() and not escape:IsShown() then Follow(true) end
    end)
    if frame:IsShown() then Follow(true) end
    return escape
end

-- Chat ----------------------------------------------------------------------------------------
---Put text (a link) into the chat box, only if it's already open. Never opens chat or moves the
---focus: calling the game's chat code (ChatFrame_OpenChat, ChatEdit_InsertLink) from an addon
---taints the chat box, and sending then errors on secret values (Battle.net whispers).
---@return boolean inserted false: tell the player to open the chat box (Enter) first
function Core.ChatInsert(text)
    local box = ChatEdit_GetActiveWindow and ChatEdit_GetActiveWindow()
    if box and box.Insert and box.IsVisible and box:IsVisible() then
        box:Insert(text)
        return true
    end
    return false
end
