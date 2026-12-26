local _, FP = ...
local L = FP.L
local UI = FP.UI
local Tips = FP.Tooltips

-- The layouts' builder: a tab for each kind of tooltip (Tips:Layouts), and under them the kind's tooltip as a
-- column of rows, one for each part its layout has, in its order, and beside it the parts it leaves out. A row is dragged up or down to move it, to the other column to take it out or
-- put it in, and right-clicked for the rest: a blank line above or below, showing only while the detail key is
-- held, the page with the part's settings. It edits the text the kind's tooltips are drawn by (Tips:LayoutText,
-- Tips:SetLayout) and knows a part only by what its feature said of it (Tips:Describe), so nothing here is about
-- professions.

local Builder = {}
Tips.Builder = Builder

local ROW_H, PAD = 16, 6
local GAP, USED_SHARE = 12, 0.6 -- between the columns; the tooltip's share of the page's width
local TITLE_H = 20
local TAB_H, TAB_GAP = 22, 4
local FOOT_H = 34 -- room under the parts left out, for what the page puts there (Builder:Create returns the column)
local UNUSED_MIN_ROWS = 8 -- the column is also where a row is dropped to take it out, so it is never tiny
local KEY_TAG = "|cff80ccff%s|r" -- the detail key's name on a row that waits for it, in the hints' color
local STYLE_COLORS = { header = Tips.COLOR.header, hint = Tips.COLOR.hint, detail = Tips.COLOR.detail }

local page, opts
local tabs, kind -- the tab row, and the open tab's kind of tooltip (its key)
local list -- its layout: { { id, onKey }, ... }
local used, unused, marker
local usedRows, unusedRows = {}, {}
local unusedIDs = {}

-- The part last clicked, lit in both columns, and the previewer's sample the page asks for: the selected part's
-- own (a part's `sample`, where the open kind of tooltip shows that sample: its `samples`), else the kind's.
local selected, sampleShown

local function Info(id) return id ~= "_" and Tips:Parts()[id].info or nil end

local function Text(value)
    if type(value) == "function" then return value() end
    return value
end

local function Save()
    Tips:SetLayout(kind, Tips:WriteLayout(list))
    opts.onChange()
end

-- Puts a dragged row before the layout's row `at`: one of the layout's own moves, another is new.
local function Place(v, at)
    local e
    if v.from then
        e = table.remove(list, v.from)
        if v.from < at then at = at - 1 end
    else
        e = { id = v.id, onKey = tabs.kinds[kind].keyed[v.id] }
    end
    table.insert(list, at, e)
    Save()
end

local function Accepts(v) return type(v) == "table" and v.builder end

-- A row's menu. In the layout: a blank line above or below, the detail key, the part's options, taking it out.
local function OpenMenu(row)
    local items = {}
    local i = row.index
    if i then
        local e, info = list[i], Info(row.id)
        items[1] = { text = L["Add Blank Line Above"], onSelect = function()
            table.insert(list, i, { id = "_" })
            Save()
        end }
        items[2] = { text = L["Add Blank Line Below"], onSelect = function()
            table.insert(list, i + 1, { id = "_" })
            Save()
        end }
        if info and not info.fixed and not info.noKey then
            items[#items + 1] = { text = L["Only While Holding %s"]:format(Tips:KeyName()), checked = e.onKey,
                onSelect = function()
                    e.onKey = not e.onKey
                    Save()
                end }
        end
        if info and info.page then
            items[#items + 1] = { text = L["Options for This Part"], onSelect = function() opts.openPage(info.page) end }
        end
        if not (info and info.fixed) then
            items[#items + 1] = { text = L["Remove"], onSelect = function()
                table.remove(list, i)
                Save()
            end }
        end
    else
        local id = row.id
        items[1] = { text = L["Add to Bottom"], onSelect = function()
            list[#list + 1] = { id = id }
            Save()
        end }
    end
    UI:OpenMenu(row, items, 200)
end

-- A row of either column: the part's name in the color its first line has, a sample of its value at the right.
local function ShowSample()
    local k, info = tabs.kinds[kind], selected and Tips:Parts()[selected].info
    local own = info and info.sample
    sampleShown = own and k.samples and k.samples[own] and own or k.sample
    opts.onSample(sampleShown)
end

local function Select(row)
    if row.id == "_" or row.id == selected then return end
    selected = row.id
    for _, r in ipairs(usedRows) do r.sel:SetShown(r.id == selected) end
    for _, r in ipairs(unusedRows) do r.sel:SetShown(r.id == selected) end
    ShowSample()
end

local function MakeRow(parent)
    local row = CreateFrame("Button", nil, parent)
    row:SetHeight(ROW_H)
    row.libRowMenus = true -- its menu opens at the mouse
    row.sel = row:CreateTexture(nil, "BACKGROUND")
    row.sel:SetAllPoints()
    row.sel:SetColorTexture(1, 1, 1, 0.1)
    row:SetScript("OnMouseDown", Select)
    local hl = row:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(1, 1, 1, 0.08)
    row.right = UI:Text(row, -1, "RIGHT")
    row.right:SetPoint("RIGHT", -4, 0)
    row.left = UI:Text(row, -1)
    row.left:SetPoint("LEFT", 4, 0)
    row.left:SetPoint("RIGHT", row.right, "LEFT", -6, 0)
    row.left:SetWordWrap(false)
    -- A blank line's rule, after its name.
    row.rule = row:CreateTexture(nil, "ARTWORK")
    row.rule:SetColorTexture(1, 1, 1, 0.12)
    row.rule:SetHeight(1)
    row.rule:SetPoint("RIGHT", -4, 0)
    row:RegisterForClicks("RightButtonUp")
    row:SetScript("OnClick", OpenMenu)
    UI:DragSource(row, function(s) return { builder = true, id = s.id, from = s.index } end,
        function(s) return nil, s.left:GetText() end)
    UI:Tooltip(row, function(tip, s)
        if UI:Dragging() then return false end
        local info = Info(s.id)
        local hint = Tips.COLOR.hint
        if info then
            Tips:Header(tip, Text(info.label))
            tip:AddLine(info.desc, 1, 1, 1, true)
        else
            Tips:Header(tip, L["Blank Line"])
            tip:AddLine(L["It only shows between two parts that both show something, so it never leaves a gap at the top, at the bottom or beside another blank line."], 1, 1, 1, true)
        end
        tip:AddLine(" ")
        tip:AddLine(s.index and L["Drag: Move, Right: More"] or L["Drag: Add, Right: More"], hint[1], hint[2], hint[3])
    end)
    return row
end

local function Fill(row, id, onKey)
    local info = Info(id)
    row.id = id
    row.sel:SetShown(id == selected)
    row.rule:SetShown(not info)
    if info then
        local c = STYLE_COLORS[info.style] or Tips.COLOR.label
        local value = Text(info.value) or ""
        if onKey then value = (value ~= "" and value .. "  " or "") .. KEY_TAG:format(Tips:KeyName()) end
        row.left:SetText(Text(info.label))
        row.left:SetTextColor(c[1], c[2], c[3])
        row.right:SetText(value)
    else
        row.left:SetText(L["Blank Line"])
        row.left:SetTextColor(0.45, 0.45, 0.45)
        row.right:SetText("")
        row.rule:SetPoint("LEFT", row, "LEFT", row.left:GetStringWidth() + 12, 0)
    end
end

local function Column(title, x, width)
    local t = UI:Text(page, 0)
    t:SetPoint("TOPLEFT", x, page.y)
    t:SetText(title)
    t:SetTextColor(unpack(UI.colors.gold))
    local f = CreateFrame("Frame", nil, page, "BackdropTemplate")
    f:SetPoint("TOPLEFT", x, page.y - TITLE_H)
    f:SetWidth(width)
    UI:Skin(f, "button", true)
    return f
end

local function Draw()
    list = Tips:ReadLayout(Tips:LayoutText(kind))
    local placed = {}
    for i, e in ipairs(list) do
        local row = usedRows[i]
        if not row then
            row = MakeRow(used)
            row:SetPoint("TOPLEFT", PAD, -PAD - (i - 1) * ROW_H)
            row:SetPoint("TOPRIGHT", -PAD, -PAD - (i - 1) * ROW_H)
            -- Dropped on a row, a part goes above it.
            UI:DropTarget(row, Accepts, function(v, s) Place(v, s.index) end)
            usedRows[i] = row
        end
        row.index = i
        Fill(row, e.id, e.onKey)
        row:Show()
        placed[e.id] = true
    end
    for i = #list + 1, #usedRows do usedRows[i]:Hide() end
    -- Room under the last row to drop a part at the end.
    used:SetHeight(2 * PAD + (#list + 1) * ROW_H)

    -- A blank line can always be added; then the kind's parts that are left out, in its default's order.
    wipe(unusedIDs)
    unusedIDs[1] = "_"
    for _, e in ipairs(Tips:ReadLayout(tabs.kinds[kind].parts)) do
        if e.id ~= "_" and not placed[e.id] and Info(e.id) then unusedIDs[#unusedIDs + 1] = e.id end
    end
    for i, id in ipairs(unusedIDs) do
        local row = unusedRows[i]
        if not row then
            row = MakeRow(unused)
            row:SetPoint("TOPLEFT", PAD, -PAD - (i - 1) * ROW_H)
            row:SetPoint("TOPRIGHT", -PAD, -PAD - (i - 1) * ROW_H)
            unusedRows[i] = row
        end
        Fill(row, id, tabs.kinds[kind].keyed[id])
        row:Show()
    end
    for i = #unusedIDs + 1, #unusedRows do unusedRows[i]:Hide() end
    unused:SetHeight(2 * PAD + math.max(#unusedIDs, UNUSED_MIN_ROWS) * ROW_H)

    -- The page is as tall as its longer column, so it scrolls just as far as it has to.
    page:SetHeight(page.builderTop + TITLE_H + math.max(used:GetHeight(), unused:GetHeight() + FOOT_H) + 8)
end

local function Pick(key)
    kind = key
    tabs:Select(key)
    selected = nil
    ShowSample()
    Draw()
end

-- Builds the tabs and the two columns on an options page, from its page.y down. `o`: { width (of the page),
-- onChange() (after every change, to redraw what shows the layout: Builder:Refresh among it), onSample(name) (the
-- previewer's sample that suits the open tab and the selected part), openPage(key) (opens the options page a part names) }. Returns the column
-- of parts left out, which has FOOT_H of room under it.
function Builder:Create(parent, o)
    page, opts = parent, o
    -- The tabs share the width; each kind's parts are its default's and the ones it can have besides.
    local kinds, entries, byKey = Tips:Layouts(), {}, {}
    for i, k in ipairs(kinds) do
        entries[i] = { k.key, k.label, k.desc }
        byKey[k.key] = k
        k.parts = k.also and k.default .. "," .. k.also or k.default
        -- The parts that wait for the detail key unless the player says otherwise.
        k.keyed = {}
        for _, e in ipairs(Tips:ReadLayout(k.parts)) do k.keyed[e.id] = e.onKey or nil end
    end
    tabs = UI:Tabs(page, entries, math.floor((o.width - (#kinds - 1) * TAB_GAP) / #kinds), TAB_H, TAB_GAP, Pick)
    tabs.kinds = byKey
    tabs.first:SetPoint("TOPLEFT", 0, page.y)
    page.y = page.y - TAB_H - 10
    kind = kinds[1].key
    tabs:Select(kind)
    page.builderTop = -page.y
    local usedW = math.floor((o.width - GAP) * USED_SHARE)
    used = Column(L["Your Tooltip"], 0, usedW)
    unused = Column(L["Unused Parts"], usedW + GAP, o.width - GAP - usedW)
    -- Dropped under the last row, a part goes to the end; dropped on the other column, a row leaves the layout
    -- (not the one part every window needs).
    UI:DropTarget(used, Accepts, function(v) Place(v, #list + 1) end)
    UI:DropTarget(unused, function(v)
        if not (Accepts(v) and v.from) then return false end
        local info = Info(v.id)
        return not (info and info.fixed)
    end, function(v)
        table.remove(list, v.from)
        Save()
    end)

    -- Where a dragged part would land: a line above the row under the mouse, or under the last one.
    marker = CreateFrame("Frame", nil, used)
    marker:SetFrameLevel(used:GetFrameLevel() + 5)
    marker:SetHeight(2)
    local line = marker:CreateTexture(nil, "OVERLAY")
    line:SetAllPoints()
    local a = UI:GetAccent()
    line:SetColorTexture(a[1], a[2], a[3], 1)
    marker:Hide()
    used:SetScript("OnUpdate", function(s)
        if not (UI:Dragging() and s:IsMouseOver()) then
            marker:Hide()
            return
        end
        local above = #list
        for i = 1, #list do
            if usedRows[i]:IsMouseOver() then
                above = i - 1
                break
            end
        end
        marker:ClearAllPoints()
        marker:SetPoint("TOPLEFT", s, "TOPLEFT", PAD, -PAD - above * ROW_H + 1)
        marker:SetPoint("TOPRIGHT", s, "TOPRIGHT", -PAD, -PAD - above * ROW_H + 1)
        marker:Show()
    end)

    -- For the window's height when it is first laid out: the tallest kind's. Draw keeps the page's own height
    -- from here on.
    local tallest = 0
    for _, k in ipairs(kinds) do
        kind = k.key
        Draw()
        tallest = math.max(tallest, page:GetHeight())
    end
    kind = kinds[1].key
    Draw()
    page.y = -tallest
    return unused
end

-- The open tab's kind of tooltip, and putting its layout back to its default.
-- The previewer's sample for the open tab and the selected part.
function Builder:Sample() return sampleShown or (tabs and tabs.kinds[kind].sample) end
function Builder:ResetTab()
    Tips:SetLayout(kind, tabs.kinds[kind].default)
    opts.onChange()
end

-- After the layout or a setting a row shows (the detail key's name) changes.
function Builder:Refresh()
    if page then Draw() end
end
