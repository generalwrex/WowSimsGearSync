-- The Gear Finder tab, the home of sharing: gear sets and talent builds other Gear Sync players share
-- (and your own builds), and "My sharing" with every sharing option and what of yours goes out.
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

local function ClassColored(name, class)
    local color = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
    if color and color.colorStr then return "|c" .. color.colorStr .. name .. "|r" end
    return name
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
        source = ns.Share.SharedSets()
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
        local classOk = not ns.db.finderMyClass or entry.class == myClass
        local text = table.concat({ entry.name, entry.owner, entry.description or "", entry.class and ns.Plan.ClassName(entry.class) or "" }, " ")
        if classOk and Fuzzy(text, query) then table.insert(list, entry) end
    end
    return list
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

function ns.CreateFinderPage(frame, size)
    page = frame
    local leftW, rightX, height = size.leftWidth, size.rightX, size.height
    local current -- the picked entry
    local labels = {}

    local setsButton = W.Button(page, L["Sets"], 58, function()
        mode, selectedKey = "sets", nil
        page.Refresh()
    end)
    setsButton:SetPoint("TOPLEFT", 0, 0)
    local buildsButton = W.Button(page, L["Builds"], 62, function()
        mode, selectedKey = "builds", nil
        page.Refresh()
    end)
    buildsButton:SetPoint("LEFT", setsButton, "RIGHT", 4, 0)
    local mineButton = W.Button(page, L["My sharing"], 72, function()
        mode, selectedKey = "mine", nil
        page.Refresh()
    end)
    mineButton:SetPoint("LEFT", buildsButton, "RIGHT", 4, 0)

    local search = W.EditBox(page, leftW - 8)
    search:SetPoint("TOPLEFT", 6, -28)
    search:SetMaxLetters(40)
    search:SetScript("OnTextChanged", function(self)
        query = strtrim(self:GetText() or ""):lower()
        page.Refresh()
    end)
    local searchHint = W.Text(search, "GameFontDisableSmall", L["Search"])
    searchHint:SetPoint("LEFT", 4, 0)

    local myClass = W.Check(page, L["Only my class"], function() return ns.db.finderMyClass end, function(value)
        ns.db.finderMyClass = value
        page.Refresh()
    end)
    myClass:SetPoint("TOPLEFT", 0, -50)

    local list = W.List(page, leftW, height - 78 - 50, function(label)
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
    list:SetPoint("TOPLEFT", 0, -78)
    local empty = W.Text(list, "GameFontDisable")
    empty:SetPoint("TOPLEFT", 10, -10)
    empty:SetWidth(leftW - 20)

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
    info:SetWordWrap(false)
    local doll = ns.CreateDoll(page)
    doll:SetPoint("TOPLEFT", rightX, -30)
    local summary = W.Text(page, "GameFontHighlightSmall")
    summary:SetPoint("TOPLEFT", rightX, -(30 + ns.DOLL_HEIGHT + 2))
    summary:SetWidth(ns.DOLL_WIDTH)
    summary:SetWordWrap(false)
    -- Builds: text instead of the doll.
    local details = W.Text(page, "GameFontHighlight")
    details:SetPoint("TOPLEFT", rightX, -40)
    details:SetWidth(ns.DOLL_WIDTH)
    details:SetSpacing(4)

    -- My sharing: every sharing option, and what of yours goes out.
    local mineFrame = CreateFrame("Frame", nil, page)
    mineFrame:SetPoint("TOPLEFT", rightX, 0)
    mineFrame:SetSize(size.width - rightX, height)
    local mineTitle = W.Text(mineFrame, "GameFontNormalLarge", L["Sharing"])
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
    MineCheck(L["Share my gear sets and talent builds"],
        L["Other Gear Sync players on your faction see them in their Gear Finder. Click a set or build on the left to keep it to yourself."],
        "share", function() ns.Share.SharingChanged() end)
    -- Who they go to: one of four.
    local scopeLabel = W.Text(mineFrame, "GameFontNormal", L["Share with"])
    scopeLabel:SetPoint("TOPLEFT", 4, mineY + 2)
    local SCOPE_TEXT = { everyone = L["Everyone"], guildparty = L["Guild and party"], guild = L["Guild only"], party = L["Party only"] }
    for i, scope in ipairs(ns.Share.SCOPES) do
        local check = W.Check(mineFrame, SCOPE_TEXT[scope], function() return ns.Share.Scope() == scope end, function()
            ns.db.shareTo = scope
            ns.Share.ScopeChanged()
            page.Refresh()
        end)
        check:SetPoint("TOPLEFT", ((i - 1) % 2) * 170, mineY - 16 - math.floor((i - 1) / 2) * 24)
        check:SetScript("OnShow", function(self) self:SetChecked(ns.Share.Scope() == scope) end)
        mineFrame["scope" .. i] = check
    end
    local scopeHint = W.Text(mineFrame, "GameFontDisableSmall",
        L["Everyone: all Gear Sync players on your faction. Party also means your raid. Guild or party sets reach them when you're together."])
    scopeHint:SetPoint("TOPLEFT", 4, mineY - 66)
    scopeHint:SetWidth(size.width - rightX - 10)
    mineY = mineY - 96
    MineCheck(L["Find what others share"],
        L["Joins a hidden addon channel to hear everyone's shared sets and builds (it never shows in chat)."],
        "finder", function() if ns.Share.net then ns.Share.net.UpdateChannel() end end)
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
    local saveButton = W.Button(page, L["Save as mine"], 94, function()
        if not current then return end
        if mode == "sets" then
            ns.EditSetWindow(L["Save this as a gear set"], ns.Sets.FreeName(current.name),
                current.description or L["From %s"]:format(ns.ShortName(current.owner)), function(name, description, private)
                    if ns.Sets.All()[name] then
                        ns.Print(L["There's already a set called \"%s\". Pick another name, or delete that one first."]:format(name), true)
                        return false
                    end
                    ns.Sets.SaveItems(name, current.items, "shared", description, Plan(), private)
                end, true)
        else
            ns.EditSetWindow(L["Save this build as yours"], current.name, current.description or L["From %s"]:format(ns.ShortName(current.owner)),
                function(name, description, private)
                    if not ns.Builds.Save(name, current.talents, current.class, description, private) then return false end
                    mode, selectedKey = "builds", L["You"] .. "\t" .. name
                    page.Refresh()
                end, true)
        end
    end)
    saveButton:SetPoint("TOPLEFT", rightX, buttonY)
    local needButton = W.Button(page, L["Still need"], 94, function()
        if current and current.items then ns.ShowStillNeed(Rows(), ("%s (%s)"):format(current.name, ns.ShortName(current.owner))) end
    end)
    needButton:SetPoint("LEFT", saveButton, "RIGHT", 6, 0)
    local talentsButton = W.Button(page, L["Talents"], 94, function()
        if current and current.talents then
            ns.ShowTalents({ { name = ("%s (%s)"):format(current.name, ns.ShortName(current.owner)), talents = current.talents, class = current.class } })
        end
    end)
    talentsButton:SetPoint("LEFT", needButton, "RIGHT", 6, 0)
    local equipButton = W.Button(page, L["Equip what I have"], 94, function()
        if current and current.items then ns.Sets.EquipRows(Rows(), current.name) end
    end)
    equipButton:SetPoint("LEFT", talentsButton, "RIGHT", 6, 0)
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

    function page.Refresh()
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
        setsButton:SetEnabled(mode ~= "sets")
        buildsButton:SetEnabled(mode ~= "builds")
        mineButton:SetEnabled(mode ~= "mine")
        saveTalents:SetShown(mode == "builds")
        searchHint:SetShown(query == "" and not search:HasFocus())

        local total = mode == "sets" and #ns.Share.SharedSets() or #ns.Share.SharedBuilds()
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
                table.insert(lines, "|cffffd100" .. L["Sharing is off: nobody sees your sets or builds."] .. "|r")
            end
            local heard = 0
            for _ in pairs(ns.Share.net and ns.Share.net.heard or {}) do heard = heard + 1 end
            table.insert(lines, L["Gear Sync players heard this session: %d"]:format(heard))
            mineStatus:SetText(table.concat(lines, "\n"))
            for i = 1, #ns.Share.SCOPES do mineFrame["scope" .. i]:SetChecked(ns.Share.Scope() == ns.Share.SCOPES[i]) end
            sendNow:SetEnabled(ns.db.share and true or false)
            for _, region in ipairs({ title, info, doll, summary, details, saveButton, needButton, talentsButton, equipButton, deleteButton }) do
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
                empty:SetText(L["Nobody's shared a gear set yet. Turn on sharing under My sharing so others see yours."])
            elseif total == 0 then
                empty:SetText(L["No talent builds yet. Save yours below, or wait for others to share theirs."])
            else
                empty:SetText(L["Nothing matches."])
            end
            empty:Show()
        else
            empty:Hide()
        end

        local isSets = mode == "sets"
        doll:SetShown(isSets)
        summary:SetShown(isSets)
        details:SetShown(not isSets)
        equipButton:SetShown(isSets)
        needButton:SetShown(isSets)
        deleteButton:SetShown(not isSets and current ~= nil and current.mine == true)
        saveButton:SetShown(not (current and current.mine))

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
            if current.class then table.insert(bits, ns.Plan.ClassName(current.class) .. (current.level and (" " .. current.level) or "")) end
            if not current.mine and current.seen then table.insert(bits, L["seen %s"]:format(ns.Ago(current.seen))) end
            local line = table.concat(bits, ", ")
            if current.description then line = "|cffd8c8a0" .. current.description .. "|r  |cff9d9d9d" .. line .. "|r" end
            info:SetText(line)
            if isSets then
                local rows = Rows()
                doll:SetRows(rows)
                local text = HaveText(rows)
                local talents = TalentsText(current.talents, current.class)
                if talents then text = text .. "   " .. talents end
                if ns.Plan.OtherClass({ class = current.class }) then
                    text = "|cffff4040" .. L["For a %s"]:format(ns.Plan.ClassName(current.class)) .. "|r   " .. text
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
        for _, button in ipairs({ saveButton, needButton, equipButton, deleteButton }) do button:SetEnabled(on) end
        talentsButton:SetEnabled(on and current.talents ~= nil)
    end

    search:SetScript("OnEditFocusGained", function() searchHint:Hide() end)
    search:SetScript("OnEditFocusLost", function() searchHint:SetShown(query == "") end)
end
