-- The comments window for a shared gear set: everyone's comments (oldest first), a box to write
-- yours, and Delete on the ones you may remove (all of them on your own set, your own elsewhere).

local _, ns = ...
local L = ns.L
local W = ns.W

local WIDTH, HEIGHT = 440, 420
local frame, child, rows, box, post, count
local current -- { owner, setId, name, set = function() return the set end }

local function Refresh()
    if not frame or not frame:IsShown() or not current then return end
    local set = current.set()
    local list = ns.Comments.List(set)
    frame:SetTitle(L["Comments on \"%s\""]:format(current.name))
    count:SetText(#list == 0 and ("|cff9d9d9d" .. L["No comments yet. Be the first."] .. "|r")
        or L["%d comments"]:format(#list))
    local y = 0
    for i, c in ipairs(list) do
        local row = rows[i]
        if not row then
            row = CreateFrame("Frame", nil, child)
            row:SetWidth(WIDTH - 36 - 32)
            row.head = W.Text(row, "GameFontNormalSmall")
            row.head:SetPoint("TOPLEFT", 4, -2)
            row.text = W.Text(row, "GameFontHighlightSmall")
            row.text:SetPoint("TOPLEFT", 4, -16)
            row.text:SetWidth(WIDTH - 36 - 32 - 60)
            row.text:SetWordWrap(true)
            row.delete = W.Button(row, L["Delete"], 52)
            row.delete:SetHeight(18)
            row.delete:SetPoint("TOPRIGHT", -2, -2)
            row.line = row:CreateTexture(nil, "BACKGROUND")
            row.line:SetPoint("BOTTOMLEFT", 2, 0)
            row.line:SetPoint("BOTTOMRIGHT", -2, 0)
            row.line:SetHeight(1)
            row.line:SetColorTexture(1, 1, 1, 0.08)
            rows[i] = row
        end
        row.head:SetText(("%s  |cff9d9d9d%s|r"):format(ns.ShortName(c.author or "?"), ns.Ago(c.at)))
        row.text:SetText(c.text)
        local height = 22 + math.max(12, row.text:GetStringHeight() or 12)
        row:SetHeight(height)
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", 0, -y)
        y = y + height + 2
        row.delete:SetShown(ns.Comments.CanDelete(current.owner, c))
        row.delete:SetScript("OnClick", function()
            ns.Safely("delete comment", ns.Comments.Delete, current.owner, current.setId, c.cid)
        end)
        row:Show()
    end
    for i = #list + 1, #rows do rows[i]:Hide() end
    child:SetHeight(math.max(10, y))
end
ns.RefreshComments = Refresh

local function Post()
    if not current then return end
    local ok, why = ns.Comments.Post(current.owner, current.setId, box:GetText())
    if ok then
        box:SetText("")
        box:ClearFocus()
    else
        ns.Print(why, true)
    end
end

local function Create()
    frame = W.Window("WowSimsGearSyncCommentsFrame", WIDTH, HEIGHT, "DIALOG", true)
    frame:ClearAllPoints()
    frame:SetPoint("CENTER", 60, 20)
    frame:SetStatus(L["Comments go along with the set: everyone who sees the set sees them."])
    count = W.Text(frame, "GameFontHighlightSmall")
    count:SetPoint("TOPLEFT", 20, -30)
    local list = W.Box(frame)
    list:SetPoint("TOPLEFT", 18, -46)
    list:SetPoint("BOTTOMRIGHT", -18, 70)
    local scroll = CreateFrame("ScrollFrame", nil, list, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 6, -6)
    scroll:SetPoint("BOTTOMRIGHT", -26, 6)
    child = CreateFrame("Frame", nil, scroll)
    child:SetSize(WIDTH - 36 - 32, 10)
    scroll:SetScrollChild(child)
    rows = {}
    box = W.EditBox(frame, WIDTH - 36 - 96)
    box:SetPoint("BOTTOMLEFT", 24, 40)
    box:SetMaxLetters(200)
    box:SetScript("OnEnterPressed", Post)
    post = W.Button(frame, L["Post"], 84, Post)
    post:SetPoint("BOTTOMRIGHT", -18, 38)
end

---Open the comments of a set.
---@param owner string the set's owner as the Gear Finder knows them (you: your full name)
---@param setId string|nil the set's share ID (nil: never shared yet)
---@param name string the set's name
---@param getSet fun(): table the set (looked up again on each refresh)
function ns.ShowComments(owner, setId, name, getSet)
    if not setId then
        ns.Print(L["Share the set first: comments go along with shared sets."], true)
        return
    end
    if not frame then Create() end
    current = { owner = owner, setId = setId, name = name, set = getSet }
    frame:Show()
    ns.Safely("comments", Refresh)
end
