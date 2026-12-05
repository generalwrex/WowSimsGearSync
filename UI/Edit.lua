-- The window for naming a gear set or talent build and writing its description, used when saving
-- (from what you wear, from wowsims.com, from someone else) and when editing. Sets also get the DPS
-- the sim reported and the fight it was for. And "Share this one", for when sharing is on.

local _, ns = ...
local L = ns.L
local W = ns.W

local WIDTH = 380
local HEIGHT_PLAIN, HEIGHT_DPS = 276, 326
local frame, nameBox, descEdit, shareCheck, onSave, dpsLabel, dpsBox, fightLabel, fightBox, fightDrop
local fightValue -- the picked fight, or OTHER (typed in fightBox)
local OTHER = "__other__"

-- The sim's encounter presets for Forever (wowsims/forever sim/encounters): Raid Target is its default.
local SIM_FIGHTS = { "Raid Target", "Movement", "Dynamic Adds", "Custom Boss" }

---The fights to pick from: the sim's presets, then fights seen in your Batch imports, your sets and
---shared sets, then Other (type one).
local function FightChoices()
    local list, seen = {}, {}
    local function Add(name)
        if type(name) ~= "string" then return end
        name = strtrim(name)
        if name == "" or seen[name:lower()] then return end
        seen[name:lower()] = true
        list[#list + 1] = { value = name, text = name }
    end
    for _, name in ipairs(SIM_FIGHTS) do Add(name) end
    local batch = ns.db and ns.db.batch
    for _, encounter in ipairs(batch and batch.encounters or {}) do Add(encounter.name) end
    for _, set in pairs(ns.Sets.All()) do Add(set.dps and set.dps.fight) end
    if ns.Share then
        for _, set in ipairs(ns.Share.SharedSets()) do Add(set.dps and set.dps.fight) end
    end
    list[#list + 1] = { value = OTHER, text = L["Other..."], tip = L["Type a fight that isn't in the list."] }
    return list
end

local function FightText()
    if fightValue == OTHER then return strtrim(fightBox:GetText() or "") end
    return fightValue or ""
end

local function ShowFightBox()
    local other = fightDrop:IsShown() and fightValue == OTHER
    fightBox:SetShown(other)
    if other then fightBox:SetFocus() end
end
local shareValue = true
local withDps = false
local dpsContext -- { items, talents, token } of the set, to check a typed DPS against others

local function Save()
    if not onSave then return end
    local name = ns.CleanName(nameBox:GetText())
    if name == "" then
        ns.Print(L["Type a name first."], true)
        nameBox:SetFocus()
        return
    end
    local dps, fight
    if withDps then
        dps = strtrim(dpsBox:GetText() or "")
        fight = FightText()
        if dps ~= "" then
            local ok, why = ns.Dps.Make(dps:gsub(",", ""), fight, "typed")
            if not ok then
                ns.Print(why or L["Type the DPS as a number, like 1523."], true)
                dpsBox:SetFocus()
                return
            end
            dps = dps:gsub(",", "")
        end
    end
    local function Finish()
        if onSave(name, descEdit:GetText(), not shareValue, dps, fight) ~= false then frame:Hide() end
    end
    -- A DPS far off what others have for the same gear, talents and fight: ask first.
    if withDps and dps and dps ~= "" and dpsContext and dpsContext.items then
        local entry = ns.Dps.Make(dps, fight, "typed", dpsContext.items, dpsContext.talents)
        if entry and ns.Dps.LooksWrong(entry, dpsContext.items, dpsContext.talents, dpsContext.token) then
            W.Confirm(L["%s DPS doesn't look right for this gear and fight. Are you sure?"]:format(dps), L["Save anyway"], Finish)
            return
        end
    end
    Finish()
end

local function Create()
    frame = W.Window("WowSimsGearSyncEditFrame", WIDTH, HEIGHT_DPS, "DIALOG")
    frame:ClearAllPoints()
    frame:SetPoint("CENTER", 0, 60)

    local nameLabel = W.Text(frame, "GameFontNormalSmall", L["Name"])
    nameLabel:SetPoint("TOPLEFT", 20, -30)
    nameBox = W.EditBox(frame, WIDTH - 52)
    nameBox:SetPoint("TOPLEFT", 26, -44)
    nameBox:SetScript("OnTabPressed", function() descEdit:SetFocus() end)
    nameBox:SetScript("OnEnterPressed", Save)
    -- Names are shared with other players: letters, numbers, apostrophes and spaces only. Anything
    -- else is dropped as you type (or paste), keeping the cursor where it was.
    local nameRule = W.Text(frame, "GameFontDisableSmall", L["Letters, numbers, apostrophes and spaces only"])
    nameRule:SetPoint("TOPRIGHT", -26, -32)
    nameBox:SetScript("OnTextChanged", function(self, userInput)
        if not userInput then return end
        local text = self:GetText() or ""
        local clean = ns.CleanName(text, true)
        if clean == text then return end
        local cursor = self.GetCursorPosition and self:GetCursorPosition() or #text
        local before = ns.CleanName(text:sub(1, cursor), true)
        self:SetText(clean)
        if self.SetCursorPosition then self:SetCursorPosition(#before) end
    end)

    local descLabel = W.Text(frame, "GameFontNormalSmall", L["Description (optional)"])
    descLabel:SetPoint("TOPLEFT", 20, -74)
    local area
    area, descEdit = W.TextArea(frame, WIDTH - 40, 92)
    area:SetPoint("TOPLEFT", 20, -88)
    descEdit:SetMaxLetters(200)

    -- The DPS the sim reported for this set, and the fight it was simmed on (sets only).
    dpsLabel = W.Text(frame, "GameFontNormalSmall", L["Sim DPS (optional)"])
    dpsLabel:SetPoint("TOPLEFT", 20, -186)
    dpsBox = W.EditBox(frame, 90)
    dpsBox:SetPoint("TOPLEFT", 26, -200)
    dpsBox:SetMaxLetters(9)
    dpsBox:SetScript("OnEnterPressed", Save)
    fightLabel = W.Text(frame, "GameFontNormalSmall", L["Fight (the sim's encounter)"])
    fightLabel:SetPoint("TOPLEFT", 132, -186)
    fightDrop = W.Dropdown(frame, 110, FightChoices(), function() return fightValue end, function(value)
        fightValue = value
        ShowFightBox()
    end)
    fightDrop:SetPoint("TOPLEFT", 132, -198)
    fightDrop:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(L["Fight"])
        GameTooltip:AddLine(L["The encounter you simmed on wowsims.com (Raid Target is the sim's default). Other... lets you type one."], 1, 1, 1, true)
        GameTooltip:Show()
    end)
    fightDrop:SetScript("OnLeave", function() GameTooltip:Hide() end)
    fightBox = W.EditBox(frame, WIDTH - 280)
    fightBox:SetPoint("TOPLEFT", 252, -200)
    fightBox:SetMaxLetters(40)
    fightBox:SetScript("OnEnterPressed", Save)

    shareCheck = W.Check(frame, L["Share this one with other Gear Sync players"], function() return shareValue end,
        function(value) shareValue = value end)
    shareCheck.note = W.Text(frame, "GameFontDisableSmall", L["Only while sharing is on (Gear Finder, My sharing)."])

    local saveButton = W.Button(frame, L["Save"], 110, Save)
    saveButton:SetPoint("BOTTOMRIGHT", -20, 18)
    local cancelButton = W.Button(frame, L["Cancel"], 110, function() frame:Hide() end)
    cancelButton:SetPoint("RIGHT", saveButton, "LEFT", -6, 0)
end

---Open the window.
---@param title string what the window is for, e.g. "Save what you're wearing"
---@param name string|nil starting name
---@param description string|nil starting description
---@param save fun(name: string, description: string, private: boolean, dps: string|nil, fight: string|nil): boolean|nil
---  return false to keep the window open
---@param private boolean|nil starts with "Share this one" unticked
---@param dps table|boolean|nil sets: true (empty DPS boxes) or { value, fight, items, talents, token } to start
---  with (items and talents let a typed DPS be checked); nil for builds
function ns.EditSetWindow(title, name, description, save, private, dps)
    if not frame then Create() end
    onSave = save
    shareValue = not private
    withDps = dps ~= nil and dps ~= false
    frame:SetTitle(title)
    nameBox:SetText(name or "")
    descEdit:SetText(description or "")
    local start = type(dps) == "table" and dps or {}
    dpsContext = start.items and start or nil
    dpsBox:SetText(start.value and tostring(math.floor(start.value + 0.5)) or "")
    -- The fight: one of the choices, or Other with the text typed in.
    local choices = FightChoices()
    fightDrop:SetOptions(choices)
    fightBox:SetText("")
    if start.fight and start.fight ~= "" then
        fightValue = OTHER
        for _, choice in ipairs(choices) do
            if choice.value ~= OTHER and choice.value:lower() == start.fight:lower() then fightValue = choice.value end
        end
        if fightValue == OTHER then fightBox:SetText(start.fight) end
    else
        fightValue = SIM_FIGHTS[1]
    end
    fightDrop:Update()
    for _, part in ipairs({ dpsLabel, dpsBox, fightLabel, fightDrop }) do part:SetShown(withDps) end
    fightBox:SetShown(withDps and fightValue == OTHER)
    frame:SetHeight(withDps and HEIGHT_DPS or HEIGHT_PLAIN)
    local y = withDps and -232 or -186
    shareCheck:ClearAllPoints()
    shareCheck:SetPoint("TOPLEFT", 18, y)
    shareCheck.note:ClearAllPoints()
    shareCheck.note:SetPoint("TOPLEFT", 46, y - 22)
    shareCheck:SetChecked(shareValue)
    shareCheck.note:SetShown(not ns.db.share)
    frame:Show()
    nameBox:SetFocus()
    nameBox:HighlightText()
end
