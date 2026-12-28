local _, FP = ...
local L = FP.L

-- The lines ProfessionsForever adds to tooltips (bags, bank, loot window, chat links, and the rows of its own windows).
-- Every piece is a part: a feature registers each of its own (Tips:Part), and each kind of tooltip has a layout
-- (Tips:AddLayout, the player's in FP.db.tipLayouts) that says which parts are drawn, in what order, and where the
-- blank lines go. Also the pieces every part shares: the detail
-- key, the indent, the colors, the box the lines sit in, and the hints.
-- This file knows nothing about professions: the parts do. It is kept that way so it could become an addon of its own.

local Tips = {}
FP.Tooltips = Tips

-- While the options' previewer draws its sample (Tooltips/Preview.lua): { key = true while it holds the detail key,
-- plus the made-up data each part shows }. Parts read it in place of the real queue and alts.
Tips.preview = nil

---------------------------------------------------------------------------
-- Shared pieces
---------------------------------------------------------------------------
local KEYS = {
    shift = { down = IsShiftKeyDown, label = "Shift", LSHIFT = true, RSHIFT = true },
    ctrl = { down = IsControlKeyDown, label = "Ctrl", LCTRL = true, RCTRL = true },
    alt = { down = IsAltKeyDown, label = "Alt", LALT = true, RALT = true },
}
Tips.KEY_ORDER = { "shift", "ctrl", "alt" }

function Tips:KeyName(key) return L[KEYS[key or FP.db.tipDetailKey].label] end

-- Whether the detail key is held now.
function Tips:KeyDown() return KEYS[FP.db.tipDetailKey].down() and true or false end

-- Whether the detail lines show: the key is held, or in the previewer its Hold box is ticked.
function Tips:DetailDown()
    return self.preview and self.preview.key or self:KeyDown()
end

-- `level` steps of indent.
function Tips:Indent(level) return (" "):rep(FP.db.tipIndent * (level or 1)) end

-- The colors of every line the addon adds to a tooltip: a header has lines under it, a label has its value at the
-- right, detail is what stands under either.
local COLOR = {
    header = { 1, 0.82, 0 }, label = { 0.8, 0.8, 0.8 }, detail = { 0.6, 0.6, 0.6 }, value = { 1, 1, 1 },
    good = { 0.2, 0.9, 0.2 }, bad = { 0.9, 0.2, 0.2 },
    hint = { 0.5, 0.8, 1 }, -- what a click or a key does: the pale blue of UI.HINT_COLOR
}
Tips.COLOR = COLOR

-- A line with lines under it: "Vendors", "Known By".
function Tips:Header(tip, text)
    local c = COLOR.header
    tip:AddLine(text, c[1], c[2], c[3])
end

-- A label with its value at the right, white unless `color` is given. The label is gray, or `labelColor` (gold in
-- the crate and writ lines, which stand alone and not under a heading).
function Tips:Field(tip, label, value, color, labelColor)
    local l, v = labelColor or COLOR.label, color or COLOR.value
    tip:AddDoubleLine(label, value, l[1], l[2], l[3], v[1], v[2], v[3])
end

-- A line `level` steps in, with `right` at the right when given. Detail gray unless colors are given; the right
-- side takes the left's color unless it has its own.
function Tips:Sub(tip, level, left, right, leftColor, rightColor)
    local l = leftColor or COLOR.detail
    left = self:Indent(level) .. left
    if right == nil then return tip:AddLine(left, l[1], l[2], l[3]) end
    local r = rightColor or l
    tip:AddDoubleLine(left, right, l[1], l[2], l[3], r[1], r[2], r[3])
end

-- A name with its icon in front, trimmed like Blizzard's own icons; 134400 is the question mark.
function Tips:WithIcon(icon, text)
    return ("|T%s:14:14:0:0:64:64:5:59:5:59|t %s"):format(icon or 134400, text)
end

-- Right-aligns `text` in a column as wide as `widest` (a text) on the line just added, whose left side reads
-- `prefix .. text .. the rest`, so what follows lines up from row to row. Tooltip fonts are proportional, so the gap
-- is an invisible texture as wide as the difference. Everything is measured on that line itself: a skin gives lines
-- fonts of their own, and a texture in a text is not drawn at the size asked for (a count column measured in a
-- stand-in font came out a sixth short, 2026-12-25), so how wide one of 100 comes out is measured too.
-- (GetText gives the text back as set, also in combat: the error of 2026-12-25 had `full` readable.)
local BLANK = "Interface\\AddOns\\ProfessionsForever\\Media\\blank"
local GAP = "|T" .. BLANK .. ":1:%d|t"
function Tips:AlignLast(tip, prefix, text, widest)
    local line = _G[tip:GetName() .. "TextLeft" .. tip:NumLines()]
    local full = line:GetText()
    line:SetText(widest)
    local want = line:GetStringWidth()
    line:SetText(text)
    local have = line:GetStringWidth()
    line:SetText(GAP:format(100))
    local unit = line:GetStringWidth()
    line:SetText(full)
    -- In combat the game hides a tooltip line's width (a secret number, no arithmetic): the line stays unaligned.
    if issecretvalue(want) or issecretvalue(have) or issecretvalue(unit) or unit <= 0 then return end
    local pad = math.floor((want - have) * 100 / unit + 0.5)
    if pad >= 1 then line:SetText(prefix .. GAP:format(pad) .. full:sub(#prefix + 1)) end
end

-- A sentence, wrapped. Detail gray unless `color` is given.
function Tips:Note(tip, text, color)
    local c = color or COLOR.detail
    tip:AddLine(text, c[1], c[2], c[3], true)
end

-- One of the addon's own frames: each window is named ProfessionsForever..., and its rows sit inside it.
local function Ours(frame)
    while frame do
        local name = frame:GetName()
        if name and name:find("^ProfessionsForever") then return true end
        frame = frame:GetParent()
    end
end

---------------------------------------------------------------------------
-- The group
---------------------------------------------------------------------------
-- The lines one tooltip gets are set apart under the addon's name, as Options, Tooltips, General says: a label and a
-- line ("rule"), an outlined box ("box") or a shaded panel ("inset"). The first part to write a line opens the group
-- with a blank header line (Tips:Lead), and End closes it with a blank footer line. A frame of ours on the tooltip
-- draws the label and the lines over those two, anchored to their font strings, so it follows the tooltip as other
-- addons widen it.
-- On one of the addon's own windows the lines the window adds after the item or spell belong to the group too, and
-- other addons' hooks, which run after this one, would put their lines between the parts and the window's. So
-- there the hook only notes the item (`pending`): the parts are drawn when the window calls Tips:Window before its
-- own first line, or when it shows the tooltip, and the group closes when the tooltip is shown.
local GROUP_LABEL = "ProfessionsForever"
local GROUP_PAD = 5 -- how far the box and the panel reach past the text on each side
local BORDER = { 0.42, 0.35, 0.12 }
local armed, first -- the tooltip a hook is adding lines to, and its header line's number once the group is open
local groups = {} -- [tooltip] = its frame
local watched = {} -- [tooltip] = true once its Show, clearing and hiding are followed
local filling -- the tooltip the game is still filling: until every addon's hook has run, a Show closes nothing
local pending = {} -- { tip, data, itemID }: the item on one of the addon's windows whose parts are still to draw
local NO_CONTEXT = {} -- what the parts get as `window` from a window that has nothing to tell them
local Recheck, rechecking -- a look, a frame later, at whether a window's parts were ever drawn (Redrawing, below)

-- The draw under way, which every part is handed: the tooltip, its item (nil on a window's tooltip with none) and
-- the game's data for it, `window` (nil on the game's tooltips, else what the window gave Tips:Window, or an empty
-- table), and `serial`, which changes with each draw: parts that share a lookup keep it under that number.
-- The rest is the draw's own: where it is in the layout, whether a line is written yet, whether a blank line is
-- owed before the next one, whether a part held detail back, and which of the parts that may be drawn late were.
local ctx = { serial = 0, did = {} }
local StartDraw, Advance, FinishDraw

local function GroupFrame(tip)
    local f = groups[tip]
    if f then return f end
    f = CreateFrame("Frame", nil, tip)
    groups[tip] = f
    local function Tex(a)
        local t = f:CreateTexture(nil, "ARTWORK")
        t:SetColorTexture(BORDER[1], BORDER[2], BORDER[3], a or 1)
        return t
    end
    f.fill, f.strip = Tex(), Tex()
    f.fill:SetColorTexture(1, 1, 1, 0.06)
    f.fill:SetAllPoints()
    f.strip:SetColorTexture(1, 1, 1, 0.1)
    f.left, f.right, f.bottom, f.topLeft, f.topRight = Tex(), Tex(), Tex(), Tex(), Tex()
    f.left:SetPoint("TOPLEFT")
    f.left:SetPoint("BOTTOMLEFT")
    f.right:SetPoint("TOPRIGHT")
    f.right:SetPoint("BOTTOMRIGHT")
    f.bottom:SetPoint("BOTTOMLEFT")
    f.bottom:SetPoint("BOTTOMRIGHT")
    f.topLeft:SetPoint("TOPLEFT")
    PixelUtil.SetWidth(f.left, 1, 1)
    PixelUtil.SetWidth(f.right, 1, 1)
    PixelUtil.SetHeight(f.bottom, 1, 1)
    PixelUtil.SetHeight(f.topLeft, 1, 1)
    PixelUtil.SetHeight(f.topRight, 1, 1)
    f.topLeft:SetWidth(GROUP_PAD + 4)
    f.label = f:CreateFontString(nil, "OVERLAY")
    f.label:SetTextColor(1, 0.82, 0)
    tip:HookScript("OnTooltipCleared", function() f:Hide() end)
    return f
end

-- Draws the group over lines `top` (the header) to `bottom` (the footer), both blank double lines: the right text of
-- one ends where the tooltip's text does.
local function DrawGroup(tip, top, bottom)
    local style, name = FP.db.tipGroup, tip:GetName()
    local head, headRight = _G[name .. "TextLeft" .. top], _G[name .. "TextRight" .. top]
    local footRight = _G[name .. "TextRight" .. bottom]
    local f = GroupFrame(tip)
    local pad = style == "rule" and 0 or GROUP_PAD
    f:ClearAllPoints()
    -- The box and the rule run through the middle of the header line, where the label sits; the panel covers it.
    if style == "inset" then
        f:SetPoint("TOPLEFT", head, "TOPLEFT", -pad, 1)
    else
        f:SetPoint("TOPLEFT", head, "LEFT", -pad, 0)
    end
    f:SetPoint("BOTTOMRIGHT", footRight, "RIGHT", pad, 0)

    local label = f.label
    label:SetFont(head:GetFont())
    label:SetText(GROUP_LABEL)
    label:ClearAllPoints()
    -- In the box the label stands in from the corner, on the border; otherwise it starts where the lines do.
    label:SetPoint("LEFT", head, "LEFT", style == "box" and 8 or 0, 0)

    local box, inset = style == "box", style == "inset"
    f.fill:SetShown(inset)
    f.strip:SetShown(inset)
    f.left:SetShown(box)
    f.right:SetShown(box)
    f.topLeft:SetShown(box)
    f.bottom:SetShown(not inset)
    f.topRight:SetShown(not inset)
    if inset then
        f.strip:ClearAllPoints()
        f.strip:SetPoint("TOPLEFT")
        f.strip:SetPoint("BOTTOMRIGHT", headRight, "BOTTOMRIGHT", pad, -1)
    else
        -- The top line starts after the label; in the box a short piece comes before it too.
        f.topRight:ClearAllPoints()
        f.topRight:SetPoint("TOPLEFT", label, "RIGHT", box and 4 or 6, 0)
        f.topRight:SetPoint("TOPRIGHT")
    end
    f:Show()
end

-- A tooltip cleared or hidden: its group, its waiting item, its draw and the hints asked for it are dropped.
local shorts, fulls = {}, {}
local function Drop(tip)
    if armed == tip then armed, first = nil, nil end
    if pending.tip == tip then pending.tip, pending.data = nil, nil end
    if ctx.tip == tip then ctx.tip = nil end
    wipe(shorts)
    wipe(fulls)
end

-- One of the addon's own windows shows its tooltip, all lines added: the parts still to draw are drawn and the
-- group left open for it closes. Other addons' hooks show the tooltip too, while the game is still filling it and
-- before the window adds its lines.
local function Shown(tip)
    if armed ~= tip or filling == tip then return end
    local lines = tip:NumLines()
    -- A window that set an item and wrote nothing of its own never called Tips:Window.
    if pending.tip == tip then
        local data, itemID = pending.data, pending.itemID
        pending.tip, pending.data = nil, nil
        StartDraw(tip, data, itemID, NO_CONTEXT)
    end
    if ctx.tip == tip and not ctx.finished then FinishDraw() end
    if not first then
        armed = nil
        if tip:NumLines() > lines then tip:Show() end -- again, for the lines just added
        return
    end
    Tips:End(tip)
    tip:Show() -- again, for the footer line
end

-- `tip` is followed from here on: its Show, its clearing and its hiding.
local function Follow(tip)
    if watched[tip] then return end
    watched[tip] = true
    hooksecurefunc(tip, "Show", Shown)
    -- Every way of setting an item or a spell ends here, after the last addon's hook.
    hooksecurefunc(tip, "ProcessInfo", function(t)
        if filling == t then filling = nil end
        -- A window draws its parts right away (Tips:Window, or its Show). Parts still waiting a frame later
        -- were asked for by the game drawing the tooltip again by itself (Recheck).
        if pending.tip == t and not rechecking then
            rechecking = t
            C_Timer.After(0, Recheck)
        end
    end)
    tip:HookScript("OnTooltipCleared", Drop)
    tip:HookScript("OnHide", Drop)
end
Follow(GameTooltip) -- the windows' tooltips with no item on them are drawn on it too

-- Before a tooltip's parts are drawn: the lines they add to `tip` are one group. With the group switched off the
-- tooltip is followed all the same, as a window's parts wait for its lines either way; only the header and the
-- footer are left out (OpenGroup).
function Tips:Begin(tip)
    armed, first = tip, nil
    filling = tip
    Follow(tip)
end

-- Opens the group when this is its first line. Returns true when it did.
local function OpenGroup(tip)
    if armed ~= tip or first or FP.db.tipGroup == "off" then return false end
    -- The box's label line keeps it clear of the line above by itself.
    if FP.db.tipGroup ~= "box" then tip:AddLine(" ") end
    tip:AddDoubleLine(" ", " ")
    first = tip:NumLines()
    return true
end

-- After a tooltip's parts: closes the group, if one opened.
function Tips:End(tip)
    local top = first
    armed, first = nil, nil
    -- Nothing followed the header: no group.
    if not top or tip:NumLines() == top then return end
    tip:AddDoubleLine(" ", " ")
    DrawGroup(tip, top, tip:NumLines())
end

-- A part calls this before the first line it writes (calling it again is harmless): the group opens if this is its
-- first line, and a blank line the layout has before the part is written now, so a blank line only ever stands
-- between two parts that both drew. Without the group, a blank line sets the first part apart from the item's lines.
function Tips:Lead(tip)
    local c = ctx.tip == tip and ctx or nil
    if not OpenGroup(tip) then
        if c and c.blank then
            tip:AddLine(" ")
        elseif armed == tip and not first and not (c and c.drew) then
            tip:AddLine(" ")
        end
    end
    if c then c.blank, c.drew = false, true end
end

---------------------------------------------------------------------------
-- Parts and the layout
---------------------------------------------------------------------------
local parts, late, changed = {}, {}, {}
local BLANK = {} -- a blank line's entry in the layout

-- `draw(tip, ctx)` writes the part's lines, with Tips:Lead(tip) before its first; it returns true when it holds
-- back detail the detail key would show. A part that does not apply to the tooltip writes nothing.
-- `late`: a part that drew nothing at its place is asked again after the last one (the detail key's hint, which
-- may stand above the part that holds detail back).
function Tips:Part(id, draw, isLate)
    local part = { id = id, draw = draw }
    parts[id] = part
    if isLate then late[#late + 1] = part end
    return part
end

-- What the layout's builder shows of a part (Tooltips/Builder.lua): `info` = { label, value (a sample of the right
-- side), style ("header", "hint" or nil for a label and its value), desc (one sentence), page (the options page
-- with its settings), fixed (it can't be removed or left to the detail key), sample (the
-- previewer's sample that shows it best, when not its kind's) }. A part without it is not listed.
function Tips:Describe(id, info) parts[id].info = info end
function Tips:Parts() return parts end

-- `fn()` drops what a feature's parts calculated, when the queue, shopping list, bags or plan change.
function Tips:OnChange(fn) changed[#changed + 1] = fn end

-- Where the lines one of the addon's windows writes itself go: Tips:Window draws the parts before it, the window
-- writes, and the rest follow.
Tips:Part("window").window = true

-- The layout's saved text: "vendor,_,knownBy,couldLater+", "_" a blank line, "+" after a part that shows only
-- while the detail key is held. Tips:ReadLayout gives it as a list of { id, onKey }, leaving out a part no feature
-- registered and a second mention of one; Tips:WriteLayout gives the text of such a list.
function Tips:ReadLayout(text)
    local list, seen = {}, {}
    for token in text:gmatch("[^,]+") do
        local id, mark = token:match("^(.-)(%+?)$")
        if id == "_" then
            list[#list + 1] = { id = id }
        elseif parts[id] and not seen[id] then
            seen[id] = true
            list[#list + 1] = { id = id, onKey = mark == "+" }
        end
    end
    return list
end

function Tips:WriteLayout(list)
    local out = {}
    for i, e in ipairs(list) do out[i] = e.onKey and e.id .. "+" or e.id end
    return table.concat(out, ",")
end

-- The kinds of tooltip, each with a layout of its own: Tips:AddLayout(key, { label, desc (where it is used, for the builder's tab), default (its layout's text),
-- also (parts it can have that its default leaves out, as a text), ... }), in the order the builder lists them.
-- Tips:Choose(fn): fn(itemID, window) names the kind a tooltip is, from its item and what its window passed
-- (nil on the game's tooltips).
local kinds, kindOrder, choose = {}, {}, nil
function Tips:AddLayout(key, kind)
    kind.key = key
    kinds[key] = kind
    kindOrder[#kindOrder + 1] = kind
end
function Tips:Layouts() return kindOrder end
function Tips:Choose(fn) choose = fn end

-- A kind's layout as text: the player's, or its default. Setting it to the default forgets the player's.
function Tips:LayoutText(key) return FP.db.tipLayouts[key] or kinds[key].default end
function Tips:SetLayout(key, text)
    if text == kinds[key].default then text = nil end
    FP.db.tipLayouts[key] = text
end

-- A kind's layout, read once each time its text changes, so nothing is built per tooltip: kind.list (its parts in
-- order), kind.placed[id] and kind.onKey[id].
local function Layout(key)
    local kind = kinds[key]
    local text = Tips:LayoutText(key)
    if text ~= kind.text then
        kind.text, kind.list, kind.placed, kind.onKey = text, {}, {}, {}
        for i, e in ipairs(Tips:ReadLayout(text)) do
            kind.list[i] = e.id == "_" and BLANK or parts[e.id]
            kind.placed[e.id], kind.onKey[e.id] = true, e.onKey
        end
    end
    return kind
end

-- Whether a part the layout leaves to the detail key would write anything now: it is drawn on a tooltip nobody
-- sees, so the key's hint only shows where the key has something to add.
local probe
local function WouldDraw(part)
    probe = probe or CreateFrame("GameTooltip", "ProfessionsForeverTooltipProbe", UIParent, "GameTooltipTemplate")
    probe:SetOwner(UIParent, "ANCHOR_NONE")
    part.draw(probe, ctx)
    local drew = probe:NumLines() > 0
    probe:Hide()
    return drew
end

-- The link of the exact item the game's tooltip in the draw `c` shows, as the game's tooltip code finds it: gear
-- with a random enchantment shares its ID with every other enchantment of it. nil on a window's tooltip.
-- A recipe item that is not in the bags (an auction, a mail attachment) has the link of the item it makes: a link
-- of another item than the tooltip's is passed over, and the tooltip's ID is priced instead.
function Tips:ItemLink(c)
    local data = c.data
    local link = data and (data.guid and C_Item.GetItemLinkByGUID(data.guid) or data.hyperlink)
    if link and C_Item.GetItemInfoInstant(link) == c.itemID then return link end
end

-- Whether the part `id` shows in the draw `c` now: it is in the layout, and not waiting for the detail key.
function Tips:Shows(c, id)
    local layout = c.layout
    return layout.placed[id] and not (layout.onKey[id] and not self:DetailDown()) or false
end

function StartDraw(tip, data, itemID, window)
    ctx.layout = Layout(choose(itemID, window))
    ctx.tip, ctx.data, ctx.itemID, ctx.window = tip, data, itemID, window
    ctx.serial = ctx.serial + 1
    ctx.at, ctx.drew, ctx.blank, ctx.hidden, ctx.finished = 1, false, false, false, false
    wipe(ctx.did)
end

local function DrawPart(part)
    local tip = ctx.tip
    if ctx.layout.onKey[part.id] and not Tips:DetailDown() then
        if WouldDraw(part) then ctx.hidden = true end
        return
    end
    local lines = tip:NumLines()
    if part.draw(tip, ctx) then ctx.hidden = true end
    if tip:NumLines() > lines then ctx.did[part.id] = true end
end

-- Draws the layout from where the draw stands: to the window's own lines (`toWindow`), or to its end.
function Advance(toWindow)
    local list = ctx.layout.list
    local i = ctx.at
    while i <= #list do
        local part = list[i]
        i = i + 1
        if part == BLANK then
            if ctx.drew then ctx.blank = true end
        elseif part.window then
            if toWindow then break end
        else
            DrawPart(part)
        end
    end
    ctx.at = i
end

function FinishDraw()
    Advance()
    for _, part in ipairs(late) do
        if ctx.layout.placed[part.id] and not ctx.did[part.id] then DrawPart(part) end
    end
    ctx.finished = true
    wipe(shorts)
    wipe(fulls)
end

-- Every tooltip of the addon's windows that sets an item or a spell calls this once, after setting it and before
-- its own first line: the parts the layout has above the window's lines are drawn, and what the window writes next
-- stands at their place. `window`: a table the parts get, for what only the window knows (shopRow, plan,
-- barterAlt, orderRow).
function Tips:Window(tip, window)
    local data, itemID
    if pending.tip == tip then
        data, itemID = pending.data, pending.itemID
        pending.tip, pending.data = nil, nil
    end
    StartDraw(tip, data, itemID, window or NO_CONTEXT)
    Advance(true)
    self:Lead(tip)
end

-- Ends a tooltip of the addon's windows: the parts the layout has below the window's lines, the hints among them.
-- A tooltip with no item on it (a button's, a source's row) calls only this, after its lines and Tips:Hint.
function Tips:Finish(tip)
    if ctx.tip ~= tip or ctx.finished then StartDraw(tip, nil, nil, NO_CONTEXT) end
    FinishDraw()
end

---------------------------------------------------------------------------
-- Hints
---------------------------------------------------------------------------
-- "Hold Shift for details", in the hints' color.
local function AddKeyHint(tip)
    local c = COLOR.hint
    tip:AddLine(L["Hold %s for details"]:format(Tips:KeyName()), c[1], c[2], c[3])
end

-- A click hint for the tooltip being filled, in both wordings: on the one line, and on a line of its own (or a
-- table of the two). The hints part writes them.
function Tips:Hint(short, full)
    if not full then short, full = short[1], short[2] end
    shorts[#shorts + 1], fulls[#fulls + 1] = short, full
end

-- What the clicks do (Tips:Hint), as Options, Tooltips, Prices and Hints says: on one line ("Click: Open, Right:
-- Waypoint") or a line each. On the one line the detail key joins them, when a part above held
-- detail back.
Tips:Part("hints", function(tip, c)
    local full = FP.db.tipHintsFull
    local color = COLOR.hint
    if not full and #shorts > 0 then
        if c.hidden and c.layout.placed.keyHint then
            shorts[#shorts + 1] = L["%s: Details"]:format(Tips:KeyName())
            c.did.keyHint = true
        end
        Tips:Lead(tip)
        tip:AddLine(table.concat(shorts, ", "), color[1], color[2], color[3], true)
    elseif full and #fulls > 0 then
        Tips:Lead(tip)
        for _, text in ipairs(fulls) do tip:AddLine(text, color[1], color[2], color[3], true) end
    end
    wipe(shorts)
    wipe(fulls)
end)

-- The detail key's own line, while a part holds detail back.
Tips:Part("keyHint", function(tip, c)
    if c.did.keyHint or not c.hidden then return end
    Tips:Lead(tip)
    AddKeyHint(tip)
end, true)

---------------------------------------------------------------------------
-- The game's tooltips
---------------------------------------------------------------------------
local function Run(tip, data)
    local preview = Tips.preview
    if (tip ~= GameTooltip and tip ~= ItemRefTooltip and not preview) or tip:IsForbidden() then return end
    local itemID = data and data.id
    -- Checked before anything tests the id: even its truth test errors while it is secret.
    if issecretvalue(itemID) then return end
    if not itemID then return end
    Tips:Begin(tip)
    -- One of the addon's windows goes on adding lines: its parts wait for them (Tips:Window). The previewer's
    -- samples of the game's tooltips (preview.game) are filled here like the real ones.
    local owner = tip:GetOwner()
    if owner and Ours(owner) and not (preview and preview.game) then
        pending.tip, pending.data, pending.itemID = tip, data, itemID
        return
    end
    StartDraw(tip, data, itemID)
    FinishDraw()
    local drew = ctx.drew
    Tips:End(tip)
    if drew then tip:Show() end
end

TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, Run)

-- A spell's tooltip in one of the addon's windows (a recipe that makes no item): the window's lines are a group too.
TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Spell, function(tip)
    if tip ~= GameTooltip or tip:IsForbidden() then return end
    local owner = tip:GetOwner()
    if owner and Ours(owner) then Tips:Begin(tip) end
end)

---------------------------------------------------------------------------
-- Redrawing
---------------------------------------------------------------------------
Tips.onRefresh = {} -- functions run after each redraw (the previewer follows the detail key)

-- Redraws the item tooltip under the mouse, if one is showing. RefreshData redraws what the game and the addons'
-- post-calls put on it, so a tooltip of the addon's own (a shopping list row: auction price, alts, click hints after
-- the item) would lose the lines it added itself; its frame's OnEnter draws it again whole instead.
-- `key`: the detail key went down or up, which also redraws a tooltip of the addon's own with no item on it (a
-- recipe's source list shows more with the key).
local function RedrawOwn(owner)
    local onEnter = owner:GetScript("OnEnter")
    if onEnter then onEnter(owner) end
end

local function Refresh(key)
    for _, f in ipairs(Tips.onRefresh) do f() end
    if not GameTooltip:IsShown() or GameTooltip:IsForbidden() then return end
    local owner = GameTooltip:GetOwner()
    local own = owner and Ours(owner)
    if not (key and own) then
        local itemID = select(3, GameTooltip:GetItem())
        if issecretvalue(itemID) then return end
        if not itemID then return end
    end
    if own then return RedrawOwn(owner) end
    GameTooltip:RefreshData()
end

-- When the game gets the data of an item it had not loaded, it draws the tooltip showing that item again by itself:
-- the item's lines only, shown before this file hears that the drawing is over, so the parts were never drawn
-- and the window's own lines were gone (Recipe Scout after a reload, 2026-12-24). A window adds its blocks in the
-- frame it sets the item, so parts still waiting a frame later mean such a redraw: the window draws its tooltip
-- again, whole.
function Recheck()
    local tip = rechecking
    rechecking = nil
    if pending.tip ~= tip or not tip:IsShown() or tip:IsForbidden() then return end
    local owner = tip:GetOwner()
    if owner and Ours(owner) then RedrawOwn(owner) end
end

-- From FP:Changed (UI/Redraw.lua), at most once a frame: the parts start over, and an item tooltip already showing
-- is redrawn so its numbers follow (looting the reagent under the mouse).
function Tips:Changed()
    for _, fn in ipairs(changed) do fn() end
    Refresh()
end

-- The detail key shows, hides or expands lines: redraw as it goes down or up. The game sends no event for the key
-- while an edit box has the keyboard (Recipe Search's box, as you type), so the key is also looked at ten times a
-- second, while there is something to redraw: the game's tooltip showing, or the options' previewer.
local wasDown = false
local function WatchKey()
    local down = KEYS[FP.db.tipDetailKey].down() and true or false
    if down == wasDown then return end
    wasDown = down
    Refresh(true)
end
FP:RegisterEvent("MODIFIER_STATE_CHANGED", WatchKey)

-- `who` (any key) has something showing that follows the detail key, or no longer has.
local watching, waited = {}, 0
local watcher = CreateFrame("Frame")
watcher:Hide()
watcher:SetScript("OnUpdate", function(_, elapsed)
    waited = waited + elapsed
    if waited < 0.1 then return end
    waited = 0
    WatchKey()
end)
function Tips:Watch(who, on)
    watching[who] = on or nil
    watcher:SetShown(next(watching) ~= nil)
end
GameTooltip:HookScript("OnShow", function() Tips:Watch(GameTooltip, true) end)
GameTooltip:HookScript("OnHide", function() Tips:Watch(GameTooltip, false) end)
