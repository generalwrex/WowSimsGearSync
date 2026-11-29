-- Gear set links in chat: "Link" on a set puts [WowSims: Set Name] in the chat box. For other
-- Gear Sync users that text becomes a link; clicking it whispers the sender's addon for the set,
-- which opens in their "From wowsims.com" tab. Players without the addon just see the text.
--
-- Addon messages (prefix "WSGearSync"), whispered, so they stay on your own faction:
--   R <tab> set name                                  asks for a set (answered only if linked in the last hour)
--   S <tab> part <tab> parts <tab> set name <tab> data  the set, split into parts
-- data = "slot:id:enchant:gem.gem;slot:id:..." (numbers only).

local _, ns = ...
local L = ns.L

local PREFIX = "WSGearSync"
local LINK_TYPE = "garrmission:wsgs" -- a link type the game ignores when clicked, so we handle it
local SHARE_FOR = 3600               -- seconds a linked set can be asked for
local ANSWER_WINDOW = 60             -- seconds we wait for a set we asked for
local ANSWER_GAP = 10                -- seconds between answers to the same player
local CHUNK = 180                    -- data characters per message (messages max out at 255)

local linked = {}   -- [set name] = time we linked it
local asked = {}    -- [sender \t set name] = time we asked
local answered = {} -- [sender] = time we last answered
local incoming = {} -- [sender \t set name] = { parts = {}, total }

local CHAT_EVENTS = {
    "CHAT_MSG_SAY", "CHAT_MSG_YELL", "CHAT_MSG_PARTY", "CHAT_MSG_PARTY_LEADER", "CHAT_MSG_RAID",
    "CHAT_MSG_RAID_LEADER", "CHAT_MSG_INSTANCE_CHAT", "CHAT_MSG_INSTANCE_CHAT_LEADER", "CHAT_MSG_GUILD",
    "CHAT_MSG_OFFICER", "CHAT_MSG_WHISPER", "CHAT_MSG_WHISPER_INFORM", "CHAT_MSG_CHANNEL",
}

local function Encode(items)
    local parts = {}
    for _, slotId in ipairs(ns.SLOTS) do
        local item = items[slotId]
        if item and item.id then
            table.insert(parts, ("%d:%d:%d:%s"):format(slotId, item.id, item.enchant or 0,
                table.concat(item.gems or {}, ".")))
        end
    end
    return table.concat(parts, ";")
end

local function Decode(data)
    local items, count = {}, 0
    for slot, id, enchant, gems in data:gmatch("(%d+):(%d+):(%d+):([%d%.]*)") do
        slot, id, enchant = tonumber(slot), tonumber(id), tonumber(enchant)
        local gemList = {}
        for gem in gems:gmatch("%d+") do table.insert(gemList, tonumber(gem)) end
        if slot and id and id > 0 then
            items[slot] = { id = id, enchant = enchant > 0 and enchant or nil, gems = #gemList > 0 and gemList or nil }
            count = count + 1
        end
    end
    return items, count
end

local function Send(message, target)
    if not (C_ChatInfo and C_ChatInfo.SendAddonMessage) then return false end
    return (pcall(C_ChatInfo.SendAddonMessage, PREFIX, message, "WHISPER", target))
end

local function ShortName(name)
    return (Ambiguate and Ambiguate(name, "short")) or name
end

local function IsMe(name)
    local me = UnitName("player")
    return name == me or ShortName(name) == me or name:match("^[^%-]+") == me
end

---Put [WowSims: name] into the chat box.
function ns.LinkSet(name)
    linked[name] = GetTime()
    local text = "[WowSims: " .. name .. "]"
    local editBox = ChatEdit_GetActiveWindow and ChatEdit_GetActiveWindow()
    if editBox then
        editBox:Insert(text)
    elseif ChatFrame_OpenChat then
        ChatFrame_OpenChat(text)
    end
end

local function Request(sender, name)
    if IsMe(sender) then
        -- Our own link: show the set straight away.
        local set = ns.Sets.All()[name]
        if set and ns.ShowImported then ns.ShowImported({ items = set.items, name = name }) end
        return
    end
    asked[sender .. "\t" .. name] = GetTime()
    if Send("R\t" .. name, sender) then
        ns.Print(L["Asking %s for \"%s\"..."]:format(ShortName(sender), name), true)
    end
end

local function OnMessage(_, prefix, message, channel, sender)
    if prefix ~= PREFIX or channel ~= "WHISPER" or type(message) ~= "string" then return end
    local kind, rest = message:match("^(%a)\t(.*)$")
    if kind == "R" then
        local name = rest
        local when = linked[name]
        if not when or GetTime() - when > SHARE_FOR then return end
        if answered[sender] and GetTime() - answered[sender] < ANSWER_GAP then return end
        local set = ns.Sets.All()[name]
        if not set then return end
        answered[sender] = GetTime()
        local data = Encode(set.items)
        local total = math.max(1, math.ceil(#data / CHUNK))
        for i = 1, total do
            Send(("S\t%d\t%d\t%s\t%s"):format(i, total, name, data:sub((i - 1) * CHUNK + 1, i * CHUNK)), sender)
        end
    elseif kind == "S" then
        local part, total, name, data = rest:match("^(%d+)\t(%d+)\t([^\t]+)\t(.*)$")
        part, total = tonumber(part), tonumber(total)
        if not (part and total and name) or total > 20 then return end
        local key = sender .. "\t" .. name
        if not asked[key] or GetTime() - asked[key] > ANSWER_WINDOW then return end
        local entry = incoming[key] or { parts = {}, total = total }
        incoming[key] = entry
        entry.parts[part] = data
        for i = 1, entry.total do
            if not entry.parts[i] then return end
        end
        incoming[key], asked[key] = nil, nil
        local items, count = Decode(table.concat(entry.parts))
        if count == 0 then
            ns.Print(L["That set couldn't be read."], true)
            return
        end
        if ns.ShowImported then
            ns.ShowImported({ items = items, name = L["%s's %s"]:format(ShortName(sender), name) })
        end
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

ns.OnReady(function()
    if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then
        C_ChatInfo.RegisterAddonMessagePrefix(PREFIX)
    end
    ns.On("CHAT_MSG_ADDON", OnMessage)
    if ChatFrame_AddMessageEventFilter then
        for _, event in ipairs(CHAT_EVENTS) do pcall(ChatFrame_AddMessageEventFilter, event, Filter) end
    end
    if SetItemRef then
        hooksecurefunc("SetItemRef", function(link)
            if type(link) ~= "string" or link:sub(1, #LINK_TYPE + 1) ~= LINK_TYPE .. ":" then return end
            local sender, name = link:sub(#LINK_TYPE + 2):match("^([^:]+):(.+)$")
            if sender and name and ns.db.chatLinks then ns.Safely("link", Request, sender, name) end
        end)
    end
end)

-- For the test harness.
ns.LinkCodec = { Encode = Encode, Decode = Decode, OnMessage = OnMessage, Filter = Filter }
