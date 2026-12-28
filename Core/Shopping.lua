local _, FP = ...
local L = FP.L
local Shop = {}
FP.Shop = Shop

-- The shopping list's data and what is still to buy. The window is Panels/Shopping/ShoppingList.lua.
--
-- Each item's quantity has two parts:
--   * the queues' part, calculated from the crafting queues every time (QueueNeeds), so it follows them;
--   * your part, saved in Data(): what you added yourself, or how far you moved a quantity away from the queues' part.
-- The list shows the two added together. A quantity lowered below the queues' part (or removed) gives a negative part,
-- so the item stays lowered while the queues' need holds and comes back with only what the queues add later. Your part
-- is never below minus the queues' part, so a need that went away doesn't swallow the next one.
-- Owned counts are compared live, so the "to buy" column shrinks as items are acquired.

-- Your part: [itemID] = quantity (negative = lowered below the queues' part). The shared list ("Account-Wide" in the
-- options) is one per faction, FP.db.shoppingFaction[faction]: what one faction buys can't be mailed to the other.
--
-- On the shared list, what a character adds by hand is kept apart under that character (Owners), so the list can show
-- This Character Only: its own queue's needs and what it added. A quantity lowered in that view is kept under the
-- character too, as a negative amount, never below minus its own queue's need: it lowers that character's need and
-- nobody else's. Data() then holds only what was lowered with every character listed, and what was added before
-- 0.11.0, which has no owner and shows for every character.
local NONE = {}

local function FactionList()
    local lists, faction = FP.db.shoppingFaction, UnitFactionGroup("player") or "Neutral"
    lists[faction] = lists[faction] or {}
    return lists[faction]
end

-- Who added what by hand to the shared list (or lowered, when negative): [itemID] = { [character key] = quantity }.
-- Nil with a character's own list.
local function Owners()
    if FP.db.shoppingScope ~= "account" then return end
    local all, faction = FP.db.shoppingOwners, UnitFactionGroup("player") or "Neutral"
    all[faction] = all[faction] or {}
    return all[faction]
end

-- What this character and what the others added of an item (less what each lowered).
local function Added(itemID)
    local me, mine, others = FP.Alts:GetCharacterKey(), 0, 0
    for key, n in pairs((Owners() or NONE)[itemID] or NONE) do
        if key == me then mine = n else others = others + n end
    end
    return mine, others
end

-- Who added an item by hand: { [character key] = quantity }, empty when nobody did.
function Shop:AddedBy(itemID)
    local out = {}
    for key, n in pairs((Owners() or NONE)[itemID] or NONE) do
        if n > 0 then out[key] = n end
    end
    return out
end

-- What `key` (the current character without it) added to the list by hand, above zero only: { [itemID] = quantity }.
-- The Transfer Planner asks that character's other characters for these, like its queue's materials
-- (Queue:TransferNeeds). A character's own list is readable only on that character, so another one's is empty.
function Shop:HandAdded(key)
    local me, out = FP.Alts:GetCharacterKey(), {}
    key = key or me
    local owners = Owners()
    if owners then
        for itemID, by in pairs(owners) do
            if (by[key] or 0) > 0 then out[itemID] = by[key] end
        end
    elseif key == me then
        for itemID, n in pairs(FP.chardb.shopping) do
            if n > 0 then out[itemID] = n end
        end
    end
    return out
end

-- This Character Only (the shared list's check box, kept per character): the list, and all that reads it, leaves out
-- the other characters' queue needs and what they added by hand.
function Shop:OwnOnly() return FP.db.shoppingScope == "account" and FP.chardb.shopOwnOnly == true end

function Shop:SetOwnOnly(on)
    FP.chardb.shopOwnOnly = on or nil
    FP:Changed("shop")
end

function Shop:Data()
    if FP.db.shoppingScope == "account" then return FactionList() end
    return FP.chardb.shopping
end

-- Before 0.10.0 the queue's share was added into the saved quantities when you asked for it, and remembered per character
-- in chardb.shoppingQueue. Takes that share back out, since the queues' part is now calculated on its own.
function Shop:MoveOldQueueShare()
    local from = FP.chardb.shoppingQueue
    if not from then return end
    local d = self:Data()
    for itemID, share in pairs(from) do
        if d[itemID] then
            local left = d[itemID] - share
            d[itemID] = left > 0 and left or nil
        end
    end
    FP.chardb.shoppingQueue = nil
end

-- 0.10.0 makes the shared list (per faction) the default. Once per account the setting is switched to it (later choices
-- are kept). The one shared list from before (FP.db.shopping, for every faction) goes to the faction of the first
-- character to log in. And once per character its own list is added into its faction's list at its next login, then
-- emptied. Only what you added yourself moves: a quantity lowered below a queue's need was about that queue alone.
local function AddInto(into, from)
    for itemID, n in pairs(from) do
        if n > 0 then into[itemID] = (into[itemID] or 0) + n end
    end
    wipe(from)
end

function Shop:MoveToAccountList()
    local db, chardb = FP.db, FP.chardb
    if not db.shopAccountDefault then db.shopAccountDefault, db.shoppingScope = true, "account" end
    if next(db.shopping) then AddInto(FactionList(), db.shopping) end
    if chardb.shopMoved then return end
    chardb.shopMoved = true
    AddInto(FactionList(), chardb.shopping)
end

-- What the crafting queues still need of each item: the current character's queue, and with the shared list every other
-- character's of the same faction too. When alts count toward planning, the list's own plan pools every character's stock, so
-- another queue's full need goes in; otherwise only what that character can't cover from its own bags and bank.
--
-- An item a queue makes for a later entry (bolts for modulators) counts only what is still missing after what that
-- character holds: its need is "what the later entries use, minus what is still queued to make", which grows with each
-- one crafted while the crafted ones sit in the bags. Counted in full, it would climb past a quantity you lowered or
-- cleared and bring the item back with nothing to buy.
local function MadeBy(queue)
    local made = {}
    for _, q in ipairs(queue or {}) do
        if q.output then made[q.output.itemID] = true end
    end
    return made
end

-- Second value, with This Character Only: this character's part of those needs. Third, with the shared list: each
-- character's own need, [character key] = { [itemID] = need }.
Shop.QueueNeeds = FP.Cached(function(self)
    local out, me = {}, FP.Alts:GetCharacterKey()
    local made = MadeBy(FP.Queue:Data())
    for _, r in ipairs(FP.Queue:Requirements()) do
        local need = r.need
        if made[r.itemID] then
            local _, _, total, mail = FP.Inv:Owned(r.itemID)
            need = need - total - mail
        end
        if need > 0 then out[r.itemID] = need end
    end
    self.cover = {}
    if FP.db.shoppingScope ~= "account" then return out end
    local mine, own = {}, nil
    for itemID, need in pairs(out) do mine[itemID] = need end
    local per = { [me] = mine }
    if self:OwnOnly() then
        own = {}
        for itemID, need in pairs(out) do own[itemID] = need end
    end
    local pooled = FP.Planner:Applies()
    for key, rec in pairs(FP.db.characters) do
        -- Only your characters of this faction: what is bought here can't be mailed to the other one.
        if key ~= me and rec.queue and #rec.queue > 0 and not FP.Alts:IsOtherFaction(rec) then
            local theirs = MadeBy(rec.queue)
            for _, r in ipairs(FP.Queue:Requirements(key)) do
                local _, _, held, mail = FP.Planner:Holding(key, r.itemID)
                local need = (pooled and not theirs[r.itemID]) and r.need or r.need - held - mail
                if need > 0 then
                    out[r.itemID] = (out[r.itemID] or 0) + need
                    per[key] = per[key] or {}
                    per[key][r.itemID] = need
                end
            end
        end
    end
    -- What one character's queue makes beyond its own use covers what the others still need, so the list keeps only
    -- the rest; that craft's materials are already in its queue's needs. self.cover keeps who covers what, for the
    -- tooltips: [itemID] = { need, made, by } (by as in Queue:Cover).
    for itemID, c in pairs(FP.Queue:Cover()) do
        local need = out[itemID]
        if need then
            self.cover[itemID] = { need = need, made = c.made, by = c.by }
            out[itemID] = need > c.made and need - c.made or nil
        end
    end
    -- This character's part is no more than what is left for all of them after that.
    for itemID, need in pairs(own or NONE) do
        local left = math.min(need, out[itemID] or 0)
        own[itemID] = left > 0 and left or nil
    end
    return out, own, per
end)

-- Which other characters `qty` of an item bought now is for, by the shared list: { { key, qty } }, each no more than
-- its queue still needs and it added by hand. Empty when the list shows this character's needs alone.
function Shop:SendTo(itemID, qty)
    local out = {}
    if FP.db.shoppingScope ~= "account" or self:OwnOnly() then return out end
    local _, _, per = self:QueueNeeds()
    local me, need = FP.Alts:GetCharacterKey(), self:AddedBy(itemID)
    for key, items in pairs(per) do
        if items[itemID] then need[key] = (need[key] or 0) + items[itemID] end
    end
    for key, n in pairs(need) do
        if key ~= me then out[#out + 1] = { key = key, qty = math.min(n, qty) } end
    end
    table.sort(out, function(a, b) return a.key < b.key end)
    return out
end

-- Who covers what of the shared list's queue needs (see QueueNeeds); empty with the character's own list.
function Shop:Cover()
    self:QueueNeeds()
    return self.cover
end

-- Every listed item's quantity, queues' part and your part: { [itemID] = { qty, queue, mine } }. With This Character
-- Only, the queues' part is this character's and your part leaves out what the others added.
Shop.Quantities = FP.Cached(function(self)
    local d, out, owners = self:Data(), {}, Owners() or NONE
    local queue, own, per = self:QueueNeeds()
    local ids = {}
    for itemID in pairs(d) do ids[itemID] = true end
    for itemID in pairs(Owners() or NONE) do ids[itemID] = true end
    for itemID in pairs(queue) do ids[itemID] = true end
    for itemID in pairs(ids) do
        local q, part = queue[itemID] or 0, d[itemID] or 0
        if part < -q then -- the queues need less than when it was lowered
            part = -q
            d[itemID] = part ~= 0 and part or nil
        end
        -- A character's lowering is no more than its queue still needs.
        for key, n in pairs(owners[itemID] or NONE) do
            local least = -((per[key] or NONE)[itemID] or 0)
            if n < least then owners[itemID][key] = least ~= 0 and least or nil end
        end
        local mine, others = Added(itemID)
        local shown = own and (own[itemID] or 0) or q
        local extra = part + mine + (own and 0 or others)
        if shown + extra > 0 then out[itemID] = { qty = shown + extra, queue = shown, mine = extra } end
    end
    return out
end)

-- The quantity shown for one item, 0 when it isn't listed.
function Shop:Quantity(itemID)
    local e = self:Quantities()[itemID]
    return e and e.qty or 0
end

-- Moves an item's quantity by `delta`. More: a lowering is undone first, and the rest is added under this character
-- (on a character's own list, to its part). Less: what this character added goes first, then what has no owner. Past
-- that, with This Character Only the rest lowers this character's own need; otherwise what the others added goes
-- next, and the rest lowers the item below the queues' part for every character.
local function Change(self, itemID, delta)
    local d, owners, me, ownOnly = self:Data(), Owners(), FP.Alts:GetCharacterKey(), self:OwnOnly()
    local part, by = d[itemID] or 0, owners and owners[itemID]
    local function Share(key, n) by[key] = n ~= 0 and n or nil end
    if delta > 0 then
        local function Undo(key)
            local n = math.min(delta, -by[key])
            Share(key, by[key] + n)
            delta = delta - n
        end
        if by and (by[me] or 0) < 0 then Undo(me) end
        if part < 0 then
            local n = math.min(delta, -part)
            part, delta = part + n, delta - n
        end
        if by and not ownOnly then
            for key, n in pairs(by) do
                if n < 0 then Undo(key) end
            end
        end
        if not owners then
            part = part + delta
        elseif delta > 0 then
            by = by or {}
            owners[itemID] = by
            by[me] = (by[me] or 0) + delta
        end
    elseif delta < 0 then
        local left = -delta
        local function Take(key)
            local n = math.min(left, by[key])
            Share(key, by[key] - n)
            left = left - n
        end
        if by and (by[me] or 0) > 0 then Take(me) end
        if part > 0 then
            local n = math.min(left, part)
            part, left = part - n, left - n
        end
        if ownOnly then
            if left > 0 then
                by = by or {}
                owners[itemID] = by
                by[me] = (by[me] or 0) - left
            end
        else
            for key, n in pairs(by or NONE) do
                if n > 0 then Take(key) end
            end
            part = part - left
        end
    end
    if by and not next(by) then owners[itemID] = nil end
    d[itemID] = part ~= 0 and part or nil
    FP:Touch()
end

-- Makes the item show `count`.
local function SetShown(self, itemID, count)
    local e = self:Quantities()[itemID]
    Change(self, itemID, count - (e and e.qty or 0))
end

function Shop:Add(itemID, qty)
    Change(self, itemID, math.max(1, qty or 1))
    FP:Changed("shop")
end

-- Off the list while the queues' need holds; it comes back with what the queues add later.
function Shop:Remove(itemID)
    SetShown(self, itemID, 0)
    FP:Changed("shop")
end

-- Replaces the shown quantity; zero removes the item.
function Shop:SetQuantity(itemID, count)
    SetShown(self, itemID, math.max(0, count))
    FP:Changed("shop")
end

-- Drops your changes to the items the queues need, so they show exactly the queues' part again. Items only you added
-- stay as they are.
function Shop:ResetToQueue()
    local d, owners, me = self:Data(), Owners() or NONE, FP.Alts:GetCharacterKey()
    local queue, own = self:QueueNeeds()
    for itemID in pairs(own or queue) do
        d[itemID] = nil
        local by = owners[itemID]
        if by and own then by[me] = nil end
        if by and not (own and next(by)) then owners[itemID] = nil end
    end
    FP:Changed("shop")
end

-- The list is one requirement set for the transfer planner; toBuy is its shortage, so stock that alts can send
-- is not bought when they count toward planning.
Shop.Aggregate = FP.Cached(function(self)
    local reqs, parts = {}, self:Quantities()
    for itemID, e in pairs(parts) do reqs[#reqs + 1] = { itemID = itemID, need = e.qty } end
    table.sort(reqs, function(a, b) return a.itemID < b.itemID end) -- a stable order keeps the plan cache key stable
    local plan = FP.Planner:Plan(reqs)
    local out = {}
    for _, r in ipairs(reqs) do
        local it = plan.byItem[r.itemID]
        local owned, toBuy, alts = 0, 0, 0
        if it then owned, toBuy, alts = it.have, it.shortage, plan.applies and it.transfer or 0 end
        local unit = FP.Prices:BuyUnit(r.itemID)
        out[#out + 1] = { itemID = r.itemID, name = FP.ItemName(r.itemID), needed = r.need, owned = owned,
            queue = parts[r.itemID].queue, mine = parts[r.itemID].mine, cover = self.cover[r.itemID],
            alts = alts, plan = it, toBuy = toBuy, unit = unit, cost = unit and FP.Prices:BuyCost(r.itemID, toBuy) or nil,
            vendor = FP.Prices:BuysAtVendor(r.itemID) } -- one for a vendor, not the auction house
    end
    table.sort(out, function(a, b)
        if (a.toBuy > 0) ~= (b.toBuy > 0) then return a.toBuy > 0 end
        return a.name < b.name
    end)
    return out
end)

-- What the queues still need of one item that nobody holds: the list's still-to-buy, up to the queues' part. What is
-- left to craft, where QueueNeeds is what the queues use.
function Shop:QueueMissing(itemID)
    for _, e in ipairs(self:Aggregate()) do
        if e.itemID == itemID then return math.min(e.queue, e.toBuy) end
    end
    return 0
end

-- The other character of yours of this faction with the most points in Bartering, when that is more than this one
-- has: its key, and what it pays at a vendor as a share of this character's price there (0.9 with two points against
-- none). Nil with no such character. Bartering alone: what reputation discounts the other character has is not known
-- here.
function Shop:BarterAlt()
    local W = FP.Waypoint
    local mine, best, bestRank = W:Bartering(), nil, 0
    for _, key in ipairs(FP.Alts:Eligible()) do
        local rank = FP.db.characters[key].bartering or 0
        if rank > bestRank then best, bestRank = key, rank end
    end
    if bestRank > mine then return best, (100 - W.BARTERING_OFF * bestRank) / (100 - W.BARTERING_OFF * mine) end
end

-- The marker of a Shopping List row to buy at a vendor while BarterHint's line shows: the vendor badge of the
-- reagent cards.
Shop.VENDOR_MARK = "|TInterface\\Icons\\INV_Misc_Map_01:0|t"

-- "Elaadrin Windsight Has Bartering: Save 1g 20s at Vendors" when BarterAlt's character would pay less for `spend`
-- copper of vendor purchases at this character's prices: a Buy List's total, or with `marked` the Shopping List's
-- rows to buy at a vendor, which then reads "... on Marked Items" with the rows' marker after it. Nil with no such
-- character, or when less than a copper would be saved.
function Shop:BarterHint(spend, marked)
    local key, share = self:BarterAlt()
    local saved = key and spend * (1 - share)
    if not saved or saved < 1 then return end
    local text = L[marked and "%s Has %s: Save %s on Marked Items" or "%s Has %s: Save %s at Vendors"]:format(
        FP.Alts:CharacterName(key), C_Spell.GetSpellName(FP.Waypoint.BARTERING_SPELL), FP.Prices:Format(saved))
    return marked and text .. " " .. self.VENDOR_MARK or text
end

-- Whether anything still to buy is for the auction house: not an item a vendor sells for no more (e.vendor).
function Shop:NeedsAuction()
    for _, e in ipairs(self:Aggregate()) do
        if e.toBuy > 0 and not e.vendor then return true end
    end
    return false
end

-- Items still to buy, their estimated total cost, and how many have no price. data: an Aggregate result.
function Shop:Summary(data)
    local items, cost, unpriced = 0, 0, 0
    for _, e in ipairs(data or self:Aggregate()) do
        if e.toBuy > 0 then
            items = items + 1
            if e.cost then cost = cost + e.cost else unpriced = unpriced + 1 end
        end
    end
    return items, cost, unpriced
end

-- A recipe just learned: one of its recipe item comes off the list, where the Skill Up Route put it
-- (Guide:QueueSteps). Used up, it is no longer held, so it would read as still to buy.
FP:RegisterEvent("NEW_RECIPE_LEARNED", function(_, recipeID)
    local changed
    for _, item in ipairs(FP.Waypoint.RecipeItemsOf(recipeID)) do
        local e = Shop:Quantities()[item]
        if e and e.mine > 0 then
            Change(Shop, item, -1)
            changed = true
        end
    end
    if changed then FP:Changed("shop") end
end)

-- Empties the list; what the queues need comes back as they add to it.
function Shop:Clear()
    if self:OwnOnly() then
        -- Only what is shown: the other characters' needs and what they added stay.
        for itemID, e in pairs(self:Quantities()) do Change(self, itemID, -e.qty) end
    else
        local d = self:Data()
        wipe(d)
        wipe(Owners() or {})
        for itemID, q in pairs(self:QueueNeeds()) do d[itemID] = -q end
    end
    FP:Changed("shop")
end

function Shop:RemoveDone()
    for _, e in ipairs(self:Aggregate()) do
        if e.toBuy == 0 then Change(self, e.itemID, -e.needed) end
    end
    FP:Changed("shop")
end
