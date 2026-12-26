local _, FP = ...
local L = FP.L
local UI = FP.UI
local Skin = UI.ActiveSkin
local CARD_H, STATUS_COLORS, ItemName = UI.CARD_H, UI.STATUS_COLORS, FP.ItemName

-- The recipe panel's reagent cards: icon, name, owned / needed, and the vendor, shopping list, queue and alt badges.
-- UI:CreateReagentCards builds the grid, UI.UpdateReagentCards fills it for a recipe, and UI.LayoutReagentCards fits
-- it to the panel's height.

local BADGE_QUEUE = "Interface\\Icons\\INV_Misc_Gear_01"
local BADGE_SHOP = "Interface\\Icons\\INV_Misc_Coin_01"
local BADGE_VENDOR = "Interface\\Icons\\INV_Misc_Map_01"
local BADGE_ALTS = "Interface\\Icons\\INV_Letter_15"

-- Hoverable badge (icon + number) in a reagent card's top-right corner; onClick is optional.
local function Badge(row, texture, onEnter, onClick)
    local b = CreateFrame("Frame", nil, row)
    b:SetHeight(14)
    b:EnableMouse(true)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetSize(12, 12)
    b.icon:SetPoint("LEFT")
    b.icon:SetTexture(texture)
    UI.TrimIcon(b.icon)
    b.text = UI:Text(b, -1, "LEFT")
    b.text:SetPoint("LEFT", b.icon, "RIGHT", 2, 0)
    UI:Tooltip(b, function() onEnter(row) end, "ANCHOR_TOP")
    if onClick then
        b:SetScript("OnMouseUp", function(_, button) if button == "LeftButton" then onClick(row) end end)
    end
    return b
end

-- Lays out the vendor / shopping-list / queue badges right-to-left and keeps the name clear of them.
local function LayoutBadges(row)
    local right = -6
    local leftmost
    for _, b in ipairs(row.badges) do
        local n
        if b == row.vBadge then n = row.hasVendor and 1 or 0
        elseif b == row.aBadge then n = row.altQty or 0
        else n = (b == row.sBadge and row.shopQty or row.queueQty) or 0 end
        b:SetShown(n > 0)
        if n > 0 then
            b.text:SetText(b == row.vBadge and "" or n)
            b:SetWidth(14 + b.text:GetStringWidth())
            b:ClearAllPoints()
            b:SetPoint("TOPRIGHT", row, "TOPRIGHT", right, -4)
            right = right - b:GetWidth() - 6
            leftmost = b
        end
    end
    row.name:ClearAllPoints()
    row.name:SetPoint("TOPLEFT", row.icon, "TOPRIGHT", 8, 0)
    if leftmost then row.name:SetPoint("RIGHT", leftmost, "LEFT", -4, 0) else row.name:SetPoint("RIGHT", -6, 0) end
end

-- A card in the reagent cards' style: a skinned button with a status stripe down its left edge, an icon and a name,
-- and the accent border on hover. The reagent cards and Disenchanting Mode's cards are built on it.
function UI:CreateCard(parent, h)
    local row = CreateFrame("Button", nil, parent, "BackdropTemplate")
    -- A card, not a push button: under the game's art it is the inset box at any height. Left to its size, a card is
    -- taken for a red button while it has none yet, or once a short panel squeezes it to a button's height.
    self:SetLook(row, "box")
    self:Skin(row, "button")
    row:SetHeight(h)
    row.stripe = row:CreateTexture(nil, "ARTWORK")
    row.stripe:SetWidth(4)
    row.stripe:SetPoint("TOPLEFT", 1, -1)
    row.stripe:SetPoint("BOTTOMLEFT", 1, 1)
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(h - 10, h - 10)
    row.icon:SetPoint("LEFT", 10, 0)
    row.name = self:Text(row, 0)
    row.name:SetPoint("TOPLEFT", row.icon, "TOPRIGHT", 8, 0)
    row.name:SetPoint("RIGHT", -6, 0)
    row.name:SetWordWrap(false)
    row:HookScript("OnEnter", function(s) s:SetBackdropBorderColor(unpack(UI:GetAccent())) end)
    row:HookScript("OnLeave", function(s) s:SetBackdropBorderColor(unpack(Skin().button.border)) end)
    return row
end

-- The grid of reagent cards; d.AddReagentCard(i) creates card i when a recipe needs it.
function UI:CreateReagentCards(d, c)
    d.rows = {}
    d.AddReagentCard = function(i)
        local row = self:CreateCard(c, CARD_H)
        row.count = self:Text(row, 1)
        row.count:SetPoint("BOTTOMLEFT", row.icon, "BOTTOMRIGHT", 8, 0)
        row.bankTag = self:Text(row, -1, "RIGHT")
        row.bankTag:SetPoint("BOTTOMRIGHT", -6, 4)
        row.bankTag:SetTextColor(unpack(STATUS_COLORS.bank))
        row.count:SetPoint("RIGHT", row.bankTag, "LEFT", -4, 0)
        row.count:SetWordWrap(false)
        row.vBadge = Badge(row, BADGE_VENDOR, function(r)
            UI.AddVendorRows(GameTooltip, r.itemID)
            FP.Tooltips:Hint(FP.Tooltips.HINT.vendor)
            FP.Tooltips:Finish(GameTooltip)
        end, function(r) FP.Waypoint:NearestVendor(r.itemID) end)
        row.qBadge = Badge(row, BADGE_QUEUE, function(r)
            FP.Tooltips:Header(GameTooltip, L["Crafting Queue"])
            FP.Tooltips:AddQueueSummary(GameTooltip, r.itemID)
        end)
        row.sBadge = Badge(row, BADGE_SHOP, function(r)
            FP.Tooltips:Header(GameTooltip, L["Shopping List"])
            FP.Tooltips:AddShoppingSummary(GameTooltip, r.itemID)
        end)
        row.aBadge = Badge(row, BADGE_ALTS, function(r)
            local it = r.reagent and r.reagent.plan
            if not it then return end
            GameTooltip:AddLine(ItemName(r.itemID), 1, 1, 1)
            FP.Tooltips:Field(GameTooltip, L["Need for Requested Crafts"], it.need)
            FP.Tooltips:AddHeld(GameTooltip, it.bags, it.bank, it.mail)
            UI:AddAltLines(GameTooltip, it)
        end)
        row.badges = { row.vBadge, row.sBadge, row.qBadge, row.aBadge }
        UI:Tooltip(row, function(tip, s)
            if not s.itemID then return false end
            local Tips = FP.Tooltips
            tip:SetItemByID(s.itemID)
            Tips:Window(tip)
            -- The normal item tooltip (with its price and queue blocks), then the window's own lines; the badges
            -- carry the counts.
            -- The count on the card is every place together: here they are apart.
            Tips:AddHeld(tip, s.reagent.bags, s.reagent.bank, s.reagent.mail)
            local vendor = s.hasVendor and FP.db.tipVendor
            if vendor then UI.AddVendorRows(tip, s.itemID) end
            Tips:Hint(L["Click: Add to Shopping List"], L["Click to add this reagent to the shopping list."])
            if vendor then Tips:Hint(L["Right: Vendor Waypoint"], L["Right-click: waypoint to the nearest vendor"]) end
            Tips:Hint(L["Alt: Recipes"], L["Alt-click: find the recipes that use this reagent"])
            Tips:Finish(tip)
        end)
        row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        row:SetScript("OnClick", function(s, btn)
            if UI.LinkItemToChat(s.itemID) then return end
            if IsAltKeyDown() then
                if s.itemID then FP.ReagentSearch:Open(s.itemID) end
                return
            end
            if btn == "RightButton" then
                if s.hasVendor and s.itemID then FP.Waypoint:NearestVendor(s.itemID) end
            elseif s.itemID and s.need then
                FP.Shop:Add(s.itemID, s.need)
                FP.Shop:Open()
                FP:Print(L["Added %d item(s) to the shopping list."]:format(1))
            end
        end)
        d.rows[i] = row
    end
end

local REAGENT_GAP = 4
local CARD_TIGHT = 2 -- the most points a card's text gives up before the description above the cards is cut
local HEADER_GAP, HEADER_MIN = 12, 62 -- between the header's last line and the cards; the least the icon and tiles need
local DESC_LINES, DESC_MIN = 6, 2 -- the description's lines: as many as the cards leave room for
local DESC_GAP = 6 -- between the description and the line above it, as UI:CreateDetailHeader anchors it
local DESC_RESERVE = 2 -- the lines kept free for a description that is still loading and was never measured

-- A card's margin around its icon, which the name and the count under it are as tall as together. `tight` is the
-- points its text has given up: a tight card also has a thinner margin.
local function CardPad(tight) return tight > 0 and 6 or 10 end

-- The least height of a card: its name with the count under it, never one over the other.
local function CardMin(tight)
    return 2 * (UI.Opt("fontSize") - tight) + 1 + CardPad(tight) + (tight > 0 and 1 or 2)
end

-- A card's text at `delta` points from the font size. The library keeps it there when the font changes.
local function CardFont(fs, delta)
    if fs.libDelta == delta then return end
    fs.libDelta = delta
    local path, _, flag = fs:GetFont()
    if path then fs:SetFont(path, UI.Opt("fontSize") + delta, flag or "") end
end

-- The description starts at the panel's left edge, under the icon, when the header's lines put it below the icon;
-- beside the icon it stays in the text column. False while the panel has no place on screen.
local function PlaceDescription(d)
    local iconLeft, iconBottom = d.icon:GetLeft(), d.icon:GetBottom()
    local lineLeft, lineBottom = d.cooldown:GetLeft(), d.cooldown:GetBottom()
    if not (iconLeft and iconBottom and lineLeft and lineBottom) then return false end
    local dx = lineBottom - DESC_GAP <= iconBottom - 2 and math.floor(iconLeft - lineLeft + 0.5) or 0
    if d.descLeft ~= dx then
        d.descLeft = dx
        d.desc:SetPoint("TOPLEFT", d.cooldown, "BOTTOMLEFT", dx, -DESC_GAP)
    end
    return true
end

-- Where the cards start, below the top of the panel: under the header's last line (the description), whatever the
-- recipe's header holds, and how tight the cards have to be to fit there. The cards' text shrinks first; a long
-- description is cut to fewer lines only when the cards, at their tightest, still would not fit above what is `below`
-- them. `reserve` is given while the description is still loading: the lines it is taken to
-- have, so the cards are already where they belong when it arrives. Nothing while the panel has no place on screen.
local function ReagentTop(d, lines, below, contentH, reserve)
    local lineH = d.desc:GetLineHeight()
    local top
    if not PlaceDescription(d) then return end
    for n = DESC_LINES, DESC_MIN, -1 do
        d.desc:SetMaxLines(n)
        local panelTop, descTop, bottom = d.content:GetTop(), d.desc:GetTop(), d.desc:GetBottom()
        if not (panelTop and descTop and bottom) then return end -- not placed yet
        if reserve then bottom = descTop - math.min(n, reserve) * lineH end
        top = math.max(HEADER_MIN, math.ceil(panelTop - bottom) + HEADER_GAP)
        local free = contentH - top - below - (lines - 1) * REAGENT_GAP
        for tight = 0, CARD_TIGHT do
            if free >= lines * CardMin(tight) then return top, tight end
        end
    end
    return top, CARD_TIGHT
end

-- Cards shrink so the last line stays clear of the cost line, or of the enchant target above it.
local function LayoutReagentCards(d, count, targeted)
    local lines = math.max(1, math.ceil(count / 2))
    local contentH = d.content:GetHeight()
    local below = targeted and 206 or 134
    local recipe, known = d.cardRecipe, FP.db.descLines
    -- A description that has yet to load takes the lines it had the last time it was seen (FP.db.descLines).
    local loading = recipe and (d.desc:GetText() or "") == "" and UI.DescriptionPending(recipe)
    local reserve = loading and (known[recipe] or DESC_RESERVE)
    local top, tight
    if contentH > 100 then top, tight = ReagentTop(d, lines, below, contentH, reserve ~= 0 and reserve or nil) end
    if not top then
        -- The panel has no size or place yet (the window's first frame): the cards are placed once, a frame later,
        -- and not at a guess first.
        if not d.cardRetry and d.content:IsVisible() then
            d.cardRetry = true
            C_Timer.After(0, function()
                d.cardRetry = nil
                if d.content:IsVisible() then LayoutReagentCards(d, d.cardCount, d.cardTargeted) end
            end)
        end
        return
    end
    if recipe and not loading then
        local shown = math.floor((d.desc:GetTop() - d.desc:GetBottom()) / d.desc:GetLineHeight() + 0.5)
        known[recipe] = shown ~= DESC_RESERVE and shown or nil
    end
    local free = contentH - top - below
    local h = math.max(CardMin(tight), math.min(CARD_H, math.floor((free - (lines - 1) * REAGENT_GAP) / lines)))
    local key = h .. ":" .. #d.rows .. ":" .. top .. ":" .. tight .. ":" .. UI.Opt("fontSize")
    if d.cardLayout == key then return end
    d.cardLayout = key
    local c = d.content
    for i, row in ipairs(d.rows) do
        local y = -top - math.floor((i - 1) / 2) * (h + REAGENT_GAP)
        row:SetHeight(h)
        row.icon:SetSize(h - CardPad(tight), h - CardPad(tight))
        CardFont(row.name, -tight)
        CardFont(row.count, 1 - tight)
        row:ClearAllPoints()
        if i % 2 == 1 then
            row:SetPoint("TOPLEFT", c, "TOPLEFT", 12, y)
            row:SetPoint("TOPRIGHT", c, "TOP", -3, y)
        else
            row:SetPoint("TOPLEFT", c, "TOP", 3, y)
            row:SetPoint("TOPRIGHT", c, "TOPRIGHT", -12, y)
        end
    end
end

-- One card per reagent: icon, name, owned / needed, and the queue, shopping list and vendor badges.
function UI.UpdateReagentCards(d, e, ev)
    for i = #d.rows + 1, #ev.reagents do d.AddReagentCard(i) end
    d.cardRecipe, d.cardCount, d.cardTargeted = e.id, #ev.reagents, FP.Recipes:IsEnchant(e.id) and not FP:IsReadOnly()
    LayoutReagentCards(d, d.cardCount, d.cardTargeted)
    for i = 1, #d.rows do
        local row, r = d.rows[i], ev.reagents[i]
        if r then
            local col
            if r.total < r.need then
                if r.total + (r.mail or 0) >= r.need then
                    col = UI.MAIL_COLOR -- the rest is waiting in the mailbox
                elseif r.totalWithAlts and r.totalWithAlts + (r.mail or 0) >= r.need then
                    col = UI.ALT_COLOR -- short locally, but enabled alts could cover the whole quantity
                else
                    col = r.total > 0 and STATUS_COLORS.partial or STATUS_COLORS.missing
                end
            else
                col = r.bags < r.need and STATUS_COLORS.bank or STATUS_COLORS.full
            end
            row.itemID, row.need = r.itemID, r.need
            row.icon:SetTexture(C_Item.GetItemIconByID(r.itemID))
            row.name:SetText(ItemName(r.itemID))
            row.name:SetTextColor(0.92, 0.92, 0.92)
            row.stripe:SetColorTexture(col[1], col[2], col[3], 1)
            row.count:SetText(("%d / %d"):format(r.total, r.need))
            row.count:SetTextColor(col[1], col[2], col[3])
            local mailTag = (r.mail or 0) > 0 and (UI.Hex(UI.MAIL_COLOR) .. L["%d in mail"]:format(r.mail) .. "|r") or nil
            local bankTag = r.bank > 0 and L["%d in bank"]:format(r.bank) or nil
            row.bankTag:SetText(bankTag and mailTag and (bankTag .. "  " .. mailTag) or bankTag or mailTag or "")
            row.queueQty = FP.Queue:QueuedAmount(r.itemID)
            row.shopQty = FP.Shop:Quantity(r.itemID)
            row.altQty = r.alts or 0
            row.reagent = r
            row.hasVendor = FP.Waypoint:VendorNavAvailable(r.itemID)
            LayoutBadges(row)
            row:Show()
        else
            row.itemID = nil
            row:Hide()
        end
    end
end
UI.LayoutReagentCards = LayoutReagentCards
