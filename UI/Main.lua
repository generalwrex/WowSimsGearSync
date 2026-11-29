-- The WoWSims Gear Sync window: Gear Sets, From wowsims.com, Settings. Also the slash commands and
-- the button on the character window.

local ADDON, ns = ...
local L = ns.L
local W = ns.W
local Sets = ns.Sets

local WIDTH, HEIGHT = 640, 550
local PAGE_H = HEIGHT - 64 - 12
local LEFT_W = 200
local RIGHT_X = 224

local frame
local tabs, pages = {}, {}
local current = "sets"
local selectedSet
local imported -- last read paste or received link: { items, name }

local function Refresh()
    if not frame or not frame:IsShown() then return end
    local page = pages[current]
    if page and page.Refresh then ns.Safely("refresh", page.Refresh) end
end
ns.RefreshWindow = Refresh

local function SummaryText(rows)
    if #rows == 0 then return "" end
    local worn, bags, bank, missing = ns.CountRows(rows)
    local parts = {
        ("|cff1eff00%d|r %s"):format(worn, L["worn"]),
        ("|cffffd100%d|r %s"):format(bags, L["in your bags"]),
    }
    if bank > 0 then table.insert(parts, ("|cff66b3ff%d|r %s"):format(bank, L["in your bank"])) end
    table.insert(parts, ("|cffff4040%d|r %s"):format(missing, L["not found"]))
    local text = table.concat(parts, ",  ")
    if not ns.bankOpen then
        local snapshot = ns.db.bank[ns.CharacterKey()]
        if not snapshot then
            text = text .. "\n|cff9d9d9d" .. L["Open your bank once so the bank counts too."] .. "|r"
        elseif ns.db.bankMemory and bank > 0 then
            text = text .. "\n|cff9d9d9d" .. L["Bank as of your last visit."] .. "|r"
        end
    end
    return text
end

local function WornRows()
    local items = {}
    for _, slotId in ipairs(ns.SLOTS) do
        local link = GetInventoryItemLink("player", slotId)
        if link then items[slotId] = { id = ns.ItemId(link), link = link } end
    end
    return ns.MatchItems(items)
end

local function SimTooltip(button)
    button:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(L["Sim it"])
        GameTooltip:AddLine(L["Puts the gear on, then opens the WowSims exporter with it, ready to paste into wowsims.com."], 1, 1, 1, true)
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

-- Gear Sets ------------------------------------------------------------------

local function CreateSetsPage(page)
    local saveLabel = W.Text(page, "GameFontNormal", L["Save what you're wearing"])
    saveLabel:SetPoint("TOPLEFT", 0, 0)
    local nameBox = W.EditBox(page, LEFT_W - 10)
    nameBox:SetPoint("TOPLEFT", 6, -18)
    local saveButton = W.Button(page, L["Save set"], LEFT_W, function()
        local name = Sets.SaveWorn(nameBox:GetText())
        if name then
            selectedSet = name
            nameBox:SetText("")
            nameBox:ClearFocus()
            Refresh()
        end
    end)
    saveButton:SetPoint("TOPLEFT", 0, -42)
    nameBox:SetScript("OnEnterPressed", function() saveButton:Click() end)

    local listLabel = W.Text(page, "GameFontNormal", L["Your sets"])
    listLabel:SetPoint("TOPLEFT", 0, -76)
    local list = W.List(page, LEFT_W, PAGE_H - 94 - 28, function(name)
        selectedSet = (selectedSet ~= name) and name or nil
        Refresh()
    end)
    list:SetPoint("TOPLEFT", 0, -94)
    local empty = W.Text(list, "GameFontDisable", L["No sets yet. Type a name above and click Save set."])
    empty:SetPoint("TOPLEFT", 10, -10)
    empty:SetWidth(LEFT_W - 20)
    local renameButton = W.Button(page, L["Rename"], 97, function()
        if selectedSet then StaticPopup_Show("WOWSIMSGEARSYNC_RENAME", selectedSet, nil, selectedSet) end
    end)
    renameButton:SetPoint("TOPLEFT", list, "BOTTOMLEFT", 0, -6)
    local deleteButton = W.Button(page, L["Delete"], 97, function()
        if selectedSet then StaticPopup_Show("WOWSIMSGEARSYNC_DELETE", selectedSet, nil, selectedSet) end
    end)
    deleteButton:SetPoint("LEFT", renameButton, "RIGHT", 6, 0)

    local title = W.Text(page, "GameFontNormal")
    title:SetPoint("TOPLEFT", RIGHT_X, 0)
    title:SetWidth(ns.DOLL_WIDTH)
    local doll = ns.CreateDoll(page)
    doll:SetPoint("TOPLEFT", RIGHT_X, -16)
    local summary = W.Text(page, "GameFontHighlightSmall")
    summary:SetPoint("TOPLEFT", RIGHT_X, -(16 + ns.DOLL_HEIGHT + 2))
    summary:SetWidth(ns.DOLL_WIDTH)

    local buttonY = -(PAGE_H - 22)
    local equipButton = W.Button(page, L["Equip"], 80, function()
        if selectedSet then Sets.Equip(selectedSet) end
    end)
    equipButton:SetPoint("TOPLEFT", RIGHT_X, buttonY)
    local simButton = W.Button(page, L["Sim it"], 80, function()
        if selectedSet then ns.SimRows(Sets.Rows(selectedSet), selectedSet) end
    end)
    simButton:SetPoint("LEFT", equipButton, "RIGHT", 5, 0)
    SimTooltip(simButton)
    local needButton = W.Button(page, L["Still need"], 100, function()
        if selectedSet then ns.ShowStillNeed(Sets.Rows(selectedSet), selectedSet) end
    end)
    needButton:SetPoint("LEFT", simButton, "RIGHT", 5, 0)
    local linkButton = W.Button(page, L["Link"], 80, function()
        if selectedSet then ns.LinkSet(selectedSet) end
    end)
    linkButton:SetPoint("LEFT", needButton, "RIGHT", 5, 0)
    linkButton:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(L["Link in chat"])
        GameTooltip:AddLine(L["Other Gear Sync users can click the link to see this set."], 1, 1, 1, true)
        GameTooltip:Show()
    end)
    linkButton:SetScript("OnLeave", function() GameTooltip:Hide() end)

    function page.Refresh()
        local names = Sets.Names()
        if selectedSet and not Sets.All()[selectedSet] then selectedSet = nil end
        list:SetItems(names, selectedSet)
        empty:SetShown(#names == 0)
        if selectedSet then
            local set = Sets.All()[selectedSet]
            local rows = Sets.Rows(selectedSet)
            local from = set.source == "sim" and L["from wowsims.com"] or L["saved from what you wore"]
            title:SetText(("%s  |cff9d9d9d%s, %s|r"):format(selectedSet, from, date("%Y-%m-%d", set.saved or 0)))
            doll:SetRows(rows)
            summary:SetText(SummaryText(rows))
        else
            title:SetText(L["What you're wearing now"])
            doll:SetRows(WornRows())
            summary:SetText(#names > 0 and L["Pick a set on the left to see it here."] or "")
        end
        local on = selectedSet ~= nil
        for _, button in ipairs({ equipButton, needButton, renameButton, deleteButton }) do button:SetEnabled(on) end
        linkButton:SetEnabled(on and ns.db.chatLinks)
        simButton:SetShown(ns.Exporter() ~= nil)
        simButton:SetEnabled(on)
    end
end

-- From wowsims.com ------------------------------------------------------------

local function CreateImportPage(page)
    local hint = W.Text(page, "GameFontHighlightSmall",
        L["Plan your gear on wowsims.com, then use Export, JSON there. Copy it, paste it below and click Read."])
    hint:SetPoint("TOPLEFT", 0, 0)
    hint:SetWidth(LEFT_W)
    local area, edit = W.TextArea(page, LEFT_W, 280)
    area:SetPoint("TOPLEFT", 0, -50)
    edit:SetMaxLetters(0)

    local readButton = W.Button(page, L["Read"], 97, function()
        local result, err = ns.Import.Read(edit:GetText())
        if not result then
            ns.Print(err, true)
            return
        end
        imported = result
        edit:ClearFocus()
        Refresh()
    end)
    readButton:SetPoint("TOPLEFT", area, "BOTTOMLEFT", 0, -6)
    local clearButton = W.Button(page, L["Clear"], 97, function()
        edit:SetText("")
        imported = nil
        Refresh()
    end)
    clearButton:SetPoint("LEFT", readButton, "RIGHT", 6, 0)
    local needButton = W.Button(page, L["Still need"], 97, function()
        if imported then ns.ShowStillNeed(ns.MatchItems(imported.items), imported.name) end
    end)
    needButton:SetPoint("TOPLEFT", readButton, "BOTTOMLEFT", 0, -6)
    local simButton = W.Button(page, L["Sim it"], 97, function()
        if imported then ns.SimRows(ns.MatchItems(imported.items), imported.name) end
    end)
    simButton:SetPoint("LEFT", needButton, "RIGHT", 6, 0)
    SimTooltip(simButton)
    local note = W.Text(page, "GameFontDisableSmall",
        L["Finding upgrades happens on wowsims.com. This only brings the gear you picked into the game."])
    note:SetPoint("TOPLEFT", needButton, "BOTTOMLEFT", 0, -10)
    note:SetWidth(LEFT_W)

    local title = W.Text(page, "GameFontNormal")
    title:SetPoint("TOPLEFT", RIGHT_X, 0)
    title:SetWidth(ns.DOLL_WIDTH)
    local doll = ns.CreateDoll(page)
    doll:SetPoint("TOPLEFT", RIGHT_X, -16)
    local summary = W.Text(page, "GameFontHighlightSmall")
    summary:SetPoint("TOPLEFT", RIGHT_X, -(16 + ns.DOLL_HEIGHT + 2))
    summary:SetWidth(ns.DOLL_WIDTH)

    local nameBox = W.EditBox(page, 136)
    nameBox:SetPoint("TOPLEFT", RIGHT_X + 6, -(PAGE_H - 21))
    local saveButton = W.Button(page, L["Save as set"], 110, function()
        if not imported then return end
        local name = Sets.SaveItems(nameBox:GetText(), imported.items, "sim")
        if name then
            nameBox:ClearFocus()
            selectedSet = name
        end
    end)
    saveButton:SetPoint("LEFT", nameBox, "RIGHT", 6, 0)
    nameBox:SetScript("OnEnterPressed", function() saveButton:Click() end)
    local equipButton = W.Button(page, L["Equip what I have"], 140, function()
        if imported then Sets.EquipRows(ns.MatchItems(imported.items), imported.name) end
    end)
    equipButton:SetPoint("LEFT", saveButton, "RIGHT", 6, 0)

    function page.Refresh()
        if imported then
            local rows = ns.MatchItems(imported.items)
            title:SetText(imported.name)
            doll:SetRows(rows)
            summary:SetText(SummaryText(rows))
            if strtrim(nameBox:GetText() or "") == "" then nameBox:SetText(imported.name) end
        else
            title:SetText(L["Nothing read yet"])
            doll:SetRows({})
            summary:SetText("")
        end
        local on = imported ~= nil
        for _, button in ipairs({ saveButton, equipButton, needButton, simButton }) do button:SetEnabled(on) end
        simButton:SetShown(ns.Exporter() ~= nil)
        nameBox:SetShown(on)
    end
end

-- Settings --------------------------------------------------------------------

local function CreateSettingsPage(page)
    local y = 0
    local function Check(text, key, after)
        local check = W.Check(page, text, function() return ns.db[key] end, function(value)
            ns.db[key] = value
            if after then after(value) end
        end)
        check:SetPoint("TOPLEFT", 0, y)
        y = y - 28
        return check
    end
    Check(L["Button on the character window"], "charButton", function() ns.UpdateCharButton() end)
    Check(L["Chat messages when saving and equipping"], "chat")
    Check(L["Remember what's in your bank (shows \"in your bank\" when it's closed)"], "bankMemory")
    Check(L["Clickable [WowSims: ...] set links in chat"], "chatLinks")

    local exporterLine = W.Text(page, "GameFontHighlightSmall")
    exporterLine:SetPoint("TOPLEFT", 0, y - 12)
    exporterLine:SetWidth(WIDTH - 40)
    local about = W.Text(page, "GameFontDisableSmall",
        L["WoWSims Gear Sync %s. Saves and equips gear sets, and brings gear planned on wowsims.com into the game. Finding upgrades stays on the site."]:format(ns.VERSION))
    about:SetPoint("TOPLEFT", 0, y - 40)
    about:SetWidth(WIDTH - 40)

    function page.Refresh()
        if ns.Exporter() then
            exporterLine:SetText("|cff1eff00" .. L["WowSims exporter found: Sim it buttons are on."] .. "|r")
        else
            exporterLine:SetText("|cff9d9d9d" .. L["Install the WowSims exporter to get Sim it buttons (optional)."] .. "|r")
        end
    end
end

-- Window -----------------------------------------------------------------------

local function SelectTab(key)
    current = key
    for k, tab in pairs(tabs) do
        if k == key then tab:LockHighlight() else tab:UnlockHighlight() end
        pages[k]:SetShown(k == key)
    end
    Refresh()
end

local function CreateWindow()
    frame = CreateFrame("Frame", "WowSimsGearSyncFrame", UIParent, "BackdropTemplate")
    frame:SetSize(WIDTH, HEIGHT)
    frame:SetPoint("CENTER")
    frame:SetFrameStrata("HIGH")
    frame:SetBackdrop(W.BACKDROP)
    frame:SetBackdropColor(0.04, 0.04, 0.05, 0.96)
    frame:SetBackdropBorderColor(0.45, 0.45, 0.5, 1)
    frame:EnableMouse(true)
    frame:SetMovable(true)
    frame:SetClampedToScreen(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
    frame:Hide()
    table.insert(UISpecialFrames, "WowSimsGearSyncFrame") -- Escape closes it

    local title = W.Text(frame, "GameFontNormalLarge", L["WoWSims Gear Sync"])
    title:SetPoint("TOPLEFT", 14, -10)
    local close = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", 0, 0)

    local tabList = {
        { "sets", L["Gear Sets"], CreateSetsPage },
        { "import", L["From wowsims.com"], CreateImportPage },
        { "settings", L["Settings"], CreateSettingsPage },
    }
    local x = 12
    for _, info in ipairs(tabList) do
        local key = info[1]
        local tab = W.Button(frame, info[2], 130, function() SelectTab(key) end)
        tab:SetPoint("TOPLEFT", x, -32)
        x = x + 134
        tabs[key] = tab

        local page = CreateFrame("Frame", nil, frame)
        page:SetPoint("TOPLEFT", 12, -64)
        page:SetPoint("BOTTOMRIGHT", -12, 12)
        info[3](page)
        page:Hide()
        pages[key] = page
    end

    frame:SetScript("OnShow", function() SelectTab(current) end)
end

function ns.Toggle(tab)
    if not frame then CreateWindow() end
    if tab then current = tab end
    if frame:IsShown() and not tab then
        frame:Hide()
    else
        frame:Show()
        SelectTab(current)
    end
end

---Show gear in the "From wowsims.com" tab (a received set link, or one of ours).
function ns.ShowImported(result)
    imported = result
    ns.Toggle("import")
end

-- For other addons (the WowSims exporter can offer a button that opens us). Nothing else is global.
_G.WowSimsGearSync = {
    Open = function(tab) ns.Toggle(tab or "sets") end,
    version = ns.VERSION,
}

-- Popups ------------------------------------------------------------------------

StaticPopupDialogs = StaticPopupDialogs or {}
StaticPopupDialogs.WOWSIMSGEARSYNC_DELETE = {
    text = L["Delete the gear set \"%s\"?"],
    button1 = YES or "Yes",
    button2 = NO or "No",
    OnAccept = function(_, name) Sets.Delete(name) Refresh() end,
    timeout = 0, whileDead = true, hideOnEscape = true,
}
StaticPopupDialogs.WOWSIMSGEARSYNC_RENAME = {
    text = L["New name for \"%s\":"],
    button1 = OKAY or "Okay",
    button2 = CANCEL or "Cancel",
    hasEditBox = true,
    OnShow = function(self, name)
        local box = self.editBox or self.EditBox
        if box then box:SetText(name or "") box:HighlightText() end
    end,
    OnAccept = function(self, name)
        local box = self.editBox or self.EditBox
        local new = box and Sets.Rename(name, box:GetText())
        if new then selectedSet = new end
        Refresh()
    end,
    EditBoxOnEnterPressed = function(self)
        local parent = self:GetParent()
        StaticPopup_OnClick(parent, 1)
    end,
    timeout = 0, whileDead = true, hideOnEscape = true,
}

-- Character window button --------------------------------------------------------

local charButton
function ns.UpdateCharButton()
    if not CharacterFrame then return end
    if not charButton then
        if not ns.db.charButton then return end
        charButton = CreateFrame("Button", nil, CharacterFrame)
        charButton:SetSize(22, 22)
        local closeButton = CharacterFrame.CloseButton or _G.CharacterFrameCloseButton
        if closeButton then
            charButton:SetPoint("RIGHT", closeButton, "LEFT", -2, 0)
        else
            charButton:SetPoint("TOPRIGHT", -28, -2)
        end
        charButton:SetFrameLevel(CharacterFrame:GetFrameLevel() + 10)
        local icon = charButton:CreateTexture(nil, "ARTWORK")
        icon:SetAllPoints()
        icon:SetTexture("Interface\\Icons\\INV_Chest_Plate16")
        charButton:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
        charButton:SetScript("OnClick", function() ns.Toggle() end)
        charButton:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(L["WoWSims Gear Sync"])
            GameTooltip:AddLine(L["Gear sets and gear from wowsims.com"], 1, 1, 1)
            GameTooltip:Show()
        end)
        charButton:SetScript("OnLeave", function() GameTooltip:Hide() end)
    end
    charButton:SetShown(ns.db.charButton and true or false)
end

-- Keep the window up to date while it's open (a short wait so many bag events count once).
local pending
local function Soon()
    if pending or not frame or not frame:IsShown() then return end
    pending = true
    C_Timer.After(0.25, function()
        pending = false
        Refresh()
    end)
end
ns.On("PLAYER_EQUIPMENT_CHANGED", Soon)
ns.On("BAG_UPDATE_DELAYED", Soon)
ns.On("PLAYER_LOGIN", function() ns.UpdateCharButton() end)

-- Slash commands ------------------------------------------------------------------

_G.SLASH_WOWSIMSGEARSYNC1 = "/wsgs"
_G.SLASH_WOWSIMSGEARSYNC2 = "/wowsimsgearsync"
SlashCmdList.WOWSIMSGEARSYNC = function(msg)
    local command, rest = strtrim(msg or ""):match("^(%S*)%s*(.-)$")
    command = (command or ""):lower()
    if command == "" then
        ns.Toggle()
    elseif command == "import" then
        ns.Toggle("import")
    elseif command == "equip" and rest ~= "" then
        if Sets.All()[rest] then Sets.Equip(rest) else ns.Print(L["No set called \"%s\"."]:format(rest), true) end
    elseif command == "save" and rest ~= "" then
        Sets.SaveWorn(rest)
        Refresh()
    elseif command == "errors" then
        if #ns.db.errors == 0 then ns.Print(L["No errors saved."], true) end
        for _, line in ipairs(ns.db.errors) do ns.Print(line, true) end
    else
        ns.Print(L["/wsgs opens the window. Also: /wsgs save <name>, /wsgs equip <name>, /wsgs import, /wsgs errors"], true)
    end
end
