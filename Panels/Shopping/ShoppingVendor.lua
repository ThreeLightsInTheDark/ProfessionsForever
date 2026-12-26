local _, FP = ...
local L = FP.L
local UI = FP.UI
local Shop = FP.Shop

-- "Buy List" button on the merchant window: buys what the open vendor sells of the items still to buy.
local BUTTON_W, BUTTON_H = 100, 22

local button, pending

-- What this vendor sells of the shopping list, limited by stock and by gold: { { index, id, name, qty, cost, stack,
-- chunk }, ... } and their total price. Items bought with other currencies are left out.
function Shop:VendorOrders()
    local orders, total = {}, 0
    local want = {}
    for _, e in ipairs(self:Aggregate()) do
        if e.toBuy > 0 then want[e.itemID] = e.toBuy end
    end
    if not next(want) then return orders, total end
    local money = GetMoney()
    for i = 1, GetMerchantNumItems() do
        local id = GetMerchantItemID(i)
        local need = id and want[id]
        local info = need and C_MerchantFrame.GetItemInfo(i)
        if info and info.isPurchasable and not info.hasExtendedCost and not info.currencyID then
            want[id] = nil -- a second listing of the same item is ignored
            local stack = math.max(1, info.stackCount or 1)
            local stacks = math.ceil(need / stack)
            if info.numAvailable >= 0 then stacks = math.min(stacks, info.numAvailable) end
            if info.price > 0 then stacks = math.min(stacks, math.floor(money / info.price)) end
            if stacks > 0 then
                local cost = stacks * info.price
                money, total = money - cost, total + cost
                local maxStack = GetMerchantItemMaxStack(i)
                orders[#orders + 1] = { index = i, id = id, name = info.name, qty = stacks * stack, cost = cost, stack = stack,
                    chunk = math.max(stack, maxStack - maxStack % stack) }
            end
        end
    end
    return orders, total
end

-- Buys them, but the items in `skip` ([itemID] = true), unticked in the confirmation.
local function Buy(skip)
    for _, o in ipairs(Shop:VendorOrders()) do
        local left = skip and skip[o.id] and 0 or o.qty
        while left > 0 do
            local n = math.min(left, o.chunk)
            BuyMerchantItem(o.index, n)
            left = left - n
        end
    end
end

-- Asks first, listing what it buys and the total, unless Options, Shopping List turns that off. Yes buys what the
-- vendor sells of the list at that moment, less the rows unticked. A row an item: its check box, its icon, the amount
-- and its name in its quality color, what that costs, and under the name which other characters it is for. Then the
-- total of the ticked rows, and what a character with Bartering would save on it.
local CONFIRM = "vendorBuy"

local function OnClick()
    if not FP.db.confirmVendorBuy then return Buy() end
    local orders = Shop:VendorOrders()
    local rows = {}
    for i, o in ipairs(orders) do
        local q = ITEM_QUALITY_COLORS[C_Item.GetItemQualityByID(o.id) or -1]
        local to = {}
        for n, t in ipairs(Shop:SendTo(o.id, o.qty)) do to[n] = L["Send to %s: %s"]:format(FP.Alts:CharacterName(t.key), t.qty) end
        rows[i] = { checked = true, id = o.id, cost = o.cost, icon = C_Item.GetItemIconByID(o.id), right = FP.Prices:Format(o.cost),
            text = L["%dx %s"]:format(o.qty, (q and q.hex or "") .. o.name .. (q and "|r" or "")),
            sub = to[1] and table.concat(to, ", ") or nil,
            tip = function(tip) tip:SetItemByID(o.id) end }
    end
    local sum = { rule = true, text = "|cffffd100" .. L["Total"] .. "|r" }
    rows[#rows + 1] = sum
    local opts = { rows = rows, key = CONFIRM }
    local function Total()
        local total = 0
        for _, r in ipairs(rows) do
            if r.checked then total = total + r.cost end
        end
        local hint = Shop:BarterHint(total)
        sum.right = FP.Prices:Format(total)
        opts.footer = hint and ("|cff40ff40" .. hint .. "|r") or nil
    end
    opts.onCheck = Total
    Total()
    UI:Confirm(L["Buy from the Shopping List"], L["Buy these items from this vendor?"], function()
        local skip = {}
        for _, r in ipairs(rows) do
            if r.checked == false then skip[r.id] = true end
        end
        Buy(skip)
    end, opts)
end

local function FillTooltip(tip)
    local orders, total = Shop:VendorOrders()
    tip:AddLine(L["Buy from the Shopping List"], 1, 1, 1)
    for _, o in ipairs(orders) do tip:AddDoubleLine(o.name, o.qty, 1, 1, 1, 1, 1, 1) end
    if total > 0 then tip:AddDoubleLine(L["Total"], FP.Prices:Format(total), 1, 0.82, 0, 1, 1, 1) end
end

-- Beside the class filter where Blizzard puts it. EllesmereUI moves the filter onto its search row, next to the
-- search box, so the button then sits under the window, level with the tabs.
local function Place()
    local filter = MerchantFrame.FilterDropdown
    local _, anchor = filter:GetPoint(1)
    local moved = anchor ~= MerchantFrame
    if button.moved == moved then return end
    button.moved = moved
    button:ClearAllPoints()
    if moved then
        button:SetPoint("TOPRIGHT", MerchantFrame, "BOTTOMRIGHT", 0, -4)
        -- Painted as EllesmereUI's own buttons are, whichever skin our windows use: it is on EllesmereUI's window.
        local S = UI.eui
        if S and S.IsEnabled() and not button.painted then
            button.painted = true
            S.Button(button)
            S.StateButtonLabel(button)
        end
    else
        button:SetPoint("RIGHT", filter, "LEFT", -4, 0)
    end
end

local function Create()
    button = CreateFrame("Button", "ProfessionsForeverBuyButton", MerchantFrame, "UIPanelButtonTemplate")
    button:SetSize(BUTTON_W, BUTTON_H)
    button:SetText(L["Buy List"])
    button:SetScript("OnClick", OnClick)
    UI:Tooltip(button, FillTooltip)
    -- The buyback tab hides the list's items.
    hooksecurefunc("MerchantFrame_Update", function()
        Place()
        if button.hasOrders then button:SetShown(MerchantFrame.selectedTab == 1) end
    end)
end

function Shop:UpdateVendorButton()
    if not (MerchantFrame and MerchantFrame:IsShown()) then return end
    if not button then
        if not MerchantFrame.FilterDropdown then return end
        Create()
    end
    Place()
    button.hasOrders = #self:VendorOrders() > 0
    button:SetShown(button.hasOrders and MerchantFrame.selectedTab == 1)
end

-- Coalesces bursts of events into one refresh on the next frame, after the planner has seen the bag change.
function Shop:QueueVendorUpdate(force)
    if pending or not (force or (MerchantFrame and MerchantFrame:IsShown())) then return end
    pending = true
    C_Timer.After(0, function()
        pending = false
        Shop:UpdateVendorButton()
    end)
end

-- Bag changes reach the button through Shop:Update (FP:Changed("inventory")).
FP:RegisterEvent("MERCHANT_SHOW", function() Shop:QueueVendorUpdate(true) end)
FP:RegisterEvent("MERCHANT_UPDATE", function() Shop:QueueVendorUpdate() end)
FP:RegisterEvent("MERCHANT_CLOSED", function() UI:CloseConfirm(CONFIRM) end)
