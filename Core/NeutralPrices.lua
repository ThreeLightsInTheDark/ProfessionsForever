local _, FP = ...
local L = FP.L
local P = FP.Prices

-- Home and neutral auction prices kept apart. Auctionator keeps one price per item for the whole faction, so a search
-- at the neutral auction house (Gadgetzan) replaces the price from your faction's, and the other way round. While the
-- neutral one is open, each price Auctionator saves is noted here as the item's neutral price, with the home price it
-- replaced; a price saved at a faction auction house is the home price again. Auctionator's own data is left as it is.
--
-- FP.db.neutralPrices = { neutral = { [itemID] = copper }, home = { [faction] = { [itemID] = copper, 0 for none } } }.
-- The neutral prices are one set. `home` is per faction, as Auctionator's prices are, and only holds the items whose
-- price in Auctionator is a neutral one right now. Items alone, not gear with a random enchantment (Auctionator keys
-- those by suffix).
--
-- With the Blackwater Forever addon, neutral prices never reach Auctionator's database: it keeps them itself, and
-- they are read from it. Nothing is noted here then; a home price kept from before it was installed stays in use
-- until the item is next seen at home.
local Blackwater = _G.BlackwaterForever

-- The auction house open now, or the last one opened: prices of a full scan are still saved after the window closes.
-- A faction's auctioneers are of the player's faction group; the neutral ones are of none.
local atNeutral = false
FP:RegisterEvent("AUCTION_HOUSE_SHOW", function()
    atNeutral = UnitFactionGroup("npc") ~= UnitFactionGroup("player")
end)

function P:AtNeutral() return atNeutral end

-- The neutral prices, and the home prices kept for the player's faction.
local function Data()
    local all, faction = FP.db.neutralPrices, UnitFactionGroup("player")
    all.neutral = all.neutral or {}
    all.home = all.home or {}
    all.home[faction] = all.home[faction] or {}
    return all.neutral, all.home[faction]
end

-- Called before Auctionator saves a price (dbKey is the item ID as a string for a plain item).
local function Note(dbKey, price)
    P.priceWrites = (P.priceWrites or 0) + 1 -- for /pf debug ah
    local itemID = tonumber(dbKey)
    if not itemID then return end
    local neutral, home = Data()
    if not atNeutral then
        home[itemID] = nil
        return
    end
    if Blackwater then return end
    if home[itemID] == nil then
        local ok, old = pcall(Auctionator.API.v1.GetAuctionPriceByItemID, "ProfessionsForever", itemID)
        home[itemID] = ok and type(old) == "number" and old or 0
    end
    neutral[itemID] = price
end

-- Every price Auctionator saves goes through its database's SetPrice, which is not part of its API: without it there
-- is no split, and prices are Auctionator's as they come. Its database copies SetPrice from this mixin when it is
-- created at login, after this file has loaded (Auctionator is an optional dependency).
local Mixin = _G.Auctionator and Auctionator.DatabaseMixin
if Mixin and Mixin.SetPrice then
    local SetPrice = Mixin.SetPrice
    function Mixin:SetPrice(dbKey, buyoutPrice, ...)
        Note(dbKey, buyoutPrice)
        return SetPrice(self, dbKey, buyoutPrice, ...)
    end
end

-- The home price kept for an item whose price in Auctionator is a neutral one: copper, 0 when it had none, nil when
-- Auctionator's price is the home one, or prices don't come from Auctionator.
function P:KeptHome(itemID)
    if self:Source() ~= "auctionator" then return end
    local _, home = Data()
    return home[itemID]
end

-- The last price seen at the neutral auction house, in copper; nil when never seen there or Auctionator isn't in use.
function P:NeutralUnit(itemID)
    if self:Source() ~= "auctionator" then return end
    if Blackwater then return Blackwater.GetPrice(itemID) end
    return (Data())[itemID]
end

-- "Neutral Auction Price" with one item's price at the right (Options, Tooltips, Prices and Hints). With `home`,
-- "Home Auction Price" goes above it while a home price is kept: the game's item tooltips, where Auctionator's own
-- line is the neutral price then. The addon's own tooltips have it from Prices:AddUnitLine. With Blackwater Forever,
-- Auctionator's lines on the game's item tooltips are the home and the neutral price already.
function P:AddNeutralLine(tip, itemID, r, g, b, home)
    if not (FP.db.tipNeutralPrice and self:Source() == "auctionator") then return end
    if home and Blackwater and Auctionator.Config.Get(Auctionator.Config.Options.AUCTION_TOOLTIPS) then return end
    r, g, b = r or 1, g or 0.82, b or 0
    local kept = home and self:KeptHome(itemID) or 0
    if kept > 0 then tip:AddDoubleLine(L["Home Auction Price"], self:Format(kept), r, g, b, 1, 1, 1) end
    local unit = self:NeutralUnit(itemID)
    if unit then tip:AddDoubleLine(L["Neutral Auction Price"], self:Format(unit), r, g, b, 1, 1, 1) end
end
