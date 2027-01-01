local _, FP = ...
local L = FP.L
local UI = FP.UI

-- The popup for the recipes offered in the zone just entered (Core/ZoneRecipes.lua): a header per profession, under
-- it a row per source, the nearest first (who sells or teaches, the quest that rewards, what drops), with how far
-- that is and an arrow that points the way, and under each source a row per recipe it offers, a dropped one with
-- its chance on a line of its own below the name. A click on a recipe
-- opens it, a right-click on a recipe or any click on its source sets a waypoint. It reopens where it was dragged to. Pinned, it stays open (Escape does not close it) and
-- follows you from zone to zone.

local W, PAD, TOP, BOTTOM = 380, 14, 40, 46

-- Where the list starts below the window's top: under the game's art (the Forever skin) the frame's title bar is
-- lower than the library's title strip, so the list starts higher.
local function ListTop()
    local art = UI:ArtMetrics()
    return art and art.top or TOP
end
-- The room the rows leave at their right for the scroll bar: the game's bar (the Forever skin) is wider, and shows
-- even when the list fits, so its room is kept then too; the window is wider by that much, so the rows are not.
local function ListGutter() return UI:UsesGameArt() and 18 or UI.BAR_GUTTER end
local function Width() return UI:UsesGameArt() and W + ListGutter() or W end
local HEAD_H, SOURCE_H, ROW_H, MAX_LIST = 24, 24, 18, 306 -- the list scrolls past that height
local ICON, INDENT = 20, 26 -- a profession's name stands after its icon
local SOURCE_INDENT, RECIPE_INDENT = 4, 16
local RECIPE_ICON, ICON_GAP = 14, 4 -- a recipe's icon, before its name
local NAME_INDENT = RECIPE_INDENT + RECIPE_ICON + ICON_GAP
local CHANCE_H, CHANCE_INDENT = 14, NAME_INDENT + 10 -- a dropped recipe's "Drop Chance" line, under its name and a step further in

local function Dropped(e) return e.kind == "D" or e.kind == "O" end
local skillW -- the width of the widest "Requires skill N", measured with the first row

local NAME = "ProfessionsForeverZoneRecipes"
local frame
-- Seconds between updates while the window is open: of the rows' distances, and of their arrows.
local DIST_EVERY, ARROW_EVERY = 1, 0.05
local ARROW = 24 -- as tall as a source row
local ARROW_COL = ARROW + 4 -- the arrows have the right edge of the rows to themselves
local AHEAD = math.cos(math.rad(20)) -- the arrow is green while the source is within 20 degrees of straight ahead
local ARROW_TEXTURE = "Interface\\AddOns\\ProfessionsForever\\Media\\arrow" -- white, pointing up, edge to edge (tools/gen_arrow.py)

-- Each source row's arrow toward the source, as you stand and face now: up is straight ahead, and it is green when
-- you are heading the right way. With `text`, the distance too. Neither where the source has no place on a map, and
-- no arrow where the game doesn't say which way you face (inside a dungeon).
local function Aim(f, text)
    local pc, px, py = FP.Waypoint.PlayerWorldPos()
    local facing = GetPlayerFacing()
    for _, row in ipairs(f.rows) do
        if row:IsShown() and row.isSource then
            -- A rare spawn vendor's row follows the place its waypoint was clicked on to.
            if text then row.cont, row.wx, row.wy = FP.Waypoint.SpotWorldPos(FP.Waypoint.SpotPlace(row.entry.spot)) end
            local near = px and row.cont and row.cont == pc
            local north, west = near and row.wx - px, near and row.wy - py
            if near and facing then
                -- World x grows to the north and y to the west; facing is 0 to the north and grows turning left,
                -- as a texture's rotation does.
                local turn = math.atan2(west, north) - facing
                row.arrow:SetRotation(turn)
                if math.cos(turn) >= AHEAD then row.arrow:SetVertexColor(0.1, 1, 0.1) else row.arrow:SetVertexColor(0.8, 0.8, 0.8) end
            end
            row.arrow:SetShown(near and facing and true or false)
            if text then
                row.dist:SetText(near and L["%d yd"]:format(math.sqrt(north * north + west * west)) or "")
                row.name:SetWidth(f.list:GetWidth() - SOURCE_INDENT - ARROW_COL - (near and row.dist:GetStringWidth() + 12 or 4))
            end
        end
    end
end

-- Where the window was dragged to (its top left corner, so a longer list grows down), else above the middle.
local function PlaceWindow(f)
    local pos = FP.db.zonePos
    f:ClearAllPoints()
    if pos then f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", pos[1], pos[2]) else f:SetPoint("TOP", UIParent, "CENTER", 0, 240) end
end

-- The pin: the game's gold map pin while pinned, the gray one otherwise, as on the side panels. Escape closes the
-- window only while it isn't pinned.
local function RefreshPin(f)
    local pinned = FP.db.zonePinned
    f.pin.icon:SetAtlas(pinned and "waypoint-mappin-minimap-tracked" or "waypoint-mappin-minimap-untracked")
    tDeleteItem(UISpecialFrames, NAME)
    if not pinned then tinsert(UISpecialFrames, NAME) end
end

local function Create()
    local f = CreateFrame("Frame", NAME, UIParent, "BackdropTemplate")
    f:SetWidth(Width())
    f:SetFrameStrata("LOW") -- under every window and the bags
    f:SetMovable(true)
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", function()
        f:StopMovingOrSizing()
        FP.db.zonePos = { f:GetLeft(), f:GetTop() }
        PlaceWindow(f)
    end)
    f.libTitleH = TOP - 6
    UI:Skin(f, "window", true) -- a solid layer under the skin, so see-through skins stay readable
    f.title = UI:Text(f, 2)
    f.title:SetPoint("TOPLEFT", PAD, -12)
    f.title:SetWidth(W - 2 * PAD - 24)
    f.pin = UI:Button(f, "", 20, 20, function()
        FP.db.zonePinned = not FP.db.zonePinned
        FP.ZoneRecipes:PinChanged()
    end)
    f.pin:SetPoint("TOPRIGHT", -PAD + 4, -8)
    UI:WindowChrome(f, f.title, nil, { f.pin }) -- under the game's art the pin takes the frame's corner
    f.pin.icon = f.pin:CreateTexture(nil, "ARTWORK")
    f.pin.icon:SetAllPoints()
    UI:Tooltip(f.pin, function(tip)
        tip:AddLine(L[FP.db.zonePinned and "Unpin" or "Pin: Keep Open and Follow Me"], 1, 1, 1)
        tip:AddLine(L["A pinned window stays open, lists each zone you enter, and does not close when you press Escape."], 0.8, 0.8, 0.8, true)
    end, "ANCHOR_BOTTOM")
    f.empty = UI:Text(f, 0, "CENTER")
    f.empty:SetPoint("TOPLEFT", PAD, -TOP - 8)
    f.empty:SetPoint("RIGHT", -PAD, 0)
    f.empty:SetTextColor(0.7, 0.7, 0.7)
    f.empty:SetText(L["No recipes to learn in this zone."])
    RefreshPin(f)
    PlaceWindow(f)
    f.title:SetWordWrap(false)
    f.title:SetTextColor(1, 0.82, 0)

    local scroll = CreateFrame("ScrollFrame", "ProfessionsForeverZoneRecipesScroll", f, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", PAD, -TOP)
    scroll:SetPoint("BOTTOMRIGHT", -PAD, BOTTOM)
    -- Under the game's art the list sits in a box, so rows scrolled out of it end at an edge, with the scroll bar
    -- inside the box's right side.
    local box = UI:TabBox(f)
    box:SetPoint("TOPLEFT", scroll, "TOPLEFT", -5, 4)
    box:SetPoint("BOTTOMRIGHT", scroll, "BOTTOMRIGHT", 5, -4)
    f.libBarInset = PAD - 5 + 6 -- clear of the box's right edge
    f.list = CreateFrame("Frame", nil, scroll)
    f.list:SetSize(Width() - 2 * PAD - ListGutter(), 1)
    scroll:SetScrollChild(f.list)
    UI:AttachScrollbar(scroll, scroll.ScrollBar or _G["ProfessionsForeverZoneRecipesScrollScrollBar"], f,
        { top = TOP, bottom = BOTTOM }, f.list)
    f.scroll = scroll
    f.rows = {}

    f.close = UI:Button(f, L["Close"], 100, 24, function() f:Hide() end)
    f.close:SetPoint("BOTTOM", 0, 12)
    -- Which drops are listed, from the window itself: the options' dropdown.
    f.drops = UI:Dropdown(f, 124, 24, function() return FP.ZoneRecipes:DropScopeLabel() end,
        function() return FP.ZoneRecipes:DropScopeItems() end)
    f.drops:SetPoint("BOTTOMLEFT", PAD, 12)
    UI:Tooltip(f.drops, L["Which of the recipes that creatures drop and that chests and other objects hold are listed. Zone Drops Only leaves out the recipes that also drop in other zones or in a dungeon. The chances shown are 1.12's and may differ in Forever; a ? means none is known."], "ANCHOR_TOP")
    -- The recipes ignored in the zone, listed again so they can be turned back on (as on the Cooldowns window).
    f.showIgnored = UI:CheckBox(f)
    f.showIgnored:SetScript("OnClick", function(s)
        FP.db.zoneShowIgnored = s:GetChecked() and true or false
        FP.ZoneRecipes:Refresh()
    end)
    UI:Tooltip(f.showIgnored, L["List the recipes you ignored in this zone, so they can be turned back on."], "ANCHOR_TOP")
    local ignoredLabel = UI:Text(f, 0)
    ignoredLabel:SetPoint("BOTTOMRIGHT", -PAD, 18)
    ignoredLabel:SetText(L["Show Ignored"])
    f.showIgnored:SetPoint("RIGHT", ignoredLabel, "LEFT", -2, 0)
    -- The distances follow you while the window is open; the order of the rows waits for the list's next refresh.
    local sinceText, sinceArrow = 0, 0
    f:SetScript("OnUpdate", function(_, elapsed)
        sinceText, sinceArrow = sinceText + elapsed, sinceArrow + elapsed
        if sinceArrow < ARROW_EVERY then return end
        local text = sinceText >= DIST_EVERY
        sinceArrow, sinceText = 0, text and 0 or sinceText
        Aim(f, text)
    end)
    f:Hide()
    return f
end


local function SourceText(e)
    if e.kind == "T" then return L["Trained by: %s"]:format(e.npc) end
    if e.kind == "Q" then return UI.QuestSource(e.spot) end
    if e.kind == "D" then return L["Dropped by: %s"]:format(e.npc) end
    if e.kind == "O" then return L["Found in: %s"]:format(e.npc) end
    -- A rare spawn says so: it may not be up.
    local text = L["Sold by: %s"]:format(e.npc)
    return e.spot.rare and ("%s (%s)"):format(text, L["Rare Spawn"]) or text
end

local function CanWaypoint(e)
    return FP.Waypoint:NavAvailable() and not e.spot.dungeon -- inside its dungeon, a creature has no place on a map
end

-- A recipe row: the recipe's item, as the vendor or the quest hands it over (for a trainer's recipe: what it makes,
-- or the spell for an enchant), where it comes from, and what the clicks do. A source row: who it is.
local function RowTooltip(tip, row)
    local e = row.entry
    if row.isSource then
        tip:AddLine(SourceText(e), 1, 1, 1)
        if CanWaypoint(e) then
            FP.Tooltips:Hint(L["Click: Waypoint"], L["Click: waypoint to %s"]:format(e.npc))
            FP.Tooltips:Finish(tip)
        end
        return
    end
    local shown = e.kind ~= "T" and e.item or FP.RecipeOutputs[e.recipe]
    if shown then tip:SetItemByID(shown) else tip:SetSpellByID(e.recipe) end
    local Tips = FP.Tooltips
    Tips:Window(tip)
    UI.AddSourceLines(e.recipe, true, tip) -- as a learned one: its right-click waypoint hint is the recipe list's
    if e.held then tip:AddLine(L[e.held], 0.1, 1, 0.1) end
    if e.ignored then tip:AddLine(L["Ignored"], 0.6, 0.6, 0.6) end
    Tips:Hint(Tips.HINT.open)
    if CanWaypoint(e) then Tips:Hint(L["Right: Waypoint"], L["Right-click: waypoint to %s"]:format(e.npc)) end
    if e.ignored then
        Tips:Hint(L["Shift: Stop Ignoring"], L["Shift-click: stop ignoring this recipe in this zone"])
    else
        Tips:Hint(L["Shift: Ignore"], L["Shift-click: ignore this recipe in this zone"])
    end
    Tips:Finish(tip)
end

-- A recipe row. Click: the recipe in the main window. Right-click: a waypoint to its source. Shift-click: ignores
-- the recipe in this zone, or stops ignoring it. A source row has the waypoint alone, so either button sets it.
local function RowClick(row, button)
    local e = row.entry
    if row.isSource then
        if not e.spot.dungeon then FP.Waypoint:ForSpot(e.spot, e.npc, e.name) end
    elseif IsShiftKeyDown() then
        FP.ZoneRecipes:SetIgnored(e.recipe, not e.ignored)
    elseif button == "RightButton" then
        if not e.spot.dungeon then FP.Waypoint:ForSpot(e.spot, e.npc, e.name) end
    else
        UI:OpenRecipe(e.recipe, e.skillLine)
    end
    Aim(frame, true) -- a waypoint clicked on to a rare spawn's next place moves its row's arrow at once
end

-- Row i of the list: a profession's header (icon and name), a source (who, how far, the arrow) or a recipe (name,
-- and the skill it needs on the right). The headers don't take the mouse.
local function Row(f, i)
    local row = f.rows[i]
    if row then return row end
    row = CreateFrame("Button", nil, f.list)
    row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    row:SetScript("OnClick", RowClick)
    UI:Tooltip(row, RowTooltip)
    row.hover = row:CreateTexture(nil, "HIGHLIGHT")
    row.hover:SetAllPoints()
    row.hover:SetColorTexture(1, 1, 1, 0.08)
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(ICON, ICON)
    row.icon:SetPoint("LEFT")
    UI.TrimIcon(row.icon)
    row.name = UI:Text(row, 0)
    -- The skill a recipe needs: one column, as wide as its widest text (of the three-digit skills), so the words
    -- line up. It stands as far from the right edge as the recipe names do from the left.
    row.skill = UI:Text(row, -1, "LEFT")
    if not skillW then
        skillW = 0
        for skill = 100, 300 do
            row.skill:SetText(L["Requires skill %d"]:format(skill))
            skillW = math.max(skillW, row.skill:GetStringWidth())
        end
    end
    row.skill:SetWidth(skillW)
    -- On the row's first line: a dropped recipe's row is taller, by the line its chance stands on.
    row.skill:SetPoint("RIGHT", row, "TOPRIGHT", -RECIPE_INDENT, -ROW_H / 2)
    row.chance = UI:Text(row, -1, "LEFT")
    row.chance:SetTextColor(0.7, 0.7, 0.7)
    row.chance:SetPoint("LEFT", row, "TOPLEFT", CHANCE_INDENT, -ROW_H - CHANCE_H / 2 + 2)
    row.dist = UI:Text(row, -1, "RIGHT")
    row.dist:SetPoint("RIGHT", -4 - ARROW_COL, 0)
    row.dist:SetTextColor(0.7, 0.7, 0.7)
    row.arrow = row:CreateTexture(nil, "ARTWORK")
    row.arrow:SetSize(ARROW, ARROW)
    row.arrow:SetPoint("RIGHT", -2, 0)
    row.arrow:SetTexture(ARROW_TEXTURE)
    row.name:SetWordWrap(false)
    f.rows[i] = row
    return row
end

-- Whether the window is on screen.
function UI:ZoneRecipesShown() return frame ~= nil and frame:IsShown() end

function UI:HideZoneRecipes() frame:Hide() end

-- The pin or the saved position changed (the pin button, the options): the button, Escape and the place follow.
function UI:RefreshZonePin()
    if not frame then return end
    RefreshPin(frame)
    PlaceWindow(frame)
end

-- How tall the list of `found` is: a head per profession, a line per source, a row per recipe.
local function ListHeight(found)
    local height, profession, group = 0, nil, nil
    for _, e in ipairs(found) do
        height = height + (e.profession ~= profession and HEAD_H or 0) + ((e.profession ~= profession or e.group ~= group) and SOURCE_H or 0) + ROW_H
            + (Dropped(e) and CHANCE_H or 0)
        profession, group = e.profession, e.group
    end
    return height
end

-- A profession's heading: its icon and name in gold.
local function FillHead(head, e, width)
    head.entry, head.isSource = nil, false
    head:EnableMouse(false)
    head.icon:SetSize(ICON, ICON)
    head.icon:ClearAllPoints()
    head.icon:SetPoint("LEFT")
    head.icon:SetTexture(e.icon)
    head.icon:SetDesaturated(false) -- the row may have been an ignored recipe's
    head.icon:Show()
    head.dist:Hide()
    head.arrow:Hide()
    head.skill:Hide()
    head.chance:Hide()
    head.name:ClearAllPoints()
    head.name:SetPoint("LEFT", INDENT, 0)
    head.name:SetTextColor(1, 0.82, 0)
    head.name:SetWidth(width - INDENT)
    head.name:SetText(e.profession)
end

-- One row for whoever offers the recipes that follow, with the one distance and arrow they share.
local function FillSource(source, e)
    source.entry, source.isSource = e, true
    source.cont, source.wx, source.wy = FP.Waypoint.SpotWorldPos(FP.Waypoint.SpotPlace(e.spot))
    source:EnableMouse(true)
    source.icon:Hide()
    source.skill:Hide()
    source.chance:Hide()
    source.dist:Show()
    source.name:ClearAllPoints()
    source.name:SetPoint("LEFT", SOURCE_INDENT, 0)
    source.name:SetTextColor(0.7, 0.7, 0.7)
    source.name:SetText(SourceText(e))
end

-- A recipe's row. What drops or is found in something says how likely that is on a second line: "Drop Chance:
-- ~0.5%", or "Drop Chance: Unknown" where no source says.
local function FillRecipe(row, e, width, dropped)
    row.icon:SetSize(RECIPE_ICON, RECIPE_ICON)
    row.icon:ClearAllPoints()
    row.icon:SetPoint("LEFT", row, "TOPLEFT", RECIPE_INDENT, -ROW_H / 2)
    row.icon:SetTexture(FP.RecipeIcon(e.recipe))
    row.icon:SetDesaturated(e.ignored and true or false)
    row.icon:Show()
    row.dist:Hide()
    row.arrow:Hide()
    row.name:ClearAllPoints()
    row.name:SetPoint("LEFT", row, "TOPLEFT", NAME_INDENT, -ROW_H / 2)
    row.chance:SetShown(dropped)
    if dropped then
        row.chance:SetText(FP.Waypoint.ChanceLine(e.spot))
    end
    if e.ignored then row.name:SetTextColor(0.5, 0.5, 0.5) else row.name:SetTextColor(1, 1, 1) end
    row.entry, row.isSource = e, false
    row:EnableMouse(true)
    -- "Requires skill 150": green once the character's skill in the profession reaches it, red until then.
    row.skill:SetShown(e.need ~= nil)
    if e.need then
        local c = UI.STATUS_COLORS[e.rank >= e.need and "full" or "missing"]
        row.skill:SetText(L["Requires skill %d"]:format(e.need))
        row.skill:SetTextColor(c[1], c[2], c[3])
    end
    row.name:SetWidth(width - NAME_INDENT - (e.need and RECIPE_INDENT + skillW + 8 or 4))
    -- After the name: an ignored recipe says so, in gray; one whose item the character already has says where
    -- it is, in green; one the vendor sells only after a quest names the quest; one the vendor has a limited
    -- supply of says that.
    local quest = (e.kind == "V" or e.kind == "L") and FP.Waypoint.AfterQuest(e.recipe, e.spot.id)
    local note = e.ignored and L["Ignored"] or e.held and ("|cff19ff19%s|r"):format(L[e.held])
        or quest and ("|cffb3b3b3%s|r"):format(L["After %s"]:format(quest))
        or e.kind == "L" and ("|cffb3b3b3%s|r"):format(L["Limited Supply"])
    row.name:SetText(note and ("%s (%s)"):format(e.name, note) or e.name)
end

-- Shows the recipes found in the zone (Zone:Find's list); an empty list shows a line saying so.
function UI:ShowZoneRecipes(zone, found)
    frame = frame or Create()
    local f = frame
    local title = L["Recipe Scout: %s"]:format(zone)
    local sameZone = f:IsShown() and f.title:GetText() == title -- a redraw keeps the list where it was scrolled to
    f.title:SetText(title)
    f.empty:SetShown(#found == 0)
    f.drops:Sync()
    f.showIgnored:SetChecked(FP.db.zoneShowIgnored)
    -- The rows reach the window's right edge unless the list is long enough to scroll: then the bar stands there.
    f:SetWidth(Width()) -- the skin may have changed since the window was made
    f.list:SetWidth(Width() - 2 * PAD - ((ListHeight(found) > MAX_LIST or UI:UsesGameArt()) and ListGutter() or 0))
    local width = f.list:GetWidth()
    local n, y = 0, 0
    local profession, group
    local function Place(h)
        n = n + 1
        local row = Row(f, n)
        row:SetHeight(h)
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", 0, -y)
        row:SetPoint("RIGHT")
        row:Show()
        y = y + h
        return row
    end
    for _, e in ipairs(found) do
        if e.profession ~= profession then
            profession, group = e.profession, nil
            FillHead(Place(HEAD_H), e, width)
        end
        if e.group ~= group then
            group = e.group
            FillSource(Place(SOURCE_H), e)
        end
        local dropped = Dropped(e)
        FillRecipe(Place(ROW_H + (dropped and CHANCE_H or 0)), e, width, dropped)
    end
    for i = n + 1, #f.rows do f.rows[i]:Hide() end
    -- A list that fits must be strictly shorter than the window's room for it, or rounding leaves a sliver to
    -- scroll and the bar stays.
    f.list:SetHeight(y > MAX_LIST and y or 1)
    local top = ListTop()
    f.scroll:SetPoint("TOPLEFT", PAD, -top)
    f.scroll.barSetTop(top)
    f.empty:SetPoint("TOPLEFT", PAD, -top - 8)
    f:SetHeight(top + math.max(math.min(y, MAX_LIST), SOURCE_H) + BOTTOM)
    if not sameZone then f.scroll.barScrollTo(0) end
    f:Show()
    Aim(f, true)
end
