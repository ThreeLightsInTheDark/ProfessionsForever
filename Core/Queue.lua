local _, FP = ...
local L = FP.L
local Queue = {}
FP.Queue = Queue

-- The crafting queue's data and what it needs. The window is Panels/Queue.lua; the runner that crafts it is
-- Core/QueueRunner.lua.

-- Each character's queue is kept in its account-wide record, FP.db.characters[key].queue, so the other characters can
-- see and edit it. Without `key`, the current character's. Entries snapshot their reagents so the queue works across
-- professions without reopening them.
function Queue:Data(key)
    local rec = key and FP.db.characters[key] or FP.Alts:Current()
    rec.queue = rec.queue or {}
    return rec.queue
end

-- How many other characters have something queued.
function Queue:OthersQueued()
    local me, n = FP.Alts:GetCharacterKey(), 0
    for key, rec in pairs(FP.db.characters) do
        if key ~= me and rec.queue and #rec.queue > 0 then n = n + 1 end
    end
    return n
end

-- Whether `key` (the current character without it) knows a queued recipe. An unlearned recipe may be queued, to plan
-- and shop for it; the runner skips it until it is learned.
function Queue:IsLearned(q, key)
    if not key then return IsPlayerSpell(q.id) end
    return tContains(FP.Known:Who(q.id), key)
end

-- The skill ups `key`'s queue (the current character's without it) should give, crafted top to bottom as the runner
-- does, with skill rising as it goes: each craft adds its chance, the expected gain, up to the rank's cap.
-- Returns [entry] = { skill (when its turn comes), gain, chance, difficulty } for the learned entries with
-- thresholds in the data, and per profession, in the order first queued, { name, from, to, cap (the rank's),
-- route (true when one of its entries is a Skill Up Route step) }, with .unlearned, how many entries were left out
-- as not learned. A Skill Up Route step counts no further than the skill it stops at (q.untilSkill). A profession
-- whose skill ups are hidden (R:SkillUpsHidden) has neither.
function Queue:SkillPlan(key)
    local R = FP.Recipes
    local profs = {}
    if key then
        for skillLine, p in pairs(FP.db.characters[key].professions or {}) do
            profs[skillLine] = { name = p.name, rank = p.rank or 0, cap = p.maxRank or 0, bonus = p.bonus or 0 }
        end
    else
        local bonus = R:OwnSkillUpBonus()
        for _, p in ipairs(FP:GetProfessions()) do
            profs[p.skillLine] = { name = p.name, rank = p.rank or 0, cap = p.maxRank or 0, bonus = bonus }
        end
    end
    local rows, totals, skill, byLine = {}, { unlearned = 0 }, {}, {}
    for _, q in ipairs(self:Data(key)) do
        local p = profs[q.skillLine]
        local start = p and not R:SkillUpsHidden(p.rank) and (skill[q.skillLine] or p.rank)
        local learned = start and self:IsLearned(q, key)
        if start and not learned then totals.unlearned = totals.unlearned + 1 end
        local chance = learned and R:SkillUpChance(q.id, start, p.bonus)
        if chance then
            if not skill[q.skillLine] then
                byLine[q.skillLine] = { skillLine = q.skillLine, name = p.name, from = p.rank, cap = p.cap }
                totals[#totals + 1] = byLine[q.skillLine]
            end
            local limit = p.cap
            if q.untilSkill then
                byLine[q.skillLine].route = true
                if limit == 0 or q.untilSkill < limit then limit = q.untilSkill end
            end
            local s = R:SkillAfter(q.id, start, q.qty, limit, p.bonus)
            skill[q.skillLine] = s
            rows[q] = { skill = start, gain = s - start, chance = chance, difficulty = R:DifficultyAt(q.id, start) }
        end
    end
    for _, t in ipairs(totals) do t.to = skill[t.skillLine] end
    return rows, totals
end

-- Total of this reagent needed by everything in the queue.
function Queue:QueuedAmount(itemID)
    local total = 0
    for _, q in ipairs(self:Data()) do
        for _, r in ipairs(q.reagents) do
            if r.itemID == itemID then total = total + r.qty * q.qty end
        end
    end
    return total
end

-- Total of this item that the queued crafts will make.
function Queue:QueuedProduction(itemID)
    local total = 0
    for _, q in ipairs(self:Data()) do
        if q.output and q.output.itemID == itemID then total = total + q.qty * q.output.qty end
    end
    return total
end

-- What a queue entry keeps about a recipe of the open profession, so the queue works across professions without
-- reopening them: reagents, what it makes, the skill line to craft it in, and whether it is an enchant (which the
-- runner can't cast: it goes onto an item the player picks, see Core/QueueRunner.lua).
function Queue:InfoFor(recipeID, skillLine)
    local e = FP.Recipes.byID[recipeID]
    if not e then return end
    local reagents = {}
    for i, r in ipairs(FP.Recipes:GetReagents(recipeID)) do
        reagents[i] = { itemID = r.itemID, qty = r.qty }
    end
    local itemID = FP.Recipes:OutputItemID(recipeID)
    return { id = recipeID, name = e.name, icon = e.icon, reagents = reagents, skillLine = skillLine or self:RecipeSkillLine(recipeID),
        output = itemID and { itemID = itemID, qty = (FP.Recipes:OutputQuantity(recipeID)) } or nil,
        enchant = FP.Recipes:IsEnchant(recipeID) or nil }
end

-- Adds crafts of a recipe described by InfoFor to `key`'s queue (the current character's without it), merging into its
-- entry when it is already queued. `from` names the character who queued it for `key`, for the notice `key` gets at its
-- next login. `auto` marks the crafts as queued by the addon to make a reagent of another queued recipe: entry.auto
-- counts those, apart from the crafts the player queued, so they can be taken back when nothing needs them any more
-- (Queue:SetQty). Returns how many crafts were added.
function Queue:AddInfo(info, qty, key, from, auto)
    qty = math.max(1, qty or 1)
    local data = self:Data(key)
    local entry
    for _, q in ipairs(data) do
        if q.id == info.id then entry = q break end
    end
    local added
    if entry then
        local before = entry.qty
        entry.qty = math.min(999, entry.qty + qty)
        added = entry.qty - before
    else
        entry = { id = info.id, name = info.name, icon = info.icon, qty = math.min(999, qty),
            reagents = info.reagents, skillLine = info.skillLine, output = info.output, enchant = info.enchant }
        data[#data + 1] = entry
        added = entry.qty
    end
    if from then entry.from, entry.fromQty = from, (entry.fromQty or 0) + added end
    if auto then entry.auto = (entry.auto or 0) + added end
    FP:Touch() -- callers read the plan again before they say the queue changed
    return added
end

-- Queues a step of the leveling route (Core/Guide.lua) on `key`'s queue (the current character's without it): the
-- recipe's entry is raised to `qty` crafts, never lowered, so queuing the same steps twice adds nothing. `untilSkill`
-- is the skill the step ends at: the runner stops the entry there and keeps it going until then
-- (Core/QueueRunner.lua); nil for a part, which is made in full. Returns the crafts added.
function Queue:SetGuide(info, qty, untilSkill, key)
    local entry
    for _, q in ipairs(self:Data(key)) do
        if q.id == info.id then entry = q break end
    end
    local added = 0
    if entry then
        added = math.max(0, math.min(999, qty) - entry.qty)
        entry.qty = entry.qty + added
    else
        added = self:AddInfo(info, qty, key, key and FP.Alts:Current().name or nil)
        local data = self:Data(key)
        entry = data[#data]
    end
    entry.untilSkill, entry.guide = untilSkill, true
    FP:Touch()
    return added
end

-- Queues crafts for another character, from its profession viewed in the main window (Alts/AltProfessions.lua), straight
-- into that character's queue. `skillLine` is that character's profession: the recipe isn't one of the current character's.
function Queue:AddFor(key, recipeID, skillLine, qty)
    local info = self:InfoFor(recipeID, skillLine)
    if not info then return end
    local added = self:AddInfo(info, qty, key, FP.Alts:Current().name)
    FP:Print(L["Queued %dx %s for %s."]:format(added, info.name, FP.db.characters[key].name))
    FP.Outgoing:AnnouncePlan(key)
    FP:Changed("queue")
end

-- Before 0.10.0 each queue was saved per character, and crafts queued for another character waited in
-- FP.db.pendingQueue until it logged in. Moves both into the account-wide queues; the old queue goes first, ahead of
-- anything queued for this character since.
local function MoveOldQueues(self)
    local old = FP.chardb.queue
    if old then
        local data = self:Data()
        for _, q in ipairs(data) do
            local same
            for _, o in ipairs(old) do
                if o.id == q.id then same = o break end
            end
            if same then
                same.qty = math.min(999, same.qty + q.qty)
                same.from, same.fromQty = q.from, q.fromQty
            else
                old[#old + 1] = q
            end
        end
        FP.Alts:Current().queue = old
        FP.chardb.queue = nil
    end
    for key, list in pairs(FP.db.pendingQueue or {}) do
        if FP.db.characters[key] then
            for _, p in ipairs(list) do self:AddInfo(p.info, p.qty, key, p.from) end
        end
    end
    FP.db.pendingQueue = nil
end

-- Before 0.10.2 a recipe queued by a character that hadn't learned it was saved without what it makes, so the
-- shopping list asked for both the item and its materials. Fills it in from the recipe data on every character's queue.
local function AddMissingOutputs()
    for _, rec in pairs(FP.db.characters) do
        for _, q in ipairs(rec.queue or {}) do
            local made = not q.output and FP.RecipeOutputs[q.id]
            if made then q.output = { itemID = made, qty = (FP.Recipes:OutputQuantity(q.id)) } end
        end
    end
end

-- At login: says what other characters queued for this one since it last played.
function Queue:OnLogin()
    MoveOldQueues(self)
    AddMissingOutputs()
    local told
    for _, q in ipairs(self:Data()) do
        if q.from then
            FP:Print(L["Added %dx %s to the queue (queued from %s)."]:format(q.fromQty or q.qty, q.name, q.from))
            q.from, q.fromQty, told = nil, nil, true
        end
    end
    if told then FP:Changed("queue") end
end

function Queue:Add(recipeID, qty)
    local info = self:InfoFor(recipeID)
    if not info then return end
    local added = self:AddInfo(info, qty)
    FP:Changed("queue")
    FP:Print(L["Added %dx %s to the queue."]:format(added, info.name))
end

local function Consumes(q, itemID)
    for _, r in ipairs(q.reagents) do
        if r.itemID == itemID then return true end
    end
end

-- Moves each entry of `key`'s queue (the current character's without it) that makes something a queued entry needs
-- ahead of that entry.
function Queue:OrderByDependency(key)
    local data = self:Data(key)
    for _ = 1, #data * #data do
        local moved
        for j = 2, #data do
            local out = data[j].output
            for i = 1, out and j - 1 or 0 do
                if Consumes(data[i], out.itemID) then
                    table.insert(data, i, table.remove(data, j))
                    moved = true
                    break
                end
            end
            if moved then break end
        end
        if not moved then return end
    end
end

-- Like Add, but the crafts of reagents you are short of and know how to make are queued ahead of the recipe at once
-- (Queue:Balance), so what the caller reads next already counts them.
function Queue:AddWithPrerequisites(recipeID, qty)
    local info = self:InfoFor(recipeID)
    if info then self:AddInfoWithPrerequisites(info, qty) end
end

-- The same for a recipe described by InfoFor, so one of a profession that isn't open can be queued (Chain:Maker).
function Queue:AddInfoWithPrerequisites(info, qty)
    local added = self:AddInfo(info, qty)
    FP:Changed("queue")
    FP:Print(L["Added %dx %s to the queue."]:format(added, info.name))
    if not self:IsLearned(info) then FP:Print(L["%s is not learned yet: the queue skips it until you learn it."]:format(info.name)) end
    self:Balance()
end

-- Whole crafts the bags can still supply once everything already queued has its materials.
function Queue:RoomFor(recipeID)
    local reagents = FP.Recipes:GetReagents(recipeID)
    if #reagents == 0 then return 0 end
    local crafts = 999
    for _, r in ipairs(reagents) do
        local bags = FP.Inv:Owned(r.itemID)
        crafts = math.min(crafts, math.floor((bags - self:QueuedAmount(r.itemID)) / r.qty))
    end
    return math.max(crafts, 0)
end

---------------------------------------------------------------------------
-- Prerequisite crafts: what the addon queues itself to make a reagent of a queued recipe (entry.auto)
---------------------------------------------------------------------------
-- [itemID] = true for the reagents whose prerequisite crafts the player took off the current character's queue: they
-- are bought, not crafted, for as long as the queue uses them (Queue:Requirements forgets the rest).
local function Bought()
    local rec = FP.Alts:Current()
    rec.bought = rec.bought or {}
    return rec.bought
end

function Queue:BuysItem(itemID) return Bought()[itemID] == true end

-- The reagents last found cheaper to buy than to craft, so chat names each one once; nil until the first pass, which
-- says nothing: it finds the queue as the last session left it.
local buying

-- Brings the prerequisite crafts of the current character's queue in line with what the crafts the player queued are
-- short of now (Chain:Prerequisites): more of them, fewer, or none where the reagent is cheaper to buy, which leaves
-- it to the shopping list. The crafts the player queued are never touched. It runs after every change to the queue,
-- the transfer plan, the stock or the prices (UI/Redraw.lua), but not during a run: the runner holds on to its entry.
function Queue:Balance()
    if self.run then return end
    self:Requirements() -- forgets the choices made for materials the queue no longer uses
    local data = self:Data()
    local want, order, buy = FP.Chain:Prerequisites()
    local entries, first, changed = {}, {}, false
    for _, q in ipairs(data) do entries[q.id] = q end
    for _, w in ipairs(order) do
        local q = entries[w.recipe.id]
        local old = q and q.auto or 0
        local own = q and q.qty - old or 0
        local auto = math.min(w.crafts, 999 - own)
        if auto > old then
            if q then q.qty, q.auto = own + auto, auto else self:AddInfo(w.recipe, auto, nil, nil, true) end
            first[#first + 1] = ("%dx %s"):format(auto - old, w.recipe.name)
        end
    end
    for i = #data, 1, -1 do
        local q = data[i]
        if q.auto then
            local w = want[q.id]
            local own = q.qty - q.auto
            local auto = math.min(w and w.crafts or 0, 999 - own)
            if auto < q.auto then
                q.qty, q.auto = own + auto, auto > 0 and auto or nil
                if q.qty == 0 then table.remove(data, i) end
                changed = true
            end
        end
    end
    if #first > 0 then
        self:OrderByDependency()
        FP:Print(L["Crafting first: %s"]:format(table.concat(first, ", ")))
    end
    if changed or #first > 0 then FP:Changed("queue") end
    for itemID in pairs(buy) do
        if buying and not buying[itemID] then FP:Print(L["Buying instead of crafting: %s"]:format(FP.ItemName(itemID))) end
    end
    buying = buy
end

-- Edits of `key`'s queue (the current character's without it). What other characters should send follows on its own
-- (Alts/Outgoing.lua calculates it from the queues), and so do the current character's prerequisite crafts
-- (Queue:Balance).

-- Sets how many crafts of the queued entry `q` there are. A count set by hand on an entry the addon queued crafts of
-- makes all its crafts the player's, so Balance leaves the count alone; lowered, the addon also queues no more of
-- them: the rest of that reagent is bought.
function Queue:SetQty(q, qty, key)
    if q.auto then
        if not key and qty < q.qty and q.output then Bought()[q.output.itemID] = true end
        q.auto = nil
    end
    q.qty = qty
    FP:Changed("queue")
end

-- A prerequisite craft taken off the queue stays off: that reagent is bought.
function Queue:Remove(index, key)
    local q = table.remove(self:Data(key), index)
    if not key and q.auto and q.output then Bought()[q.output.itemID] = true end
    FP:Changed("queue")
end

function Queue:MoveTo(from, to, key)
    local data = self:Data(key)
    if from == to or not data[from] or not data[to] then return end
    table.insert(data, to, table.remove(data, from))
    FP:Changed("queue")
end

function Queue:Clear(key)
    wipe(self:Data(key))
    if not key then wipe(Bought()) end
    FP:Changed("queue")
end

-- What `key`'s queue (the current character's without it) makes of each item. A craft of the current character's just
-- counted off has its output on the way to the bags (Queue.incoming, Core/QueueRunner.lua): it still counts as made, so
-- nothing reads as short for the moment in between.
local function Made(self, key)
    local made = {}
    for _, q in ipairs(self:Data(key)) do
        if q.output then made[q.output.itemID] = (made[q.output.itemID] or 0) + q.qty * q.output.qty end
    end
    if not key or key == FP.Alts:GetCharacterKey() then
        for itemID, n in pairs(self.incoming or {}) do made[itemID] = (made[itemID] or 0) + n end
    end
    return made
end

-- What `key`'s queue makes beyond what that same queue uses: [itemID] = quantity, above zero only.
function Queue:Spare(key)
    local spare = Made(self, key)
    for _, q in ipairs(self:Data(key)) do
        for _, r in ipairs(q.reagents) do
            if spare[r.itemID] then spare[r.itemID] = spare[r.itemID] - r.qty * q.qty end
        end
    end
    for itemID, n in pairs(spare) do
        if n <= 0 then spare[itemID] = nil end
    end
    return spare
end

-- What every queue of this faction makes beyond its own use (the current character's included), with who makes it:
-- [itemID] = { made, by = { [key] = { qty, recipes = { { name, crafts } } } } }. Another faction's crafts can't be
-- mailed across, so they cover nothing.
Queue.Cover = FP.Cached(function(self)
    local me, out = FP.Alts:GetCharacterKey(), {}
    for key, rec in pairs(FP.db.characters) do
        if key == me or (rec.queue and #rec.queue > 0 and not FP.Alts:IsOtherFaction(rec)) then
            for itemID, n in pairs(self:Spare(key ~= me and key or nil)) do
                local c = out[itemID]
                if not c then
                    c = { made = 0, by = {} }
                    out[itemID] = c
                end
                local recipes = {}
                for _, q in ipairs(self:Data(key)) do
                    if q.output and q.output.itemID == itemID then recipes[#recipes + 1] = { name = q.name, crafts = q.qty } end
                end
                c.made = c.made + n
                c.by[key] = { qty = n, recipes = recipes }
            end
        end
    end
    return out
end)

-- Totals reagents across all queued recipes of `key` (the current character without it) so shared materials are
-- counted once against stock. A changed queue drops what was chosen for materials it no longer uses: the amounts
-- set in the Transfer Planner, and which reagents the player buys in place of crafting (Queue:BuysItem). A material
-- the queue makes for itself is still used: unticking a character there is what had its craft queued.
local requirementsSig = {}
local requirements, requirementsAt = {}, nil -- [key or ""] = the list, for the data as it stands at requirementsAt
function Queue:Requirements(key)
    local version = FP.dataVersion
    if requirementsAt ~= version then requirementsAt = version wipe(requirements) end
    local kept = requirements[key or ""]
    if kept then return kept end
    local order, byItem, sig, used = {}, {}, {}, {}
    for _, q in ipairs(self:Data(key)) do
        sig[#sig + 1] = q.id .. "x" .. q.qty
        for _, r in ipairs(q.reagents) do
            used[r.itemID] = true
            local n = byItem[r.itemID]
            if not n then
                n = { itemID = r.itemID, need = 0 }
                byItem[r.itemID] = n
                order[#order + 1] = n
            end
            n.need = n.need + r.qty * q.qty
        end
    end
    -- What the character added to the Shopping List by hand is planned too (TransferNeeds), so the amounts chosen
    -- for it are kept while it is listed.
    local taken, listed = {}, {}
    for itemID in pairs(used) do taken[itemID] = true end
    for itemID in pairs(FP.Shop:HandAdded(key)) do
        taken[itemID] = true
        listed[#listed + 1] = itemID
    end
    table.sort(listed)
    for _, itemID in ipairs(listed) do sig[#sig + 1] = "s" .. itemID end
    local made = Made(self, key)
    -- What queued crafts will make is not something to acquire.
    local needed = {}
    for _, n in ipairs(order) do
        n.need = n.need - (made[n.itemID] or 0)
        if n.need > 0 then needed[#needed + 1] = n end
    end
    local s = table.concat(sig, ",")
    if s ~= requirementsSig[key or ""] then
        requirementsSig[key or ""] = s
        FP.Alts:KeepTakes(taken, key)
        if not key then
            local bought = Bought()
            for itemID in pairs(bought) do
                if not used[itemID] then bought[itemID] = nil end
            end
        end
    end
    -- Not kept when KeepTakes just changed the plan's inputs: that counted as a change of the data.
    if FP.dataVersion == version then requirements[key or ""] = needed end
    return needed
end

-- The shared plan for the whole queue of `key` (the current character without it): what it holds of each material,
-- what other characters can supply, and what is still short. For what is about the queue itself: its missing
-- counts, the entries' shortages, its cost.
function Queue:Plan(key)
    if key == FP.Alts:GetCharacterKey() then key = nil end
    return FP.Planner:Plan(self:Requirements(key), key)
end

-- Which characters should send what to `key` (the current character without it): the plan for its queue's materials
-- together with what it added to the Shopping List by hand (Shop:HandAdded). For what is about transfers: the
-- Transfer Planner, what each character sends, the bank and the mailbox.
local transferReqs, transferReqsAt = {}, nil -- [key or ""] = the requirements, for the data as it stands at transferReqsAt
function Queue:TransferNeeds(key)
    if key == FP.Alts:GetCharacterKey() then key = nil end
    local reqs = self:Requirements(key) -- first: it can change the data (KeepTakes)
    if transferReqsAt ~= FP.dataVersion then transferReqsAt = FP.dataVersion wipe(transferReqs) end
    local kept = transferReqs[key or ""]
    if not kept then
        local added, extra = FP.Shop:HandAdded(key), {}
        if next(added) then
            kept = {}
            for _, r in ipairs(reqs) do
                kept[#kept + 1] = { itemID = r.itemID, need = r.need + (added[r.itemID] or 0) }
                added[r.itemID] = nil
            end
            for itemID, n in pairs(added) do extra[#extra + 1] = { itemID = itemID, need = n } end
            table.sort(extra, function(a, b) return a.itemID < b.itemID end)
            for _, r in ipairs(extra) do kept[#kept + 1] = r end
        else
            kept = reqs
        end
        transferReqs[key or ""] = kept
    end
    return FP.Planner:Plan(kept, key)
end

-- Materials still to acquire: the plan's shortage items, which are net of alts only when alts count toward planning.
function Queue:TrueShortages()
    local out = {}
    for _, it in ipairs(self:Plan().items) do
        if it.shortage > 0 then out[#out + 1] = it end
    end
    return out
end

-- What crafts counted off but not in the bags yet (Queue.incoming, Core/QueueRunner.lua) will add, split in two: what
-- a queued entry still makes, added where that entry stands, and what no entry makes any more (the last craft of an
-- entry, which took the entry off the queue), counted as in the bags already.
local function Incoming(self)
    local atEntry, inBags = {}, {}
    for itemID, n in pairs(self.incoming or {}) do inBags[itemID] = n end
    for _, q in ipairs(self:Data()) do
        local id = q.output and q.output.itemID
        if id and inBags[id] then atEntry[id], inBags[id] = inBags[id], nil end
    end
    return atEntry, inBags
end

-- Per queue entry, the reagents it cannot get: entries are served in queue order from what the plan supplies
-- (bags, bank, mailbox, and alts when they count). Entries with nothing missing are absent.
Queue.EntryShortages = FP.Cached(function(self)
    local byItem = self:Plan().byItem
    local supply, out = {}, {}
    -- A craft just counted off whose output hasn't reached the bags yet is added once (Incoming), so the entries
    -- using it don't flash up as short in between.
    local incoming, landed = Incoming(self)
    local function Left(itemID)
        if supply[itemID] then return supply[itemID] end
        local it = byItem[itemID]
        -- An item is left out of the plan when queued crafts cover the need; what the character holds of it is still
        -- there to use.
        if not it then
            local _, _, total, mail = FP.Inv:Owned(itemID)
            return total + mail + (landed[itemID] or 0)
        end
        -- The plan supplies what is still to acquire after what the queue makes, but an entry before the one making
        -- it can't wait for that: what this character holds is there to use either way.
        return math.max(it.need - it.shortage, it.have)
    end
    for _, q in ipairs(self:Data()) do
        for _, r in ipairs(q.reagents) do
            local left = Left(r.itemID)
            local need = r.qty * q.qty
            local take = math.min(left, need)
            supply[r.itemID] = left - take
            if take < need then
                out[q] = out[q] or {}
                out[q][#out[q] + 1] = { itemID = r.itemID, qty = need - take }
            end
        end
        -- What this entry makes is there for the entries after it.
        if q.output then
            local id = q.output.itemID
            supply[id] = Left(id) + q.qty * q.output.qty + (incoming[id] or 0)
            incoming[id] = nil
        end
    end
    return out
end)

-- Per queue entry, the reagents that have to be fetched first: entries are served in queue order from the bags (plus
-- what earlier entries make), then the bank, then the mailbox. Returns three maps, what to take from the bank, what
-- to collect from the mailbox, and what this character doesn't hold at all (another character may send it, or it is
-- missing: Queue:EntryShortages says which); entries with nothing to fetch are absent from all three.
Queue.EntryFetch = FP.Cached(function(self)
    local bags, bank, mail, fromBank, fromMail, notHeld = {}, {}, {}, {}, {}, {}
    -- A craft counted off whose output hasn't reached the bags yet counts once (Incoming), as in
    -- Queue:EntryShortages, so the entries using it don't flash up as needing a fetch in between.
    local incoming, landed = Incoming(self)
    local function Counts(itemID)
        if bags[itemID] then return end
        local inBags, inBank, _, inMail = FP.Inv:Owned(itemID)
        bags[itemID], bank[itemID], mail[itemID] = inBags + (landed[itemID] or 0), inBank, inMail
    end
    local function Take(stock, itemID, want, out, q)
        local n = math.min(stock[itemID], want)
        if n > 0 and out then
            out[q] = out[q] or {}
            out[q][#out[q] + 1] = { itemID = itemID, qty = n }
        end
        stock[itemID] = stock[itemID] - n
        return want - n
    end
    for _, q in ipairs(self:Data()) do
        for _, r in ipairs(q.reagents) do
            Counts(r.itemID)
            local left = Take(bags, r.itemID, r.qty * q.qty)
            left = Take(bank, r.itemID, left, fromBank, q)
            left = Take(mail, r.itemID, left, fromMail, q)
            if left > 0 then
                notHeld[q] = notHeld[q] or {}
                notHeld[q][#notHeld[q] + 1] = { itemID = r.itemID, qty = left }
            end
        end
        if q.output then
            Counts(q.output.itemID)
            local id = q.output.itemID
            bags[id] = bags[id] + q.qty * q.output.qty + (incoming[id] or 0)
            incoming[id] = nil
        end
    end
    return fromBank, fromMail, notHeld
end)

-- Recipes queued, total crafts, and how many reagents are still short.
function Queue:Summary()
    local data, crafts = self:Data(), 0
    for _, q in ipairs(data) do crafts = crafts + q.qty end
    return #data, crafts, #self:TrueShortages()
end

---------------------------------------------------------------------------
-- What the queue costs
---------------------------------------------------------------------------
-- What the materials of one entry's crafts cost: the total in copper of those with a price, and how many have none.
-- Every reagent counts at its cheapest price (Prices:ReagentUnit), so an entry whose reagent another entry makes
-- counts that reagent too: the entries' costs don't add up to the queue's (Queue:Cost). With Materials You Hold Cost
-- Nothing only what the entry is missing counts (its part of Queue:EntryShortages), so two entries don't both take
-- the same stack as free. Another character's queue (`key`) has no shortages calculated, and counts in full.
function Queue:EntryCost(q, key)
    local P = FP.Prices
    local charged = q.reagents
    local times = q.qty
    if FP.db.ownedFree and not key then charged, times = self:EntryShortages()[q] or {}, 1 end
    local total, unpriced = 0, 0
    for _, r in ipairs(charged) do
        local unit = P:ReagentUnit(r.itemID)
        if unit then total = total + unit * r.qty * times else unpriced = unpriced + 1 end
    end
    return total, unpriced
end

-- What selling an entry's crafts brings against `cost` (Queue:EntryCost's): Prices:Profit's result. nil for an
-- enchant, which makes nothing to sell, and for crafts all queued to make a reagent of another entry.
function Queue:EntryProfit(q, cost)
    if not q.output or (q.auto or 0) >= q.qty then return end
    return FP.Prices:Profit(q.output.itemID, FP.Prices:AverageMade(q.id) * q.qty, cost)
end

-- What the materials of `key`'s whole queue (the current character's without it) cost, each counted once: what a
-- queued craft makes for another is not a material. Returns the total in copper, the part of it still to acquire
-- (the plan's shortage), and how many materials have no price.
function Queue:Cost(key)
    local byItem = self:Plan(key).byItem
    local total, missing, unpriced = 0, 0, 0
    for _, r in ipairs(self:Requirements(key)) do
        local unit = FP.Prices:ReagentUnit(r.itemID)
        if unit then
            total = total + unit * r.need
            missing = missing + unit * (byItem[r.itemID] and byItem[r.itemID].shortage or 0)
        else
            unpriced = unpriced + 1
        end
    end
    return total, missing, unpriced
end

-- What selling what `key`'s queue makes beyond its own use (Queue:Spare) brings at the auction house after the cut,
-- in copper, and how many of those items have no sale counted: soulbound, or without an auction price.
function Queue:Sales(key)
    local total, unsold = 0, 0
    for itemID, n in pairs(self:Spare(key)) do
        local r = FP.Prices:Profit(itemID, n, 0)
        if r.status == "ok" then total = total + r.profit else unsold = unsold + 1 end
    end
    return total, unsold
end

---------------------------------------------------------------------------
-- Which of your professions a recipe belongs to
---------------------------------------------------------------------------
function Queue:CurrentSkillLine()
    if FP:IsReadOnly() then return nil end
    local base = C_TradeSkillUI.GetBaseProfessionInfo()
    return self:OwnedSkillLine(base)
end

-- The skill line of your profession that `info` (a ProfessionInfo) describes.
function Queue:OwnedSkillLine(info)
    if not info then return nil end
    for _, p in ipairs(FP:GetProfessions()) do
        if info.professionID == p.skillLine or info.professionName == p.name then
            return p.skillLine
        end
    end
end

-- Asks the game which profession the recipe belongs to: the open profession's base info can lag behind a switch.
function Queue:RecipeSkillLine(recipeID)
    local ok, info = pcall(C_TradeSkillUI.GetProfessionInfoByRecipeID, recipeID)
    return ok and self:OwnedSkillLine(info) or self:CurrentSkillLine()
end
