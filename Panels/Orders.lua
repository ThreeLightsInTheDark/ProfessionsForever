local _, FP = ...
local L = FP.L
local UI = FP.UI
local Panel = {}
FP.OrdersPanel = Panel

-- The Crates and Writs window (Core/Orders.lua): which Waylaid Crates and Craftsman's Writs are worth doing.
--   Held: the crates and writs this character and the others hold, each with the cheapest way to fill it and a button
--     that queues the crafts or puts what is missing on the shopping list.
--   Buy Crates, Buy Writs: what buying one at the auction house and filling it would cost, per Favor or per
--     reputation.
local ROW_H = 22
-- The list (the library's UI:List) in the window: its edges from the window's, and the height of its column titles.
local LIST_LEFT, LIST_TOP, LIST_RIGHT, LIST_BOTTOM, TITLES_H = 12, 84, 8, 10, 22
-- Its columns, by number, and their widths; the name takes the rest.
local COL_DETAIL, COL_QTY, COL_ACTION = 2, 5, 6
local W_DETAIL, W_PAY, W_STATUS, W_QTY, W_ACTION = 170, 70, 130, 116, 70
local MAX_FILLS = 50 -- Fill buttons made: more rows than a window as tall as the screen shows
local GRAY, WHITE, GREEN, GOLD, BLUE = { 0.6, 0.6, 0.6 }, { 0.92, 0.92, 0.92 }, { 0.2, 0.9, 0.2 }, { 1, 0.82, 0 }, UI.HINT_COLOR
local RED = { 0.9, 0.2, 0.2 }
local GROUP_NAMES = { handin = "Ready to Hand In", crates = "Crates", writs = "Writs", unopened = "Not Opened Yet",
    alts = "On Other Characters", market = "Crates to Buy and Fill", sealedwrits = "Sealed Writs (Average)",
    writmarket = "Writs to Buy and Deliver", receipt = "Reputation From a Crate" }
-- The groups of each view (db.orderTab: "held", "crates" or "writs") in list order.
local GROUPS = {
    held = { "handin", "crates", "writs", "unopened", "alts" },
    crates = { "market" },
    writs = { "receipt", "sealedwrits", "writmarket" },
}
-- The groups whose writs are listed under a header per delivery zone, and the orders the zones can be in
-- (db.orderZoneSort); "none" lists the writs without zones, cheapest first.
local ZONED = { writs = true, writmarket = true }
local ZONE_SORTS = { "count", "cost", "rep", "name", "none" }
local ZONE_SORT_NAMES = { count = "Most Writs First", cost = "Cheapest Writ First", rep = "Most Reputation First", name = "Alphabetical",
    none = "Don't Group" }
local BUTTONS = { queue = "Queue", shop = "Shop", queued = "Queued", listed = "On List", go = "Waypoint", buy = "Shop", fill = "Fill" }

-- The bag slot of the smallest stack of the item that holds `need` of it: a crate takes its fill from one stack, and
-- by name the game picks the first stack, which may be too small. Nil when no single stack holds enough.
local function FillStack(itemID, need)
    local bag, slot, least
    for _, b in ipairs(FP.Inv:CarriedBags()) do
        for s = 1, C_Container.GetContainerNumSlots(b) do
            local info = C_Container.GetContainerItemInfo(b, s)
            if info and info.itemID == itemID and info.stackCount >= need and (not least or info.stackCount < least) then
                bag, slot, least = b, s, info.stackCount
            end
        end
    end
    return bag, slot
end

-- Puts the item's second largest stack onto its largest: a step toward one stack that fills a crate, when the bags
-- hold enough only between several stacks. The bags change and the row is drawn again, as Fill once a stack holds enough.
local function MergeStacks(itemID)
    local stacks = {}
    for _, b in ipairs(FP.Inv:CarriedBags()) do
        for s = 1, C_Container.GetContainerNumSlots(b) do
            local info = C_Container.GetContainerItemInfo(b, s)
            if info and info.itemID == itemID and not info.isLocked then stacks[#stacks + 1] = { bag = b, slot = s, count = info.stackCount } end
        end
    end
    if #stacks < 2 then return end -- still moving from the click before
    table.sort(stacks, function(a, b) return a.count > b.count end)
    ClearCursor()
    C_Container.PickupContainerItem(stacks[2].bag, stacks[2].slot)
    C_Container.PickupContainerItem(stacks[1].bag, stacks[1].slot)
end

local BOUGHT = { crate = true, writ = true, sealedWrit = true } -- the rows of the Buy views bought at the auction house

-- How many of a crate held several times over the row fills: [crate item ID] = number, all of them until picked.
-- Kept while the game runs.
local picked = {}

-- What the player chose to fill a crate with instead of its cheapest fill: [crate item ID] = item ID. For one fill:
-- the Fill button takes it back.
local fills = {}

function Panel:Open() UI:ShowSidePanel(self) end
Panel.Toggle = UI.ToggleSidePanel

---------------------------------------------------------------------------
-- The list
---------------------------------------------------------------------------
-- What each group holds, by group key, and how many writs were left out: those this character has delivered, unless
-- Show Delivered Writs is ticked.
local function HeldGroups()
    local held = FP.Orders:Held(picked, fills)
    local hidden = 0
    local g = { handin = {}, crates = {}, writs = {}, unopened = {}, alts = {} }
    for _, s in ipairs(held.sealed) do g.handin[#g.handin + 1] = { kind = "sealed", id = s.id, s = s } end
    if held.containers > 0 then
        g.handin[#g.handin + 1] = { kind = "container", id = FP.OrderItems.container, count = held.containers }
    end
    for _, e in ipairs(held.crates) do
        local list = e.count > 0 and g.crates or g.alts
        list[#list + 1] = e
    end
    for _, e in ipairs(held.writs) do
        if e.done and not FP.db.orderShowDelivered then
            hidden = hidden + 1
        else
            local list = e.count > 0 and g.writs or g.alts
            list[#list + 1] = e
        end
    end
    for _, u in ipairs(held.unopened) do g.unopened[#g.unopened + 1] = { kind = "unopened", id = u.id, count = u.count } end
    return g, held.standing, held.repHeld, hidden
end

local function BuyGroups(tab)
    local Orders = FP.Orders
    local standing = Orders:Standing()
    if tab == "crates" then return { market = Orders:CrateMarket() }, standing end
    local writs = Orders:WritMarket()
    local receipt = Orders:ReceiptMarket(Orders:CrateMarket(), writs, standing)
    return { receipt = { receipt }, sealedwrits = writs.sealed, writmarket = writs.writs }, standing
end

-- A group's writs by the zone they are delivered in: { { key (for orderCollapsed), name, list, rep }, ... } in the
-- order picked (db.orderZoneSort). A zone's writs stay as the group had them, cheapest first. The writs whose
-- customer isn't known come last, with no name.
local function Zones(group, list)
    local zones, byName = {}, {}
    for _, e in ipairs(list) do
        local map = e.customer and C_Map.GetMapInfo(e.customer.uiMap)
        local name = map and map.name
        local z = byName[name or ""]
        if not z then
            z = { key = group .. ":" .. (name and e.customer.uiMap or 0), name = name, list = {}, rep = 0, first = #zones + 1 }
            byName[name or ""] = z
            zones[#zones + 1] = z
        end
        z.list[#z.list + 1] = e
        z.rep = z.rep + e.rep
        e.zoned = true
    end
    local by = FP.db.orderZoneSort
    table.sort(zones, function(a, b)
        if (a.name == nil) ~= (b.name == nil) then return a.name ~= nil end
        if by == "count" and #a.list ~= #b.list then return #a.list > #b.list end
        if by == "rep" and a.rep ~= b.rep then return a.rep > b.rep end
        if by == "name" and a.name ~= b.name then return a.name < b.name end
        return a.first < b.first -- the zone with the cheaper writ: the list is cheapest first
    end)
    return zones
end

-- The list's rows (UI:List): a heading per group with entries, then its entries. A group of writs (ZONED) has a
-- smaller heading per delivery zone under its own, and its own heading the Collapse All button for them, unless the
-- zones are off. The list hides what is under a collapsed heading and counts each heading's rows.
local function BuildRows(groups, order)
    local rows = {}
    for _, key in ipairs(order) do
        local list = groups[key]
        if list and #list > 0 then
            local zoned = ZONED[key] and FP.db.orderZoneSort ~= "none"
            rows[#rows + 1] = { libHeader = L[GROUP_NAMES[key]], libKey = key, libCollapseAll = zoned or nil }
            if zoned then
                for _, z in ipairs(Zones(key, list)) do
                    rows[#rows + 1] = { libHeader = z.name or L["Customer Not Known Yet"], libKey = z.key, libLevel = 2 }
                    for _, e in ipairs(z.list) do rows[#rows + 1] = e end
                end
            else
                for _, e in ipairs(list) do rows[#rows + 1] = e end
            end
        end
    end
    return rows
end

---------------------------------------------------------------------------
-- Waypoints
---------------------------------------------------------------------------
local function Go(name, uiMap, x, y)
    local W = FP.Waypoint
    if not W:CheckNav() then return end
    local map = C_Map.GetMapInfo(uiMap)
    local where = W.Where(name, map and map.name)
    if not W.Place(uiMap, x, y, where) then return end
    FP:Print(L["Waypoint set: %s"]:format(where))
end

-- Where an entry is handed in: a writ's customer, else the camp. False when a writ's customer isn't known.
local function Waypoint(e)
    if e.kind == "writ" then
        local c = e.customer
        if not c then FP:Print(L["This writ's customer isn't known yet. Accept the writ and the game marks them on your map."]) return end
        return Go(c.name or L["Customer"], c.uiMap, c.x, c.y)
    end
    local camp = FP.Orders:Camp()[e.kind == "receipt" and "scribe" or "intake"]
    Go(camp[2], camp[3], camp[4], camp[5])
end

---------------------------------------------------------------------------
-- Rows
---------------------------------------------------------------------------
local function Money(copper) return FP.Prices:Format(copper) end

-- A cost per Favor or per reputation as the status column shows it; g: the Orders:Get result behind it, green when
-- all of it is in hand.
local function Rate(per, g, format)
    if not per then return L["No Price"], GRAY end
    return L[format]:format(Money(per)), g and g.missing == 0 and g.alts == 0 and GREEN or WHITE
end

-- The other characters holding it: "Incinderella Pureflame Has 2". A writ its holder has delivered, and so can't
-- use, gets a green check mark after it: the one to have sent over.
local DONE_MARK = " |TInterface\\RaidFrame\\ReadyCheck-Ready:14:14|t"
local function HolderText(e)
    local h = e.holders[1]
    local text = L["%s Has %d"]:format(FP.Alts:Label(h), h.count)
    if e.kind == "writ" and FP.Orders:DeliveredBy(h.key, e.quest) then text = text .. DONE_MARK end
    return text
end

-- What a row shows: detail (the middle column), status and its color (the right one), action (a key of BUTTONS, or
-- nil for no button). buy: in a Buy view, where the cost counts the auction price too.
local function Describe(e, buy)
    local Orders, OT = FP.Orders, FP.OrderTips
    if e.kind == "crate" then
        local detail = OT.Amount(e.best)
        if buy then
            if not e.price then return detail, L["No Auction Price"], GRAY end
            if not e.expected then return detail, Money(e.total or e.price), WHITE end
            return detail, Rate(e.perFavor, nil, "%s per Favor")
        end
        local action = Orders:FetchState(e.best)
        -- Nothing left to fetch and one crate's worth is in the bags: the button fills it.
        if not action and e.count > 0 and C_Item.GetItemCount(e.best.itemID) >= e.best.need / e.copies then action = "fill" end
        if e.count == 0 then return detail, HolderText(e), UI.ALT_COLOR, action end
        local inHand = e.best.missing == 0 and e.best.alts == 0
        if not e.expected and e.cost then return detail, Money(e.cost), inHand and GREEN or WHITE, action end
        local text, c = Rate(e.perFavor, e.best, "%s per Favor")
        return detail, text, c, action
    elseif e.kind == "writ" then
        -- Under its zone's header the customer's name is enough.
        local detail = e.customer and (e.zoned and e.customer.name or OT.CustomerText(e.customer)) or L[Orders.TIERS[e.tier]]
        -- Delivered by this character, so it can't be again; or this character's level is too low for its tier.
        local delivered = L["Delivered"]
        local tooLow = e.tooLow and L["Requires Level %d"]:format(e.level)
        if buy and tooLow then return detail, tooLow, RED end
        if buy and not e.qtyKnown then return detail, L["Checking Quantity"], GRAY end
        if buy then return detail, Rate(e.perRep, nil, "%s per Rep") end
        if e.count == 0 then return detail, HolderText(e), UI.ALT_COLOR end
        if e.done then return detail, delivered, GRAY end
        if tooLow then return detail, tooLow, RED end
        if not e.qtyKnown then return detail, L["Checking Quantity"], GRAY end -- the game answers within a moment
        local action = Orders:FetchState(e.get) or (e.customer and "go")
        local text, c = Rate(e.perRep, e.get, "%s per Rep")
        return detail, text, c, action
    elseif e.kind == "sealed" then
        local s = e.s
        local pay = s.expected and L["%s Favor"]:format(OT.Num(s.expected * s.count)) or L["Favor Not Known Yet"]
        return L["Hand In at the Camp"], pay, s.expected and GREEN or GRAY, "go"
    elseif e.kind == "container" then
        return L["Hand In at the Camp"], L["%d Reputation"]:format(Orders.RECEIPT_REP * e.count), GREEN, "go"
    elseif e.kind == "unopened" then
        return L["Open It to See What It Asks For"], "", GRAY
    elseif e.kind == "sealedWrit" then
        local detail = e.open < e.orders and L["%d of %d Orders Delivered"]:format(e.orders - e.open, e.orders)
            or L["%d of %d Orders Priced"]:format(e.priced, e.orders)
        if e.open == 0 then return detail, L["Delivered"], GRAY end
        if e.tooLow then return detail, L["Requires Level %d"]:format(e.level), RED end
        if not e.price then return detail, L["No Auction Price"], GRAY end
        return detail, Rate(e.perRep, nil, "%s per Rep")
    end
    -- The cheapest crate at auction, for a Forged Delivery Receipt.
    return L["With a Forged Delivery Receipt"], L["%s per Rep"]:format(Money(e.perRep)), WHITE, "go"
end

-- "5x " before the name when holding several: a long name is cut short at its end, so the count leads. A crate's
-- row has the number box and "of 5" for it instead.
local function Count(e)
    local n = e.kind ~= "crate" and (e.count or (e.s and e.s.count)) or 0
    return n > 1 and ("|cffffffff%dx|r "):format(n) or ""
end

-- The name as a row shows it: without what comes before the colon ("Waylaid Crate: ", "Craftsman's Writ: "), which
-- the group's heading and the icon already say. A name with no colon, in any language, is shown whole.
local function ShortName(itemID)
    local name = FP.ItemName(itemID)
    return name:match("^.-:%s*(.+)$") or name:match("^.-：%s*(.+)$") or name
end

-- What it pays, for the column before the cost: a crate's Favor for the copies being filled ("?" while not known),
-- a writ's reputation.
local function Pays(e)
    local Orders, OT = FP.Orders, FP.OrderTips
    if e.kind == "crate" then
        if not e.pay then return "?", GRAY end
        return L["%s Favor"]:format(OT.Num(e.pay * e.copies)), WHITE
    elseif e.kind == "writ" or e.kind == "sealedWrit" then
        return L["%d Rep"]:format(e.rep), WHITE
    elseif e.kind == "receipt" then
        return L["%d Rep"]:format(Orders.RECEIPT_REP), WHITE
    end
    return "", WHITE
end

local HINT_LINK = { "Shift-click: Link", "Shift-click: link it in chat" }
local HINT_AH = { "Click: Auction House", "Click: search the auction house" }
local HINT_WAY = { "Right-click: Waypoint", "Right-click: set a waypoint to where it is handed in" }

-- On a held crate or writ: the sale it gives up, which its cost counts, and the cost with it.
local function AddSale(tip, e, per, format, missing)
    if e.sale then
        tip:AddDoubleLine(L["Sold Instead, After the Cut"], Money(e.sale), GOLD[1], GOLD[2], GOLD[3], 1, 1, 1)
        if per then tip:AddDoubleLine(L["Kept and Handed In"], L[format]:format(Money(per)), GOLD[1], GOLD[2], GOLD[3], 1, 1, 1) end
    elseif FP.Prices:Available() then
        tip:AddLine(L[missing], GRAY[1], GRAY[2], GRAY[3], true)
    end
end

-- Why a marked crate is better handed in with a Forged Delivery Receipt, with the numbers behind it.
local function AddReceipt(tip, r)
    local Orders = FP.Orders
    local function Line(label, value) tip:AddDoubleLine(FP.Tooltips:Indent(1) .. label, value, 1, 1, 1, 1, 1, 1) end
    tip:AddLine(" ")
    tip:AddLine(("|T%s:0|t %s"):format(C_Item.GetItemIconByID(FP.OrderItems.receipt), FP.ItemName(FP.OrderItems.receipt)), BLUE[1], BLUE[2], BLUE[3])
    tip:AddLine(L["Reputation is cheaper from this crate with a receipt than from filling it. The crate is handed in empty."], 1, 1, 1, true)
    Line(L["Receipt Costs"], r.owned > 0 and L["%d in Your Bags"]:format(r.owned)
        or L["%d Favor (You Have %d)"]:format(Orders.RECEIPT_FAVOR, r.favor))
    Line(L["Pays"], L["%d Reputation"]:format(Orders.RECEIPT_REP))
    Line(L["A Favor Is Worth"], Money(r.perFavor))
    if r.sale then Line(L["Sold Instead, After the Cut"], Money(r.sale)) end
    Line(L["This Way"], L["%s per Reputation"]:format(Money(r.perRep)))
    Line(L["Your Cheapest Writ"], r.writ and L["%s per Reputation"]:format(Money(r.writ)) or L["None to Deliver"])
    tip:AddLine(L["A Favor is valued at what your cheapest crate costs to fill. %s at the camp sells the receipt."]
        :format(Orders:Camp().scribe[2]), GRAY[1], GRAY[2], GRAY[3], true)
end

local function RowTooltip(tip, e)
    local OT, Orders = FP.OrderTips, FP.Orders
    tip:SetItemByID(e.id)
    tip:AddLine(" ")
    local hints = { HINT_AH, HINT_LINK }
    if e.kind == "crate" then
        OT.AddCrate(tip, e)
        if e.price then
            tip:AddDoubleLine(L["Crate at Auction"], Money(e.price), GOLD[1], GOLD[2], GOLD[3], 1, 1, 1)
            if e.perFavor then
                tip:AddDoubleLine(L["Bought and Filled"], L["%s per Favor"]:format(Money(e.perFavor)), GOLD[1], GOLD[2], GOLD[3], 1, 1, 1)
            end
        end
        if e.count then AddSale(tip, e, e.perFavor, "%s per Favor", "This crate has no auction price: only its fill is counted.") end
        if e.receipt then AddReceipt(tip, e.receipt) end
        hints[#hints + 1] = HINT_WAY
    elseif e.kind == "writ" then
        OT.AddWrit(tip, e)
        if e.price then tip:AddDoubleLine(L["Writ at Auction"], Money(e.price), GOLD[1], GOLD[2], GOLD[3], 1, 1, 1) end
        if e.count then AddSale(tip, e, nil, nil, "This writ has no auction price: only its item is counted.") end
        for _, h in ipairs(e.holders or {}) do
            if Orders:DeliveredBy(h.key, e.quest) then
                tip:AddLine(L["%s has delivered this."]:format(FP.Alts:Label(h)), GREEN[1], GREEN[2], GREEN[3], true)
            end
        end
        if e.customer then hints[#hints + 1] = HINT_WAY end
    elseif e.kind == "sealed" then
        local s = e.s
        if s.pay then
            tip:AddDoubleLine(L["Hand-In Pays"], L["%s Favor"]:format(OT.Num(s.pay)) .. " " .. L["Each"], GOLD[1], GOLD[2], GOLD[3], 1, 1, 1)
        else
            tip:AddLine(L["Hand one in and ProfessionsForever will remember what it pays."], GRAY[1], GRAY[2], GRAY[3], true)
        end
        hints[#hints + 1] = HINT_WAY
    elseif e.kind == "container" then
        hints[#hints + 1] = HINT_WAY
    elseif e.kind == "sealedWrit" then
        tip:AddLine(L["Opens into a random %s writ: %d reputation."]:format(L[Orders.TIERS[e.tier]], e.rep), 1, 1, 1, true)
        if e.average then
            tip:AddDoubleLine(L["Average Cost of Its Item"], Money(e.average), GOLD[1], GOLD[2], GOLD[3], 1, 1, 1)
        end
        if e.price then tip:AddDoubleLine(L["Sealed Writ at Auction"], Money(e.price), GOLD[1], GOLD[2], GOLD[3], 1, 1, 1) end
        OT.AddWritTier(tip, e)
        if e.open < e.orders then
            tip:AddLine(L["You have delivered %d of its %d orders. A writ can be delivered once, so its cost counts the chance of opening one of those."]:format(e.orders - e.open, e.orders),
                1, 1, 1, true)
        end
        tip:AddLine(L["An average over the %d of its %d orders left whose item has a price. What you get is luck."]:format(e.priced, e.open),
            GRAY[1], GRAY[2], GRAY[3], true)
    elseif e.kind == "receipt" then
        tip:AddDoubleLine(L["Crate at Auction"], Money(e.crate.price), GOLD[1], GOLD[2], GOLD[3], 1, 1, 1)
        tip:AddLine(L["The cheapest crate at auction, with a Forged Delivery Receipt (%d Favor from the Uncertified Scribe), is handed in empty for %d reputation: less per reputation than any writ with a price."]
            :format(Orders.RECEIPT_FAVOR, Orders.RECEIPT_REP), 1, 1, 1, true)
        hints[#hints + 1] = HINT_WAY
    end
    for _, h in ipairs(e.holders or {}) do
        tip:AddLine(L["%s has %d"]:format(FP.Alts:Label(h), h.count), UI.ALT_COLOR[1], UI.ALT_COLOR[2], UI.ALT_COLOR[3])
    end
    for i, h in ipairs(hints) do hints[i] = { L[h[1]], L[h[2]] } end
    UI:AddHints(tip, hints, false, BLUE)
end

local function RowClick(e, button)
    if button == "RightButton" then
        if e.kind ~= "unopened" and e.kind ~= "sealedWrit" then Waypoint(e) end
    elseif not UI.LinkItemToChat(e.id) then
        FP.Shop:SearchAuctionHouse(e.id)
    end
end

local ACTION_TIPS = {
    queue = "Queues the crafts that make what is missing, the crafts of their own reagents first.",
    shop = "Puts what you don't have in hand on the shopping list. What your other characters hold is asked for in the Transfer Planner.",
    queued = "The crafts that make it are in the crafting queue.",
    listed = "It is on the shopping list.",
    go = "Sets a waypoint to where it is handed in.",
    buy = "Puts one on the shopping list, to buy at the auction house.",
    stack = "Your bags hold enough for this crate, but not in one stack, and a crate is filled from one stack. Puts two stacks together; the button reads Fill once a stack holds enough.",
    fill = "Fills one crate with what the row names, from your bags. If the game still asks which item to use, your bags open: click it there.",
}

---------------------------------------------------------------------------
-- The list's columns
---------------------------------------------------------------------------
-- What an entry's row shows, worked out once per redraw (entries are made anew each time): { detail, status, color,
-- action } as Describe gives them. In the Buy views the action puts the crate or writ itself on the shopping list.
local function Shown(e)
    if not e.shown then
        local buy = FP.db.orderTab ~= "held"
        local detail, status, color, action = Describe(e, buy)
        if buy and BOUGHT[e.kind] then action = FP.Shop:Quantity(e.id) > 0 and "listed" or "buy" end
        e.shown = { detail, status, color, action }
    end
    return e.shown
end

local function Icon(itemID) return ("|T%s:0|t "):format(C_Item.GetItemIconByID(itemID)) end

-- The name: the item's icon, a Forged Delivery Receipt's when this crate is better used with one, then the name in
-- the item's own quality color (a green crate pays double), grayed once a writ is delivered. A writ under its zone's
-- heading is set in with it.
local function NameCell(e)
    local text = (e.zoned and "      " or "") .. Icon(e.id) .. (e.receipt and Icon(FP.OrderItems.receipt) or "") .. Count(e) .. ShortName(e.id)
    if e.kind == "writ" and e.done then return text, 0.55, 0.55, 0.55 end
    local q = ITEM_QUALITY_COLORS[C_Item.GetItemQualityByID(e.id) or 1]
    return text, q.r, q.g, q.b
end

-- What fills it, or who takes it. A fill the player chose over the cheapest one is gold.
local function DetailCell(e)
    local c = e.kind == "crate" and e.best ~= e.bundles[1] and GOLD or GRAY
    return Shown(e)[1], c[1], c[2], c[3]
end

local function PayCell(e)
    local text, c = Pays(e)
    return text, c[1], c[2], c[3]
end

local function StatusCell(e)
    local shown = Shown(e)
    return shown[2], shown[3][1], shown[3][2], shown[3][3]
end

-- The row's button: queue or shop for what is missing, or a waypoint to where it is handed in. Fill is the row's
-- secure button (RowFill), which stands over this one; in combat that one can't be shown, so this one says Fill, off.
local function ActionCell(e)
    local action = Shown(e)[4]
    if not action or action == "fill" and not InCombatLockdown() then return nil end
    return L[BUTTONS[action]], action ~= "queued" and action ~= "listed" and action ~= "fill"
end

local function ActionClick(e)
    local action = Shown(e)[4]
    if action == "go" then return Waypoint(e) end
    if action == "buy" then return FP.Shop:Add(e.id, 1) end
    FP.Orders:Fetch(e.kind == "writ" and e.get or e.best)
end

---------------------------------------------------------------------------
-- The window
---------------------------------------------------------------------------
local function SummaryText(standing, repHeld)
    local Orders, parts = FP.Orders, {}
    local name = _G["FACTION_STANDING_LABEL" .. standing.reaction]
    parts[#parts + 1] = standing.need > 0 and ("%s %d / %d"):format(name, standing.have, standing.need) or name
    parts[#parts + 1] = L["Favor: %d"]:format(standing.favor)
    local bonus = Orders:BonusChance()
    if bonus > 0 then parts[#parts + 1] = L["Performance Bonus: %d%%"]:format(math.floor(bonus * 100 + 0.5)) end
    if repHeld and repHeld > 0 then parts[#parts + 1] = L["Writs Held: +%d Reputation"]:format(repHeld) end
    parts[#parts + 1] = FP.Prices:ScanText()
    return table.concat(parts, "    ")
end

-- A row's own widgets, over the list's columns: the fill picker over a crate's fill, and the number box for a crate
-- held several times over.
local function RowBuild(row)
    row.orderRow, row.ownHints = true, true -- Tooltips/Orders.lua leaves its lines to RowTooltip
    UI:Tooltip(row.buttons[COL_ACTION], function(tip) tip:AddLine(L[ACTION_TIPS[Shown(row.item)[4]]], 1, 1, 1, true) end)
    -- Over a crate's fill: a click lists the crate's fills to choose from, cheapest first.
    -- A box around it shows it opens a list; brighter under the mouse.
    local detail = row.cells[COL_DETAIL]
    row.pick = CreateFrame("Button", nil, row, "BackdropTemplate")
    row.pick:SetPoint("TOPLEFT", detail, "TOPLEFT", -4, 3)
    row.pick:SetPoint("BOTTOMRIGHT", detail, "BOTTOMRIGHT", 3, -3)
    row.pick:SetBackdrop({ edgeFile = UI.WHITE, edgeSize = 1 })
    row.pick:SetBackdropBorderColor(0.4, 0.4, 0.4, 1)
    row.pick:SetScript("OnEnter", function(s) s:SetBackdropBorderColor(0.8, 0.8, 0.8, 1) end)
    row.pick:SetScript("OnLeave", function(s) s:SetBackdropBorderColor(0.4, 0.4, 0.4, 1) end)
    row.pick:SetScript("OnClick", function(s)
        local e, OT, items = row.item, FP.OrderTips, {}
        for i, g in ipairs(e.bundles) do
            items[i] = { text = ("%s: %s"):format(OT.Amount(g), (OT.Describe(g))), checked = g == e.best, onSelect = function()
                fills[e.id] = i > 1 and g.itemID or nil
                Panel:Update()
            end }
        end
        UI:OpenMenu(s, items, 340)
    end)
    UI:Tooltip(row.pick, L["Click to choose what to fill this crate with, for one fill. The cheapest is first."])
    -- How many of a crate held several times over to fill, in the column before the button: "- [3] + of 5".
    row.of = UI:Text(row, -1)
    row.of:SetPoint("RIGHT", row.cells[COL_QTY], "RIGHT", 0, 0)
    row.of:SetWidth(30)
    row.of:SetTextColor(GRAY[1], GRAY[2], GRAY[3])
    local function Pick(v)
        local e = row.item
        picked[e.id] = math.max(1, math.min(e.count, v))
        Panel:Update()
    end
    row.qty = CreateFrame("EditBox", nil, row, "InputBoxTemplate")
    row.qty:SetSize(30, 20)
    row.qty:SetPoint("RIGHT", row.of, "LEFT", -25, 0)
    UI:SkinInput(row.qty, "numbox")
    row.qty:SetAutoFocus(false)
    row.qty:SetNumeric(true)
    row.qty:SetMaxLetters(3)
    row.qty:SetScript("OnTextChanged", function(s, user) if user then Pick(tonumber(s:GetText()) or 1) end end)
    row.qty:SetScript("OnEscapePressed", function(s) s:ClearFocus() end)
    row.qty:SetScript("OnEnterPressed", function(s) s:ClearFocus() end)
    row.qty:SetScript("OnEditFocusLost", function() Panel:Update() end)
    UI:Stepper(row.qty, 1, 999, Pick)
end

-- Sets a row's own widgets up for its entry (nil, or a heading, shows none), and the secure Fill button that stands
-- over row i's button: it uses the crate, then hands the game's item picker the fill.
local function RowFill(row, e, i)
    local held = e and FP.db.orderTab == "held"
    local crate = held and e.kind == "crate"
    -- The number box, on a crate this character holds several of.
    local several = crate and e.count > 1
    row.qty:SetShown(several)
    row.qty.minus:SetShown(several)
    row.qty.plus:SetShown(several)
    row.of:SetShown(several)
    if several then
        if not row.qty:HasFocus() then row.qty:SetText(e.copies) end
        row.of:SetText(L["of %d"]:format(e.count))
    end
    row.pick:SetShown(crate and #e.bundles > 1)
    if InCombatLockdown() then return end -- a secure button: it can't be touched in combat
    local fill = Panel.frame.fills[i]
    fill:Hide()
    if crate and Shown(e)[4] == "fill" then
        local bag, slot = FillStack(e.best.itemID, e.best.need / e.copies)
        -- Enough only between several stacks: the button puts them together instead, and uses nothing.
        fill.crate = e.id
        fill.merge = not slot and e.best.itemID or nil
        fill.text:SetText(L[slot and "Fill" or "Stack"])
        fill:SetAttribute("item", slot and "item:" .. e.id or nil)
        fill:SetAttribute("target-bag", bag)
        fill:SetAttribute("target-slot", slot)
        fill:Show()
    end
end

function Panel:Update()
    local f = self.frame
    if not f or not f:IsShown() then return end
    local db = FP.db
    local view = db.orderTab
    f.tabs:Select(view)

    local groups, standing, repHeld, hidden
    if view == "held" then groups, standing, repHeld, hidden = HeldGroups() else groups, standing = BuyGroups(view) end
    f.showDelivered:SetShown(view == "held")
    f.showDelivered:SetChecked(db.orderShowDelivered)
    -- The zone order, in the views that list writs: left of Show Delivered Writs, or in its place.
    f.zoneSort:SetShown(view ~= "crates")
    f.zoneSort:ClearAllPoints()
    if view == "held" then
        f.zoneSort:SetPoint("RIGHT", f.showDelivered, "LEFT", -12, 0)
    else
        f.zoneSort:SetPoint("RIGHT", f, "TOPRIGHT", -14, -45)
    end
    f.zoneSort:Refresh()
    f.summary:SetText(SummaryText(standing, repHeld))
    f.list.empty:SetText(view == "held" and hidden > 0 and L["Only writs you have already delivered are held. Tick Show Delivered Writs to list them."]
        or view == "held" and L["None of your characters holds a Waylaid Crate or a Craftsman's Writ."]
        or not FP.Prices:Available() and L["Auction prices need Auctionator or Advanced Market Tool (Options, Integrations)."]
        or L["Nothing here has an auction price yet. Scan the auction house."])
    -- The Buy views have no number box, and their middle column holds one kind of thing.
    f.list.columns[COL_QTY].hidden = view ~= "held"
    f.list:SetTitle(COL_DETAIL, L[view == "held" and "Fill or Customer" or view == "crates" and "Filled With" or "Customer"])
    f.list.collapsed = db.orderCollapsed
    f.list:SetRows(BuildRows(groups, GROUPS[view]))
end

-- Where row i's Fill button stands: over the list's last column, whose button is 10 in from the row's right end.
local function PlaceFill(f, b, i)
    b:SetPoint("RIGHT", f, "TOPRIGHT", -LIST_RIGHT - UI:BarGutter() - 10, -LIST_TOP - TITLES_H - (i - 1) * ROW_H - ROW_H / 2)
end

function Panel:Create()
    local db = FP.db
    local f = UI:CreateSidePanel({ name = "ProfessionsForeverOrdersFrame", key = "orders", title = L["Crates and Writs"],
        width = 790, height = 480, onShow = function() Panel:Update() end })
    self.frame = f

    -- The tabs switch what the window lists.
    f.tabs = UI:Tabs(f, {
        { "held", L["Held"], L["The crates and writs your characters hold, with the cheapest way to fill each."] },
        { "crates", L["Buy Crates"], L["What buying a crate at the auction house and filling it would cost you per Merchant's Favor. Needs Auctionator's prices."] },
        { "writs", L["Buy Writs"], L["What buying a writ at the auction house and getting its item would cost you per reputation. Needs Auctionator's prices."] },
    }, 110, 22, 6, function(key)
        db.orderTab = key
        f.list.offset = 0
        Panel:Update()
    end)
    f.tabs.first:SetPoint("TOPLEFT", 12, -34)
    -- Held leaves out the writs this character has delivered, which can't be delivered again, unless this is ticked.
    f.showDelivered = UI:CheckBox(f)
    f.showDelivered:SetScript("OnClick", function(s)
        db.orderShowDelivered = s:GetChecked() and true or false
        Panel:Update()
    end)
    f.showDelivered.label = UI:Text(f.showDelivered, 0)
    f.showDelivered.label:SetPoint("RIGHT", f, "TOPRIGHT", -16, -45)
    f.showDelivered.label:SetText(L["Show Delivered Writs"])
    f.showDelivered:SetPoint("RIGHT", f.showDelivered.label, "LEFT", -2, 0)
    UI:Tooltip(f.showDelivered, L["A writ can be delivered only once, so the writs this character has delivered are left out of the list. Tick this to list them, grayed, so you can find the ones to sell or pass on."], "ANCHOR_TOP")
    -- The order of the delivery zones the writs are listed under.
    f.zoneSort = UI:Dropdown(f, 200, 22, function() return L["Zones: %s"]:format(L[ZONE_SORT_NAMES[db.orderZoneSort]]) end, function()
        local items = {}
        for i, key in ipairs(ZONE_SORTS) do
            items[i] = { text = L[ZONE_SORT_NAMES[key]], checked = db.orderZoneSort == key, onSelect = function()
                db.orderZoneSort = key
                Panel:Update()
            end }
        end
        return items
    end)
    UI:Tooltip(f.zoneSort, L["Writs are listed under the zone they are delivered in. This sets the order of the zones; a zone's writs stay cheapest first. Don't Group lists them without zones, cheapest first."], "ANCHOR_TOP")
    -- The box the tabs stand on under the game's art: from their bottoms, 56 below the window's top, to its foot.
    local box = UI:TabBox(f)
    box:SetPoint("TOPLEFT", 9, -56) -- clear of the window frame's own border on every side
    box:SetPoint("BOTTOMRIGHT", -7, 9)

    f.summary = UI:Text(f, 0)
    f.summary:SetPoint("TOPLEFT", 14, -64)
    f.summary:SetPoint("RIGHT", -14, 0)
    f.summary:SetWordWrap(false)
    f.summary:SetTextColor(0.8, 0.8, 0.8)

    -- The Fill buttons, one over each row's button, made before the list, which sets them as it draws. They use an
    -- item, so they are secure buttons; as children of the window and anchored to it, not to the rows, they leave the
    -- rows free to change in combat.
    f.fills = {}
    for i = 1, MAX_FILLS do
        local b
        b = UI:Button(f, L["Fill"], W_ACTION - 6, ROW_H - 4, function()
            if b.merge then return MergeStacks(b.merge) end
            fills[b.crate] = nil -- a chosen fill is for this one fill
            -- One crate filled: the number box counts down, so the next click fills the rest.
            if picked[b.crate] then picked[b.crate] = math.max(1, picked[b.crate] - 1) end
            if SpellIsTargeting() then OpenAllBags() end -- the game still asks which item: it is picked in the bags
        end, true)
        b:SetAttribute("type", "item")
        PlaceFill(f, b, i)
        b:SetFrameLevel(f:GetFrameLevel() + 6) -- over the list's rows and their buttons
        UI:Tooltip(b, function(tip) tip:AddLine(L[ACTION_TIPS[b.merge and "stack" or "fill"]], 1, 1, 1, true) end)
        b:Hide()
        f.fills[i] = b
    end
    -- They follow the list's gutter, which the skin sets; a skin picked in combat reaches them at the next change.
    UI:OnSkinChanged(function()
        if InCombatLockdown() then return end
        for i, b in ipairs(f.fills) do PlaceFill(f, b, i) end
    end)
    -- The list: the library's, with its group headings, their collapsed state kept in db.orderCollapsed.
    f.list = UI:List(f, {
        rowHeight = ROW_H, collapsed = db.orderCollapsed, tooltip = RowTooltip, onClick = RowClick,
        rowBuild = RowBuild, rowFill = RowFill,
        columns = {
            { title = L["Name"], width = 0, get = NameCell },
            { title = L["Fill or Customer"], width = W_DETAIL, get = DetailCell, align = "RIGHT" },
            { title = L["Pays"], width = W_PAY, get = PayCell, align = "RIGHT" },
            { title = L["Cost"], width = W_STATUS, get = StatusCell, align = "RIGHT" },
            { title = L["Quantity"], width = W_QTY, get = function() return "" end, align = "CENTER" },
            { title = L["Action"], width = W_ACTION, button = ActionCell, onClick = ActionClick, align = "CENTER" },
        },
    })
    UI:SetLook(f.list, "bare") -- under the game's art the tabs' box is its edge
    f.list:SetPoint("TOPLEFT", LIST_LEFT, -LIST_TOP)
    f.list:SetPoint("BOTTOMRIGHT", -LIST_RIGHT, LIST_BOTTOM)

    FP:RegisterEvent("PLAYER_REGEN_DISABLED", function()
        for _, b in ipairs(f.fills) do b:Hide() end
        Panel:Update()
    end)
    FP:RegisterEvent("PLAYER_REGEN_ENABLED", function() Panel:Update() end)
end
