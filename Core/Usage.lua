-- Anonymous usage stats, only for players who opt in ("Share anonymous usage stats", off until you
-- say yes in the setup or in Settings). They show which parts of Gear Sync people use, so the work
-- goes where it matters.
--
-- What's counted (just names of things and numbers):
--   tabs and windows opened, and how long the main window stays open; slash commands typed (the
--   word only, never what follows); actions (save, equip, unequip, edit, delete, import and which
--   kind, Still need, Export, chat links, comments, Learn talents, AH list, tour, setup); which
--   part of the addon hit an error (never the message); settings that differ from the defaults;
--   and about the install: class, faction, game language, Gear Sync version, whether the WowSims
--   Exporter is loaded, how many sets and builds in rough groups, which common bag addons are loaded.
-- Never: names (yours, your sets', your builds', anyone's), realms, guilds, set or build text,
-- comments, items, gear, gold, where you are, who you share with, or when (beyond "counted since").
--
-- Each install picks a random ID once (not tied to any character). Every 30 minutes the counts go
-- out over Gear Sync's hidden channel: UZ|<install id>#<part>|key:count,key:count,set.key=value,...
-- This addon never keeps what it hears from others; tools can listen through
-- WowSimsGearSync.OnUsage(fn), which gets only the random ID and the items, never the sender.

local ADDON, ns = ...
local L = ns.L

local Usage = {}
ns.Usage = Usage

local SEND_EVERY = 30 * 60 -- seconds between shares
local FIRST_SEND = 90      -- seconds after login
local MAX_COUNT = 1000000  -- anything bigger is broken or fake

local function Store()
    local db = ns.db
    if not db then return nil end
    if type(db.usage) ~= "table" then db.usage = { counts = {}, since = time() } end
    db.usage.counts = db.usage.counts or {}
    return db.usage
end

---This install's random ID (10 letters and digits), made once.
function Usage.InstallId()
    local db = ns.db
    if type(db.usageId) ~= "string" or not db.usageId:match("^%w+$") then
        local chars = "abcdefghijklmnopqrstuvwxyz0123456789"
        local id = {}
        for i = 1, 10 do
            local n = math.random(1, #chars)
            id[i] = chars:sub(n, n)
        end
        db.usageId = table.concat(id)
    end
    return db.usageId
end

---Did the player say yes (and isn't sharing set to Nobody)?
function Usage.Wanted()
    local db = ns.db
    return db and db.shareUsage == true and db.share and true or false
end

---Count one thing: "open.finder", "set.save", "cmd.shop"... Only letters, digits, dots and dashes.
function Usage.Track(name)
    local usage = Store()
    if not usage or type(name) ~= "string" then return end
    name = name:lower():gsub("[^%w%.%-]", "")
    if name == "" or #name > 40 then return end
    usage.counts[name] = math.min(MAX_COUNT, (usage.counts[name] or 0) + 1)
end
ns.Track = Usage.Track

local function AddSeconds(name, seconds)
    local usage = Store()
    if not usage or not seconds or seconds <= 0 then return end
    usage.counts[name] = math.min(MAX_COUNT, (usage.counts[name] or 0) + math.floor(seconds + 0.5))
end

-- Counting -----------------------------------------------------------------------------------------------

---Wrap table[key] so calling it counts `event` (or event(...) for a name worked out from the call).
local function Wrap(tbl, key, event)
    local original = tbl and tbl[key]
    if type(original) ~= "function" then return end
    tbl[key] = function(...)
        local name = event
        if type(event) == "function" then
            local ok, worked = pcall(event, ...)
            name = ok and worked or nil
        end
        if name then ns.Quietly("usage", Usage.Track, name) end
        return original(...) -- a tail call: every return value goes through
    end
end

local IMPORT_KINDS = { gear = true, sets = true, builds = true, batch = true } -- Import.Read's result kinds

local function Pack(...) return { n = select("#", ...), ... } end

-- The main window is made the first time it opens: hook its tabs and open time then.
local windowHooked = false
local function HookWindow()
    local frame = _G.WowSimsGearSyncFrame
    if windowHooked or not (frame and frame.HookScript) then return end
    windowHooked = true
    if ns.TabButtons then
        for key, tab in pairs(ns.TabButtons() or {}) do
            if type(tab) == "table" and tab.HookScript then
                tab:HookScript("OnClick", function() Usage.Track("tab." .. tostring(key)) end)
            end
        end
    end
    local openedAt = frame:IsShown() and GetTime() or nil
    frame:HookScript("OnShow", function() openedAt = GetTime() end)
    frame:HookScript("OnHide", function()
        if openedAt then AddSeconds("secs.window", GetTime() - openedAt) end
        openedAt = nil
    end)
end

local function StartCounting()
    local Sets, Builds = ns.Sets, ns.Builds
    local toggle = ns.Toggle
    if type(toggle) == "function" then
        ns.Toggle = function(tab, ...)
            ns.Quietly("usage", Usage.Track, "open." .. (type(tab) == "string" and tab or "window"))
            local results = Pack(toggle(tab, ...))
            ns.Quietly("usage", HookWindow)
            return unpack(results, 1, results.n)
        end
    end
    Wrap(Sets, "SaveWorn", "set.save")
    Wrap(Sets, "SaveItems", function(_, _, source) return "set.save." .. (type(source) == "string" and source or "sim") end)
    Wrap(Sets, "Equip", "set.equip")
    Wrap(Sets, "EquipRows", "equip.rows")
    Wrap(Sets, "Unequip", "set.unequip")
    Wrap(Sets, "Edit", "set.edit")
    Wrap(Sets, "Delete", "set.delete")
    Wrap(Sets, "SetDps", "set.dps")
    Wrap(Sets, "SetPrivate", function(_, private) return private and "set.private" or "set.public" end)
    Wrap(Builds, "Save", "build.save")
    Wrap(Builds, "Delete", "build.delete")
    Wrap(ns, "ShowStillNeed", "stillneed")
    Wrap(ns, "ShowShopping", "shop.open")
    Wrap(ns, "StartTour", "tour")
    Wrap(ns, "ShowSetup", "setup")
    Wrap(ns, "ExportItems", "export")
    Wrap(ns, "ShowPlan", "plan.open")
    Wrap(ns, "ShowTalents", "talents.open")
    Wrap(ns, "ShowBatch", "batch.open")
    Wrap(ns, "ShowComments", "comments.open")
    Wrap(ns, "ShowMySharing", "mysharing.open")
    Wrap(ns, "ShowFinderMode", function(which) return "finder." .. (type(which) == "string" and which or "?") end)
    if ns.Share then Wrap(ns.Share, "LinkSet", "link.set") end
    if ns.Comments then
        Wrap(ns.Comments, "Post", "comment.post")
        Wrap(ns.Comments, "Delete", "comment.delete")
    end
    if ns.Talents then Wrap(ns.Talents, "Learn", "talents.learn") end
    if ns.Import then
        local read = ns.Import.Read
        if type(read) == "function" then
            ns.Import.Read = function(...)
                local results = Pack(read(...)) -- keep every return (nil, why on a failed read)
                local result = results[1]
                local kind = type(result) == "table" and result.kind
                ns.Quietly("usage", Usage.Track, "import." .. (IMPORT_KINDS[kind] and kind or (result and "other" or "failed")))
                return unpack(results, 1, results.n)
            end
        end
    end
    HookWindow()
    -- Slash commands: only the first word.
    local slash = SlashCmdList and SlashCmdList.WOWSIMSGEARSYNC
    if slash then
        SlashCmdList.WOWSIMSGEARSYNC = function(input)
            local word = tostring(input or ""):lower():match("^%s*(%a*)")
            ns.Quietly("usage", Usage.Track, "cmd." .. (word ~= "" and word or "open"))
            return slash(input)
        end
    end
end

-- What gets sent ------------------------------------------------------------------------------------------

-- Settings that are reported when they differ from the default (on/off, short words, numbers only).
local REPORTED = {
    charButton = true, chat = true, bankMemory = true, checkGear = true, theme = "classic", equipManager = true,
    showTabard = true, ahList = true, share = true, shareTo = "everyone", shareBNet = true, finder = true,
    chatLinks = true, finderShowMine = true, finderDpsOnly = false, finderView = "cards", finderSort = "newest",
    finderSortReverse = false, buildView = "cards", buildSort = "shared",
}

local function ChangedSettings()
    local list = {}
    for key, default in pairs(REPORTED) do
        local value = ns.db[key]
        local kind = type(value)
        if value ~= nil and value ~= default and (kind == "boolean" or kind == "number"
            or (kind == "string" and value:match("^[%w%-]+$") and #value <= 12)) then
            list[#list + 1] = "set." .. key .. "=" .. tostring(value)
        end
    end
    if ns.db.minimap and ns.db.minimap.show == false then list[#list + 1] = "set.minimap=false" end
    table.sort(list)
    return list
end

local function Group(n)
    if n == 0 then return "0" elseif n <= 3 then return "1to3" elseif n <= 10 then return "4to10" end
    return "11plus"
end

-- Bag addons, so we know which ones to look good next to (only whether they're loaded).
local KNOWN_ADDONS = { "AdiBags", "Baganator", "Bagnon", "BetterBags", "ArkInventory", "ElvUI", "Pawn", "Zygor Guides Viewer" }

local function Clean(value) return (tostring(value or "?"):lower():gsub("[^%w%-]", "")) end

---About the install: "info.<what>.<value>" (no names, no places).
function Usage.Info()
    local list = {}
    local function Add(what, value)
        local clean = Clean(value)
        if clean ~= "" then list[#list + 1] = "info." .. what .. "." .. clean end
    end
    Add("class", select(2, UnitClass("player")))
    Add("faction", UnitFactionGroup and UnitFactionGroup("player"))
    Add("locale", GetLocale and GetLocale())
    Add("version", tostring(ns.VERSION):gsub("%.", "-"))
    Add("exporter", ns.Exporter and ns.Exporter() and "yes" or "no")
    local sets, builds = 0, 0
    for _ in pairs(ns.Sets.All()) do sets = sets + 1 end
    for _ in pairs(ns.Builds.All()) do builds = builds + 1 end
    Add("sets", Group(sets))
    Add("builds", Group(builds))
    local isLoaded = C_AddOns and C_AddOns.IsAddOnLoaded or IsAddOnLoaded
    if isLoaded then
        for _, name in ipairs(KNOWN_ADDONS) do
            local ok, loaded = pcall(isLoaded, name)
            if ok and loaded then Add("addon", name) end
        end
    end
    return list
end

---Everything one share would send, as "key:count" / "set.key=value" / "info.x.y:1" items.
function Usage.Items()
    local usage = Store()
    local items, keys = {}, {}
    for key in pairs(usage.counts) do keys[#keys + 1] = key end
    table.sort(keys)
    for _, key in ipairs(keys) do items[#items + 1] = key .. ":" .. usage.counts[key] end
    for _, setting in ipairs(ChangedSettings()) do items[#items + 1] = setting end
    for _, info in ipairs(Usage.Info()) do items[#items + 1] = info .. ":1" end
    return items
end

local lastSent = 0
function Usage.Send(force)
    local net = ns.Share and ns.Share.net
    if not (net and net.SendList and Usage.Wanted()) then return false end
    if not force and time() - lastSent < SEND_EVERY then return false end
    lastSent = time()
    local items = Usage.Items()
    if #items == 0 then return false end
    net.SendList("UZ", Usage.InstallId(), items)
    return true
end

---The report for the "What's recorded" window: what's counted, what never is, and your own numbers.
function Usage.Report()
    local lines = {
        L["Usage stats are anonymous and only sent if you say yes. They show which parts of Gear Sync get used, so the work goes where it matters."],
        "",
        L["What's recorded:"],
        L["- Which tabs and windows you open, and how long the window stays open"],
        L["- Which slash commands you type (only the command word)"],
        L["- What you do: save, equip, edit, delete, import, Still need, Export, links, comments, Learn talents, the AH list, the tour, the setup"],
        L["- Which part of Gear Sync hit an error (never the message)"],
        L["- Settings you changed from the default"],
        L["- Your class, faction, game language, Gear Sync version, whether the WowSims Exporter is loaded, rough counts of your sets and builds, and which common bag addons are loaded"],
        "",
        L["Never recorded:"],
        L["- Names: yours, your sets', your builds', anyone's"],
        L["- Realm, guild, set or build descriptions, comments, items, gear or gold"],
        L["- Where you are, who you share with, or when"],
        "",
        L["This install sends under a random ID that isn't tied to any character: %s"]:format(Usage.InstallId()),
        L["Sending is %s."]:format(Usage.Wanted() and L["on"] or L["off"]),
        "",
        L["Your counts so far:"],
    }
    local items = Usage.Items()
    if #items == 0 then lines[#lines + 1] = L["(nothing yet)"] end
    for _, item in ipairs(items) do lines[#lines + 1] = item end
    return table.concat(lines, "\n")
end

function Usage.ShowReport()
    if ns.W and ns.W.ShowText then ns.W.ShowText(L["What usage stats record"], Usage.Report()) end
end

-- Hearing others: kept nowhere here. Listeners get the random ID and the items, never the sender.
local listeners = {}
local function OnUsage(_, f)
    local id = (f[1] or ""):match("^(%w+)#%d+$")
    if not id or #id > 16 or #listeners == 0 then return end
    local items = {}
    for item in tostring(f[2] or ""):gmatch("[^,]+") do
        local key, count = item:match("^([%w%.%-]+):(%d+)$")
        if key and tonumber(count) <= MAX_COUNT then
            items[#items + 1] = { key = key, count = tonumber(count) }
        else
            local setting, value = item:match("^set%.([%w]+)=([%w%.%-]+)$")
            if setting then items[#items + 1] = { setting = setting, value = value } end
        end
    end
    for _, fn in ipairs(listeners) do ns.Quietly("usage listener", fn, id, items) end
end

-- Start --------------------------------------------------------------------------------------------------

local started = false
ns.On("PLAYER_LOGIN", function()
    if started then return end
    started = true
    Store()
    ns.Safely("usage", StartCounting)
    Usage.Track("session")
    local net = ns.Share and ns.Share.net
    if net and net.Handle then net.Handle("UZ", OnUsage) end
    if C_Timer then
        C_Timer.After(FIRST_SEND, function() ns.Quietly("usage", Usage.Send, true) end)
        if C_Timer.NewTicker then C_Timer.NewTicker(SEND_EVERY, function() ns.Quietly("usage", Usage.Send) end) end
    end
end)

-- For tools: listen to what's heard (random ID + items only), and read this install's own report.
if _G.WowSimsGearSync then
    _G.WowSimsGearSync.OnUsage = function(fn) if type(fn) == "function" then listeners[#listeners + 1] = fn end end
    _G.WowSimsGearSync.UsageReport = function() return Usage.Report() end
end
