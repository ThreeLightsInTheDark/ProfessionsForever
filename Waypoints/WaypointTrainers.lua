local _, FP = ...
local L = FP.L
local W = FP.Waypoint
local HasWord = W.HasWord

-- A trainer's profession is its skill line: `line` on a shipped entry and on one you recorded. Only a recording whose
-- window named no profession, of an NPC that is not shipped, goes by the words of its title. Those are matched in
-- English, so such a recording finds nothing on a client in another language.
-- Primary profession trainers are titled by rank and craft ("Expert Engineer"); the rest by "<Profession> Trainer".
-- [skill line] = { the profession, then its craft titles }
local TITLE_WORDS = {
    [202] = { "engineering", "engineer" }, [171] = { "alchemy", "alchemist" }, [164] = { "blacksmithing", "blacksmith" },
    [186] = { "mining", "miner" }, [182] = { "herbalism", "herbalist" }, [393] = { "skinning", "skinner" },
    [165] = { "leatherworking", "leatherworker" }, [197] = { "tailoring", "tailor" }, [333] = { "enchanting", "enchanter" },
    [755] = { "jewelcrafting", "jewelcrafter" }, [773] = { "inscription", "scribe" },
    [185] = { "cooking" }, [356] = { "fishing" }, [129] = { "first aid" },
}

-- Forever has four ranks, Apprentice to Artisan; each raises a profession's skill cap by 75, up to 300. A rank is
-- named here by the cap it gives: 75, 150, 225 or 300.
local RANK_STEP, MAX_CAP, RANK_GLOBALS = FP.RANK_STEP, FP.MAX_SKILL, FP.RANK_GLOBALS

-- The skill a rank's service asks for, and the cap that rank gives. Keep in step with RANK_CAPS in tools/gen_npcs.py.
local RANK_BY_SKILL = { [0] = 75, [50] = 150, [125] = 225, [200] = 300 }
local RANK_SKILL = {} -- [cap] = the skill that rank asks for
for skill, cap in pairs(RANK_BY_SKILL) do RANK_SKILL[cap] = skill end

local function Teaches(sub, line)
    local words = TITLE_WORDS[line]
    if not (sub and words) then return false end
    local low = sub:lower()
    if HasWord(low, words[1]) and HasWord(low, "trainer") then return true end
    for i = 2, #words do
        if HasWord(low, words[i]) then return true end
    end
    return false
end

-- The skill line of the profession the client names so (the trainer window gives a profession by its name in the
-- client's language); nil for any other name.
local function LineNamed(name)
    for _, lines in ipairs({ FP.PRIMARY_SKILLS, FP.SECONDARY_SKILLS }) do
        for _, line in ipairs(lines) do
            if C_TradeSkillUI.GetTradeSkillDisplayName(line) == name then return line end
        end
    end
end

-- The rank worth visiting a trainer for: your current one, the next once you've hit its cap, or Apprentice to learn
-- the profession.
local function WantedCap(line)
    for _, p in ipairs(FP:GetProfessions()) do
        if p.skillLine == line and (p.maxRank or 0) > 0 then
            local cap = p.maxRank
            if (p.rank or 0) >= cap then cap = cap + RANK_STEP end
            return math.min(cap, MAX_CAP)
        end
    end
    return RANK_STEP
end

-- Rule 1 (the owner's, 2026-12-04): a trainer titled by rank teaches the ranks below its own. Betty Quin, Journeyman
-- Enchanter, teaches Apprentice; an Expert teaches up to Journeyman, an Artisan up to Expert, a Master all four.
-- Only what a trainer's window was seen to offer, or not to, overrides it. The 1.12 lists agree for 125 of the 139
-- trainers so titled; 11 of the rest are the specialization trainers ("Master Gnome Engineer"), who teach few ranks
-- or none, so only a title of exactly a rank and a craft counts.
-- [the title's first word] = the cap of the rank it names; Master stands one rank above Artisan. English too: a
-- title you recorded on a client in another language names no rank here, and the shipped entry's title is read.
local TITLE_CAPS = { journeyman = 150, expert = 225, artisan = 300, master = 375 }

local function TitleCap(sub)
    return sub and TITLE_CAPS[sub:lower():match("^(%a+) %a+$")]
end

-- What a trainer's window showed is kept on its entry (yours, and the shipped recordings of other players):
--   topRank: the highest rank seen in its rank box, by cap (0: its window has no rank box, so it teaches none);
--   topKnown: true when that is its top rank for certain, and not just the highest a visitor has been shown.
-- A trainer nobody has seen goes by its title, and one with no rank in its title ("Mining Trainer", "Superior Cook",
-- or none at all) by classicRanks, a ",75,150," list of every rank the classic database has for it (shipped entries
-- only).

-- True when the trainer teaches the rank, false when it is known not to, nil when nothing says either way. What you
-- have seen in game comes first, then other players' recordings, then the title's rank, then the classic database.
-- `sub`: the trainer's title, for one with no entry.
function W.TeachesRank(npcId, cap, sub)
    local mine, shipped = FP.db.trainers[npcId], FP.NpcData.trainers[npcId]
    for _, e in ipairs({ mine or false, shipped or false }) do
        if e and e.topRank then
            if cap <= e.topRank then return true end
            if e.topKnown then return false end
        end
    end
    local titleCap = TitleCap(mine and mine.sub) or TitleCap(shipped and shipped.sub or sub)
    if titleCap then return cap < titleCap end
    local classic = shipped and shipped.classicRanks
    if classic then return classic:find("," .. cap .. ",", 1, true) ~= nil end
end

-- Your skill in a profession, by its skill line; 0 when you don't have it.
local function SkillIn(line)
    for _, p in ipairs(FP:GetProfessions()) do
        if p.skillLine == line then return p.rank or 0 end
    end
    return 0
end

-- Whether the trainer trains you at that skill. ForeverTDB has the skill a trainer asks for before it trains you at
-- all (minSkill): what its "Train me" option asks for (Georgio Bolero, Artisan Tailor: 125), or, for one whose every
-- spell needs more (the blacksmithing specialization trainers), the least those spells ask for.
function W.TrainsAt(npcId, skill)
    local t = FP.NpcData.trainers[npcId]
    return not (t and t.minSkill and t.minSkill > skill)
end

-- Whether the trainer stands inside a dungeon (Annora in Uldaman): the shipped data says, also for one you recorded.
local function InDungeon(npcId)
    local t = FP.NpcData.trainers[npcId]
    return t ~= nil and t.dungeon ~= nil
end

local function Filter(list, pred)
    local out = {}
    for _, c in ipairs(list) do if pred(c) then out[#out + 1] = c end end
    return out
end

-- First Aid, Cooking and Fishing need a skill book from a vendor for Expert, and a quest for Artisan.
-- Keep these ids in step with SKILL_BOOKS and ARTISAN_NPCS in tools/gen_npcs.py, which adds them to the shipped data.
local EXPERT_BOOKS = { [129] = 16084, [185] = 16072, [356] = 16083 }
local JOURNEYMAN_CAP, BOOK_MIN_SKILL = 150, 125
-- Who ends the Artisan quest: First Aid has a doctor for each faction (Gustaf, Gregory), Cooking has Dirge, Fishing has Nat Pagle.
local ARTISAN_NPCS = { [129] = { 12939, 12920 }, [185] = { 8125 }, [356] = { 12919 } }
local EXPERT_CAP, ARTISAN_MIN_SKILL = 225, 225

-- The book to buy for a secondary profession's next rank, once its skill is high enough to read it.
function W.SkillBook(skillLine, rank, maxRank)
    local book = EXPERT_BOOKS[skillLine]
    if book and maxRank == JOURNEYMAN_CAP and (rank or 0) >= BOOK_MIN_SKILL then return book end
end

-- The book that teaches a rank, for a secondary profession's Expert; nil for a rank a trainer teaches.
function W.RankBook(skillLine, cap)
    return cap == EXPERT_CAP and EXPERT_BOOKS[skillLine] or nil
end

function W.SkillBookName(book)
    local name = C_Item.GetItemNameByID(book)
    if not name then C_Item.RequestLoadItemDataByID(book) end
    return name or L["a skill book"]
end

local function GoToSkillBook(book, profession)
    local name = W.SkillBookName(book)
    FP:Print(L["%s needs a skill book from a vendor, not a trainer: %s."]:format(profession, name))
    if W:VendorNavAvailable(book) then return W:NearestVendor(book) end
    FP:Print(L["No known location for %s."]:format(name))
end

-- The places of your faction where the Artisan quest ends.
local function ArtisanSpots(skillLine)
    local out = {}
    for _, id in ipairs(ARTISAN_NPCS[skillLine] or {}) do
        local e = FP.NpcData.artisan[id]
        if e and W.Usable(e) then out[#out + 1] = { id = id, name = e.npc, uiMap = e.uiMap, x = e.x, y = e.y, area = e.zone } end
    end
    return out
end

-- The NPC to see for a secondary profession's Artisan rank, once it is capped at Expert and 225 skill.
function W.ArtisanQuest(skillLine, rank, maxRank)
    if maxRank == EXPERT_CAP and (rank or 0) >= ARTISAN_MIN_SKILL then return ArtisanSpots(skillLine)[1] end
end

local function GoToArtisan(skillLine, profession)
    local pick, dist = W.PickNearest(ArtisanSpots(skillLine))
    if not pick then return end
    local where = W.Where(pick.name, pick.area)
    W.PlaceNearest(pick, dist, ("%s (%s)"):format(where, profession),
        "Artisan %s is a quest, not a trainer: %s (about %d yards)", "Artisan %s is a quest, not a trainer: %s (on another continent)",
        profession, where)
end

-- Recorded and shipped trainers for the profession. A recording that names no profession goes by the shipped
-- entry's, and by its title when there is none. An NPC that only grants a recipe from its dialog (`grants` in the
-- shipped data: Jhordy Lapforge) is no trainer of the profession, and is left out.
local function TrainerCandidates(line, profession)
    local cands = {}
    for id, t in W.Known("trainers") do
        local shipped = FP.NpcData.trainers[id]
        local known = t.line or shipped and shipped.line
        if W.Usable(t, "trainers", id) and not t.grants and (known == line or not known and Teaches(t.sub, line)) then
            cands[#cands + 1] = { id = id, sub = t.sub or profession, uiMap = t.uiMap, x = t.x, y = t.y, name = t.npc, area = t.zone }
        end
    end
    return cands
end

-- Waypoint to the nearest trainer of the profession (its skill line) for the rank worth a visit now, or, with `cap`,
-- for the rank with that cap (the leveling route's rank steps: 150 for Journeyman), whatever the character's rank is.
function W:NearestTrainer(line, cap)
    if not self:CheckNav() then return end
    local profession = C_TradeSkillUI.GetTradeSkillDisplayName(line)
    for _, p in ipairs(FP:GetProfessions()) do
        if p.skillLine == line then
            local book = W.SkillBook(p.skillLine, p.rank, p.maxRank)
            if cap then book = cap == EXPERT_CAP and EXPERT_BOOKS[p.skillLine] or nil end
            if book then return GoToSkillBook(book, profession) end
            local quest = W.ArtisanQuest(p.skillLine, p.rank, p.maxRank)
            if cap then quest = cap == MAX_CAP and ARTISAN_NPCS[p.skillLine] ~= nil end
            if quest then return GoToArtisan(p.skillLine, profession) end
        end
    end
    local cands = TrainerCandidates(line, profession)
    -- Trainers known to teach the rank you need; failing that, the ones nothing is known about.
    -- A rank asked for by its cap may be one you train later (the route's Train Artisan at 150 skill): its trainers
    -- are the ones that train you once you have the skill it asks, not only those that do now.
    local wanted, skill = cap or WantedCap(line), SkillIn(line)
    if cap then skill = math.max(skill, RANK_SKILL[cap]) end
    cands = Filter(cands, function(c) return W.TrainsAt(c.id, skill) end)
    local pool = Filter(cands, function(c) return W.TeachesRank(c.id, wanted, c.sub) == true end)
    if #pool == 0 then pool = Filter(cands, function(c) return W.TeachesRank(c.id, wanted, c.sub) == nil end) end

    if #pool == 0 then return FP:Print(L["No known %s trainer location. Visit one and it will be remembered."]:format(profession)) end
    -- A trainer inside a dungeon (Annora in Uldaman) only when no other teaches the rank.
    local outside = Filter(pool, function(c) return not InDungeon(c.id) end)
    if #outside > 0 then pool = outside end
    -- Nearest first; asked again while the waypoint stands, the next one.
    local label = ("%s (%s)"):format(profession, _G[RANK_GLOBALS[wanted / RANK_STEP]])
    W.PlaceNext("trainer:" .. line .. ":" .. wanted, W.SortNearest(pool),
        function(where, pick) return ("%s (%s)"):format(where, pick.sub) end, label)
end

---------------------------------------------------------------------------
-- Every trainer window you open is recorded, so recipes can later say who teaches them.
---------------------------------------------------------------------------
-- Adds npcId to a "1,2,3" list; the second return is false when it was already there.
local function AddId(list, npcId)
    if not list then return tostring(npcId), true end
    for v in list:gmatch("%d+") do
        if tonumber(v) == npcId then return list, false end
    end
    return list .. "," .. npcId, true
end

local function HasId(list, npcId)
    return ("," .. (list or "") .. ","):find("," .. npcId .. ",", 1, true) ~= nil
end

-- Takes npcId out of a "1,2,3" list; nil when nothing is left.
local function DropId(list, npcId)
    local out
    for v in (list or ""):gmatch("%d+") do
        if tonumber(v) ~= npcId then out = out and (out .. "," .. v) or v end
    end
    return out
end

-- Adds the trainers in a "1,2,3" list that are of your faction and not in `seen` yet, but for those in `skip`.
-- `seen`: [npc id] = its entry, for the ids already added.
local function AddUsable(out, seen, ids, skip)
    for v in (ids or ""):gmatch("%d+") do
        local id = tonumber(v)
        local t = not seen[id] and not HasId(skip, id) and W.KnownEntry("trainers", id)
        if t and W.Usable(t, "trainers", id) then
            seen[id] = t
            W.trainerIds[t] = id
            out[#out + 1] = t
        end
    end
end

-- [recipe ID] = its profession's skill line, from the list of every profession's recipes.
local recipeLine
local function RecipeLine(recipeID)
    if not recipeLine then
        recipeLine = {}
        for line in pairs(FP.RecipeLines) do
            for _, id in ipairs(FP.LineRecipes(line)) do recipeLine[id] = line end
        end
    end
    return recipeLine[recipeID]
end
W.RecipeLine = RecipeLine

-- Every recorded or shipped trainer of your faction that teaches the recipe (the built-in sources, your own
-- recordings and other players' shipped ones, all by the recipe's ID): the ones that train you at your skill
-- (W.TrainsAt) nearest first, those inside a dungeon after the others, then the ones that don't yet, nearest first.
-- A trainer whose full list you saw without the recipe is left out.
function W:TrainersFor(recipeID)
    local all, seen, skip = {}, {}, FP.db.trainerNot[recipeID]
    AddUsable(all, seen, W.SourceIds(recipeID, "T"), skip)
    AddUsable(all, seen, FP.db.trainerRecipes[recipeID])
    AddUsable(all, seen, FP.NpcData.trainerRecipes[recipeID], skip)
    local idOf = {}
    for id, t in pairs(seen) do idOf[t] = id end
    local skill, out, inside, later = SkillIn(RecipeLine(recipeID)), {}, {}, {}
    for _, t in ipairs(W.SortNearest(all)) do
        local list = not W.TrainsAt(idOf[t], skill) and later or InDungeon(idOf[t]) and inside or out
        list[#list + 1] = t
    end
    for _, rest in ipairs({ inside, later }) do
        for _, t in ipairs(rest) do out[#out + 1] = t end
    end
    return out
end

-- The skill a trainer of the recipe asks for before it trains you at all, while yours in the recipe's profession is
-- below it; nil for one that trains you now.
function W.TrainerAsks(recipeID, npcId)
    if W.TrainsAt(npcId, SkillIn(RecipeLine(recipeID))) then return end
    return FP.NpcData.trainers[npcId].minSkill
end

-- Whether any trainer, of either faction, teaches the recipe: one the data names that you have not seen without it.
function W.HasTrainer(recipeID)
    if FP.db.trainerRecipes[recipeID] then return true end
    local skip = FP.db.trainerNot[recipeID]
    for _, ids in ipairs({ W.SourceIds(recipeID, "T") or "", FP.NpcData.trainerRecipes[recipeID] or "" }) do
        for v in ids:gmatch("%d+") do
            if not HasId(skip, tonumber(v)) then return true end
        end
    end
    return false
end

-- What a trainer asks for a rank of a profession, by the cap it gives, in copper, and whether that was seen in
-- Forever (else it is 1.12's): what your own trainer windows showed, then other players' recordings, then the
-- built-in data. Nil when nothing is known.
function W.RankPrice(skillLine, cap)
    local own, recorded = FP.db.trainerRanks[skillLine], FP.NpcData.trainerRanks[skillLine]
    local seen = own and own[cap] or recorded and recorded[cap]
    if seen then return seen, true end
    local built = FP.RankTrainerPrices[skillLine] and FP.RankTrainerPrices[skillLine][cap]
    if built then return built[1], built[2] or false end
end

-- What a trainer asks for the recipe: the skill, the cost in copper, and whether that was seen in Forever (else it
-- is 1.12's and may be off). What your own trainer windows showed comes first, then other players' recordings,
-- then the built-in data. Nil when nothing is known.
function W.TrainerLearn(recipeID)
    local seen = FP.db.trainerLearn[recipeID] or FP.NpcData.trainerLearn[recipeID]
    if seen then return seen[1], seen[2], true end
    local learn = FP.RecipeTrainerLearn[recipeID]
    if learn then return learn[1], learn[2], learn[3] or false end
end

-- 1.12's NPCs have ids below this; Forever's own start far above it.
local CLASSIC_IDS = 20000

-- Older versions recorded trainers by the name their window gave a recipe and by the item it makes, vendors' recipes
-- by name, and class trainers too. Once, on login: the lists move to recipe IDs (names that are no recipe, such as
-- rank and class spells, drop out), a vendor's recipes are read from its stock from now on, and the 1.12 trainers
-- with no profession that the built-in data doesn't list as profession trainers are forgotten.
function W:MoveOldRecordings()
    local db = FP.db
    if not (db.trainerItems or type(next(db.trainerRecipes)) == "string") then return end
    local perNpc = {}
    local function Add(list, service)
        for v in list:gmatch("%d+") do
            local npcId = tonumber(v)
            perNpc[npcId] = perNpc[npcId] or {}
            table.insert(perNpc[npcId], service)
        end
    end
    for name, list in pairs(db.trainerRecipes) do Add(list, { name = name }) end
    for item, list in pairs(db.trainerItems or {}) do Add(list, { item = item }) end
    local byRecipe = {}
    for npcId, services in pairs(perNpc) do
        for _, id in ipairs(W.TaughtRecipes(services)) do byRecipe[id] = (AddId(byRecipe[id], npcId)) end
    end
    db.trainerRecipes, db.trainerItems = byRecipe, nil
    for npcId, entry in pairs(db.trainers) do
        if npcId < CLASSIC_IDS and not entry.skill and not FP.NpcData.trainers[npcId] then db.trainers[npcId] = nil end
    end
    for _, vendor in pairs(db.vendors) do vendor.recipes = nil end
end

-- Versions up to 0.11.2 kept a trainer's profession by its name in the client's language (`skill`). On login it
-- moves to the skill line (`line`), which reads the same on every client. Runs after W:MoveOldRecordings.
function W:MoveSkillNames()
    for _, entry in pairs(FP.db.trainers) do
        if entry.skill then entry.line, entry.skill = entry.line or LineNamed(entry.skill), nil end
    end
end

local function UnitSubtitle()
    local data = C_TooltipInfo.GetUnit("npc")
    local line = data and data.lines and data.lines[2]
    return line and line.leftText
end

-- Versions up to 0.10.9 kept two lists per trainer, the ranks seen offered and not offered. Those written before
-- 0.10.7 were wrong (the rank a window showed was taken for the one after yours, whichever it was), and nothing tells
-- them from the later ones, so the lists are dropped on login. A trainer's next visit notes its top rank.
function W:DropRankLists()
    for _, entry in pairs(FP.db.trainers) do entry.ranks, entry.noRanks = nil, nil end
end

-- A trainer's window shows one rank in a box of its own, the highest it teaches that you can learn or already know,
-- and its other ranks as rows at the top of the list, before the recipes. The skill a rank's service asks for tells
-- which rank it is. Seen 2026-12-04: Betty Quin, Journeyman Enchanter, has Apprentice in the box and no rank rows;
-- Lucan Cordell, Expert Enchanter, has Journeyman in the box and an Apprentice row; Charles Worth, Expert Tailor,
-- shows a character without Tailoring Apprentice in the box and Journeyman and Expert rows, so he teaches Expert
-- against his title.
-- A list that hides nothing shows every rank the trainer teaches, so the highest of them is its top rank for certain
-- (none at all: it teaches no rank). A filtered list only says the trainer teaches at least the highest rank seen.
-- `step` is the box's service index, or nil; `rows` the caps of the rank rows; `whole` whether the list hides nothing.
local function RecordRanks(entry, step, rows, whole)
    local top
    if step then
        top = RANK_BY_SKILL[select(2, GetTrainerServiceSkillReq(step))]
        if not top then return end
        entry.line = entry.line or LineNamed(GetTrainerServiceSkillLine(step))
    end
    for _, cap in ipairs(rows) do top = math.max(top or 0, cap) end
    if whole then
        entry.topRank, entry.topKnown = top or 0, true
    elseif top and top > (entry.topRank or -1) then
        entry.topRank, entry.topKnown = top, nil
    end
end

-- [npc id] = { recipe IDs } the shipped data names that trainer for, built on the first trainer visit.
local credited

local function Credited(npcId)
    if not credited then
        credited = {}
        local function Add(recipeID, ids)
            for v in ids:gmatch("%d+") do
                local id = tonumber(v)
                credited[id] = credited[id] or {}
                credited[id][recipeID] = true
            end
        end
        for recipeID in pairs(FP.RecipeSources) do Add(recipeID, W.SourceIds(recipeID, "T") or "") end
        for recipeID, ids in pairs(FP.NpcData.trainerRecipes) do Add(recipeID, ids) end
    end
    return credited[npcId] or {}
end

-- A trainer's list with nothing filtered out shows every recipe it teaches, known ones included. A recipe the data
-- or an earlier visit names this trainer for that is not in such a list is not taught here: the 1.12 data has
-- trainers for recipes Forever only teaches from a recipe item. `from` is [recipe ID] = its service in the list.
-- Returns how many recipes were newly noted.
local function RecordNotTaught(npcId, from)
    local db, missing, noted = FP.db, {}, 0
    for recipeID in pairs(Credited(npcId)) do
        if not from[recipeID] then missing[recipeID] = true end
    end
    for recipeID, ids in pairs(db.trainerRecipes) do
        if not from[recipeID] and HasId(ids, npcId) then missing[recipeID] = true end
    end
    for recipeID in pairs(missing) do
        local ids, added = AddId(db.trainerNot[recipeID], npcId)
        db.trainerNot[recipeID], db.trainerRecipes[recipeID] = ids, DropId(db.trainerRecipes[recipeID], npcId)
        if added then noted = noted + 1 end
    end
    return noted
end

-- A trainer charges 10% less from Honored with its faction. In Forever Friendly pays the full price and Honored gets
-- 10% (as the WhatsTraining addon found on build 1.60.1.70205); Revered and Exalted are taken to get the same, as in
-- 1.12. UnitReaction gives the standing with the open trainer's own faction: 6 is Honored.
local HONORED, DISCOUNT = 6, 10

-- The trainer's own price behind a discounted one: the price that, less the discount, gives `cost` (rounded either
-- way, as it isn't known which the server does). Prices are multiples of 5 copper, so such a one is taken first.
local function BasePrice(cost)
    local about = math.floor(cost * 100 / (100 - DISCOUNT))
    local fits
    for base = about - 1, about + 2 do
        local less = base * (100 - DISCOUNT) / 100
        if math.floor(less) == cost or math.floor(less + 0.5) == cost then
            if base % 5 == 0 then return base end
            fits = fits or base
        end
    end
    return fits or cost
end

-- Notes what the trainer asks for its ranks, `prices` = [cap] = cost in copper, for the leveling route's totals:
-- the trainer's own price, a reputation discount taken back out as for recipes. A price of nothing isn't kept, as it
-- isn't known whether a rank you already have shows its price.
local function RecordRankPrices(line, prices, reaction)
    if not line then return end
    for cap, cost in pairs(prices) do
        if cost > 0 then
            local t = FP.db.trainerRanks[line] or {}
            FP.db.trainerRanks[line] = t
            t[cap] = reaction >= HONORED and BasePrice(cost) or cost
        end
    end
end

local function ScanTrainer()
    if not IsTradeskillTrainer() then return end -- class, riding and weapon trainers are none of our business
    -- The trainer itself is remembered whether or not the client lets us read its recipe list.
    local entry, npcId, isNew = W.Remember("trainers")
    if not entry then return end
    local sub = UnitSubtitle()
    entry.sub = sub and sub:gsub("^<(.*)>$", "%1") or entry.sub
    local npc = entry.npc
    if isNew then FP:Print(L["Remembered trainer: %s (%s)"]:format(npc or "?", entry.sub or "?")) end

    local services, skills = {}, {}
    local step = GetTrainerServiceStepIndex()
    for i = 1, GetNumTrainerServices() do
        local name, serviceType = GetTrainerServiceInfo(i)
        if name and serviceType ~= "header" and i ~= step then
            local link = GetTrainerServiceItemLink(i)
            -- A profession trainer's recipes name their skill, which doubles as the trainer's profession.
            local skill, rank = GetTrainerServiceSkillReq(i)
            services[#services + 1] = { name = name, item = link and C_Item.GetItemInfoInstant(link), rank = rank,
                cost = GetTrainerServiceCost(i), line = not link and GetTrainerServiceSkillLine(i) or nil }
            if type(skill) == "string" and skill ~= "" then skills[skill] = (skills[skill] or 0) + 1 end
        end
    end
    local learned = 0
    local reaction = UnitReaction("npc", "player") or 0
    local taught, from = W.TaughtRecipes(services)
    for _, id in ipairs(taught) do
        local ids, added = AddId(FP.db.trainerRecipes[id], npcId)
        if added then learned = learned + 1 end
        FP.db.trainerRecipes[id] = ids
        -- What this trainer asks for the recipe: the skill, and the trainer's own price. A character with the
        -- reputation discount is charged less: the discount is taken back out, and what it was charged and its
        -- standing are kept beside it, to check the rate against.
        local service = from[id]
        if service.rank and service.cost then
            FP.db.trainerLearn[id] = reaction >= HONORED and { service.rank, BasePrice(service.cost), service.cost, reaction }
                or { service.rank, service.cost }
        end
        FP.db.trainerNot[id] = DropId(FP.db.trainerNot[id], npcId) -- seen now, whatever an earlier visit noted
    end
    -- An empty list is one the client has not filled yet, not a trainer that teaches nothing.
    local complete = taught[1] and GetTrainerServiceTypeFilter("available") and GetTrainerServiceTypeFilter("unavailable")
        and GetTrainerServiceTypeFilter("used")
    local noted = complete and RecordNotTaught(npcId, from) or 0
    --@debug@
    -- For collecting data: says whether this visit counted as the trainer's whole list, and which filter hid part.
    FP:Print(("Trainer scan: %d recipes, %s (Available %s, Unavailable %s, Already Known %s)"):format(#taught,
        complete and "whole list" or "NOT the whole list", tostring(GetTrainerServiceTypeFilter("available")),
        tostring(GetTrainerServiceTypeFilter("unavailable")), tostring(GetTrainerServiceTypeFilter("used"))))
    --@end-debug@
    if complete then entry.full = true end -- its whole list has been seen: tools/coverage_report.lua counts on it
    local top, topN = nil, 0
    for skill, n in pairs(skills) do if n > topN then top, topN = skill, n end end
    entry.line = top and LineNamed(top) or entry.line -- a list with every recipe learned and hidden names no skill
    local lineName = entry.line and C_TradeSkillUI.GetTradeSkillDisplayName(entry.line)
    -- The rank rows: at the top of the list, before the first recipe, each making no item, of the trainer's
    -- profession, and asking the skill a rank asks.
    local isRecipe, rows, prices = {}, {}, {}
    for _, service in pairs(from) do isRecipe[service] = true end
    for _, service in ipairs(services) do
        if isRecipe[service] then break end
        local cap = service.line and service.line == lineName and RANK_BY_SKILL[service.rank]
        if cap then
            rows[#rows + 1] = cap
            prices[cap] = service.cost
        end
    end
    -- With its rank filtered out of the list, the box's index lies past the list's end (28 of 18 at Lucan Cordell
    -- with Already Known unticked, 2026-12-04): what it points at is then not a row of the list, and is left unread.
    local boxHidden = step and step > GetNumTrainerServices()
    RecordRanks(entry, not boxHidden and step or nil, rows, complete and not boxHidden)
    local boxCap = step and not boxHidden and RANK_BY_SKILL[select(2, GetTrainerServiceSkillReq(step))]
    if boxCap then prices[boxCap] = (GetTrainerServiceCost(step)) end
    RecordRankPrices(entry.line, prices, reaction)
    FP.GuidePanel:Invalidate() -- the leveling route goes by the skill a trainer asks
    if learned > 0 then FP:Print(L["Learned %d recipes from %s."]:format(learned, npc)) end
    if noted > 0 then FP:Print(L["Noted %d recipes that %s does not teach."]:format(noted, npc)) end
end

-- TRAINER_UPDATE can fire in bursts; scan once after it settles.
local scanPending
local function ScanSoon()
    scanPending = false
    if UnitExists("npc") then ScanTrainer() end
end
local function OnTrainerEvent()
    if scanPending then return end
    scanPending = true
    C_Timer.After(0.3, ScanSoon)
end
FP:RegisterEvent("TRAINER_SHOW", OnTrainerEvent)
FP:RegisterEvent("TRAINER_UPDATE", OnTrainerEvent)
