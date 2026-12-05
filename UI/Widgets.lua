-- Small UI building blocks on plain frames (no libraries needed).

local _, ns = ...

local W = {}
ns.W = W

-- Classic look: the game's own window frames (title bar and close X, the round portrait on the main
-- window), bronze section bars, gray panes, folder tabs. MortarStack's Theme switches all of it to
-- Dark, Darker classic or Modern (flat panels, square buttons) at any time: Settings > Theme.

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

---A gray box with a thin border.
function W.Box(parent)
    local box = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    box:SetBackdrop(W.BACKDROP)
    box:SetBackdropColor(0.1, 0.1, 0.1, 0.5)
    box:SetBackdropBorderColor(0.4, 0.4, 0.4)
    if ns.Theme then ns.Theme.Pane(box, { backdrop = W.BACKDROP }) end
    return box
end

---A window in the game's own style (the same frames as the character window and Scrollkeeper):
---a title bar with a close X, and with portrait the round icon in the corner. Escape closes it.
---With withBar, a status line runs along the bottom (window:SetStatus(text)). The theme
---(Settings > Theme) restyles it. Falls back to a plain dialog box if the client lacks the frames.
function W.Window(name, width, height, strata, withBar, portrait)
    local template = portrait and "PortraitFrameTemplate" or "BasicFrameTemplateWithInset"
    local ok, window = pcall(CreateFrame, "Frame", name, UIParent, template)
    local native = ok and window ~= nil
    if not native then
        window = CreateFrame("Frame", name, UIParent, "BackdropTemplate")
        window:SetBackdrop(W.DIALOG_BACKDROP)
        window:SetBackdropColor(0, 0, 0, 1)
    end
    window:SetSize(width, height)
    window:SetPoint("CENTER")
    window:SetFrameStrata(strata or "HIGH")
    -- On top of other windows in the same strata when shown or clicked (otherwise their parts
    -- interleave and one shows through the other).
    window:SetToplevel(true)
    window:HookScript("OnShow", function(self) self:Raise() end)
    window:EnableMouse(true)
    window:SetMovable(true)
    window:SetClampedToScreen(true)
    window:Hide()
    table.insert(UISpecialFrames, name) -- Escape closes it

    -- The title: the frame's own title text, or our own on the fallback.
    local container = rawget(window, "TitleContainer")
    local titleText = (type(container) == "table" and rawget(container, "TitleText")) or rawget(window, "TitleText")
    if not titleText then
        titleText = window:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        titleText:SetPoint("TOP", 0, -8)
    end
    function window:SetTitle(text) titleText:SetText(text or "") end

    if portrait then
        -- The round icon: the frame's portrait texture, however this client names it.
        local holder = rawget(window, "PortraitContainer")
        local texture = (type(holder) == "table" and rawget(holder, "portrait")) or rawget(window, "portrait")
        if texture and texture.SetTexture then
            texture:SetTexture(portrait)
        elseif window.SetPortraitToAsset then
            pcall(window.SetPortraitToAsset, window, portrait)
        end
    end

    -- Drag by the title bar.
    local grip = CreateFrame("Frame", nil, window)
    grip:SetPoint("TOPLEFT", portrait and 58 or 8, -2)
    grip:SetPoint("TOPRIGHT", -28, -2)
    grip:SetHeight(20)
    grip:EnableMouse(true)
    grip:SetScript("OnMouseDown", function() window:StartMoving() end)
    grip:SetScript("OnMouseUp", function() window:StopMovingOrSizing() end)

    if withBar then
        local status = window:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        status:SetPoint("BOTTOMLEFT", 16, 10)
        status:SetPoint("BOTTOMRIGHT", -16, 10)
        status:SetJustifyH("LEFT")
        status:SetWordWrap(false)
        function window:SetStatus(text) status:SetText(text or "") end
    end
    if ns.Theme then
        if native then
            -- Our own background under the frame's art: the flat themes hide that art, and the
            -- window would be see-through without this (the theme colors it).
            -- A solid base first: nothing from the world (nameplates, chat) shows through the window.
            local base = window:CreateTexture(nil, "BACKGROUND", nil, -8)
            base:SetPoint("TOPLEFT", 2, -2)
            base:SetPoint("BOTTOMRIGHT", -2, 2)
            base:SetColorTexture(0, 0, 0, 1)
            local bg = window:CreateTexture(nil, "BACKGROUND", nil, -7)
            bg:SetPoint("TOPLEFT", 2, -2)
            bg:SetPoint("BOTTOMRIGHT", -2, 2)
            ns.Theme.Background(bg, window)
        else
            ns.Theme.Dialog(window, { backdrop = W.DIALOG_BACKDROP, title = titleText })
        end
    end
    return window
end

---A section bar like the character sheet's (bronze in Classic, the theme's color otherwise).
function W.Header(parent, text, width)
    local ok, header = pcall(CreateFrame, "Frame", nil, parent, "CharacterStatFrameCategoryTemplate")
    if ok and header and rawget(header, "Title") then
        header:SetSize(width or 200, 20)
        header.Title:SetText(text)
        if ns.Theme then ns.Theme.SkinHeader(header) end
        function header:SetText(value) header.Title:SetText(value) end
        return header
    end
    -- Fallback: a plain bar.
    header = CreateFrame("Frame", nil, parent)
    header:SetSize(width or 200, 20)
    local bg = header:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    if ns.Theme then ns.Theme.HeaderBg(bg) else bg:SetColorTexture(0.35, 0.22, 0.08, 0.85) end
    local label = header:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    label:SetPoint("LEFT", 8, 0)
    label:SetText(text)
    function header:SetText(value) label:SetText(value) end
    return header
end

---A folder tab (the options window's). tab:SetSelected(on) switches its look.
---panel: the frame (or line) the tab stands on, so flat themes can join the tab to it.
function W.Tab(parent, text, onClick, panel)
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
        ns.Theme.Tab(tab, { art = { off[1], off[2], off[3], on[1], on[2], on[3] }, selected = function() return isSelected end,
            panel = panel })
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
    check.label = label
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
                row.text:SetWordWrap(false)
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

---A dropdown: a button showing the picked option, a list under it to pick another.
---@param options table[] { { value, text }, ... }
---@param get fun(): any the picked value
---@param set fun(value: any)
function W.Dropdown(parent, width, options, get, set)
    local button = W.Button(parent, "", width)
    -- On its own little frame: the themes skin a button by hiding its textures, and this one stays.
    local holder = CreateFrame("Frame", nil, button)
    holder:SetAllPoints()
    holder:SetFrameLevel(button:GetFrameLevel() + 2)
    local arrow = holder:CreateTexture(nil, "OVERLAY")
    arrow:SetSize(14, 14)
    arrow:SetPoint("RIGHT", -6, 0)
    arrow:SetTexture("Interface\\ChatFrame\\ChatFrameExpandArrow")
    arrow:SetRotation(-math.pi / 2)
    local menu = W.Box(button)
    menu:SetFrameStrata("FULLSCREEN_DIALOG")
    -- Solid under the box's tinted backdrop, so what's behind the open menu doesn't show through.
    local solid = menu:CreateTexture(nil, "BACKGROUND", nil, -8)
    solid:SetPoint("TOPLEFT", 3, -3)
    solid:SetPoint("BOTTOMRIGHT", -3, 3)
    solid:SetColorTexture(0.06, 0.06, 0.07, 1)
    menu:SetPoint("TOPLEFT", button, "BOTTOMLEFT", 0, -2)
    menu:SetSize(width, #options * 20 + 10)
    menu:EnableMouse(true)
    menu:Hide()
    local function TextOf(value)
        for _, option in ipairs(options) do
            if option.value == value then return option.text end
        end
        return ""
    end
    function button:Update()
        button:SetText(TextOf(get()))
    end
    local rows = {}
    ---Swap the choices (for lists that change, like your gear sets).
    function button:SetOptions(newOptions)
        options = newOptions or {}
        for i, option in ipairs(options) do
            local row = rows[i]
            if not row then
                row = CreateFrame("Button", nil, menu)
                row:SetSize(width - 10, 20)
                row:SetPoint("TOPLEFT", 5, -5 - (i - 1) * 20)
                row.text = W.Text(row, "GameFontHighlightSmall")
                row.text:SetPoint("LEFT", 6, 0)
                row.text:SetPoint("RIGHT", -4, 0)
                row.text:SetJustifyH("LEFT")
                row.text:SetWordWrap(false)
                row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
                row:SetScript("OnClick", function(self)
                    menu:Hide()
                    ns.Safely("dropdown", set, self.value)
                    button:Update()
                end)
                row:SetScript("OnEnter", function(self)
                    if not self.tip then return end
                    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                    GameTooltip:SetText(self.label or "")
                    GameTooltip:AddLine(self.tip, 1, 1, 1, true)
                    GameTooltip:Show()
                end)
                row:SetScript("OnLeave", function() GameTooltip:Hide() end)
                rows[i] = row
            end
            row.text:SetText(option.text)
            row.value, row.label, row.tip = option.value, option.text, option.tip
            row:Show()
        end
        for i = #options + 1, #rows do rows[i]:Hide() end
        menu:SetSize(width, math.max(1, #options) * 20 + 10)
        button:Update()
    end
    button:SetOptions(options)
    button:SetScript("OnClick", function() menu:SetShown(not menu:IsShown()) end)
    button:SetScript("OnHide", function() menu:Hide() end)
    button.menu = menu
    return button
end
