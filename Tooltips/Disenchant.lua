local _, FP = ...
local L = FP.L

-- Disenchant results on item tooltips: one line naming the three choices (disenchant, vendor, auction) with the best
-- one lit, and what it earns, or the likeliest result when there are no prices; with more detail,
-- each choice's value and every disenchant result with its chance and value. Options, Tooltips decides when it shows and how much.
--
-- Every character can disenchant at skill 1, so nothing here checks Enchanting skill; the "Requires Enchanting"
-- option only asks whether someone on the account can do the disenchanting.

local DE, P = FP.Disenchant, FP.Prices
local ENCHANTING = FP.ENCHANTING
local Tips = FP.Tooltips
local DETAIL = Tips.COLOR.detail
-- The three ways to get rid of an item, in the order the verdict line lists them, each with its color.
local CHOICE_ORDER = { "disenchant", "vendor", "auction" }
local CHOICES = {
    disenchant = { label = "Disenchant", color = { 0.75, 0.45, 1 } },
    vendor = { label = "Vendor", color = { 1, 0.82, 0 } },
    auction = { label = "Auction", color = { 0.3, 0.8, 1 } },
}

local Hex = FP.UI.Hex

-- "Disenchant / Vendor / Auction" with the best one in its color and the others gray, so the line says both what
-- is being weighed and which wins.
local function VerdictText(best)
    local parts = {}
    for _, key in ipairs(CHOICE_ORDER) do
        parts[#parts + 1] = Hex(key == best and CHOICES[key].color or DETAIL) .. L[CHOICES[key].label] .. "|r"
    end
    return table.concat(parts, Hex(DETAIL) .. " / |r")
end

local function Money(c) return P:Format(c) end

local function KnowsEnchanting(scope)
    if scope == "none" then return true end
    if FP:Profession(ENCHANTING) then return true end
    if scope == "self" then return false end
    for _, rec in pairs(FP.db.characters) do
        if rec.professions and rec.professions[ENCHANTING] then return true end
    end
    return false
end

-- Auctionator adds its own disenchant value line when its "Disenchant prices" tooltip setting is on.
local function AuctionatorShowsDE()
    local A = _G.Auctionator
    return A and A.Config and A.Config.Get(A.Config.Options.ENCHANT_TOOLTIPS) and true or false
end

-- "[icon] Strange Dust x1-2", the name in its quality color.
local function ResultText(r)
    local name, _, quality = C_Item.GetItemInfo(r.itemID)
    if not name then
        C_Item.RequestLoadItemDataByID(r.itemID)
        name = RETRIEVING_ITEM_INFO
    end
    local c = ITEM_QUALITY_COLORS[quality or 1]
    local amount = r.min == r.max and ("x" .. r.min) or ("x%d-%d"):format(r.min, r.max)
    return ("|T%d:0|t %s%s|r %s"):format(C_Item.GetItemIconByID(r.itemID), c and c.hex or "|cffffffff", name, amount)
end

local function Likeliest(results)
    local best = results[1]
    for _, r in ipairs(results) do
        if r.chance > best.chance then best = r end
    end
    return best
end

-- Soulbound, or bound when picked up or a quest item: such items can't be sold at auction.
local BOUND_LINES = {}
local function Bound(data)
    if not next(BOUND_LINES) then
        for _, text in ipairs({ ITEM_SOULBOUND, ITEM_BIND_ON_PICKUP, ITEM_BIND_QUEST }) do BOUND_LINES[text] = true end
    end
    for _, line in ipairs(data.lines or {}) do
        local text = line.leftText
        if not (issecretvalue(text)) and text and BOUND_LINES[text] then return true end
    end
    return false
end

-- One way to get rid of the item, value after the auction house cut, bright when it is the best one. `extra`: text
-- after the label (the realized value on the Disenchant line).
local function Choice(tip, key, value, best, note, indent, extra)
    local c = key == best and CHOICES[key].color or DETAIL
    tip:AddDoubleLine(indent .. L[CHOICES[key].label] .. (extra or ""), value and Money(value) or note, c[1], c[2], c[3], c[1], c[2], c[3])
end

-- "  (seen 1s 25c)": what your disenchants of this table were really worth at today's prices, times `factor` (1, or
-- after the auction cut), gray while unreliable; "" with Show Seen Rates off or nothing recorded.
local function SeenValue(tableID, factor)
    if not FP.db.deShowObserved then return "" end
    local value, enough = DE:ObservedValue(tableID)
    if not value then return "" end
    return (enough and "  |cffebebeb" or "  |cff8c8c8c") .. L["(seen %s)"]:format(Money(value * factor)) .. "|r"
end

-- Each result with its chance and value; with Show Seen Rates on, your own share after it ("(seen 75%)",
-- gray while too few disenchants back it) and, under the results, how many disenchants that is and what else you've
-- had from this table.
local function Results(tip, results, indent, tableID)
    local observed = FP.db.deShowObserved
    for _, r in ipairs(results) do
        local unit = P:Unit(r.itemID)
        local chance = ("%g%%"):format(r.chance * 100)
        local left = ("%s%s  %s"):format(indent, chance, ResultText(r))
        local seen, enough = observed and DE:ObservedChance(tableID, r.itemID)
        if seen then
            local amount = DE:ObservedAmount(tableID, r.itemID)
            seen = amount and L["%s, %s each"]:format(seen, amount) or seen
            left = left .. (enough and "  |cffebebeb" or "  |cff8c8c8c") .. L["(seen %s)"]:format(seen) .. "|r"
        end
        tip:AddDoubleLine(left, unit and Money(r.chance * (r.min + r.max) / 2 * unit) or "",
            DETAIL[1], DETAIL[2], DETAIL[3], unpack(DETAIL))
        -- The chances stand in a column as wide as "100%", so the result icons line up.
        Tips:AlignLast(tip, indent, chance, "100%")
    end
    if not observed then return end
    local note, also = DE:ObservedNote(tableID, results)
    Tips:Note(tip, indent .. note)
    if also then Tips:Note(tip, indent .. also) end
end

-- What the two parts need, worked out once a draw: nil when the item has nothing to show.
local memo = { serial = -1 }
local function State(c)
    if memo.serial == c.serial then return memo.ok and memo or nil end
    memo.serial, memo.ok = c.serial, false
    local db, data, itemID = FP.db, c.data, c.itemID
    if not (itemID and data) then return end
    if db.deTooltipAuctionator and AuctionatorShowsDE() then return end

    local _, _, quality, level, _, _, _, _, _, _, sellPrice, classID = C_Item.GetItemInfo(itemID)
    if not quality then return end
    local tableID = DE:TableFor(itemID, classID, quality, level)
    if not tableID or not KnowsEnchanting(db.deTooltipNeeds) then return end
    -- Soulbound gear can't be mailed to an enchanter, so only this character could disenchant it.
    local bound = Bound(data)
    if bound and db.deTooltipBoundSelf and not KnowsEnchanting("self") then return end

    local results = DE:Results(tableID)
    local link = Tips:ItemLink(c)
    local v = DE:Values(tableID, sellPrice or 0, itemID, bound, link)
    memo.tableID, memo.results, memo.v, memo.bound = tableID, results, v, bound
    memo.priced = v.unpriced ~= nil and v.unpriced < #results
    memo.verdict = memo.priced and db.deTooltipVerdict
    -- The summary line is worded for the detail under it, when the layout shows that now.
    memo.full = Tips:Shows(c, "deDetail")
    memo.ok = true
    return memo
end

-- The one line that sums it up: the three choices with the best one lit and what it earns; or what disenchanting
-- is worth; or, with no prices, the likeliest result.
Tips:Part("deSummary", function(tip, c)
    local m = State(c)
    if not m then return end
    local v = m.v
    Tips:Lead(tip)
    if m.verdict then
        -- The decision first: "Disenchant / Vendor / Auction   12s", the winner lit, its value in its color.
        local color = CHOICES[v.best].color
        tip:AddDoubleLine(VerdictText(v.best), Money(v.bestValue), 1, 1, 1, color[1], color[2], color[3])
    elseif m.priced then
        Tips:Field(tip, L["Disenchant"] .. (m.full and SeenValue(m.tableID, 1) or ""), Money(v.deGross))
    elseif m.full then
        Tips:Header(tip, L["Disenchant"])
    else
        Tips:Field(tip, L["Disenchant"], ResultText(Likeliest(m.results)))
    end
end)

-- The detail: each choice's value and every disenchant result with its chance and value.
Tips:Part("deDetail", function(tip, c)
    local m = State(c)
    if not m then return end
    local v, results, tableID = m.v, m.results, m.tableID
    local one, two = Tips:Indent(1), Tips:Indent(2)
    Tips:Lead(tip)
    if m.verdict then
        Choice(tip, "disenchant", v.disenchant, v.best, nil, one, SeenValue(tableID, 1 - P.CUT))
        Results(tip, results, two, tableID)
        if v.unpriced > 0 then tip:AddLine(two .. L["%d results without a price"]:format(v.unpriced), unpack(DETAIL)) end
        Choice(tip, "vendor", v.vendor > 0 and v.vendor or nil, v.best, L["No vendor price"], one)
        Choice(tip, "auction", v.auction, v.best, m.bound and L["Soulbound, can't be sold"]
            or L["No auction price"], one)
    else
        Results(tip, results, one, tableID)
        if m.priced and v.unpriced > 0 then tip:AddLine(one .. L["%d results without a price"]:format(v.unpriced), unpack(DETAIL)) end
    end
end)

-- Load every result's name and quality at login, so the first tooltip doesn't show "Retrieving item information".
FP:RegisterEvent("PLAYER_LOGIN", function()
    for tableID in pairs(FP.DisenchantTables) do
        for _, r in ipairs(DE:Results(tableID)) do C_Item.RequestLoadItemDataByID(r.itemID) end
    end
end)

-- For the layout's builder.
Tips:Describe("deSummary", { label = L["Disenchant"], value = function() return FP.Prices:Format(1200) end,
    page = "tt_disenchant", sample = "gear",
    desc = L["On gear that can be disenchanted: the best choice or what disenchanting is worth, on one line."] })
Tips:Describe("deDetail", { label = L["Disenchant Results"], style = "detail", page = "tt_disenchant", sample = "gear",
    desc = L["Each choice's value and every disenchant result with its chance."] })
