-- The gear set window for naming a set and writing its description, used when saving a set
-- (from what you wear or from wowsims.com) and when editing one.

local _, ns = ...
local L = ns.L
local W = ns.W

local WIDTH, HEIGHT = 380, 250
local frame, nameBox, descEdit, onSave

local function Save()
    if not onSave then return end
    local name = strtrim(nameBox:GetText() or "")
    if name == "" then
        ns.Print(L["Type a name for the set first."], true)
        nameBox:SetFocus()
        return
    end
    if onSave(name, descEdit:GetText()) ~= false then frame:Hide() end
end

local function Create()
    frame = W.Window("WowSimsGearSyncEditFrame", WIDTH, HEIGHT, "DIALOG")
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

    local saveButton = W.Button(frame, L["Save"], 110, Save)
    saveButton:SetPoint("BOTTOMRIGHT", -20, 18)
    local cancelButton = W.Button(frame, L["Cancel"], 110, function() frame:Hide() end)
    cancelButton:SetPoint("RIGHT", saveButton, "LEFT", -6, 0)
end

---Open the set window.
---@param title string what the window is for, e.g. "Save what you're wearing"
---@param name string|nil starting name
---@param description string|nil starting description
---@param save fun(name: string, description: string): boolean|nil return false to keep the window open
function ns.EditSetWindow(title, name, description, save)
    if not frame then Create() end
    onSave = save
    frame:SetTitle(title)
    nameBox:SetText(name or "")
    descEdit:SetText(description or "")
    frame:Show()
    nameBox:SetFocus()
    nameBox:HighlightText()
end
