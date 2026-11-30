-- The window for naming a gear set or talent build and writing its description, used when saving
-- (from what you wear, from wowsims.com, from someone else) and when editing. Sets also get the DPS
-- the sim reported and the fight it was for. And "Share this one", for when sharing is on.

local _, ns = ...
local L = ns.L
local W = ns.W

local WIDTH = 380
local HEIGHT_PLAIN, HEIGHT_DPS = 276, 326
local frame, nameBox, descEdit, shareCheck, onSave, dpsLabel, dpsBox, fightLabel, fightBox
local shareValue = true
local withDps = false
local dpsContext -- { items, talents, token } of the set, to check a typed DPS against others

local function Save()
    if not onSave then return end
    local name = strtrim(nameBox:GetText() or "")
    if name == "" then
        ns.Print(L["Type a name first."], true)
        nameBox:SetFocus()
        return
    end
    local dps, fight
    if withDps then
        dps = strtrim(dpsBox:GetText() or "")
        fight = strtrim(fightBox:GetText() or "")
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
    fightLabel = W.Text(frame, "GameFontNormalSmall", L["Fight (like Patchwerk, 3 min)"])
    fightLabel:SetPoint("TOPLEFT", 132, -186)
    fightBox = W.EditBox(frame, WIDTH - 164)
    fightBox:SetPoint("TOPLEFT", 138, -200)
    fightBox:SetMaxLetters(40)
    fightBox:SetScript("OnEnterPressed", Save)
    dpsBox:SetScript("OnTabPressed", function() fightBox:SetFocus() end)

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
    fightBox:SetText(start.fight or "")
    for _, part in ipairs({ dpsLabel, dpsBox, fightLabel, fightBox }) do part:SetShown(withDps) end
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
