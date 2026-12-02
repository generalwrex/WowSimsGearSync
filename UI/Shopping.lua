-- The shopping list beside the Auction House: for one of your gear sets, the pieces you're missing
-- that can be bought (bind on equip, or not bound at all) and the plan's consumables with how many
-- you have. Click a line and the Auction House searches for it (only on your click, nothing is
-- searched by itself). Shift-click links it in chat. Setting: "Shopping list at the Auction House".

local _, ns = ...
local L = ns.L
local W = ns.W

local WIDTH, HEIGHT = 300, 420
local ROW_H = 24
local ROW_W = WIDTH - 68 -- the scroll area inside the box (box is WIDTH - 36, minus insets and the scrollbar)
local frame, setDrop, list, child, empty, rows = nil, nil, nil, nil, nil, {}
local waiting = {}   -- item ID -> when we asked the game for its info
local GIVE_UP = 5    -- seconds; some items never load (in the game's files but not on Forever's server)

local getInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo

local Fill

---The item's name and whether it can be bought: true (BoE / not bound), false (bind on pickup,
---quest), nil (not loaded yet; asked for, the list redraws when it comes), "unknown" (asked
---GIVE_UP seconds ago and the game never answered).
local function Buyable(id)
    local name, _, _, _, _, _, _, _, _, _, _, _, _, bindType = getInfo(id)
    if not name then
        if not waiting[id] then
            waiting[id] = GetTime()
            if C_Item and C_Item.RequestLoadItemDataByID then C_Item.RequestLoadItemDataByID(id) end
            -- redraw once it's time to give up, in case the answer never comes
            C_Timer.After(GIVE_UP + 0.2, function()
                if frame and frame:IsShown() then ns.Safely("shopping list", Fill) end
            end)
        elseif GetTime() - waiting[id] >= GIVE_UP then
            return "unknown", nil
        end
        return nil, nil
    end
    waiting[id] = nil
    -- 0 none, 1 on pickup, 2 on equip, 3 on use, 4 quest
    return bindType ~= 1 and bindType ~= 4, name
end

---Your sets that have something to show, newest first.
local function SetChoices()
    local list = {}
    for _, name in ipairs(ns.Sets.Names()) do
        local set = ns.Sets.All()[name]
        list[#list + 1] = { value = name, text = name, saved = set.saved or 0 }
    end
    table.sort(list, function(a, b) return a.saved > b.saved end)
    return list
end

local function PickedSet()
    local all = ns.Sets.All()
    if ns.db.shopSet and all[ns.db.shopSet] then return ns.db.shopSet, all[ns.db.shopSet] end
    local first = SetChoices()[1]
    if first then return first.value, all[first.value] end
end

---What goes on the list: { kind = "header"|"gear"|"consumable", id, text, note }.
local function Lines(set)
    local lines = {}
    if not set then return lines end
    local gear, loading, unknown = {}, 0, 0
    for _, row in ipairs(ns.MatchItems(set.items or {})) do
        if row.where == "missing" and row.id then
            local buyable, name = Buyable(row.id)
            if buyable == nil then
                loading = loading + 1
            elseif buyable == "unknown" then
                unknown = unknown + 1
            elseif buyable then
                gear[#gear + 1] = { kind = "gear", id = row.id, link = row.link, text = name, note = L["missing"] }
            end
        end
    end
    lines[#lines + 1] = { kind = "header", text = L["Gear you could buy (bind on equip)"] }
    if #gear == 0 then
        lines[#lines + 1] = { kind = "note", text = loading > 0 and L["Loading items..."] or L["Nothing missing that can be bought."] }
    end
    for _, line in ipairs(gear) do lines[#lines + 1] = line end
    if unknown > 0 then
        lines[#lines + 1] = { kind = "note", text = L["%d missing piece(s) the game has no info on (maybe not on Forever)."]:format(unknown) }
    end

    local consumables = set.plan and ns.Plan.ConsumableRows(set.plan) or {}
    lines[#lines + 1] = { kind = "header", text = L["Consumables"] }
    if #consumables == 0 then
        lines[#lines + 1] = { kind = "note", text = L["This set's plan has no consumables (import one from wowsims.com to get them)."] }
    end
    for _, row in ipairs(consumables) do
        local _, name = Buyable(row.id)
        local note
        if name == "unknown" then name = nil end
        if row.bags > 0 then
            note = "|cff1eff00" .. L["%d in bags"]:format(row.bags) .. "|r"
        elseif row.bank > 0 then
            note = "|cffffd100" .. L["%d in bank"]:format(row.bank) .. "|r"
        else
            note = "|cffff6040" .. L["none"] .. "|r"
        end
        lines[#lines + 1] = { kind = "consumable", id = row.id, text = name or ("item:" .. row.id), note = note,
            label = ns.Plan.KindName(row.kind) }
    end
    return lines
end

---Search the Auction House for an item by name (the AH's own search bar, buy tab).
local function Search(name)
    local ah = _G.AuctionHouseFrame
    if not (ah and ah:IsShown() and name) then return end
    ns.Safely("ah search", function()
        if ah.SetDisplayMode and _G.AuctionHouseFrameDisplayMode and _G.AuctionHouseFrameDisplayMode.Buy then
            ah:SetDisplayMode(_G.AuctionHouseFrameDisplayMode.Buy)
        end
        local bar = ah.SearchBar
        if bar and bar.SearchBox then
            bar.SearchBox:SetText(name)
            if bar.StartSearch then bar:StartSearch() end
        end
    end)
end

local function Row(i)
    local row = rows[i]
    if row then return row end
    row = CreateFrame("Button", nil, child)
    row:SetSize(ROW_W, ROW_H)
    row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(20, 20)
    row.icon:SetPoint("LEFT", 2, 0)
    row.note = W.Text(row, "GameFontHighlightSmall")
    row.note:SetPoint("RIGHT", -4, 0)
    row.text = W.Text(row, "GameFontHighlight")
    row.text:SetJustifyH("LEFT")
    row:SetScript("OnClick", function(self)
        local line = self.line
        if not (line and line.id) then return end
        if IsShiftKeyDown() then
            local _, link = getInfo(line.id)
            if link then ns.ChatInsert(link) end
            return
        end
        Search(line.text)
    end)
    row:SetScript("OnEnter", function(self)
        local line = self.line
        if not (line and line.id) then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetItemByID(line.id)
        GameTooltip:AddLine(L["Click: search the Auction House. Shift-click: link it."], 0.6, 0.8, 1, true)
        GameTooltip:Show()
    end)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
    rows[i] = row
    return row
end

-- Item rows: icon, one line of text, the note on the right. Headers and notes: wrapped text,
-- as tall as it needs.
local function Shape(row, wrapped)
    row.text:ClearAllPoints()
    if wrapped then
        row.text:SetPoint("TOPLEFT", 4, -5)
        row.text:SetWidth(ROW_W - 8)
        row.text:SetWordWrap(true)
    else
        row.text:SetPoint("LEFT", row.icon, "RIGHT", 6, 0)
        row.text:SetPoint("RIGHT", row.note, "LEFT", -6, 0)
        row.text:SetWordWrap(false)
    end
end

function Fill()
    local name, set = PickedSet()
    setDrop:SetShown(name ~= nil)
    setDrop:Update()
    if not set then
        empty:SetText(L["Save a gear set first (Gear Sets tab), or import one from wowsims.com. Its missing pieces and consumables show here."])
        empty:Show()
        for _, row in ipairs(rows) do row:Hide() end
        return
    end
    empty:Hide()
    local lines = Lines(set)
    local y = 0
    for i, line in ipairs(lines) do
        local row = Row(i)
        row.line = line
        Shape(row, line.kind == "header" or line.kind == "note")
        if line.kind == "header" then
            row.icon:Hide()
            row.text:SetText("|cffffd100" .. line.text .. "|r")
            row.note:SetText("")
            row:EnableMouse(false)
        elseif line.kind == "note" then
            row.icon:Hide()
            row.text:SetText("|cff9d9d9d" .. line.text .. "|r")
            row.note:SetText("")
            row:EnableMouse(false)
        else
            row.icon:Show()
            row.icon:SetTexture(ns.ItemIcon(line.id))
            row.text:SetText(line.label and ("|cff9d9d9d" .. line.label .. ":|r " .. line.text) or line.text)
            row.note:SetText(line.note or "")
            row:EnableMouse(true)
        end
        local height = ROW_H
        if line.kind == "header" or line.kind == "note" then
            height = math.max(ROW_H, math.ceil((row.text:GetStringHeight() or 0) + 10))
        end
        row:SetHeight(height)
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", 0, -y)
        y = y + height
        row:Show()
    end
    for i = #lines + 1, #rows do rows[i]:Hide() end
    child:SetHeight(math.max(10, y))
end

local function Create()
    frame = W.Window("WowSimsGearSyncShopFrame", WIDTH, HEIGHT, "HIGH", true)
    frame:SetTitle(L["Shopping list"])
    frame:SetStatus(L["Click a line to search the Auction House."])
    local label = W.Text(frame, "GameFontNormalSmall", L["For the set:"])
    label:SetPoint("TOPLEFT", 20, -34)
    setDrop = W.Dropdown(frame, WIDTH - 110, {}, function() return (PickedSet()) end, function(value)
        ns.db.shopSet = value
        Fill()
    end)
    setDrop:SetPoint("TOPLEFT", 86, -28)
    -- the choices change as sets are saved, so they're read fresh each time it shows
    frame:HookScript("OnShow", function() setDrop:SetOptions(SetChoices()) end)
    list = W.Box(frame)
    list:SetPoint("TOPLEFT", 18, -58)
    list:SetSize(WIDTH - 36, HEIGHT - 58 - 40)
    local scroll = CreateFrame("ScrollFrame", nil, list, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 6, -6)
    scroll:SetPoint("BOTTOMRIGHT", -26, 6)
    child = CreateFrame("Frame", nil, scroll)
    child:SetSize(ROW_W, 10)
    scroll:SetScrollChild(child)
    empty = W.Text(list, "GameFontDisable")
    empty:SetPoint("TOPLEFT", 10, -10)
    empty:SetWidth(WIDTH - 60)
end

---Show the shopping list (beside the Auction House when it's open).
function ns.ShowShopping()
    if not frame then Create() end
    frame:ClearAllPoints()
    local ah = _G.AuctionHouseFrame
    if ah and ah:IsShown() then
        frame:SetPoint("TOPLEFT", ah, "TOPRIGHT", 6, 0)
    else
        frame:SetPoint("CENTER", 200, 0)
    end
    setDrop:SetOptions(SetChoices())
    frame:Show()
    ns.Safely("shopping list", Fill)
end

---Redraw the list if it's open (a set was saved, renamed or deleted).
function ns.RefreshShopping()
    if not (frame and frame:IsShown()) then return end
    setDrop:SetOptions(SetChoices())
    ns.Safely("shopping list", Fill)
end

function ns.HideShopping()
    if frame then frame:Hide() end
end

ns.On("AUCTION_HOUSE_SHOW", function()
    if ns.db.ahList ~= false then ns.ShowShopping() end
end)
ns.On("AUCTION_HOUSE_CLOSED", ns.HideShopping)
ns.On("GET_ITEM_INFO_RECEIVED", function(_, id)
    if not waiting[id] then return end
    if frame and frame:IsShown() then C_Timer.After(0.2, function() if frame:IsShown() then ns.Safely("shopping list", Fill) end end) end
end)
ns.On("BAG_UPDATE_DELAYED", function()
    if frame and frame:IsShown() then ns.Safely("shopping list", Fill) end
end)
