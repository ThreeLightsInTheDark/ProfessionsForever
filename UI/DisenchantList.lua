local _, FP = ...
local L = FP.L
local UI = FP.UI
local Mode = UI.DEMode -- UI/DisenchantMode.lua

-- Disenchanting Mode's list: which items it shows, in what order and under which headers, and the left panel with
-- its rows, search, sort, category and filters.

local RowHeight = UI.RecipeRowHeight -- the row spacing setting, shared with the recipe list
local MAX_ROWS = 40
-- Sorts: key, label in the menu, label on the button.
local SORTS = { { "name", "Name", "Name" }, { "level", "Item Level", "Level" }, { "quality", "Quality", "Quality" },
    { "value", "Best Value", "Value" } }
-- The Filters menu, in order: db key, label (defaults in FP.deFilterDefaults). Show Other Characters is left out on
-- another character's Enchanting, and Worth Disenchanting Only needs prices.
local FILTERS = {
    { "deShowOthers", "Show Other Characters" }, { "deShowBank", "Show Bank Items" }, { "deShowMail", "Show Mailbox Items" },
    { "deShowUncommon", "Show Uncommon" }, { "deShowRare", "Show Rare" }, { "deShowEpic", "Show Epic" },
    { "deHideSets", "Hide Equipment Set Pieces" }, { "deWorthOnly", "Worth Disenchanting Only" },
}
local WARN_ICON = "Interface\\DialogFrame\\UI-Dialog-Icon-AlertNew" -- on the row of an item with a warning
local BANK_COLOR = Mode.BANK_COLOR
-- Where an item is (Place below), on its row and, for another character's, in the detail panel.
local PLACE_LABELS = { bags = "Bags", bank = "Bank", mail = "Mailbox" }
local display = Mode.display
local search = ""
-- The category picked in the header: nil for all, "bags", "bank", "mail", or another character's key.
local category
local Key, OwnerName, MyName, Recipient, InPlan, OtherFaction = Mode.Key, Mode.OwnerName, Mode.MyName, Mode.Recipient, Mode.InPlan, Mode.OtherFaction
local QualityHex, Warnings, AddWarningLines, Values, Passes, Place = Mode.QualityHex, Mode.Warnings, Mode.AddWarningLines, Mode.Values, Mode.Passes, Mode.Place
local Selected = Mode.Selected

---------------------------------------------------------------------------
-- List
---------------------------------------------------------------------------
-- What an item sorts by, besides its name: higher item levels, qualities and values first.
local function SortValue(it, key)
    if key == "level" then return -it.level end
    if key == "quality" then return -it.quality end
    if key == "value" then
        it.values = it.values or Values(it)
        return -it.values.bestValue
    end
    return 0
end

-- The group an item is listed under: "bags", "bank", "mail" or its character's key.
local function GroupOf(it) return it.owner or Place(it) end

local OWN_GROUPS = { bags = "In Your Bags", bank = "In Your Bank", mail = "In Your Mailbox" }
local function GroupTitle(id, it)
    if OWN_GROUPS[id] then return L[OWN_GROUPS[id]] end
    return L["On %s"]:format(OwnerName(it))
end

-- Every group the items fall in, bags, bank and mailbox first, then the other characters in the order DE:ScanOthers
-- gives them: { { id, title } }. For the category menu, so a group stays pickable while filters hide its items.
local function Groups()
    local out, seen = {}, {}
    for _, id in ipairs({ "bags", "bank", "mail" }) do
        out[#out + 1], seen[id] = { id, GroupTitle(id) }, true
    end
    for _, it in ipairs(Mode.items) do
        local id = GroupOf(it)
        if not seen[id] then
            seen[id] = true
            out[#out + 1] = { id, GroupTitle(id, it) }
        end
    end
    return out
end

-- The shown rows: a header per group, then its items unless the group is collapsed (a search shows them all),
-- filtered by the search, the category and the Filters menu.
local function BuildDisplay()
    wipe(display)
    local db = FP.db
    local key, desc, needle = db.deSort, db.deSortDesc, strlower(search)
    local groups, byID = {}, {}
    for _, g in ipairs(Groups()) do
        byID[g[1]] = { id = g[1], title = g[2], list = {} }
        groups[#groups + 1] = byID[g[1]]
    end
    if category and not byID[category] then category = nil end -- that character has nothing listed any more
    for _, it in ipairs(Mode.items) do
        local id = GroupOf(it)
        if (not category or category == id) and Passes(it)
            and (needle == "" or strfind(strlower(it.name), needle, 1, true)) then
            table.insert(byID[id].list, it)
        end
    end
    for _, g in ipairs(groups) do
        table.sort(g.list, function(a, b)
            local va, vb = SortValue(a, key), SortValue(b, key)
            if va ~= vb then
                if desc then return va > vb end
                return va < vb
            end
            if a.name ~= b.name then
                if desc and key == "name" then return a.name > b.name end
                return a.name < b.name
            end
            return Key(a) < Key(b)
        end)
        if #g.list > 0 then
            local open = needle ~= "" or not db.deCollapsed[g.id]
            display[#display + 1] = { header = g.title, group = g.id, open = open, count = #g.list }
            if open then
                for _, it in ipairs(g.list) do display[#display + 1] = it end
            end
        end
    end
end

-- Rescans and keeps the selection on the same item when it is still there; after a disenchant empties its slot, the
-- item now in that place in the list is picked instead.
local function Rescan()
    local oldIndex
    for i, row in ipairs(display) do
        if not row.header and Key(row) == Mode.selectedKey then oldIndex = i end
    end
    if not Mode.following then oldIndex, Mode.followRow = oldIndex or Mode.followRow, nil end
    Mode.items = FP.Disenchant:Scan()
    local to = Recipient()
    if to then
        -- Only unbound gear can be mailed, and only within a faction.
        local sendable = {}
        if not OtherFaction(to) then
            for _, it in ipairs(Mode.items) do
                if not it.bound then sendable[#sendable + 1] = it end
            end
        end
        Mode.items = sendable
    else
        -- Always scanned; the Show Other Characters filter hides them.
        for _, it in ipairs(FP.Disenchant:ScanOthers()) do Mode.items[#Mode.items + 1] = it end
    end
    BuildDisplay()
    if Mode.following then
        for _, it in ipairs(Mode.items) do
            if it.link == Mode.following.link and not it.inMail and not it.owner and not it.inBank then
                Mode.selectedKey, Mode.following = Key(it), nil
                return
            end
        end
    end
    if Selected() then return end
    Mode.selectedKey = nil
    for i = oldIndex or 1, #display do
        if not display[i].header then Mode.selectedKey = Key(display[i]) return end
    end
    for i = #display, 1, -1 do
        if not display[i].header then Mode.selectedKey = Key(display[i]) return end
    end
end

---------------------------------------------------------------------------
-- Left panel
---------------------------------------------------------------------------
-- Places the rows for the current row spacing; only does anything after it changed.
local function LayoutRows(p)
    local h = RowHeight()
    if p.rowHeight == h then return end
    p.rowHeight = h
    for i, row in ipairs(p.rows) do
        row:SetHeight(h)
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", p.list, "TOPLEFT", 0, -(i - 1) * h)
        row:SetPoint("TOPRIGHT", p.list, "TOPRIGHT", -UI.BAR_GUTTER, -(i - 1) * h)
        row.icon:SetSize(h - 4, h - 4)
    end
end

local function UpdateList()
    local f = UI.frame
    local p = f.deLeft
    LayoutRows(p)
    local n, h = #display, RowHeight()
    local visible = math.min(MAX_ROWS, math.max(1, math.floor(p.list:GetHeight() / h)))
    FauxScrollFrame_Update(p.scroll, n, visible, h)
    p.scroll.barSetRange(math.max(0, n - visible) * h)
    local offset = FauxScrollFrame_GetOffset(p.scroll)
    local a = UI:GetAccent()
    for i, row in ipairs(p.rows) do
        local entry = i <= visible and display[offset + i]
        row.entry = entry or nil
        if not entry then
            row:Hide()
        elseif entry.header then
            -- As the recipe list's category headers: accent color, - or + for open or collapsed, and the count.
            row.icon:Hide()
            row.warn:Hide()
            row.name:SetText((entry.open and "- " or "+ ") .. entry.header .. " (" .. entry.count .. ")")
            row.name:SetTextColor(a[1], a[2], a[3])
            row.right:SetText("")
            row.sel:SetColorTexture(1, 1, 1, 0.06)
            row:Show()
        else
            row.icon:SetTexture(entry.icon)
            row.icon:Show()
            row.warn:SetShown(#Warnings(entry) > 0)
            row.name:SetText(QualityHex(entry.quality) .. entry.name .. "|r")
            local place = PLACE_LABELS[Place(entry)]
            local where = entry.owner and ((InPlan(entry) and ("|cff33ccff" .. L["Asked"] .. "|r  ") or "")
                    .. "|cff808080" .. L[place] .. "|r  ")
                or place ~= "Bags" and (BANK_COLOR .. L[place] .. "|r  ") or ""
            row.right:SetText(where .. entry.level)
            if Key(entry) == Mode.selectedKey then row.sel:SetColorTexture(a[1], a[2], a[3], 0.25)
            else row.sel:SetColorTexture(0, 0, 0, 0) end
            row:Show()
        end
    end
    p.empty:SetShown(n == 0)
    local to = Recipient()
    p.empty:SetText(search ~= "" and L["No items match the search."]
        or #Mode.items > 0 and L["No items match the filters."]
        or to and OtherFaction(to) and L["%s is of the other faction, so nothing can be mailed to them."]:format(to.owner)
        or to and L["Nothing in your bags to send %s. Unbound weapons and armor of uncommon quality or better can be mailed to them to disenchant."]:format(to.owner)
        or L["Nothing to disenchant in your bags. Weapons and armor of uncommon quality or better can be disenchanted."])
end

-- Brings the selected item into view, centred, when it isn't already.
local function ScrollToSelected()
    local p = UI.frame.deLeft
    local h = RowHeight()
    local visible = math.max(1, math.floor(p.list:GetHeight() / h))
    for i, row in ipairs(display) do
        if not row.header and Key(row) == Mode.selectedKey then
            local offset = FauxScrollFrame_GetOffset(p.scroll)
            if i > offset and i <= offset + visible then return end
            local top = math.max(0, math.min(i - 1 - math.floor(visible / 2), #display - visible))
            p.scroll.barScrollTo(top * h)
            return
        end
    end
end

local function CreateRow(p)
    local row = CreateFrame("Button", nil, p.list)
    row.sel = row:CreateTexture(nil, "BACKGROUND")
    row.sel:SetAllPoints()
    row.hl = row:CreateTexture(nil, "HIGHLIGHT")
    row.hl:SetAllPoints()
    row.hl:SetColorTexture(1, 1, 1, 0.08)
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetPoint("LEFT", 6, 0)
    UI.TrimIcon(row.icon)
    row.right = UI:Text(row, -1, "RIGHT")
    row.right:SetPoint("RIGHT", -4, 0)
    row.warn = row:CreateTexture(nil, "OVERLAY")
    row.warn:SetSize(16, 16)
    row.warn:SetPoint("RIGHT", row.right, "LEFT", -4, 0)
    row.warn:SetTexture(WARN_ICON)
    row.name = UI:Text(row, 0)
    row.name:SetPoint("LEFT", row.icon, "RIGHT", 6, 0)
    row.name:SetPoint("RIGHT", row.warn, "LEFT", -4, 0)
    row.name:SetWordWrap(false)
    row:SetScript("OnClick", function(s)
        local it = s.entry
        if not it then return end
        if it.header then
            local collapsed = FP.db.deCollapsed
            collapsed[it.group] = (not collapsed[it.group]) or nil
            BuildDisplay()
            UI:UpdateDisenchantMode()
            return
        end
        if UI.LinkToChat(it.link) then return end
        Mode.selectedKey, Mode.following = Key(it), nil
        UI:UpdateDisenchantMode()
    end)
    UI:Tooltip(row, function(tip, s)
        local it = s.entry
        if not it or it.header then return false end
        tip:SetHyperlink(it.link)
        AddWarningLines(tip, Warnings(it))
        local to = Recipient()
        if it.owner then
            UI.AddHint(tip, L["Send from %s to %s to disenchant."]:format(OwnerName(it), MyName()), true)
            if InPlan(it) then UI.AddHint(tip, L["In the transfer plan."], true) end
        elseif to then
            UI.AddHint(tip, L["Send it to %s to disenchant it."]:format(to.owner), true)
            if it.inBank then UI.AddHint(tip, L["Withdraw from bank to mail it."], true) end
            if it.inMail then UI.AddHint(tip, L["Take it from your mailbox to mail it."], true) end
        elseif it.inBank then
            UI.AddHint(tip, L["Withdraw from bank to disenchant it."], true)
        elseif it.inMail then
            UI.AddHint(tip, L["Take it from your mailbox to disenchant it."], true)
        end
    end)
    return row
end

-- Item names in the list that contain the text, those starting with it first, for the search box's suggestions.
local function SearchMatches(text)
    local typed = strlower(text)
    if #typed < 2 then return {} end
    local prefix, within, seen = {}, {}, {}
    for _, it in ipairs(Mode.items) do
        local lower = strlower(it.name)
        local at = Passes(it) and not seen[lower] and strfind(lower, typed, 1, true)
        if at then
            seen[lower] = true
            table.insert(at == 1 and prefix or within, it.name)
        end
    end
    table.sort(prefix)
    table.sort(within)
    for _, name in ipairs(within) do prefix[#prefix + 1] = name end
    return prefix
end

local function CreateLeft(f)
    local p = CreateFrame("Frame", "ProfessionsForeverDisenchantList", f, "BackdropTemplate")
    p:SetPoint("TOPLEFT", f.left, "TOPLEFT")
    p:SetPoint("BOTTOMRIGHT", f.left, "BOTTOMRIGHT")
    UI:Skin(p, "panel")
    f.deLeft = p

    -- The way back, at the top in the accent color so it can't be missed.
    p.back = UI:Button(p, "< " .. L["Back to Recipes"], 10, 24, function() UI:SetDisenchantMode(false) end)
    p.back:SetPoint("TOPLEFT", 6, -7)
    p.back:SetPoint("TOPRIGHT", -6, -7)
    p.back.text:SetTextColor(1, 0.82, 0)
    UI:Tooltip(p.back, L["Leave Disenchanting Mode and show the Enchanting recipes again."])

    -- A change that keeps the same items: rebuild the rows and redraw.
    local function Redraw()
        BuildDisplay()
        UI:UpdateDisenchantMode()
    end
    -- A change of what is shown: also back to the top of the list.
    local function Relist()
        BuildDisplay()
        p.scroll.barScrollTo(0)
        UI:UpdateDisenchantMode()
    end
    p.header = UI:CreateListHeader(p, -34, {
        onSearch = function(text)
            search = text
            Relist()
        end,
        matches = SearchMatches,
        -- A suggestion picked: the first item of that name is selected.
        pick = function(name)
            for _, row in ipairs(display) do
                if not row.header and row.name == name then
                    Mode.selectedKey = Key(row)
                    ScrollToSelected()
                    UI:UpdateDisenchantMode()
                    return
                end
            end
        end,
        sorts = SORTS,
        getSort = function() return FP.db.deSort end,
        setSort = function(key) FP.db.deSort = key end,
        descKey = "deSortDesc",
        onSort = Relist,
        categoryLabel = function()
            if not category then return L["All Categories"] end
            for _, g in ipairs(Groups()) do
                if g[1] == category then return g[2] end
            end
            return L["All Categories"]
        end,
        categoryItems = function()
            local function Pick(id) category = id Relist() end
            local out = { { text = L["All Categories"], checked = category == nil, onSelect = function() Pick(nil) end } }
            for _, g in ipairs(Groups()) do
                out[#out + 1] = { text = g[2], checked = category == g[1], onSelect = function() Pick(g[1]) end }
            end
            return out
        end,
        onCollapse = function(collapse)
            local collapsed = wipe(FP.db.deCollapsed)
            if collapse then
                for _, g in ipairs(Groups()) do collapsed[g[1]] = true end
            end
            Redraw()
        end,
        canCollapse = function() return #display > 0 end,
        onDensity = function()
            p.scroll.barScrollTo(0)
            UI:UpdateDisenchantMode()
            UI:SetNumRows(f:GetHeight()) -- the recipe list, for when you go back to it
        end,
        filters = function()
            local out = {}
            for _, filter in ipairs(FILTERS) do
                local key = filter[1]
                if key == "deWorthOnly" and not FP.Prices:Available() then
                    out[#out + 1] = { key, L[filter[2]] .. " (" .. L["Needs Auctionator for prices"] .. ")", true }
                -- Gear for another character's Enchanting is only ever your own.
                elseif not (key == "deShowOthers" and Recipient()) then
                    out[#out + 1] = filter
                end
            end
            return out
        end,
        filterDefaults = FP.deFilterDefaults,
        onFilter = Relist,
        filterActive = function() return category ~= nil end,
        onReset = function() category = nil end,
    })

    p.list = CreateFrame("Frame", nil, p)
    p.list:SetPoint("TOPLEFT", 6, p.header.bottom)
    p.list:SetPoint("BOTTOMRIGHT", -6, 2)
    p.scroll = CreateFrame("ScrollFrame", "ProfessionsForeverDisenchantScroll", p.list, "FauxScrollFrameTemplate")
    p.scroll:SetPoint("TOPLEFT")
    p.scroll:SetPoint("BOTTOMRIGHT", -UI.BAR_GUTTER, 0)
    p.scroll:SetScript("OnVerticalScroll", function(s, offset)
        FauxScrollFrame_OnVerticalScroll(s, offset, RowHeight(), UpdateList)
    end)
    UI:AttachScrollbar(p.scroll, p.scroll.ScrollBar or _G["ProfessionsForeverDisenchantScrollScrollBar"], p.list)
    p.list:EnableMouseWheel(true)
    p.list:SetScript("OnMouseWheel", function(_, delta)
        p.scroll.barScrollTo(p.scroll:GetVerticalScroll() - delta * RowHeight() * 3)
    end)
    p.list:SetScript("OnSizeChanged", function() if p:IsShown() then UpdateList() end end)
    p.rows = {}
    for i = 1, MAX_ROWS do p.rows[i] = CreateRow(p) end
    LayoutRows(p)
    p.empty = UI:Text(p.list, 0, "CENTER")
    p.empty:SetPoint("TOPLEFT", 12, -20)
    p.empty:SetPoint("TOPRIGHT", -12, -20)
    p.empty:SetTextColor(0.6, 0.6, 0.6)
    p.empty:SetWordWrap(true)
end

Mode.Rescan, Mode.UpdateList, Mode.CreateLeft = Rescan, UpdateList, CreateLeft
