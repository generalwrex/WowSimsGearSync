-- Paper doll: slots around a model like the character window. Each slot shows where the item is:
-- quality border = you're wearing it, bag mark = in your bags (blue: in your bank),
-- red and gray = you don't have it.

local _, ns = ...
local L = ns.L

local CAMERA_DISTANCE = 1.2 -- above 1 pulls back so the head isn't cut off
local SLOT_SIZE = 37
local SLOT_STEP = 44

ns.DOLL_WIDTH = 400

-- Someone else's character: Forever's models can't change race, so a model shows only when the
-- set's race and sex are yours; otherwise the race portrait from character creation stands in.
local RACE_TOKEN = { Scourge = "undead" }

---The race portrait atlas for a race ID and sex (UnitSex: 2 male, 3 female), nil if the game has none.
function ns.RaceAtlas(race, sex)
    local info = race and C_CreatureInfo and C_CreatureInfo.GetRaceInfo and C_CreatureInfo.GetRaceInfo(race)
    if not (info and info.clientFileString) then return nil end
    local token = RACE_TOKEN[info.clientFileString] or info.clientFileString:lower()
    local gender = sex == 3 and "female" or "male"
    for _, name in ipairs({ "raceicon128-" .. token .. "-" .. gender, "raceicon-" .. token .. "-" .. gender }) do
        if C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(name) then return name end
    end
end

---The class icon atlas ("classicon-mage"), nil if the game has none.
function ns.ClassAtlas(class)
    local name = class and ("classicon-" .. class:lower())
    if name and C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(name) then return name end
end

---Whether a set's model can be shown as it is: no race known, or the same race and sex as you.
function ns.LooksLikeMe(race, sex)
    if not race then return true end
    return race == select(3, UnitRace("player")) and (sex or UnitSex("player")) == UnitSex("player")
end

---A portrait (race picture with the class icon on its corner) on a parent, hidden at first.
---portrait:Set(race, sex, class) shows it and returns true, or returns false if there's no picture.
function ns.CreatePortrait(parent, size)
    local frame = CreateFrame("Frame", nil, parent)
    frame:SetSize(size, size)
    frame.race = frame:CreateTexture(nil, "ARTWORK")
    frame.race:SetAllPoints()
    -- Round, inside the ring (the race pictures are square).
    if frame.CreateMaskTexture then
        local mask = frame:CreateMaskTexture()
        mask:SetAllPoints(frame.race)
        mask:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
        frame.race:AddMaskTexture(mask)
    end
    frame.ring = frame:CreateTexture(nil, "OVERLAY")
    frame.ring:SetPoint("TOPLEFT", -size * 0.06, size * 0.06)
    frame.ring:SetPoint("BOTTOMRIGHT", size * 0.06, -size * 0.06)
    frame.ring:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    frame.ring:SetTexCoord(0, 0.6, 0, 0.6)
    frame.class = frame:CreateTexture(nil, "OVERLAY", nil, 2)
    frame.class:SetSize(math.floor(size * 0.34), math.floor(size * 0.34))
    frame.class:SetPoint("BOTTOMRIGHT", size * 0.04, -size * 0.04)
    frame:Hide()
    function frame:Set(race, sex, class)
        local atlas = ns.RaceAtlas(race, sex)
        if not atlas then
            self:Hide()
            return false
        end
        self.race:SetAtlas(atlas)
        local classAtlas = ns.ClassAtlas(class)
        if classAtlas then self.class:SetAtlas(classAtlas) end
        self.class:SetShown(classAtlas ~= nil)
        self:Show()
        return true
    end
    return frame
end
ns.DOLL_HEIGHT = 8 * SLOT_STEP + SLOT_SIZE + 16

local leftSlots = { "HeadSlot", "NeckSlot", "ShoulderSlot", "BackSlot", "ChestSlot", "ShirtSlot", "TabardSlot", "WristSlot" }
local rightSlots = { "HandsSlot", "WaistSlot", "LegsSlot", "FeetSlot", "Finger0Slot", "Finger1Slot", "Trinket0Slot", "Trinket1Slot" }
local bottomSlots = { "MainHandSlot", "SecondaryHandSlot", "RangedSlot" }

local STATUS = {
    equipped = { L["You're wearing this"], 0.12, 1, 0 },
    bags = { L["In your bags"], 1, 0.82, 0 },
    bank = { L["In your bank"], 0.4, 0.7, 1 },
    missing = { L["You don't have this"], 1, 0.3, 0.3 },
}

local function SlotInfo(slotName)
    local ok, slotId, texture = pcall(GetInventorySlotInfo, slotName)
    if ok and slotId then return slotId, texture end
end

local function CreateSlot(doll, slotName)
    local slotId, emptyTexture = SlotInfo(slotName)
    if not slotId then return nil end
    local button = CreateFrame("Button", nil, doll)
    button:SetSize(SLOT_SIZE, SLOT_SIZE)
    button.slotId, button.emptyTexture = slotId, emptyTexture
    button.label = _G[slotName:upper()] or slotName

    button.icon = button:CreateTexture(nil, "ARTWORK")
    button.icon:SetAllPoints()
    button.border = button:CreateTexture(nil, "OVERLAY")
    button.border:SetTexture("Interface\\Common\\WhiteIconFrame")
    button.border:SetAllPoints()
    button.bag = button:CreateTexture(nil, "OVERLAY", nil, 2)
    button.bag:SetSize(14, 14)
    button.bag:SetPoint("BOTTOMRIGHT", -1, 1)
    button.bag:SetTexture("Interface\\Buttons\\Button-Backpack-Up")

    button:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        if self.hyperlink then
            GameTooltip:SetHyperlink(self.hyperlink)
            local status = STATUS[self.where]
            if status then GameTooltip:AddLine(status[1], status[2], status[3], status[4]) end
        else
            GameTooltip:SetText(self.label)
            GameTooltip:AddLine(L["Nothing in this slot"], 0.6, 0.6, 0.6)
        end
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", function() GameTooltip:Hide() end)
    -- Shift-click links the item in chat, like everywhere else.
    button:SetScript("OnClick", function(self)
        if self.hyperlink and IsModifiedClick and IsModifiedClick("CHATLINK") then
            local link = self.fullLink or select(2, ((C_Item and C_Item.GetItemInfo) or GetItemInfo)(self.hyperlink))
            if link then ChatEdit_InsertLink(link) end
        end
    end)
    return button
end

---Make a paper doll frame. doll:SetRows(rows) fills it (rows from ns.MatchItems, or {} for empty).
function ns.CreateDoll(parent)
    local doll = CreateFrame("Frame", nil, parent)
    doll:SetSize(ns.DOLL_WIDTH, ns.DOLL_HEIGHT)
    doll.slots = {}

    for i, slotName in ipairs(leftSlots) do
        local slot = CreateSlot(doll, slotName)
        if slot then
            slot:SetPoint("TOPLEFT", 4, -4 - (i - 1) * SLOT_STEP)
            table.insert(doll.slots, slot)
        end
    end
    for i, slotName in ipairs(rightSlots) do
        local slot = CreateSlot(doll, slotName)
        if slot then
            slot:SetPoint("TOPRIGHT", -4, -4 - (i - 1) * SLOT_STEP)
            table.insert(doll.slots, slot)
        end
    end
    local bottom = {}
    for _, slotName in ipairs(bottomSlots) do
        local slot = CreateSlot(doll, slotName)
        if slot then
            table.insert(bottom, slot)
            table.insert(doll.slots, slot)
        end
    end
    for i, slot in ipairs(bottom) do
        slot:SetPoint("BOTTOM", (i - (#bottom + 1) / 2) * SLOT_STEP, 4)
    end

    local model = CreateFrame("DressUpModel", nil, doll)
    model:SetPoint("TOPLEFT", SLOT_SIZE + 16, -4)
    model:SetPoint("BOTTOMRIGHT", -(SLOT_SIZE + 16), SLOT_SIZE + 12)
    model.zoom = 1
    model:EnableMouse(true)
    model:EnableMouseWheel(true)
    -- Drag to turn, mouse wheel to zoom, like the dressing room.
    model:SetScript("OnMouseDown", function(self)
        self.turning = true
        self.lastX = GetCursorPosition()
    end)
    model:SetScript("OnMouseUp", function(self) self.turning = false end)
    model:SetScript("OnHide", function(self) self.turning = false end)
    model:SetScript("OnUpdate", function(self)
        if not self.turning then return end
        local x = GetCursorPosition()
        self:SetFacing((self:GetFacing() or 0) + (x - (self.lastX or x)) * 0.02)
        self.lastX = x
    end)
    model:SetScript("OnMouseWheel", function(self, delta)
        self.zoom = math.min(1.6, math.max(0.6, self.zoom - delta * 0.1))
        pcall(self.SetCamDistanceScale, self, self.zoom * CAMERA_DISTANCE)
    end)
    doll.model = model
    function model.DressInSet()
        local rows = model.rows
        if not rows or #rows == 0 then return end
        pcall(function()
            model:Undress()
            for _, row in ipairs(rows) do
                model:TryOn(row.link or ("item:" .. row.id))
            end
        end)
    end
    model:SetScript("OnModelLoaded", function() model.DressInSet() end)
    -- Someone else's race or sex: the model still wears the set (on you, like the dressing room),
    -- with their race portrait as a badge in the corner and a note.
    local portrait = ns.CreatePortrait(doll, 44)
    portrait:SetPoint("TOPLEFT", model, "TOPLEFT", 6, -6)
    portrait:SetFrameLevel(model:GetFrameLevel() + 2)
    local onYou = doll:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    onYou:SetPoint("TOPLEFT", portrait, "BOTTOMLEFT", -4, -6)
    onYou:SetText(L["Shown on your character"])
    onYou:Hide()
    doll.portrait = portrait
    ---Whose character this set is: race ID, sex (UnitSex: 2 male, 3 female), class. Nil race = yours.
    function doll:SetLook(race, sex, class)
        model.race, model.sex = race, sex
        local other = not ns.LooksLikeMe(race, sex) and portrait:Set(race, sex, class)
        if not other then portrait:Hide() end
        onYou:SetShown(other and true or false)
    end

    function doll:SetRows(rows)
        local bySlot = {}
        for _, row in ipairs(rows) do bySlot[row.slotId] = row end
        for _, slot in ipairs(self.slots) do
            local row = bySlot[slot.slotId]
            if row then
                local link = row.link
                slot.fullLink = link and link:find("|H") and link or nil
                slot.hyperlink = link and (link:match("|H(item:[^|]+)|h") or link) or ("item:" .. row.id)
                slot.where = row.where
                slot.icon:SetTexture(ns.ItemIcon(row.id))
                local missing = row.where == "missing"
                slot.icon:SetDesaturated(missing)
                if missing then slot.icon:SetVertexColor(1, 0.4, 0.4) else slot.icon:SetVertexColor(1, 1, 1) end
                local color = not missing and ns.QualityColor(row.id)
                if color then
                    slot.border:SetVertexColor(color.r, color.g, color.b)
                    slot.border:Show()
                else
                    slot.border:Hide()
                end
                slot.bag:SetShown(row.where == "bags" or row.where == "bank")
                if row.where == "bank" then slot.bag:SetVertexColor(0.4, 0.7, 1) else slot.bag:SetVertexColor(1, 1, 1) end
            else
                slot.hyperlink, slot.fullLink, slot.where = nil, nil, nil
                slot.icon:SetTexture(slot.emptyTexture)
                slot.icon:SetDesaturated(false)
                slot.icon:SetVertexColor(1, 1, 1)
                slot.border:Hide()
                slot.bag:Hide()
            end
        end

        -- Dress the model in every item, owned or not, to preview the whole set. The model loads in
        -- the background and drops anything tried on before that, so it's dressed again once it has
        -- loaded (OnModelLoaded) and after short waits for clients that don't send that.
        model.rows = rows
        pcall(function()
            model:SetUnit("player")
            if model.SetPortraitZoom then model:SetPortraitZoom(0) end
            if model.SetCamDistanceScale then model:SetCamDistanceScale(model.zoom * CAMERA_DISTANCE) end
            if model.SetPosition then model:SetPosition(0, 0, 0) end
            if model.race and model.SetCustomRace then model:SetCustomRace(model.race, (model.sex or 2) - 2) end
        end)
        model.DressInSet()
        C_Timer.After(0.3, model.DressInSet)
        C_Timer.After(1, model.DressInSet)
    end

    return doll
end
