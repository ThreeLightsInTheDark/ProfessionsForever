local _, FP = ...
local L = FP.L
local UI = FP.UI
local O = FP.Options
local Tips = FP.Tooltips

-- The Tooltips category's pages: what ProfessionsForever adds to item tooltips and to its own windows' item tooltips.
-- Every change redraws the previewer docked beside the window (Tooltips/Preview.lua), through O:Refresh.

-- A choice's label: a locale key, or a function for labels that name the detail key.
local function LabelOf(labels, value)
    local label = labels[value]
    return type(label) == "function" and label() or L[label]
end

local function Choices(key, order, labels)
    return function()
        local db = FP.db
        local items = {}
        for _, value in ipairs(order) do
            items[#items + 1] = { text = LabelOf(labels, value), checked = db[key] == value, onSelect = function()
                db[key] = value
                O:Refresh()
            end }
        end
        return items
    end
end

local function Tip(w, text) UI:Tooltip(w, function(t) t:AddLine(text, 1, 1, 1, true) end) end

-- A checkbox for one saved setting; any change redraws the previewer.
local function Check(page, label, key, text)
    local cb = O.Check(page, label, function() return FP.db[key] end, function(v)
        FP.db[key] = v
        O:Refresh()
    end)
    Tip(cb, text)
    return cb
end

-- A drop list for one saved setting.
local function Drop(page, label, key, order, labels, text)
    local dd = O.DropList(page, label, function() return LabelOf(labels, FP.db[key]) end, Choices(key, order, labels))
    Tip(dd, text)
    return dd
end

local function WithKey(format) return function() return L[format]:format(Tips:KeyName()) end end

---------------------------------------------------------------------------
-- Layout
---------------------------------------------------------------------------
function O.BuildTipLayout(page)
    O.Section(page, L["Layout"])
    O.Note(page, L["Drag a part to move it. Drag it to the other list to add or remove it. Right-click a part for more options."])
    local unused = Tips.Builder:Create(page, { width = O.PAGE_W - 2, onChange = function() O:Refresh() end,
        onSample = function(name) Tips.Preview:SetSample(name) end,
        openPage = function(key) O:Select(key) end })
    local reset = O.ResetButton(page, L["Reset This Tab"], 150, function() Tips.Builder:ResetTab() end)
    reset:SetPoint("TOPRIGHT", unused, "BOTTOMRIGHT", 0, -8)
    O.AddRefresher(function() Tips.Builder:Refresh() end)
end

-- The page's reset puts every tab back.
function O.ResetTipLayout() wipe(FP.db.tipLayouts) end

---------------------------------------------------------------------------
-- General
---------------------------------------------------------------------------
local KEY_LABELS = { shift = "Shift", ctrl = "Ctrl", alt = "Alt" }
local GROUPS = { "box", "rule", "inset", "off" }
local GROUP_LABELS = { box = "Outlined Box", rule = "Label and Line", inset = "Shaded Panel", off = "Off" }
function O.BuildTipGeneral(page)
    O.Section(page, L["General"])
    Drop(page, L["Detail Key"], "tipDetailKey", Tips.KEY_ORDER, KEY_LABELS,
        L["Hold it for the parts a layout shows only while it is held, such as each character's queued recipes and every disenchant result."])
    Drop(page, L["Group the Addon's Lines"], "tipGroup", GROUPS, GROUP_LABELS,
        L["Sets the lines the addon adds to item and creature tooltips apart, under its name."])
    O.Slider(page, L["Indent"], 0, 8, 1, function() return FP.db.tipIndent end, function(v)
        FP.db.tipIndent = v
        O:Refresh()
    end, "%d")

end

function O.ResetTipGeneral()
    O.ResetKeys("tipDetailKey", "tipGroup", "tipIndent")
end

---------------------------------------------------------------------------
-- Lines: how the queue's and the alts' parts are written
---------------------------------------------------------------------------
function O.BuildTipLines(page)
    O.Section(page, L["Queued Recipes"])
    Check(page, L["Group by Character"], "queueTooltipGroup",
        L["A line per character with their total, their recipes under it. Off: one list, your alts' recipes with their name after."])
    Check(page, L["Show Craft Counts"], "queueTooltipCrafts",
        L["\"40x\" before each recipe: how many crafts are queued."])

    O.Section(page, L["Each Character"])
    Check(page, L["Show How Many Are in the Bank"], "altTipBank", L["\"(26 bank)\" after what they have."])
    Check(page, L["Show What to Send"], "altTipSend",
        L["\"Send 42\": what the plan takes from them. \"Could Send\" while your alts don't count toward planning."])

    O.Section(page, L["Used In"])
    Check(page, L["Mark Queued Reagents"], "tipTrackedReagents",
        L["Mark professions whose recipes in your crafting queue need this reagent."])
    Check(page, L["Mark Tracked Reagents"], "tipObjectiveReagents",
        L["Mark professions whose recipes in the objective tracker need this reagent."])
    Check(page, L["Mark Favorite Recipes"], "tipFavoriteReagents",
        L["Show a star if a favorite recipe uses this reagent."])
end

function O.ResetTipLines()
    O.ResetKeys("queueTooltipGroup", "queueTooltipCrafts", "altTipBank", "altTipSend", "tipTrackedReagents",
        "tipObjectiveReagents", "tipFavoriteReagents")
end

---------------------------------------------------------------------------
-- Prices and Hints
---------------------------------------------------------------------------
function O.BuildTipHints(page)
    O.Section(page, L["Prices and Hints"])
    Check(page, L["Hide the Auction Price When Auctionator Shows One"], "tipAuctionDefer",
        L["Auctionator adds its own Auction line when its auction price tooltip setting is on, so the addon's Auction Price is left off then."])
    Check(page, L["Click Hints on Separate Lines"], "tipHintsFull",
        L["What a click does, each action on a line of its own. Off: all on one line, \"Click: Auction House, Right: Menu\"."])
    Check(page, L["Show Where a Vendor Sells It"], "tipVendor",
        L["\"Sold by\" with the vendor, and Right-click for a waypoint to the nearest one."])
end

function O.ResetTipHints()
    O.ResetKeys("tipAuctionDefer", "tipHintsFull", "tipVendor")
end

---------------------------------------------------------------------------
-- Recipes
---------------------------------------------------------------------------
local PLACE = { "row", "beside", "corner" }
local PLACE_LABELS = { row = "Over the Recipe Panel", beside = "Beside the Window", corner = "Beside the Window, at the Top of the List" }
local SIDE = { "left", "right" }
local SIDE_LABELS = { left = "Left", right = "Right" }
local RECIPE_SHOW = { "always", "shift" }
local RECIPE_SHOW_LABELS = { always = "Always", shift = WithKey("While Holding %s") }

function O.BuildTipRecipes(page)
    O.Section(page, L["Recipes"])
    local intro = O.Label(page, L["The recipe list's tooltips and the recipe's detail panel."])
    intro:SetTextColor(0.7, 0.7, 0.7)
    page.y = page.y - O.ROW_H
    Check(page, L["Show Where Learned Recipes Came From"], "tipLearnedSource",
        L["Keep the trainer, vendor or other source after you learn a recipe, not only while it is unlearned."])
    Drop(page, L["Recipe List Tooltip"], "tipRecipePlace", PLACE, PLACE_LABELS,
        L["Where the tooltip of a recipe in the list goes. Beside the Window keeps it off the recipe panel, so the reagents stay readable: level with the recipe you point at, or always level with the top of the list."])
    local side = Drop(page, L["Side of the Window"], "tipRecipeSide", SIDE, SIDE_LABELS,
        L["The side a tooltip beside the window is on. Worn gear's comparison tooltips open further out on the same side. It moves to the other side when the screen has no room."])
    Drop(page, L["Show the Recipe List Tooltip"], "tipRecipeShow", RECIPE_SHOW, RECIPE_SHOW_LABELS,
        L["Always, or only while you hold the detail key (Options, Tooltips, General)."])

    O.AddRefresher(function() side:SetActive(FP.db.tipRecipePlace ~= "row") end)
end

function O.ResetTipRecipes()
    O.ResetKeys("tipLearnedSource", "tipRecipePlace", "tipRecipeSide", "tipRecipeShow")
end

---------------------------------------------------------------------------
-- Disenchant Results
---------------------------------------------------------------------------
local NEEDS = { "none", "any", "self" }
local NEEDS_LABELS = { none = "Not Required", any = "Any of Your Characters", self = "This Character" }

function O.BuildDisenchantTooltips(page)
    O.Section(page, L["Disenchant Results"])
    Drop(page, L["Requires Enchanting"], "deTooltipNeeds", NEEDS, NEEDS_LABELS,
        L["Only show it when one of your characters, or this one, knows Enchanting. Not Required shows it everywhere, to decide what to sell and what to send to your enchanter."])
    Check(page, L["Hide on Soulbound Gear Unless This Character Knows Enchanting"], "deTooltipBoundSelf",
        L["Soulbound gear can't be mailed to your enchanter, so on a character without Enchanting its disenchant lines only clutter the tooltip."])
    Check(page, L["Show the Best Choice"], "deTooltipVerdict",
        L["Lead with what to do with the item: disenchant it, sell it to a vendor or sell it at auction, and what that earns after the 5% auction house cut. Every Result also lists each choice's value. Needs Auctionator. Off: just the disenchant value."])
end

function O.ResetDisenchantTooltips()
    O.ResetKeys("deTooltipNeeds", "deTooltipVerdict", "deTooltipBoundSelf")
end

-- Any option changing redraws the previewer (it is hidden off the Tooltips pages, so this costs nothing there).
O.AddRefresher(function() Tips.Preview:Refresh() end)
