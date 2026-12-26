local _, FP = ...
local L = FP.L
local UI = FP.UI
local Mode = UI.DEMode -- UI/DisenchantMode.lua

-- Disenchanting Mode's Seen Results and Log views: one panel across the window, in place of the item list and its
-- detail panel, with the mode's Back button and view buttons at its top left (Mode.CreateTop).
--   Seen Results: everything Core/DisenchantRecord.lua recorded, a group per loot table. Each result has the data's
--     chance and amount beside what you saw, in red where the two disagree (DE:SeenReport), and under them the
--     records the group is added up from, one per item level, so a wrong level bracket shows.
--   Log: every disenchant since the log was added, newest first: when, who, the item and what it gave.
-- Both are one list of text rows; the views differ in their columns and in what fills a row.

local ROW_H, MAX_ROWS = 20, 60
local PAD, GAP = 8, 10
local RED, GRAY = { 1, 0.3, 0.3 }, { 0.55, 0.55, 0.55 }
local DASH = "|cff808080-|r"
-- A view's columns, left to right: key, width (one column has none and takes the room left), header, justify.
local COLS = {
    seen = { { "name", nil, "Result" }, { "chance", 80, "Chance", "RIGHT" }, { "seen", 120, "Seen", "RIGHT" },
        { "amount", 70, "Amount", "RIGHT" }, { "seenAmount", 120, "Seen Amount", "RIGHT" } },
    log = { { "when", 120, "When" }, { "who", 150, "Character" }, { "item", 250, "Item" }, { "level", 40, "Level", "RIGHT" },
        { "loot", nil, "Results" } },
}

local display = {} -- the Seen Results rows: { group, header = true } | { group, result } | { group, record }
local collapsed = {} -- [loot table, 0 without one] = true for a group clicked shut, until the next reload
local recorded = 0 -- how many disenchants the records add up to

---------------------------------------------------------------------------
-- Text
---------------------------------------------------------------------------
-- An item's name in its quality color, behind its icon when asked.
local function ItemText(itemID, icon)
    local q = ITEM_QUALITY_COLORS[C_Item.GetItemQualityByID(itemID) or -1]
    local texture = icon and C_Item.GetItemIconByID(itemID)
    return (texture and ("|T" .. texture .. ":14:14:0:0:64:64:5:59:5:59|t ") or "") .. (q and q.hex or "") .. FP.ItemName(itemID) .. (q and "|r" or "")
end

-- "Strange Dust (3), Lesser Magic Essence (1)" from { [itemID] = { drops } } or { [itemID] = amount }, in item order.
local function ItemList(items)
    local ids, parts = {}, {}
    for itemID in pairs(items) do ids[#ids + 1] = itemID end
    table.sort(ids)
    for _, itemID in ipairs(ids) do
        local v = items[itemID]
        parts[#parts + 1] = L["%s (%d)"]:format(ItemText(itemID), type(v) == "table" and v.drops or v)
    end
    return table.concat(parts, ", ")
end

-- One decimal, but a whole number without it: "1", "1.7", "2".
local function Average(qty, drops) return (("%.1f"):format(qty / drops):gsub("%.0$", "")) end

local function Range(lo, hi) return lo == hi and tostring(lo) or (lo .. "-" .. hi) end

---------------------------------------------------------------------------
-- Seen Results
---------------------------------------------------------------------------
local function BuildSeen()
    wipe(display)
    local groups
    groups, recorded = FP.Disenchant:SeenReport()
    for _, g in ipairs(groups) do
        display[#display + 1] = { group = g, header = true }
        if not collapsed[g.tableID or 0] then
            for _, row in ipairs(g.rows) do display[#display + 1] = { group = g, result = row } end
            for _, rec in ipairs(g.records) do display[#display + 1] = { group = g, record = rec } end
        end
    end
end

local function SetColor(fs, c) fs:SetTextColor(c[1], c[2], c[3]) end

local function FillSeen(row, e)
    local g, c = e.group, row.cells
    if e.header then
        row.wide:SetText((collapsed[g.tableID or 0] and "+ " or "- ") .. FP.Disenchant:TableLabel(g.tableID) .. " (" .. g.n .. ")"
            .. (g.off and ("   |cffff4d4d" .. L["Differs from the Data"] .. "|r") or ""))
        SetColor(row.wide, UI:GetAccent())
        return
    end
    if e.record then
        local rec = e.record
        row.wide:SetText("        " .. L["%s (%d)"]:format(FP.Disenchant:RecordLabel(rec), rec.n) .. ":  " .. ItemList(rec.items))
        SetColor(row.wide, GRAY)
        return
    end
    local r = e.result
    local plain = g.enough and { 0.9, 0.9, 0.9 } or GRAY -- as the seen rates elsewhere: gray until there are enough
    c[1]:SetText("    " .. ItemText(r.itemID, true))
    c[2]:SetText(r.unlisted and L["Not in the Data"] or ("%g%%"):format(r.chance * 100))
    SetColor(c[2], r.unlisted and RED or { 1, 1, 1 })
    c[3]:SetText(("%d%%   %d/%d"):format(math.floor(r.drops / g.n * 100 + 0.5), r.drops, g.n))
    SetColor(c[3], (r.unlisted or r.rateOff) and RED or plain)
    c[4]:SetText(r.unlisted and "" or Range(r.min, r.max))
    SetColor(c[4], { 1, 1, 1 })
    c[5]:SetText(r.drops == 0 and DASH or (Average(r.qty, r.drops) .. (r.seenMin and ("   " .. Range(r.seenMin, r.seenMax)) or "")))
    SetColor(c[5], (r.unlisted or r.amountOff) and RED or plain)
end

local function SeenTooltip(tip, e)
    local g, r = e.group, e.result
    if not r then return false end
    tip:SetItemByID(r.itemID)
    FP.Tooltips:Window(tip)
    if r.unlisted then tip:AddLine(L["The addon's data doesn't list this result for these items."], RED[1], RED[2], RED[3], true) end
    if r.rateOff then tip:AddLine(L["Seen more or less often than the data's chance by more than luck explains."], RED[1], RED[2], RED[3], true) end
    if r.amountOff then tip:AddLine(L["An amount outside the data's range was seen."], RED[1], RED[2], RED[3], true) end
    tip:AddLine(g.enough and L["Seen in %d disenchants."]:format(g.n)
        or L["Seen in %d disenchants (unreliable until %d)."]:format(g.n, FP.Disenchant.ENOUGH_DISENCHANTS), 0.8, 0.8, 0.8, true)
end

---------------------------------------------------------------------------
-- Log
---------------------------------------------------------------------------
-- Row i of the log view: the newest disenchant first.
local function LogEntry(i)
    local log = FP.db.deLog
    return log[#log - i + 1]
end

local function FillLog(row, e)
    local c = row.cells
    local rec = FP.db.characters[e.c]
    c[1]:SetText(date("%Y-%m-%d %H:%M", e.t))
    SetColor(c[1], { 0.8, 0.8, 0.8 })
    c[2]:SetText(rec and FP.Alts:Colored(rec.class, FP.Alts:Label(rec)) or e.c) -- a character since removed: its key
    c[3]:SetText(e.link)
    c[4]:SetText(e.level)
    c[5]:SetText(ItemList(e.loot))
    for i = 2, 5 do SetColor(c[i], { 1, 1, 1 }) end
end

---------------------------------------------------------------------------
-- The panel
---------------------------------------------------------------------------
-- Places a row's five cells for a view's columns: those before the one without a width from the left, those after it
-- from the right, and that one between them.
local function Layout(row, cols)
    local x, rx, flex = PAD, -PAD, nil
    for i, col in ipairs(cols) do
        local cell = row.cells[i]
        cell:ClearAllPoints()
        cell:SetJustifyH(col[4] or "LEFT")
        if not col[2] then flex = i end
    end
    for i = 1, flex - 1 do
        row.cells[i]:SetPoint("LEFT", row, "LEFT", x, 0)
        row.cells[i]:SetWidth(cols[i][2])
        x = x + cols[i][2] + GAP
    end
    for i = #cols, flex + 1, -1 do
        row.cells[i]:SetPoint("RIGHT", row, "RIGHT", rx, 0)
        row.cells[i]:SetWidth(cols[i][2])
        rx = rx - cols[i][2] - GAP
    end
    row.cells[flex]:SetPoint("LEFT", row, "LEFT", x, 0)
    row.cells[flex]:SetPoint("RIGHT", row, "RIGHT", rx, 0)
end

local function Cells(row, size)
    row.cells = {}
    for i = 1, 5 do
        row.cells[i] = UI:Text(row, size)
        row.cells[i]:SetWordWrap(false)
    end
end

local function Draw()
    local p = UI.frame.deHistory
    local seen = Mode.view == "seen"
    local n = seen and #display or #FP.db.deLog
    local visible = math.min(MAX_ROWS, math.max(1, math.floor(p.list:GetHeight() / ROW_H)))
    FauxScrollFrame_Update(p.scroll, n, visible, ROW_H)
    p.scroll.barSetRange(math.max(0, n - visible) * ROW_H)
    local offset = FauxScrollFrame_GetOffset(p.scroll)
    for i, row in ipairs(p.rows) do
        local e = i <= visible and (seen and display[offset + i] or not seen and LogEntry(offset + i)) or nil
        row.entry = e
        row:SetShown(e ~= nil)
        if e then
            row.wide:SetText("")
            for _, cell in ipairs(row.cells) do cell:SetText("") end
            if seen then FillSeen(row, e) else FillLog(row, e) end
        end
    end
end

-- Redraws the view shown: its columns when the view changed, the lines above the list, and the rows.
local function Update()
    local p = UI.frame.deHistory
    local view, db = Mode.view, FP.db
    BuildSeen() -- the log's note needs the recorded total too
    if p.view ~= view then
        p.view = view
        local cols = COLS[view]
        Layout(p.head, cols)
        for i, col in ipairs(cols) do p.head.cells[i]:SetText(L[col[3]]) end
        for _, row in ipairs(p.rows) do Layout(row, cols) end
        p.scroll.barScrollTo(0)
    end
    local n = view == "seen" and recorded or #db.deLog
    local off = db.deRecord and "" or (" |cffff4d4d" .. L["Recording is off: turn on Record Your Disenchant Results under Options, Disenchanting."] .. "|r")
    if view == "seen" then
        p.summary:SetText(L["%d disenchants recorded across your characters."]:format(n) .. off .. "\n"
            .. L["Red marks what the addon's data doesn't explain: a result it doesn't list, an amount outside its range, or a rate too far from its chance to be luck."])
    elseif n > 0 then
        p.summary:SetText(L["%d disenchants logged since %s."]:format(n, date("%Y-%m-%d", db.deLog[1].t)) .. off
            .. (recorded > n and ("\n" .. L["Earlier disenchants are only in Seen Results."]) or ""))
    else
        p.summary:SetText(off)
    end
    p.head:SetShown(n > 0)
    p.empty:SetShown(n == 0)
    p.empty:SetText(view == "seen" and L["No disenchants recorded yet."] or L["Nothing logged yet. Each disenchant from now on is listed here."])
    Draw()
end

local function CreateRow(p)
    local row = CreateFrame("Button", nil, p.list)
    row:SetHeight(ROW_H)
    row.hl = row:CreateTexture(nil, "HIGHLIGHT")
    row.hl:SetAllPoints()
    row.hl:SetColorTexture(1, 1, 1, 0.08)
    Cells(row, 0)
    row.wide = UI:Text(row, 0) -- a group's header or one of its records, across the row
    row.wide:SetPoint("LEFT", PAD, 0)
    row.wide:SetPoint("RIGHT", -PAD, 0)
    row.wide:SetWordWrap(false)
    row:SetScript("OnClick", function(s)
        local e = s.entry
        if Mode.view == "log" then
            UI.LinkToChat(e.link)
        elseif e.header then
            local id = e.group.tableID or 0
            collapsed[id] = (not collapsed[id]) or nil
            Update()
        elseif e.result then
            UI.LinkItemToChat(e.result.itemID)
        end
    end)
    UI:Tooltip(row, function(tip, s)
        if Mode.view == "log" then tip:SetHyperlink(s.entry.link) else return SeenTooltip(tip, s.entry) end
    end)
    return row
end

local function CreateHistory(f)
    local p = CreateFrame("Frame", "ProfessionsForeverDisenchantHistory", f, "BackdropTemplate")
    p:SetPoint("TOPLEFT", f.left, "TOPLEFT")
    p:SetPoint("BOTTOMRIGHT", f.right, "BOTTOMRIGHT")
    UI:Skin(p, "panel")
    p:Hide()
    f.deHistory = p
    Mode.CreateTop(p, f)

    -- Beside the buttons: how much is recorded and how to read the list.
    p.summary = UI:Text(p, -1)
    p.summary:SetPoint("TOPLEFT", f.left, "TOPRIGHT", 12, -9)
    p.summary:SetPoint("TOPRIGHT", p, "TOPRIGHT", -12, -9)
    p.summary:SetWordWrap(true)
    p.summary:SetSpacing(3)
    p.summary:SetTextColor(0.8, 0.8, 0.8)

    p.head = CreateFrame("Frame", nil, p)
    p.head:SetHeight(16)
    p.head:SetPoint("TOPLEFT", 6, -Mode.TOP_HEIGHT - 8)
    p.head:SetPoint("TOPRIGHT", -6 - UI.BAR_GUTTER, -Mode.TOP_HEIGHT - 8)
    Cells(p.head, -1)
    for _, cell in ipairs(p.head.cells) do cell:SetTextColor(0.6, 0.6, 0.6) end

    p.list = CreateFrame("Frame", nil, p)
    p.list:SetPoint("TOPLEFT", p.head, "BOTTOMLEFT", 0, -2)
    p.list:SetPoint("BOTTOMRIGHT", -6, 2)
    p.scroll = CreateFrame("ScrollFrame", "ProfessionsForeverDisenchantHistoryScroll", p.list, "FauxScrollFrameTemplate")
    p.scroll:SetPoint("TOPLEFT")
    p.scroll:SetPoint("BOTTOMRIGHT", -UI.BAR_GUTTER, 0)
    p.scroll:SetScript("OnVerticalScroll", function(s, offset)
        FauxScrollFrame_OnVerticalScroll(s, offset, ROW_H, Draw)
    end)
    UI:AttachScrollbar(p.scroll, p.scroll.ScrollBar or _G["ProfessionsForeverDisenchantHistoryScrollScrollBar"], p.list)
    p.list:EnableMouseWheel(true)
    p.list:SetScript("OnMouseWheel", function(_, delta)
        p.scroll.barScrollTo(p.scroll:GetVerticalScroll() - delta * ROW_H * 3)
    end)
    p.list:SetScript("OnSizeChanged", function() if p:IsShown() then Draw() end end)
    p.rows = {}
    for i = 1, MAX_ROWS do
        local row = CreateRow(p)
        row:SetPoint("TOPLEFT", p.list, "TOPLEFT", 0, -(i - 1) * ROW_H)
        row:SetPoint("TOPRIGHT", p.list, "TOPRIGHT", -UI.BAR_GUTTER, -(i - 1) * ROW_H)
        p.rows[i] = row
    end
    p.empty = UI:Text(p.list, 0, "CENTER")
    p.empty:SetPoint("TOPLEFT", 12, -20)
    p.empty:SetPoint("TOPRIGHT", -12, -20)
    p.empty:SetTextColor(0.6, 0.6, 0.6)
    p.empty:SetWordWrap(true)
end

Mode.UpdateHistory, Mode.CreateHistory = Update, CreateHistory
