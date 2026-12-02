-- MortarStack by generalwrex. Created 2026-11-30.
-- Read the LICENSE file before using any of this code.
--
-- Theme: how an addon's windows look, switchable at any time (from Scrollkeeper's themes).
--
--   classic   the game's own windows: gold and stone frames, bronze section bars
--   dark      flat charcoal panels with thin gray borders, no gold
--   dusk      "Darker classic": the game's window shapes, darkened, gray borders
--   modern    flat slate panels, square buttons and boxes with thin borders, a blue accent
--   holidays  Modern in holiday colors, only in their months (added by the addon, e.g. signed
--             from its dev team)
--
--   local theme = MortarStack:Get("Theme").New({
--       store = function() return db end,        -- where theme, themeBefore, themeHoliday,
--                                                -- holidaySaid are kept
--       name = "My Addon",                        -- for "it's Winter Veil! My Addon dressed up"
--       quietly = Errors.Quietly, print = Print, L = L,
--   })
--   theme.Dialog(frame, { textures = { plate pieces }, title = fontString })  -- a backdrop window
--   theme.Pane(frame)          a gray box (list, text area, status bar, card)
--   theme.Tab(tab, { art = { textures }, selected = function() return bool end })
--   theme.Window(frame)        a window made from the game's templates (NineSlice, Bg)
--   theme.Background(texture, frame), theme.Stripe, theme.HeaderBg, theme.NavBg,
--   theme.SkinHeader(header), theme.SkinBox(frame, kind), theme.SkinControls(frame)
--   theme.Set(key), theme.Apply(), theme.OnChange(fn), theme.Palette(), theme.Name()
--   theme.AddHoliday(key, name, tip, months, bg, bar, accent, text, order), theme.Login()
--
-- Every themed part is remembered (weakly), so switching themes changes everything at once.
-- Opt-outs: control.msNoSquare = true keeps one button or box as it is; frame.msNoTheme = true
-- keeps a frame and everything inside it (things placed on the game's own windows). Multi-line
-- edit boxes are never squared.

local Theme = MortarStack:Define("Theme", 5)
if not Theme then return end

local function BasePalettes()
    return {
        classic = {
            background = { 0.05, 0.05, 0.06, 0.95 },
            stripe     = { 0.45, 0.32, 0.12, 0.18 },
            header     = { 0.35, 0.22, 0.08, 0.85 },
            nav        = { 0.35, 0.22, 0.08, 0.25 },
            border     = { 1, 0.82, 0, 1 },
            box        = { 0.6, 0.5, 0.3, 1 },
            pane       = { 0.1, 0.1, 0.1, 0.5 }, paneEdge = { 0.4, 0.4, 0.4, 1 },
            frameTint  = nil,
            title      = { 1, 0.82, 0 },
        },
        dark = {
            background = { 0.07, 0.07, 0.08, 0.97 },
            stripe     = { 1, 1, 1, 0.04 },
            header     = { 0.16, 0.16, 0.18, 0.95 },
            nav        = { 0.12, 0.12, 0.14, 0.9 },
            border     = { 0.32, 0.32, 0.36, 1 },
            box        = { 0.3, 0.3, 0.34, 1 },
            pane       = { 0.11, 0.11, 0.13, 0.95 }, paneEdge = { 0.26, 0.26, 0.3, 1 },
            flat       = true,
            title      = { 0.9, 0.9, 0.9 },
        },
        dusk = {
            background = { 0.04, 0.04, 0.05, 0.97 },
            stripe     = { 0.6, 0.6, 0.65, 0.07 },
            header     = { 0.2, 0.2, 0.22, 0.9 },
            nav        = { 0.18, 0.18, 0.2, 0.5 },
            border     = { 0.55, 0.55, 0.6, 1 },
            box        = { 0.4, 0.4, 0.44, 1 },
            pane       = { 0.09, 0.09, 0.1, 0.7 }, paneEdge = { 0.45, 0.45, 0.5, 1 },
            frameTint  = { 0.42, 0.42, 0.46 },
            title      = { 0.85, 0.85, 0.88 },
        },
        modern = {
            background = { 0.08, 0.09, 0.11, 0.97 },
            stripe     = { 1, 1, 1, 0.035 },
            header     = { 0.13, 0.15, 0.19, 0.95 },
            nav        = { 0.11, 0.12, 0.15, 0.9 },
            border     = { 0.24, 0.27, 0.33, 1 },
            box        = { 0.26, 0.29, 0.35, 1 },
            pane       = { 0.11, 0.12, 0.15, 0.95 }, paneEdge = { 0.22, 0.25, 0.31, 1 },
            flat       = true,
            title      = { 0.95, 0.96, 0.98 },
            headerTint = { 0.3, 0.38, 0.52 },
            headerText = { 0.55, 0.75, 1 },
            square     = {
                button = { 0.15, 0.17, 0.21, 1 }, hover = { 0.21, 0.25, 0.32, 1 }, edge = { 0.3, 0.34, 0.41, 1 },
                accent = { 0.3, 0.62, 1, 1 }, text = { 0.93, 0.95, 0.98 }, input = { 0.05, 0.06, 0.08, 1 },
                selected = { 0.14, 0.3, 0.52, 1 },
            },
        },
    }
end

---A Modern-style palette from a few colors: bg (panels), bar (section bars and buttons), accent
---(borders, the picked button), text (titles).
local function Holiday(bg, bar, accent, text, headerText)
    return {
        background = { bg[1], bg[2], bg[3], 0.97 },
        stripe     = { 1, 1, 1, 0.035 },
        header     = { bar[1] * 0.6, bar[2] * 0.6, bar[3] * 0.6, 0.95 },
        nav        = { bar[1] * 0.45, bar[2] * 0.45, bar[3] * 0.45, 0.9 },
        border     = { accent[1] * 0.7, accent[2] * 0.7, accent[3] * 0.7, 1 },
        box        = { accent[1] * 0.6, accent[2] * 0.6, accent[3] * 0.6, 1 },
        pane       = { bg[1] * 1.3, bg[2] * 1.3, bg[3] * 1.3, 0.95 },
        paneEdge   = { accent[1] * 0.5, accent[2] * 0.5, accent[3] * 0.5, 1 },
        flat       = true,
        title      = text,
        headerTint = bar,
        headerText = headerText or text,
        square     = {
            button = { bar[1] * 0.45, bar[2] * 0.45, bar[3] * 0.45, 1 },
            hover = { bar[1] * 0.65, bar[2] * 0.65, bar[3] * 0.65, 1 },
            edge = { accent[1] * 0.55, accent[2] * 0.55, accent[3] * 0.55, 1 },
            accent = { accent[1], accent[2], accent[3], 1 },
            text = { 0.95, 0.95, 0.95 },
            input = { bg[1] * 0.6, bg[2] * 0.6, bg[3] * 0.6, 1 },
            selected = { accent[1] * 0.45, accent[2] * 0.45, accent[3] * 0.45, 1 },
        },
    }
end
Theme.Holiday = Holiday

local MONTH_NAMES = { "January", "February", "March", "April", "May", "June", "July",
    "August", "September", "October", "November", "December" }

local FLAT_BACKDROP = { bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 }

local function Color(texture, color, alpha)
    if texture and texture.SetColorTexture and color then
        texture:SetColorTexture(color[1], color[2], color[3], alpha or color[4] or 1)
    end
end

---Tint (or untint) every texture in a frame: the game's window art.
local function Tint(frame, tint)
    if not (frame and frame.GetRegions) then return end
    for _, region in ipairs({ frame:GetRegions() }) do
        if region.SetVertexColor and region.GetObjectType and region:GetObjectType() == "Texture" then
            if region.SetDesaturated then region:SetDesaturated(tint and true or false) end
            region:SetVertexColor(tint and tint[1] or 1, tint and tint[2] or 1, tint and tint[3] or 1)
        end
    end
end

-- Which buttons are "picked" (the game marks those with LockHighlight), shared by every theme
-- instance, watched from the start so a button squared later still knows.
Theme.picked = Theme.picked or setmetatable({}, { __mode = "k" })
Theme.squaredBy = Theme.squaredBy or setmetatable({}, { __mode = "k" }) -- [control] = theme instance
local picked = Theme.picked
if not Theme.lockHooked then
    local ok, probe = pcall(CreateFrame, "Button")
    local methods = ok and probe and getmetatable(probe) and getmetatable(probe).__index
    if type(methods) == "table" and hooksecurefunc and methods.LockHighlight then
        Theme.lockHooked = true
        hooksecurefunc(methods, "LockHighlight", function(self)
            picked[self] = true
            local owner = Theme.squaredBy[self]
            if owner then owner.Rest(self) end
        end)
        hooksecurefunc(methods, "UnlockHighlight", function(self)
            picked[self] = nil
            local owner = Theme.squaredBy[self]
            if owner then owner.Rest(self) end
        end)
    end
end

function Theme.New(opts)
    opts = opts or {}
    local theme = {}
    local PALETTES = BasePalettes()
    theme.PALETTES = PALETTES
    local L = opts.L or setmetatable({}, { __index = function(_, k) return k end })
    local function Store() return opts.store and opts.store() or nil end
    local function Quietly(label, fn, ...)
        if opts.quietly then return opts.quietly(label, fn, ...) end
        return pcall(fn, ...)
    end
    local function Print(text) if opts.print then opts.print(text) end end
    local listeners = {}

    theme.THEMES = {
        { "classic", L["Classic"], L["The game's own windows: gold and stone frames, bronze section bars."] },
        { "dark", L["Dark"], L["Flat charcoal panels with thin gray borders and muted headers. No gold."] },
        { "dusk", L["Darker classic"], L["The game's window shapes, darkened: gray borders and charcoal section bars."] },
        { "modern", L["Modern"], L["Flat slate panels, square buttons and boxes with thin borders, a blue accent."] },
    }

    -- Holidays ---------------------------------------------------------------------------------

    theme.HOLIDAYS = {}
    local HOLIDAY_BY_KEY = {}

    function theme.AddHoliday(key, name, tip, months, bg, bar, accent, text, order)
        local h = HOLIDAY_BY_KEY[key]
        if not h then
            h = {}
            table.insert(theme.HOLIDAYS, h)
            HOLIDAY_BY_KEY[key] = h
        end
        h[1], h[2], h[3], h[4], h[5] = key, name, tip, months, Holiday(bg, bar, accent, text)
        h.order = order or 50
        table.sort(theme.HOLIDAYS, function(a, b)
            if a.order ~= b.order then return a.order < b.order end
            return a[1] < b[1]
        end)
        PALETTES[key] = h[5]
    end

    function theme.RemoveHoliday(key)
        if not HOLIDAY_BY_KEY[key] then return end
        HOLIDAY_BY_KEY[key] = nil
        PALETTES[key] = nil
        for i, h in ipairs(theme.HOLIDAYS) do
            if h[1] == key then table.remove(theme.HOLIDAYS, i) break end
        end
    end

    ---This month, by the game's calendar (your own clock if that's not there).
    function theme.Month()
        local ok, now = pcall(function() return C_DateAndTime and C_DateAndTime.GetCurrentCalendarTime and C_DateAndTime.GetCurrentCalendarTime() end)
        if ok and type(now) == "table" and now.month then return now.month end
        return tonumber(date("%m"))
    end

    function theme.IsHoliday(key) return HOLIDAY_BY_KEY[key] ~= nil end

    ---Is a theme in season (always, unless it's a holiday)? Also its months in words.
    function theme.InSeason(key)
        local h = HOLIDAY_BY_KEY[key]
        if not h then return true end
        local month, words, inSeason = theme.Month(), {}, false
        for _, m in ipairs(h[4]) do
            if m == month then inSeason = true end
            words[#words + 1] = L[MONTH_NAMES[m]]
        end
        return inSeason, table.concat(words, L[" and "])
    end

    function theme.HolidayNow()
        for _, h in ipairs(theme.HOLIDAYS) do
            if theme.InSeason(h[1]) then return h[1] end
        end
    end

    function theme.HolidayName(key)
        local h = HOLIDAY_BY_KEY[key]
        return h and L[h[2]] or key
    end

    ---The theme in use: the saved one, a holiday in season with "automatically" on, or your
    ---everyday theme when a holiday is over.
    function theme.Name()
        local db = Store()
        local name = db and db.theme
        if not PALETTES[name] then
            local before = db and db.themeBefore
            return (PALETTES[before] and not HOLIDAY_BY_KEY[before]) and before or "classic"
        end
        if not HOLIDAY_BY_KEY[name] then
            if db then db.themeBefore = name end
            if db and db.themeHoliday then
                local holiday = theme.HolidayNow()
                if holiday then return holiday end
            end
            return name
        end
        if theme.InSeason(name) then return name end
        local before = db and db.themeBefore
        return (PALETTES[before] and not HOLIDAY_BY_KEY[before]) and before or "classic"
    end

    function theme.Palette() return PALETTES[theme.Name()] or PALETTES.classic end

    ---At login: a holiday theme whose holiday is over goes back to your everyday theme (said
    ---once), and with "automatically" on, a holiday starting is said once a year.
    function theme.Login()
        local db = Store()
        if not db then return end
        local name = db.theme
        if HOLIDAY_BY_KEY[name] and not theme.InSeason(name) then
            local before = (PALETTES[db.themeBefore] and not HOLIDAY_BY_KEY[db.themeBefore]) and db.themeBefore or "classic"
            db.theme = before
            local everyday
            for _, t in ipairs(theme.THEMES) do if t[1] == before then everyday = t[2] end end
            Print(L["%s is over, so the windows are back to %s."]:format(theme.HolidayName(name), everyday or before))
            theme.Apply()
        elseif db.themeHoliday and not HOLIDAY_BY_KEY[name] then
            local holiday = theme.HolidayNow()
            local year = date("%Y")
            db.holidaySaid = db.holidaySaid or {}
            if holiday and db.holidaySaid[holiday] ~= year then
                db.holidaySaid[holiday] = year
                Print(L["it's %s! %s dressed up for it."]:format(theme.HolidayName(holiday), opts.name or "This addon"))
            end
        end
    end

    -- Remembered parts ------------------------------------------------------------------------------

    local backgrounds = setmetatable({}, { __mode = "k" })
    local stripes = setmetatable({}, { __mode = "k" })
    local headerBgs = setmetatable({}, { __mode = "k" })
    local navs = setmetatable({}, { __mode = "k" })
    local headers = setmetatable({}, { __mode = "k" })
    local windows = setmetatable({}, { __mode = "k" })
    local boxes = setmetatable({}, { __mode = "k" })
    local dialogs = setmetatable({}, { __mode = "k" })
    local panes = setmetatable({}, { __mode = "k" })
    local tabs = setmetatable({}, { __mode = "k" })
    local squared = setmetatable({}, { __mode = "k" })

    -- Square buttons and boxes (Modern) ------------------------------------------------------------

    local function Squarable(control)
        if rawget(control, "msNoSquare") or not control.GetObjectType then return false end
        local kind = control:GetObjectType()
        if kind == "EditBox" then
            -- A multi-line box is one text line tall: squared, it shows as a thin line.
            if control.IsMultiLine and control:IsMultiLine() then return false end
            return rawget(control, "msSquare") ~= nil or control:GetNumRegions() > 0
        end
        if kind ~= "Button" then return false end
        if rawget(control, "LeftActive") or rawget(control, "LeftDisabled") or rawget(control, "Icon") or rawget(control, "icon") then return false end
        if tabs[control] then return false end
        local text = control.GetFontString and control:GetFontString()
        return text ~= nil and (control.GetNormalTexture and control:GetNormalTexture() ~= nil
            or rawget(control, "Left") ~= nil or rawget(control, "Middle") ~= nil)
    end

    ---A squared button's resting look: the accent when it's the picked one, plain otherwise.
    function theme.Rest(control)
        local sq = theme.Palette().square
        local parts = rawget(control, "msSquare")
        if not (sq and parts and squared[control]) then return end
        local isPicked = picked[control]
        Color(parts.bg, isPicked and sq.selected or sq.button)
        local edge = isPicked and sq.accent or sq.edge
        parts.edge:SetBackdropBorderColor(edge[1], edge[2], edge[3], 1)
    end

    local function SquareParts(control)
        local parts = rawget(control, "msSquare")
        if parts then return parts end
        local art = {}
        for _, region in ipairs({ control:GetRegions() }) do
            if region.GetObjectType and region:GetObjectType() == "Texture" then art[#art + 1] = region end
        end
        local bg = control:CreateTexture(nil, "BACKGROUND", nil, -7)
        bg:SetAllPoints()
        local edge = CreateFrame("Frame", nil, control, "BackdropTemplate")
        edge:SetAllPoints()
        if edge.SetBackdrop then edge:SetBackdrop({ edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 }) end
        edge:EnableMouse(false)
        parts = { bg = bg, edge = edge, art = art }
        control.msSquare = parts
        if control.HookScript and control:GetObjectType() == "Button" then
            control:HookScript("OnEnter", function(self)
                local sq = theme.Palette().square
                if sq and squared[self] and (not self.IsEnabled or self:IsEnabled()) then
                    Color(parts.bg, sq.hover)
                    parts.edge:SetBackdropBorderColor(sq.accent[1], sq.accent[2], sq.accent[3], 1)
                end
            end)
            control:HookScript("OnLeave", function(self) theme.Rest(self) end)
            control:HookScript("OnMouseDown", function(self)
                local sq = theme.Palette().square
                if sq and squared[self] then Color(parts.bg, sq.input) end
            end)
            control:HookScript("OnMouseUp", function(self)
                local sq = theme.Palette().square
                if sq and squared[self] then
                    if self:IsMouseOver() then Color(parts.bg, sq.hover) else theme.Rest(self) end
                end
            end)
        end
        return parts
    end

    local function SkinControl(control, sq)
        if not (sq or squared[control]) then return end
        if not Squarable(control) then return end
        if InCombatLockdown and InCombatLockdown() and control.IsProtected and control:IsProtected() then return end
        local parts = SquareParts(control)
        local isButton = control:GetObjectType() == "Button"
        -- The game's art is kept but hidden, so it can keep swapping pressed and disabled art.
        for _, piece in ipairs(parts.art) do piece:SetAlpha(sq and 0 or 1) end
        if isButton then
            for _, getter in ipairs({ "GetNormalTexture", "GetPushedTexture", "GetHighlightTexture", "GetDisabledTexture" }) do
                local texture = control[getter] and control[getter](control)
                if texture and texture.SetAlpha then texture:SetAlpha(sq and 0 or 1) end
            end
        end
        parts.bg:SetShown(sq and true or false)
        parts.edge:SetShown(sq and true or false)
        squared[control] = sq and true or nil
        Theme.squaredBy[control] = sq and theme or nil
        if sq then
            if isButton and control.IsMouseOver and control:IsMouseOver() and (not control.IsEnabled or control:IsEnabled()) then
                Color(parts.bg, sq.hover)
                parts.edge:SetBackdropBorderColor(sq.accent[1], sq.accent[2], sq.accent[3], 1)
            else
                Color(parts.bg, isButton and sq.button or sq.input)
                parts.edge:SetBackdropBorderColor(sq.edge[1], sq.edge[2], sq.edge[3], 1)
                if isButton then theme.Rest(control) end
            end
        end
        if isButton and control.SetNormalFontObject then
            if sq then
                if not rawget(control, "msFont") then control.msFont = control.GetNormalFontObject and control:GetNormalFontObject() or GameFontNormal end
                control:SetNormalFontObject(GameFontHighlight)
                if control.SetHighlightFontObject then control:SetHighlightFontObject(GameFontHighlight) end
            elseif rawget(control, "msFont") then
                control:SetNormalFontObject(control.msFont)
                if control.SetHighlightFontObject then control:SetHighlightFontObject(GameFontHighlight) end
            end
        end
    end

    local function SkinControls(frame, sq, depth)
        depth = depth or 0
        if depth > 8 or not (frame and frame.GetChildren) then return end
        for _, child in ipairs({ frame:GetChildren() }) do
            -- One child at a time: a secret value on one (Forever) must not stop the rest.
            if type(child) == "table" and not rawget(child, "msNoTheme") then
                pcall(SkinControl, child, sq)   -- not logged: the sweep runs every second
                SkinControls(child, sq, depth + 1)
            end
        end
    end

    function theme.SkinControls(frame) Quietly("theme controls", SkinControls, frame, theme.Palette().square) end

    -- Windows build parts when first needed, so while a square theme is on, open windows are looked
    -- over every second for new buttons (and on the next frame when an addon asks: SkinSoon).
    local ticker
    local function Sweep()
        local sq = theme.Palette().square
        if not sq then
            if ticker then ticker:Cancel(); ticker = nil end
            return
        end
        for _, list in ipairs({ windows, boxes, dialogs }) do
            for frame in pairs(list) do
                if frame.IsShown and frame:IsShown() then SkinControls(frame, sq) end
            end
        end
    end
    local soonFrame
    function theme.SkinSoon()
        if not theme.Palette().square then return end
        if not soonFrame then
            soonFrame = CreateFrame("Frame")
            soonFrame:Hide()
            soonFrame:SetScript("OnUpdate", function(self)
                self:Hide()
                Quietly("theme controls", Sweep)
            end)
        end
        soonFrame:Show()
    end
    local function StartSweeping()
        if ticker or not theme.Palette().square or not (C_Timer and C_Timer.NewTicker) then return end
        ticker = C_Timer.NewTicker(1, function() Quietly("theme controls", Sweep) end)
    end

    local function HookShow(frame)
        if frame.HookScript and not rawget(frame, "msControlsHooked") then
            frame.msControlsHooked = true
            frame:HookScript("OnShow", function(self) Quietly("theme controls", SkinControls, self, theme.Palette().square) end)
        end
    end

    -- A thin border in place of the game's frame (flat themes).
    local function FlatBorder(frame)
        if rawget(frame, "msFlatBorder") then return frame.msFlatBorder end
        local border = CreateFrame("Frame", nil, frame, "BackdropTemplate")
        border:SetAllPoints()
        border:SetFrameLevel((frame:GetFrameLevel() or 1) + 1)
        if border.SetBackdrop then border:SetBackdrop({ edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 }) end
        border:EnableMouse(false)
        frame.msFlatBorder = border
        return border
    end

    -- Windows made from the game's templates ----------------------------------------------------------

    local function SkinWindow(frame)
        local p = theme.Palette()
        local art = { rawget(frame, "NineSlice"), rawget(frame, "TopTileStreaks"), rawget(frame, "Bg") }
        for _, piece in ipairs(art) do
            if type(piece) == "table" then
                if piece.SetShown then piece:SetShown(not p.flat) end
                if piece.GetRegions then Tint(piece, p.frameTint) end
                if piece.SetVertexColor and piece.GetObjectType and piece:GetObjectType() == "Texture" then
                    if piece.SetDesaturated then piece:SetDesaturated(p.frameTint and true or false) end
                    local t = p.frameTint
                    piece:SetVertexColor(t and t[1] or 1, t and t[2] or 1, t and t[3] or 1)
                end
            end
        end
        local border = FlatBorder(frame)
        border:SetShown(p.flat and true or false)
        if border.SetBackdropBorderColor then border:SetBackdropBorderColor(p.border[1], p.border[2], p.border[3], 1) end
        local container = rawget(frame, "TitleContainer")
        local title = (type(container) == "table" and rawget(container, "TitleText")) or rawget(frame, "TitleText")
        if type(title) == "table" and title.SetTextColor then title:SetTextColor(p.title[1], p.title[2], p.title[3]) end
        SkinControls(frame, p.square)
        HookShow(frame)
    end

    function theme.Window(frame)
        windows[frame] = true
        Quietly("theme window", SkinWindow, frame)
    end

    -- Windows made with a backdrop (the dialog box look) ------------------------------------------------

    local function SkinDialog(frame)
        local info = dialogs[frame]
        local p = theme.Palette()
        if p.flat then
            frame:SetBackdrop(FLAT_BACKDROP)
            frame:SetBackdropColor(p.background[1], p.background[2], p.background[3], 1)
            frame:SetBackdropBorderColor(p.border[1], p.border[2], p.border[3], 1)
        else
            frame:SetBackdrop(info.backdrop)
            frame:SetBackdropColor(0, 0, 0, 1)
            local t = p.frameTint or { 1, 1, 1 }
            frame:SetBackdropBorderColor(t[1], t[2], t[3], 1)
        end
        for _, texture in ipairs(info.textures or {}) do
            texture:SetShown(not p.flat)
            if texture.SetDesaturated then texture:SetDesaturated(p.frameTint and true or false) end
            local t = p.frameTint
            texture:SetVertexColor(t and t[1] or 1, t and t[2] or 1, t and t[3] or 1)
        end
        local title = info.title
        if title then
            title:SetTextColor(p.title[1], p.title[2], p.title[3])
            if info.flatTitle and info.plateTitle then
                title:ClearAllPoints()
                if p.flat then info.flatTitle(title) else info.plateTitle(title) end
            end
        end
        SkinControls(frame, p.square)
        HookShow(frame)
    end

    ---A window drawn with a backdrop: info = { backdrop (its classic one), textures (title plate
    ---pieces, hidden on flat themes), title (font string), plateTitle(title) and flatTitle(title)
    ---(where the title goes in each) }.
    function theme.Dialog(frame, info)
        info = info or {}
        info.backdrop = info.backdrop or (frame.GetBackdrop and frame:GetBackdrop())
        dialogs[frame] = info
        Quietly("theme dialog", SkinDialog, frame)
    end

    local function SkinPane(frame)
        local info = panes[frame]
        local p = theme.Palette()
        if p.flat then
            frame:SetBackdrop(FLAT_BACKDROP)
        else
            frame:SetBackdrop(info.backdrop)
        end
        local fill = info.solid and { p.pane[1], p.pane[2], p.pane[3], 1 } or p.pane
        frame:SetBackdropColor(fill[1], fill[2], fill[3], fill[4] or 1)
        frame:SetBackdropBorderColor(p.paneEdge[1], p.paneEdge[2], p.paneEdge[3], p.paneEdge[4] or 1)
    end

    ---A gray box (list, text area, status bar, card). info = { backdrop, solid }.
    function theme.Pane(frame, info)
        info = info or {}
        info.backdrop = info.backdrop or (frame.GetBackdrop and frame:GetBackdrop())
        panes[frame] = info
        Quietly("theme pane", SkinPane, frame)
    end

    local function SkinTab(tab)
        local info = tabs[tab]
        local p = theme.Palette()
        local selected = info.selected and info.selected() or false
        for _, texture in ipairs(info.art or {}) do
            texture:SetAlpha(p.flat and 0 or 1)
            if texture.SetDesaturated then texture:SetDesaturated(p.frameTint and true or false) end
            local t = p.frameTint
            texture:SetVertexColor(t and t[1] or 1, t and t[2] or 1, t and t[3] or 1)
        end
        if not rawget(tab, "msTabFlat") then
            -- A flat tab is a box with a top and two sides, no bottom: it stands on the panel's top
            -- border (info.panel's top, else the tab's own bottom + flatBottom). The picked one is
            -- filled like the panel and covers the border under it, so it joins the panel like the
            -- game's folder tabs; the others are darker with the border showing under them.
            -- Folder tabs overlap their neighbors (the art's slanted edges), so the flat look is
            -- drawn flatInset pixels in from each side.
            local inset = info.flatInset or 7
            local flat = {}
            flat.bg = tab:CreateTexture(nil, "BACKGROUND", nil, -6)
            flat.bg:SetPoint("TOPLEFT", tab, "TOPLEFT", inset, -2)
            flat.bg:SetPoint("TOPRIGHT", tab, "TOPRIGHT", -inset, -2)
            if info.panel then
                flat.bg:SetPoint("BOTTOM", info.panel, "TOP", 0, 0)
            else
                flat.bg:SetPoint("BOTTOM", tab, "BOTTOM", 0, info.flatBottom or 0)
            end
            local function Line()
                local line = tab:CreateTexture(nil, "BORDER", nil, 7)
                line:SetColorTexture(1, 1, 1, 1)
                return line
            end
            flat.top = Line()
            flat.top:SetPoint("TOPLEFT", flat.bg, "TOPLEFT")
            flat.top:SetPoint("TOPRIGHT", flat.bg, "TOPRIGHT")
            flat.top:SetHeight(1)
            flat.left, flat.right = Line(), Line()
            flat.left:SetPoint("TOPLEFT", flat.bg, "TOPLEFT")
            flat.left:SetWidth(1)
            flat.right:SetPoint("TOPRIGHT", flat.bg, "TOPRIGHT")
            flat.right:SetWidth(1)
            -- The picked tab's piece over the panel's 1px border (its own frame, above the panel).
            flat.cover = CreateFrame("Frame", nil, tab)
            flat.cover:EnableMouse(false)
            flat.cover:SetPoint("TOPLEFT", flat.bg, "BOTTOMLEFT", 1, 0)
            flat.cover:SetPoint("BOTTOMRIGHT", flat.bg, "BOTTOMRIGHT", -1, -1)
            local panel = info.panel
            if panel and panel.GetFrameLevel and tab.GetFrameLevel then
                flat.cover:SetFrameLevel(math.max(tab:GetFrameLevel(), panel:GetFrameLevel()) + 2)
            end
            flat.coverFill = flat.cover:CreateTexture(nil, "OVERLAY")
            flat.coverFill:SetAllPoints()
            if tab.HookScript then
                tab:HookScript("OnEnter", function(self) flat.hover = true; theme.RefreshTab(self) end)
                tab:HookScript("OnLeave", function(self) flat.hover = false; theme.RefreshTab(self) end)
            end
            tab.msTabFlat = flat
        end
        local flat = tab.msTabFlat
        local on = p.flat and true or false
        for _, part in ipairs({ flat.bg, flat.top, flat.left, flat.right }) do part:SetShown(on) end
        flat.cover:SetShown(on and selected)
        -- The game's tab glow belongs to the folder art; flat tabs light up themselves.
        local glow = tab.GetHighlightTexture and tab:GetHighlightTexture()
        if glow then glow:SetAlpha(on and 0 or 1) end
        -- Classic / Darker classic: the picked folder tab keeps its gold edge, but inside it is
        -- filled like the panel under it (the art's own brown fill doesn't match), down over the
        -- panel's top border so the two read as one. Only with info.panel; classicFill = false
        -- turns it off, or { left, right, top, cover } moves it (pixels in from the tab's sides and
        -- top, and how far it reaches below the panel's top).
        local fillInfo = info.classicFill
        local wantFill = not on and selected and info.panel ~= nil and fillInfo ~= false
        if wantFill and not flat.classic then
            local f = type(fillInfo) == "table" and fillInfo or {}
            local fill = tab:CreateTexture(nil, "ARTWORK", nil, -8)
            fill:SetPoint("TOPLEFT", tab, "TOPLEFT", f.left or 8, -(f.top or 7))
            fill:SetPoint("TOPRIGHT", tab, "TOPRIGHT", -(f.right or 8), -(f.top or 7))
            fill:SetPoint("BOTTOM", info.panel, "TOP", 0, -(f.cover or 4))
            flat.classic = fill
        end
        if flat.classic then
            flat.classic:SetShown(wantFill)
            if wantFill then
                -- What the panel looks like: its fill over the window's background over black.
                local bg, pane = p.background, p.pane
                local r, g, b = bg[1] * bg[4], bg[2] * bg[4], bg[3] * bg[4]
                local a = pane[4] or 1
                r, g, b = pane[1] * a + r * (1 - a), pane[2] * a + g * (1 - a), pane[3] * a + b * (1 - a)
                flat.classic:SetColorTexture(r, g, b, 1)
            end
        end
        if not on then return end
        local pane, edge = p.pane, p.paneEdge
        local shade = selected and 1 or (flat.hover and 0.85 or 0.7)
        flat.bg:SetColorTexture(pane[1] * shade, pane[2] * shade, pane[3] * shade, 1)
        flat.coverFill:SetColorTexture(pane[1], pane[2], pane[3], 1)
        local top = (selected or flat.hover) and p.square and p.square.accent or edge
        flat.top:SetColorTexture(top[1], top[2], top[3], 1)
        for _, side in ipairs({ flat.left, flat.right }) do
            side:SetColorTexture(edge[1], edge[2], edge[3], 1)
            side:ClearAllPoints()
        end
        -- The picked tab's sides run down through the border row to meet it.
        local drop = selected and -1 or 0
        flat.left:SetPoint("TOPLEFT", flat.bg, "TOPLEFT")
        flat.left:SetPoint("BOTTOMLEFT", flat.bg, "BOTTOMLEFT", 0, drop)
        flat.right:SetPoint("TOPRIGHT", flat.bg, "TOPRIGHT")
        flat.right:SetPoint("BOTTOMRIGHT", flat.bg, "BOTTOMRIGHT", 0, drop)
    end

    ---A tab: info = { art = { its textures }, selected = function() return isSelected end,
    ---panel = the frame (or line texture) the tabs stand on, flatInset = 7, flatBottom = 0 }.
    ---panel: in flat themes the tab stands exactly on its top edge and the picked one joins it
    ---(without it, on the tab's bottom + flatBottom). flatInset: how far in from each side the
    ---flat look is drawn, for folder tabs that overlap their neighbors. In Classic and Darker
    ---classic, with panel the picked tab is filled like the panel inside its gold edge
    ---(classicFill = false: off; { left = 8, right = 8, top = 7, cover = 4 } to fit other art).
    ---Call theme.RefreshTab(tab) after it's selected or not.
    function theme.Tab(tab, info)
        tabs[tab] = info or {}
        Quietly("theme tab", SkinTab, tab)
    end
    function theme.RefreshTab(tab)
        if tabs[tab] then Quietly("theme tab", SkinTab, tab) end
    end

    -- Single parts ------------------------------------------------------------------------------------------

    function theme.Background(texture, frame)
        backgrounds[texture] = true
        Color(texture, theme.Palette().background)
        frame = frame or (texture.GetParent and texture:GetParent())
        if frame then theme.Window(frame) end
    end

    function theme.Stripe(texture, on)
        if on == nil then on = true end
        stripes[texture] = on and true or false
        local p = theme.Palette()
        Color(texture, p.stripe, on and p.stripe[4] or 0)
    end

    function theme.HeaderBg(texture)
        headerBgs[texture] = true
        Color(texture, theme.Palette().header)
    end

    function theme.NavBg(texture)
        navs[texture] = true
        Color(texture, theme.Palette().nav)
    end

    ---A section bar made from the game's template: its own bronze art, tinted for darker themes.
    function theme.SkinHeader(header)
        headers[header] = true
        local p = theme.Palette()
        local tint = p.headerTint or (p.flat and { 0.35, 0.35, 0.38 }) or p.frameTint
        Quietly("theme header", Tint, header, tint)
        local title = rawget(header, "Title")
        local color = p.headerText or p.title
        if type(title) == "table" and title.SetTextColor then title:SetTextColor(color[1], color[2], color[3]) end
    end

    ---A pop-up or dropdown with a backdrop: kind "accent" (pop-ups, pick rows: gold in Classic),
    ---"box" (dropdowns) or "dialog" (the game's dialog border, untouched in Classic).
    function theme.SkinBox(frame, kind)
        boxes[frame] = kind or "accent"
        local p = theme.Palette()
        local c = kind == "box" and p.box or (kind == "dialog" and p.frameTint == nil and not p.flat and { 1, 1, 1 }) or p.border
        if frame.SetBackdropBorderColor then frame:SetBackdropBorderColor(c[1], c[2], c[3], 1) end
        Quietly("theme controls", SkinControls, frame, p.square)
    end

    -- Switching -------------------------------------------------------------------------------------------------

    ---fn(palette, name) runs after every theme change (for parts the addon draws itself).
    function theme.OnChange(fn) table.insert(listeners, fn) end

    function theme.Apply()
        local p = theme.Palette()
        for texture in pairs(backgrounds) do Color(texture, p.background) end
        for texture, on in pairs(stripes) do Color(texture, p.stripe, on and p.stripe[4] or 0) end
        for texture in pairs(headerBgs) do Color(texture, p.header) end
        for texture in pairs(navs) do Color(texture, p.nav) end
        for header in pairs(headers) do theme.SkinHeader(header) end
        for frame, kind in pairs(boxes) do theme.SkinBox(frame, kind) end
        for frame in pairs(windows) do Quietly("theme window", SkinWindow, frame) end
        for frame in pairs(dialogs) do Quietly("theme dialog", SkinDialog, frame) end
        for frame in pairs(panes) do Quietly("theme pane", SkinPane, frame) end
        for tab in pairs(tabs) do Quietly("theme tab", SkinTab, tab) end
        -- Buttons and boxes in every window, shown or hidden (pages on other tabs too), as their own
        -- step: one part of a window failing above must not leave its controls in the old theme.
        for _, list in ipairs({ windows, dialogs, boxes }) do
            for frame in pairs(list) do Quietly("theme controls", SkinControls, frame, p.square) end
        end
        -- Leaving a square theme: every control squared so far goes back, wherever it lives.
        if not p.square then
            for control in pairs(squared) do pcall(SkinControl, control, nil) end
        end
        StartSweeping()
        for _, fn in ipairs(listeners) do Quietly("theme change", fn, p, theme.Name()) end
    end

    ---Pick a theme ("classic", "dark", "dusk", "modern" or a holiday) and apply it.
    function theme.Set(key)
        local db = Store()
        if not db or not PALETTES[key] then return false end
        db.theme = key
        theme.Apply()
        return true
    end

    if C_Timer and C_Timer.After then C_Timer.After(0, StartSweeping) end
    return theme
end
