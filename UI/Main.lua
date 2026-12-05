-- The WoWSims Gear Sync window: Gear Sets, Import, Gear Finder (sharing), Inspect, Settings.
-- Also the slash commands and the button on the character window.

local ADDON, ns = ...
local L = ns.L
local W = ns.W
local Sets = ns.Sets

-- Pages are 616 x 474; around them the tab area (10 / 7 padding), the window's title bar and the
-- portrait (64 + tabs) and the status line at the bottom (34).
local PAGE_W, PAGE_H = 616, 474
local PAGE_X, PAGE_Y = 24, 86
local WIDTH, HEIGHT = PAGE_W + 2 * PAGE_X, PAGE_Y + PAGE_H + 36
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

---What you wear, as set items.
local function WornItems()
    local items = {}
    for _, slotId in ipairs(ns.SLOTS) do
        local link = GetInventoryItemLink("player", slotId)
        if link then
            local enchant, gems = ns.LinkParts(link)
            items[slotId] = { id = ns.ItemId(link), enchant = enchant, gems = #gems > 0 and gems or nil, link = link }
        end
    end
    return items
end

local function WornRows() return ns.MatchItems(WornItems()) end

local function SimTooltip(button)
    button:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(L["Export"])
        GameTooltip:AddLine(L["Opens the WowSims Exporter with you wearing this gear (nothing gets equipped), ready to paste into wowsims.com."], 1, 1, 1, true)
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

-- Gear Sets ------------------------------------------------------------------

local function CreateSetsPage(page)
    local saveButton = W.Button(page, L["Save what I'm wearing"], LEFT_W, function()
        ns.EditSetWindow(L["Save what you're wearing as a gear set"], "", "", function(name, description, private, dps, fight)
            if Sets.All()[name] then
                ns.Print(L["There's already a set called \"%s\". Pick another name, or delete that one first."]:format(name), true)
                return false
            end
            selectedSet = Sets.SaveWorn(name, description, private)
            if selectedSet and dps then Sets.SetDps(selectedSet, dps, fight, "typed") end
            Refresh()
        end, nil, { items = WornItems(), talents = ns.Talents.StringOf("player") })
    end)
    saveButton:SetPoint("TOPLEFT", 0, 0)

    local listLabel = W.Header(page, L["Your gear sets"], LEFT_W)
    listLabel:SetPoint("TOPLEFT", 0, -30)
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
        ns.EditSetWindow(L["Edit \"%s\""]:format(old), old, set.description, function(name, description, private, dps, fight)
            local new = Sets.Edit(old, name, description, private)
            if not new then return false end
            Sets.SetDps(new, dps, fight, "typed")
            selectedSet = new
            Refresh()
        end, set.private, { value = set.dps and set.dps.value, fight = set.dps and set.dps.fight, items = set.items,
            talents = set.plan and set.plan.talents, token = set })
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
    -- The game's Equipment Manager set for this set, on the cursor to drop on an action bar.
    local barButton = W.Button(page, L["Put on an action bar"], LEFT_W, function()
        if not selectedSet then return end
        local name = selectedSet
        if not ns.EM.Available() then
            ns.Print(L["This game client has no Equipment Manager, so sets can't go on action bars."], true)
            return
        end
        if not ns.db.equipManager then
            ns.Print(L["Turn on \"Keep my sets in the Equipment Manager\" in Settings first."], true)
            return
        end
        local function Pick()
            if ns.EM.Pickup(name) then
                ns.Print(L["\"%s\" is on your cursor: drop it on an action bar."]:format(name), true)
            else
                ns.Print(L["Couldn't make an equipment set for \"%s\": every piece has to be in your bags or worn."]:format(name), true)
            end
        end
        if ns.EM.UpToDate(name) then
            Pick()
        else
            -- The game saves what you wear: put the set on first, then it has its equipment set.
            Sets.Equip(name, function() C_Timer.After(0.6, Pick) end)
        end
    end)
    barButton:SetPoint("TOPLEFT", editButton, "BOTTOMLEFT", 0, -6)
    barButton:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(L["Put on an action bar"])
        GameTooltip:AddLine(L["The set goes into the game's Equipment Manager. Drop it on an action bar and one press puts the whole set on."], 1, 1, 1, true)
        GameTooltip:Show()
    end)
    barButton:SetScript("OnLeave", function() GameTooltip:Hide() end)

    local title = W.Text(page, "GameFontNormal")
    title:SetPoint("TOPLEFT", RIGHT_X, 0)
    title:SetWidth(ns.DOLL_WIDTH - 110)
    title:SetWordWrap(false)
    -- What others say about your shared set.
    local commentsButton = W.Button(page, L["Comments"], 104, function()
        if not selectedSet then return end
        local name = selectedSet
        local set = Sets.All()[name]
        ns.ShowComments(ns.PlayerFullName(), set and not set.private and set.shareId or nil, name, function() return Sets.All()[name] end)
    end)
    commentsButton:SetPoint("TOPRIGHT", page, "TOPLEFT", RIGHT_X + ns.DOLL_WIDTH, 2)
    local description = W.Text(page, "GameFontHighlightSmall")
    description:SetPoint("TOPLEFT", RIGHT_X, -16)
    description:SetWidth(ns.DOLL_WIDTH)
    description:SetHeight(12)
    description:SetWordWrap(false)
    local doll = ns.CreateDoll(page)
    doll:SetPoint("TOPLEFT", RIGHT_X, -30)
    -- The DPS the sim reported, over the model.
    local dpsLine = W.Text(page, "GameFontHighlightSmall")
    dpsLine:SetPoint("TOP", doll, "TOP", 0, -2)
    dpsLine:SetWidth(ns.DOLL_WIDTH - 110)
    dpsLine:SetJustifyH("CENTER")
    local summary = W.Text(page, "GameFontHighlightSmall")
    summary:SetPoint("TOPLEFT", RIGHT_X, -(30 + ns.DOLL_HEIGHT + 2))
    summary:SetWidth(ns.DOLL_WIDTH)

    local buttonY = -(PAGE_H - 22)
    local equipButton = W.Button(page, L["Equip"], 61, function()
        if selectedSet then Sets.Equip(selectedSet) end
    end)
    equipButton:SetPoint("TOPLEFT", RIGHT_X, buttonY)
    local unequipButton = W.Button(page, L["Unequip"], 61, function()
        if selectedSet then Sets.UnequipSet(selectedSet) else Sets.Unequip() end
    end)
    unequipButton:SetPoint("LEFT", equipButton, "RIGHT", 6, 0)
    unequipButton:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(L["Unequip"])
        GameTooltip:AddLine(selectedSet and L["Takes off the pieces of this set you're wearing, into your bags."]
            or L["Takes off everything you're wearing, into your bags."], 1, 1, 1, true)
        GameTooltip:Show()
    end)
    unequipButton:SetScript("OnLeave", function() GameTooltip:Hide() end)
    local needButton = W.Button(page, L["Still need"], 61, function()
        if selectedSet then ns.ShowStillNeed(Sets.Rows(selectedSet), selectedSet, Sets.All()[selectedSet].plan) end
    end)
    needButton:SetPoint("LEFT", unequipButton, "RIGHT", 6, 0)
    local planButton = W.Button(page, L["Plan"], 61, function()
        if selectedSet then ns.ShowPlan(selectedSet, Sets.All()[selectedSet].plan) end
    end)
    planButton:SetPoint("LEFT", needButton, "RIGHT", 6, 0)
    PlanTooltip(planButton)
    local linkButton = W.Button(page, L["Link"], 61, function()
        if selectedSet then ns.Share.LinkSet(selectedSet) end
    end)
    linkButton:SetPoint("LEFT", planButton, "RIGHT", 6, 0)
    linkButton:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(L["Link"])
        GameTooltip:AddLine(L["Puts [WowSims: set name] in your chat box. Other Gear Sync players can click it to see the set."], 1, 1, 1, true)
        GameTooltip:Show()
    end)
    linkButton:SetScript("OnLeave", function() GameTooltip:Hide() end)
    local simButton = W.Button(page, L["Export"], 61, function()
        if selectedSet then ns.ExportItems(Sets.All()[selectedSet].items, selectedSet, ns.ExportInfoFromPlan(Sets.All()[selectedSet].plan, Sets.All()[selectedSet])) end
    end)
    simButton:SetPoint("LEFT", linkButton, "RIGHT", 6, 0)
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
                or (set.source == "shared" and L["shared by someone"]) or L["saved from what you wore"]
            local shared = ns.db.share and not set.private and ("  |cff66b3ff" .. L["shared"] .. "|r") or ""
            title:SetText(("%s  |cff9d9d9d%s, %s|r%s"):format(selectedSet, from, date("%Y-%m-%d", set.saved or 0), shared))
            description:SetText(set.description and ("|cffd8c8a0" .. set.description .. "|r") or
                ("|cff9d9d9d" .. L["No description. Click Edit to add one."] .. "|r"))
            doll:SetRows(rows, ns.LookOf(set))
            summary:SetText(SummaryText(rows, set.plan))
            local n = ns.Comments.Count(set)
            commentsButton:SetText(n > 0 and L["Comments (%d)"]:format(n) or L["Comments"])
            dpsLine:SetText(set.dps and ns.Dps.Text(set.dps, set.items, set.plan and set.plan.talents, set)
                or ("|cff9d9d9d" .. L["No DPS yet: Edit to add what the sim says."] .. "|r"))
        else
            title:SetText(L["What you're wearing now"])
            description:SetText(#names > 0 and ("|cff9d9d9d" .. L["Pick a gear set on the left to see it here."] .. "|r") or "")
            doll:SetRows(WornRows(), ns.WornLook())
            dpsLine:SetText("")
            local problems = ns.db.checkGear and ns.Plan.WornProblemsText()
            summary:SetText(problems and ("|cffffd100" .. problems .. "|r") or "")
        end
        local on = selectedSet ~= nil
        for _, button in ipairs({ equipButton, needButton, planButton, editButton, deleteButton, linkButton }) do button:SetEnabled(on) end
        unequipButton:SetEnabled(true)
        commentsButton:SetShown(on)
        barButton:SetEnabled(on and ns.EM.Available())
        linkButton:SetShown(ns.db.chatLinks and true or false)
        simButton:SetShown(ns.Exporter() ~= nil)
        simButton:SetEnabled(on)
    end
end

-- Import (from wowsims.com) ----------------------------------------------------

local function CreateImportPage(page)
    local hint = W.Text(page, "GameFontHighlightSmall",
        L["Paste from wowsims.com: Export > JSON, saved sets or builds, or the Batch results CSV. Then click Read."])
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
        if result.kind == "batch" then
            -- The sim's Batch results: keep them and show the ranking.
            ns.Batch.Save(result.batch)
            ns.ShowBatch(result.batch)
            Refresh()
            return
        elseif result.kind == "builds" then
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
    local simButton = W.Button(page, L["Export"], 97, function()
        if imported then ns.ExportItems(imported.items, imported.name, ns.ExportInfoFromPlan(imported.plan)) end
    end)
    simButton:SetPoint("LEFT", needButton, "RIGHT", 6, 0)
    SimTooltip(simButton)
    local batchButton = W.Button(page, L["Last Batch results"], LEFT_W, function() ns.ShowBatch() end)
    batchButton:SetPoint("TOPLEFT", needButton, "BOTTOMLEFT", 0, -6)
    batchButton:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(L["Last Batch results"])
        local last = ns.Batch.Last()
        GameTooltip:AddLine(last and L["From %s. The sim's ranking of your gear options, on you."]:format(date("%Y-%m-%d %H:%M", last.at or 0))
            or L["Paste the Batch tab's results CSV above first."], 1, 1, 1, true)
        GameTooltip:Show()
    end)
    batchButton:SetScript("OnLeave", function() GameTooltip:Hide() end)
    local note = W.Text(page, "GameFontDisableSmall",
        L["Finding upgrades happens on wowsims.com. This only brings what the sim picked into the game."])
    note:SetPoint("TOPLEFT", batchButton, "BOTTOMLEFT", 0, -10)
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
        ns.EditSetWindow(L["Save this as a gear set"], imported.name, imported.description or "", function(name, description, private, dps, fight)
            if Sets.All()[name] then
                ns.Print(L["There's already a set called \"%s\". Pick another name, or delete that one first."]:format(name), true)
                return false
            end
            selectedSet = Sets.SaveItems(name, items, imported.source or "sim", description, plan, private)
            if selectedSet and dps then Sets.SetDps(selectedSet, dps, fight, "typed") end
        end, nil, { items = items, talents = plan and plan.talents })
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
        batchButton:SetEnabled(ns.Batch.Last() ~= nil)
        simButton:SetShown(ns.Exporter() ~= nil)
    end
end

-- Settings --------------------------------------------------------------------

local LINKS = {
    { L["The simulator"], "https://www.wowsims.com/forever/" },
    { L["Help and chat (Mortarworks Discord)"], ns.DISCORD },
    { L["Help and bugs (GitHub)"], "https://github.com/generalwrex/WowSimsGearSync/issues" },
    { L["Comments (CurseForge)"], "https://www.curseforge.com/wow/addons/wowsims-gear-sync" },
}

local function CreateSettingsPage(page)
    local COL_W = 300
    local y = 0
    local function Header(text, x, atY)
        local header = W.Header(page, text, x == 0 and COL_W or (PAGE_W - x))
        header:SetPoint("TOPLEFT", x, atY + 2)
        return header
    end
    local function Check(text, get, set)
        local check = W.Check(page, text, get, set)
        check:SetPoint("TOPLEFT", 0, y)
        y = y - 24
        return check
    end
    local function DbCheck(text, key, after)
        return Check(text, function() return ns.db[key] end, function(value)
            ns.db[key] = value
            if after then after(value) end
        end)
    end

    Header(L["General"], 0, y)
    y = y - 18
    DbCheck(L["Button on the character window"], "charButton", function() ns.UpdateCharButton() end)
    Check(L["Minimap button"], function() return ns.db.minimap.show end, function(value)
        ns.db.minimap.show = value
        ns.UpdateMinimapButton()
    end)
    DbCheck(L["Chat messages when saving and equipping"], "chat")
    DbCheck(L["Remember what's in your bank"], "bankMemory")
    DbCheck(L["Point out missing enchants and sockets"], "checkGear", function() Refresh() end)
    if ns.EM.Available() then
        DbCheck(L["Keep my sets in the Equipment Manager"], "equipManager")
    end
    DbCheck(L["Show tabards"], "showTabard", function() Refresh() end)
    DbCheck(L["Shopping list at the Auction House"], "ahList", function(value) if not value then ns.HideShopping() end end)

    if ns.Theme then
        y = y - 8
        Header(L["Theme"], 0, y)
        y = y - 18
        local themeChecks = {}
        for i, info in ipairs(ns.Theme.THEMES) do
            local key = info[1]
            local check = W.Check(page, info[2], function() return ns.Theme.Name() == key end, function()
                ns.Theme.Set(key)
                for _, other in ipairs(themeChecks) do other:SetChecked(ns.Theme.Name() == other.key) end
            end)
            check.key = key
            check:SetPoint("TOPLEFT", ((i - 1) % 2) * 150, y - math.floor((i - 1) / 2) * 24)
            check:SetScript("OnEnter", function(self)
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:SetText(info[2])
                GameTooltip:AddLine(info[3], 1, 1, 1, true)
                GameTooltip:Show()
            end)
            check:SetScript("OnLeave", function() GameTooltip:Hide() end)
            check:SetScript("OnShow", function(self) self:SetChecked(ns.Theme.Name() == key) end)
            table.insert(themeChecks, check)
        end
        y = y - 50
    end
    y = y - 8
    Header(L["Sharing"], 0, y)
    local shareNote = W.Text(page, "GameFontDisableSmall",
        L["Every sharing option is on the Gear Finder tab, under My sharing."])
    shareNote:SetPoint("TOPLEFT", 4, y - 18)
    shareNote:SetWidth(COL_W - 10)
    local shareButton = W.Button(page, L["Open My sharing"], 150, function() ns.ShowMySharing() end)
    shareButton:SetPoint("TOPLEFT", shareNote, "BOTTOMLEFT", -4, -6) -- under the note, however many lines it wraps to
    y = y - 82

    -- Anonymous usage stats: off until the player says yes (setup or here).
    local usageCheck = Check(L["Share anonymous usage stats"], function() return ns.db.shareUsage == true end, function(value)
        ns.db.shareUsage = value and true or false
        ns.db.usageAsked = true
    end)
    usageCheck:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(L["Share anonymous usage stats"])
        GameTooltip:AddLine(L["Counts of which tabs, buttons and settings get used, so the work goes where it matters. No names, realms, guilds, set names, items or chat, ever. Under a random ID, not tied to any character. Off unless you turn it on."], 1, 1, 1, true)
        GameTooltip:Show()
    end)
    usageCheck:SetScript("OnLeave", function() GameTooltip:Hide() end)
    local usageButton = W.Button(page, L["What's recorded"], 130, function() ns.Usage.ShowReport() end)
    usageButton:SetPoint("TOPLEFT", 4, y)
    y = y - 32

    local tourButton = W.Button(page, L["Replay the tour"], 150, function() ns.StartTour() end)
    tourButton:SetPoint("TOPLEFT", 0, y)
    local setupButton = W.Button(page, L["Run the setup again"], 140, function() ns.ShowSetup() end)
    setupButton:SetPoint("LEFT", tourButton, "RIGHT", 6, 0)

    -- About, on the right.
    local x = COL_W + 16
    local aboutW = PAGE_W - x
    -- Every piece sits under the one before, so longer translations push the rest down instead of
    -- overlapping it.
    local last = Header(L["About"], x, 0)
    local function Below(widget, gap)
        widget:SetPoint("TOPLEFT", last, "BOTTOMLEFT", 0, -(gap or 4))
        last = widget
        return widget
    end
    local function Line(font, text, gap)
        local line = W.Text(page, font, text)
        line:SetWidth(aboutW)
        line:SetJustifyH("LEFT")
        return Below(line, gap)
    end
    local versionLine = Line("GameFontHighlight", nil, 0)
    local newerLine = Line("GameFontHighlightSmall", nil, 2)
    Line("GameFontDisableSmall",
        L["Saves and equips gear sets, brings what you planned on wowsims.com into the game (gear, talents, consumables), and shares sets and builds with other players."], 4)
    -- People keep asking: no stat weights or upgrade finding, ever. The sim does the math.
    Line("GameFontHighlightSmall",
        "|cffffd100" .. L["No stat weights, gear scores or upgrade picks, ever. Gear Sync only shows what the sim on wowsims.com gave you."] .. "|r", 6)
    local exporterLine = Line("GameFontHighlightSmall", nil, 6)

    Below(Header(L["Links"], x, 0), 10)
    for _, link in ipairs(LINKS) do
        local button = CreateFrame("Button", nil, page)
        button:SetSize(aboutW, 16)
        local text = W.Text(button, "GameFontHighlightSmall", "|cff00ccff" .. link[1] .. "|r")
        text:SetPoint("LEFT", 0, 0)
        button:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
        button:SetScript("OnClick", function() W.ShowText(link[1], link[2]) end)
        Below(button, 2)
    end
    Line("GameFontDisableSmall",
        L["Click a link to copy it. Gear Sync isn't made by the WoWSims team: for help, ask in the Mortarworks Discord, on GitHub or on CurseForge, not in the WoWSims Discord."], 2)

    Below(Header(L["Commands"], x, 0), 10)
    local commands = W.Text(page, "GameFontHighlightSmall", table.concat({
        "|cffffd100/wsgs|r  " .. L["open this window"],
        "|cffffd100/wsgs save <name>|r  " .. L["save what you wear"],
        "|cffffd100/wsgs equip <name>|r  " .. L["put a set on"],
        "|cffffd100/wsgs import|r, |cffffd100finder|r, |cffffd100inspect|r, |cffffd100settings|r",
        "|cffffd100/wsgs tour|r, |cffffd100setup|r  " .. L["replay the tour or the setup"],
        "|cffffd100/wsgs shop|r  " .. L["Auction House shopping list"],
        "|cffffd100/wsgs version|r  " .. L["who has which Gear Sync"],
        "|cffffd100/wsgs errors|r  " .. L["show saved errors"],
        "|cffffd100/wsgs discord|r  " .. L["help and chat on Discord"],
    }, "\n"))
    commands:SetWidth(aboutW)
    commands:SetJustifyH("LEFT")
    Below(commands, 4)
    local getMeta = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
    local author = getMeta and getMeta(ADDON, "Author")
    Line("GameFontDisableSmall", L["Made by %s"]:format(author or "generalwrex"), 8)

    function page.Refresh()
        versionLine:SetText(L["WoWSims Gear Sync %s"]:format(ns.VERSION))
        if ns.Share.newer and ns.Share.CompareVersions(ns.Share.newer, ns.VERSION) > 0 then
            newerLine:SetText("|cff1eff00" .. L["Version %s is out. Update it from CurseForge."]:format(ns.Share.newer) .. "|r")
        else
            newerLine:SetText("|cff9d9d9d" .. L["You have the newest version we've seen."] .. "|r")
        end
        if ns.Exporter() then
            exporterLine:SetText("|cff1eff00" .. L["WowSims Exporter found: Export buttons are on."] .. "|r")
        else
            exporterLine:SetText("|cff9d9d9d" .. L["Install the WowSims Exporter to get Export buttons (optional)."] .. "|r")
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
    -- The game's own window with the round portrait, folder tabs over a gray pane, a status line.
    frame = W.Window("WowSimsGearSyncFrame", WIDTH, HEIGHT, "HIGH", true, ns.LOGO)
    frame:SetTitle(L["WoWSims Gear Sync"] .. " " .. ns.VERSION)
    frame:SetStatus(L["Plan on wowsims.com, keep your gear sets here."])

    local pane = W.Box(frame)
    pane:SetPoint("TOPLEFT", 14, -76)
    pane:SetPoint("BOTTOMRIGHT", -14, 30)

    local tabList = {
        { "sets", L["Gear Sets"], CreateSetsPage },
        { "import", L["Import"], CreateImportPage },
        { "finder", L["Gear Finder"], function(page) ns.CreateFinderPage(page, SIZE) end },
        { "inspect", L["Inspect"], function(page) ns.CreateInspectPage(page, SIZE) end },
        { "settings", L["Settings"], CreateSettingsPage },
    }
    local previous
    for _, info in ipairs(tabList) do
        local key = info[1]
        local tab = W.Tab(frame, info[2], function() SelectTab(key) end, pane)
        if previous then
            tab:SetPoint("LEFT", previous, "RIGHT", -10, 0)
        else
            tab:SetPoint("BOTTOMLEFT", pane, "TOPLEFT", 52, -3)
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

---Show gear that came from somewhere else (a chat link) on the Import tab.
---@param result table { items, name, plan, description }
function ns.ShowImported(result)
    result.source = result.source or "shared"
    imported = result
    ns.Toggle("import")
end

function ns.Toggle(tab)
    if not frame then CreateWindow() end
    if tab then current = tab end
    if frame:IsShown() and not tab then
        frame:Hide()
    else
        frame:Show()
        SelectTab(current)
        -- The setup, once, the first time the window opens (it offers the tour at the end).
        if not ns.db.setupDone then
            ns.db.setupDone = true
            ns.db.tourSeen = true
            C_Timer.After(0.2, function() ns.ShowSetup() end)
        elseif ns.db.usageAsked == nil then
            -- Set up before usage stats existed: ask once, on that step of the setup.
            ns.db.usageAsked = true
            C_Timer.After(0.2, function() ns.ShowSetup("usage") end)
        end
    end
end

-- For other addons (the WowSims Exporter can offer a button that opens us). Nothing else is global.
-- For tools: Net() is the addon-message net (its log, queue and stats, and OnAddonMessage to
-- play a message as if it was heard), Data() the saved data.
_G.WowSimsGearSync = {
    Open = function(tab) ns.Toggle(tab or "sets") end,
    version = ns.VERSION,
    Net = function() return ns.Share and ns.Share.net end,
    -- Forget a newer version heard this session (tools that fake one clean up after themselves).
    ForgetNewer = function() if ns.Share then ns.Share.newer = nil end end,
    Data = function() return ns.db end,
    Refresh = function() if ns.RefreshWindow then ns.RefreshWindow() end end,
    Talents = function() return ns.Talents and ns.Talents.StringOf("player") end,
    TalentTrees = function() return ns.TALENT_TREES end,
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
    elseif command == "import" or command == "inspect" or command == "settings" or command == "finder" then
        ns.Toggle(command)
    elseif command == "unequip" then
        if rest ~= "" then Sets.UnequipSet(rest) else Sets.Unequip() end
    elseif command == "version" then
        ns.Print(L["You have %s."]:format(ns.VERSION), true)
        local list = ns.Share.Versions()
        if #list == 0 then ns.Print(L["No other Gear Sync players heard yet this session."], true) end
        for _, entry in ipairs(list) do ns.Print(("%s: %s"):format(ns.ShortName(entry.name), entry.version), true) end
    elseif command == "shop" then
        ns.ShowShopping()
    elseif command == "setup" then
        ns.ShowSetup()
    elseif command == "tour" then
        ns.Toggle("sets")
        ns.StartTour()
    elseif command == "equip" and rest ~= "" then
        if Sets.All()[rest] then Sets.Equip(rest) else ns.Print(L["No set called \"%s\"."]:format(rest), true) end
    elseif command == "save" and rest ~= "" then
        Sets.SaveWorn(rest)
        Refresh()
    elseif command == "discord" then
        W.ShowText(L["Help and chat (Mortarworks Discord)"], ns.DISCORD)
    elseif command == "errors" then
        if #ns.db.errors == 0 then ns.Print(L["No errors saved."], true) end
        for _, line in ipairs(ns.db.errors) do ns.Print(line, true) end
    else
        ns.Print(L["/wsgs opens the window. Also: /wsgs save <name>, /wsgs equip <name>, /wsgs unequip [name], /wsgs import, /wsgs finder, /wsgs inspect, /wsgs settings, /wsgs version, /wsgs shop, /wsgs tour, /wsgs setup, /wsgs errors"], true)
        ns.Print(L["Help and chat on Discord: %s (/wsgs discord to copy it)"]:format(ns.DISCORD), true)
    end
end
