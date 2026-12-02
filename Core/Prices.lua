local _, FP = ...
local P = {}
FP.Prices = P

-- Prices: Auctionator's auction prices and how old they are, vendor prices, what a crafted reagent costs to make,
-- and a recipe's cost and profit from them.

local CALLER = "ProfessionsForever"

local function API() return FP.db.useAuctionator and _G.Auctionator and Auctionator.API and Auctionator.API.v1 end

function P:Available() return API() ~= nil end

-- Asks Auctionator to say when its prices change (a full scan finished, or a search's prices were processed), so the
-- windows showing prices redraw with them. Registered once, when Auctionator is in use: at login, or when the Use
-- Auctionator switch is turned on. While it is off again, the updates are ignored.
local watching = false
function P:WatchScans()
    local api = API()
    if watching or not (api and api.RegisterForDBUpdate) then return end
    watching = pcall(api.RegisterForDBUpdate, CALLER, function()
        if API() then FP:Changed("prices") end
    end)
end
FP:RegisterEvent("PLAYER_LOGIN", function() P:WatchScans() end)

-- Auctionator's last-scan lowest buyout for one item, in copper; nil when unavailable or never scanned. With `link`
-- the price is that exact item's: gear with a random enchantment ("of the Bear") shares its ID with every other
-- enchantment of it, and their prices differ widely. The price is your faction's auction house's: one Auctionator
-- last saw at the neutral auction house is passed over for the home price kept from before (Core/NeutralPrices.lua).
function P:Unit(itemID, link)
    local api = API()
    if not api then return nil end
    local ok, price
    if link then
        ok, price = pcall(api.GetAuctionPriceByItemLink, CALLER, link)
    else
        local kept = self:KeptHome(itemID)
        if kept then return kept > 0 and kept or nil end
        ok, price = pcall(api.GetAuctionPriceByItemID, CALLER, itemID)
    end
    if ok and type(price) == "number" and price > 0 then return price end
end

-- "Auction Price" with one item's price at the right, on the addon's own item tooltips. Options, Tooltips, Prices and Hints: by default not while
-- Auctionator already shows its auction price there, or always, or never. `unit` stands in for the real price (the
-- options' previewer).
function P:AddUnitLine(tip, itemID, unit)
    local mode = FP.db.tipAuctionPrice
    if mode == "never" then return end
    local A = _G.Auctionator
    -- Auctionator's line is the neutral auction house's price while a home price is kept from it: the home price is
    -- then shown whatever Auctionator shows, under its own name, and without an age (Auctionator's is the neutral one's).
    local kept = not unit and self:KeptHome(itemID) ~= nil
    if mode == "auto" and not kept and A and A.Config and A.Config.Get(A.Config.Options.AUCTION_TOOLTIPS) then return end
    unit = unit or self:Unit(itemID)
    if not unit then return end
    if kept then return tip:AddDoubleLine(FP.L["Home Auction Price"], self:Format(unit), 1, 0.82, 0, 1, 1, 1) end
    tip:AddDoubleLine(FP.L["Auction Price"], self:Format(unit) .. self:AgeNote(itemID), 1, 0.82, 0, 1, 1, 1)
end

---------------------------------------------------------------------------
-- How old the prices are (Options, Integrations, Auctionator: Show How Old Auction Prices Are)
---------------------------------------------------------------------------
local OLD, FRESH = "|cffe63333", "|cff999999"

-- Seconds since Auctionator's last full scan of the auction house; nil when it has run none, or the option is off.
-- The times are Auctionator's own saved state, not part of its API (it keeps one per kind of full scan, by game
-- version), so an update of it may rename them: no age is shown then.
function P:ScanAge()
    if not (API() and FP.db.priceAge) then return end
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
        .. FP.L["Auction Scan: %s Ago"]:format(FP.Cooldowns.Format(age)) .. "|r"
end

-- Days since Auctionator last saw the item at auction (a search counts, not just a full scan), when that makes its
-- price old: a day or more, and at least Prices Are Old After. Nil for a fresh price, one with no age, or the option off.
function P:OldDays(itemID)
    local api = API()
    if not (api and FP.db.priceAge and api.GetAuctionAgeByItemID) then return end
    local ok, days = pcall(api.GetAuctionAgeByItemID, CALLER, itemID)
    if ok and type(days) == "number" and days >= 1 and days * 24 >= FP.db.priceStaleHours then return days end
end

-- " (3 Days Old)" in red after an old auction price, else "".
function P:AgeNote(itemID)
    local days = self:OldDays(itemID)
    if not days then return "" end
    return " " .. OLD .. (days == 1 and FP.L["(1 Day Old)"] or FP.L["(%d Days Old)"]:format(days)) .. "|r"
end

function P:VendorUnit(itemID)
    local api = API()
    if not (api and api.GetVendorPriceByItemID) then return nil end
    local ok, price = pcall(api.GetVendorPriceByItemID, CALLER, itemID)
    if ok and type(price) == "number" and price > 0 then return price end
end

-- What one of the item costs to buy: the cheaper of the vendor and auction prices, and which ("vendor" | "auction");
-- nil when neither is known. A tie goes to the vendor.
function P:BuyUnit(itemID)
    local vendor, auction = self:VendorUnit(itemID), self:Unit(itemID)
    if vendor and not (auction and auction < vendor) then return vendor, "vendor" end
    if auction then return auction, "auction" end
end

-- "Vendor Price" with one item's price at the right, on the shopping list's row tooltips, when a vendor's price is known (Options, Tooltips,
-- Prices and Hints: Show Vendor Price). Item tooltips have it in their shopping list block (Tooltips/QueueNeeds.lua).
function P:AddVendorLine(tip, itemID)
    if not FP.db.tipVendorPrice then return end
    local unit = self:VendorUnit(itemID)
    if unit then tip:AddDoubleLine(FP.L["Vendor Price"], self:Format(unit), 1, 0.82, 0, 1, 1, 1) end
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
    local vendor, auction = P:VendorUnit(itemID), P:Unit(itemID)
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

-- Auction house cut: the standard rate, and the neutral auction house's.
P.CUT, P.NEUTRAL_CUT = 0.05, 0.15
-- A faction auction house's deposit by listing hours, as a share of the vendor price. Refunded on a sale.
P.DEPOSIT = { [2] = 0.05, [8] = 0.20, [24] = 0.60 }

local BIND_PICKUP, BIND_QUEST = 1, 4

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
    if bindType == BIND_PICKUP or bindType == BIND_QUEST then r.status = "soulbound" return r end
    r.unit = P:Unit(itemID)
    if not r.unit then r.status = "noPrice" return r end
    local gross = r.unit * made
    r.profit = gross * (1 - P.CUT) - cost
    r.profitNeutral = gross * (1 - P.NEUTRAL_CUT) - cost
    return r
end
