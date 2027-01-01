--[[
ProfessionsForever - WoW: Forever (Interface 16001)

NOTES ON API USAGE
  * Recipes: C_TradeSkillUI.GetAllRecipeIDs / GetRecipeInfo / GetRecipeSchematic (modern; the
    Classic Era index-based TradeSkill functions are NOT used).
  * Reagents: only Enum.CraftingReagentType.Basic slots count, by their first item ID.
  * Bank: the client only knows bank contents while the bank is open, so the bank is scanned
    on open/change and cached per character in SavedVariables.
]]
local addonName, FP = ...
_G.ProfessionsForever = FP
FP.ICON = "Interface\\AddOns\\ProfessionsForever\\Media\\icon" -- keep in sync with IconTexture in the .toc
local L = FP.L

-- Color codes for text that is colored inside a longer line: ready or enough (green), running out or missing (red),
-- in the bank (cyan), and of no weight (gray). The first three are UI.STATUS_COLORS' full, missing and bank.
FP.CODE = { good = "|cff33e633", bad = "|cffe63333", bank = "|cff33cce6", dim = "|cff999999" }

function FP:Print(msg)
    print("|cff33bbffProfessionsForever|r: " .. tostring(msg))
end

-- An item's name, or "item:<id>" until the game has loaded it (GET_ITEM_INFO_RECEIVED then triggers a refresh).
-- GET_ITEM_INFO_RECEIVED can come before GetItemNameByID has the name, and asking again for an item the client thinks
-- it already has sends no second event, so a window could keep "item:<id>" until reopened. So the item's own load
-- callback redraws as well, once per item while it is waited for. The callback also runs for an item the server
-- doesn't have (seen 2026-12-04: what recipes left over from another game version make), so it only redraws when the
-- name has come; such an item stays waited for and is not asked for again.
local waiting = {}
function FP.ItemName(itemID)
    if FP.ItemHidden(itemID) then return L["Not Discovered Yet"] end
    local name = C_Item.GetItemNameByID(itemID) or C_Item.GetItemInfo(itemID)
    if name then return name end
    if not waiting[itemID] then
        waiting[itemID] = true
        Item:CreateFromItemID(itemID):ContinueOnItemLoad(function()
            if not C_Item.GetItemNameByID(itemID) then return end
            waiting[itemID] = nil
            FP:Changed("items")
        end)
    end
    return "item:" .. itemID
end

-- A recipe's icon: what it makes, or its own for one that makes no item (an enchant).
function FP.RecipeIcon(recipeID)
    local made = FP.RecipeOutputs[recipeID]
    return made and C_Item.GetItemIconByID(made) or C_Spell.GetSpellTexture(recipeID)
end

---------------------------------------------------------------------------
-- What the addon calculates from its data (the shopping list, what each queue needs, who sends what) is asked for
-- many times between two changes: by the footer, the quick buttons, the tracker, each reagent card. FP.dataVersion
-- counts the changes, and FP.Cached keeps a result for as long as the count stands. It goes up with every FP:Changed
-- (UI/Redraw.lua), every Planner:Invalidate, every game event the addon handles (bags, mail, casts: the game's own
-- state moved), and FP:Touch, for a change that redraws nothing by itself.
---------------------------------------------------------------------------
FP.dataVersion = 0

function FP:Touch() self.dataVersion = self.dataVersion + 1 end

-- A method that takes no arguments and returns up to three results, calculated again only after the data changed.
-- Treat what it returns as read-only: every caller gets the same tables.
function FP.Cached(compute)
    local at, a, b, c
    return function(self)
        local version = FP.dataVersion
        -- Stamped with the count from before: a change made while calculating it counts as after it.
        if at ~= version then
            a, b, c = compute(self)
            at = version
        end
        return a, b, c
    end
end

---------------------------------------------------------------------------
-- Events (handlers run under xpcall so one error never breaks the others)
---------------------------------------------------------------------------
local frame = CreateFrame("Frame")
local handlers = {} -- [event] = { { fn, unit }, ... } in the order registered; `unit` on the list is what the frame asked for
-- Events that say nothing about the data: they come often (every addon's messages) and would only empty FP.Cached.
local NO_DATA = { CHAT_MSG_ADDON = true, MODIFIER_STATE_CHANGED = true, UPDATE_BINDINGS = true, GROUP_ROSTER_UPDATE = true }
frame:SetScript("OnEvent", function(_, event, ...)
    local data = not NO_DATA[event]
    if data then FP:Touch() end
    for _, h in ipairs(handlers[event]) do
        if not h.unit or h.unit == ... then xpcall(h.fn, geterrorhandler(), FP, ...) end
    end
    if data then FP:Touch() end -- and after: a handler may have changed what an earlier one already asked for
end)

--@debug@
FP.debugHandlers = handlers -- for /pf debug mem (Core/Debug.lua), which measures what each handler allocates
--@end-debug@

-- Any file may add a handler for an event; they are called as fn(FP, ...) in the order they registered, which is
-- the .toc's load order, so a later file can rely on what an earlier one's handler set. `unit` (optional) limits a
-- unit event to that unit.
function FP:RegisterEvent(name, fn, unit)
    local list = handlers[name]
    if not list then
        list = { unit = unit }
        handlers[name] = list
        if unit then frame:RegisterUnitEvent(name, unit) else frame:RegisterEvent(name) end
    elseif list.unit ~= unit then
        -- Handlers that want different units: take the event for every unit; each keeps its own filter.
        list.unit = nil
        frame:RegisterEvent(name)
    end
    list[#list + 1] = { fn = fn, unit = unit }
end

---------------------------------------------------------------------------
-- Settings
---------------------------------------------------------------------------
-- Recipe-list filter presets; used for first run and by the filter reset button.
-- matsFilter: any | ready | main | some; knownFilter: learned | all | unlearned; skillFilter: any | can | high.
FP.filterDefaults = { matsFilter = "any", knownFilter = "learned", skillFilter = "any", favoritesOnly = false }
-- Disenchanting Mode's Filters menu (UI/DisenchantList.lua): other characters' gear, bank items, each quality, equipment
-- set pieces, and only items worth more disenchanted. Its reset button puts these back.
FP.deFilterDefaults = { deShowOthers = true, deShowBank = true, deShowMail = true, deShowUncommon = true, deShowRare = true, deShowEpic = true,
    deHideSets = false, deWorthOnly = false }

local defaults = {
    scale = 1, width = 920, height = 640, locked = false,
    point = "TOPLEFT", relPoint = "TOPLEFT", x = 16, y = -104, -- where Blizzard's left-side windows open
    skin = "forever", font = "Fonts\\FRIZQT__.TTF", fontSize = 12, opacity = 0.96,
    recipeDensity = "normal",
    sidePanels = {}, -- ["queue" | "transfer" | "shop" | "cooldowns"] = { point, relPoint, x, y } for panels pinned to a screen position
    -- minimized: { panels = what UI:StowSidePanels returned } while the main window is minimized (UI/Minimize.lua)
    minimizedBar = false, -- a small bar stands in for the minimized window
    dismissCloses = false, -- Escape, the key, /pf and the minimap and micro buttons close the window instead of minimizing it
    reopenAfterCombat = false, -- a window that combat minimized comes back when the fight ends
    -- minimizedBarPos: { x, y } of that bar's top left corner once it has been dragged
    altMode = "include", -- other characters' materials: never | show | include (in planning)
    characters = {}, -- [name-realm] = cached bags and bank of each character, see AltInventory.lua
    skipImport = {}, -- [name-realm] = true for Syndicator characters removed from that cache
    linkedAccounts = {}, -- [account id] = your other WoW accounts linked to this one, see AccountLink.lua
    transfers = {}, -- [crafter name-realm] = what each alt should send it, see Outgoing.lua
    professionData = {}, -- [skill line] = a profession's category tree, see AltProfessions.lua
    sortKey = "name", sortDesc = false,
    hideCategories = false, -- the recipe list without its category headers
    lastRecipe = {}, -- [skill line ID] = the recipe last clicked in that profession
    descLines = {}, -- [recipeID] = the lines its description took when last shown, unless two (UI/ReagentCards.lua)
    collapsedCategories = {}, -- [categoryID] = true for recipe-list categories the user collapsed
    trackShopping = false, -- show the shopping list tracker on screen
    replaceDefault = true, shoppingScope = "account", -- one shopping list shared by all your characters (or "char")
    ahShopping = "always", -- open the shopping list beside the auction house: "always" (anything on it), "buy" (something to buy) or "never"
    confirmVendorBuy = true, -- the Buy List button on a vendor asks first
    queueStopRefused = false, -- the client build on which stopping a batch part way was refused (Core/QueueRunner.lua): not tried again on it
    guideGoal = "cheapest", -- the Skill Up Route's goal: "cheapest" (the least spent at your prices), "profit" (the most left after selling what you make) or "crafts" (the fewest crafts)
    guideCurrent = {}, -- [character key] = { [skill line] = recipe spell ID }: the recipe of the Skill Up Route step that character is partway through
    guidePlans = {}, -- [character key] = { [skill line] = { goal, from, time, steps } }: the Skill Up Route kept once acted on (Core/Guide.lua)
    guideSkipped = {}, -- [character key] = { [recipe spell ID] = true }: recipes skipped in that character's Skill Up Route
    guideAdded = {}, -- [character key] = { [recipe spell ID] = crafts still to make }: crafts added to that character's Skill Up Route
    guideShowSkipped = false, -- the Skill Up Route lists the skipped recipes at its end, so they can be put back
    ownedFree = false, -- costs count only the materials still missing: what you hold is free, not priced at what it would sell for
    trainerRecipes = {}, -- [recipe spell ID] = "npcId,npcId" of the trainers seen teaching it
    trainerLearn = {}, -- [recipe spell ID] = { skill, cost in copper } a trainer's window asked for it: the trainer's own price, with { ..., what you were charged, your standing } after it when you had a reputation discount
    trainerRanks = {}, -- [skill line] = { [cap] = cost in copper } a trainer's window asked for the rank giving that cap: the trainer's own price
    questRecipes = {}, -- [recipe spell ID] = "questId,questId" of the quests seen giving it when handed in (Waypoints/WaypointRecord.lua)
    trainerNot = {}, -- [recipe spell ID] = "npcId,npcId" of the trainers the data names for it whose full list lacked it
    hiddenItems = {}, -- [item ID] = true for items the server has no item for: not found by any player yet (FP.ItemHidden)
    trainers = {}, -- [npc id] = { npc, sub, uiMap, x, y, zone, skill, alliance, horde, full (its whole list was seen), topRank, topKnown (Waypoints/WaypointTrainers.lua) } for trainers you've opened
    bankers = {}, -- same shape, for bankers whose window you've opened
    vendors = {}, -- same shape plus items = ",itemID,itemID," (their stock, recipe items included), full / partial (seen unfiltered / only filtered), fullPrices and absent (WaypointVendors.lua), for merchants you've opened
    vendorOdd = {}, -- ["npc ID:item ID"] = "copper charged:stack:Bartering points:standing:build", a vendor price seen with both discounts on that how they are taken to combine doesn't explain (WaypointVendors.lua)
    vendorVisits = {}, -- ["npc ID character standing Bartering points"] = { npc, name, character, seen, reaction, bartering, factions, prices }: what a vendor with no known reputation showed a character (W.LogVendorVisit, WaypointVendors.lua)
    minimap = { hide = false, angle = 215 },
    quickButtons = false, -- show the movable bar of buttons that open the queue, shopping list, transfer planner and cooldowns
    quickButtonsLocked = false,
    quickProfessions = true, -- a quick button for each profession with a crafting window
    quickOverview = true, -- a quick button opening the main window on its Overview
    quickSettings = false, -- a quick button opening the options
    quickCamp = true, -- the Camp quick button
    quickSearch = true, -- the Recipe Search quick button (its key works either way)
    quickScout = false, -- the Recipe Scout quick button (its key works either way)
    quickOrders = true, -- the Crates and Writs quick button
    quickDisenchant = true, -- the Disenchanting Mode quick button (where it applies: an enchanter, or one to send to)
    quickHeader = true, -- the addon name above the quick buttons
    quickLayout = "columns", -- columns | rows: which the quick buttons keep fixed while they grow the other way
    quickColumns = 6, -- fixed columns: quick buttons per row; more rows are added as needed
    quickRows = 1, -- fixed rows: quick buttons per column; more columns are added as needed
    quickGrowX = "right", -- right | left: the side the quick buttons grow toward from the handle
    quickGrowY = "down", -- down | up: the way the quick buttons grow from the handle (Grow From sets both)
    quickShowKeys = true, -- each quick button's key binding in its top left corner
    cooldownNotice = true, -- at login, name the characters with a recipe cooldown ready
    versionNotice = true, -- at login, print the addon version (Core/VersionCheck.lua)
    updateNotice = true, -- say so when another player has a newer version
    bankPrompt = true, -- open the transfer planner at the bank when the queue needs something from it
    mailPrompt = true, -- open the transfer planner at a mailbox when this character has something to send or collect
    zoneRecipes = true, -- entering a zone opens the window of recipes to learn there (Core/ZoneRecipes.lua)
    zonePinned = false, -- that window stays open and follows you from zone to zone; its place is db.zonePos
    zoneVendors = true, -- that window lists vendors' recipes,
    zoneLimited = true, -- vendors' recipes in a limited supply,
    zoneTrainers = true, -- trainers' recipes,
    zoneQuests = true, -- quest rewards,
    zoneShowIgnored = false, -- list the recipes ignored in the zone (chardb.zoneIgnored[uiMap][recipe])
    zoneDropScope = "zone", -- the recipes creatures drop and objects hold in the zone: "all", "zone" (not the ones that also drop in other zones) or "none"
    zoneCreatureTips = true, -- a creature's tooltip names the unlearned recipes it drops, as zoneDropScope lists them
    zoneHeld = true, -- and recipes whose item the character already holds
    showIgnoredCooldowns = false, -- list the cooldowns turned off in the Cooldowns window
    hideSkillUpsAtMax = false, -- a profession at 300 shows no skill up colors, chances or counts
    animatedSkillBars = true, -- the skill bar at the top of the window and on the Overview's cards has the game's animated profession fill
    showSkillChance = true, -- the skill up chance beside each learned recipe in the list
    listShows = "craftable", -- at the right of each recipe in the list: "craftable" (how many), "cost" (of one craft) or "profit" (the View menu)
    foreverIcon = true, -- the infinity on a recipe new or changed in Forever, in the list and the detail panel
    fishEquipPole = true, -- One-Click Fishing equips the best fishing pole in the bags first (Core/Fishing.lua)
    fishApplyLure = true, -- One-Click Fishing puts the best lure in the bags on the pole first
    fishLureSkipKey = "none", -- held with the Fishing Key, the press leaves the lure off: none | shift | ctrl | alt
    fishLoud = true, -- sound effects louder while the line is out
    fishVolume = 100, -- the sound effects volume then, in percent
    fishMuteMusic = false, -- music and ambience off while the line is out
    fishBackground = false, -- sound on while the game is in the background, while the line is out
    fishCVars = {}, -- [CVar] = the player's own value, while fishing has it changed (Core/Fishing.lua)
    fishSwapMount = true, -- swap the gear One-Click Fishing replaced back on when you mount
    fishSwapIdle = true, -- ... when you haven't fished for fishSwapSeconds
    fishSwapSeconds = 120,
    fishSwapCombat = true, -- ... when combat ends
    -- Integrations: each is used only when its addon is loaded and its switch here is on.
    guideTrainerWaypoint = true, -- queuing a Skill Up Route step whose recipe a trainer teaches now sets the waypoint to the trainer
    navigator = "auto", -- where waypoints go: "auto" (the first usable of W.NAVIGATORS) or one of those (Waypoints/Waypoint.lua)
    printRoutes = true, -- print Polestar's route to a ProfessionsForever waypoint when it has more than one step
    useAuctionator = true, -- Use Auction Prices: prices for profit, costs and the shopping list, from priceSource
    priceSource = "auto", -- where prices come from: "auto" (the first usable of Prices.SOURCES) or one of those (Core/Prices.lua)
    syncAuctionator = true, -- keep Auctionator's "ProfessionsForever" shopping list the same as what is still to buy
    priceAge = true, -- how old the auction prices are: the last full scan's age, and a note on a price a day or more old
    priceStaleHours = 24, -- hours after which a scan or a price counts as old
    leatherChainDepth = 1, -- leather conversions in a row the queue adds for a recipe short of leather (Core/Chain.lua)
    queueBuyCheaper = true, -- a reagent the queue could craft is left to the shopping list when buying it is cheaper (Core/Chain.lua)
    queueHeldFree = true, -- ... with the materials you hold counted as free; off: at what they would cost to buy
    priceCrafted = true, -- a reagent you can craft is priced at its crafting cost when that is cheapest (Core/Prices.lua)
    priceCraftedAlts = false, -- ... counting recipes your other characters know too
    useQuestie = true, -- Questie's NPC database for vendor waypoints
    useSyndicator = true, -- Syndicator's bank and other characters' inventory (read at login)
    -- New names in 0.11.0: until then these two switches were for SkillUp Forever's route (footerSkillUp,
    -- quickSkillUp), which many had turned off; the addon's own route starts shown for everyone.
    footerGuide = true, -- the Skill Up Route cell in the footer
    ahSearchButton = true, -- the recipe panel's Search button while the auction house is open, with Auctionator
    footerOrders = true, -- the Crates and Writs cell in the footer
    footerCamp = true, -- the Camp cell in the footer
    quickGuide = true, -- the Skill Up Route button on the quick buttons
    deSort = "name", -- Disenchanting Mode's list order: name | level | quality | value
    deSortDesc = false, -- Disenchanting Mode's list order reversed
    deDeposit = 24, -- listing hours whose deposit Sell It at Auction must beat the others by: 0 (not counted) | 2 | 8 | 24
    campCollapsed = { unknown = true }, -- [group] = true for Camp window groups collapsed: "ready", "craft", "alts", "unknown"
    deCollapsed = {}, -- [group] = true for Disenchanting Mode groups the user collapsed: "bags", "bank" or a character key
    -- Crates and Writs (Core/Orders.lua, Panels/Orders.lua)
    orderTab = "held", -- the list the window shows: held (what your characters hold) | crates | writs (worth buying)
    orderShowDelivered = false, -- list the writs this character has delivered (they can't be delivered again) in Held
    orderCollapsed = {}, -- [group] = true for its groups the user collapsed; a delivery zone's is "group:uiMap"
    orderZoneSort = "count", -- the order of the delivery zones writs are listed under: count | cost | rep | name, or none for no zones
    cratePay = {}, -- [Sealed crate item ID] = the least Merchant's Favor a hand-in of it has paid
    writCustomers = {}, -- [writ quest ID] = { name, uiMap, x, y } of the customer, where you handed one in
    writQty = {}, -- [writ quest ID] = how many of its item the writ asks for, as the game said
    -- Tooltips (Tooltips/): the lines the addon adds to item tooltips and to its own windows' item tooltips.
    tipDetailKey = "shift", -- the key that shows the detail (queued recipes, every disenchant result): shift | ctrl | alt
    tipGroup = "box", -- how the addon's lines are set apart under its name: "box", "rule", "inset" or "off"
    tipIndent = 3, -- spaces each level of detail is indented by
    -- The layouts the player changed, by kind of tooltip (Tooltips/Lines.lua has the kinds and their defaults):
    -- [kind] = the parts in order, top to bottom, "_" a blank line. A kind not here goes by its default.
    tipLayouts = {},
    tipTrackedReagents = false, -- "Used in" marks professions whose queued recipes use the item (an older version named the key)
    tipObjectiveReagents = false, -- and those whose tracked recipes use it
    tipFavoriteReagents = false, -- and those with a favorite recipe that uses it
    queueTooltipGroup = true, -- the recipes under a header per character; off: one list, alts' names after theirs
    queueTooltipCrafts = true, -- "x40" after each recipe
    altTipBank = true, -- "(26 bank)" on it
    altTipSend = true, -- "Send 42" on it
    tipAuctionDefer = true, -- leave the "Auction Price" line off while Auctionator shows its own
    tipHintsFull = false, -- click hints on a line per action; off: all on one line
    tipVendor = true, -- "Sold by" and the right-click waypoint hint
    tipLearnedSource = false, -- where a learned recipe came from, in the recipe list and the detail panel
    tipRecipePlace = "row", -- the recipe list's tooltip: row (right of the row) | beside (outside the window, level with the row) | corner (outside, level with the list's top row)
    tipRecipeSide = "left", -- the side of the window it is docked on, unless "row": left | right
    tipRecipeShow = "always", -- always | shift (only while the detail key is held)
    deTooltipNeeds = "any", -- who must know Enchanting for it to show: none | any (character) | self
    deTooltipVerdict = true, -- lead with the best choice: disenchant, vendor or auction
    deTooltipBoundSelf = true, -- leave it off soulbound gear unless this character knows Enchanting
    deRecord = true, -- record what each disenchant gives, in deObserved
    deBanner = true, -- after a disenchant, a banner with what it gave and what that is worth (UI/DisenchantBanner.lua)
    -- deBannerPos: { point, relPoint, x, y } once that banner has been dragged
    deShowObserved = true, -- show your observed disenchant rates next to the expected ones
    deObserved = {}, -- what your disenchants gave, see Core/DisenchantRecord.lua
    deLog = {}, -- every disenchant in order, see Core/DisenchantRecord.lua
    writsDone = {}, -- the writs each character has delivered, for good: [character key] = { [quest ID] = true } (Core/Orders.lua)
    deTooltipAuctionator = true, -- leave it out while Auctionator shows its own disenchant prices
    shopping = {}, -- the shared list from before it was per faction, moved into shoppingFaction at login (Core/Shopping.lua)
    neutralPrices = {}, -- home and neutral auction prices kept apart (Core/NeutralPrices.lua)
    shoppingFaction = {}, -- the shared shopping list, one per faction: [faction] = { [itemID] = needed }
    shoppingOwners = {}, -- who added what to it by hand: [faction] = { [itemID] = { [character key] = quantity } }
}
FP.defaults = defaults

-- Options saved without a default (nil until the user sets one), which a reset clears: the accent color picked over
-- the skin's own, and where the shopping tracker and the quick buttons were dragged to. One more key has no default
-- and is not an option: euiAdopted, set once EllesmereUI's look has been adopted, so a reset leaves it.
local NO_DEFAULT = { "accent", "trackerPos", "launcherPos", "mainEnchanter" } -- mainEnchanter: nil is Automatic

-- Saved data rather than options, so a reset leaves it alone.
local DATA_KEYS = { guideAdded = true, guideCurrent = true, guidePlans = true, trainerRecipes = true, trainerLearn = true, trainerRanks = true, trainerNot = true, questRecipes = true, trainers = true, hiddenItems = true, bankers = true, vendors = true, vendorOdd = true, vendorVisits = true, shopping = true, shoppingFaction = true, neutralPrices = true, characters = true, skipImport = true, linkedAccounts = true, transfers = true, professionData = true, deObserved = true, deLog = true, writsDone = true, fishCVars = true, cratePay = true, writCustomers = true, writQty = true }

local function Merge(dst, src)
    for k, v in pairs(src) do
        if type(v) == "table" then
            if type(dst[k]) ~= "table" then dst[k] = {} end
            Merge(dst[k], v)
        elseif dst[k] == nil then
            dst[k] = v
        end
    end
end

function FP:LoadSettings()
    FP.freshInstall = ProfessionsForeverDB == nil -- no saved settings yet: What's New stays quiet (UI/WhatsNew.lua)
    ProfessionsForeverDB = ProfessionsForeverDB or {}
    ProfessionsForeverCharDB = ProfessionsForeverCharDB or {}
    -- Animated Skill Bars came in 0.11.0, on for new installs only: an install from before keeps its plain bars.
    if not FP.freshInstall and ProfessionsForeverDB.animatedSkillBars == nil then ProfessionsForeverDB.animatedSkillBars = false end
    Merge(ProfessionsForeverDB, FP.filterDefaults)
    Merge(ProfessionsForeverDB, FP.deFilterDefaults)
    Merge(ProfessionsForeverDB, defaults)
    -- quickProfHidden: [skillLine] = true for a profession with no quick button here. vendorHonored: [npc ID] = true
    -- for a vendor of no known reputation that gave this character the Honored discount (WaypointVendors.lua).
    Merge(ProfessionsForeverCharDB, { shopping = {}, makes = {}, fishSaved = {}, fishWeapons = {}, zoneIgnored = {},
        quickProfHidden = {}, vendorHonored = {} })
    ProfessionsForeverCharDB.writsDone = nil -- from when a writ could be delivered every day: the times they reset
    -- Before 0.14.0 a vendor's prices were kept as the character paid them, discounts and all (prices); the vendor's
    -- full prices are kept now (fullPrices), and what discount an old one had in it is not known.
    for _, vendor in pairs(ProfessionsForeverDB.vendors) do vendor.prices = nil end
    self.db, self.chardb = ProfessionsForeverDB, ProfessionsForeverCharDB
end

-- Puts every option back to its default and applies it. Learned trainers, bankers and the shopping list stay.
function FP:ResetOptions()
    local db = self.db
    local replaced = db.replaceDefault
    for k in pairs(defaults) do
        if not DATA_KEYS[k] then db[k] = nil end
    end
    for k in pairs(FP.filterDefaults) do db[k] = nil end
    for k in pairs(FP.deFilterDefaults) do db[k] = nil end
    for _, k in ipairs(NO_DEFAULT) do db[k] = nil end
    self:Touch()
    Merge(db, FP.filterDefaults)
    Merge(db, FP.deFilterDefaults)
    Merge(db, defaults)

    local UI = self.UI
    UI:ResetWindow()
    UI:ApplyLock()
    UI:ApplySkin()
    UI:LayoutFooter()
    self.Minimap:Position()
    self.Minimap:Update()
    self.Launcher:Update()
    if self.Launcher.bar then self.Launcher:Place() end
    self:UpdateBindings()
    if replaced ~= db.replaceDefault then self:Print(L["Changing this needs a UI reload to take full effect."]) end

    local shop = self.Shop
    if shop.tracker then shop:PlaceTracker() end
    shop:UpdateTracker()
    if shop.frame and shop.frame:IsShown() then shop:Update() end
    UI:ReflowSidePanels()
    self:RefreshPlanning()
    self.Options:Refresh()
    self:Print(L["Options reset to defaults."])
end

---------------------------------------------------------------------------
-- Event handlers
---------------------------------------------------------------------------
local function Refresh(self) self.UI:QueueRefresh() end
local function Reload(self)
    self.Recipes:Reload()
    self.Chain:Record()
    self.AltProfs:RecordOpen()
    self.Cooldowns:Scan()
    self.UI:QueueRefresh()
end

-- Startup
FP:RegisterEvent("ADDON_LOADED", function(self, name)
    if name == addonName then
        self:LoadSettings()
    elseif name == "Blizzard_Professions" and not InCombatLockdown() then -- else the next TRADE_SKILL_SHOW out of combat hides it
        self:SuppressBlizzard()
    end
end)

FP:RegisterEvent("PLAYER_LOGIN", function(self)
    self.Outgoing:MoveOldTransfers()
    self.Waypoint:MoveOldRecordings()
    self.Waypoint:MoveSkillNames()
    self.Waypoint:DropRankLists()
    self.Shop:MoveOldQueueShare()
    self.Shop:MoveToAccountList() -- after it: that one works on the list as it was
    self.Alts:Init()
    self.Link:Init()
    self.Queue:OnLogin()
    self.AltProfs:RecordRanks()
    self.Known:Snapshot()
    self.Options:Init()
    self.Minimap:Init()
    self.Launcher:Update()
    if self.db.minimized then self.UI:ShowMinimizedBar() end -- minimized at the last logout or reload
    self:UpdateBindings()
    self:HookProfessionButtons()
    self.Shop:UpdateTracker()
    C_Timer.After(3, function() self:HookProfessionButtons() end) -- some UI loads after login
    C_Timer.After(4, function() self.Cooldowns:Probe() end)
    C_Timer.After(6, function() self.Outgoing:Announce() end) -- it waits for the names of what it lists
    C_Timer.After(8, function() self.Cooldowns:Announce() end)
end)

FP:RegisterEvent("UPDATE_BINDINGS", function(self) self:UpdateBindings() end)

-- Trade skill
-- The professions the character has, as one string, to tell a learned or dropped profession from a skill up.
local function ProfessionSet(self)
    local lines = {}
    for i, p in ipairs(self:GetProfessions()) do lines[i] = p.skillLine end
    return table.concat(lines, ",")
end
-- Reads the character's professions again and saves them. Only on SKILL_LINES_CHANGED: 0.14.0 also did it when a
-- profession window opened or closed and when the trade skill data source changed, and every logout then saved an
-- empty list (seen 2026-12-26).
local function RereadProfessions(self)
    local before = ProfessionSet(self)
    self:ForgetProfessions()
    -- An unlearned profession takes its recipes with it; a skill up changes none (NEW_RECIPE_LEARNED covers learning).
    if ProfessionSet(self) ~= before then self.Known:Snapshot() end
    self.AltProfs:RecordRanks()
end

FP:RegisterEvent("TRADE_SKILL_SHOW", function(self)
    -- Disenchanting Mode lives in this window, so opening Enchanting into it shows this window even when it doesn't replace Blizzard's.
    if not (self.db.replaceDefault or self.UI:DisenchantPending()) or InCombatLockdown() then return end
    self:SuppressBlizzard()
    C_Timer.After(0, function() self:SuppressBlizzard() end) -- frame may be created after this event
    self.AltProfs:Stop() -- one of your own professions opened
    self.UI:Show("recipes")
end)

FP:RegisterEvent("TRADE_SKILL_CLOSE", function(self) self.UI:OnTradeSkillClosed() end)
FP:RegisterEvent("TRADE_SKILL_LIST_UPDATE", Reload)
FP:RegisterEvent("TRADE_SKILL_DATA_SOURCE_CHANGED", function(self)
    self.UI:ResetCraftQty()
    Reload(self)
end)
FP:RegisterEvent("NEW_RECIPE_LEARNED", function(self)
    self.Known:Snapshot()
    Reload(self)
end)
FP:RegisterEvent("TRADE_SKILL_FAVORITES_CHANGED", Reload)
FP:RegisterEvent("SKILL_LINES_CHANGED", function(self) -- a profession learned, unlearned or skilled up
    RereadProfessions(self)
    self.Queue:Update() -- its skill ups follow the new rank
    Reload(self)
end)
FP:RegisterEvent("TRACKED_RECIPE_UPDATE", Refresh)

-- Bags and bank
FP:RegisterEvent("BAG_UPDATE_DELAYED", function(self)
    if self.Inv.bankOpen then self.Inv:ScanBank() end -- also catches bank tab/slot changes
    self.Inv:ScanBagGear()
    self.Alts:Flush()
    self.Planner:Invalidate()
    self:Changed("inventory")
end)
FP:RegisterEvent("BANKFRAME_OPENED", function(self)
    self.Inv.bankOpen = true
    self.Inv:ScanBank()
    self.Planner:Invalidate()
    self:Changed("inventory")
    self.Waypoint:RememberBanker()
    -- The slots may not be readable the instant the window opens, so the check waits a moment for the scan to settle.
    C_Timer.After(0.5, function()
        if not (self.Inv.bankOpen and self.db.bankPrompt) then return end
        self.Planner:Invalidate()
        self:Changed("inventory")
        if #self.Planner.BankNeeds(self.Queue:TransferNeeds()) > 0 then self.UI:OpenSidePanelFor(self.Transfer, "bank") end
    end)
end)
FP:RegisterEvent("BANKFRAME_CLOSED", function(self)
    self.Inv.bankOpen = false
    self.UI:CloseSidePanelsOpenedBy("bank") -- the Transfer Planner, if the bank opened it
    self:Changed("inventory") -- the Transfer Planner's Withdraw button follows the bank
end)
FP:RegisterEvent("PLAYERBANKSLOTS_CHANGED", function(self)
    if self.Inv.bankOpen then self.Inv:ScanBank() self:Changed("inventory") end
end)
-- An item's name or icon arrived from the server: the windows showing items redraw. Once per item, and not for an
-- item the server doesn't have: a redraw asks again for every item still missing and the server answers again, so
-- redrawing on each answer (here or in FP.ItemName's callback) kept the main window redrawing every second for as
-- long as it was open (60 MB a minute, measured 2026-12-04).
local arrived = {}
FP:RegisterEvent("GET_ITEM_INFO_RECEIVED", function(self, itemID, success)
    self:ItemAnswered(itemID, success)
    if success == false or arrived[itemID] then return end
    arrived[itemID] = true
    self:Changed("items")
end)

---------------------------------------------------------------------------
-- Items nobody has found yet. Forever hides an item until a player has found it: the server answers that there is
-- no such item, and the game's own profession window shows "Retrieving item information" for it for good (the
-- owner, 2026-12-04; 256 of the recipes' items then). Such an item is remembered in FP.db.hiddenItems and shown as
-- "Not Discovered Yet"; the recipe that makes it stays listed, without sources or a waypoint, and out of the Skill Up
-- Route and Recipe Scout. Every login asks again, so an item found since comes back on its own.
---------------------------------------------------------------------------
function FP.ItemHidden(itemID)
    return FP.db.hiddenItems[itemID] or false
end

-- Whether what the recipe makes is such an item.
function FP.RecipeHidden(recipeID)
    local made = FP.RecipeOutputs[recipeID]
    return made ~= nil and FP.ItemHidden(made)
end

-- Whether the vendor is listed as not in Forever yet (FP.VendorsNotInGame, from tools/not_in_game.tsv) and this
-- account has not met it: one a character has opened is in the game, whatever the list says.
function FP.VendorNotInGame(npcId)
    return FP.VendorsNotInGame[npcId] ~= nil and FP.db.vendors[npcId] == nil
end

-- Whether only such vendors sell the recipe (FP.RecipesNotInGame). It is shown as "Not in Forever Yet" and stays
-- listed, without sources or a waypoint, and out of the Skill Up Route and Recipe Scout.
function FP.RecipeNotInGame(recipeID)
    local vendors = FP.RecipesNotInGame[recipeID]
    if not vendors then return false end
    for id in vendors:gmatch("%d+") do
        if not FP.VendorNotInGame(tonumber(id)) then return false end
    end
    return true
end

-- Whether only the other faction's races can learn the recipe (FP.RecipeFaction, from the game's race mask): the
-- Faction Banner is two recipes of one name, and the game lists both to every tailor. Such a recipe is left out of
-- the recipe lists, Recipe Search, the Skill Up Route and Recipe Scout. `flipped`: asked for a character of the
-- other faction than the one logged in.
local SIDES = { Alliance = "A", Horde = "H" }
function FP.RecipeOtherFaction(recipeID, flipped)
    local side = FP.RecipeFaction[recipeID]
    if not side then return false end
    return (side == SIDES[UnitFactionGroup("player")]) == (flipped or false)
end

-- The answers come in bursts: the windows and the route follow once they have settled.
local DISCOVERY_SETTLE = 2
local discoveryToken
function FP:ItemAnswered(itemID, success)
    if success == nil then return end
    local hidden = self.db.hiddenItems
    local now = not success or nil
    if hidden[itemID] == now then return end
    hidden[itemID] = now
    local token = {}
    discoveryToken = token
    C_Timer.After(DISCOVERY_SETTLE, function()
        if discoveryToken ~= token then return end
        self:Changed("discovery")
        self.ZoneRecipes:Refresh()
    end)
end

-- Asks the server for what every recipe makes, where the client has not loaded it: the ones it has no item for
-- answer no (GET_ITEM_INFO_RECEIVED), and the ones remembered as hidden answer yes once they are found.
local PROBE_DELAY = 5
FP:RegisterEvent("PLAYER_LOGIN", function()
    C_Timer.After(PROBE_DELAY, function()
        for _, itemID in pairs(FP.RecipeOutputs) do
            if not C_Item.GetItemNameByID(itemID) then C_Item.GetItemInfo(itemID) end
        end
    end)
end)
FP:RegisterEvent("PLAYER_EQUIPMENT_CHANGED", Refresh) -- worn tools count toward a recipe's requirements

-- Crafting and combat
-- Crafting consumes reagents; bag counts can lag the cast, so refresh again shortly after.
local function LateRefresh() FP.UI:QueueRefresh() end
FP:RegisterEvent("UNIT_SPELLCAST_SUCCEEDED", function(self, _, _, spellID)
    self.Cooldowns:OnCast(spellID)
    self.UI:OnCraftCast(spellID)
    self.UI:QueueRefresh()
    C_Timer.After(0.6, LateRefresh)
end, "player")
FP:RegisterEvent("UPDATE_TRADESKILL_CAST_STOPPED", function(self) self.UI:EndCraftBatch() end)
FP:RegisterEvent("PLAYER_REGEN_DISABLED", function(self)
    self.UI:CloseSidePanels()
    Refresh(self)
end)
FP:RegisterEvent("PLAYER_REGEN_ENABLED", function(self)
    self.UI.RegisterPendingCombatClose()
    self.UI:AfterCombat()
    if self.bindingsPending then self:UpdateBindings() end
    self.UI:QueueRefresh()
end)
