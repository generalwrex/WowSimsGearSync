-- Small UI building blocks on plain frames (no libraries needed).

local _, ns = ...

local W = {}
ns.W = W

-- Classic look: the game's dialog box with the gold title plate, gray panes, a status bar and a
-- Close button at the bottom, folder tabs. MortarStack's Theme switches all of it to Dark, Darker
-- classic or Modern (flat panels, square buttons) at any time: Settings > Theme.

local Theme = MortarStack and MortarStack:Has("Theme") and MortarStack:Get("Theme")
ns.Theme = Theme and Theme.New({
    store = function() return ns.db end,
    name = "WoWSims Gear Sync",
    quietly = function(label, fn, ...) return ns.Quietly(label, fn, ...) end,
    print = function(text) if ns.Print then ns.Print(text, true) end end,
    L = ns.L,
}) or nil

-- Gray pane (lists, text boxes, the tab area, the status bar).
W.BACKDROP = {
    bgFile = "Interface\\ChatFrame\\ChatFrameBackground",
    edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
    tile = true, tileSize = 16, edgeSize = 16,
    insets = { left = 3, right = 3, top = 5, bottom = 3 },
}
-- The window itself.
W.DIALOG_BACKDROP = {
    bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
    edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
    tile = true, tileSize = 32, edgeSize = 32,
    insets = { left = 8, right = 8, top = 8, bottom = 8 },
}
local HEADER = 131080 -- Interface\DialogFrame\UI-DialogBox-Header

---A gray box with a thin border.
function W.Box(parent)
    local box = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    box:SetBackdrop(W.BACKDROP)
    box:SetBackdropColor(0.1, 0.1, 0.1, 0.5)
    box:SetBackdropBorderColor(0.4, 0.4, 0.4)
    if ns.Theme then ns.Theme.Pane(box, { backdrop = W.BACKDROP }) end
    return box
end

---A movable dialog window with the gold title plate. Escape closes it. With withBar, it gets a
---status bar and a Close button along the bottom (window:SetStatus(text)).
function W.Window(name, width, height, strata, withBar)
    local window = CreateFrame("Frame", name, UIParent, "BackdropTemplate")
    window:SetSize(width, height)
    window:SetPoint("CENTER")
    window:SetFrameStrata(strata or "HIGH")
    window:SetBackdrop(W.DIALOG_BACKDROP)
    window:SetBackdropColor(0, 0, 0, 1)
    window:EnableMouse(true)
    window:SetMovable(true)
    window:SetClampedToScreen(true)
    window:Hide()
    table.insert(UISpecialFrames, name) -- Escape closes it

    -- Title plate: three pieces of the dialog header, the middle one as wide as the title.
    local mid = window:CreateTexture(nil, "OVERLAY")
    mid:SetTexture(HEADER)
    mid:SetTexCoord(0.31, 0.67, 0, 0.63)
    mid:SetPoint("TOP", 0, 12)
    mid:SetSize(100, 40)
    local left = window:CreateTexture(nil, "OVERLAY")
    left:SetTexture(HEADER)
    left:SetTexCoord(0.21, 0.31, 0, 0.63)
    left:SetPoint("RIGHT", mid, "LEFT")
    left:SetSize(30, 40)
    local right = window:CreateTexture(nil, "OVERLAY")
    right:SetTexture(HEADER)
    right:SetTexCoord(0.67, 0.77, 0, 0.63)
    right:SetPoint("LEFT", mid, "RIGHT")
    right:SetSize(30, 40)
    local title = window:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetPoint("TOP", mid, "TOP", 0, -14)
    function window:SetTitle(text)
        title:SetText(text)
        mid:SetWidth((title:GetStringWidth() or 0) + 10)
    end
    if ns.Theme then
        ns.Theme.Dialog(window, {
            backdrop = W.DIALOG_BACKDROP, textures = { left, mid, right }, title = title,
            plateTitle = function(t) t:SetPoint("TOP", mid, "TOP", 0, -14) end,
            flatTitle = function(t) t:SetPoint("TOP", window, "TOP", 0, -8) end,
        })
    end

    -- Drag by the top strip.
    local grip = CreateFrame("Frame", nil, window)
    grip:SetPoint("TOPLEFT", 8, -2)
    grip:SetPoint("TOPRIGHT", -8, -2)
    grip:SetHeight(22)
    grip:EnableMouse(true)
    grip:SetScript("OnMouseDown", function() window:StartMoving() end)
    grip:SetScript("OnMouseUp", function() window:StopMovingOrSizing() end)

    if withBar then
        local close = W.Button(window, CLOSE or "Close", 100, function() window:Hide() end)
        close:SetHeight(20)
        close:SetPoint("BOTTOMRIGHT", -27, 17)
        local bar = CreateFrame("Frame", nil, window, "BackdropTemplate")
        bar:SetPoint("BOTTOMLEFT", 15, 15)
        bar:SetPoint("BOTTOMRIGHT", -132, 15)
        bar:SetHeight(24)
        bar:SetBackdrop(W.BACKDROP)
        bar:SetBackdropColor(0.1, 0.1, 0.1)
        bar:SetBackdropBorderColor(0.4, 0.4, 0.4)
        if ns.Theme then ns.Theme.Pane(bar, { backdrop = W.BACKDROP, solid = true }) end
        local status = bar:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        status:SetPoint("TOPLEFT", 7, -2)
        status:SetPoint("BOTTOMRIGHT", -7, 2)
        status:SetJustifyH("LEFT")
        function window:SetStatus(text) status:SetText(text or "") end
    end
    return window
end

---A folder tab like the exporter's (Main / Saved Data). tab:SetSelected(on) switches its look.
function W.Tab(parent, text, onClick)
    local tab = CreateFrame("Button", nil, parent)
    tab:SetHeight(24)
    local function Piece(file, coordLeft, coordRight, width)
        local t = tab:CreateTexture(nil, "BORDER")
        t:SetTexture(file)
        t:SetTexCoord(coordLeft, coordRight, 0, 1)
        t:SetSize(width, 24)
        return t
    end
    local INACTIVE = "Interface\\OptionsFrame\\UI-OptionsFrame-InActiveTab"
    local ACTIVE = "Interface\\OptionsFrame\\UI-OptionsFrame-ActiveTab"
    local off = { Piece(INACTIVE, 0, 0.15625, 20), Piece(INACTIVE, 0.15625, 0.84375, 88), Piece(INACTIVE, 0.84375, 1, 20) }
    local on = { Piece(ACTIVE, 0, 0.15625, 20), Piece(ACTIVE, 0.15625, 0.84375, 88), Piece(ACTIVE, 0.84375, 1, 20) }
    off[1]:SetPoint("TOPLEFT")
    on[1]:SetPoint("BOTTOMLEFT", 0, -3)
    for _, set in ipairs({ off, on }) do
        set[2]:SetPoint("LEFT", set[1], "RIGHT")
        set[3]:SetPoint("LEFT", set[2], "RIGHT")
    end
    local label = tab:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    tab:SetFontString(label)
    tab:SetNormalFontObject(GameFontNormalSmall)
    tab:SetHighlightFontObject(GameFontHighlightSmall)
    tab:SetDisabledFontObject(GameFontHighlightSmall) -- the selected tab is disabled, in white
    tab:SetText(text)
    local width = math.max(80, (label:GetStringWidth() or 60) + 32)
    tab:SetWidth(width)
    off[2]:SetWidth(width - 40)
    on[2]:SetWidth(width - 40)
    tab:SetHighlightTexture("Interface\\PaperDollInfoFrame\\UI-Character-Tab-Highlight", "ADD")
    local highlight = tab:GetHighlightTexture()
    if highlight then
        highlight:ClearAllPoints()
        highlight:SetPoint("LEFT", tab, "LEFT", 10, -4)
        highlight:SetPoint("RIGHT", tab, "RIGHT", -10, -4)
    end
    tab:SetScript("OnClick", function() ns.Safely("tab", onClick) end)
    local isSelected = false
    function tab:SetSelected(selected)
        isSelected = selected and true or false
        for _, t in ipairs(off) do t:SetShown(not selected) end
        for _, t in ipairs(on) do t:SetShown(selected) end
        label:ClearAllPoints()
        label:SetPoint("CENTER", tab, "CENTER", 0, selected and -2 or -3)
        if selected then tab:Disable() else tab:Enable() end
        if ns.Theme then ns.Theme.RefreshTab(tab) end
    end
    if ns.Theme then
        ns.Theme.Tab(tab, { art = { off[1], off[2], off[3], on[1], on[2], on[3] }, selected = function() return isSelected end })
    end
    tab:SetSelected(false)
    return tab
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
        confirm = W.Window("WowSimsGearSyncConfirmFrame", 320, 116, "DIALOG")
        confirm:ClearAllPoints()
        confirm:SetPoint("CENTER", 0, 120)
        confirm:SetTitle(ns.L["WoWSims Gear Sync"])
        confirm.text = W.Text(confirm, "GameFontHighlight")
        confirm.text:SetPoint("TOPLEFT", 20, -30)
        confirm.text:SetPoint("TOPRIGHT", -20, -30)
        confirm.text:SetJustifyH("CENTER")
        confirm.yes = W.Button(confirm, "", 110, function()
            confirm:Hide()
            if confirm.onYes then confirm.onYes() end
        end)
        confirm.yes:SetPoint("BOTTOMRIGHT", confirm, "BOTTOM", -4, 18)
        confirm.no = W.Button(confirm, CANCEL or "Cancel", 110, function() confirm:Hide() end)
        confirm.no:SetPoint("BOTTOMLEFT", confirm, "BOTTOM", 4, 18)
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

---A window with text selected and ready to copy (Ctrl+C).
local textWindow
function W.ShowText(title, text, hint)
    if not textWindow then
        textWindow = W.Window("WowSimsGearSyncTextFrame", 460, 300, "DIALOG", true)
        textWindow:ClearAllPoints()
        textWindow:SetPoint("CENTER", 0, 40)
        textWindow.area, textWindow.edit = W.TextArea(textWindow, 460 - 36, 300 - 30 - 50)
        textWindow.area:SetPoint("TOPLEFT", 18, -30)
    end
    textWindow:SetTitle(title)
    textWindow:SetStatus(hint or ns.L["Press Ctrl+C to copy."])
    textWindow.edit:SetText(text or "")
    textWindow:Show()
    textWindow.edit:SetFocus()
    textWindow.edit:HighlightText()
    return textWindow
end
