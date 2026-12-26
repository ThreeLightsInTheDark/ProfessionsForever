local _, FP = ...
local L = FP.L
local UI = FP.UI
local Shop = FP.Shop -- created in Core/Shopping.lua

-- The shopping list window: its rows and their tooltips, the add box, and the totals.

local ROWS, ROW_H = 11, 24
-- The list ends this far above the window's bottom, and HINT_H higher while the line above the Add box shows
-- (Shop:BarterHint).
local LIST_BOTTOM, HINT_H = 140, 18
local ACTION_BUTTON_H = 20
local ICON_SLOT = 20 -- the icon of the item typed in the add box, as tall as the box
Shop.ACTION_BUTTON_H = ACTION_BUTTON_H

-- Columns run right to left; "Alts" only shows while alts count toward planning.
local COLS = { { "cost", "Cost", 100 }, { "buy", "Buy" }, { "alts", "Alts" }, { "have", "Own" }, { "need", "Need" } }
local COL_W, COL_GAP = 36, 4
local NEED_PAD = 5 -- space inside the Need box on either side of the column
local LIST_RIGHT = UI.BAR_GUTTER -- inset of the rows and the scroll bar from the window's right edge
local COLS_RIGHT = LIST_RIGHT + 46 -- the rightmost column's distance from the window's right edge: past the row's buttons
local ARROW_TEXTURE = "Interface\\AddOns\\ProfessionsForever\\Media\\arrow" -- white, pointing up (tools/gen_arrow.py)

-- Opens the list, or refreshes it when it is already open.
function Shop:Open()
    if self.frame and self.frame:IsShown() then return self:Update() end
    UI:ShowSidePanel(self) -- OnShow refreshes the list
end

-- Opens the quantity box on a listed item's Need number (BuildNeedEdit); the item's row has to be in view.
function Shop:EditItem(itemID)
    if self.frame then self.frame.editNeed(itemID) end
end

function Shop:LayoutColumns(f, showAlts)
    -- Columns stay put under their headers.
    if f.altsShown == showAlts then return end
    f.altsShown = showAlts
    local x, nameEdge = COLS_RIGHT, 0
    -- The rows end where the skin's scroll bar starts, which is further in under the game's art than LIST_RIGHT:
    -- the headers move in by as much.
    local shift = UI.PanelGutter(f) - LIST_RIGHT
    for _, col in ipairs(COLS) do
        local key, width = col[1], col[3] or COL_W
        local isAlts = key == "alts"
        local h = f.headers[key]
        h:ClearAllPoints()
        h:SetPoint("TOPRIGHT", -x - shift, -38)
        if isAlts then h:SetShown(showAlts) end
        for _, row in ipairs(f.rows) do
            local fs = row[key]
            fs:ClearAllPoints()
            fs:SetPoint("RIGHT", row, "RIGHT", LIST_RIGHT - x, 0)
            if isAlts then fs:SetShown(showAlts) end
        end
        if not isAlts or showAlts then
            nameEdge = x + width + 2
            x = x + width + COL_GAP
        end
    end
    for _, row in ipairs(f.rows) do
        row.name:ClearAllPoints()
        row.name:SetPoint("LEFT", row.icon, "RIGHT", 4, 0)
        row.name:SetPoint("RIGHT", row, "RIGHT", LIST_RIGHT - nameEdge, 0)
    end
end

-- Redraws the list, the on-screen tracker and the merchant's Buy List button; a change to the list redraws the other
-- windows through FP:Changed("shop").
function Shop:Update()
    local f = self.frame
    local listShown = f and f:IsShown()
    local data = listShown and self:Aggregate()
    self:UpdateTracker(data)
    self:QueueVendorUpdate()
    if not listShown then return end
    self:LayoutColumns(f, FP.Planner:Applies())
    if f.track then f.track:SetChecked(FP.db.trackShopping) end
    f.ownOnly:SetShown(FP.db.shoppingScope == "account")
    f.ownOnly:SetChecked(self:OwnOnly())
    -- Above the Add box: another character of yours pays less for the rows to buy at a vendor. The list makes room.
    local spend = 0
    for _, e in ipairs(data) do
        if e.toBuy > 0 and e.vendor and e.cost then spend = spend + e.cost end
    end
    local hint = self:BarterHint(spend, true)
    f.barter:SetText(hint or "")
    local bottom = hint and LIST_BOTTOM + HINT_H or LIST_BOTTOM
    if f.fpListBottom ~= bottom then UI.SetPanelListBottom(f, bottom) end
    local shown, offset = UI.PanelWindow(f, #data, ROW_H)
    f.empty:SetShown(#data == 0)
    local hasPrices = FP.Prices:Available()
    f.costHeader:SetShown(hasPrices)
    local _, total, unpriced = self:Summary(data)
    f.totalLabel:SetShown(hasPrices)
    f.total:SetShown(hasPrices)
    f.total:SetText(total > 0 and FP.Prices:Format(total) or "-")
    -- Under the total: what has no price, and how old the prices are.
    local notes = {}
    if hasPrices and unpriced > 0 then notes[#notes + 1] = L["%d without a price"]:format(unpriced) end
    notes[#notes + 1] = FP.Prices:ScanText()
    f.unpriced:SetText(table.concat(notes, "  -  "))
    local colors = UI.STATUS_COLORS
    for i, row in ipairs(f.rows) do
        local e = i <= shown and data[offset + i] or nil
        if e then
            row.itemID = e.itemID
            row.icon:SetTexture(C_Item.GetItemIconByID(e.itemID))
            row.name:SetText(e.name)
            row.need:SetText(e.needed)
            row.have:SetText(e.owned)
            row.alts:SetText(e.alts > 0 and e.alts or "")
            row.plan = e.plan
            row.buy:SetText(e.toBuy)
            row.toBuy, row.vendor = e.toBuy, e.vendor
            row.way:SetShown(FP.Waypoint:VendorNavAvailable(e.itemID))
            row.cost:SetShown(hasPrices)
            -- A row the line above the Add box counts has its marker before the cost.
            local mark = hint and e.toBuy > 0 and e.vendor and e.cost and self.VENDOR_MARK .. " " or ""
            row.cost:SetText(e.toBuy == 0 and "" or (e.cost and mark .. FP.Prices:FormatShort(e.cost) or "-"))
            local c = e.toBuy == 0 and colors.full or (e.owned > 0 and colors.partial or colors.missing)
            row.name:SetTextColor(c[1], c[2], c[3])
            row.buy:SetTextColor(c[1], c[2], c[3])
            row:Show()
        else
            row.itemID = nil
            row:Hide()
        end
    end
    f.placeNeedEdit()
    f.coverHint:SetShown(not FP.Planner:Applies() and self:CoveredByOthers())
end

-- Whether another character's queued crafts cover something on the list (Shop.cover, set by the Aggregate above).
function Shop:CoveredByOthers()
    local me = FP.Alts:GetCharacterKey()
    for _, c in pairs(self.cover) do
        for key in pairs(c.by) do
            if key ~= me then return true end
        end
    end
    return false
end

---------------------------------------------------------------------------
-- Window
---------------------------------------------------------------------------

-- Whether a click on the row sets a waypoint to the item's vendor and doesn't search the auction house: a vendor
-- sells it for no more than the auction price (row.vendor, Shop.Aggregate), and one can be navigated to.
local function ClickGoesToVendor(row)
    return row.vendor and FP.Waypoint:VendorNavAvailable(row.itemID)
end

-- A row's tooltip, on GameTooltip or on `tip` (the options' previewer, whose made-up price, alts and vendor are in
-- Tips.preview). The parts come as the tooltip's layout has them, each as its options say. The row tells them what
-- only it knows (ROW_CONTEXT).
local ROW_CONTEXT = { shopRow = true }
function Shop:FillRowTooltip(row, tip)
    tip = tip or GameTooltip
    local db, Tips, id = FP.db, FP.Tooltips, row.itemID
    local pv = Tips.preview
    tip:SetItemByID(id)
    -- The alts block needs the row's place in the plan. On a row to buy from a vendor, the prices block adds under
    -- the vendor's price what one costs the character of yours with more points in Bartering (Shop:BarterAlt).
    local window = ROW_CONTEXT
    window.plan, window.barterAlt, window.barterShare = row.plan, nil, nil
    if not pv and row.vendor and row.toBuy > 0 then window.barterAlt, window.barterShare = self:BarterAlt() end
    Tips:Window(tip, window)
    -- Who added it by hand, on the shared list.
    if not pv then
        local by, keys = self:AddedBy(id), {}
        for key in pairs(by) do keys[#keys + 1] = key end
        table.sort(keys)
        for _, key in ipairs(keys) do
            tip:AddDoubleLine(L["Added by %s"]:format(FP.Alts:CharacterName(key)), by[key], 0.8, 0.8, 0.8, 1, 1, 1)
        end
    end
    if db.tipVendor and (pv or FP.Waypoint:VendorNavAvailable(id)) then UI.AddVendorRows(tip, id) end
    -- A recipe that binds when picked up (the Skill Up Route lists those too) is never at auction.
    if FP.RecipeItems[id] then
        local bindType = select(14, C_Item.GetItemInfo(id))
        if bindType == FP.BIND_PICKUP or bindType == FP.BIND_QUEST then
            tip:AddLine(L["Binds when Picked Up: buy it from its vendor."], 1, 0.5, 0.3, true)
        end
    end
    Tips:Hint(L["Click Need: Set Quantity"], L["Click Need: Set Quantity"])
    if ClickGoesToVendor(row) then
        Tips:Hint(L["Click: Waypoint to Vendor"], L["Click: set a waypoint to its vendor"])
    else
        Tips:Hint(Tips.HINT.auction)
    end
    Tips:Hint(L["Right: Menu"], L["Right-click: more actions"])
    Tips:Finish(tip)
end

local function RowTooltip(row)
    if not row.itemID then return false end
    Shop:FillRowTooltip(row)
end

-- A row's right-click menu: everything that can be done with its item, the same entries at all times. One that
-- can't be used now is dimmed: the search away from the auction house (it says to open it), the waypoint of an item
-- no known vendor sells.
local function RowMenu(row)
    local id, toBuy = row.itemID, row.toBuy
    local ah = _G.AuctionHouseFrame
    local hasVendor = FP.Waypoint:VendorNavAvailable(id)
    UI:OpenMenu(row, {
        { text = L["Search the Auction House"], dim = not (ah and ah:IsShown()), onSelect = function() Shop:SearchAuctionHouse(id, toBuy) end },
        { text = L["Waypoint to Vendor"], dim = not hasVendor, onSelect = function() FP.Waypoint:NearestVendor(id) end },
        { text = L["Change Quantity"], onSelect = function() Shop:EditItem(id) end },
        { text = L["Find Recipes"], onSelect = function() FP.ReagentSearch:Open(id) end },
        { text = L["Remove"], onSelect = function() Shop:Remove(id) end },
    }, 200)
end

local function RowClick(row, button)
    Shop.frame.closeNeedEdit()
    if not row.itemID or UI.LinkItemToChat(row.itemID) then return end
    if button == "RightButton" then return RowMenu(row) end
    if ClickGoesToVendor(row) then return FP.Waypoint:NearestVendor(row.itemID) end
    Shop:SearchAuctionHouse(row.itemID, row.toBuy)
end

local function RowRemove(button)
    local id = button:GetParent().itemID
    if id then Shop:Remove(id) end
end

-- Tracking: the shopping list on screen, as a small movable tracker with owned/needed counts.
local function BuildTracking(f)
    local track = UI:CheckBox(f)
    -- Level with the title, whose height in the title bar the skin sets (the game's art has a lower bar).
    local function Place()
        local art = UI:ArtMetrics()
        track:SetPoint("RIGHT", f, "TOPRIGHT", -198, art and art.titleY or -UI.TITLE_H / 2)
    end
    Place()
    UI:OnSkinChanged(Place)
    track:SetChecked(FP.db.trackShopping)
    track:SetScript("OnClick", function(s)
        FP.db.trackShopping = s:GetChecked() and true or false
        Shop:UpdateTracker()
    end)
    f.track = track
    local trackLabel = UI:Text(f, 0)
    trackLabel:SetPoint("LEFT", track, "RIGHT", 2, 0)
    trackLabel:SetText(L["Track on Screen"])
end

-- The scroll bar's room follows the skin, and the headers' places with it.
UI:OnSkinChanged(function()
    local f = Shop.frame
    if not f then return end
    f.altsShown = nil
    if f:IsShown() then Shop:Update() end
end)

local function BuildList(f)
    f.headers = {}
    for _, col in ipairs(COLS) do
        local h = UI:Text(f, -1, "RIGHT")
        h:SetWidth(col[3] or COL_W)
        h:SetText(L[col[2]])
        h:SetTextColor(0.7, 0.7, 0.7)
        f.headers[col[1]] = h
    end
    f.costHeader = f.headers.cost

    UI:AddPanelList(f, { name = "ProfessionsForeverShopScroll", top = 56, bottom = LIST_BOTTOM, rows = ROWS, rowH = ROW_H,
        update = function() Shop:Update() end, tooltip = RowTooltip, onClick = RowClick, rightClick = true,
        build = function(row)
            row.libRowMenus = true -- its menu opens at the mouse (UI:OpenMenu)
            row.icon = row:CreateTexture(nil, "ARTWORK")
            row.icon:SetSize(ROW_H - 4, ROW_H - 4)
            row.icon:SetPoint("LEFT", 2, 0)
            local rm = UI:Button(row, "x", 18, 18, RowRemove)
            rm:SetPoint("RIGHT", -2, 0)
            -- Beside it, on a row whose item a known vendor sells: a waypoint to the nearest one, as the menu's
            -- Waypoint to Vendor.
            row.way = UI:Button(row, "", 18, 18, function() FP.Waypoint:NearestVendor(row.itemID) end)
            row.way:SetPoint("RIGHT", rm, "LEFT", -2, 0)
            row.way.icon = row.way:CreateTexture(nil, "ARTWORK")
            row.way.icon:SetPoint("TOPLEFT", 4, -4)
            row.way.icon:SetPoint("BOTTOMRIGHT", -4, 4)
            row.way.icon:SetTexture(ARROW_TEXTURE)
            row.way.icon:SetRotation(-math.pi / 4) -- up and to the right: off you go
            row.way.icon:SetVertexColor(1, 0.82, 0)
            UI:Tooltip(row.way, function(tip)
                tip:AddLine(L["Waypoint to Vendor"], 1, 1, 1)
                UI.AddVendorRows(tip, row.itemID)
            end)
            for _, col in ipairs(COLS) do
                local fs = UI:Text(row, 0, "RIGHT")
                fs:SetWidth(col[3] or COL_W)
                row[col[1]] = fs
            end
            row.alts:SetTextColor(unpack(UI.STATUS_COLORS.bank))
            row.name = UI:Text(row, 0)
            row.name:SetWordWrap(false)
            -- The Need number is its own button: a click opens the quantity box on it (BuildNeedEdit). It lights
            -- under the mouse to say so, and shows the row's tooltip.
            local hit = CreateFrame("Button", nil, row)
            hit:SetPoint("TOP")
            hit:SetPoint("BOTTOM")
            hit:SetPoint("LEFT", row.need, "LEFT", -2, 0)
            hit:SetPoint("RIGHT", row.need, "RIGHT", 2, 0)
            hit.hl = hit:CreateTexture(nil, "HIGHLIGHT")
            hit.hl:SetAllPoints()
            hit.hl:SetColorTexture(1, 1, 1, 0.15)
            hit:SetScript("OnClick", function() Shop:EditItem(row.itemID) end)
            hit:SetScript("OnEnter", function() row:GetScript("OnEnter")(row) end)
            hit:SetScript("OnLeave", function() GameTooltip:Hide() end)
        end })
    Shop:LayoutColumns(f, false)

    -- While Planning isn't Include in Planning, items another character's queue makes come back as they are crafted, in
    -- that character's bags, until mailed. Said where the item names start, left of the column headers.
    local hint = CreateFrame("Frame", nil, f)
    hint:SetPoint("TOPLEFT", 14, -34)
    hint:SetSize(150, 16)
    hint:EnableMouse(true)
    hint.text = UI:Text(hint, -2)
    hint.text:SetPoint("LEFT")
    hint.text:SetText(L["Made by Queues (?)"])
    hint.text:SetTextColor(0.6, 0.6, 0.6)
    UI:Tooltip(hint, function(tip)
        tip:AddLine(L["Made by Queues"], 1, 1, 1)
        tip:AddLine(L["Some items are off the list because another character's queue makes them. They come back as that character crafts them, until mailed. Set Alt Inventory to Include in Planning to count them in that character's bags instead."], 0.8, 0.8, 0.8, true)
    end, "ANCHOR_TOP")
    hint:Hide()
    f.coverHint = hint

    f.empty = UI:Text(f, 0, "CENTER")
    f.empty:SetPoint("CENTER", 0, 20)
    f.empty:SetText(L["Shopping list is empty"])

    -- Just above the Add box, where the list ends: Shop:BarterHint for the rows to buy at a vendor.
    f.barter = UI:Text(f, -1)
    f.barter:SetPoint("BOTTOMLEFT", 16, LIST_BOTTOM - 2)
    f.barter:SetPoint("BOTTOMRIGHT", -16, LIST_BOTTOM - 2)
    f.barter:SetWordWrap(false)
    f.barter:SetTextColor(1, 0.82, 0)

    -- Estimated total of everything still to buy, priced from Auctionator's last scan.
    f.unpriced = UI:Text(f, -2, "RIGHT")
    f.unpriced:SetPoint("BOTTOMRIGHT", -16, 14)
    f.unpriced:SetTextColor(0.6, 0.6, 0.6)
    f.total = UI:Text(f, 2, "RIGHT")
    f.total:SetPoint("BOTTOMRIGHT", -16, 30)
    f.totalLabel = UI:Text(f, -1, "RIGHT")
    f.totalLabel:SetPoint("BOTTOMRIGHT", -16, 52)
    f.totalLabel:SetText(L["Estimated Cost to Buy"])
    f.totalLabel:SetTextColor(0.7, 0.7, 0.7)
end

-- Quantity: a click on a row's Need number puts this one box over it, with the number selected. Enter, Tab or a
-- click anywhere else sets the item to the number typed (zero removes it); Escape or closing the window leaves it
-- as it was. The box follows its item while the list redraws or scrolls, and closes when the item leaves the view.
local function BuildNeedEdit(f)
    local box = CreateFrame("EditBox", nil, f, "InputBoxTemplate")
    box:SetHeight(18)
    UI:SkinInput(box, "numbox")
    -- The typed number sits where the row's number was, with the same space inside the box on either side of the
    -- column. The template's left cap is drawn outside the box, so the box is that much narrower while it has one.
    box:SetTextInsets(0, NEED_PAD, 0, 0)
    UI:AddRefit(box, function(cap) box:SetWidth(COL_W + NEED_PAD * 2 - cap) end)
    box:SetAutoFocus(false)
    box:SetNumeric(true)
    box:SetMaxLetters(4)
    box:SetJustifyH("RIGHT")
    box:Hide()
    local function Close()
        box.itemID = nil
        box:Hide()
        for _, row in ipairs(f.rows) do row.need:SetAlpha(1) end
    end
    -- Over its item's Need number, which is hidden under it.
    local function Place()
        local found
        for _, row in ipairs(f.rows) do
            local on = box.itemID ~= nil and row:IsShown() and row.itemID == box.itemID
            row.need:SetAlpha(on and 0 or 1)
            if on then
                found = true
                box:ClearAllPoints()
                box:SetPoint("RIGHT", row.need, "RIGHT", NEED_PAD, 0)
                box:SetFrameLevel(row:GetFrameLevel() + 3)
            end
        end
        if box.itemID and not found then Close() end
    end
    local function Commit()
        local id, count = box.itemID, tonumber(box:GetText())
        Close()
        if id and count then Shop:SetQuantity(id, count) end
    end
    box:SetScript("OnEnterPressed", Commit)
    box:SetScript("OnTabPressed", Commit)
    box:SetScript("OnEscapePressed", Close)
    -- An edit box keeps the keyboard when something else is clicked, so the click is watched for while it shows.
    box:SetScript("OnShow", function(s) s:RegisterEvent("GLOBAL_MOUSE_DOWN") end)
    box:SetScript("OnHide", function(s) s:UnregisterEvent("GLOBAL_MOUSE_DOWN") end)
    box:SetScript("OnEvent", function(s)
        if not s:IsMouseOver() then Commit() end
    end)
    f:HookScript("OnHide", Close)
    f.placeNeedEdit, f.closeNeedEdit = Place, Close
    f.editNeed = function(itemID)
        box.itemID = itemID
        Place()
        if not box.itemID then return end
        box:SetText(Shop:Quantity(itemID))
        box:Show()
        box:SetFocus()
        box:HighlightText()
    end
end

-- Manual add: accepts an item ID, pasted item link, or a (cached) item name.
local function BuildManualAdd(f)
    local item = CreateFrame("EditBox", nil, f, "InputBoxTemplate")
    item:SetSize(200 - ICON_SLOT - 4, 20)
    -- Above the window buttons, after the icon. InputBoxTemplate draws its left cap about 5px outside the box; a box
    -- a skin restyled (EllesmereUI's square one) has no cap.
    UI:AddRefit(item, function(cap) item:SetPoint("BOTTOMLEFT", 13 + ICON_SLOT + 4 + cap, 112) end)
    item:SetAutoFocus(false)
    UI:SkinInput(item, "editbox")
    local qty = CreateFrame("EditBox", nil, f, "InputBoxTemplate")
    qty:SetSize(40, 20)
    qty:SetPoint("LEFT", item, "RIGHT", 32, 0)
    UI:SkinInput(qty, "numbox")
    qty:SetAutoFocus(false)
    qty:SetNumeric(true)
    qty:SetMaxLetters(4)
    qty:SetText("1")
    local ph = UI:AddPlaceholder(item, L["Item ID / link / name"])
    item:SetScript("OnTextChanged", function(s) ph:SetShown(s:GetText() == "") end)
    local AddManual
    local suggest = UI:ItemSuggest(item, function(_, name)
        item:SetText(name)
        AddManual()
    end, { complete = true, up = true })
    AddManual = function()
        local text = suggest:Selected() or strtrim(item:GetText())
        local id = text ~= "" and suggest:Resolve(text)
        if not id then return end
        Shop:Add(id, tonumber(qty:GetText()) or 1)
        item:SetText("")
        item:ClearFocus()
        qty:ClearFocus()
    end
    item:SetScript("OnEnterPressed", AddManual)
    item:SetScript("OnEscapePressed", function(s) s:ClearFocus() end)
    qty:SetScript("OnEnterPressed", AddManual)
    qty:SetScript("OnEscapePressed", function(s) s:ClearFocus() end)
    UI:AddClearButton(item, L["Clear Search"])
    suggest:IconSlot(ICON_SLOT):SetPoint("BOTTOMLEFT", 13, 112) -- where the box's left cap started
    UI:Stepper(qty, 1, 9999)
    local add = UI:Button(f, L["Add"], 60, ACTION_BUTTON_H, AddManual)
    add:SetPoint("LEFT", qty.plus, "RIGHT", 8, 0)
    local find = FP.ReagentSearch:CreateButton(f, ACTION_BUTTON_H, function()
        local text = strtrim(item:GetText())
        FP.ReagentSearch:Open(text ~= "" and suggest:Resolve(text) or nil)
    end)
    find:SetPoint("LEFT", add, "RIGHT", 6, 0)
end

local function BuildButtons(f)
    local clear = UI:Button(f, L["Clear"], 90, ACTION_BUTTON_H, function() Shop:Clear() end)
    clear:SetPoint("BOTTOMLEFT", 14, 14)
    local done = UI:Button(f, L["Remove Done"], 110, ACTION_BUTTON_H, function() Shop:RemoveDone() end)
    done:SetPoint("LEFT", clear, "RIGHT", 6, 0)
    local export = UI:Button(f, L["Export"], 90, ACTION_BUTTON_H, function() Shop:ShowExport() end)
    export:SetPoint("LEFT", done, "RIGHT", 6, 0)
    f.reset = UI:Button(f, L["Reset to Queue"], 130, ACTION_BUTTON_H, function()
        Shop:ResetToQueue()
        FP:Print(L["Shopping list reset to what the queues need."])
    end)
    f.reset:SetPoint("BOTTOMLEFT", 14, 46)
    UI:Tooltip(f.reset, function(tip)
        tip:AddLine(L["Reset to Queue"], 1, 1, 1)
        tip:AddLine(L["Undoes your changes to the items the queues need, including ones you removed. Anything you added yourself stays on the list."], 0.8, 0.8, 0.8, true)
    end, "ANCHOR_TOP")
    -- Only with the shared list: a character's own list is this character's already.
    f.ownOnly = UI:Check(f, L["This Character Only"], function(on) Shop:SetOwnOnly(on) end)
    f.ownOnly:SetPoint("LEFT", f.reset, "RIGHT", 8, 0)
    f.ownOnly.label:SetPoint("RIGHT", f.totalLabel, "LEFT", -8, 0)
    f.ownOnly.label:SetWordWrap(false)
    UI:Tooltip(f.ownOnly, function(tip)
        tip:AddLine(L["This Character Only"], 1, 1, 1)
        tip:AddLine(L["Lists only what this character's crafting queue needs and what it added by hand, leaving out your other characters' needs. The tracker, the vendor's Buy List button, Export and the Auctionator list follow. Kept per character."], 0.8, 0.8, 0.8, true)
    end, "ANCHOR_TOP")
    UI:AddWindowButtons(f, 80) -- between the item search and Reset to Queue
end

function Shop:Create()
    local f = UI:CreateSidePanel({ name = "ProfessionsForeverShoppingFrame", key = "shop", title = L["Shopping List"],
        width = 460, height = 460, onShow = function() Shop:Update() end,
        staysWith = function() return UI.AuctionWindow() and "ah" end, -- the main window closing leaves it at the auction house
        openSound = SOUNDKIT.IG_BACKPACK_OPEN, closeSound = SOUNDKIT.IG_BACKPACK_CLOSE })
    self.frame = f
    BuildTracking(f)
    BuildList(f)
    BuildNeedEdit(f)
    BuildManualAdd(f)
    BuildButtons(f)
end
Shop.Toggle = UI.ToggleSidePanel

-- At the auction house: the list opens beside it (db.ahShopping: when anything is on it, or something to buy that is not a vendor's), and closes with it (UI:OpenSidePanelFor,
-- "ah"). It follows the auction window itself, not AUCTION_HOUSE_SHOW, which didn't open it on Forever (seen
-- 2026-12-06): the window loads with Blizzard_AuctionHouseUI, and its OnShow and OnHide (UI.WatchGameWindow) do the rest.
local function AuctionShown()
    UI.ScheduleSidePanelReflow() -- open side windows move beside it
    local mode = FP.db.ahShopping
    local open = mode == "always" and #Shop:Aggregate() > 0 or mode == "buy" and Shop:NeedsAuction()
    if open then UI:OpenSidePanelFor(Shop, "ah") end
end
local function WatchAuctionHouse()
    local ah = _G.AuctionHouseFrame
    if not ah or ah.fpShopWatched then return end
    ah.fpShopWatched = true
    UI.WatchGameWindow(ah, "ah")
    ah:HookScript("OnShow", AuctionShown)
    if ah:IsShown() then AuctionShown() end
end
FP:RegisterEvent("PLAYER_LOGIN", WatchAuctionHouse) -- in case another addon loaded it already
FP:RegisterEvent("ADDON_LOADED", function(_, name) if name == "Blizzard_AuctionHouseUI" then WatchAuctionHouse() end end)
FP:RegisterEvent("AUCTION_HOUSE_CLOSED", function() UI:CloseSidePanelsOpenedBy("ah") end)
