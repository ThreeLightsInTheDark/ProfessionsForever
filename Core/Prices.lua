local _, FP = ...
local L = FP.L
local P = {}
FP.Prices = P

-- Prices: the auction prices of Auctionator or Advanced Market Tool and how old they are, vendor prices (the addon's
-- own, and Auctionator's), what a crafted reagent costs to make, and a recipe's cost and profit from them.

local CALLER = "ProfessionsForever"

-- Advanced Market Tool's public API (AdvancedMarketTool.API, in its Compat.lua).
local function MarketTool()
    local api = _G.AdvancedMarketTool and AdvancedMarketTool.API
    if api and type(api.GetPrice) == "function" then return api end
end

-- Auctionator's API. Without Auctionator, Advanced Market Tool puts a stand-in under its name: that one is not
-- Auctionator (its vendor price is what a vendor pays, not what one charges), and its prices are read directly.
local function AuctionatorAPI()
    local api = _G.Auctionator and Auctionator.API and Auctionator.API.v1
    local tool = MarketTool()
    if api and not (tool and type(tool.StandInActive) == "function" and tool.StandInActive()) then return api end
end

-- The price sources in Automatic's order, with whether each can be read now. FP.db.priceSource picks one; "auto",
-- or a pick that can't be used, takes the first usable one.
local SOURCES = {
    { key = "auctionator", name = "Auctionator", usable = function() return AuctionatorAPI() ~= nil end },
    { key = "amt", name = "Advanced Market Tool", usable = function() return MarketTool() ~= nil end },
}
P.SOURCES = SOURCES

-- The source prices come from: "auctionator", "amt", or nil with none or with Use Auction Prices off.
local function Source()
    if not FP.db.useAuctionator then return end
    local pick = FP.db.priceSource
    for _, s in ipairs(SOURCES) do
        if s.key == pick and s.usable() then return pick end
    end
    for _, s in ipairs(SOURCES) do
        if s.usable() then return s.key end
    end
end
function P:Source() return Source() end

function P:Available() return Source() ~= nil end

-- For the options: where prices come from and why, and whether that is the source asked for.
function P:SourceStatus()
    if not FP.db.useAuctionator then return "", true end
    local pick, source = FP.db.priceSource, Source()
    local parts = {}
    local fellBack = pick ~= "auto" and source ~= pick
    for _, s in ipairs(SOURCES) do
        if fellBack and s.key == pick then
            parts[1] = L["%s isn't loaded."]:format(s.name)
            if source then parts[2] = L["Automatic is used instead."] end
        end
    end
    for _, s in ipairs(SOURCES) do
        if s.key == source then parts[#parts + 1] = L["Prices come from %s."]:format(s.name) end
    end
    if source == "amt" then
        parts[#parts + 1] = L["Advanced Market Tool has one price for every random enchantment of an item, and no scan time or neutral auction house prices. Its prices may be the neutral auction house's after a scan there, by you or by a player it shares prices with."]
    elseif not source then
        parts[#parts + 1] = L["Auctionator or Advanced Market Tool is needed for prices."]
    end
    return table.concat(parts, " "), source ~= nil and not fellBack
end

-- Asks each source to say when its prices change (Auctionator: a full scan finished, or a search's prices were
-- processed), so the windows showing prices redraw with them. Registered once with each: at login, or when the
-- options change. Updates from a source that isn't the one in use are ignored.
local watching = {}
function P:WatchScans()
    local api, tool = AuctionatorAPI(), MarketTool()
    if api and api.RegisterForDBUpdate and not watching.auctionator then
        watching.auctionator = pcall(api.RegisterForDBUpdate, CALLER, function()
            if Source() == "auctionator" then FP:Changed("prices") end
        end)
    end
    if tool and type(tool.RegisterForUpdates) == "function" and not watching.amt then
        watching.amt = pcall(tool.RegisterForUpdates, function()
            if Source() == "amt" then FP:Changed("prices") end
        end)
    end
end
FP:RegisterEvent("PLAYER_LOGIN", function() P:WatchScans() end)

-- The source's last-seen lowest buyout for one item, in copper; nil when unavailable or never seen. With `link` the
-- price is that exact item's: gear with a random enchantment ("of the Bear") shares its ID with every other
-- enchantment of it, and their prices differ widely. Advanced Market Tool keeps one price per item ID, so there a
-- link gets the ID's. Auctionator's price is your faction's auction house's: one it last saw at the neutral auction
-- house is passed over for the home price kept from before (Core/NeutralPrices.lua).
function P:Unit(itemID, link)
    local source = Source()
    local ok, price
    if source == "amt" then
        ok, price = pcall(MarketTool().GetPrice, itemID)
    elseif source == "auctionator" then
        local api = AuctionatorAPI()
        if link then
            ok, price = pcall(api.GetAuctionPriceByItemLink, CALLER, link)
        else
            local kept = self:KeptHome(itemID)
            if kept then return kept > 0 and kept or nil end
            ok, price = pcall(api.GetAuctionPriceByItemID, CALLER, itemID)
        end
    end
    if ok and type(price) == "number" and price > 0 then return price end
end

---------------------------------------------------------------------------
-- How old the prices are (Options, Integrations, Auction Prices: Show How Old Auction Prices Are)
---------------------------------------------------------------------------
local OLD, FRESH = FP.CODE.bad, FP.CODE.dim

-- Seconds since Auctionator's last full scan of the auction house; nil when it has run none, the option is off, or
-- prices come from Advanced Market Tool, which publishes no scan time.
-- The times are Auctionator's own saved state, not part of its API (it keeps one per kind of full scan, by game
-- version), so an update of it may rename them: no age is shown then.
function P:ScanAge()
    if not (Source() == "auctionator" and FP.db.priceAge) then return end
    local state = Auctionator.SavedState
    if not state then return end
    local at = math.max(state.TimeOfLastGetAllScan or 0, state.TimeOfLastReplicateScan or 0, state.TimeOfLastBrowseScan or 0)
    if at > 0 then return time() - at end
end

-- "Auction Scan: 2h Ago", red once it is older than Prices Are Old After; nil when ScanAge is.
function P:ScanText()
    local age = self:ScanAge()
    if not age then return end
    return (age >= FP.db.priceStaleHours * 3600 and OLD or FRESH)
        .. L["Auction Scan: %s Ago"]:format(FP.Cooldowns.Format(age)) .. "|r"
end

-- Days since the source last saw the item at auction (a search counts, not just a full scan), when that makes its
-- price old: a day or more, and at least Prices Are Old After. Nil for a fresh price, one with no age, or the option off.
function P:OldDays(itemID)
    local source = Source()
    if not (source and FP.db.priceAge) then return end
    local ok, days
    if source == "amt" then
        local tool = MarketTool()
        if type(tool.GetPriceAge) ~= "function" then return end
        ok, days = pcall(tool.GetPriceAge, itemID) -- seconds
        days = ok and type(days) == "number" and math.floor(days / 86400)
    else
        local api = AuctionatorAPI()
        if not api.GetAuctionAgeByItemID then return end
        ok, days = pcall(api.GetAuctionAgeByItemID, CALLER, itemID)
    end
    if ok and type(days) == "number" and days >= 1 and days * 24 >= FP.db.priceStaleHours then return days end
end

-- " (3 Days Old)" in red after an old auction price, else "".
function P:AgeNote(itemID)
    local days = self:OldDays(itemID)
    if not days then return "" end
    return " " .. OLD .. (days == 1 and L["(1 Day Old)"] or L["(%d Days Old)"]:format(days)) .. "|r"
end

-- What a vendor charges this character for one, in copper, and the share of the vendor's full price that is (1
-- with no discount, 0.9 with Bartering's two points or the Honored discount; Waypoints/WaypointVendors.lua); nil for
-- an item no vendor is known to sell. In order: the full price seen in a vendor's window, a price reviewed by hand
-- for a vendor that serves you (FP.VendorSeen), the game's own (FP.VendorPrices, Data/VendorPrices.lua) for a recipe
-- item its sources list a vendor for, or a reagent a known vendor sells without a limit, or for a tool vendors sell
-- (FP.ToolPrice, Data/Recipes.lua: Flint and Tinder, Blacksmith Hammer), and last the one Auctionator or Advanced Market Tool saw in a vendor's window
-- (with Use Auction Prices on; the tool's GetMerchantPrice, from its 2.9 on: its GetVendorPrice is what a vendor
-- pays). Theirs has the discount of whichever character saw it in it, so no share comes with it, and it only stands
-- in where the addon has no price of its own. It needs no auction prices.
function P:VendorUnit(itemID)
    local W = FP.Waypoint
    local price, share = W:VendorPrice(itemID)
    if price then return price, share end
    local seen = FP.VendorSeen[itemID]
    if seen and W:VendorServes(seen[2]) then
        share = W:VendorShare(seen[2])
        return seen[1] * share, share
    end
    -- Nearly every recipe item has a price in the game's data, also one that only drops: it needs a vendor too.
    local recipeID = FP.RecipeItems[itemID]
    local sold
    if recipeID then sold = W:SellsRecipe(recipeID) else sold = W:SoldWithoutLimit(itemID) end
    local full = sold and FP.VendorPrices[itemID] or FP.ToolPrice[itemID]
    if full then
        share = W:ItemShare(itemID)
        return full * share, share
    end
    local api = FP.db.useAuctionator and AuctionatorAPI()
    if api and api.GetVendorPriceByItemID then
        local ok, paid = pcall(api.GetVendorPriceByItemID, CALLER, itemID)
        if ok and type(paid) == "number" and paid > 0 then return paid end
    end
    local tool = FP.db.useAuctionator and MarketTool()
    if tool and type(tool.GetMerchantPrice) == "function" then
        local ok, paid = pcall(tool.GetMerchantPrice, itemID)
        if ok and type(paid) == "number" and paid > 0 then return paid end
    end
end

-- "Vendor Price", or "Vendor Price (10% Off)" for a price with this character's discount in it (`share` of the full
-- price, from P:VendorUnit).
function P:VendorLabel(share)
    if not share or share >= 1 then return L["Vendor Price"] end
    return L["Vendor Price (%s%% Off)"]:format((("%.1f"):format((1 - share) * 100):gsub("%.0$", "")))
end

-- The vendor's price as a cost: costs are only worked out with auction prices to go with it.
local function CostVendor(itemID)
    return Source() and (P:VendorUnit(itemID)) or nil
end

-- What one of the item costs to buy: the cheaper of the vendor and auction prices, and which ("vendor" | "auction");
-- nil when neither is known. A tie goes to the vendor.
function P:BuyUnit(itemID)
    local vendor, auction = CostVendor(itemID), self:Unit(itemID)
    if vendor and not (auction and auction < vendor) then return vendor, "vendor" end
    if auction then return auction, "auction" end
end

-- What buying `qty` of the item costs in all, where it is cheaper by the piece (P:BuyUnit); nil without a price.
-- Advanced Market Tool knows the listings it last saw, so with it the auction house's cost is what they would take,
-- cheapest first (its GetCostToBuy, from 2.9 on): 40 of an item listed 10 at 1s and the rest at 3s is not 40s.
-- Never more than a vendor would ask for them all.
function P:BuyCost(itemID, qty)
    local unit, where = self:BuyUnit(itemID)
    if not unit then return end
    local cost = unit * qty
    if where ~= "auction" or qty < 2 then return cost end
    local total = self:ListedCost(itemID, qty)
    if not total then return cost end
    local vendor = CostVendor(itemID)
    return vendor and math.min(total, vendor * qty) or total
end

-- What Advanced Market Tool says buying `qty` at the auction house costs in all; nil when prices don't come from
-- it, its version has no such call, or it has no listings saved for the item.
function P:ListedCost(itemID, qty)
    if Source() ~= "amt" then return end
    local tool = MarketTool()
    if type(tool.GetCostToBuy) ~= "function" then return end
    local ok, total = pcall(tool.GetCostToBuy, itemID, qty)
    if ok and type(total) == "number" and total > 0 then return total end
end

-- Whether the item is one to buy from a vendor: a vendor's price is known, the auction price is no lower, and it can
-- always be had there (a recipe item, or a reagent a known vendor sells without a limit: not a fishing supplier's raw
-- fish). It needs no auction prices: without them a vendor's item is still a vendor's.
function P:BuysAtVendor(itemID)
    if not (FP.RecipeItems[itemID] or FP.Waypoint:SoldWithoutLimit(itemID)) then return false end
    local vendor, auction = self:VendorUnit(itemID), self:Unit(itemID)
    return vendor ~= nil and not (auction and auction < vendor)
end

-- Crafted reagents inside crafted reagents are followed at most this deep (Bolt of Silk Cloth in a robe is depth 1).
local MAX_DEPTH = 4

-- Reagent prices last until the next frame: the profit sort prices every recipe at once, and new auction or vendor
-- prices and newly learned recipes are read fresh after.
local cache, clearing = {}, false
local function ClearCache()
    wipe(cache)
    clearing = false
end
local function Remember(itemID, cost)
    cache[itemID] = cost
    if not clearing then
        clearing = true
        C_Timer.After(0, ClearCache)
    end
end

-- Whether a recipe counts toward a reagent's price: this character knows it, or, with priceCraftedAlts, another of
-- your characters does who could get the materials by mail (Alts:IsEligible: switched on, same faction).
local function Usable(recipeID)
    if IsPlayerSpell(recipeID) then return true end
    if not FP.db.priceCraftedAlts then return false end
    for _, key in ipairs(FP.Known:Who(recipeID)) do
        if FP.Alts:IsEligible(key, FP.db.characters[key]) then return true end
    end
    return false
end

local Resolve

-- One craft's cost per item made: { unit, source = "crafted", recipe, made, parts = { { itemID, qty, cost } } }, each
-- part's cost being what Resolve gave it; nil when one of its reagents has no price. The second result is true when a
-- reagent somewhere below was priced without crafting to break a loop (see Resolve).
local function CraftCostOf(recipeID, depth, visiting)
    local reagents = FP.Uses:ReagentsOf(recipeID)
    if #reagents == 0 then return end
    local total, parts, cut = 0, {}, false
    for i, r in ipairs(reagents) do
        local cost, c = Resolve(r.itemID, depth + 1, visiting)
        cut = cut or c
        if not cost then return nil, cut end
        total = total + cost.unit * r.qty
        parts[i] = { itemID = r.itemID, qty = r.qty, cost = cost }
    end
    local made = P:AverageMade(recipeID)
    return { unit = total / made, source = "crafted", recipe = recipeID, made = made, parts = parts }, cut
end

-- The cheapest way to get one of the item: { unit, source = "vendor" | "auction" } or CraftCostOf's result; nil when
-- nothing prices it. Ties go to the vendor, then the auction house. Some recipes make each other's reagents
-- (transmutes go in circles), so an item already being priced further up, or past MAX_DEPTH, is priced without
-- crafting; such a result is "cut" and not remembered, since higher up it may be priced differently.
function Resolve(itemID, depth, visiting)
    local hit = cache[itemID]
    if hit ~= nil then return hit or nil, false end
    local best
    local vendor, auction = CostVendor(itemID), P:Unit(itemID)
    if vendor then best = { unit = vendor, source = "vendor" } end
    if auction and not (best and best.unit <= auction) then best = { unit = auction, source = "auction" } end
    local cut = false
    local makers = FP.db.priceCrafted and FP.Uses:MakersOf(itemID) or {}
    if #makers > 0 then
        if visiting[itemID] or depth > MAX_DEPTH then
            cut = true
        else
            visiting[itemID] = true
            for _, recipe in ipairs(makers) do
                if Usable(recipe) then
                    local craft, c = CraftCostOf(recipe, depth, visiting)
                    cut = cut or c
                    if craft and not (best and best.unit <= craft.unit) then best = craft end
                end
            end
            visiting[itemID] = nil
        end
    end
    if not cut then Remember(itemID, best or false) end
    return best, cut
end

-- A reagent's cheapest price per item, with where it comes from (see Resolve); nil when it has no price. Treat the
-- result as read-only: it is shared until the next frame.
function P:ReagentCost(itemID)
    return (Resolve(itemID, 1, {}))
end

-- A reagent's unit price in copper and where it came from: "vendor", "auction" or "crafted", whichever is cheapest.
function P:ReagentUnit(itemID)
    local cost = self:ReagentCost(itemID)
    if cost then return cost.unit, cost.source end
end

-- How many of a reagent ({ itemID, need, total (what the crafter holds, when it is known) }) a cost counts. All of
-- them by default: what you hold could be sold instead. With Materials You Hold Cost Nothing (Options, General,
-- Costs) only what is missing: what the crafter holds in bags and bank, and what your other characters hold when
-- alts count toward planning, is free. Every cost the addon shows goes through here.
function P:Charged(reagent)
    if not FP.db.ownedFree then return reagent.need end
    local held = reagent.total or select(3, FP.Inv:Owned(reagent.itemID))
    if FP.Planner:Applies() then held = held + FP.Alts:GetEnabledAltTotal(reagent.itemID) end
    return math.max(0, reagent.need - held)
end

-- What reagents ({ itemID, need }) cost: the total in copper of those with a price, how many have one, how many
-- don't. A reagent held in full costs nothing with Materials You Hold Cost Nothing, price or no price.
function P:CraftCost(reagents)
    local total, priced, unpriced = 0, 0, 0
    for _, reagent in ipairs(reagents) do
        local charged = self:Charged(reagent)
        local unit = self:ReagentUnit(reagent.itemID)
        if unit or charged == 0 then
            total = total + (unit or 0) * charged
            priced = priced + 1
        else
            unpriced = unpriced + 1
        end
    end
    return total, priced, unpriced
end

-- Items one craft makes; a range is averaged.
function P:AverageMade(recipeID)
    local lo, hi = FP.Recipes:OutputQuantity(recipeID)
    return (lo + hi) / 2
end

-- One craft's profit in copper after the standard auction house cut; nil when any reagent or the product can't be priced.
function P:RecipeProfit(recipeID)
    local R = FP.Recipes
    local ev = R:Evaluate(recipeID)
    if #ev.reagents == 0 or R:IsEnchant(recipeID) then return end
    local cost, _, unpriced = self:CraftCost(ev.reagents)
    if unpriced > 0 then return end
    return self:Profit(R:OutputItemID(recipeID), self:AverageMade(recipeID), cost).profit
end

-- What one craft's items sell for at the auction house, in copper, before the cut and whatever the reagents cost; nil
-- for an enchant, a soulbound item or one with no auction price.
function P:RecipeSale(recipeID)
    local R = FP.Recipes
    local r = self:Profit(R:OutputItemID(recipeID), self:AverageMade(recipeID), 0)
    return r.unit and r.unit * r.made
end

function P:Format(copper)
    return C_CurrencyInfo.GetCoinTextureString(math.floor(copper + 0.5))
end

-- Money short enough for a list's column: to the silver from 1 gold, to the gold from 100.
function P:FormatShort(copper)
    local unit = copper >= 1000000 and 10000 or copper >= 10000 and 100 or 1
    return self:Format(math.floor(copper / unit + 0.5) * unit)
end

-- Auction house cut: the standard rate, and the neutral auction house's.
P.CUT, P.NEUTRAL_CUT = 0.05, 0.15
-- A faction auction house's deposit by listing hours, as a share of the vendor price. Refunded on a sale.
P.DEPOSIT = { [2] = 0.05, [8] = 0.20, [24] = 0.60 }

-- What crafting `made` items (itemID is nil when the craft makes none, such as an enchant) is worth against `cost`
-- copper of reagents. status: "ok", "loading", "noItem", "soulbound" or "noPrice". The break-even price is per item.
function P:Profit(itemID, made, cost)
    made = math.max(made, 1)
    local r = { status = "ok", made = made, cost = cost,
        breakEven = cost / made / (1 - P.CUT), breakEvenNeutral = cost / made / (1 - P.NEUTRAL_CUT) }
    if not itemID then r.status = "noItem" return r end
    local name, _, _, _, _, _, _, _, _, _, sellPrice, _, _, bindType = C_Item.GetItemInfo(itemID)
    if not name then
        C_Item.RequestLoadItemDataByID(itemID) -- GET_ITEM_INFO_RECEIVED triggers a refresh
        r.status = "loading"
        return r
    end
    r.vendor = (sellPrice or 0) * made
    r.vendorProfit = r.vendor - cost
    if bindType == FP.BIND_PICKUP or bindType == FP.BIND_QUEST then r.status = "soulbound" return r end
    r.unit = P:Unit(itemID)
    if not r.unit then r.status = "noPrice" return r end
    local gross = r.unit * made
    r.profit = gross * (1 - P.CUT) - cost
    r.profitNeutral = gross * (1 - P.NEUTRAL_CUT) - cost
    return r
end
