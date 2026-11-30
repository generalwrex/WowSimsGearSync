-- A short tour of the window: each step opens a tab, lights up its tab button and shows a card
-- with Back / Next / Close. It starts the first time the window opens; replay it from Settings or
-- with /wsgs tour.

local _, ns = ...
local L = ns.L
local W = ns.W

local STEPS = {
    { tab = "sets", title = L["Gear Sets"],
      text = L["Save what you're wearing as a set, then put it back on with Equip. Pick a set to see where each item is: worn, in your bags, in the bank or missing. Plan shows its talents and consumables."] },
    { tab = "import", title = L["From wowsims.com"],
      text = L["Plan your gear on wowsims.com, use Export, JSON, and paste it here. The sim's saved gear sets and talent builds (text starting with wowsims-saved) work too. Save it as a set to keep it."] },
    { tab = "finder", title = L["Finder"],
      text = L["Gear sets and talent builds other Gear Sync players share. Pick one to see it against your own gear and talents, save it as yours, or learn the build. Turn on sharing in Settings so others see yours."] },
    { tab = "inspect", title = L["Inspect"],
      text = L["Target a player and inspect them to see their gear and talents. Gear your group or guild sends you lands here too."] },
    { tab = "group", title = L["Group"],
      text = L["Who in your group has Gear Sync, and Ask my group / Ask my guild for everyone's gear, from anywhere."] },
    { tab = "settings", title = L["Settings"],
      text = L["Buttons, sharing, chat links and update notes, all on or off here, plus links and commands. That's it!"] },
}

local card, step

local function Show()
    local info = STEPS[step]
    ns.Toggle(info.tab)
    card:SetTitle(("%s (%d/%d)"):format(info.title, step, #STEPS))
    card.text:SetText(info.text)
    card.back:SetEnabled(step > 1)
    card.next:SetText(step < #STEPS and L["Next"] or L["Done"])
    for key, tab in pairs(ns.TabButtons()) do
        if tab.glow then tab.glow:SetShown(key == info.tab) end
    end
end

local function Stop()
    if card then card:Hide() end
    for _, tab in pairs(ns.TabButtons()) do
        if tab.glow then tab.glow:Hide() end
    end
    ns.db.tourSeen = true
end

local function Create()
    card = W.Window("WowSimsGearSyncTourFrame", 300, 190, "DIALOG")
    card.text = W.Text(card, "GameFontHighlight")
    card.text:SetPoint("TOPLEFT", 20, -32)
    card.text:SetWidth(260)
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
        for _, tab in pairs(ns.TabButtons()) do
            if tab.glow then tab.glow:Hide() end
        end
        ns.db.tourSeen = true
    end)
end

function ns.StartTour()
    if not card then Create() end
    step = 1
    local main = _G.WowSimsGearSyncFrame
    card:ClearAllPoints()
    if main then card:SetPoint("TOPLEFT", main, "TOPRIGHT", 8, 0) else card:SetPoint("CENTER") end
    card:Show()
    Show()
end
