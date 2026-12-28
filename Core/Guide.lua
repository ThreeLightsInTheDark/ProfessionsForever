local _, FP = ...

-- The leveling route of a profession, calculated from the recipe data: which recipe to craft over which stretch of
-- skill, the parts to make on the way, and where each rank is trained. No frames and no saved data.
local Guide = {}
FP.Guide = Guide

local MAX_SKILL = FP.MAX_SKILL
-- The skill a rank opens at, and the character level it asks (the owner's table, 2026-11-27): crafting professions
-- and Fishing, then gathering ones, then Cooking and First Aid.
local RANKS = { { cap = 75, skill = 1 }, { cap = 150, skill = 50 }, { cap = 225, skill = 125 }, { cap = 300, skill = 200 } }
local CRAFTING_LEVELS, GATHERING_LEVELS, SECONDARY_LEVELS = { 0, 10, 20, 35 }, { 0, 0, 10, 25 }, { 0, 0, 0, 35 }
local RANK_LEVELS = { [182] = GATHERING_LEVELS, [186] = GATHERING_LEVELS, [393] = GATHERING_LEVELS,
    [185] = SECONDARY_LEVELS, [129] = SECONDARY_LEVELS }
-- Cooking, First Aid and Fishing get Artisan from a quest, which opens at 225 (Waypoints/WaypointTrainers.lua).
local ARTISAN_QUEST_SKILL = { [185] = 225, [129] = 225, [356] = 225 }

-- The professions with a route: those leveled by crafting, and Mining for its smelting. Herbalism, Skinning and
-- Fishing have a few recipes in Forever but are leveled by gathering.
local COVERED = { [129] = true, [164] = true, [165] = true, [171] = true, [185] = true, [186] = true, [197] = true,
    [202] = true, [333] = true }

-- What a point of skill costs where no recipe gives one: more than any real route, so a gap is the last resort.
-- Counted in crafts for Fewest Crafts and in copper for Cheapest.
local GAP_COST, GAP_COPPER = 1e6, 1e9
-- Changing recipe costs half a craft (for Cheapest, a share of a typical craft's cost), so the route doesn't hop
-- between recipes that are as good as each other.
local SWITCH_COST, SWITCH_SHARE = 0.5, 0.25
-- Most Profit counts the gain of a craft that sells for more than it costs for no more than two crafts a point of
-- skill (the skill up chance is taken as at least PROFIT_CHANCE), and not at all once the recipe takes more than
-- four crafts a point (below PROFIT_FLOOR it counts as in Cheapest, by its materials alone): a green recipe takes
-- many crafts a point, and selling that many of one item rarely fetches the price shown, so its gain must not be
-- what the route is built on.
local PROFIT_CHANCE, PROFIT_FLOOR = 0.5, 0.25
-- What a reagent nothing prices counts as, each, for Cheapest: 10 gold, so a recipe that needs one is a last resort.
local UNPRICED = 100000
-- Parts and the recipes that use them depend on each other; the route settles in a few rounds.
local ROUNDS = 6


-- Fewest Crafts: every craft counts one, and a little more for each reagent, so of two recipes that take as many
-- crafts the one asking less wins.
local function CraftsCost(recipeID)
    local qty = 0
    for _, r in ipairs(FP.Uses:ReagentsOf(recipeID)) do qty = qty + r.qty end
    return 1 + qty / 1000
end

-- Whether every character has the recipe from the moment the profession is learned. The game data's mark for that
-- (FP.RecipeStarter) is not always right: Enchant Bracer - Minor Deflect has it and a new enchanter does not know
-- the recipe (seen 2026-12-01). So a recipe a trainer teaches is not counted, whatever its mark.
local function Starter(recipeID)
    return FP.RecipeStarter[recipeID] and not FP.Waypoint.HasTrainer(recipeID)
end

function Guide:IsStarter(recipeID) return Starter(recipeID) or false end

-- The recipes a character skipped in the Skill Up Route, left out of its routes: FP.db.guideSkipped[character key] =
-- { [recipe ID] = true }. A profession not learned yet goes by this character's list. Nil when none is skipped.
local function SkipKey(who) return who.key or FP.Alts:GetCharacterKey() end

function Guide:Skipped(who) return FP.db.guideSkipped[SkipKey(who)] end

function Guide:SetSkipped(who, recipeID, skipped)
    local all, key = FP.db.guideSkipped, SkipKey(who)
    local list = all[key]
    if skipped then
        list = list or {}
        list[recipeID] = true
        all[key] = list
    elseif list then
        list[recipeID] = nil
        if next(list) == nil then all[key] = nil end
    end
    if skipped then self:SetAdded(who, recipeID, nil) end
    self:Forget(who)
end
FP.Alts:OnRemove(function(key)
    local db = FP.db
    db.guideSkipped[key], db.guideCurrent[key], db.guidePlans[key], db.guideAdded[key] = nil, nil, nil, nil
end)

-- The crafts a character added to its Skill Up Route: FP.db.guideAdded[character key] = { [recipe ID] = the crafts
-- still to make }. The route holds a place for them and is calculated around it (PlaceAdded). Nil when none is
-- added.
function Guide:Added(who) return FP.db.guideAdded[SkipKey(who)] end

-- Sets how many crafts of a recipe the route of `who` must hold; nil or 0 takes the recipe off. An added recipe is
-- no longer skipped.
function Guide:SetAdded(who, recipeID, crafts)
    local all, key = FP.db.guideAdded, SkipKey(who)
    local list = all[key]
    if crafts and crafts > 0 then
        list = list or {}
        list[recipeID] = crafts
        all[key] = list
        local skipped = FP.db.guideSkipped[key]
        if skipped then
            skipped[recipeID] = nil
            if next(skipped) == nil then FP.db.guideSkipped[key] = nil end
        end
    elseif list then
        list[recipeID] = nil
        if next(list) == nil then all[key] = nil end
    end
    self:Forget(who)
end

-- This character crafted a recipe: one craft less of it to hold a place for. The route is calculated again from
-- what is left, so the kept plan goes. Returns true when the recipe was an added one.
function Guide:Crafted(recipeID)
    local db, key = FP.db, FP.Alts:GetCharacterKey()
    local list = db.guideAdded[key]
    local left = list and list[recipeID]
    if not left then return false end
    list[recipeID] = left > 1 and left - 1 or nil
    if next(list) == nil then db.guideAdded[key] = nil end
    local plans = db.guidePlans[key]
    for line, plan in pairs(plans or {}) do
        for _, s in ipairs(plan.steps) do
            if s.added and s.recipeID == recipeID then
                plans[line] = nil
                break
            end
        end
    end
    if plans and next(plans) == nil then db.guidePlans[key] = nil end
    return true
end

-- The recipe of the route step a character is partway through: FP.db.guideCurrent[character key][skill line]. A
-- route calculated again stays on it at no switching cost, as the one it replaces would have: without that the new
-- route charges the recipe in hand like any other and often leaves it, after its materials were bought (seen
-- 2026-12-08).
local function Current(who, skillLine)
    local own = FP.db.guideCurrent[SkipKey(who)]
    return own and own[skillLine]
end

local function SetCurrent(who, skillLine, recipeID)
    local all, key = FP.db.guideCurrent, SkipKey(who)
    local own = all[key]
    if recipeID then
        own = own or {}
        own[skillLine] = recipeID
        all[key] = own
    elseif own then
        own[skillLine] = nil
        if next(own) == nil then all[key] = nil end
    end
end

-- The skill a recipe is guessed to be learned at when nothing confirmed says: where it turns yellow. Of the recipes
-- whose skill was seen in Forever, hardly any are learned above that point and most a little below it, so the guess
-- may come a few skill ups late but never names a recipe the trainer will not teach yet. (Yellow less the width of
-- yellow and green, the earlier guess, was too low for over half of them: Rugged Armor Kit came out at 205 and is
-- taught at 225, seen 2026-12-08.)
local function GuessedSkill(recipeID)
    return math.max(1, FP.RecipeYellow[recipeID])
end

-- The skill a trainer asks for the recipe; nil when no trainer teaches it. The second result is true when it is an
-- estimate (GuessedSkill): nothing says what the trainer asks, or the only value known is 1.12's and Forever has the
-- recipe yellow before that skill, so the trainer must ask less.
local function TrainerSkill(recipeID)
    if not FP.Waypoint.HasTrainer(recipeID) then return end
    local skill, _, seen = FP.Waypoint.TrainerLearn(recipeID)
    if skill and (seen or skill <= FP.RecipeYellow[recipeID]) then return skill end
    if not skill and FP.RecipeMinSkill[recipeID] then return FP.RecipeMinSkill[recipeID] end
    return GuessedSkill(recipeID), true
end

-- The skill a recipe asks for before it can be learned, where that is known, for "Requires skill N": its recipe
-- item's, else what its trainer asks (never an estimate). Nil when it asks no more than the starting skill or
-- nothing says.
function Guide:RequiredSkill(recipeID)
    local need = FP.RecipeMinSkill[recipeID]
    if need then return need end
    local skill, guess
    if FP.RecipeYellow[recipeID] then skill, guess = TrainerSkill(recipeID) end
    if skill and not guess and skill > 1 then return skill end
end

-- The skill a recipe is learned at, however it is learned, for showing where its skill ups start (UI/SkillStrip.lua):
-- 1 for a recipe every character starts with, what its trainer asks, else its recipe item's skill, else the same
-- estimate. The recipe must have thresholds in the data.
function Guide:LearnSkill(recipeID)
    if Starter(recipeID) then return 1 end
    return TrainerSkill(recipeID) or FP.RecipeMinSkill[recipeID] or GuessedSkill(recipeID)
end

-- How a recipe that is not known is learned, for the route: the skill it can be learned at, whether that skill is an
-- estimate, and "trainer" or "vendor". A trainer first; else a vendor of your faction that always has its recipe
-- item (no limited supply, seen in stock, its holiday on). Drops, quests and limited supplies are not counted on.
local function Learnable(recipeID)
    local skill, guess = TrainerSkill(recipeID)
    if skill then return skill, guess, "trainer" end
    if FP.Waypoint.SteadyVendor(recipeID) then
        local need = FP.RecipeMinSkill[recipeID]
        if need then return need, nil, "vendor" end
        return GuessedSkill(recipeID), true, "vendor"
    end
end

-- The recipes of a profession that make each item: [skill line] = { [item ID] = { recipe ID, ... } }, none with a
-- cooldown.
local lineMakers = {}
local function LineMakers(skillLine)
    local makers = lineMakers[skillLine]
    if not makers then
        makers = {}
        for _, id in ipairs(FP.LineRecipes(skillLine)) do
            local item = FP.RecipeOutputs[id]
            if item and not FP.CooldownData[id] then
                makers[item] = makers[item] or {}
                table.insert(makers[item], id)
            end
        end
        lineMakers[skillLine] = makers
    end
    return makers
end

-- Whether the character can craft the recipe now: known (or it comes with the profession), and not of a
-- specialization it doesn't have. A gray recipe counts: it makes its item all the same.
local function CanCraft(o, recipeID)
    local spec = FP.RecipeSpecialization[recipeID]
    return (o.known(recipeID) or Starter(recipeID)) and not (spec and not o.hasSpec(spec))
end

---------------------------------------------------------------------------
-- Tools. A recipe may need a tool (FP.RecipeTools: an Enchanting rod, an Arclight Spanner, a Blacksmith Hammer), and
-- some tools are made by the profession that needs them. A character without one gets it the cheapest way there is:
-- bought where a vendor sells it (FP.ToolPrice), else made with a recipe of its own profession. A recipe can't be
-- used before its tools can be had, and the route makes a tool where the craft also gives a skill up (the owner's
-- rules, 2026-12-04). A tool already held costs nothing and adds no step, so a blacksmith with a hammer is never
-- sent to make one of the crafted hammers for its own sake.
---------------------------------------------------------------------------
local toolKeys = {}
local function ToolKeys(recipeID)
    local keys = toolKeys[recipeID]
    if not keys then
        keys = {}
        for key in (FP.RecipeTools[recipeID] or ""):gmatch("-?%d+") do keys[#keys + 1] = tonumber(key) end
        toolKeys[recipeID] = keys
    end
    return keys
end

local LearnFrom

-- How the character of `x` gets the tool of a key: "held" when it has one of the key's items, { key, buy (the item),
-- price } for one a vendor sells, { key, make (the recipe), item, from (the skill the recipe can be crafted from),
-- known, how, guess, learnAt } for one its profession makes, false when there is no way. `x`: skillLine, from (its
-- skill), known, hasSpec, holds(itemID), learnable, otherFaction and toolWays (the answers so far).
local function ToolWay(x, key)
    local ways = x.toolWays
    if ways[key] ~= nil then return ways[key] end
    ways[key] = false -- while it is calculated, so a tool whose recipe needs the tool itself has no way
    local items, way = FP.ToolItems[key] or "", false
    for v in items:gmatch("%d+") do
        if x.holds(tonumber(v)) then way = "held" break end
    end
    if not way then
        for v in items:gmatch("%d+") do
            local item = tonumber(v)
            if FP.ToolPrice[item] then way = { key = key, buy = item, price = FP.ToolPrice[item] } break end
        end
    end
    if not way then
        for v in items:gmatch("%d+") do
            local item = tonumber(v)
            for _, id in ipairs(LineMakers(x.skillLine)[item] or {}) do
                local from, guess, how, known, learnAt = LearnFrom(x, id)
                if from and not (way and way.from <= from) then
                    way = { key = key, make = id, item = item, from = from, guess = guess, how = how, known = known, learnAt = learnAt }
                end
            end
        end
    end
    ways[key] = way
    return way
end

-- The skill from which the character of `x` can craft a recipe: now for one it knows, else the skill it is learned at
-- (x.learnable), and in both cases no sooner than a tool it lacks can be made. nil for a recipe it can't use: of a
-- specialization it doesn't have, of the other faction, for an item nobody has found, with no way to learn it, or
-- with a tool there is no way to. Then whether the learn skill is an estimate, how it is learned ("trainer" or
-- "vendor"; "other" for an added recipe neither teaches), whether it is known, and the skill it is learned at (nil
-- for a known one). `x.added` ({ [recipe ID] = crafts }, optional) are the recipes added to the route.
function LearnFrom(x, id)
    local spec = FP.RecipeSpecialization[id]
    if (spec and not x.hasSpec(spec)) or FP.RecipeOtherFaction(id, x.otherFaction) then return end
    local known = x.known(id) or Starter(id) or false
    local from, guess, how, learnAt = x.from, nil, nil, nil
    if not known then
        -- What makes an item nobody has found yet can't be learned from anyone seen in Forever, and neither can
        -- one whose only vendors are not in the game yet.
        if FP.RecipeHidden(id) or FP.RecipeNotInGame(id) then return end
        learnAt, guess, how = x.learnable(id)
        -- An added recipe nothing steadily teaches (a drop, a quest, a limited supply): the character is taken to
        -- have it by the skill its recipe item asks, else by where it turns yellow.
        if not learnAt and x.added and x.added[id] then
            learnAt, how = FP.RecipeMinSkill[id] or GuessedSkill(id), "other"
            guess = not FP.RecipeMinSkill[id] or nil
        end
        if not learnAt then return end
        from = learnAt
    end
    for _, key in ipairs(ToolKeys(id)) do
        local way = ToolWay(x, key)
        if not way then return end
        if way ~= "held" and way.make then from = math.max(from, way.from) end
    end
    return from, guess, how, known, learnAt
end

-- Prices the candidates for Cheapest and Most Profit: c.mats is what one craft's reagents cost at o.unit's prices
-- (less the share o.factor says is already held), c.unpriced is true when a reagent has no price, and c.cost is
-- c.mats, or for Most Profit c.mats less what the craft sells for (o.sale): below nothing for a craft that pays. A reagent nothing prices takes the cost of making it with a
-- candidate that makes it, else UNPRICED. A reagent the character can craft for less than it sells for counts at what
-- making it costs (Guide:Price then has it made, not bought). For Fewest Crafts every craft counts one.
local function PriceCandidates(o, list)
    if not o.unit then
        for _, c in ipairs(list) do c.cost = CraftsCost(c.id) end
        return
    end
    local makers = {}
    for _, c in ipairs(list) do
        local item = FP.RecipeOutputs[c.id]
        if item then
            makers[item] = makers[item] or {}
            table.insert(makers[item], c)
        end
    end
    -- A reagent's recipe a trainer teaches counts as one the character can craft from the skill it is taught at
    -- (teach[recipe ID]), so a craft's cost doesn't change the day the recipe is learned: counted only once known,
    -- the route calculated again after learning one moved its later steps (seen 2026-12-08). Guide:Price has the
    -- recipe learned and the reagent made. Prices are kept per stretch of skill between those skills (`marks`).
    local teach, marks = {}, {}
    for item, ids in pairs(LineMakers(o.skillLine)) do
        for _, id in ipairs(FP.ReagentUses[item] and ids or {}) do
            if FP.RecipeYellow[id] and not CanCraft(o, id) and not (o.skipped and o.skipped[id]) then
                local from, _, how = LearnFrom(o, id)
                if from and how == "trainer" then
                    teach[id] = from
                    marks[#marks + 1] = from
                end
            end
        end
    end
    table.sort(marks)
    local function Mark(skill)
        local at = 0
        for _, m in ipairs(marks) do
            if m > skill then break end
            at = m
        end
        return at
    end
    local memos, busy, Mats = {}, {}, nil
    local function Unit(itemID, at)
        local memo = memos[at]
        if not memo then memo = {} memos[at] = memo end
        if memo[itemID] ~= nil then return memo[itemID] or nil end
        local unit = o.unit(itemID)
        if not unit and makers[itemID] and not busy[itemID] then
            busy[itemID] = true
            for _, c in ipairs(makers[itemID]) do
                local cost, unpriced = Mats(c.id, at)
                local each = cost / o.made(c.id)
                if not unpriced and not (unit and unit <= each) then unit = each end
            end
            busy[itemID] = nil
        end
        if not busy[itemID] then
            busy[itemID] = true
            for _, id in ipairs(LineMakers(o.skillLine)[itemID] or {}) do
                if CanCraft(o, id) or (teach[id] and teach[id] <= at) then
                    local cost, unpriced = Mats(id, at)
                    local each = cost / o.made(id)
                    if not unpriced and not (unit and unit <= each) then unit = each end
                end
            end
            busy[itemID] = nil
        end
        memo[itemID] = unit or false
        return unit
    end
    function Mats(id, at)
        local total, unpriced = 0, false
        for _, r in ipairs(FP.Uses:ReagentsOf(id)) do
            local unit = Unit(r.itemID, at)
            if unit then
                total = total + unit * r.qty * (o.factor and o.factor[r.itemID] or 1)
            else
                total, unpriced = total + UNPRICED * r.qty, true
            end
        end
        return total, unpriced
    end
    local sales = {}
    for _, c in ipairs(list) do
        local byMark = {}
        -- c.priceAt(skill): the materials of one craft at that skill, and what the craft counts as.
        function c.priceAt(skill)
            local at = Mark(skill)
            local e = byMark[at]
            if not e then
                e = {}
                e.mats, e.unpriced = Mats(c.id, at)
                if o.sale then
                    sales[c.id] = sales[c.id] or o.sale(c.id)
                    e.cost = e.mats - sales[c.id]
                else
                    e.cost = math.max(1, e.mats)
                end
                byMark[at] = e
            end
            return e.mats, e.cost, e.unpriced
        end
        c.mats, c.cost, c.unpriced = c.priceAt(math.max(o.from, c.from or 0))
    end
end

-- What a craft's materials typically cost across the whole profession, gray recipes too and each reagent at its own
-- price, never at what crafting it costs: the cost of switching recipes is set from it. Set from the candidates it
-- moved as recipes turned gray or were learned, and a route calculated again changed steps far ahead (seen
-- 2026-12-08).
local function TypicalMats(o, ids)
    local all = {}
    for _, id in ipairs(ids) do
        local total = 0
        for _, r in ipairs(FP.Uses:ReagentsOf(id)) do
            local unit = o.unit(r.itemID)
            total = unit and total and total + unit * r.qty
        end
        if total then all[#all + 1] = total end
    end
    table.sort(all)
    return all[math.ceil(#all / 2)] or 0
end

-- The recipes the route may use: { id, from (the skill it can be crafted from), gray, cost (of one craft), learn
-- (the one-time cost when not known), known, how ("trainer" or "vendor" for one to learn), guess (true when `from`
-- is an estimate), chance ([skill] = the chance of a skill up there, 0 before `from` and once gray), point ([skill]
-- = what a point of skill there counts as) }. Known recipes,
-- those that come with the profession, and those a trainer teaches or a vendor always sells; none with a cooldown,
-- none of a specialization the character doesn't have, none already gray. A recipe added to the route (o.added) is
-- one too, skipped or not; with a cooldown, or learned neither from a trainer nor a steady vendor, it is there for
-- its added crafts alone (c.only): the route uses it nowhere else.
local function Candidates(o)
    local out, every = {}, {}
    for _, id in ipairs(FP.LineRecipes(o.skillLine)) do
        local spec = FP.RecipeSpecialization[id]
        local gray = FP.RecipeGray[id]
        local added = o.added and o.added[id]
        if FP.RecipeYellow[id] and not (spec and not o.hasSpec(spec))
                and (added or not (FP.CooldownData[id] or (o.skipped and o.skipped[id]))) then
            local from, guess, how, known, learnAt = LearnFrom(o, id)
            local only = (FP.CooldownData[id] or how == "other") and true or nil
            if from and not only then every[#every + 1] = id end
            if from and gray > o.from then
                local c = { id = id, from = from, gray = gray, learn = known and 0 or o.learnCost(id, how), known = known,
                    how = how, guess = guess, learnAt = learnAt, chance = {}, only = only }
                for s = o.from, o.to - 1 do
                    c.chance[s] = s >= from and FP.Recipes:SkillUpChance(id, s, o.bonus) or 0
                end
                out[#out + 1] = c
            end
        end
    end
    table.sort(out, function(a, b) return a.id < b.id end)
    PriceCandidates(o, out)
    if o.unit then o.typical = TypicalMats(o, every) end
    -- c.point[skill]: what the point of skill there counts as with this recipe.
    for _, c in ipairs(out) do
        c.point = {}
        for s = o.from, o.to - 1 do
            local chance = c.chance[s]
            if chance > 0 then
                local mats, cost = c.mats, c.cost
                if c.priceAt then mats, cost = c.priceAt(s) end
                if cost >= 0 then
                    c.point[s] = cost / chance
                elseif chance >= PROFIT_FLOOR then
                    c.point[s] = cost / math.max(chance, PROFIT_CHANCE)
                else
                    c.point[s] = mats / chance
                end
            end
        end
    end
    -- [skill] = the indexes of the candidates that give a skill up there.
    o.active = {}
    for s = o.from, o.to - 1 do o.active[s] = {} end
    for i, c in ipairs(out) do
        for s = math.max(o.from, c.from), math.min(c.gray, o.to) - 1 do
            if c.chance[s] > 0 and not c.only then table.insert(o.active[s], i) end
        end
    end
    return out
end

-- The cap of the rank a skill is leveled in: 75 below 75, 150 from 75, and so on.
function Guide.Bracket(skill)
    for _, rank in ipairs(RANKS) do
        if skill < rank.cap then return rank.cap end
    end
    return MAX_SKILL
end

-- The cheapest way through the skill points a to b - 1 with nothing fixed in between: fills points[s] with the
-- recipe that gives point s (false for a gap) and costs[s] with what the point costs. A recipe's one-time cost and
-- the cost of switching are paid each time the route turns to it.
local function Solve(o, list, a, b, points, costs)
    local n = #list
    local SWITCH, GAP, active = o.switch, o.gap, o.active
    local cur, back = {}, {}
    for i = 0, n do cur[i] = math.huge end -- index 0 is the gap
    -- The recipe of the step the character is partway through is already turned to.
    if a == o.from and o.current then
        for i, c in ipairs(list) do
            if c.id == o.current then cur[i] = 0 end
        end
    end
    local best, bestIndex = 0, -1
    for s = a, b - 1 do
        local row, nextBest, nextIndex = {}, math.huge, 0
        -- Only the gap and the recipes that give a skill up at s: a recipe is in play over one run of skill, so the
        -- value it is left with once out of play is never read again.
        local at = active[s]
        for k = 0, #at do
            local i = at[k] or 0
            local c = list[i]
            local turn = best + (c and c.learn or 0) + SWITCH
            local value
            if cur[i] <= turn then
                value, row[i] = cur[i], i
            else
                value, row[i] = turn, bestIndex
            end
            value = value + (c and c.point[s] or GAP)
            cur[i] = value
            if value < nextBest then nextBest, nextIndex = value, i end
        end
        back[s] = row
        best, bestIndex = nextBest, nextIndex
    end
    local i = bestIndex
    for s = b - 1, a, -1 do
        local c = list[i]
        points[s] = c or false
        costs[s] = c and c.point[s] or GAP
        i = back[s][i]
    end
end

-- The route's points as stretches { c (the candidate; nil for a gap), from, to, crafts, part (true for a block of
-- parts), block (the block it is, of parts or of added crafts) }, in skill order. `fixed[s]` is the block that
-- holds point s.
local function Stretches(o, points, fixed)
    local out, last = {}, nil
    for s = o.from, o.to - 1 do
        local block = fixed[s]
        local c = block and block.c or points[s] or nil
        if not (last and last.c == c and last.block == block) then
            last = { c = c, from = s, to = s, crafts = 0, part = block and not block.added or nil, block = block }
            out[#out + 1] = last
        end
        last.to = s + 1
        if block then
            last.crafts = block.crafts
        elseif c then
            last.crafts = last.crafts + 1 / c.chance[s]
        end
    end
    return out
end

-- The candidate that makes each reagent the others use: [item ID] = candidate, the one craftable earliest.
local function PartMakers(list)
    local makers = {}
    for _, c in ipairs(list) do
        local item = FP.RecipeOutputs[c.id]
        if item and FP.ReagentUses[item] and not c.only and not (makers[item] and makers[item].from <= c.from) then
            makers[item] = c
        end
    end
    return makers
end

-- The crafts of a stretch that come at skill `a` or later.
local function CraftsFrom(st, a)
    if a <= st.from then return st.crafts end
    if st.block and st.block.added then
        -- Added crafts are shared out by the crafts each skill point is expected to take.
        local rest, all = 0, 0
        for s = st.from, st.to - 1 do
            local one = 1 / st.c.chance[s]
            all = all + one
            if s >= a then rest = rest + one end
        end
        return st.crafts * rest / all
    end
    if st.block then return st.crafts * (st.to - a) / (st.to - st.from) end
    local crafts = 0
    for s = a, st.to - 1 do crafts = crafts + 1 / st.c.chance[s] end
    return crafts
end

-- How many crafts of each part's recipe the route's steps need once it can be made: [candidate] = { crafts, first
-- (the skill its first user is then at) }. Crafts of the part the route already makes for their skill ups are
-- taken off.
local function Demand(o, stretches, makers, byId)
    local need = {}
    for _, st in ipairs(stretches) do
        for _, r in ipairs(st.c and FP.Uses:ReagentsOf(st.c.id) or {}) do
            local maker = makers[r.itemID]
            if maker and maker ~= st.c and st.to > maker.from then
                local first = math.max(st.from, maker.from)
                local d = need[maker]
                if not d then d = { crafts = 0, first = first } need[maker] = d end
                d.crafts = d.crafts + CraftsFrom(st, first) * r.qty / o.made(maker.id)
                d.first = math.min(d.first, first)
            end
        end
    end
    -- One craft of each tool the route's recipes need that the character lacks and its profession makes, by the
    -- first step that needs it. Where the route crafts the tool's recipe for its skill ups anyway, that covers it.
    local wanted = {}
    for _, st in ipairs(stretches) do
        for _, key in ipairs(st.c and ToolKeys(st.c.id) or {}) do
            local way = ToolWay(o, key)
            local maker = way and way ~= "held" and way.make and byId[way.make]
            if maker and maker ~= st.c and not wanted[maker] then
                wanted[maker] = true
                local d = need[maker]
                if not d then d = { crafts = 0, first = st.from } need[maker] = d end
                d.crafts, d.first, d.tool = d.crafts + 1, math.min(d.first, st.from), true
            end
        end
    end
    for _, st in ipairs(stretches) do
        local d = st.c and not st.part and need[st.c]
        if d and st.from <= d.first then d.crafts = d.crafts - st.crafts end
    end
    -- Parts the character already holds need no crafts: without this a route calculated again partway asked for
    -- the parts made earlier a second time (seen 2026-12-08). A tool is not a part: holding it is ToolWay's business.
    for c, d in pairs(o.held and need or {}) do
        if not d.tool then
            d.crafts = d.crafts - o.held(FP.RecipeOutputs[c.id]) / o.made(c.id)
            if d.crafts <= 0 then need[c] = nil end
        end
    end
    return need
end

-- Where the parts are made: for each part recipe a block { c, from, to, crafts } of the crafts the route needs of
-- it, as long as they still give skill ups, at the start that saves the most of the plain route (`costs`), no later
-- than its first user. Earlier recipes choose first; blocks never overlap.
-- Making a part instead of buying it only pays while its skill ups are worth more than what making it costs over its
-- price: `extra` is that difference for one craft, nothing for Fewest Crafts or a part with no price.
local function PartExtra(o, c)
    local unit = o.unit and o.unit(FP.RecipeOutputs[c.id])
    return unit and math.max(0, c.mats - unit * o.made(c.id)) or 0
end

-- The blocks of the added crafts (`pins`, from PlaceAdded) stand: the parts go around them.
local function PlaceBlocks(o, need, costs, pins)
    local order = {}
    for c in pairs(need) do order[#order + 1] = c end
    table.sort(order, function(x, y) if x.from ~= y.from then return x.from < y.from end return x.id < y.id end)
    local blocks, taken = {}, {}
    for i, pin in ipairs(pins) do
        blocks[i] = pin
        for s = pin.from, pin.to - 1 do taken[s] = pin end
    end
    for _, c in ipairs(order) do
        local d = need[c]
        local extra = PartExtra(o, c)
        local pick, pickSaved = nil, 0
        for x = math.max(o.from, c.from), math.min(d.first, c.gray - 1, o.to - 1) do
            local s, crafts, saved = x, 0, 0
            while s < o.to and s < c.gray and not taken[s] do
                local one = 1 / c.chance[s]
                -- A tool is made once: its craft stands for a point only where it is sure to give one.
                if crafts + one > d.crafts + (d.tool and 0 or 0.5) then break end
                crafts, saved, s = crafts + one, saved + costs[s] - one * extra, s + 1
            end
            if saved > pickSaved then
                pick, pickSaved = { c = c, from = x, to = s, crafts = crafts, tool = d.tool and FP.RecipeOutputs[c.id] or nil }, saved
            end
        end
        if pick then
            blocks[#blocks + 1] = pick
            for s = pick.from, pick.to - 1 do taken[s] = pick end
        end
    end
    table.sort(blocks, function(x, y) return x.from < y.from end)
    return blocks, taken
end

-- Where the added crafts go (o.added: [recipe ID] = crafts): for each recipe a block { c, from, to, crafts, added =
-- true } of all its crafts, over the points they are expected to give, as early as they can be made: from the skill
-- now, or from the skill the recipe can be crafted at, or after an earlier added block in the way. Blocks never
-- overlap, and the recipes choose in the order the profession lists them. Then the added recipes with no
-- block, as { id, at (the skill they can be crafted from), crafts, known, how, guess, learnAt }: already gray, or
-- too few crafts to count on a skill up. The route lists those all the same, for their materials.
local function PlaceAdded(o, byId)
    local blocks, taken, loose = {}, {}, {}
    for _, id in ipairs(o.added and FP.LineRecipes(o.skillLine) or {}) do
        local n, c = o.added[id], byId[id]
        local pick
        if n and c then
            for x = math.max(o.from, c.from), math.min(c.gray, o.to) - 1 do
                local s, crafts = x, 0
                while s < o.to and s < c.gray and not taken[s] do
                    local one = 1 / c.chance[s]
                    if crafts + one > n + 0.5 then break end
                    crafts, s = crafts + one, s + 1
                end
                if s > x then
                    pick = { c = c, from = x, to = s, crafts = n, added = true }
                    break
                end
            end
        end
        if pick then
            blocks[#blocks + 1] = pick
            for s = pick.from, pick.to - 1 do taken[s] = pick end
        elseif n then
            local from, guess, how, known, learnAt = LearnFrom(o, id)
            if from and from < o.to then
                loose[#loose + 1] = { id = id, at = math.max(o.from, from), crafts = n, known = known, how = how, guess = guess,
                    learnAt = learnAt }
            end
        end
    end
    table.sort(blocks, function(x, y) return x.from < y.from end)
    table.sort(loose, function(x, y) if x.at ~= y.at then return x.at < y.at end return x.id < y.id end)
    return blocks, taken, loose
end

local function SameBlocks(a, b)
    if #a ~= #b then return false end
    for i, x in ipairs(a) do
        local y = b[i]
        if x.c ~= y.c or x.from ~= y.from or x.to ~= y.to then return false end
    end
    return true
end

-- The rank steps the route passes: { kind = "rank", rank (1 Apprentice to 4 Artisan), cap, skill (where it can be
-- trained), level (the character level it asks, 0 for none) } for each rank above `maxRank` the route needs.
local function RankSteps(o)
    local out = {}
    local levels = RANK_LEVELS[o.skillLine] or CRAFTING_LEVELS
    for i, rank in ipairs(RANKS) do
        local below = RANKS[i - 1] and RANKS[i - 1].cap or 0
        if rank.cap > o.maxRank and o.to > below then
            local skill = i == #RANKS and ARTISAN_QUEST_SKILL[o.skillLine] or rank.skill
            out[#out + 1] = { kind = "rank", rank = i, cap = rank.cap, skill = math.max(o.from, skill), level = levels[i],
                bracket = math.max(below, RANKS[1].cap) }
        end
    end
    return out
end

-- The leveling route for one profession. `o`:
--   skillLine, from (the skill now), to (default 300), maxRank (the cap of the rank held, 0 when not learned),
--   bonus (the skill up chance the talents add), known(recipeID), hasSpec(spellID), made(recipeID) (items a
--   craft makes), and optionally, for Cheapest in place of Fewest Crafts: unit(itemID) (what one of a reagent costs,
--   nil without a price), factor ([itemID] = the share of its price to count, for materials already held),
--   sale(recipeID) (what one craft's items sell for, to take off its cost), learnCost(recipeID, how) (what learning
--   it costs once; default nothing), learnable(recipeID) (default: a trainer or a steady vendor), and added
--   ([recipe ID] = crafts: the crafts the route must hold, see PlaceAdded).
-- Returns { skillLine, from, to, crafts, steps }, the steps in the order to do them, none crossing a rank's cap:
--   { kind = "craft", recipeID, from, to, crafts, bracket, learn, how, learnSkill, guess }  craft the recipe from
--       skill `from` to `to`, about `crafts` times; `learn` is true when it has to be learned first, `how` says from
--       a "trainer" or a "vendor", `learnSkill` is the skill it can be learned at and `guess` is true when that
--       skill is an estimate; `bracket` is the cap of the rank the step is in; with `added` these are the crafts
--       the character added, all of them, and from = to where no skill up is counted on;
--   { kind = "part", ... }  the same, for a part the later steps use: all of what it makes is needed; with `tool`
--       (the item) it is one craft of a tool the later steps need, placed where it gives a skill up;
--   { kind = "rank", rank, cap, skill, level, bracket }  train the next rank;
--   { kind = "gap", from, to, bracket }  no recipe gives a skill up here.
function Guide:Route(o)
    o.to = o.to or MAX_SKILL
    o.learnCost = o.learnCost or function() return 0 end
    o.learnable = o.learnable or Learnable
    o.holds = o.holds or function() return false end
    o.toolWays = {}
    local list = Candidates(o)
    local makers = PartMakers(list)
    local byId = {}
    for _, c in ipairs(list) do byId[c.id] = c end
    o.switch, o.gap = SWITCH_COST, GAP_COST
    if o.unit then o.switch, o.gap = o.typical * SWITCH_SHARE, GAP_COPPER end

    local plain, costs = {}, {}
    Solve(o, list, o.from, o.to, plain, costs)
    -- The points between the blocks, each run solved on its own.
    local function Around(fixed)
        local points, a = {}, o.from
        for s = o.from, o.to do
            if s == o.to or fixed[s] then
                if s > a then Solve(o, list, a, s, points, {}) end
                a = s + 1
            end
        end
        return points
    end
    local pins, pinned, loose = PlaceAdded(o, byId)
    local points, blocks, fixed = plain, pins, pinned
    if #pins > 0 then points = Around(fixed) end
    local stretches = Stretches(o, points, fixed)
    for _ = 1, ROUNDS do
        local newBlocks, taken = PlaceBlocks(o, Demand(o, stretches, makers, byId), costs, pins)
        if SameBlocks(newBlocks, blocks) then break end
        blocks, fixed = newBlocks, taken
        points = Around(fixed)
        stretches = Stretches(o, points, fixed)
    end

    local steps, crafts, learned = {}, 0, {}
    local ranks, nextRank = RankSteps(o), 1
    local nextLoose = 1
    for _, whole in ipairs(stretches) do
        -- A stretch is cut at each rank's cap, so a rank's steps and materials can be taken together.
        local a = whole.from
        while a < whole.to do
            local cap = Guide.Bracket(a)
            local b = math.min(whole.to, cap)
            while ranks[nextRank] and ranks[nextRank].skill <= a do
                steps[#steps + 1] = ranks[nextRank]
                nextRank = nextRank + 1
            end
            -- The added crafts with no block of their own, ahead of the first step that starts once they can be made.
            while loose[nextLoose] and loose[nextLoose].at <= a do
                local e = loose[nextLoose]
                steps[#steps + 1] = { kind = "craft", recipeID = e.id, from = a, to = a, crafts = e.crafts, bracket = cap,
                    learn = not e.known and not learned[e.id] or nil, how = e.how, learnSkill = e.learnAt, guess = e.guess,
                    added = true }
                learned[e.id] = true
                crafts = crafts + e.crafts
                nextLoose = nextLoose + 1
            end
            local c = whole.c
            if c then
                local n = CraftsFrom(whole, a) - (b < whole.to and CraftsFrom(whole, b) or 0)
                if whole.block and whole.block.added then
                    -- Whole crafts for each piece of a block a rank's cap cuts, adding up to the number asked for.
                    n = math.floor(CraftsFrom(whole, a) + 0.5) - (b < whole.to and math.floor(CraftsFrom(whole, b) + 0.5) or 0)
                end
                steps[#steps + 1] = { kind = whole.part and "part" or "craft", recipeID = c.id, from = a, to = b,
                    crafts = n, bracket = cap, learn = not c.known and not learned[c.id] or nil, how = c.how,
                    learnSkill = c.learnAt, guess = c.guess, tool = whole.block and whole.block.tool or nil,
                    added = whole.block and whole.block.added or nil }
                learned[c.id] = true
                crafts = crafts + n
            else
                steps[#steps + 1] = { kind = "gap", from = a, to = b, bracket = cap }
            end
            a = b
        end
    end
    for i = nextRank, #ranks do steps[#steps + 1] = ranks[i] end
    -- Added crafts that can only be made partway through the last step come after it.
    for i = nextLoose, #loose do
        local e = loose[i]
        steps[#steps + 1] = { kind = "craft", recipeID = e.id, from = e.at, to = e.at, crafts = e.crafts,
            bracket = Guide.Bracket(e.at), learn = not e.known and not learned[e.id] or nil, how = e.how,
            learnSkill = e.learnAt, guess = e.guess, added = true }
        learned[e.id] = true
        crafts = crafts + e.crafts
    end
    return { skillLine = o.skillLine, from = o.from, to = o.to, crafts = crafts, steps = steps, bonus = o.bonus,
        otherFaction = o.otherFaction }
end

---------------------------------------------------------------------------
-- Whose route: the character's own professions, ones it has not learned, and other characters' professions
---------------------------------------------------------------------------
-- Everything a route can be calculated for, in the order a picker lists them: { key (another character's; nil for
-- this one), owner (that character's name), skillLine, name, icon, rank, maxRank, bonus, unlearned (true for a
-- profession this character doesn't have), known(recipeID), hasSpec(spellID) }. Professions at 300 are left out.
function Guide:Subjects()
    local out = {}
    local bonus = FP.Recipes:OwnSkillUpBonus()
    for _, p in ipairs(FP:GetProfessions()) do
        if COVERED[p.skillLine] and (p.rank or 0) < MAX_SKILL then
            out[#out + 1] = { skillLine = p.skillLine, name = p.name, icon = p.icon, rank = p.rank or 0, maxRank = p.maxRank or 0,
                bonus = bonus, known = IsPlayerSpell, hasSpec = IsPlayerSpell }
        end
    end
    for _, c in ipairs(FP.AltProfs:Characters()) do
        if not c.me then
            for _, p in ipairs(FP.AltProfs:Professions(c.key)) do
                if COVERED[p.skillLine] and (p.rank or 0) < MAX_SKILL then
                    local saved = c.rec.professions[p.skillLine]
                    local known, specs = {}, {}
                    for id in ((c.rec.known or {})[p.skillLine] or ""):gmatch("%d+") do known[tonumber(id)] = true end
                    for id in (saved.specs or ""):gmatch("%d+") do specs[tonumber(id)] = true end
                    out[#out + 1] = { key = c.key, owner = c.rec.name or c.key, skillLine = p.skillLine, name = p.name, icon = p.icon,
                        rank = p.rank or 0, maxRank = p.maxRank or 0, bonus = saved.bonus or 0,
                        known = function(id) return known[id] == true end, hasSpec = function(id) return specs[id] == true end }
                end
            end
        end
    end
    local none = function() return false end
    for _, p in ipairs(FP:GetLearnableProfessions()) do
        if COVERED[p.skillLine] then
            out[#out + 1] = { skillLine = p.skillLine, name = p.name, icon = p.icon, rank = 0, maxRank = 0, bonus = bonus,
                unlearned = true, known = none, hasSpec = none }
        end
    end
    return out
end

-- What `who` holds of an item toward its route: this character's bags, bank and mailbox, with the other characters'
-- when alts count toward planning; another character's own bags, bank and mailbox.
function Guide:Held(who, itemID)
    if who.key then return FP.Planner:HeldInAll(who.key, itemID) end
    return FP.Chain:Held(itemID)
end

---------------------------------------------------------------------------
-- Costs
---------------------------------------------------------------------------
-- A recipe item's price at its vendor when no vendor's price was seen: four times what a vendor pays for it, as
-- for nearly every recipe item.
local RECIPE_MARKUP = 4

-- What a recipe item or skill book costs at its vendor, in copper; nil while the item has not loaded.
local function BookPrice(item)
    local price = FP.Prices:VendorUnit(item)
    if price then return price end
    local sell = select(11, C_Item.GetItemInfo(item))
    if sell then return sell * RECIPE_MARKUP end
    C_Item.RequestLoadItemDataByID(item)
end

-- What learning a recipe costs once, in copper: the trainer's price, or the recipe item's at its vendor.
local function LearnCost(recipeID, how)
    if how == "trainer" then
        local _, cost = FP.Waypoint.TrainerLearn(recipeID)
        return cost or 0
    end
    local best
    for _, item in ipairs(FP.Waypoint.RecipeItemsOf(recipeID)) do
        local price = BookPrice(item)
        if price and not (best and best <= price) then best = price end
    end
    return best or 0
end

-- What a vendor recipe's item sells for at auction, in copper, and the item: the cheapest of its recipe items that
-- can be traded. nil when every one binds when picked up or none has an auction price. An item the game has not
-- loaded yet is asked for and counts as one that can be traded: a price there says it was up for auction, and
-- waiting for it would make the price show late. Buying it there is often quicker than the trip to its vendor.
function Guide:RecipeAuction(recipeID)
    local best, bestItem
    for _, item in ipairs(FP.Waypoint.RecipeItemsOf(recipeID)) do
        local name, _, _, _, _, _, _, _, _, _, _, _, _, bindType = C_Item.GetItemInfo(item)
        if not name then C_Item.RequestLoadItemDataByID(item) end
        if bindType ~= FP.BIND_PICKUP and bindType ~= FP.BIND_QUEST then
            local price = FP.Prices:Unit(item)
            if price and not (best and best <= price) then best, bestItem = price, item end
        end
    end
    return best, bestItem
end

-- The recipe item to get for a recipe a vendor sells, and whether it binds when picked up (nil while it has not
-- loaded): the one cheapest at auction, else the one cheapest at its vendor.
function Guide:RecipeToBuy(recipeID)
    local _, item = self:RecipeAuction(recipeID)
    if item then return item, false end
    local best, bestPrice
    for _, id in ipairs(FP.Waypoint.RecipeItemsOf(recipeID)) do
        local price = BookPrice(id)
        if not best or (price and not (bestPrice and bestPrice <= price)) then best, bestPrice = id, price end
    end
    if not best then return end
    local name, _, _, _, _, _, _, _, _, _, _, _, _, bindType = C_Item.GetItemInfo(best)
    if not name then return best end
    return best, bindType == FP.BIND_PICKUP or bindType == FP.BIND_QUEST
end

-- Puts on the shopping list the recipe item of each given step whose recipe is not learned and a vendor sells,
-- unless the route's character holds one of its recipe items or one is listed already. Returns what it added:
-- { { itemID, bound } }. Core/Shopping.lua takes it off again when the recipe is learned.
local function ListRecipes(self, who, steps)
    local added, seen = {}, {}
    for _, s in ipairs(steps) do
        if s.learn and s.how == "vendor" and s.recipeID and not seen[s.recipeID] then
            seen[s.recipeID] = true
            local have = false
            for _, id in ipairs(FP.Waypoint.RecipeItemsOf(s.recipeID)) do
                if self:Held(who, id) > 0 or FP.Shop:Quantity(id) > 0 then have = true end
            end
            local item, bound = self:RecipeToBuy(s.recipeID)
            if item and not have then
                FP.Shop:Add(item, 1)
                added[#added + 1] = { itemID = item, bound = bound }
            end
        end
    end
    return added
end

-- What training a rank step costs, in copper, the skill book it is learned from, if any, and whether a trainer's
-- price is 1.12's (not yet seen in Forever): a secondary profession's Expert is a book from a vendor, its Artisan a
-- quest (nothing to pay), and any other rank what a trainer asks. The cost is nil while it isn't known: no price at
-- all, or the book's item has not loaded.
local function RankCost(skillLine, s)
    if s.rank == #RANKS and ARTISAN_QUEST_SKILL[skillLine] then return 0 end
    local book = FP.Waypoint.RankBook(skillLine, s.cap)
    if book then return BookPrice(book), book end
    local cost, seen = FP.Waypoint.RankPrice(skillLine, s.cap)
    return cost, nil, cost and not seen or nil
end

-- Whether disenchanting counts as a way to sell: this character or another of yours has Enchanting. Looked up once
-- for each route calculated or priced.
local canDisenchant
local function CanDisenchant()
    if canDisenchant == nil then canDisenchant = #FP.Disenchant:Enchanters() > 0 end
    return canDisenchant
end

-- What `count` crafts of a recipe are worth sold each way, in copper, as the disenchanting advice has it: { items
-- (how many they make), vendor, auction (less the auction house cut; nil when soulbound or without a price),
-- disenchant (the expected results at auction, less the cut; nil when it can't be disenchanted or none of your
-- characters has Enchanting), best ("vendor", "auction" or "disenchant"), bestValue }. Nil for a recipe that makes
-- no item, or one whose item has not loaded yet.
function Guide:Sale(recipeID, count)
    local itemID = FP.RecipeOutputs[recipeID]
    if not itemID then return end
    local name, _, quality, level, _, _, _, _, _, _, sellPrice, classID, _, bindType = C_Item.GetItemInfo(itemID)
    if not name then
        C_Item.RequestLoadItemDataByID(itemID)
        return
    end
    local P = FP.Prices
    local n = count * P:AverageMade(recipeID)
    local v = { items = n, vendor = (sellPrice or 0) * n }
    if P:Available() then
        local unit = bindType ~= FP.BIND_PICKUP and bindType ~= FP.BIND_QUEST and P:Unit(itemID)
        if unit then v.auction = unit * n * (1 - P.CUT) end
        local tableID = quality and CanDisenchant() and FP.Disenchant:TableFor(itemID, classID, quality, level)
        if tableID then v.disenchant = FP.Disenchant:ExpectedValue(tableID) * n * (1 - P.CUT) end
    end
    v.best, v.bestValue = "vendor", v.vendor
    if v.disenchant and v.disenchant > v.bestValue then v.best, v.bestValue = "disenchant", v.disenchant end
    if v.auction and v.auction > v.bestValue then v.best, v.bestValue = "auction", v.auction end
    return v
end

-- Tops a part step up by the few crafts the steps after it are short of once every count is rounded to whole
-- crafts, so the route never asks to buy one or two of a part it makes.
local TOP_UP = 3
local function RoundCounts(route, made)
    local need, makes, last = {}, {}, {}
    for _, s in ipairs(route.steps) do
        if s.recipeID then
            s.count = math.ceil(s.crafts - 1e-6)
            for _, r in ipairs(FP.Uses:ReagentsOf(s.recipeID)) do need[r.itemID] = (need[r.itemID] or 0) + r.qty * s.count end
            if s.kind == "part" then
                local item = FP.RecipeOutputs[s.recipeID]
                makes[item], last[item] = (makes[item] or 0) + s.count * made(s.recipeID), s
            end
        end
    end
    for item, s in pairs(last) do
        local each = made(s.recipeID)
        local short = math.ceil(((need[item] or 0) - makes[item]) / each)
        if short > 0 and short <= TOP_UP then s.count = s.count + short end
    end
end

-- The recipe to make a reagent with instead of buying it, when that costs less (or it has no price) and every
-- reagent of the recipe has one: a recipe the character can craft, one the route has learned by then, or one a
-- trainer teaches by the skill the step starts at (`teach(recipeID, skill)` gives how it is learned; the route's
-- prices count on it, see PriceCandidates). nil when buying
-- is the better way: also when both cost the same, as the craft gives no skill up. Making is set against what the
-- reagent costs to buy (c.buy), not against c.unit, which is already the cheaper of buying and crafting. With the
-- recipe comes what `teach` gave for one still to learn.
local function Maker(route, c, itemID, learned, teach, skill)
    local price, best, bestEach, bestWay = c.buy(itemID), nil, nil, nil
    for _, id in ipairs(LineMakers(route.skillLine)[itemID] or {}) do
        local way = not (learned[id] or CanCraft(c, id)) and teach(id, skill) or nil
        if learned[id] or CanCraft(c, id) or way then
            local cost = 0
            for _, r in ipairs(FP.Uses:ReagentsOf(id)) do
                local unit = c.unit(r.itemID)
                cost = unit and cost and cost + unit * r.qty
            end
            local each = cost and cost / c.made(id)
            if each and not (price and price <= each) and not (bestEach and bestEach <= each) then
                best, bestEach, bestWay = id, each, way
            end
        end
    end
    return best, bestWay
end

-- What a step crafted for its skill ups makes is kept for the later steps that use it, as far as they need it
-- (s.kept, in items), and only the rest is sold. `made(recipeID)`: the items one craft makes.
local function KeepForLaterSteps(steps, made)
    local pool = {}
    for _, s in ipairs(steps) do
        if s.recipeID then
            for _, r in ipairs(FP.Uses:ReagentsOf(s.recipeID)) do
                local need = r.qty * s.count
                for _, p in ipairs(pool[r.itemID] or {}) do
                    local take = math.min(need, p.left)
                    p.left, p.step.kept, need = p.left - take, p.step.kept + take, need - take
                end
            end
            s.kept = 0
            local item = FP.RecipeOutputs[s.recipeID]
            if item then
                pool[item] = pool[item] or {}
                table.insert(pool[item], { step = s, left = math.floor(s.count * made(s.recipeID)) })
            end
        end
    end
end

-- Prices a route and totals its materials. `c`: unit(itemID) (what one costs, the cheaper of buying and crafting it;
-- nil without a price), buy(itemID) (what one costs to buy; nil when nothing sells it), held(itemID),
-- made(recipeID), known and hasSpec (the character's), makeParts (true for Cheapest and Most Profit: a reagent that
-- costs less to make than to buy gets a step of its own just before the step that uses it, kind "part" with extra =
-- true and from = to, for what the route's own parts and the bags don't cover; calculated again on every pricing),
-- ownedFree (what is held costs nothing), sell (Most Profit: what a step makes is taken off its
-- cost, which can go below nothing), learnCost(recipeID, how) and rankCost(skillLine, step) (what training a rank
-- costs, the skill book it is learned from, and whether the price is 1.12's; a rank step gets them as cost (nil when
-- not known), book and classic). Each craft and part step gets count (whole crafts), mats { { itemID, need, parts (of it
-- made by an earlier step), buy (the rest), have (of that, held), cost } }, cost, unpriced (true when a reagent to
-- pay for has no price), learnCost (for a step that starts with learning the recipe), sale (Guide:Sale, craft steps
-- only, of what later steps don't use) and net (cost less the sale, with `sell`). The route gets brackets, one per rank it passes, in order:
-- { cap, cost (the steps' net), spend (their materials), sales (what they make sells for at best), learn (recipes
-- and ranks), items =
-- { { itemID, need, have, cost } } (the materials to bring, parts the route makes left out), recipes = { steps
-- that start with learning a recipe } }, and cost, spend and sales for the whole route (cost with the learning and
-- the ranks), unpriced (true when a reagent to pay for has no price) and oldDays (the age in days of the oldest
-- auction price paid at, nil when none is old; c.old(itemID) gives a reagent's).
function Guide:Price(route, c)
    canDisenchant = nil
    local planned = {}
    for _, s in ipairs(route.steps) do
        if not s.extra then planned[#planned + 1] = s end
    end
    route.steps = planned
    RoundCounts(route, c.made)
    KeepForLaterSteps(planned, c.made)
    local parts, held, brackets, byCap = {}, {}, {}, {}
    local steps, learned, making = {}, {}, {}
    local function Bracket(cap)
        local b = byCap[cap]
        if not b then
            b = { cap = cap, cost = 0, spend = 0, sales = 0, learn = 0, train = 0, items = {}, byItem = {}, recipes = {} }
            byCap[cap] = b
            brackets[#brackets + 1] = b
        end
        return b
    end
    route.cost, route.spend, route.sales, route.unpriced, route.oldDays = 0, 0, 0, nil, nil
    -- The tools the steps need, as the character stands now: one it holds or an earlier step makes is there; any
    -- other gets a step of its own just ahead of the first step that needs it (extra = true, from = to), kind "buy"
    -- for one a vendor sells and kind "part" with `tool` for one to make.
    local x = { skillLine = route.skillLine, from = route.from, known = c.known, hasSpec = c.hasSpec, learnable = Learnable,
        holds = c.holds or function() return false end, otherFaction = route.otherFaction, toolWays = {} }
    local tooled, madeItem = {}, {}
    -- How a reagent's recipe not known yet is learned, when a trainer teaches it by `skill`.
    local function Teach(id, skill)
        if not FP.RecipeYellow[id] or (c.skipped and c.skipped[id]) then return end
        local from, guess, how, _, learnAt = LearnFrom(x, id)
        if from and how == "trainer" and from <= skill then return { guess = guess, learnAt = learnAt } end
    end
    local function MissingTool(key)
        for v in (FP.ToolItems[key] or ""):gmatch("%d+") do
            if madeItem[tonumber(v)] then return end
        end
        local way = ToolWay(x, key)
        return way and way ~= "held" and way or nil
    end
    local function Step(s)
        local b = Bracket(s.bracket)
        if s.recipeID then
            for _, key in ipairs(ToolKeys(s.recipeID)) do
                local way = not tooled[key] and MissingTool(key)
                tooled[key] = true
                if way and way.buy then
                    Step({ kind = "buy", extra = true, itemID = way.buy, price = way.price, from = s.from, to = s.from, bracket = s.bracket })
                elseif way then
                    Step({ kind = "part", extra = true, tool = way.item, recipeID = way.make, from = s.from, to = s.from, crafts = 1,
                        count = 1, bracket = s.bracket, kept = 0, learn = not (way.known or learned[way.make]) or nil, how = way.how,
                        learnSkill = way.learnAt, guess = way.guess })
                end
            end
            if FP.RecipeOutputs[s.recipeID] then madeItem[FP.RecipeOutputs[s.recipeID]] = true end
            -- First the reagents it is cheaper to make: each a step of its own, ahead of this one.
            for _, r in ipairs(c.makeParts and FP.Uses:ReagentsOf(s.recipeID) or {}) do
                if held[r.itemID] == nil then held[r.itemID] = c.held(r.itemID) end
                local short = r.qty * s.count - (parts[r.itemID] or 0) - held[r.itemID]
                local maker, way
                if short > 0 and not making[r.itemID] then maker, way = Maker(route, c, r.itemID, learned, Teach, s.from) end
                if maker then
                    local n = math.ceil(short / c.made(maker) - 1e-6)
                    making[r.itemID] = true
                    Step({ kind = "part", extra = true, recipeID = maker, from = s.from, to = s.from, crafts = n, count = n,
                        bracket = s.bracket, kept = 0, learn = way and true or nil, how = way and "trainer" or nil,
                        learnSkill = way and way.learnAt or nil, guess = way and way.guess or nil })
                    making[r.itemID] = nil
                end
            end
            learned[s.recipeID] = true
            s.mats, s.cost, s.unpriced = {}, 0, nil
            for i, r in ipairs(FP.Uses:ReagentsOf(s.recipeID)) do
                local need = r.qty * s.count
                local fromParts = math.min(parts[r.itemID] or 0, need)
                parts[r.itemID] = (parts[r.itemID] or 0) - fromParts
                local buy = need - fromParts
                if held[r.itemID] == nil then held[r.itemID] = c.held(r.itemID) end
                local have = math.min(held[r.itemID], buy)
                held[r.itemID] = held[r.itemID] - have
                local charged = c.ownedFree and buy - have or buy
                local unit = c.unit(r.itemID)
                local cost = unit and unit * charged or 0
                if not unit and charged > 0 then s.unpriced = true end
                local days = unit and charged > 0 and c.old(r.itemID)
                if days then route.oldDays = math.max(route.oldDays or 0, days) end
                s.cost = s.cost + cost
                s.mats[i] = { itemID = r.itemID, need = need, parts = fromParts, buy = buy, have = have, cost = cost }
                if buy > 0 then
                    local e = b.byItem[r.itemID]
                    if not e then
                        e = { itemID = r.itemID, need = 0, have = 0, cost = 0 }
                        b.byItem[r.itemID] = e
                        b.items[#b.items + 1] = e
                    end
                    e.need, e.have, e.cost = e.need + buy, e.have + have, e.cost + cost
                end
            end
            if s.kind == "part" then
                local item = FP.RecipeOutputs[s.recipeID]
                parts[item] = (parts[item] or 0) + math.floor(s.count * c.made(s.recipeID))
                s.sale = nil
            else
                local item = FP.RecipeOutputs[s.recipeID]
                if s.kept > 0 then parts[item] = (parts[item] or 0) + s.kept end
                s.sale = c.sale and self:Sale(s.recipeID, s.count - s.kept / c.made(s.recipeID)) or nil
            end
            s.learnCost = s.learn and c.learnCost(s.recipeID, s.how) or nil
            local sold = s.sale and s.sale.bestValue or 0
            s.net = s.cost - (c.sell and sold or 0)
            if s.learn then b.recipes[#b.recipes + 1] = s end
            b.cost, b.learn = b.cost + s.net, b.learn + (s.learnCost or 0)
            b.spend, b.sales = b.spend + s.cost, b.sales + sold
            route.cost = route.cost + s.net + (s.learnCost or 0)
            route.spend, route.sales = route.spend + s.cost + (s.learnCost or 0), route.sales + sold
            route.unpriced = route.unpriced or s.unpriced
        elseif s.kind == "rank" then
            -- Training it is paid once, counted with the learning (b.learn); b.train is its share of that.
            s.cost, s.book, s.classic = c.rankCost(route.skillLine, s)
            if s.cost then
                b.learn, b.train = b.learn + s.cost, b.train + s.cost
                route.cost, route.spend = route.cost + s.cost, route.spend + s.cost
            end
        elseif s.kind == "buy" then
            -- A tool to buy is listed with the rank's materials, at its vendor's price.
            s.cost = s.price
            b.items[#b.items + 1] = { itemID = s.itemID, need = 1, have = 0, cost = s.price }
            b.cost, b.spend = b.cost + s.price, b.spend + s.price
            route.cost, route.spend = route.cost + s.price, route.spend + s.price
        end
        steps[#steps + 1] = s
    end
    for _, s in ipairs(planned) do Step(s) end
    route.steps = steps
    route.brackets = brackets
end

---------------------------------------------------------------------------
-- The plan kept. Once the player acts on a route (a step queued, a skill up) its steps are kept, as
-- FP.db.guidePlans[character key][skill line] = { goal, from, time (when it was calculated), steps }, and Guide:For
-- gives that route back, moved on to the skill now and priced at today's prices, until Guide:Forget. Calculated again
-- at every new price, the list changed under players who had bought its materials (seen 2026-12-08).
---------------------------------------------------------------------------
local PLAN_FIELDS = { "kind", "recipeID", "from", "to", "crafts", "bracket", "learn", "how", "learnSkill", "guess", "tool",
    "added", "rank", "cap", "skill", "level" }

local function SavePlan(route)
    local steps = {}
    for _, s in ipairs(route.steps) do
        if not s.extra then -- those are calculated at every pricing
            local copy = {}
            for _, k in ipairs(PLAN_FIELDS) do copy[k] = s[k] end
            steps[#steps + 1] = copy
        end
    end
    local all, key = FP.db.guidePlans, SkipKey(route.who)
    all[key] = all[key] or {}
    all[key][route.skillLine] = { goal = route.goal, from = route.from, time = route.time, steps = steps }
end

-- Keeps the route's steps from now on.
function Guide:Lock(route)
    route.locked = true
    SavePlan(route)
end

-- Drops the plan kept for `who`, so its route is calculated again.
function Guide:Forget(who)
    local all, key = FP.db.guidePlans, SkipKey(who)
    local own = all[key]
    if own then
        own[who.skillLine] = nil
        if next(own) == nil then all[key] = nil end
    end
end

-- The route of a kept plan as the character stands now: ranks trained and recipes learned since are taken off, and
-- it is moved on to the skill now. nil when nothing is left of it.
local function Restore(self, who, goal, plan, c, o, priced)
    local steps = {}
    for _, p in ipairs(plan.steps) do
        if not (p.kind == "rank" and p.cap <= who.maxRank) then
            local s = {}
            for _, k in ipairs(PLAN_FIELDS) do s[k] = p[k] end
            if s.learn and who.known(s.recipeID) then s.learn = nil end
            steps[#steps + 1] = s
        end
    end
    local route = { skillLine = who.skillLine, from = plan.from, to = MAX_SKILL, steps = steps, bonus = who.bonus,
        otherFaction = o.otherFaction, priced = priced, goal = goal, who = who, context = c, locked = true, time = plan.time }
    if o.from > plan.from then return self:Advance(route, o.from) and route or nil end
    self:Price(route, c)
    for _, s in ipairs(route.steps) do
        if s.kind ~= "rank" then
            SavePlan(route)
            return route
        end
    end
end

-- What working a kept route out again would save, in copper, or nil when the new route is the same, saves next to
-- nothing or can't be compared. Both are counted at what is still to buy, so materials already bought for the kept
-- route weigh against leaving it.
local SAVING_MIN, SAVING_SHARE = 100, 0.01
function Guide:Better(route)
    if not (route.locked and route.priced) or route.goal == "crafts" then return end
    local fresh = self:For(route.who, route.goal, true)
    local function Crafts(r)
        local out = {}
        for _, s in ipairs(r.steps) do
            if s.recipeID and not s.extra then out[#out + 1] = s end
        end
        return out
    end
    local a, b = Crafts(route), Crafts(fresh)
    local same = #a == #b
    for i = 1, same and #a or 0 do
        if a[i].recipeID ~= b[i].recipeID or a[i].from ~= b[i].from or a[i].to ~= b[i].to then same = false break end
    end
    if same then return end
    local function Outlay(r)
        self:Price(r, setmetatable({ ownedFree = true }, { __index = r.context }))
        local cost, unpriced = r.cost, r.unpriced
        self:Reprice(r)
        return cost, unpriced
    end
    local old, oldUnpriced = Outlay(route)
    local new, newUnpriced = Outlay(fresh)
    if newUnpriced and not oldUnpriced then return end
    local saving = old - new
    return saving >= math.max(SAVING_MIN, math.abs(old) * SAVING_SHARE) and saving or nil
end

-- Whether `who` has a tool. It counts where the character itself has it: bags, bank, mailbox, or worn (the crafted
-- hammers are weapons; only this character's worn items are known). Another character's tool does not count, though
-- its materials do when alts count toward planning: it needs its rod itself (seen 2026-12-04, an enchanter's rod
-- left the rod step out of another character's Enchanting route).
local function HoldsOf(who)
    return function(itemID)
        if who.key then return FP.Planner:HeldInAll(who.key, itemID) > 0 end
        local _, _, total, mail = FP.Inv:Owned(itemID)
        return total + mail > 0 or C_Item.GetItemCount(itemID) > 0
    end
end

local function OtherFaction(who)
    return who.key and FP.Alts:IsOtherFaction(FP.db.characters[who.key]) or false
end

-- The recipes that can be added to the route of `who` (Guide:SetAdded), as recipe IDs in the profession's order:
-- any that still gives skill ups and the character can use or come to use, however it is learned, cooldown or not.
-- Left out: gray ones, another specialization's or the other faction's, those for items nobody has found, and
-- those needing a tool there is no way to.
local ANY_ADDED = setmetatable({}, { __index = function() return 1 end })
local function AddContext(who)
    return { skillLine = who.skillLine, from = math.max(1, who.rank), known = who.known, hasSpec = who.hasSpec,
        holds = HoldsOf(who), learnable = Learnable, otherFaction = OtherFaction(who), toolWays = {}, added = ANY_ADDED }
end

local function CanAdd(x, id)
    return FP.RecipeYellow[id] and FP.RecipeGray[id] > x.from and LearnFrom(x, id) and true or false
end

function Guide:Addable(who)
    local x = AddContext(who)
    local out = {}
    for _, id in ipairs(FP.LineRecipes(who.skillLine)) do
        if CanAdd(x, id) then out[#out + 1] = id end
    end
    return out
end

-- Whether one recipe of the profession of `who` can be added to its route.
function Guide:CanAdd(who, recipeID) return CanAdd(AddContext(who), recipeID) end

-- The profession with a route that a recipe belongs to, as its skill line; nil for any other recipe.
local recipeLine
function Guide:LineOf(recipeID)
    if not recipeLine then
        recipeLine = {}
        for line in pairs(COVERED) do
            for _, id in ipairs(FP.LineRecipes(line)) do recipeLine[id] = line end
        end
    end
    return recipeLine[recipeID]
end

-- The route of `who` (an entry of Guide:Subjects) from its skill now, priced. `goal` is "cheapest" (the least spent
-- on materials and recipes), "profit" (the most left after selling what the crafts make, each the best way) or
-- "crafts"; without prices (no Auctionator, or it is switched off) the route is the one with the fewest crafts and
-- its steps carry no costs (route.priced is false).
-- A plan kept for it (Guide:Lock) is given back in place of a new route, unless `fresh`.
function Guide:For(who, goal, fresh)
    local P, db = FP.Prices, FP.db
    local priced = P:Available()
    canDisenchant = nil
    local function Made(recipeID) return P:AverageMade(recipeID) end
    local function Unit(itemID) return (P:ReagentUnit(itemID)) end
    local function Buy(itemID) return (P:BuyUnit(itemID)) end
    local function HeldBy(itemID) return self:Held(who, itemID) end
    -- Days since a reagent's auction price was seen, when it is priced at auction and that price is old.
    local function OldDays(itemID)
        local _, source = P:ReagentUnit(itemID)
        return source == "auction" and P:OldDays(itemID) or nil
    end
    local Holds = HoldsOf(who)
    local o = { skillLine = who.skillLine, from = math.max(1, who.rank), maxRank = who.maxRank, bonus = who.bonus,
        otherFaction = OtherFaction(who), holds = Holds,
        known = who.known, hasSpec = who.hasSpec, made = Made, skipped = self:Skipped(who), added = self:Added(who),
        current = Current(who, who.skillLine), held = HeldBy }
    local c = { unit = priced and Unit or function() end, buy = priced and Buy or function() end, held = HeldBy, holds = Holds, made = Made, ownedFree = db.ownedFree,
        skipped = self:Skipped(who),
        known = who.known, hasSpec = who.hasSpec, makeParts = priced and goal ~= "crafts",
        sell = priced and goal == "profit", sale = priced, learnCost = LearnCost, rankCost = RankCost, old = OldDays }
    local route
    local plan = not fresh and FP.db.guidePlans[SkipKey(who)]
    plan = plan and plan[who.skillLine]
    if plan and plan.goal == goal and o.from >= plan.from then
        route = Restore(self, who, goal, plan, c, o, priced)
        if route then return route end
        self:Forget(who)
    end
    if priced and goal ~= "crafts" then
        o.unit, o.learnCost = Unit, LearnCost
        if goal == "profit" then
            o.sale = function(recipeID)
                local v = self:Sale(recipeID, 1)
                return v and v.bestValue or 0
            end
        end
        if db.ownedFree then
            -- What is held is free only as far as it goes, and how far depends on the route: each pass prices a
            -- reagent by the share of it the pass before had to buy, starting from "free if any is held".
            o.factor = setmetatable({}, { __index = function(t, itemID)
                local share = HeldBy(itemID) > 0 and 0 or 1
                t[itemID] = share
                return share
            end })
            for _ = 1, 2 do
                route = self:Route(o)
                self:Price(route, c)
                local need, have = {}, {}
                for _, b in ipairs(route.brackets) do
                    for _, e in ipairs(b.items) do
                        need[e.itemID], have[e.itemID] = (need[e.itemID] or 0) + e.need, (have[e.itemID] or 0) + e.have
                    end
                end
                for itemID, n in pairs(need) do o.factor[itemID] = (n - have[itemID]) / n end
            end
        end
    end
    route = self:Route(o)
    self:Price(route, c)
    route.priced, route.goal, route.who = priced, goal, who
    route.context = c
    route.time = time()
    return route
end

-- Prices a route again after the bags, the bank or the prices changed, without calculating the route again.
function Guide:Reprice(route) self:Price(route, route.context) end

-- Moves a route on to `skill` after skill ups, without calculating it again: the steps behind it go, and the one
-- it is in keeps the crafts still expected of it. Returns false when the route has no step left.
-- Added crafts keep their count, which only crafting them lowers (Guide:Crafted). When the skill has passed their
-- step with crafts still to make, the route no longer holds them: it is dropped (false), to be calculated again.
function Guide:Advance(route, skill)
    local steps, current = {}, nil
    local added = self:Added(route.who)
    for _, s in ipairs(route.steps) do
        if s.kind == "craft" and s.from < skill and s.to > skill then current = s.recipeID end
        if s.kind == "rank" then
            steps[#steps + 1] = s
            s.skill = math.max(s.skill, skill)
        elseif s.added and s.from == s.to then
            -- No skill up is counted on: it stays, at the skill now.
            if s.from < skill then s.from, s.to, s.bracket = skill, skill, Guide.Bracket(skill) end
            steps[#steps + 1] = s
        elseif s.added and s.to <= skill and added and added[s.recipeID] then
            if route.locked then self:Forget(route.who) end
            return false
        elseif s.to > skill then
            if s.from < skill then
                if s.kind == "part" then
                    s.crafts = s.crafts * (s.to - skill) / (s.to - s.from)
                elseif s.kind == "craft" and not s.added then
                    local crafts = 0
                    for at = skill, s.to - 1 do crafts = crafts + 1 / FP.Recipes:SkillUpChance(s.recipeID, at, route.bonus) end
                    s.crafts = crafts
                end
                s.from = skill
            end
            steps[#steps + 1] = s
        end
    end
    route.steps, route.from = steps, skill
    SetCurrent(route.who, route.skillLine, current)
    self:Reprice(route)
    for _, s in ipairs(steps) do
        if s.kind ~= "rank" then
            if route.locked then SavePlan(route) end
            return true
        end
    end
    if route.locked then self:Forget(route.who) end
    return false
end

---------------------------------------------------------------------------
-- Handing steps to the Crafting Queue
---------------------------------------------------------------------------
-- What the queue keeps of a recipe (as Queue:InfoFor gives for the open profession), from the recipe data, so a
-- step can be queued whatever profession is open and whether or not the recipe is learned.
function Guide:QueueInfo(recipeID, skillLine)
    local made = FP.RecipeOutputs[recipeID]
    local reagents = {}
    for i, r in ipairs(FP.Uses:ReagentsOf(recipeID)) do reagents[i] = { itemID = r.itemID, qty = r.qty } end
    return { id = recipeID, name = C_Spell.GetSpellName(recipeID) or "?", skillLine = skillLine, reagents = reagents,
        icon = FP.RecipeIcon(recipeID),
        output = made and { itemID = made, qty = (FP.Recipes:OutputQuantity(recipeID)) } or nil,
        enchant = not made and skillLine == FP.ENCHANTING or nil }
end

-- Puts the route's given steps on the queue of the character the route is for, in order, each recipe once: its
-- entry is raised to the crafts the steps ask (never lowered), and a recipe crafted for its skill ups carries the
-- skill its last step ends at, where the queue stops it (Core/QueueRunner.lua). That includes a step whose items later
-- steps use (kind "part" without `extra`): stopped early, the route asks for the rest when it is next priced, as the
-- part step ahead of the step that uses them. Only those part steps (`extra`, materials for the step right after)
-- and the crafts the character added (`added`) are made in full, and a recipe queued as one is made in full
-- whatever else it is queued as. A step's recipe that
-- is not learned and comes from a vendor's recipe item goes on the shopping list (ListRecipes). Returns the recipes
-- and the crafts added, and the recipe items listed.
function Guide:QueueSteps(route, steps)
    local who = route.who
    local byRecipe, order = {}, {}
    for _, s in ipairs(steps) do
        if s.recipeID then
            local e = byRecipe[s.recipeID]
            if not e then
                e = { crafts = 0 }
                byRecipe[s.recipeID] = e
                order[#order + 1] = s.recipeID
            end
            e.crafts = e.crafts + s.count
            if s.extra or s.added then e.part = true else e.untilSkill = math.max(e.untilSkill or 0, s.to) end
        end
    end
    local crafts = 0
    for _, recipeID in ipairs(order) do
        local e = byRecipe[recipeID]
        crafts = crafts + FP.Queue:SetGuide(self:QueueInfo(recipeID, route.skillLine), e.crafts, not e.part and e.untilSkill or nil, who.key)
    end
    -- A recipe is queued where its first step stands, or where it already was on the queue, so what makes the
    -- reagents of its later steps may have landed after it.
    FP.Queue:OrderByDependency(who.key)
    local listed = ListRecipes(self, who, steps)
    if who.key then FP.Outgoing:AnnouncePlan(who.key) end
    FP:Changed("queue")
    return #order, crafts, listed
end
