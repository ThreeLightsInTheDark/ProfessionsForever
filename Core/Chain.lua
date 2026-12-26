local _, FP = ...
local L = FP.L

-- Recipe chaining: a reagent you are short of but know how to craft is crafted first.
local Chain = {}
FP.Chain = Chain

local MAX_DEPTH = 6

-- The leather conversions: Light Leather from Ruined Leather Scraps, then each leather from the one below it. Each
-- takes 3 to 6 of what it uses, so a chain of them multiplies: 90 Rugged Leather traced down to Light Leather is over
-- 80,000 crafts. db.leatherChainDepth is how many of them in a row a plan may add.
local LEATHER_CONVERSION = { [2881] = true, [20648] = true, [20649] = true, [20650] = true, [22331] = true }

-- chardb.makes[itemID] is the queue's description of a recipe (Queue:InfoFor) that makes the item, kept for every
-- learned recipe of a profession you have opened, so a reagent can be traced to a recipe in a profession that isn't
-- open now.
local recorded = {}

function Chain:Record()
    local R, makes = FP.Recipes, FP.chardb.makes
    if not FP.Queue:CurrentSkillLine() then return end
    for _, e in ipairs(R.list) do
        if e.learned and not recorded[e.id] and #R:GetReagents(e.id) > 0 and not R:IsEnchant(e.id) then
            local info = FP.Queue:InfoFor(e.id)
            if info and info.output then
                recorded[e.id] = true
                local old = makes[info.output.itemID]
                if not old or e.id <= old.id then makes[info.output.itemID] = info end
            end
        end
    end
end

-- The recipe that makes the item, when you still know one: a dropped profession takes its recipes with it, and
-- learning it again doesn't bring them back.
function Chain:Maker(itemID)
    local info = FP.chardb.makes[itemID]
    return info and IsPlayerSpell(info.id) and info or nil
end

-- What planning counts as already held of an item: bags, bank and mailbox, and what other characters supply when alts
-- count toward planning (Planner:AltSupply, which follows the amounts chosen by hand in the Transfer Planner).
function Chain:Held(itemID)
    local _, _, total, mail = FP.Inv:Owned(itemID)
    return total + mail + FP.Planner:AltSupply(itemID)
end

-- A plan in the making. supply[itemID] is what is left of an item, first asked from init(itemID). want holds the
-- crafts to add, [recipeID] = { recipe, crafts }, and order lists them with makers before the crafts that use them.
-- short[itemID] is what would still be missing, buy the ones of those that could be crafted but cost less to buy,
-- cost what the short ones cost to buy, and unpriced whether one of them has no price. A trial (CheaperToBuy) adds
-- to cost what the held materials it takes would cost to buy, when they aren't counted as free.
local function NewPlan(init, supply, trial)
    return { init = init, supply = supply or {}, want = {}, order = {}, short = {}, buy = {}, cost = 0, unpriced = false, trial = trial }
end

local function Have(plan, itemID)
    local n = plan.supply[itemID]
    if n == nil then
        n = plan.init(itemID)
        plan.supply[itemID] = n
    end
    return n
end

local Expand

-- Whether buying `missing` of an item costs less than buying what `makes` crafts of `maker` are short of, worked out
-- on a copy of the plan. With Count Held Materials as Free (db.queueHeldFree) what is held costs nothing: wool in
-- the bank is made into the bolt. Without it the held materials the crafts take count at what they cost to buy, as
-- they could be sold instead. Materials You Hold Cost Nothing has no say here. Never without a price on both sides,
-- or with Buy Reagents When Cheaper off.
local function CheaperToBuy(plan, itemID, missing, maker, makes, depth, leather, active)
    local unit = FP.db.queueBuyCheaper and FP.Prices:BuyUnit(itemID)
    if not unit then return false end
    local supply = {}
    for id, n in pairs(plan.supply) do supply[id] = n end
    local trial = NewPlan(plan.init, supply, true)
    active[maker.id] = true
    Expand(trial, maker, makes, depth + 1, leather, active)
    active[maker.id] = nil
    return not trial.unpriced and unit * missing < trial.cost
end

-- Takes the reagents of `crafts` crafts of `recipe` from the plan's supply. A reagent that runs short and can be
-- crafted is crafted first, its own reagents taken the same way, unless buying it is cheaper (CheaperToBuy) or the
-- player took its crafts off the queue (Queue:BuysItem). Leather conversions are added only db.leatherChainDepth deep.
function Expand(plan, recipe, crafts, depth, leather, active)
    for _, r in ipairs(recipe.reagents) do
        local id, need = r.itemID, r.qty * crafts
        local have = Have(plan, id)
        local take = math.max(0, math.min(have, need))
        plan.supply[id] = have - take
        if take > 0 and plan.trial and not FP.db.queueHeldFree then
            local unit = FP.Prices:BuyUnit(id)
            if unit then plan.cost = plan.cost + unit * take else plan.unpriced = true end
        end
        local missing = need - take
        if missing > 0 then
            local maker = depth < MAX_DEPTH and not FP.Queue:BuysItem(id) and Chain:Maker(id) or nil
            local converts = maker and LEATHER_CONVERSION[maker.id]
            if maker and (active[maker.id] or (converts and leather >= FP.db.leatherChainDepth)) then maker = nil end
            local makes = maker and math.ceil(missing / maker.output.qty)
            local below = converts and leather + 1 or leather
            if maker and CheaperToBuy(plan, id, missing, maker, makes, depth, below, active) then
                plan.buy[id], maker = true, nil
            end
            if maker then
                active[maker.id] = true
                Expand(plan, maker, makes, depth + 1, below, active)
                active[maker.id] = nil
                local w = plan.want[maker.id]
                if not w then
                    w = { recipe = maker, crafts = 0 }
                    plan.want[maker.id] = w
                    plan.order[#plan.order + 1] = w
                end
                w.crafts = w.crafts + makes
                plan.supply[id] = plan.supply[id] + makes * maker.output.qty - missing
            else
                plan.short[id] = (plan.short[id] or 0) + missing
                local unit = FP.Prices:BuyUnit(id)
                if unit then plan.cost = plan.cost + unit * missing else plan.unpriced = true end
            end
        end
    end
end

-- What to craft first for `count` more crafts of `info` (Queue:InfoFor). steps lists { recipe, crafts } with makers
-- before the crafts that use them; short[itemID] is what would still be missing, the reagents it is cheaper to buy
-- among them. Bags, bank and mailbox count, and what other characters supply when alts count toward planning, less
-- what the queue already needs and plus what it will make: bars on a bank alt are sent for, not smelted again.
function Chain:Plan(info, count)
    local Q = FP.Queue
    local plan = NewPlan(function(itemID) return self:Held(itemID) - Q:QueuedAmount(itemID) + Q:QueuedProduction(itemID) end)
    Expand(plan, info, count, 1, 0, { [info.id] = true })
    return { steps = plan.order, short = plan.short }
end

-- The prerequisite crafts the current character's queue should hold for the crafts the player queued, worked out
-- from nothing: want and order as in a plan, and buy, the reagents it is cheaper to buy. The crafts the addon queued
-- itself (entry.auto) are left out and what the player's crafts make counts as held, with what a counted-off craft
-- is still bringing to the bags (Queue.incoming). The Skill Up Route's entries take their reagents but get no
-- prerequisites: the route queues its own.
function Chain:Prerequisites()
    local Q = FP.Queue
    local base, chained = {}, {}
    for itemID, n in pairs(Q.incoming) do base[itemID] = n end
    for _, q in ipairs(Q:Data()) do
        local own = q.qty - (q.auto or 0)
        if own > 0 then
            if q.output then base[q.output.itemID] = (base[q.output.itemID] or 0) + own * q.output.qty end
            if q.guide or q.untilSkill then
                for _, r in ipairs(q.reagents) do base[r.itemID] = (base[r.itemID] or 0) - r.qty * own end
            else
                chained[#chained + 1] = q
            end
        end
    end
    local plan = NewPlan(function(itemID) return self:Held(itemID) + (base[itemID] or 0) end)
    for _, q in ipairs(chained) do Expand(plan, q, q.qty - (q.auto or 0), 1, 0, { [q.id] = true }) end
    return plan.want, plan.order, plan.buy
end

-- The detail panel's line when the recipe is short only of things you can craft, else nil.
function Chain:Describe(recipeID, count)
    local info = FP.Queue:InfoFor(recipeID)
    if not info or #info.reagents == 0 then return end
    local plan = self:Plan(info, count)
    if #plan.steps == 0 or next(plan.short) then return end
    local parts = {}
    for i, step in ipairs(plan.steps) do
        if i > 2 then
            parts[#parts + 1] = L["+%d more"]:format(#plan.steps - 2)
            break
        end
        parts[#parts + 1] = ("%dx %s"):format(step.crafts, step.recipe.name)
    end
    return L["Craftable after crafting: %s"]:format(table.concat(parts, ", "))
end
