local _, FP = ...
local L = FP.L
local UI = FP.UI
local Tips = FP.Tooltips

-- "Used in: Tailoring, First Aid", on an item that is a reagent: the professions with recipes that use it. This
-- character's come first, then your other characters', then the rest. Green: this character knows a recipe that uses
-- it; gold: has the profession only; purple: another character of yours has it; gray: nobody. After a name stand up
-- to three marks (Options, Tooltips, Lines): a recipe that uses it is on the crafting queue, tracked, or a favorite.

local QUEUED = " |TInterface\\AddOns\\ProfessionsForever\\Media\\queued-list:12:12|t"
local TRACKED = " |TInterface\\AddOns\\ProfessionsForever\\Media\\tracked-check:12:12|t"
local FAVORITE = " |TInterface\\Common\\ReputationStar:12:12:0:0:64:64:0:32:0:32|t"

-- [skill line] = true for the professions whose recipes on this character's queue use the item.
local function QueuedProfessions(itemID)
    local queued = {}
    for _, recipe in ipairs(FP.Queue:Data()) do
        for _, reagent in ipairs(recipe.reagents) do
            if reagent.itemID == itemID and recipe.skillLine then
                queued[recipe.skillLine] = true
                break
            end
        end
    end
    return queued
end

-- 3 when this character has the profession, 2 when another of yours does, else 1. 4 is a known recipe (below).
local function Rank(skillLine)
    if FP:Profession(skillLine) then return 3 end
    for _, alt in ipairs(FP.Alts:Others()) do
        if alt.rec.professions and alt.rec.professions[skillLine] then return 2 end
    end
    return 1
end

Tips:Part("usedIn", function(tip, c)
    local uses = c.itemID and FP.ReagentUses[c.itemID]
    if not uses then return end

    local db, colors = FP.db, UI.STATUS_COLORS
    local queued = db.tipTrackedReagents and QueuedProfessions(c.itemID)
    -- One name can stand for more than one skill line: they share an entry.
    local byLine, byName, names = {}, {}, {}
    for recipe, line in uses:gmatch("(%d+),%d+,(%d+)") do
        local skillLine, recipeID = tonumber(line), tonumber(recipe)
        if not FP.RecipeOtherFaction(recipeID) then
            local entry = byLine[skillLine]
            if not entry then
                local name = C_TradeSkillUI.GetTradeSkillDisplayName(skillLine)
                if name and name ~= "" then
                    entry = byName[name]
                    if not entry then
                        entry = { rank = 1 }
                        byName[name] = entry
                        names[#names + 1] = name
                    end
                    byLine[skillLine] = entry
                    entry.rank = math.max(entry.rank, Rank(skillLine))
                end
            end
            if entry then
                if entry.rank < 4 and FP:Profession(skillLine) and IsPlayerSpell(recipeID) then entry.rank = 4 end
                entry.queued = entry.queued or (queued and queued[skillLine])
                if db.tipObjectiveReagents and not entry.tracked then
                    entry.tracked = C_TradeSkillUI.IsRecipeTracked(recipeID, false)
                end
                if db.tipFavoriteReagents and not entry.favorite then
                    entry.favorite = FP.Recipes:IsFavorite(recipeID)
                end
            end
        end
    end
    if #names == 0 then return end

    table.sort(names, function(a, b)
        local groupA, groupB = math.min(byName[a].rank, 3), math.min(byName[b].rank, 3)
        if groupA ~= groupB then return groupA > groupB end
        return a < b
    end)
    local palette = { colors.none, UI.ALT_COLOR, colors.partial, colors.full }
    for i, name in ipairs(names) do
        local entry = byName[name]
        names[i] = UI.Hex(palette[entry.rank]) .. name .. "|r" .. (entry.queued and QUEUED or "")
            .. (entry.tracked and TRACKED or "") .. (entry.favorite and FAVORITE or "")
    end
    Tips:Lead(tip)
    Tips:Note(tip, L["Used in: %s"]:format(table.concat(names, ", ")), Tips.COLOR.header)
end)

-- For the layout's builder.
Tips:Describe("usedIn", { label = L["Used In"], style = "header", page = "tt_lines",
    desc = L["On a reagent: the professions with recipes that use it."] })
