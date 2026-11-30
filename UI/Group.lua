-- The Group tab: who in your group has Gear Sync (and which version), and asking your group or
-- guild for everyone's gear and talents. What they send lands in the Inspect tab, from anywhere,
-- no inspect range needed. You answer only if "Send my gear when my group or guild asks" is on.

local _, ns = ...
local L = ns.L
local W = ns.W

local ROW_H = 30

local function ClassColored(name, class)
    local color = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
    if color and color.colorStr then return "|c" .. color.colorStr .. name .. "|r" end
    return name
end

---Group members without you: { name, unit, class, level }.
local function Members()
    local members = {}
    local count = GetNumGroupMembers and GetNumGroupMembers() or 0
    local raid = IsInRaid and IsInRaid()
    local last = raid and count or count - 1
    for i = 1, last do
        local unit = (raid and "raid" or "party") .. i
        if UnitExists(unit) and not UnitIsUnit(unit, "player") then
            local first, surname = UnitName(unit)
            local name = (surname and surname ~= "") and (first .. " " .. surname) or first
            if name then
                table.insert(members, { name = name, unit = unit, class = select(2, UnitClass(unit)), level = UnitLevel(unit) })
            end
        end
    end
    table.sort(members, function(a, b) return a.name < b.name end)
    return members
end

local function SentAt(name)
    for _, entry in ipairs(ns.Table(ns.db, "inspects")) do
        if entry.source == "group" and (entry.name == name or entry.name:match("^%S+") == name:match("^%S+")) then
            return entry.at
        end
    end
end

function ns.CreateGroupPage(page, size)
    local leftW, rightX, height = size.leftWidth, size.rightX, size.height

    local askGroup = W.Button(page, L["Ask my group"], leftW, function() ns.Share.AskGroup() end)
    askGroup:SetPoint("TOPLEFT", 0, 0)
    local askGuild = W.Button(page, L["Ask my guild"], leftW, function() ns.Share.AskGroup("GUILD") end)
    askGuild:SetPoint("TOPLEFT", 0, -28)
    local hint = W.Text(page, "GameFontDisableSmall",
        L["Everyone with Gear Sync who allows it sends you their gear and talents, from anywhere. They show up on the Inspect tab."])
    hint:SetPoint("TOPLEFT", 0, -58)
    hint:SetWidth(leftW)
    local whoButton = W.Button(page, L["Who has Gear Sync?"], leftW, function()
        ns.Share.WhoHas()
        C_Timer.After(3, function() if page:IsShown() then page.Refresh() end end)
    end)
    whoButton:SetPoint("TOPLEFT", 0, -120)
    local inspectButton = W.Button(page, L["Open the Inspect tab"], leftW, function() ns.Toggle("inspect") end)
    inspectButton:SetPoint("TOPLEFT", 0, -148)

    local shareCheck = W.Check(page, L["Send my gear when asked"], function() return ns.db.shareGear end,
        function(value) ns.db.shareGear = value end)
    shareCheck:SetPoint("TOPLEFT", 0, -184)
    local shareNote = W.Text(page, "GameFontDisableSmall", L["Only your group or guild can ask, and only what you wear is sent."])
    shareNote:SetPoint("TOPLEFT", 0, -210)
    shareNote:SetWidth(leftW)

    local title = W.Text(page, "GameFontNormal")
    title:SetPoint("TOPLEFT", rightX, 0)
    local box = W.Box(page)
    box:SetPoint("TOPLEFT", rightX, -18)
    box:SetSize(size.width - rightX, height - 18)
    local scroll = CreateFrame("ScrollFrame", nil, box, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 6, -6)
    scroll:SetPoint("BOTTOMRIGHT", -26, 6)
    local child = CreateFrame("Frame", nil, scroll)
    child:SetSize(size.width - rightX - 32, 10)
    scroll:SetScrollChild(child)
    local empty = W.Text(box, "GameFontDisable", L["Join a group to see who has Gear Sync."])
    empty:SetPoint("TOPLEFT", 10, -10)
    empty:SetWidth(size.width - rightX - 20)
    local rows = {}

    function page.Refresh()
        local members = Members()
        title:SetText(L["Your group (%d)"]:format(#members))
        for i, member in ipairs(members) do
            local row = rows[i]
            if not row then
                row = CreateFrame("Button", nil, child)
                row:SetSize(size.width - rightX - 32, ROW_H)
                row:SetPoint("TOPLEFT", 0, -(i - 1) * ROW_H)
                row.name = W.Text(row, "GameFontHighlight")
                row.name:SetPoint("TOPLEFT", 6, -2)
                row.status = W.Text(row, "GameFontHighlightSmall")
                row.status:SetPoint("TOPLEFT", 6, -16)
                row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
                row:SetScript("OnClick", function(self)
                    if self.sent and ns.SelectInspect(self.member) then ns.Toggle("inspect") end
                end)
                rows[i] = row
            end
            row.member = member.name
            row.name:SetText(ClassColored(member.name, member.class) .. "  |cff9d9d9d" .. (member.level or "") .. "|r")
            local sent = SentAt(member.name)
            local version = ns.Share.VersionOf(member.name)
            row.sent = sent ~= nil
            if sent then
                row.status:SetText("|cff1eff00" .. L["Gear received %s"]:format(ns.Ago(sent)) .. "|r  |cff9d9d9d" .. L["click to see it"] .. "|r")
            elseif version then
                local newer = ns.Share.CompareVersions(version, ns.VERSION)
                local color = newer > 0 and "|cff1eff00" or (newer < 0 and "|cff9d9d9d" or "|cffffd100")
                row.status:SetText(color .. L["Gear Sync %s"]:format(version) .. "|r")
            else
                row.status:SetText("|cff9d9d9d" .. L["No Gear Sync seen"] .. "|r")
            end
            row:Show()
        end
        for i = #members + 1, #rows do rows[i]:Hide() end
        child:SetHeight(math.max(10, #members * ROW_H))
        empty:SetShown(#members == 0)
        local inGroup = ns.GroupChannel() ~= nil
        askGroup:SetEnabled(inGroup)
        whoButton:SetEnabled(inGroup)
        askGuild:SetEnabled(IsInGuild and IsInGuild() or false)
    end
end
