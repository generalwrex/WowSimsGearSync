-- The setup: a few steps the first time the window opens (and again from Settings or /wsgs setup)
-- for the choices that matter before anything else: who you share with, finding what others
-- share, the Equipment Manager and buttons, and the look. Then it offers the tour.

local _, ns = ...
local L = ns.L
local W = ns.W

local WIDTH, HEIGHT = 480, 520
local frame, steps, stepIndex, back, nextButton, stepText

local function Text(parent, font, text, y, width)
    local line = W.Text(parent, font, text)
    line:SetPoint("TOPLEFT", 0, y)
    line:SetWidth(width or (WIDTH - 60))
    line:SetSpacing(3)
    return line
end

local function Check(parent, text, y, get, set)
    local check = W.Check(parent, text, get, set)
    check:SetPoint("TOPLEFT", 0, y)
    check:SetScript("OnShow", function(self) self:SetChecked(get() and true or false) end)
    return check
end

-- A choice with a gray line under it saying what it does. Returns the check and the next y.
local NOTE_W = WIDTH - 60 - 28
local function Choice(parent, text, note, y, get, set)
    local check = Check(parent, text, y, get, set)
    local line = W.Text(parent, "GameFontDisableSmall", note)
    line:SetPoint("TOPLEFT", 28, y - 22)
    line:SetWidth(NOTE_W)
    line:SetJustifyH("LEFT")
    local height = line.GetStringHeight and line:GetStringHeight() or 12
    if type(height) ~= "number" or height < 12 then height = 12 end
    return check, y - 22 - height - 8
end

-- Who your sets and builds go to (the same choices as My sharing).
local SCOPES = { "none", "everyone", "guildparty", "guild", "party" }
local SCOPE_TEXT = { none = L["Nobody (keep them on this computer)"], everyone = L["Everyone on my faction"],
    guildparty = L["My guild and party"], guild = L["My guild only"], party = L["My party only"] }
local SCOPE_NOTE = {
    none = L["Your sets and builds stay on this computer. You can still look at what others share."],
    everyone = L["Any Gear Sync player of your class on your faction sees them in their Gear Finder."],
    guildparty = L["Only your guild, plus whoever you're grouped with."],
    guild = L["Only your guild."],
    party = L["Only the people in your party or raid."],
}

local function Scope() return ns.db.share and ns.Share.Scope() or "none" end

local function SetScope(choice)
    local wasOn = ns.db.share
    if choice == "none" then
        ns.db.share = false
        if wasOn then ns.Share.SharingChanged() end
    else
        ns.db.shareTo = choice
        ns.db.share = true
        if wasOn then ns.Share.ScopeChanged() else ns.Share.SharingChanged() end
    end
end

local function BuildSteps(holder)
    local list = {}
    local function Step(build, key)
        local page = CreateFrame("Frame", nil, holder)
        page:SetAllPoints()
        page:Hide()
        page.key = key
        build(page)
        table.insert(list, page)
    end

    Step(function(page)
        Text(page, "GameFontNormalLarge", L["Welcome to WoWSims Gear Sync"], 0)
        Text(page, "GameFontHighlight", L["Plan your gear on wowsims.com, bring it into the game, and keep it as gear sets you can equip in one click. Share your sets and talent builds with other Gear Sync players, and browse theirs in the Gear Finder."], -30)
        Text(page, "GameFontDisableSmall", L["A few quick choices first. You can change all of them later in Settings."], -120)
    end)

    Step(function(page)
        Text(page, "GameFontNormalLarge", L["Sharing"], 0)
        Text(page, "GameFontHighlightSmall", L["Share my gear sets and talent builds with:"], -28)
        local checks = {}
        local y = -46
        for _, choice in ipairs(SCOPES) do
            local check
            check, y = Choice(page, SCOPE_TEXT[choice], SCOPE_NOTE[choice], y, function() return Scope() == choice end, function()
                SetScope(choice)
                for _, other in ipairs(checks) do other:SetChecked(Scope() == other.choice) end
            end)
            check.choice = choice
            table.insert(checks, check)
        end
        y = y - 6
        local _
        _, y = Choice(page, L["Find what others share (Gear Finder)"],
            L["Shows other players' sets and builds in the Gear Finder. Off: nothing is received at all."], y,
            function() return ns.db.finder end, function(value)
                ns.db.finder = value
                if ns.Share.net then ns.Share.net.UpdateChannel() end
            end)
        Text(page, "GameFontDisableSmall", L["Sharing goes through hidden addon messages, never chat, and only to your own faction. You can keep any one set to yourself later."], y - 4)
    end)

    Step(function(page)
        Text(page, "GameFontNormalLarge", L["Gear sets"], 0)
        local y, _ = -30, nil
        if ns.EM.Available() then
            _, y = Choice(page, L["Keep my sets in the Equipment Manager"], L["Fast swaps, and you can put a set on an action bar."], y,
                function() return ns.db.equipManager ~= false end, function(value) ns.db.equipManager = value end)
        end
        _, y = Choice(page, L["Button on the character window"], L["A Gear Sync button on your character sheet that opens this window."], y,
            function() return ns.db.charButton end, function(value)
                ns.db.charButton = value
                ns.UpdateCharButton()
            end)
        _, y = Choice(page, L["Minimap button"], L["Click it to open Gear Sync, right-click for Settings, drag it around the edge."], y,
            function() return ns.db.minimap.show end, function(value)
                ns.db.minimap.show = value
                ns.UpdateMinimapButton()
            end)
        _, y = Choice(page, L["Point out missing enchants and sockets"], L["A note when something you wear has no enchant or an empty socket."], y,
            function() return ns.db.checkGear end, function(value) ns.db.checkGear = value end)
        _, y = Choice(page, L["Show tabards"], L["Tabards on the paper dolls and models. Shirts always show."], y,
            function() return ns.db.showTabard ~= false end, function(value) ns.db.showTabard = value end)
        Choice(page, L["Shopping list at the Auction House"], L["Opens beside the Auction House: a set's missing pieces you can buy and its consumables. Click one to search for it."], y,
            function() return ns.db.ahList ~= false end, function(value) ns.db.ahList = value end)
    end)

    -- Usage stats: off unless the player says yes here (or later in Settings).
    Step(function(page)
        Text(page, "GameFontNormalLarge", L["Usage stats"], 0)
        local _, y = Choice(page, L["Share anonymous usage stats"],
            L["Helps me see which parts of Gear Sync people use, so the work goes where it matters. Off unless you tick it."], -30,
            function() return ns.db.shareUsage == true end, function(value)
                ns.db.shareUsage = value and true or false
                ns.db.usageAsked = true
            end)
        local recorded = Text(page, "GameFontHighlightSmall", table.concat({
            L["Recorded: which tabs and windows you open, which commands and buttons you use, which settings you changed, which part hit an error, and your class, faction, game language and Gear Sync version."],
            L["Never recorded: names (yours, your sets', anyone's), realm, guild, set descriptions, comments, items, gold, where you are or who you share with."],
            L["It goes out under a random ID that isn't tied to any character. Settings has a \"What's recorded\" button that shows everything, with your own counts."],
        }, "\n\n"), y - 4)
        recorded:SetJustifyH("LEFT")
    end, "usage")

    if ns.Theme then
        Step(function(page)
            Text(page, "GameFontNormalLarge", L["Look"], 0)
            Text(page, "GameFontDisableSmall", L["How Gear Sync's windows look. Classic uses the game's own frames; the others are flat, darker panels. It changes right away, so try them."], -150)
            local checks = {}
            for i, info in ipairs(ns.Theme.THEMES) do
                local key = info[1]
                local check = Check(page, info[2], -30 - (i - 1) * 24, function() return ns.Theme.Name() == key end, function()
                    ns.Theme.Set(key)
                    for _, other in ipairs(checks) do other:SetChecked(ns.Theme.Name() == other.key) end
                end)
                check.key = key
                table.insert(checks, check)
            end
        end)
    end

    Step(function(page)
        Text(page, "GameFontNormalLarge", L["All set"], 0)
        Text(page, "GameFontHighlight", L["Save what you're wearing on the Gear Sets tab, paste a plan from wowsims.com on the Import tab, and look around the Gear Finder for what others share."], -30)
        local tour = W.Button(page, L["Show me around"], 160, function()
            frame:Hide()
            ns.StartTour()
        end)
        tour:SetPoint("TOPLEFT", 0, -110)
    end)
    return list
end

local function ShowStep(i)
    stepIndex = math.max(1, math.min(#steps, i))
    for n, page in ipairs(steps) do page:SetShown(n == stepIndex) end
    -- Seeing the usage step counts as being asked (closing the setup before it asks next time).
    if steps[stepIndex].key == "usage" then ns.db.usageAsked = true end
    back:SetEnabled(stepIndex > 1)
    nextButton:SetText(stepIndex == #steps and L["Done"] or L["Next"])
    stepText:SetText(L["Step %d of %d"]:format(stepIndex, #steps))
end

local function Create()
    frame = W.Window("WowSimsGearSyncSetupFrame", WIDTH, HEIGHT, "DIALOG", true)
    frame:SetTitle(L["Gear Sync setup"])
    local holder = CreateFrame("Frame", nil, frame)
    holder:SetPoint("TOPLEFT", 30, -40)
    holder:SetPoint("BOTTOMRIGHT", -30, 70)
    steps = BuildSteps(holder)
    back = W.Button(frame, L["Back"], 90, function() ShowStep(stepIndex - 1) end)
    back:SetPoint("BOTTOMLEFT", 24, 36)
    nextButton = W.Button(frame, L["Next"], 90, function()
        if stepIndex == #steps then
            frame:Hide()
        else
            ShowStep(stepIndex + 1)
        end
    end)
    nextButton:SetPoint("BOTTOMRIGHT", -24, 36)
    stepText = W.Text(frame, "GameFontDisableSmall")
    stepText:SetPoint("BOTTOM", 0, 42)
    frame:HookScript("OnHide", function()
        ns.db.setupDone = true
        if ns.RefreshWindow then ns.RefreshWindow() end
    end)
end

---Open the setup on its first step, or on the step with that key ("usage").
---@param key string|nil
function ns.ShowSetup(key)
    if not frame then Create() end
    frame:Show()
    local index = 1
    for i, page in ipairs(steps) do
        if key and page.key == key then index = i end
    end
    ShowStep(index)
end
