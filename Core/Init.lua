-- WoWSims Gear Sync: gear sets and gear planned on wowsims.com, in the game.
-- Working out upgrades is the site's job; this addon only saves, shows and equips gear.
--
-- Every file starts with `local ADDON, ns = ...` and shares things through ns.

local ADDON, ns = ...

ns.VERSION = (C_AddOns and C_AddOns.GetAddOnMetadata or GetAddOnMetadata)(ADDON, "Version") or "?"
ns.LOGO = "Interface\\AddOns\\WowSimsGearSync\\Media\\Logo" -- the Gear Sync logo (window, minimap button, addon list)

-- Strings are keyed by their English text; a missing translation shows the English.
ns.L = setmetatable({}, { __index = function(_, key) return key end })
local L = ns.L

local DEFAULTS = {
    charButton = true,  -- button on the character window
    chat = true,        -- chat messages after saving and equipping
    bankMemory = true,  -- remember the bank, so "in your bank" shows when it's closed
    checkGear = true,   -- point out missing enchants and empty sockets on what you wear
    theme = "classic",  -- Classic, Dark, Darker classic (dusk) or Modern (MortarStack's Theme)
    equipManager = true, -- keep each set in the game's Equipment Manager (fast swaps, action bars)
    showTabard = true,  -- tabards on the paper dolls and models (shirts always show)
    ahList = true,      -- the shopping list beside the Auction House
}

---Print a message with the addon's chat prefix. Errors always print; the rest follows the setting.
---@param message string
---@param always boolean|nil
function ns.Print(message, always)
    if not always and ns.db and not ns.db.chat then return end
    DEFAULT_CHAT_FRAME:AddMessage("|cffFFFF00WoWSims Gear Sync|r: " .. message)
end

---Put text (a link) into the chat box, only if it's already open. Never opens chat or moves the
---focus: calling the game's chat code (ChatFrame_OpenChat, ChatEdit_InsertLink) from an addon
---taints the chat box, and then the game errors when you send (secret values in the header).
---@return boolean inserted
local Core = MortarStack and MortarStack:Has("Core") and MortarStack:Get("Core")

function ns.ChatInsert(text)
    if Core and Core.ChatInsert(text) then return true end
    if not Core then
        local box = ChatEdit_GetActiveWindow and ChatEdit_GetActiveWindow()
        if box and box.Insert and box:IsVisible() then
            box:Insert(text)
            return true
        end
    end
    ns.Print(ns.L["Open the chat box first (Enter), then click again."], true)
    return false
end

---Run fn, keeping the last errors in the saved variables instead of breaking the caller.
---@param label string
---@param fn function
function ns.Safely(label, fn, ...)
    local ok, err = pcall(fn, ...)
    if not ok then
        local errors = ns.db and ns.db.errors
        if errors then
            table.insert(errors, ("%s: %s"):format(label, tostring(err)))
            while #errors > 20 do table.remove(errors, 1) end
        end
        if ns.Track then pcall(ns.Track, "error." .. tostring(label)) end -- usage stats: which part, never the message
        ns.Print(L["Something went wrong (%s). /wsgs errors shows it."]:format(label), true)
    end
    return ok
end

---Like Safely, but never says anything in chat (for things that run often, like the theme).
function ns.Quietly(label, fn, ...)
    local ok, err = pcall(fn, ...)
    if not ok and ns.db and ns.db.errors then
        table.insert(ns.db.errors, ("%s: %s"):format(label, tostring(err)))
        while #ns.db.errors > 20 do table.remove(ns.db.errors, 1) end
        if ns.Track then pcall(ns.Track, "error." .. tostring(label)) end
    end
    return ok
end

-- Names (sets and builds) ---------------------------------------------------------------------------

ns.DISCORD = "https://discord.gg/FcyJtQF74K" -- Mortarworks Discord: help and chat
ns.NAME_MAX = 40 -- letters, not bytes

---Is this Unicode code point a letter we keep? Accented Latin, Greek, Cyrillic, Chinese, Korean, Japanese.
local function IsLetter(cp)
    return (cp >= 0xC0 and cp <= 0x24F and cp ~= 0xD7 and cp ~= 0xF7)   -- Latin-1 letters, Latin Extended A/B
        or (cp >= 0x370 and cp <= 0x3FF and cp ~= 0x37E and cp ~= 0x387) -- Greek
        or (cp >= 0x400 and cp <= 0x4FF)                                  -- Cyrillic
        or (cp >= 0x3041 and cp <= 0x30FF and cp ~= 0x30FB)               -- Hiragana, Katakana
        or (cp >= 0x3400 and cp <= 0x4DBF) or (cp >= 0x4E00 and cp <= 0x9FFF) -- Chinese
        or (cp >= 0xAC00 and cp <= 0xD7A3)                                -- Korean
end

---A set or build name with only letters, numbers, apostrophes and spaces. Curly apostrophes become
---straight ones; anything else (symbols, punctuation, color codes, emoji) is dropped.
---@param text string|nil
---@param typing boolean|nil true while the player types: keeps spaces at the ends and doubled ones
---@return string cleaned (may be "")
function ns.CleanName(text, typing)
    -- The game's escape codes go whole (colors, textures, atlases); a link keeps only its text.
    text = tostring(text or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T.-|t", ""):gsub("|A.-|a", "")
        :gsub("|H.-|h(.-)|h", "%1"):gsub("|n", " ")
    local out, letters, i, n = {}, 0, 1, #text
    while i <= n and letters < ns.NAME_MAX do
        local b = text:byte(i)
        local size, cp = 1, b
        if b >= 0xF0 then size = 4 elseif b >= 0xE0 then size = 3 elseif b >= 0xC0 then size = 2 end
        if size > 1 then
            local bytes = { text:byte(i, i + size - 1) }
            local ok = #bytes == size
            for k = 2, size do if ok and (bytes[k] < 0x80 or bytes[k] > 0xBF) then ok = false end end
            if ok then
                cp = b % (size == 2 and 0x20 or size == 3 and 0x10 or 0x08)
                for k = 2, size do cp = cp * 64 + bytes[k] % 64 end
            else
                size, cp = 1, -1
            end
        elseif b >= 0x80 then
            cp = -1 -- a stray continuation byte
        end
        local keep
        if cp == 0x2018 or cp == 0x2019 or cp == 0x60 or cp == 0xB4 then
            keep = "'"
        elseif cp >= 0 and cp < 0x80 then
            local c = string.char(cp)
            if c:match("[%w' ]") then keep = c end
        elseif cp > 0 and IsLetter(cp) then
            keep = text:sub(i, i + size - 1)
        end
        if keep then
            out[#out + 1] = keep
            letters = letters + 1
        end
        i = i + size
    end
    local result = table.concat(out)
    if not typing then result = strtrim((result:gsub(" +", " "))) end
    return result
end

---"First Surname" for the logged in character (Forever names have a surname).
---@return string
function ns.PlayerFullName()
    local first, surname = UnitName("player")
    return (surname and surname ~= "") and (first .. " " .. surname) or first
end

---"First Surname-Realm", for per-character saved data.
---@return string
function ns.CharacterKey()
    -- Forever's GetRealmName() is sometimes empty: MortarStack Core keeps the last good one per
    -- character (in db.realmOf), or that character's sets would look gone until it comes back.
    local name = ns.PlayerFullName()
    if Core then
        if ns.db then Core.UseSaved(ns.db) end
        return name .. "-" .. Core.Realm()
    end
    return name .. "-" .. (GetRealmName and GetRealmName() or "")
end

---The addon channel for your current group, or nil when you're not in one.
function ns.GroupChannel()
    if IsInGroup and LE_PARTY_CATEGORY_INSTANCE and IsInGroup(LE_PARTY_CATEGORY_INSTANCE) then return "INSTANCE_CHAT" end
    if IsInRaid and IsInRaid() then return "RAID" end
    if IsInGroup and IsInGroup() then return "PARTY" end
end

function ns.ShortName(name)
    return (Ambiguate and Ambiguate(name, "short")) or name
end

---Get a subtable, creating it if needed.
function ns.Table(parent, key)
    if type(parent[key]) ~= "table" then parent[key] = {} end
    return parent[key]
end

-- Events: ns.On(event, fn) adds a handler; several files can listen to the same event.
local handlers = {}
local events = CreateFrame("Frame")
events:SetScript("OnEvent", function(_, event, ...)
    for _, fn in ipairs(handlers[event] or {}) do
        ns.Safely(event, fn, event, ...)
    end
end)

function ns.On(event, fn)
    -- Events this client doesn't have are skipped (registering them would error).
    if C_EventUtils and C_EventUtils.IsEventValid and not C_EventUtils.IsEventValid(event) then return end
    if not handlers[event] then
        handlers[event] = {}
        events:RegisterEvent(event)
    end
    table.insert(handlers[event], fn)
end

-- Things to run once the saved variables are loaded.
local readyFns = {}
function ns.OnReady(fn) table.insert(readyFns, fn) end

ns.On("ADDON_LOADED", function(_, name)
    if name ~= ADDON then return end
    local db = _G.WowSimsGearSyncDB
    if type(db) ~= "table" then db = {} end
    _G.WowSimsGearSyncDB = db
    for key, value in pairs(DEFAULTS) do
        if db[key] == nil then db[key] = value end
    end
    ns.Table(db, "sets")
    ns.Table(db, "bank")
    ns.Table(db, "errors")
    ns.db = db
    for _, fn in ipairs(readyFns) do ns.Safely("ready", fn) end
    if ns.Theme then
        ns.Safely("theme", ns.Theme.Login)
        ns.Safely("theme", ns.Theme.Apply)
    end
end)
