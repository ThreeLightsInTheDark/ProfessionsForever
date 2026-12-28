local _, FP = ...
local L = FP.L
local Outgoing = {}
FP.Outgoing = Outgoing

-- What each character should mail the others. It is calculated from each recipient's queue (Core/Queue.lua, kept
-- account-wide) every time it is asked, so it always matches the queues. Only what can't be calculated is saved:
-- FP.db.transfers[recipientKey] = { manual = { [senderKey] = { [itemID] = quantity } },
--                                   gear = { [senderKey] = { [guid] = link } }, gold = { [senderKey] = copper } }
-- `manual` holds what the recipient asked a character for by hand in the Transfer Planner, apart from any queue: it is
-- counted off as it is mailed (RecordSent), and so is `gold`, money to send. `gear` holds single pieces of gear asked for from Disenchanting Mode, by
-- GUID, since random-enchant pieces share one item ID. A piece is asked for only while the sender still holds it
-- (its saved gear, Alts/AltInventory.lua "Gear"): once mailed, sold, disenchanted or equipped it drops (PruneGear).
-- What has been mailed for a queue is not kept here: it is in the recipient's mailbox, which its record counts as its
-- own (Alts/AltInventory.lua, "Mail"), so its plan no longer asks for it.

local EMPTY = {}

-- Before 0.10.0 each crafter saved a snapshot of what others should send it (`senders`, by Publish or by queueing
-- for it). Those came from queues that may have changed since, so they are dropped and calculated again.
function Outgoing:MoveOldTransfers()
    for key, entry in pairs(FP.db.transfers) do
        entry.senders, entry.name, entry.realm, entry.class, entry.sent = nil, nil, nil, nil, nil
        if next(entry) == nil then FP.db.transfers[key] = nil end
    end
end

-- A removed character is owed nothing and asked for nothing.
FP.Alts:OnRemove(function(key)
    FP.db.transfers[key] = nil
    for recipient, entry in pairs(FP.db.transfers) do
        if entry.manual then entry.manual[key] = nil end
        if entry.gear then entry.gear[key] = nil end
        if entry.gold then entry.gold[key] = nil end
        Outgoing.Tidy(recipient)
    end
end)

---------------------------------------------------------------------------
-- Requests made by hand: items asked for in the Transfer Planner, gear asked for from Disenchanting Mode
---------------------------------------------------------------------------
-- Drops the empty tables a removed request leaves behind.
function Outgoing.Tidy(recipient)
    local entry = FP.db.transfers[recipient]
    if not entry then return end
    for _, field in ipairs({ "manual", "gear", "gold" }) do
        local t = entry[field]
        if t then
            for sender, list in pairs(t) do
                if type(list) == "table" and next(list) == nil then t[sender] = nil end
            end
            if next(t) == nil then entry[field] = nil end
        end
    end
    if next(entry) == nil then FP.db.transfers[recipient] = nil end
end

-- The table `field` ("manual" or "gear") of what `recipient` asked `sender` for, made when `create` is set.
local function Asks(recipient, field, sender, create)
    local entry = FP.db.transfers[recipient]
    if not entry then
        if not create then return nil end
        entry = {}
        FP.db.transfers[recipient] = entry
    end
    local t = entry[field]
    if not t then
        if not create then return nil end
        t = {}
        entry[field] = t
    end
    if not t[sender] and create then t[sender] = {} end
    return t[sender]
end

-- How many of an item `recipient` asked `sender` for by hand.
function Outgoing:Asked(recipient, sender, itemID)
    local t = Asks(recipient, "manual", sender)
    return t and t[itemID] or 0
end

-- Sets how many of an item `recipient` asks `sender` for; 0 removes the request.
function Outgoing:SetAsked(recipient, sender, itemID, qty)
    qty = math.max(0, math.floor(qty or 0))
    local t = Asks(recipient, "manual", sender, qty > 0)
    if t then t[itemID] = qty > 0 and qty or nil end
    self.Tidy(recipient)
    FP:Changed("sends")
end

-- How much money (copper) `recipient` gets from `sender` by hand.
function Outgoing:Gold(recipient, sender)
    local entry = FP.db.transfers[recipient]
    return entry and entry.gold and entry.gold[sender] or 0
end

-- Sets how much money `sender` sends `recipient`; 0 removes it.
function Outgoing:SetGold(recipient, sender, copper)
    copper = math.max(0, math.floor(copper or 0))
    local entry = FP.db.transfers[recipient]
    if copper > 0 then
        entry = entry or {}
        FP.db.transfers[recipient] = entry
        entry.gold = entry.gold or {}
        entry.gold[sender] = copper
    elseif entry and entry.gold then
        entry.gold[sender] = nil
    end
    self.Tidy(recipient)
    FP:Changed("sends")
end

-- Whether `sender` still holds the piece of gear with this GUID, as of its last scan.
local function Holds(sender, guid)
    local g = FP.db.characters[sender] and FP.db.characters[sender].deGear
    for _, part in ipairs({ g and g.bags or EMPTY, g and g.bank or EMPTY }) do
        for _, piece in ipairs(part) do
            if piece.guid == guid then return true end
        end
    end
    return false
end

function Outgoing:GearAsked(recipient, sender, guid)
    local t = Asks(recipient, "gear", sender)
    return t and t[guid] ~= nil or false
end

-- Asks `sender` to send `recipient` the piece with this GUID (`link` set), or stops asking (`link` nil).
function Outgoing:SetGearAsked(recipient, sender, guid, link)
    local t = Asks(recipient, "gear", sender, link ~= nil)
    if t then t[guid] = link end
    self.Tidy(recipient)
    FP:Changed("sends")
end

-- The current character's gear was scanned: pieces it no longer holds are no longer asked for. Not while its bank is
-- open: a piece moved between bags and bank would be missing from both for a moment.
function Outgoing:PruneGear()
    if FP.Inv.bankOpen then return end
    local me = FP.Alts:GetCharacterKey()
    local changed = false
    for recipient, entry in pairs(FP.db.transfers) do
        local t = entry.gear and entry.gear[me]
        if t then
            for guid in pairs(t) do
                if not Holds(me, guid) then t[guid], changed = nil, true end
            end
            self.Tidy(recipient)
        end
    end
    if changed then FP:Changed("sends") end
end

-- The pieces `recipient` asked `sender` for that it still holds: { { guid, link, itemID } }, by name.
local function GearList(recipient, sender)
    local out = {}
    for guid, link in pairs(Asks(recipient, "gear", sender) or EMPTY) do
        if Holds(sender, guid) then
            out[#out + 1] = { guid = guid, link = link, itemID = C_Item.GetItemInfoInstant(link) }
        end
    end
    table.sort(out, function(a, b) return a.link < b.link end)
    return out
end

local function ByName(a, b)
    local na, nb = a.name:lower(), b.name:lower()
    if na ~= nb then return na < nb end
    return a.key < b.key
end

-- What `recipient` gets from the other characters by hand: { { key, name, realm, class, items = { { itemID, qty } },
-- gear = { { guid, link, itemID } }, gold (copper) } }, by name.
function Outgoing:Requests(recipient)
    local out, entry, senders = {}, FP.db.transfers[recipient], {}
    for _, field in ipairs({ "manual", "gear", "gold" }) do
        for sender in pairs(entry and entry[field] or EMPTY) do senders[sender] = true end
    end
    for sender in pairs(senders) do
        local rec = FP.db.characters[sender]
        local r = { key = sender, name = rec.name or sender, realm = rec.realm, class = rec.class, items = {},
            gear = GearList(recipient, sender), gold = self:Gold(recipient, sender) }
        for itemID, qty in pairs(entry.manual and entry.manual[sender] or EMPTY) do
            r.items[#r.items + 1] = { itemID = itemID, qty = qty }
        end
        table.sort(r.items, function(a, b) return a.itemID < b.itemID end)
        if #r.items > 0 or #r.gear > 0 or r.gold > 0 then out[#out + 1] = r end
    end
    table.sort(out, ByName)
    return out
end

-- What `sender` sends the other characters by hand (not for a queue): { { key (the recipient), name, realm, class,
-- items = { { itemID, qty } }, gear = { { guid, link, itemID } }, gold (copper) } }, by name. The shape of a Pending
-- entry, so the Mail button can attach it.
function Outgoing:ManualSends(sender)
    local out = {}
    for recipient in pairs(FP.db.transfers) do
        local rec = FP.db.characters[recipient]
        if rec and recipient ~= sender then
            local r = { key = recipient, name = rec.name or recipient, realm = rec.realm, class = rec.class, items = {},
                gear = GearList(recipient, sender), gold = self:Gold(recipient, sender) }
            for itemID, qty in pairs(Asks(recipient, "manual", sender) or EMPTY) do
                r.items[#r.items + 1] = { itemID = itemID, qty = qty }
            end
            table.sort(r.items, function(a, b) return a.itemID < b.itemID end)
            if #r.items > 0 or #r.gear > 0 or r.gold > 0 then out[#out + 1] = r end
        end
    end
    table.sort(out, ByName)
    return out
end

-- The characters `key` can mail or be mailed by: every other character of its faction (mail can't cross factions).
function Outgoing:SameFaction(key)
    local out, faction = {}, FP.db.characters[key].faction
    for other, rec in pairs(FP.db.characters) do
        if other ~= key and (faction == nil or rec.faction == nil or rec.faction == faction) then
            out[#out + 1] = { key = other, name = rec.name or other }
        end
    end
    table.sort(out, ByName)
    return out
end

-- The part of what this character should send `recipient` that its plan asks for (its queue's materials and what it
-- added to the Shopping List by hand, Queue:TransferNeeds): { [itemID] = n }.
local function QueuePart(recipient)
    local want, rec = {}, FP.db.characters[recipient]
    if (rec.queue and #rec.queue > 0) or next(FP.Shop:HandAdded(recipient)) then
        local c = FP.Queue:TransferNeeds(recipient).byCharacter[FP.Alts:GetCharacterKey()]
        for _, item in ipairs(c and c.items or EMPTY) do want[item.itemID] = item.transfer end
    end
    return want
end

-- What this character should still send: { { key, name, realm, class, items = { { itemID, qty, asked } },
-- gear = { { guid, link, itemID } }, gold (copper) } }, by name. `asked` is the part of qty asked for by hand, the rest is for the
-- recipient's queue.
Outgoing.Pending = FP.Cached(function(self)
    local out, me = {}, FP.Alts:GetCharacterKey()
    for key, rec in pairs(FP.db.characters) do
        if key ~= me then
            local want, asked = QueuePart(key), Asks(key, "manual", me) or EMPTY
            for itemID, qty in pairs(asked) do want[itemID] = (want[itemID] or 0) + qty end
            local gear, gold = GearList(key, me), self:Gold(key, me)
            if next(want) or #gear > 0 or gold > 0 then
                local p = { key = key, name = rec.name or key, realm = rec.realm, class = rec.class, items = {}, gear = gear,
                    gold = gold }
                for itemID, qty in pairs(want) do
                    p.items[#p.items + 1] = { itemID = itemID, qty = qty, asked = asked[itemID] or 0 }
                end
                table.sort(p.items, function(a, b) return a.itemID < b.itemID end)
                out[#out + 1] = p
            end
        end
    end
    table.sort(out, ByName)
    return out
end)

-- { [itemID] = n }: how many of each item this character should still send, all recipients together. Gear is apart.
function Outgoing:SendTotals()
    local out = {}
    for _, p in ipairs(self:Pending()) do
        for _, item in ipairs(p.items) do out[item.itemID] = (out[item.itemID] or 0) + item.qty end
    end
    return out
end

-- How many characters this one should still mail, and how many item types (each piece of gear, and money, counting as
-- one) in all.
function Outgoing:PendingTotals()
    local recipients, itemTypes = 0, 0
    for _, p in ipairs(self:Pending()) do
        recipients, itemTypes = recipients + 1, itemTypes + #p.items + #p.gear + (p.gold > 0 and 1 or 0)
    end
    return recipients, itemTypes
end

-- Everything to send `p` (an entry of Pending or Requests) as one list: its items, then its gear as { itemID, qty = 1,
-- link }.
function Outgoing.AllItems(p)
    local out = {}
    for _, item in ipairs(p.items) do out[#out + 1] = item end
    for _, g in ipairs(p.gear) do out[#out + 1] = { itemID = g.itemID, qty = 1, link = g.link } end
    return out
end

-- "2x Linen Cloth, 4x Coarse Thread and 3 more": the first few of `items`, each { itemID, [field] = quantity, link }.
local LISTED = 4
local ItemList
function Outgoing.ItemList(items, field)
    local parts = {}
    for i, item in ipairs(items) do
        if i > LISTED then
            parts[#parts + 1] = L["and %d more"]:format(#items - LISTED)
            break
        end
        parts[#parts + 1] = item[field] .. "x " .. (item.link or FP.ItemName(item.itemID))
    end
    return table.concat(parts, ", ")
end
ItemList = Outgoing.ItemList

-- One chat line per recipient, a few items each, and the money. At login the game has not loaded what sits in the
-- bank or the mailbox, so each line waits for the names it lists.
function Outgoing:Announce()
    for _, p in ipairs(self:Pending()) do
        local all = self.AllItems(p)
        local named = ContinuableContainer:Create()
        for i = 1, math.min(LISTED, #all) do
            if not all[i].link then named:AddContinuable(Item:CreateFromItemID(all[i].itemID)) end
        end
        named:ContinueOnLoad(function()
            local list = ItemList(all, "qty")
            if p.gold > 0 then list = list == "" and FP.Prices:Format(p.gold) or (FP.Prices:Format(p.gold) .. ", " .. list) end
            FP:Print(L["Send to %s: %s"]:format(FP.Alts:Label(p), list))
        end)
    end
end

-- The whole plan for `key`'s queue in chat: what each character, this one included, should send it, and what no one has.
function Outgoing:AnnouncePlan(key)
    local plan, me, rec = FP.Queue:TransferNeeds(key), FP.Alts:GetCharacterKey(), FP.db.characters[key]
    local to = FP.Alts:Label(rec)
    for _, c in ipairs(plan.characters) do
        local list = ItemList(c.items, "transfer")
        if c.key == me then
            FP:Print(L["Send to %s: %s"]:format(to, list))
        else
            FP:Print(L["%s sends %s: %s"]:format(FP.Alts:Label(c), to, list))
        end
    end
    local missing = {}
    for _, it in ipairs(plan.items) do
        if it.stillMissing > 0 then missing[#missing + 1] = { itemID = it.itemID, qty = it.stillMissing } end
    end
    if #missing > 0 then FP:Print(L["Still missing for %s: %s"]:format(to, ItemList(missing, "qty"))) end
end

-- Mail sent to one of your other characters is in its mailbox now: items is { [itemID] = n }, money the copper sent
-- (not cash on delivery), which comes off the money it was to get from this character. Its queue's part comes
-- off by itself, since the mail counts as the recipient's; what the mail carries beyond that comes off what it asked
-- this character for by hand. Gear asked for drops at this character's next bag scan (PruneGear).
function Outgoing:RecordSent(recipient, items, money)
    local key = FP.Alts:KeyByName(recipient)
    if not key then return end
    local me = FP.Alts:GetCharacterKey()
    if money > 0 and self:Gold(key, me) > 0 then self:SetGold(key, me, self:Gold(key, me) - money) end
    local asked = Asks(key, "manual", me)
    if asked then
        local queued = QueuePart(key)
        for itemID, n in pairs(items) do
            local a = asked[itemID]
            if a then
                local left = a - math.max(0, n - (queued[itemID] or 0))
                asked[itemID] = left > 0 and left or nil
            end
        end
        self.Tidy(key)
    end
    FP.Alts:AddMail(key, items)
    FP:Changed("sends")
end
