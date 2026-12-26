local _, FP = ...
local L = FP.L
local UI = FP.UI
local RecipeRowHeight = UI.RecipeRowHeight

-- Sorts: key, label in the menu, label on the button. In the menu's order: alphabetical.
local SORTS = {
    { "craftable", "Craftable Amount", "Craftable" }, { "ilevel", "Item Level", "Item Level" }, { "name", "Name", "Name" },
    { "profit", "Profit", "Profit" }, { "sale", "Sale Price", "Sale Price" },
    { "chance", "Skill Up Chance", "Chance" }, { "difficulty", "Skill Up Difficulty", "Skill Up" },
}
-- The View menu's choices of what each recipe shows at the right of its row (FP.db.listShows, UI/RecipeList.lua).
local LIST_SHOWS = { { "craftable", "Number Craftable" }, { "cost", "Crafting Cost" }, { "profit", "Profit" } }
-- The Filters menu (UI/Common/ListHeader.lua): a heading, then its choices, one of each group at a time.
local FILTERS = {
    { header = "Materials" },
    { "matsFilter", "Any", value = "any" }, { "matsFilter", "Ready to Craft", value = "ready" },
    { "matsFilter", "Have Main Materials", value = "main" }, { "matsFilter", "Have Some Materials", value = "some" },
    { header = "Recipes" },
    { "knownFilter", "Learned", value = "learned" }, { "knownFilter", "Learned and Unlearned", value = "all" },
    { "knownFilter", "Unlearned Only", value = "unlearned" },
    { header = "Skill Up" },
    { "skillFilter", "Any", value = "any" }, { "skillFilter", "Can Skill Up", value = "can" },
    { "skillFilter", "Orange and Yellow Only", value = "high" },
    { "favoritesOnly", "Favorites Only" },
}
-- The same at 300, where the Skill Up filter does nothing (UI:RefreshFilter): its heading says so and its choices are
-- dimmed, still pickable for the professions below 300.
local FILTERS_AT_MAX = {}
for i, f in ipairs(FILTERS) do
    if f.header == "Skill Up" then
        FILTERS_AT_MAX[i] = { header = "Skill Up (No Effect at 300)" }
    elseif f[1] == "skillFilter" then
        FILTERS_AT_MAX[i] = { f[1], f[2], value = f.value, dim = true }
    else
        FILTERS_AT_MAX[i] = f
    end
end

-- The saved sort, except that the price sorts count as name without Auctionator.
local function SortKey()
    local key = FP.db.sortKey
    return FP.Recipes.PRICE_SORTS[key] and not FP.Prices:Available() and "name" or key
end

-- Left panel: the search, sort and filter rows (UI/Common/ListHeader.lua) and the recipe list.
function UI:CreateRecipePanel(f)
    local left = CreateFrame("Frame", "ProfessionsForeverRecipePanel", f, "BackdropTemplate")
    left:SetPoint("TOPLEFT", 8, -93)
    left:SetPoint("BOTTOMLEFT", 8, 8 + UI:FooterReserve())
    left:SetWidth(325)
    f.left = left
    self:Skin(left, "panel")

    -- Recipe names in the list that have every word of the text, those starting with its first word first. When no
    -- name has them as typed, the names that have them but for a typo.
    local function SearchMatches(text)
        if #text < 2 then return {} end
        local words = FP.Recipes.SearchWords(text)
        if #words == 0 then return {} end
        local prefix, within, seen = {}, {}, {}
        for pass = 1, 2 do
            for _, e in ipairs(UI.filtered) do
                e.nameLower = e.nameLower or strlower(e.name)
                if not seen[e.nameLower] and FP.Recipes.HasWords(e.nameLower, words, pass == 2) then
                    seen[e.nameLower] = true
                    local group = strfind(e.nameLower, words[1], 1, true) == 1 and prefix or within
                    group[#group + 1] = e
                end
            end
            if #prefix + #within > 0 then break end
        end
        local function ByName(a, b) return a.nameLower < b.nameLower end
        table.sort(prefix, ByName)
        table.sort(within, ByName)
        local out = {}
        for _, e in ipairs(prefix) do out[#out + 1] = e.name end
        for _, e in ipairs(within) do out[#out + 1] = e.name end
        return out
    end
    -- Expand / collapse every category header in the list.
    local function SetAllCollapsed(collapse)
        local collapsed = FP.db.collapsedCategories
        wipe(collapsed)
        if collapse then
            for id in pairs(FP.Recipes.categories) do collapsed[id] = true end
        end
        UI:RefreshFilter()
        UI:UpdateList()
    end
    local function Relist() UI:Relist() end

    local header = self:CreateListHeader(left, -7, {
        name = "ProfessionsForeverSearch",
        onSearch = function(text)
            if UI.search == text then return end -- also the box emptied for another profession (UI:RefreshFilter)
            UI.search = text
            UI:Relist()
        end,
        matches = SearchMatches,
        -- A suggestion picked: the recipe is selected, rather than waiting out the typing pause.
        pick = function(name)
            for _, e in ipairs(UI.filtered) do
                if e.name == name then
                    UI:Select(e.id)
                    UI:ScrollToSelected()
                    return
                end
            end
        end,
        sorts = SORTS,
        getSort = SortKey,
        setSort = function(key) FP.db.sortKey = key end,
        sortShown = function(key) return not FP.Recipes.PRICE_SORTS[key] or FP.Prices:Available() end,
        descKey = "sortDesc",
        onSort = Relist,
        categoryLabel = function() return UI.categoryName or L["All Categories"] end,
        categoryItems = function()
            local function Pick(name) UI.categoryName = name UI:Relist() end
            -- The headers' switch comes first: a long category list scrolls, and the switch would be out of sight below it.
            local items = {
                { text = L["Show Category Headers"], checked = not FP.db.hideCategories, onSelect = function()
                    FP.db.hideCategories = not FP.db.hideCategories
                    UI:Relist()
                end },
                { text = L["All Categories"], checked = UI.categoryName == nil, onSelect = function() Pick(nil) end },
            }
            for _, c in ipairs(FP.Recipes:CategoryNames()) do
                items[#items + 1] = { text = c.name, indent = c.depth, checked = UI.categoryName == c.name,
                    onSelect = function() Pick(c.name) end }
            end
            return items
        end,
        onCollapse = SetAllCollapsed,
        canCollapse = function() return next(FP.Recipes.categories) ~= nil end,
        hideCollapse = function() return FP.db.hideCategories end,
        onDensity = function()
            UI:SetNumRows(f:GetHeight())
            f.scroll.barScrollTo(0)
            UI:SyncFilters()
            UI:UpdateList()
            UI:UpdateDetail()
        end,
        view = { header = "Show in List", key = "listShows", choices = LIST_SHOWS, onChange = function() UI:UpdateList() end,
            tip = "What each recipe shows at the right of its row: how many you can craft, what one craft costs, or its profit at the auction house." },
        filters = function() return (select(2, FP.RankInfo()) or 0) >= FP.MAX_SKILL and FILTERS_AT_MAX or FILTERS end,
        filterDefaults = FP.filterDefaults,
        onFilter = Relist,
        filterActive = function() return UI.categoryName ~= nil end,
        onReset = function() UI.categoryName = nil end,
        extra = function(parent) return FP.ReagentSearch:CreateButton(parent, 24) end,
    })
    f.listHeader, f.search = header, header.search
    self:CreateRecipeList(f)
end

-- The scrolling recipe list.
function UI:CreateRecipeList(f)
    local left = f.left
    local list = CreateFrame("Frame", "ProfessionsForeverRecipeList", left)
    list:SetPoint("TOPLEFT", 6, f.listHeader.bottom)
    list:SetPoint("BOTTOMRIGHT", -6, 2)
    f.list = list
    local scroll = CreateFrame("ScrollFrame", "ProfessionsForeverRecipeScroll", list, "FauxScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT")
    scroll:SetPoint("BOTTOMRIGHT", -UI.BAR_GUTTER, 0)
    scroll:SetScript("OnVerticalScroll", function(s, offset)
        FauxScrollFrame_OnVerticalScroll(s, offset, RecipeRowHeight(), function() UI:UpdateList() end)
    end)
    f.scroll = scroll
    local scrollBar = scroll.ScrollBar or _G["ProfessionsForeverRecipeScrollScrollBar"]
    self:AttachScrollbar(scroll, scrollBar, list)
    list:EnableMouseWheel(true)
    list:SetScript("OnMouseWheel", function(_, delta)
        scroll.barScrollTo(scroll:GetVerticalScroll() - delta * RecipeRowHeight() * 3)
    end)
end
