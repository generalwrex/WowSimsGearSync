-- The window for naming a gear set or talent build and writing its description, used when saving
-- (from what you wear, from wowsims.com, from someone else) and when editing. It also has
-- "Share this one", for when sharing is on in Settings.

local _, ns = ...
local L = ns.L
local W = ns.W

local WIDTH, HEIGHT = 380, 276
local frame, nameBox, descEdit, shareCheck, onSave
local shareValue = true

local function Save()
    if not onSave then return end
    local name = strtrim(nameBox:GetText() or "")
    if name == "" then
        ns.Print(L["Type a name first."], true)
        nameBox:SetFocus()
        return
    end
    if onSave(name, descEdit:GetText(), not shareValue) ~= false then frame:Hide() end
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

    shareCheck = W.Check(frame, L["Share this one with other Gear Sync players"], function() return shareValue end,
        function(value) shareValue = value end)
    shareCheck:SetPoint("TOPLEFT", 18, -186)
    shareCheck.note = W.Text(frame, "GameFontDisableSmall", L["Only while sharing is on (Finder tab, My sharing)."])
    shareCheck.note:SetPoint("TOPLEFT", 46, -208)

    local saveButton = W.Button(frame, L["Save"], 110, Save)
    saveButton:SetPoint("BOTTOMRIGHT", -20, 18)
    local cancelButton = W.Button(frame, L["Cancel"], 110, function() frame:Hide() end)
    cancelButton:SetPoint("RIGHT", saveButton, "LEFT", -6, 0)
end

---Open the window.
---@param title string what the window is for, e.g. "Save what you're wearing"
---@param name string|nil starting name
---@param description string|nil starting description
---@param save fun(name: string, description: string, private: boolean): boolean|nil return false to keep the window open
---@param private boolean|nil starts with "Share this one" unticked
function ns.EditSetWindow(title, name, description, save, private)
    if not frame then Create() end
    onSave = save
    shareValue = not private
    frame:SetTitle(title)
    nameBox:SetText(name or "")
    descEdit:SetText(description or "")
    shareCheck:SetChecked(shareValue)
    shareCheck.note:SetShown(not ns.db.share)
    frame:Show()
    nameBox:SetFocus()
    nameBox:HighlightText()
end
