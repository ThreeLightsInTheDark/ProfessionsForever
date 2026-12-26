local _, FP = ...
local L = FP.L
local Queue = FP.Queue

---------------------------------------------------------------------------
-- Crafting runner. Each entry is crafted in turn, opening its profession when needed.
-- Opening a profession and CraftRecipe both need a hardware event, so they only run from a Craft Queue
-- click; when the runner gets ahead of the player (profession opened, batch done) it waits in the "ready" state.
---------------------------------------------------------------------------
local WATCHDOG = 6

function Queue:IsOpen(q)
    local T = C_TradeSkillUI
    return T.IsTradeSkillReady() and self:CurrentSkillLine() == q.skillLine
end

local function CraftsFromBags(q)
    local n = math.huge
    for _, r in ipairs(q.reagents) do
        local bags = FP.Inv:Owned(r.itemID)
        n = math.min(n, math.floor(bags / r.qty))
    end
    return n == math.huge and 0 or math.min(n, q.qty)
end

-- Whether what one craft of the entry makes fits in the bags. An entry that makes no item always does.
local function HasRoom(q)
    return not q.output or FP.Inv:HasRoom(q.output.itemID, q.output.qty)
end

local function BagsFull(q)
    return L["Your bags are full: no room for %s. Make room, then click Craft Queue to continue."]:format(q.name)
end

function Queue:SetStatus(text)
    self.status = text
    self:Update()
end

-- Crafting needs a hardware event. While the runner waits to craft in the open profession, a click on the game
-- world supplies one, so the player doesn't have to find the Craft Queue button. Key presses are not used:
-- movement keys such as space cancel the cast.
WorldFrame:HookScript("OnMouseDown", function()
    local run = Queue.run
    if not (run and run.ready and run.entry) or InCombatLockdown() or not Queue:IsOpen(run.entry) then return end
    Queue:HideNotice()
    Queue:Step(true)
end)

function Queue:Stop(msg)
    self.run = nil
    self.token = (self.token or 0) + 1
    self:HideNotice()
    self:SetStatus(msg)
    if msg and msg ~= "" then FP:Print(msg) end
    FP:Changed("queue") -- the prerequisite crafts are brought in line again (Queue:Balance waits for the run to end)
end

function Queue:Arm()
    self.token = (self.token or 0) + 1
    local token = self.token
    C_Timer.After(WATCHDOG, function()
        if self.run and self.token == token and not UnitCastingInfo("player") then
            self:Stop(L["Crafting did not start. Click Craft Queue to continue."])
        end
    end)
end

---------------------------------------------------------------------------
-- Entries from the leveling route (Queue:SetGuide) are crafted for their skill ups: q.untilSkill is the skill the
-- route's step ends at. Such an entry is done when the skill is reached, however many crafts are left, and not
-- before: lucky skill ups waste no materials, and unlucky ones don't end the step early.
---------------------------------------------------------------------------
local function Profession(skillLine) return FP:Profession(skillLine) end

-- Stopping a batch part way. The client has a call that ends the repeats of the batch under way,
-- C_TradeSkillUI.StopRecipeRepeat: the craft being cast still finishes. It is not in the client's documented API
-- and may be refused from an addon, above all outside a click, so it is tried, and what happens decides:
--   it takes (the client then reports no repeats left): a route entry is crafted in one batch like any other and
--     stopped when its skill is reached, at most one craft late;
--   it is refused (an error, repeats still left, or the client's blocked-action event naming it): never tried again
--     on this client build (FP.db.queueStopRefused), and route entries go back to batches no longer than the
--     points left, which can't overshoot.
local CLIENT_BUILD = select(2, GetBuildInfo())
local STOP_NAME = "StopRecipeRepeat"

local function StopCall()
    if FP.db.queueStopRefused == CLIENT_BUILD then return end
    return C_TradeSkillUI[STOP_NAME]
end

local function StopRefused()
    if FP.db.queueStopRefused == CLIENT_BUILD then return end
    FP.db.queueStopRefused = CLIENT_BUILD
    FP:Print(L["The game would not stop a batch part way, so Skill Up Route steps are crafted in short batches from now on."])
    local run = Queue.run
    if run then run.stopping = nil end -- its batch runs on to its end
end

-- Ends the batch under way, whose entry has reached its skill. The craft being cast is still counted when it
-- succeeds (OnEvent), and the batch is over then; with none being cast it is over now.
-- The skill a route's entry is crafted to for now: where it ends, or the cap of the rank trained when that comes
-- first (a recipe's steps on both sides of a rank to train share one entry). No craft gives a skill up
-- at the cap, so the entry waits there for the training.
local function Target(q, p)
    return math.min(q.untilSkill, p.maxRank or q.untilSkill)
end

local function StopBatch(run)
    local stop = StopCall()
    if not stop then return end
    local ok = pcall(stop)
    if not ok or (C_TradeSkillUI.GetRemainingRecasts() or 0) > 0 then return StopRefused() end
    run.stopping = true
    C_Timer.After(0.3, function()
        if Queue.run ~= run or not run.stopping then return end
        if not UnitCastingInfo("player") then return Queue:FinishBatch() end
        -- The next craft began before the skill up was known, and only the player can cancel a cast.
        local q = run.entry
        local msg = L["%s: skill %d reached. Click Stop Craft or move to cancel the craft under way."]:format(q.name, Target(q, Profession(q.skillLine)))
        FP:Print(msg)
        Queue:SetStatus(msg)
        Queue:ShowNotice(msg)
    end)
end

for _, e in ipairs({ "ADDON_ACTION_BLOCKED", "ADDON_ACTION_FORBIDDEN" }) do
    FP:RegisterEvent(e, function(_, _, call)
        if type(call) == "string" and call:find(STOP_NAME, 1, true) then StopRefused() end
    end)
end

-- The crafts a route entry is expected to still need: one for each point of skill to its end, over the chance of
-- a skill up there.
local function ExpectedCrafts(q, p)
    local crafts, bonus = 0, FP.Recipes:OwnSkillUpBonus()
    for skill = p.rank or 0, q.untilSkill - 1 do
        local chance = FP.Recipes:SkillUpChance(q.id, skill, bonus) or 0
        if chance <= 0 then break end
        crafts = crafts + 1 / chance
    end
    return math.max(1, math.ceil(crafts))
end

-- Takes the route's entries whose skill is reached off the current character's queue; one whose batch is still
-- under way goes when the batch ends. Returns true when any went.
function Queue:DropReached()
    local data, dropped = self:Data(), false
    local busy = self.run and self.run.batch and self.run.entry
    for i = #data, 1, -1 do
        local q = data[i]
        local p = q ~= busy and q.untilSkill and Profession(q.skillLine)
        if p and (p.rank or 0) >= q.untilSkill then
            FP:Print(L["%s: skill %d reached, %d crafts left off the queue."]:format(q.name, q.untilSkill, q.qty))
            table.remove(data, i)
            dropped = true
        end
    end
    if dropped then FP:Touch() end
    return dropped
end

-- Whether a route's entry that is out of crafts should get one more: its skill is not reached, and another craft
-- can still give a skill up (the recipe is not gray, the rank not at its cap).
local function WantsMore(q)
    local p = q.untilSkill and Profession(q.skillLine)
    if not p then return false end
    local rank = p.rank or 0
    return rank < q.untilSkill and rank < (p.maxRank or 0) and (FP.Recipes:SkillUpChance(q.id, rank, FP.Recipes:OwnSkillUpBonus()) or 0) > 0
end

-- Gives a route's entry that ran out of crafts short of its skill more of them, and says so in chat: as many as it
-- should still take when batches can be stopped, else one at a time, which is said once for the entry.
local toldOneMore = setmetatable({}, { __mode = "k" })
local function AddMore(q)
    local p = Profession(q.skillLine)
    if StopCall() then
        q.qty = ExpectedCrafts(q, p)
        FP:Print(L["%s: skill %d of %d after the crafts planned. Added %d more to the queue."]:format(q.name, p.rank or 0, q.untilSkill, q.qty))
    else
        q.qty = 1
        if not toldOneMore[q] then
            toldOneMore[q] = true
            FP:Print(L["%s: skill %d of %d after the crafts planned. It is crafted on, one at a time, until skill %d."]:format(q.name, p.rank or 0, q.untilSkill, q.untilSkill))
        end
    end
end

-- A skill up may have finished one of the route's entries. After the event's other handlers, so the professions
-- are read fresh.
FP:RegisterEvent("SKILL_LINES_CHANGED", function()
    C_Timer.After(0, function()
        local run = Queue.run
        local q = run and run.batch and not run.stopping and run.entry
        local p = q and q.untilSkill and Profession(q.skillLine)
        if p and (p.rank or 0) >= Target(q, p) then StopBatch(run) end
        if Queue:DropReached() then FP:Changed("queue") end
    end)
end)

local function Bags(itemID) return (FP.Inv:Owned(itemID)) end

-- How many crafts of `q` are worth making now, when what it makes is used by an entry after it and an entry after it
-- also needs one of its materials; nil otherwise (it is crafted as far as the bags allow). Crafting each entry to the
-- limit would let an early step use up a material a later one also needs (Copper Bars go into the bolts and into the
-- modulator), leaving the final crafts short. So the rest of the queue is sized as a whole: the largest share of its
-- final crafts (entries whose output nothing later uses) that the bags can supply through every step, and `q` makes
-- what that share needs. On top of that come the crafts of `q` queued beyond what the later entries use (ten triggers
-- queued with two bombs: eight are wanted for themselves), as far as the bags cover them once everything those later
-- entries take in full is set aside. Also returns the first later entry that needs one of its materials.
local function UsefulCrafts(q)
    if not q.output then return end
    local data, list, start = Queue:Data(), {}, nil
    for i, e in ipairs(data) do
        if e == q then start = i end
        if start and (e == q or not Queue.skip[e]) then list[#list + 1] = e end
    end
    local mine = {}
    for _, r in ipairs(q.reagents) do mine[r.itemID] = true end
    local maker, usedLater, shared, consumed = {}, false, nil, {}
    for i, e in ipairs(list) do
        if e.output and not maker[e.output.itemID] then maker[e.output.itemID] = e end
        for _, r in ipairs(e.reagents) do
            consumed[r.itemID] = true
            if i > 1 and r.itemID == q.output.itemID then usedLater = true end
            if i > 1 and mine[r.itemID] then shared = shared or e end
        end
    end
    -- Nothing later wants its materials (smelting ore into bars): making them all leaves no one short.
    if not (usedLater and shared) then return end
    -- Only the entries that use what `q` makes, directly or through later steps, decide how many it makes: a later
    -- entry that doesn't (slugs, goggles) mustn't size the trigger for a shrink ray. The others get no crafts below
    -- unless one of these needs what they make.
    local downstream, made = {}, { [q.output.itemID] = true }
    for i = 2, #list do
        local e = list[i]
        for _, r in ipairs(e.reagents) do
            if made[r.itemID] then
                downstream[e] = true
                if e.output then made[e.output.itemID] = true end
                break
            end
        end
    end
    local function IsFinal(e)
        return downstream[e] and not (e.output and consumed[e.output.itemID] and maker[e.output.itemID] == e)
    end
    local most = 0
    for _, e in ipairs(list) do
        if IsFinal(e) then most = math.max(most, e.qty) end
    end
    if most == 0 then return end
    -- Each entry's crafts with the final ones scaled to k / most, worked backwards from the last entry, and the
    -- materials they take from the bags. Third: whether the bags can supply that (no step needs more crafts than
    -- queued, no raw material more than the bags hold).
    local function Crafts(k)
        local demand, crafts, fits = {}, {}, true
        for i = #list, 1, -1 do
            local e = list[i]
            local n
            if IsFinal(e) then
                n = math.floor(e.qty * k / most)
            elseif not e.output then
                n = 0 -- makes nothing these entries use (an enchant)
            else
                local out = e.output
                local short = (demand[out.itemID] or 0) - Bags(out.itemID)
                n = short > 0 and math.ceil(short / out.qty) or 0
                if n > e.qty then fits = false end
                demand[out.itemID] = nil -- covered by the bags and these crafts
            end
            crafts[e] = n
            for _, r in ipairs(e.reagents) do demand[r.itemID] = (demand[r.itemID] or 0) + r.qty * n end
        end
        for itemID, need in pairs(demand) do
            if need > 0 and not maker[itemID] and need > Bags(itemID) then fits = false end
        end
        return crafts, demand, fits
    end
    local lo, hi = 0, most -- Crafts(0) always fits: nothing at all
    while lo < hi do
        local mid = math.floor((lo + hi + 1) / 2)
        if select(3, Crafts(mid)) then lo = mid else hi = mid - 1 end
    end
    local useful = Crafts(lo)[q] or 0
    -- Its own crafts: the ones queued beyond what the later entries use at their full counts, from what the bags
    -- hold beyond what those full counts take.
    local full, taken = Crafts(most)
    local own = q.qty - (full[q] or 0)
    for _, r in ipairs(q.reagents) do
        own = math.min(own, math.floor((Bags(r.itemID) - (taken[r.itemID] or 0)) / r.qty))
    end
    return useful + math.max(own, 0), shared
end

-- Whether a route's entry waits for a rank to be trained: its skill is not reached (DropReached takes those off)
-- and the profession is at the cap of the rank trained.
local function AtCap(q)
    local p = q.untilSkill and Profession(q.skillLine)
    return p ~= nil and (p.rank or 0) >= (p.maxRank or 0)
end

function Queue:NextEntry()
    self:DropReached()
    for _, q in ipairs(self:Data()) do
        if not self.skip[q] then
            if not q.skillLine then
                self.skip[q] = true
            elseif not self:IsLearned(q) then
                self.skip[q] = true
                self.unlearned = self.unlearned + 1
                FP:Print(L["Skipping %s: unlearned."]:format(q.name))
            elseif AtCap(q) then
                self.skip[q] = true
                self.capped = self.capped + 1
                FP:Print(L["Skipping %s: train the next rank first. Your skill is at this rank's cap."]:format(q.name))
            elseif q.enchant then
                -- An enchant goes onto an item the player picks, so it is planned and shopped for here and applied
                -- with the Enchant button; OnEvent counts each one off.
                self.skip[q] = true
                self.enchants = self.enchants + q.qty
            elseif FP.Cooldowns:IsOnCooldown(q.id) then
                self.skip[q] = true
                self.cooling = self.cooling + 1
            elseif self:IsOpen(q) and #FP.Tools:Missing(q.id) > 0 then
                -- Only the open profession's requirements can be read, so this waits for the profession to be opened.
                self.skip[q] = true
                self.noTools = self.noTools + 1
                FP:Print(L["Skipping %s: missing %s."]:format(q.name, table.concat(FP.Tools:Missing(q.id), ", ")))
            elseif CraftsFromBags(q) > 0 then
                local useful, rival = UsefulCrafts(q)
                if not useful or useful > 0 then return q end
                -- The entries after it can't use more yet: its materials are kept for them. Decided here, before
                -- the player is asked to click for it.
                self.skip[q] = true
                FP:Print(L["Holding back %s: %s needs the same materials, and your bags can't cover more of both. See the Shopping List for what's missing, or lower a count in the queue."]:format(q.name, rival.name))
            else
                self.skip[q] = true
                self.skipped = self.skipped + 1
                self.skippedNames[#self.skippedNames + 1] = q.name
                FP:Print(L["Skipping %s: not enough materials in your bags."]:format(q.name))
            end
        end
    end
end

-- The first queued enchant the character can apply. The run leaves enchants to the player (Queue:NextEntry) and ends
-- by showing this one in the main window, where the Enchant button is.
local function FirstEnchant(self)
    for _, q in ipairs(self:Data()) do
        if q.enchant and q.skillLine and self:IsLearned(q) then return q end
    end
end

-- `fromClick`: called inside a Craft Queue click. Opening a profession and crafting both need one.
function Queue:Step(fromClick)
    if not self.run then return end
    if InCombatLockdown() then return self:Stop(L["Cannot do that in combat."]) end
    local q = self:NextEntry()
    if not q then
        local msg = L["Queue finished."]
        if self.skipped > 0 then msg = msg .. " " .. L["%d recipes skipped (missing materials)."]:format(self.skipped) end
        if self.cooling > 0 then msg = msg .. " " .. L["%d recipes skipped (on cooldown)."]:format(self.cooling) end
        if self.noTools > 0 then msg = msg .. " " .. L["%d recipes skipped (missing tools)."]:format(self.noTools) end
        if self.unlearned > 0 then msg = msg .. " " .. L["%d recipes skipped (unlearned)."]:format(self.unlearned) end
        if self.capped > 0 then msg = msg .. " " .. L["%d recipes skipped (rank to train)."]:format(self.capped) end
        if self.enchants > 0 then msg = msg .. " " .. L["%d enchant(s) left to apply with the Enchant button."]:format(self.enchants) end
        local e = FirstEnchant(self)
        if not e then return self:Stop(msg) end
        -- Enchanting has to be opened first, which takes a click: the run waits for one on Craft Queue.
        if not fromClick and not self:IsOpen(e) then
            self.token = (self.token or 0) + 1 -- disarm the watchdog: nothing is expected to cast now
            self.run = { ready = true }
            local prompt = L["Click Craft Queue to open %s."]:format(e.name)
            self:SetStatus(prompt)
            if self.frame and self.frame:IsShown() then self:ShowNotice(prompt) else FP:Print(prompt) end
            return
        end
        self:Stop(msg)
        return FP.UI:OpenRecipe(e.id, e.skillLine)
    end
    -- The game refuses a craft whose item has nowhere to go, so the run stops here and says why.
    if not HasRoom(q) then return self:Stop(BagsFull(q)) end
    if not fromClick then return self:Ready(q) end
    if not self:IsOpen(q) then
        self.run = { entry = q, waiting = true }
        self:SetStatus(L["Opening profession for %s..."]:format(q.name))
        FP:OpenProfession(q.skillLine)
        return self:Arm()
    end
    self:StartCraft(q)
end

-- `changed`: the profession window was just switched, so the player must click again.
function Queue:Ready(q, changed)
    self.token = (self.token or 0) + 1 -- disarm the watchdog: nothing is expected to cast now
    self.run = { entry = q, ready = true }
    local open = self:IsOpen(q)
    local fmt = open and L["Click the game world to craft %s."] or L["Click Craft Queue to open the profession for %s."]
    local msg = fmt:format(q.name)
    -- One of the route's entries stops between its short batches: say where the skill is and why it waits. Only
    -- where batches can't be stopped part way: otherwise it is crafted in one batch like any other entry.
    local p = open and q.untilSkill and not StopCall() and Profession(q.skillLine)
    if p then msg = L["%s: skill %d of %d. Click the game world for the next batch."]:format(q.name, p.rank or 0, q.untilSkill) end
    -- Opening a profession needs a click on the button; crafting in the open one takes a world click.
    -- With the window open the prompt is the notice box's, so the status line under it says what the run skipped
    -- for want of materials instead of the same words again.
    local shown = self.frame and self.frame:IsShown()
    local skipped = #self.skippedNames > 0
        and L["Skipped %s: not enough materials in your bags."]:format(table.concat(self.skippedNames, ", ")) or ""
    self:SetStatus(shown and not changed and skipped or msg)
    if not shown then FP:Print(msg)
    elseif changed then self:ShowNotice()
    else self:ShowNotice(msg) end
end

function Queue:StartCraft(q)
    local n = CraftsFromBags(q)
    if FP.Cooldowns:IsTracked(q.id) then n = math.min(n, 1) end -- a cooldown allows one craft
    local p = q.untilSkill and Profession(q.skillLine)
    if p then
        -- Without a way to stop it, a batch is no longer than the points still to gain: even with a skill up on
        -- every craft, none is wasted.
        local stoppable = StopCall() ~= nil
        if not stoppable then n = math.min(n, math.max(1, Target(q, p) - (p.rank or 0))) end
        if not self.routeTold[q] then
            self.routeTold[q] = true
            FP:Print(L[stoppable and "%s is a Skill Up Route step: the queue stops it when skill %d is reached."
                or "%s is a Skill Up Route step: it is crafted until skill %d in short batches, so no craft is wasted. The queue waits for a click between batches."]:format(q.name, q.untilSkill))
        end
    end
    if n < 1 then return self:Step(true) end
    local useful = UsefulCrafts(q) -- above zero: NextEntry holds the entry back otherwise
    if useful then n = math.min(n, useful) end
    local ok, err = pcall(C_TradeSkillUI.CraftRecipe, q.id, n)
    if not ok then return self:Stop(tostring(err)) end
    self.run = { entry = q, batch = n, made = 0 }
    self:SetStatus(p and L["Crafting %dx %s (skill %d of %d)"]:format(n, q.name, p.rank or 0, q.untilSkill)
        or L["Crafting %dx %s"]:format(n, q.name))
    self:Arm()
end

-- What a counted-off craft made, between the cast succeeding (when it is counted off) and the item reaching the bags a
-- moment later. Queue:Requirements (shopping list, Transfer Planner) and Queue:EntryShortages (the queue's red "!")
-- count it as still made meanwhile, so a reagent the queue makes for a later entry doesn't flash up as short. Cleared by the next bag update,
-- or after a couple of seconds in case the bags updated first.
Queue.incoming = {}
local INCOMING_SECONDS = 2

local function ExpectOutput(entry)
    if not entry.output then return end
    local id = entry.output.itemID
    Queue.incoming[id] = (Queue.incoming[id] or 0) + entry.output.qty
    local token = {}
    Queue.incomingToken = token
    C_Timer.After(INCOMING_SECONDS, function()
        if Queue.incomingToken == token and next(Queue.incoming) then
            wipe(Queue.incoming)
            FP:Changed("queue")
        end
    end)
end

FP:RegisterEvent("BAG_UPDATE_DELAYED", function() wipe(Queue.incoming) end)

local function CreditOne(entry)
    ExpectOutput(entry)
    local data = Queue:Data()
    for i, q in ipairs(data) do
        if q == entry then
            q.qty = q.qty - 1
            -- What it made is in the bags now, so one less prerequisite craft is owed (entry.auto, Core/Queue.lua).
            if q.auto then q.auto = q.auto > 1 and q.auto - 1 or nil end
            -- The route's step is not at its skill yet: one more craft, or with batches that can be stopped, as
            -- many as it should still take.
            if q.qty <= 0 and WantsMore(q) then AddMore(q) end
            if q.qty <= 0 then table.remove(data, i) end
            return
        end
    end
end

-- The current character's queued enchant with this spell, if any. The runner never casts enchants, so one that
-- succeeds was applied by the player (the Enchant button, or Blizzard's window) and comes off the queue.
local function QueuedEnchant(spellID)
    for _, q in ipairs(Queue:Data()) do
        if q.enchant and q.id == spellID then return q end
    end
end

-- Hands off to the next entry shortly after the current one ends.
local function Advance()
    if Queue.run and Queue.run.advancing then
        Queue.run = {}
        Queue:Step()
    end
end

-- Crafts of an interrupted batch that are still in flight keep being credited for a while.
local function KeepTail(run)
    if not (run.batch and run.made < run.batch) then return end
    Queue.tail = run
    C_Timer.After(30, function() if Queue.tail == run then Queue.tail = nil end end)
end

function Queue:FinishBatch()
    if not self.run then return end
    self.run = { advancing = true }
    FP:Changed("queue")
    C_Timer.After(0.5, Advance)
end

-- The buttons are secure and run /stopcasting while a run is active, since addons can't cancel casts
-- directly. Crafts still in flight afterwards keep being credited via `tail`.
--
-- The interrupt that /stopcasting causes can reach OnEvent before the click handler runs. Taken as an ordinary
-- interruption it would end the run there, and the click handler would then find no run and do nothing. So the
-- buttons' PreClick marks the click, OnEvent leaves that interrupt alone, and the handler below decides what the
-- click does.
function Queue:MarkStopping()
    if self.run and self.run.batch then self.stoppingAt = GetTime() end
end

local function OwnStop()
    return Queue.stoppingAt ~= nil and GetTime() - Queue.stoppingAt < 1
end

function Queue:SkipCurrent()
    self.stoppingAt = nil
    local run = self.run
    if not (run and run.entry) then return end
    self.skip[run.entry] = true
    KeepTail(run)
    self.run = { advancing = true }
    self.token = (self.token or 0) + 1
    self:SetStatus(L["Skipping to the next recipe..."])
    C_Timer.After(0.5, Advance)
end

-- Craft Queue: starts a run, or crafts the next recipe when the run waits for a click. Does nothing mid-craft.
function Queue:StartRun()
    local run = self.run
    if run and run.ready then
        self:HideNotice()
        return self:Step(true)
    end
    if run or #self:Data() == 0 then return end
    self.skip, self.skipped, self.cooling, self.noTools, self.unlearned, self.capped, self.enchants, self.run = {}, 0, 0, 0, 0, 0, 0, {}
    self.skippedNames = {} -- the entries skipped for want of materials, for the status line
    self.routeTold = {} -- the route's entries whose short batches were explained in chat this run
    self:Step(true)
end

-- Stop Queue.
function Queue:StopRun()
    self.stoppingAt = nil
    local run = self.run
    if not run then return end
    KeepTail(run)
    self:Stop(L["Queue stopped."])
end

local function OnEvent(event, _, _, spellID)
    local tail = Queue.tail
    if tail and not (Queue.run and Queue.run.batch) and event == "UNIT_SPELLCAST_SUCCEEDED" and spellID == tail.entry.id then
        tail.made = tail.made + 1
        CreditOne(tail.entry)
        if tail.made >= tail.batch then Queue.tail = nil end
        FP:Changed("queue")
        return
    end
    local applied = event == "UNIT_SPELLCAST_SUCCEEDED" and QueuedEnchant(spellID)
    if applied then
        CreditOne(applied)
        FP:Changed("queue")
        return
    end
    local run = Queue.run
    if not run then return end
    if event == "TRADE_SKILL_LIST_UPDATE" or event == "TRADE_SKILL_SHOW" then
        if run.waiting and Queue:IsOpen(run.entry) then
            C_Timer.After(0.2, function()
                if Queue.run == run and Queue:IsOpen(run.entry) then Queue:Ready(run.entry, true) end
            end)
            run.waiting = false
        end
    elseif run.batch then
        if event == "UNIT_SPELLCAST_SUCCEEDED" and spellID == run.entry.id then
            run.made = run.made + 1
            CreditOne(run.entry)
            if run.made >= run.batch or run.stopping then Queue:FinishBatch() else Queue:Arm() FP:Changed("queue") end
        elseif event ~= "UNIT_SPELLCAST_SUCCEEDED" and spellID == run.entry.id then
            if OwnStop() then return end -- our own stop click: its handler deals with it
            -- The player canceled the craft the entry no longer needed: on to the next entry.
            if run.stopping then return Queue:FinishBatch() end
            KeepTail(run) -- a craft already under way may still complete
            Queue:Stop(HasRoom(run.entry) and L["Crafting interrupted."] or BagsFull(run.entry))
        end
    end
end
for _, e in ipairs({ "TRADE_SKILL_LIST_UPDATE", "TRADE_SKILL_SHOW" }) do
    FP:RegisterEvent(e, function() OnEvent(e) end)
end
for _, e in ipairs({ "UNIT_SPELLCAST_SUCCEEDED", "UNIT_SPELLCAST_INTERRUPTED", "UNIT_SPELLCAST_FAILED", "UNIT_SPELLCAST_FAILED_QUIET" }) do
    FP:RegisterEvent(e, function(_, ...) OnEvent(e, ...) end, "player")
end
