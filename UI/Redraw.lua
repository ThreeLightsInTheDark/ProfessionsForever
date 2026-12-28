local _, FP = ...
local UI = FP.UI

-- Data says what changed with FP:Changed(what); each visible window that shows it redraws once on the next frame,
-- however many changes land together, instead of every change redrawing the other windows at once.
--   queue: the queue's entries; shop: the shopping list; plan: what alts can supply, or the planning mode;
--   cooldowns: the tracked cooldowns; sends: what this character should mail other characters (Alts/Outgoing.lua),
--   or the mailbox opening or closing; inventory: the bags or the bank, or the bank opening or closing;
--   gear: the gear in a mailbox, for Disenchanting Mode; items: an item's name or icon arrived from the server; prices: the price source's prices changed (Core/Prices.lua);
--   camp: a camp item's shared cooldown started or ended (Core/Camp.lua);
--   orders: Merchant's Favor, a writ delivered or what a crate pays (Core/Orders.lua); standing: reputation with
--   the camp's faction, a writ accepted, or the Performance Bonus talent, which only its window shows;
--   discovery: an item turned out not to be found by any player yet, or to be found now (FP.ItemHidden).
local SHOWN_IN = {
    inventory = { "main", "queue", "shop", "transfer", "launcher", "camp", "orders", "guide", "tooltips", "auctionator" },
    items = { "main", "queue", "shop", "transfer", "camp", "orders", "guide", "tooltips", "auctionator" },
    gear = { "disenchant", "footer" },
    camp = { "camp", "footer", "launcher" },
    orders = { "orders", "footer" },
    standing = { "orders" },
    queue = { "queue", "detail", "footer", "transfer", "launcher", "shop", "orders", "tooltips", "auctionator" },
    -- The Transfer Planner plans what was added to the list by hand (Queue:TransferNeeds).
    shop = { "shop", "detail", "footer", "transfer", "launcher", "orders", "tooltips", "auctionator" },
    plan = { "main", "queue", "shop", "transfer", "characters", "launcher", "orders", "tooltips", "auctionator" },
    cooldowns = { "cooldowns", "footer", "launcher" },
    sends = { "footer", "transfer", "launcher", "shop", "disenchant", "auctionator" }, -- Disenchanting Mode marks gear asked for
    prices = { "main", "queue", "shop", "disenchant", "orders", "route" }, -- the leveling route is chosen by price
    discovery = { "main", "queue", "shop", "route" }, -- the route leaves out recipes for items nobody has found
}

-- What the queue's prerequisite crafts are calculated from (Queue:Balance): a change to one of these brings them in
-- line before the windows redraw. `balance` waits through a crafting run, which Balance leaves alone.
local BALANCED_BY = { queue = true, plan = true, inventory = true, prices = true }
local balance, balancing = false, false

-- Two sets taking turns, so a change made while redrawing is kept for the next frame.
local dirty, spare, scheduled = {}, {}, false

local function Flush()
    if balance and not FP.Queue.run then
        -- What Balance changes is redrawn below, and is no reason to balance again.
        balance, balancing = false, true
        xpcall(FP.Queue.Balance, geterrorhandler(), FP.Queue)
        balancing = false
    end
    local d = dirty
    dirty, spare, scheduled = spare, d, false
    if d.main then
        UI:QueueRefresh() -- the main window's full refresh redraws its recipe panel and footer too
    elseif UI.frame and UI.frame:IsShown() then
        if d.detail then UI:UpdateDetail() end
        if d.footer then UI:RefreshFooter() end
    end
    if d.queue then FP.Queue:Update() end
    if d.shop then FP.Shop:Update() end
    if d.transfer then FP.Transfer:QueueUpdate() end
    if d.cooldowns then FP.CooldownPanel:Update() end
    if d.camp then FP.CampPanel:Update() end
    if d.orders then FP.OrdersPanel:Update() end
    if d.route then FP.GuidePanel:Invalidate() elseif d.guide then FP.GuidePanel:Update() end
    if d.characters then FP.Options:RefreshCharacters() end
    if d.launcher then FP.Launcher:QueueUpdate() end
    if d.auctionator then FP.Shop:SyncAuctionator() end -- Auctionator's copy of the shopping list, window open or not
    if d.tooltips then FP.Tooltips:Changed() end -- Tooltips/Tooltips.lua: the queue needs on item tooltips
    -- Rescanned too, so the list's Best Value sort and Worth Disenchanting Only filter use the new values.
    if d.disenchant then UI:UpdateDisenchantMode(true) end
    wipe(d)
end

function FP:Changed(what)
    self:Touch()
    if BALANCED_BY[what] and not balancing then balance = true end
    for _, part in ipairs(SHOWN_IN[what]) do dirty[part] = true end
    if not scheduled then
        scheduled = true
        C_Timer.After(0, Flush)
    end
end
