local _, FP = ...
local L = FP.L
local UI = FP.UI

-- A banner after each disenchant (Core/DisenchantRecord.lua sees them): a header with a close button, the item's
-- icon and name, large, at the left, and at the right a row per result with its amount and what one of them is worth
-- at auction prices, and under them what they are all worth together. Wide and low, to fit above the columns of
-- Disenchanting Mode's item panel. It stays HOLD seconds, longer while the mouse is on it, then fades; its X closes it at once. Dragged, it
-- comes up at that place from then on (FP.db.deBannerPos, as the shopping tracker's is saved); while Disenchanting
-- Mode is open it comes up inside the window instead (Place). Options,
-- Disenchanting, Show Disenchant Banner (FP.db.deBanner) turns it off. A disenchant right after another takes the
-- banner over.
local HOLD, FADE = 5, 1.5
local PAD, HEADER_H = 14, 26
local ITEM_ICON, ROW_ICON, ROW_H = 40, 20, 24
local SIDE_GAP = 30 -- between the item at the left and its results at the right
local VALUE_GAP = 22 -- between the widest result and the prices
local WINDOW_SCALE = 0.8 -- its size inside the Disenchanting Mode window
local banner

-- With Disenchanting Mode open on its items, the banner comes up inside the window: in the top right corner of the
-- item's panel, beside the item's name and above the Possible Results columns, a little smaller (WINDOW_SCALE) so it
-- fits that room. Elsewhere, at its own place and full size.
local function Place()
    local pos = FP.db.deBannerPos
    local f = UI.frame
    local panel = f and f:IsShown() and UI.deMode and f.deRight
    banner.inWindow = panel and panel:IsShown() or false
    -- Inside the window it has the window's scale as well, so it fits the same room at any Window Scale.
    banner:SetScale(banner.inWindow and WINDOW_SCALE * UI.Opt("scale") or 1)
    banner:ClearAllPoints()
    if banner.inWindow then
        banner:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -8 / WINDOW_SCALE, -6 / WINDOW_SCALE)
    elseif pos then
        banner:SetPoint(pos.point, UIParent, pos.relPoint, pos.x, pos.y)
    else
        banner:SetPoint("TOP", UIParent, "TOP", 0, -160)
    end
end

-- Reset Window Size and Position puts it back (UI:ResetWindow).
function UI:PlaceDisenchantBanner()
    if banner then Place() end
end

local function Create()
    banner = CreateFrame("Frame", "ProfessionsForeverDisenchantBanner", UIParent, "BackdropTemplate")
    banner:Hide()
    banner:SetFrameStrata("HIGH")
    banner:SetMovable(true)
    banner:SetClampedToScreen(true)
    banner:EnableMouse(true)
    banner:RegisterForDrag("LeftButton")
    UI:Skin(banner, "panel", true)
    banner:SetScript("OnDragStart", function(s)
        s.dragging = true
        s:StartMoving()
    end)
    banner:SetScript("OnDragStop", function(s)
        s:StopMovingOrSizing()
        s.dragging = nil
        -- Its own place is the one outside the window: a banner moved within the window is back in its corner next time.
        if s.inWindow then return end
        local point, _, relPoint, x, y = s:GetPoint()
        FP.db.deBannerPos = { point = point, relPoint = relPoint, x = x, y = y }
    end)
    banner:SetScript("OnUpdate", function(s, elapsed)
        -- Held, or under the mouse: it stays, and starts its time over.
        if s.dragging or s:IsMouseOver() then
            s.age = 0
            s:SetAlpha(1)
            return
        end
        s.age = s.age + elapsed
        if s.age >= HOLD + FADE then
            s:Hide()
        elseif s.age > HOLD then
            s:SetAlpha(1 - (s.age - HOLD) / FADE)
        end
    end)
    local title = UI:Text(banner, 2)
    title:SetPoint("LEFT", banner, "TOPLEFT", PAD, -HEADER_H / 2 - 2)
    title:SetText(L["Disenchanted"])
    title:SetTextColor(1, 0.82, 0)
    banner.title = title
    local close = UI.TitleButton(banner, "X", "Exit", function() banner:Hide() end) -- UI/Minimize.lua
    close:SetSize(22, 22)
    close:SetPoint("RIGHT", banner, "TOPRIGHT", -8, -HEADER_H / 2 - 2)

    banner.icon = banner:CreateTexture(nil, "ARTWORK")
    banner.icon:SetSize(ITEM_ICON, ITEM_ICON)
    banner.name = UI:Text(banner, 7)
    banner.name:SetWordWrap(false)
    banner.name:SetPoint("LEFT", banner.icon, "RIGHT", 10, 0)

    banner.rows = {}
    banner.totalLabel = UI:Text(banner, 2)
    banner.totalLabel:SetText(L["Total"])
    banner.totalLabel:SetTextColor(1, 0.82, 0)
    banner.total = UI:Text(banner, 2, "RIGHT")
end

-- Result row i: an icon, "amount name", and at the right what one of them is worth.
local function Row(i)
    local row = banner.rows[i]
    if not row then
        row = { icon = banner:CreateTexture(nil, "ARTWORK"), text = UI:Text(banner, 2), value = UI:Text(banner, 2, "RIGHT") }
        row.parts = { row.icon, row.text, row.value }
        row.icon:SetSize(ROW_ICON, ROW_ICON)
        row.text:SetWordWrap(false)
        row.text:SetPoint("LEFT", row.icon, "RIGHT", 8, 0)
        banner.rows[i] = row
    end
    return row
end

-- link: the disenchanted item. loot: { [itemID] = amount }. links: { [itemID] = that result's link }.
function UI:ShowDisenchantBanner(link, loot, links)
    if not banner then Create() end
    local ids = {}
    for itemID in pairs(loot) do ids[#ids + 1] = itemID end
    table.sort(ids)
    local name, _, quality = C_Item.GetItemInfo(link)
    local color = ITEM_QUALITY_COLORS[quality]
    banner.icon:SetTexture(C_Item.GetItemIconByID(C_Item.GetItemInfoInstant(link)))
    banner.name:SetText(name)
    banner.name:SetTextColor(color.r, color.g, color.b)

    -- Texts first, for the widths: the item at the left, its results in a block at the right.
    local total, textW, valueW = nil, 0, 0
    for i, itemID in ipairs(ids) do
        local row = Row(i)
        row.icon:SetTexture(C_Item.GetItemIconByID(itemID))
        row.text:SetText(loot[itemID] .. " " .. links[itemID])
        -- One's price on the row; the amount times it goes into the total.
        local unit = FP.Prices:Unit(itemID)
        row.value:SetText(unit and FP.Prices:Format(unit) or "")
        if unit then total = (total or 0) + unit * loot[itemID] end
        textW, valueW = math.max(textW, row.text:GetStringWidth()), math.max(valueW, row.value:GetStringWidth())
        for _, part in ipairs(row.parts) do part:Show() end
    end
    for i = #ids + 1, #banner.rows do
        for _, part in ipairs(banner.rows[i].parts) do part:Hide() end
    end
    banner.totalLabel:SetShown(total ~= nil)
    banner.total:SetShown(total ~= nil)
    if total then
        banner.total:SetText(FP.Prices:Format(total))
        valueW = math.max(valueW, banner.total:GetStringWidth())
    end

    -- Both sides are centered on the taller of the two.
    local rowsH = (#ids + (total and 1 or 0)) * ROW_H
    local bodyH = math.max(ITEM_ICON, rowsH)
    local top = -HEADER_H - 4
    banner.icon:ClearAllPoints()
    banner.icon:SetPoint("LEFT", banner, "TOPLEFT", PAD, top - bodyH / 2)
    local rowsX = PAD + ITEM_ICON + 10 + banner.name:GetStringWidth() + SIDE_GAP
    local y = top - (bodyH - rowsH) / 2
    for i = 1, #ids do
        local row = banner.rows[i]
        row.icon:ClearAllPoints()
        row.icon:SetPoint("LEFT", banner, "TOPLEFT", rowsX, y - ROW_H / 2)
        row.value:ClearAllPoints()
        row.value:SetPoint("RIGHT", banner, "TOPRIGHT", -PAD, y - ROW_H / 2)
        y = y - ROW_H
    end
    if total then
        banner.total:ClearAllPoints()
        banner.total:SetPoint("RIGHT", banner, "TOPRIGHT", -PAD, y - ROW_H / 2)
        banner.totalLabel:ClearAllPoints()
        banner.totalLabel:SetPoint("RIGHT", banner.total, "LEFT", -10, 0)
    end
    local rowsW = math.max(ROW_ICON + 8 + textW + VALUE_GAP + valueW,
        total and banner.totalLabel:GetStringWidth() + 10 + banner.total:GetStringWidth() or 0)
    banner:SetSize(math.ceil(rowsX + rowsW) + PAD, -top + bodyH + PAD - 2)
    if not banner:IsShown() then Place() end
    banner.age = 0
    banner:SetAlpha(1)
    banner:Show()
end
