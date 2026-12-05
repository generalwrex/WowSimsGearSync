-- Paper doll: slots around a model like the character window. Each slot shows where the item is:
-- quality border = you're wearing it, bag mark = in your bags (blue: in your bank),
-- red and gray = you don't have it.

local _, ns = ...
local L = ns.L

local CAMERA_DISTANCE = 1.2 -- above 1 pulls back so the head isn't cut off
local SLOT_SIZE = 37
local SLOT_STEP = 44

ns.DOLL_WIDTH = 400

-- Dressing models in a set. TryOn skips items the client hasn't loaded yet, so those are asked
-- for, and every model showing a set is dressed again as they arrive (GET_ITEM_INFO_RECEIVED).
local dressed = setmetatable({}, { __mode = "k" }) -- [model] = true
local waiting = {}                                 -- [itemID] = true while it loads
local asked = {}                                   -- [itemID] = true: asked once, never again
local redressQueued = false

---Dress a model (model.rows = the set's item rows) in every piece, owned or not.
function ns.DressModel(model)
    local rows = model.rows
    if not rows or #rows == 0 then return end
    dressed[model] = true
    local getInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    local list = {}
    for _, row in ipairs(rows) do list[#list + 1] = row end
    local look = model.look or {}
    if look.shirt then list[#list + 1] = { id = look.shirt } end
    if look.tabard and ns.db.showTabard ~= false then list[#list + 1] = { id = look.tabard } end
    ns.Safely("dress model", function()
        model:Undress()
        for _, row in ipairs(list) do
            if not asked[row.id] and getInfo and not getInfo(row.id) and C_Item and C_Item.RequestLoadItemDataByID then
                asked[row.id] = true
                waiting[row.id] = true
                C_Item.RequestLoadItemDataByID(row.id)
            end
            model:TryOn(row.link or ("item:" .. row.id))
        end
    end)
end

ns.On("GET_ITEM_INFO_RECEIVED", function(_, id, success)
    if not waiting[id] then return end
    waiting[id] = nil
    -- An item the game doesn't have: nothing new to show.
    if success == false then return end
    if redressQueued then return end
    redressQueued = true
    C_Timer.After(0.2, function()
        redressQueued = false
        for model in pairs(dressed) do
            if model:IsVisible() then ns.DressModel(model) end
        end
    end)
end)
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
            if self.upgraded then
                GameTooltip:AddLine(L["The upgraded version of the set's piece, so it counts."], 0.12, 1, 0, true)
            end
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
            if link then ns.ChatInsert(link) end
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
    function model.DressInSet() ns.DressModel(model) end
    model:SetScript("OnModelLoaded", function() model.DressInSet() end)
    ---Whose body the model shows: race ID + sex (UnitSex: 2 male, 3 female), nil = your own.
    function doll:SetLook(race, sex)
        model.race, model.sex = race, sex
    end

    ---rows from ns.MatchItems; look = { shirt, tabard } item IDs (only for looks), optional.
    function doll:SetRows(rows, look)
        look = look or {}
        model.look = look
        local bySlot = {}
        for _, row in ipairs(rows) do bySlot[row.slotId] = row end
        -- Shirt and tabard show as they are (they're not part of the set's gear).
        if look.shirt then bySlot[4] = { slotId = 4, id = look.shirt, where = "look" } end
        if look.tabard and ns.db.showTabard ~= false then bySlot[19] = { slotId = 19, id = look.tabard, where = "look" } end
        for _, slot in ipairs(self.slots) do
            local row = bySlot[slot.slotId]
            if row then
                local link = row.link
                slot.fullLink = link and link:find("|H") and link or nil
                local id = row.haveId or row.id
                slot.hyperlink = link and (link:match("|H(item:[^|]+)|h") or link) or ("item:" .. id)
                slot.where, slot.upgraded = row.where, row.haveId ~= nil
                slot.icon:SetTexture(ns.ItemIcon(id))
                local missing = row.where == "missing"
                slot.icon:SetDesaturated(missing)
                if missing then slot.icon:SetVertexColor(1, 0.4, 0.4) else slot.icon:SetVertexColor(1, 1, 1) end
                local color = not missing and ns.QualityColor(id)
                if color then
                    slot.border:SetVertexColor(color.r, color.g, color.b)
                    slot.border:Show()
                else
                    slot.border:Hide()
                end
                slot.bag:SetShown(row.where == "bags" or row.where == "bank")
                if row.where == "bank" then slot.bag:SetVertexColor(0.4, 0.7, 1) else slot.bag:SetVertexColor(1, 1, 1) end
            else
                slot.hyperlink, slot.fullLink, slot.where, slot.upgraded = nil, nil, nil, nil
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
        end)
        model.DressInSet()
        C_Timer.After(0.3, model.DressInSet)
        C_Timer.After(1, model.DressInSet)
    end

    return doll
end
