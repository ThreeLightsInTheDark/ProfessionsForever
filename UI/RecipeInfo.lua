local _, FP = ...
local L = FP.L
local UI = FP.UI
local STATUS_COLORS, Hex = UI.STATUS_COLORS, UI.Hex

-- Where a recipe comes from, and the preview, track and link actions on it. Shared by the recipe list's rows and the
-- recipe panel (UI/RecipeList.lua, UI/Detail.lua, UI/DetailPanel.lua).

-- "Name (Zone)" for a remembered trainer record or a quest's giver, with the holiday a quest is only given in.
local function TrainerWhere(trainer)
    return FP.Waypoint.Label(trainer.npc, trainer.zone, trainer.holiday)
end

-- "Quest: Klaven's Tower (Agent Kearnen)" for a quest that rewards a recipe (an FP.RecipeQuests entry), or
-- "Quest: Small Rockets (Fariel Starsong, Lunar Festival)" for one only given in a holiday.
function UI.QuestSource(q)
    local holiday = FP.Waypoint.HolidayName(q.holiday)
    return ("%s (%s)"):format(L["Quest: %s"]:format(q.quest), holiday and ("%s, %s"):format(q.npc, holiday) or q.npc)
end

-- What the recipe makes, when it can be worn and so previewed.
function UI.PreviewLink(recipeID)
    local output = FP.Recipes:OutputInfo(recipeID)
    local link = output and (output.hyperlink or (output.itemID and select(2, C_Item.GetItemInfo(output.itemID))))
    if link and C_Item.IsDressableItemByID(link) then return link end
end

-- Ctrl-click preview: opens the dressing room on the recipe's result. Returns true when it did.
function UI.PreviewRecipe(recipeID)
    local link = recipeID and UI.PreviewLink(recipeID)
    if not (link and DressUpLink(link)) then return false end
    if DressUpFrame then DressUpFrame:Raise() end -- already-open dressing room stays under our clicked window otherwise
    return true
end

-- A learned recipe is tracked in the game's own objective tracker (shows its reagents as you gather them);
-- an unlearned one gets a waypoint to where it is learned.
local function ToggleTracked(e)
    C_TradeSkillUI.SetRecipeTracked(e.id, not C_TradeSkillUI.IsRecipeTracked(e.id, false), false)
    UI:UpdateDetail()
end

function UI.TrackRecipe(e)
    if FP:IsReadOnly() then return end
    if not e.learned then return FP.Waypoint:ForRecipe(e.id) end
    ToggleTracked(e)
end

-- Chat-link click: link the thing, or, as in Blizzard's window, track the recipe in the objective tracker (learned or
-- not) when no chat box takes it. Not while the auction house is open: there the click is a search. True when the
-- click was spent.
function UI.LinkOrTrack(link, e)
    local held, inChat = UI.LinkToChat(link)
    if inChat or held and AuctionHouseFrame and AuctionHouseFrame:IsShown() then return true end
    if e and IsModifiedClick("RECIPEWATCHTOGGLE") then
        if not FP:IsReadOnly() then ToggleTracked(e) end
        return true
    end
    return held
end

-- Whether to show where a recipe comes from: always while unlearned, and once learned with the Tooltips option on.
function UI.ShowsSource(e)
    return not e.learned or FP.db.tipLearnedSource
end

-- "New in Forever", or "Changed in Forever: Reagents, Trainer Cost" for a recipe 1.12 had differently
-- (Data/RecipeSources.lua); nil for one that is as it was.
local CHANGES = { r = "Reagents", o = "Result", s = "Trainer Skill", c = "Trainer Cost" }
function UI.ForeverTagText(recipeID)
    local tag = FP.RecipeForever[recipeID]
    if not tag then return end
    if tag == "N" then return L["New in Forever"] end
    local what = {}
    for code in tag:sub(2):gmatch(".") do what[#what + 1] = L[CHANGES[code]] end
    return L["Changed in Forever: %s"]:format(table.concat(what, ", "))
end

-- The infinity that marks a recipe new in Forever (gold) or changed in Forever (blue): its texture, or nil for a recipe
-- that is as it was, or with the option off. Drawn by tools/gen_forever_icon.py.
local FOREVER_NEW = "Interface\\AddOns\\ProfessionsForever\\Media\\forever-new"
local FOREVER_CHANGED = "Interface\\AddOns\\ProfessionsForever\\Media\\forever-changed"
function UI.ForeverIcon(recipeID)
    local tag = FP.db.foreverIcon and FP.RecipeForever[recipeID]
    return tag and (tag == "N" and FOREVER_NEW or FOREVER_CHANGED) or nil
end

-- Sources on a tooltip, the same wherever the addon names them: a gold heading per group and a line per source,
-- never wrapped, its name at the left and its zone and notes (a drop's chance, a limited supply) in gray at the
-- right. groups: { { head, rows = { { name, notes = { text }, doubtful } } } }, a recipe's as Waypoint:SourcesFor
-- has them, nearest first. The first SOURCES_SHORT show; the detail key shows up to SOURCES_FULL, and a gray
-- "+12 more" line counts the rest and names the key. One source over the limit is shown too: the "+1 more" line
-- would take the same room.
local SOURCES_SHORT, SOURCES_FULL = 3, 25
function UI.AddSourceRows(tip, groups)
    local Tips = FP.Tooltips
    local count = 0
    for _, group in ipairs(groups) do count = count + #group.rows end
    local short = not Tips:DetailDown()
    local room = short and SOURCES_SHORT or SOURCES_FULL
    if count == room + 1 then room = count end
    local one, shown = Tips:Indent(1), 0
    for _, group in ipairs(groups) do
        if shown >= room then break end
        tip:AddLine(group.head, 1, 0.82, 0)
        for _, r in ipairs(group.rows) do
            if shown >= room then break end
            local c = r.doubtful and 0.6 or 1
            tip:AddDoubleLine(one .. r.name, table.concat(r.notes, ", "), c, c, c, 0.6, 0.6, 0.6)
            shown = shown + 1
        end
    end
    if shown < count then
        local more = L["+%d more"]:format(count - shown)
        if short then
            more = ("%s (%s)"):format(more, L["Hold %s for details"]:format(Tips:KeyName()))
        end
        tip:AddLine(one .. more, 0.6, 0.6, 0.6)
    end
end

-- [tooltip] = the recipe whose source list it shows now; false once it is cleared.
local listed = {}

-- A recipe's source list (AddSourceRows), once per tooltip. On an item that teaches a recipe the item tooltips'
-- Recipe Items block adds it first (Tooltips/RecipeItems.lua), in the addon's windows too, so a window that goes on
-- to say where the recipe comes from (AddSourceLines) adds no second list. Returns true when it added the list.
function UI.AddSourceList(tip, recipeID, groups)
    if not groups[1] or listed[tip] == recipeID then return false end
    if listed[tip] == nil then tip:HookScript("OnTooltipCleared", function() listed[tip] = false end) end
    listed[tip] = recipeID
    UI.AddSourceRows(tip, groups)
    return true
end

-- A recipe's sources as AddSourceRows takes them, a group per kind that has any ({ kind, head, rows }), without the
-- auction house; and whether Questie's vendors are still being looked up.
function UI.SourceGroups(recipeID)
    local sources = FP.Waypoint:SourcesFor(recipeID)
    local groups = {}
    for _, group in ipairs(sources.groups) do
        if group.kind ~= "A" then
            groups[#groups + 1] = { kind = group.kind, head = L[UI.SOURCE_KINDS[group.kind]], rows = group.rows }
        end
    end
    return groups, sources.loading
end

-- The vendors that sell an item, under a "Vendors" heading; the options' previewer has one made-up vendor
-- (Tips.preview.vendor). Not on a tooltip that has a recipe's source list already (an item that teaches one, on a
-- Shopping List row): its vendors are in that list.
function UI.AddVendorRows(tip, itemID)
    if listed[tip] then return end
    local preview = FP.Tooltips.preview
    local name = preview and preview.vendor
    local rows = name and { { name = name, notes = {} } } or FP.Waypoint:VendorRows(itemID)
    if rows[1] then UI.AddSourceRows(tip, { { head = L[UI.SOURCE_KINDS.V], rows = rows } }) end
end

-- The key that opens the Sources list of the recipe the tooltip under the mouse names (Bindings.xml; UI/Launcher.lua
-- makes its button, Tooltips/RecipeItems.lua opens the list).
local SOURCES_KEY = "CLICK ProfessionsForeverKey_sources:LeftButton"

-- For a tooltip that lists a recipe's sources: "F6: All Sources", or where to bind the key while it has none; nil
-- for any other tooltip. The tooltip's hint lines show it (Tips:Finish). The key opens the recipe the game tooltip
-- lists sources for (AddSourceList notes it), which is how it knows what a row of the addon's is about.
function UI.SourcesKeyText(tip)
    if not listed[tip] then return end
    local key = GetBindingKey(SOURCES_KEY)
    return key and L["%s: All Sources"]:format(GetBindingText(key))
        or L["All Sources: bind a key under Options, Quick Buttons"]
end

-- The recipe the showing game tooltip lists sources for, for the key.
function UI.HoveredSources()
    return GameTooltip:IsShown() and listed[GameTooltip] or nil
end

-- Adds where a recipe comes from to `tip`, GameTooltip unless given: every source (AddSourceList, unless the tooltip
-- has the list already), what its trainer asks, and its item's auction price. Returns true when a right-click can
-- set a waypoint to it, for the caller's hints; never for a learned one. The options' previewer has a made-up
-- source (Tips.preview.source: { trainers }).
function UI.AddSourceLines(recipeID, learned, tip)
    tip = tip or GameTooltip
    local pv = FP.Tooltips.preview and FP.Tooltips.preview.source
    if not pv and not learned and FP.RecipeHidden(recipeID) then
        tip:AddLine(L["Not Discovered Yet"], 1, 0.82, 0)
        tip:AddLine(L["Nobody has found what this recipe makes yet, so where it is learned is not known."], 0.8, 0.8, 0.8, true)
        return
    end
    if not pv and not learned and FP.RecipeNotInGame(recipeID) then
        tip:AddLine(L["Not in Forever Yet"], 1, 0.82, 0)
        tip:AddLine(L["The vendor that sells this recipe is not in the game yet."], 0.8, 0.8, 0.8, true)
        return
    end
    local groups, loading
    if pv then
        local rows = {}
        for i, t in ipairs(pv.trainers) do rows[i] = { name = t.npc, notes = {} } end
        groups = { { kind = "T", head = L[UI.SOURCE_KINDS.T], rows = rows } }
    else
        groups, loading = UI.SourceGroups(recipeID)
    end
    local has = {}
    for _, group in ipairs(groups) do has[group.kind] = true end
    local tag = not pv and UI.ForeverTagText(recipeID)
    if tag then UI.AddHint(tip, tag, true) end
    UI.AddSourceList(tip, recipeID, groups)
    -- What a trainer asks: seen on a Forever build, or 1.12's where no one has seen Forever's.
    local skill, cost, seen
    if has.T and not pv then skill, cost, seen = FP.Waypoint.TrainerLearn(recipeID) end
    if skill then
        tip:AddDoubleLine(L[seen and "Trainer Asks: Skill %d" or "Trainer Asks: Skill %d (Classic Value)"]:format(skill), FP.Prices:Format(cost), 0.75, 0.75, 0.75, 1, 1, 1)
    end
    if loading then tip:AddLine(L["Looking up vendors..."], 0.6, 0.6, 0.6) end
    -- Its item at the auction house, when it can be traded and a price is known: often quicker than its source.
    -- Not on that item's own tooltip, where the price is in the prices block or on Auctionator's line.
    local auction, auctionItem = nil, nil
    if not pv then auction, auctionItem = FP.Guide:RecipeAuction(recipeID) end
    if auction and auctionItem ~= select(3, tip:GetItem()) then
        FP.Tooltips:Field(tip, L["Recipe at Auction"], FP.Prices:Format(auction) .. FP.Prices:AgeNote(auctionItem))
    end
    if not (groups[1] or loading) then
        -- Nothing listed: the game's own source text where it has one. Else a recipe an item teaches is not a
        -- trainer's: say which item, and that nobody knows yet where it comes from.
        local src = C_TradeSkillUI.GetRecipeSourceText(recipeID)
        local item = FP.Waypoint.RecipeItemsOf(recipeID)[1]
        if src and src ~= "" then
            tip:AddLine(src, 1, 0.82, 0, true)
        elseif FP.Guide:IsStarter(recipeID) then
            tip:AddLine(L["Comes With the Profession"], 1, 0.82, 0)
            tip:AddLine(L["Every character knows this recipe from the moment the profession is learned."], 0.75, 0.75, 0.75, true)
        elseif item then
            tip:AddLine(L["Taught by: %s"]:format(FP.ItemName(item)), 1, 0.82, 0, true)
            tip:AddLine(L["Where it drops or who sells it is not known yet."], 0.75, 0.75, 0.75, true)
        else
            tip:AddLine(L["Source not discovered yet"], 1, 0.82, 0)
            tip:AddLine(L["Visit a trainer for this profession and ProfessionsForever will remember what they teach."], 0.75, 0.75, 0.75, true)
            tip:AddLine(L["Recipes a trainer doesn't offer are usually sold by a vendor, dropped, or earned from a quest."], 0.6, 0.6, 0.6, true)
        end
    end
    return not pv and not learned and FP.Waypoint:Available(recipeID) and (has.T or has.V or has.Q or has.D or has.O) or false
end

-- The kinds of source a recipe can have (FP.Waypoint:SourcesFor's groups), as the Sources flyout heads them and the
-- source line counts them.
UI.SOURCE_KINDS = { T = "Trainers", V = "Vendors", Q = "Quests", D = "Dropped By", O = "Found In", I = "Contained In", C = "Crafted With", A = "Auction House" }

-- The source a waypoint goes to first, in words (the trainer, and how many others), whether a location is known to
-- set a waypoint to, and that source's kind (UI.SOURCE_KINDS; nil when none is known).
local function FirstSource(recipeID)
    if FP.RecipeHidden(recipeID) then return L["Not Discovered Yet"], false end
    if FP.RecipeNotInGame(recipeID) then return L["Not in Forever Yet"], false end
    local trainers = FP.Waypoint:TrainersFor(recipeID)
    if trainers[1] then
        local text = L["Trained by: %s"]:format(TrainerWhere(trainers[1]))
        if #trainers > 1 then text = text .. " (" .. L["+%d more"]:format(#trainers - 1) .. ")" end
        return text, true, "T"
    end
    local sold, loading = FP.Waypoint:Summary(recipeID)
    if sold then return L["Sold by: %s"]:format(sold), true, "V" end
    local quest = FP.Waypoint:QuestsFor(recipeID)[1]
    if quest then return UI.QuestSource(quest), true, "Q" end
    local dropped, found = FP.Waypoint:DropSummary(recipeID)
    if dropped or found then return dropped or found, true, dropped and "D" or "O" end
    if loading then return L["Looking up vendors..."], false end
    -- Known, but with no place a waypoint can lead to: an item it comes out of, a recipe that crafts it.
    local inside, crafted = FP.Waypoint:MadeSummary(recipeID)
    if inside or crafted then return inside or crafted, false, inside and "I" or "C" end
    if FP.Guide:IsStarter(recipeID) then return L["Comes With the Profession"], false end
    return L["Location not currently known"], false
end

-- One line on where a recipe is learned from, and whether a location is known to set a waypoint to. With `all`,
-- for the recipe panel (which shows the line in gold for any source, waypoint or not): the line goes on with how many sources of each other kind there are ("Trained by: Name
-- (Zone)  -  Vendors: 2  -  Dropped By: 7"), and a third return is how many sources it has in all (the Sources
-- window's list).
function UI.SourceSummary(recipeID, all)
    local text, known, kind = FirstSource(recipeID)
    if not all then return text, known end
    local sources = FP.Waypoint:SourcesFor(recipeID)
    local parts = { text }
    for _, group in ipairs(sources.groups) do
        if group.kind == "A" then -- not a kind to count: what the recipe's item costs there
            parts[#parts + 1] = L["Auction: %s"]:format(FP.Prices:Format(group.rows[1].price))
        elseif group.kind ~= kind then
            parts[#parts + 1] = ("%s: %d"):format(L[UI.SOURCE_KINDS[group.kind]], group.count)
        end
    end
    return table.concat(parts, "  -  "), known, sources.count
end

-- "Requires skill 150" for a recipe that needs more than the starting skill (its recipe item's, or its trainer's): green once the open profession's skill
-- reaches it, red until then.
function UI.RequiredSkillText(recipeID)
    local need = FP.Guide:RequiredSkill(recipeID)
    if not need then return end
    local level = select(2, FP.RankInfo()) or 0
    return Hex(level >= need and STATUS_COLORS.full or STATUS_COLORS.missing) .. L["Requires skill %d"]:format(need) .. "|r"
end
