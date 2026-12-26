local _, FP = ...

-- Developer diagnostics, run with /pf debug <name>. Never packaged: the .toc lists this file inside a
-- do-not-package block and .pkgmeta ignores it, so only deploy.sh installs carry it. Output is not localized.
local commands = FP.commands

---------------------------------------------------------------------------
-- /pf debug links: logs the events and calls around opening a profession, to see what a chat link does
---------------------------------------------------------------------------
local tracing, traceFrame

local function Trace(what)
    if not tracing then return end
    local pf = _G.ProfessionsFrame
    local linked, owner = FP:IsReadOnly()
    FP:Print(("%.2f %s | linked=%s %s ready=%s | pf shown=%s alpha=%s scale=%s | ours shown=%s"):format(
        GetTime() % 1000, what, tostring(linked), tostring(owner or ""), tostring(C_TradeSkillUI.IsTradeSkillReady()),
        tostring(pf and pf:IsShown()), tostring(pf and pf:GetAlpha()), tostring(pf and pf:GetScale()),
        tostring(FP.UI.frame and FP.UI.frame:IsShown())))
end

commands["debug links"] = function()
    tracing = not tracing
    if tracing and not traceFrame then
        traceFrame = CreateFrame("Frame")
        for _, e in ipairs({ "TRADE_SKILL_SHOW", "TRADE_SKILL_CLOSE", "TRADE_SKILL_LIST_UPDATE", "TRADE_SKILL_DATA_SOURCE_CHANGED", "ADDON_LOADED" }) do
            traceFrame:RegisterEvent(e)
        end
        traceFrame:SetScript("OnEvent", function(_, event, name)
            if event ~= "ADDON_LOADED" or (name and name:find("Profession")) then Trace(event .. " " .. tostring(name or "")) end
        end)
        for _, fn in ipairs({ "ProfessionsFrame_LoadUI", "ShowProfessionsFrame", "OpenProfessionUIToSkillLine" }) do
            if type(_G[fn]) == "function" then hooksecurefunc(fn, function() Trace(fn) end) end
        end
        hooksecurefunc("SetItemRef", function(link)
            if not tracing then return end
            Trace("SetItemRef " .. tostring(link))
            for _, delay in ipairs({ 1, 3, 6 }) do C_Timer.After(delay, function() Trace("after " .. delay .. "s") end) end
        end)
        hooksecurefunc("ShowUIPanel", function(frame) if frame == _G.ProfessionsFrame then Trace("ShowUIPanel(ProfessionsFrame)") end end)
        hooksecurefunc("HideUIPanel", function(frame) if frame == _G.ProfessionsFrame then Trace("HideUIPanel(ProfessionsFrame)") end end)
        hooksecurefunc(C_TradeSkillUI, "OpenTradeSkill", function(id) Trace("OpenTradeSkill " .. tostring(id)) end)
        hooksecurefunc(C_TradeSkillUI, "CloseTradeSkill", function() Trace("CloseTradeSkill") end)
    end
    FP:Print(tracing and "Link tracing on. Click a profession link and copy the lines." or "Link tracing off.")
end

---------------------------------------------------------------------------
-- /pf debug cooldowns: checks this client against the cooldown data: whether each listed recipe is known without its
-- profession open, and what the game returns for the open profession's learned recipes.
---------------------------------------------------------------------------
commands["debug cooldowns"] = function()
    local T, Data = C_TradeSkillUI, FP.CooldownData
    local rec = FP.Alts:Current()
    local mine = rec and rec.cooldowns or {}
    for id in pairs(Data) do
        local e = FP.Recipes.byID[id]
        local known = IsPlayerSpell and IsPlayerSpell(id)
        if known or (e and e.learned) or mine[id] then
            FP:Print(("data %d %s: IsPlayerSpell=%s, learned in open profession=%s, tracked=%s, readyAt=%s"):format(id,
                (C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(id)) or "?", tostring(known),
                tostring(e and e.learned), tostring(mine[id] ~= nil), tostring(mine[id] and mine[id].readyAt)))
        end
    end
    if not T.IsTradeSkillReady() then return FP:Print("Open a profession to also check its recipes.") end
    local scanned, viaRecipe, viaSpell = 0, 0, 0
    for _, e in ipairs(FP.Recipes.list) do
        if e.learned then
            scanned = scanned + 1
            local ok, cooldown, isDay, charges, maxCharges = pcall(T.GetRecipeCooldown, e.id)
            local info = C_Spell and C_Spell.GetSpellCooldown and C_Spell.GetSpellCooldown(e.id)
            local spellLeft = info and info.duration and info.duration > FP.Cooldowns.MIN_SPELL_COOLDOWN
            if ok and cooldown then viaRecipe = viaRecipe + 1 end
            if spellLeft then viaSpell = viaSpell + 1 end
            if ((ok and cooldown) or spellLeft) and not Data[e.id] then
                FP:Print(("not in the data: %s (%d): recipe cooldown=%s day=%s charges=%s/%s, spell duration=%s"):format(e.name, e.id,
                    tostring(cooldown), tostring(isDay), tostring(charges), tostring(maxCharges), tostring(info and info.duration)))
            end
        end
    end
    FP:Print(("cooldowns: %d learned recipes, %d with a recipe cooldown, %d with a spell cooldown"):format(scanned, viaRecipe, viaSpell))
end

---------------------------------------------------------------------------
-- /pf debug tools: prints what the client reports for the selected recipe, to adjust the lookup if nothing shows up.
---------------------------------------------------------------------------
commands["debug tools"] = function()
    local id = FP.selected
    if not id then return FP:Print("Select a recipe first.") end
    local fn = C_TradeSkillUI and C_TradeSkillUI.GetRecipeRequirements
    FP:Print(("recipe %s: GetRecipeRequirements exists=%s"):format(tostring(id), tostring(fn ~= nil)))
    if fn then
        local ok, list = pcall(fn, id)
        FP:Print(("  call ok=%s type=%s count=%s"):format(tostring(ok), type(list), type(list) == "table" and #list or "-"))
        for i, entry in ipairs(type(list) == "table" and list or {}) do
            if type(entry) == "table" then
                local parts = {}
                for k, v in pairs(entry) do parts[#parts + 1] = tostring(k) .. "=" .. tostring(v) end
                FP:Print(("  [%d] %s"):format(i, table.concat(parts, ", ")))
            else
                FP:Print(("  [%d] %s"):format(i, tostring(entry)))
            end
        end
    end
    local info = C_TradeSkillUI.GetRecipeInfo(id)
    for k, v in pairs(info or {}) do
        local key = tostring(k):lower()
        if key:find("tool") or key:find("requir") or key:find("reagent") == nil and key:find("need") then
            FP:Print(("  info.%s = %s"):format(tostring(k), tostring(v)))
        end
    end
    for _, name in ipairs({ "GetTradeSkillTools", "GetRecipeTools", "GetRecipeRequirementText" }) do
        FP:Print(("  %s exists: global=%s, C_TradeSkillUI=%s"):format(name, tostring(_G[name] ~= nil), tostring(C_TradeSkillUI[name] ~= nil)))
    end
end

---------------------------------------------------------------------------
-- /pf debug chain: the queue's entries with what they need and make, then what the plan says is short.
---------------------------------------------------------------------------
commands["debug chain"] = function()
    local function Name(itemID) return C_Item.GetItemNameByID(itemID) or itemID end
    for i, q in ipairs(FP.Queue:Data()) do
        local reagents = {}
        for _, r in ipairs(q.reagents) do reagents[#reagents + 1] = ("%s x%d"):format(Name(r.itemID), r.qty) end
        local makes = q.output and ("%s x%d"):format(Name(q.output.itemID), q.output.qty) or "nothing known"
        FP:Print(("%d. %s x%d makes %s; needs %s"):format(i, q.name, q.qty, makes, #reagents > 0 and table.concat(reagents, ", ") or "nothing"))
    end
    for _, it in ipairs(FP.Queue:TransferNeeds().items) do
        FP:Print(("need %s x%d, own %d, short %d"):format(Name(it.itemID), it.need, it.have, it.shortage))
    end
end

---------------------------------------------------------------------------
-- /pf debug de: the disenchantable items Core/Disenchant.lua finds in your bags (and the bank while it is open),
-- with their loot table, results and values, to check against real items before the window exists.
---------------------------------------------------------------------------
commands["debug de"] = function()
    local DE, P = FP.Disenchant, FP.Prices
    local function Money(c) return c and P:Format(c) or "-" end
    local items = DE:Scan()
    FP:Print(("disenchant scan: %d items (bank %s)"):format(#items, FP.Inv.bankOpen and "open" or "closed, not scanned"))
    for _, it in ipairs(items) do
        local where = it.inMail and "mailbox" or (it.inBank and "bank " or "bag ") .. it.bag .. ":" .. it.slot
        FP:Print(("%s ilvl %d, %s, %s, table %d%s"):format(it.link, it.level, it.bound and "soulbound" or "not bound", where,
            it.tableID, it.sets and (" |cffff5555in set: " .. table.concat(it.sets, ", ") .. "|r") or ""))
        for _, r in ipairs(DE:Results(it.tableID)) do
            local name = C_Item.GetItemNameByID(r.itemID) or r.itemID
            local amount = r.min == r.max and r.min or (r.min .. "-" .. r.max)
            print(("     %s  %g%%  x%s  @ %s"):format(name, r.chance * 100, amount, Money(P:Unit(r.itemID))))
        end
        local value, unpriced = DE:ExpectedValue(it.tableID)
        print(("     vendor %s | disenchant %s%s | auction %s"):format(Money(it.sellPrice), Money(value),
            unpriced > 0 and (" (" .. unpriced .. " unpriced)") or "", Money(P:Unit(it.itemID))))
    end
    -- Raw set locations, to check the bag / bank decoding.
    for _, setID in ipairs(C_EquipmentSet.GetEquipmentSetIDs()) do
        local parts = {}
        for slot, loc in pairs(C_EquipmentSet.GetItemLocations(setID) or {}) do parts[#parts + 1] = slot .. "=" .. loc end
        FP:Print(("set %d %s: %s"):format(setID, tostring(C_EquipmentSet.GetEquipmentSetInfo(setID)), table.concat(parts, " ")))
    end
end

---------------------------------------------------------------------------
-- /pf debug select: toggles a chat line after each recipe-list refresh (UI:RefreshFilter) with what the remembered-
-- recipe logic sees: the profession key, the remembered recipe, whether the list holds it, what is selected, and
-- whether that is only a stand-in. To see why the last clicked recipe doesn't come back after a reload.
---------------------------------------------------------------------------
local selectTrace, selectHooked
commands["debug select"] = function()
    selectTrace = not selectTrace
    if not selectHooked then
        selectHooked = true
        hooksecurefunc(FP.UI, "RefreshFilter", function(ui)
            if not selectTrace then return end
            local skillLine = select(5, FP.RankInfo())
            local viewing = FP.AltProfs.viewing
            local key = viewing and (viewing.key .. ":" .. viewing.skillLine) or skillLine
            local last = key and FP.db.lastRecipe[key]
            local listed = false
            for _, e in ipairs(ui.filtered) do if e.id == last then listed = true break end end
            local function Name(id) local e = id and FP.Recipes.byID[id] return e and e.name or tostring(id) end
            FP:Print(("select: key=%s remembered=%s (%s) listed=%d inList=%s selected=%s standIn=%s"):format(
                tostring(key), Name(last), tostring(last), #ui.filtered, tostring(listed), Name(FP.selected),
                tostring(ui.selectionStandIn)))
        end)
    end
    FP:Print("recipe selection trace " .. (selectTrace and "on" or "off"))
end

---------------------------------------------------------------------------
-- /pf debug degear: the unbound gear each character holds, as the other characters' Disenchanting Mode will see it
-- (Alts:Gear). Entries with a GUID come from this addon's own scan, ones without from Syndicator.
---------------------------------------------------------------------------
commands["debug degear"] = function()
    local rec = FP.Alts:Current()
    local own = rec.deGear or {}
    FP:Print(("this character saved: %d in bags, %s in bank"):format(#(own.bags or {}),
        own.bank and tostring(#own.bank) or "nothing (not at the bank since the update)"))
    for _, c in ipairs(FP.Alts:Others()) do
        local bags, bank = FP.Alts:Gear(c.key)
        FP:Print(("%s: %d in bags, %d in bank%s"):format(FP.Alts:Label(c.rec), #bags, #bank,
            FP.Alts:IsEligible(c.key, c.rec) and "" or " (not eligible: other faction or turned off)"))
        for _, list in ipairs({ { "bags", bags }, { "bank", bank } }) do
            for _, g in ipairs(list[2]) do
                print(("     %s %s  %s"):format(list[1], g.link, g.guid or "|cffff8000no guid (Syndicator)|r"))
            end
        end
    end
    -- What Disenchanting Mode will list from that: eligible characters only, disenchantable items only.
    local items = FP.Disenchant:ScanOthers()
    FP:Print(("disenchantable from other characters: %d"):format(#items))
    for _, it in ipairs(items) do
        print(("     %s %s %s ilvl %d, table %d, key %s"):format(FP.Alts:Label(FP.db.characters[it.owner]),
            it.inBank and "bank" or it.inMail and "mailbox" or "bags", it.link, it.level, it.tableID, it.guid or it.id))
    end
end

---------------------------------------------------------------------------
-- /pf debug delog: toggles a chat line for each disenchant Core/DisenchantRecord.lua records, and prints what it has
-- recorded so far.
---------------------------------------------------------------------------
local deLogging, deHooked

local function LootText(loot)
    local parts = {}
    for itemID, qty in pairs(loot) do parts[#parts + 1] = (C_Item.GetItemNameByID(itemID) or itemID) .. " x" .. qty end
    return table.concat(parts, ", ")
end

-- While the log is on, the raw data Core/DisenchantRecord.lua works from, to see why something isn't recorded: where
-- each loot slot says it came from, and whether that source is a weapon or armor piece remembered from your bags.
local function TraceLoot()
    if not deLogging then return end
    FP:Print(("trace LOOT_READY: %d slots%s"):format(GetNumLootItems(),
        FP.db.deRecord and "" or " |cffff8000(recording is off in options: nothing will be saved)|r"))
    for slot = 1, GetNumLootItems() do
        local _, name, quantity = GetLootSlotInfo(slot)
        local source = GetLootSourceInfo(slot)
        print(("     slot %d: %s x%s, source %s -> %s"):format(slot, tostring(name), tostring(quantity), tostring(source),
            source and FP.Disenchant:RememberedGear(source) or "not a remembered item"))
    end
end

commands["debug delog"] = function()
    deLogging = not deLogging
    if not deHooked then
        deHooked = true
        hooksecurefunc(FP.Disenchant, "Record", function(_, key, loot)
            if deLogging then FP:Print(("disenchant recorded under %s: %s"):format(key, LootText(loot))) end
        end)
        FP:RegisterEvent("LOOT_READY", TraceLoot)
    end
    FP:Print("disenchant capture log " .. (deLogging and "on" or "off") .. (FP.db.deRecord and "" or " (recording is turned off in options)"))
    if not deLogging then return end
    for key, e in pairs(FP.db.deObserved) do
        local parts = {}
        for itemID, i in pairs(e.items) do
            parts[#parts + 1] = ("%s %d/%d (x%d)"):format(C_Item.GetItemNameByID(itemID) or itemID, i.drops, e.n, i.qty)
        end
        print(("     %s: %d disenchants, builds %s-%s: %s"):format(key, e.n, e.first, e.last, table.concat(parts, ", ")))
    end
end

---------------------------------------------------------------------------
-- /pf debug known: the known-recipe snapshot of every character, and, with a profession open, whether the snapshot
-- matches what the window says this character has learned.
---------------------------------------------------------------------------
commands["debug known"] = function()
    FP.Known:Snapshot()
    for key, rec in pairs(FP.db.characters) do
        local parts = {}
        for line, list in pairs(rec.known or {}) do
            local _, n = list:gsub("%d+", "")
            parts[#parts + 1] = ("%s %d"):format(C_TradeSkillUI.GetTradeSkillDisplayName(line) or line, n)
        end
        FP:Print(("%s: %s"):format(key, #parts > 0 and table.concat(parts, ", ") or "no snapshot"))
    end
    local line = FP.Queue:CurrentSkillLine()
    if not line then return FP:Print("Open a profession to compare it with the snapshot.") end
    local snap, learned, missing = {}, 0, {}
    local rec = FP.Alts:Current()
    for id in ((rec.known or {})[line] or ""):gmatch("%d+") do snap[tonumber(id)] = true end
    for _, e in ipairs(FP.Recipes.list) do
        if e.learned then
            learned = learned + 1
            if not snap[e.id] then missing[#missing + 1] = e.id .. " " .. (e.name or "") end
        end
    end
    FP:Print(("open profession %d: %d learned in the window, %d of them missing from the snapshot%s"):format(
        line, learned, #missing, #missing > 0 and (": " .. table.concat(missing, ", ", 1, math.min(#missing, 10))) or ""))
end

---------------------------------------------------------------------------
-- /pf debug craftcost: for each reagent of the selected recipe, the recipes that make it (Uses:MakersOf), what each
-- needs, how many one craft makes, and who knows it. "made 1-1 (no schematic)" means the client gave no schematic for a
-- recipe whose profession isn't open, so the made count is the fallback of 1.
---------------------------------------------------------------------------
commands["debug craftcost"] = function()
    local id = FP.selected
    if not id then return FP:Print("Select a recipe first.") end
    local function Name(itemID) return C_Item.GetItemNameByID(itemID) or itemID end
    for _, r in ipairs(FP.Recipes:GetReagents(id)) do
        local makers = FP.Uses:MakersOf(r.itemID)
        local cost = FP.Prices:ReagentCost(r.itemID)
        FP:Print(("%s x%d: %d recipe(s) make it; vendor %s, auction %s; priced at %s each (%s%s)"):format(Name(r.itemID), r.qty,
            #makers, tostring((FP.Prices:VendorUnit(r.itemID))), tostring((FP.Prices:Unit(r.itemID))),
            cost and ("%.1f"):format(cost.unit) or "nil", cost and cost.source or "no price",
            cost and cost.recipe and (" by " .. cost.recipe) or ""))
        for _, recipe in ipairs(makers) do
            local needs, craftCost, unpriced = {}, 0, false
            for _, sub in ipairs(FP.Uses:ReagentsOf(recipe)) do
                local subCost = FP.Prices:ReagentCost(sub.itemID)
                if subCost then craftCost = craftCost + subCost.unit * sub.qty else unpriced = true end
                needs[#needs + 1] = ("%s x%d at %s (%s)"):format(Name(sub.itemID), sub.qty, subCost and ("%.1f"):format(subCost.unit) or "nil",
                    subCost and subCost.source or "no price")
            end
            needs[#needs + 1] = ("= %s per craft"):format(unpriced and "unpriced" or ("%.1f"):format(craftCost))
            local ok, s = pcall(C_TradeSkillUI.GetRecipeSchematic, recipe, false)
            local made = ok and s and s.quantityMin and s.quantityMin > 0 and ("%d-%d"):format(s.quantityMin, s.quantityMax)
                or "1-1 (no schematic)"
            local alts = {}
            for _, key in ipairs(FP.Known:Who(recipe)) do alts[#alts + 1] = key end
            FP:Print(("  %d %s: made %s; needs %s; you know it=%s; known by: %s"):format(recipe, C_Spell.GetSpellName(recipe) or "?",
                made, #needs > 0 and table.concat(needs, ", ") or "nothing", tostring(IsPlayerSpell(recipe)),
                #alts > 0 and table.concat(alts, ", ") or "nobody recorded"))
        end
    end
end

---------------------------------------------------------------------------
-- /pf debug fakecheap, fakeclear: an auction price of 1 copper for what the selected recipe's crafted reagents are
-- made from (Linen Cloth for a recipe that needs Bolt of Linen Cloth), until fakeclear or a reload, so the cost tooltip
-- can be seen choosing "crafted" when the real prices never make crafting cheaper.
---------------------------------------------------------------------------
local fakePrices = {}
local RealUnit = FP.Prices.Unit
function FP.Prices:Unit(itemID, link)
    return fakePrices[itemID] or RealUnit(self, itemID, link)
end

commands["debug fakecheap"] = function()
    local id = FP.selected
    if not id then return FP:Print("Select a recipe first.") end
    local names = {}
    for _, r in ipairs(FP.Recipes:GetReagents(id)) do
        for _, recipe in ipairs(FP.Uses:MakersOf(r.itemID)) do
            for _, sub in ipairs(FP.Uses:ReagentsOf(recipe)) do
                fakePrices[sub.itemID] = 1
                names[#names + 1] = C_Item.GetItemNameByID(sub.itemID) or sub.itemID
            end
        end
    end
    FP:Changed("prices")
    FP:Print(#names > 0 and ("1 copper each now: " .. table.concat(names, ", ")) or "No crafted reagents in this recipe.")
end

commands["debug fakeclear"] = function()
    wipe(fakePrices)
    FP:Changed("prices")
    FP:Print("Fake prices cleared.")
end

---------------------------------------------------------------------------
-- Protected calls the game blocked for this addon.
---------------------------------------------------------------------------
local blocked = CreateFrame("Frame")
blocked:RegisterEvent("ADDON_ACTION_BLOCKED")
blocked:RegisterEvent("ADDON_ACTION_FORBIDDEN")
blocked:SetScript("OnEvent", function(_, event, addon, func)
    if addon == "ProfessionsForever" then FP:Print(("%s: %s tried %s"):format(event, addon, tostring(func))) end
end)

---------------------------------------------------------------------------
-- /pf debug trainer: with a trainer window open, what the client reports about its rank service and what is saved
-- for the trainer, to check the rank recording in Waypoints/WaypointTrainers.lua.
---------------------------------------------------------------------------
commands["debug trainer"] = function()
    local W = FP.Waypoint
    local id = W.NpcID()
    if not id then return FP:Print("Open a trainer first.") end
    local step = GetTrainerServiceStepIndex()
    FP:Print(("npc %d %s | tradeskill=%s | services=%d | step=%s"):format(id, tostring(UnitName("npc")),
        tostring(IsTradeskillTrainer()), GetNumTrainerServices(), tostring(step)))
    if step then
        local name, serviceType, _, _, subText = GetTrainerServiceInfo(step)
        local skill, rank = GetTrainerServiceSkillReq(step)
        FP:Print(("  step: %s (%s) %s | line=%s | needs %s %s"):format(tostring(name), tostring(subText), tostring(serviceType),
            tostring(GetTrainerServiceSkillLine(step)), tostring(skill), tostring(rank)))
    end
    -- The rows that make no item: a trainer's lower and higher ranks sit in the list among the recipes (seen at Lucan
    -- Cordell and Charles Worth, 2026-12-04), so this shows what the client reports for them, to tell them from recipes.
    for i = 1, GetNumTrainerServices() do
        local name, serviceType, _, _, subText = GetTrainerServiceInfo(i)
        if name and serviceType ~= "header" and i ~= step and not GetTrainerServiceItemLink(i) then
            local skill, rank = GetTrainerServiceSkillReq(i)
            FP:Print(("  row %d: %s (%s) %s | line=%s | needs %s %s | level %s | cost %s"):format(i, tostring(name), tostring(subText),
                tostring(serviceType), tostring(GetTrainerServiceSkillLine(i)), tostring(skill), tostring(rank),
                tostring(GetTrainerServiceLevelReq(i)), tostring(GetTrainerServiceCost(i))))
        end
    end
    FP:Print(("  filters: available=%s unavailable=%s used=%s"):format(tostring(GetTrainerServiceTypeFilter("available")),
        tostring(GetTrainerServiceTypeFilter("unavailable")), tostring(GetTrainerServiceTypeFilter("used"))))
    local mine, shipped = FP.db.trainers[id], FP.NpcData.trainers[id]
    FP:Print(("  saved: line=%s topRank=%s topKnown=%s | shipped: topRank=%s topKnown=%s classic=%s minSkill=%s"):format(
        tostring(mine and mine.line), tostring(mine and mine.topRank), tostring(mine and mine.topKnown),
        tostring(shipped and shipped.topRank), tostring(shipped and shipped.topKnown), tostring(shipped and shipped.classicRanks),
        tostring(shipped and shipped.minSkill)))
    local parts = {}
    for cap = 75, 300, 75 do parts[#parts + 1] = cap .. "=" .. tostring(W.TeachesRank(id, cap)) end
    FP:Print("  teaches: " .. table.concat(parts, " "))
end

---------------------------------------------------------------------------
-- /pf debug ah: with an auction house open, what the client says about its auctioneer and place, to find what tells
-- the neutral auction house (Gadgetzan) from a faction's. Run it at both.
---------------------------------------------------------------------------
commands["debug ah"] = function()
    if not (AuctionHouseFrame and AuctionHouseFrame:IsShown()) then return FP:Print("Open an auction house first.") end
    local group, groupName = UnitFactionGroup("npc")
    FP:Print(("npc %s %s | faction group=%s (%s) | player=%s"):format(tostring(FP.Waypoint.NpcID()), tostring(UnitName("npc")),
        tostring(group), tostring(groupName), tostring(UnitFactionGroup("player"))))
    FP:Print(("  map=%s | zone=%s | subzone=%s"):format(tostring(C_Map.GetBestMapForUnit("player")), tostring(GetRealZoneText()),
        tostring(GetSubZoneText())))
    FP:Print("  prices are recorded as: " .. (FP.Prices:AtNeutral() and "NEUTRAL" or "HOME"))
    local kept, neutral = 0, 0
    for _ in pairs(FP.db.neutralPrices.neutral or {}) do neutral = neutral + 1 end
    for _, home in pairs(FP.db.neutralPrices.home or {}) do
        for _ in pairs(home) do kept = kept + 1 end
    end
    FP:Print(("  neutral prices held: %d | home prices kept: %d | Auctionator price writes seen since login: %d"):format(
        neutral, kept, FP.Prices.priceWrites or 0))
end

---------------------------------------------------------------------------
-- /pf debug cost: for each Shopping List row still to buy, the price of one times the quantity beside what Advanced
-- Market Tool says that quantity costs (P:ListedCost), and the Cost the list shows; to see the quantity cost at
-- work without hunting the auction house for an item whose cheap listings run out.
---------------------------------------------------------------------------
commands["debug cost"] = function()
    local P = FP.Prices
    FP:Print("Shopping List costs. Price source: " .. tostring(P:Source()))
    if P:Source() ~= "amt" then
        return FP:Print("  Set Options, Integrations, Auction Prices to Advanced Market Tool first.")
    end
    local rows, differ, unlisted = 0, 0, 0
    for _, e in ipairs(FP.Shop:Aggregate()) do
        if e.toBuy > 0 then
            rows = rows + 1
            local unit, where = P:BuyUnit(e.itemID)
            local listed = where ~= "vendor" and P:ListedCost(e.itemID, e.toBuy) or nil
            local flat = unit and unit * e.toBuy
            local note
            if where == "vendor" then note = "vendor item, not asked"
            elseif not listed then note, unlisted = "no listings saved: one x qty is used", unlisted + 1
            elseif listed ~= flat then note, differ = "DIFFERS: the listings' cost is used", differ + 1
            else note = "same" end
            FP:Print(("  %dx %s | one x qty %s | listings %s | Cost shown %s | %s"):format(e.toBuy, e.name,
                flat and P:Format(flat) or "-", listed and P:Format(listed) or "-", e.cost and P:Format(e.cost) or "-", note))
        end
    end
    FP:Print(("  %d rows to buy, %d priced from listings differently, %d with no listings saved."):format(rows, differ, unlisted))
end

---------------------------------------------------------------------------
-- /pf debug vendors: a walk past the vendors of tools/vendor_factions.tsv (WALK_VENDORS, the same list) that have no
-- reputation in Data/VendorFactions.lua yet and that this character hasn't opened: a waypoint to the nearest, and to the next one each time a vendor window opens. It lasts through
-- a /reload (vendorWalk in the saved variables). /pf debug vendors skip passes the one it leads to until the next
-- /reload, /pf debug vendors off ends the walk. A vendor counts as opened by its entry in the visit log
-- (db.vendorVisits, Waypoints/WaypointVendors.lua), which here is written for every vendor: the addon alone keeps it
-- only for the vendors whose reputation it doesn't know.
---------------------------------------------------------------------------
local WALK_VENDORS = { 28989, 29049, 29491, 29547, 32287, 32403, 32424, 32631, 203475, 214954, 217412, 222261, 227853,
    230319, 243855, 248809, 252019, 252083, 253139, 253140, 255704, 255894, 255895, 255897, 256389, 256629, 256728,
    256729, 256730, 256731, 256732, 256733, 256734, 256735, 256736, 256740, 256741, 258306, 258548, 258572, 259766,
    259860, 259861, 259962, 260487, 260559, 260565, 260566, 260570, 261313, 263384, 263440, 264797, 265575, 265576,
    265577, 266901, 267000, 267001, 268238, 270780, 272646,
    32413, 258380, 265866, 266861 } -- the last four came with the merge of 2026-12-23
local walkSkipped, walkTarget = {}, nil

-- Sets the waypoint to the nearest listed vendor that serves this character and that it hasn't opened; the ones on
-- another continent come after, a zone at a time.
local function WalkNext()
    local W = FP.Waypoint
    local character, opened = FP.Alts:GetCharacterKey(), {}
    -- vendorDebug: where this file kept the visit log before the addon did, with the vendors walked until then.
    for _, log in ipairs({ FP.db.vendorVisits, FP.db.vendorDebug or {} }) do
        for _, visit in pairs(log) do
            if visit.character == character then opened[visit.npc] = true end
        end
    end
    local left = {}
    for _, id in ipairs(WALK_VENDORS) do
        local v = W.KnownEntry("vendors", id)
        if v and not FP.VendorFactions[id] and not opened[id] and not walkSkipped[id] and W:VendorServes(id) then
            left[#left + 1] = { id = id, name = v.npc, zone = v.zone, uiMap = v.uiMap, x = v.x, y = v.y }
        end
    end
    walkTarget = nil
    if not left[1] then
        FP.db.vendorWalk = nil
        W:Clear()
        return FP:Print("Vendor walk: none left for this character. The walk is over.")
    end
    table.sort(left, function(a, b)
        if a.uiMap ~= b.uiMap then return a.uiMap < b.uiMap end
        return a.id < b.id
    end)
    local pick = W.SortNearest(left)[1]
    local where = W.Where(pick.name, pick.zone)
    if not W.Place(pick.uiMap, pick.x, pick.y, where, pick.id) then return end
    walkTarget = pick.id
    local dist = W.DistanceTo(pick)
    FP:Print(("Vendor walk: %s (%s), %d left"):format(where, dist and ("about %d yards"):format(dist) or "on another continent", #left))
end

commands["debug vendors"] = function()
    if not FP.Waypoint:CheckNav() then return end
    FP.db.vendorWalk = true
    WalkNext()
end
commands["debug vendors skip"] = function()
    if not (FP.db.vendorWalk and walkTarget) then return FP:Print("Vendor walk: no vendor to skip. Start it with /pf debug vendors.") end
    walkSkipped[walkTarget] = true
    WalkNext()
end
commands["debug vendors off"] = function()
    FP.db.vendorWalk, walkTarget = nil, nil
    FP.Waypoint:Clear()
    FP:Print("Vendor walk off.")
end

FP:RegisterEvent("MERCHANT_SHOW", function()
    local id = FP.Waypoint.NpcID()
    if not id then return end
    FP.Waypoint.LogVendorVisit(id)
    if FP.db.vendorWalk then WalkNext() end
end)

---------------------------------------------------------------------------
-- /pf debug dock: what the side panels' docking sees right now: the screen, the window the panels dock to, the
-- windows it could have been, and where each open panel sits and why. Run it with the panels where they should not
-- be. The lines are also kept in the saved variables (dockDebug), to read from disk after a /reload.
---------------------------------------------------------------------------
commands["debug dock"] = function()
    local UI = FP.UI
    local lines = {}
    local function Out(text)
        lines[#lines + 1] = text
        FP:Print(text)
    end
    local function Num(v) return v and ("%.1f"):format(v) or "nil" end
    -- A window's state, its rectangle in screen pixels (left, bottom, right, top).
    local function Describe(label, f)
        if not f then return Out(label .. ": none") end
        local l, b, w, h = f:GetRect()
        local s = f:GetEffectiveScale()
        Out(("%s: %s shown=%s visible=%s alpha=%s scale=%s eff=%s rect=%s,%s,%s,%s strata=%s"):format(label,
            tostring(f:GetName()), tostring(f:IsShown()), tostring(f:IsVisible()), Num(f:GetAlpha()),
            ("%.3f"):format(f:GetScale()), ("%.3f"):format(s), Num(l and l * s), Num(b and b * s),
            Num(l and (l + w) * s), Num(b and (b + h) * s), f:GetFrameStrata()))
    end
    local us = UIParent:GetEffectiveScale()
    Out(("screen: right=%s top=%s | UIParent eff=%.3f | window scale=%s | combat=%s"):format(Num(UIParent:GetRight() * us),
        Num(UIParent:GetTop() * us), us, tostring(UI.Opt("scale")), tostring(InCombatLockdown())))
    local host = UI.DockHost()
    Describe("host", host)
    for _, name in ipairs({ "AuctionHouseFrame", "AdvancedMarketToolAuctionHouse", "AdvancedMarketToolFrame",
        "PolestarAuctionBuys", "MailFrame", "EUI_BankFrame", "BankFrame" }) do
        local f = _G[name]
        if f and f ~= host and f:IsShown() then Describe("  also shown", f) end
    end
    if UI.frame ~= host then Describe("  main", UI.frame) end
    local keys = {}
    for key in pairs(UI.sidePanels) do keys[#keys + 1] = key end
    table.sort(keys)
    for _, key in ipairs(keys) do
        local p = UI.sidePanels[key]
        if p:IsShown() then
            local pin = FP.db.sidePanels[key]
            Describe("panel " .. key, p)
            Out(("    %s | openedBy=%s | dockHost=%s x=%s row=%s h=%s seq=%s"):format(
                pin and ("pinned %s,%s"):format(Num(pin[3]), Num(pin[4]))
                    or p.floating and (p.followHost and "dragged, follows " .. tostring(p.followHost:GetName()) or "dragged") or "docked",
                tostring(p.fpOpenedBy), tostring(p.dockHost and p.dockHost:GetName()), Num(p.dockX), tostring(p.dockRow),
                Num(p.dockH), tostring(p.dockSeq)))
            local point, rel, relPoint, x, y = p:GetPoint(1)
            Out(("    anchor: %s to %s %s %s,%s"):format(tostring(point), tostring(rel and rel:GetName()), tostring(relPoint),
                Num(x), Num(y)))
        else
            Out(("panel %s: closed%s"):format(key, FP.db.sidePanels[key] and " (pinned)" or ""))
        end
    end
    FP.db.dockDebug = lines
end

---------------------------------------------------------------------------
-- /pf debug camp: every camp item in Data/Camp.lua, by profession, with how many you hold (bags and bank), who knows
-- its recipe and the shared cooldown left. The other faction's banner is marked.
---------------------------------------------------------------------------
commands["debug camp"] = function()
    local list = {}
    for itemID, d in pairs(FP.CampItems) do list[#list + 1] = { id = itemID, d = d } end
    table.sort(list, function(a, b)
        if a.d[2] ~= b.d[2] then return a.d[2] < b.d[2] end
        return a.id < b.id
    end)
    local faction = UnitFactionGroup("player")
    FP:Print(("camp items: %d"):format(#list))
    for _, e in ipairs(list) do
        local d = e.d
        local who = {}
        for _, key in ipairs(FP.Known:Who(d[1])) do who[#who + 1] = FP.Alts:Label(FP.db.characters[key]) end
        local start, duration = C_Container.GetItemCooldown(e.id)
        local left = start and start > 0 and math.ceil(start + duration - GetTime()) or 0
        print(("     %s %s x%d (bags+bank) | recipe %d known by: %s | cat %d %ds, %ds left%s"):format(
            C_TradeSkillUI.GetTradeSkillDisplayName(d[2]) or d[2], C_Item.GetItemNameByID(e.id) or e.id,
            C_Item.GetItemCount(e.id, true), d[1], #who > 0 and table.concat(who, ", ") or "nobody",
            d[3], d[4], left, d[5] and d[5] ~= faction and " |cffff8000(other faction)|r" or ""))
    end
end

---------------------------------------------------------------------------
-- /pf debug footer: adds gray test cells until the footer has six (two rows), or removes them again.
---------------------------------------------------------------------------
commands["debug footer"] = function()
    local UI = FP.UI
    local f = UI.frame
    if not (f and f.footer) then return FP:Print("open the window once first") end
    local footer = f.footer
    footer.extra = footer.extra or {}
    if #footer.extra > 0 then
        for _, c in ipairs(footer.extra) do c:Hide() end
        wipe(footer.extra)
    else
        local shown = 4 + (FP.db.footerCamp and 1 or 0) + (FP.db.footerOrders and 1 or 0) + (FP.db.footerGuide and 1 or 0) + (footer.disenchant:IsShown() and 1 or 0)
        for i = 1, math.max(1, 6 - shown) do
            local c = UI.MakeFooterCell(f, "cooldowns", "Test Cell " .. i, function() end)
            c.line:SetText("A long line to see where the text gets cut off")
            c.sub:SetText("and a second, gray line under it")
            footer.extra[i] = c
        end
    end
    UI:LayoutFooter()
    FP:Print(("footer: %d test cell(s), %d row(s)"):format(#footer.extra, UI.footerRows))
end

---------------------------------------------------------------------------
-- /pf debug pins: shows the pictures that could replace the word "Pin" on the side panels' pin button, labeled, to
-- see which this client has. Atlases the client lacks say so; a missing file texture shows as a blank square.
---------------------------------------------------------------------------
local pinPreview
commands["debug pins"] = function()
    if pinPreview then pinPreview:SetShown(not pinPreview:IsShown()) return end
    -- From the client's atlas table (UiTextureAtlasMember, build 1.60.1.70888): it has no thumbtack or pushpin.
    local candidates = {
        { atlas = "Waypoint-MapPin-Untracked" }, { atlas = "Waypoint-MapPin-Tracked" },
        { atlas = "waypoint-mappin-minimap-untracked" }, { atlas = "waypoint-mappin-minimap-tracked" },
        { atlas = "Waypoint-MapPin-ChatIcon" }, { atlas = "communities-icon-lock" },
        { atlas = "QuestSharing-Padlock" }, { atlas = "UI-CharacterCreate-PadLock" },
        { atlas = "Legionfall_Padlock" }, { atlas = "LFG-lock" },
    }
    local f = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
    f:SetSize(380, 24 + #candidates * 30)
    f:SetPoint("CENTER")
    f:SetFrameStrata("DIALOG")
    FP.UI:Skin(f, "window")
    f:EnableMouse(true)
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    for i, c in ipairs(candidates) do
        local y = -12 - (i - 1) * 30
        local tex = f:CreateTexture(nil, "ARTWORK")
        tex:SetSize(20, 20)
        tex:SetPoint("TOPLEFT", 12, y)
        local missing = c.atlas and not C_Texture.GetAtlasInfo(c.atlas)
        if c.atlas then tex:SetAtlas(c.atlas) else tex:SetTexture(c.file) end
        local label = FP.UI:Text(f, -1)
        label:SetPoint("LEFT", tex, "RIGHT", 8, 0)
        label:SetText(("%d. %s%s"):format(i, c.atlas or c.file, missing and " |cffff4040(not in this client)|r" or ""))
    end
    f:SetScript("OnMouseUp", function(_, btn) if btn == "RightButton" then f:Hide() end end)
    pinPreview = f
    FP:Print("pin candidates shown; right-click or /pf debug pins again to hide")
end

---------------------------------------------------------------------------
-- /pf debug vernew, verold, verclear: test the update alert (Core/VersionCheck.lua) alone, by handing it a version as
-- if another player had sent it
---------------------------------------------------------------------------
local function HearVersion(version)
    FP:Print("hearing version " .. version)
    FP.HearVersion(version)
end
commands["debug vernew"] = function() HearVersion("99.0.0") end
commands["debug verold"] = function() HearVersion("0.0.1") end
commands["debug verclear"] = function()
    FP.db.newestSeenVersion, FP.db.newestSeenAt = nil, nil
    FP:Print("newest heard version forgotten; /reload to hear the alert again this session")
end

-- /pf debug wnold: What's New (UI/WhatsNew.lua) as if last logged in with 0.10.2, so /reload steps through every
-- version's notes since.
commands["debug wnold"] = function()
    FP.db.whatsNewSeen = "0.10.2"
    FP:Print("What's New last seen set to 0.10.2; /reload to step through the notes since")
end

---------------------------------------------------------------------------
-- /pf debug zone: why the zone popup lists what it does. The map the game puts you on, your professions, and every
-- unlearned recipe with a vendor placed on this map or named for this zone, with where the vendor's entry comes from.
---------------------------------------------------------------------------
commands["debug zone"] = function()
    local W = FP.Waypoint
    local uiMap = C_Map.GetBestMapForUnit("player")
    local mapName = uiMap and C_Map.GetMapInfo(uiMap).name
    FP:Print(("map %s %s | zone text %s | subzone %s"):format(tostring(uiMap), tostring(mapName), GetRealZoneText(), GetSubZoneText()))
    for _, p in ipairs(FP:GetProfessions()) do
        local n, unlearned = 0, 0
        for v in (FP.RecipeLines[p.skillLine] or ""):gmatch("%d+") do
            local id = tonumber(v)
            n = n + 1
            if not IsPlayerSpell(id) then
                unlearned = unlearned + 1
                for _, s in ipairs(W.KnownRecipeVendors(id)) do
                    if s.uiMap == uiMap or s.area == mapName or s.area == GetRealZoneText() then
                        FP:Print(("  %d %s: vendor %d %s on map %s (%s) %.3f %.3f, %s, holiday %s"):format(id,
                            C_Spell.GetSpellName(id) or "?", s.id, s.name, tostring(s.uiMap), tostring(s.area), s.x, s.y,
                            FP.db.vendors[s.id] and "recorded" or "shipped", tostring(s.holiday)))
                    end
                end
            end
        end
        FP:Print(("%s (%d) rank %d: %d recipes, %d unlearned"):format(p.name, p.skillLine, p.rank, n, unlearned))
    end
    local here = FP.ZoneRecipes:Here()
    FP:Print(("here %s (%s) | popup would list %d"):format(tostring(here and here.key), tostring(here and here.name), here and #FP.ZoneRecipes:Find(here) or 0))
end

---------------------------------------------------------------------------
-- /pf debug fish: prints what the One-Click Fishing button sees on each press, to see why the Skip the Lure key is
-- not taken (the modifiers, the bindings on the Fishing Key with each modifier, and what the press is set to do).
---------------------------------------------------------------------------
local fishTracing, fishHooked

commands["debug fish"] = function()
    fishTracing = not fishTracing
    local button = _G.ProfessionsForeverFishButton
    if fishTracing and not fishHooked then
        fishHooked = true
        button:HookScript("PreClick", function(self, mouse, down)
            if not fishTracing then return end
            local db = FP.db
            FP:Print(("%.2f %s %s | shift=%s ctrl=%s alt=%s | skipKey=%s applyLure=%s | type=%s macro=%s"):format(
                GetTime() % 1000, tostring(mouse), down and "down" or "up", tostring(IsShiftKeyDown()),
                tostring(IsControlKeyDown()), tostring(IsAltKeyDown()), tostring(db.fishLureSkipKey),
                tostring(db.fishApplyLure), tostring(self:GetAttribute("type")),
                tostring(self:GetAttribute("macrotext")):gsub("\n", " ; ")))
        end)
    end
    if fishTracing then
        for _, key in ipairs({ GetBindingKey(FP.UI.FISH_BINDING) }) do
            for _, mod in ipairs({ "", "SHIFT-", "CTRL-", "ALT-" }) do
                FP:Print(("%s%s: bound=%q override=%q"):format(mod, key, GetBindingAction(mod .. key),
                    GetBindingAction(mod .. key, true)))
            end
        end
    end
    FP:Print(fishTracing and "Fishing tracing on. Press the Fishing Key and copy the lines." or "Fishing tracing off.")
end

---------------------------------------------------------------------------
-- /pf debug route: the leveling route Core/Guide.lua works out for each of this character's professions, from its
-- skill now and the recipes it knows.
---------------------------------------------------------------------------
commands["debug route"] = function()
    local ranks = { "Apprentice", "Journeyman", "Expert", "Artisan" }
    for _, p in ipairs(FP.Guide:Subjects()) do
        if not p.key and not p.unlearned then
            local route = FP.Guide:For(p, FP.db.guideGoal)
            FP:Print(("%s %d / %d: about %d crafts to %d%s"):format(p.name, p.rank or 0, p.maxRank or 0, math.ceil(route.crafts), route.to,
                route.priced and (", " .. FP.Prices:Format(route.cost)) or ""))
            for _, s in ipairs(route.steps) do
                if s.kind == "rank" then
                    FP:Print(("  %d: train %s (level %d)"):format(s.skill, ranks[s.rank], s.level))
                elseif s.kind == "gap" then
                    FP:Print(("  %d - %d: no recipe gives a skill up"):format(s.from, s.to))
                elseif s.kind == "buy" then
                    FP:Print(("  %d: buy item %d (tool)"):format(s.from, s.itemID))
                else
                    FP:Print(("  %d - %d: %d x %s%s%s"):format(s.from, s.to, math.ceil(s.crafts - 1e-6),
                        C_Spell.GetSpellName(s.recipeID) or s.recipeID, s.tool and " (tool)" or s.kind == "part" and " (parts)" or "",
                        s.learn and (" (learn at %d%s, %s)"):format(s.learnSkill, s.guess and "?" or "", s.how) or ""))
                end
            end
        end
    end
end

---------------------------------------------------------------------------
-- Crafting queue trace: always on in a development install. The last 300 lines of what the queue runner did are
-- kept in FP.db.queueTrace (the saved variables), to read after a run that went wrong: every batch asked of the
-- game with what the bags held, each craft that succeeded or was interrupted, skill changes, and the runner's states.
---------------------------------------------------------------------------
local TRACE_MAX = 300

local function QueueTrace(text)
    local log = FP.db.queueTrace or {}
    FP.db.queueTrace = log
    log[#log + 1] = date("%H:%M:%S ") .. text
    while #log > TRACE_MAX do table.remove(log, 1) end
end

local function EntryText(q)
    if not q then return "no entry" end
    local parts = {}
    for _, r in ipairs(q.reagents or {}) do parts[#parts + 1] = ("%d:%dx, %d in bags"):format(r.itemID, r.qty, (FP.Inv:Owned(r.itemID))) end
    return ("%s (%d) qty %d until %s [%s]"):format(q.name or "?", q.id or 0, q.qty or 0, tostring(q.untilSkill), table.concat(parts, "; "))
end

local function QueueText()
    local parts = {}
    for _, q in ipairs(FP.Queue:Data()) do parts[#parts + 1] = ("%s x%d"):format(q.name or "?", q.qty or 0) end
    return table.concat(parts, ", ")
end

hooksecurefunc(C_TradeSkillUI, "CraftRecipe", function(recipeID, n) QueueTrace(("CraftRecipe(%s, %s)"):format(tostring(recipeID), tostring(n))) end)
hooksecurefunc(FP.Queue, "StartCraft", function(_, q) QueueTrace("StartCraft " .. EntryText(q) .. " | queue: " .. QueueText()) end)
hooksecurefunc(FP.Queue, "Ready", function(_, q, changed) QueueTrace(("Ready %s changed=%s"):format(EntryText(q), tostring(changed))) end)
hooksecurefunc(FP.Queue, "FinishBatch", function() QueueTrace("FinishBatch | queue: " .. QueueText()) end)
hooksecurefunc(FP.Queue, "Stop", function(_, msg) QueueTrace("Stop: " .. tostring(msg)) end)
hooksecurefunc(FP.Queue, "SetStatus", function(_, text) QueueTrace("status: " .. tostring(text)) end)

local queueTraceFrame = CreateFrame("Frame")
for _, e in ipairs({ "UNIT_SPELLCAST_SUCCEEDED", "UNIT_SPELLCAST_INTERRUPTED", "UNIT_SPELLCAST_FAILED", "UNIT_SPELLCAST_FAILED_QUIET" }) do
    queueTraceFrame:RegisterUnitEvent(e, "player")
end
queueTraceFrame:RegisterEvent("CHAT_MSG_SKILL")
-- The skill line event the runner stops a Skill Up Route step on (Core/QueueRunner.lua), traced a moment after it:
-- whether it came at all, the rank the runner then reads, and whether the stop was asked (stopping) and taken.
queueTraceFrame:RegisterEvent("SKILL_LINES_CHANGED")
queueTraceFrame:SetScript("OnEvent", function(_, event, a, _, spellID)
    if event == "CHAT_MSG_SKILL" then return QueueTrace("skill: " .. tostring(a)) end
    if event == "SKILL_LINES_CHANGED" then
        local entry = FP.Queue.run and FP.Queue.run.entry
        if not entry then return end
        return C_Timer.After(0.1, function()
            local rank
            for _, p in ipairs(FP:GetProfessions()) do
                if p.skillLine == entry.skillLine then rank = p.rank end
            end
            local run = FP.Queue.run
            QueueTrace(("SKILL_LINES_CHANGED: %s rank %s until %s | run: batch=%s stopping=%s | repeats left %s | stop refused %s"):format(
                entry.name or "?", tostring(rank), tostring(entry.untilSkill), tostring(run and run.batch),
                tostring(run and run.stopping), tostring(C_TradeSkillUI.GetRemainingRecasts and C_TradeSkillUI.GetRemainingRecasts()),
                tostring(FP.db.queueStopRefused)))
        end)
    end
    local run = FP.Queue.run -- the runner's own handler has already seen the event, so a batch may just have ended
    if not run and not FP.Queue.tail then return end
    QueueTrace(("%s spell %s | run: batch=%s made=%s stopping=%s | repeats left %s"):format(event, tostring(spellID),
        tostring(run and run.batch), tostring(run and run.made), tostring(run and run.stopping),
        tostring(C_TradeSkillUI.GetRemainingRecasts and C_TradeSkillUI.GetRemainingRecasts())))
end)

---------------------------------------------------------------------------
-- /pf debug mem: run once to start measuring, again to stop and print. Between the two it adds up the memory each
-- event handler and each redraw allocates (the growth of the Lua heap while it runs, so one that calls another
-- counts the other's too), to find what makes the addon's memory climb. A garbage collection during a call hides
-- that call's share, so the figures are a floor.
---------------------------------------------------------------------------
local METERED = {
    UI = { "QueueRefresh", "Refresh", "UpdateList", "UpdateDetail", "RefreshFooter", "PollStations", "UpdateDisenchantMode" },
    Queue = { "Update" }, Shop = { "Update", "SyncAuctionator", "Aggregate" }, Transfer = { "QueueUpdate", "Update" },
    CooldownPanel = { "Update" }, CampPanel = { "Update" }, OrdersPanel = { "Update" },
    GuidePanel = { "Invalidate", "Update", "Summary", "NextSteps" }, Guide = { "For" },
    Launcher = { "QueueUpdate", "Update", "RefreshCounts" }, Tooltips = { "Changed" },
    ZoneRecipes = { "Here", "Find", "Refresh" }, Waypoint = { "PlayerWorldPos" }, Planner = { "Plan" }, Inv = { "ScanBags", "ScanBank", "Owned" },
}
local meter

-- The item data answers that arrived while measuring: [item ID] = { answers, the last one's success }.
local itemAnswers = CreateFrame("Frame")
itemAnswers:SetScript("OnEvent", function(_, _, itemID, success)
    local e = meter.items[itemID] or { n = 0 }
    meter.items[itemID] = e
    e.n, e.success = e.n + 1, success
end)

local function Metered(label, fn)
    local function Done(before, ...)
        local grown = collectgarbage("count") - before
        local m = meter and meter.by[label]
        if m then
            m.calls = m.calls + 1
            if grown > 0 then m.kb = m.kb + grown end
        end
        return ...
    end
    if meter then meter.by[label] = { calls = 0, kb = 0 } end
    return function(...) return Done(collectgarbage("count"), fn(...)) end
end

commands["debug mem"] = function()
    if not meter then
        meter = { by = {}, undo = {}, items = {}, at = GetTime() }
        itemAnswers:RegisterEvent("GET_ITEM_INFO_RECEIVED")
        for event, list in pairs(FP.debugHandlers) do
            for i, h in ipairs(list) do
                local fn = h.fn
                h.fn = Metered(("event %s #%d"):format(event, i), fn)
                meter.undo[#meter.undo + 1] = function() h.fn = fn end
            end
        end
        for name, methods in pairs(METERED) do
            local t = FP[name]
            for _, method in ipairs(t and methods or {}) do
                local fn = t[method]
                if type(fn) == "function" then
                    t[method] = Metered(name .. ":" .. method, fn)
                    meter.undo[#meter.undo + 1] = function() t[method] = fn end
                end
            end
        end
        collectgarbage("collect")
        UpdateAddOnMemoryUsage()
        meter.start = GetAddOnMemoryUsage("ProfessionsForever")
        return FP:Print("Measuring memory. Run /pf debug mem again in a minute or so.")
    end
    local m = meter
    meter = nil
    for _, undo in ipairs(m.undo) do undo() end
    itemAnswers:UnregisterEvent("GET_ITEM_INFO_RECEIVED")
    UpdateAddOnMemoryUsage()
    local rows = {}
    for label, e in pairs(m.by) do
        if e.calls > 0 then rows[#rows + 1] = { label = label, calls = e.calls, kb = e.kb } end
    end
    table.sort(rows, function(a, b) return a.kb > b.kb end)
    FP:Print(("Memory: %.0f seconds, addon grew %.0f KB. Top allocators (KB, calls):"):format(GetTime() - m.at,
        GetAddOnMemoryUsage("ProfessionsForever") - m.start))
    for i = 1, math.min(15, #rows) do
        FP:Print(("  %8.0f  %6d  %s"):format(rows[i].kb, rows[i].calls, rows[i].label))
    end
    -- The items the server answered for more than once: asked for again and again, so most likely not in the game.
    local again = {}
    for itemID, e in pairs(m.items) do
        if e.n > 1 then again[#again + 1] = ("%d x%d %s"):format(itemID, e.n, tostring(e.success)) end
    end
    table.sort(again)
    if #again > 0 then FP:Print(("Items answered more than once (id, answers, success): %s"):format(table.concat(again, ", ", 1, math.min(40, #again)))) end
end

---------------------------------------------------------------------------
-- /pf debug ghosts: finds the recipes of Data/Recipes.lua whose item the server doesn't have. The client can't tell:
-- it says the item exists for all but 3 of the 329 that its own item table (ItemSparse) lacks (first run,
-- 2026-12-04). So every recipe's item whose name is not loaded is asked of the server, and after the wait the ones
-- still without a name are the rows: what the server answered, what the game says the recipe makes, and whether this
-- character has learned it. Kept in FP.db.ghostCheck (the saved variables), to read after a /reload.
---------------------------------------------------------------------------
local GHOST_WAIT = 60 -- seconds given to the server to answer
local ghostFrame = CreateFrame("Frame")

commands["debug ghosts"] = function()
    local T = C_TradeSkillUI
    local asked, answers, total = {}, {}, 0
    ghostFrame:SetScript("OnEvent", function(_, _, itemID, success) answers[itemID] = success end)
    ghostFrame:RegisterEvent("GET_ITEM_INFO_RECEIVED")
    for recipeID, itemID in pairs(FP.RecipeOutputs) do
        total = total + 1
        if not C_Item.GetItemInfo(itemID) then -- asks the server for it when the client has not loaded it
            asked[#asked + 1] = { recipe = recipeID, item = itemID }
        end
    end
    FP:Print(("Asked the server for the items of %d of %d recipes. Results in %d seconds."):format(#asked, total, GHOST_WAIT))
    C_Timer.After(GHOST_WAIT, function()
        ghostFrame:UnregisterEvent("GET_ITEM_INFO_RECEIVED")
        table.sort(asked, function(a, b) return a.recipe < b.recipe end)
        local lines, n = {}, { no = 0, silent = 0, yes = 0, learned = 0, differs = 0 }
        for _, row in ipairs(asked) do
            if not C_Item.GetItemNameByID(row.item) then
                local server = answers[row.item] == nil and "silent" or answers[row.item] and "yes" or "no"
                n[server] = n[server] + 1
                local okOut, out = pcall(T.GetRecipeOutputItemData, row.recipe)
                local okSchematic, schematic = pcall(T.GetRecipeSchematic, row.recipe, false)
                local info = T.GetRecipeInfo(row.recipe)
                local game = okOut and out and (out.itemID or (out.hyperlink and C_Item.GetItemInfoInstant(out.hyperlink))) or nil
                local schematicItem = okSchematic and schematic and schematic.outputItemID or nil
                if info and info.learned then n.learned = n.learned + 1 end
                if (game or schematicItem) and (game or schematicItem) ~= row.item then n.differs = n.differs + 1 end
                lines[#lines + 1] = ("%d\t%d\texists=%s\tgame=%s\tschematic=%s\tlisted=%s\tlearned=%s\tserver=%s"):format(
                    row.recipe, row.item, tostring(C_Item.DoesItemExistByID(row.item)), tostring(game), tostring(schematicItem),
                    tostring(info ~= nil), tostring(info and info.learned or false), server)
            end
        end
        -- Everything the game itself reports for the first few of them and, to compare, for a few whose item did
        -- load: how the game treats a recipe whose item nobody has found yet.
        local samples, plain = {}, {}
        local function Describe(recipeID, itemID, kind)
            local _, link = C_Item.GetItemInfo(itemID) -- nothing at all comes back for an item with no data
            local parts = { kind, "recipe " .. recipeID, "item " .. itemID, "itemLink=" .. tostring(link) }
            for label, t in pairs({ info = T.GetRecipeInfo(recipeID), output = select(2, pcall(T.GetRecipeOutputItemData, recipeID)) }) do
                for k, v in pairs(type(t) == "table" and t or {}) do
                    if type(v) ~= "table" then parts[#parts + 1] = ("%s.%s=%s"):format(label, tostring(k), tostring(v)) end
                end
            end
            table.sort(parts)
            samples[#samples + 1] = table.concat(parts, " | ")
        end
        for _, row in ipairs(asked) do
            if #samples < 6 and not C_Item.GetItemNameByID(row.item) then Describe(row.recipe, row.item, "0 hidden") end
        end
        -- For the found ones, recipes this character has not learned either, so only the item differs.
        for recipeID, itemID in pairs(FP.RecipeOutputs) do
            local info = #plain < 4 and C_Item.GetItemNameByID(itemID) and T.GetRecipeInfo(recipeID)
            if info and not info.learned then plain[#plain + 1] = { recipe = recipeID, item = itemID } end
        end
        for _, row in ipairs(plain) do Describe(row.recipe, row.item, "0 found") end
        FP.db.ghostCheck = { build = (select(2, GetBuildInfo())), at = date("%Y-%m-%d %H:%M"), asked = #asked, total = total, rows = lines,
            samples = samples }
        FP:Print(("Ghost recipes: of %d asked, %d items still have no name. The server said no for %d, gave no answer for %d, said yes for %d."):format(
            #asked, #lines, n.no, n.silent, n.yes))
        FP:Print(("  This character has learned %d of them, and the game names another item than our data for %d."):format(n.learned, n.differs))
        FP:Print("  /reload to save the rows.")
    end)
end
