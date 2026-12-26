local _, FP = ...
local L = FP.L
local R = { list = {}, byID = {}, categories = {} }
FP.Recipes = R

-- The open profession's recipes (or another character's saved ones): the list and its categories, favourites, what
-- each makes and needs, whether its materials are at hand, and the recipe list's search, filters and sorting.

local BASIC = Enum.CraftingReagentType.Basic
local evalCache = {}
local stockCache = {} -- [recipe ID] = { crafts, main, some } (R:Stock), dropped with evalCache
local outputIDs = {} -- [recipe ID] = the item it makes, once known: it never changes
local floor, min, max, huge = math.floor, math.min, math.max, math.huge

-- Rebuild the recipe list for the currently open profession, or for the other character's profession being viewed.
function R:Reload()
    wipe(self.list)
    wipe(self.byID)
    local viewing = FP.AltProfs.viewing
    if viewing then return self:LoadAlt(viewing) end
    local ids = C_TradeSkillUI.GetAllRecipeIDs() or {}
    local linked = FP:IsReadOnly() -- your favorites don't apply to another player's recipes
    for _, id in ipairs(ids) do
        local info = C_TradeSkillUI.GetRecipeInfo(id)
        if info and info.name and not FP.RecipeOtherFaction(id) then
            local e = { id = id, name = info.name, icon = info.icon, learned = info.learned,
                difficulty = info.relativeDifficulty, categoryID = info.categoryID,
                verb = info.abilityVerb or info.alternateVerb, allVerb = info.abilityAllVerb,
                favorite = not linked and self:IsFavorite(id) }
            self.byID[id] = e
            self.list[#self.list + 1] = e
        end
    end
    self:LoadCategories()
    table.sort(self.list, function(a, b)
        if a.learned ~= b.learned then return a.learned and true or false end
        return a.name < b.name
    end)
    self:ResetEvalCache()
end

function R:ResetEvalCache()
    wipe(evalCache)
    wipe(stockCache)
end

-- Whose materials the recipes are counted against: the viewed character's key (Alts/AltProfessions.lua), or nil for
-- the current character.
function R:Crafter()
    local viewing = FP.AltProfs.viewing
    return viewing and viewing.key
end

-- A recipe's difficulty (0 orange, 1 yellow, 2 green, 3 gray) at `skill`, from the game data; green starts halfway
-- between yellow and gray. Nil when the data has no thresholds for it.
local function Difficulty(recipeID, skill)
    local yellow, gray = FP.RecipeYellow[recipeID], FP.RecipeGray[recipeID]
    if not yellow then return end
    if skill < yellow then return 0 end
    if skill < (yellow + gray) / 2 then return 1 end
    if skill < gray then return 2 end
    return 3
end

-- Builds the list from saved data for another character's profession (Alts/AltProfessions.lua): every recipe of the
-- profession from the game data, learned as that character last recorded, in the category tree kept from the last
-- time any character opened the profession. Recipes without a saved category are listed without one.
function R:LoadAlt(viewing)
    local line = viewing.skillLine
    local known = FP.db.characters[viewing.key].known
    local learned = {}
    for id in ((known and known[line]) or ""):gmatch("%d+") do learned[tonumber(id)] = true end
    local otherSide = FP.Alts:IsOtherFaction(FP.db.characters[viewing.key])
    local data = FP.db.professionData[line]
    local categoryOf = {}
    for id, cat in ((data and data.recipeCategory) or ""):gmatch("(%d+),(%d+)") do categoryOf[tonumber(id)] = tonumber(cat) end

    for _, id in ipairs(FP.LineRecipes(line)) do
        local info = C_TradeSkillUI.GetRecipeInfo(id)
        local name = info and info.name or C_Spell.GetSpellName(id)
        if name and not FP.RecipeOtherFaction(id, otherSide) then
            local made = FP.RecipeOutputs[id]
            local e = { id = id, name = name, learned = learned[id] == true,
                icon = info and info.icon or made and C_Item.GetItemIconByID(made) or C_Spell.GetSpellTexture(id),
                difficulty = Difficulty(id, viewing.rank), categoryID = categoryOf[id],
                verb = info and (info.abilityVerb or info.alternateVerb), allVerb = info and info.abilityAllVerb, favorite = false }
            self.byID[id] = e
            self.list[#self.list + 1] = e
        end
    end

    wipe(self.categories)
    for id, c in pairs((data and data.categories) or {}) do
        self.categories[id] = { id = id, name = c.name, parent = c.parent, order = c.order }
    end
    table.sort(self.list, function(a, b)
        if a.learned ~= b.learned then return a.learned end
        return a.name < b.name
    end)
    self:ResetEvalCache()
end

-- Favorites are the game's own, shared with Blizzard's window.
function R:IsFavorite(recipeID)
    return C_TradeSkillUI.IsRecipeFavorite(recipeID) and true or false
end

function R:SetFavorite(recipeID, on)
    C_TradeSkillUI.SetRecipeFavorite(recipeID, on)
    local e = self.byID[recipeID]
    if e then e.favorite = on and true or false end
end

-- What the game's schematic says about a recipe, read once since it never changes:
-- { type, min, max (items made per craft), outputItemID, reagents = { { itemID, qty } } (basic reagents only) }.
-- Nil, and not stored, while the game has no schematic for it yet.
local schematics = {}
local function Schematic(recipeID)
    local s = schematics[recipeID]
    if s then return s end
    local ok, schematic = pcall(C_TradeSkillUI.GetRecipeSchematic, recipeID, false)
    if not (ok and schematic) then return end
    local reagents = {}
    for _, slot in ipairs(schematic.reagentSlotSchematics or {}) do
        local reagent = slot.reagentType == BASIC and slot.reagents and slot.reagents[1]
        if reagent and reagent.itemID then reagents[#reagents + 1] = { itemID = reagent.itemID, qty = max(1, slot.quantityRequired or 1) } end
    end
    s = { type = schematic.recipeType, min = schematic.quantityMin, max = schematic.quantityMax,
        outputItemID = schematic.outputItemID, reagents = reagents }
    schematics[recipeID] = s
    return s
end

-- The recipe's Enum.TradeskillRecipeType, or nil until its schematic has loaded.
local function RecipeType(recipeID)
    local s = Schematic(recipeID)
    return s and s.type
end

-- True for enchanting recipes, which are crafted onto a chosen item instead of producing one.
function R:IsEnchant(recipeID)
    return RecipeType(recipeID) == Enum.TradeskillRecipeType.Enchant
end

-- The open profession's trade categories (the same tree Blizzard's window shows), found by walking up
-- from each recipe's category, so it doesn't depend on the client's category-listing call.
function R:LoadCategories()
    local T = C_TradeSkillUI
    wipe(self.categories)
    local order = {}
    for i, id in ipairs({ T.GetCategories() }) do order[id] = i end
    local function Add(id)
        while id and id ~= 0 and not self.categories[id] do
            local ok, info = pcall(T.GetCategoryInfo, id)
            if not (ok and type(info) == "table" and info.name) then return end
            local parent = info.parentCategoryID
            self.categories[id] = { id = id, name = info.name, order = order[id] or (1000 + id),
                parent = (parent and parent ~= 0) and parent or nil }
            id = parent
        end
    end
    for _, e in ipairs(self.list) do Add(e.categoryID) end
end

-- Splits the category table into root categories and a parent-to-children map, both in game order.
local function BuildTree(cats)
    local roots, children = {}, {}
    for _, c in pairs(cats) do
        if c.parent and cats[c.parent] then
            children[c.parent] = children[c.parent] or {}
            table.insert(children[c.parent], c)
        else
            roots[#roots + 1] = c
        end
    end
    local byOrder = function(a, b) return a.order < b.order end
    table.sort(roots, byOrder)
    for _, list in pairs(children) do table.sort(list, byOrder) end
    return roots, children
end

-- Category names for the filter, depth-first, as { name, depth }; names repeated under several parents are merged.
function R:CategoryNames()
    local roots, children = BuildTree(self.categories)
    local out, seen = {}, {}
    local function Walk(c, depth)
        if not seen[c.name] then
            seen[c.name] = true
            out[#out + 1] = { name = c.name, depth = depth }
        end
        for _, child in ipairs(children[c.id] or {}) do Walk(child, depth + 1) end
    end
    for _, root in ipairs(roots) do Walk(root, 0) end
    return out
end

-- True when the recipe sits in a category called `name`, or below one.
function R:InCategoryNamed(e, name)
    local c = self.categories[e.categoryID]
    while c do
        if c.name == name then return true end
        c = c.parent and self.categories[c.parent]
    end
    return false
end

---@class FPDisplayItem
---@field recipe table?
---@field category table?
---@field depth integer
---@field count any set on category headers
---@field open any set on category headers

-- Flattens recipes into category headers and recipe rows: { category, depth, count, open } or { recipe, depth }.
-- `collapsed` maps categoryID to true; `expandAll` ignores it (used while searching).
---@return FPDisplayItem[]
function R:BuildDisplay(recipes, collapsed, expandAll, showCategories, favoritesOnly)
    local cats = self.categories
    if showCategories == false then
        local out = {}
        for _, e in ipairs(recipes) do out[#out + 1] = { recipe = e, depth = 0 } end
        return out
    end
    -- Favorites come first as their own group; those recipes also stay in their normal categories.
    local out, favorites = {}, {}
    for _, e in ipairs(recipes) do
        if e.favorite and not favoritesOnly then favorites[#favorites + 1] = e end
    end
    if #favorites > 0 then
        local open = expandAll or not collapsed.favorites
        out[#out + 1] = { category = { id = "favorites", name = L["Favorites"] }, depth = 0, count = #favorites, open = open }
        if open then
            for _, e in ipairs(favorites) do out[#out + 1] = { recipe = e, depth = 1 } end
        end
    end
    if not next(cats) then
        for _, e in ipairs(recipes) do out[#out + 1] = { recipe = e, depth = 0 } end
        return out
    end
    local direct, uncategorized = {}, {}
    for _, e in ipairs(recipes) do
        local c = cats[e.categoryID]
        if c then
            direct[c.id] = direct[c.id] or {}
            table.insert(direct[c.id], e)
        else
            uncategorized[#uncategorized + 1] = e
        end
    end
    local roots, children = BuildTree(cats)
    local counts = {}
    local function Count(c)
        local n = direct[c.id] and #direct[c.id] or 0
        for _, child in ipairs(children[c.id] or {}) do n = n + Count(child) end
        counts[c.id] = n
        return n
    end
    for _, c in ipairs(roots) do Count(c) end

    local function Emit(c, depth)
        if (counts[c.id] or 0) == 0 then return end
        local open = expandAll or not collapsed[c.id]
        out[#out + 1] = { category = c, depth = depth, count = counts[c.id], open = open }
        if not open then return end
        for _, e in ipairs(direct[c.id] or {}) do out[#out + 1] = { recipe = e, depth = depth + 1 } end
        for _, child in ipairs(children[c.id] or {}) do Emit(child, depth + 1) end
    end
    for _, c in ipairs(roots) do Emit(c, 0) end
    for _, e in ipairs(uncategorized) do out[#out + 1] = { recipe = e, depth = 0 } end
    return out
end

-- Working Overtime, a node of the Legacy professions talent tree: each point adds 4 percentage points to every
-- skill up chance. The tree is the game's own constant.
local OVERTIME_NODE, OVERTIME_PER_POINT = 110290, 0.04
local overtimeBonus -- nil until the talent config can be read

-- The chance bonus the open character's talents give (0 to 0.2), cached until the talents change.
function R:SkillUpBonus()
    local viewing = FP.AltProfs.viewing
    if viewing then return viewing.bonus end -- that character's own bonus, as last recorded
    return self:OwnSkillUpBonus()
end

-- The current character's own talent bonus, whoever's profession the main window shows.
function R:OwnSkillUpBonus()
    if overtimeBonus then return overtimeBonus end
    local configID = C_Traits.GetConfigIDByTreeID(Constants.LegacyConsts.LEGACY_TREE_PROFESSIONS_ID)
    if not configID then return 0 end -- not loaded yet; ask again next time
    local info = C_Traits.GetNodeInfo(configID, OVERTIME_NODE)
    local rank = info and tonumber(info.activeRank or info.currentRank) or 0
    overtimeBonus = min(max(rank, 0), info and info.maxRanks or 5) * OVERTIME_PER_POINT
    return overtimeBonus
end

local function TalentsChanged(self)
    overtimeBonus = nil
    self.UI:QueueRefresh()
end
FP:RegisterEvent("TRAIT_CONFIG_UPDATED", TalentsChanged)
FP:RegisterEvent("TRAIT_NODE_CHANGED", TalentsChanged)

-- Whether a profession at `rank` shows no skill up colors, chances or counts: at 300, Forever's top, with Options,
-- General, Hide Skill Ups at 300 on. Recipe names are then white, in the list, the recipe panel and the queue.
function R:SkillUpsHidden(rank) return FP.db.hideSkillUpsAtMax and (rank or 0) >= FP.MAX_SKILL end

-- Chance (0 to 1) that a craft at `skill` gives a skill up: certain below yellow, falling in a line to nothing at gray,
-- plus the talent bonus between the two (`bonus`, or the shown profession's). Nil when the recipe has no thresholds in
-- the data.
function R:SkillUpChance(recipeID, skill, bonus)
    local yellow, gray = FP.RecipeYellow[recipeID], FP.RecipeGray[recipeID]
    if not yellow then return end
    if skill < yellow then return 1 end
    if skill >= gray then return 0 end
    return min(1, (gray - skill) / (gray - yellow) + (bonus or self:SkillUpBonus()))
end

-- The skill `crafts` crafts of the recipe should take `skill` to: each craft adds its chance, the expected gain, up
-- to the rank's `cap` (0 or nil for none). `bonus` as in SkillUpChance. The recipe must have thresholds in the data.
function R:SkillAfter(recipeID, skill, crafts, cap, bonus)
    cap = cap and cap > 0 and cap or huge
    for _ = 1, crafts do
        if skill >= cap then break end
        skill = min(cap, skill + self:SkillUpChance(recipeID, skill, bonus))
    end
    return skill
end

-- The recipe's difficulty (0 orange to 3 gray) at `skill`; nil without thresholds in the data.
function R:DifficultyAt(recipeID, skill) return Difficulty(recipeID, skill) end

-- The next, easier difficulty the recipe turns after `skill`, and the skill it turns at; nil once gray or without data.
function R:NextDifficulty(recipeID, skill)
    local yellow, gray = FP.RecipeYellow[recipeID], FP.RecipeGray[recipeID]
    if not yellow then return end
    local green = math.ceil((yellow + gray) / 2)
    if skill < yellow then return 1, yellow end
    if skill < green then return 2, green end
    if skill < gray then return 3, gray end
end

-- Items one craft of the recipe makes: the fewest and the most.
function R:OutputQuantity(recipeID)
    local s = Schematic(recipeID)
    local lo, hi = s and s.min, s and s.max
    if lo and hi and lo > 0 then return lo, hi end
    return 1, 1
end

-- What the recipe makes: { itemID, hyperlink... } as the game gives it. The game gives nothing for a recipe this
-- character hasn't learned, so then it comes from the recipe data.
function R:OutputInfo(recipeID)
    local T = C_TradeSkillUI
    local ok, output = pcall(T.GetRecipeOutputItemData, recipeID)
    if ok and output then return output end
    local s = Schematic(recipeID)
    if s and s.outputItemID then return { itemID = s.outputItemID } end
    local made = FP.RecipeOutputs[recipeID]
    if made then return { itemID = made } end
end

function R:OutputItemID(recipeID)
    local id = outputIDs[recipeID]
    if id then return id end
    local output = self:OutputInfo(recipeID)
    if not output then return end
    id = output.itemID or (output.hyperlink and C_Item.GetItemInfoInstant(output.hyperlink))
    outputIDs[recipeID] = id
    return id
end

-- Basic reagents only: { itemID, qty }.
function R:GetReagents(recipeID)
    local s = Schematic(recipeID)
    return s and s.reagents or {}
end

-- Material evaluation for `count` crafts.
-- status: full (bags suffice), bank (complete only with bank), partial, missing, none.
function R:Evaluate(recipeID, count)
    count = count or 1
    if count == 1 and evalCache[recipeID] then return evalCache[recipeID] end
    local reagents = self:GetReagents(recipeID)
    local ev = { reagents = {}, count = count, craftBags = 0, craftTotal = 0, haveAny = false, satisfied = 0, anyShort = false }
    local cb, ct = huge, huge
    local crafter = self:Crafter()
    for i, r in ipairs(reagents) do
        local bags, bank, total = FP.Planner:Holding(crafter, r.itemID)
        local need = r.qty * count
        local short = max(0, need - total)
        ev.reagents[i] = { itemID = r.itemID, qty = r.qty, need = need, bags = bags, bank = bank, total = total, short = short }
        -- Whole crafts only: partial stacks never count toward an extra craft.
        cb = min(cb, floor(bags / r.qty))
        ct = min(ct, floor(total / r.qty))
        if total > 0 then ev.haveAny = true end
        if short == 0 then ev.satisfied = ev.satisfied + 1 else ev.anyShort = true end
    end
    if #reagents == 0 then
        ev.status = "none"
    else
        ev.craftBags, ev.craftTotal = cb, ct
        if cb >= count then ev.status = "full"
        elseif ct >= count then ev.status = "bank"
        elseif ev.haveAny then ev.status = "partial"
        else ev.status = "missing" end
    end
    if count == 1 then evalCache[recipeID] = ev end
    return ev
end

-- Adds what other characters could contribute, from the shared transfer plan; the detail panel only, since the
-- recipe list never needs it. craftBags and craftTotal stay current-character values.
--   ev.craftWithAlts: whole crafts with current stock plus enabled alts (never below craftTotal)
--   ev.plan: allocation for the requested count; ev.planMax: allocation for craftWithAlts crafts
--   ev.altsCover: every shortage of the requested count can be met from alts
--   ev.mailCovers: every shortage of the requested count is waiting in the crafter's mailbox
--   reagent.mail: how many of it wait there
--   reagent.alts / totalWithAlts / shortAfterAlts / shortage / plan: that reagent's slice of ev.plan
function R:EvaluateAlts(ev)
    local P = FP.Planner
    if ev.altsVersion == P:Version() then return ev end
    ev.altsVersion = P:Version()
    ev.craftWithAlts, ev.plan, ev.planMax, ev.altsCover, ev.mailCovers = ev.craftTotal, nil, nil, false, false
    if #ev.reagents == 0 then return ev end
    local crafter = self:Crafter()
    ev.plan = P:Plan(ev.reagents, crafter)
    local mailCovers = true
    for _, r in ipairs(ev.reagents) do
        local it = ev.plan.byItem[r.itemID]
        r.plan, r.alts, r.totalWithAlts = it, it.altAvailable, r.total + it.altAvailable
        r.shortAfterAlts, r.shortage, r.mail = it.stillMissing, it.shortage, it.mail
        if it.localShort > 0 then mailCovers = false end
    end
    ev.mailCovers = ev.anyShort and mailCovers
    ev.altsCover = ev.anyShort and not ev.mailCovers and ev.plan.totals.covered and P:Mode() ~= "never"
    if P:Mode() == "never" then return ev end
    ev.craftWithAlts = max(ev.craftTotal, P:MaxCrafts(ev.reagents, crafter))
    if ev.craftWithAlts > ev.craftTotal then
        local reqs = {}
        for i, r in ipairs(ev.reagents) do reqs[i] = { itemID = r.itemID, need = r.qty * ev.craftWithAlts } end
        ev.planMax = P:Plan(reqs, crafter)
    end
    return ev
end

-- What the Materials filter and the craftable sort go by, from the stock the Craftable column counts (bags, bank and
-- enabled alts, Planner:Available): whole crafts, whether every reagent no vendor sells is there for one craft (a
-- recipe made only of vendor reagents passes), and whether any reagent is held at all. Only a reagent a vendor sells
-- without a limit counts as one (W:SoldWithoutLimit): not raw fish from a fishing supplier. Not kept with the evaluation:
-- the vendors known change as merchants are opened and Questie loads. Kept until the next full refresh instead: the
-- Materials filter and the craftable sort both ask, for every recipe.
function R:Stock(recipeID)
    local kept = stockCache[recipeID]
    if kept then return kept[1], kept[2], kept[3] end
    local reagents = self:GetReagents(recipeID)
    if #reagents == 0 then return 0, false, false end
    local P, crafter = FP.Planner, self:Crafter()
    local crafts, main, some = huge, true, false
    for _, r in ipairs(reagents) do
        local have = P:Available(r.itemID, crafter)
        crafts = min(crafts, floor(have / r.qty))
        if have > 0 then some = true end
        if have < r.qty and not FP.Waypoint:SoldWithoutLimit(r.itemID) then main = false end
    end
    stockCache[recipeID] = { crafts, main, some }
    return crafts, main, some
end

-- The Materials filter's choices (FP.db.matsFilter).
local function PassesMats(self, e, mats)
    if mats == "any" then return true end
    local crafts, main, some = self:Stock(e.id)
    if mats == "ready" then return crafts >= 1 end
    if mats == "main" then return main end
    return some
end

-- Lowercased recipe and reagent names in one string, so a search is one find per recipe. Rebuilt until every
-- reagent name has loaded.
local function SearchText(self, e)
    if e.searchDone then return e.searchText end
    local reagents = self:GetReagents(e.id)
    e.nameLower = e.nameLower or strlower(e.name)
    local parts, done = { e.nameLower }, #reagents > 0
    for _, r in ipairs(reagents) do
        local n = C_Item.GetItemNameByID(r.itemID)
        if n then parts[#parts + 1] = strlower(n) else done = false end
    end
    e.searchText, e.searchDone = table.concat(parts, "\n"), done
    return e.searchText
end

-- The words of a search, lowercased: what spaces and punctuation set apart, so "enchant bracer minor" finds
-- Enchant Bracer - Minor Deflect.
function R.SearchWords(search)
    local words = {}
    for word in strlower(search):gmatch("[^%s%p]+") do words[#words + 1] = word end
    return words
end

-- How many letters of a typed word may be wrong, missing, extra or swapped with the next: none in a short word,
-- which would match half the list.
local function Typos(word)
    return #word >= 8 and 2 or #word >= 4 and 1 or 0
end

-- Whether `typed` is the start of `word` but for at most `typos` such slips, so a word half typed matches as one
-- typed whole does. Compared by byte: a letter of several bytes counts as that many.
local prev2, prev, row = {}, {}, {}
local function NearStart(typed, word, typos)
    local n, m = #typed, math.min(#word, #typed + typos) -- more of the word than that can't be within reach
    if m < n - typos then return false end
    for j = 0, m do prev[j] = j end
    for i = 1, n do
        local a, best = typed:byte(i), i
        row[0] = i
        for j = 1, m do
            local b = word:byte(j)
            local d = math.min(prev[j] + 1, row[j - 1] + 1, prev[j - 1] + (a == b and 0 or 1))
            if i > 1 and j > 1 and a == word:byte(j - 1) and b == typed:byte(i - 1) then
                d = math.min(d, prev2[j - 2] + 1) -- two letters swapped
            end
            row[j] = d
            if d < best then best = d end
        end
        if best > typos then return false end
        prev2, prev, row = prev, row, prev2
    end
    for j = 0, m do
        if prev[j] <= typos then return true end
    end
    return false
end

-- Whether lowercased `text` has every one of the words, in any order. `loose`: a word that isn't there also counts
-- when one of the text's words starts nearly as it is spelled.
function R.HasWords(text, words, loose)
    local parts
    for _, word in ipairs(words) do
        if not strfind(text, word, 1, true) then
            local typos = loose and Typos(word) or 0
            if typos == 0 then return false end
            parts = parts or R.SearchWords(text)
            local near = false
            for _, part in ipairs(parts) do
                if NearStart(word, part, typos) then near = true break end
            end
            if not near then return false end
        end
    end
    return true
end

-- A search matches when each of its words is in the recipe name or one of its reagent names (names that haven't
-- loaded yet are skipped).
local function MatchesSearch(self, e, words, loose)
    return R.HasWords(SearchText(self, e), words, loose)
end

-- Sort keys: lower sorts first, compared in order; ties fall back on the name.
-- craftable: crafts from bags, then with the bank, then with enabled alts, then recipes short of vendor reagents only,
-- then reagents already held in full.
-- chance: highest skill up chance first at the open profession's skill, then recipes with no data, then unlearned ones.
-- ilevel: gear (weapons and armor) by highest item level first, then everything else; unlearned ones after. Gear the
-- game hasn't loaded yet sorts with everything else until it arrives (FP.ItemName asks for it and redraws).
local function SortValue(self, e, key, skill)
    if key == "ilevel" then
        local itemID = self:OutputItemID(e.id)
        local classID = itemID and select(6, C_Item.GetItemInfoInstant(itemID))
        if classID ~= Enum.ItemClass.Weapon and classID ~= Enum.ItemClass.Armor then return e.learned and 0 or 1, 1, 0 end
        local level = select(4, C_Item.GetItemInfo(itemID))
        if not level then FP.ItemName(itemID) return e.learned and 0 or 1, 1, 0 end
        return e.learned and 0 or 1, 0, -level
    end
    if key == "difficulty" then return e.learned and (e.difficulty or 9) or 10 end
    if key == "craftable" then
        local ev = self:Evaluate(e.id)
        local crafts, main = self:Stock(e.id)
        return -ev.craftBags, -ev.craftTotal, -max(ev.craftTotal, crafts), main and 0 or 1, -ev.satisfied
    end
    if key == "chance" then
        if not e.learned then return 3 end
        local chance = self:SkillUpChance(e.id, skill)
        return chance and -chance or 2
    end
    if key == "profit" then
        local profit = FP.Prices:RecipeProfit(e.id)
        return profit and -profit or huge
    end
    if key == "sale" then
        local sale = FP.Prices:RecipeSale(e.id)
        return sale and -sale or huge
    end
    return e.learned and 0 or 1
end

-- Sorts that need Auction prices; without Auctionator they sort by name.
R.PRICE_SORTS = { profit = true, sale = true }

-- o: search, categoryName, known (learned|all|unlearned), mats (any|ready|main|some), skillUp (any|can: no gray
-- recipes|high: orange and yellow only), favoritesOnly, sortKey (name|difficulty|chance|craftable|profit|sale|ilevel),
-- sortDesc, skill (the open profession's skill, for the chance sort). A search that finds nothing as typed is run
-- again allowing for typos.
function R:GetFiltered(o)
    local out = {}
    local words = R.SearchWords(o.search or "")
    for pass = 1, 2 do
        for _, e in ipairs(self.list) do
            if (o.known == "all" or (o.known == "unlearned") == not e.learned)
                and (not o.categoryName or self:InCategoryNamed(e, o.categoryName))
                and MatchesSearch(self, e, words, pass == 2)
                and (o.skillUp ~= "high" or (e.learned and e.difficulty ~= nil and e.difficulty <= 1))
                and (o.skillUp ~= "can" or e.difficulty ~= 3)
                and (not o.favoritesOnly or e.favorite)
                and PassesMats(self, e, o.mats) then
                out[#out + 1] = e
            end
        end
        if #out > 0 or #words == 0 then break end
    end
    local key = o.sortKey or "name"
    if R.PRICE_SORTS[key] and not FP.Prices:Available() then key = "name" end
    if key ~= "name" or o.sortDesc then
        local keys = {}
        for _, e in ipairs(out) do keys[e] = { SortValue(self, e, key, o.skill) } end
        table.sort(out, function(a, b)
            if o.sortDesc then a, b = b, a end
            local va, vb = keys[a], keys[b]
            for i = 1, #va do
                if va[i] ~= vb[i] then return va[i] < vb[i] end
            end
            return a.name < b.name
        end)
    end
    return out
end
