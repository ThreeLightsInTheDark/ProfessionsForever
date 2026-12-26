local _, FP = ...
local L = FP.L
local Tips = FP.Tooltips

-- On a Waylaid Crate's item tooltip: what handing it in pays, and each bundle that fills it with what it would cost
-- you, the cheapest first. On a Craftsman's Writ's: its reputation, what getting its item costs you, and the customer.
-- The Crates and Writs window's rows show the same lines (Panels/Orders.lua), whatever the option says.
local OT = {}
FP.OrderTips = OT

local COLOR = Tips.COLOR
local GREEN, WHITE, GRAY, RED = COLOR.good, COLOR.value, COLOR.detail, COLOR.bad

-- A crate's or a writ's label and value: the label gold, as in the Crates and Writs window's own lines.
local function Field(tip, label, value, color) Tips:Field(tip, label, value, color, COLOR.header) end
OT.Field = Field

-- A number without a trailing ".0": 11.5 Favor, 10 Favor.
local function Num(n) return (("%.1f"):format(n):gsub("%.0$", "")) end
OT.Num = Num

-- What an Orders:Get result is worth and how it is come by, and its color: "3s 20c (In Hand)", or
-- "3s 20c (Alts Send 12, Buy 8)". The price is for the whole amount, in hand or not.
function OT.Describe(g)
    local parts, color = {}, WHITE
    if g.missing == 0 and g.alts == 0 then parts[1], color = L["In Hand"], GREEN end
    if g.alts > 0 then parts[#parts + 1] = L["Alts Send %d"]:format(g.alts) end
    if g.missing > 0 then parts[#parts + 1] = L[g.via == "craft" and "Craft %d" or "Buy %d"]:format(g.missing) end
    if g.alts > 0 and g.missing == 0 then color = FP.UI.ALT_COLOR end
    local how = " (" .. table.concat(parts, ", ") .. ")"
    if not g.cost then return L["No Price"] .. how, g.missing > 0 and GRAY or color end
    -- An auction price Auctionator last saw too long ago: "(3 Days Old)".
    local old = g.source == "auction" and FP.Prices:AgeNote(g.itemID) or ""
    return FP.Prices:Format(g.cost) .. old .. how, color
end

-- "20 Copper Bar"
local function Amount(g) return ("%d %s"):format(g.need, FP.ItemName(g.itemID)) end
OT.Amount = Amount

-- e: an Orders:Crate entry.
function OT.AddCrate(tip, e)
    if e.pay then
        local pay = L["%s Favor"]:format(Num(e.pay))
        if e.expected ~= e.pay then pay = L["%s (%s With Performance Bonus)"]:format(pay, Num(e.expected)) end
        Field(tip, L["Hand-In Pays"], pay)
    else
        Field(tip, L["Hand-In Pays"], L["Not Known Yet"], GRAY)
    end
    if e.copies > 1 and e.pay then
        local pay = L["%s Favor"]:format(Num(e.pay * e.copies))
        if e.expected ~= e.pay then pay = L["%s (%s With Performance Bonus)"]:format(pay, Num(e.expected * e.copies)) end
        Field(tip, L["%d Crates Pay"]:format(e.copies), pay)
    end
    Tips:Header(tip, L[e.copies > 1 and "Fill Them With Any One Of:" or "Fill It With Any One Of:"])
    for _, g in ipairs(e.bundles) do
        local text, c = OT.Describe(g)
        local n = g == e.best and WHITE or GRAY
        Tips:Sub(tip, 1, Amount(g), text, n, c)
    end
    if e.fillPerFavor and e.fillPerFavor > 0 then
        Field(tip, L["Cheapest Fill"], L["%s per Favor"]:format(FP.Prices:Format(e.fillPerFavor)))
    end
    if not e.pay then
        Tips:Note(tip, L["Hand one in and ProfessionsForever will remember what it pays."])
    end
end

-- "Kixxle, Wetlands"; just the zone when the customer has no name on record.
function OT.CustomerText(customer)
    local map = C_Map.GetMapInfo(customer.uiMap)
    local zone = map and map.name
    if customer.name and zone then return ("%s, %s"):format(customer.name, zone) end
    return customer.name or zone
end

-- What a writ's tier adds to its reputation: the most coin a delivery pays, and the level it needs, in red on a
-- character below it. e: an Orders:Writ entry, or a sealed writ's (Orders:WritMarket).
function OT.AddWritTier(tip, e)
    local coin = FP.Orders.WRIT_COIN[e.tier]
    Field(tip, L["And Up To"], FP.Prices:Format(coin))
    if e.level then Field(tip, L["Requires"], L["Level %d"]:format(e.level), e.tooLow and RED or nil) end
end

-- e: an Orders:Writ entry.
function OT.AddWrit(tip, e)
    Field(tip, L["Delivery Pays"], L["%d Reputation"]:format(e.rep))
    OT.AddWritTier(tip, e)
    local text, c = OT.Describe(e.get)
    Tips:Sub(tip, 1, Amount(e.get), text, WHITE, c)
    if not e.qtyKnown then
        Tips:Note(tip, L["Quantity not confirmed yet: the cost is for one."])
    end
    if e.perRep and e.perRep > 0 then
        Field(tip, L["Cost"], L["%s per Reputation"]:format(FP.Prices:Format(e.perRep)))
    end
    Tips:AddCrafters(tip, e.crafters, COLOR.header)
    if e.customer then
        Field(tip, L["Customer"], OT.CustomerText(e.customer))
    else
        Field(tip, L["Customer"], L["Not Known Yet"], GRAY)
    end
    if e.done then
        Tips:Note(tip, L["Delivered. A writ can be delivered only once."], RED)
    end
end

-- The two parts. In the options' previewer only its crate and writ samples show them, and the Crates and Writs
-- window's rows write these lines themselves, among their own (window.orderRow).
local function Shows(c)
    if not c.itemID then return false end
    if Tips.preview and not Tips.preview.orders then return false end
    return not (c.window and c.window.orderRow)
end

Tips:Part("crate", function(tip, c)
    if not (Shows(c) and FP.Crates[c.itemID]) then return end
    Tips:Lead(tip)
    OT.AddCrate(tip, FP.Orders:Crate(c.itemID))
end)

Tips:Part("writ", function(tip, c)
    if not (Shows(c) and FP.Writs[c.itemID]) then return end
    Tips:Lead(tip)
    OT.AddWrit(tip, FP.Orders:Writ(c.itemID))
end)

-- For the layout's builder.
Tips:Describe("crate", { label = L["Waylaid Crate"], style = "header",
    desc = L["On a Waylaid Crate: what handing it in pays and the cheapest way to fill it."] })
Tips:Describe("writ", { label = L["Craftsman's Writ"], style = "header", sample = "writ",
    desc = L["On a Craftsman's Writ: its reputation and what its item costs you."] })
