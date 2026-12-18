local addonName, FP = ...
local W = FP.Waypoint

-- Each recording notes the addon version and game build that made it; tools/merge_npcs.lua lets newer recordings win.
local VERSION = C_AddOns.GetAddOnMetadata(addonName, "Version")
local BUILD = tonumber((select(2, GetBuildInfo())))

-- NPCs you open (trainers, bankers, vendors) are recorded in FP.db[kind] by npc id. The saved data is
-- account-wide, so each entry notes which factions have used it. FP.NpcData (Data/Npcs.lua) ships the
-- same tables, merged from players' recordings by tools/merge_npcs.lua.
local function Round(v) return math.floor(v * 10000 + 0.5) / 10000 end

-- Data/ClassicNpcs.lua (from classic-db) fills in the NPCs no player has recorded; recordings win.
do
    local classic, data = FP.ClassicNpcs, FP.NpcData
    for _, kind in ipairs({ "trainers", "bankers", "vendors" }) do
        for id, entry in pairs(classic[kind]) do
            -- The classic database's list of a trainer's ranks stays beside whatever players recorded of them, and so
            -- does the skill ForeverTDB says it asks for before it trains you.
            local ranks, minSkill = entry.ranks, entry.minSkill
            entry.ranks = nil
            local recorded = data[kind][id]
            if recorded then
                -- A recording only knows the faction that made it; the classic database knows who else the NPC serves.
                recorded.alliance, recorded.horde = recorded.alliance or entry.alliance, recorded.horde or entry.horde
                recorded.line = recorded.line or entry.line -- a trainer's profession, when its window named none
            else
                data[kind][id] = entry
            end
            data[kind][id].classicRanks = ranks
            data[kind][id].dungeon = entry.dungeon -- inside a dungeon, whoever recorded it
            data[kind][id].minSkill = minSkill
            -- A vendor's 1.12 stock and its limited part, for Have Main Materials when no recording says (W:SoldWithoutLimit).
            data[kind][id].classicStock, data[kind][id].classicLimited = entry.items, entry.limited
        end
    end
    data.artisan = classic.artisan
    FP.ClassicNpcs = nil
end

-- A recipe's shipped sources of the given kinds (Data/RecipeSources.lua: "T" trainers, "VL" vendors) as one "id,id"
-- list, whichever database each id comes from; nil when it has none.
local sourceIds = {} -- [kinds][recipe ID] = the list, false for none: the shipped data never changes
function W.SourceIds(recipeID, kinds)
    local byRecipe = sourceIds[kinds]
    if not byRecipe then byRecipe = {} sourceIds[kinds] = byRecipe end
    local out = byRecipe[recipeID]
    if out == nil then
        for kind, ids in (FP.RecipeSources[recipeID] or ""):gmatch("(%u)%l:([%d,]+)") do
            if kinds:find(kind, 1, true) then out = out and (out .. "," .. ids) or ids end
        end
        byRecipe[recipeID] = out or false
    end
    return out or nil
end

-- A trainer's window names each recipe by what it makes ("Steel Bar" for Smelt Steel), or by its own name when it
-- makes nothing (an enchant). Recordings are kept by recipe ID, so a service is matched to recipes here: by the item
-- it makes when the window gives one, else by its name, in the client's own language. The item comes first because
-- names are shared: the client has a second Black Mageweave Vest recipe (439086, for an item that is not in the
-- game) beside the real one (12048, item 9998), and matching by name credited the trainer with both.
local byName, byItem, lineOf

local function IndexRecipes()
    byName, byItem, lineOf = {}, {}, {}
    local function Add(map, key, id)
        local list = map[key]
        if not list then list = {} map[key] = list end
        list[#list + 1] = id
    end
    for line, list in pairs(FP.RecipeLines) do
        for v in list:gmatch("%d+") do
            local id = tonumber(v)
            lineOf[id] = line
            local name, made = C_Spell.GetSpellName(id), FP.RecipeOutputs[id]
            if name then Add(byName, name, id) end
            if made then Add(byItem, made, id) end
        end
    end
end

-- The recipe IDs one trainer teaches, from its services as { { name = , item = }, ... } (either may be missing). A
-- name or item that recipes of several professions share (a Gold Bar is smelted and transmuted) counts for the
-- profession most of the trainer's list belongs to. The second result is [recipe ID] = the service it came from.
function W.TaughtRecipes(services)
    if not byName then IndexRecipes() end
    local found, lines = {}, {}
    for i, s in ipairs(services) do
        local ids = s.item and byItem[s.item] or s.name and byName[s.name]
        found[i] = ids or false
        if ids and #ids == 1 then lines[lineOf[ids[1]]] = (lines[lineOf[ids[1]]] or 0) + 1 end
    end
    local top, topN = nil, 0
    for line, n in pairs(lines) do if n > topN then top, topN = line, n end end
    local out, seen = {}, {}
    for i, ids in ipairs(found) do
        for _, id in ipairs(ids or {}) do
            if not seen[id] and (#ids == 1 or not top or lineOf[id] == top) then
                seen[id] = services[i]
                out[#out + 1] = id
            end
        end
    end
    return out, seen
end

-- Returns the entry, the npc id and whether it is new; nil when no NPC is open or it has no known position.
-- Every visit refreshes the entry, position included, so an NPC that moved is corrected.
function W.Remember(kind)
    local npcId = W.NpcID()
    if not npcId then return end
    local set = FP.db[kind]
    local entry = set[npcId]
    local isNew = entry == nil
    local uiMap, x, y = W.NpcLocation(npcId)
    if isNew then
        if not uiMap then return end
        entry = {}
        set[npcId] = entry
    end
    if uiMap then entry.uiMap, entry.x, entry.y = uiMap, Round(x), Round(y) end
    entry.npc = UnitName("npc")
    -- The zone the game names where you stand ("City of Dalaran"), which Questie may file under a parent zone.
    entry.zone = GetRealZoneText()
    entry.ver, entry.build = VERSION, BUILD
    local faction = UnitFactionGroup("player")
    if faction then entry[faction:lower()] = true end
    return entry, npcId, isNew
end

-- Whether your faction can use the NPC. Your own recording only notes the factions you opened it with, so the
-- shipped entry for the same NPC (kind, id) also counts: a neutral vendor recorded on one faction serves the other.
function W.Usable(entry, kind, id)
    local faction = UnitFactionGroup("player")
    if not faction or entry[faction:lower()] == true then return true end
    local shipped = kind and FP.NpcData[kind][id]
    return shipped ~= nil and shipped[faction:lower()] == true
end

-- A vendor a player puts down (FP.NotVendors, from tools/not_vendors.tsv: a Repair Bot): never recorded, and one
-- recorded before that list had it is never listed.
local function Placed(kind, npcId) return kind == "vendors" and FP.NotVendors[npcId] end

-- A recorded or shipped entry; yours win.
function W.KnownEntry(kind, npcId)
    if Placed(kind, npcId) then return end
    return FP.db[kind][npcId] or FP.NpcData[kind][npcId]
end

-- Iterates every entry of a kind: yours, then the shipped ones you haven't recorded yourself.
function W.Known(kind)
    local mine, shipped = FP.db[kind], FP.NpcData[kind]
    local tbl, id, entry = mine
    return function()
        while tbl do
            id, entry = next(tbl, id)
            if id == nil then
                if tbl == shipped then return end
                tbl = shipped
            elseif (tbl == mine or not mine[id]) and not Placed(kind, id) then
                return id, entry
            end
        end
    end
end
