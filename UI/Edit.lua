-- The gear set window for naming a set and writing its description, used when saving a set
-- (from what you wear or from wowsims.com) and when editing one.

local _, ns = ...
local L = ns.L
local W = ns.W

local WIDTH, HEIGHT = 360, 230
local frame, heading, nameBox, descEdit, onSave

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
    frame = CreateFrame("Frame", "WowSimsGearSyncEditFrame", UIParent, "BackdropTemplate")
    frame:SetSize(WIDTH, HEIGHT)
    frame:SetPoint("CENTER", 0, 60)
    frame:SetFrameStrata("DIALOG")
    frame:SetBackdrop(W.BACKDROP)
    frame:SetBackdropColor(0.04, 0.04, 0.05, 0.97)
    frame:SetBackdropBorderColor(0.45, 0.45, 0.5, 1)
    frame:EnableMouse(true)
    frame:SetMovable(true)
    frame:SetClampedToScreen(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
    table.insert(UISpecialFrames, "WowSimsGearSyncEditFrame")

    heading = W.Text(frame, "GameFontNormal")
    heading:SetPoint("TOPLEFT", 14, -12)
    heading:SetWidth(WIDTH - 50)
    local close = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", 0, 0)

    local nameLabel = W.Text(frame, "GameFontHighlightSmall", L["Name"])
    nameLabel:SetPoint("TOPLEFT", 14, -38)
    nameBox = W.EditBox(frame, WIDTH - 40)
    nameBox:SetPoint("TOPLEFT", 20, -52)
    nameBox:SetScript("OnTabPressed", function() descEdit:SetFocus() end)
    nameBox:SetScript("OnEnterPressed", Save)

    local descLabel = W.Text(frame, "GameFontHighlightSmall", L["Description (optional)"])
    descLabel:SetPoint("TOPLEFT", 14, -82)
    local area
    area, descEdit = W.TextArea(frame, WIDTH - 28, 86)
    area:SetPoint("TOPLEFT", 14, -96)
    descEdit:SetMaxLetters(200)

    local saveButton = W.Button(frame, L["Save"], 110, Save)
    saveButton:SetPoint("BOTTOMRIGHT", -14, 12)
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
    heading:SetText(title)
    nameBox:SetText(name or "")
    descEdit:SetText(description or "")
    frame:Show()
    nameBox:SetFocus()
    nameBox:HighlightText()
end
