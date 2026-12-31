local addonName, FP = ...
local L = FP.L
local UI = FP.UI
local Shop = FP.Shop

-- Handing the list to other places: a copyable text export, Auctionator's shopping list, and the auction house search box.

function Shop:ExportText()
    local lines = {}
    for _, e in ipairs(self:Aggregate()) do
        if e.toBuy > 0 then lines[#lines + 1] = ("%s x%d"):format(e.name, e.toBuy) end
    end
    return table.concat(lines, "\n")
end

function Shop:ShowExport()
    UI:ShowCopy(L["Shopping List Export"], self:ExportText())
end

-- Keeps Auctionator's "ProfessionsForever" shopping list the same as what is still to buy at auction, through its
-- public API v1 (exact name and quantity per item). What a vendor sells for no more (e.vendor) is left off. A changed amount is altered and an item no longer needed is deleted in place,
-- which leaves Auctionator's Shopping tab on the list and results it is showing. The API cannot add one item, so a
-- new item re-creates the list, and at the auction house that opens it in the Shopping tab. Run by FP:Changed
-- (UI/Redraw.lua) on the frame after anything the list depends on changes.
local LIST = "ProfessionsForever"
function Shop:SyncAuctionator()
    local api = FP.db.syncAuctionator and _G.Auctionator and Auctionator.API and Auctionator.API.v1
    if not api then return end
    local want, terms = {}, {}
    for _, e in ipairs(self:Aggregate()) do
        local name = C_Item.GetItemNameByID(e.itemID) -- not loaded yet: synced when "items" says it arrived
        if e.toBuy > 0 and not e.vendor and name then
            want[name] = api.ConvertToSearchString(addonName, { searchString = name, isExact = true, quantity = e.toBuy })
            terms[#terms + 1] = want[name]
        end
    end
    local exists, have = pcall(api.GetShoppingListItems, addonName, LIST) -- it throws when there is no such list
    if not exists then
        if #terms > 0 then api.CreateShoppingList(addonName, LIST, terms) end
        return
    end
    local held = {}
    for _, term in ipairs(have) do held[api.ConvertFromSearchString(addonName, term).searchString] = term end
    for name in pairs(want) do
        if not held[name] then return api.CreateShoppingList(addonName, LIST, terms) end
    end
    for name, term in pairs(held) do
        if not want[name] then
            api.DeleteShoppingListItem(addonName, LIST, term)
        elseif want[name] ~= term then
            api.AlterShoppingListItem(addonName, LIST, term, want[name])
        end
    end
end

-- Searches the open auction house for an item: in Auctionator's Shopping tab when Auctionator is loaded (exact name,
-- with `quantity` shown on the search as "x16"; none means any), else in the game's own Buy tab.
function Shop:SearchAuctionHouse(itemID, quantity)
    local ah = AuctionHouseFrame
    if not (ah and ah:IsShown()) then return FP:Print(L["Open the auction house to search for items."]) end
    local name = C_Item.GetItemNameByID(itemID)
    if not name then return end
    local api = _G.Auctionator and Auctionator.API and Auctionator.API.v1
    if api then
        return api.MultiSearchAdvanced("ProfessionsForever", { { searchString = name, isExact = true, quantity = quantity or 0 } })
    end
    local bar = ah.SearchBar
    if not (bar and bar.SearchBox and bar.StartSearch) then return end
    if ah.SetDisplayMode and AuctionHouseFrameDisplayMode then ah:SetDisplayMode(AuctionHouseFrameDisplayMode.Buy) end
    bar.SearchBox:SetText(name)
    bar:StartSearch()
end
