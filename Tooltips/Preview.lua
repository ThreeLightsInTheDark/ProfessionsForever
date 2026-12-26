local _, FP = ...
local L = FP.L
local UI = FP.UI
local Tips = FP.Tooltips

-- The options' tooltip previewer: a real tooltip docked to the right of the Options window while a Tooltips page is
-- open, drawn by the same code as in game, so every setting shows as it changes. It shows a reagent (Linen Cloth),
-- gear (Red Linen Robe, for the disenchant results), a shopping list row, a learned recipe's row in the recipe list
-- (Bolt of Linen Cloth), an item that teaches a recipe (Pattern: Red Linen Robe), a Waylaid Crate and a Craftsman's
-- Writ (their numbers are real). Every sample is a fixed item, shown by its id and never from the bags, so it looks
-- the same on every character: a piece in the bags may be soulbound, which changes what its tooltip says.
-- The queue and alts are made up (you and your first other character of this faction), so every part shows even
-- with nothing queued. The Disenchant Results and Recipes pages switch to the sample their settings change.

local Preview = {}
Tips.Preview = Preview

local SAMPLES = { "reagent", "gear", "shop", "recipe", "pattern", "crate", "writ" }
local SAMPLE_LABELS = { reagent = "Reagent (Linen Cloth)", gear = "Disenchantable Gear", shop = "Shopping List Row",
    recipe = "Learned Recipe (Bolt of Linen Cloth)", pattern = "Recipe Item (Pattern: Red Linen Robe)" }
-- The sample a page opens on: the one its settings change.
local PAGE_SAMPLES = { tt_disenchant = "gear", tt_recipes = "recipe", tt_lines = "shop" }
local REAGENT = 2589 -- Linen Cloth
local GEAR = 2572 -- Red Linen Robe: what the pattern sample teaches, uncommon and not bound until it is worn
local PATTERN = 2598 -- Pattern: Red Linen Robe
local CRATE = 248684 -- Waylaid Crate: Apprentice Textiles
local WRIT = 264013 -- Craftsman's Writ: Lesser Mana Potion
-- Made-up queued recipes that use it: Bolt of Linen Cloth and Heavy Linen Bandage (2 each), Linen Bandage (1 each).
local BOLT, HEAVY_BANDAGE, BANDAGE = 2996, 2581, 1251
local BOLT_RECIPE = 2963 -- the Bolt of Linen Cloth recipe, for the recipe sample
local PANEL_W = 280

local sample, holdKey = "reagent", false
local panel, tip

-- Your first other character of this faction, for the alts' lines.
local function Alt()
    local me = FP.Alts:GetCharacterKey()
    local keys = {}
    for key, rec in pairs(FP.db.characters) do
        if key ~= me and rec.name and not FP.Alts:IsOtherFaction(rec) then keys[#keys + 1] = key end
    end
    table.sort(keys)
    return keys[1], keys[1] and FP.db.characters[keys[1]]
end

-- What Tips.preview holds while the sample is drawn.
local function Data()
    local meKey = FP.Alts:GetCharacterKey()
    local me = FP.db.characters[meKey]
    local altKey, alt = Alt()
    local groups = { { key = meKey, name = me.name, realm = me.realm, class = me.class, total = 102, list = {
        { name = FP.ItemName(BOLT), crafts = 31, need = 62 },
        { name = FP.ItemName(HEAVY_BANDAGE), crafts = 20, need = 40 },
    } } }
    local alts = { enabled = {}, ignored = {}, enabledTotal = 0 }
    local plan = { itemID = REAGENT, sources = {}, localShort = 0, shortage = 0 }
    if alt then
        groups[2] = { key = altKey, name = alt.name, realm = alt.realm, class = alt.class, total = 75, list = {
            { name = FP.ItemName(BANDAGE), crafts = 75, need = 75 },
        } }
        alts.enabled[1] = { key = altKey, name = alt.name, realm = alt.realm, class = alt.class, count = 66, bank = 26 }
        alts.enabledTotal = 66
        plan.sources[1] = { key = altKey, transfer = 42 }
        plan.localShort, plan.shortage = 69, 27
    end
    -- The alt's queue also makes 40 of it, which comes off the list: Made by Queues. Crafts Into's sample is the bolt.
    local cover = alt and { need = 177, made = 40, by = { [altKey] = { qty = 40, recipes = {
        { name = FP.ItemName(REAGENT), crafts = 40 },
    } } } } or nil
    local craftsInto = { { name = FP.ItemName(BOLT), icon = C_Item.GetItemIconByID(BOLT), need = 20, amount = 40, recipes = {
        { name = C_Spell.GetSpellName(BOLT_RECIPE) or FP.ItemName(BOLT), who = FP.Alts:Label(me) },
    } } }
    local queued = alt and 137 or 102
    -- Who knows the pattern sample's recipe: you do, and the alt lacks the skill.
    local recipeWho = { known = { { label = FP.Alts:Label(me), class = me.class } }, could = {}, later = {} }
    if alt then recipeWho.later[1] = { label = FP.Alts:Label(alt), class = alt.class, rank = 15, need = 25 } end
    return { key = holdKey, itemID = REAGENT, unit = 65, alts = alts, plan = plan, recipeWho = recipeWho,
        queue = { row = { needed = queued, queue = queued, mine = 0, toBuy = 27, cost = 1755 }, groups = groups, cover = cover, craftsInto = craftsInto } }
end

-- The item a sample shows on a tooltip of the game's.
local SAMPLE_ITEMS = { reagent = REAGENT, gear = GEAR, pattern = PATTERN, crate = CRATE, writ = WRIT }

-- A sample's name in the drop list: the crate's and the writ's are their items' names.
local function SampleLabel(s)
    if s == "crate" or s == "writ" then return FP.ItemName(SAMPLE_ITEMS[s]) end
    return L[SAMPLE_LABELS[s]]
end

function Preview:Update()
    if not (panel and panel:IsShown()) then return end
    Tips:Watch(panel, true) -- the sample follows the detail key
    local data = Data()
    local order = sample == "crate" or sample == "writ"
    data.orders = order
    local shop = sample == "shop"
    -- These samples stand for the game's tooltips, whose group ends with the addon's blocks; a row of the addon's
    -- own goes on adding lines to it.
    data.game = sample == "reagent" or sample == "gear" or sample == "pattern" or order
    tip:SetOwner(panel, "ANCHOR_NONE")
    -- A tooltip draws in the TOOLTIP strata, over the options' dropdown menus: keep it with the Options window.
    tip:SetFrameStrata(panel:GetFrameStrata())
    tip:SetFrameLevel(panel:GetFrameLevel() + 1)
    tip:ClearAllPoints()
    tip:SetPoint("TOPLEFT", panel, "BOTTOMLEFT", 0, -4)
    Tips.preview = data
    if shop then
        data.vendor = L["Nearest Trade Goods Vendor"]
        FP.Shop:FillRowTooltip({ itemID = REAGENT, plan = data.plan }, tip)
    elseif sample == "recipe" then
        -- Made up as well: what needs the profession open. 66 Linen Cloth on the alt makes 33 bolts.
        local e = { id = BOLT_RECIPE, name = FP.ItemName(BOLT), learned = true, difficulty = 1 }
        data.recipe = { itemID = BOLT, chance = 0.6, reagents = 1, satisfied = 1, bags = 4, bank = 7, alts = 33 }
        data.source = { trainers = { { npc = "Mira Silkweaver" } } }
        UI.FillRecipeTooltip(e, tip)
    else
        -- Its item info may not be loaded yet: the parts need it, so draw again once it is.
        local id = SAMPLE_ITEMS[sample]
        local item = Item:CreateFromItemID(id)
        if not item:IsItemDataCached() then item:ContinueOnItemLoad(function() Preview:Update() end) end
        tip:SetItemByID(id)
    end
    Tips.preview = nil
    tip:Show()
end

local function Build(options)
    panel = CreateFrame("Frame", "ProfessionsForeverTooltipPreviewPanel", options, "BackdropTemplate")
    panel:SetSize(PANEL_W, 92)
    panel:SetPoint("TOPLEFT", options, "TOPRIGHT", 4, 0)
    UI:Skin(panel, "window")
    local title = UI:Text(panel, 1)
    title:SetPoint("TOPLEFT", 10, -8)
    title:SetText(L["Preview"])
    title:SetTextColor(1, 0.82, 0)

    local dd = UI:Dropdown(panel, PANEL_W - 20, 24, function() return SampleLabel(sample) end, function()
        local items = {}
        for _, s in ipairs(SAMPLES) do
            items[#items + 1] = { text = SampleLabel(s), checked = sample == s, onSelect = function()
                sample = s
                panel.dropdown:Sync()
                Preview:Update()
            end }
        end
        return items
    end)
    dd:SetPoint("TOPLEFT", 10, -30)
    panel.dropdown = dd

    local hold = UI:CheckBox(panel)
    hold:SetPoint("TOPLEFT", 8, -60)
    hold:SetScript("OnClick", function(s)
        holdKey = s:GetChecked() and true or false
        Preview:Update()
    end)
    hold.label = UI:Text(panel, 0)
    hold.label:SetPoint("LEFT", hold, "RIGHT", 4, 0)
    UI:Tooltip(hold, function(t)
        t:AddLine(L["Keeps the sample in its %s view without holding the key."]:format(Tips:KeyName()), 1, 1, 1, true)
    end)
    panel.hold = hold

    tip = CreateFrame("GameTooltip", "ProfessionsForeverTooltipPreview", panel, "GameTooltipTemplate")
    panel:SetScript("OnHide", function()
        tip:Hide()
        Tips:Watch(panel, false)
    end)
    -- Item names and the detail key arrive or change: draw it again.
    Tips.onRefresh[#Tips.onRefresh + 1] = function() Preview:Update() end
end

-- The sample to show, from the layouts' builder when one of its tabs opens.
function Preview:SetSample(s)
    sample = s
    self:Refresh()
end

-- From the Options window when a page is picked or it opens: shown while a Tooltips page is. The Layout page shows
-- its open tab's sample.
function Preview:Sync(page)
    local show = page and (page.key == "tooltips" or page.parent == "tooltips")
    if not show then
        if panel then panel:Hide() end
        return
    end
    if not panel then Build(FP.Options.frame) end
    sample = page.key == "tt_layout" and Tips.Builder:Sample() or PAGE_SAMPLES[page.key] or sample
    panel:Show()
    self:Refresh()
end

-- After any option changes (an options refresher): the Hold box names the detail key, and the sample is drawn again.
-- The sample follows the key itself too; the box keeps its view up while you look at it.
function Preview:Refresh()
    if not (panel and panel:IsShown()) then return end
    panel.dropdown:Sync()
    panel.hold:SetChecked(holdKey)
    panel.hold.label:SetText(L["Hold %s"]:format(Tips:KeyName()))
    self:Update()
end
