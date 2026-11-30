-- The Batch results window: what the sim's Batch tab ranked, in game. Left: the ranked results of
-- an encounter (DPS, the difference from your current gear, the gear set's name, how many pieces
-- you have). Right: the picked one on the paper doll, with Equip what I have, Still need, Talents
-- and Save as set. The sim decided the order; nothing here re-ranks it.

local _, ns = ...
local L = ns.L
local W = ns.W

local LIST_W = 330
local WIDTH = 18 + LIST_W + 14 + ns.DOLL_WIDTH + 18
local HEIGHT = 30 + 26 + ns.DOLL_HEIGHT + 30 + 30 + 34
local frame, list, doll, title, info, summary, encounterButtons, prevEnc, nextEnc, encLabel
local batch, encounterIndex, pickedRank = nil, 1, nil
local labels = {}

local function Encounter() return batch and batch.encounters[encounterIndex] end

local function Picked()
    local encounter = Encounter()
    if not encounter then return nil end
    for _, result in ipairs(encounter.results) do
        if result.rank == pickedRank then return result end
    end
end

local function Pct(value)
    local color = value > 0.005 and "|cff1eff00" or (value < -0.005 and "|cffff4040" or "|cff9d9d9d")
    return ("%s%+.1f%%|r"):format(color, value)
end

local function Refresh()
    local encounter = Encounter()
    if not encounter then return end
    encLabel:SetText(("%s  |cff9d9d9d(%d of %d)|r"):format(encounter.name, encounterIndex, #batch.encounters))
    prevEnc:SetShown(#batch.encounters > 1)
    nextEnc:SetShown(#batch.encounters > 1)
    wipe(labels)
    local items, picked = {}, nil
    for _, result in ipairs(encounter.results) do
        local worn, bags, bank, missing = ns.CountRows(ns.MatchItems(result.items))
        local have = worn + bags + bank
        local label = ("#%d  %s  |cffffffff%.0f|r  %s  |cff9d9d9d%d/%d|r"):format(result.rank, Pct(result.diffPct), result.dps,
            ns.Batch.Name(result) .. (result.current and (" |cff66b3ff" .. L["(yours)"] .. "|r") or ""), have, have + missing)
        labels[label] = result
        table.insert(items, label)
        if result.rank == pickedRank then picked = label end
    end
    list:SetItems(items, picked)
    local result = Picked()
    if not result then
        title:SetText(L["Pick a result on the left"])
        info:SetText("|cff9d9d9d" .. L["Ranked by the sim. The numbers after each: how many of its pieces you have."] .. "|r")
        doll:SetRows({})
        summary:SetText("")
        return
    end
    title:SetText(("#%d  %s"):format(result.rank, ns.Batch.Name(result)))
    local bits = { L["%.0f DPS"]:format(result.dps) }
    if result.margin then bits[1] = bits[1] .. (" ±%.0f"):format(result.margin) end
    table.insert(bits, Pct(result.diffPct) .. " " .. L["vs your current gear"])
    if result.talents then table.insert(bits, L["talents %s"]:format(ns.Talents.PointsText(result.talents))) end
    info:SetText(table.concat(bits, "   "))
    local rows = ns.MatchItems(result.items)
    doll:SetRows(rows)
    local worn, bags, bank, missing = ns.CountRows(rows)
    local text = L["You have %d of %d"]:format(worn + bags + bank, worn + bags + bank + missing)
    if result.enchants and result.enchants ~= "" then text = text .. "   |cffffd100" .. L["Enchants: %s"]:format(result.enchants) .. "|r" end
    summary:SetText(text)
end

local function Create()
    frame = W.Window("WowSimsGearSyncBatchFrame", WIDTH, HEIGHT, "DIALOG", true)
    frame:ClearAllPoints()
    frame:SetPoint("CENTER", 0, 20)
    frame:SetTitle(L["Batch results from wowsims.com"])
    frame:SetStatus(L["The sim ranked these. Pick one to see it on you."])

    prevEnc = W.Button(frame, "<", 24, function()
        encounterIndex = (encounterIndex - 2) % #batch.encounters + 1
        pickedRank = nil
        Refresh()
    end)
    prevEnc:SetPoint("TOPLEFT", 18, -30)
    nextEnc = W.Button(frame, ">", 24, function()
        encounterIndex = encounterIndex % #batch.encounters + 1
        pickedRank = nil
        Refresh()
    end)
    nextEnc:SetPoint("TOPLEFT", 18 + LIST_W - 24, -30)
    encLabel = W.Text(frame, "GameFontNormal")
    encLabel:SetPoint("TOPLEFT", 48, -34)
    encLabel:SetWidth(LIST_W - 60)
    encLabel:SetWordWrap(false)

    list = W.List(frame, LIST_W, HEIGHT - 58 - 70, function(label)
        local result = labels[label]
        pickedRank = result and result.rank or nil
        Refresh()
    end, function(label)
        local result = labels[label]
        if not result then return nil end
        local lines = {}
        if result.talentsLabel and result.talentsLabel ~= "" then table.insert(lines, L["Talents: %s"]:format(result.talentsLabel)) end
        if result.rotation and result.rotation ~= "" then table.insert(lines, L["Rotation: %s"]:format(result.rotation)) end
        if result.bundle and result.bundle ~= "" then table.insert(lines, L["Bundle: %s"]:format(result.bundle)) end
        return #lines > 0 and table.concat(lines, "\n") or nil
    end)
    list:SetPoint("TOPLEFT", 18, -58)

    local rightX = 18 + LIST_W + 14
    title = W.Text(frame, "GameFontNormal")
    title:SetPoint("TOPLEFT", rightX, -30)
    title:SetWidth(ns.DOLL_WIDTH)
    title:SetWordWrap(false)
    info = W.Text(frame, "GameFontHighlightSmall")
    info:SetPoint("TOPLEFT", rightX, -46)
    info:SetWidth(ns.DOLL_WIDTH)
    info:SetWordWrap(false)
    doll = ns.CreateDoll(frame)
    doll:SetPoint("TOPLEFT", rightX, -60)
    summary = W.Text(frame, "GameFontHighlightSmall")
    summary:SetPoint("TOPLEFT", rightX, -(60 + ns.DOLL_HEIGHT + 2))
    summary:SetWidth(ns.DOLL_WIDTH)
    summary:SetWordWrap(false)

    local function Result() return Picked() end
    local buttonY = 40
    local equip = W.Button(frame, L["Equip what I have"], 130, function()
        local result = Result()
        if result then ns.Sets.EquipRows(ns.MatchItems(result.items), ns.Batch.Name(result)) end
    end)
    equip:SetPoint("BOTTOMLEFT", rightX, buttonY)
    local need = W.Button(frame, L["Still need"], 84, function()
        local result = Result()
        if result then ns.ShowStillNeed(ns.MatchItems(result.items), ns.Batch.Name(result)) end
    end)
    need:SetPoint("LEFT", equip, "RIGHT", 6, 0)
    local talents = W.Button(frame, L["Talents"], 80, function()
        local result = Result()
        if result and result.talents then ns.ShowTalents({ { name = ns.Batch.Name(result), talents = result.talents } }) end
    end)
    talents:SetPoint("LEFT", need, "RIGHT", 6, 0)
    local save = W.Button(frame, L["Save as set"], 88, function()
        local result = Result()
        if not result then return end
        ns.EditSetWindow(L["Save this as a gear set"], ns.Sets.FreeName(ns.Batch.Name(result)),
            L["Batch #%d: %+.1f%% (%s)"]:format(result.rank, result.diffPct, Encounter().name), function(name, description, private, dps, fight)
                if ns.Sets.All()[name] then
                    ns.Print(L["There's already a set called \"%s\". Pick another name, or delete that one first."]:format(name), true)
                    return false
                end
                local saved = ns.Sets.SaveItems(name, result.items, "sim", description, { talents = result.talents, class = select(2, UnitClass("player")) }, private)
                if saved and dps then
                    -- The sim's own number stays "from the sim's Batch"; a changed one is typed.
                    local same = math.floor((tonumber(dps) or -1) + 0.5) == math.floor(result.dps + 0.5)
                    ns.Sets.SetDps(saved, dps, fight, same and "batch" or "typed", same and Encounter().duration or nil)
                end
            end, true, { value = result.dps, fight = Encounter().name, items = result.items, talents = result.talents })
    end)
    save:SetPoint("LEFT", talents, "RIGHT", 6, 0)
    frame.buttons = { equip, need, talents, save }
    local pending
    frame:SetScript("OnEvent", function()
        if pending or not frame:IsShown() then return end
        pending = true
        C_Timer.After(0.3, function()
            pending = false
            if frame:IsShown() then ns.Safely("batch", Refresh) end
        end)
    end)
    frame:RegisterEvent("BAG_UPDATE_DELAYED")
    frame:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
end

---Show Batch results (nil: the last import).
function ns.ShowBatch(newBatch)
    batch = newBatch or ns.Batch.Last()
    if not batch or not batch.encounters or #batch.encounters == 0 then
        ns.Print(L["No Batch results yet. On wowsims.com run a Batch sim, save its CSV, open it and paste it on the Import tab."], true)
        return
    end
    if not frame then Create() end
    encounterIndex, pickedRank = 1, batch.encounters[1].results[1] and batch.encounters[1].results[1].rank or nil
    frame:Show()
    ns.Safely("batch", Refresh)
end
