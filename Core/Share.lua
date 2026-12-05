-- Talking to other Gear Sync players, through MortarStack's Net: hidden addon messages to your
-- guild, your group, one player, and a hidden channel. Nothing shows in chat. Addon messages and
-- the channel stay on your own faction (the game keeps them apart), and what arrives is kept per
-- faction too, so an alt on the other faction never sees it.
--
--   Shared sets and builds (setting "share", on by default (to everyone); the Gear Finder reads everyone's).
--   They go to who "shareTo" says: "everyone" (guild, group and the hidden channel), "guildparty",
--   "guild" or "party" (your group, raid or instance group).
--     SH|id|rev|class|level|talents|count|name|version|race|sex|shirt|tabard   a set's header (race =
--         race ID, sex = UnitSex, shirt/tabard = item IDs for looks; all from 0.5.0 on, optional)
--     SD|id|rev|description                                 its description
--     SI|id:rev#part|slot:id:enchant:gems,...               its items (several messages)
--     SP|id|rev|dps|source|duration|fight                   the DPS the sim reported for it
--     SX|id                                                 a set taken back
--     SC, SM, SR                                            comments (Core/Comments.lua)
--     BH|id|rev|class|talents|name|version                  a talent build
--     BD|id|rev|description
--     BX|id
--     SQ|version                                            "send me what you share" (after login)
--   Chat links: [WowSims: Set] in chat; clicking it asks the sender.
--     LR|name    LH|name|class|talents|count|description    LI|name#part|parts|items   (whispers)
--   Versions: V|version (to guild, group and channel).

local _, ns = ...
local L = ns.L

local Share = {}
ns.Share = Share

local CHANNEL = "WSGearSyncNet"
local CLASSES = { DRUID = 1, HUNTER = 1, MAGE = 1, PALADIN = 1, PRIEST = 1, ROGUE = 1, SHAMAN = 1, WARLOCK = 1, WARRIOR = 1 }
local MAX_SETS, MAX_BUILDS = 10, 10      -- shared per player
local KEEP_DAYS = 30                     -- shared sets of players not seen for this long are dropped
local MAX_OWNERS = 400
local CATCHUP_GAP = 600                  -- seconds between sending everything again when asked
local PARTY_GAP = 60                     -- seconds between sending everything to a new group
local LINK_FOR = 3600                    -- seconds a linked set can be asked for
local CHUNK = 200

local net
local versions = {}      -- [sender] = version (this session)
local lastAllAt = -CATCHUP_GAP
local partySentAt = -PARTY_GAP
local linked = {}        -- [set name] = time linked
local linkAsked = {}     -- [sender \t name] = time asked
local partial = {}       -- [key] = { parts = {}, total, header }
local notifiedNewer = false

-- Helpers ----------------------------------------------------------------------------------------

local function Faction() return UnitFactionGroup and UnitFactionGroup("player") or "?" end

local function NewId()
    return ("%06x"):format(math.random(0, 0xFFFFFF))
end

local function Clean(text, max)
    text = tostring(text or ""):gsub("[%c]", " ")
    return strtrim(text):sub(1, max)
end

---"0.4.0" > "0.3.9"? 1 newer, -1 older, 0 same or unknown.
function Share.CompareVersions(a, b)
    local function Parse(v)
        local x, y, z = tostring(v or ""):match("^v?(%d+)%.(%d+)%.?(%d*)")
        if not x then return nil end
        return { tonumber(x), tonumber(y), tonumber(z) or 0 }
    end
    local pa, pb = Parse(a), Parse(b)
    if not pa or not pb then return 0 end
    for i = 1, 3 do
        if pa[i] ~= pb[i] then return pa[i] > pb[i] and 1 or -1 end
    end
    return 0
end

local function ItemsList(items)
    local list = {}
    for _, slotId in ipairs(ns.SLOTS) do
        local item = items and items[slotId]
        if item and item.id then
            table.insert(list, ("%d:%d:%d:%s"):format(slotId, item.id, item.enchant or 0, table.concat(item.gems or {}, ".")))
        end
    end
    return list
end

local VALID_SLOT = {}
for _, slotId in ipairs(ns.SLOTS) do VALID_SLOT[slotId] = true end

---Read "slot:id:enchant:gems,..." into items (only real slots, numbers only).
local function ReadItems(text, into)
    into = into or {}
    for slot, id, enchant, gems in tostring(text or ""):gmatch("(%d+):(%d+):(%d+):([%d%.]*)") do
        slot, id, enchant = tonumber(slot), tonumber(id), tonumber(enchant)
        if VALID_SLOT[slot] and id and id > 0 then
            local gemList = {}
            for gem in gems:gmatch("%d+") do
                if #gemList < 4 then table.insert(gemList, tonumber(gem)) end
            end
            into[slot] = { id = id, enchant = enchant > 0 and enchant or nil, gems = #gemList > 0 and gemList or nil }
        end
    end
    return into
end

local function Count(t)
    local n = 0
    for _ in pairs(t or {}) do n = n + 1 end
    return n
end

---Chunks of a list joined with "," that each fit in a message.
local function Chunks(list)
    local chunks, current = {}, {}
    local length = 0
    for _, entry in ipairs(list) do
        if length + #entry + 1 > CHUNK and #current > 0 then
            table.insert(chunks, table.concat(current, ","))
            current, length = {}, 0
        end
        table.insert(current, entry)
        length = length + #entry + 1
    end
    if #current > 0 then table.insert(chunks, table.concat(current, ",")) end
    if #chunks == 0 then chunks[1] = "" end
    return chunks
end

-- Others' shared sets and builds ------------------------------------------------------------------

---Everything others share, for this character's faction: { [owner] = { seen, version, class, level, sets, builds } }.
local function Owners()
    return ns.Table(ns.Table(ns.db, "shared"), Faction())
end
Share.Owners = Owners

local function Owner(sender)
    local owners = Owners()
    local owner = owners[sender]
    if not owner then
        owner = { sets = {}, builds = {} }
        owners[sender] = owner
    end
    owner.seen = time()
    -- Heard over Battle.net from the other faction: remember which, so the Finder can say so.
    local faction = net and net.bnetFactionOf and net.bnetFactionOf[sender]
    if faction then owner.faction = faction end
    return owner
end

local changedSoon = false
local function Changed()
    if changedSoon then return end
    changedSoon = true
    C_Timer.After(0.5, function()
        changedSoon = false
        if ns.RefreshWindow then ns.RefreshWindow() end
    end)
end

---Drop players not seen for a month, and the oldest when there are too many.
local function Prune()
    for _, faction in pairs(ns.Table(ns.db, "shared")) do
        local list = {}
        for name, owner in pairs(faction) do
            if time() - (owner.seen or 0) > KEEP_DAYS * 86400 then
                faction[name] = nil
            else
                table.insert(list, { name = name, seen = owner.seen or 0 })
            end
        end
        table.sort(list, function(a, b) return a.seen > b.seen end)
        for i = MAX_OWNERS + 1, #list do faction[list[i].name] = nil end
    end
end

---Every complete shared set: { owner, id, name, description, class, level, talents, items, count, seen }.
function Share.SharedSets()
    local list = {}
    for ownerName, owner in pairs(Owners()) do
        for id, set in pairs(owner.sets or {}) do
            if set.count and Count(set.items) >= set.count and set.name then
                table.insert(list, { owner = ownerName, id = id, name = set.name, description = set.description, rev = set.rev,
                    dps = set.dps, token = ownerName .. "	" .. id,
                    class = set.class, level = set.level, talents = set.talents, items = set.items,
                    count = set.count, seen = owner.seen, version = owner.version, race = set.race, sex = set.sex,
                    shirt = set.shirt, tabard = set.tabard, faction = owner.faction, professions = set.professions })
            end
        end
    end
    table.sort(list, function(a, b)
        if a.name:lower() ~= b.name:lower() then return a.name:lower() < b.name:lower() end
        return a.owner < b.owner
    end)
    return list
end

---Every shared build: { owner, id, name, description, class, talents, seen }.
function Share.SharedBuilds()
    local list = {}
    for ownerName, owner in pairs(Owners()) do
        for id, build in pairs(owner.builds or {}) do
            if build.name and build.talents then
                table.insert(list, { owner = ownerName, id = id, name = build.name, description = build.description,
                    class = build.class, talents = build.talents, seen = owner.seen, faction = owner.faction })
            end
        end
    end
    table.sort(list, function(a, b)
        if a.name:lower() ~= b.name:lower() then return a.name:lower() < b.name:lower() end
        return a.owner < b.owner
    end)
    return list
end

-- Sending what you share ------------------------------------------------------------------------------

local function Sharing() return ns.db.share and true or false end

Share.SCOPES = { "everyone", "guildparty", "guild", "party" }

---Who your shares go to.
function Share.Scope()
    local scope = ns.db.shareTo
    for _, known in ipairs(Share.SCOPES) do
        if scope == known then return scope end
    end
    return "everyone"
end

---Run sends for each place your shares go: everywhere at once for "everyone", else the guild
---and/or your group one at a time (net.onlyTo). Places you aren't part of are skipped.
local function ForScope(fn, groupOnly)
    local scope = Share.Scope()
    if scope == "everyone" and not groupOnly then
        fn()
        return
    end
    local places = {}
    if not groupOnly and scope ~= "party" and IsInGuild and IsInGuild() then table.insert(places, "GUILD") end
    local group = ns.GroupChannel()
    if group and (scope ~= "guild" or groupOnly) then table.insert(places, group) end
    for _, place in ipairs(places) do
        net.onlyTo = place
        local ok, err = pcall(fn)
        net.onlyTo = nil
        if not ok then error(err, 0) end
    end
end

local function SharedSetNames()
    local names = {}
    for _, name in ipairs(ns.Sets.Names()) do
        if not ns.Sets.All()[name].private and #names < MAX_SETS then table.insert(names, name) end
    end
    return names
end

local function SharedBuildNames()
    local names = {}
    for _, name in ipairs(ns.Builds.Names()) do
        if not ns.Builds.All()[name].private and #names < MAX_BUILDS then table.insert(names, name) end
    end
    return names
end

local function SendSet(name)
    local set = ns.Sets.All()[name]
    if not set or set.private then return end
    Share.lastSentAt = time()
    set.shareId = set.shareId or NewId()
    set.rev = set.rev or set.saved or time()
    local plan = set.plan or {}
    local list = ItemsList(set.items)
    net.Send("SH", set.shareId, set.rev, plan.class or select(2, UnitClass("player")), UnitLevel("player"),
        plan.talents or "", #list, Clean(name, 48), ns.VERSION, select(3, UnitRace("player")) or "", UnitSex("player") or "",
        set.shirt or "", set.tabard or "")
    if set.description then net.Send("SD", set.shareId, set.rev, Clean(set.description, 200)) end
    -- Professions (saved from what you wore), so the sim export carries them: SF|id|rev|Tailoring:126,...
    if type(set.professions) == "table" and #set.professions > 0 then
        local parts = {}
        for i, prof in ipairs(set.professions) do
            if i > 8 then break end
            local profName = tostring(prof.name or ""):gsub("[,:|]", "")
            if profName ~= "" then parts[#parts + 1] = profName .. ":" .. math.floor(tonumber(prof.level) or 0) end
        end
        if #parts > 0 then net.Send("SF", set.shareId, set.rev, Clean(table.concat(parts, ","), 200)) end
    end
    if set.dps then
        net.Send("SP", set.shareId, set.rev, ("%g"):format(set.dps.value), set.dps.source or "typed", set.dps.duration or "", Clean(set.dps.fight or "", 40))
    end
    net.SendList("SI", set.shareId .. ":" .. set.rev, list)
    -- Its comments go along, so people who weren't around when they were written get them too.
    if ns.Comments then ns.Comments.SendFor(set) end
end

local function SendBuild(name)
    local build = ns.Builds.All()[name]
    if not build or build.private then return end
    Share.lastSentAt = time()
    build.shareId = build.shareId or NewId()
    net.Send("BH", build.shareId, build.rev or build.saved or time(), build.class or "", build.talents, Clean(name, 48), ns.VERSION)
    if build.description then net.Send("BD", build.shareId, build.rev or build.saved or time(), Clean(build.description, 200)) end
end

---How many sets and builds go out while sharing is on (the first 10 of each that aren't private).
function Share.SharedCounts()
    return #SharedSetNames(), #SharedBuildNames()
end

local function SendEverything()
    for _, name in ipairs(SharedSetNames()) do SendSet(name) end
    for _, name in ipairs(SharedBuildNames()) do SendBuild(name) end
end

---Send everything you share (after login, and when someone new asks; at most every 10 minutes).
function Share.SendAll(force)
    if not net or not Sharing() then return end
    if not force and GetTime() - lastAllAt < CATCHUP_GAP then return end
    lastAllAt = GetTime()
    ForScope(SendEverything)
end

---You joined a group (or it changed): send your shares to it when they go to your group.
local function SendToNewGroup()
    if not net or not Sharing() or Share.Scope() == "guild" or not ns.GroupChannel() then return end
    if GetTime() - partySentAt < PARTY_GAP then return end
    partySentAt = GetTime()
    ForScope(SendEverything, true)
end

---A set was saved or edited.
function Share.SetChanged(name)
    local set = ns.Sets.All()[name]
    if not set then return end
    set.rev = time()
    if not net or not Sharing() then return end
    if set.private then
        if set.shareId then ForScope(function() net.Send("SX", set.shareId) end) end
        return
    end
    ForScope(function() SendSet(name) end)
end

function Share.SetRemoved(set)
    if net and Sharing() and set and set.shareId then ForScope(function() net.Send("SX", set.shareId) end) end
end

function Share.BuildChanged(name)
    if not net or not Sharing() then return end
    local build = ns.Builds.All()[name]
    if build and build.private then
        if build.shareId then ForScope(function() net.Send("BX", build.shareId) end) end
        return
    end
    ForScope(function() SendBuild(name) end)
end

function Share.BuildRemoved(build)
    if net and Sharing() and build and build.shareId then ForScope(function() net.Send("BX", build.shareId) end) end
end

---Take everything back, everywhere (sharing off, or who it goes to changed).
local function TakeBack()
    for _, name in ipairs(ns.Sets.Names()) do
        local set = ns.Sets.All()[name]
        if set.shareId then net.Send("SX", set.shareId) end
    end
    for _, name in ipairs(ns.Builds.Names()) do
        local build = ns.Builds.All()[name]
        if build.shareId then net.Send("BX", build.shareId) end
    end
end

---Who your shares go to changed: take them back everywhere, then send to the new places.
function Share.ScopeChanged()
    if not net then return end
    net.UpdateChannel()
    if not Sharing() then return end
    TakeBack()
    Share.SendAll(true)
end

---Sharing was turned on or off: send everything, or take it all back.
function Share.SharingChanged()
    if not net then return end
    net.UpdateChannel()
    if Sharing() then
        Share.SendAll(true)
    else
        for _, name in ipairs(ns.Sets.Names()) do
            local set = ns.Sets.All()[name]
            if set.shareId then net.Send("SX", set.shareId) end
        end
        for _, name in ipairs(ns.Builds.Names()) do
            local build = ns.Builds.All()[name]
            if build.shareId then net.Send("BX", build.shareId) end
        end
    end
end

-- Receiving shared sets and builds ---------------------------------------------------------------------

local function OnSetHeader(sender, f)
    local id, rev, class, level, talents, count, name = f[1], tonumber(f[2]), f[3], tonumber(f[4]), f[5], tonumber(f[6]), f[7]
    if not (id and rev and CLASSES[class] and count and count <= 19 and name and name ~= "") then return end
    local owner = Owner(sender)
    owner.version, owner.class, owner.level = f[8], class, level
    local set = owner.sets[id]
    if set and (set.rev or 0) > rev then return end
    if not set or set.rev ~= rev then
        -- Newer: start over, keeping nothing from the old revision but its slot in the list.
        set = { rev = rev, items = {} }
        owner.sets[id] = set
    end
    -- Names: letters, numbers, apostrophes and spaces only, even from older copies that allowed more.
    local cleanName = ns.CleanName(name)
    set.name, set.class, set.level, set.count = cleanName ~= "" and cleanName or L["Gear set"], class, level, count
    set.talents = talents ~= "" and talents:match("^[%d%-]+$") and talents:sub(1, 80) or nil
    -- Race and sex, so the models show the sharer's character (older copies don't send them).
    local race, sex = tonumber(f[9]), tonumber(f[10])
    set.race = race and race >= 1 and race <= 200 and math.floor(race) or nil
    set.sex = (sex == 2 or sex == 3) and sex or nil
    local shirt, tabard = tonumber(f[11]), tonumber(f[12])
    set.shirt = shirt and shirt > 0 and math.floor(shirt) or nil
    set.tabard = tabard and tabard > 0 and math.floor(tabard) or nil
    -- Too many sets from one player: forget the oldest.
    if Count(owner.sets) > MAX_SETS then
        local oldestId, oldestRev
        for otherId, other in pairs(owner.sets) do
            if not oldestRev or (other.rev or 0) < oldestRev then oldestId, oldestRev = otherId, other.rev or 0 end
        end
        owner.sets[oldestId] = nil
    end
    Changed()
end

local function OnSetDescription(sender, f)
    local owner = Owners()[sender]
    local set = owner and owner.sets[f[1] or ""]
    if set and set.rev == tonumber(f[2]) then
        set.description = f[3] and f[3] ~= "" and Clean(f[3], 200) or nil
        Changed()
    end
end

---A shared set's professions (SF): "Tailoring:126,Enchanting:114".
local function OnSetProfessions(sender, f)
    local owner = Owners()[sender]
    local set = owner and owner.sets[f[1] or ""]
    if not (set and set.rev == tonumber(f[2])) then return end
    local list = {}
    for profName, level in tostring(f[3] or ""):gmatch("([^,:]+):(%d+)") do
        if #list < 8 then list[#list + 1] = { name = Clean(profName, 30), level = tonumber(level) } end
    end
    set.professions = #list > 0 and list or nil
    Changed()
end

local function OnSetDps(sender, f)
    local owner = Owners()[sender]
    local set = owner and owner.sets[f[1] or ""]
    local value = tonumber(f[3])
    if set and set.rev == tonumber(f[2]) and value and value > 0 and value <= 100000 then
        set.dps = { value = value, source = f[4] == "batch" and "batch" or "typed", duration = tonumber(f[5]),
            fight = f[6] and f[6] ~= "" and Clean(f[6], 40) or nil }
        Changed()
    end
end

local function OnSetItems(sender, f)
    local id, rev = (f[1] or ""):match("^(%w+):(%d+)#%d+$")
    local owner = Owners()[sender]
    local set = owner and id and owner.sets[id]
    if not set or set.rev ~= tonumber(rev) then return end
    ReadItems(f[2], set.items)
    Changed()
end

local function OnSetRemoved(sender, f)
    local owner = Owners()[sender]
    if owner and f[1] and owner.sets[f[1]] then
        owner.sets[f[1]] = nil
        Changed()
    end
end

local function OnBuild(sender, f)
    local id, rev, class, talents, name = f[1], tonumber(f[2]), f[3], f[4], f[5]
    if not (id and rev and CLASSES[class] and talents and talents:match("^[%d%-]+$") and name and name ~= "") then return end
    local owner = Owner(sender)
    owner.version = f[6] or owner.version
    owner.builds = owner.builds or {}
    local build = owner.builds[id]
    if build and (build.rev or 0) > rev then return end
    if not build or build.rev ~= rev then build = { rev = rev } end
    local cleanName = ns.CleanName(name)
    build.class, build.talents, build.name = class, talents:sub(1, 80), cleanName ~= "" and cleanName or L["Talent build"]
    owner.builds[id] = build
    if Count(owner.builds) > MAX_BUILDS then
        local oldestId, oldestRev
        for otherId, other in pairs(owner.builds) do
            if not oldestRev or (other.rev or 0) < oldestRev then oldestId, oldestRev = otherId, other.rev or 0 end
        end
        owner.builds[oldestId] = nil
    end
    Changed()
end

local function OnBuildDescription(sender, f)
    local owner = Owners()[sender]
    local build = owner and owner.builds and owner.builds[f[1] or ""]
    if build and build.rev == tonumber(f[2]) then
        build.description = f[3] and f[3] ~= "" and Clean(f[3], 200) or nil
        Changed()
    end
end

local function OnBuildRemoved(sender, f)
    local owner = Owners()[sender]
    if owner and owner.builds and f[1] and owner.builds[f[1]] then
        owner.builds[f[1]] = nil
        Changed()
    end
end

local function OnCatchUp()
    -- Someone just logged in: send what you share, a little later (and not again for a while).
    if not Sharing() then return end
    C_Timer.After(3 + math.random() * 10, function() Share.SendAll(false) end)
end

-- Putting split messages back together ---------------------------------------------------------------

local function Assemble(key, part, total, chunk)
    part, total = tonumber(part), tonumber(total)
    local entry = partial[key]
    if not (entry and part and total and total <= 10 and part >= 1 and part <= total) then return nil end
    entry.total = total
    entry.parts[part] = chunk or ""
    for i = 1, total do
        if not entry.parts[i] then return nil end
    end
    partial[key] = nil
    return entry, table.concat(entry.parts, ",")
end

-- Chat links ---------------------------------------------------------------------------------------------

local LINK_TYPE = "garrmission:wsgs" -- a link type the game ignores when clicked, so we handle it
local CHAT_EVENTS = {
    "CHAT_MSG_SAY", "CHAT_MSG_YELL", "CHAT_MSG_PARTY", "CHAT_MSG_PARTY_LEADER", "CHAT_MSG_RAID",
    "CHAT_MSG_RAID_LEADER", "CHAT_MSG_INSTANCE_CHAT", "CHAT_MSG_INSTANCE_CHAT_LEADER", "CHAT_MSG_GUILD",
    "CHAT_MSG_OFFICER", "CHAT_MSG_WHISPER", "CHAT_MSG_WHISPER_INFORM", "CHAT_MSG_CHANNEL",
}

---Put [WowSims: name] into the chat box; other Gear Sync players can click it to get the set.
function Share.LinkSet(name)
    linked[name] = GetTime()
    local text = "[WowSims: " .. name .. "]"
    -- Only into an open chat box: opening chat from here would taint it (see ns.ChatInsert).
    ns.ChatInsert(text)
end

local function RequestLink(sender, name)
    if net.IsMe(sender) or sender == ns.PlayerFullName() then
        local set = ns.Sets.All()[name]
        if set and ns.ShowImported then ns.ShowImported({ items = set.items, name = name, plan = set.plan }) end
        return
    end
    linkAsked[sender .. "\t" .. name] = GetTime()
    net.SendTo(sender, "LR", name)
    ns.Print(L["Asking %s for \"%s\"..."]:format(ns.ShortName(sender), name), true)
end

---Sent to us alone: an addon whisper, or a Battle.net friend's message (Core/BNet.lua).
local function Direct(source)
    if net and net.Direct then return net.Direct(source) end
    return source == "WHISPER" or source == "BNET"
end

local function OnLinkRequest(sender, f, source)
    if not Direct(source) then return end
    local name = f[1]
    local when = name and linked[name]
    local set = name and ns.Sets.All()[name]
    if not set or not when or GetTime() - when > LINK_FOR then return end
    local plan = set.plan or {}
    local list = ItemsList(set.items)
    local chunks = Chunks(list)
    net.SendTo(sender, "LH", name, plan.class or "", plan.talents or "", #list, Clean(set.description, 150))
    for i, chunk in ipairs(chunks) do net.SendTo(sender, "LI", name .. "#" .. i, #chunks, chunk) end
end

local function OnLinkHeader(sender, f, source)
    local name = f[1]
    if not Direct(source) or not name then return end
    local asked = linkAsked[sender .. "\t" .. name]
    if not asked or GetTime() - asked > 120 then return end
    partial["L\t" .. sender .. "\t" .. name] = { parts = {}, header = f }
end

local function OnLinkItems(sender, f, source)
    if not Direct(source) then return end
    local name, part = (f[1] or ""):match("^(.*)#(%d+)$")
    if not name then return end
    local entry, joined = Assemble("L\t" .. sender .. "\t" .. name, part, f[2], f[3])
    if not entry then return end
    linkAsked[sender .. "\t" .. name] = nil
    local header = entry.header
    local items = ReadItems(joined)
    if Count(items) == 0 then
        ns.Print(L["That set couldn't be read."], true)
        return
    end
    local plan = { class = CLASSES[header[2] or ""] and header[2] or nil,
        talents = (header[3] or ""):match("^[%d%-]+$") and header[3] ~= "" and header[3] or nil }
    if ns.ShowImported then
        local cleanName = ns.CleanName(name)
        if cleanName == "" then cleanName = L["Gear set"] end
        ns.ShowImported({ items = items, name = L["%s's %s"]:format(ns.ShortName(sender), cleanName), plan = plan,
            description = header[5] ~= "" and header[5] or nil })
    end
end

---Chat filter: turn [WowSims: name] into a link that remembers who sent it.
local function Filter(_, _, message, sender, ...)
    if type(message) ~= "string" or not ns.db or not ns.db.chatLinks then return false end
    if not message:find("[WowSims: ", 1, true) then return false end
    local changed = message:gsub("%[WowSims: ([^%]|:]+)%]", function(name)
        return ("|cff00ccff|H%s:%s:%s|h[WowSims: %s]|h|r"):format(LINK_TYPE, sender, name, name)
    end)
    if changed ~= message then return false, changed, sender, ... end
    return false
end

-- Versions -----------------------------------------------------------------------------------------------

local function NoteVersion(version)
    if notifiedNewer then return end
    if Share.CompareVersions(version, ns.VERSION) > 0 then
        notifiedNewer = true
        Share.newer = version
        ns.Print(L["A newer WoWSims Gear Sync is out: %s (you have %s)."]:format(tostring(version), ns.VERSION), true)
    end
end

local function OnVersion(sender, f)
    if not f[1] then return end
    versions[sender] = f[1]
    if Share.CompareVersions(f[1], Share.newer or ns.VERSION) > 0 then Share.newer = f[1] end
    Changed()
end


---Everyone heard this session: { { name, version } }, newest version first.
function Share.Versions()
    local list = {}
    for name, version in pairs(versions) do table.insert(list, { name = name, version = version }) end
    table.sort(list, function(a, b)
        local c = Share.CompareVersions(a.version, b.version)
        if c ~= 0 then return c > 0 end
        return a.name < b.name
    end)
    return list
end

---The version a player runs, if they've said this session (any form of their name).
function Share.VersionOf(name)
    if not name then return nil end
    local first = name:match("^[^%s%-]+")
    for sender, version in pairs(versions) do
        if sender == name or sender:match("^[^%s%-]+") == first then return version end
    end
end

-- Start -------------------------------------------------------------------------------------------------

local lastGroupVersion = -60
local wasInGroup = false
local function GroupChanged()
    local where = ns.GroupChannel()
    local joined = where ~= nil and not wasInGroup
    wasInGroup = where ~= nil
    if not net or not where then return end
    if joined then SendToNewGroup() end
    if GetTime() - lastGroupVersion < 15 then return end
    lastGroupVersion = GetTime()
    net.onlyTo = where
    net.Send("V", ns.VERSION)
    net.onlyTo = nil
end

ns.OnReady(function()
    local db = ns.db
    if db.share == nil then db.share = true end
    if db.finder == nil then db.finder = true end
    if db.shareTo == nil then db.shareTo = "everyone" end
    if db.chatLinks == nil then db.chatLinks = true end
    if db.shareBNet == nil then db.shareBNet = true end
    db.versionNotify = nil -- the newer-version note is always on now (the setting is gone)
    Prune()

    local Net = MortarStack and MortarStack:Has("Net") and MortarStack:Get("Net")
    if not Net then return end
    net = Net.New({
        prefix = "WSGearSync",
        channel = CHANNEL,
        -- The hidden channel: to find what others share, or to share with everyone.
        channelOn = function() return db.finder or (db.share and Share.Scope() == "everyone") end,
        safely = ns.Safely,
        quietly = function(label, fn, ...) return pcall(fn, ...) end,
        print = function(text) ns.Print(text, true) end,
        priorities = { V = 1, LR = 1, LH = 2, LI = 2, SQ = 2 },
        versionText = function() return ns.VERSION end,
        onVersion = NoteVersion,
        -- Battle.net friends (MortarStack Net's relay): what goes to everyone also goes to online
        -- friends on your faction in this game, any realm; answers to them go back that way.
        bnet = function() return db.share and db.shareBNet ~= false and Share.Scope() == "everyone" end,
        -- Battle.net friends on either faction (he said it's fine: they can already whisper across).
        bnetAnyFaction = true,
        myNames = function() return { ns.PlayerFullName(), (UnitName("player")) } end,
        -- Our own shared sets coming back (the sender name can look different on Forever): by ID.
        isSelfEcho = function(kind, fields)
            local id = fields[1]
            if kind == "SI" then id = (id or ""):match("^(%w+):") end
            if not id or not (kind == "SH" or kind == "SD" or kind == "SF" or kind == "SP" or kind == "SI" or kind == "SX") and not (kind == "BH" or kind == "BD" or kind == "BX") then
                return false
            end
            local list = (kind:sub(1, 1) == "S") and ns.Sets.All() or ns.Builds.All()
            for _, entry in pairs(list) do
                if entry.shareId == id then return true end
            end
            return false
        end,
        onReady = function()
            -- The channel can take a while after login (the game's own channels come first), and
            -- messages with nowhere to go are dropped: wait for it (a minute at most).
            local tries = 0
            local function Hello()
                local wanted = db.finder or (db.share and Share.Scope() == "everyone")
                if wanted and GetChannelName and GetChannelName(CHANNEL) == 0 and tries < 12 then
                    tries = tries + 1
                    C_Timer.After(5, Hello)
                    return
                end
                net.Send("V", ns.VERSION)
                if db.finder then net.Send("SQ", ns.VERSION) end
                Share.SendAll(true)
            end
            Hello()
        end,
    })
    Share.net = net
    net.Handle("SH", OnSetHeader)
    net.Handle("SD", OnSetDescription)
    net.Handle("SF", OnSetProfessions)
    net.Handle("SP", OnSetDps)
    net.Handle("SI", OnSetItems)
    net.Handle("SX", OnSetRemoved)
    net.Handle("BH", OnBuild)
    net.Handle("BD", OnBuildDescription)
    net.Handle("BX", OnBuildRemoved)
    net.Handle("SQ", OnCatchUp)
    net.Handle("LR", OnLinkRequest)
    net.Handle("LH", OnLinkHeader)
    net.Handle("LI", OnLinkItems)
    net.Handle("V", OnVersion)
    net.Start()

    if ChatFrame_AddMessageEventFilter then
        for _, event in ipairs(CHAT_EVENTS) do pcall(ChatFrame_AddMessageEventFilter, event, Filter) end
    end
    if hooksecurefunc and SetItemRef then
        hooksecurefunc("SetItemRef", function(link)
            if type(link) ~= "string" or link:sub(1, #LINK_TYPE + 1) ~= LINK_TYPE .. ":" then return end
            local sender, name = link:sub(#LINK_TYPE + 2):match("^([^:]+):(.+)$")
            if sender and name and db.chatLinks then ns.Safely("link", RequestLink, sender, name) end
        end)
    end
end)

ns.On("GROUP_ROSTER_UPDATE", function()
    GroupChanged()
    Changed()
end)

-- For the test harness.
Share.Filter = Filter
Share.ReadItems = ReadItems
