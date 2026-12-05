-- The Gear Finder tab, the home of sharing: gear sets and talent builds other Gear Sync players share
-- (and your own builds), and "My sharing" with every sharing option and what of yours goes out.
-- Shared sets open as a browser of cards; pick one to see it on the doll.
-- Search, keep to your class, and see each one against yourself: which items you already have
-- (worn, bags, bank), how far your talents are from the build. Save one as your own, see what you'd
-- still need, view or learn the talents. Nothing here ranks gear: that's wowsims.com's job.

local _, ns = ...
local L = ns.L
local W = ns.W

local page
local mode = "sets"      -- "sets" | "builds" | "mine"
local selectedKey
local query = ""

---How long ago, short: "5m ago", "3h ago", "2d ago".
function ns.Ago(at)
    local seconds = math.max(0, time() - (at or 0))
    if seconds < 60 then return L["just now"] end
    if seconds < 3600 then return L["%dm ago"]:format(math.floor(seconds / 60)) end
    if seconds < 86400 then return L["%dh ago"]:format(math.floor(seconds / 3600)) end
    return L["%dd ago"]:format(math.floor(seconds / 86400))
end

---Every letter of the query in order (so "rbis" finds "Raid BiS").
local function Fuzzy(text, q)
    if q == "" then return true end
    text = text:lower()
    local at = 1
    for i = 1, #q do
        local found = text:find(q:sub(i, i), at, true)
        if not found then return false end
        at = found + 1
    end
    return true
end
ns.FinderMatches = Fuzzy

---A race's name from its ID ("Undead"), or "".
local function RaceName(race)
    local info = race and C_CreatureInfo and C_CreatureInfo.GetRaceInfo and C_CreatureInfo.GetRaceInfo(race)
    return info and info.raceName or ""
end

---"Undead Mage 60" (whatever's known of it).
local function Who(entry)
    local bits = {}
    if entry.race then bits[#bits + 1] = RaceName(entry.race) end
    if entry.class then bits[#bits + 1] = ns.Plan.ClassName(entry.class) end
    if entry.level then bits[#bits + 1] = tostring(entry.level) end
    -- A Battle.net friend on the other faction.
    if entry.faction and entry.faction ~= (UnitFactionGroup and UnitFactionGroup("player")) then
        local color = entry.faction == "Alliance" and "|cff3399ff" or "|cffff4040"
        bits[#bits + 1] = color .. (entry.faction == "Alliance" and L["Alliance"] or L["Horde"]) .. "|r"
    end
    return (table.concat(bits, " "):gsub("^%s+", ""))
end

local function ClassColored(name, class)
    local color = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
    if color and color.colorStr then return "|c" .. color.colorStr .. name .. "|r" end
    return name
end

---How many of a set's pieces you have (worn, bags, bank), and how many it has.
local function HaveCount(entry)
    if not entry.items then return 0, 0 end
    local worn, bags, bank, missing = ns.CountRows(ns.MatchItems(entry.items))
    return worn + bags + bank, worn + bags + bank + missing
end

-- Sorting: newest, most I have (share of the set's pieces), DPS or name; "Reverse" flips it.
local SORT_DEFAULT_DESC = { newest = true, have = true, dps = true, name = false }
local function SortList(list)
    local sort = ns.db.finderSort or "newest"
    if SORT_DEFAULT_DESC[sort] == nil then sort = "newest" end
    local desc = SORT_DEFAULT_DESC[sort]
    if ns.db.finderSortReverse then desc = not desc end
    local function Value(entry)
        if sort == "newest" then return entry.rev or entry.seen or 0 end
        if sort == "dps" then
            local shown = entry.dps and not ns.Dps.LooksWrong(entry.dps, entry.items, entry.talents, entry.token)
            return shown and entry.dps.value or -1
        end
        if sort == "have" then
            local have, total = HaveCount(entry)
            return have / math.max(1, total)
        end
        return entry.name:lower()
    end
    for _, entry in ipairs(list) do entry.sortValue = Value(entry) end
    table.sort(list, function(a, b)
        if a.sortValue ~= b.sortValue then
            if desc then return a.sortValue > b.sortValue end
            return a.sortValue < b.sortValue
        end
        if a.name:lower() ~= b.name:lower() then return a.name:lower() < b.name:lower() end
        return (a.owner or "") < (b.owner or "")
    end)
    for _, entry in ipairs(list) do entry.sortValue = nil end
    return list
end

local function Entries()
    local myClass = select(2, UnitClass("player"))
    local list = {}
    local source
    if mode == "mine" then
        for _, name in ipairs(ns.Sets.Names()) do
            local set = ns.Sets.All()[name]
            table.insert(list, { kind = "set", name = name, owner = L["You"], mine = true, private = set.private,
                description = set.description, id = "set:" .. name })
        end
        for _, name in ipairs(ns.Builds.Names()) do
            local build = ns.Builds.All()[name]
            table.insert(list, { kind = "build", name = name, owner = L["You"], mine = true, private = build.private,
                description = build.description, id = "build:" .. name })
        end
        return list
    elseif mode == "sets" then
        source = {}
        -- Your own sets among the shared ones (setting "Show mine", on by default), shared or not.
        if ns.db.finderShowMine ~= false then
            for _, name in ipairs(ns.Sets.Names()) do
                local set = ns.Sets.All()[name]
                local plan = set.plan or {}
                table.insert(source, { owner = L["You"], mine = true, id = "set:" .. name, name = name,
                    description = set.description, class = plan.class or myClass, talents = plan.talents,
                    items = set.items, dps = set.dps, token = "me\t" .. name, seen = set.saved, rev = set.rev or set.saved,
                    shirt = set.shirt, tabard = set.tabard, private = set.private, ownSet = set })
            end
        end
        for _, set in ipairs(ns.Share.SharedSets()) do table.insert(source, set) end
    else
        source = {}
        for _, name in ipairs(ns.Builds.Names()) do
            local build = ns.Builds.All()[name]
            table.insert(source, { owner = L["You"], mine = true, name = name, description = build.description,
                class = build.class, talents = build.talents, seen = build.saved })
        end
        for _, build in ipairs(ns.Share.SharedBuilds()) do table.insert(source, build) end
    end
    for _, entry in ipairs(source) do
        -- Only your own class: the gear and talents are for what you play, and the model is you.
        local classOk = entry.class == nil or entry.class == myClass
        local dpsOk = not ns.db.finderDpsOnly or (entry.dps ~= nil and not ns.Dps.LooksWrong(entry.dps, entry.items, entry.talents, entry.token))
        local fight = entry.dps and entry.dps.fight or ""
        local text = table.concat({ entry.name, entry.owner, entry.description or "", entry.class and ns.Plan.ClassName(entry.class) or "", fight }, " ")
        if classOk and dpsOk and Fuzzy(text, query) then table.insert(list, entry) end
    end
    return SortList(list)
end

local function KeyOf(entry) return (entry.owner or "") .. "\t" .. (entry.id or entry.name) end

---"You have 9 of 16 (5 worn, 3 in bags, 1 in bank)".
local function HaveText(rows)
    local worn, bags, bank, missing = ns.CountRows(rows)
    local have = worn + bags + bank
    local parts = {}
    if worn > 0 then table.insert(parts, L["%d worn"]:format(worn)) end
    if bags > 0 then table.insert(parts, L["%d in bags"]:format(bags)) end
    if bank > 0 then table.insert(parts, L["%d in bank"]:format(bank)) end
    local color = missing == 0 and "|cff1eff00" or "|cffffd100"
    local text = color .. L["You have %d of %d"]:format(have, have + missing) .. "|r"
    if #parts > 0 then text = text .. " (" .. table.concat(parts, ", ") .. ")" end
    return text
end

local function TalentsText(talents, class)
    if not talents then return nil end
    local text = L["Talents %s"]:format(ns.Talents.PointsText(talents))
    if class and class ~= select(2, UnitClass("player")) then return text end
    local mine = ns.Talents.StringOf("player")
    if not mine then return text end
    local diff = ns.Talents.Difference(talents, mine)
    if diff == 0 then return text .. ", |cff1eff00" .. L["same as yours"] .. "|r" end
    return text .. ", " .. L["%d points from yours"]:format(diff)
end

---Players (and you) who share the exact same talents.
local function UsedBy(talents, except)
    local names, seen = {}, {}
    for _, build in ipairs(ns.Share.SharedBuilds()) do
        if build.talents == talents and build.owner ~= except and not seen[build.owner] then
            seen[build.owner] = true
            table.insert(names, ns.ShortName(build.owner))
        end
    end
    for _, set in ipairs(ns.Share.SharedSets()) do
        if set.talents == talents and set.owner ~= except and not seen[set.owner] then
            seen[set.owner] = true
            table.insert(names, ns.ShortName(set.owner))
        end
    end
    return names
end

---Open the Finder on My sharing.
function ns.ShowMySharing()
    mode, selectedKey = "mine", nil
    ns.Toggle("finder")
end

---Open the Finder on one of its tabs ("sets", "builds" or "mine"); the tour uses it.
---With stay, only switch the Finder's tab (no window change), refreshing it if it's showing.
function ns.ShowFinderMode(which, stay)
    mode, selectedKey = which, nil
    if not stay then
        ns.Toggle("finder")
    elseif page and page:IsVisible() and page.Refresh then
        page.Refresh()
    end
end

---Which Finder tab is showing ("sets", "builds" or "mine").
function ns.FinderMode() return mode end

function ns.CreateFinderPage(frame, size)
    page = frame
    local leftW, rightX, height = size.leftWidth, size.rightX, size.height
    local current -- the picked entry
    local labels = {}

    -- Layout: tabs and search on top, sort/view/filters on the second row, then the content.
    -- Picked set: the doll on the left, everything you can do with it in one column on the right.
    local TOP = -58                      -- where the content starts
    local COL_X = 412                    -- the action column (next to the doll)
    local COL_W = size.width - COL_X
    local MID_X = leftW + 12             -- builds: text between the list and the column
    local MID_W = COL_X - MID_X - 10
    local function At(region, x, y, w)
        region:ClearAllPoints()
        region:SetPoint("TOPLEFT", page, "TOPLEFT", x, y)
        if w then region:SetWidth(w) end
    end

    -- The line the mode tabs stand on: gold in Classic, the pane's border color in flat themes.
    local tabLine = page:CreateTexture(nil, "ARTWORK")
    tabLine:SetHeight(1)
    tabLine:SetPoint("TOPLEFT", page, "TOPLEFT", 0, -24)
    tabLine:SetPoint("TOPRIGHT", page, "TOPRIGHT", 0, -24)
    local function ColorTabLine()
        local p = ns.Theme and ns.Theme.Palette()
        local edge = p and p.flat and p.paneEdge
        if edge then tabLine:SetColorTexture(edge[1], edge[2], edge[3], edge[4] or 1)
        else tabLine:SetColorTexture(0.6, 0.5, 0.3, 0.5) end
    end
    ColorTabLine()
    if ns.Theme and ns.Theme.OnChange then ns.Theme.OnChange(ColorTabLine) end

    local function ModeTab(text, value)
        local tab = W.Tab(page, text, function()
            mode, selectedKey = value, nil
            page.Refresh()
        end, tabLine)
        tab.mode = value
        return tab
    end
    local setsButton = ModeTab(L["Sets"], "sets")
    setsButton:SetPoint("TOPLEFT", 0, 0)
    local buildsButton = ModeTab(L["Builds"], "builds")
    buildsButton:SetPoint("LEFT", setsButton, "RIGHT", -6, 0)
    local mineButton = ModeTab(L["My sharing"], "mine")
    mineButton:SetPoint("LEFT", buildsButton, "RIGHT", -6, 0)
    local modeTabs = { setsButton, buildsButton, mineButton }

    local search = W.EditBox(page, 170)
    search:SetPoint("TOPRIGHT", page, "TOPRIGHT", -4, -1)
    search:SetMaxLetters(40)
    search:SetScript("OnTextChanged", function(self)
        query = strtrim(self:GetText() or ""):lower()
        page.Refresh()
    end)
    local searchHint = W.Text(search, "GameFontDisableSmall", L["Search"])
    searchHint:SetPoint("LEFT", 4, 0)

    local dpsOnly = W.Check(page, L["Only sets with a DPS"], function() return ns.db.finderDpsOnly end, function(value)
        ns.db.finderDpsOnly = value
        page.Refresh()
    end)
    dpsOnly:SetPoint("TOPLEFT", 362, -29)
    local showMine = W.Check(page, L["Show mine"], function() return ns.db.finderShowMine ~= false end, function(value)
        ns.db.finderShowMine = value
        page.Refresh()
    end)
    -- Right after the DPS one's label, so a longer translation pushes it along instead of overlapping.
    showMine:SetPoint("LEFT", dpsOnly.label, "RIGHT", 14, 0)

    local list = W.List(page, leftW, height + TOP - 50, function(label)
        local entry = labels[label]
        if mode == "mine" and entry then
            -- Clicking one of yours switches it between shared and kept to yourself.
            if entry.kind == "set" then ns.Sets.SetPrivate(entry.name, not entry.private) else ns.Builds.SetPrivate(entry.name, not entry.private) end
            page.Refresh()
            return
        end
        selectedKey = entry and KeyOf(entry) or nil
        page.Refresh()
    end, function(label)
        local entry = labels[label]
        return entry and entry.description
    end)
    list:SetPoint("TOPLEFT", 0, TOP)
    -- "Nothing here" text: inside the list (Builds, My sharing) or where the cards go (Sets).
    local empty = W.Text(page, "GameFontDisable")
    empty:SetWidth(leftW - 20)
    local function PlaceEmpty(sets)
        empty:ClearAllPoints()
        if sets then
            empty:SetPoint("TOPLEFT", page, "TOPLEFT", 10, TOP - 12)
            empty:SetWidth(size.width - 20)
        else
            empty:SetPoint("TOPLEFT", list, "TOPLEFT", 10, -10)
            empty:SetWidth(leftW - 20)
        end
    end

    local count = W.Text(page, "GameFontDisableSmall")
    count:SetPoint("TOPLEFT", list, "BOTTOMLEFT", 2, -6)
    count:SetWidth(leftW)
    local saveTalents = W.Button(page, L["Save my talents as a build"], leftW, function()
        local talents = ns.Talents.StringOf("player")
        if not talents or talents == "" then
            ns.Print(L["Your talents can't be read right now."], true)
            return
        end
        ns.EditSetWindow(L["Save your talents as a build"], "", "", function(name, description, private)
            local saved = ns.Builds.Save(name, talents, select(2, UnitClass("player")), description, private)
            if not saved then return false end
            mode, selectedKey = "builds", L["You"] .. "\t" .. saved
            page.Refresh()
        end)
    end)
    saveTalents:SetPoint("TOPLEFT", list, "BOTTOMLEFT", 0, -24)

    -- Right side
    local title = W.Text(page, "GameFontNormal")
    title:SetPoint("TOPLEFT", rightX, 0)
    title:SetWidth(ns.DOLL_WIDTH)
    title:SetWordWrap(false)
    local info = W.Text(page, "GameFontHighlightSmall")
    info:SetPoint("TOPLEFT", rightX, -16)
    info:SetWidth(ns.DOLL_WIDTH)
    info:SetWordWrap(true)
    info:SetSpacing(2)
    local doll = ns.CreateDoll(page)
    doll:SetPoint("TOPLEFT", rightX, -30)
    local summary = W.Text(page, "GameFontHighlightSmall")
    summary:SetPoint("TOPLEFT", rightX, -(30 + ns.DOLL_HEIGHT + 2))
    summary:SetWidth(ns.DOLL_WIDTH)
    summary:SetWordWrap(true)
    summary:SetSpacing(3)
    -- Builds: text instead of the doll.
    local details = W.Text(page, "GameFontHighlight")
    details:SetPoint("TOPLEFT", rightX, -40)
    details:SetWidth(ns.DOLL_WIDTH)
    details:SetSpacing(4)

    -- My sharing: every sharing option, and what of yours goes out.
    local mineFrame = CreateFrame("Frame", nil, page)
    mineFrame:SetPoint("TOPLEFT", rightX, -32)
    mineFrame:SetSize(size.width - rightX, height - 32)
    local mineTitle = W.Header(mineFrame, L["My sharing"], size.width - rightX)
    mineTitle:SetPoint("TOPLEFT", 0, 0)
    local mineY = -26
    local function MineCheck(text, note, key, after)
        local check = W.Check(mineFrame, text, function() return ns.db[key] end, function(value)
            ns.db[key] = value
            if after then after(value) end
            page.Refresh()
        end)
        check:SetPoint("TOPLEFT", 0, mineY)
        local hint = W.Text(mineFrame, "GameFontDisableSmall", note)
        hint:SetPoint("TOPLEFT", 28, mineY - 22)
        hint:SetWidth(size.width - rightX - 30)
        mineY = mineY - 50
        return check
    end
    -- Who your sets and builds go to: None (sharing off) or one of four (Everyone is the default).
    local CHOICES = { "none", "everyone", "guildparty", "guild", "party" }
    local CHOICE_TEXT = { none = L["None"], everyone = L["Everyone"], guildparty = L["Guild and party"], guild = L["Guild only"], party = L["Party only"] }
    local function Choice() return ns.db.share and ns.Share.Scope() or "none" end
    local scopeLabel = W.Text(mineFrame, "GameFontNormal", L["Share my gear sets and talent builds with"])
    scopeLabel:SetPoint("TOPLEFT", 4, mineY)
    mineFrame.choices = {}
    for i, choice in ipairs(CHOICES) do
        local check = W.Check(mineFrame, CHOICE_TEXT[choice], function() return Choice() == choice end, function()
            local wasOn = ns.db.share
            if choice == "none" then
                ns.db.share = false
                if wasOn then ns.Share.SharingChanged() end
            else
                ns.db.shareTo = choice
                ns.db.share = true
                if wasOn then ns.Share.ScopeChanged() else ns.Share.SharingChanged() end
            end
            page.Refresh()
        end)
        check:SetPoint("TOPLEFT", ((i - 1) % 2) * 170, mineY - 18 - math.floor((i - 1) / 2) * 24)
        check:SetScript("OnShow", function(self) self:SetChecked(Choice() == choice) end)
        check.choice = choice
        table.insert(mineFrame.choices, check)
    end
    local scopeHint = W.Text(mineFrame, "GameFontDisableSmall",
        L["Everyone: all Gear Sync players on your faction. Party also means your raid. The Gear Finder only shows each player sets for their own class, so your sets show to players of your class. Click a set or build on the left to keep just that one to yourself."])
    scopeHint:SetPoint("TOPLEFT", 4, mineY - 94)
    scopeHint:SetWidth(size.width - rightX - 10)
    mineY = mineY - 126
    MineCheck(L["Find what others share"],
        L["Joins a hidden addon channel to hear everyone's shared sets and builds (it never shows in chat)."],
        "finder", function() if ns.Share.net then ns.Share.net.UpdateChannel() end end)
    MineCheck(L["Battle.net friends too"],
        L["When you share with everyone, your Battle.net friends on any realm or faction get your sets too, and you get theirs."],
        "shareBNet")
    MineCheck(L["Gear set links in chat"],
        L["Link puts [WowSims: set name] in chat; other Gear Sync players click it to see the set."], "chatLinks")
    local mineStatus = W.Text(mineFrame, "GameFontHighlight")
    mineStatus:SetPoint("TOPLEFT", 0, mineY - 6)
    mineStatus:SetWidth(size.width - rightX)
    mineStatus:SetSpacing(4)
    local sendNow = W.Button(mineFrame, L["Send my shares now"], 150, function()
        ns.Share.SendAll(true)
        ns.Print(L["Sending your shared sets and builds again."], true)
        page.Refresh()
    end)
    sendNow:SetPoint("BOTTOMLEFT", 0, 0)

    local buttonY = -(height - 22)
    local function Rows() return current and current.items and ns.MatchItems(current.items) or {} end
    local function Plan() return current and { class = current.class, talents = current.talents } or nil end
    local saveButton = W.Button(page, L["Save as mine"], 75, function()
        if not current then return end
        if mode == "sets" then
            ns.EditSetWindow(L["Save this as a gear set"], ns.Sets.FreeName(current.name),
                current.description or L["From %s"]:format(ns.ShortName(current.owner)), function(name, description, private, dps, fight)
                    if ns.Sets.All()[name] then
                        ns.Print(L["There's already a set called \"%s\". Pick another name, or delete that one first."]:format(name), true)
                        return false
                    end
                    local saved = ns.Sets.SaveItems(name, current.items, "shared", description, Plan(), private)
                    if saved and dps then ns.Sets.SetDps(saved, dps, fight, "typed") end
                end, true, { value = current.dps and current.dps.value, fight = current.dps and current.dps.fight, items = current.items,
                    talents = current.talents, token = current.token })
        else
            ns.EditSetWindow(L["Save this build as yours"], ns.Builds.FreeName(current.name), current.description or L["From %s"]:format(ns.ShortName(current.owner)),
                function(name, description, private)
                    local saved = ns.Builds.Save(name, current.talents, current.class, description, private)
                    if not saved then return false end
                    mode, selectedKey = "builds", L["You"] .. "\t" .. saved
                    page.Refresh()
                end, true)
        end
    end)
    saveButton:SetPoint("TOPLEFT", rightX, buttonY)
    local needButton = W.Button(page, L["Still need"], 75, function()
        if current and current.items then ns.ShowStillNeed(Rows(), ("%s (%s)"):format(current.name, ns.ShortName(current.owner))) end
    end)
    needButton:SetPoint("LEFT", saveButton, "RIGHT", 6, 0)
    local talentsButton = W.Button(page, L["Talents"], 75, function()
        if current and current.talents then
            ns.ShowTalents({ { name = ("%s (%s)"):format(current.name, ns.ShortName(current.owner)), talents = current.talents, class = current.class } })
        end
    end)
    talentsButton:SetPoint("LEFT", needButton, "RIGHT", 6, 0)
    local equipButton = W.Button(page, L["Equip"], 75, function()
        if current and current.items then ns.Sets.EquipRows(Rows(), current.name) end
    end)
    equipButton:SetPoint("LEFT", talentsButton, "RIGHT", 6, 0)
    -- Check a reported DPS yourself: the exporter opens with you wearing this set, to paste into the sim.
    local simButton = W.Button(page, L["Sim it myself"], 75, function()
        if not (current and current.items) then return end
        local info
        if current.mine then
            info = ns.ExportInfoFromPlan(current.ownSet and current.ownSet.plan, current.ownSet)
        else
            -- Someone else's set: the sim gets their character (level, race, talents), not yours.
            info = { name = current.owner, level = current.level, race = current.race,
                faction = current.faction, talents = current.talents, professions = current.professions }
        end
        ns.ExportItems(current.items, current.name, info)
    end)
    simButton:SetPoint("LEFT", equipButton, "RIGHT", 6, 0)
    simButton:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(L["Sim it myself"])
        GameTooltip:AddLine(L["Opens the WowSims Exporter with you wearing this set, so you can sim it on wowsims.com and see the DPS yourself."], 1, 1, 1, true)
        GameTooltip:Show()
    end)
    simButton:SetScript("OnLeave", function() GameTooltip:Hide() end)
    local deleteButton = W.Button(page, L["Delete"], 94, function()
        if not (current and current.mine) then return end
        local name = current.name
        W.Confirm(L["Delete the build \"%s\"?"]:format(name), L["Delete"], function()
            ns.Builds.Delete(name)
            selectedKey = nil
            page.Refresh()
        end)
    end)
    deleteButton:SetPoint("LEFT", talentsButton, "RIGHT", 6, 0)

    -- The browser: with no set picked, shared sets show as cards (8 a page), sorted by newest,
    -- by how many pieces you already have, or by name. Click a card to open it on the doll.
    local CARD_W, CARD_H, CARD_GAP = 200, 122, 8
    local PER_PAGE = 9
    local ICON_SLOTS = { INVSLOT_MAINHAND, INVSLOT_HEAD, INVSLOT_SHOULDER, INVSLOT_CHEST, INVSLOT_LEGS, INVSLOT_HAND,
        INVSLOT_TRINKET1, INVSLOT_TRINKET2 }
    local browse = CreateFrame("Frame", nil, page)
    browse:SetPoint("TOPLEFT", 0, TOP)
    browse:SetSize(size.width, height + TOP)
    -- The cards sit in their own frame so they can move down under the "brand new" notice.
    local grid = CreateFrame("Frame", nil, browse)
    grid:SetPoint("TOPLEFT", 0, 0)
    grid:SetSize(size.width, height + TOP)
    -- While nobody else's sets have reached you: a notice on top saying Gear Sync is new.
    local NOTICE_H = 58
    local notice = CreateFrame("Frame", nil, browse, "BackdropTemplate")
    notice:SetPoint("TOPLEFT", 0, 0)
    notice:SetSize(size.width, NOTICE_H)
    notice:SetBackdrop(W.BACKDROP)
    notice:SetBackdropColor(0.25, 0.18, 0.02, 0.6)
    notice:SetBackdropBorderColor(1, 0.82, 0)
    if ns.Theme then ns.Theme.Pane(notice, { backdrop = W.BACKDROP }) end
    local noticeIcon = notice:CreateTexture(nil, "ARTWORK")
    noticeIcon:SetSize(40, 40)
    noticeIcon:SetPoint("LEFT", 10, 0)
    noticeIcon:SetTexture(ns.LOGO or "Interface\\Icons\\INV_Misc_Note_01")
    local noticeTitle = W.Text(notice, "GameFontNormal", L["Gear Sync is brand new!"])
    noticeTitle:SetPoint("TOPLEFT", 60, -9)
    local noticeText = W.Text(notice, "GameFontHighlightSmall",
        L["Nobody else's sets have reached you yet. As more players pick up Gear Sync, their sets show up here by themselves, so it can take a while. Check back!"])
    noticeText:SetPoint("TOPLEFT", 60, -25)
    noticeText:SetWidth(size.width - 72)
    noticeText:SetJustifyH("LEFT")
    notice:Hide()
    local browsePage = 1
    -- Sorting: a dropdown (newest, most I have, DPS, name) and a button that flips the order.
    local SORTS = {
        { value = "newest", text = L["Newest"], tip = L["The most recently shared or changed first."] },
        { value = "have", text = L["Most I have"], tip = L["Sets you already own the most pieces of first (worn, bags or bank)."] },
        { value = "dps", text = L["DPS"], tip = L["Highest reported DPS first. Sets without one go last."] },
        { value = "name", text = L["Name"], tip = L["A to Z by the set's name."] } }
    local sortDrop = W.Dropdown(page, 130, SORTS, function() return ns.db.finderSort or "newest" end, function(value)
        ns.db.finderSort, ns.db.finderSortReverse = value, false
        browsePage = 1
        page.Refresh()
    end)
    -- Labels in front of the dropdowns: they only show the current choice otherwise.
    local sortLabel = W.Text(page, "GameFontNormal", L["Sort:"])
    sortLabel:SetPoint("TOPLEFT", 0, -35)
    sortDrop:SetPoint("TOPLEFT", 38, -30)
    sortDrop:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(L["Sort by"])
        GameTooltip:AddLine(L["Newest, Most I have, DPS or Name. The arrow next to it flips the order."], 1, 1, 1, true)
        GameTooltip:Show()
    end)
    sortDrop:SetScript("OnLeave", function() GameTooltip:Hide() end)
    local reverse = CreateFrame("Button", nil, page, "UIPanelButtonTemplate")
    reverse:SetSize(26, 22)
    reverse:SetPoint("LEFT", sortDrop, "RIGHT", 4, 0)
    local arrowHolder = CreateFrame("Frame", nil, reverse) -- kept out of the theme's button skin
    arrowHolder:SetAllPoints()
    arrowHolder:SetFrameLevel(reverse:GetFrameLevel() + 2)
    reverse.arrow = arrowHolder:CreateTexture(nil, "OVERLAY")
    reverse.arrow:SetSize(14, 14)
    reverse.arrow:SetPoint("CENTER")
    reverse.arrow:SetTexture("Interface\\ChatFrame\\ChatFrameExpandArrow")
    reverse:SetScript("OnClick", function()
        ns.db.finderSortReverse = not ns.db.finderSortReverse
        browsePage = 1
        page.Refresh()
    end)
    reverse:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(L["Sort the other way"])
        GameTooltip:Show()
    end)
    reverse:SetScript("OnLeave", function() GameTooltip:Hide() end)
    -- View: cards, small paper dolls (every slot in its place), or a list (one line each).
    local VIEWS = {
        { value = "dolls", text = L["Paper dolls"], tip = L["A small character sheet per set, every piece in its slot. Six a page. The 3D model is always your own character wearing the set: the game only lets addons show your model, not the sharer's."] },
        { value = "cards", text = L["Cards"], tip = L["A box per set: its main pieces, how many you have, DPS or talents. Nine a page."] },
        { value = "list", text = L["List"], tip = L["One line per set, the most on a page."] } }
    local viewDrop = W.Dropdown(page, 112, VIEWS, function() return ns.db.finderView or "cards" end, function(value)
        ns.db.finderView = value
        browsePage = 1
        page.Refresh()
    end)
    local viewLabel = W.Text(page, "GameFontNormal", L["View:"])
    viewLabel:SetPoint("TOPLEFT", 206, -35)
    viewDrop:SetPoint("TOPLEFT", 244, -30)
    viewDrop:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(L["View"])
        GameTooltip:AddLine(L["Paper dolls: a small character sheet per set. Cards: a box per set with its main pieces. List: one line per set."], 1, 1, 1, true)
        GameTooltip:Show()
    end)
    viewDrop:SetScript("OnLeave", function() GameTooltip:Hide() end)
    local setsControls = { sortLabel, sortDrop, reverse, viewLabel, viewDrop }

    -- Paper doll view: four sets a page, each a small character sheet.
    local MINI_W, MINI_H, MINI_GAP, MINI_STEP, MINI_SLOT = 200, 190, 8, 19, 18
    local MINI_PAGE = 6
    local MINI_LEFT = { INVSLOT_HEAD, INVSLOT_NECK, INVSLOT_SHOULDER, INVSLOT_BACK, INVSLOT_CHEST, INVSLOT_WRIST }
    local MINI_RIGHT = { INVSLOT_HAND, INVSLOT_WAIST, INVSLOT_LEGS, INVSLOT_FEET, INVSLOT_FINGER1, INVSLOT_FINGER2,
        INVSLOT_TRINKET1, INVSLOT_TRINKET2 }
    local MINI_BOTTOM = { INVSLOT_MAINHAND, INVSLOT_OFFHAND, INVSLOT_RANGED }
    local minis = {}
    local function CreateMini(i)
        local card = CreateFrame("Button", nil, grid, "BackdropTemplate")
        card:SetBackdrop(W.BACKDROP)
        card:SetBackdropColor(0.1, 0.1, 0.1, 0.5)
        card:SetBackdropBorderColor(0.4, 0.4, 0.4)
        if ns.Theme then ns.Theme.Pane(card, { backdrop = W.BACKDROP }) end
        card:SetSize(MINI_W, MINI_H)
        card:SetPoint("TOPLEFT", ((i - 1) % 3) * (MINI_W + MINI_GAP), -math.floor((i - 1) / 3) * (MINI_H + MINI_GAP))
        card:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
        card.name = W.Text(card, "GameFontNormal")
        card.name:SetPoint("TOPLEFT", 8, -6)
        card.name:SetWidth(MINI_W - 16)
        card.name:SetWordWrap(false)
        card.by = W.Text(card, "GameFontHighlightSmall")
        card.by:SetPoint("TOPLEFT", 8, -20)
        card.by:SetWidth(MINI_W - 16 - 92)
        card.by:SetWordWrap(false)
        card.slots = {}
        local function Slot(slotId, x, y)
            local icon = card:CreateTexture(nil, "ARTWORK")
            icon:SetSize(MINI_SLOT, MINI_SLOT)
            icon:SetPoint("TOPLEFT", x, y)
            card.slots[slotId] = icon
        end
        for j, slotId in ipairs(MINI_LEFT) do Slot(slotId, 8, -36 - (j - 1) * MINI_STEP) end
        for j, slotId in ipairs(MINI_RIGHT) do Slot(slotId, MINI_W - 8 - MINI_SLOT, -36 - (j - 1) * MINI_STEP) end
        for j, slotId in ipairs(MINI_BOTTOM) do Slot(slotId, 8 + 34 + (j - 1) * MINI_STEP, -36 - 6 * MINI_STEP - 4) end
        -- "You have" on the name line's right, the class/DPS line next to the weapons, and a small
        -- model dressed in the set between the slot columns.
        card.have = W.Text(card, "GameFontHighlightSmall")
        card.have:SetPoint("TOPRIGHT", card, "TOPRIGHT", -8, -20)
        card.have:SetWidth(90)
        card.have:SetJustifyH("RIGHT")
        card.have:SetWordWrap(false)
        card.line = W.Text(card, "GameFontHighlightSmall")
        card.line:SetPoint("TOPLEFT", card, "TOPLEFT", 8 + 34 + 3 * MINI_STEP + 4, -36 - 6 * MINI_STEP - 2)
        card.line:SetWidth(MINI_W - (8 + 34 + 3 * MINI_STEP + 4) - 8 - MINI_SLOT - 4)
        card.line:SetJustifyH("LEFT")
        card.line:SetWordWrap(true)
        local model = CreateFrame("DressUpModel", nil, card)
        model:SetPoint("TOPLEFT", 8 + MINI_SLOT + 4, -36)
        model:SetPoint("BOTTOMRIGHT", card, "TOPRIGHT", -(8 + MINI_SLOT + 4), -36 - 6 * MINI_STEP + 2)
        model:EnableMouse(false)
        function model.Dress() ns.DressModel(model) end
        model:SetScript("OnModelLoaded", function() model.Dress() end)
        card.model = model
        card:SetScript("OnClick", function(self)
            if not self.entry then return end
            selectedKey = KeyOf(self.entry)
            page.Refresh()
        end)
        card:SetScript("OnEnter", function(self)
            local entry = self.entry
            if not entry then return end
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(entry.name)
            if entry.description then GameTooltip:AddLine(entry.description, 0.85, 0.78, 0.63, true) end
            GameTooltip:AddLine(L["Click to see it on the doll."], 0.6, 0.6, 0.6)
            GameTooltip:Show()
        end)
        card:SetScript("OnLeave", function() GameTooltip:Hide() end)
        minis[i] = card
        return card
    end
    local cards = {}
    local function CreateCard(i)
        local card = CreateFrame("Button", nil, grid, "BackdropTemplate")
        card:SetBackdrop(W.BACKDROP)
        card:SetBackdropColor(0.1, 0.1, 0.1, 0.5)
        card:SetBackdropBorderColor(0.4, 0.4, 0.4)
        if ns.Theme then ns.Theme.Pane(card, { backdrop = W.BACKDROP }) end
        card:SetSize(CARD_W, CARD_H)
        card:SetPoint("TOPLEFT", ((i - 1) % 3) * (CARD_W + CARD_GAP), -math.floor((i - 1) / 3) * (CARD_H + CARD_GAP))
        card:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
        card.name = W.Text(card, "GameFontNormal")
        card.name:SetPoint("TOPLEFT", 8, -7)
        card.name:SetWidth(CARD_W - 16)
        card.name:SetWordWrap(false)
        card.by = W.Text(card, "GameFontHighlightSmall")
        card.by:SetPoint("TOPLEFT", 8, -23)
        card.by:SetWidth(CARD_W - 16)
        card.by:SetWordWrap(false)
        card.icons = {}
        for j = 1, #ICON_SLOTS do
            local icon = card:CreateTexture(nil, "ARTWORK")
            icon:SetSize(21, 21)
            icon:SetPoint("TOPLEFT", 8 + (j - 1) * 23, -40)
            icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
            card.icons[j] = icon
        end
        card.have = W.Text(card, "GameFontHighlightSmall")
        card.have:SetPoint("TOPLEFT", 8, -68)
        card.have:SetWidth(CARD_W - 16)
        card.have:SetWordWrap(false)
        card.talents = W.Text(card, "GameFontDisableSmall")
        card.talents:SetPoint("TOPLEFT", 8, -82)
        card.talents:SetWidth(CARD_W - 16)
        card.talents:SetWordWrap(false)
        card.description = W.Text(card, "GameFontDisableSmall")
        card.description:SetPoint("TOPLEFT", 8, -98)
        card.description:SetWidth(CARD_W - 16)
        card.description:SetWordWrap(false)
        card:SetScript("OnClick", function(self)
            if not self.entry then return end
            selectedKey = KeyOf(self.entry)
            page.Refresh()
        end)
        card:SetScript("OnEnter", function(self)
            local entry = self.entry
            if not entry then return end
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(entry.name)
            GameTooltip:AddLine(L["by %s, seen %s"]:format(ns.ShortName(entry.owner), ns.Ago(entry.seen)), 1, 1, 1)
            if entry.description then GameTooltip:AddLine(entry.description, 0.85, 0.78, 0.63, true) end
            GameTooltip:AddLine(L["Click to see it on the doll."], 0.6, 0.6, 0.6)
            GameTooltip:Show()
        end)
        card:SetScript("OnLeave", function() GameTooltip:Hide() end)
        cards[i] = card
        return card
    end
    -- List view: one line per set, the most on a page.
    local LROW_H, LROW_GAP = 30, 2
    local listRows = {}
    local function CreateListRow(i)
        local row = CreateFrame("Button", nil, grid, "BackdropTemplate")
        row:SetBackdrop(W.BACKDROP)
        row:SetBackdropColor(0.1, 0.1, 0.1, 0.5)
        row:SetBackdropBorderColor(0.3, 0.3, 0.3)
        if ns.Theme then ns.Theme.Pane(row, { backdrop = W.BACKDROP }) end
        row:SetSize(size.width, LROW_H)
        row:SetPoint("TOPLEFT", 0, -(i - 1) * (LROW_H + LROW_GAP))
        row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
        row.icon = row:CreateTexture(nil, "ARTWORK")
        row.icon:SetSize(22, 22)
        row.icon:SetPoint("LEFT", 5, 0)
        row.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
        local function Line(font, x, y, width)
            local text = W.Text(row, font)
            text:SetPoint("TOPLEFT", x, y)
            text:SetWidth(width)
            text:SetJustifyH("LEFT")
            text:SetWordWrap(false)
            return text
        end
        row.name = Line("GameFontNormal", 34, -3, 210)
        row.by = Line("GameFontHighlightSmall", 34, -17, 210)
        row.have = Line("GameFontHighlightSmall", 252, -3, 170)
        row.line = Line("GameFontDisableSmall", 252, -17, 170)
        row.description = Line("GameFontDisableSmall", 430, -10, size.width - 438)
        row:SetScript("OnClick", function(self)
            if not self.entry then return end
            selectedKey = KeyOf(self.entry)
            page.Refresh()
        end)
        row:SetScript("OnEnter", function(self)
            local entry = self.entry
            if not entry then return end
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(entry.name)
            GameTooltip:AddLine(L["by %s, seen %s"]:format(ns.ShortName(entry.owner), ns.Ago(entry.seen)), 1, 1, 1)
            if entry.description then GameTooltip:AddLine(entry.description, 0.85, 0.78, 0.63, true) end
            GameTooltip:AddLine(L["Click to see it on the doll."], 0.6, 0.6, 0.6)
            GameTooltip:Show()
        end)
        row:SetScript("OnLeave", function() GameTooltip:Hide() end)
        listRows[i] = row
        return row
    end

    local prevPage = W.Button(browse, L["Previous"], 90, function()
        browsePage = math.max(1, browsePage - 1)
        page.Refresh()
    end)
    prevPage:SetPoint("BOTTOMLEFT", 0, 0)
    local nextPage = W.Button(browse, L["Next"], 90, function()
        browsePage = browsePage + 1
        page.Refresh()
    end)
    nextPage:SetPoint("BOTTOMRIGHT", 0, 0)
    local pageText = W.Text(browse, "GameFontHighlightSmall")
    pageText:SetPoint("BOTTOM", 0, 6)
    pageText:SetJustifyH("CENTER")

    ---Counts of what you have of a set: have, total.
    local function Have(entry)
        local worn, bags, bank, missing = ns.CountRows(ns.MatchItems(entry.items or {}))
        return worn + bags + bank, worn + bags + bank + missing
    end

    local function FillBrowser(entries)
        -- Entries come filtered and sorted (Entries); the picked sort shows an arrow for its direction.
        local sort = ns.db.finderSort or "newest"
        sortDrop:Update()
        local desc = SORT_DEFAULT_DESC[sort]
        if ns.db.finderSortReverse then desc = not desc end
        reverse.arrow:SetRotation(desc and -math.pi / 2 or math.pi / 2)
        viewDrop:Update()
        local list = entries
        local view = ns.db.finderView or "cards"
        local dolls, listView = view == "dolls", view == "list"
        -- Nobody else's sets yet (only yours): the notice takes the top row.
        local newbie = #list > 0 and #ns.Share.SharedSets() == 0
        notice:SetShown(newbie)
        grid:ClearAllPoints()
        grid:SetPoint("TOPLEFT", 0, newbie and -(NOTICE_H + 8) or 0)
        grid:SetHeight(height + TOP - (newbie and NOTICE_H + 8 or 0))
        local minisPer = newbie and 3 or MINI_PAGE
        local cardsPer = newbie and 6 or PER_PAGE
        -- List: as many rows as fit above the page buttons.
        local rowsPer = math.max(1, math.floor((height + TOP - (newbie and NOTICE_H + 8 or 0) - 30) / (LROW_H + LROW_GAP)))
        local perPage = dolls and minisPer or (listView and rowsPer or cardsPer)
        local pages = math.max(1, math.ceil(#list / perPage))
        browsePage = math.min(math.max(1, browsePage), pages)
        for _, card in ipairs(cards) do card:Hide() end
        for _, card in ipairs(minis) do card:Hide() end
        for _, row in ipairs(listRows) do row:Hide() end
        if listView then
            for i = 1, rowsPer do
                local entry = list[(browsePage - 1) * rowsPer + i]
                if entry then
                    local row = listRows[i] or CreateListRow(i)
                    row.entry = entry
                    row.name:SetText(entry.name)
                    row.by:SetText(L["by %s"]:format(ClassColored(ns.ShortName(entry.owner), entry.class)) .. "  |cff9d9d9d" .. Who(entry) .. "|r")
                    local first
                    for _, matched in ipairs(ns.MatchItems(entry.items or {})) do
                        if matched.slotId == INVSLOT_MAINHAND or not first then first = matched end
                    end
                    if first then row.icon:SetTexture(ns.ItemIcon(first.id)) else row.icon:SetTexture(134400) end
                    local have, total = HaveCount(entry)
                    local color = have == total and "|cff1eff00" or (have == 0 and "|cffff4040" or "|cffffd100")
                    row.have:SetText(color .. L["You have %d of %d"]:format(have, total) .. "|r")
                    local line
                    if ns.Plan.OtherClass({ class = entry.class }) then
                        line = "|cffff4040" .. L["For a %s"]:format(ns.Plan.ClassName(entry.class)) .. "|r"
                    elseif entry.dps and ns.Dps.LooksWrong(entry.dps, entry.items, entry.talents, entry.token) then
                        line = "|cffff8040" .. L["DPS seems wrong"] .. "|r"
                    elseif entry.dps then
                        line = ns.Dps.SharedText(entry.dps, entry.items, entry.talents, entry.token)
                    else
                        line = entry.talents and L["Talents %s"]:format(ns.Talents.PointsText(entry.talents)) or ""
                    end
                    row.line:SetText(line)
                    local owner = ns.Share.Owners()[entry.owner]
                    local comments = ns.Comments.Count(entry.ownSet or (owner and owner.sets and owner.sets[entry.id]))
                    local talk = comments > 0 and ("|cff66b3ff" .. L["%d comments"]:format(comments) .. "|r  ") or ""
                    row.description:SetText(talk .. (entry.description and ("|cffd8c8a0" .. entry.description .. "|r") or ""))
                    row:Show()
                end
            end
        end
        if dolls then
            for i = 1, minisPer do
                local entry = list[(browsePage - 1) * minisPer + i]
                local card = minis[i] or CreateMini(i)
                card.entry = entry
                if entry then
                    card.name:SetText(entry.name)
                    card.by:SetText(L["by %s"]:format(ClassColored(ns.ShortName(entry.owner), entry.class)))
                    local matched = ns.MatchItems(entry.items or {})
                    local rows = {}
                    for _, row in ipairs(matched) do rows[row.slotId] = row end
                    card.model.rows = matched
                    card.model.look = ns.LookOf(entry)
                    pcall(function()
                        card.model:SetUnit("player")
                        if card.model.SetPortraitZoom then card.model:SetPortraitZoom(0) end
                        if card.model.SetCamDistanceScale then card.model:SetCamDistanceScale(1.15) end
                    end)
                    card.model.Dress()
                    C_Timer.After(0.3, card.model.Dress)
                    C_Timer.After(1, card.model.Dress)
                    for slotId, icon in pairs(card.slots) do
                        local row = rows[slotId]
                        if row then
                            icon:SetTexture(ns.ItemIcon(row.id))
                            icon:SetDesaturated(row.where == "missing")
                            icon:SetAlpha(1)
                        else
                            icon:SetColorTexture(0, 0, 0, 0.45) -- an empty slot
                            icon:SetDesaturated(false)
                            icon:SetAlpha(1)
                        end
                    end
                    local have, total = HaveCount(entry)
                    local color = have == total and "|cff1eff00" or (have == 0 and "|cffff4040" or "|cffffd100")
                    card.have:SetText(color .. L["You have %d of %d"]:format(have, total) .. "|r")
                    local line
                    if ns.Plan.OtherClass({ class = entry.class }) then
                        line = "|cffff4040" .. ns.Plan.ClassName(entry.class) .. "|r"
                    elseif entry.dps and ns.Dps.LooksWrong(entry.dps, entry.items, entry.talents, entry.token) then
                        line = "|cffff8040" .. L["DPS seems wrong"] .. "|r"
                    elseif entry.dps then
                        line = ns.Dps.SharedText(entry.dps, entry.items, entry.talents, entry.token)
                    else
                        line = entry.talents and ns.Talents.PointsText(entry.talents) or ""
                    end
                    card.line:SetText(line)
                    card:Show()
                else
                    card:Hide()
                end
            end
        end
        for i = 1, (dolls or listView) and 0 or cardsPer do
            local entry = list[(browsePage - 1) * cardsPer + i]
            local card = cards[i] or CreateCard(i)
            card.entry = entry
            if entry then
                if not entry.haveCount then entry.haveCount, entry.haveTotal = HaveCount(entry) end
                card.name:SetText(entry.name)
                card.by:SetText(L["by %s"]:format(ClassColored(ns.ShortName(entry.owner), entry.class)) .. "  |cff9d9d9d" .. Who(entry) .. "|r")
                local rows = {}
                for _, row in ipairs(ns.MatchItems(entry.items or {})) do rows[row.slotId] = row end
                local n = 0
                for _, slotId in ipairs(ICON_SLOTS) do
                    local row = rows[slotId]
                    if row then
                        n = n + 1
                        local icon = card.icons[n]
                        icon:SetTexture(ns.ItemIcon(row.id))
                        icon:SetDesaturated(row.where == "missing")
                        icon:Show()
                    end
                end
                for j = n + 1, #card.icons do card.icons[j]:Hide() end
                local color = entry.haveCount == entry.haveTotal and "|cff1eff00" or (entry.haveCount == 0 and "|cffff4040" or "|cffffd100")
                card.have:SetText(color .. L["You have %d of %d"]:format(entry.haveCount, entry.haveTotal) .. "|r")
                local other = ns.Plan.OtherClass({ class = entry.class })
                local line
                if other then
                    line = "|cffff4040" .. L["For a %s"]:format(ns.Plan.ClassName(entry.class)) .. "|r"
                elseif entry.dps and ns.Dps.LooksWrong(entry.dps, entry.items, entry.talents, entry.token) then
                    line = "|cffff8040" .. L["Reported DPS seems wrong: sim it yourself"] .. "|r"
                elseif entry.dps then
                    line = ns.Dps.SharedText(entry.dps, entry.items, entry.talents, entry.token)
                else
                    line = entry.talents and L["Talents %s"]:format(ns.Talents.PointsText(entry.talents)) or ""
                end
                card.talents:SetText(line)
                -- How many comments, then the description.
                local owner = ns.Share.Owners()[entry.owner]
                local comments = ns.Comments.Count(entry.ownSet or (owner and owner.sets and owner.sets[entry.id]))
                local talk = comments > 0 and ("|cff66b3ff" .. L["%d comments"]:format(comments) .. "|r  ") or ""
                card.description:SetText(talk .. (entry.description and ("|cffd8c8a0" .. entry.description .. "|r") or ""))
                card:Show()
            else
                card:Hide()
            end
            entry = nil
        end
        for _, entry in ipairs(list) do entry.haveCount, entry.haveTotal = nil, nil end
        -- Only your class shows (shared sets are for the class that wears them): say so.
        local myClass = ns.Plan.ClassName(select(2, UnitClass("player")))
        pageText:SetText(#list > 0 and L["Page %d of %d (%d %s sets)"]:format(browsePage, pages, #list, myClass) or "")
        prevPage:SetEnabled(browsePage > 1)
        nextPage:SetEnabled(browsePage < pages)
        prevPage:SetShown(pages > 1)
        nextPage:SetShown(pages > 1)
    end

    local backButton = W.Button(page, L["< Back"], 70, function()
        selectedKey = nil
        page.Refresh()
    end)
    backButton:SetPoint("TOPLEFT", 0, -30)
    -- Comments on the picked set.
    local commentsButton = W.Button(page, L["Comments"], 104, function()
        if not current then return end
        if current.mine then
            -- Your own set: read and clean up what people said on it (it needs to have been shared).
            local set = current.ownSet
            if set and set.shareId then ns.ShowComments(ns.PlayerFullName(), set.shareId, current.name, function() return set end) end
            return
        end
        local owner, id = current.owner, current.id
        ns.ShowComments(owner, id, current.name, function()
            local entry = ns.Share.Owners()[owner]
            return entry and entry.sets and entry.sets[id]
        end)
    end)

    -- The action column: the picked set's buttons stacked at the bottom right, Equip on top,
    -- Delete (your own build) at the very bottom, a little apart.
    local ACTIONS = { equipButton, saveButton, needButton, talentsButton, simButton, commentsButton }
    local function StackActions(show, withDelete)
        local y = -(height - 26) -- the bottom button stays off the window border
        if withDelete then
            At(deleteButton, COL_X, y, COL_W)
            y = y + 32
        end
        for i = #ACTIONS, 1, -1 do
            local button = ACTIONS[i]
            button:SetShown(show[button] and true or false)
            if show[button] then
                At(button, COL_X, y, COL_W)
                y = y + 26
            end
        end
        deleteButton:SetShown(withDelete and true or false)
    end

    -- Builds have their own pane (grouped by spec, small talent trees).
    local buildsPane = ns.CreateBuildsPane(page, size, -30)
    local function ShowBuilds()
        for _, region in ipairs({ list, title, info, doll, summary, details, saveButton, needButton, talentsButton, equipButton,
            deleteButton, browse, backButton, simButton, commentsButton, dpsOnly, showMine, saveTalents, count, empty, mineFrame,
            sortDrop, reverse, viewDrop }) do
            region:Hide()
        end
        buildsPane:Show()
        buildsPane.Refresh(query)
    end

    function page.Refresh()
        for _, tab in ipairs(modeTabs) do tab:SetSelected(tab.mode == mode) end
        buildsPane:SetShown(mode == "builds")
        if mode == "builds" then
            search:Show()
            searchHint:SetShown(query == "" and not search:HasFocus())
            ShowBuilds()
            return
        end
        local entries = Entries()
        wipe(labels)
        local items, picked = {}, nil
        for _, entry in ipairs(entries) do
            local label
            if mode == "mine" then
                local state = entry.private and ("|cff9d9d9d" .. L["private"] .. "|r") or ("|cff1eff00" .. L["shared"] .. "|r")
                label = ("%s  |cff9d9d9d%s|r  %s"):format(entry.name, entry.kind == "set" and L["set"] or L["build"], state)
            else
                label = ("%s  |cff9d9d9d%s|r"):format(entry.name, ClassColored(ns.ShortName(entry.owner), entry.class))
            end
            while labels[label] do label = label .. " " end
            labels[label] = entry
            table.insert(items, label)
            if KeyOf(entry) == selectedKey then picked = label end
        end
        current = picked and labels[picked] or nil
        list:SetItems(items, picked)
        for _, tab in ipairs(modeTabs) do tab:SetSelected(tab.mode == mode) end
        search:SetShown(mode ~= "mine")
        local browsingSets = mode == "sets" and current == nil
        for _, control in ipairs(setsControls) do control:SetShown(browsingSets) end
        dpsOnly:SetShown(browsingSets)
        showMine:SetShown(browsingSets)
        saveTalents:SetShown(mode == "builds")
        list:SetShown(mode ~= "sets")
        PlaceEmpty(mode == "sets")
        searchHint:SetShown(query == "" and not search:HasFocus())

        local total = mode == "sets" and #ns.Share.SharedSets() or #ns.Share.SharedBuilds()
        count:SetShown(mode ~= "sets")
        if mode == "mine" then
            count:SetText(L["Click one to share it or keep it to yourself."])
        else
            count:SetText(mode == "sets" and L["%d shared sets"]:format(total) or L["%d shared builds"]:format(total))
        end
        mineFrame:SetShown(mode == "mine")
        if mode == "mine" then
            empty:SetText(L["No gear sets or builds of yours yet."])
            empty:SetShown(#items == 0)
            local sets, builds = ns.Share.SharedCounts()
            local lines = {}
            if ns.db.share then
                local SCOPE_TO = { everyone = L["everyone"], guildparty = L["your guild and party"], guild = L["your guild"], party = L["your party"] }
                table.insert(lines, "|cff1eff00" .. L["Sharing %d sets and %d builds with %s."]:format(sets, builds, SCOPE_TO[ns.Share.Scope()]) .. "|r")
                if ns.Share.lastSentAt then table.insert(lines, L["Last sent %s."]:format(ns.Ago(ns.Share.lastSentAt))) end
            else
                table.insert(lines, "|cffffd100" .. L["Sharing with nobody: your sets and builds stay on this computer."] .. "|r")
            end
            local heard = 0
            for _ in pairs(ns.Share.net and ns.Share.net.heard or {}) do heard = heard + 1 end
            table.insert(lines, L["Gear Sync players heard this session: %d"]:format(heard))
            local net = ns.Share.net
            if net and net.BNetFriends and ns.db.shareBNet ~= false then
                table.insert(lines, L["Battle.net friends in WoW Forever: %d"]:format(#net.BNetFriends()))
            end
            mineStatus:SetText(table.concat(lines, "\n"))
            for _, check in ipairs(mineFrame.choices) do check:SetChecked((ns.db.share and ns.Share.Scope() or "none") == check.choice) end
            sendNow:SetEnabled(ns.db.share and true or false)
            for _, region in ipairs({ title, info, doll, summary, details, saveButton, needButton, talentsButton, equipButton,
                deleteButton, browse, backButton, simButton, commentsButton, dpsOnly, showMine }) do
                region:Hide()
            end
            return
        end
        title:Show()
        info:Show()
        talentsButton:Show()
        if #items == 0 then
            if not ns.db.finder then
                empty:SetText(L["Turn on \"Find what others share\" under My sharing to see shared sets and builds."])
            elseif total == 0 and mode == "sets" then
                empty:SetText(L["Nobody's shared a gear set yet. Gear Sync is new, so it can take a while before other players' sets show up here."]
                    .. (ns.db.share and "" or "\n" .. L["Turn on sharing under My sharing so others see yours."]))
            elseif total == 0 then
                empty:SetText(L["No talent builds yet. Gear Sync is new, so it can take a while before other players' builds show up. Save yours below."])
            else
                empty:SetText(L["Nothing matches."])
            end
            empty:Show()
        else
            empty:Hide()
        end

        local isSets = mode == "sets"
        -- Sets with nothing picked: the browser takes the whole page.
        local browsing = isSets and current == nil
        browse:SetShown(browsing)
        backButton:SetShown(isSets and current ~= nil)
        if isSets and current then
            local owner = ns.Share.Owners()[current.owner]
            local n = ns.Comments.Count(current.ownSet or (owner and owner.sets and owner.sets[current.id]))
            commentsButton:SetText(n > 0 and L["Comments (%d)"]:format(n) or L["Comments"])
        end
        if browsing then
            for _, region in ipairs({ title, info, doll, summary, details, saveButton, needButton, talentsButton, equipButton, deleteButton, simButton, commentsButton }) do
                region:Hide()
            end
            FillBrowser(entries)
            return
        end
        doll:SetShown(isSets)
        summary:SetShown(isSets)
        details:SetShown(not isSets)
        if isSets then
            -- Picked set: name next to Back, the doll, and the column with what it says + the buttons.
            At(title, 80, -33, size.width - 84)
            At(doll, 0, TOP)
            At(info, COL_X, TOP, COL_W)
            At(summary, COL_X, TOP - 84, COL_W)
        else
            At(title, MID_X, TOP, MID_W)
            At(info, MID_X, TOP - 18, MID_W)
            At(details, MID_X, TOP - 64, MID_W)
        end
        StackActions({
            [equipButton] = isSets,
            [saveButton] = current ~= nil and not current.mine,
            [needButton] = isSets,
            [talentsButton] = current ~= nil,
            [simButton] = isSets and ns.Exporter() ~= nil,
            [commentsButton] = isSets and current ~= nil and (not current.mine or (current.ownSet and current.ownSet.shareId) ~= nil),
        }, not isSets and current ~= nil and current.mine == true)
        for _, region in ipairs({ title, info }) do region:Show() end

        if not current then
            title:SetText(isSets and L["Gear sets other players share"] or L["Talent builds"])
            info:SetText("|cff9d9d9d" .. (isSets and L["Pick one on the left to see it against your own gear."]
                or L["Pick one on the left to compare it with your talents."]) .. "|r")
            doll:SetRows({})
            summary:SetText("")
            details:SetText("")
        else
            local by = current.mine and L["yours"] or L["by %s"]:format(ClassColored(ns.ShortName(current.owner), current.class))
            title:SetText(("%s  |cff9d9d9d%s|r"):format(current.name, by))
            local bits = {}
            if current.class then table.insert(bits, Who(current)) end
            if not current.mine and current.seen then table.insert(bits, L["seen %s"]:format(ns.Ago(current.seen))) end
            local line = table.concat(bits, ", ")
            if current.description then line = "|cffd8c8a0" .. current.description .. "|r\n|cff9d9d9d" .. line .. "|r" end
            info:SetText(line)
            if isSets then
                local rows = Rows()
                doll:SetLook(current.race, current.sex)
                doll:SetRows(rows, ns.LookOf(current))
                local text = HaveText(rows)
                if current.dps and ns.Dps.LooksWrong(current.dps, current.items, current.talents, current.token) then
                    text = text .. "\n|cffff8040" .. L["Reported %d DPS seems wrong. Sim it yourself?"]:format(math.floor(current.dps.value + 0.5)) .. "|r"
                elseif current.dps then
                    text = text .. "\n" .. ns.Dps.SharedText(current.dps, current.items, current.talents, current.token)
                else
                    local talents = TalentsText(current.talents, current.class)
                    if talents then text = text .. "\n" .. talents end
                end
                if ns.Plan.OtherClass({ class = current.class }) then
                    text = "|cffff4040" .. L["For a %s"]:format(ns.Plan.ClassName(current.class)) .. "|r\n" .. text
                end
                -- The model is you: addons can't show another player's character.
                if not current.mine then
                    text = text .. "\n|cff9d9d9d" .. L["The model is your own character wearing it (the game only lets addons show yours)."] .. "|r"
                end
                summary:SetText(text)
            else
                local lines = { TalentsText(current.talents, current.class) or "" }
                if ns.Plan.OtherClass({ class = current.class }) then
                    table.insert(lines, "|cffff4040" .. L["This build is for a %s; you're a %s."]:format(ns.Plan.ClassName(current.class),
                        ns.Plan.ClassName(select(2, UnitClass("player")))) .. "|r")
                end
                local others = UsedBy(current.talents, current.owner)
                if #others > 0 then
                    table.insert(lines, L["Same talents shared by: %s"]:format(table.concat(others, ", ")))
                end
                table.insert(lines, "|cff9d9d9d" .. L["Talents opens the trees. You can learn the build from there with unspent points."] .. "|r")
                details:SetText(table.concat(lines, "\n"))
            end
        end
        local on = current ~= nil
        for _, button in ipairs({ saveButton, needButton, equipButton, deleteButton, simButton }) do button:SetEnabled(on) end
        talentsButton:SetEnabled(on and current.talents ~= nil)
    end

    search:SetScript("OnEditFocusGained", function() searchHint:Hide() end)
    search:SetScript("OnEditFocusLost", function() searchHint:SetShown(query == "") end)
end
