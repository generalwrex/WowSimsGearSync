-- The "Still need" window: what's left to match a plan (items you don't have, enchants and gems the
-- plan has that yours don't). Shift-click a line to link the item; Copy shows it as plain text.

local _, ns = ...
local L = ns.L
local W = ns.W

local WIDTH, HEIGHT = 420, 360
local ROW_H = 18
local frame, child, rows, copyArea, copyEdit, listBox, title
local current -- { rows, name }
local waiting = {}

---A link for an item ID, or a gray placeholder while the game loads it (the window redraws then).
local function ItemLink(id)
    local getInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    local _, link = getInfo(id)
    if link then return link end
    if not waiting[id] and Item and Item.CreateFromItemID then
        waiting[id] = true
        Item:CreateFromItemID(id):ContinueOnItemLoad(function()
            waiting[id] = nil
            if frame and frame:IsShown() then C_Timer.After(0.2, function() ns.ShowStillNeed() end) end
        end)
    end
    return "|cff9d9d9d[" .. L["item %d"]:format(id) .. "]|r"
end

local function Lines(entries)
    local lines = {}
    for _, entry in ipairs(entries) do
        local slot = "|cffffd100" .. ns.SlotName(entry.slotId) .. ":|r "
        local itemLink = (entry.link and entry.link:find("|H")) and entry.link or ItemLink(entry.id)
        local text
        if entry.kind == "item" then
            text = slot .. itemLink .. "  |cffff8040" .. L["get it"] .. "|r"
        elseif entry.kind == "enchant" then
            text = slot .. itemLink .. "  |cffffd100" ..
                (entry.had and L["has a different enchant than the plan"] or L["needs the plan's enchant"]) .. "|r"
        else
            local gems = {}
            for _, gem in ipairs(entry.gems) do table.insert(gems, ItemLink(gem)) end
            text = slot .. itemLink .. "  |cffffd100" .. L["needs gems:"] .. "|r " .. table.concat(gems, " ")
        end
        table.insert(lines, { text = text, link = itemLink })
    end
    return lines
end

local function Plain(text)
    return (text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|H.-|h(.-)|h", "%1"))
end

local function Create()
    frame = CreateFrame("Frame", "WowSimsGearSyncNeedFrame", UIParent, "BackdropTemplate")
    frame:SetSize(WIDTH, HEIGHT)
    frame:SetPoint("CENTER", 0, 40)
    frame:SetFrameStrata("DIALOG")
    frame:SetBackdrop(W.BACKDROP)
    frame:SetBackdropColor(0.04, 0.04, 0.05, 0.97)
    frame:SetBackdropBorderColor(0.45, 0.45, 0.5, 1)
    frame:EnableMouse(true)
    frame:SetMovable(true)
    frame:SetClampedToScreen(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
    table.insert(UISpecialFrames, "WowSimsGearSyncNeedFrame")

    title = W.Text(frame, "GameFontNormal")
    title:SetPoint("TOPLEFT", 14, -12)
    title:SetWidth(WIDTH - 50)
    local close = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", 0, 0)

    listBox = W.Box(frame)
    listBox:SetPoint("TOPLEFT", 12, -34)
    listBox:SetPoint("BOTTOMRIGHT", -12, 64)
    local scroll = CreateFrame("ScrollFrame", nil, listBox, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 6, -6)
    scroll:SetPoint("BOTTOMRIGHT", -26, 6)
    child = CreateFrame("Frame", nil, scroll)
    child:SetSize(WIDTH - 24 - 32, 10)
    scroll:SetScrollChild(child)
    rows = {}

    copyArea, copyEdit = W.TextArea(frame, WIDTH - 24, HEIGHT - 34 - 64)
    copyArea:SetPoint("TOPLEFT", 12, -34)
    copyArea:Hide()

    local hint = W.Text(frame, "GameFontDisableSmall",
        L["Shift-click a line to link the item. This only compares with the plan; wowsims.com decides what's best."])
    hint:SetPoint("BOTTOMLEFT", 14, 40)
    hint:SetWidth(WIDTH - 28)

    local copy = W.Button(frame, L["Copy as text"], 130)
    copy:SetPoint("BOTTOMLEFT", 12, 12)
    copy:SetScript("OnClick", function()
        if copyArea:IsShown() then
            copyArea:Hide()
            listBox:Show()
        else
            listBox:Hide()
            copyArea:Show()
            copyEdit:SetFocus()
            copyEdit:HighlightText()
        end
    end)
end

local function Fill()
    local entries = ns.StillNeed(current.rows)
    title:SetText(L["Still need for \"%s\" (%d)"]:format(current.name, #entries))
    local lines = Lines(entries)
    if #lines == 0 then
        lines = { { text = "|cff1eff00" .. L["Nothing left: you have every item, enchanted and gemmed like the plan."] .. "|r" } }
    end
    local plain = {}
    for i, line in ipairs(lines) do
        local row = rows[i]
        if not row then
            row = CreateFrame("Button", nil, child)
            row:SetSize(WIDTH - 24 - 32, ROW_H)
            row:SetPoint("TOPLEFT", 0, -(i - 1) * ROW_H)
            row.text = W.Text(row, "GameFontHighlightSmall")
            row.text:SetPoint("LEFT", 4, 0)
            row.text:SetPoint("RIGHT", -4, 0)
            row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
            row:SetScript("OnEnter", function(self)
                local hyperlink = self.link and self.link:match("|H(item:[^|]+)|h")
                if not hyperlink then return end
                GameTooltip:SetOwner(self, "ANCHOR_CURSOR")
                GameTooltip:SetHyperlink(hyperlink)
                GameTooltip:Show()
            end)
            row:SetScript("OnLeave", function() GameTooltip:Hide() end)
            row:SetScript("OnClick", function(self)
                if self.link and IsShiftKeyDown() and ChatEdit_InsertLink then ChatEdit_InsertLink(self.link) end
            end)
            rows[i] = row
        end
        row.link = line.link
        row.text:SetText(line.text)
        row:Show()
        table.insert(plain, Plain(line.text))
    end
    for i = #lines + 1, #rows do rows[i]:Hide() end
    child:SetHeight(math.max(10, #lines * ROW_H))
    copyEdit:SetText(table.concat(plain, "\n"))
end

---Show what's left to match a plan.
---@param rows table[]|nil from ns.MatchItems; nil redraws the last one
---@param name string|nil
function ns.ShowStillNeed(matchRows, name)
    if matchRows then current = { rows = matchRows, name = name or "" } end
    if not current then return end
    if not frame then Create() end
    copyArea:Hide()
    listBox:Show()
    frame:Show()
    ns.Safely("still need", Fill)
end
