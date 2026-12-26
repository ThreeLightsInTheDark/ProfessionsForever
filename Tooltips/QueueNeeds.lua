local _, FP = ...
local L = FP.L
local Tips = FP.Tooltips

-- "On Shopping List", "Needed by Crafting Queues" and how many are still to buy on item tooltips: the shopping list's
-- numbers for that item, so the bags, bank and loot window say what is still wanted without opening the list. Any item
-- on the list, added by hand or by the queues. The shopping list's own rows get the block too, without what the
-- row says itself and with their own change (window.shopRow, below).
-- With the detail key (or always, Options, Tooltips, Crafting Queues and Shopping List), under the total: each character whose queue
-- uses it, with how many, and under each one the queued recipes that use it, crafts and how many each takes.
-- "Made by Queues" under it when another queue's crafts cover some of the need (Shop.cover), and "Crafts Into" on an item
-- no queue needs itself but that a known recipe turns into something they do.

local COLOR = Tips.COLOR

local byItem, cover -- [itemID] = the shopping list's row for it, and who covers it (Shop.cover), built on first hover after a change

-- The item's shopping list row and its cover by other queues, either one nil.
local function Row(itemID)
    local preview = Tips.preview
    if preview then
        if itemID ~= preview.itemID then return end
        return preview.queue.row, preview.queue.cover
    end
    if not byItem then
        byItem = {}
        for _, e in ipairs(FP.Shop:Aggregate()) do byItem[e.itemID] = e end
        cover = FP.Shop.cover
    end
    return byItem[itemID], cover[itemID]
end

-- The queued recipes of `key`'s queue that use the item, most used first, and how many they take in all.
local function Uses(key, itemID)
    local list, total = {}, 0
    for _, q in ipairs(FP.Queue:Data(key)) do
        for _, r in ipairs(q.reagents) do
            if r.itemID == itemID then
                list[#list + 1] = { name = q.name, crafts = q.qty, need = r.qty * q.qty }
                total = total + r.qty * q.qty
            end
        end
    end
    table.sort(list, function(a, b) return a.need > b.need end)
    return list, total
end

-- The characters whose queues count toward the total, as the shopping list counts them (Shop:QueueNeeds): this one,
-- then with a faction-wide list your others of this faction, by name.
local characters -- kept until the queues change (Changed, below)
local function Characters()
    if characters then return characters end
    local me = FP.Alts:GetCharacterKey()
    local keys = { me }
    characters = keys
    if FP.db.shoppingScope ~= "account" or FP.Shop:OwnOnly() then return keys end
    local others = {}
    for key, rec in pairs(FP.db.characters) do
        if key ~= me and rec.queue and #rec.queue > 0 and not FP.Alts:IsOtherFaction(rec) then others[#others + 1] = key end
    end
    local chars = FP.db.characters
    table.sort(others, function(a, b) return (chars[a].name or a) < (chars[b].name or b) end)
    for _, key in ipairs(others) do keys[#keys + 1] = key end
    return keys
end

-- Each character using the item: { key, name, realm, class, total, list }, in the order above.
local function Groups(itemID)
    if Tips.preview then return Tips.preview.queue.groups end
    local groups = {}
    for _, key in ipairs(Characters()) do
        local list, total = Uses(key, itemID)
        if total > 0 then
            local rec = FP.db.characters[key]
            groups[#groups + 1] = { key = key, name = rec.name, realm = rec.realm, class = rec.class, total = total, list = list }
        end
    end
    return groups
end

local function RecipeText(u)
    return FP.db.queueTooltipCrafts and (u.crafts .. "x " .. u.name) or u.name
end

-- Each character whose queue uses the item, and their recipes. The recipe panel's Queue Needed button shows them
-- too.
function Tips:AddQueueRecipeLines(tip, itemID)
    local db, me = FP.db, FP.Alts:GetCharacterKey()
    for _, g in ipairs(Groups(itemID)) do
        local label = FP.Alts:Label(g)
        if db.queueTooltipGroup then
            local r, gr, b = FP.Alts:ClassColor(g.class)
            tip:AddDoubleLine(Tips:Indent(1) .. label, g.total, r, gr, b, 1, 1, 1)
            for _, u in ipairs(g.list) do
                Tips:Sub(tip, 2, RecipeText(u), u.need)
            end
        else
            -- One list: your recipes as they are, your alts' with their name after.
            for _, u in ipairs(g.list) do
                local text = RecipeText(u) .. (g.key ~= me and (" (" .. label .. ")") or "")
                Tips:Sub(tip, 1, text, u.need)
            end
        end
    end
end

-- "Made by Queues": what other queues make of an item the queues need, beyond their own use (Shop.cover), and under it
-- on the detail key each character making it with their recipes. Returns true when the detail is held back for the
-- detail key.
function Tips:AddMadeBy(tip, c)
    if not c then return end
    self:Lead(tip)
    self:Field(tip, L["Made by Queues"], c.made)
    if not self:DetailDown() then return true end
    local keys, chars = {}, FP.db.characters
    for key in pairs(c.by) do keys[#keys + 1] = key end
    table.sort(keys, function(a, b) return (chars[a].name or a) < (chars[b].name or b) end)
    for _, key in ipairs(keys) do
        local by, rec = c.by[key], chars[key]
        local names = {}
        for i, u in ipairs(by.recipes) do names[i] = RecipeText(u) end
        local r, g, b = FP.Alts:ClassColor(rec.class)
        tip:AddDoubleLine(self:Indent(1) .. FP.Alts:Label(rec) .. ": " .. table.concat(names, ", "), by.qty, r, g, b, 1, 1, 1)
    end
end

-- Characters of this faction who know a recipe: their labels (Known:Characters' order).
local function Knowers(recipeID)
    local names = {}
    for _, e in ipairs(FP.Known:Characters(recipeID)) do
        if not e.otherFaction then names[#names + 1] = e.label end
    end
    return names
end

-- What a known recipe makes of this item that the queues still need, one level deep: { name, icon, need, amount, recipes =
-- { { name, who } } } per item made, by name. The need is the shopping list's queue part that nobody holds yet.
local function CraftsInto(itemID)
    local preview = Tips.preview
    -- The previewer's made-up lines are its reagent sample's, not the gear sample's
    if preview then return itemID == preview.itemID and preview.queue.craftsInto or {} end
    local uses, byOut, out = FP.ReagentUses[itemID], {}, {}
    if not uses then return out end
    for recipe, count in uses:gmatch("(%d+),(%d+),%d+") do
        recipe = tonumber(recipe)
        local made = FP.RecipeOutputs[recipe]
        local row = made and byItem[made]
        -- Only what nobody holds yet is left to craft: bars on a bank alt are not asked of the ore.
        local need = row and math.min(row.queue, row.toBuy) or 0
        local who = need > 0 and Knowers(recipe)
        if who and #who > 0 then
            local yield = FP.Recipes:OutputQuantity(recipe)
            local e = byOut[made]
            if not e then
                e = { name = FP.ItemName(made), icon = C_Item.GetItemIconByID(made), need = need, amount = 0, recipes = {} }
                byOut[made] = e
                out[#out + 1] = e
            end
            e.amount = math.max(e.amount, math.ceil(need / yield) * tonumber(count))
            e.recipes[#e.recipes + 1] = { name = C_Spell.GetSpellName(recipe) or tostring(recipe), who = table.concat(who, ", ") }
        end
    end
    table.sort(out, function(a, b) return a.name < b.name end)
    return out
end

-- "Crafts Into" on an item no queue needs itself: what it is crafted into that the queues still need, how many of it
-- that takes, and on the detail key who knows each recipe. Returns true when that detail is held back.
local function AddCraftsInto(tip, itemID)
    local list = CraftsInto(itemID)
    if #list == 0 then return end
    Tips:Lead(tip)
    Tips:Sub(tip, 0, L["Crafts Into"], nil, COLOR.label)
    local shown = Tips:DetailDown()
    for _, e in ipairs(list) do
        Tips:Sub(tip, 1, L["%s: %d needed"]:format(Tips:WithIcon(e.icon, e.name), e.need), e.amount, COLOR.value)
        if shown then
            for _, r in ipairs(e.recipes) do
                Tips:Sub(tip, 2, r.name .. ": " .. r.who)
            end
        end
    end
    return not shown
end

-- What the queues need of the item: the part another queue covers counted in (Shop.cover).
local function Needed(e, c) return c and c.need or (e and e.queue or 0) end

-- The parts. They show for any item on the list or needed by a queue, even with nothing left to buy: an item
-- another queue fully covers is off the list, and still says who makes it.
-- A Shopping List row (window.shopRow) says itself that the item is listed and how many are left to buy, so its
-- layout has no part for those (Tooltips/Lines.lua); "Your Change" there is what you added to or took off the
-- queues' part.
local function ShopRow(c) return c.window and c.window.shopRow end

-- "Crafts Into", on an item no queue needs itself. The options' previewer shows it on its sample too, though the
-- sample is needed.
Tips:Part("craftsInto", function(tip, c)
    if not c.itemID then return end
    if Needed(Row(c.itemID)) ~= 0 and not Tips.preview then return end
    return AddCraftsInto(tip, c.itemID)
end)

Tips:Part("onList", function(tip, c)
    local e = c.itemID and Row(c.itemID)
    if not e then return end
    Tips:Lead(tip)
    Tips:Field(tip, L["On Shopping List"], e.needed)
end)

Tips:Part("queue", function(tip, c)
    if not c.itemID then return end
    local needed = Needed(Row(c.itemID))
    if needed <= 0 then return end
    Tips:Lead(tip)
    Tips:Field(tip, L["Needed by Crafting Queues"], needed)
end)

-- Each character's queued recipes that use the item, under the queues' need.
Tips:Part("queueRecipes", function(tip, c)
    if not c.itemID or Needed(Row(c.itemID)) <= 0 then return end
    Tips:Lead(tip)
    Tips:AddQueueRecipeLines(tip, c.itemID)
end)

Tips:Part("madeBy", function(tip, c)
    if not c.itemID then return end
    local e, cover = Row(c.itemID)
    if Needed(e, cover) <= 0 then return end
    return Tips:AddMadeBy(tip, cover)
end)

Tips:Part("yourChange", function(tip, c)
    if not (c.itemID and ShopRow(c)) then return end
    local e, cover = Row(c.itemID)
    if not (e and e.mine ~= 0 and Needed(e, cover) > 0) then return end
    Tips:Lead(tip)
    Tips:Field(tip, L["Your Change"], ("%+d"):format(e.mine))
end)

-- The Cost column rounds (Prices:FormatShort); this is the row's cost to the copper.
Tips:Part("rowCost", function(tip, c)
    if not (c.itemID and ShopRow(c)) then return end
    local e = Row(c.itemID)
    if not (e and e.toBuy > 0 and e.cost) then return end
    Tips:Lead(tip)
    Tips:Field(tip, L["Estimated Cost to Buy"], FP.Prices:Format(e.cost))
end)

Tips:Part("stillToBuy", function(tip, c)
    local e = c.itemID and Row(c.itemID)
    if not (e and e.toBuy > 0) then return end
    Tips:Lead(tip)
    Tips:Field(tip, L["Still to Buy"], e.toBuy)
end)

-- For the layout's builder.
Tips:Describe("craftsInto", { label = L["Crafts Into"], style = "header", page = "tt_lines",
    desc = L["On an item your queues don't need themselves, such as ore: what it is made into that they do need."] })
Tips:Describe("onList", { label = L["On Shopping List"], value = "27", page = "tt_lines",
    desc = L["How many of the item are on your shopping list."] })
Tips:Describe("queue", { label = L["Needed by Crafting Queues"], value = "137", page = "tt_lines",
    desc = L["How many of the item your crafting queues need."] })
Tips:Describe("queueRecipes", { label = L["Queued Recipes"], style = "detail", page = "tt_lines",
    desc = L["Each character's queued recipes that use the item, and how many each takes."] })
Tips:Describe("madeBy", { label = L["Made by Queues"], value = "40", page = "tt_lines",
    desc = L["How many your queues make beyond their own use, which comes off the shopping list."] })
Tips:Describe("yourChange", { label = L["Your Change"], value = "+5", page = "tt_lines",
    desc = L["On a Shopping List row: how many you added or took off yourself."] })
Tips:Describe("rowCost", { label = L["Estimated Cost to Buy"], value = FP.Prices:Format(1755),
    desc = L["On a Shopping List row: the exact cost of what is still to buy."] })
Tips:Describe("stillToBuy", { label = L["Still to Buy"], value = "27", page = "tt_lines",
    desc = L["How many you still have to buy."] })

Tips:OnChange(function() byItem, cover, characters = nil, nil, nil end)

-- The Crafting Queue badge of a reagent card: what the queues need of the item, and each character's recipes that
-- use it.
function Tips:AddQueueSummary(tip, itemID)
    local e, c = Row(itemID)
    self:Field(tip, L["Needed by Crafting Queues"], Needed(e, c))
    self:AddQueueRecipeLines(tip, itemID)
    self:AddMadeBy(tip, c)
end

-- The Shopping List badge of a reagent card: the list's own numbers for the item.
function Tips:AddShoppingSummary(tip, itemID)
    local e = Row(itemID)
    self:Field(tip, L["On Shopping List"], e.needed)
    self:Field(tip, L["You Have"], e.owned)
    self:Field(tip, L["Still to Buy"], e.toBuy)
end
