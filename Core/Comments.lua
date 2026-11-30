-- Comments on shared gear sets. Anyone can comment on a set they see in the Gear Finder; the set's
-- owner keeps the comments on their set and sends them again with it (so people who log in later
-- get them through the usual catch-up), and can delete any of them. Authors can delete their own.
-- Comments stay on your faction like the sets, and ignored players' comments are left out.
--
-- Messages (on Gear Sync's net, Core/Share.lua; the comment ID goes first so the send queue never
-- folds two comments into one):
--   SC|cid|owner|setId|at|text           a new comment, from its author
--   SM|cid|setId|at|author|text          a comment the set's owner sends (again) with the set
--   SR|cid|owner|setId                   a comment deleted (by the owner or the author)
--
-- Stored on the set: comments = { [cid] = { author, text, at } }, the newest 30 kept.

local _, ns = ...
local L = ns.L

local Comments = {}
ns.Comments = Comments

local KEEP = 30
local MAX_TEXT = 200
local POST_GAP = 10 -- seconds between your own comments

local lastPost = -POST_GAP

local function Clean(text, max)
    text = tostring(text or ""):gsub("[%c]", " ")
    return strtrim(text):sub(1, max)
end

local function Ignored(name)
    if not (C_FriendList and C_FriendList.IsIgnored) then return false end
    local ok, ignored = pcall(C_FriendList.IsIgnored, ns.ShortName(name))
    return ok and ignored and true or false
end

---Keep only the newest comments.
local function Trim(list)
    local ids = {}
    for cid in pairs(list) do table.insert(ids, cid) end
    if #ids <= KEEP then return end
    table.sort(ids, function(a, b) return (list[a].at or 0) > (list[b].at or 0) end)
    for i = KEEP + 1, #ids do list[ids[i]] = nil end
end

---Comments of a set as a list, oldest first, ignored players left out.
function Comments.List(set)
    local list = {}
    for cid, c in pairs(set and set.comments or {}) do
        if not Ignored(c.author or "") then table.insert(list, { cid = cid, author = c.author, text = c.text, at = c.at }) end
    end
    table.sort(list, function(a, b) return (a.at or 0) < (b.at or 0) end)
    return list
end

function Comments.Count(set)
    return #Comments.List(set)
end

---Your own set with this share ID.
local function MySet(setId)
    for name, set in pairs(ns.Sets.All()) do
        if set.shareId == setId then return set, name end
    end
end

---A shared set, by its owner (as their messages name them) and ID, this faction's.
local function SharedSet(owner, setId)
    local entry = ns.Share.Owners()[owner or ""]
    return entry and entry.sets and entry.sets[setId or ""]
end

local function IsMe(name)
    local net = ns.Share.net
    return name == ns.PlayerFullName() or (net and net.IsMe(name)) or false
end

---The set a comment is about: someone else's shared set, or one of yours (others name you the way
---the game showed them your messages, which may not match your full name, so your sets are found
---by their share ID).
local function TargetSet(owner, setId)
    local shared = not IsMe(owner) and SharedSet(owner, setId)
    if shared then return shared end
    return (MySet(setId))
end

local function Store(set, cid, author, text, at)
    if not set or not cid or text == "" then return false end
    set.comments = set.comments or {}
    if set.comments[cid] then return false end
    set.comments[cid] = { author = author, text = text, at = at or time() }
    Trim(set.comments)
    return true
end

local function Changed()
    if ns.RefreshWindow then ns.RefreshWindow() end
    if ns.RefreshComments then ns.RefreshComments() end
end

---Post a comment on someone's shared set (owner = as the Gear Finder knows them) or on your own.
---@return boolean ok, string|nil why not
function Comments.Post(owner, setId, text)
    local net = ns.Share.net
    if not net then return false, L["Gear Sync's messages aren't running."] end
    text = Clean(text, MAX_TEXT)
    if text == "" then return false, L["Write something first."] end
    if GetTime() - lastPost < POST_GAP then return false, L["Wait a few seconds between comments."] end
    lastPost = GetTime()
    local cid = ("%06x"):format(math.random(0, 0xFFFFFF))
    local at = time()
    local me = ns.PlayerFullName()
    if IsMe(owner) then
        -- On your own set: sent the way the owner sends comments again (others know the set by the
        -- name the game gives your messages, not by your full name).
        Store(MySet(setId), cid, me, text, at)
        net.Send("SM", cid, setId, at, me, text)
    else
        Store(SharedSet(owner, setId), cid, me, text, at)
        net.Send("SC", cid, owner, setId, at, text)
    end
    Changed()
    return true
end

---Delete a comment: the set's owner can delete any, an author their own.
function Comments.Delete(owner, setId, cid)
    local mine = IsMe(owner)
    local set = mine and MySet(setId) or SharedSet(owner, setId)
    local c = set and set.comments and set.comments[cid]
    if not c then return false end
    if not mine and not IsMe(c.author or "") then return false end
    set.comments[cid] = nil
    local net = ns.Share.net
    if net then net.Send("SR", cid, owner, setId) end
    Changed()
    return true
end

---Whether you may delete a comment (your set, or your comment).
function Comments.CanDelete(owner, comment)
    return IsMe(owner) or IsMe(comment.author or "")
end

---The owner sends their set's comments again (with the set; Core/Share.lua calls this).
function Comments.SendFor(set)
    local net = ns.Share.net
    if not net or not set.shareId then return end
    for cid, c in pairs(set.comments or {}) do
        net.Send("SM", cid, set.shareId, c.at or 0, c.author or "", c.text or "")
    end
end

-- Receiving --------------------------------------------------------------------------------------------

local function OnComment(sender, f)
    local cid, owner, setId, at, text = f[1], f[2], f[3], tonumber(f[4]), Clean(f[5], MAX_TEXT)
    if not (cid and cid:match("^%x+$") and owner and setId and text ~= "") or Ignored(sender) then return end
    if Store(TargetSet(owner, setId), cid, sender, text, at) then Changed() end
end

local function OnRelayed(sender, f)
    -- Only the set's owner sends its comments (again): the set is under the sender.
    local cid, setId, at, author, text = f[1], f[2], tonumber(f[3]), f[4], Clean(f[5], MAX_TEXT)
    if not (cid and cid:match("^%x+$") and setId and author and author ~= "" and text ~= "") or Ignored(author) then return end
    if Store(SharedSet(sender, setId), cid, author, text, at) then Changed() end
end

local function OnRemoved(sender, f)
    local cid, owner, setId = f[1], f[2], f[3]
    if not (cid and owner and setId) then return end
    -- The set's owner deletes with themselves as the owner (their set is under their sender name).
    local own = SharedSet(sender, setId)
    if own and own.comments and own.comments[cid] then
        own.comments[cid] = nil
        Changed()
        return
    end
    -- Otherwise only the comment's author.
    local set = TargetSet(owner, setId)
    local c = set and set.comments and set.comments[cid]
    if c and (sender == c.author or ns.ShortName(sender) == ns.ShortName(c.author or "")) then
        set.comments[cid] = nil
        Changed()
    end
end

ns.OnReady(function()
    local net = ns.Share and ns.Share.net
    if not net then return end
    net.Handle("SC", OnComment)
    net.Handle("SM", OnRelayed)
    net.Handle("SR", OnRemoved)
end)
