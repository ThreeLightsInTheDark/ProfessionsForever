local _, FP = ...
local L = FP.L
local UI = FP.UI
local TILE_W, TILE_H, TILE_GAP = UI.TILE_W, UI.TILE_H, UI.TILE_GAP
local STATUS_COLORS, DIFF_COLORS, DIFF_LABELS, WHITE_RGB = UI.STATUS_COLORS, UI.DIFF_COLORS, UI.DIFF_LABELS, UI.WHITE_RGB
local ItemName, SourceSummary = FP.ItemName, UI.SourceSummary
local UpdateProfit, UpdateReagentCards, LayoutReagentCards = UI.UpdateProfit, UI.UpdateReagentCards, UI.LayoutReagentCards

-- Filling the recipe panel for the selected recipe: its header, craftable tiles, banner and reagents. The panel's
-- frames are built in UI/DetailPanel.lua.

local BANNER_MSGS = { full = "All materials are in your bags.", bank = "Materials complete, but some are in the bank.",
    none = "This recipe has no reagents." }

-- Tooltip of the From alts tile; ev is the single-craft evaluation, whose planMax is the plan for the most crafts alts allow.
function UI:FillAltTileTip(tip, ev)
    tip:AddLine(L["From Alts"], 1, 1, 1)
    if not (ev and ev.craftWithAlts) then return end
    local extra = ev.craftWithAlts - ev.craftTotal
    if extra > 0 then
        local full = STATUS_COLORS.full
        tip:AddLine(L["%d additional crafts possible"]:format(extra), full[1], full[2], full[3])
        tip:AddLine(L["%d total after transfers"]:format(ev.craftWithAlts), 1, 1, 1)
    else
        tip:AddLine(L["No additional crafts from other characters."], 0.8, 0.8, 0.8, true)
    end
    local plan = ev.planMax
    if plan and plan.totals.units > 0 then
        tip:AddLine(" ")
        tip:AddLine(L["Materials Required from Other Characters:"], 1, 0.82, 0)
        for _, c in ipairs(plan.characters) do
            local r, g, b = FP.Alts:ClassColor(c.class)
            tip:AddLine(FP.Alts:Label(c), r, g, b)
            for _, item in ipairs(c.items) do
                local name = "  " .. ItemName(item.itemID) .. (item.fromBank > 0 and " " .. FP.CODE.bank .. "(" .. L["bank"] .. ")|r" or "")
                tip:AddDoubleLine(name, item.transfer, 0.9, 0.9, 0.9, 1, 1, 1)
            end
        end
        tip:AddLine(" ")
        tip:AddLine(L["Characters with Relevant Materials: %d"]:format(plan.totals.characters), 0.8, 0.8, 0.8)
    end
    if not FP.Planner:Applies() then
        tip:AddLine(L["Show only: other characters' materials don't reduce what you buy."], 0.6, 0.6, 0.6, true)
    end
end

-- Tiles shrink to leave room for the recipe name; the From alts tile drops out (and the others shift) when alts are off.
-- Under the game's art (the Forever skin) each tile is an inset box whose border takes room inside it, and the panel
-- has an ornament in its corner: the tiles are taller, further apart and further in from the corner.
local function LayoutTiles(d)
    local useAlts = FP.Planner:Mode() ~= "never"
    local art = UI:UsesGameArt()
    local gap, right, top, h = art and 8 or TILE_GAP, art and 20 or 12, art and 18 or 12, art and TILE_H + 8 or TILE_H
    local full = art and TILE_W + 14 or TILE_W -- the box's border takes room at the sides too
    local n = useAlts and 3 or 2
    local cw, w = d.content:GetWidth(), full
    if cw and cw > 100 then w = math.max(38, math.min(full, math.floor((cw - 12 - right - 56 - 90 - gap * (n - 1)) / n))) end
    local key = n .. ":" .. w .. ":" .. tostring(art)
    if d.tileLayout == key then return end
    d.tileLayout = key
    for _, t in ipairs(d.tiles) do
        t:SetSize(w, h)
        t.num:SetPoint("TOP", 0, art and -8 or -5)
        t.label:SetPoint("BOTTOM", 0, art and 7 or 2)
    end
    d.statAlts:SetPoint("TOPRIGHT", -right, -top)
    d.statBags:SetPoint("RIGHT", d.statBank, "LEFT", -gap, 0)
    d.statBank:ClearAllPoints()
    if useAlts then
        d.statBank:SetPoint("RIGHT", d.statAlts, "LEFT", -gap, 0)
    else
        d.statBank:SetPoint("TOPRIGHT", d.content, "TOPRIGHT", -right, -top)
    end
end

local function SetTile(t, n, fmt, shown, color)
    local base = color or STATUS_COLORS.full
    local col = n > 0 and base or STATUS_COLORS.none
    t.num:SetText(fmt:format(n))
    t.num:SetTextColor(col[1], col[2], col[3])
    -- The label keeps its color even at zero, so the three tiles read as a legend.
    t.label:SetTextColor(base[1], base[2], base[3])
    t:SetShown(shown)
end

-- Sets a button's text and widens it to fit, since the game's own craft verbs vary in length.
local function SetButtonLabel(b, text, minWidth)
    b.text:SetText(text)
    b:SetWidth(math.max(minWidth, b.text:GetStringWidth() + 24))
end

local descriptionLoads = {} -- [recipeID] = the loads (recipe spell, output item) its description still waits for

-- Blizzard's recipe description: C_TradeSkillUI.GetRecipeDescription(recipeID, reagentInfos). Its schematic form
-- only asks once the recipe spell and output item have loaded, so we wait for the same.
-- reagentInfos holds only optional/finishing reagents placed in the form, so it is empty here.
function UI.RecipeDescription(recipeID)
    local ok, value = pcall(C_TradeSkillUI.GetRecipeDescription, recipeID, {})
    if ok and type(value) == "string" and value ~= "" then return value end
    if not descriptionLoads[recipeID] then
        local output = FP.Recipes:OutputInfo(recipeID)
        local item = output and output.itemID
        descriptionLoads[recipeID] = item and 2 or 1 -- set first: a load already in the cache answers at once
        local function Loaded()
            descriptionLoads[recipeID] = descriptionLoads[recipeID] - 1
            UI:QueueRefresh()
        end
        Spell:CreateFromSpellID(recipeID):ContinueOnSpellLoad(Loaded)
        if item then Item:CreateFromItemID(item):ContinueOnItemLoad(Loaded) end
    end
end

-- Whether a recipe with no description yet may still get one: its spell or output item hasn't loaded.
function UI.DescriptionPending(recipeID)
    return (descriptionLoads[recipeID] or 0) > 0
end

-- Detail panel sections; UpdateDetail runs them in order.
local UpdateDetailHeader, UpdateDetailSummary, UpdateDetailActions

function UI:UpdateDetail()
    local f = self.frame
    if not f then return end
    local d = f.detail
    local e = FP.selected and FP.Recipes.byID[FP.selected]
    if not e then
        self:SyncSources(nil) -- no recipe to show the sources of
        d.content:Hide()
        d.hint:SetText(#FP:GetProfessions() == 0 and L["No professions found. Learn or open a profession."] or L["Select a recipe."])
        d.hint:Show()
        return
    end
    d.hint:Hide()
    d.content:Show()

    local count = self:GetCount() -- for an enchant, how many to queue: the Enchant button applies one
    local ev = FP.Recipes:Evaluate(e.id, count)
    local one = FP.Recipes:Evaluate(e.id, 1)
    FP.Recipes:EvaluateAlts(ev)
    FP.Recipes:EvaluateAlts(one)
    LayoutTiles(d)
    local sourceKnown = UpdateDetailHeader(d, e)
    UpdateReagentCards(d, e, ev)
    UpdateDetailSummary(d, e, ev, one, count)
    UpdateDetailActions(d, e, ev, one, count, sourceKnown)
end

-- The "Requires:" line, each requirement colored by whether it is met.
local function ToolsText(recipeID)
    local parts = {}
    for _, r in ipairs(FP.Tools:Get(recipeID)) do
        local col = r.state == "bags" and FP.CODE.good or (r.state == "bank" and FP.CODE.bank or FP.CODE.bad)
        local note = r.tool and r.state == "bank" and L["in bank"] or (r.tool and r.state == "missing" and L["not in bags"]) or nil
        parts[#parts + 1] = col .. r.name .. (note and (" (" .. note .. ")") or "") .. "|r"
    end
    return #parts > 0 and (L["Requires:"] .. " " .. table.concat(parts, ", ")) or ""
end

-- The name auto-sizes to its text (width 0) so the Forever mark (if the recipe has one) and the favorite star can
-- anchor to its right edge; long names are capped short of the tiles and wrap.
local function FitName(d)
    local _, nameSize = d.name:GetFont()
    nameSize = nameSize or 16
    d.name:SetWidth(0)
    local left, limit = d.name:GetLeft(), d.statBags:GetLeft()
    local mark = d.forever:IsShown() and nameSize + 6 + 4 or 0
    local reserve = nameSize + 2 + 10 + 8 + mark
    if left and limit and d.name:GetStringWidth() > limit - left - reserve then d.name:SetWidth(math.max(40, limit - left - reserve)) end
    d.forever:SetSize(nameSize + 6, nameSize + 6)
    d.forever:ClearAllPoints()
    d.forever:SetPoint("LEFT", d.name, "TOPRIGHT", 6, -nameSize * 0.6 + 1)
    d.fav:SetSize(nameSize + 2, nameSize + 2)
    d.fav:ClearAllPoints()
    d.fav:SetPoint("LEFT", d.name, "TOPRIGHT", 10 + mark, -nameSize * 0.6 + 1)
end

-- Icon, name, favorite star, difficulty, where it is learned from, and the description.
-- Returns whether a location is known for the recipe (only used for unlearned ones, for the waypoint button).
function UpdateDetailHeader(d, e)
    d.icon:SetTexture(e.icon)
    local lo, hi = FP.Recipes:OutputQuantity(e.id)
    d.iconCount:SetText((hi <= 1 or FP.Recipes:IsEnchant(e.id)) and "" or lo == hi and lo or lo .. "-" .. hi)
    d.name:SetText(e.name)
    local forever = UI.ForeverIcon(e.id)
    d.forever.icon:SetTexture(forever)
    d.forever:SetShown(forever ~= nil)
    FitName(d)
    local skill = select(2, FP.RankInfo()) or 0
    local hidden = FP.Recipes:SkillUpsHidden(skill) -- at 300 with the option on: no skill up color, label or chance
    local dc = not hidden and DIFF_COLORS[e.difficulty] or WHITE_RGB
    d.name:SetTextColor(dc[1], dc[2], dc[3])
    local status = e.learned and L["Learned"] or L["Unlearned"]
    local required = not e.learned and UI.RequiredSkillText(e.id)
    if required then status = status .. "  -  " .. required end
    status = status .. (not hidden and DIFF_LABELS[e.difficulty] and ("  -  " .. L[DIFF_LABELS[e.difficulty]]) or "")
    -- The skill up chance in the recipe's difficulty color, as in the list; nothing once it is gray.
    local chance = e.learned and not hidden and FP.Recipes:SkillUpChance(e.id, skill)
    if chance and chance > 0 then
        status = status .. "  -  " .. RGBToColorCode(dc[1], dc[2], dc[3])
            .. L["Skill Up Chance: %d%%"]:format(math.floor(chance * 100 + 0.5)) .. "|r"
    end
    d.sub:SetText(status)
    -- The skill up strip, with what the quantity typed should give for a recipe that can be crafted.
    local strip = UI.SetSkillStrip(d.skillStrip, e.id, skill, e.learned and UI:GetCount() or nil, select(4, FP.RankInfo()))
    local above = strip and d.skillStrip or d.sub
    d.tools:SetPoint("TOPLEFT", above, "BOTTOMLEFT", 0, strip and -3 or -2) -- the source line follows the tools
    local tools = ToolsText(e.id)
    d.tools:SetText(tools)
    -- How far the text column ends above the icon's bottom edge: a one-line name with no skill strip and no tools.
    -- The Sources button starts that much lower, clear of the icon.
    local column = 2 + d.name:GetStringHeight() + 4 + d.sub:GetStringHeight() + (strip and 3 + d.skillStrip:GetHeight() + 3 or 2)
        + (tools ~= "" and d.tools:GetStringHeight() or 0)
    local drop = math.max(0, d.icon:GetHeight() - column)
    local sourceKnown, count = false, 0
    if not UI.ShowsSource(e) then
        d.source:SetText("")
        d.sourceHit:Hide()
    else
        local text
        text, sourceKnown, count = SourceSummary(e.id, true)
        d.source:SetText(text)
        local lit = sourceKnown or count > 0 -- gold for any source, also one no waypoint leads to (an item it comes out of)
        d.source:SetTextColor(lit and 1 or 0.6, lit and 0.82 or 0.6, lit and 0 or 0.6)
        d.sourceHit:Show()
    end
    -- The Sources button, for a recipe with any source: at the panel's left edge, under the icon, with the source
    -- line after it and centered on it. The cooldown line below stays in
    -- the text column, clear of the button.
    local sources = count > 0
    UI:SyncSources(sources and e.id or nil) -- an open Sources flyout follows the selected recipe
    d.sources:SetShown(sources)
    if sources then
        d.sources:SetLabel(L["Sources (%d)"]:format(count))
        d.sources:SetSelected(UI:SourcesRecipe() == e.id)
    end
    if sources then
        d.sources:SetPoint("TOPLEFT", d.tools, "BOTTOMLEFT", UI.SOURCES_LEFT, -UI.SOURCES_GAP - drop)
        local indent = UI.SOURCES_LEFT + d.sources:GetWidth() + 6
        local pad = (d.sources:GetHeight() - d.source:GetLineHeight()) / 2
        d.source:SetPoint("TOPLEFT", d.tools, "BOTTOMLEFT", indent, -UI.SOURCES_GAP - drop - pad)
        d.cooldown:SetPoint("TOPLEFT", d.source, "BOTTOMLEFT", -indent, -pad - 4)
    else
        d.source:SetPoint("TOPLEFT", d.tools, "BOTTOMLEFT", 0, -2)
        d.cooldown:SetPoint("TOPLEFT", d.source, "BOTTOMLEFT", 0, -4)
    end

    d.desc:SetText(UI.RecipeDescription(e.id) or "")
    d.cooldown:SetText(FP.Cooldowns:DetailText(e.id))
    d.fav.star:SetDesaturated(not e.favorite)
    d.fav.star:SetAlpha(e.favorite and 1 or 0.45)
    d.fav:SetShown(not FP:IsReadOnly())
    return sourceKnown
end

-- Why the craft buttons are off, or nil when crafting is possible.
local function CraftBlockReason(e, crafts)
    if FP:IsReadOnly() then
        local viewing = FP.AltProfs.viewing
        if viewing and viewing.dead then
            return UnitIsDeadOrGhost("player") and L["You can't craft while dead."] or L["Click the profession's tab to craft."]
        end
        return viewing and L["Log in on %s to craft this."]:format(viewing.owner) or L["You can't craft from another player's profession."]
    end
    if not e.learned then return L["You haven't learned this recipe."] end
    if InCombatLockdown() then return L["Cannot do that in combat."] end
    if FP.Cooldowns:IsOnCooldown(e.id) then return L["This recipe is on cooldown."] end
    -- An enchant needs no target, as in Blizzard's window: without one the cast gives a targeting cursor, which is how
    -- an item in the trade window's "Will not be traded" slot gets enchanted.
    if crafts < 1 then return L["Not enough materials in your bags."] end
    local missing = FP.Tools:Missing(e.id)
    if #missing > 0 then return L["Missing requirement: %s"]:format(table.concat(missing, ", ")) end
end

-- Walking up to a forge or anvil fires no event, so while the recipe page is open its requirements and cooldown are re-read every 0.75s, as Blizzard's page does.
function UI:PollStations()
    local d = self.frame and self.frame.detail
    local e = FP.selected and FP.Recipes.byID[FP.selected]
    if not (e and self.page == "recipes" and d.content:IsVisible()) then return end
    if ToolsText(e.id) ~= d.tools:GetText() or FP.Cooldowns:DetailText(e.id) ~= d.cooldown:GetText() then self:UpdateDetail() end
end

-- Status banner, tool requirements, craftable-count tiles and the cost estimate.
function UpdateDetailSummary(d, e, ev, one, count)
    local covered, inMail = ev.altsCover, ev.mailCovers
    local msg = ev.anyShort and (inMail and "Missing materials are waiting in the mailbox"
        or covered and "Missing materials are available on other characters" or "Items missing - queue it to put them on the shopping list")
        or BANNER_MSGS[ev.status] or nil
    local c = inMail and UI.MAIL_COLOR or covered and UI.ALT_COLOR or STATUS_COLORS[ev.status]
    -- Short only of things you can craft: say so, in place of the missing-items prompt.
    local chain = ev.anyShort and not covered and not inMail and e.learned and not FP:IsReadOnly() and FP.Chain:Describe(e.id, count)
    if chain then c = UI.CHAIN_COLOR end
    d.banner:SetText(chain or (msg and L[msg]) or "")
    d.banner:SetTextColor(c[1], c[2], c[3])
    -- With alts counting toward planning there is nothing left to buy.
    d.bannerBtn:SetShown(ev.anyShort and not chain and not inMail and not (covered and FP.Planner:Applies()))

    local hasReagents = ev.status ~= "none"
    SetTile(d.statBags, one.craftBags, "%d", hasReagents, STATUS_COLORS.full)
    SetTile(d.statBank, one.craftTotal - one.craftBags, "+%d", hasReagents, STATUS_COLORS.bank)
    d.statAlts.ev = one
    SetTile(d.statAlts, (one.craftWithAlts or one.craftTotal) - one.craftTotal, "+%d", hasReagents and FP.Planner:Mode() ~= "never", UI.ALT_COLOR)

    local totalCost, priced, unpriced = FP.Prices:CraftCost(ev.reagents)
    d.costInfo = #ev.reagents > 0 and { reagents = ev.reagents, count = count, total = totalCost, priced = priced } or nil
    if #ev.reagents == 0 then
        d.cost:SetText(L["No reagents to price."])
    elseif priced == 0 then
        d.cost:SetText(L["Cost unavailable: no known prices."])
    else
        local costText = L["Cost to Craft x%d: %s"]:format(count, FP.Prices:Format(totalCost))
        if unpriced > 0 then costText = costText .. "  -  " .. L["%d reagent prices unavailable."]:format(unpriced) end
        d.cost:SetText(costText)
    end
    UpdateProfit(d, e, ev, count, totalCost, priced, unpriced)
end

-- The action buttons' labels and spacing, shorter while the panel is narrow; d.actions is what UpdateDetailActions
-- last set: the recipe's craft verbs.
local function LayoutActions(d)
    local a = d.actions
    -- The game names some crafts after what they do ("Transmute", "Prospect"); the recipe info carries that verb.
    local verb = a.verb
    SetButtonLabel(d.craft, verb or L["Craft"], 90)
    SetButtonLabel(d.craftAll, a.allVerb or (verb and L["%s All"]:format(verb)) or L["Craft All"], 90)
    local compactActions = d.content:GetWidth() < 500
    local queueLabel = a.queueFor and L["Queue for %s"]:format(a.queueFor)
        or verb and L["Queue %s"]:format(verb) or (compactActions and L["Queue"] or L["Add to Queue"])
    SetButtonLabel(d.addQueue, queueLabel, compactActions and 80 or 110)
    if compactActions then d.addQueue:SetWidth(math.min(d.addQueue:GetWidth(), 120)) end
    SetButtonLabel(d.queueAll, L["Queue All"], compactActions and 80 or 90)
    SetButtonLabel(d.shop, L["Shop for Reagents"], compactActions and 80 or 120)
    d.addQueue:ClearAllPoints()
    d.queueAll:ClearAllPoints()
    d.addQueue:SetPoint("BOTTOMLEFT", 12, 46)
    d.queueAll:SetPoint("LEFT", d.addQueue, "RIGHT", compactActions and 4 or 6, 0)
    if d.forQueuesInfo then
        SetButtonLabel(d.forQueues, L["Queue Needed (%d)"]:format(math.min(999, d.forQueuesInfo.crafts)), compactActions and 80 or 90)
    end
    d.forQueues:ClearAllPoints()
    d.forQueues:SetPoint("LEFT", d.queueAll:IsShown() and d.queueAll or d.addQueue, "RIGHT", compactActions and 4 or 6, 0)
    -- Add to Route closes the row, after whichever of them is the last one shown.
    SetButtonLabel(d.addRoute, L["Add to Route"], compactActions and 80 or 100)
    d.addRoute:ClearAllPoints()
    d.addRoute:SetPoint("LEFT", d.forQueues:IsShown() and d.forQueues or d.queueAll:IsShown() and d.queueAll or d.addQueue, "RIGHT",
        compactActions and 4 or 6, 0)
end

-- What Queue Needed queues: the crafts that make what the queues still need of the recipe's item, from the
-- shopping list's queue part, less what is already held (Shop:QueueMissing). Nil when they need none of it.
local function ForQueues(e)
    local itemID = FP.Recipes:OutputItemID(e.id)
    local need = itemID and FP.Shop:QueueMissing(itemID) or 0
    if need == 0 then return end
    local yield = FP.Recipes:OutputQuantity(e.id)
    return { itemID = itemID, need = need, yield = yield, crafts = math.ceil(need / yield) }
end

-- Track button, enchant target, and the state and labels of the craft buttons.
function UpdateDetailActions(d, e, ev, one, count, sourceKnown)
    local linked = FP:IsReadOnly()
    local tracked = false
    if e.learned and not linked then tracked = C_TradeSkillUI.IsRecipeTracked(e.id, false) and true or false end
    -- The track check box: a learned recipe's reagents in the objective tracker, or for one that isn't learned our
    -- waypoint to where it is learned, which needs a known source and a navigator addon.
    local canTrack = e.learned or (sourceKnown and FP.Waypoint:NavAvailable())
    d.track.label:SetText(e.learned and L["Track Recipe"] or L["Track Location"])
    d.track:SetChecked(e.learned and tracked or not e.learned and FP.Waypoint:ActiveRecipe() == e.id)
    d.track:SetEnabled(canTrack and true or false)
    d.track.label:SetAlpha(canTrack and 1 or 0.4)

    local enchant = FP.Recipes:IsEnchant(e.id)
    local targeted = enchant and not linked -- nothing can be enchanted from someone else's profession
    local target = targeted and UI.CurrentTarget(e.id)
    d.target:SetShown(targeted)
    d.targetTitle:SetShown(targeted)
    d.targetName:SetShown(targeted)
    if targeted then
        d.target.icon:SetTexture(target and target:GetItemIcon() or nil)
        d.target.plus:SetShown(not target)
        local name = target and (target:GetItemLink() or target:GetItemName())
        d.targetName:SetText(name or L["Click to choose"])
        d.targetName:SetTextColor(target and 1 or 0.6, target and 1 or 0.6, target and 1 or 0.6)
    end
    d.craftBlock = CraftBlockReason(e, one.craftBags)
    local canCraft = d.craftBlock == nil
    d.craft:SetActive(canCraft)
    d.craftAll:SetActive(canCraft)
    d.queueAllCount = e.learned and not linked and FP.Queue:RoomFor(e.id) or 0
    d.queueAll:SetActive(d.queueAllCount > 0)
    d.enchantBtn:SetActive(canCraft)
    -- Another player's or character's profession can't be crafted or tracked from here, so those buttons give way to a
    -- line saying why. One of your other characters' learned recipes can still be queued for that character, with a
    -- quantity. An enchant keeps the quantity and Queue, to plan and shop for its materials; Enchant takes the craft
    -- buttons' place.
    local viewing = FP.AltProfs.viewing
    local queueFor = viewing and e.learned
    local plain = not enchant and not linked
    local canQueue = not linked or queueFor
    -- A recipe that can't be queued can still be shopped for: Shop for Reagents takes Queue's place, with the quantity.
    local canShop = not canQueue and #ev.reagents > 0
    d.shopReagents = canShop and ev.reagents or nil
    d.shopFor = canShop and viewing and viewing.owner:match("^%S+") or nil
    for _, w in ipairs({ d.craft, d.craftAll, d.queueAll }) do w:SetShown(plain) end
    for _, w in ipairs({ d.qtyLabel, d.qty, d.qty.minus, d.qty.plus }) do w:SetShown(canQueue or canShop) end
    d.addQueue:SetShown(canQueue)
    d.addQueue:SetActive(canQueue)
    d.shop:SetShown(canShop)
    d.forQueuesInfo = canQueue and ForQueues(e) or nil
    d.forQueues:SetShown(d.forQueuesInfo ~= nil)
    d.enchantBtn:SetShown(enchant and not linked)
    -- Add to Route: for a profession of this character's that has a route, grayed for a recipe it can't take.
    local routeWho, canRoute = nil, false
    if not linked then routeWho, canRoute = FP.GuidePanel:AddState(e.id) end
    d.addRoute:SetShown(routeWho ~= nil)
    d.addRoute:SetActive(canRoute)
    d.track:SetShown(not linked)
    d.readOnly:SetShown(linked)
    d.readOnly:ClearAllPoints()
    if queueFor or canShop then d.readOnly:SetPoint("LEFT", d.qty.plus, "RIGHT", 12, 0) else d.readOnly:SetPoint("BOTTOMLEFT", 12, 23) end
    UI:UpdateSearchButton() -- sets the line's right edge, clear of the button
    if linked then d.readOnly:SetText(d.craftBlock) end

    local a = d.actions or {}
    d.actions = a
    a.verb, a.allVerb = e.verb, e.allVerb
    a.queueFor = queueFor and viewing.owner:match("^%S+") or nil -- first name only, to keep the button short
    LayoutActions(d)
end

-- Only what follows the panel's size, from what UpdateDetail last showed. Runs on its own while the window is
-- being resized, when the recipe and its materials haven't changed.
function UI:LayoutDetail()
    local d = self.frame.detail
    if not d.content:IsShown() then return end
    LayoutTiles(d)
    FitName(d)
    LayoutReagentCards(d, d.cardCount, d.cardTargeted)
    LayoutActions(d)
end
