local _, FP = ...
local L = FP.L
local UI = FP.UI
local STATUS_COLORS, DIFF_COLORS, DIFF_LABELS, WHITE_RGB = UI.STATUS_COLORS, UI.DIFF_COLORS, UI.DIFF_LABELS, UI.WHITE_RGB
local RecipeRowHeight, RankInfo = UI.RecipeRowHeight, FP.RankInfo
local PreviewLink, Hex = UI.PreviewLink, UI.Hex -- UI/RecipeInfo.lua, UI/Shared.lua
local MAX_ROWS = 60
local GRAY_RGB = { 0.5, 0.5, 0.5 }

-- The recipe list: applying the search and filters, its rows, their tooltips and clicks, and selecting a recipe.

-- Where the recipe last clicked in the shown profession is remembered (FP.db.lastRecipe): by skill line, or for
-- another character's profession by its key and skill line, so the two don't move each other's selection. nil until the
-- game says which profession is open: right after a login or reload it reports 0 for a moment (seen 2026-11-13).
local function LastRecipeKey()
    local viewing = FP.AltProfs.viewing
    if viewing then return viewing.key .. ":" .. viewing.skillLine end
    local skillLine = select(5, RankInfo())
    if skillLine and skillLine ~= 0 then return skillLine end
end

---------------------------------------------------------------------------
-- Recipe list
---------------------------------------------------------------------------
local filterOpts = {}
function UI:RefreshFilter()
    local db, o = FP.db, filterOpts
    local R = FP.Recipes
    -- Another profession: what was typed for the last one finds nothing here, so the search starts empty.
    local key = LastRecipeKey()
    if key and key ~= self.searchKey then
        if self.searchKey and self.search ~= "" then
            self.search = ""
            self.frame.search:SetText("")
        end
        self.searchKey = key
    end
    if self.categoryName then
        local found = false
        for _, c in ipairs(R:CategoryNames()) do
            if c.name == self.categoryName then found = true break end
        end
        if not found then self.categoryName = nil end
    end
    o.search, o.known, o.mats, o.skillUp = self.search, db.knownFilter, db.matsFilter, db.skillFilter
    o.categoryName = self.categoryName
    o.sortKey, o.sortDesc = db.sortKey, db.sortDesc
    o.favoritesOnly = db.favoritesOnly
    o.skill = select(2, RankInfo()) or 0
    -- At 300 nothing gives a skill up, so the Skill Up filter is set aside (its choice is kept for the other professions).
    if o.skill >= FP.MAX_SKILL then o.skillUp = "any" end
    self.filtered = FP.Recipes:GetFiltered(o)
    self.display = FP.Recipes:BuildDisplay(self.filtered, db.collapsedCategories, (self.search or "") ~= "", not db.hideCategories, db.favoritesOnly)
    if self.pendingRecipe and FP.Recipes.byID[self.pendingRecipe] then
        FP.selected, self.pendingRecipe, self.scrollToSelected = self.pendingRecipe, nil, true
        self.selectionStandIn = nil -- a recipe asked for (Recipe Search, a chat link) wins over the remembered one
    end
    -- Back on a profession: the recipe last clicked in it, if the current filters still show it. When it can't be found
    -- yet, the first listed recipe stands in and the remembered one is tried again on later refreshes: right after a
    -- login or reload the list can be built before the game says which profession is open, the key it is saved under.
    -- A click (UI:Select) ends the waiting.
    if not FP.selected or not FP.Recipes.byID[FP.selected] or self.selectionStandIn then
        local lastKey = LastRecipeKey()
        local last = lastKey and db.lastRecipe[lastKey]
        local found
        for _, e in ipairs(self.filtered) do
            if e.id == last then found = last break end
        end
        if found then
            if FP.selected ~= found then FP.selected, self.scrollToSelected = found, true end
            self.selectionStandIn = nil
        elseif not FP.selected or not FP.Recipes.byID[FP.selected] then
            FP.selected = self.filtered[1] and self.filtered[1].id or nil
            self.scrollToSelected = true
            self.selectionStandIn = last ~= nil or lastKey == nil -- something to wait for
        end
    end
    self:SyncFilters()
end

-- Brings the selected recipe into view, centred, when it isn't already (a recipe inside a collapsed category isn't listed).
function UI:ScrollToSelected()
    local f = self.frame
    for i, item in ipairs(self.display) do
        if item.recipe and item.recipe.id == FP.selected then
            local offset = FauxScrollFrame_GetOffset(f.scroll)
            if i > offset and i <= offset + self.numRows then return end
            local top = math.max(0, math.min(i - 1 - math.floor(self.numRows / 2), #self.display - self.numRows))
            local y = top * RecipeRowHeight()
            f.scroll.barScrollTo(y)
            return
        end
    end
end

-- Rebuilds the recipe list at the top after a search, filter or sort change.
function UI:Relist()
    self:RefreshFilter()
    self.scrollToSelected = false -- a search or filter change starts at the top
    self.frame.scroll.barScrollTo(0)
    self:UpdateList()
    self:UpdateDetail()
end

-- Redraws the search, sort, category, row spacing and filter rows (UI/Common/ListHeader.lua).
function UI:SyncFilters()
    local f = self.frame
    if f and f.listHeader then f.listHeader:Sync() end
end

-- Crafts from bags, the extra the bank adds, and the extra enabled alts add: the same split as the detail tiles.
local function Craftable(recipeID)
    local ev = FP.Recipes:Evaluate(recipeID)
    -- Kept on the evaluation, which lasts until the next refresh: the list asks again on every scroll step.
    local version = FP.Planner:Version()
    if ev.listAltsAt ~= version then
        ev.listAltsAt, ev.listWithAlts = version, ev.craftTotal
        if #ev.reagents > 0 and FP.Planner:Mode() ~= "never" then
            ev.listWithAlts = math.max(ev.craftTotal, FP.Planner:MaxCrafts(ev.reagents, FP.Recipes:Crafter()))
        end
    end
    return ev, ev.craftBags, ev.craftTotal - ev.craftBags, ev.listWithAlts - ev.craftTotal
end

-- A recipe row's tooltip, on GameTooltip or on `tip` (the options' previewer, whose Tips.preview.recipe stands in for
-- what needs the profession open: { itemID, chance, reagents, satisfied, bags, bank, alts }).
function UI.FillRecipeTooltip(e, tip)
    tip = tip or GameTooltip
    local Tips = FP.Tooltips
    local pv = Tips.preview and Tips.preview.recipe
    local output = not pv and FP.Recipes:OutputInfo(e.id)
    if pv then tip:SetItemByID(pv.itemID)
    elseif output and output.hyperlink then tip:SetHyperlink(output.hyperlink)
    elseif output and output.itemID then tip:SetItemByID(output.itemID)
    else tip:AddLine(e.name, 1, 1, 1) end
    Tips:Window(tip)
    tip:AddLine(e.learned and L["Learned"] or L["Unlearned"], 0.6, 0.6, 0.6)
    local required = not e.learned and UI.RequiredSkillText(e.id)
    if required then tip:AddLine(required) end
    local skill = select(2, RankInfo()) or 0
    local hidden = not pv and FP.Recipes:SkillUpsHidden(skill)
    local difficulty = not hidden and DIFF_LABELS[e.difficulty]
    local chance
    if pv then chance = pv.chance
    else chance = e.learned and not hidden and FP.Recipes:SkillUpChance(e.id, skill) end
    -- One line: "Skill Up: Medium 60%", the chance left off where there is none to give.
    if difficulty then
        local text = L[difficulty]
        if chance and chance > 0 then text = ("%s %d%%"):format(text, math.floor(chance * 100 + 0.5)) end
        tip:AddLine(text, 1, 0.82, 0)
    end
    if not pv then
        local cooldown = FP.Cooldowns:DetailText(e.id)
        if cooldown ~= "" then tip:AddLine(cooldown) end
        local description = UI.RecipeDescription(e.id)
        if description then tip:AddLine(description, 0.9, 0.9, 0.9, true) end
    end
    local waypoint = UI.ShowsSource(e) and UI.AddSourceLines(e.id, e.learned, tip)
    local reagents, satisfied, bags, bank, alts
    if pv then
        reagents, satisfied, bags, bank, alts = pv.reagents, pv.satisfied, pv.bags, pv.bank, pv.alts
    else
        local ev
        ev, bags, bank, alts = Craftable(e.id)
        reagents, satisfied = #ev.reagents, ev.satisfied
    end
    if reagents > 0 then
        tip:AddLine(" ")
        tip:AddDoubleLine(L["From Bags"], bags, 0.8, 0.8, 0.8, unpack(STATUS_COLORS.full))
        tip:AddDoubleLine(L["From Bank"], "+" .. bank, 0.8, 0.8, 0.8, unpack(STATUS_COLORS.bank))
        if FP.Planner:Mode() ~= "never" then
            tip:AddDoubleLine(L["From Alts"], "+" .. alts, 0.8, 0.8, 0.8, unpack(UI.ALT_COLOR))
        end
        tip:AddDoubleLine(L["Total Craftable"], bags + bank + alts, 1, 1, 1, 1, 1, 1)
        tip:AddDoubleLine(L["Reagents in Stock"], satisfied .. " / " .. reagents, 0.8, 0.8, 0.8, 0.8, 0.8, 0.8)
    end
    local HINT = Tips.HINT
    if waypoint then Tips:Hint(HINT.waypoint) end
    if not pv and PreviewLink(e.id) then Tips:Hint(HINT.preview) end
    if not pv and FP:IsOwnProfession() then Tips:Hint(HINT.route) end
    Tips:Finish(tip)
end

-- The skill up chance of a learned recipe, in its difficulty color; nothing once it is gray or when the option is off.
local function ChanceText(e, skill)
    if not (FP.db.showSkillChance and e.learned) or FP.Recipes:SkillUpsHidden(skill) then return "" end
    local chance = FP.Recipes:SkillUpChance(e.id, skill)
    if not chance or chance <= 0 then return "" end
    return Hex(DIFF_COLORS[e.difficulty] or WHITE_RGB) .. math.floor(chance * 100 + 0.5) .. "%|r"
end

-- "4 +7 +12": bags in green, then what the bank adds in cyan, then what alts add in purple. With nothing craftable it
-- shows how many reagents you have enough of instead, e.g. "2/3", in the recipe's status color.
local function CraftableText(ev, bags, bank, alts)
    local parts = {}
    if bags > 0 then parts[#parts + 1] = Hex(STATUS_COLORS.full) .. bags .. "|r" end
    if bank > 0 then parts[#parts + 1] = Hex(STATUS_COLORS.bank) .. "+" .. bank .. "|r" end
    if alts > 0 then parts[#parts + 1] = Hex(UI.ALT_COLOR) .. "+" .. alts .. "|r" end
    if #parts > 0 then return table.concat(parts, " ") end
    return Hex(STATUS_COLORS[ev.status] or STATUS_COLORS.none) .. ev.satisfied .. "/" .. #ev.reagents .. "|r"
end

-- What a row shows in place of the craftable counts (the View menu, FP.db.listShows): what one craft costs, or its
-- profit at the auction house in green ("+") or red ("-"), the same sums as the recipe panel's lines (UI/Profit.lua).
-- A gray "?" when a reagent has no price, a gray "Bound" when what it makes binds when picked up, a gray "-" when
-- it makes no item or the item has no price.
local function MoneyText(e, ev, shows)
    local cost, priced, unpriced = FP.Prices:CraftCost(ev.reagents)
    if priced == 0 or unpriced > 0 then return Hex(GRAY_RGB) .. "?|r" end
    if shows == "cost" then return FP.Prices:FormatShort(cost) end
    local enchant = FP.Recipes:IsEnchant(e.id)
    local r = FP.Prices:Profit(not enchant and FP.Recipes:OutputItemID(e.id) or nil, enchant and 1 or FP.Prices:AverageMade(e.id), cost)
    if r.status == "loading" then return "" end
    if r.status == "soulbound" then return Hex(GRAY_RGB) .. L["Bound"] .. "|r" end
    if r.status ~= "ok" then return Hex(GRAY_RGB) .. "-|r" end
    if r.profit < 0 then return Hex(STATUS_COLORS.missing) .. "-" .. FP.Prices:FormatShort(-r.profit) .. "|r" end
    return Hex(STATUS_COLORS.full) .. "+" .. FP.Prices:FormatShort(r.profit) .. "|r"
end

-- A recipe row's tooltip docked outside the main window (Options, Tooltips, Recipes), so it doesn't cover the recipe
-- panel: on the chosen side of the window, or the other one when the screen has no room there. "beside" is level
-- with the row, "corner" with the list's top row. The icon UI:ShowTooltipIcon hangs on the tooltip's left counts.
-- Returns whether it went left.
local DOCK_GAP, DOCK_ICON = 4, 52
local function DockRowTooltip(row)
    local db, f, tip = FP.db, UI.frame, GameTooltip
    local scale, tipScale = f:GetEffectiveScale(), tip:GetEffectiveScale()
    local level = db.tipRecipePlace == "beside" and row or UI.rows[1]
    local y = (level:GetTop() - f:GetTop()) * scale / tipScale
    local need = (tip:GetWidth() + DOCK_GAP + DOCK_ICON) * tipScale
    local left
    if db.tipRecipeSide == "left" then left = f:GetLeft() * scale >= need
    else left = UIParent:GetRight() * UIParent:GetEffectiveScale() - f:GetRight() * scale < need end
    tip:ClearAllPoints()
    if left then tip:SetPoint("TOPRIGHT", f, "TOPLEFT", -DOCK_GAP, y)
    else tip:SetPoint("TOPLEFT", f, "TOPRIGHT", DOCK_GAP + DOCK_ICON, y) end
    return left
end

-- The worn-gear comparison tooltips of a docked tooltip build away from the window: leftwards past the icon on the
-- left, rightwards on the right. The game would put them wherever the screen has room, over the window.
local function DockCompareTooltips(left)
    local one, two = ShoppingTooltip1, ShoppingTooltip2
    if not one:IsShown() then return end
    one:ClearAllPoints()
    if left then one:SetPoint("TOPRIGHT", GameTooltip, "TOPLEFT", -DOCK_ICON, 0)
    else one:SetPoint("TOPLEFT", GameTooltip, "TOPRIGHT") end
    if not two:IsShown() then return end
    two:ClearAllPoints()
    if left then two:SetPoint("TOPRIGHT", one, "TOPLEFT")
    else two:SetPoint("TOPLEFT", one, "TOPRIGHT") end
end

-- The row under the mouse. With the tooltip shown only while the detail key is held, the key going down or up
-- shows or hides it without the mouse moving.
local hovered
FP:RegisterEvent("MODIFIER_STATE_CHANGED", function()
    if hovered and FP.db.tipRecipeShow == "shift" then hovered:GetScript("OnEnter")(hovered) end
end)

-- A row's clicks. Right: a waypoint to where a recipe not learned yet is learned. Left: a category header opens or
-- closes; a recipe is linked, tracked, previewed or selected.
local function RowClick(s, btn)
if btn == "RightButton" then
    -- A recipe not learned yet: a waypoint to where it is learned. Nothing else takes a right-click here.
    local e = s.recipeID and FP.Recipes.byID[s.recipeID]
    if e and not e.learned and FP.Waypoint:Available(e.id) then FP.Waypoint:ForRecipe(e.id) end
    return
end
if s.categoryID then
    local collapsed = FP.db.collapsedCategories
    collapsed[s.categoryID] = (not collapsed[s.categoryID]) or nil
    UI:RefreshFilter()
    UI:UpdateList()
    return
end
if not s.recipeID then return end
local e = FP.Recipes.byID[s.recipeID]
if UI.LinkOrTrack(C_TradeSkillUI.GetRecipeLink(s.recipeID), e) then return end
if IsControlKeyDown() and e and UI.PreviewRecipe(e.id) then return end
-- Alt-click: a number of crafts of it added to the Skill Up Route (Panels/Guide.lua).
if IsAltKeyDown() and e and FP:IsOwnProfession() then return FP.GuidePanel:AddRecipe(e.id) end
UI:Select(s.recipeID)
end

-- A row's tooltip, at the row or docked outside the window (Options, Tooltips, Recipes).
local function RowEnter(s)
hovered = s
local e = s.recipeID and FP.Recipes.byID[s.recipeID]
if not e then return end
if FP.db.tipRecipeShow == "shift" and not FP.Tooltips:DetailDown() then return GameTooltip:Hide() end
local docked = FP.db.tipRecipePlace ~= "row"
GameTooltip:SetOwner(s, docked and "ANCHOR_NONE" or "ANCHOR_RIGHT")
if docked then DockRowTooltip(s) end
UI.FillRecipeTooltip(e)
GameTooltip:Show()
-- Again, now that its width says which side has room.
if docked then DockCompareTooltips(DockRowTooltip(s)) end
UI:ShowTooltipIcon(e.icon)
end

local function RowLeave()
hovered = nil
GameTooltip:Hide()
end

function UI:EnsureRows(n)
    local f = self.frame
    n = math.min(n, MAX_ROWS)
    local rowHeight = RecipeRowHeight()
    for i = #self.rows + 1, n do
        local row = CreateFrame("Button", nil, f.list)
        row:SetHeight(rowHeight)
        row:SetPoint("TOPLEFT", f.list, "TOPLEFT", 0, -(i - 1) * rowHeight)
        row:SetPoint("TOPRIGHT", f.list, "TOPRIGHT", -UI.BAR_GUTTER, -(i - 1) * rowHeight)
        row.sel = row:CreateTexture(nil, "BACKGROUND")
        row.sel:SetAllPoints()
        row.hl = row:CreateTexture(nil, "HIGHLIGHT")
        row.hl:SetAllPoints()
        row.hl:SetColorTexture(1, 1, 1, 0.08)
        row.bar = row:CreateTexture(nil, "ARTWORK")
        row.bar:SetSize(4, rowHeight - 4)
        row.bar:SetPoint("LEFT", 2, 0)
        row.icon = row:CreateTexture(nil, "ARTWORK")
        row.icon:SetSize(rowHeight - 4, rowHeight - 4)
        row.icon:SetPoint("LEFT", 10, 0)
        row.fav = row:CreateTexture(nil, "OVERLAY")
        row.fav:SetSize(12, 12)
        row.fav:SetPoint("TOPLEFT", row.icon, "TOPLEFT", -4, 3)
        row.fav:SetTexture("Interface\\Common\\ReputationStar")
        row.fav:SetTexCoord(0, 0.5, 0, 0.5)
        row.fav:Hide()
        row.forever = row:CreateTexture(nil, "OVERLAY") -- new or changed in Forever, under the favorite star
        row.forever:SetSize(14, 14)
        row.forever:SetPoint("BOTTOMLEFT", row.icon, "BOTTOMLEFT", -5, -4)
        row.forever:Hide()
        row.mats = self:Text(row, -1, "RIGHT")
        row.mats:SetPoint("RIGHT", -4, 0)
        row.chance = self:Text(row, -1, "RIGHT") -- the skill up chance, in a column of its own between icon and name
        row.chance:SetPoint("LEFT", row.icon, "RIGHT", 2, 0)
        row.name = self:Text(row, 0)
        row.name:SetPoint("LEFT", row.icon, "RIGHT", 4, 0)
        row.name:SetPoint("RIGHT", row.mats, "LEFT", -4, 0)
        row.name:SetWordWrap(false)
        row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        row:SetScript("OnClick", RowClick)
        row:SetScript("OnEnter", RowEnter)
        row:SetScript("OnLeave", RowLeave)
        self.rows[i] = row
    end
    -- The rows are placed by the row spacing: again only after it changed, not on every scroll step.
    if self.rowsHeight == rowHeight then return end
    self.rowsHeight = rowHeight
    for i, row in ipairs(self.rows) do
        row:SetHeight(rowHeight)
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", f.list, "TOPLEFT", 0, -(i - 1) * rowHeight)
        row:SetPoint("TOPRIGHT", f.list, "TOPRIGHT", -UI.BAR_GUTTER, -(i - 1) * rowHeight)
        row.bar:SetSize(4, rowHeight - 4)
        row.icon:SetSize(rowHeight - 4, rowHeight - 4)
    end
end

-- A category header's row: its name and count, with the game's gold header under its art.
local function FillCategoryRow(row, item, a, art)
    local category = item.category
row.recipeID, row.categoryID = nil, category.id
row.icon:Hide()
row.chance:Hide()
row.fav:Hide()
row.forever:Hide() -- a row reused from a recipe kept its mark
row.bar:Hide()
row.mats:SetText("")
if art then
    -- The game's header carries its own - or + at the right; the name stands in its gold.
    row.name:SetPoint("LEFT", 10 + item.depth * 10, 0)
    row.name:SetPoint("RIGHT", -26, 0)
    row.name:SetTextColor(1, 0.82, 0)
    row.name:SetText(category.name .. " (" .. item.count .. ")")
    row.sel:SetColorTexture(0, 0, 0, 0)
else
    row.name:SetPoint("LEFT", 6 + item.depth * 10, 0)
    row.name:SetPoint("RIGHT", -4, 0)
    row.name:SetTextColor(a[1], a[2], a[3])
    row.name:SetText((item.open and "- " or "+ ") .. category.name .. " (" .. item.count .. ")")
    row.sel:SetColorTexture(1, 1, 1, 0.06)
end
end

-- A recipe's row: icon, marks, its skill up chance, name in its skill up color, and at the right its cooldown and craftable counts
-- (or its cost or profit, as the View menu has it).
local function FillRecipeRow(row, item, a, art, skill, chanceWidth)
    local e = item.recipe
row.categoryID = nil
row.icon:Show()
row.fav:SetShown(e.favorite)
local forever = UI.ForeverIcon(e.id)
row.forever:SetTexture(forever)
row.forever:SetShown(forever ~= nil)
row.bar:Show()
row.icon:ClearAllPoints()
row.icon:SetPoint("LEFT", 10 + item.depth * 6, 0)
-- The chance column is only there on a row with a chance; the name of any other starts beside the icon.
local chance = ChanceText(e, skill)
local chances = chance ~= ""
row.chance:SetShown(chances)
row.chance:SetWidth(chanceWidth)
row.chance:SetText(chance)
row.name:SetPoint("LEFT", chances and row.chance or row.icon, "RIGHT", chances and 3 or 4, 0)
row.name:SetPoint("RIGHT", row.mats, "LEFT", -4, 0)
local ev, bags, bank, alts = Craftable(e.id)
local c = STATUS_COLORS[ev.status]
-- Not craftable from your own stock, but alts could cover at least one craft.
if (ev.status == "partial" or ev.status == "missing") and alts > 0 then c = UI.ALT_COLOR end
row.recipeID = e.id
row.icon:SetTexture(e.icon)
-- An unlearned recipe's icon is gray and dimmed: its name is the same gray as a learned recipe past its skill ups.
row.icon:SetDesaturated(not e.learned)
local shade = e.learned and 1 or 0.5
row.icon:SetVertexColor(shade, shade, shade)
row.bar:SetColorTexture(c[1], c[2], c[3], 1)
local dc = e.learned and (not FP.Recipes:SkillUpsHidden(skill) and DIFF_COLORS[e.difficulty] or WHITE_RGB) or GRAY_RGB
row.name:SetTextColor(dc[1], dc[2], dc[3])
row.name:SetText(e.learned and e.name or (e.name .. " *"))
local shows, last = FP.db.listShows, ""
if #ev.reagents > 0 then last = shows == "craftable" and CraftableText(ev, bags, bank, alts) or MoneyText(e, ev, shows) end
row.mats:SetText(FP.Cooldowns:RowText(e.id) .. last)
row.mats:SetTextColor(1, 1, 1)
if e.id ~= FP.selected then
    row.sel:SetColorTexture(0, 0, 0, 0)
elseif art then
    row.sel:SetAtlas("Professions_Recipe_Active") -- the game's gold band on the selected recipe
else
    row.sel:SetColorTexture(a[1], a[2], a[3], 0.25)
end
end

function UI:UpdateList()
    local f = self.frame
    if not f then return end
    self:EnsureRows(self.numRows)
    local data, n = self.display, #self.display
    local rowHeight = RecipeRowHeight()
    FauxScrollFrame_Update(f.scroll, n, self.numRows, rowHeight)
    f.scroll.barSetRange(math.max(0, n - self.numRows) * rowHeight)
    local offset = FauxScrollFrame_GetOffset(f.scroll)
    local a = self:GetAccent()
    local skill = select(2, RankInfo()) or 0
    local art = UI:UsesGameArt()
    -- The skill up chance column is as wide as "100%" in the rows' font, measured on a text of its own.
    if not f.chanceProbe then
        f.chanceProbe = self:Text(f.list, -1)
        f.chanceProbe:Hide()
    end
    f.chanceProbe:SetText("100%")
    local chanceWidth = math.ceil(f.chanceProbe:GetStringWidth())
    for i, row in ipairs(self.rows) do
        local item = (i <= self.numRows) and data[offset + i] or nil
        local e = item and item.recipe
        local category = item and item.category
        row.name:ClearAllPoints()
        -- Under the mouse: the game's own hover band under its art, a faint white wash elsewhere.
        if art then row.hl:SetAtlas("Professions_Recipe_Hover") else row.hl:SetColorTexture(1, 1, 1, 0.08) end
        -- A category row has the game's own gold list header behind it under its art, indented with the row.
        UI:GroupBar(row, category ~= nil, (item and item.depth or 0) * 10, item and item.open)
        if category then
            FillCategoryRow(row, item, a, art)
            row:Show()
        elseif e then
            FillRecipeRow(row, item, a, art, skill, chanceWidth)
            row:Show()
        else
            row.recipeID, row.categoryID = nil, nil
            row:Hide()
        end
    end
end

function UI:Select(recipeID)
    FP.selected, self.selectionStandIn = recipeID, nil
    local lastKey = LastRecipeKey()
    if lastKey then FP.db.lastRecipe[lastKey] = recipeID end
    self:UpdateList()
    self:UpdateDetail()
end

-- Shows a recipe in the main window, opening its profession first when another one is open. The selection waits in
-- pendingRecipe until the profession's recipes have loaded, and lapses if that never happens.
function UI:OpenRecipe(recipeID, skillLine)
    self.pendingRecipe = recipeID
    C_Timer.After(5, function()
        if self.pendingRecipe == recipeID then self.pendingRecipe = nil end
    end)
    self:Show("recipes")
    -- The game keeps the last profession's recipes after its window closes, so the recipe being listed doesn't say
    -- its profession is open: without the trade skill there is no skill to show (the bar read 0/0).
    if not (FP.Recipes.byID[recipeID] and C_TradeSkillUI.IsTradeSkillReady()) then FP:OpenProfession(skillLine) end
end
