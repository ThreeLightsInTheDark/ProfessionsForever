-- Prices the Cheapest leveling route of every profession outside the game, at the auction and vendor prices
-- Auctionator saved, and shows what changing the rule for making parts would do to it. A development tool, not
-- packaged. The character is tools/route_env.lua's: new, nothing learned, nothing held.
--
-- The rule under test is in Core/Guide.lua's Guide:Price: a reagent that costs less to make than to buy, or has no
-- price, gets a step of its own. The tool loads that file with two switches added to its text (the file on disk is
-- not changed): a part step of more than `cap` crafts is not made; with `needPrice` a reagent with no price is
-- not made; with `raw` a reagent with no price is made only from reagents the profession can't itself make (bolts
-- from cloth, not Rugged Leather from Thick Leather), and with raw = "any" those reagents need no price either.
-- Each variant's route is set against today's.
--
-- Usage: luajit tools/route_prices.lua <path to Auctionator.lua in the account's SavedVariables> [skill line ID] [from]
--        [item IDs to leave without an auction price, with commas between, or 0 for none] [recipe ID:crafts ...]
--   Each "recipe ID:crafts" adds that many crafts of the recipe to the route, as Add Craft does in the game; the
--   route's steps are then listed and the variants of the parts rule are left out.
local root = (arg[0]:match("^(.*)/tools/[^/]*$") or ".")
local saved = arg[1] or error("give the path to Auctionator.lua (WTF/Account/<account>/SavedVariables)", 0)

---------------------------------------------------------------------------
-- Auctionator's saved prices: each realm's database is a list of CBOR strings, each a map of
-- item key = { m = the price, a, l, h = by day }. Item keys that are plain item IDs are kept.
---------------------------------------------------------------------------
local function Decode(s)
    local pos = 1
    local Item
    local function Length(info)
        if info < 24 then return info end
        local n = ({ [24] = 1, [25] = 2, [26] = 4, [27] = 8 })[info] or error("CBOR: length " .. info)
        local v = 0
        for i = 0, n - 1 do v = v * 256 + s:byte(pos + i) end
        pos = pos + n
        return v
    end
    function Item()
        local b = s:byte(pos)
        pos = pos + 1
        local major, info = math.floor(b / 32), b % 32
        if major == 0 then return Length(info) end
        if major == 1 then return -1 - Length(info) end
        if major == 2 or major == 3 then
            local n = Length(info)
            pos = pos + n
            return s:sub(pos - n, pos - 1)
        end
        if major == 4 then
            local t = {}
            for i = 1, Length(info) do t[i] = Item() end
            return t
        end
        if major == 5 then
            local t = {}
            for _ = 1, Length(info) do
                local k = Item()
                t[k] = Item()
            end
            return t
        end
        if major == 7 then
            if info == 20 then return false elseif info == 21 then return true elseif info == 22 or info == 23 then return nil end
            if info == 27 then
                local ffi = require("ffi")
                local buf = ffi.new("uint8_t[8]")
                for i = 0, 7 do buf[7 - i] = s:byte(pos + i) end
                pos = pos + 8
                return ffi.cast("double*", buf)[0]
            end
        end
        error(("CBOR: type %d/%d at %d"):format(major, info, pos - 1))
    end
    return Item()
end

local auction, vendor = {}, {}
do
    local env = {}
    local chunk = assert(loadfile(saved))
    setfenv(chunk, env)
    chunk()
    for realm, db in pairs(env.AUCTIONATOR_PRICE_DATABASE or {}) do
        if type(db) == "table" then
            local function Take(map)
                for key, entry in pairs(map) do
                    local id = type(key) == "string" and tonumber(key)
                    if id and type(entry) == "table" and type(entry.m) == "number" and entry.m > 0 then
                        auction[id] = math.min(auction[id] or math.huge, entry.m)
                    end
                end
            end
            local strings = 0
            for _, part in ipairs(db) do
                if type(part) == "string" then
                    strings = strings + 1
                    Take(Decode(part))
                end
            end
            if strings == 0 then Take(db) end
        end
    end
    for key, price in pairs(env.AUCTIONATOR_VENDOR_PRICE_CACHE or {}) do
        if tonumber(key) and type(price) == "number" and price > 0 then vendor[tonumber(key)] = price end
    end
end

for id in (arg[4] or ""):gmatch("%d+") do auction[tonumber(id)] = nil end

---------------------------------------------------------------------------
-- The addon outside the game
---------------------------------------------------------------------------
-- Stand-ins for the game's own functions Core/Prices.lua and the route's pricing call. No item has loaded, so
-- nothing is sold (the routes are Cheapest, which doesn't count sales).
_G.Auctionator = { API = { v1 = {
    GetAuctionPriceByItemID = function(_, itemID) return auction[itemID] end,
    GetVendorPriceByItemID = function(_, itemID) return vendor[itemID] end,
} } }
-- Core/Prices.lua keeps reagent prices until the next frame: Flush is that next frame.
local pending = {}
_G.C_Timer = { After = function(_, run) pending[#pending + 1] = run end }
local function Flush()
    local runs = pending
    pending = {}
    for _, run in ipairs(runs) do run() end
end
_G.C_Item = { GetItemInfo = function() end, RequestLoadItemDataByID = function() end }
-- The character knows the recipes a trainer teaches by the skill the route starts at (see Run).
local knows = {}
_G.IsPlayerSpell = function(id) return knows[id] or false end
_G.time = os.time
_G.wipe = function(t) for k in pairs(t) do t[k] = nil end end

local function Once(source, old, new)
    local at = source:find(old, 1, true)
    assert(at and not source:find(old, at + 1, true), "Core/Guide.lua changed: the tool's switch no longer fits")
    return source:sub(1, at - 1) .. new .. source:sub(at + #old)
end
local MAKER = "if short > 0 and not making[r.itemID] then maker, way = Maker(route, c, r.itemID, learned, Teach, s.from) end"
local PRICE = "local price, best, bestEach, bestWay = c.buy(itemID), nil, nil, nil"
local EACH = "local each = cost and cost / c.made(id)"
local function Patch(source)
    source = Once(source, MAKER, MAKER
        .. " if maker and FP.simPartCap and math.ceil(short / c.made(maker) - 1e-6) > FP.simPartCap then maker = nil end")
    source = Once(source, PRICE, PRICE .. " if FP.simNeedPrice and not price then return end")
    return Once(source, EACH, EACH .. " if FP.simRaw and not price then local raw = true"
        .. " for _, r in ipairs(FP.Uses:ReagentsOf(id)) do if LineMakers(route.skillLine)[r.itemID] then raw = false end end"
        .. " if not raw then each = nil elseif FP.simRaw == 'any' and not each then each = 0 end end")
end

local FP, NAMES, Name = dofile(root .. "/tools/route_env.lua")(root, function(FP, Load)
    FP.L = setmetatable({}, { __index = function(_, k) return k end })
    FP.CODE = { bad = "", dim = "" }
    FP.MAX_SKILL = 300
    FP.db = { useAuctionator = true, priceCrafted = true, priceAge = false, ownedFree = false, guidePlans = {},
        guideSkipped = {}, guideAdded = {}, guideCurrent = {} }
    function FP:RegisterEvent() end
    function FP:Changed() end
    Load("Data/Items.lua")
    Load("Core/Prices.lua")
    function FP.Prices:KeptHome() end -- Core/NeutralPrices.lua: no price is kept from before a neutral scan
    function FP.Recipes:OutputQuantity() return 1, 1 end
    FP.Alts.GetCharacterKey = function() return "sim" end
    FP.Chain = { Held = function() return 0 end }
    FP.Inv = { Owned = function() return 0, 0, 0, 0 end }
    _G.C_Item.GetItemCount = function() return 0 end
    FP.Waypoint.RecipeItemsOf = function() return {} end
    FP.Waypoint.RankBook = function() end
    FP.Waypoint.RankPrice = function() end
    -- Waypoints/WaypointVendors.lua needs the game; these are its vendor answers from the shipped vendors alone (no
    -- recordings of the character's own), for the Alliance character the routes are worked out for.
    Load("Data/VendorPrices.lua")
    local function NoLimit(v, key)
        if v.noLimit and v.noLimit:find(key, 1, true) then return true end
        if v.limited and v.limited:find(key, 1, true) then return false end
        if v.full and not (v.items or ""):find(key, 1, true) then return false end
        return (v.classicStock or ""):find(key, 1, true) ~= nil and not (v.classicLimited or ""):find(key, 1, true)
    end
    local unlimited, seenPrices = {}, {}
    function FP.Waypoint:SoldWithoutLimit(itemID)
        if unlimited[itemID] == nil then
            unlimited[itemID] = false
            local key = "," .. itemID .. ","
            for _, v in pairs(FP.NpcData.vendors) do
                if v.alliance and NoLimit(v, key) then unlimited[itemID] = true break end
            end
        end
        return unlimited[itemID]
    end
    function FP.Waypoint:VendorPrice(itemID)
        local price = seenPrices[itemID]
        if price == nil then
            price = false
            local key, find = "," .. itemID .. ",", "," .. itemID .. ":([%d.]+),"
            for _, v in pairs(FP.NpcData.vendors) do
                local copper = v.prices and tonumber(v.prices:match(find))
                if copper and not (price and price <= copper) and v.alliance and (FP.RecipeItems[itemID] or NoLimit(v, key)) then
                    price = copper
                end
            end
            seenPrices[itemID] = price
        end
        return price or nil
    end
    function FP.Waypoint:VendorServes(npcId)
        local v = FP.NpcData.vendors[npcId]
        return v ~= nil and v.alliance == true
    end
    -- A character with no discount anywhere: full prices.
    function FP.Waypoint:VendorShare() return 1 end
    function FP.Waypoint:ItemShare() return 1 end
end, Patch)

local itemNames = {}
for name, id in FP.ItemNames:gmatch("([^\n\t]+)\t(%d+)\t%d") do itemNames[tonumber(id)] = name end
local function ItemName(id) return itemNames[id] or ("item " .. id) end

local function Money(copper)
    return ("%.2fg"):format(copper / 10000)
end

---------------------------------------------------------------------------
-- The routes
---------------------------------------------------------------------------
-- A route's summary: cost, whether a reagent to pay for has no price, the part steps added for materials
-- ([recipe ID] = crafts), and the materials to bring ([item ID] = how many).
local function Run(skillLine, from, cap, needPrice, raw)
    FP.simPartCap, FP.simNeedPrice, FP.simRaw = cap, needPrice, raw
    for id in pairs(knows) do knows[id] = nil end
    for _, id in ipairs(FP.LineRecipes(skillLine)) do
        local skill = FP.Waypoint.HasTrainer(id) and (FP.Waypoint.TrainerLearn(id) or FP.RecipeYellow[id])
        if skill and skill <= from and from > 1 then knows[id] = true end
    end
    Flush()
    local route = FP.Guide:For({ skillLine = skillLine, rank = from, maxRank = 0, bonus = 0,
        known = function(id) return knows[id] or false end, hasSpec = function() return false end }, "cheapest", true)
    local r = { cost = route.cost, unpriced = route.unpriced, parts = {}, bring = {}, missing = {}, crafts = 0, steps = route.steps }
    for _, s in ipairs(route.steps) do
        if s.recipeID then r.crafts = r.crafts + s.count end
        if s.kind == "part" and s.extra and not s.tool then r.parts[s.recipeID] = (r.parts[s.recipeID] or 0) + s.count end
        for _, m in ipairs(s.mats or {}) do
            if m.buy > 0 and not FP.Prices:ReagentUnit(m.itemID) then r.missing[m.itemID] = (r.missing[m.itemID] or 0) + m.buy end
        end
    end
    for _, b in ipairs(route.brackets) do
        for _, e in ipairs(b.items) do r.bring[e.itemID] = (r.bring[e.itemID] or 0) + e.need end
    end
    return r
end

local function Sorted(t, name)
    local keys = {}
    for k in pairs(t) do keys[#keys + 1] = k end
    table.sort(keys, function(a, b) return name(a) < name(b) end)
    return keys
end

local VARIANTS = {
    { label = "cap 100", cap = 100 }, { label = "cap 200", cap = 200 }, { label = "cap 300", cap = 300 },
    { label = "cap 500", cap = 500 }, { label = "no price, not made", needPrice = true },
    { label = "no price, not made + cap 200", cap = 200, needPrice = true },
    { label = "no price, made from raw materials only", raw = true },
    { label = "no price, made from raw materials only, priced or not", raw = "any" },
}

-- The crafts the command line adds to the route ([recipe ID] = crafts), nil without any.
local ADDED
for i = 5, #arg do
    local id, crafts = arg[i]:match("^(%d+):(%d+)$")
    if id then
        ADDED = ADDED or {}
        ADDED[tonumber(id)] = tonumber(crafts)
    end
end
FP.db.guideAdded.sim = ADDED

local function Report(skillLine, from)
    local base = Run(skillLine, from)
    print(("== %s from %d: %s%s, %d crafts"):format(NAMES[skillLine] or skillLine, from, Money(base.cost),
        base.unpriced and " (some reagents have no price)" or "", base.crafts))
    local reagents, priced, seen = 0, 0, {}
    for _, id in ipairs(FP.LineRecipes(skillLine)) do
        for _, r in ipairs(FP.Uses:ReagentsOf(id)) do
            if not seen[r.itemID] then
                seen[r.itemID] = true
                reagents = reagents + 1
                if FP.Prices:BuyUnit(r.itemID) then priced = priced + 1 end
            end
        end
    end
    print(("   %d of the profession's %d reagents have a price to buy at"):format(priced, reagents))
    local ids = Sorted(base.parts, Name)
    if #ids == 0 then print("   makes no parts for their materials") end
    for _, id in ipairs(ids) do
        local item = FP.RecipeOutputs[id]
        print(("   part: %5d x %s%s"):format(base.parts[id], Name(id), FP.Prices:BuyUnit(item) and "" or "  [no price to buy at]"))
    end
    if ADDED then
        for _, s in ipairs(base.steps) do
            if s.recipeID then
                print(("   %3d - %3d %4d x %s%s  %s"):format(s.from, s.to, s.count, Name(s.recipeID),
                    s.added and "  (added)" or s.kind == "part" and "  (parts)" or "", s.cost and Money(s.cost) or "no price"))
            end
        end
    end
    for _, v in ipairs(ADDED and {} or VARIANTS) do
        local r = Run(skillLine, from, v.cap, v.needPrice, v.raw)
        local lines = {}
        for _, id in ipairs(Sorted(base.parts, Name)) do
            if (r.parts[id] or 0) ~= base.parts[id] then
                lines[#lines + 1] = ("      %s: %d -> %d crafts"):format(Name(id), base.parts[id], r.parts[id] or 0)
            end
        end
        for _, id in ipairs(Sorted(r.parts, Name)) do
            if not base.parts[id] then lines[#lines + 1] = ("      %s: 0 -> %d crafts"):format(Name(id), r.parts[id]) end
        end
        for _, id in ipairs(Sorted(r.bring, ItemName)) do
            if r.bring[id] ~= (base.bring[id] or 0) then
                lines[#lines + 1] = ("      bring %s: %d -> %d%s"):format(ItemName(id), base.bring[id] or 0, r.bring[id],
                    r.missing[id] and "  [no price]" or "")
            end
        end
        for _, id in ipairs(Sorted(base.bring, ItemName)) do
            if not r.bring[id] then lines[#lines + 1] = ("      bring %s: %d -> 0"):format(ItemName(id), base.bring[id]) end
        end
        if #lines == 0 and r.cost == base.cost then
            print(("   %s: no change"):format(v.label))
        else
            print(("   %s: %s (%+.2fg)%s, %d crafts"):format(v.label, Money(r.cost), (r.cost - base.cost) / 10000,
                r.unpriced and not base.unpriced and " (now has reagents with no price)" or "", r.crafts))
            for _, line in ipairs(lines) do print(line) end
        end
    end
    print("")
end

local count = 0
for _ in pairs(auction) do count = count + 1 end
print(("%d auction prices read"):format(count))
print("")
local only, from = tonumber(arg[2]), tonumber(arg[3]) or 1
local lines = {}
for line in pairs(NAMES) do lines[#lines + 1] = line end
table.sort(lines, function(a, b) return NAMES[a] < NAMES[b] end)
for _, line in ipairs(only and { only } or lines) do Report(line, from) end
