local _, FP = ...
local L = FP.L
local Tips = FP.Tooltips

-- Lines more than one of the addon's tooltips writes, which need what the addon knows (characters, where things
-- are held, its click wordings). The engine (Tooltips/Tooltips.lua) has the ones that need nothing.

local COLOR = Tips.COLOR

-- A heading and under it a line per character in its class color: "Known By". list: { { label, class, rank, need } };
-- an entry with a rank has its skill over the skill needed at the right, in red. Nothing for an empty list.
function Tips:AddCharacters(tip, header, list)
    if #list == 0 then return end
    self:Header(tip, header)
    local one, bad = self:Indent(1), COLOR.bad
    for _, e in ipairs(list) do
        local r, g, b = FP.Alts:ClassColor(e.class)
        if e.rank then
            tip:AddDoubleLine(one .. e.label, ("%d/%d"):format(e.rank, e.need), r, g, b, bad[1], bad[2], bad[3])
        else
            tip:AddLine(one .. e.label, r, g, b)
        end
    end
end

-- Who can craft something: "Can Craft It" with each character at the right in their class color, one a line.
-- `keys`: character keys; `labelColor`: the label's, gray unless given.
function Tips:AddCrafters(tip, keys, labelColor)
    local l = labelColor or COLOR.label
    for i, key in ipairs(keys) do
        local rec = FP.db.characters[key]
        local r, g, b = FP.Alts:ClassColor(rec.class)
        tip:AddDoubleLine(i == 1 and L["Can Craft It"] or " ", FP.Alts:Label(rec), l[1], l[2], l[3], r, g, b)
    end
end

-- How many of an item are held, a line for each place that has any: this character's bags, bank and mailbox, or with
-- `theirs` another character's. The bank and the mailbox in the colors the windows give them.
function Tips:AddHeld(tip, bags, bank, mail, theirs)
    local UI = FP.UI
    if bags and bags > 0 then self:Field(tip, theirs and L["In the Bags"] or L["In Your Bags"], bags) end
    if bank and bank > 0 then
        self:Field(tip, theirs and L["In the Bank"] or L["In Your Bank"], bank, UI.STATUS_COLORS.bank)
    end
    if mail and mail > 0 then
        self:Field(tip, theirs and L["In the Mailbox"] or L["In Your Mailbox"], mail, UI.MAIL_COLOR)
    end
end

-- What a click does, in both wordings: { on the one line, on a line of its own }. The ones more than one window
-- has; a window's own are given to Tips:Hint as two texts.
Tips.HINT = {
    open = { L["Click: Open"], L["Click: open this recipe"] },
    auction = { L["Click: Auction House"], L["Click: search the auction house"] },
    waypoint = { L["Right: Waypoint"], L["Right-click: set a waypoint"] },
    vendor = { L["Click: Waypoint"], L["Click: waypoint to the nearest vendor"] },
    preview = { L["Ctrl: Preview"], L["Ctrl-click: preview"] },
    route = { L["Alt: Add to Route"], L["Alt-click: add to the Skill Up Route"] },
    sources = { L["Click: All Sources"], L["Click: All Sources"] },
}

-- What the layout's builder shows of the engine's own parts.
Tips:Describe("window", { label = L["This Window's Lines"], fixed = true,
    desc = L["What one of the addon's windows writes on its own rows' tooltips, such as Take and Send in the Transfer Planner. It can be moved but not removed."] })
Tips:Describe("hints", { label = L["Click Hints"], style = "hint", page = "tt_hints",
    desc = L["What a click does, on the tooltips of the addon's windows."] })
Tips:Describe("keyHint", { label = function() return L["Hold %s for details"]:format(Tips:KeyName()) end, style = "hint",
    noKey = true,
    desc = L["Shows while a part is waiting for the detail key."] })

---------------------------------------------------------------------------
-- The kinds of tooltip and their default layouts
---------------------------------------------------------------------------
-- `sample`: the options' previewer's sample that shows the kind (Tooltips/Preview.lua); `samples`: the others
-- that are this kind of tooltip, which a part may ask for (its `sample`).
local PRICES = "auction,neutral,vendor,_,"
local QUEUE = "onList,queue,queueRecipes+,madeBy,stillToBuy"
local RECIPE = "sources,knownBy,couldLearn,couldLater"
Tips:AddLayout("items", { label = L["Items"], desc = L["Item tooltips outside the addon's windows, such as in your bags or at the auction house."], sample = "reagent", samples = { gear = true },
    default = PRICES .. "usedIn,_,craftsInto,_," .. QUEUE .. ",_,deSummary,deDetail+,_,keyHint" })
Tips:AddLayout("recipe", { label = L["Recipes"], desc = L["Recipe items, such as patterns and plans, wherever they are shown."], sample = "pattern",
    default = PRICES .. RECIPE .. ",_," .. QUEUE .. ",_,window,hints,sourcesKey,keyHint" })
Tips:AddLayout("order", { label = L["Crates & Writs"], desc = L["Crates and writs outside the addon's windows."], sample = "crate", samples = { writ = true },
    default = PRICES .. "crate,writ,_,keyHint" })
Tips:AddLayout("shop", { label = L["Shopping List"], desc = L["The rows of the Shopping List."], sample = "shop",
    default = "auction,neutral,vendor,rowCost,_,usedIn,_,queue,queueRecipes+,madeBy,yourChange,_,altChars,altTotal,altToBuy,_,altIgnored,_,window,hints,keyHint",
    also = RECIPE .. ",sourcesKey" })
Tips:AddLayout("window", { label = L["Windows"], desc = L["Items in the addon's other windows, such as the recipe list and the Transfer Planner."], sample = "recipe",
    default = PRICES .. "usedIn,_,window,hints,sourcesKey,keyHint",
    also = "craftsInto," .. QUEUE .. ",deSummary,deDetail+" })

-- A row of the Shopping List (or anything else with a place in the plan) has its own kind; any other tooltip of
-- the addon's windows is a recipe item's or the windows'. The game's tooltips go by their item.
Tips:Choose(function(itemID, window)
    if window and (window.shopRow or window.plan) then return "shop" end
    if itemID and FP.RecipeItems[itemID] then return "recipe" end
    if window then return "window" end
    return (FP.Crates[itemID] or FP.Writs[itemID]) and "order" or "items"
end)
