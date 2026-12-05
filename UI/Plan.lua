-- The plan window: what a set's plan has besides gear. Class (with a warning when it isn't yours),
-- talents compared with yours, professions, the consumables with how many you have, and the buffs
-- the sim assumed. "Take from bank" moves the plan's consumables out of the open bank.

local _, ns = ...
local L = ns.L
local W = ns.W

local WIDTH, HEIGHT = 440, 470
local ROW_H = 22
local frame, lines, consumeBox, rows, buffsText, talentsButton, bankButton, current

local function ItemName(id)
    local getInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    local _, link = getInfo(id)
    if link then return link end
    if Item and Item.CreateFromItemID then
        Item:CreateFromItemID(id):ContinueOnItemLoad(function()
            if frame and frame:IsShown() then C_Timer.After(0.2, function() ns.ShowPlan() end) end
        end)
    end
    return "|cff9d9d9d[" .. L["item %d"]:format(id) .. "]|r"
end

local function ProfessionsText(plan)
    if not plan.professions or #plan.professions == 0 then return nil end
    local have = ns.Plan.MyProfessions()
    local parts, missing = {}, false
    for _, english in ipairs(plan.professions) do
        -- The sim names professions in English; the game gives yours in your language.
        local name = L[english]
        if next(have) and not have[name:lower()] and not have[english:lower()] then
            table.insert(parts, "|cffff8040" .. name .. "|r")
            missing = true
        else
            table.insert(parts, name)
        end
    end
    local text = L["Professions: %s"]:format(table.concat(parts, ", "))
    if missing then text = text .. "  |cff9d9d9d" .. L["(orange: you don't have it, so its bonuses won't apply)"] .. "|r" end
    return text
end

local function TalentsText(plan)
    if not plan.talents then return L["Talents: not in this plan"] end
    local text = L["Talents: %s"]:format(ns.Talents.PointsText(plan.talents))
    if ns.Plan.OtherClass(plan) then return text end
    local mine = ns.Talents.StringOf("player")
    if not mine then return text end
    local diff = ns.Talents.Difference(plan.talents, mine)
    if diff == 0 then return text .. "  |cff1eff00" .. L["same as yours"] .. "|r" end
    return text .. "  " .. L["(yours %s, %d points different)"]:format(ns.Talents.PointsText(mine), diff)
end

local function Fill()
    local plan = current.plan or {}
    frame:SetTitle(L["Plan for \"%s\""]:format(current.name))
    local classLine
    if plan.class then
        local name = ns.Plan.ClassName(plan.class) .. (plan.race and (" (" .. L[plan.race] .. ")") or "")
        if ns.Plan.OtherClass(plan) then
            classLine = "|cffff4040" .. L["This plan is for a %s; you're a %s."]:format(ns.Plan.ClassName(plan.class),
                ns.Plan.ClassName(select(2, UnitClass("player")))) .. "|r"
        else
            classLine = L["Class: %s"]:format(name)
        end
    else
        classLine = "|cff9d9d9d" .. L["Class: not in this plan"] .. "|r"
    end
    lines[1]:SetText(classLine)
    lines[2]:SetText(TalentsText(plan))
    lines[3]:SetText(ProfessionsText(plan) or ("|cff9d9d9d" .. L["Professions: not in this plan"] .. "|r"))
    talentsButton:SetEnabled(plan.talents ~= nil)

    local list = ns.Plan.ConsumableRows(plan)
    local inBank = 0
    for i, row in ipairs(list) do
        local line = rows[i]
        if not line then
            line = CreateFrame("Button", nil, consumeBox.child)
            line:SetSize(WIDTH - 36 - 32, ROW_H)
            line:SetPoint("TOPLEFT", 0, -(i - 1) * ROW_H)
            line.icon = line:CreateTexture(nil, "ARTWORK")
            line.icon:SetSize(18, 18)
            line.icon:SetPoint("LEFT", 2, 0)
            line.text = W.Text(line, "GameFontHighlightSmall")
            line.text:SetPoint("LEFT", 24, 0)
            line.text:SetPoint("RIGHT", -110, 0)
            line.count = W.Text(line, "GameFontHighlightSmall")
            line.count:SetPoint("RIGHT", -4, 0)
            line.count:SetWidth(104)
            line.count:SetJustifyH("RIGHT")
            line:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
            line:SetScript("OnEnter", function(self)
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:SetHyperlink("item:" .. self.id)
                GameTooltip:Show()
            end)
            line:SetScript("OnLeave", function() GameTooltip:Hide() end)
            line:SetScript("OnClick", function(self)
                if IsShiftKeyDown() then
                    local _, link = ((C_Item and C_Item.GetItemInfo) or GetItemInfo)(self.id)
                    if link then ns.ChatInsert(link) end
                end
            end)
            rows[i] = line
        end
        line.id = row.id
        line.icon:SetTexture(ns.ItemIcon(row.id))
        line.text:SetText("|cffffd100" .. ns.Plan.KindName(row.kind) .. ":|r " .. ItemName(row.id))
        local parts = {}
        if row.bags > 0 then
            table.insert(parts, "|cff1eff00" .. L["%d in bags"]:format(row.bags) .. "|r")
        end
        if row.bank > 0 then
            table.insert(parts, "|cff66b3ff" .. L["%d in bank"]:format(row.bank) .. "|r")
            if row.bags == 0 then inBank = inBank + 1 end
        end
        line.count:SetText(#parts > 0 and table.concat(parts, ", ") or ("|cffff4040" .. L["none"] .. "|r"))
        line:Show()
    end
    for i = #list + 1, #rows do rows[i]:Hide() end
    consumeBox.child:SetHeight(math.max(10, #list * ROW_H))
    consumeBox.empty:SetShown(#list == 0)
    bankButton:SetEnabled(ns.bankOpen and inBank > 0)

    if plan.buffs and #plan.buffs > 0 then
        buffsText:SetText(L["The sim assumed these buffs: %s. Without them your numbers in game are lower."]:format(table.concat(plan.buffs, ", ")))
    else
        buffsText:SetText("")
    end
    frame:SetStatus(ns.bankOpen and L["Shift-click a consumable to link it."] or L["Open your bank to take consumables out of it."])
end

-- Takes the plan's consumables that aren't in your bags out of the open bank, one stack per step.
local function TakeFromBank()
    if not ns.bankOpen or InCombatLockdown() then return end
    local wanted = {}
    for _, row in ipairs(ns.Plan.ConsumableRows(current.plan)) do
        if row.bags == 0 and row.bank > 0 then wanted[row.id] = true end
    end
    local queue = {}
    for _, bag in ipairs(ns.BankContainers()) do
        local ok, size = pcall(C_Container.GetContainerNumSlots, bag)
        for slot = 1, (ok and tonumber(size)) or 0 do
            local id = ns.ItemId(C_Container.GetContainerItemLink(bag, slot))
            if id and wanted[id] then
                wanted[id] = nil
                table.insert(queue, { bag = bag, slot = slot })
            end
        end
    end
    local function Step(i)
        if i > #queue or not ns.bankOpen then
            if frame:IsShown() then Fill() end
            return
        end
        ns.Safely("take from bank", C_Container.UseContainerItem, queue[i].bag, queue[i].slot)
        C_Timer.After(0.3, function() Step(i + 1) end)
    end
    Step(1)
end

local function Create()
    frame = W.Window("WowSimsGearSyncPlanFrame", WIDTH, HEIGHT, "DIALOG", true)
    frame:ClearAllPoints()
    frame:SetPoint("CENTER", 40, 30)
    lines = {}
    for i = 1, 3 do
        lines[i] = W.Text(frame, "GameFontHighlight")
        lines[i]:SetPoint("TOPLEFT", 20, -30 - (i - 1) * 22)
        lines[i]:SetWidth(WIDTH - 40 - (i == 2 and 110 or 0))
    end
    talentsButton = W.Button(frame, L["View talents"], 104, function()
        local plan = current.plan
        if plan and plan.talents then ns.ShowTalents({ { name = current.name, talents = plan.talents, class = plan.class } }) end
    end)
    talentsButton:SetPoint("TOPRIGHT", -18, -48)

    local label = W.Text(frame, "GameFontNormal", L["Consumables"])
    label:SetPoint("TOPLEFT", 20, -104)
    consumeBox = W.Box(frame)
    consumeBox:SetPoint("TOPLEFT", 18, -120)
    consumeBox:SetSize(WIDTH - 36, 200)
    local scroll = CreateFrame("ScrollFrame", nil, consumeBox, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 6, -6)
    scroll:SetPoint("BOTTOMRIGHT", -26, 6)
    consumeBox.child = CreateFrame("Frame", nil, scroll)
    consumeBox.child:SetSize(WIDTH - 36 - 32, 10)
    scroll:SetScrollChild(consumeBox.child)
    consumeBox.empty = W.Text(consumeBox, "GameFontDisable", L["No consumables in this plan."])
    consumeBox.empty:SetPoint("TOPLEFT", 10, -10)
    rows = {}

    bankButton = W.Button(frame, L["Take from bank"], 130, TakeFromBank)
    bankButton:SetPoint("TOPLEFT", consumeBox, "BOTTOMLEFT", 0, -6)

    buffsText = W.Text(frame, "GameFontDisableSmall")
    buffsText:SetPoint("TOPLEFT", 20, -(120 + 200 + 36))
    buffsText:SetWidth(WIDTH - 40)
end

---Show a set's or an import's plan.
---@param name string|nil nil redraws the last one
---@param plan table|nil
function ns.ShowPlan(name, plan)
    if name then current = { name = name, plan = plan or {} } end
    if not current then return end
    if not frame then Create() end
    frame:Show()
    ns.Safely("plan", Fill)
end

-- Counts change as things move.
local pending
local function Soon()
    if pending or not frame or not frame:IsShown() then return end
    pending = true
    C_Timer.After(0.3, function()
        pending = false
        if frame:IsShown() then ns.Safely("plan", Fill) end
    end)
end
ns.On("BAG_UPDATE_DELAYED", Soon)
ns.On("BANKFRAME_OPENED", Soon)
ns.On("BANKFRAME_CLOSED", Soon)
