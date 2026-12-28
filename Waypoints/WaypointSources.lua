local _, FP = ...
local L = FP.L
local W = FP.Waypoint
local Label = W.Label -- Waypoints/WaypointVendors.lua

-- Where a recipe comes from besides trainers and vendors: the quests that reward it, and the creatures that drop
-- its item and the objects that hold it, with their chances. And the calendar's holidays, which some vendors and
-- quest givers are only there for.

-- The holidays a source's label names (locale keys), by calendar event ID.
local HOLIDAY_NAMES = { [141] = "Feast of Winter Veil", [327] = "Lunar Festival" }

function W.HolidayName(event)
    return HOLIDAY_NAMES[event] and L[HOLIDAY_NAMES[event]]
end

-- A calendar time as minutes, to compare two of them.
local function Minutes(t)
    return (((t.year * 12 + t.month) * 31 + t.monthDay) * 24 + t.hour) * 60 + t.minute
end

-- Whether the calendar's holiday (by its event ID) is running right now; false until the calendar's data arrives
-- after login. The calendar counts months from the one its window shows, which the player may have paged away from
-- today's.
local HOLIDAY_SECONDS = 60 -- an answer stands this long: the vendor and quest lists ask once per source, per recipe
local holidayOn, holidayAt = {}, {}
local function HolidayNow(event)
    local now, shown = C_DateAndTime.GetCurrentCalendarTime(), C_Calendar.GetMonthInfo(0)
    local offset = (now.year - shown.year) * 12 + now.month - shown.month
    for i = 1, C_Calendar.GetNumDayEvents(offset, now.monthDay) do
        local e = C_Calendar.GetDayEvent(offset, now.monthDay, i)
        if e.eventID == event and Minutes(e.startTime) <= Minutes(now) and Minutes(now) < Minutes(e.endTime) then
            return true
        end
    end
    return false
end

function W.HolidayOn(event)
    local now = GetTime()
    if not holidayAt[event] or now - holidayAt[event] > HOLIDAY_SECONDS then
        holidayOn[event], holidayAt[event] = HolidayNow(event), now
    end
    return holidayOn[event]
end
FP:RegisterEvent("PLAYER_LOGIN", function() C_Calendar.OpenCalendar() end) -- asks the server for the calendar's data

-- [quest id] = the calendar holiday the quest is only given in. Fariel Starsong's firework recipe quests in Moonglade
-- come with the Lunar Festival (327 in Forever's Holidays table).
local HOLIDAY_QUESTS = { [8876] = 327, [8877] = 327, [8878] = 327, [8879] = 327, [8880] = 327, [8881] = 327, [8882] = 327 }

-- The quests that reward the recipe and that your faction can take, with a giver placed in the built-in data
-- (FP.RecipeQuests entries, each with its quest id, and the calendar holiday it is only given in):
-- { id, quest, level, npc, zone, uiMap, x, y, holiday }.
local questsFor = {} -- [recipe ID] = the list: the data and your faction don't change. Treat it as read-only.
function W:QuestsFor(recipeID)
    if questsFor[recipeID] then return questsFor[recipeID] end
    local out = {}
    for v in (W.SourceIds(recipeID, "Q") or ""):gmatch("%d+") do
        local id = tonumber(v)
        local q = FP.RecipeQuests[id] -- none for a quest an item starts: it has no place
        if q and W.Usable(q) then
            q.id, q.holiday = id, HOLIDAY_QUESTS[id]
            out[#out + 1] = q
        end
    end
    questsFor[recipeID] = out
    return out
end

-- How likely the creature ("D"), object ("O") or item that is opened ("I") is to give the recipe's item, in
-- ten-thousandths (FP.DropChances); nil where no source says. Then, for one counted in Forever, how often the item
-- dropped and out of how many looted: with too few looted for a rate, the chance is nil and the counts are not.
local chances = {} -- [recipe] = { D = { [id] = { chance, dropped, looted } }, O = { ... }, I = { ... } }
function W.DropChance(recipeID, kind, id)
    local of = chances[recipeID]
    if not of then
        of = { D = {}, O = {}, I = {} }
        chances[recipeID] = of
        for k, list in (FP.DropChances[recipeID] or ""):gmatch("(%u)([%d:,]+)") do
            for entry in list:gmatch("[^,]+") do
                local source, chance, dropped, looted = strsplit(":", entry)
                chance = tonumber(chance)
                of[k][tonumber(source)] = { chance > 0 and chance or nil, tonumber(dropped), tonumber(looted) }
            end
        end
    end
    local known = of[kind][id]
    if known then return known[1], known[2], known[3] end
end

-- A table's chance, dropped and looted fields set from W.DropChance; returns the table.
function W.WithChance(t, recipeID, kind, id)
    t.chance, t.dropped, t.looted = W.DropChance(recipeID, kind, id)
    return t
end

-- A drop chance as shown: "~0.5%", or "?" where it is not known. The figures are 1.12's, so they are marked as
-- about right: two decimals under 1%, one under 10%, none from there, without trailing zeros.
function W.ChanceText(chance)
    if not chance then return "?" end
    local percent = chance / 100
    local text = (percent < 1 and "%.2f" or percent < 10 and "%.1f" or "%.0f"):format(percent)
    if text:find(".", 1, true) then text = text:gsub("0+$", ""):gsub("%.$", "") end
    return L["~%s%%"]:format(text)
end

-- The "Drop Chance" line of a source (its chance, dropped and looted fields, W.WithChance's): a rate counted in
-- Forever names how many were looted for it, one counted too little shows the count and no rate (as does one that
-- never dropped in enough kills to rule 1.12's figure out), and 1.12's figure says that it is.
function W.ChanceLine(s)
    if s.looted then
        if s.chance then return L["Drop Chance: %s (%d Looted in Forever)"]:format(W.ChanceText(s.chance), s.looted) end
        return L["Drop Chance: Unknown (%d in %d Looted in Forever)"]:format(s.dropped, s.looted)
    end
    if s.chance then return L["Drop Chance: %s (Classic Rate)"]:format(W.ChanceText(s.chance)) end
    return L["Drop Chance: %s"]:format(L["Unknown"])
end

-- The same under a heading that already says it is a drop ("Dropped By", "Found In"), in a source list: the rate or
-- the count alone, and "Drop Chance Unknown" in full only where neither is known.
function W.ChanceNote(s)
    if s.looted then
        if s.chance then return L["%s (%d Looted in Forever)"]:format(W.ChanceText(s.chance), s.looted) end
        return L["%d in %d Looted in Forever"]:format(s.dropped, s.looted)
    end
    if s.chance then return L["%s (Classic Rate)"]:format(W.ChanceText(s.chance)) end
    return L["Drop Chance Unknown"]
end

-- Where the recipe's item drops, from the built-in data (FP.DropCreatures, FP.DropObjects): a spot per zone for each
-- creature that drops it (kind "D") and each object that holds it ("O"): { id, kind, name, uiMap, x, y, area, chance, place }
-- (chance: W.DropChance's, nil where it is not known; place: where in the area an object that teaches the recipe
-- stands, FP.ObjectPlaces, nil for the rest).
-- A creature on your side is left out: it can't be killed for it (a Dun Garok Priest, for the Alliance). The list's
-- `unplaced` are the ones with no spot on a zone map: { kind, name, chance }, and for each dungeon one stands in (FP.Dungeons)
-- dungeon (its instance map ID), area (its name) and uiMap, x, y (its entrance; none for a battleground).
local drops = {} -- [recipe] = spots
function W:DropsFor(recipeID)
    if drops[recipeID] then return drops[recipeID] end
    local out, mine = { unplaced = {} }, UnitFactionGroup("player") == "Alliance" and "A" or "H"
    for _, kind in ipairs({ "D", "O" }) do
        local data = kind == "D" and FP.DropCreatures or FP.DropObjects
        for v in (W.SourceIds(recipeID, kind) or ""):gmatch("%d+") do
            local id = tonumber(v)
            local name, side, spots = strsplit("^", data[id])
            local place = kind == "O" and FP.ObjectPlaces[id] or nil
            local function Spot(t) out[#out + 1] = W.WithChance(t, recipeID, kind, id) end
            if not side:find(mine) then
                for map in spots:gmatch("d(%d+)") do
                    map = tonumber(map)
                    local d = FP.Dungeons[map]
                    out.unplaced[#out.unplaced + 1] = W.WithChance({ id = id, kind = kind, name = name, dungeon = map,
                        area = d.name, uiMap = d.uiMap, x = d.x, y = d.y, place = place }, recipeID, kind, id)
                end
                if spots == "" then
                    out.unplaced[#out.unplaced + 1] = W.WithChance({ id = id, kind = kind, name = name, place = place }, recipeID, kind, id)
                end
                for uiMap, x, y in spots:gmatch("(%d+):(%d+):(%d+)") do
                    uiMap = tonumber(uiMap)
                    Spot({ id = id, kind = kind, name = name, uiMap = uiMap, x = x / 1000, y = y / 1000,
                        area = C_Map.GetMapInfo(uiMap).name, place = place })
                end
            end
        end
    end
    drops[recipeID] = out
    return out
end

-- "Dropped by: Name ~0.5% (Zone), Name ? (Zone)" and "Found in: ..." for the recipe, each with its chance
-- (W.ChanceText) and, for an object with one, its place after the area ("Name ~100% (Dungeon, On the ground by ...)"),
-- nearest first and then the ones in dungeons, three each at most; nil for the one it has none of.
function W:DropSummary(recipeID)
    local parts, all = { D = {}, O = {} }, self:DropsFor(recipeID)
    local function Add(s)
        local list = parts[s.kind]
        local where = s.area and s.place and s.area .. ", " .. s.place or s.area or s.place
        if #list < 3 then list[#list + 1] = Label(("%s %s"):format(s.name, W.ChanceText(s.chance)), where) end
    end
    for _, s in ipairs(W.SortNearest({ unpack(all) })) do Add(s) end
    for _, s in ipairs(all.unplaced) do Add(s) end
    return parts.D[1] and L["Dropped by: %s"]:format(table.concat(parts.D, ", ")) or nil,
        parts.O[1] and L["Found in: %s"]:format(table.concat(parts.O, ", ")) or nil
end

-- The items the recipe's item comes out of when opened ("I" sources): { id, chance (W.DropChance's) }, as the data
-- lists them, the likeliest first.
function W:ContainersFor(recipeID)
    local out = {}
    for v in (W.SourceIds(recipeID, "I") or ""):gmatch("%d+") do
        local id = tonumber(v)
        out[#out + 1] = W.WithChance({ id = id }, recipeID, "I", id)
    end
    return out
end

-- The recipes that craft the recipe's item ("C" sources: engineers make Recipe: Goblin Rocket Fuel): { id (the
-- crafting recipe's spell), name, line (its profession's skill line), profession (that profession's name) }.
function W:CraftedWith(recipeID)
    local out = {}
    for v in (W.SourceIds(recipeID, "C") or ""):gmatch("%d+") do
        local id = tonumber(v)
        local line = W.RecipeLine(id)
        out[#out + 1] = { id = id, name = C_Spell.GetSpellName(id) or "?", line = line,
            profession = C_TradeSkillUI.GetTradeSkillDisplayName(line) }
    end
    return out
end

-- "Contained in: Item ~5%, Item ?" (three at most) and "Crafted with: Recipe (Profession)" for the recipe; nil for
-- the one it has none of.
function W:MadeSummary(recipeID)
    local inside, crafted = {}, {}
    for i, c in ipairs(self:ContainersFor(recipeID)) do
        if i <= 3 then inside[i] = ("%s %s"):format(FP.ItemName(c.id), W.ChanceText(c.chance)) end
    end
    for i, c in ipairs(self:CraftedWith(recipeID)) do crafted[i] = Label(c.name, c.profession) end
    return inside[1] and L["Contained in: %s"]:format(table.concat(inside, ", ")) or nil,
        crafted[1] and L["Crafted with: %s"]:format(table.concat(crafted, ", ")) or nil
end

-- Where a waypoint can lead for the recipe's drops: the creatures and objects on a zone map, and the entrance of
-- each dungeon one of them stands in.
function W:DropTargets(recipeID)
    local all = self:DropsFor(recipeID)
    local out = { unpack(all) }
    for _, s in ipairs(all.unplaced) do
        if s.uiMap then out[#out + 1] = s end
    end
    return out
end
