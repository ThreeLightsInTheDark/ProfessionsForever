local _, FP = ...
local L = FP.L
local Tips = FP.Tooltips

-- An item's price lines, three parts: the auction price (the home one, where a home price is kept apart from
-- Auctionator's neutral one), the neutral auction price, and what a vendor charges this character. This is the one
-- place they are written, so no tooltip says one twice.
-- With Blackwater Forever, Auctionator's own tooltip lines are its two (Home and Blackwater): the addon's own are
-- left out while those show.

-- Whether Auctionator shows its auction price lines on item tooltips.
local function AuctionatorShows()
    local A = _G.Auctionator
    return A and A.Config and A.Config.Get(A.Config.Options.AUCTION_TOOLTIPS) and true or false
end

-- Calculates the item's prices into `m`: home or auction (never both), neutral, vendor and share (the part of the
-- vendor's price this character pays), each nil when it has no line. `window`: the tooltip is one of the addon's
-- windows'. The auction price shows on any item's tooltip, unless Auctionator's own line says it already and the
-- player has it left off then (Options, Tooltips, Prices and Hints). `link`: the exact item on a tooltip of the
-- game's, whose price it then is (gear with a random enchantment).
local function Decide(m, itemID, window, link)
    local P, db, preview = FP.Prices, FP.db, Tips.preview
    local shows = AuctionatorShows()
    -- The previewer's Shopping List row has a made-up auction price, and none of the others.
    local sample = preview and window and itemID == preview.itemID and preview.unit
    local kept = P:KeptHome(itemID)
    -- With Blackwater Forever, Auctionator's lines are the home and the neutral price already.
    local neutralOn = not sample and P:Source() == "auctionator"
        and not (_G.BlackwaterForever and shows)
    m.home, m.auction, m.vendor, m.share = nil, nil, nil, nil
    if kept ~= nil and not sample then
        -- Auctionator's line is the neutral price while a home price is kept from it: the home price then shows
        -- whatever Auctionator shows.
        if window then
            m.home = P:Unit(itemID)
        elseif neutralOn and kept > 0 then
            m.home = kept
        end
    elseif not (db.tipAuctionDefer and shows) then
        m.auction = sample or P:Unit(itemID, link)
    end
    m.neutral = neutralOn and P:NeutralUnit(itemID) or nil
    if not sample then m.vendor, m.share = P:VendorUnit(itemID) end
end

local function WriteAuction(tip, m, itemID)
    local P = FP.Prices
    if m.home then
        Tips:Field(tip, L["Home Auction Price"], P:Format(m.home))
    else
        Tips:Field(tip, L["Auction Price"], P:Format(m.auction) .. P:AgeNote(itemID))
    end
end

-- The three parts share one lookup a draw.
local memo = { serial = -1 }
local function Prices(c)
    if memo.serial ~= c.serial then
        memo.serial = c.serial
        Decide(memo, c.itemID, c.window, not c.window and Tips:ItemLink(c) or nil)
    end
    return memo
end

Tips:Part("auction", function(tip, c)
    if not c.itemID then return end
    local m = Prices(c)
    if not (m.home or m.auction) then return end
    Tips:Lead(tip)
    WriteAuction(tip, m, c.itemID)
end)

Tips:Part("neutral", function(tip, c)
    if not c.itemID then return end
    local m = Prices(c)
    if not m.neutral then return end
    Tips:Lead(tip)
    Tips:Field(tip, L["Neutral Auction Price"], FP.Prices:Format(m.neutral))
end)

-- On a Shopping List row to buy at a vendor, what one costs the character of yours with more points in Bartering
-- stands under the vendor's price (window.barterAlt, window.barterShare).
Tips:Part("vendor", function(tip, c)
    if not c.itemID then return end
    local m = Prices(c)
    if not m.vendor then return end
    local P, window = FP.Prices, c.window
    Tips:Lead(tip)
    Tips:Field(tip, P:VendorLabel(m.share), P:Format(m.vendor))
    if window and window.barterAlt then
        Tips:Sub(tip, 1, FP.Alts:CharacterName(window.barterAlt), P:Format(m.vendor * window.barterShare), Tips.COLOR.value)
    end
end)

-- For the layout's builder.
local function Sample() return FP.Prices:Format(6500) end
Tips:Describe("auction", { label = L["Auction Price"], value = Sample, page = "tt_hints",
    desc = L["The auction price of one. By default it is left off while Auctionator shows its own."] })
Tips:Describe("neutral", { label = L["Neutral Auction Price"], value = Sample, page = "tt_hints",
    desc = L["The last price seen at the neutral auction house."] })
Tips:Describe("vendor", { label = L["Vendor Price"], value = Sample, page = "tt_hints",
    desc = L["What a vendor charges this character for one, on any item a vendor sells."] })

-- The same lines among a window's own, for an item its tooltip is not on (the Skill Up Route's material rows).
local own = {}
function Tips:AddPrices(tip, itemID)
    local P = FP.Prices
    Decide(own, itemID, own)
    if own.home or own.auction then WriteAuction(tip, own, itemID) end
    if own.neutral then self:Field(tip, L["Neutral Auction Price"], P:Format(own.neutral)) end
    if own.vendor then self:Field(tip, P:VendorLabel(own.share), P:Format(own.vendor)) end
end
