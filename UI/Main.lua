-- The WoWSims Gear Sync window: Gear Sets, From wowsims.com, Inspect, Settings. Also the slash
-- commands and the button on the character window.

local ADDON, ns = ...
local L = ns.L
local W = ns.W
local Sets = ns.Sets

-- Pages are 616 x 474; around them the tab area (10 / 7 padding) and the window's dialog
-- border, title strip (27 + tabs 27) and the status bar (43).
local PAGE_W, PAGE_H = 616, 474
local PAGE_X, PAGE_Y = 28, 61
local WIDTH, HEIGHT = PAGE_W + 2 * PAGE_X, PAGE_Y + PAGE_H + 50
local LEFT_W = 200
local RIGHT_X = 224
local SIZE = { width = PAGE_W, height = PAGE_H, leftWidth = LEFT_W, rightX = RIGHT_X }

local frame
local tabs, pages = {}, {}
local current = "sets"
local selectedSet
local imported -- last read paste: { items, name, plan }

local function Refresh()
    if not frame or not frame:IsShown() then return end
    local page = pages[current]
    if page and page.Refresh then ns.Safely("refresh", page.Refresh) end
end
ns.RefreshWindow = Refresh

local function ClassWarning(plan)
    if not ns.Plan.OtherClass(plan) then return nil end
    return "|cffff4040" .. L["This plan is for a %s; you're a %s."]:format(ns.Plan.ClassName(plan.class),
        ns.Plan.ClassName(select(2, UnitClass("player")))) .. "|r"
end

local function SummaryText(rows, plan)
    local warning = ClassWarning(plan)
    if #rows == 0 then return warning or "" end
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
    if warning then text = warning .. "\n" .. text end
    return text
end

local function PlanTooltip(button)
    button:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(L["Plan"])
        GameTooltip:AddLine(L["The plan's class, talents (compared with yours), professions, consumables and the buffs the sim assumed."], 1, 1, 1, true)
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", function() GameTooltip:Hide() end)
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
    local saveButton = W.Button(page, L["Save what I'm wearing"], LEFT_W, function()
        ns.EditSetWindow(L["Save what you're wearing as a gear set"], "", "", function(name, description)
            if Sets.All()[name] then
                ns.Print(L["There's already a set called \"%s\". Pick another name, or delete that one first."]:format(name), true)
                return false
            end
            selectedSet = Sets.SaveWorn(name, description)
            Refresh()
        end)
    end)
    saveButton:SetPoint("TOPLEFT", 0, 0)

    local listLabel = W.Text(page, "GameFontNormal", L["Your gear sets"])
    listLabel:SetPoint("TOPLEFT", 0, -34)
    local list = W.List(page, LEFT_W, PAGE_H - 52 - 56, function(name)
        selectedSet = (selectedSet ~= name) and name or nil
        Refresh()
    end, function(name)
        local set = Sets.All()[name]
        return set and set.description
    end)
    list:SetPoint("TOPLEFT", 0, -52)
    local empty = W.Text(list, "GameFontDisable", L["No gear sets yet. Click Save what I'm wearing, or bring one in from wowsims.com."])
    empty:SetPoint("TOPLEFT", 10, -10)
    empty:SetWidth(LEFT_W - 20)
    local editButton = W.Button(page, L["Edit"], 97, function()
        local set = selectedSet and Sets.All()[selectedSet]
        if not set then return end
        local old = selectedSet
        ns.EditSetWindow(L["Edit \"%s\""]:format(old), old, set.description, function(name, description)
            local new = Sets.Edit(old, name, description)
            if not new then return false end
            selectedSet = new
            Refresh()
        end)
    end)
    editButton:SetPoint("TOPLEFT", list, "BOTTOMLEFT", 0, -6)
    local deleteButton = W.Button(page, L["Delete"], 97, function()
        if not selectedSet then return end
        local name = selectedSet
        W.Confirm(L["Delete the gear set \"%s\"?"]:format(name), L["Delete"], function()
            Sets.Delete(name)
            if selectedSet == name then selectedSet = nil end
            Refresh()
        end)
    end)
    deleteButton:SetPoint("LEFT", editButton, "RIGHT", 6, 0)
    local sendButton = W.Button(page, L["Send sets to wowsims.com"], LEFT_W, function()
        local text, err = ns.Plan.SetsForSim(Sets.All())
        if not text then
            ns.Print(err, true)
            return
        end
        W.ShowText(L["Your gear sets for wowsims.com"], text,
            L["Ctrl+C, then on wowsims.com paste it into the saved data import."])
    end)
    sendButton:SetPoint("TOPLEFT", editButton, "BOTTOMLEFT", 0, -6)

    local title = W.Text(page, "GameFontNormal")
    title:SetPoint("TOPLEFT", RIGHT_X, 0)
    title:SetWidth(ns.DOLL_WIDTH)
    local description = W.Text(page, "GameFontHighlightSmall")
    description:SetPoint("TOPLEFT", RIGHT_X, -16)
    description:SetWidth(ns.DOLL_WIDTH)
    description:SetHeight(12)
    description:SetWordWrap(false)
    local doll = ns.CreateDoll(page)
    doll:SetPoint("TOPLEFT", RIGHT_X, -30)
    local summary = W.Text(page, "GameFontHighlightSmall")
    summary:SetPoint("TOPLEFT", RIGHT_X, -(30 + ns.DOLL_HEIGHT + 2))
    summary:SetWidth(ns.DOLL_WIDTH)

    local buttonY = -(PAGE_H - 22)
    local equipButton = W.Button(page, L["Equip"], 94, function()
        if selectedSet then Sets.Equip(selectedSet) end
    end)
    equipButton:SetPoint("TOPLEFT", RIGHT_X, buttonY)
    local needButton = W.Button(page, L["Still need"], 94, function()
        if selectedSet then ns.ShowStillNeed(Sets.Rows(selectedSet), selectedSet, Sets.All()[selectedSet].plan) end
    end)
    needButton:SetPoint("LEFT", equipButton, "RIGHT", 6, 0)
    local planButton = W.Button(page, L["Plan"], 94, function()
        if selectedSet then ns.ShowPlan(selectedSet, Sets.All()[selectedSet].plan) end
    end)
    planButton:SetPoint("LEFT", needButton, "RIGHT", 6, 0)
    PlanTooltip(planButton)
    local simButton = W.Button(page, L["Sim it"], 94, function()
        if selectedSet then ns.SimRows(Sets.Rows(selectedSet), selectedSet) end
    end)
    simButton:SetPoint("LEFT", planButton, "RIGHT", 6, 0)
    SimTooltip(simButton)

    function page.Refresh()
        local names = Sets.Names()
        if selectedSet and not Sets.All()[selectedSet] then selectedSet = nil end
        list:SetItems(names, selectedSet)
        empty:SetShown(#names == 0)
        if selectedSet then
            local set = Sets.All()[selectedSet]
            local rows = Sets.Rows(selectedSet)
            local from = (set.source == "sim" and L["from wowsims.com"]) or (set.source == "inspect" and L["from an inspect"])
                or L["saved from what you wore"]
            title:SetText(("%s  |cff9d9d9d%s, %s|r"):format(selectedSet, from, date("%Y-%m-%d", set.saved or 0)))
            description:SetText(set.description and ("|cffd8c8a0" .. set.description .. "|r") or
                ("|cff9d9d9d" .. L["No description. Click Edit to add one."] .. "|r"))
            doll:SetRows(rows)
            summary:SetText(SummaryText(rows, set.plan))
        else
            title:SetText(L["What you're wearing now"])
            description:SetText(#names > 0 and ("|cff9d9d9d" .. L["Pick a gear set on the left to see it here."] .. "|r") or "")
            doll:SetRows(WornRows())
            local problems = ns.db.checkGear and ns.Plan.WornProblemsText()
            summary:SetText(problems and ("|cffffd100" .. problems .. "|r") or "")
        end
        local on = selectedSet ~= nil
        for _, button in ipairs({ equipButton, needButton, planButton, editButton, deleteButton }) do button:SetEnabled(on) end
        sendButton:SetEnabled(#names > 0)
        simButton:SetShown(ns.Exporter() ~= nil)
        simButton:SetEnabled(on)
    end
end

-- From wowsims.com ------------------------------------------------------------

local function CreateImportPage(page)
    local hint = W.Text(page, "GameFontHighlightSmall",
        L["Plan your gear on wowsims.com, then use Export, JSON there (or copy saved gear sets or talent builds). Paste it below and click Read."])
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
        edit:ClearFocus()
        if result.kind == "builds" then
            -- Talent builds: show them (they have no gear to keep).
            for _, build in ipairs(result.builds) do build.class = result.class end
            ns.ShowTalents(result.builds)
            return
        elseif result.kind == "sets" then
            local names = {}
            for _, set in ipairs(result.sets) do table.insert(names, set.name) end
            W.Confirm(L["Save %d gear sets from the sim (%s)?"]:format(#result.sets, table.concat(names, ", ")), L["Save"], function()
                for _, set in ipairs(result.sets) do
                    selectedSet = Sets.SaveItems(Sets.FreeName(set.name), set.items, "sim", nil, { class = result.class })
                end
                ns.Toggle("sets")
            end)
            return
        end
        imported = result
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
        if imported then ns.ShowStillNeed(ns.MatchItems(imported.items), imported.name, imported.plan) end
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

    local saveButton = W.Button(page, L["Save as gear set"], 130, function()
        if not imported then return end
        local items, plan = imported.items, imported.plan
        ns.EditSetWindow(L["Save this as a gear set"], imported.name, "", function(name, description)
            if Sets.All()[name] then
                ns.Print(L["There's already a set called \"%s\". Pick another name, or delete that one first."]:format(name), true)
                return false
            end
            selectedSet = Sets.SaveItems(name, items, "sim", description, plan)
        end)
    end)
    saveButton:SetPoint("TOPLEFT", RIGHT_X, -(PAGE_H - 22))
    local equipButton = W.Button(page, L["Equip what I have"], 130, function()
        if imported then Sets.EquipRows(ns.MatchItems(imported.items), imported.name) end
    end)
    equipButton:SetPoint("LEFT", saveButton, "RIGHT", 6, 0)
    local planButton = W.Button(page, L["Plan"], 110, function()
        if imported then ns.ShowPlan(imported.name, imported.plan) end
    end)
    planButton:SetPoint("LEFT", equipButton, "RIGHT", 6, 0)
    PlanTooltip(planButton)

    function page.Refresh()
        if imported then
            local rows = ns.MatchItems(imported.items)
            title:SetText(imported.name)
            doll:SetRows(rows)
            summary:SetText(SummaryText(rows, imported.plan))
        else
            title:SetText(L["Nothing read yet"])
            doll:SetRows({})
            summary:SetText("")
        end
        local on = imported ~= nil
        for _, button in ipairs({ saveButton, equipButton, needButton, simButton, planButton }) do button:SetEnabled(on) end
        simButton:SetShown(ns.Exporter() ~= nil)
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
    Check(L["Point out missing enchants and empty sockets on what you wear"], "checkGear", function() Refresh() end)
    local minimapCheck = W.Check(page, L["Minimap button"], function() return ns.db.minimap.show end, function(value)
        ns.db.minimap.show = value
        ns.UpdateMinimapButton()
    end)
    minimapCheck:SetPoint("TOPLEFT", 0, y)
    y = y - 34
    local tourButton = W.Button(page, L["Replay the tour"], 150, function() ns.StartTour() end)
    tourButton:SetPoint("TOPLEFT", 0, y)
    y = y - 22

    local exporterLine = W.Text(page, "GameFontHighlightSmall")
    exporterLine:SetPoint("TOPLEFT", 0, y - 12)
    exporterLine:SetWidth(PAGE_W - 10)
    local about = W.Text(page, "GameFontDisableSmall",
        L["WoWSims Gear Sync %s. Saves and equips gear sets, and brings gear planned on wowsims.com into the game. Finding upgrades stays on the site."]:format(ns.VERSION))
    about:SetPoint("TOPLEFT", 0, y - 40)
    local commands = W.Text(page, "GameFontHighlightSmall", table.concat({
        "|cffffd100/wsgs|r  " .. L["open this window"],
        "|cffffd100/wsgs save <name>|r  " .. L["save what you wear"],
        "|cffffd100/wsgs equip <name>|r  " .. L["put a set on"],
        "|cffffd100/wsgs import|r, |cffffd100/wsgs inspect|r  " .. L["open those tabs"],
        "|cffffd100/wsgs tour|r  " .. L["replay the tour"],
        "|cffffd100/wsgs errors|r  " .. L["show saved errors"],
    }, "\n"))
    commands:SetPoint("TOPLEFT", 0, y - 80)
    commands:SetWidth(PAGE_W - 10)
    about:SetWidth(PAGE_W - 10)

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
        tab:SetSelected(k == key)
        pages[k]:SetShown(k == key)
    end
    Refresh()
end

local function CreateWindow()
    -- Same look as the WowSims exporter's window: title plate, tabs over a gray pane, status bar.
    frame = W.Window("WowSimsGearSyncFrame", WIDTH, HEIGHT, "HIGH", true)
    frame:SetTitle(L["WoWSims Gear Sync"] .. " " .. ns.VERSION)
    frame:SetStatus(L["Plan on wowsims.com, keep your gear sets here."])

    local pane = W.Box(frame)
    pane:SetPoint("TOPLEFT", 18, -54)
    pane:SetPoint("BOTTOMRIGHT", -18, 43)

    local tabList = {
        { "sets", L["Gear Sets"], CreateSetsPage },
        { "import", L["From wowsims.com"], CreateImportPage },
        { "inspect", L["Inspect"], function(page) ns.CreateInspectPage(page, SIZE) end },
        { "settings", L["Settings"], CreateSettingsPage },
    }
    local previous
    for _, info in ipairs(tabList) do
        local key = info[1]
        local tab = W.Tab(frame, info[2], function() SelectTab(key) end)
        if previous then
            tab:SetPoint("LEFT", previous, "RIGHT", -10, 0)
        else
            tab:SetPoint("BOTTOMLEFT", pane, "TOPLEFT", 0, -3)
        end
        previous = tab
        tabs[key] = tab
        -- Lit up by the tour.
        tab.glow = tab:CreateTexture(nil, "OVERLAY")
        tab.glow:SetTexture("Interface\\Buttons\\UI-Panel-Button-Glow")
        tab.glow:SetBlendMode("ADD")
        tab.glow:SetTexCoord(0, 0.75, 0, 0.609375)
        tab.glow:SetPoint("TOPLEFT", -8, 6)
        tab.glow:SetPoint("BOTTOMRIGHT", 8, -6)
        tab.glow:Hide()

        local page = CreateFrame("Frame", nil, frame)
        page:SetPoint("TOPLEFT", PAGE_X, -PAGE_Y)
        page:SetSize(PAGE_W, PAGE_H)
        info[3](page)
        page:Hide()
        pages[key] = page
    end

    frame:SetScript("OnShow", function() SelectTab(current) end)
end

function ns.TabButtons() return tabs end

function ns.Toggle(tab)
    if not frame then CreateWindow() end
    if tab then current = tab end
    if frame:IsShown() and not tab then
        frame:Hide()
    else
        frame:Show()
        SelectTab(current)
        -- The tour, once, the first time the window opens.
        if not ns.db.tourSeen then
            ns.db.tourSeen = true
            C_Timer.After(0.2, function() ns.StartTour() end)
        end
    end
end

-- For other addons (the WowSims exporter can offer a button that opens us). Nothing else is global.
_G.WowSimsGearSync = {
    Open = function(tab) ns.Toggle(tab or "sets") end,
    version = ns.VERSION,
}

-- Character window button --------------------------------------------------------

local charButton
function ns.UpdateCharButton()
    if not CharacterFrame then return end
    if not charButton then
        if not ns.db.charButton then return end
        -- A text button under the character window like the exporter's "WowSims" one, next to it
        -- when the exporter is loaded (placed each time the window opens, so load order doesn't matter).
        charButton = CreateFrame("Button", nil, CharacterFrame, "UIPanelButtonTemplate")
        charButton:SetText(L["Gear Sync"])
        charButton:SetSize((charButton:GetTextWidth() or 50) + 15, (charButton:GetTextHeight() or 12) + 10)
        charButton:SetFrameLevel(CharacterFrame:GetFrameLevel() + 10)
        local function Place()
            charButton:ClearAllPoints()
            local exporterButton = _G.WSECharacterFrameButton
            if exporterButton and exporterButton:IsShown() then
                charButton:SetPoint("TOPRIGHT", exporterButton, "TOPLEFT", -2, 0)
            else
                charButton:SetPoint("TOPRIGHT", CharacterFrame, "BOTTOMRIGHT", 0, 0)
            end
        end
        Place()
        charButton:SetScript("OnShow", Place)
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
    elseif command == "import" or command == "inspect" or command == "settings" then
        ns.Toggle(command)
    elseif command == "tour" then
        ns.Toggle("sets")
        ns.StartTour()
    elseif command == "equip" and rest ~= "" then
        if Sets.All()[rest] then Sets.Equip(rest) else ns.Print(L["No set called \"%s\"."]:format(rest), true) end
    elseif command == "save" and rest ~= "" then
        Sets.SaveWorn(rest)
        Refresh()
    elseif command == "errors" then
        if #ns.db.errors == 0 then ns.Print(L["No errors saved."], true) end
        for _, line in ipairs(ns.db.errors) do ns.Print(line, true) end
    else
        ns.Print(L["/wsgs opens the window. Also: /wsgs save <name>, /wsgs equip <name>, /wsgs import, /wsgs inspect, /wsgs tour, /wsgs errors"], true)
    end
end
