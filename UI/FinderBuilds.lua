-- The Gear Finder's Builds tab: talent builds grouped by spec (the tree with the most points), each
-- row with the spec's icon, the split (0/32/19, the main tree highlighted) and who shares it.
-- Players sharing the exact same talents show as one row ("x2"). Pick one: its three trees drawn
-- small side by side, compared with yours (gold = same, orange = points you don't have, red =
-- points the build doesn't have), and Learn / Save as mine / the full talent window.
-- View (setting buildView): Cards (the default, nine a page; click one to open it in the list) or List.

local _, ns = ...
local L = ns.L
local W = ns.W

local LIST_W = 232
local HEADER_H, ROW_H = 22, 36
local CELL, STEP = 22, 28           -- mini trees: icon size and grid step
local TREE_GAP = 6

---The tree with the most points (1-3), or nil with no points at all.
local function MainTree(talents)
    local points = ns.Talents.Points(talents)
    local best, most = nil, 0
    for i = 1, 3 do
        if points[i] > most then best, most = i, points[i] end
    end
    return best, points
end

---A tree's icon: its last talent's (the deepest one, the tree's signature spell).
local iconCache = {}
local function TreeIcon(class, tree)
    local key = (class or "") .. tree
    if iconCache[key] ~= nil then return iconCache[key] or nil end
    local trees = ns.TALENT_TREES and ns.TALENT_TREES[class or ""]
    local data = trees and trees[tree]
    local icon
    if data then
        local deepest
        for _, talent in ipairs(data.talents) do
            if talent[3] ~= 0 and (not deepest or talent[1] >= deepest[1]) then deepest = talent end
        end
        local getTexture = (C_Spell and C_Spell.GetSpellTexture) or GetSpellTexture
        icon = deepest and getTexture and getTexture(deepest[3]) or nil
    end
    iconCache[key] = icon or false
    return icon
end

local function TreeName(class, tree)
    local trees = ns.TALENT_TREES and ns.TALENT_TREES[class or ""]
    return trees and trees[tree] and L[trees[tree].name] or "?"
end

---"0/|cffffd10032|r/19": the split with the main tree in gold.
local function SplitText(talents)
    local main, points = MainTree(talents)
    local parts = {}
    for i = 1, 3 do
        parts[i] = i == main and ("|cffffd100" .. points[i] .. "|r") or ("|cffb0b0b0" .. points[i] .. "|r")
    end
    return table.concat(parts, "|cff707070/|r")
end

---Every build you can see (yours + shared, your class only), the same talents grouped together.
---Your own builds stay apart (you can delete those). A group: { key, talents, class, name,
---description, entries, owners, seen, mine, main }.
local function Groups(query)
    local myClass = select(2, UnitClass("player"))
    local groups, byKey = {}, {}
    local function Add(entry)
        if entry.class and entry.class ~= myClass then return end
        local key = (entry.mine and "mine:" .. entry.name) or ((entry.class or "") .. ":" .. (entry.talents or ""))
        local group = byKey[key]
        if not group then
            group = { key = key, talents = entry.talents, class = entry.class or myClass, name = entry.name,
                description = entry.description, entries = {}, owners = {}, seen = 0, mine = entry.mine }
            byKey[key] = group
            table.insert(groups, group)
        end
        table.insert(group.entries, entry)
        -- each player once, even if they share two builds with the same talents
        if not entry.mine then
            local who, known = ns.ShortName(entry.owner), false
            for _, name in ipairs(group.owners) do
                if name == who then known = true end
            end
            if not known then table.insert(group.owners, who) end
        end
        -- The newest one names the group.
        if (entry.seen or 0) > group.seen then
            group.seen = entry.seen or 0
            group.name, group.description = entry.name, entry.description
        end
    end
    for _, name in ipairs(ns.Builds.Names()) do
        local build = ns.Builds.All()[name]
        Add({ mine = true, owner = L["You"], name = name, description = build.description, class = build.class,
            talents = build.talents, seen = build.saved })
    end
    for _, build in ipairs(ns.Share.SharedBuilds()) do Add(build) end

    local list = {}
    for _, group in ipairs(groups) do
        group.main = MainTree(group.talents)
        local text = table.concat({ group.name, group.description or "", table.concat(group.owners, " "),
            group.main and TreeName(group.class, group.main) or "" }, " ")
        if ns.FinderMatches(text, query) then table.insert(list, group) end
    end
    return list
end

local SORTS = {
    { value = "shared", text = L["Most shared"], tip = L["Talents the most players share first."] },
    { value = "newest", text = L["Newest"], tip = L["The most recently shared first."] },
    { value = "closest", text = L["Closest to yours"], tip = L["The fewest points away from your talents first."] },
    { value = "name", text = L["Name"], tip = L["A to Z by the build's name."] } }

local function Sort(list)
    local sort = ns.db.buildSort or "shared"
    local mine = ns.Talents.StringOf("player")
    local function Value(group)
        if sort == "shared" then return -#group.entries end
        if sort == "newest" then return -(group.seen or 0) end
        if sort == "closest" then return mine and ns.Talents.Difference(group.talents, mine) or 0 end
        return 0
    end
    for _, group in ipairs(list) do group.sortValue = Value(group) end
    table.sort(list, function(a, b)
        if (a.main or 9) ~= (b.main or 9) then return (a.main or 9) < (b.main or 9) end -- by spec first
        if a.sortValue ~= b.sortValue then return a.sortValue < b.sortValue end
        return a.name:lower() < b.name:lower()
    end)
end

---The Builds pane. size = the Finder's { width, height }; top = where it starts under the tabs.
function ns.CreateBuildsPane(page, size, top)
    local pane = CreateFrame("Frame", nil, page)
    pane:SetPoint("TOPLEFT", 0, top)
    pane:SetSize(size.width, size.height + top)
    local height = size.height + top
    local selected       -- picked group's key
    local current        -- picked group
    local groups = {}

    -- Left: sort, the list, save yours.
    local sortDrop = W.Dropdown(pane, 150, SORTS, function() return ns.db.buildSort or "shared" end, function(value)
        ns.db.buildSort = value
        pane.Refresh()
    end)
    local sortLabel = W.Text(pane, "GameFontNormal", L["Sort:"])
    sortLabel:SetPoint("TOPLEFT", 0, -5)
    sortDrop:SetPoint("TOPLEFT", 38, 0)
    sortDrop:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(L["Sort by"])
        GameTooltip:AddLine(L["Builds are grouped by spec, the tree with the most points."], 1, 1, 1, true)
        GameTooltip:Show()
    end)
    sortDrop:SetScript("OnLeave", function() GameTooltip:Hide() end)
    local VIEWS = {
        { value = "cards", text = L["Cards"], tip = L["A box per build: spec, points, who shares it. Click one to open it."] },
        { value = "list", text = L["List"], tip = L["Grouped by spec, with the picked build's talent trees beside it."] } }
    local viewDrop = W.Dropdown(pane, 90, VIEWS, function() return ns.db.buildView or "cards" end, function(value)
        ns.db.buildView = value
        selected = nil
        pane.Refresh()
    end)
    local viewLabel = W.Text(pane, "GameFontNormal", L["View:"])
    viewLabel:SetPoint("LEFT", sortDrop, "RIGHT", 12, 0)
    viewDrop:SetPoint("LEFT", viewLabel, "RIGHT", 6, 0)
    viewDrop:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(L["View"])
        GameTooltip:AddLine(L["Cards: a box per build. List: grouped by spec, with the talent trees beside it."], 1, 1, 1, true)
        GameTooltip:Show()
    end)
    viewDrop:SetScript("OnLeave", function() GameTooltip:Hide() end)
    -- In Cards, an opened build shows in the list; this goes back to the cards.
    local toCards = W.Button(pane, L["< Cards"], 80, function()
        selected = nil
        pane.Refresh()
    end)
    toCards:SetPoint("LEFT", viewDrop, "RIGHT", 6, 0)

    local LIST_TOP = -28
    local LIST_H = height + LIST_TOP - 30
    local box = W.Box(pane)
    box:SetPoint("TOPLEFT", 0, LIST_TOP)
    box:SetSize(LIST_W, LIST_H)
    local scroll = CreateFrame("ScrollFrame", nil, box, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 4, -4)
    scroll:SetPoint("BOTTOMRIGHT", -26, 4)
    local child = CreateFrame("Frame", nil, scroll)
    child:SetSize(LIST_W - 30, 10)
    scroll:SetScrollChild(child)
    local ROW_W = LIST_W - 30

    local headers, rows = {}, {}
    local function Header(i)
        local header = headers[i]
        if header then return header end
        header = CreateFrame("Frame", nil, child)
        header:SetSize(ROW_W, HEADER_H)
        header.icon = header:CreateTexture(nil, "ARTWORK")
        header.icon:SetSize(16, 16)
        header.icon:SetPoint("LEFT", 2, 0)
        header.text = W.Text(header, "GameFontNormal")
        header.text:SetPoint("LEFT", header.icon, "RIGHT", 6, 0)
        header.line = header:CreateTexture(nil, "ARTWORK")
        header.line:SetColorTexture(1, 0.82, 0, 0.25)
        header.line:SetHeight(1)
        header.line:SetPoint("BOTTOMLEFT", 0, 1)
        header.line:SetPoint("BOTTOMRIGHT", 0, 1)
        headers[i] = header
        return header
    end
    local function Row(i)
        local row = rows[i]
        if row then return row end
        row = CreateFrame("Button", nil, child)
        row:SetSize(ROW_W, ROW_H)
        row.bg = row:CreateTexture(nil, "BACKGROUND")
        row.bg:SetAllPoints()
        row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
        row.icon = row:CreateTexture(nil, "ARTWORK")
        row.icon:SetSize(26, 26)
        row.icon:SetPoint("LEFT", 4, 0)
        row.split = W.Text(row, "GameFontHighlightSmall")
        row.split:SetPoint("TOPRIGHT", -4, -4)
        row.name = W.Text(row, "GameFontHighlight")
        row.name:SetPoint("TOPLEFT", row.icon, "TOPRIGHT", 6, 0)
        row.name:SetPoint("RIGHT", row.split, "LEFT", -4, 0)
        row.name:SetJustifyH("LEFT")
        row.name:SetWordWrap(false)
        row.who = W.Text(row, "GameFontDisableSmall")
        row.who:SetPoint("BOTTOMLEFT", row.icon, "BOTTOMRIGHT", 6, 0)
        row.who:SetPoint("RIGHT", -4, 0)
        row.who:SetJustifyH("LEFT")
        row.who:SetWordWrap(false)
        row:SetScript("OnClick", function(self)
            selected = self.group and self.group.key
            pane.Refresh()
        end)
        row:SetScript("OnEnter", function(self)
            local group = self.group
            if not group then return end
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(group.name)
            GameTooltip:AddLine(ns.Talents.PointsText(group.talents), 1, 0.82, 0)
            if group.description then GameTooltip:AddLine(group.description, 1, 1, 1, true) end
            if #group.owners > 0 then GameTooltip:AddLine(L["Shared by %s"]:format(table.concat(group.owners, ", ")), 0.6, 0.8, 1, true) end
            GameTooltip:Show()
        end)
        row:SetScript("OnLeave", function() GameTooltip:Hide() end)
        rows[i] = row
        return row
    end

    local empty = W.Text(box, "GameFontDisable")
    empty:SetPoint("TOPLEFT", 10, -10)
    empty:SetWidth(LIST_W - 20)

    local saveMine = W.Button(pane, L["Save my talents as a build"], LIST_W, function()
        local talents = ns.Talents.StringOf("player")
        if not talents or talents == "" then
            ns.Print(L["Your talents can't be read right now."], true)
            return
        end
        ns.EditSetWindow(L["Save your talents as a build"], "", "", function(name, description, private)
            local saved = ns.Builds.Save(name, talents, select(2, UnitClass("player")), description, private)
            if not saved then return false end
            selected = "mine:" .. saved
            pane.Refresh()
        end)
    end)
    saveMine:SetPoint("TOPLEFT", box, "BOTTOMLEFT", 0, -6)

    -- Cards: nine builds a page across the whole pane.
    local CARD_GAP = 8
    local CARD_W = math.floor((size.width - 2 * CARD_GAP) / 3)
    local CARD_H = 104
    local PER_PAGE = 9
    local cardPage = 1
    local cardsFrame = CreateFrame("Frame", nil, pane)
    cardsFrame:SetPoint("TOPLEFT", 0, LIST_TOP)
    cardsFrame:SetSize(size.width, height + LIST_TOP)
    local cards = {}
    local function Card(i)
        local card = cards[i]
        if card then return card end
        card = CreateFrame("Button", nil, cardsFrame, "BackdropTemplate")
        card:SetBackdrop(W.BACKDROP)
        card:SetBackdropColor(0.1, 0.1, 0.1, 0.5)
        card:SetBackdropBorderColor(0.4, 0.4, 0.4)
        if ns.Theme then ns.Theme.Pane(card, { backdrop = W.BACKDROP }) end
        card:SetSize(CARD_W, CARD_H)
        card:SetPoint("TOPLEFT", ((i - 1) % 3) * (CARD_W + CARD_GAP), -math.floor((i - 1) / 3) * (CARD_H + CARD_GAP))
        card:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
        card.icon = card:CreateTexture(nil, "ARTWORK")
        card.icon:SetSize(30, 30)
        card.icon:SetPoint("TOPLEFT", 8, -8)
        local function Line(font, x, y, width)
            local text = W.Text(card, font)
            text:SetPoint("TOPLEFT", x, y)
            text:SetWidth(width)
            text:SetJustifyH("LEFT")
            text:SetWordWrap(false)
            return text
        end
        card.name = Line("GameFontNormal", 44, -8, CARD_W - 52)
        card.who = Line("GameFontHighlightSmall", 44, -24, CARD_W - 52)
        card.spec = Line("GameFontHighlightSmall", 8, -46, CARD_W - 16)
        card.compare = Line("GameFontDisableSmall", 8, -62, CARD_W - 16)
        card.description = Line("GameFontDisableSmall", 8, -80, CARD_W - 16)
        card:SetScript("OnClick", function(self)
            selected = self.group and self.group.key
            pane.Refresh()
        end)
        card:SetScript("OnEnter", function(self)
            local group = self.group
            if not group then return end
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(group.name)
            GameTooltip:AddLine(ns.Talents.PointsText(group.talents), 1, 0.82, 0)
            if group.description then GameTooltip:AddLine(group.description, 1, 1, 1, true) end
            if #group.owners > 0 then GameTooltip:AddLine(L["Shared by %s"]:format(table.concat(group.owners, ", ")), 0.6, 0.8, 1, true) end
            GameTooltip:AddLine(L["Click to see its talents next to yours."], 0.6, 0.6, 0.6)
            GameTooltip:Show()
        end)
        card:SetScript("OnLeave", function() GameTooltip:Hide() end)
        cards[i] = card
        return card
    end
    local cardsEmpty = W.Text(cardsFrame, "GameFontDisable")
    cardsEmpty:SetPoint("TOPLEFT", 10, -10)
    cardsEmpty:SetWidth(size.width - 20)
    local nextCards = W.Button(cardsFrame, L["Next"], 80, function()
        cardPage = cardPage + 1
        pane.Refresh()
    end)
    nextCards:SetPoint("BOTTOMRIGHT", 0, 0)
    local prevCards = W.Button(cardsFrame, L["Previous"], 80, function()
        cardPage = math.max(1, cardPage - 1)
        pane.Refresh()
    end)
    prevCards:SetPoint("RIGHT", nextCards, "LEFT", -6, 0)
    local cardsPageText = W.Text(cardsFrame, "GameFontHighlightSmall")
    cardsPageText:SetPoint("BOTTOM", 0, 6)

    local function CompareText(group)
        local mine = ns.Talents.StringOf("player")
        if not mine then return "" end
        local diff = ns.Talents.Difference(group.talents, mine)
        return diff == 0 and ("|cff1eff00" .. L["same as yours"] .. "|r") or L["%d points from yours"]:format(diff)
    end

    local function FillCards()
        local pages = math.max(1, math.ceil(#groups / PER_PAGE))
        cardPage = math.min(math.max(1, cardPage), pages)
        for i = 1, PER_PAGE do
            local group = groups[(cardPage - 1) * PER_PAGE + i]
            local card = Card(i)
            card.group = group
            if group then
                card.icon:SetTexture(group.main and TreeIcon(group.class, group.main) or 134400)
                card.icon:SetDesaturated(group.main == nil)
                local name = group.name
                if #group.entries > 1 then name = name .. " |cff66b3ffx" .. #group.entries .. "|r" end
                card.name:SetText(name)
                if group.mine then
                    card.who:SetText("|cff1eff00" .. L["Yours"] .. "|r")
                else
                    local who = table.concat(group.owners, ", ")
                    if group.seen and group.seen > 0 then who = who .. "|cff9d9d9d, " .. ns.Ago(group.seen) .. "|r" end
                    card.who:SetText(who)
                end
                card.spec:SetText((group.main and TreeName(group.class, group.main) or L["No points spent"]) .. "  " .. SplitText(group.talents))
                card.compare:SetText(CompareText(group))
                card.description:SetText(group.description and ("|cffd8c8a0" .. group.description .. "|r") or "")
                card:Show()
            else
                card:Hide()
            end
        end
        local myClass = ns.Plan.ClassName(select(2, UnitClass("player")))
        cardsPageText:SetText(#groups > 0 and L["Page %d of %d (%d %s builds)"]:format(cardPage, pages, #groups, myClass) or "")
        prevCards:SetShown(pages > 1)
        nextCards:SetShown(pages > 1)
        prevCards:SetEnabled(cardPage > 1)
        nextCards:SetEnabled(cardPage < pages)
        if #groups == 0 then
            local total = #ns.Share.SharedBuilds() + #ns.Builds.Names()
            cardsEmpty:SetText(total == 0 and L["No talent builds yet. Gear Sync is new, so it can take a while before other players' builds show up. Save yours below."] or L["Nothing matches."])
            cardsEmpty:Show()
        else
            cardsEmpty:Hide()
        end
    end

    -- Right: the picked build.
    local X = LIST_W + 14
    local RIGHT_W = size.width - X
    local title = W.Text(pane, "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", X, LIST_TOP - 2) -- under the Sort / View row, beside the list
    title:SetWidth(RIGHT_W)
    title:SetJustifyH("LEFT")
    local info = W.Text(pane, "GameFontHighlightSmall")
    info:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -4)
    info:SetWidth(RIGHT_W)
    info:SetJustifyH("LEFT")
    info:SetSpacing(3)

    local TREE_W = math.floor((RIGHT_W - 2 * TREE_GAP) / 3)
    local TREE_H = 22 + 7 * STEP + 4
    local trees = {}
    local treeHolder = CreateFrame("Frame", nil, pane)
    treeHolder:SetSize(RIGHT_W, TREE_H)
    treeHolder:SetPoint("TOPLEFT", info, "BOTTOMLEFT", 0, -10)
    for i = 1, 3 do
        local tree = W.Box(treeHolder)
        tree:SetSize(TREE_W, TREE_H)
        tree:SetPoint("TOPLEFT", (i - 1) * (TREE_W + TREE_GAP), 0)
        tree.title = W.Text(tree, "GameFontNormalSmall")
        tree.title:SetPoint("TOPLEFT", 6, -6)
        tree.title:SetPoint("TOPRIGHT", -6, -6)
        tree.title:SetJustifyH("LEFT")
        tree.title:SetWordWrap(false)
        tree.cells = {}
        trees[i] = tree
    end
    local legend = W.Text(pane, "GameFontDisableSmall")
    legend:SetPoint("TOPLEFT", treeHolder, "BOTTOMLEFT", 0, -6)
    legend:SetWidth(RIGHT_W)
    legend:SetJustifyH("LEFT")

    local function Cell(tree, i)
        local cell = tree.cells[i]
        if cell then return cell end
        cell = CreateFrame("Button", nil, tree)
        cell:SetSize(CELL, CELL)
        cell.icon = cell:CreateTexture(nil, "ARTWORK")
        cell.icon:SetAllPoints()
        cell.border = cell:CreateTexture(nil, "OVERLAY")
        cell.border:SetTexture("Interface\\Common\\WhiteIconFrame")
        cell.border:SetAllPoints()
        cell.rank = W.Text(cell, "NumberFontNormalSmall")
        cell.rank:SetPoint("BOTTOMRIGHT", 3, -3)
        cell:SetScript("OnEnter", function(self)
            local data = self.data
            if not data then return end
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            if data.spellID then GameTooltip:SetSpellByID(data.spellID) else GameTooltip:SetText(data.name or "") end
            GameTooltip:AddLine(L["Build: %d/%d"]:format(data.rank, data.maxRank), 1, 0.82, 0)
            if data.other then GameTooltip:AddLine(L["Yours: %d/%d"]:format(data.other, data.maxRank), 0.6, 0.8, 1) end
            GameTooltip:Show()
        end)
        cell:SetScript("OnLeave", function() GameTooltip:Hide() end)
        tree.cells[i] = cell
        return cell
    end

    local function FillTree(tree, data, isMain)
        local points = 0
        for _, info in ipairs(data.cells) do points = points + info.rank end
        tree.title:SetText(("%s%s|r  |cffffffff%d|r"):format(isMain and "|cffffd100" or "|cffb0b0b0", data.name, points))
        local x0 = math.floor((TREE_W - 4 * STEP) / 2)
        for i, info in ipairs(data.cells) do
            local cell = Cell(tree, i)
            cell.data = info
            cell:ClearAllPoints()
            cell:SetPoint("TOPLEFT", x0 + (info.column - 1) * STEP + (STEP - CELL) / 2, -20 - (info.row - 1) * STEP)
            cell.icon:SetTexture(info.icon)
            local used = info.rank > 0 or (info.other or 0) > 0
            cell.icon:SetDesaturated(not used)
            cell:SetAlpha(used and 1 or 0.35)
            local r, g, b = 0.4, 0.4, 0.4
            if info.other and info.other < info.rank then
                r, g, b = 1, 0.5, 0.1      -- the build has points here you don't
            elseif info.other and info.other > info.rank then
                r, g, b = 1, 0.25, 0.25    -- you have points here the build doesn't
            elseif info.rank > 0 then
                r, g, b = 1, 0.82, 0
            end
            cell.border:SetVertexColor(r, g, b)
            cell.rank:SetText(info.rank > 0 and tostring(info.rank) or "")
            cell:Show()
        end
        for i = #data.cells + 1, #tree.cells do tree.cells[i]:Hide() end
    end

    -- Buttons along the bottom right.
    local function Current() return current end
    local learn = W.Button(pane, L["Learn these talents"], 140, function()
        local group = Current()
        if not group then return end
        local _, message = ns.Talents.Learn(group.talents)
        ns.Print(message, true)
        C_Timer.After(0.5, function() if pane:IsVisible() then pane.Refresh() end end)
    end)
    learn:SetPoint("BOTTOMLEFT", pane, "BOTTOMLEFT", X, 0)
    learn:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(L["Learn these talents"])
        GameTooltip:AddLine(L["Spends your unspent points on this build. It never resets talents; that's only at a class trainer."], 1, 1, 1, true)
        if self.needsReset then
            GameTooltip:AddLine(L["You have points this build doesn't use: reset at your class trainer first."], 1, 0.3, 0.3, true)
        end
        GameTooltip:Show()
    end)
    learn:SetScript("OnLeave", function() GameTooltip:Hide() end)
    if learn.SetMotionScriptsWhileDisabled then learn:SetMotionScriptsWhileDisabled(true) end -- the reason shows when grayed out
    local save = W.Button(pane, L["Save as mine"], 100, function()
        local group = Current()
        if not group then return end
        local from = group.owners[1]
        ns.EditSetWindow(L["Save this build as yours"], ns.Builds.FreeName(group.name), group.description or (from and L["From %s"]:format(from)) or "",
            function(name, description, private)
                local saved = ns.Builds.Save(name, group.talents, group.class, description, private)
                if not saved then return false end
                selected = "mine:" .. saved
                pane.Refresh()
            end, true)
    end)
    save:SetPoint("LEFT", learn, "RIGHT", 6, 0)
    local full = W.Button(pane, L["Talents"], 80, function()
        local group = Current()
        if group then ns.ShowTalents({ { name = group.name, talents = group.talents, class = group.class } }) end
    end)
    full:SetPoint("LEFT", save, "RIGHT", 6, 0)
    full:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(L["Talents"])
        GameTooltip:AddLine(L["The full-size talent window."], 1, 1, 1, true)
        GameTooltip:Show()
    end)
    full:SetScript("OnLeave", function() GameTooltip:Hide() end)
    local delete = W.Button(pane, L["Delete"], 80, function()
        local group = Current()
        if not (group and group.mine) then return end
        W.Confirm(L["Delete the build \"%s\"?"]:format(group.name), L["Delete"], function()
            ns.Builds.Delete(group.name)
            selected = nil
            pane.Refresh()
        end)
    end)
    delete:SetPoint("BOTTOMRIGHT", pane, "BOTTOMRIGHT", 0, 0)
    local detail = { title, info, treeHolder, legend, learn, save, full, delete }

    local function ShowDetail()
        for _, region in ipairs(detail) do region:SetShown(current ~= nil) end
        if not current then
            title:Show()
            info:Show()
            title:SetText(L["Talent builds"])
            info:SetText("|cff9d9d9d" .. L["Pick one on the left to see its talents next to yours."] .. "|r")
            return
        end
        title:SetText(current.name)
        local lines = {}
        local who
        if current.mine then
            who = "|cff1eff00" .. L["Yours"] .. "|r"
        else
            who = L["Shared by %s"]:format(table.concat(current.owners, ", "))
            if current.seen and current.seen > 0 then who = who .. "|cff9d9d9d, " .. L["seen %s"]:format(ns.Ago(current.seen)) .. "|r" end
        end
        table.insert(lines, who)
        if current.description then table.insert(lines, "|cffd8c8a0" .. current.description .. "|r") end
        local mine = ns.Talents.StringOf("player")
        local spec = current.main and TreeName(current.class, current.main) or L["No points spent"]
        local compare = ""
        if mine then
            local diff = ns.Talents.Difference(current.talents, mine)
            compare = diff == 0 and ("  |cff1eff00" .. L["same as yours"] .. "|r")
                or ("  |cff9d9d9d" .. L["%d points from yours (%s)"]:format(diff, ns.Talents.PointsText(mine)) .. "|r")
        end
        table.insert(lines, ("%s %s%s"):format(spec, SplitText(current.talents), compare))
        -- Others who share these exact talents (in their builds or gear sets).
        local others, seen = {}, {}
        for _, owner in ipairs(current.owners) do seen[owner] = true end
        local function Note(entry)
            local name = ns.ShortName(entry.owner)
            if entry.talents == current.talents and not seen[name] then
                seen[name] = true
                table.insert(others, name)
            end
        end
        for _, build in ipairs(ns.Share.SharedBuilds()) do Note(build) end
        for _, set in ipairs(ns.Share.SharedSets()) do Note(set) end
        if #others > 0 then table.insert(lines, L["Same talents shared by: %s"]:format(table.concat(others, ", "))) end
        info:SetText(table.concat(lines, "\n"))

        local layout = ns.Talents.Layout(current.talents, current.class, mine)
        for i, tree in ipairs(trees) do
            if layout and layout[i] then
                tree:Show()
                FillTree(tree, layout[i], i == current.main)
            else
                tree:Hide()
            end
        end
        -- Learning only adds points: any point you have that the build doesn't means a talent reset,
        -- and that's only at your class trainer.
        local needsReset, missing = false, 0
        for _, tree in ipairs(layout or {}) do
            for _, cell in ipairs(tree.cells) do
                if (cell.other or 0) > cell.rank then needsReset = true end
                missing = missing + math.max(0, cell.rank - (cell.other or 0))
            end
        end
        learn.needsReset = needsReset
        learn:SetEnabled(mine ~= nil and not needsReset and missing > 0)
        local legendText = mine and L["|cffffd100Gold|r: same as yours.  |cffff8020Orange|r: points you don't have.  |cffff4040Red|r: points the build doesn't have."] or ""
        if needsReset then
            legendText = legendText .. "\n|cffff4040" .. L["Needs a talent reset at your class trainer first (red points); Learn only spends unspent points."] .. "|r"
        end
        legend:SetText(legendText)
        delete:SetShown(current.mine and true or false)
        save:SetShown(not current.mine)
        learn:SetShown(mine ~= nil)
        -- The shown buttons in a row along the bottom, left to right.
        local x = X
        for _, button in ipairs({ learn, save, full }) do
            button:ClearAllPoints()
            if button:IsShown() then
                button:SetPoint("BOTTOMLEFT", pane, "BOTTOMLEFT", x, 0)
                x = x + button:GetWidth() + 6
            end
        end
    end

    ---Fill it (query = the Finder's search, lowercase).
    function pane.Refresh(query)
        if query ~= nil then pane.query = query end
        groups = Groups(pane.query or "")
        Sort(groups)
        current = nil
        local y, h, r = 0, 0, 0
        local lastMain = -1
        for _, group in ipairs(groups) do
            if (group.main or 0) ~= lastMain then
                lastMain = group.main or 0
                h = h + 1
                local header = Header(h)
                local count = 0
                for _, other in ipairs(groups) do if (other.main or 0) == lastMain then count = count + 1 end end
                header.icon:SetTexture(group.main and TreeIcon(group.class, group.main) or 134400)
                header.text:SetText(("%s |cff9d9d9d(%d)|r"):format(group.main and TreeName(group.class, group.main) or L["No points spent"], count))
                header:ClearAllPoints()
                header:SetPoint("TOPLEFT", 0, -y)
                header:Show()
                y = y + HEADER_H + 2
            end
            r = r + 1
            local row = Row(r)
            row.group = group
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", 0, -y)
            y = y + ROW_H + 2
            row.icon:SetTexture(group.main and TreeIcon(group.class, group.main) or 134400)
            row.icon:SetDesaturated(group.main == nil)
            local name = group.name
            if #group.entries > 1 then name = name .. " |cff66b3ffx" .. #group.entries .. "|r" end
            row.name:SetText(name)
            row.split:SetText(SplitText(group.talents))
            if group.mine then
                row.who:SetText("|cff1eff00" .. L["Yours"] .. "|r")
            else
                local who = table.concat(group.owners, ", ")
                if group.seen and group.seen > 0 then who = who .. ", " .. ns.Ago(group.seen) end
                row.who:SetText(who)
            end
            if group.key == selected then
                current = group
                row.bg:SetColorTexture(1, 0.82, 0, 0.18)
            else
                row.bg:SetColorTexture(0, 0, 0, 0)
            end
            row:Show()
        end
        for i = h + 1, #headers do headers[i]:Hide() end
        for i = r + 1, #rows do rows[i]:Hide() end
        child:SetHeight(math.max(10, y))
        if #groups == 0 then
            local total = #ns.Share.SharedBuilds() + #ns.Builds.Names()
            empty:SetText(total == 0 and L["No talent builds yet. Gear Sync is new, so it can take a while before other players' builds show up. Save yours below."] or L["Nothing matches."])
            if not ns.db.finder and total == 0 then
                empty:SetText(L["Turn on \"Find what others share\" under My sharing to see shared builds."])
            end
            empty:Show()
        else
            empty:Hide()
        end
        if not current then selected = nil end
        -- Cards with nothing opened: the cards take the pane (the list and detail wait).
        local cardsView = (ns.db.buildView or "cards") == "cards"
        local browsing = cardsView and current == nil
        if viewDrop.Update then viewDrop:Update() end
        toCards:SetShown(cardsView and current ~= nil)
        cardsFrame:SetShown(browsing)
        box:SetShown(not browsing)
        saveMine:ClearAllPoints()
        if browsing then
            for _, region in ipairs(detail) do region:Hide() end
            saveMine:SetPoint("BOTTOMLEFT", pane, "BOTTOMLEFT", 0, 0)
            ns.Safely("builds cards", FillCards)
            return
        end
        saveMine:SetPoint("TOPLEFT", box, "BOTTOMLEFT", 0, -6)
        ns.Safely("builds detail", ShowDetail)
    end

    pane:Hide()
    return pane
end
