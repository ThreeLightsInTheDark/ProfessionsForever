local _, FP = ...

-- The leveling route of a profession, worked out from the recipe data: which recipe to craft over which stretch of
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

-- The skill a trainer asks for the recipe; nil when no trainer teaches it. The second result is true when it is an
-- estimate: nothing says what the trainer asks, or the only value known is 1.12's and Forever has the recipe yellow
-- before that skill, so the trainer must ask less. Recipes whose skill was seen in Forever are mostly orange for as long as they then stay yellow and
-- green, so that is the estimate.
local function TrainerSkill(recipeID)
    if not FP.Waypoint.HasTrainer(recipeID) then return end
    local skill, _, seen = FP.Waypoint.TrainerLearn(recipeID)
    local yellow, gray = FP.RecipeYellow[recipeID], FP.RecipeGray[recipeID]
    if skill and (seen or skill <= yellow) then return skill end
    if not skill and FP.RecipeMinSkill[recipeID] then return FP.RecipeMinSkill[recipeID] end
    return math.max(1, yellow - (gray - yellow)), true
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
    local yellow, gray = FP.RecipeYellow[recipeID], FP.RecipeGray[recipeID]
    return TrainerSkill(recipeID) or FP.RecipeMinSkill[recipeID] or math.max(1, yellow - (gray - yellow))
end

-- How a recipe that is not known is learned, for the route: the skill it can be learned at, whether that skill is an
-- estimate, and "trainer" or "vendor". A trainer first; else a vendor of your faction that always has its recipe
-- item (no limited supply, seen in stock, its holiday on). Drops, quests and limited supplies are not counted on.
local function Learnable(recipeID)
    local skill, guess = TrainerSkill(recipeID)
    if skill then return skill, guess, "trainer" end
    if FP.Waypoint.SteadyVendor(recipeID) then
        local yellow, gray = FP.RecipeYellow[recipeID], FP.RecipeGray[recipeID]
        local need = FP.RecipeMinSkill[recipeID]
        if need then return need, nil, "vendor" end
        return math.max(1, yellow - (gray - yellow)), true, "vendor"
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
    ways[key] = false -- while it is worked out, so a tool whose recipe needs the tool itself has no way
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
-- "vendor"), whether it is known, and the skill it is learned at (nil for a known one).
function LearnFrom(x, id)
    local spec = FP.RecipeSpecialization[id]
    if (spec and not x.hasSpec(spec)) or FP.RecipeOtherFaction(id, x.otherFaction) then return end
    local known = x.known(id) or Starter(id) or false
    local from, guess, how, learnAt = x.from, nil, nil, nil
    if not known then
        -- What makes an item nobody has found yet can't be learned from anyone seen in Forever.
        if FP.RecipeHidden(id) then return end
        learnAt, guess, how = x.learnable(id)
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
    local memo, busy, Mats = {}, {}, nil
    local function Unit(itemID)
        if memo[itemID] ~= nil then return memo[itemID] or nil end
        local unit = o.unit(itemID)
        if not unit and makers[itemID] and not busy[itemID] then
            busy[itemID] = true
            for _, c in ipairs(makers[itemID]) do
                local cost, unpriced = Mats(c)
                local each = cost / o.made(c.id)
                if not unpriced and not (unit and unit <= each) then unit = each end
            end
            busy[itemID] = nil
        end
        if not busy[itemID] then
            busy[itemID] = true
            for _, id in ipairs(LineMakers(o.skillLine)[itemID] or {}) do
                if CanCraft(o, id) then
                    local cost, unpriced = Mats({ id = id })
                    local each = cost / o.made(id)
                    if not unpriced and not (unit and unit <= each) then unit = each end
                end
            end
            busy[itemID] = nil
        end
        memo[itemID] = unit or false
        return unit
    end
    function Mats(c)
        local total, unpriced = 0, false
        for _, r in ipairs(FP.Uses:ReagentsOf(c.id)) do
            local unit = Unit(r.itemID)
            if unit then
                total = total + unit * r.qty * (o.factor and o.factor[r.itemID] or 1)
            else
                total, unpriced = total + UNPRICED * r.qty, true
            end
        end
        return total, unpriced
    end
    for _, c in ipairs(list) do
        c.mats, c.unpriced = Mats(c)
        c.cost = o.sale and c.mats - o.sale(c.id) or math.max(1, c.mats)
    end
end

-- The recipes the route may use: { id, from (the skill it can be crafted from), gray, cost (of one craft), learn
-- (the one-time cost when not known), known, how ("trainer" or "vendor" for one to learn), guess (true when `from`
-- is an estimate), chance ([skill] = the chance of a skill up there, 0 before `from` and once gray), point ([skill]
-- = what a point of skill there counts as) }. Known recipes,
-- those that come with the profession, and those a trainer teaches or a vendor always sells; none with a cooldown,
-- none of a specialization the character doesn't have, none already gray.
local function Candidates(o)
    local out = {}
    for _, id in ipairs(FP.LineRecipes(o.skillLine)) do
        local spec = FP.RecipeSpecialization[id]
        local gray = FP.RecipeGray[id]
        if FP.RecipeYellow[id] and gray > o.from and not FP.CooldownData[id] and not (spec and not o.hasSpec(spec)) then
            local from, guess, how, known, learnAt = LearnFrom(o, id)
            if from then
                local c = { id = id, from = from, gray = gray, learn = known and 0 or o.learnCost(id, how), known = known,
                    how = how, guess = guess, learnAt = learnAt, chance = {} }
                for s = o.from, o.to - 1 do
                    c.chance[s] = s >= from and FP.Recipes:SkillUpChance(id, s, o.bonus) or 0
                end
                out[#out + 1] = c
            end
        end
    end
    table.sort(out, function(a, b) return a.id < b.id end)
    PriceCandidates(o, out)
    -- c.point[skill]: what the point of skill there counts as with this recipe.
    for _, c in ipairs(out) do
        c.point = {}
        for s = o.from, o.to - 1 do
            local chance = c.chance[s]
            if chance > 0 then
                if c.cost >= 0 then
                    c.point[s] = c.cost / chance
                elseif chance >= PROFIT_FLOOR then
                    c.point[s] = c.cost / math.max(chance, PROFIT_CHANCE)
                else
                    c.point[s] = c.mats / chance
                end
            end
        end
    end
    -- [skill] = the indexes of the candidates that give a skill up there.
    o.active = {}
    for s = o.from, o.to - 1 do o.active[s] = {} end
    for i, c in ipairs(out) do
        for s = math.max(o.from, c.from), math.min(c.gray, o.to) - 1 do
            if c.chance[s] > 0 then table.insert(o.active[s], i) end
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
-- parts) }, in skill order. `fixed[s]` is the block that holds point s.
local function Stretches(o, points, fixed)
    local out, last = {}, nil
    for s = o.from, o.to - 1 do
        local block = fixed[s]
        local c = block and block.c or points[s] or nil
        if not (last and last.c == c and last.block == block) then
            last = { c = c, from = s, to = s, crafts = 0, part = block and true or nil, block = block }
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
        if item and FP.ReagentUses[item] and not (makers[item] and makers[item].from <= c.from) then makers[item] = c end
    end
    return makers
end

-- The crafts of a stretch that come at skill `a` or later.
local function CraftsFrom(st, a)
    if a <= st.from then return st.crafts end
    if st.part then return st.crafts * (st.to - a) / (st.to - st.from) end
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

local function PlaceBlocks(o, need, costs)
    local order = {}
    for c in pairs(need) do order[#order + 1] = c end
    table.sort(order, function(x, y) if x.from ~= y.from then return x.from < y.from end return x.id < y.id end)
    local blocks, taken = {}, {}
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
--   it costs once; default nothing) and learnable(recipeID) (default: a trainer or a steady vendor).
-- Returns { skillLine, from, to, crafts, steps }, the steps in the order to do them, none crossing a rank's cap:
--   { kind = "craft", recipeID, from, to, crafts, bracket, learn, how, learnSkill, guess }  craft the recipe from
--       skill `from` to `to`, about `crafts` times; `learn` is true when it has to be learned first, `how` says from
--       a "trainer" or a "vendor", `learnSkill` is the skill it can be learned at and `guess` is true when that
--       skill is an estimate; `bracket` is the cap of the rank the step is in;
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
    if o.unit then
        local all = {}
        for i, c in ipairs(list) do all[i] = c.mats end
        table.sort(all)
        o.switch, o.gap = (all[math.ceil(#all / 2)] or 0) * SWITCH_SHARE, GAP_COPPER
    end

    local plain, costs = {}, {}
    Solve(o, list, o.from, o.to, plain, costs)
    local points, blocks, fixed = plain, {}, {}
    local stretches = Stretches(o, points, fixed)
    for _ = 1, ROUNDS do
        local newBlocks, taken = PlaceBlocks(o, Demand(o, stretches, makers, byId), costs)
        if SameBlocks(newBlocks, blocks) then break end
        blocks, fixed, points = newBlocks, taken, {}
        local a = o.from
        for s = o.from, o.to do -- solve each run of points between the blocks
            if s == o.to or fixed[s] then
                if s > a then Solve(o, list, a, s, points, {}) end
                a = s + 1
            end
        end
        stretches = Stretches(o, points, fixed)
    end

    local steps, crafts, learned = {}, 0, {}
    local ranks, nextRank = RankSteps(o), 1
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
            local c = whole.c
            if c then
                local n = CraftsFrom(whole, a) - (b < whole.to and CraftsFrom(whole, b) or 0)
                steps[#steps + 1] = { kind = whole.part and "part" or "craft", recipeID = c.id, from = a, to = b,
                    crafts = n, bracket = cap, learn = not c.known and not learned[c] or nil, how = c.how,
                    learnSkill = c.learnAt, guess = c.guess, tool = whole.block and whole.block.tool or nil }
                learned[c] = true
                crafts = crafts + n
            else
                steps[#steps + 1] = { kind = "gap", from = a, to = b, bracket = cap }
            end
            a = b
        end
    end
    for i = nextRank, #ranks do steps[#steps + 1] = ranks[i] end
    return { skillLine = o.skillLine, from = o.from, to = o.to, crafts = crafts, steps = steps, bonus = o.bonus,
        otherFaction = o.otherFaction }
end

---------------------------------------------------------------------------
-- Whose route: the character's own professions, ones it has not learned, and other characters' professions
---------------------------------------------------------------------------
-- Everything a route can be worked out for, in the order a picker lists them: { key (another character's; nil for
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

-- What learning a recipe costs once, in copper: the trainer's price, or the recipe item's at its vendor.
local function LearnCost(recipeID, how)
    if how == "trainer" then
        local _, cost = FP.Waypoint.TrainerLearn(recipeID)
        return cost or 0
    end
    local best
    for _, item in ipairs(FP.Waypoint.RecipeItemsOf(recipeID)) do
        local price = FP.Prices:VendorUnit(item)
        if not price then
            local sell = select(11, C_Item.GetItemInfo(item))
            if sell then price = sell * RECIPE_MARKUP else C_Item.RequestLoadItemDataByID(item) end
        end
        if price and not (best and best <= price) then best = price end
    end
    return best or 0
end

-- Whether disenchanting counts as a way to sell: this character or another of yours has Enchanting. Looked up once
-- for each route worked out or priced.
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
-- reagent of the recipe has one: a recipe the character can craft or the route has learned by then. nil when buying
-- is the better way: also when both cost the same, as the craft gives no skill up. Making is set against what the
-- reagent costs to buy (c.buy), not against c.unit, which is already the cheaper of buying and crafting.
local function Maker(route, c, itemID, learned)
    local price, best, bestEach = c.buy(itemID), nil, nil
    for _, id in ipairs(LineMakers(route.skillLine)[itemID] or {}) do
        if learned[id] or CanCraft(c, id) then
            local cost = 0
            for _, r in ipairs(FP.Uses:ReagentsOf(id)) do
                local unit = c.unit(r.itemID)
                cost = unit and cost and cost + unit * r.qty
            end
            local each = cost and cost / c.made(id)
            if each and not (price and price <= each) and not (bestEach and bestEach <= each) then best, bestEach = id, each end
        end
    end
    return best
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
-- true and from = to, for what the route's own parts and the bags don't cover; worked out again on every pricing),
-- ownedFree (what is held costs nothing), sell (Most Profit: what a step makes is taken off its
-- cost, which can go below nothing), and learnCost(recipeID, how). Each craft and part step gets count (whole crafts), mats { { itemID, need, parts (of it
-- made by an earlier step), buy (the rest), have (of that, held), cost } }, cost, unpriced (true when a reagent to
-- pay for has no price), learnCost (for a step that starts with learning the recipe), sale (Guide:Sale, craft steps
-- only, of what later steps don't use) and net (cost less the sale, with `sell`). The route gets brackets, one per rank it passes, in order:
-- { cap, cost (the steps' net), spend (their materials), sales (what they make sells for at best), learn, items =
-- { { itemID, need, have, cost } } (the materials to bring, parts the route makes left out), recipes = { steps
-- that start with learning a recipe } }, and cost, spend and sales for the whole route (cost with the learning).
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
            b = { cap = cap, cost = 0, spend = 0, sales = 0, learn = 0, items = {}, byItem = {}, recipes = {} }
            byCap[cap] = b
            brackets[#brackets + 1] = b
        end
        return b
    end
    route.cost, route.spend, route.sales, route.unpriced = 0, 0, 0, nil
    -- The tools the steps need, as the character stands now: one it holds or an earlier step makes is there; any
    -- other gets a step of its own just ahead of the first step that needs it (extra = true, from = to), kind "buy"
    -- for one a vendor sells and kind "part" with `tool` for one to make.
    local x = { skillLine = route.skillLine, from = route.from, known = c.known, hasSpec = c.hasSpec, learnable = Learnable,
        holds = c.holds or function() return false end, otherFaction = route.otherFaction, toolWays = {} }
    local tooled, madeItem = {}, {}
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
                local maker = short > 0 and not making[r.itemID] and Maker(route, c, r.itemID, learned)
                if maker then
                    local n = math.ceil(short / c.made(maker) - 1e-6)
                    making[r.itemID] = true
                    Step({ kind = "part", extra = true, recipeID = maker, from = s.from, to = s.from, crafts = n, count = n,
                        bracket = s.bracket, kept = 0 })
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

-- The route of `who` (an entry of Guide:Subjects) from its skill now, priced. `goal` is "cheapest" (the least spent
-- on materials and recipes), "profit" (the most left after selling what the crafts make, each the best way) or
-- "crafts"; without prices (no Auctionator, or it is switched off) the route is the one with the fewest crafts and
-- its steps carry no costs (route.priced is false).
function Guide:For(who, goal)
    local P, db = FP.Prices, FP.db
    local priced = P:Available()
    canDisenchant = nil
    local function Made(recipeID) return P:AverageMade(recipeID) end
    local function Unit(itemID) return (P:ReagentUnit(itemID)) end
    local function Buy(itemID) return (P:BuyUnit(itemID)) end
    local function HeldBy(itemID) return self:Held(who, itemID) end
    -- A tool counts where the character itself has it: bags, bank, mailbox, or worn (the crafted hammers are
    -- weapons; only this character's worn items are known). Another character's tool does not count, though its
    -- materials do when alts count toward planning: it needs its rod itself (seen 2026-12-04, an enchanter's rod
    -- left the rod step out of another character's Enchanting route).
    local function Holds(itemID)
        if who.key then return FP.Planner:HeldInAll(who.key, itemID) > 0 end
        local _, _, total, mail = FP.Inv:Owned(itemID)
        return total + mail > 0 or C_Item.GetItemCount(itemID) > 0
    end
    local o = { skillLine = who.skillLine, from = math.max(1, who.rank), maxRank = who.maxRank, bonus = who.bonus,
        otherFaction = who.key and FP.Alts:IsOtherFaction(FP.db.characters[who.key]) or false, holds = Holds,
        known = who.known, hasSpec = who.hasSpec, made = Made }
    local c = { unit = priced and Unit or function() end, buy = priced and Buy or function() end, held = HeldBy, holds = Holds, made = Made, ownedFree = db.ownedFree,
        known = who.known, hasSpec = who.hasSpec, makeParts = priced and goal ~= "crafts",
        sell = priced and goal == "profit", sale = priced, learnCost = LearnCost }
    local route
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
    return route
end

-- Prices a route again after the bags, the bank or the prices changed, without working the route out again.
function Guide:Reprice(route) self:Price(route, route.context) end

-- Moves a route on to `skill` after skill ups, without working it out again: the steps behind it go, and the one
-- it is in keeps the crafts still expected of it. Returns false when the route has no step left.
function Guide:Advance(route, skill)
    local steps = {}
    for _, s in ipairs(route.steps) do
        if s.kind == "rank" then
            steps[#steps + 1] = s
            s.skill = math.max(s.skill, skill)
        elseif s.to > skill then
            if s.from < skill then
                if s.kind == "part" then
                    s.crafts = s.crafts * (s.to - skill) / (s.to - s.from)
                elseif s.kind == "craft" then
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
    self:Reprice(route)
    for _, s in ipairs(steps) do
        if s.kind ~= "rank" then return true end
    end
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
        icon = made and C_Item.GetItemIconByID(made) or C_Spell.GetSpellTexture(recipeID),
        output = made and { itemID = made, qty = (FP.Recipes:OutputQuantity(recipeID)) } or nil,
        enchant = not made and skillLine == FP.ENCHANTING or nil }
end

-- Puts the route's given steps on the queue of the character the route is for, in order, each recipe once: its
-- entry is raised to the crafts the steps ask (never lowered), and a recipe crafted for its skill ups carries the
-- skill its last step ends at, where the queue stops it (Core/QueueRunner.lua). That includes a step whose items later
-- steps use (kind "part" without `extra`): stopped early, the route asks for the rest when it is next priced, as the
-- part step ahead of the step that uses them. Only those part steps (`extra`, materials for the step right after)
-- are made in full, and a recipe queued as one is made in full whatever else it is queued as. Returns the recipes
-- and the crafts added.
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
            if s.extra then e.part = true else e.untilSkill = math.max(e.untilSkill or 0, s.to) end
        end
    end
    local crafts = 0
    for _, recipeID in ipairs(order) do
        local e = byRecipe[recipeID]
        crafts = crafts + FP.Queue:SetGuide(self:QueueInfo(recipeID, route.skillLine), e.crafts, not e.part and e.untilSkill or nil, who.key)
    end
    if who.key then FP.Outgoing:AnnouncePlan(who.key) end
    FP:Changed("queue")
    return #order, crafts
end
