-- Small UI building blocks on plain frames (no libraries needed).

local _, ns = ...

local W = {}
ns.W = W

W.BACKDROP = {
    bgFile = "Interface\\Buttons\\WHITE8x8",
    edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
    edgeSize = 14,
    insets = { left = 3, right = 3, top = 3, bottom = 3 },
}

---A dark box with a thin border.
function W.Box(parent)
    local box = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    box:SetBackdrop(W.BACKDROP)
    box:SetBackdropColor(0.06, 0.06, 0.08, 0.92)
    box:SetBackdropBorderColor(0.35, 0.35, 0.4, 1)
    return box
end

function W.Text(parent, font, text)
    local fs = parent:CreateFontString(nil, "OVERLAY", font or "GameFontHighlightSmall")
    fs:SetJustifyH("LEFT")
    if text then fs:SetText(text) end
    return fs
end

function W.Button(parent, text, width, onClick)
    local button = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    button:SetSize(width or 120, 22)
    button:SetText(text)
    if onClick then button:SetScript("OnClick", function() ns.Safely("button", onClick) end) end
    return button
end

function W.EditBox(parent, width)
    local box = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
    box:SetSize(width or 160, 20)
    box:SetAutoFocus(false)
    box:SetMaxLetters(48)
    box:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    box:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    return box
end

function W.Check(parent, text, get, set)
    local check = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    check:SetSize(24, 24)
    local label = W.Text(check, "GameFontHighlight", text)
    label:SetPoint("LEFT", check, "RIGHT", 4, 0)
    check:SetScript("OnShow", function(self) self:SetChecked(get()) end)
    check:SetScript("OnClick", function(self) ns.Safely("setting", set, self:GetChecked() and true or false) end)
    return check
end

---A scrolling multi-line edit box inside a box. Returns the box frame and the edit box.
function W.TextArea(parent, width, height)
    local box = W.Box(parent)
    box:SetSize(width, height)
    local scroll = CreateFrame("ScrollFrame", nil, box, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 6, -6)
    scroll:SetPoint("BOTTOMRIGHT", -26, 6)
    local edit = CreateFrame("EditBox", nil, scroll)
    edit:SetMultiLine(true)
    edit:SetAutoFocus(false)
    edit:SetFontObject(ChatFontSmall or GameFontHighlightSmall)
    edit:SetWidth(width - 36)
    edit:SetHeight(height - 12)
    edit:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    scroll:SetScrollChild(edit)
    -- Clicking anywhere in the box puts the cursor in the text.
    box:EnableMouse(true)
    box:SetScript("OnMouseDown", function() edit:SetFocus() end)
    return box, edit
end

---Our own yes/no window. (Blizzard's StaticPopup is never used: touching it from an addon
---taints the game's own pop-ups, and then the game blocks their actions and blames us.)
local confirm
function W.Confirm(text, yesText, onYes)
    if not confirm then
        confirm = CreateFrame("Frame", "WowSimsGearSyncConfirmFrame", UIParent, "BackdropTemplate")
        confirm:SetSize(320, 110)
        confirm:SetPoint("CENTER", 0, 120)
        confirm:SetFrameStrata("DIALOG")
        confirm:SetBackdrop(W.BACKDROP)
        confirm:SetBackdropColor(0.04, 0.04, 0.06, 0.97)
        confirm:SetBackdropBorderColor(0.6, 0.6, 0.65, 1)
        confirm:EnableMouse(true)
        table.insert(UISpecialFrames, "WowSimsGearSyncConfirmFrame") -- Escape closes it
        confirm.text = W.Text(confirm, "GameFontHighlight")
        confirm.text:SetPoint("TOPLEFT", 16, -18)
        confirm.text:SetPoint("TOPRIGHT", -16, -18)
        confirm.text:SetJustifyH("CENTER")
        confirm.yes = W.Button(confirm, "", 110, function()
            confirm:Hide()
            if confirm.onYes then confirm.onYes() end
        end)
        confirm.yes:SetPoint("BOTTOMRIGHT", confirm, "BOTTOM", -4, 16)
        confirm.no = W.Button(confirm, CANCEL or "Cancel", 110, function() confirm:Hide() end)
        confirm.no:SetPoint("BOTTOMLEFT", confirm, "BOTTOM", 4, 16)
    end
    confirm.text:SetText(text)
    confirm.yes:SetText(yesText or YES or "Yes")
    confirm.onYes = onYes
    confirm:Show()
    return confirm
end

---A list of clickable text rows with a scrollbar. list:SetItems(names, selected) fills it,
---onClick(name) runs when a row is clicked; tooltipOf(name), if given, returns text shown on hover.
function W.List(parent, width, height, onClick, tooltipOf)
    local box = W.Box(parent)
    box:SetSize(width, height)
    local scroll = CreateFrame("ScrollFrame", nil, box, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 5, -5)
    scroll:SetPoint("BOTTOMRIGHT", -26, 5)
    local child = CreateFrame("Frame", nil, scroll)
    child:SetSize(width - 32, 10)
    scroll:SetScrollChild(child)
    local rows = {}
    local ROW_H = 20

    function box:SetItems(items, selected)
        for i, name in ipairs(items) do
            local row = rows[i]
            if not row then
                row = CreateFrame("Button", nil, child)
                row:SetSize(width - 32, ROW_H)
                row:SetPoint("TOPLEFT", 0, -(i - 1) * ROW_H)
                row.bg = row:CreateTexture(nil, "BACKGROUND")
                row.bg:SetAllPoints()
                row.text = W.Text(row, "GameFontHighlight")
                row.text:SetPoint("LEFT", 6, 0)
                row.text:SetPoint("RIGHT", -4, 0)
                row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
                row:SetScript("OnClick", function(self) ns.Safely("list", onClick, self.name) end)
                row:SetScript("OnEnter", function(self)
                    local text = tooltipOf and tooltipOf(self.name)
                    if not text then return end
                    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                    GameTooltip:SetText(self.name)
                    GameTooltip:AddLine(text, 1, 1, 1, true)
                    GameTooltip:Show()
                end)
                row:SetScript("OnLeave", function() GameTooltip:Hide() end)
                rows[i] = row
            end
            row.name = name
            row.text:SetText(name)
            if name == selected then
                row.bg:SetColorTexture(1, 0.82, 0, 0.18)
            else
                row.bg:SetColorTexture(0, 0, 0, 0)
            end
            row:Show()
        end
        for i = #items + 1, #rows do rows[i]:Hide() end
        child:SetHeight(math.max(10, #items * ROW_H))
    end
    return box
end
