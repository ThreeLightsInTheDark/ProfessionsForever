local _, FP = ...
local L = FP.L
local W = FP.Waypoint
local Questie, Place, Spawns, Friendly = W.Questie, W.Place, W.Spawns, W.Friendly
local indexes = W.indexes

-- Vendors: who sells a recipe or an item, from the vendors you have opened, the shipped data and Questie; the
-- Sold By summaries, and waypoints to the nearest one.

local RECIPE_PREFIXES = W.RECIPE_PREFIXES

-- "Name (Area)", with the holiday the source is only there for: "Name (Area, Lunar Festival)". The Darkmoon Faire
-- isn't named again: its area already says so. A doubtful vendor (W.Doubtful) is marked and grayed:
-- "Name (Area, Not Seen in Stock)". A vendor that sells only after a quest (W.AfterQuest) names it:
-- "Name (Area, After Zapped Giants)". A rare spawn says so: "Name (Area, Rare Spawn)".
function W.Label(name, area, holiday, doubtful, quest, rare)
    local notes = {}
    notes[#notes + 1] = area
    notes[#notes + 1] = W.HolidayName(holiday)
    notes[#notes + 1] = rare and L["Rare Spawn"] or nil
    notes[#notes + 1] = quest and L["After %s"]:format(quest) or nil
    notes[#notes + 1] = doubtful and L["Not Seen in Stock"] or nil
    local text = notes[1] and ("%s (%s)"):format(name, table.concat(notes, ", ")) or name
    return doubtful and FP.UI.Hex(FP.UI.STATUS_COLORS.none) .. text .. "|r" or text
end
local Label = W.Label

local function RefreshUI() FP.UI:QueueRefresh() end

-- The quest (its name) a vendor wants done before it sells the recipe's item; nil for a vendor that sells to anyone.
function W.AfterQuest(recipeID, npcId)
    local gated = FP.RecipeVendorQuest[recipeID]
    return gated and gated[npcId]
end

---------------------------------------------------------------------------
-- Merchants you open are recorded with their stock; shipped data adds the rest.
---------------------------------------------------------------------------
local itemVendors, recipeVendors = {}, nil -- caches, cleared when a merchant is recorded
-- W:SoldWithoutLimit's, W:VendorPrice's and W:ItemShare's answers for every item, read from all vendors in one go
-- (StockIndex) and cleared with them, and when this character's discounts change:
-- { unlimited = { [item ID] = true }, prices = { [item ID] = { copper, share } }, shares = { [item ID] = share },
-- rank = the points in Bartering it was built with }.
local stockIndex
-- [recipe ID] = W.KnownRecipeVendors' list, and [recipe ID][npc id] = W.LimitedSupply's answer: the Skill Up Route and
-- Recipe Scout ask for every recipe of a profession. Cleared with the two above.
local knownVendors, limitedSupply = {}, {}

-- The Darkmoon Faire's merchants stand wherever the faire is, Mulgore or Elwynn Forest in turn, so the one position
-- an entry holds is right half the time. Both sites are offered instead, to either faction. The game's calendar lists
-- each site's faire as its own holiday (event).
local DARKMOON_NPCS = { [14828] = true, [14844] = true, [14845] = true, [14846] = true, [14847] = true, [14860] = true }
local DARKMOON_SITES = {
    { event = 264, uiMap = 1412, x = 0.374, y = 0.449 }, -- Mulgore
    { event = 263, uiMap = 1429, x = 0.412, y = 0.699 }, -- Elwynn Forest
}

-- [npc id] = the calendar holiday (event) the vendor is only there for. Smokywood Pastures' city vendors come for
-- the Feast of Winter Veil (141, as Forever's calendar lists it) with the Gingerbread Cookie and Egg Nog recipes.
local HOLIDAY_NPCS = { [13420] = 141, [13429] = 141, [13432] = 141, [13433] = 141, [13435] = 141 }

-- Vendors a source lists for the recipe that were reviewed as not selling it in Forever (FP.RecipeNotSold, from
-- tools/not_sold.tsv). The built-in sources no longer name them; this keeps Questie's vendors from naming them too.
-- Never listed, unless your own visit records the recipe in their stock.
local function NotSold(recipeID, npcId)
    local list = FP.RecipeNotSold[recipeID]
    return list ~= nil and list:find("," .. npcId .. ",", 1, true) ~= nil
end

local function Serves(id, v)
    return DARKMOON_NPCS[id] or W.Usable(v, "vendors", id)
end

-- Adds the vendor's spot to list: one, one per faire site, or one per place a rare spawn comes up in (W.NpcSpots).
-- `holiday` on a spot is the calendar holiday the vendor is only there for: the faire at that site, or a seasonal
-- vendor's. `rare` marks a rare spawn's: it may not be up, at that spot or at all.
local function AddSpots(list, id, v)
    local spots = W.NpcSpots("vendors", id)
    if DARKMOON_NPCS[id] then
        for _, site in ipairs(DARKMOON_SITES) do
            list[#list + 1] = { id = id, name = v.npc or "?", uiMap = site.uiMap, x = site.x, y = site.y,
                area = L["Darkmoon Faire"], holiday = site.event }
        end
    elseif spots then
        local rare = W.RareNpc("vendors", id)
        for _, s in ipairs(spots) do
            list[#list + 1] = { id = id, name = v.npc or "?", uiMap = s.uiMap, x = s.x, y = s.y,
                area = C_Map.GetMapInfo(s.uiMap).name, holiday = HOLIDAY_NPCS[id], rare = rare }
        end
    else
        list[#list + 1] = { id = id, name = v.npc or "?", uiMap = v.uiMap, x = v.x, y = v.y, area = v.zone,
            holiday = HOLIDAY_NPCS[id], rare = W.RareNpc("vendors", id) }
    end
end

-- Known vendors of your faction selling the recipe, by its ID: the ones recorded with its recipe item in their stock
-- (yours and other players' shipped ones), and the built-in sources. Treat the list as read-only: it is kept.
function W.KnownRecipeVendors(recipeID)
    if knownVendors[recipeID] then return knownVendors[recipeID] end
    if not recipeVendors then
        recipeVendors = {}
        for id, v in W.Known("vendors") do
            if v.items and Serves(id, v) then
                for item in v.items:gmatch("%d+") do
                    local recipe = FP.RecipeItems[tonumber(item)]
                    if recipe then
                        local list = recipeVendors[recipe]
                        if not list then list = {} recipeVendors[recipe] = list end
                        AddSpots(list, id, v)
                    end
                end
            end
        end
    end
    local out, seen, doubtful = {}, {}, {}
    for _, spot in ipairs(recipeVendors[recipeID] or {}) do
        seen[spot.id] = true
        out[#out + 1] = spot
    end
    for v in (W.SourceIds(recipeID, "VL") or ""):gmatch("%d+") do
        local id = tonumber(v)
        local vendor = not seen[id] and not NotSold(recipeID, id) and W.KnownEntry("vendors", id)
        if vendor and Serves(id, vendor) then
            if W.Doubtful(recipeID, id) then
                local first = #doubtful + 1
                AddSpots(doubtful, id, vendor)
                for i = first, #doubtful do doubtful[i].doubtful = true end
            else
                AddSpots(out, id, vendor)
            end
        end
    end
    for _, spot in ipairs(doubtful) do out[#out + 1] = spot end
    knownVendors[recipeID] = out
    return out
end

local function KnownItemVendors(itemID)
    local out, key = {}, "," .. itemID .. ","
    for id, v in W.Known("vendors") do
        if v.items and Serves(id, v) and v.items:find(key, 1, true) then AddSpots(out, id, v) end
    end
    return out
end

-- ",id,id," as a set, and back (nil for an empty one).
local function SupplySet(list)
    local set = {}
    for v in (list or ""):gmatch("%d+") do set[tonumber(v)] = true end
    return set
end

local function SupplyList(set)
    local ids = {}
    for id in pairs(set) do ids[#ids + 1] = id end
    table.sort(ids)
    return ids[1] and ("," .. table.concat(ids, ",") .. ",") or nil
end

-- The items that teach a recipe, by its ID (FP.RecipeItems turned around, built on first use).
local itemsOf
local function RecipeItemsOf(recipeID)
    if not itemsOf then
        itemsOf = {}
        for item, recipe in pairs(FP.RecipeItems) do
            itemsOf[recipe] = itemsOf[recipe] or {}
            tinsert(itemsOf[recipe], item)
        end
    end
    return itemsOf[recipeID] or {}
end

W.RecipeItemsOf = RecipeItemsOf

-- Whether the vendor's supply of the recipe is limited: as seen at the vendor (your recording or a shipped one), else
-- as 1.12's data has it. A vendor only Questie names has no recording.
local function IsLimited(recipeID, npcId)
    local entry = W.KnownEntry("vendors", npcId) or {}
    local seenLimited, seenNoLimit = SupplySet(entry.limited), SupplySet(entry.noLimit)
    local seen
    for _, item in ipairs(RecipeItemsOf(recipeID)) do
        if seenLimited[item] then return true end
        seen = seen or seenNoLimit[item]
    end
    if seen then return false end
    return ("," .. (W.SourceIds(recipeID, "L") or "") .. ","):find("," .. npcId .. ",", 1, true) ~= nil
end

function W.LimitedSupply(recipeID, npcId)
    local byNpc = limitedSupply[recipeID]
    if not byNpc then byNpc = {} limitedSupply[recipeID] = byNpc end
    if byNpc[npcId] == nil then byNpc[npcId] = IsLimited(recipeID, npcId) end
    return byNpc[npcId]
end

-- Whether a vendor the built-in data or Questie lists for the recipe may no longer sell it: it was recorded in
-- Forever (by you or in the shipped data) without the recipe item in its stock, and the item isn't a limited supply
-- there, which a visit can find sold out. Still listed, as the recording may have missed it (an item shown only to
-- some players), but marked, after the others, and not picked for a waypoint while another vendor is known.
function W.Doubtful(recipeID, npcId)
    local entry = W.KnownEntry("vendors", npcId)
    -- A stock only ever seen through the window's class filter (entry.partial) says nothing about what is missing.
    if not (entry and entry.ver and entry.items) or entry.partial then return false end
    for _, item in ipairs(RecipeItemsOf(recipeID)) do
        if entry.items:find("," .. item .. ",", 1, true) then return false end
    end
    return not W.LimitedSupply(recipeID, npcId)
end

-- A vendor of your faction that always has the recipe's item, for the leveling route to count on: not one with a
-- limited supply of it, not one seen without it, not one that wants a quest done first, not a rare spawn, and not a
-- holiday's vendor while the holiday is off. Nil when none.
local function Steady(recipeID, spot)
    return not spot.doubtful and not spot.rare and not DARKMOON_NPCS[spot.id] and not (spot.holiday and not W.HolidayOn(spot.holiday))
        and not W.LimitedSupply(recipeID, spot.id) and not W.AfterQuest(recipeID, spot.id)
end

function W.SteadyVendor(recipeID)
    for _, spot in ipairs(W.KnownRecipeVendors(recipeID)) do
        if Steady(recipeID, spot) then return spot end
    end
end

-- [npc id] = { recipe item IDs } the shipped sources name that vendor for, built on the first vendor visit.
local creditedItems

local function CreditedItems(npcId)
    if not creditedItems then
        creditedItems = {}
        for recipeID in pairs(FP.RecipeSources) do
            for v in (W.SourceIds(recipeID, "VL") or ""):gmatch("%d+") do
                local id = tonumber(v)
                creditedItems[id] = creditedItems[id] or {}
                for _, item in ipairs(RecipeItemsOf(recipeID)) do creditedItems[id][item] = true end
            end
        end
    end
    return creditedItems[npcId] or {}
end

-- entry.absent is ",item:day:day,item:day,": for each recipe item a source names the vendor for, the days (YYYYMMDD,
-- the newest few) its whole stock was seen without it. One visit can find a limited supply sold out; several days
-- say more. tools/coverage_report.lua counts them, and a person decides what goes into tools/not_sold.tsv.
local ABSENT_DAYS = 5

local function AbsentDays(list)
    local out = {}
    for part in (list or ""):gmatch("[^,]+") do
        local days = {}
        for day in part:gmatch(":(%d+)") do days[#days + 1] = tonumber(day) end
        out[tonumber(part:match("^%d+"))] = days
    end
    return out
end

local function AbsentList(byItem)
    local parts = {}
    for item, days in pairs(byItem) do
        table.sort(days)
        while #days > ABSENT_DAYS do table.remove(days, 1) end
        parts[#parts + 1] = item .. ":" .. table.concat(days, ":")
    end
    table.sort(parts)
    return parts[1] and ("," .. table.concat(parts, ",") .. ",") or nil
end

---------------------------------------------------------------------------
-- Discounts: what this character pays of a vendor's full price. Seen in Forever on 2026-12-23: a vendor takes 10% off
-- from Honored with its reputation up, and no more at Revered or Exalted; Bartering, a node of the Legacy professions
-- talent tree (two points), takes 5% off a point at every vendor. The price in a vendor's window has them in it, and
-- the game rounds a stack's discounted price up to the next copper. With both, the two multiply (19% off with two
-- points, not 20%): seen the same day at one Stormwind vendor, where all 27 prices fit. A price seen with both that
-- this doesn't explain is kept in vendorOdd.
---------------------------------------------------------------------------
local BARTERING_NODE, BARTERING_OFF = 110286, 5
W.BARTERING_SPELL, W.BARTERING_OFF = 1225459, BARTERING_OFF -- the talent's spell, for its name
local HONORED, HONORED_OFF = 6, 10
local bartering -- nil until the talent config can be read

-- This character's points in Bartering, 0 to 2. Kept on the character's record too (bartering, nil with none), for
-- the hint that another character of yours pays less at vendors (Shop:BarterHint).
function W:Bartering()
    if bartering then return bartering end
    local configID = C_Traits.GetConfigIDByTreeID(Constants.LegacyConsts.LEGACY_TREE_PROFESSIONS_ID)
    if not configID then return 0 end -- not loaded yet; ask again next time
    local info = C_Traits.GetNodeInfo(configID, BARTERING_NODE)
    bartering = info and tonumber(info.activeRank or info.currentRank) or 0
    local rec = FP.Alts:Current()
    if rec then rec.bartering = bartering > 0 and bartering or nil end
    return bartering
end

-- Whether this character has the vendor's reputation discount. A vendor with a known reputation (FP.VendorFactions,
-- Data/VendorFactions.lua) goes by the standing now; any other by the standing it had when this character last
-- opened its window (chardb.vendorHonored).
local function Honored(npcId)
    local faction = FP.VendorFactions[npcId]
    if not faction then return FP.chardb.vendorHonored[npcId] == true end
    local data = C_Reputation.GetFactionDataByID(faction) -- nil until this character has met the faction
    return data ~= nil and data.reaction >= HONORED
end

-- What is paid of a full price with `rank` points in Bartering and with or without the reputation discount, as a
-- whole number over 10000: 8550 is 85.5%.
local function ShareOf(rank, honored)
    return (100 - BARTERING_OFF * rank) * (honored and 100 - HONORED_OFF or 100)
end

-- The share of its full prices this character pays at a vendor, 0.81 to 1; without `npcId`, at a vendor it has no
-- reputation discount with.
function W:VendorShare(npcId)
    return ShareOf(self:Bartering(), npcId ~= nil and Honored(npcId)) / 10000
end

-- A stack's full price in copper, from the `charged` one in the window of a vendor this character pays `share`
-- (over 10000) of the full price at. With the full price the addon ships for the item (`known`, for the stack),
-- when that explains the charged one; else the highest full price that does: discounted prices are rounded up, so
-- one copper less can give the same. Nil for a price seen with both discounts on that the shipped price doesn't
-- explain: the two were seen together at one vendor only, so nothing is calculated from such a price.
local function FullPrice(charged, share, known, both)
    if share == 10000 then return charged end
    if known and math.ceil(known * share / 10000) == charged then return known end
    if both then return end
    return math.floor(charged * 10000 / share)
end

local function DiscountsChanged()
    bartering, stockIndex = nil, nil
    W:Bartering() -- the character's record follows its talents
end
FP:RegisterEvent("TRAIT_CONFIG_UPDATED", DiscountsChanged)
FP:RegisterEvent("TRAIT_NODE_CHANGED", DiscountsChanged)
FP:RegisterEvent("UPDATE_FACTION", DiscountsChanged)

-- Visits: what a vendor whose reputation isn't known (it has none, or it is missing from Data/VendorFactions.lua)
-- showed this character, kept without a word in db.vendorVisits to learn the vendor's reputation and what the
-- discounts do to its prices: the character's standing with it, its points in Bartering, every reputation it has at
-- that same standing (one of them is the vendor's, unless the vendor has none) and what each item sold for money
-- alone cost, as "item ID:copper for the stack:stack size". One entry per vendor, character, standing and points: a
-- visit after a talent point or a new standing is kept beside the earlier one. The factions found go into
-- tools/vendor_factions.tsv by hand.
local LAST_FACTION = 4000 -- faction IDs are asked one by one up to here (the client's highest is 2827)

function W.LogVendorVisit(npcId)
    local reaction, rank = UnitReaction("npc", "player") or 0, W:Bartering()
    local factions = {}
    for factionID = 1, LAST_FACTION do
        local data = C_Reputation.GetFactionDataByID(factionID)
        if data and data.reaction == reaction and not data.isHeader then
            factions[#factions + 1] = factionID .. " " .. data.name
        end
    end
    local prices = {}
    for i = 1, GetMerchantNumItems() do
        local itemID, info = GetMerchantItemID(i), C_MerchantFrame.GetItemInfo(i)
        if itemID and info.price > 0 and not info.hasExtendedCost and not info.currencyID then
            prices[#prices + 1] = ("%d:%d:%d"):format(itemID, info.price, info.stackCount or 1)
        end
    end
    local character = FP.Alts:GetCharacterKey()
    FP.db.vendorVisits[("%d %s %d %d"):format(npcId, tostring(character), reaction, rank)] = {
        npc = npcId, name = UnitName("npc"), character = character, seen = date("%Y-%m-%d %H:%M"), reaction = reaction,
        bartering = rank, factions = table.concat(factions, ", "), prices = table.concat(prices, ","),
    }
end

-- Stock is stored as ",itemID,itemID," to keep the saved file small and searchable. The recipes a vendor sells are
-- read from it: a recipe item is in the stock like any other.
local function RememberVendor()
    if FP.NotVendors[W.NpcID()] then return end -- one a player put down
    local entry, npcId = W.Remember("vendors")
    if not entry then return end
    if not FP.VendorFactions[npcId] then W.LogVendorVisit(npcId) end
    -- The window can be filtered by class, which hides items: only an unfiltered one shows the whole stock.
    local whole = GetMerchantFilter() == LE_LOOT_FILTER_ALL
    if whole then entry.full, entry.partial = true, nil elseif not entry.full then entry.partial = true end
    -- The recipe items and reagents seen with a limited supply and with none: Forever's vendors don't always follow
    -- 1.12's (its fishing suppliers sell raw fish, in a limited supply).
    local limited, noLimit = SupplySet(entry.limited), SupplySet(entry.noLimit)
    -- The vendor's full price for one of each in copper, as ",item ID:copper,": this character's discounts are taken
    -- back out (FullPrice), and a sold-out item keeps the price of an earlier visit. Items paid for with anything
    -- but money have none.
    local reaction = UnitReaction("npc", "player") or 0
    local honored, rank = reaction >= HONORED, W:Bartering()
    local share, both = ShareOf(rank, honored), honored and rank > 0
    if not FP.VendorFactions[npcId] then FP.chardb.vendorHonored[npcId] = honored or nil end
    local prices = {}
    for id, copper in (entry.fullPrices or ""):gmatch("(%d+):([%d.]+)") do prices[tonumber(id)] = copper end
    local ids = {}
    for i = 1, GetMerchantNumItems() do
        local id = GetMerchantItemID(i)
        if id then ids[#ids + 1] = id end
        if id and (FP.RecipeItems[id] or FP.Uses.IsReagent(id)) then
            local info = C_MerchantFrame.GetItemInfo(i)
            local scarce = info.numAvailable >= 0
            limited[id], noLimit[id] = scarce or nil, not scarce or nil
            if info.price > 0 and not info.hasExtendedCost and not info.currencyID then
                local stack = math.max(1, info.stackCount or 1)
                local seen = FP.VendorSeen[id]
                local known = seen and seen[2] == npcId and seen[1] or FP.VendorPrices[id]
                local full = FullPrice(info.price, share, known and math.floor(known * stack + 0.5), both)
                if full then
                    prices[id] = ("%.4f"):format(full / stack):gsub("%.?0+$", "")
                else
                    prices[id] = nil
                    FP.db.vendorOdd[npcId .. ":" .. id] = ("%d:%d:%d:%d:%d"):format(info.price, stack, rank, reaction, entry.build)
                end
            end
        end
    end
    entry.limited, entry.noLimit = SupplyList(limited), SupplyList(noLimit)
    local priced = {}
    for id, copper in pairs(prices) do priced[#priced + 1] = id .. ":" .. copper end
    table.sort(priced)
    entry.fullPrices = priced[1] and ("," .. table.concat(priced, ",") .. ",") or nil
    if whole then
        local absent, today = AbsentDays(entry.absent), tonumber(date("%Y%m%d"))
        for _, id in ipairs(ids) do absent[id] = nil end -- in stock now
        for item in pairs(CreditedItems(npcId)) do
            if not tContains(ids, item) then
                absent[item] = absent[item] or {}
                if not tContains(absent[item], today) then table.insert(absent[item], today) end
            end
        end
        entry.absent = AbsentList(absent)
    end
    -- Combined with what earlier visits saw: sold-out limited-supply items drop off the list, and are far more
    -- common than items a patch removes.
    for v in (entry.items or ""):gmatch("%d+") do
        if not tContains(ids, tonumber(v)) then ids[#ids + 1] = tonumber(v) end
    end
    entry.items = "," .. table.concat(ids, ",") .. ","
    wipe(itemVendors)
    stockIndex = nil
    wipe(knownVendors)
    wipe(limitedSupply)
    recipeVendors = nil
end
FP:RegisterEvent("MERCHANT_SHOW", RememberVendor)

---------------------------------------------------------------------------
-- Vendors for a recipe
---------------------------------------------------------------------------
-- Friendly vendor NPC ids Questie lists as selling the recipe item, the doubtful ones (W.Doubtful) last and the ones
-- confirmed not to sell it left out; the item index must be ready.
local function VendorsForRecipe(db, recipeName, recipeID)
    local items = indexes.item.map
    local out, doubtful, seen = {}, {}, {}
    for _, prefix in ipairs(RECIPE_PREFIXES) do
        for _, itemId in ipairs(items[prefix .. ": " .. recipeName] or {}) do
            for _, npcId in ipairs(db.QueryItemSingle(itemId, "vendors") or {}) do
                if not seen[npcId] and Friendly(db, npcId) and not NotSold(recipeID, npcId) and not FP.NotVendors[npcId] and not FP.VendorNotInGame(npcId) then
                    seen[npcId] = true
                    local list = W.Doubtful(recipeID, npcId) and doubtful or out
                    list[#list + 1] = npcId
                end
            end
        end
    end
    for _, npcId in ipairs(doubtful) do out[#out + 1] = npcId end
    return out
end

local function CleanSource(text)
    return (text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|n", "\n"))
end

-- Every spot where a vendor sells the recipe, nearest first (W.SortNearest): the known vendors (W.KnownRecipeVendors),
-- then, once Questie's item index is ready, its vendors that aren't known, one spot per area each spawns in. A new list
-- each call, as the order follows the player.
local function RecipeVendorSpots(recipeID, recipeName, db, zoneDB)
    local spots, have = {}, {}
    for _, spot in ipairs(W.KnownRecipeVendors(recipeID)) do
        spots[#spots + 1] = spot
        have[spot.id] = true
    end
    if db and indexes.item and indexes.item.map then
        for _, npcId in ipairs(VendorsForRecipe(db, recipeName, recipeID)) do
            if not have[npcId] then
                local name, doubt = db.QueryNPCSingle(npcId, "name"), W.Doubtful(recipeID, npcId)
                for _, spot in ipairs(Spawns(db, zoneDB, npcId)) do
                    spot.id, spot.name, spot.holiday, spot.doubtful = npcId, name, HOLIDAY_NPCS[npcId], doubt
                    spot.questie = true -- only Questie names it
                    spots[#spots + 1] = spot
                end
            end
        end
    end
    return W.SortNearest(spots)
end

-- Every spot where a vendor sells the recipe, nearest first (RecipeVendorSpots: the known vendors and Questie's).
-- Second return is true while Questie's item index is still building; the windows are drawn again once it is.
function W:VendorSpots(recipeID)
    local e = FP.Recipes.byID[recipeID]
    local recipeName = e and e.name or C_Spell.GetSpellName(recipeID) -- a recipe of a profession that isn't open
    local db, zoneDB = Questie()
    local loading = false
    if db then
        local st = indexes.item
        if not (st and st.map) then
            loading = true
            if not (st and st.building) then W.Index("item", db, RefreshUI) end
        end
    end
    return RecipeVendorSpots(recipeID, recipeName, db, zoneDB), loading
end

-- Whether any vendor is listed for the recipe: the same ones its Sources list names. The known ones are asked first,
-- as their list is kept.
function W:SellsRecipe(recipeID)
    return W.KnownRecipeVendors(recipeID)[1] ~= nil or self:VendorSpots(recipeID)[1] ~= nil
end

local MAX_SUMMARY = 3

-- One-line vendor summary for tooltips and the recipe detail: the nearest three, the doubtful ones last, and how many
-- more. Second return is true while Questie's item index is still building.
function W:Summary(recipeID)
    local spots, loading = self:VendorSpots(recipeID)
    local sure, doubtful, seen = {}, {}, {}
    for _, spot in ipairs(spots) do
        local name = spot.name or "?"
        if not seen[name] then
            seen[name] = true
            local list = spot.doubtful and doubtful or sure
            list[#list + 1] = Label(name, spot.area, spot.holiday, spot.doubtful, W.AfterQuest(recipeID, spot.id), spot.rare)
        end
    end
    local parts = {}
    for _, list in ipairs({ sure, doubtful }) do
        for _, label in ipairs(list) do
            if #parts < MAX_SUMMARY then parts[#parts + 1] = label end
        end
    end
    local more = #sure + #doubtful - #parts
    if more > 0 then parts[#parts + 1] = L["+%d more"]:format(more) end
    return #parts > 0 and table.concat(parts, ", ") or nil, loading
end

-- spot is a vendor spot (area) or a trainer entry (zone).
local function SetWaypoint(spot, who, recipeName)
    local where = W.Where(who or "?", spot.area or spot.zone)
    if not Place(spot.uiMap, spot.x, spot.y, ("%s (%s)"):format(where, recipeName), W.NpcOf(spot)) then return end
    FP:Print(L["Waypoint set: %s"]:format(where))
end

-- Waypoint to one given source of a recipe: a vendor spot or a trainer entry. A rare spawn vendor comes up in one
-- of several places: asked again, the next of them, nearest first (W.PlaceNext).
function W:ForSpot(spot, who, recipeName)
    if not self:CheckNav() then return end
    local places = spot.rare and W.NpcSpots("vendors", spot.id)
    if not (places and #places > 1) then return SetWaypoint(spot, who, recipeName) end
    local cands = {}
    for _, s in ipairs(places) do
        cands[#cands + 1] = { id = spot.id, name = who or spot.name, uiMap = s.uiMap, x = s.x, y = s.y,
            area = C_Map.GetMapInfo(s.uiMap).name }
    end
    W.PlaceNext("spot:" .. spot.id, W.SortNearest(cands), function(where) return ("%s (%s)"):format(where, recipeName) end)
end

-- Waypoint to a vendor of the recipe among `vendors` (RecipeVendorSpots; the known ones when not given), nearest
-- first, the doubtful ones after the others; else to a giver of a quest that rewards it; else to a creature or
-- object that drops it (for one in a dungeon, the dungeon's entrance). Asked again, the next one (W.PlaceNext).
local function GoToKnownVendor(e, vendors)
    local Title = function(where) return ("%s (%s)"):format(where, e.name) end
    local sure, doubtful = {}, {}
    for _, s in ipairs(W.Nearest(vendors or W.KnownRecipeVendors(e.id))) do
        local list = s.doubtful and doubtful or sure
        list[#list + 1] = s
    end
    for _, s in ipairs(doubtful) do sure[#sure + 1] = s end
    for _, list in ipairs({ sure, W.Nearest(W:QuestsFor(e.id)), W.Nearest(W:DropTargets(e.id)) }) do
        if #list > 0 then
            W.PlaceNext("recipe:" .. e.id, list, Title)
            return true
        end
    end
    return false
end

-- Waypoint to whoever teaches or sells the recipe: a trainer first (the ones that train you now, nearest first),
-- then a vendor. Any recipe, whatever profession is open. With `steady` only the vendors that always have it count
-- (W.SteadyVendor), as the Skill Up Route counts on them, and nothing else is fallen back on. Asked again while the
-- waypoint stands, it goes to the next one (W.PlaceNext), or with `stay` to the same trainer again.
function W:ForRecipe(recipeID, steady, stay)
    if not self:CheckNav() then return end
    local known = FP.Recipes.byID[recipeID]
    local e = { id = recipeID, name = known and known.name or C_Spell.GetSpellName(recipeID) or "?" }
    if FP.RecipeHidden(recipeID) then return FP:Print(L["%s: nobody has found what it makes yet, so there is nowhere to send you."]:format(e.name)) end
    if FP.RecipeNotInGame(recipeID) then return FP:Print(L["%s: the vendor that sells it is not in the game yet, so there is nowhere to send you."]:format(e.name)) end
    W.WantRecipe(recipeID) -- the waypoint this places is the recipe's (W:ActiveRecipe)
    local Title = function(where) return ("%s (%s)"):format(where, e.name) end

    local trainers = self:TrainersFor(recipeID)
    if #trainers > 0 then return W.PlaceNext("recipe:" .. recipeID, trainers, Title, nil, stay) end

    if steady then
        local vendors = {}
        for _, spot in ipairs(W.Nearest(W.KnownRecipeVendors(recipeID))) do
            if Steady(recipeID, spot) then vendors[#vendors + 1] = spot end
        end
        if #vendors > 0 then return W.PlaceNext("recipe:" .. recipeID, vendors, Title) end
        return FP:Print(L["No known location for %s."]:format(e.name))
    end

    local db, zoneDB = Questie()
    if not db then
        if GoToKnownVendor(e) then return end
        return FP:Print(L["No known vendor for %s. Questie can find more."]:format(e.name))
    end

    W.Search("item", db, function()
        if GoToKnownVendor(e, RecipeVendorSpots(recipeID, e.name, db, zoneDB)) then return end
        -- No vendor known anywhere: the game's source text, when the client gives one, may name one.
        local raw = C_TradeSkillUI.GetRecipeSourceText(recipeID)
        local vendorName = raw and raw ~= "" and CleanSource(raw):match("[Vv]endor:%s*([^\n]+)")
        if not vendorName then return FP:Print(L["Questie knows no vendor for %s."]:format(e.name)) end
        vendorName = strtrim(vendorName)
        W.SearchNpc(db, vendorName, function(ids)
            local spot = ids[1] and Spawns(db, zoneDB, ids[1])[1]
            if spot then
                spot.id = ids[1]
                return SetWaypoint(spot, vendorName, e.name)
            end
            FP:Print(L["No known location for %s."]:format(vendorName))
        end)
    end)
end

-- The waypoint to a recipe's trainer that nobody clicked for (the Skill Up Route's queue buttons): nothing, and no
-- word, without a navigator or a known trainer, and asked again it stays on the trainer it is on.
function W:ToTrainerOf(recipeID)
    if not self:NavAvailable() or #self:TrainersFor(recipeID) == 0 then return end
    self:ForRecipe(recipeID, true, true)
end

---------------------------------------------------------------------------
-- Vendors for a reagent: known vendors plus whoever Questie lists as selling the item.
---------------------------------------------------------------------------
-- Whether a vendor Questie names for a reagent was recorded in Forever (by you or in the shipped data) with a stock
-- that lacks it: Questie's 1.12 stock no longer applies. The window's class filter hides no reagent, so a stock seen
-- through it counts too. A limited supply there in 1.12 may only have been sold out, so that one stays.
local function SeenWithout(npcId, key)
    local entry = W.KnownEntry("vendors", npcId)
    if not (entry and entry.ver and entry.items) or entry.items:find(key, 1, true) then return false end
    local base = FP.NpcData.vendors[npcId] or entry
    return not ((entry.limited or "") .. (base.classicLimited or "")):find(key, 1, true)
end

local function VendorSpots(itemID)
    if itemVendors[itemID] then return itemVendors[itemID] end
    local spots, have, key = KnownItemVendors(itemID), {}, "," .. itemID .. ","
    for _, s in ipairs(spots) do have[s.id] = true end
    local db, zoneDB = Questie()
    if db then
        -- Recorded and shipped vendors win over Questie's spawn for the same NPC.
        for _, npcId in ipairs(db.QueryItemSingle(itemID, "vendors") or {}) do
            if not have[npcId] and Friendly(db, npcId) and not FP.NotVendors[npcId] and not FP.VendorNotInGame(npcId) and not SeenWithout(npcId, key) then
                local name = db.QueryNPCSingle(npcId, "name")
                for _, spot in ipairs(Spawns(db, zoneDB, npcId)) do
                    spot.id, spot.name = npcId, name
                    spots[#spots + 1] = spot
                end
            end
        end
    end
    if db or not _G.QuestieLoader then itemVendors[itemID] = spots end -- Questie may still be starting up
    return spots
end

-- Whether a known vendor that serves you sells the item without a limit, for Have Main Materials: only such a reagent
-- (spices, thread, flux) can always be bought. What a vendor was seen to do in Forever wins; with no recording of it,
-- its 1.12 stock says (data.classicStock, WaypointRecord.lua). A limited supply, or a vendor only Questie or an
-- Auctionator price knows of, doesn't count.
local function NoLimit(id, v, key)
    if v.noLimit and v.noLimit:find(key, 1, true) then return true end
    if v.limited and v.limited:find(key, 1, true) then return false end
    -- A whole stock seen in Forever without it: 1.12's no longer applies.
    if v.full and not (v.items or ""):find(key, 1, true) then return false end
    local base = FP.NpcData.vendors[id] or v
    return (base.classicStock or ""):find(key, 1, true) ~= nil and not (base.classicLimited or ""):find(key, 1, true)
end

-- Every vendor's stock is read once for all items: pricing a window of recipes asks about hundreds of them.
-- Built again when the character's points in Bartering are not the ones it was built with: at login the talents
-- load after the first prices are asked for, and no event says when.
local function StockIndex()
    local rank = W:Bartering()
    if stockIndex and stockIndex.rank == rank then return stockIndex end
    local unlimited, prices, shares = {}, {}, {}
    for id, v in W.Known("vendors") do
        if Serves(id, v) then
            local share = W:VendorShare(id)
            local open = {} -- the items this vendor sells without a limit
            local base = FP.NpcData.vendors[id] or v
            for _, list in ipairs({ v.noLimit or "", base.classicStock or "" }) do
                for item in list:gmatch("%d+") do
                    local itemID = tonumber(item)
                    if not open[itemID] and NoLimit(id, v, "," .. item .. ",") then
                        open[itemID] = true
                        unlimited[itemID] = true
                    end
                end
            end
            -- The lowest share among the vendors that always have the item: a reagent sold without a limit, or a
            -- recipe item or a tool (FP.ToolPrice) in the stock.
            for item in (v.items or ""):gmatch("%d+") do
                local itemID = tonumber(item)
                if (FP.RecipeItems[itemID] or open[itemID] or FP.ToolPrice[itemID])
                    and not (shares[itemID] and shares[itemID] <= share) then
                    shares[itemID] = share
                end
            end
            for itemID in pairs(open) do
                if not (shares[itemID] and shares[itemID] <= share) then shares[itemID] = share end
            end
            for item, copper in (v.fullPrices or ""):gmatch("(%d+):([%d.]+)") do
                local itemID, full = tonumber(item), tonumber(copper)
                local price = full and { full * share, share }
                if price and not (prices[itemID] and prices[itemID][1] <= price[1])
                    and (FP.RecipeItems[itemID] or open[itemID]) then
                    prices[itemID] = price
                end
            end
        end
    end
    stockIndex = { unlimited = unlimited, prices = prices, shares = shares, rank = rank }
    return stockIndex
end

function W:SoldWithoutLimit(itemID)
    return StockIndex().unlimited[itemID] == true
end

-- What one of the item costs this character in copper, from the full prices seen in vendors' windows: the lowest among
-- the vendors that serve you, each with its discount for this character, and the share of the full price that is
-- (1 with no discount). A reagent's only counts where it is sold without a limit; a recipe item's counts either way.
-- Nil when none was seen.
function W:VendorPrice(itemID)
    local price = StockIndex().prices[itemID]
    if price then return price[1], price[2] end
end

-- The share of the item's full price this character pays at the vendor that asks it the least, among the known
-- vendors that serve you and always have it; with none known, at a vendor it has no reputation discount with.
function W:ItemShare(itemID)
    return StockIndex().shares[itemID] or self:VendorShare()
end

-- Whether the vendor is known and serves your faction.
function W:VendorServes(npcId)
    local v = W.KnownEntry("vendors", npcId)
    return v ~= nil and Serves(npcId, v) and true or false
end

-- Waypoint to a vendor of the item, nearest first; asked again while it stands, the next one (W.PlaceNext).
-- Only offered when a navigator is usable and a vendor with a location is known.
function W:VendorNavAvailable(itemID)
    return self:NavAvailable() and #VendorSpots(itemID) > 0
end

-- The vendors that sell the item, nearest first, as rows for a tooltip's source list (UI.AddSourceRows): { name,
-- notes = { area } }, a vendor that stands in two places once.
function W:VendorRows(itemID)
    local rows, seen = {}, {}
    for _, s in ipairs(VendorSpots(itemID)) do
        if not seen[s.id] then
            seen[s.id] = true
            rows[#rows + 1] = { name = s.name, notes = { s.area } }
        end
    end
    return rows
end

function W:NearestVendor(itemID)
    if not self:VendorNavAvailable(itemID) then return end
    local item = C_Item.GetItemNameByID(itemID) or "?"
    W.PlaceNext("item:" .. itemID, W.Nearest(VendorSpots(itemID)), function(where) return ("%s (%s)"):format(where, item) end, item)
end
