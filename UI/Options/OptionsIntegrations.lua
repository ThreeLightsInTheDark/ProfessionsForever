local _, FP = ...
local L = FP.L
local UI = FP.UI
local O = FP.Options

-- Settings that depend on other addons: a page for each addon under the Integrations category of the options list,
-- whose own page links to them with what each adds and whether it is installed (UI/Options/Options.lua). A switch is
-- grayed out while its addon isn't loaded. New features that use another addon put their options on that addon's page.

local function Loaded(...)
    for i = 1, select("#", ...) do
        if C_AddOns.IsAddOnLoaded((select(i, ...))) then return true end
    end
    return false
end

-- The supported addons: key (its page), name, whether it is loaded, and what it adds.
local ADDONS = {
    { key = "int_prices", name = "Auction Prices", loaded = function() return Loaded("Auctionator", "AdvancedMarketTool") end,
        adds = "Auction and vendor prices for recipe profit, crafting costs, the shopping list and disenchant values, from Auctionator or Advanced Market Tool." },
    { key = "int_blackwater", name = "Blackwater Forever", loaded = function() return Loaded("BlackwaterForever") end,
        adds = "Keeps the neutral auction house's prices out of Auctionator's, so its prices are always your faction's, and shows both on Auctionator's tooltip lines. ProfessionsForever takes the neutral price from it." },
    { key = "int_waypoints", name = "Waypoints", loaded = function() return Loaded("Polestar", "ShortestPathForever", "WaypointUI", "TomTom") end,
        adds = "Waypoints and the arrow to vendors, trainers and bankers, through Polestar, Shortest Path Forever, WaypointUI or TomTom." },
    { key = "int_questie", name = "Questie", loaded = function() return Loaded("Questie", "QuestieDB") end,
        adds = "More vendor locations for waypoints." },
    { key = "int_syndicator", name = "Syndicator", loaded = function() return Loaded("Syndicator") end,
        adds = "Your bank and your other characters' bags, bank and mail, as Syndicator records them." },
    { key = "int_ellesmere", name = "EllesmereUI", loaded = function() return _G.EllesmereUI ~= nil end,
        adds = "The EllesmereUI skin, and docking beside its bank window." },
}

local function ByKey(key)
    for _, a in ipairs(ADDONS) do
        if a.key == key then return a end
    end
end
-- The supported addon whose page has this key ({ name, loaded, adds }), for its link on the Integrations page.
O.Integration = ByKey

-- "Installed" in green or "Not installed" in gray.
local function StatusText(loaded)
    return loaded and (FP.CODE.good .. L["Installed"] .. "|r") or ("|cff808080" .. L["Not installed"] .. "|r")
end
O.StatusText = StatusText

-- A sub-page's top: the addon's name, whether it is installed, and what it adds.
local function Header(page, a)
    local title = UI:Text(page, 3)
    title:SetPoint("TOPLEFT", page, "TOPLEFT", 0, page.y)
    title:SetText(a.name)
    title:SetTextColor(1, 0.82, 0)
    local status = UI:Text(page, 0)
    status:SetPoint("LEFT", title, "RIGHT", 10, 0)
    status:SetText(StatusText(a.loaded()))
    local adds = UI:Text(page, -1)
    adds:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -6)
    adds:SetPoint("RIGHT", page, "RIGHT", 0, 0)
    adds:SetJustifyH("LEFT")
    adds:SetTextColor(0.75, 0.75, 0.75)
    adds:SetText(L[a.adds])
    page.y = page.y - math.ceil(title:GetStringHeight()) - 6 - math.ceil(adds:GetStringHeight()) - 12
end

-- A checkbox for one of the addon's settings, with a tooltip saying what it does.
local function AddonCheck(page, label, loaded, get, set, tip)
    local cb = O.Check(page, label, get, set)
    if not loaded then
        cb:Disable()
        cb.label:SetTextColor(0.5, 0.5, 0.5)
    end
    UI:Tooltip(cb, function(t)
        t:AddLine(label, 1, 1, 1)
        t:AddLine(tip, 0.8, 0.8, 0.8, true)
    end)
    return cb
end

-- Prices feed the recipe list, the recipe panel, the shopping list and the footer. "prices" redraws the main window
-- in full, which re-sorts the list (the Profit and Sale Price sorts) and keeps its scroll position.
local function PricesChanged()
    FP.Prices:WatchScans()
    FP:Changed("plan")
    FP:Changed("prices")
end

---------------------------------------------------------------------------
-- One page per addon
---------------------------------------------------------------------------
function O.BuildIntPrices(page)
    local db, a = FP.db, ByKey("int_prices")
    Header(page, a)
    local source = O.DropList(page, L["Price Source"], function()
        for _, s in ipairs(FP.Prices.SOURCES) do
            if s.key == db.priceSource then return s.name end
        end
        return L["Automatic"]
    end, function()
        local items = { { text = L["Automatic"], checked = db.priceSource == "auto", onSelect = function()
            db.priceSource = "auto"
            PricesChanged()
            O:Refresh()
        end } }
        for _, s in ipairs(FP.Prices.SOURCES) do
            items[#items + 1] = { text = s.name, checked = db.priceSource == s.key, onSelect = function()
                db.priceSource = s.key
                PricesChanged()
                O:Refresh()
            end }
        end
        return items
    end)
    UI:Tooltip(source, L["Which addon auction prices come from. Automatic uses Auctionator when it is installed, else Advanced Market Tool."])
    AddonCheck(page, L["Use Auction Prices"], a.loaded(),
        function() return db.useAuctionator end, function(v) db.useAuctionator = v PricesChanged() end,
        L["Auction and vendor prices for recipe profit, crafting costs and the shopping list total. Off: no prices are shown."])
    AddonCheck(page, L["Price Crafted Reagents by Crafting Cost"], a.loaded(),
        function() return db.priceCrafted end, function(v) db.priceCrafted = v PricesChanged() O:Refresh() end,
        L["A reagent one of your recipes makes, like Bolt of Silk Cloth, is priced at what its own reagents cost when that is cheaper than buying it. Off: vendor and auction prices only."])
    -- Does nothing while crafting costs are off, so it is shown unticked and grayed then; its own setting is kept.
    local alts = AddonCheck(page, L["Include Recipes Your Other Characters Know"], a.loaded(),
        function() return db.priceCrafted and db.priceCraftedAlts end, function(v) db.priceCraftedAlts = v PricesChanged() end,
        L["A reagent is also priced at its crafting cost when one of your other characters knows the recipe, not just this character, for example a Bolt of Silk Cloth your tailor alt could make from cloth you buy. A character counts once you've logged in on them with ProfessionsForever, unless it is switched off under Alt Inventory or is of the other faction. Needs Price Crafted Reagents by Crafting Cost."])
    O.AddRefresher(function()
        local active = a.loaded() and db.priceCrafted and true or false
        alts:SetEnabled(active)
        alts.label:SetAlpha(active and 1 or 0.4)
    end)
    AddonCheck(page, L["Show How Old Auction Prices Are"], a.loaded(),
        function() return db.priceAge end, function(v) db.priceAge = v FP:Changed("prices") O:Refresh() end,
        L["\"Auction Scan: 2h Ago\" in the shopping list, Crates and Writs, Disenchanting Mode and the recipe panel's cost and profit tooltips, from Auctionator's last full scan. A single price Auctionator last saw too long ago is marked \"(3 Days Old)\"."])
    local stale = O.Slider(page, L["Prices Are Old After"], 1, 168, 1,
        function() return db.priceStaleHours end, function(v)
            db.priceStaleHours = v
            FP:Changed("prices")
        end, function(v) return FP.Cooldowns.Format(v * 3600) end)
    UI:Tooltip(stale, L["The scan's age turns red once it is older than this, and single prices older than this are marked. A single price's age is known in whole days."])
    O.AddRefresher(function()
        local active = a.loaded() and db.priceAge and true or false
        stale:SetEnabled(active)
        stale.label:SetAlpha(active and 1 or 0.4)
    end)
    -- Auctionator's own: grayed out without it, whichever source the prices come from.
    local auctionator = Loaded("Auctionator")
    O.Section(page, "Auctionator")
    AddonCheck(page, L["Keep Auctionator's Shopping List in Sync"], auctionator,
        function() return db.syncAuctionator end, function(v) db.syncAuctionator = v FP:Changed("shop") end,
        L["Auctionator's shopping list named ProfessionsForever always holds what is still to buy, with the amounts, and updates as you queue, craft and buy. Off: the list in Auctionator is left as it is."])
    AddonCheck(page, L["Show the Auctionator Search Button"], auctionator,
        function() return db.ahSearchButton end, function(v) db.ahSearchButton = v UI:UpdateSearchButton() end,
        L["While the auction house is open, a Search button in the recipe panel searches Auctionator's Shopping tab for what the recipe makes and each of its reagents."])
    AddonCheck(page, L["Skip Disenchant Tooltips When Auctionator Shows Its Own"], auctionator,
        function() return db.deTooltipAuctionator end, function(v) db.deTooltipAuctionator = v end,
        L["While Auctionator's \"Disenchant prices\" tooltip setting is on, ProfessionsForever leaves its disenchant lines off item tooltips, so they aren't shown twice. Off: both are shown."])
    -- Last on the page, as its length changes with the setup.
    local status = UI:Text(page, -1)
    status:SetPoint("TOPLEFT", page, "TOPLEFT", 8, page.y - 4)
    status:SetPoint("RIGHT", page, "RIGHT", 0, 0)
    status:SetJustifyH("LEFT")
    O.AddRefresher(function()
        local text, ok = FP.Prices:SourceStatus()
        status:SetText(text)
        if ok then status:SetTextColor(0.8, 0.8, 0.8) else status:SetTextColor(1, 0.6, 0.2) end
    end)
end

function O.ResetIntPrices()
    O.ResetKeys("useAuctionator", "priceSource", "priceAge", "priceStaleHours", "priceCrafted", "priceCraftedAlts",
        "syncAuctionator", "deTooltipAuctionator", "ahSearchButton")
    PricesChanged()
    FP:Changed("shop")
    UI:UpdateSearchButton()
end

-- Nothing to switch: with it loaded, the neutral prices are read from it (Core/NeutralPrices.lua).
local BLACKWATER_URL = "https://www.curseforge.com/wow/addons/blackwater-forever"
function O.BuildIntBlackwater(page)
    local a = ByKey("int_blackwater")
    Header(page, a)
    local note = UI:Text(page, 0)
    note:SetPoint("TOPLEFT", page, "TOPLEFT", 8, page.y)
    note:SetPoint("RIGHT", page, "RIGHT", 0, 0)
    note:SetJustifyH("LEFT")
    note:SetTextColor(0.8, 0.8, 0.8)
    note:SetText(L["With Blackwater Forever, the Neutral Auction Price is the one it keeps, and the Home and Neutral Auction Price lines are left off item tooltips while Auctionator's own lines show both. There is nothing to set here."])
    page.y = page.y - math.ceil(note:GetStringHeight()) - 14
    -- Where to get it: a box the address can be copied from, as on the About page.
    local label = UI:Text(page, 0)
    label:SetPoint("TOPLEFT", page, "TOPLEFT", 8, page.y)
    label:SetText(L["Install Blackwater Forever"])
    local link = O.LinkBox(page, BLACKWATER_URL, 380)
    link:SetPoint("TOPLEFT", label, "BOTTOMLEFT", 4, -6)
    local needs = UI:Text(page, -1)
    needs:SetPoint("TOPLEFT", link, "BOTTOMLEFT", -4, -8)
    needs:SetPoint("RIGHT", page, "RIGHT", 0, 0)
    needs:SetJustifyH("LEFT")
    needs:SetTextColor(1, 0.6, 0.2)
    needs:SetText(L["Blackwater Forever needs Auctionator. It doesn't work with Advanced Market Tool."])
    page.y = page.y - math.ceil(label:GetStringHeight()) - 6 - 20 - 8 - math.ceil(needs:GetStringHeight()) - 8
end

function O.BuildIntWaypoints(page)
    local db, a = FP.db, ByKey("int_waypoints")
    Header(page, a)
    local nav = O.DropList(page, L["Navigator"], function()
        for _, n in ipairs(FP.Waypoint.NAVIGATORS) do
            if n.key == db.navigator then return n.name end
        end
        return L["Automatic"]
    end, function()
        local items = { { text = L["Automatic"], checked = db.navigator == "auto", onSelect = function()
            db.navigator = "auto"
            O:Refresh()
        end } }
        for _, n in ipairs(FP.Waypoint.NAVIGATORS) do
            items[#items + 1] = { text = n.name, checked = db.navigator == n.key, onSelect = function()
                db.navigator = n.key
                O:Refresh()
            end }
        end
        return items
    end)
    UI:Tooltip(nav, L["Which addon ProfessionsForever's waypoints go to. Automatic uses the first of Polestar (while its own setting for other addons' waypoints is on), Shortest Path Forever, WaypointUI and TomTom that can take them."])
    AddonCheck(page, L["Print Multi-Step Polestar Routes to Chat"], _G.Polestar ~= nil,
        function() return db.printRoutes end, function(v) db.printRoutes = v end,
        L["When ProfessionsForever sets a waypoint and Polestar's route there has more than one step (a flight, a boat, the Hearthstone), the steps are printed to chat."])
    AddonCheck(page, L["Waypoint to the Trainer When Queuing a Route Step"], true,
        function() return db.guideTrainerWaypoint end, function(v) db.guideTrainerWaypoint = v end,
        L["When you queue a Skill Up Route step whose recipe you still have to learn from a trainer, and your skill is high enough to learn it, the waypoint is set to the nearest trainer who teaches it. Off: right-click the step for the waypoint."])
    -- Last on the page, as its length changes with the setup.
    local status = UI:Text(page, -1)
    status:SetPoint("TOPLEFT", page, "TOPLEFT", 8, page.y - 4)
    status:SetPoint("RIGHT", page, "RIGHT", 0, 0)
    status:SetJustifyH("LEFT")
    O.AddRefresher(function()
        local text, ok = FP.Waypoint:NavigatorStatus()
        status:SetText(text)
        if ok then status:SetTextColor(0.8, 0.8, 0.8) else status:SetTextColor(1, 0.6, 0.2) end
    end)
end

function O.ResetIntWaypoints() O.ResetKeys("navigator", "printRoutes", "guideTrainerWaypoint") end

function O.BuildIntQuestie(page)
    local db, a = FP.db, ByKey("int_questie")
    Header(page, a)
    AddonCheck(page, L["Use Questie's NPC Database"], a.loaded(),
        function() return db.useQuestie end, function(v) db.useQuestie = v end,
        L["Questie's NPC database for vendor waypoints. Off: only the NPCs that ship with ProfessionsForever and the ones you have opened are used."])
end

function O.ResetIntQuestie() O.ResetKeys("useQuestie") end

function O.BuildIntSyndicator(page)
    local db, a = FP.db, ByKey("int_syndicator")
    Header(page, a)
    AddonCheck(page, L["Use Syndicator's Inventory Data"], a.loaded(),
        function() return db.useSyndicator end, function(v) db.useSyndicator = v O:Refresh() end,
        L["Your bank and your other characters' bags and bank, as Syndicator records them. Off: ProfessionsForever records each character itself when you log in on it. Takes a UI reload."])
    local reload = UI:Button(page, L["Reload UI"], 100, 22, function() ReloadUI() end)
    reload:SetPoint("RIGHT", page, "TOPRIGHT", 0, page.y + O.ROW_H / 2)
    O.AddRefresher(function()
        -- Shown while the switch differs from what this session read at login.
        reload:SetShown(a.loaded() and (db.useSyndicator and true or false) ~= FP.Alts:UsesSyndicator())
    end)
end

function O.ResetIntSyndicator() O.ResetKeys("useSyndicator") end


-- Nothing to switch: the skin is picked on the Appearance page, and docking beside its bank window just happens.
function O.BuildIntEllesmere(page)
    local a = ByKey("int_ellesmere")
    Header(page, a)
    local note = UI:Text(page, 0)
    note:SetPoint("TOPLEFT", page, "TOPLEFT", 8, page.y)
    note:SetPoint("RIGHT", page, "RIGHT", 0, 0)
    note:SetJustifyH("LEFT")
    note:SetTextColor(0.8, 0.8, 0.8)
    note:SetText(L["Pick the EllesmereUI skin on the Appearance page. With EllesmereUI's bags, the side windows dock beside its bank window while the main window is closed. There is nothing to set here."])
    page.y = page.y - math.ceil(note:GetStringHeight()) - 8
end
