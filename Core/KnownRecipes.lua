local _, FP = ...

-- Which recipes each character knows, saved in its record so the other characters can see it:
-- FP.db.characters[key].known = { [skill line ID] = "recipe spell ID,..." }
-- It is read with IsPlayerSpell over every recipe in the game data (FP.RecipeLines), which needs no profession
-- window, so each character is recorded from its first login.
local Known = {}
FP.Known = Known

local NONE = {}
local index -- [recipe spell ID] = { character key, ... }, built on first use and dropped when a record changes
local lists -- [recipe spell ID] = Known:Characters' list, dropped with the index

function Known:Snapshot()
    local rec = FP.Alts:Current()
    if not rec then return end
    local known = {}
    for line, list in pairs(FP.RecipeLines) do
        local ids = {}
        for id in list:gmatch("%d+") do
            if IsPlayerSpell(tonumber(id)) then ids[#ids + 1] = id end
        end
        if #ids > 0 then known[line] = table.concat(ids, ",") end
    end
    rec.known = known
    index, lists = nil, nil
    FP.Link:OwnChanged()
end

FP.Alts:OnRemove(function() index, lists = nil, nil end)

-- A record's known recipes were written from outside this file (a linked account's character, Alts/AccountLink.lua).
function Known:Invalidate() index, lists = nil, nil end

-- Keys of the characters known to know the recipe. Treat the result as read-only.
function Known:Who(recipeID)
    if not index then
        index = {}
        for key, rec in pairs(FP.db.characters) do
            for _, list in pairs(rec.known or NONE) do
                for id in list:gmatch("%d+") do
                    id = tonumber(id)
                    local keys = index[id]
                    if not keys then keys = {} index[id] = keys end
                    keys[#keys + 1] = key
                end
            end
        end
    end
    return index[recipeID] or NONE
end

local function MeThenName(a, b)
    if a.me ~= b.me then return a.me end
    return a.label < b.label
end

-- Your characters that know the recipe, as every tooltip and list names them: { key, label, class, me (the current
-- character), otherFaction }, the current character first, then by name. The one place that list is made; kept for
-- each recipe until a record changes. Treat the result as read-only.
function Known:Characters(recipeID)
    lists = lists or {}
    local list = lists[recipeID]
    if not list then
        local Alts, chars, me = FP.Alts, FP.db.characters, FP.Alts:GetCharacterKey()
        list = {}
        for i, key in ipairs(self:Who(recipeID)) do
            local rec = chars[key]
            list[i] = { key = key, label = Alts:Label({ name = rec.name, key = key, realm = rec.realm }), class = rec.class,
                me = key == me, otherFaction = Alts:IsOtherFaction(rec) }
        end
        table.sort(list, MeThenName)
        lists[recipeID] = list
    end
    return list
end
