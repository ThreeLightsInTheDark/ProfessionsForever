local _, FP = ...
local L = FP.L
local Outgoing = FP.Outgoing -- created in Alts/Outgoing.lua

-- The mailbox work behind Alts/Outgoing.lua's requests: writing a mail and attaching what is to be sent (splitting
-- and putting stacks together first), noting what a sent mail carried, reading the inbox, and collecting from it.

---------------------------------------------------------------------------
-- Mailbox
---------------------------------------------------------------------------
local function ReadAttachments()
    local out = {}
    for i = 1, ATTACHMENTS_MAX_SEND do
        local _, itemID, _, count = GetSendMailItem(i)
        if type(itemID) == "number" and itemID > 0 then out[itemID] = (out[itemID] or 0) + (count or 1) end
    end
    return out
end

-- Switches the open mailbox to Send Mail and fills in the recipient and the subject where those boxes are empty.
function Outgoing.StartMail(name, subject)
    if not SendMailFrame:IsShown() then MailFrameTab_OnClick(nil, 2) end -- the Send Mail tab
    if SendMailNameEditBox:GetText() == "" then SendMailNameEditBox:SetText(name) end
    if SendMailSubjectEditBox:GetText() == "" then SendMailSubjectEditBox:SetText(subject) end
end

-- The first attachment slot that is free and not taken by `used` (marked taken there), or nil when the mail is full.
local function FreeAttachment(used)
    for i = 1, ATTACHMENTS_MAX_SEND do
        if not used[i] and not GetSendMailItem(i) then
            used[i] = true
            return i
        end
    end
end

local function AttachTo(i, bag, slot)
    ClearCursor()
    C_Container.PickupContainerItem(bag, slot)
    ClickSendMailItemButton(i)
    ClearCursor() -- in case the slot refused it
end

-- Split stacks on their way to an empty bag slot, attached once they are there: { bag, slot, i (the attachment slot
-- kept for it), itemID, count }. A split stack can't go straight from the cursor onto a mail: the mail takes the
-- whole stack it came from.
local landing = {}

local function AttachLanded()
    if #landing == 0 then return end
    if not SendMailFrame:IsShown() then wipe(landing) return end
    -- Off the list before attaching: each attach fires ITEM_LOCK_CHANGED straight away, which runs this again.
    local ready = {}
    for n = #landing, 1, -1 do
        local s = landing[n]
        local info = C_Container.GetContainerItemInfo(s.bag, s.slot)
        if info and not info.isLocked then ready[#ready + 1] = table.remove(landing, n) end
    end
    for _, s in ipairs(ready) do
        local i = GetSendMailItem(s.i) and FreeAttachment({}) or s.i -- its slot taken by hand meanwhile
        if i then AttachTo(i, s.bag, s.slot) end
    end
end
FP:RegisterEvent("BAG_UPDATE_DELAYED", AttachLanded)
FP:RegisterEvent("ITEM_LOCK_CHANGED", AttachLanded)
FP:RegisterEvent("MAIL_CLOSED", function() wipe(landing) end)

-- Attaches what is in a bag slot to the mail being written, in its first free attachment slot: `count` of the stack,
-- or all of it without one. A part of a stack is split off into an empty bag slot first and attached a moment later,
-- once it is there. The game fills the attachment and bag slots a moment after each move, so a caller attaching
-- several things passes the same `used` table each time to keep track of them. False when every attachment slot is
-- taken, "bags" when there is no empty bag slot to split into.
function Outgoing.AttachSlot(bag, slot, count, used)
    used = used or {}
    local i = FreeAttachment(used)
    if not i then return false end
    if not count then
        AttachTo(i, bag, slot)
        return true
    end
    local toBag, toSlot = FP.Inv:FreeSlot(used)
    if not toBag then
        used[i] = nil
        return "bags"
    end
    ClearCursor()
    C_Container.SplitContainerItem(bag, slot, count)
    C_Container.PickupContainerItem(toBag, toSlot)
    landing[#landing + 1] = { bag = toBag, slot = toSlot, i = i, itemID = C_Container.GetContainerItemID(bag, slot), count = count }
    return true
end

-- The stacks of an item in the bags that can go on a mail: { bag, slot, count }. Soulbound and locked ones are left
-- out (an item attached to the mail is locked in the bag, so it is never attached twice).
local function MailableStacks(itemID)
    local out = {}
    for _, bag in ipairs(FP.Inv:CarriedBags()) do
        for slot = 1, C_Container.GetContainerNumSlots(bag) do
            local info = C_Container.GetContainerItemInfo(bag, slot)
            if info and info.itemID == itemID and not info.isLocked and not info.isBound then
                out[#out + 1] = { bag = bag, slot = slot, count = info.stackCount }
            end
        end
    end
    return out
end

-- The subject of a mail to `p`, by what it is mostly for. Only a Pending entry's items say how much was asked by
-- hand; a ManualSends entry's are all by hand.
local function Subject(p)
    for _, item in ipairs(p.items) do
        if item.asked and item.qty > item.asked then return L["Crafting Materials"] end
    end
    if #p.items == 0 and #p.gear > 0 then return L["Gear to Disenchant"] end
    return L["Manual Transfer"]
end

-- Puts what this character should send `p` (an entry of Pending) on the mail being written: from the bags each piece of gear asked for, found by its GUID, and as much of each item as is still
-- asked (less what is already attached), in as few attachments as the stacks allow: the largest stacks that fit whole,
-- then for the rest the smallest stack that holds it, split when it holds more. Until the attachment slots are full.
local function AttachNow(p)
    local attached, used = ReadAttachments(), {}
    for _, s in ipairs(landing) do attached[s.itemID] = (attached[s.itemID] or 0) + s.count end -- split, not on yet
    local filled, full = 0, false
    local missing = {} -- { itemID, qty }: what the bags don't hold enough of
    local wanted = {}
    for _, g in ipairs(p.gear) do wanted[g.guid] = true end
    if next(wanted) then
        for _, bag in ipairs(FP.Inv:CarriedBags()) do
            for slot = 1, C_Container.GetContainerNumSlots(bag) do
                if full then break end
                local info = C_Container.GetContainerItemInfo(bag, slot)
                if info and not info.isLocked and wanted[C_Item.GetItemGUID(ItemLocation:CreateFromBagAndSlot(bag, slot))] then
                    if Outgoing.AttachSlot(bag, slot, nil, used) then filled = filled + 1 else full = true end
                end
            end
        end
    end
    for _, item in ipairs(p.items) do
        local want = item.qty - (attached[item.itemID] or 0)
        local stacks = MailableStacks(item.itemID)
        table.sort(stacks, function(a, b) return a.count > b.count end)
        local n = 1
        while want > 0 and not full and stacks[n] and stacks[n].count <= want do
            local s = stacks[n]
            if Outgoing.AttachSlot(s.bag, s.slot, nil, used) then want, filled = want - s.count, filled + 1 else full = true end
            n = n + 1
        end
        if want > 0 and not full and stacks[n] then
            local s = stacks[n] -- holds more than the rest; a smaller one that still holds it is better
            for m = n + 1, #stacks do
                if stacks[m].count >= want then s = stacks[m] end
            end
            local done = Outgoing.AttachSlot(s.bag, s.slot, want < s.count and want or nil, used)
            if done == "bags" then
                FP:Print(L["No free bag slot to split %s. Make room in your bags, then click Mail again."]:format(FP.ItemName(item.itemID)))
            elseif done then
                filled = filled + 1
            else
                full = true
            end
        elseif want > 0 and not full then
            missing[#missing + 1] = { itemID = item.itemID, qty = want }
        end
    end
    -- Money goes on as Send Money (never cash on delivery), through the mail window's own money box, since that is
    -- what the game sends when Send is pressed.
    if p.gold > 0 then
        local copper = math.min(p.gold, GetMoney())
        if not SendMailSendMoneyButton:GetChecked() then SendMailSendMoneyButton:Click() end
        MoneyInputFrame_SetCopper(SendMailMoney, copper)
        if copper < p.gold then
            FP:Print(L["You have only %s of the %s to send."]:format(FP.Prices:Format(copper), FP.Prices:Format(p.gold)))
        end
    end
    if full then
        FP:Print(L["The mail's attachment slots are full. Send it, then click Mail again for the rest."])
    elseif #missing > 0 then
        FP:Print(L["Not in your bags, not attached: %s"]:format(Outgoing.ItemList(missing, "qty")))
    elseif filled == 0 and (#p.items > 0 or #p.gear > 0) then
        FP:Print(L["None of it is in your bags to attach."])
    end
end

-- Short stacks of what is to be sent are put together in the bags first, since postage is paid per attachment. The
-- game moves a stack a moment after it is asked to and a slot takes one move at a time, so each pass pairs the short
-- stacks of an item, smallest onto largest, and the next pass follows the bags' update. `merging` is the Pending
-- entry being prepared; it is attached once a pass finds nothing left to put together.
local merging

local function MergePass(p)
    local moved = false
    for _, item in ipairs(p.items) do
        local maxStack = select(8, C_Item.GetItemInfo(item.itemID))
        local short = {}
        for _, s in ipairs(MailableStacks(item.itemID)) do
            if s.count < maxStack then short[#short + 1] = s end
        end
        table.sort(short, function(a, b) return a.count < b.count end)
        local lo, hi = 1, #short
        while lo < hi do
            ClearCursor()
            C_Container.PickupContainerItem(short[lo].bag, short[lo].slot)
            C_Container.PickupContainerItem(short[hi].bag, short[hi].slot) -- what doesn't fit stays where it was
            lo, hi, moved = lo + 1, hi - 1, true
        end
    end
    ClearCursor()
    return moved
end

local function MergeStep()
    if not merging then return end
    if not MailFrame:IsShown() then merging = nil return end
    if MergePass(merging) then return end
    local p = merging
    merging = nil
    AttachNow(p)
end
FP:RegisterEvent("BAG_UPDATE_DELAYED", MergeStep)

-- The Transfer Planner's Mail button, at the open mailbox: switches to Send Mail, fills in `p`'s name (an entry of
-- Pending) and a subject where those boxes are empty, puts short stacks together, then attaches (AttachNow).
function Outgoing:Attach(p)
    if not MailFrame:IsShown() then return end
    Outgoing.StartMail(p.name, Subject(p))
    merging = p
    MergeStep()
end

-- Attachments are still in the slots when the send is requested; the send only counts once the game confirms it.
local sending
local function OnSendMail(recipient)
    sending = { recipient = recipient, items = ReadAttachments(), money = GetSendMailMoney() or 0 }
end
hooksecurefunc("SendMail", OnSendMail)

FP:RegisterEvent("MAIL_SEND_SUCCESS", function(self)
    if sending then self.Outgoing:RecordSent(sending.recipient, sending.items, sending.money) end
    sending = nil
end)
FP:RegisterEvent("MAIL_FAILED", function() sending = nil end)
FP:RegisterEvent("MAIL_SHOW", function(self)
    -- Something to send, or something for the queue waiting to be collected.
    if self.db.mailPrompt and (#self.Outgoing:Pending() > 0 or #self.Planner.MailNeeds(self.Queue:TransferNeeds()) > 0) then
        self.UI:OpenSidePanelFor(self.Transfer, "mail") -- and it closes with the mailbox
    end
    self:Changed("sends") -- the Mail buttons follow the mailbox; the redraw comes a frame later, once it is shown
end)
FP:RegisterEvent("MAIL_CLOSED", function(self)
    self.UI:CloseSidePanelsOpenedBy("mail")
    self:Changed("sends")
end)

-- The current character's inbox, read while its mailbox is open: what waits there is counted as its own, and its gear
-- is saved for Disenchanting Mode. Mail with a cash-on-delivery charge isn't: it isn't yours until it is paid for.
-- The inbox changes in bursts (opening it, taking several items), so it is read once on the next frame. With
-- Syndicator in use its own scan is used for both, and it says when that changed.
local scanPending
local function ScanInbox()
    scanPending = false
    if FP.Alts:UsesSyndicator() then return end
    if not MailFrame:IsShown() then return end -- closed since: the inbox reads as empty then
    local counts, attachments = {}, {}
    for mail = 1, (GetInboxNumItems()) do
        local _, _, _, _, _, cod, _, itemCount = GetInboxHeaderInfo(mail)
        if itemCount and cod == 0 then
            for attachment = 1, ATTACHMENTS_MAX_RECEIVE do
                local _, itemID, _, count, quality = GetInboxItem(mail, attachment)
                if itemID then
                    counts[itemID] = (counts[itemID] or 0) + count
                    attachments[#attachments + 1] = { itemLink = GetInboxItemLink(mail, attachment), quality = quality }
                end
            end
        end
    end
    FP.Alts:SetMail(counts)
    FP.Alts:SetMailGear(attachments)
    FP:Changed("inventory")
end
FP:RegisterEvent("MAIL_INBOX_UPDATE", function()
    if scanPending then return end
    scanPending = true
    C_Timer.After(0, ScanInbox)
end)

---------------------------------------------------------------------------
-- Collecting from the open mailbox: what the queue and the sends need (the Transfer Planner's Collect from Mailbox
-- button), or exact pieces of gear (Disenchanting Mode's)
---------------------------------------------------------------------------
-- The game hands over one attachment at a time and needs a moment for each, and a mail that is emptied disappears and
-- moves the others up. So one stack is taken per step, then the inbox is looked through again. Whole stacks only (a
-- stack in the mail can't be split), never from cash-on-delivery mail (taking it would pay), and it stops when the bags
-- are full, the mailbox closes, or everything wanted is taken.
local COLLECT_STEP = 0.4
Outgoing.COLLECT_STEP = COLLECT_STEP -- Disenchanting Mode waits on a collect by it
local collecting -- [itemID or item link] = still wanted, while a collect is under way

local function FreeBagSlots()
    local free = 0
    for _, bag in ipairs(FP.Inv:CarriedBags()) do free = free + (C_Container.GetContainerNumFreeSlots(bag) or 0) end
    return free
end

local function CollectStep()
    if not collecting then return end
    if not MailFrame:IsShown() then collecting = nil return end
    for mail = 1, (GetInboxNumItems()) do
        local _, _, _, _, _, cod, _, itemCount = GetInboxHeaderInfo(mail)
        if itemCount and cod == 0 then
            for attachment = 1, ATTACHMENTS_MAX_RECEIVE do
                local _, itemID, _, count = GetInboxItem(mail, attachment)
                local key = itemID and (collecting[itemID] and itemID or GetInboxItemLink(mail, attachment))
                local want = key and collecting[key]
                if want and want > 0 then
                    if FreeBagSlots() == 0 then
                        collecting = nil
                        return FP:Print(L["Your bags are full. Make room, then collect again."])
                    end
                    TakeInboxItem(mail, attachment)
                    collecting[key] = want - count
                    return C_Timer.After(COLLECT_STEP, CollectStep)
                end
            end
        end
    end
    collecting = nil -- nothing more of what is wanted
end

-- needs: { { itemID, qty } } (FP.Planner.MailNeeds). Returns false when there is nothing to take.
function Outgoing:Collect(needs)
    if collecting or not MailFrame:IsShown() then return false end
    local want, any = {}, false
    for _, n in ipairs(needs) do
        if n.qty > 0 then want[n.itemID], any = (want[n.itemID] or 0) + n.qty, true end
    end
    if not any then return false end
    collecting = want
    CollectStep()
    return true
end

-- links: { [item link] = how many }, each taken by its exact link. Returns false when a collect is already under way
-- or no mailbox is open.
function Outgoing:CollectLinks(links)
    if collecting or not MailFrame:IsShown() or next(links) == nil then return false end
    collecting = links
    CollectStep()
    return true
end
