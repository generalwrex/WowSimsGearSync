-- The Inspect tab: your target's gear and talents, and gear your group or guild sent you (Group
-- tab). The last twenty people stay here (on this computer only). Save one as a gear set, see what
-- you'd still need for it, or view the talents. Inspecting uses the game's own inspect, so the
-- target has to be a player in inspect range; gear from the Group tab comes from anywhere.
--
-- WowSimsGearSyncDB.inspects = { { name, class, level, at, items = { [slotId] = { id, enchant, gems, link } }, talents, source }, ... }

local _, ns = ...
local L = ns.L
local W = ns.W

local KEEP = 20
local pendingGUID
local selected -- index in db.inspects
local page

local function Entries() return ns.Table(ns.db, "inspects") end

local function UnitFullName(unit)
    local first, surname = UnitName(unit)
    if not first then return nil end
    return (surname and surname ~= "") and (first .. " " .. surname) or first
end

local function Label(entry)
    local class = entry.class and ns.Plan.ClassName(entry.class) or "?"
    local tag = entry.source == "group" and ("|cff66b3ff" .. L["sent"] .. "|r ") or ""
    return ("%s  %s|cff9d9d9d%s %s, %s|r"):format(entry.name, tag, entry.level or "?", class, date("%m-%d %H:%M", entry.at or 0))
end

---Keep an inspected (or sent) player at the top of the list, replacing their older entry.
function ns.AddInspect(entry)
    local list = Entries()
    for i = #list, 1, -1 do
        if list[i].name == entry.name then table.remove(list, i) end
    end
    table.insert(list, 1, entry)
    while #list > KEEP do table.remove(list) end
    selected = 1
end

---Pick a player in the list by name (from the Group tab).
function ns.SelectInspect(name)
    for i, entry in ipairs(Entries()) do
        if entry.name == name or entry.name:match("^%S+") == (name or ""):match("^[^%s%-]+") then selected = i return true end
    end
end

local function ReadTarget(guid)
    if UnitGUID("target") ~= guid then return end
    local items, count = {}, 0
    for _, slotId in ipairs(ns.SLOTS) do
        local link = GetInventoryItemLink("target", slotId)
        local id = link and ns.ItemId(link)
        if id then
            local enchant, gems = ns.LinkParts(link)
            items[slotId] = { id = id, enchant = enchant, gems = #gems > 0 and gems or nil, link = link }
            count = count + 1
        end
    end
    ns.AddInspect({
        name = UnitFullName("target") or "?", class = select(2, UnitClass("target")),
        level = UnitLevel("target"), at = time(), items = items,
        talents = ns.Talents.StringOf("target"), source = "inspect",
    })
    return count
end

ns.On("INSPECT_READY", function(_, guid)
    if not pendingGUID or guid ~= pendingGUID then return end
    -- Item links can arrive a moment after the event; read twice and keep the second.
    C_Timer.After(0.3, function()
        ReadTarget(guid)
        if ns.RefreshWindow then ns.RefreshWindow() end
        C_Timer.After(1, function()
            if pendingGUID ~= guid then return end
            local count = ReadTarget(guid)
            pendingGUID = nil
            if ClearInspectPlayer then ClearInspectPlayer() end
            if count then ns.Print(L["Inspected %s (%d items)."]:format(Entries()[1].name, count)) end
            if ns.RefreshWindow then ns.RefreshWindow() end
        end)
    end)
end)

local function InspectTarget()
    if not UnitExists("target") or not UnitIsPlayer("target") then
        ns.Print(L["Target a player first."], true)
        return
    end
    if UnitIsUnit("target", "player") then
        ns.Print(L["That's you. Your own gear is on the Gear Sets tab."], true)
        return
    end
    if CanInspect and not CanInspect("target") then
        ns.Print(L["You can't inspect that player right now (too far away?)."], true)
        return
    end
    pendingGUID = UnitGUID("target")
    NotifyInspect("target")
end

---Builds the Inspect page. size = { width, height, leftWidth, rightX }.
function ns.CreateInspectPage(frame, size)
    page = frame
    local leftW, rightX, height = size.leftWidth, size.rightX, size.height

    local inspectButton = W.Button(page, L["Inspect my target"], leftW, InspectTarget)
    inspectButton:SetPoint("TOPLEFT", 0, 0)
    local hint = W.Text(page, "GameFontDisableSmall", L["Target a player close to you, then click. Gear from the Group tab shows up here too."])
    hint:SetPoint("TOPLEFT", 0, -28)
    hint:SetWidth(leftW)

    local listLabel = W.Text(page, "GameFontNormal", L["Inspected and sent"])
    listLabel:SetPoint("TOPLEFT", 0, -62)
    local labels = {}
    local list = W.List(page, leftW, height - 80 - 28, function(label)
        selected = labels[label]
        page.Refresh()
    end)
    list:SetPoint("TOPLEFT", 0, -80)
    local empty = W.Text(list, "GameFontDisable", L["Nobody inspected yet."])
    empty:SetPoint("TOPLEFT", 10, -10)
    empty:SetWidth(leftW - 20)
    local removeButton = W.Button(page, L["Remove"], 97, function()
        if selected and Entries()[selected] then
            table.remove(Entries(), selected)
            selected = nil
            page.Refresh()
        end
    end)
    removeButton:SetPoint("TOPLEFT", list, "BOTTOMLEFT", 0, -6)
    local clearButton = W.Button(page, L["Clear all"], 97, function()
        W.Confirm(L["Forget everyone you inspected?"], L["Clear all"], function()
            wipe(Entries())
            selected = nil
            page.Refresh()
        end)
    end)
    clearButton:SetPoint("LEFT", removeButton, "RIGHT", 6, 0)

    local title = W.Text(page, "GameFontNormal")
    title:SetPoint("TOPLEFT", rightX, 0)
    title:SetWidth(ns.DOLL_WIDTH)
    local talentsLine = W.Text(page, "GameFontHighlightSmall")
    talentsLine:SetPoint("TOPLEFT", rightX, -16)
    talentsLine:SetWidth(ns.DOLL_WIDTH)
    local doll = ns.CreateDoll(page)
    doll:SetPoint("TOPLEFT", rightX, -30)

    local function Entry() return selected and Entries()[selected] end
    local buttonY = -(height - 22)
    local saveButton = W.Button(page, L["Save as gear set"], 130, function()
        local entry = Entry()
        if not entry then return end
        ns.EditSetWindow(L["Save this as a gear set"], ns.Sets.FreeName(entry.name), L["Inspected %s"]:format(date("%Y-%m-%d", entry.at or 0)),
            function(name, description, private)
                if ns.Sets.All()[name] then
                    ns.Print(L["There's already a set called \"%s\". Pick another name, or delete that one first."]:format(name), true)
                    return false
                end
                ns.Sets.SaveItems(name, entry.items, "inspect", description, { class = entry.class, talents = entry.talents }, private)
            end, true)
    end)
    saveButton:SetPoint("TOPLEFT", rightX, buttonY)
    local needButton = W.Button(page, L["Still need"], 110, function()
        local entry = Entry()
        if entry then ns.ShowStillNeed(ns.MatchItems(entry.items), entry.name) end
    end)
    needButton:SetPoint("LEFT", saveButton, "RIGHT", 6, 0)
    local talentsButton = W.Button(page, L["Talents"], 110, function()
        local entry = Entry()
        if entry and entry.talents then ns.ShowTalents({ { name = entry.name, talents = entry.talents, class = entry.class } }) end
    end)
    talentsButton:SetPoint("LEFT", needButton, "RIGHT", 6, 0)

    function page.Refresh()
        local items = {}
        wipe(labels)
        for i, entry in ipairs(Entries()) do
            local label = Label(entry)
            labels[label] = i
            table.insert(items, label)
        end
        local entry = Entry()
        list:SetItems(items, entry and Label(entry))
        empty:SetShown(#items == 0)
        inspectButton:SetEnabled(UnitExists("target") and UnitIsPlayer("target") and not UnitIsUnit("target", "player") or false)
        if entry then
            title:SetText(("%s  |cff9d9d9d%s %s|r"):format(entry.name, entry.level or "?", entry.class and ns.Plan.ClassName(entry.class) or ""))
            if entry.talents then
                talentsLine:SetText(L["Talents: %s"]:format(ns.Talents.PointsText(entry.talents)))
            else
                talentsLine:SetText("|cff9d9d9d" .. L["Talents weren't readable."] .. "|r")
            end
            local rows = {}
            for _, slotId in ipairs(ns.SLOTS) do
                local item = entry.items[slotId]
                if item then table.insert(rows, { slotId = slotId, id = item.id, link = item.link, where = "theirs" }) end
            end
            doll:SetRows(rows)
        else
            title:SetText(L["Nobody picked"])
            talentsLine:SetText("|cff9d9d9d" .. L["Inspect someone, or pick one on the left."] .. "|r")
            doll:SetRows({})
        end
        for _, button in ipairs({ saveButton, needButton, removeButton }) do button:SetEnabled(entry ~= nil) end
        talentsButton:SetEnabled(entry ~= nil and entry.talents ~= nil)
        clearButton:SetEnabled(#items > 0)
    end
end

ns.On("PLAYER_TARGET_CHANGED", function()
    if page and page:IsShown() then page.Refresh() end
end)
