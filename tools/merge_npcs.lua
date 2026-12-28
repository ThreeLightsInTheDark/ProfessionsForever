-- Merges the trainers, bankers and vendors players recorded (SavedVariables/ProfessionsForever.lua files)
-- into Data/Npcs.lua. NPCs in the player files replace what Data/Npcs.lua has for them; the rest is kept.
-- Run tools/gen_npcs.py afterwards: it corrects Data/RecipeSources.lua from what was recorded (a trainer seen not to
-- teach a recipe is taken off that recipe, the skill and price a trainer asked replace 1.12's).
-- The quests seen giving a recipe when handed in (questRecipes) are merged too, and gen_npcs.py names each as a source
-- of its recipe seen in Forever.
-- Trainers' recipes are kept by recipe spell ID; a file last saved by a version that kept them by name has to be
-- opened in game once with this version first, which moves them over. Class and weapon trainers that older versions
-- recorded are left out: 1.12 NPCs with no profession that Data/ClassicNpcs.lua doesn't list as profession trainers.
--
-- Usage: luajit tools/merge_npcs.lua <ProfessionsForever.lua>...
--
-- The files are run in an empty environment and every value is validated before it is written, so a
-- file from another player cannot put anything but plain data into the addon.
local root = (arg[0]:match("^(.*)/tools/[^/]*$") or ".")
local TARGET = root .. "/Data/Npcs.lua"
local BUILT_IN = root .. "/Data/ClassicNpcs.lua"
local CLASSIC_IDS = 20000 -- 1.12's NPCs have ids below this; Forever's own start far above it
local KINDS = { "trainers", "bankers", "vendors" }

local function load(path, ...)
    local chunk, err = loadfile(path)
    if not chunk then error(err, 0) end
    local env = {}
    setfenv(chunk, env)
    local ok, runErr = pcall(chunk, ...)
    if not ok then error(path .. ": " .. tostring(runErr), 0) end
    return env
end

local TOP_RANKS = { [0] = true, [75] = true, [150] = true, [225] = true, [300] = true }

-- A trainer's profession is kept as its skill line (`line`). Files saved by versions up to 0.11.2 have its name
-- instead (`skill`, in the recording client's language; only the English names are read here), and a trainer whose
-- window named no profession has neither: its English title then says (keep in step with TITLE_WORDS in
-- Waypoints/WaypointTrainers.lua).
local LINES = { Alchemy = 171, Blacksmithing = 164, Enchanting = 333, Engineering = 202, Herbalism = 182,
    Inscription = 773, Jewelcrafting = 755, Leatherworking = 165, Mining = 186, Skinning = 393, Tailoring = 197,
    Cooking = 185, Fishing = 356, ["First Aid"] = 129 }
local TITLES = { Engineer = 202, Alchemist = 171, Blacksmith = 164, Miner = 186, Herbalist = 182, Skinner = 393,
    Leatherworker = 165, Tailor = 197, Enchanter = 333, Jewelcrafter = 755, Scribe = 773 }
local isLine = {}
for _, line in pairs(LINES) do isLine[line] = true end

local function hasWord(text, word)
    return text:find("%f[%a]" .. word .. "%f[%A]") ~= nil
end

local function lineOf(e)
    if isLine[e.line] then return e.line end
    if LINES[e.skill] then return LINES[e.skill] end
    if type(e.sub) ~= "string" then return end
    for name, line in pairs(LINES) do
        if hasWord(e.sub, name) and hasWord(e.sub, "Trainer") then return line end
    end
    for title, line in pairs(TITLES) do
        if hasWord(e.sub, title) then return line end
    end
end

local function number(v, lo, hi)
    if type(v) == "number" and v >= lo and v <= hi then return v end
end

local function text(v)
    if type(v) ~= "string" then return end
    v = (v:gsub("%c", ""))
    if #v > 0 and #v <= 100 then return v end
end

-- Keeps only well-formed entries: a map, a position, plain strings and id lists.
local function clean(e)
    if type(e) ~= "table" then return end
    local uiMap, x, y = number(e.uiMap, 1, 1e6), number(e.x, 0, 1), number(e.y, 0, 1)
    if not (uiMap and x and y) then return end
    local c = { uiMap = math.floor(uiMap), x = x, y = y, npc = text(e.npc), sub = text(e.sub), line = lineOf(e),
        zone = text(e.zone), alliance = e.alliance == true or nil, horde = e.horde == true or nil,
        full = e.full == true or nil, partial = e.partial == true and e.full ~= true or nil }
    -- ",item:day:day,": the days a vendor's whole stock was seen without a recipe item (Waypoints/WaypointVendors.lua).
    if type(e.absent) == "string" and e.absent:match("^,[%d:,]*,$") and not e.absent:find("[:,][:,]") then c.absent = e.absent end
    if type(e.ver) == "string" and e.ver:match("^%d+[%d.]*$") then c.ver = e.ver end
    c.build = number(e.build, 1, 1e9)
    for _, k in ipairs({ "items", "limited", "noLimit" }) do
        if type(e[k]) == "string" and e[k]:match("^,[%d,]*,$") then c[k] = e[k] end
    end
    -- The highest rank seen in a trainer's rank box, by cap, and whether it is its top rank for certain
    -- (Waypoints/WaypointTrainers.lua). The two lists of ranks versions up to 0.10.9 kept are not read.
    if TOP_RANKS[e.topRank] then c.topRank, c.topKnown = e.topRank, e.topKnown == true or nil end
    -- A rare NPC, as the game called it, and "uiMap:x:y,uiMap:x:y", the places it was seen in, in thousandths of the
    -- map (Waypoints/WaypointRecord.lua).
    c.rare = e.rare == true or nil
    if type(e.spots) == "string" and #e.spots <= 1000 and ((e.spots .. ","):gsub("%d+:%d+:%d+,", "")) == "" then c.spots = e.spots end
    return c
end

local SAME_SPOT = 10 -- as in Waypoints/WaypointRecord.lua

-- The places an NPC was seen in, from every recording together: a spot within SAME_SPOT of one already listed, on
-- the same map, is that spot.
local function mergeSpots(dst, src)
    local spots = {}
    for _, e in ipairs({ dst, src }) do
        for uiMap, x, y in (e.spots or ""):gmatch("(%d+):(%d+):(%d+)") do
            local known = false
            for _, s in ipairs(spots) do
                known = known or (s[1] == uiMap and math.abs(s[2] - x) <= SAME_SPOT and math.abs(s[3] - y) <= SAME_SPOT)
            end
            if not known then spots[#spots + 1] = { uiMap, tonumber(x), tonumber(y) } end
        end
    end
    for i, s in ipairs(spots) do spots[i] = table.concat(s, ":") end
    dst.spots = spots[1] and table.concat(spots, ",") or nil
    dst.rare = dst.rare or src.rare
end

local function union(a, b)
    local seen, out = {}, {}
    for _, v in ipairs(a) do if not seen[v] then seen[v] = true out[#out + 1] = v end end
    for _, v in ipairs(b) do if not seen[v] then seen[v] = true out[#out + 1] = v end end
    return out
end

local function ids(s)
    local out = {}
    for v in (s or ""):gmatch("%d+") do out[#out + 1] = tonumber(v) end
    return out
end

local function sorted(list)
    table.sort(list)
    return list
end

local function joinIds(list)
    return "," .. table.concat(sorted(list), ",") .. ","
end

-- A pair of opposite lists, a vendor's recipe items seen with a limited supply and with none: what src saw replaces
-- what dst had for an id.
local function mergeOpposites(dst, src, yes, no)
    local state = {}
    for _, e in ipairs({ dst, src }) do
        for _, id in ipairs(ids(e[yes])) do state[id] = yes end
        for _, id in ipairs(ids(e[no])) do state[id] = no end
    end
    local lists = { [yes] = {}, [no] = {} }
    for id, k in pairs(state) do table.insert(lists[k], id) end
    for k, list in pairs(lists) do dst[k] = list[1] and joinIds(list) or nil end
end

-- A trainer's top rank: the newer recording's (src) replaces the older one's when it is its top rank for certain, or
-- higher than what the older one saw.
local function mergeTop(dst, src)
    if src.topRank and (not dst.topRank or src.topKnown or src.topRank > dst.topRank) then
        dst.topRank, dst.topKnown = src.topRank, src.topKnown
    end
end

local ABSENT_DAYS = 5 -- as in Waypoints/WaypointVendors.lua

-- The days a vendor was seen without an item, from every recording together, less the items one of them saw in
-- stock; the newest few days are kept.
local function mergeAbsent(dst, src)
    local byItem = {}
    for _, e in ipairs({ dst, src }) do
        for part in (e.absent or ""):gmatch("[^,]+") do
            local item = part:match("^%d+")
            byItem[item] = byItem[item] or {}
            for day in part:gmatch(":(%d+)") do byItem[item][tonumber(day)] = true end
        end
    end
    local stocked = {}
    for _, e in ipairs({ dst, src }) do
        for _, id in ipairs(ids(e.items)) do stocked[tostring(id)] = true end
    end
    local parts = {}
    for item, set in pairs(byItem) do
        if not stocked[item] then
            local days = {}
            for day in pairs(set) do days[#days + 1] = day end
            table.sort(days)
            while #days > ABSENT_DAYS do table.remove(days, 1) end
            parts[#parts + 1] = item .. ":" .. table.concat(days, ":")
        end
    end
    table.sort(parts)
    dst.absent = parts[1] and ("," .. table.concat(parts, ",") .. ",") or nil
end

local function mergeEntry(dst, src)
    mergeAbsent(dst, src)
    mergeOpposites(dst, src, "limited", "noLimit")
    mergeTop(dst, src)
    mergeSpots(dst, src)
    for _, k in ipairs({ "npc", "sub", "line", "zone" }) do dst[k] = dst[k] or src[k] end
    dst.alliance, dst.horde, dst.full = dst.alliance or src.alliance, dst.horde or src.horde, dst.full or src.full
    dst.partial = not dst.full and (dst.partial or src.partial) or nil
    if dst.items or src.items then dst.items = joinIds(union(ids(dst.items), ids(src.items))) end
end

local builtIn = {}
load(BUILT_IN, "ProfessionsForever", builtIn)
local professionTrainers = builtIn.ClassicNpcs.trainers

local skippedNames = 0

local function newSet()
    local set = { trainerRecipes = {}, trainerNot = {}, trainerLearn = {}, trainerRanks = {}, questRecipes = {} }
    for _, kind in ipairs(KINDS) do set[kind] = {} end
    return set
end

-- Adds one table of recordings to set, combining with what set already has for the same NPC.
-- Vendors a player puts down (tools/not_vendors.tsv: a Repair Bot), which are no place to send anyone: left out,
-- of the player files and of what Data/Npcs.lua already has.
local notVendors = {}
for line in io.lines(root .. "/tools/not_vendors.tsv") do
    local id = line:match("^(%d+)\t")
    if id then notVendors[tonumber(id)] = true end
end

local function add(set, source)
    for _, kind in ipairs(KINDS) do
        for id, e in pairs(type(source[kind]) == "table" and source[kind] or {}) do
            local c = type(id) == "number" and not (kind == "vendors" and notVendors[id]) and clean(e)
            if c and kind == "trainers" and id < CLASSIC_IDS and not c.line and not professionTrainers[id] then c = nil end
            if c then
                local old = set[kind][id]
                if old then mergeEntry(old, c) else set[kind][id] = c end
            end
        end
    end
    for recipe, list in pairs(type(source.trainerRecipes) == "table" and source.trainerRecipes or {}) do
        if number(recipe, 1, 1e9) and type(list) == "string" and list:match("^[%d,]+$") then
            set.trainerRecipes[recipe] = union(set.trainerRecipes[recipe] or {}, ids(list))
        elseif type(recipe) == "string" then
            skippedNames = skippedNames + 1
        end
    end
    for recipe, list in pairs(type(source.trainerNot) == "table" and source.trainerNot or {}) do
        if number(recipe, 1, 1e9) and type(list) == "string" and list:match("^[%d,]+$") then
            set.trainerNot[recipe] = union(set.trainerNot[recipe] or {}, ids(list))
        end
    end
    for recipe, list in pairs(type(source.questRecipes) == "table" and source.questRecipes or {}) do
        if number(recipe, 1, 1e9) and type(list) == "string" and list:match("^[%d,]+$") then
            set.questRecipes[recipe] = union(set.questRecipes[recipe] or {}, ids(list))
        end
    end
end

-- A trainer seen teaching a recipe teaches it, whoever else noted it as not taught: a recipe can't be seen in a list
-- it isn't in, while a list can lack one for other reasons. Returns how many such notes were dropped.
local function teachingWins(set)
    local dropped = 0
    for recipe, list in pairs(set.trainerNot) do
        local taught, kept = {}, {}
        for _, id in ipairs(set.trainerRecipes[recipe] or {}) do taught[id] = true end
        for _, id in ipairs(list) do
            if taught[id] then dropped = dropped + 1 else kept[#kept + 1] = id end
        end
        set.trainerNot[recipe] = kept[1] and kept or nil
    end
    return dropped
end

local function count(t) local n = 0 for _ in pairs(t) do n = n + 1 end return n end

-- What a trainer asked for a recipe, { skill, cost }: the trainer's own price, the recording character's reputation
-- discount already taken back out (Waypoints/WaypointTrainers.lua; what it was charged and its standing follow, and
-- are not merged). Recordings made before that could be discounted, so of two the dearer one is kept.
local function addLearn(set, source)
    for recipe, e in pairs(type(source.trainerLearn) == "table" and source.trainerLearn or {}) do
        local skill, cost = type(e) == "table" and number(e[1], 0, 300), type(e) == "table" and number(e[2], 0, 1e8)
        if number(recipe, 1, 1e9) and skill and cost then
            local old = set.trainerLearn[recipe]
            set.trainerLearn[recipe] = { math.floor(skill), math.floor(math.max(cost, old and old[2] or 0)) }
        end
    end
end

-- What a trainer asked for a profession's rank, [skill line] = { [cap] = cost }: the trainer's own price, a
-- reputation discount already taken back out (Waypoints/WaypointTrainers.lua). Of two files, the dearer is kept.
local RANK_CAPS = { [75] = true, [150] = true, [225] = true, [300] = true }
local function addRanks(set, source)
    for line, caps in pairs(type(source.trainerRanks) == "table" and source.trainerRanks or {}) do
        if number(line, 1, 1e6) and type(caps) == "table" then
            for cap, cost in pairs(caps) do
                cost = RANK_CAPS[cap] and number(cost, 1, 1e8)
                if cost then
                    local t = set.trainerRanks[line] or {}
                    set.trainerRanks[line] = t
                    t[cap] = math.floor(math.max(cost, t[cap] or 0))
                end
            end
        end
    end
end

local FP = {}
load(TARGET, "ProfessionsForever", FP)
local data = newSet()
add(data, FP.NpcData or {})
addLearn(data, FP.NpcData or {})
addRanks(data, FP.NpcData or {})
local before = {}
for _, kind in ipairs(KINDS) do before[kind] = count(data[kind]) end

local recipeData = {}
load(root .. "/Data/Recipes.lua", "ProfessionsForever", recipeData)

-- A trainer's row shows the item it makes, so a recipe whose item no player has found (the file's hiddenItems: the
-- server has no such item) was never in a trainer's list. What the file has of trainers for it comes from versions
-- up to 0.10.9, which matched a list by name and so credited a same-named recipe too: the second Black Mageweave
-- Vest (439086) beside the real one. Returns how many recipes lost such notes.
local hiddenCredits = 0
local function dropHiddenRecipes(db)
    local hidden, dropped = db.hiddenItems, 0
    if type(hidden) ~= "table" then return 0 end
    for _, key in ipairs({ "trainerRecipes", "trainerLearn" }) do
        for recipe in pairs(type(db[key]) == "table" and db[key] or {}) do
            local made = recipeData.RecipeOutputs[recipe]
            if made and hidden[made] == true then
                db[key][recipe] = nil
                dropped = dropped + 1
            end
        end
    end
    return dropped
end

-- The player files are combined with each other, then each NPC they have replaces the shipped entry, so
-- re-recording an NPC updates it (a corrected zone or position).
local incoming = newSet()
for i = 1, #arg do
    local env = load(arg[i])
    local db = env.ProfessionsForeverDB
    if type(db) ~= "table" then error(arg[i] .. ": no ProfessionsForeverDB in this file", 0) end
    hiddenCredits = hiddenCredits + dropHiddenRecipes(db)
    add(incoming, db)
    addLearn(incoming, db)
    addRanks(incoming, db)
end
-- Stock, top ranks and factions are still combined with the shipped entry: sold-out limited-supply items drop off a
-- vendor's list, a trainer's top rank follows mergeTop, and each faction only adds its own flag.
for _, kind in ipairs(KINDS) do
    for id, e in pairs(incoming[kind]) do
        local old = data[kind][id]
        if old then
            e.alliance, e.horde, e.full = e.alliance or old.alliance, e.horde or old.horde, e.full or old.full
            e.partial = not e.full and (e.partial or old.partial) or nil
            mergeAbsent(e, old)
            mergeSpots(e, old)
            local merged = { limited = old.limited, noLimit = old.noLimit, topRank = old.topRank, topKnown = old.topKnown }
            mergeOpposites(merged, e, "limited", "noLimit")
            mergeTop(merged, e)
            e.limited, e.noLimit, e.topRank, e.topKnown = merged.limited, merged.noLimit, merged.topRank, merged.topKnown
            if e.items or old.items then e.items = joinIds(union(ids(e.items), ids(old.items))) end
        end
        data[kind][id] = e
    end
end
for recipe, list in pairs(incoming.trainerRecipes) do
    data.trainerRecipes[recipe] = union(data.trainerRecipes[recipe] or {}, list)
end
for recipe, list in pairs(incoming.trainerNot) do
    data.trainerNot[recipe] = union(data.trainerNot[recipe] or {}, list)
end
for recipe, list in pairs(incoming.questRecipes) do
    data.questRecipes[recipe] = union(data.questRecipes[recipe] or {}, list)
end
local contradicted = teachingWins(data)

-- A recipe only one faction's races can learn (FP.RecipeFaction in Data/Recipes.lua) is not taught by a trainer that
-- side has never used: versions up to 0.10.9 matched a trainer's list by name, so an Alliance character's visit
-- credited Alliance trainers with the Horde's Faction Banner too. A trainer serves a side when a recording of that
-- side has it, or the classic database says so.
local SIDE_FLAG = { A = "alliance", H = "horde" }
local wrongSide = 0
for recipe, side in pairs(recipeData.RecipeFaction or {}) do
    local flag, kept = SIDE_FLAG[side], {}
    for _, id in ipairs(data.trainerRecipes[recipe] or {}) do
        local recorded, classic = data.trainers[id], professionTrainers[id]
        if (recorded and recorded[flag]) or (classic and classic[flag]) then kept[#kept + 1] = id else wrongSide = wrongSide + 1 end
    end
    if data.trainerRecipes[recipe] then data.trainerRecipes[recipe] = kept[1] and kept or nil end
    -- With no trainer left, what a trainer was noted to ask for it was its same-named twin's.
    if not data.trainerRecipes[recipe] then data.trainerLearn[recipe], incoming.trainerLearn[recipe] = nil, nil end
end
-- A newly recorded skill replaces the shipped one (Forever may have changed it); the price stays the dearer.
for recipe, e in pairs(incoming.trainerLearn) do
    local old = data.trainerLearn[recipe]
    data.trainerLearn[recipe] = { e[1], math.max(e[2], old and old[2] or 0) }
end
-- A newly recorded rank price replaces the shipped one: Forever may have changed it.
for line, caps in pairs(incoming.trainerRanks) do
    local t = data.trainerRanks[line] or {}
    data.trainerRanks[line] = t
    for cap, cost in pairs(caps) do t[cap] = cost end
end

-- Output ---------------------------------------------------------------
local function sortedKeys(t)
    local keys = {}
    for k in pairs(t) do keys[#keys + 1] = k end
    table.sort(keys)
    return keys
end

local function field(k, v)
    if type(v) == "string" then return ("%s = %q"):format(k, v) end
    if type(v) == "boolean" then return k .. " = true" end
    if k == "x" or k == "y" then return ("%s = %.4f"):format(k, v) end
    return ("%s = %d"):format(k, v)
end

local ORDER = { "npc", "sub", "line", "zone", "uiMap", "x", "y", "alliance", "horde", "full", "partial", "ver", "build", "topRank", "topKnown", "rare", "spots", "items", "limited", "noLimit", "absent" }

local function entryText(e)
    local parts = {}
    for _, k in ipairs(ORDER) do
        if e[k] ~= nil then parts[#parts + 1] = field(k, e[k]) end
    end
    return "{ " .. table.concat(parts, ", ") .. " }"
end

local out = {
    "-- Generated by tools/merge_npcs.lua from players' recorded data. Do not edit.",
    "local _, FP = ...",
    "",
    "FP.NpcData = {",
}
for _, kind in ipairs(KINDS) do
    out[#out + 1] = "    " .. kind .. " = {"
    for _, id in ipairs(sortedKeys(data[kind])) do
        out[#out + 1] = ("        [%d] = %s,"):format(id, entryText(data[kind][id]))
    end
    out[#out + 1] = "    },"
end
out[#out + 1] = "    -- [recipe spell ID] = \"npcId,npcId\""
out[#out + 1] = "    trainerRecipes = {"
local kept = 0
for _, recipe in ipairs(sortedKeys(data.trainerRecipes)) do
    local trainers = {}
    for _, id in ipairs(sorted(data.trainerRecipes[recipe])) do
        if data.trainers[id] then trainers[#trainers + 1] = id end
    end
    if #trainers > 0 then
        kept = kept + 1
        out[#out + 1] = ("        [%d] = %q,"):format(recipe, table.concat(trainers, ","))
    end
end
out[#out + 1] = "    },"
out[#out + 1] = "    -- [recipe spell ID] = \"npcId,npcId\": trainers whose full list was seen without the recipe. tools/gen_npcs.py takes"
out[#out + 1] = "    -- them off the recipe in Data/RecipeSources.lua; kept here so that generating it again does not bring them back."
out[#out + 1] = "    trainerNot = {"
for _, recipe in ipairs(sortedKeys(data.trainerNot)) do
    out[#out + 1] = ("        [%d] = %q,"):format(recipe, table.concat(sorted(data.trainerNot[recipe]), ","))
end
out[#out + 1] = "    },"
out[#out + 1] = "    -- [recipe spell ID] = \"questId,questId\": quests seen giving the recipe when handed in. tools/gen_npcs.py names"
out[#out + 1] = "    -- each as a source of it seen in Forever."
out[#out + 1] = "    questRecipes = {"
for _, recipe in ipairs(sortedKeys(data.questRecipes)) do
    out[#out + 1] = ("        [%d] = %q,"):format(recipe, table.concat(sorted(data.questRecipes[recipe]), ","))
end
out[#out + 1] = "    },"
out[#out + 1] = "    -- [recipe spell ID] = { skill, cost in copper } a trainer's window asked for it, seen in Forever"
out[#out + 1] = "    trainerLearn = {"
for _, recipe in ipairs(sortedKeys(data.trainerLearn)) do
    out[#out + 1] = ("        [%d] = { %d, %d },"):format(recipe, data.trainerLearn[recipe][1], data.trainerLearn[recipe][2])
end
out[#out + 1] = "    },"
out[#out + 1] = "    -- [skill line] = { [cap] = cost in copper } a trainer's window asked for the rank giving that cap, seen in Forever"
out[#out + 1] = "    trainerRanks = {"
for _, line in ipairs(sortedKeys(data.trainerRanks)) do
    local parts = {}
    for _, cap in ipairs(sortedKeys(data.trainerRanks[line])) do parts[#parts + 1] = ("[%d] = %d"):format(cap, data.trainerRanks[line][cap]) end
    out[#out + 1] = ("        [%d] = { %s },"):format(line, table.concat(parts, ", "))
end
out[#out + 1] = "    },"
out[#out + 1] = "}"

local f = assert(io.open(TARGET, "w"))
f:write(table.concat(out, "\n"), "\n")
f:close()

for _, kind in ipairs(KINDS) do
    local now = count(data[kind])
    print(("%s: %d (%+d)"):format(kind, now, now - before[kind]))
end
print(("trainerRecipes: %d"):format(kept))
print(("trainerNot: %d"):format(count(data.trainerNot)))
if contradicted > 0 then
    print(("%d notes of a recipe not taught were dropped: the trainer was seen teaching it"):format(contradicted))
end
if hiddenCredits > 0 then
    print(("%d trainer notes were dropped: the recipe makes an item no player has found, so no trainer's list showed it"):format(hiddenCredits))
end
if wrongSide > 0 then
    print(("%d trainer credits were dropped: the recipe is the other faction's"):format(wrongSide))
end
print(("questRecipes: %d"):format(count(data.questRecipes)))
print(("trainerLearn: %d"):format(count(data.trainerLearn)))
print(("trainerRanks: %d professions"):format(count(data.trainerRanks)))
print("Now run tools/gen_npcs.py to correct Data/RecipeSources.lua from these.")
if skippedNames > 0 then
    print(("%d recipes listed by name were skipped: open the game once with this version, then merge that file again"):format(skippedNames))
end
