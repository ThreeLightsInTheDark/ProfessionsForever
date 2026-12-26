local _, FP = ...
local L = FP.L
local UI = FP.UI
local Way = FP.Waypoint

-- The Sources flyout: every source of one recipe (Way:SourcesFor), under a heading per kind (trainers, vendors,
-- quests, creatures that drop its item, objects that hold it, items it comes out of, recipes that craft it). Each source has a row: a mark for whether it was
-- seen in Forever, its name, where it is and what to know about it, how far that is, and a map pin when a waypoint
-- can be set to it, which a click on the row does. It drops down from the recipe panel's Sources button, which
-- opens and closes it, as does a click on the source line (UI/DetailPanel.lua); Escape closes it too, and so does a
-- click anywhere else but on the recipe list. It belongs to the main window, so it goes and comes back with it, and
-- while open it follows the selected recipe: it closes when that one has no Sources button, when none is selected
-- and when another profession is opened.
-- The Open Hovered Recipe's Sources key shows the same list as a popup by the mouse (UI:ShowSources), under the
-- recipe's name: it belongs to no window, so it works for a recipe of a profession this character can't open, and
-- it stays on its recipe until Escape or a click outside closes it.
-- The auction house's row, for a recipe whose item has a price there, stays at the top, above the list. A list too
-- long to show whole, of more than one kind, gets a tab per kind in place of the headings, and shows one kind at a
-- time: a recipe can have thirty sources, ten to a kind.

local W, PAD, TOP, BOTTOM = 380, 12, 10, 30
local TITLE_H = 22 -- the popup's line for the recipe's name
local HEAD_H, INFO_H, ROW_H, MAX_LIST = 24, 16, 34, 340 -- the list scrolls past that height
local MARK, PIN = 14, 16
local TAB_H, TAB_GAP, TAB_PAD = 20, 4, 16 -- a tab's height, the room between two, and what its width adds to its label's
local NAME_X = MARK + 6 -- a source's two lines start right of its mark
local DIST_EVERY = 1 -- seconds between updates of the distances while the flyout is open
local SEEN_MARK = "Interface\\RaidFrame\\ReadyCheck-Ready"
local SEEN_RGB, UNSURE_RGB = { 0.1, 1, 0.1 }, { 0.6, 0.6, 0.6 }

local HEADS = UI.SOURCE_KINDS -- a heading for each kind of source, in gold with how many it has

local NAME = "ProfessionsForeverSources"
local frame
local quiet -- closing from the recipe panel as it is drawn (UI:SyncSources): it isn't drawn again

-- The room the rows leave at their right for the scroll bar: the game's bar (the Forever skin) is wider, and shows
-- even when the list fits, so the flyout is wider by that much (as in Panels/ZoneRecipes.lua).
local function ListGutter() return UI:UsesGameArt() and 18 or UI.BAR_GUTTER end
local function Width() return UI:UsesGameArt() and W + ListGutter() or W end

-- Who a waypoint to the row's source is named after: a quest's giver, else the source itself.
local function Who(r) return r.kind == "Q" and r.spot.npc or r.name end

local function RowTooltip(tip, row)
    local r = row.entry
    if not r then return false end
    tip:AddLine(r.name, 1, 1, 1)
    if r.notes[1] then tip:AddLine(table.concat(r.notes, ", "), 0.8, 0.8, 0.8, true) end
    for _, line in ipairs(r.more or {}) do tip:AddLine(line[1], line[2], line[3], line[4], true) end
    if r.kind == "A" then
        tip:AddLine(L["The recipe's item can be traded. This is the price it was last seen for at the auction house."], 0.8, 0.8, 0.8, true)
        local scan = FP.Prices:ScanText()
        if scan then tip:AddLine(scan) end
        FP.Tooltips:Hint(FP.Tooltips.HINT.auction)
        FP.Tooltips:Finish(tip)
        return
    end
    local c = r.seen and SEEN_RGB or UNSURE_RGB
    tip:AddLine(L[r.seen and "Seen in Forever" or "Not Confirmed in Forever"], c[1], c[2], c[3])
    if r.from then tip:AddLine(L["Data: %s"]:format(r.from), 0.6, 0.6, 0.6) end
    if r.open then
        tip:AddLine(L["The recipe's item is crafted with this recipe."], 0.8, 0.8, 0.8, true)
        FP.Tooltips:Hint(FP.Tooltips.HINT.open)
        FP.Tooltips:Finish(tip)
    elseif r.kind == "I" then
        tip:AddLine(L["The recipe's item is found inside this item."], 0.8, 0.8, 0.8, true)
    elseif not r.spot then
        tip:AddLine(L["No place on the map is known for it."], 0.6, 0.6, 0.6, true)
    elseif Way:NavAvailable() then
        local full = r.entrance and L["Click: waypoint to the entrance of %s"]:format(r.spot.area)
            or L["Click: waypoint to %s"]:format(Who(r))
        FP.Tooltips:Hint(L["Click: Waypoint"], full)
        FP.Tooltips:Finish(tip)
    end
end

-- Either button: a waypoint to that one source; without a navigator, chat says what is needed. A recipe that crafts
-- the recipe's item opens in the main window instead, and the auction house's row searches it for the item.
local function RowClick(row)
    local r = row.entry
    if r and r.kind == "A" then return FP.Shop:SearchAuctionHouse(r.id) end
    if r and r.open then return UI:OpenRecipe(r.open, r.line) end
    if not (r and r.spot and Way:CheckNav()) then return end
    Way.WantRecipe(frame.recipe) -- the waypoint is the recipe's: Track Location shows it
    Way:ForSpot(r.spot, Who(r), frame.recipeName)
end

-- A row: a kind's heading, a line of plain text under it, or a source.
local function NewRow(parent)
    local row = CreateFrame("Button", nil, parent)
    row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    row:SetScript("OnClick", RowClick)
    UI:Tooltip(row, RowTooltip)
    row.hover = row:CreateTexture(nil, "HIGHLIGHT")
    row.hover:SetAllPoints()
    row.hover:SetColorTexture(1, 1, 1, 0.08)
    row.mark = row:CreateTexture(nil, "ARTWORK")
    row.mark:SetSize(MARK, MARK)
    row.mark:SetPoint("LEFT", 2, 0)
    row.mark:SetTexture(SEEN_MARK)
    row.unsure = UI:Text(row, 0, "CENTER")
    row.unsure:SetPoint("CENTER", row.mark)
    row.unsure:SetTextColor(UNSURE_RGB[1], UNSURE_RGB[2], UNSURE_RGB[3])
    row.unsure:SetText("?")
    row.name = UI:Text(row, 0)
    row.name:SetWordWrap(false)
    row.sub = UI:Text(row, -1)
    row.sub:SetWordWrap(false)
    row.sub:SetTextColor(0.7, 0.7, 0.7)
    row.sub:SetPoint("LEFT", row, "TOPLEFT", NAME_X, -ROW_H * 0.72)
    row.sub:SetPoint("RIGHT", row, "TOPRIGHT", -4, -ROW_H * 0.72)
    row.pin = row:CreateTexture(nil, "ARTWORK")
    row.pin:SetSize(PIN, PIN)
    row.pin:SetPoint("RIGHT", row, "TOPRIGHT", -2, -ROW_H * 0.3)
    row.pin:SetAtlas("waypoint-mappin-minimap-tracked")
    row.dist = UI:Text(row, -1, "RIGHT")
    row.dist:SetPoint("RIGHT", row.pin, "LEFT", -4, 0)
    row.dist:SetTextColor(0.7, 0.7, 0.7)
    return row
end

-- Row i of the list.
local function Row(f, i)
    f.rows[i] = f.rows[i] or NewRow(f.list)
    return f.rows[i]
end

-- A heading ("Vendors (3)") or, with `info`, a gray line under one: neither takes the mouse.
local function FillText(row, text, info)
    row.entry = nil
    row:EnableMouse(false)
    row.mark:Hide()
    row.unsure:Hide()
    row.sub:Hide()
    row.pin:Hide()
    row.dist:Hide()
    row.name:ClearAllPoints()
    row.name:SetPoint("LEFT", info and NAME_X or 2, 0)
    row.name:SetPoint("RIGHT", -4, 0)
    if info then row.name:SetTextColor(0.75, 0.75, 0.75) else row.name:SetTextColor(1, 0.82, 0) end
    row.name:SetText(text)
end

-- The distances, as you stand now; the name ends short of its row's distance and pin.
local function Distances(f)
    for _, row in ipairs(f.rows) do
        local r = row:IsShown() and row.entry
        if r then
            local yards = r.spot and Way.DistanceTo(r.spot)
            row.dist:SetText(yards and L["%d yd"]:format(yards) or "")
            row.name:SetPoint("RIGHT", row, "TOPRIGHT", -(row.pin:IsShown() and PIN + 6 or 4) - (yards and row.dist:GetStringWidth() + 6 or 0), -ROW_H * 0.3)
        end
    end
end

local function FillSource(row, r, nav)
    row.entry = r
    row:EnableMouse(true)
    row.mark:SetShown(r.seen)
    row.unsure:SetShown(not r.seen and not r.plain)
    row.sub:Show()
    row.sub:SetText(table.concat(r.notes, ", "))
    row.pin:SetShown(nav and r.spot ~= nil)
    row.dist:Show()
    row.name:ClearAllPoints()
    row.name:SetPoint("LEFT", row, "TOPLEFT", NAME_X, -ROW_H * 0.3)
    if r.doubtful then row.name:SetTextColor(0.6, 0.6, 0.6) else row.name:SetTextColor(1, 1, 1) end
    row.name:SetText(r.name)
end

-- The auction house's row above the list: "Auction House" in gold, the recipe's item and its price under it.
local function FillAuction(row, r)
    row.entry = r
    row.mark:Hide()
    row.unsure:Hide()
    row.pin:Hide()
    row.dist:Hide()
    row.name:ClearAllPoints()
    row.name:SetPoint("LEFT", row, "TOPLEFT", 2, -ROW_H * 0.3)
    row.name:SetPoint("RIGHT", row, "TOPRIGHT", -4, -ROW_H * 0.3)
    row.name:SetTextColor(1, 0.82, 0)
    row.name:SetText(L["Auction House"])
    row.sub:SetText(("%s, %s"):format(r.name, table.concat(r.notes, ", ")))
end

local Fill

-- Tab i above the list, for one kind of source: a click shows that kind.
local function Tab(f, i)
    local tab = f.tabs[i]
    if tab then return tab end
    tab = UI:Button(f, "", 80, TAB_H, function(s)
        f.tab = s.kind
        Fill(f, f.recipe)
    end)
    f.tabs[i] = tab
    return tab
end

local function Create()
    local f = CreateFrame("Frame", NAME, UIParent, "BackdropTemplate")
    f:SetWidth(Width())
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    UI:Skin(f, "button", true)
    UI:Shadow(f, 8)
    tinsert(UISpecialFrames, NAME) -- Escape closes it
    -- What is said in place of the list for a recipe with no source: what the recipe panel's source line says.
    f.empty = UI:Text(f, 0, "CENTER")
    f.empty:SetTextColor(0.7, 0.7, 0.7)
    -- The recipe's name, on the popup.
    f.title = UI:Text(f, 1)
    f.title:SetPoint("TOPLEFT", PAD, -TOP)
    f.title:SetPoint("RIGHT", -PAD, 0)
    f.title:SetWordWrap(false)
    f.title:SetTextColor(1, 0.82, 0)

    local scroll = CreateFrame("ScrollFrame", NAME .. "Scroll", f, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", PAD, -TOP)
    scroll:SetPoint("BOTTOMRIGHT", -PAD, BOTTOM)
    f.list = CreateFrame("Frame", nil, scroll)
    f.list:SetSize(Width() - 2 * PAD - ListGutter(), 1)
    scroll:SetScrollChild(f.list)
    UI:AttachScrollbar(scroll, scroll.ScrollBar or _G[NAME .. "ScrollScrollBar"], f, { top = TOP, bottom = BOTTOM }, f.list)
    f.scroll = scroll
    f.rows, f.tabs = {}, {}
    f.auction = NewRow(f)
    f.auction:SetHeight(ROW_H)

    -- What the marks at the left of the rows mean.
    f.legend = UI:Text(f, -1, "CENTER")
    f.legend:SetPoint("BOTTOMLEFT", PAD, 10)
    f.legend:SetPoint("RIGHT", -PAD, 0)
    f.legend:SetTextColor(0.7, 0.7, 0.7)
    f.legend:SetText(("|T%s:12:12|t %s      |cff999999?|r %s"):format(SEEN_MARK, L["Seen in Forever"], L["Not Confirmed in Forever"]))

    local since = 0
    f:SetScript("OnUpdate", function(_, elapsed)
        since = since + elapsed
        if since < DIST_EVERY then return end
        since = 0
        Distances(f)
    end)
    -- A click outside closes it. Not one on the recipe list, which selects the recipe it follows, nor one on the
    -- Sources button or the source line, which close it themselves.
    f:SetScript("OnShow", function(s) s:RegisterEvent("GLOBAL_MOUSE_DOWN") end)
    f:SetScript("OnEvent", function(s)
        if s:IsMouseOver() then return end
        local main = UI.frame
        if not s.popup and (main.list:IsMouseOver() or main.detail.sources:IsMouseOver() or main.detail.sourceHit:IsMouseOver()) then return end
        s:Hide()
    end)
    -- The recipe panel's Sources button is lit while the flyout is open.
    f:SetScript("OnHide", function(s)
        s:UnregisterEvent("GLOBAL_MOUSE_DOWN")
        if not (quiet or s.popup) then UI:UpdateDetail() end
    end)
    f:Hide()
    return f
end

-- Fills the flyout with the recipe's sources. The list keeps where it was scrolled to while the recipe and the kind
-- shown stay.
function Fill(f, recipeID)
    local known = FP.Recipes.byID[recipeID]
    local same = f.recipe == recipeID
    f.recipe, f.recipeName = recipeID, known and known.name or C_Spell.GetSpellName(recipeID) or "?"
    local sources = Way:SourcesFor(recipeID)
    local groups, auction = {}, nil
    for _, group in ipairs(sources.groups) do
        if group.kind == "A" then auction = group.rows[1] else groups[#groups + 1] = group end
    end
    -- What a group takes in the list, with its heading or under its tab.
    local function Height(group, headed)
        return (headed and HEAD_H or 0) + #group.rows * ROW_H + (group.kind == "T" and Way.TrainerLearn(recipeID) and INFO_H or 0)
    end
    local height = 0
    for _, group in ipairs(groups) do height = height + Height(group, true) end
    f:SetWidth(Width()) -- the skin may have changed since the flyout was made
    local top = TOP
    f.title:SetShown(f.popup)
    if f.popup then
        f.title:SetText(f.recipeName)
        top = top + TITLE_H
    end
    f.empty:ClearAllPoints()
    f.empty:SetPoint("TOPLEFT", PAD, -top - 8)
    f.empty:SetPoint("RIGHT", -PAD, 0)
    f.auction:SetShown(auction ~= nil)
    if auction then
        f.auction:ClearAllPoints()
        f.auction:SetPoint("TOPLEFT", PAD, -top)
        f.auction:SetPoint("RIGHT", -PAD, 0)
        FillAuction(f.auction, auction)
        top = top + ROW_H + TAB_GAP
    end
    -- Tabs for a list of several kinds that would have to be scrolled: the kind picked last while the recipe stays,
    -- else its first. They wrap to a second line when the recipe has more kinds than fit on one.
    local tabbed = #groups > 1 and height > MAX_LIST
    if not same then f.tab = nil end
    local shown, tabs = groups, 0
    if tabbed then
        local picked = groups[1]
        for _, group in ipairs(groups) do
            if group.kind == f.tab then picked = group end
        end
        local x = PAD
        for i, group in ipairs(groups) do
            local tab = Tab(f, i)
            tab.kind = group.kind
            tab:SetLabel(("%s (%d)"):format(L[HEADS[group.kind]], group.count))
            local w = tab.text:GetStringWidth() + TAB_PAD
            if x > PAD and x + w > Width() - PAD then x, top = PAD, top + TAB_H + TAB_GAP end
            tab:SetWidth(w)
            tab:ClearAllPoints()
            tab:SetPoint("TOPLEFT", x, -top)
            tab:SetSelected(group == picked)
            tab:Show()
            x = x + w + TAB_GAP
        end
        tabs, top = #groups, top + TAB_H + TAB_GAP
        shown, height = { picked }, Height(picked, false)
    end
    for i = tabs + 1, #f.tabs do f.tabs[i]:Hide() end
    local kind = tabbed and shown[1].kind or nil
    local moved = not same or kind ~= f.shownKind -- another recipe, or another tab of the same one
    f.tab, f.shownKind = kind, kind
    f.scroll:SetPoint("TOPLEFT", PAD, -top)
    f.scroll.barSetTop(top)
    f.list:SetWidth(Width() - 2 * PAD - ((height > MAX_LIST or UI:UsesGameArt()) and ListGutter() or 0))
    local n, y = 0, 0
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
    local nav = Way:NavAvailable()
    for _, group in ipairs(shown) do
        if not tabbed then FillText(Place(HEAD_H), ("%s (%d)"):format(L[HEADS[group.kind]], group.count)) end
        if group.kind == "T" then
            -- What a trainer asks: seen on a Forever build, or 1.12's where no one has seen Forever's.
            local skill, cost, seen = Way.TrainerLearn(recipeID)
            if skill then
                FillText(Place(INFO_H), L[seen and "Trainer Asks: Skill %d, %s" or "Trainer Asks: Skill %d, %s (Classic Value)"]:format(skill, FP.Prices:Format(cost)), true)
            end
        end
        for _, r in ipairs(group.rows) do FillSource(Place(ROW_H), r, nav) end
    end
    for i = n + 1, #f.rows do
        f.rows[i]:Hide()
        f.rows[i].entry = nil
    end
    f.empty:SetShown(n == 0 and not auction)
    if n == 0 and not auction then f.empty:SetText((UI.SourceSummary(recipeID))) end
    -- A list that fits must be strictly shorter than the window's room for it, or rounding leaves a sliver to
    -- scroll and the bar stays.
    f.list:SetHeight(y > MAX_LIST and y or 1)
    f:SetHeight(top + ((n > 0 or not auction) and math.max(math.min(y, MAX_LIST), ROW_H) or 0) + BOTTOM)
    if moved then f.scroll.barScrollTo(0) end
    Distances(f)
end

-- The recipe whose sources the flyout shows; nil while it is closed, and while the list is up as the key's popup.
function UI:SourcesRecipe()
    return frame and frame:IsShown() and not frame.popup and frame.recipe or nil
end

-- The frame as the recipe panel's flyout (child of the main window, which it goes and comes back with) or as the
-- key's popup (on its own), over the windows either way, as the menus are.
local function Host(popup)
    frame = frame or Create()
    if frame:IsShown() and frame.popup ~= popup then
        quiet = true
        frame:Hide()
        quiet = false
    end
    frame.popup = popup
    frame:SetParent(popup and UIParent or UI.frame)
    frame:SetFrameStrata(UI.STRATA.popup)
    frame:ClearAllPoints()
    return frame
end

-- The Open Hovered Recipe's Sources key: the recipe's list as a popup by the mouse.
function UI:ShowSources(recipeID)
    local f = Host(true)
    local x, y = GetCursorPosition()
    local scale = f:GetEffectiveScale()
    f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x / scale + 18, y / scale - 4)
    Fill(f, recipeID)
    f:Show()
end

-- The Sources button (`button`) and the source line: drops the flyout down from the button, its left edge under
-- the button's, on the recipe; or closes it when it shows that recipe.
function UI:ToggleSources(recipeID, button)
    if self:SourcesRecipe() == recipeID then return frame:Hide() end
    Host(false)
    frame:SetPoint("TOPLEFT", button, "BOTTOMLEFT", 0, -2)
    Fill(frame, recipeID)
    frame:Show()
    self:UpdateDetail()
end

-- The recipe panel is being drawn, for the recipe selected now: an open flyout follows it. `recipeID` is nil when
-- no recipe is selected or the selected one has no Sources button, which closes the flyout, as does a recipe of
-- another profession than the one it showed.
function UI:SyncSources(recipeID)
    if not (frame and frame:IsShown()) or frame.popup then return end
    if recipeID and FP.Recipes.byID[frame.recipe] then return Fill(frame, recipeID) end
    quiet = true
    frame:Hide()
    quiet = false
end
