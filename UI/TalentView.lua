-- The talent window: a build's trees like the game's talent window, compared with yours when it's
-- your class (gold = same as yours, orange = you have fewer points there, red = you have more).
-- Several builds (from the sim's saved-data text) get Previous / Next. "Learn these talents" only
-- spends unspent points, and only when clicked.

local _, ns = ...
local L = ns.L
local W = ns.W

local ICON = 30
local STEP = 40
local TREE_W = 4 * STEP + 12
local TREE_GAP = 10
local ROWS = 7
local TREE_H = 22 + ROWS * STEP + 6
local WIDTH = 3 * TREE_W + 2 * TREE_GAP + 36
local HEIGHT = 30 + TREE_H + 38 + 50

local frame, trees, builds, index, learnButton, saveButton, prevButton, nextButton, legend

local function CreateCell(parent)
    local cell = CreateFrame("Button", nil, parent)
    cell:SetSize(ICON, ICON)
    cell.icon = cell:CreateTexture(nil, "ARTWORK")
    cell.icon:SetAllPoints()
    cell.border = cell:CreateTexture(nil, "OVERLAY")
    cell.border:SetTexture("Interface\\Common\\WhiteIconFrame")
    cell.border:SetAllPoints()
    cell.rank = W.Text(cell, "NumberFontNormalSmall")
    cell.rank:SetPoint("BOTTOMRIGHT", 4, -4)
    cell:SetScript("OnEnter", function(self)
        local data = self.data
        if not data then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        if data.spellID then GameTooltip:SetSpellByID(data.spellID) else GameTooltip:SetText(data.name or "") end
        GameTooltip:AddLine(L["Build: %d/%d"]:format(data.rank, data.maxRank), 1, 0.82, 0)
        if data.other then GameTooltip:AddLine(L["Yours: %d/%d"]:format(data.other, data.maxRank), 0.6, 0.8, 1) end
        GameTooltip:Show()
    end)
    cell:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return cell
end

local function CreateTree(parent, i)
    local tree = W.Box(parent)
    tree:SetSize(TREE_W, TREE_H)
    tree:SetPoint("TOPLEFT", 18 + (i - 1) * (TREE_W + TREE_GAP), -30)
    tree.title = W.Text(tree, "GameFontNormal")
    tree.title:SetPoint("TOPLEFT", 8, -6)
    tree.title:SetWidth(TREE_W - 16)
    tree.cells, tree.lines = {}, {}
    return tree
end

local function Line(tree, n)
    if not tree.CreateLine then return nil end
    local line = tree.lines[n]
    if not line then
        line = tree:CreateLine(nil, "ARTWORK")
        if not line then return nil end
        line:SetThickness(2)
        tree.lines[n] = line
    end
    return line
end

local function FillTree(tree, data)
    if not data then
        tree:Hide()
        return
    end
    tree:Show()
    local points, byPos = 0, {}
    for _, cell in ipairs(data.cells) do
        points = points + cell.rank
        byPos[cell.row .. ":" .. cell.column] = cell
    end
    tree.title:SetText(("%s  |cffffffff%d|r"):format(data.name, points))
    for i, info in ipairs(data.cells) do
        local cell = tree.cells[i] or CreateCell(tree)
        tree.cells[i] = cell
        cell.data = info
        cell:ClearAllPoints()
        cell:SetPoint("TOPLEFT", 6 + (info.column - 1) * STEP + (STEP - ICON) / 2, -22 - (info.row - 1) * STEP)
        cell.icon:SetTexture(info.icon)
        cell.icon:SetDesaturated(info.rank == 0 and (info.other or 0) == 0)
        local r, g, b = 0.5, 0.5, 0.5
        if info.other and info.other < info.rank then
            r, g, b = 1, 0.5, 0.1
        elseif info.other and info.other > info.rank then
            r, g, b = 1, 0.25, 0.25
        elseif info.rank > 0 then
            r, g, b = info.other and 1 or 0.12, info.other and 0.82 or 1, 0
        end
        cell.border:SetVertexColor(r, g, b)
        cell.rank:SetText(info.rank > 0 and ("%d/%d"):format(info.rank, info.maxRank) or "")
        cell:Show()
    end
    for i = #data.cells + 1, #tree.cells do tree.cells[i]:Hide() end

    -- Lines from prerequisites, gold once the prerequisite is full.
    local used = 0
    for i, info in ipairs(data.cells) do
        local prereq = info.prereqRow and byPos[info.prereqRow .. ":" .. info.prereqColumn]
        if prereq then
            local fromCell
            for j, other in ipairs(data.cells) do if other == prereq then fromCell = tree.cells[j] end end
            used = used + 1
            local line = Line(tree, used)
            if line and fromCell then
                if prereq.row == info.row then
                    line:SetStartPoint("RIGHT", fromCell, 0, 0)
                    line:SetEndPoint("LEFT", tree.cells[i], 0, 0)
                else
                    line:SetStartPoint("BOTTOM", fromCell, 0, 0)
                    line:SetEndPoint("TOP", tree.cells[i], 0, 0)
                end
                if prereq.rank >= prereq.maxRank then line:SetColorTexture(1, 0.82, 0, 0.9) else line:SetColorTexture(0.5, 0.5, 0.5, 0.7) end
                line:Show()
            end
        end
    end
    for i = used + 1, #tree.lines do tree.lines[i]:Hide() end
end

local function Show()
    local build = builds[index]
    local mine = not ns.Plan.OtherClass({ class = build.class }) and ns.Talents.StringOf("player") or nil
    local layout, err = ns.Talents.Layout(build.talents, build.class, mine)
    frame:SetTitle(#builds > 1 and ("%s (%d/%d)"):format(build.name, index, #builds) or build.name)
    if not layout then
        for _, tree in ipairs(trees) do tree:Hide() end
        frame:SetStatus(err)
        legend:SetText("")
    else
        for i, tree in ipairs(trees) do FillTree(tree, layout[i]) end
        local status = L["Build %s"]:format(ns.Talents.PointsText(build.talents))
        if mine then
            local diff = ns.Talents.Difference(build.talents, mine)
            status = status .. "  " .. (diff == 0 and ("|cff1eff00" .. L["same as yours"] .. "|r")
                or L["yours %s, %d points different"]:format(ns.Talents.PointsText(mine), diff))
            legend:SetText(L["|cffffd100Gold|r: same as yours.  |cffff8020Orange|r: you have fewer points there.  |cffff4040Red|r: you have more."])
        elseif build.class then
            status = status .. "  " .. L["(%s build)"]:format(ns.Plan.ClassName(build.class))
            legend:SetText("")
        else
            legend:SetText("")
        end
        frame:SetStatus(status)
    end
    learnButton:SetShown(mine ~= nil)
    saveButton:SetShown(build.class == nil or not ns.Plan.OtherClass({ class = build.class }))
    prevButton:SetShown(#builds > 1)
    nextButton:SetShown(#builds > 1)
end

local function Create()
    frame = W.Window("WowSimsGearSyncTalentFrame", WIDTH, HEIGHT, "DIALOG", true)
    frame:ClearAllPoints()
    frame:SetPoint("CENTER", 0, 20)
    trees = {}
    for i = 1, 3 do trees[i] = CreateTree(frame, i) end
    legend = W.Text(frame, "GameFontHighlightSmall")
    legend:SetPoint("TOPLEFT", 20, -(30 + TREE_H + 6))
    legend:SetWidth(WIDTH - 40)
    learnButton = W.Button(frame, L["Learn these talents"], 150, function()
        local build = builds[index]
        local _, message = ns.Talents.Learn(build.talents)
        ns.Print(message, true)
        C_Timer.After(0.5, function() if frame:IsShown() then Show() end end)
    end)
    learnButton:SetPoint("BOTTOMLEFT", 18, 46)
    learnButton:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(L["Learn these talents"])
        GameTooltip:AddLine(L["Spends your unspent points on this build. It never resets talents; that's only at a class trainer."], 1, 1, 1, true)
        GameTooltip:Show()
    end)
    learnButton:SetScript("OnLeave", function() GameTooltip:Hide() end)
    saveButton = W.Button(frame, L["Save as my build"], 130, function()
        local build = builds[index]
        ns.EditSetWindow(L["Save this build as yours"], ns.Builds.FreeName(build.name), "", function(name, description, private)
            if not ns.Builds.Save(name, build.talents, build.class, description, private) then return false end
        end, true)
    end)
    saveButton:SetPoint("LEFT", learnButton, "RIGHT", 6, 0)
    nextButton = W.Button(frame, L["Next"], 90, function()
        index = index % #builds + 1
        Show()
    end)
    nextButton:SetPoint("BOTTOMRIGHT", -18, 46)
    prevButton = W.Button(frame, L["Previous"], 90, function()
        index = (index - 2) % #builds + 1
        Show()
    end)
    prevButton:SetPoint("RIGHT", nextButton, "LEFT", -6, 0)
end

---Show one or more builds.
---@param list table[] { { name, talents, class } } (class nil = yours)
function ns.ShowTalents(list)
    if not list or #list == 0 then return end
    if not frame then Create() end
    builds, index = list, 1
    frame:Show()
    ns.Safely("talents", Show)
end
