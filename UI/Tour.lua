-- A short tour of the window: each step opens a tab, lights up its tab button and shows a card
-- with Back / Next / Close. It starts the first time the window opens; replay it from Settings or
-- with /wsgs tour.

local _, ns = ...
local L = ns.L
local W = ns.W

-- Anything unusual Gear Sync does gets a step, so nobody has to find it by accident.
-- Each step is a few short lines, shown one under the other with a gap.
local STEPS = {
    { tab = "sets", title = L["Gear Sets"], lines = {
        L["Save what you're wearing as a set."],
        L["Equip puts it back on."],
        L["Pick a set to see where each piece is: worn, in your bags, in the bank or missing."],
        L["Plan shows its talents and consumables."] } },
    { tab = "sets", title = L["Action bars and the bank"], lines = {
        L["Sets also go in the game's Equipment Manager, so you can drag one onto an action bar."],
        L["Gear Sync remembers your bank, so it knows where a missing piece is even out in the world."],
        L["Missing enchants and empty sockets on what you wear get pointed out."] } },
    { tab = "import", title = L["Import"], lines = {
        L["Plan your gear on wowsims.com."],
        L["Use Export, JSON, and paste it here."],
        L["The sim's saved gear sets and talent builds (text starting with wowsims-saved) work too."],
        L["Save it as a set to keep it."] } },
    { tab = "finder", mode = "sets", title = L["Gear Finder"], lines = {
        L["Gear sets other Gear Sync players share, only for your class. Yours show here too."],
        L["Show them as cards or a list, and sort by newest, most I have, DPS or name."],
        L["Your sets are shared with everyone on your faction, and with your Battle.net friends on any realm or faction."],
        L["My sharing has every option: guild or party only, or nobody."] } },
    { tab = "finder", mode = "sets", title = L["A shared set"], lines = {
        L["Open one to see it against your gear."],
        L["The 3D model is always you wearing the set: the game only lets addons show your own character."],
        L["Still need lists what you're missing."],
        L["Save as mine keeps a copy."],
        L["Comments lets everyone who sees the set talk about it."],
        L["Sim it myself opens the WowSims Exporter with you wearing it, so you can check its DPS on the site."] } },
    { tab = "finder", mode = "builds", title = L["Builds"], lines = {
        L["Talent builds grouped by spec. The same talents show once, with how many share them."],
        L["Pick one to see its trees next to yours."],
        L["Learn these talents only spends unspent points."],
        L["If a build needs points you already spent elsewhere, reset at your class trainer first."] } },
    { tab = "inspect", title = L["Inspect"], lines = {
        L["Target a player and inspect them to see their gear and talents."],
        L["The last twenty stay here."] } },
    { tab = "settings", title = L["Settings"], lines = {
        L["Buttons, the gear check and tabards on or off, themes, plus links and commands."],
        L["The minimap button opens the window. Right-click it for Settings, drag it around the edge."],
        L["That's it!"] } },
}

local card, step
local finderModeBefore -- the Finder tab to go back to when the tour ends

local function Show()
    local info = STEPS[step]
    if info.mode and ns.ShowFinderMode then ns.ShowFinderMode(info.mode) else ns.Toggle(info.tab) end
    card:SetTitle(("%s (%d/%d)"):format(info.title, step, #STEPS))
    card.text:SetText(table.concat(info.lines, "\n\n"))
    -- The card grows with the text: title bar, text, the buttons row.
    card:SetHeight(math.max(160, 36 + (card.text:GetStringHeight() or 0) + 64))
    card.back:SetEnabled(step > 1)
    card.next:SetText(step < #STEPS and L["Next"] or L["Done"])
    for key, tab in pairs(ns.TabButtons()) do
        if tab.glow then tab.glow:SetShown(key == info.tab) end
    end
end

-- Put the Finder back on the tab it was on before the tour switched it.
local function RestoreFinder()
    if finderModeBefore and ns.FinderMode() ~= finderModeBefore then ns.ShowFinderMode(finderModeBefore, true) end
    finderModeBefore = nil
end

local function Stop()
    if card then card:Hide() end
    RestoreFinder()
    for _, tab in pairs(ns.TabButtons()) do
        if tab.glow then tab.glow:Hide() end
    end
    ns.db.tourSeen = true
end

local function Create()
    card = W.Window("WowSimsGearSyncTourFrame", 360, 250, "DIALOG")
    card.text = W.Text(card, "GameFontHighlight")
    card.text:SetPoint("TOPLEFT", 20, -36)
    card.text:SetWidth(320)
    card.text:SetJustifyH("LEFT")
    card.text:SetSpacing(2)
    card.back = W.Button(card, L["Back"], 80, function()
        step = math.max(1, step - 1)
        Show()
    end)
    card.back:SetPoint("BOTTOMLEFT", 18, 16)
    card.next = W.Button(card, L["Next"], 80, function()
        if step < #STEPS then
            step = step + 1
            Show()
        else
            Stop()
        end
    end)
    card.next:SetPoint("BOTTOMRIGHT", -18, 16)
    card.close = W.Button(card, L["Close"], 80, Stop)
    card.close:SetPoint("BOTTOM", 0, 16)
    card:SetScript("OnHide", function()
        RestoreFinder()
        for _, tab in pairs(ns.TabButtons()) do
            if tab.glow then tab.glow:Hide() end
        end
        ns.db.tourSeen = true
    end)
end

function ns.StartTour()
    if not card then Create() end
    step = 1
    finderModeBefore = ns.FinderMode and ns.FinderMode()
    local main = _G.WowSimsGearSyncFrame
    card:ClearAllPoints()
    if main then card:SetPoint("TOPLEFT", main, "TOPRIGHT", 8, 0) else card:SetPoint("CENTER") end
    card:Show()
    Show()
end
