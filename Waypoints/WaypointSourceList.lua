local _, FP = ...
local L = FP.L
local W = FP.Waypoint

-- Every source of a recipe in one list, for the Sources flyout (Panels/Sources.lua) and the recipe panel's source
-- line: its trainers, vendors, quests, the creatures that drop its item, the objects that hold it, the items it
-- comes out of and the recipes that craft it, each with where it is, what to know about it, and which data says so.

-- What kind of evidence a source's fact rests on, by its letter in Data/RecipeSources.lua, with "you" for what this
-- account recorded, and "questie" for a vendor only the installed Questie names. No data set is named here: the
-- About page credits them.
local FROM = {
    you = "Your Own Visit", p = "Confirmed in Forever", w = "Forever Game Data",
    t = "Seen by Players in Forever", n = "Seen by Players in Forever", s = "Seen by Players in Forever",
    d = "Seen by Players in Forever",
    q = "Community Database", f = "Community Database", questie = "Community Database", c = "Classic Database (1.12)",
}
-- The ones seen in Forever, or read from its client. The rest are 1.12's facts, or come from a set that mixes both
-- without saying which.
local SEEN = { you = true, p = true, w = true, t = true, n = true, s = true, d = true }

local function HasId(list, id)
    return ("," .. (list or "") .. ","):find("," .. id .. ",", 1, true) ~= nil
end

-- A row of the list: { kind, id, name, notes = { "Zone", "Limited Supply", ... }, spot (where a waypoint leads; nil
-- for one with no place on a map), from (the data that names it), seen (true when that was seen in Forever),
-- plain (true for the auction house's row: nothing is claimed of it, so it has no mark), price (its price there, in
-- copper), doubtful (a vendor seen without the recipe), chance (a drop's, in ten-thousandths, nil where it is not known),
-- entrance (true when the spot is the entrance of the dungeon it is in), open and line (the recipe a click opens, and
-- its profession's skill line: a "C" row's), more (a quest's requirements, for its tooltip: { { text, r, g, b }, ... }) }.
local function Row(kind, id, name, spot, tag)
    return { kind = kind, id = id, name = name or "?", notes = {}, spot = spot and spot.uiMap and spot.x and spot or nil,
        from = FROM[tag] and L[FROM[tag]], seen = SEEN[tag] or false }
end

local function Note(row, text)
    if text then row.notes[#row.notes + 1] = text end
end

local function Trainers(recipeID)
    local rows = {}
    local mine, shipped = FP.db.trainerRecipes[recipeID], FP.NpcData.trainerRecipes[recipeID]
    for _, t in ipairs(W:TrainersFor(recipeID)) do
        local id = W.trainerIds[t]
        local tag = HasId(mine, id) and "you" or HasId(shipped, id) and "p" or W.SourceTag(recipeID, "T", id)
        local row = Row("T", id, t.npc, t, tag)
        Note(row, t.zone)
        Note(row, W.HolidayName(t.holiday))
        local asks = W.TrainerAsks(recipeID, id)
        Note(row, asks and L["Trains From Skill %d"]:format(asks))
        rows[#rows + 1] = row
    end
    return rows
end

-- Whether a visit on a Forever build recorded the vendor with the recipe's item in its stock.
local function SeenInStock(entry, recipeID)
    if not (entry and entry.ver and entry.items) then return false end
    for _, item in ipairs(W.RecipeItemsOf(recipeID)) do
        if entry.items:find("," .. item .. ",", 1, true) then return true end
    end
    return false
end

-- The vendors that are sure first, then the ones seen without the recipe, each part nearest first. A vendor has a
-- row for each place it stands in (the Darkmoon Faire's two sites).
local function Vendors(recipeID)
    local rows, doubtful, have = {}, {}, {}
    local spots, loading = W:VendorSpots(recipeID)
    for _, spot in ipairs(spots) do
        local id = spot.id
        local key = id .. ":" .. (spot.uiMap or 0)
        if not have[key] then
            have[key] = true
            local tag = SeenInStock(FP.db.vendors[id], recipeID) and "you" or SeenInStock(FP.NpcData.vendors[id], recipeID) and "p"
                or W.SourceTag(recipeID, "V", id) or W.SourceTag(recipeID, "L", id) or spot.questie and "questie" or "c"
            local row = Row("V", id, spot.name, spot, tag)
            row.doubtful = spot.doubtful or false
            Note(row, spot.area)
            Note(row, W.HolidayName(spot.holiday))
            Note(row, spot.rare and L["Rare Spawn"])
            local quest = W.AfterQuest(recipeID, id)
            Note(row, quest and L["After %s"]:format(quest))
            Note(row, W.LimitedSupply(recipeID, id) and L["Limited Supply"])
            Note(row, row.doubtful and L["Not Seen in Stock"])
            local list = row.doubtful and doubtful or rows
            list[#list + 1] = row
        end
    end
    for _, row in ipairs(doubtful) do rows[#rows + 1] = row end
    return rows, loading
end

local RED, GREEN = "|cffff4040", "|cff1aff1a"

-- The names in a quest's `after` or `afterAll` list (id, name, ...), each once: both factions' versions of a quest
-- share a name. Green for one this character has finished, where `mine`.
local function QuestNames(list, mine)
    local names, have = {}, {}
    for i = 1, #list, 2 do
        local id, name = list[i], list[i + 1]
        if not have[name] then
            have[name] = true
            names[#names + 1] = mine and C_QuestLog.IsQuestFlaggedCompleted(id) and (GREEN .. name .. "|r") or name
        end
    end
    return names
end

-- What a quest asks for besides its level, as tooltip lines: the profession and skill, the quests to finish first and
-- the items to bring. Red for a skill this character lacks, where `mine`.
local function QuestAsks(q, mine)
    local lines = {}
    if q.skill then
        local have = FP:Profession(q.skillLine)
        local short = mine and not (have and have.rank >= q.skill)
        lines[#lines + 1] = { ITEM_MIN_SKILL:format(C_TradeSkillUI.GetTradeSkillDisplayName(q.skillLine), q.skill),
            1, short and 0.25 or 1, short and 0.25 or 1 }
    end
    if q.afterAll then
        for _, name in ipairs(QuestNames(q.afterAll, mine)) do lines[#lines + 1] = { L["After %s"]:format(name), 1, 1, 1 } end
    end
    if q.after then
        local names = QuestNames(q.after, mine)
        lines[#lines + 1] = { L[names[2] and "After one of: %s" or "After %s"]:format(table.concat(names, ", ")), 1, 1, 1 }
    end
    if q.bring then
        local items = {}
        for item, count in q.bring:gmatch("(%d+):(%d+)") do
            local name = FP.ItemName(tonumber(item))
            items[#items + 1] = count == "0" and name or (count .. " " .. name)
        end
        lines[#lines + 1] = { L["Bring: %s"]:format(table.concat(items, ", ")), 1, 1, 1 }
    end
    return lines
end

-- A quest's row says its level, in red while this character is below it, and whether this character has done it or
-- has it in the log. Neither is known of another character whose profession is being viewed.
local function Quests(recipeID)
    local rows = {}
    local mine = not FP:IsReadOnly()
    local recorded = FP.db.questRecipes[recipeID] -- the quests this account handed in and saw give it
    for _, q in ipairs(W.Nearest(W:QuestsFor(recipeID))) do
        local row = Row("Q", q.id, q.quest, q, HasId(recorded, q.id) and "you" or W.SourceTag(recipeID, "Q", q.id))
        Note(row, L["Given by: %s"]:format(q.npc))
        Note(row, q.zone)
        Note(row, W.HolidayName(q.holiday))
        local level = L["Level %d"]:format(q.level)
        Note(row, mine and UnitLevel("player") < q.level and (RED .. level .. "|r") or level)
        if mine and C_QuestLog.IsQuestFlaggedCompleted(q.id) then
            Note(row, GREEN .. L["Completed"] .. "|r")
        elseif mine and C_QuestLog.IsOnQuest(q.id) then
            Note(row, L["In Your Quest Log"])
        end
        row.more = QuestAsks(q, mine)
        rows[#rows + 1] = row
    end
    return rows
end

-- The creatures that drop the recipe's item ("D") and the objects that hold it ("O"): the ones on a zone map nearest
-- first, then the ones in a dungeon, whose waypoint leads to its entrance, and the ones with no known place.
local function Drops(recipeID)
    local by = { D = {}, O = {} }
    local all = W:DropsFor(recipeID)
    local function Add(s)
        local row = Row(s.kind, s.id, s.name, s, W.SourceTag(recipeID, s.kind, s.id))
        row.chance, row.entrance = s.chance, s.dungeon ~= nil and row.spot ~= nil
        Note(row, s.area)
        Note(row, s.place)
        Note(row, W.ChanceNote(s))
        local rows = by[s.kind]
        rows[#rows + 1] = row
    end
    for _, s in ipairs(W.Nearest(all)) do Add(s) end
    for _, s in ipairs(all.unplaced) do Add(s) end
    return by.D, by.O
end

-- The items the recipe's item comes out of ("I"), and the recipes that craft it ("C"): neither has a place.
local function Containers(recipeID)
    local rows = {}
    for _, c in ipairs(W:ContainersFor(recipeID)) do
        local row = Row("I", c.id, FP.ItemName(c.id), nil, W.SourceTag(recipeID, "I", c.id))
        row.chance = c.chance
        Note(row, W.ChanceNote(c))
        rows[#rows + 1] = row
    end
    return rows
end

local function Crafted(recipeID)
    local rows = {}
    for _, c in ipairs(W:CraftedWith(recipeID)) do
        local row = Row("C", c.id, c.name, nil, W.SourceTag(recipeID, "C", c.id))
        row.open, row.line = c.id, c.line
        Note(row, c.profession)
        rows[#rows + 1] = row
    end
    return rows
end

-- The auction house ("A"): the recipe's cheapest item that can be traded, with the price it was last seen for
-- there (Guide:RecipeAuction). Only with a price: without one nothing says the item has ever been up for auction.
-- It is a way to get the recipe, not a claim of where it comes from, so no data stands behind it. Until the game
-- has loaded the item, the row goes by the recipe's name.
local function Auction(recipeID)
    local price, item = FP.Guide:RecipeAuction(recipeID)
    if not price then return {} end
    local row = Row("A", item, C_Item.GetItemNameByID(item) or C_Spell.GetSpellName(recipeID))
    row.plain, row.price = true, price
    Note(row, FP.Prices:Format(price) .. FP.Prices:AgeNote(item))
    return { row }
end

local function Distinct(rows)
    local n, seen = 0, {}
    for _, row in ipairs(rows) do
        if not seen[row.id] then
            seen[row.id] = true
            n = n + 1
        end
    end
    return n
end

-- The recipe's sources: { groups = { { kind, rows, count }, ... }, count, loading }. A group per kind that has any,
-- in the order a waypoint tries them: "T" trainers, "V" vendors, "Q" quests, "D" creatures, "O" objects, then the
-- ones a waypoint can't lead to: "I" items it comes out of, "C" recipes that craft it, "A" the auction house. `count`
-- is how many sources there are (a vendor that stands in two places is one), `loading` is true while Questie's
-- vendors are still being looked up. A recipe nobody has discovered yet has none, nor has one not in Forever yet. Its order follows the player, so
-- the list is made anew, but for the recipe asked for a moment ago: the recipe panel and the Sources flyout ask
-- for the same one in the same breath. Treat it as read-only.
local KEEP = 1 -- seconds
local last = {} -- { id, at, out }
function W:SourcesFor(recipeID)
    if last.id == recipeID and GetTime() - last.at < KEEP then return last.out end
    local out = { groups = {}, count = 0, loading = false }
    last.id, last.at, last.out = recipeID, GetTime(), out
    if FP.RecipeHidden(recipeID) or FP.RecipeNotInGame(recipeID) then return out end
    local vendors, loading = Vendors(recipeID)
    local creatures, objects = Drops(recipeID)
    out.loading = loading
    if loading then last.id = nil end -- asked again once Questie's vendors are in
    for _, group in ipairs({ { kind = "T", rows = Trainers(recipeID) }, { kind = "V", rows = vendors },
        { kind = "Q", rows = Quests(recipeID) }, { kind = "D", rows = creatures }, { kind = "O", rows = objects },
        { kind = "I", rows = Containers(recipeID) }, { kind = "C", rows = Crafted(recipeID) },
        { kind = "A", rows = Auction(recipeID) } }) do
        if group.rows[1] then
            group.count = Distinct(group.rows)
            out.count = out.count + group.count
            out.groups[#out.groups + 1] = group
        end
    end
    return out
end
