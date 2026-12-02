local _, FP = ...
local L = FP.L
local UI = FP.UI

-- What's New: at the first login after an update, a short list of the main changes (the full list is the changelog).
-- It shows every version's notes the player hasn't seen yet, oldest first, with Next stepping on to the newest, so
-- updating past versions (0.10.5 straight to 0.10.8) still shows each one's notes once, and a small update without
-- notes of its own shows nothing. A fresh install only notes the version (FP.freshInstall, Core/Core.lua). /pf whatsnew
-- and the About page's button show the newest notes again. Older and Newer step through the earlier versions' notes.
-- FP.db.whatsNewSeen is the version last logged in with.

-- [version] = { { icon (in Interface\\Icons), heading, text }, ... }. A version without an entry shows nothing.
local NOTES = {
    ["0.11.0"] = {
        { "INV_Misc_Map_01", "Leveling Guides", "The Skill Up Route window now works out a leveling route for your own character: the recipes you know, the ones trainers teach and vendors sell, and the parts worth making on the way. Pick the cheapest route at your prices, the most profit after selling what you make, or the fewest crafts. No other addon needed." },
        { "INV_Crate_01", "A Whole Rank in One Trip", "The rank you are leveling comes first, with everything it takes in total. Queue to Skill N puts all of it on the Crafting Queue, so the Shopping List and Transfer Planner cover it at once. The queue stops each step at the skill it ends at." },
        { "INV_Misc_Book_09", "Before You Learn It", "Pick a profession you have not learned, or one of your other characters', to see its route and what it costs to 300." },
        { "INV_Misc_Coin_02", "What Counts as a Cost", "Options, General, Costs: Materials You Hold Cost Nothing makes every cost count only what you are missing. A leveling step's tooltip shows what its crafts sell for, the best way marked, and its profit or loss." },
        { "INV_Scroll_03", "Trainers, Checked", "Opening a profession trainer records the skill and price it asks, and notes the recipes the built-in data wrongly gave it." },
    },
    ["0.10.6"] = {
        { "INV_Misc_Map_01", "Recipe Scout", "Enter a zone and a window lists the recipes there you haven't learned: from vendors, trainers, quests, and the creatures and chests that drop them, dungeons included, with the skill each needs. Click one to open it, right-click for a waypoint. Shift-click ignores one, the pin keeps the window open, and /pf scout opens it again. Options, General, Recipe Scout chooses what it lists." },
        { "INV_Scroll_03", "Where Recipes Come From", "Recipe tooltips and the recipe panel now name the quest and quest giver for 103 quest recipes, and where a recipe drops. Ctrl-click sets a waypoint to the giver, the drop or the dungeon's entrance when no trainer or vendor is known. Limited supply follows what vendors really sell in Forever." },
        { "INV_Misc_Coin_02", "Search the Auction House", "With the auction house open, a Search button in the recipe panel searches Auctionator's Shopping tab for what the recipe makes and all its reagents." },
        { "Trade_Fishing", "Lure or No Lure", "One-Click Fishing has a lure key: hold Shift, Ctrl or Alt with the Fishing Key to cast without a lure, or, with Automatically Apply Your Best Lure off, to put one on just this once. Options, One-Click Fishing." },
        { "INV_Misc_Note_01", "Your Language, Your Font", "The default font is now the game's own for your client's language, so Korean, Chinese and Russian text shows. Options, Theme, Font." },
        { "INV_Misc_Gift_02", "And More", "Shift-click in the addon's windows only links or searches, as it does everywhere else; Shift-click a recipe to track it. Crates and Writs' Fill counts down, and a pile of fixes. The changelog has every detail." },
    },
    ["0.10.5"] = {
        { "INV_Crate_01", "Crates and Writs", "A new window (footer, quick button or /pf crates) lists the Waylaid Crates and Craftsman's Writs your characters hold, the cheapest way to fill each, and what that costs per Merchant's Favor or per reputation. Queue, Shop and Waypoint buttons do the rest, and Buy Crates and Buy Writs show which ones are worth buying at the auction house. Crate and writ tooltips show the same." },
        { "INV_Misc_Book_09", "Who Teaches It, Who Sells It", "Trainers are now built in for 465 recipes, up from 32, and vendors for 725, no Questie needed. That includes Forever's own trainers and recipes, the dungeon trainers and the specialization trainers. Recipe tooltips show the skill and cost a trainer asks." },
        { "INV_Misc_Gem_Variety_01", "New and Changed in Forever", "A glowing infinity marks recipes that are new in Forever (gold) or changed in Forever (blue). The recipe's tooltip says what changed: reagents, result, trainer skill or trainer cost." },
        { "INV_Misc_PocketWatch_01", "How Old Are Those Prices?", "With Auctionator, the shopping list, Crates and Writs, Disenchanting Mode and the cost and profit tooltips say when the auction house was last scanned, in red once it's old. The shopping list now keeps Auctionator's list in sync on its own, so the Send to Auctionator button is gone." },
        { "INV_Letter_15", "A Sharper Transfer Planner", "Mail puts short stacks together and attaches the fewest it can, and fills in the subject. Withdraw from Bank and Collect from Mailbox also fetch what this character has to send." },
        { "INV_Misc_Gift_02", "And More", "Stop Queue as its own button, a click on a queued recipe opens it, your specialization on the Overview, Darkmoon Faire and neutral vendors for both factions, Older and Newer buttons right here, and a pile of fixes. The changelog has every detail." },
    },
    ["0.10.3"] = {
        { "INV_Fabric_Linen_02", "Your Alts' Queues Work Together", "Hover an item to see how many your crafting queues need, how many you still have to buy, and which of your characters' queues are making it. Queue bolts on your tailor and your engineer's shopping list drops them and lists the cloth instead. Ore says what it smelts into, and Queue Needed queues exactly what's missing in one click." },
        { "INV_Enchant_EssenceMagicLarge", "Queue Your Enchants", "Queue an enchant with a quantity to plan and shop for its materials. Each one you apply with the Enchant button comes off the queue." },
        { "INV_Misc_Gift_02", "And More", "\"On Shopping List\" on item tooltips, how many a craft makes on the recipe icon, a smarter auction verdict when disenchanting, crafted reagents priced at their crafting cost, options in categories with a live tooltip preview, and a pile of fixes. The changelog has every detail." },
    },
    ["0.10.2"] = {
        { "Spell_Fire_Fire", "Set Up Camp", "A new Camp window (footer, quick button or /pf camp) lists every camp feature you hold, can craft, have on an alt or haven't learned yet. Place them with one click, and the shared cooldowns sit right at the top." },
        { "Trade_Fishing", "One-Click Fishing", "Bind one key: it puts on your fishing gear, best pole and lure, casts, and catches when the fish bites. Your normal gear goes back on when you mount or stop fishing, and bites are louder so you don't miss the splash." },
        { "INV_Misc_Coin_02", "Send Stuff by Hand", "The Transfer Planner's letter button opens Manual Transfers: send an alt an item or some gold, or ask one to send you something. Drop a stack from your bags straight on the window. At the mailbox, Mail attaches exactly the right amount, splitting stacks for you. You can ask for gear from Disenchanting Mode too." },
        { "INV_Misc_Key_03", "Keys for Your Quick Buttons", "Bind a key to any window, to Disenchanting Mode or to each of your professions. Hover a button and press a key to bind it (/pf bind). New Overview and Settings buttons, plus rows or columns, growing from any corner." },
        { "INV_Misc_Note_01", "Your Queue on Item Tooltips", "Hover an item and see how many your crafting queues need and how many you still have to buy. Hold Shift for who needs it and for which recipes." },
        { "INV_Fabric_Silk_02", "Smarter Reagent Prices", "A crafted reagent costs whichever is cheaper, buying it or making it. A Bolt of Silk Cloth is priced at four Silk Cloth when that's less, and Cost to Craft shows what it's made from." },
        { "INV_Misc_Wrench_01", "Options, Sorted", "The options are now in categories, and a new Tooltips section lets you switch every line on or off and drag the blocks into any order, with a live preview beside it." },
        { "INV_Misc_Gift_02", "And More", "A two-row footer when it fills up, a Disenchanting footer cell, a note when a newer version is out, and a pile of fixes. The changelog has every detail." },
    },
    ["0.10.0"] = {
        { "INV_Enchant_DustStrange", "Disenchanting Mode", "Hit the dust icon on the Enchanting tab and your recipes turn into a list of everything you could disenchant. See what each piece might give, whether it's worth more vendored, disenchanted or on the auction house, and zap it right there. Your alts' gear shows up too." },
        { "INV_Enchant_EssenceMagicLarge", "Disenchant advice on tooltips", "Hover a weapon or armor piece and it'll tell you whether to disenchant, vendor or auction it. Every disenchant you do gets recorded, so over time you'll see how the real drops stack up against the odds." },
        { "INV_Scroll_03", "Check in on your alts", "Pick any of your characters on the Overview to browse their recipes, and queue crafts for them. Whoever's holding the materials gets told what to mail over." },
        { "INV_Misc_Bag_10", "A shopping list that keeps itself", "Whatever your queues are short of lands on the list on its own, shared across all your characters on the same faction. Your old lists came along for the ride." },
        { "INV_Letter_01", "Mail counts now", "Stuff sitting in a mailbox counts as yours. At the mailbox, the Transfer Planner mails your alts what they need and grabs what your queue needs in one click." },
        { "INV_Misc_Gear_01", "A smarter crafting queue", "Queue something and the bits it needs get queued first. Short on materials? It won't burn them all on the first step and leave the final craft hanging." },
        { "INV_Misc_PocketWatch_01", "Quick buttons", "A little bar that opens your cooldowns, Transfer Planner, shopping list, queue and Disenchanting Mode without the main window, each with a count of what's waiting. It can have a button for each of your professions too. Drag it wherever you like." },
        { "INV_Misc_Map_01", "Tidier windows", "The queue, Transfer Planner and shopping list share one row of buttons, the side windows all match in width, and docked windows never fall off the screen. With the main window closed, they cozy up to the mailbox or bank instead." },
        { "INV_Misc_Gift_02", "And a whole lot more", "Recipe Search, the Skill Up Route (with SkillUp Forever), trainer and vendor locations without needing Questie, an Integrations page, and a pile of fixes. The changelog has every last detail." },
    },
}

local VERSION = C_AddOns.GetAddOnMetadata("ProfessionsForever", "Version")

-- Whether version a comes before version b ("0.9.4" before "0.10.0": compared number by number, not as text).
local function Before(a, b)
    local x, y = {}, {}
    for n in tostring(a):gmatch("%d+") do x[#x + 1] = tonumber(n) end
    for n in tostring(b):gmatch("%d+") do y[#y + 1] = tonumber(n) end
    for i = 1, math.max(#x, #y) do
        local p, q = x[i] or 0, y[i] or 0
        if p ~= q then return p < q end
    end
    return false
end

-- The newest version with notes that is no newer than this one and newer than `after` (nil: any); nil when none.
local function NewestNotes(after)
    local best
    for v in pairs(NOTES) do
        if not Before(VERSION, v) and (not after or Before(after, v)) and (not best or Before(best, v)) then best = v end
    end
    return best
end

-- The oldest version with notes that is no newer than this one and newer than `after`; nil when none.
local function OldestNotes(after)
    local best
    for v in pairs(NOTES) do
        if not Before(VERSION, v) and Before(after, v) and (not best or Before(v, best)) then best = v end
    end
    return best
end

-- The versions with notes, up to this one, oldest first.
local function Versions()
    local out = {}
    for v in pairs(NOTES) do
        if not Before(VERSION, v) then out[#out + 1] = v end
    end
    table.sort(out, Before)
    return out
end

local W, PAD, GAP = 500, 18, 12
local ICON, ICON_GAP = 34, 12 -- each highlight's icon, and the room between it and the text
local LOGO = 40

local frame

local function Create()
    local f = CreateFrame("Frame", "ProfessionsForeverWhatsNew", UIParent, "BackdropTemplate")
    f:SetWidth(W)
    f:SetPoint("CENTER", 0, 40)
    -- Strata: set each time it opens (UI:ShowWhatsNew). Toplevel brings it to the front on a click.
    f:SetToplevel(true)
    f:SetMovable(true)
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    f.libTitleH = PAD + LOGO + 10 -- EllesmereUI's title strip ends at the rule under the logo and title
    UI:Skin(f, "window", true) -- a solid layer under the skin, as the options window has, so see-through skins stay readable
    tinsert(UISpecialFrames, "ProfessionsForeverWhatsNew") -- Escape closes it
    f.logo = f:CreateTexture(nil, "ARTWORK")
    f.logo:SetSize(LOGO, LOGO)
    f.logo:SetPoint("TOPLEFT", PAD, -PAD)
    f.logo:SetTexture(FP.ICON)
    f.title = UI:Text(f, 3)
    f.title:SetPoint("BOTTOMLEFT", f.logo, "RIGHT", 12, 1) -- title and welcome together centred on the logo
    f.title:SetWidth(W - 2 * PAD - LOGO - 12)
    f.title:SetTextColor(1, 0.82, 0)
    -- Under it, the options banner's welcome with the character's name in their class color.
    f.welcome = UI:Text(f, 0)
    f.welcome:SetPoint("TOPLEFT", f.logo, "RIGHT", 12, -2)
    local r, g, b = FP.Alts:ClassColor(select(2, UnitClass("player")))
    f.welcome:SetText(L["Welcome back, %s"]:format(RGBToColorCode(r, g, b) .. FP.Alts:PlayerName() .. "|r"))
    -- Behind the logo and title, the options banner's accent glow fading to the right, with a thin accent line under it.
    -- Placed inside the skin's border each time it opens (UI:ShowWhatsNew).
    f.glow = f:CreateTexture(nil, "BACKGROUND", nil, 1)
    f.glow:SetTexture(UI.FADE)
    f.rule = f:CreateTexture(nil, "ARTWORK")
    f.rule:SetHeight(1)
    f.lines = {}
    -- The notes of the versions before and after the one shown.
    local function Step(by)
        local versions = Versions()
        for i, v in ipairs(versions) do
            if v == f.version then return UI:ShowWhatsNew(versions[i + by]) end
        end
    end
    -- Got It, or "Next: 0.10.8" while stepping through the notes missed since the last login (f.unseenTo, set at login).
    f.ok = UI:Button(f, L["Got It"], 130, 24, function()
        if f.unseenTo and Before(f.version, f.unseenTo) then return Step(1) end
        f:Hide()
    end)
    f.ok:SetPoint("BOTTOM", 0, PAD)
    -- Closing it (Escape too) ends the stepping.
    f:SetScript("OnHide", function() f.unseenTo = nil end)
    f.older = UI:Button(f, L["Older"], 90, 24, function() Step(-1) end)
    f.older:SetPoint("BOTTOMLEFT", PAD, PAD)
    f.newer = UI:Button(f, L["Newer"], 90, 24, function() Step(1) end)
    f.newer:SetPoint("BOTTOMRIGHT", -PAD, PAD)
    f:Hide()
    return f
end

-- The header's glow and line: inside the skin's border, in the accent color. Again on a skin or accent change.
local function ApplyLook(f)
    local a = UI:GetAccent()
    local edge = UI:WindowEdge()
    f.glow:ClearAllPoints()
    f.glow:SetPoint("TOPLEFT", edge, -edge)
    f.glow:SetPoint("TOPRIGHT", -edge, -edge)
    f.glow:SetHeight(f.libTitleH - edge)
    f.rule:ClearAllPoints()
    f.rule:SetPoint("TOPLEFT", edge, -f.libTitleH)
    f.rule:SetPoint("TOPRIGHT", -edge, -f.libTitleH)
    f.glow:SetVertexColor(a[1], a[2], a[3], 0.32)
    f.rule:SetColorTexture(a[1], a[2], a[3], 0.6)
end

-- Shows the notes for `version` (the newest ones without it); false when there are none.
function UI:ShowWhatsNew(version)
    version = version or NewestNotes()
    local notes = NOTES[version]
    if not notes then return false end
    frame = frame or Create()
    local f = frame
    f.version = version
    local versions = Versions()
    f.older:SetActive(version ~= versions[1])
    f.newer:SetActive(version ~= versions[#versions])
    f.title:SetText(L["What's New in ProfessionsForever %s"]:format(version))
    local nextVersion
    for i, v in ipairs(versions) do
        if v == version then nextVersion = versions[i + 1] end
    end
    if f.unseenTo and Before(version, f.unseenTo) then
        f.ok:SetLabel(L["Next: %s"]:format(nextVersion))
    else
        f.ok:SetLabel(L["Got It"])
    end
    ApplyLook(f)
    local textW = W - 2 * PAD - ICON - ICON_GAP
    local y = PAD + LOGO + 10 + 1 + GAP + 4
    for i, note in ipairs(notes) do
        local line = f.lines[i]
        if not line then
            line = { head = UI:Text(f, 1), body = UI:Text(f, 0), icon = f:CreateTexture(nil, "ARTWORK") }
            line.icon:SetSize(ICON, ICON)
            UI.TrimIcon(line.icon)
            line.head:SetTextColor(1, 0.82, 0)
            line.body:SetTextColor(0.85, 0.85, 0.85)
            line.body:SetJustifyH("LEFT")
            for _, t in ipairs({ line.head, line.body }) do t:SetWidth(textW) t:SetWordWrap(true) end
            f.lines[i] = line
        end
        line.icon:SetTexture("Interface\\Icons\\" .. note[1])
        line.head:SetText(L[note[2]])
        line.body:SetText(L[note[3]])
        line.icon:ClearAllPoints()
        line.icon:SetPoint("TOPLEFT", PAD, -y)
        line.head:ClearAllPoints()
        line.head:SetPoint("TOPLEFT", line.icon, "TOPRIGHT", ICON_GAP, 0)
        line.body:ClearAllPoints()
        line.body:SetPoint("TOPLEFT", line.head, "BOTTOMLEFT", 0, -3)
        for _, t in pairs(line) do t:Show() end
        y = y + math.max(ICON, line.head:GetStringHeight() + 3 + line.body:GetStringHeight()) + GAP
    end
    for i = #notes + 1, #f.lines do
        for _, t in pairs(f.lines[i]) do t:Hide() end
    end
    f:SetHeight(y + 24 + PAD + 4)
    -- Opened from the options (About, What's New), it goes on the options window's strata, above it. Otherwise under
    -- DIALOG, where other addons' own What's New windows and the game's popups come up at login too: sharing a strata
    -- with them interleaves the two windows' layers.
    local options = FP.Options.frame
    f:SetFrameStrata(options and options:IsShown() and options:GetFrameStrata() or "HIGH")
    f:Show()
    f:Raise()
    return true
end

-- First login after an update: every version's notes since the version last logged in with, once, oldest first, with
-- Next stepping on to the newest. A player from before What's New existed has no version noted, so gets only the newest
-- notes. Waits for the loading screen to settle and for combat to end, so it never comes up mid-fight.
local function Check()
    local db = FP.db
    local seen = db.whatsNewSeen
    if seen == VERSION then return end
    db.whatsNewSeen = VERSION
    if FP.freshInstall then return end -- a new install has nothing to compare with
    local newest = NewestNotes(seen)
    if not newest then return end
    frame = frame or Create()
    frame.unseenTo = newest
    UI:ShowWhatsNew(seen and OldestNotes(seen) or newest)
end

local waiting
FP:RegisterEvent("PLAYER_ENTERING_WORLD", function()
    if waiting ~= nil then return end
    waiting = true
    C_Timer.After(3, function()
        if InCombatLockdown() then return end -- PLAYER_REGEN_ENABLED below picks it up
        waiting = false
        Check()
    end)
end)
FP:RegisterEvent("PLAYER_REGEN_ENABLED", function()
    if waiting then
        waiting = false
        Check()
    end
end)

-- A skin or accent change while the window is open (UI:ApplySkin).
function UI:RefreshWhatsNew()
    if frame and frame:IsShown() then ApplyLook(frame) end
end
