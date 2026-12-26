local _, FP = ...
local L = FP.L
local Tips = FP.Tooltips

-- On the tooltip of an item that teaches a recipe (a pattern, plans, a formula): every source of the recipe, then
-- which of your characters know the
-- recipe, which could learn it now, and which have its profession but not the skill yet. The current character
-- comes first; characters switched off under Alt Inventory and those of the other faction are left out, as nothing
-- can be mailed to them.

-- [recipe spell ID] = its profession's skill line, over every profession in the game data.
local lineOf
local function LineOf(recipeID)
    if not lineOf then
        lineOf = {}
        for line in pairs(FP.RecipeLines) do
            for _, id in ipairs(FP.LineRecipes(line)) do lineOf[id] = line end
        end
    end
    return lineOf[recipeID]
end

local function MeThenName(a, b)
    if a.me ~= b.me then return a.me end
    return a.label < b.label
end

-- { known = { entry }, could = { entry }, later = { entry } }: `known` holds Known:Characters' entries; the others'
-- are { label, class, me }, and in `later` also rank (the character's skill) and need (the skill the recipe asks).
-- Kept for each recipe until something changes (Tips:Changed) or a character learns a recipe, which gives
-- Known:Characters a new list.
local whoOf = {}
local function Who(recipeID)
    local knowers = FP.Known:Characters(recipeID)
    local out = whoOf[recipeID]
    if out and out.from == knowers then return out end
    local Alts = FP.Alts
    local me, line, need = Alts:GetCharacterKey(), LineOf(recipeID), FP.RecipeMinSkill[recipeID] or 1
    out = { from = knowers, known = {}, could = {}, later = {} }
    local knows = {}
    for _, e in ipairs(knowers) do
        knows[e.key] = true
        if e.me or Alts:IsEligible(e.key, FP.db.characters[e.key]) then out.known[#out.known + 1] = e end
    end
    for key, rec in pairs(FP.db.characters) do
        local prof = not knows[key] and rec.professions and rec.professions[line]
        if prof and (key == me or Alts:IsEligible(key, rec)) then
            local e = { label = Alts:Label({ name = rec.name, key = key, realm = rec.realm }), class = rec.class, me = key == me }
            local rank = prof.rank or 0
            if rank >= need then
                out.could[#out.could + 1] = e
            else
                e.rank, e.need = rank, need
                out.later[#out.later + 1] = e
            end
        end
    end
    table.sort(out.could, MeThenName)
    table.sort(out.later, MeThenName)
    whoOf[recipeID] = out
    return out
end

-- The recipe's sources (UI.SourceGroups); nil when nothing is known.
local function Sources(recipeID)
    local groups = FP.UI.SourceGroups(recipeID)
    if groups[1] then return groups end
end

-- The parts of an item that teaches a recipe. The options' previewer shows made-up characters, so every list has a line.
local NOBODY = { known = {}, could = {}, later = {} }
local function WhoFor(c)
    local recipeID = c.itemID and FP.RecipeItems[c.itemID]
    if not recipeID then return NOBODY end
    return Tips.preview and Tips.preview.recipeWho or Who(recipeID)
end

local function Characters(tip, header, list)
    if #list == 0 then return end
    Tips:Lead(tip)
    Tips:AddCharacters(tip, header, list)
end

-- The one place a recipe item's tooltip gets its source list, in the addon's windows too (UI.AddSourceList).
Tips:Part("sources", function(tip, c)
    local recipeID = c.itemID and FP.RecipeItems[c.itemID]
    local sources = recipeID and Sources(recipeID)
    if not sources then return end
    Tips:Lead(tip)
    FP.UI.AddSourceList(tip, recipeID, sources)
end)
Tips:Part("knownBy", function(tip, c) Characters(tip, L["Known By"], WhoFor(c).known) end)
Tips:Part("couldLearn", function(tip, c) Characters(tip, L["Could Be Learned By"], WhoFor(c).could) end)
Tips:Part("couldLater", function(tip, c) Characters(tip, L["Could Be Learned Later By"], WhoFor(c).later) end)

-- The key that opens the Sources list, on a tooltip that lists a recipe's sources (this part's, or a window's own).
-- The previewer's samples have no list to open.
Tips:Part("sourcesKey", function(tip)
    if Tips.preview then return end
    local text = FP.UI.SourcesKeyText(tip)
    if not text then return end
    local color = Tips.COLOR.hint
    Tips:Lead(tip)
    tip:AddLine(text, color[1], color[2], color[3])
end, true)

-- For the layout's builder.
Tips:Describe("sources", { label = L["Sources"], style = "header",
    desc = L["On an item that teaches a recipe: its trainers, vendors, quests and drops."] })
Tips:Describe("knownBy", { label = L["Known By"], style = "header",
    desc = L["On an item that teaches a recipe: your characters who know it."] })
Tips:Describe("couldLearn", { label = L["Could Be Learned By"], style = "header",
    desc = L["On an item that teaches a recipe: your characters who could learn it now."] })
Tips:Describe("couldLater", { label = L["Could Be Learned Later By"], style = "header",
    desc = L["On an item that teaches a recipe: your characters who have the profession but not the skill yet."] })
Tips:Describe("sourcesKey", { label = L["Sources Key"], style = "hint", noKey = true, page = "quickkeys",
    desc = L["The key that opens a recipe's whole Sources list, on a tooltip that lists sources."] })

Tips:OnChange(function() wipe(whoOf) end)

-- The Open Hovered Recipe's Sources key: the Sources list of the recipe whose sources the tooltip under the mouse
-- lists (an item that teaches one, or a recipe's row in one of the addon's windows), as a popup by the mouse
-- (Panels/Sources.lua). It needs no profession: the list is the same for every character.
function Tips:OpenHoveredSources()
    local recipeID = FP.UI.HoveredSources()
    if not recipeID then return FP:Print(L["Hover an item that teaches a recipe, then press the key."]) end
    FP.UI:ShowSources(recipeID)
end
