-- Says how much of the trainer and recipe vendor data has been confirmed in WoW: Forever, and which trainers or
-- vendors to open next. The data starts from 1.12's and from open databases, which are wrong in places; a trainer's
-- or vendor's window in game is the only place Forever's own list shows (tools/merge_npcs.lua and tools/gen_npcs.py
-- carry what players record into the Data files).
--
-- Usage: luajit tools/coverage_report.lua [options] [SavedVariables/ProfessionsForever.lua ...]
--   A saved variables file adds what that player recorded and has not merged yet, so the report is current without
--   running tools/merge_npcs.lua first. The files are only read.
--   --profession <name or skill line ID>   one profession (Engineering, 202)
--   --faction <alliance|horde>             only trainers that side can use
--   --recipes                              also list each recipe that is not confirmed
--   --vendors                              the vendors that sell recipe items, in place of the trainers
--
-- A trainer is "done" once its whole list was seen (all three filters on); "opened" when it was seen with a filter
-- hiding something, or before that was recorded: open it again. A recipe's trainer is "confirmed" when a player saw
-- that trainer teach it, and "claimed" while only 1.12's data or ForeverTDB says so.
-- With --vendors: a vendor is "visited" once a player recorded its stock in Forever. A vendor's window hides nothing,
-- so one visit shows everything it sells, but for a limited supply that is sold out. A recipe the data names the
-- vendor for is "confirmed" when its recipe item was seen in the stock, "not in stock" when a visit did not show it
-- and its supply there is not limited (the addon marks those Not Seen in Stock), "maybe sold out" when it is limited,
-- and "to check" while nobody has visited or the stock was only seen through the window's class filter. "New" counts
-- recipe items seen in the stock that no source names. With --recipes, "seen N days" is on how many days the vendor's
-- whole stock was seen without the item: what to go by before adding a line to tools/not_sold.tsv.
-- Recipe names come from the newest SpellName.csv that tools/gen_recipes.py cached; without one, spell IDs show.
local root = (arg[0]:match("^(.*)/tools/[^/]*$") or ".")
local NAMES = { [129] = "First Aid", [164] = "Blacksmithing", [165] = "Leatherworking", [171] = "Alchemy", [182] = "Herbalism",
    [185] = "Cooking", [186] = "Mining", [197] = "Tailoring", [202] = "Engineering", [333] = "Enchanting", [356] = "Fishing",
    [393] = "Skinning" }

local only, faction, listRecipes, vendorMode, files = nil, nil, false, false, {}
do
    local i = 1
    while arg[i] do
        if arg[i] == "--profession" then i = i + 1 only = arg[i]
        elseif arg[i] == "--faction" then i = i + 1 faction = arg[i]
        elseif arg[i] == "--recipes" then listRecipes = true
        elseif arg[i] == "--vendors" then vendorMode = true
        else files[#files + 1] = arg[i] end
        i = i + 1
    end
end
if faction and faction ~= "alliance" and faction ~= "horde" then error("--faction takes alliance or horde", 0) end
if only then
    local wanted = only
    only = nil
    for line, name in pairs(NAMES) do
        if tostring(line) == wanted or name:lower() == wanted:lower() then only = line end
    end
    if not only then error("no profession \"" .. wanted .. "\"", 0) end
end

local FP = {}
for _, path in ipairs({ "Data/Recipes.lua", "Data/RecipeSources.lua", "Data/ClassicNpcs.lua", "Data/Npcs.lua" }) do
    local chunk, err = loadfile(root .. "/" .. path)
    if not chunk then error(err, 0) end
    chunk("ProfessionsForever", FP)
end

-- Players' files are run in an empty environment, as tools/merge_npcs.lua does: they can only hand over plain data.
local players = {}
for _, path in ipairs(files) do
    local chunk, err = loadfile(path)
    if not chunk then error(err, 0) end
    local env = {}
    setfenv(chunk, env)
    local ok, runErr = pcall(chunk)
    if not ok then error(path .. ": " .. tostring(runErr), 0) end
    if type(env.ProfessionsForeverDB) ~= "table" then error(path .. ": no ProfessionsForeverDB in this file", 0) end
    players[#players + 1] = env.ProfessionsForeverDB
end

local spellNames = {}
do
    local list = io.popen('ls -d "' .. (os.getenv("HOME") or "") .. '"/.cache/threelightslib/wago/*/SpellName.csv 2>/dev/null')
    local newest
    for line in list:lines() do newest = line end
    list:close()
    if newest then
        for line in io.lines(newest) do
            local id, name = line:match('^(%d+),"?(.-)"?%s*$')
            if id then spellNames[tonumber(id)] = name:gsub('""', '"') end
        end
    end
end
local function Name(recipeID) return spellNames[recipeID] or ("spell " .. recipeID) end

-- Recorded data: the shipped Data/Npcs.lua and the players' files together.
local recorded = { FP.NpcData }
for _, db in ipairs(players) do recorded[#recorded + 1] = db end

local function Ids(list)
    local out = {}
    if type(list) == "string" then
        for v in list:gmatch("%d+") do out[#out + 1] = tonumber(v) end
    end
    return out
end

-- [recipe][npc] = "confirmed" (a player saw it taught), "refuted" (a full list lacked it), or "claimed".
local pairsOf, lineOf = {}, {}
for line, list in pairs(FP.RecipeLines) do
    for _, id in ipairs(Ids(list)) do lineOf[id] = line end
end
local function Set(recipeID, npc, state)
    if not lineOf[recipeID] then return end
    pairsOf[recipeID] = pairsOf[recipeID] or {}
    pairsOf[recipeID][npc] = state
end
for recipeID, sources in pairs(FP.RecipeSources) do
    for kind, code, ids in sources:gmatch("(%u)(%l):([%d,]+)") do
        if kind == "T" then
            for _, npc in ipairs(Ids(ids)) do Set(recipeID, npc, code == "p" and "confirmed" or "claimed") end
        end
    end
end
for _, db in ipairs(recorded) do
    for recipeID, ids in pairs(type(db.trainerNot) == "table" and db.trainerNot or {}) do
        for _, npc in ipairs(Ids(ids)) do
            if type(recipeID) == "number" then Set(recipeID, npc, "refuted") end
        end
    end
end
for _, db in ipairs(recorded) do -- seen teaching wins, as in tools/merge_npcs.lua
    for recipeID, ids in pairs(type(db.trainerRecipes) == "table" and db.trainerRecipes or {}) do
        for _, npc in ipairs(Ids(ids)) do
            if type(recipeID) == "number" then Set(recipeID, npc, "confirmed") end
        end
    end
end

local lineByName = {}
for line, name in pairs(NAMES) do lineByName[name] = line end

-- Every trainer known: 1.12's and Forever's own (Data/ClassicNpcs.lua), then what players recorded over them.
local trainers = {}
for id, e in pairs(FP.ClassicNpcs.trainers) do
    trainers[id] = { npc = e.npc, line = e.line, zone = e.zone, alliance = e.alliance, horde = e.horde }
end
for _, db in ipairs(recorded) do
    for id, e in pairs(type(db.trainers) == "table" and db.trainers or {}) do
        if type(id) == "number" and type(e) == "table" then
            local t = trainers[id] or {}
            trainers[id] = t
            -- A file saved by a version up to 0.11.2 names the profession (`skill`) where later ones have its skill line.
            t.npc, t.line, t.zone = e.npc or t.npc, e.line or lineByName[e.skill] or t.line, e.zone or t.zone
            t.alliance, t.horde = t.alliance or e.alliance == true, t.horde or e.horde == true
            t.opened, t.full = true, t.full or e.full == true
        end
    end
end

-- What a trainer asks for a recipe: seen in Forever, 1.12's, or 1.12's above the skill Forever has it yellow at
-- (Core/Guide.lua estimates those).
local function LearnState(recipeID)
    for _, db in ipairs(recorded) do
        if type(db.trainerLearn) == "table" and db.trainerLearn[recipeID] then return "seen" end
    end
    local learn = FP.RecipeTrainerLearn[recipeID]
    if not learn then return "none" end
    if learn[3] then return "seen" end
    return learn[1] > (FP.RecipeYellow[recipeID] or 0) and "estimated" or "classic"
end

local function Side(t)
    return (t.alliance and "A" or "") .. (t.horde and "H" or "")
end

local function Report(line)
    local rows, byId = {}, {}
    local function Row(id)
        local row = byId[id]
        if not row then
            local t = trainers[id] or { npc = "npc " .. id }
            row = { id = id, t = t, claimed = 0, confirmed = 0, refuted = 0, estimated = 0 }
            byId[id] = row
            rows[#rows + 1] = row
        end
        return row
    end
    for id, t in pairs(trainers) do
        if t.line == line then Row(id) end
    end
    local recipes = { total = 0, confirmed = 0, claimed = 0, none = 0, seen = 0, classic = 0, estimated = 0 }
    local open = {}
    for recipeID, npcs in pairs(pairsOf) do
        if lineOf[recipeID] == line then
            local best, learn = "none", LearnState(recipeID)
            for npc, state in pairs(npcs) do
                local row = Row(npc)
                row[state] = row[state] + 1
                if state == "claimed" and learn == "estimated" then row.estimated = row.estimated + 1 end
                if state == "confirmed" or (state == "claimed" and best == "none") then best = state end
            end
            recipes.total = recipes.total + 1
            recipes[best] = recipes[best] + 1
            if best ~= "none" then
                recipes[learn == "none" and "classic" or learn] = recipes[learn == "none" and "classic" or learn] + 1
            end
            if best == "claimed" then open[#open + 1] = recipeID end
        end
    end
    local shown, done, opened = {}, 0, 0
    for _, row in ipairs(rows) do
        local t = row.t
        if not faction or t[faction] then
            shown[#shown + 1] = row
            if t.full then done = done + 1 elseif t.opened then opened = opened + 1 end
        end
    end
    -- The trainers whose visit settles the most come first; the done ones last.
    table.sort(shown, function(a, b)
        if (a.t.full or false) ~= (b.t.full or false) then return not a.t.full end
        if a.claimed ~= b.claimed then return a.claimed > b.claimed end
        return (a.t.npc or "") < (b.t.npc or "")
    end)

    print(("== %s"):format(NAMES[line]))
    print(("   Trainers%s: %d, whole list seen %d, opened only %d, never opened %d"):format(
        faction and (" (" .. faction .. ")") or "", #shown, done, opened, #shown - done - opened))
    print(("   Trainer recipes: %d, confirmed %d, only claimed %d, every trainer refuted %d"):format(
        recipes.total, recipes.confirmed, recipes.claimed, recipes.none))
    print(("   Skill and price asked: seen in Forever %d, 1.12's %d, estimated %d"):format(
        recipes.seen, recipes.classic, recipes.estimated))
    if #shown > 0 then
        print("")
        print("   Status   To check  Est.  Confirmed  Refuted  Side  Trainer")
    end
    for _, row in ipairs(shown) do
        local t = row.t
        print(("   %-8s %8d %5d %10d %8d  %-4s  %s (%d), %s"):format(t.full and "done" or t.opened and "opened" or "-",
            row.claimed, row.estimated, row.confirmed, row.refuted, Side(t), t.npc or "?", row.id, t.zone or "?"))
    end
    if listRecipes and #open > 0 then
        table.sort(open, function(a, b) return Name(a) < Name(b) end)
        print("")
        print("   Recipes no player has seen at a trainer:")
        for _, recipeID in ipairs(open) do
            local ids = {}
            for npc, state in pairs(pairsOf[recipeID]) do
                if state == "claimed" then ids[#ids + 1] = npc end
            end
            table.sort(ids)
            local who = {}
            for i = 1, math.min(#ids, 4) do who[i] = (trainers[ids[i]] and trainers[ids[i]].npc) or ("npc " .. ids[i]) end
            if #ids > 4 then who[5] = ("+%d more"):format(#ids - 4) end
            local learn = LearnState(recipeID)
            print(("     %-36s %8d  %s%s"):format(Name(recipeID), recipeID, table.concat(who, ", "),
                learn == "estimated" and "  (skill estimated)" or ""))
        end
    end
    print("")
    return recipes, #shown, done
end

---------------------------------------------------------------------------
-- Recipe vendors
---------------------------------------------------------------------------
local function IdSet(list)
    local set = {}
    for _, id in ipairs(Ids(list)) do set[id] = true end
    return set
end

-- Vendors reviewed by hand as not selling a recipe (tools/not_sold.tsv, shipped as FP.RecipeNotSold): [recipe] =
-- { [npc] = true }. The sources no longer name them, so they are added back here as "does not sell it".
local NOT_SOLD = {}
for recipeID, list in pairs(FP.RecipeNotSold) do
    NOT_SOLD[recipeID] = IdSet(list)
end

-- Every vendor known (Data/ClassicNpcs.lua), then what players recorded of each in Forever: its stock, and the
-- recipe items seen with a limited supply and with none.
local vendors = {}
for id, e in pairs(FP.ClassicNpcs.vendors) do
    vendors[id] = { npc = e.npc, zone = e.zone, alliance = e.alliance, horde = e.horde, items = {}, limited = {}, noLimit = {}, absent = {} }
end
for _, db in ipairs(recorded) do
    for id, e in pairs(type(db.vendors) == "table" and db.vendors or {}) do
        if type(id) == "number" and type(e) == "table" then
            local v = vendors[id] or { items = {}, limited = {}, noLimit = {}, absent = {} }
            vendors[id] = v
            v.npc, v.zone = e.npc or v.npc, e.zone or v.zone
            v.alliance, v.horde = v.alliance or e.alliance == true, v.horde or e.horde == true
            -- A stock only ever seen through the class filter says nothing about what is missing.
            if e.ver and e.items and e.partial == true and e.full ~= true then v.filtered = true end
            for part in (type(e.absent) == "string" and e.absent or ""):gmatch("[^,]+") do
                local item = tonumber(part:match("^%d+"))
                v.absent[item] = v.absent[item] or {}
                for day in part:gmatch(":(%d+)") do v.absent[item][day] = true end
            end
            if e.ver and e.items then
                v.visited = true
                for item in pairs(IdSet(e.items)) do v.items[item] = true end
                for item in pairs(IdSet(e.limited)) do v.limited[item] = true end
                for item in pairs(IdSet(e.noLimit)) do v.noLimit[item] = true end
            end
        end
    end
end

local itemsOf = {} -- [recipe] = { recipe item IDs }
for item, recipeID in pairs(FP.RecipeItems) do
    itemsOf[recipeID] = itemsOf[recipeID] or {}
    table.insert(itemsOf[recipeID], item)
end

-- [recipe][npc] = "confirmed", "missing" (not in the stock seen, supply not limited), "soldout" (not seen, limited),
-- "refuted" (NOT_SOLD), "claimed" (never visited) or "new" (seen in stock, no source names the vendor).
local vendorPairs = {}
local function VendorState(recipeID, npc, limitedSource)
    if NOT_SOLD[recipeID] and NOT_SOLD[recipeID][npc] then return "refuted" end
    local v = vendors[npc]
    if not (v and v.visited) or (v.filtered and not next(v.items)) then return "claimed" end
    local limited, noLimit = false, false
    for _, item in ipairs(itemsOf[recipeID] or {}) do
        if v.items[item] then return "confirmed" end
        limited, noLimit = limited or v.limited[item], noLimit or v.noLimit[item]
    end
    if v.filtered then return "claimed" end
    -- As W.LimitedSupply has it: what a visit saw, else what the source says.
    if limited or (not noLimit and limitedSource) then return "soldout" end
    return "missing"
end
for recipeID, sources in pairs(FP.RecipeSources) do
    if lineOf[recipeID] then
        for kind, ids in sources:gmatch("(%u)%l:([%d,]+)") do
            if kind == "V" or kind == "L" then
                vendorPairs[recipeID] = vendorPairs[recipeID] or {}
                for _, npc in ipairs(Ids(ids)) do
                    local state = VendorState(recipeID, npc, kind == "L")
                    -- A vendor under both kinds: the surer state stays.
                    if vendorPairs[recipeID][npc] ~= "confirmed" then vendorPairs[recipeID][npc] = state end
                end
            end
        end
    end
end
for recipeID, npcs in pairs(NOT_SOLD) do
    if lineOf[recipeID] then
        vendorPairs[recipeID] = vendorPairs[recipeID] or {}
        for npc in pairs(npcs) do vendorPairs[recipeID][npc] = "refuted" end
    end
end
for npc, v in pairs(vendors) do
    for item in pairs(v.items) do
        local recipeID = FP.RecipeItems[item]
        if recipeID and lineOf[recipeID] then
            vendorPairs[recipeID] = vendorPairs[recipeID] or {}
            vendorPairs[recipeID][npc] = vendorPairs[recipeID][npc] or "new"
        end
    end
end

local VENDOR_STATES = { "claimed", "confirmed", "missing", "soldout", "refuted", "new" }

local function VendorReport(line)
    local rows, byId = {}, {}
    local recipes = { total = 0, confirmed = 0, claimed = 0, none = 0 }
    local open = {}
    for recipeID, npcs in pairs(vendorPairs) do
        if lineOf[recipeID] == line then
            local best = "none"
            for npc, state in pairs(npcs) do
                local row = byId[npc]
                if not row then
                    row = { id = npc, v = vendors[npc] or {} }
                    for _, k in ipairs(VENDOR_STATES) do row[k] = 0 end
                    byId[npc] = row
                    rows[#rows + 1] = row
                end
                row[state] = row[state] + 1
                if state == "confirmed" or state == "new" then
                    best = "confirmed"
                elseif (state == "claimed" or state == "soldout") and best == "none" then
                    best = "claimed"
                end
            end
            recipes.total = recipes.total + 1
            recipes[best] = recipes[best] + 1
            if best ~= "confirmed" then open[#open + 1] = recipeID end
        end
    end
    local shown, visited = {}, 0
    for _, row in ipairs(rows) do
        local v = row.v
        if not faction or v[faction] or not (v.alliance or v.horde) then
            shown[#shown + 1] = row
            if v.visited then visited = visited + 1 end
        end
    end
    table.sort(shown, function(a, b)
        if (a.v.visited or false) ~= (b.v.visited or false) then return not a.v.visited end
        local x, y = a.claimed + a.soldout, b.claimed + b.soldout
        if x ~= y then return x > y end
        return (a.v.npc or "") < (b.v.npc or "")
    end)

    if recipes.total == 0 then return recipes, 0, 0 end -- no vendor sells a recipe of it (the gathering professions)
    print(("== %s"):format(NAMES[line]))
    print(("   Recipe vendors%s: %d, visited %d, never visited %d"):format(faction and (" (" .. faction .. ")") or "",
        #shown, visited, #shown - visited))
    print(("   Vendor recipes: %d, seen in a stock %d, only claimed %d, no vendor seems to sell it %d"):format(
        recipes.total, recipes.confirmed, recipes.claimed, recipes.none))
    if #shown > 0 then
        print("")
        print("   Status   To check  Confirmed  Not in stock  Maybe sold out  New  Side  Vendor")
    end
    for _, row in ipairs(shown) do
        local v = row.v
        print(("   %-8s %8d %10d %13d %15d %4d  %-4s  %s (%d), %s"):format(v.visited and "visited" or "-", row.claimed,
            row.confirmed, row.missing + row.refuted, row.soldout, row.new, Side(v), v.npc or "?", row.id, v.zone or "?"))
    end
    if listRecipes and #open > 0 then
        table.sort(open, function(a, b) return Name(a) < Name(b) end)
        local WORDS = { claimed = "to check", missing = "not in stock", soldout = "maybe sold out", refuted = "does not sell it" }
        -- On how many days the vendor's whole stock was seen without the recipe's item, when that was recorded.
        local function Days(recipeID, npc)
            local v, most = vendors[npc], 0
            for _, item in ipairs(v and itemsOf[recipeID] or {}) do
                local n = 0
                for _ in pairs(v.absent[item] or {}) do n = n + 1 end
                most = math.max(most, n)
            end
            return most > 0 and (most == 1 and ", seen 1 day" or (", seen %d days"):format(most)) or ""
        end
        print("")
        print("   Recipes no player has seen in a vendor's stock:")
        for _, recipeID in ipairs(open) do
            local ids = {}
            for npc in pairs(vendorPairs[recipeID]) do ids[#ids + 1] = npc end
            table.sort(ids)
            local who = {}
            for i = 1, math.min(#ids, 4) do
                local state = vendorPairs[recipeID][ids[i]]
                who[i] = ("%s (%s%s)"):format(vendors[ids[i]] and vendors[ids[i]].npc or ("npc " .. ids[i]), WORDS[state],
                    (state == "missing" or state == "soldout") and Days(recipeID, ids[i]) or "")
            end
            if #ids > 4 then who[5] = ("+%d more"):format(#ids - 4) end
            print(("     %-36s %8d  %s"):format(Name(recipeID), recipeID, table.concat(who, ", ")))
        end
    end
    print("")
    return recipes, #shown, visited
end

local lines = {}
for line in pairs(NAMES) do lines[#lines + 1] = line end
table.sort(lines, function(a, b) return NAMES[a] < NAMES[b] end)
local total = { recipes = 0, confirmed = 0, trainers = 0, done = 0 }
for _, line in ipairs(only and { only } or lines) do
    local recipes, shown, done = (vendorMode and VendorReport or Report)(line)
    total.recipes, total.confirmed = total.recipes + recipes.total, total.confirmed + recipes.confirmed
    total.trainers, total.done = total.trainers + shown, total.done + done
end
if vendorMode then
    -- A vendor that sells several professions' recipes is counted under each.
    print(("Total: %d of %d vendor rows visited, %d of %d vendor recipes seen in a stock."):format(
        total.done, total.trainers, total.confirmed, total.recipes))
    print("To check: recipes a source names the vendor for that nobody has visited. Not in stock: a visit did not show it and")
    print("its supply is not limited. Maybe sold out: not seen, with a limited supply; look again. New: no source names it.")
else
    print(("Total: %d of %d trainers with their whole list seen, %d of %d trainer recipes confirmed."):format(
        total.done, total.trainers, total.confirmed, total.recipes))
    print("To check: recipes only 1.12's data or ForeverTDB says the trainer teaches. Est.: those whose skill is estimated.")
end
