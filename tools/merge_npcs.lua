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
-- Usage: luajit tools/merge_npcs.lua <ProfessionsForever.lua>... [submissions/*.lua]
--
-- A file tools/decode_export.py wrote from a string another player sent (it sets ProfessionsForeverExport) is not
-- taken like yours. What it adds is added: NPCs not known yet, stock, faction flags, a rare NPC's places, taught
-- recipes, quests. Where it says something else than the data has (a position, name, title, profession or zone, the
-- skill a trainer asks, a rank's price, whether an item is in limited supply), the data stays and the difference is
-- printed; it replaces the data once NEEDED players say the same and more of them than agree with the data. Against
-- a value of your own recording only recordings newer than yours count (a later game build, or a later day on the
-- same build; a skill or rank price carries no date, so yours always stays). What came from other players is
-- marked in Data/Npcs.lua (an entry's `theirs`, and `submitted`), and all else there is yours. No votes are kept
-- between runs: give every file sent in each time. Of one player's files (the same id) the newest speaks for them.
-- Every difference is also written to MERGE-LOG.txt (not committed), with what each player recorded, to review.
-- To take a player's value yourself: put an x in the [ ] before it in MERGE-LOG.txt and run the merge again. The
-- decision is kept in tools/merge_decisions.tsv and applied on every run from then on, over the votes and over your
-- own recording, as long as the data still has the value it had when you decided (or already the one you chose). To
-- take a decision back, delete its line there. A file from a client that is not English: its names, titles and zones are left out, and the NPCs
-- only it knows are listed and not added.
--
-- The files are run in an empty environment and every value is validated before it is written, so a
-- file from another player cannot put anything but plain data into the addon.
local root = (arg[0]:match("^(.*)/tools/[^/]*$") or ".")
local TARGET = root .. "/Data/Npcs.lua"
local LOG = root .. "/MERGE-LOG.txt"
local DECISIONS = root .. "/tools/merge_decisions.tsv"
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
    c.day = number(e.day, 20000101, 99991231) and math.floor(e.day)
    -- Which of an entry's values came from other players' files: ",*," for all of them, or ",pos,sub,i2320,".
    if type(e.theirs) == "string" and #e.theirs <= 2000 and e.theirs:match("^,[%w*,]*,$") then c.theirs = e.theirs end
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

-- Other players' files ----------------------------------------------------
local NEEDED = 2 -- players who have to say the same before it replaces what the data has
local ENGLISH = { enUS = true, enGB = true }
local NEAR = SAME_SPOT / 1000 -- two positions this close on one map are one position

local claims = {}

-- Notes what one player's file says of one value. counts: whether it may count against the value the data has (not
-- when that one is your own recording and this one is no newer). get() reads the value the data has now and
-- set(value) replaces it; same(a, b) says whether two values agree and show(value) writes one out.
-- entry: the player's recording of the NPC, when the value is one of an NPC's, for the build and day in the log.
-- key: a short name for the value that does not change ("vendors/74/pos"), by which a decision is kept.
local function claim(label, key, sub, value, counts, get, set, same, show, entry)
    local c = claims[label]
    if not c then
        c = { key = key, get = get, set = set, same = same, show = show, votes = {} }
        claims[label] = c
    end
    local when = entry and (", build %s, day %s"):format(entry.build or "?", entry.day or "?") or ""
    -- Files come oldest first, so a player's newest stays.
    c.votes[sub.id] = { value = value, time = sub.time, counts = counts, when = when }
end

local function isTheirs(e, key)
    return e.theirs ~= nil and (e.theirs == ",*," or e.theirs:find("," .. key .. ",", 1, true) ~= nil)
end

local function markTheirs(e, key)
    if not isTheirs(e, key) then e.theirs = (e.theirs or ",") .. key .. "," end
end

-- Whether another player's recording c was made after the entry the data has: on a later game build, or on a later
-- day of the same build. A recording with no day (made before 0.14.3) is not known to be later.
local function newer(c, old)
    local mine, theirs = old.build or 0, c.build or 0
    return theirs > mine or (theirs == mine and c.day ~= nil and old.day ~= nil and c.day > old.day)
end

local function equal(a, b) return a == b end

local function samePlace(a, b)
    return a[1] == b[1] and math.abs(a[2] - b[2]) <= NEAR and math.abs(a[3] - b[3]) <= NEAR
end

local function showPlace(v) return ("map %d (%.3f, %.3f)"):format(v[1], v[2], v[3]) end

local SUPPLY = { limited = "limited supply", noLimit = "no limit" }

local function supplyOf(e, item)
    for k in pairs(SUPPLY) do
        if (e[k] or ""):find("," .. item .. ",", 1, true) then return k end
    end
end

local function setSupply(e, item, state)
    for k in pairs(SUPPLY) do
        local list = {}
        for _, id in ipairs(ids(e[k])) do if id ~= item then list[#list + 1] = id end end
        if k == state then list[#list + 1] = item end
        e[k] = list[1] and joinIds(list) or nil
    end
end

local FIELD_NAMES = { npc = "name", sub = "title", line = "profession (skill line)", zone = "zone" }

-- One NPC another player recorded, into the entry the data has: what adds up is added, the rest is a claim.
local function mergeSubmitted(kind, id, old, c, sub)
    mergeAbsent(old, c)
    mergeSpots(old, c)
    old.alliance, old.horde, old.full = old.alliance or c.alliance, old.horde or c.horde, old.full or c.full
    old.partial = not old.full and (old.partial or c.partial) or nil
    if old.items or c.items then old.items = joinIds(union(ids(old.items), ids(c.items))) end
    local who = ("%s %d %s"):format(kind:sub(1, -2), id, old.npc or "?")
    local late = newer(c, old)
    for _, k in ipairs({ "npc", "sub", "line", "zone" }) do
        if c[k] ~= nil then
            claim(("%s: %s"):format(who, FIELD_NAMES[k]), ("%s/%d/%s"):format(kind, id, k), sub, c[k], late or isTheirs(old, k), function() return old[k] end,
                function(v) old[k] = v markTheirs(old, k) end, equal, tostring, c)
        end
    end
    -- A rare NPC has several places, and each one seen is already among its spots.
    if not (old.rare or c.rare) then
        claim(who .. ": position", ("%s/%d/pos"):format(kind, id), sub, { c.uiMap, c.x, c.y }, late or isTheirs(old, "pos"),
            function() return { old.uiMap, old.x, old.y } end,
            function(v) old.uiMap, old.x, old.y = v[1], v[2], v[3] markTheirs(old, "pos") end, samePlace, showPlace, c)
    end
    for state in pairs(SUPPLY) do
        for _, item in ipairs(ids(c[state])) do
            claim(("%s: item %d"):format(who, item), ("%s/%d/i%d"):format(kind, id, item), sub, state, late or isTheirs(old, "i" .. item),
                function() return supplyOf(old, item) end,
                function(v) setSupply(old, item, v) markTheirs(old, "i" .. item) end, equal, function(v) return SUPPLY[v] end, c)
        end
    end
    -- A top rank seen for certain, or a higher one than was seen, adds to an uncertain one; two certain ones that
    -- differ are a claim.
    if c.topRank then
        if not old.topRank or (not old.topKnown and (c.topKnown or c.topRank > old.topRank)) then
            old.topRank, old.topKnown = c.topRank, c.topKnown
        elseif old.topKnown and c.topKnown then
            claim(who .. ": top rank", ("%s/%d/top"):format(kind, id), sub, c.topRank, late or isTheirs(old, "top"), function() return old.topRank end,
                function(v) old.topRank = v markTheirs(old, "top") end, equal, tostring, c)
        end
    end
end

-- A value as one word for the log and the decisions file, and back: "n:20", "s:Goldshire", "p:1429:0.5020:0.6010".
local function pack(v)
    if type(v) == "number" then return "n:" .. v end
    if type(v) == "table" then return ("p:%d:%.4f:%.4f"):format(v[1], v[2], v[3]) end
    return "s:" .. v
end

local function unpackValue(s)
    local kind, rest = s:match("^(%a):(.*)$")
    if kind == "n" then return tonumber(rest) end
    if kind == "s" and rest ~= "" then return rest end
    if kind == "p" then
        local uiMap, x, y = rest:match("^(%d+):([%d.]+):([%d.]+)$")
        if number(tonumber(uiMap), 1, 1e6) and number(tonumber(x), 0, 1) and number(tonumber(y), 0, 1) then
            return { tonumber(uiMap), tonumber(x), tonumber(y) }
        end
    end
end

-- Your decisions: [key] = { from = the data's value when you decided (packed; none while it is new), to = the value
-- you chose (packed) }. Kept in DECISIONS; a line of the last log with an x in its box is a new one.
local decisions = {}
do
    local f = io.open(DECISIONS)
    if f then
        for line in f:lines() do
            local key, from, to = line:match("^([^#\t][^\t]*)\t([^\t]*)\t([^\t]+)$")
            if key then decisions[key] = { from = from, to = to } end
        end
        f:close()
    end
    f = io.open(LOG)
    if f then
        for line in f:lines() do
            local key, to = line:match("^%s*%[%s*[xX]%s*%].*{{([^={}]+)=([^{}]+)}}%s*$")
            if key then decisions[key] = { to = to } end
        end
        f:close()
    end
end

-- Settles every claim, and returns the lines to print, for each line what every player recorded (for the log), and
-- how many values the players only confirmed. A value the data lacks is filled by the one most players gave (the
-- newest of equals).
local function settle()
    local lines, details, confirmed, merged = {}, {}, 0, 0
    local met = {}
    local labels = {}
    for label in pairs(claims) do labels[#labels + 1] = label end
    table.sort(labels)
    for _, label in ipairs(labels) do
        local c = claims[label]
        local has, agree, older, groups = c.get(), 0, 0, {}
        local players, said = {}, {}
        for player in pairs(c.votes) do players[#players + 1] = player end
        table.sort(players)
        for _, player in ipairs(players) do
            local vote, group = c.votes[player]
            local how = ""
            if has ~= nil and c.same(has, vote.value) then
                agree = agree + 1
                how = " (as the data has it)"
            elseif has ~= nil and not vote.counts then
                older = older + 1
                how = " (no newer than your recording: not counted)"
            end
            -- A value the data does not have can be chosen: a box to put an x in, and what the choice is.
            local same = has ~= nil and c.same(has, vote.value)
            said[#said + 1] = ("      %s player %s%s: %s%s%s"):format(same and "   " or "[ ]", player:sub(1, 6), vote.when,
                c.show(vote.value), how, same and "" or ("   {{%s=%s}}"):format(c.key, pack(vote.value)))
            if how == "" then
                for _, g in ipairs(groups) do
                    if not group and c.same(g.first, vote.value) then group = g end
                end
                if not group then
                    group = { first = vote.value, n = 0, time = 0 }
                    groups[#groups + 1] = group
                end
                group.n = group.n + 1
                if vote.time >= group.time then group.value, group.time = vote.value, vote.time end
            end
        end
        local shown = #lines
        table.sort(groups, function(a, b)
            if a.n ~= b.n then return a.n > b.n end
            return a.time > b.time
        end)
        local best, second = groups[1], groups[2]
        local d = decisions[c.key]
        local chosen = d and unpackValue(d.to)
        local was = d and d.from and d.from ~= "" and unpackValue(d.from)
        met[c.key] = true
        if chosen ~= nil and has ~= nil and c.same(has, chosen) then
            d.from = d.from or ""
            lines[#lines + 1] = ("  decided %s: the data has %s by your decision"):format(label, c.show(has))
        elseif chosen ~= nil and (not d.from or has == nil or (was and c.same(has, was))) then
            d.from = d.from or (has ~= nil and pack(has) or "")
            c.set(chosen)
            lines[#lines + 1] = ("  decided %s: %s by your decision, in place of %s"):format(label, c.show(chosen),
                has ~= nil and c.show(has) or "nothing")
        elseif d and chosen == nil then
            error(("%s: the decision for %s is not readable: %s"):format(DECISIONS, c.key, tostring(d.to)), 0)
        elseif d then
            lines[#lines + 1] = ("  STALE   %s: you decided on %s in place of %s, but the data now has %s. Not applied: delete the line for %s in tools/merge_decisions.tsv, or choose again"):format(
                label, c.show(chosen), was and c.show(was) or "?", c.show(has), c.key)
        elseif not best then
            if older > 0 then
                lines[#lines + 1] = ("  yours   %s: the data has %s (%d agree); %d no newer than your recording differ"):format(
                    label, c.show(has), agree, older)
            else
                confirmed = confirmed + 1
            end
        elseif has == nil then
            c.set(best.value)
            if second then
                lines[#lines + 1] = ("  filled  %s: %s from %d, of %d different values given"):format(label, c.show(best.value), best.n, #groups)
            end
        else
            local wins = best.n >= NEEDED and best.n > agree and not (second and second.n == best.n)
            local parts = {}
            for _, g in ipairs(groups) do parts[#parts + 1] = ("%s from %d"):format(c.show(g.value), g.n) end
            if older > 0 then parts[#parts + 1] = ("%d no newer than your recording differ"):format(older) end
            lines[#lines + 1] = ("  %s  %s: the data has %s (%d agree); %s"):format(wins and "MERGED" or "open  ", label,
                c.show(has), agree, table.concat(parts, "; "))
            if wins then
                c.set(best.value)
                merged = merged + 1
            end
        end
        if #lines > shown then details[#lines] = said end
    end
    -- Decisions no file given says anything about cannot be applied; they are kept.
    local unmet = {}
    for key, d in pairs(decisions) do
        if not met[key] then
            d.from = d.from or ""
            unmet[#unmet + 1] = key
        end
    end
    table.sort(unmet)
    return lines, details, confirmed, merged, unmet
end

local function saveDecisions()
    if not next(decisions) then return end
    local keys = {}
    for key in pairs(decisions) do keys[#keys + 1] = key end
    table.sort(keys)
    local text = {
        "# Your decisions on what other players recorded (tools/merge_npcs.lua): for a value, take this one, over the votes",
        "# and over your own recording. Made by putting an x in a box of MERGE-LOG.txt and running the merge again; applied",
        "# on every run while the data has the value it had then, or the one chosen. Delete a line to take it back.",
        "# value <tab> what the data had <tab> what you chose",
    }
    for _, key in ipairs(keys) do text[#text + 1] = ("%s\t%s\t%s"):format(key, decisions[key].from, decisions[key].to) end
    local f = assert(io.open(DECISIONS, "w"))
    f:write(table.concat(text, "\n"), "\n")
    f:close()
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
-- Which skills (by recipe) and rank prices (by "line:cap") came from other players' files; the rest are yours.
local submitted = { trainerLearn = {}, trainerRanks = {} }
for key, set in pairs(submitted) do
    local list = type(FP.NpcData) == "table" and type(FP.NpcData.submitted) == "table" and FP.NpcData.submitted[key]
    if type(list) == "string" and list:match("^,[%d:,]*,$") then
        for part in list:gmatch("[^,]+") do set[part] = true end
    end
end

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
local submissions = {}
for i = 1, #arg do
    local env = load(arg[i])
    local db = env.ProfessionsForeverDB
    if type(db) ~= "table" then error(arg[i] .. ": no ProfessionsForeverDB in this file", 0) end
    hiddenCredits = hiddenCredits + dropHiddenRecipes(db)
    local head = env.ProfessionsForeverExport
    if head == nil then
        add(incoming, db)
        addLearn(incoming, db)
        addRanks(incoming, db)
    else
        if not (type(head) == "table" and type(head.id) == "string" and head.id:match("^%x+$") and #head.id == 16
            and number(head.time, 1, 1e12) and type(head.locale) == "string") then
            error(arg[i] .. ": its ProfessionsForeverExport is not whole: decode the string again with tools/decode_export.py", 0)
        end
        local sub = { id = head.id, time = head.time, english = ENGLISH[head.locale] or false, set = newSet() }
        if not sub.english then
            for _, kind in ipairs(KINDS) do
                for _, e in pairs(type(db[kind]) == "table" and db[kind] or {}) do
                    if type(e) == "table" then e.npc, e.sub, e.zone, e.skill = nil, nil, nil, nil end
                end
            end
        end
        add(sub.set, db)
        addLearn(sub.set, db)
        addRanks(sub.set, db)
        for _, kind in ipairs(KINDS) do
            for _, c in pairs(sub.set[kind]) do c.theirs = nil end
        end
        submissions[#submissions + 1] = sub
    end
end
table.sort(submissions, function(a, b)
    if a.time ~= b.time then return a.time < b.time end
    return a.id < b.id
end)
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
-- Other players' files, after yours: first the NPCs new to the data (the oldest English file that has one gives its
-- entry), then every file into the entries the data has.
local foreignOnly = {}
for _, sub in ipairs(submissions) do
    for _, kind in ipairs(KINDS) do
        for id, c in pairs(sub.set[kind]) do
            if not data[kind][id] and sub.english then
                local copy = {}
                for k, v in pairs(c) do copy[k] = v end
                copy.theirs = ",*,"
                data[kind][id] = copy
            end
        end
    end
end
for _, sub in ipairs(submissions) do
    for _, kind in ipairs(KINDS) do
        for id, c in pairs(sub.set[kind]) do
            if data[kind][id] then
                mergeSubmitted(kind, id, data[kind][id], c, sub)
            else
                foreignOnly[("%s %d at map %d (%.3f, %.3f)"):format(kind:sub(1, -2), id, c.uiMap, c.x, c.y)] = true
            end
        end
    end
    for _, key in ipairs({ "trainerRecipes", "trainerNot", "questRecipes" }) do
        for recipe, list in pairs(sub.set[key]) do
            data[key][recipe] = union(data[key][recipe] or {}, list)
        end
    end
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
    submitted.trainerLearn[tostring(recipe)] = nil
end
-- A newly recorded rank price replaces the shipped one: Forever may have changed it.
for line, caps in pairs(incoming.trainerRanks) do
    local t = data.trainerRanks[line] or {}
    data.trainerRanks[line] = t
    for cap, cost in pairs(caps) do
        t[cap] = cost
        submitted.trainerRanks[line .. ":" .. cap] = nil
    end
end
-- Other players' skills and prices: one the data lacks is added, the dearer price for a recipe is kept as above, and
-- another skill or rank price is a claim, which counts only against one that came from other players too.
for _, sub in ipairs(submissions) do
    for recipe, e in pairs(sub.set.trainerLearn) do
        if data.trainerRecipes[recipe] or not (recipeData.RecipeFaction or {})[recipe] then
            local old, key = data.trainerLearn[recipe], tostring(recipe)
            if old then
                old[2] = math.max(old[2], e[2])
            else
                data.trainerLearn[recipe] = { e[1], e[2] }
                submitted.trainerLearn[key] = true
            end
            claim(("recipe %d: skill a trainer asks"):format(recipe), "learn/" .. recipe, sub, e[1], submitted.trainerLearn[key] == true,
                function() return data.trainerLearn[recipe][1] end,
                function(v) data.trainerLearn[recipe][1] = v submitted.trainerLearn[key] = true end, equal, tostring)
        end
    end
    for line, caps in pairs(sub.set.trainerRanks) do
        local t = data.trainerRanks[line] or {}
        data.trainerRanks[line] = t
        for cap, cost in pairs(caps) do
            local key = line .. ":" .. cap
            if not t[cap] then t[cap], submitted.trainerRanks[key] = cost, true end
            claim(("skill line %d: price of the rank to %d"):format(line, cap), "rank/" .. key, sub, cost, submitted.trainerRanks[key] == true,
                function() return t[cap] end, function(v) t[cap] = v submitted.trainerRanks[key] = true end, equal, tostring)
        end
    end
end
local claimLines, claimDetails, confirmed, mergedClaims, unmetDecisions = settle()
saveDecisions()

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

local ORDER = { "npc", "sub", "line", "zone", "uiMap", "x", "y", "alliance", "horde", "full", "partial", "ver", "build", "day", "topRank", "topKnown", "rare", "spots", "items", "limited", "noLimit", "absent", "theirs" }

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
if next(submitted.trainerLearn) or next(submitted.trainerRanks) then
    out[#out + 1] = "    -- Which of the skills (by recipe) and rank prices (by \"line:cap\") above came from other players' files and not"
    out[#out + 1] = "    -- the author's own recordings: tools/merge_npcs.lua lets other players' files replace only these."
    out[#out + 1] = ("    submitted = { trainerLearn = %q, trainerRanks = %q },"):format(
        "," .. table.concat(sortedKeys(submitted.trainerLearn), ",") .. ",", "," .. table.concat(sortedKeys(submitted.trainerRanks), ",") .. ",")
end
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
if submissions[1] then
    local players, notEnglish = {}, 0
    for _, sub in ipairs(submissions) do
        players[sub.id] = true
        if not sub.english then notEnglish = notEnglish + 1 end
    end
    -- The same lines go to the log, there with what each player recorded under every difference.
    local log = { ("Merge of %s: what other players' files say that the data does not."):format(os.date("%Y-%m-%d %H:%M")),
        "MERGED: replaced in the data. open: the data stays. yours: the data is your own recording and stays.",
        "To take a player's value: put an x in the [ ] before it and run the merge again with the same files. It is then",
        "kept in tools/merge_decisions.tsv and shows here as decided; delete its line there to take it back.", "" }
    local function say(line, detail)
        print(line)
        log[#log + 1] = line
        for _, d in ipairs(detail or {}) do log[#log + 1] = d end
    end
    say(("Other players: %d files from %d players (%d not English)"):format(#submissions, count(players), notEnglish))
    say(("  %d values they recorded are as the data has them"):format(confirmed))
    say(("  %d values differ; %d of those were merged (%d players have to agree, and more than agree with the data):"):format(
        #claimLines, mergedClaims, NEEDED))
    for i, line in ipairs(claimLines) do say(line, claimDetails[i]) end
    local only = sortedKeys(foreignOnly)
    if only[1] then
        say(("  %d NPCs only a client that is not English recorded were not added:"):format(#only))
        for _, line in ipairs(only) do say("    " .. line) end
    end
    if unmetDecisions[1] then
        say(("  %d of your decisions were not applied, since no file given says anything about the value:"):format(#unmetDecisions))
        for _, key in ipairs(unmetDecisions) do say("    " .. key) end
    end
    local lf = assert(io.open(LOG, "w"))
    lf:write(table.concat(log, "\n"), "\n")
    lf:close()
    print("What each player recorded for these is in MERGE-LOG.txt.")
end
if not submissions[1] and unmetDecisions[1] then
    print(("%d decisions in tools/merge_decisions.tsv were not applied: no other player's file was given"):format(#unmetDecisions))
end
print("Now run tools/gen_npcs.py to correct Data/RecipeSources.lua from these.")
if skippedNames > 0 then
    print(("%d recipes listed by name were skipped: open the game once with this version, then merge that file again"):format(skippedNames))
end
