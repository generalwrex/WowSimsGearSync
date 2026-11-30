-- The minimap button: left-click opens the window, right-click opens Settings, drag to move it
-- around the minimap. Turned off in Settings. Where it sits is kept in WowSimsGearSyncDB.minimap.

local _, ns = ...
local L = ns.L

local button
---From the minimap's center to the button's: just outside the minimap's edge, whatever its size
---(the Forever minimap is the big modern one, not the old 140 px one).
local function Radius()
    local width = Minimap:GetWidth() or 140
    if width <= 0 then width = 140 end
    return width / 2 + 5
end

local function Place()
    local angle = math.rad(ns.db.minimap.angle or 200)
    local radius = Radius()
    button:ClearAllPoints()
    button:SetPoint("CENTER", Minimap, "CENTER", math.cos(angle) * radius, math.sin(angle) * radius)
end

local function Create()
    button = CreateFrame("Button", "WowSimsGearSyncMinimapButton", Minimap)
    button:SetSize(31, 31)
    button:SetFrameStrata("MEDIUM")
    button:SetFrameLevel(8)
    button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    button:RegisterForDrag("LeftButton")
    button:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
    local background = button:CreateTexture(nil, "BACKGROUND")
    background:SetSize(20, 20)
    background:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
    background:SetPoint("TOPLEFT", 7, -5)
    local icon = button:CreateTexture(nil, "ARTWORK")
    icon:SetSize(17, 17)
    icon:SetTexture("Interface\\Icons\\INV_Chest_Plate16")
    icon:SetPoint("TOPLEFT", 7, -6)
    local border = button:CreateTexture(nil, "OVERLAY")
    border:SetSize(53, 53)
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    border:SetPoint("TOPLEFT")

    button:SetScript("OnClick", function(_, mouse)
        if mouse == "RightButton" then ns.Toggle("settings") else ns.Toggle() end
    end)
    button:SetScript("OnDragStart", function(self)
        self:SetScript("OnUpdate", function()
            local mx, my = Minimap:GetCenter()
            local scale = Minimap:GetEffectiveScale()
            local cx, cy = GetCursorPosition()
            ns.db.minimap.angle = math.deg(math.atan2(cy / scale - my, cx / scale - mx))
            Place()
        end)
    end)
    button:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
    button:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:SetText(L["WoWSims Gear Sync"])
        GameTooltip:AddLine(L["Click: open. Right-click: settings. Drag: move."], 1, 1, 1)
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", function() GameTooltip:Hide() end)
    -- Keep it on the edge when the minimap changes size (other addons, the game's own setting).
    Minimap:HookScript("OnSizeChanged", function() if button then Place() end end)
end

function ns.UpdateMinimapButton()
    if not Minimap then return end
    if not button then
        if not ns.db.minimap.show then return end
        Create()
    end
    Place()
    button:SetShown(ns.db.minimap.show and true or false)
end

ns.OnReady(function()
    local minimap = ns.Table(ns.db, "minimap")
    if minimap.show == nil then minimap.show = true end
    if minimap.angle == nil then minimap.angle = 200 end
end)
ns.On("PLAYER_LOGIN", function() ns.UpdateMinimapButton() end)
