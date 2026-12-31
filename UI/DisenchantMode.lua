local _, FP = ...
local L = FP.L
local UI = FP.UI

-- Disenchanting Mode: on the Enchanting tab, the recipe list and recipe panel give way to the disenchantable items in
-- your bags, bank and mailbox (the bank as of your last visit while it is closed). Picking one shows what it may give and what that is worth, and the
-- Disenchant button casts Disenchant on it. Core/Disenchant.lua finds the items and calculates their values.
-- With "Show Other Characters" on (the Filters menu), your other characters' unbound gear follows, grouped by
-- character, to show what they could mail you; those rows can't be disenchanted from here. The search, sort, category,
-- row spacing and filter rows are the recipe list's (UI/Common/ListHeader.lua).
-- On another character's Enchanting (Alts/AltProfessions.lua) it lists the gear of yours you could mail them to
-- disenchant instead: unbound items only, and no Disenchant button.
-- The mode has three views, picked under Back to Recipes: Items (the above), and Seen Results and Log
-- (UI/DisenchantHistory.lua), which show what your recorded disenchants gave on one panel across the window.

local ENCHANTING = FP.ENCHANTING
local QUALITY_FILTER = { [2] = "deShowUncommon", [3] = "deShowRare", [4] = "deShowEpic" }
local MODE_ICON = "Interface\\Icons\\INV_Enchant_DustStrange" -- the Overview card's Disenchanting Mode icon
local BANK_COLOR = "|cff4dccff" -- the bank and the mailbox

UI.deMode = false
-- What the mode's three files share (this one, UI/DisenchantList.lua and UI/DisenchantDetail.lua): the helpers below,
-- exported at the end of them, and
--   items: the disenchantable items found (DE:Scan, DE:ScanOthers);
--   display: the rows shown, group headers and items;
--   selectedKey: the selected item (Key below);
--   following: the mailbox piece being collected, so the selection follows it into the bags. The game takes it out
--     of the mailbox a moment before it shows in the bags; meanwhile the selection stays on it (Selected) instead of
--     moving on. Dropped once it lands, when another row is clicked, or when it never arrives (the detail panel's
--     FOLLOW_WAIT after its turn to be taken);
--   followRow: where its row was, for the next piece to be picked if it never arrives;
--   view: the view shown, "items", "seen" or "log". Turning the mode on starts on the items.
local Mode = { items = {}, display = {}, view = "items" }
UI.DEMode = Mode

-- What the selection is kept by: the item itself, so it stays on the same item when the bags are sorted or it is
-- moved, and the Disenchant button never ends up aimed at whatever took its slot. Another character's gear from
-- Syndicator has no GUID and is kept by its stand-in id (DE:ScanOthers).
local function Key(it) return it.guid or it.id or (it.bag .. ":" .. it.slot) end

-- The character holding another character's item, and the current one, as labels (full names: two characters can
-- share a first name on Forever).
local function OwnerName(it) return FP.Alts:Label(FP.db.characters[it.owner]) end
local function MyName() return FP.Alts:Label(FP.Alts:Current()) end

-- The character whose Enchanting is being viewed, when the mode lists gear to send them; nil on your own Enchanting.
local function Recipient()
    local viewing = FP.AltProfs.viewing
    return viewing and viewing.skillLine == ENCHANTING and viewing or nil
end

-- Where the window was before OpenDisenchantFor showed an enchanter's gear, for the toggle to go back to:
-- { shown, page, viewing = { key, skillLine } of another character's profession shown then }. Kept while the mode
-- shows an enchanter's gear, so picking another enchanter still goes back to the same place; dropped once it is off.
local returnTo

-- Another character's piece of gear the current character asked it for in the transfer plan (Alts/Outgoing.lua).
-- Only pieces with a GUID can be asked for: Syndicator's rows have none until that character logs in once.
local function InPlan(it)
    return it.owner and it.guid and FP.Outgoing:GearAsked(FP.Alts:GetCharacterKey(), it.owner, it.guid) or false
end

-- True when the recipient is of the other faction, so nothing can be mailed to them.
local function OtherFaction(recipient)
    return FP.Alts:IsOtherFaction(FP.db.characters[recipient.key])
end

local function QualityHex(q)
    local c = ITEM_QUALITY_COLORS[q]
    return c and c.hex or "|cffffffff"
end

---------------------------------------------------------------------------
-- Warnings
---------------------------------------------------------------------------
-- Reasons to think twice before disenchanting an item. Each check returns a warning line for the item, or nil. A
-- warning puts an icon on the item's row and a line in its tooltip, shows in red in the detail panel, and makes the
-- Disenchant button ask first. A new kind of warning is a new check here.
local WARNING_CHECKS = {
    function(it) return it.sets and L["Part of equipment set: %s"]:format(table.concat(it.sets, ", ")) end,
}

local function Warnings(it)
    local out = {}
    for _, check in ipairs(WARNING_CHECKS) do
        local text = check(it)
        if text then out[#out + 1] = text end
    end
    return out
end

local function AddWarningLines(tip, warnings)
    for _, text in ipairs(warnings) do tip:AddLine(text, 1, 0.3, 0.3, true) end
end

---------------------------------------------------------------------------
-- Values
---------------------------------------------------------------------------
local function Values(it) return FP.Disenchant:Values(it.tableID, it.sellPrice, it.itemID, it.bound, it.link) end

-- Whether the Filters menu lets an item through.
local function Passes(it)
    local db = FP.db
    if it.owner and not db.deShowOthers then return false end
    if it.inBank and not db.deShowBank then return false end
    if it.inMail and not db.deShowMail then return false end
    local q = QUALITY_FILTER[it.quality]
    if q and not db[q] then return false end
    if db.deHideSets and it.sets then return false end
    if db.deWorthOnly and FP.Prices:Available() then
        it.values = it.values or Values(it)
        if it.values.best ~= "disenchant" then return false end
    end
    return true
end

-- Where an item is: "bags", "bank" or "mail".
local function Place(it) return it.inBank and "bank" or it.inMail and "mail" or "bags" end

local function Selected()
    for _, it in ipairs(Mode.items) do
        if Key(it) == Mode.selectedKey then return it end
    end
    if Mode.following and Key(Mode.following) == Mode.selectedKey then return Mode.following end -- between the mailbox and the bags
end

Mode.BANK_COLOR = BANK_COLOR
Mode.Key, Mode.OwnerName, Mode.MyName, Mode.Recipient, Mode.InPlan, Mode.OtherFaction = Key, OwnerName, MyName, Recipient, InPlan, OtherFaction
Mode.QualityHex, Mode.Warnings, Mode.AddWarningLines, Mode.Values, Mode.Passes, Mode.Place = QualityHex, Warnings, AddWarningLines, Values, Passes, Place
Mode.Selected = Selected

---------------------------------------------------------------------------
-- Mode
---------------------------------------------------------------------------
-- While the mode is on, whatever changes its list rescans it, a frame later: by then the game's own mail window has
-- shown or hidden, which the Mail button goes by. Several in one frame (items loading arrive in bursts) rescan once.
local queued
local function Rescanned()
    if queued or not UI.deMode then return end -- these events come in bursts all session; only the mode cares
    queued = true
    C_Timer.After(0, function()
        queued = false
        UI:UpdateDisenchantMode(true)
    end)
end
-- GET_ITEM_INFO_RECEIVED: another character's item the game hadn't loaded yet (DE:ScanOthers asks for it).
for _, e in ipairs({ "BAG_UPDATE_DELAYED", "BANKFRAME_OPENED", "BANKFRAME_CLOSED", "EQUIPMENT_SETS_CHANGED", "MAIL_SHOW",
    "MAIL_CLOSED", "GET_ITEM_INFO_RECEIVED" }) do
    FP:RegisterEvent(e, Rescanned)
end

-- Redraws the view shown: the Seen Results or Log panel, or the item list and its detail panel; `rescan` re-reads
-- the bags first.
-- In combat it waits for the end of it: the window is minimized then, and the detail panel holds the secure cast
-- button, so the game blocks showing or hiding its parts (a bag change in a fight got here).
local afterCombat
function UI:UpdateDisenchantMode(rescan)
    local f = self.frame
    if not (self.deMode and f and f.deLeft) then return end
    if InCombatLockdown() then
        afterCombat = true
        return
    end
    if Mode.view ~= "items" then return Mode.UpdateHistory() end
    if rescan then Mode.Rescan() end
    f.deLeft.header:Sync()
    Mode.UpdateList()
    Mode.UpdateDetail()
end

FP:RegisterEvent("PLAYER_REGEN_ENABLED", function()
    if not afterCombat then return end
    afterCombat = false
    UI:UpdateDisenchantMode(true)
end)

-- Shows the mode's panels in place of the recipe ones while it is on and the recipes page is shown.
function UI:ApplyDisenchantMode()
    local f = self.frame
    if not f then return end
    local recipes = self.page == "recipes"
    local on = self.deMode and recipes
    f.left:SetShown(recipes and not on)
    f.right:SetShown(recipes and not on)
    if f.deLeft then
        local items = on and Mode.view == "items"
        f.deLeft:SetShown(items)
        f.deRight:SetShown(items)
        if f.deHistory then f.deHistory:SetShown(on and not items) end -- made when first shown
        for _, p in ipairs({ f.deLeft, f.deHistory }) do
            for view, b in pairs(p.views) do UI.SetSelected(b, view == Mode.view) end
        end
    end
    if f.deModeBtn then UI.SetSelected(f.deModeBtn, on) end
    if f.footer then UI.SetSelected(f.footer.disenchant, on) end
    FP.Launcher:RefreshSelection()
end

function UI:SetDisenchantMode(on)
    on = on and true or false
    local f = self.frame
    if self.deMode == on or not f then return end
    self.deMode = on
    if not on then returnTo = nil end
    if on then
        Mode.view = "items"
        if not f.deLeft then
            Mode.CreateLeft(f)
            Mode.CreateRight(f)
        end
        f.deLeft.scroll.barScrollTo(0)
    end
    self:ApplyDisenchantMode()
    self:UpdateDisenchantMode(true)
end

-- Switches between the mode's views.
function UI:SetDisenchantView(view)
    local f = self.frame
    if Mode.view == view then return end
    Mode.view = view
    if view ~= "items" and not f.deHistory then Mode.CreateHistory(f) end
    self:ApplyDisenchantMode()
    self:UpdateDisenchantMode(true)
end

-- The top of the mode's left side, the same on the item list and on the Seen Results and Log panel, which lies over
-- it: the way back, in gold so it can't be missed, and the three view buttons under it. Both are placed against the
-- recipe list's panel, so they sit in the same place on either.
local VIEWS = {
    { "items", "Items", "The gear you can disenchant, what each may give and what that is worth." },
    { "seen", "Seen Results", "What your recorded disenchants gave, by kind of item, next to the chances and amounts in the addon's data." },
    { "log", "Log", "Every disenchant your characters did, newest first." },
}
local VIEW_GAP = 4
function Mode.CreateTop(p, f)
    p.back = UI:Button(p, "< " .. L["Back to Recipes"], 10, 24, function() UI:SetDisenchantMode(false) end)
    p.back:SetPoint("TOPLEFT", f.left, "TOPLEFT", 6, -7)
    p.back:SetPoint("TOPRIGHT", f.left, "TOPRIGHT", -6, -7)
    p.back.text:SetTextColor(1, 0.82, 0)
    UI:Tooltip(p.back, L["Leave Disenchanting Mode and show the Enchanting recipes again."])
    local bar = CreateFrame("Frame", nil, p)
    bar:SetHeight(22)
    bar:SetPoint("TOPLEFT", p.back, "BOTTOMLEFT", 0, -VIEW_GAP)
    bar:SetPoint("TOPRIGHT", p.back, "BOTTOMRIGHT", 0, -VIEW_GAP)
    p.views = {}
    local buttons = {}
    for i, v in ipairs(VIEWS) do
        local b = UI:Button(bar, L[v[2]], 10, 22, function()
            UI.TabSound()
            UI:SetDisenchantView(v[1])
        end)
        UI:Tooltip(b, L[v[3]], "ANCHOR_BOTTOM")
        p.views[v[1]], buttons[i] = b, b
    end
    -- Three equal buttons across the bar, whatever its width.
    local function Place(_, width)
        local w = (width - (#buttons - 1) * VIEW_GAP) / #buttons
        for i, b in ipairs(buttons) do
            b:SetWidth(w)
            b:SetPoint("LEFT", bar, "LEFT", (i - 1) * (w + VIEW_GAP), 0)
        end
    end
    bar:SetScript("OnSizeChanged", Place)
    Place(bar, f.left:GetWidth() - 12)
end
Mode.TOP_HEIGHT = 7 + 24 + VIEW_GAP + 22 -- from the panel's top edge to the view buttons' bottom edge

-- An icon on the Overview's Enchanting card that opens Enchanting straight into the mode: your own once you know
-- Disenchant (it casts Enchanting, as the card does, since addon code can't open a profession), or another
-- character's (gear to send them). Sits left of `last`, the card's leftmost spell button, or at its top right.
-- Returns the icon when shown.
local pendingAt -- when a card icon started opening your own Enchanting; the mode turns on once it is shown

function UI:SyncDisenchantCardButton(card, p, last)
    local show = p.skillLine == ENCHANTING and not p.learnable and (p.alt ~= nil or IsPlayerSpell(FP.Disenchant.SPELL))
    local b = card.deBtn
    if not b then
        if not show then return end
        b = self:Button(card, "", 24, 24, function(s, btn)
            if btn == "RightButton" then return end
            if s.altKey then
                UI:OpenDisenchantFor(s.altKey)
            else
                pendingAt = GetTime()
                UI.OnProfessionOpenerClick(s, btn)
                UI:QueueRefresh()
            end
        end, "up")
        b.icon = b:CreateTexture(nil, "ARTWORK")
        b.icon:SetPoint("TOPLEFT", 2, -2)
        b.icon:SetPoint("BOTTOMRIGHT", -2, 2)
        UI.TrimIcon(b.icon)
        b.icon:SetTexture(MODE_ICON)
        self:Tooltip(b, function(tip, s)
            tip:AddLine(L["Disenchanting Mode"], 1, 1, 1)
            local rec = s.altKey and FP.db.characters[s.altKey]
            tip:AddLine(rec and L["Opens %s's Enchanting with the gear in your bags you could send them to disenchant."]:format(rec.name)
                or L["Opens Enchanting with the gear in your bags that can be disenchanted."], 0.8, 0.8, 0.8, true)
        end)
        card.deBtn = b
    end
    b:SetShown(show)
    if not show then return end
    self:SetProfessionOpener(b, p) -- the same cast as the card, or nothing for another character's
    b:ClearAllPoints()
    if last and last:IsShown() then b:SetPoint("RIGHT", last, "LEFT", -4, 0)
    else b:SetPoint("TOPRIGHT", card, "TOPRIGHT", -8, -8) end
    return b
end

-- True for a few seconds after a card icon or the quick button started opening your own Enchanting.
function UI:DisenchantPending()
    return pendingAt ~= nil and GetTime() - pendingAt < 5
end

-- Disenchanting Mode for a character without Enchanting: the gear in your bags you could send `key`, by default your
-- best enchanter.
function UI:OpenDisenchantFor(key)
    if InCombatLockdown() then return FP:Print(L["Cannot do that in combat."]) end
    key = key or (FP.Disenchant:Recipients()[1] or {}).key
    if not key then return FP:Print(L["None of your characters has Enchanting."]) end
    local back = returnTo
    if not (self.deMode and Recipient()) then
        local f, v = self.frame, FP.AltProfs.viewing
        back = { shown = f ~= nil and f:IsShown(), page = self.page,
            viewing = v and { key = v.key, skillLine = v.skillLine } }
    end
    if FP.AltProfs:View(key, ENCHANTING) then -- turns the mode off first, which drops returnTo
        self:SetDisenchantMode(true)
        returnTo = back
    end
end

-- The toggle, leaving an enchanter's gear: back to where OpenDisenchantFor came from (closed, the Overview, your own
-- profession or another character's). Entered from that enchanter's recipes (their header button), back to those.
local function LeaveDisenchantFor()
    local back = returnTo
    if not back then return UI:SetDisenchantMode(false) end
    if not back.shown then return FP:Close() end -- the window was closed before: OnHide leaves the mode and the alt
    if back.viewing then return FP.AltProfs:View(back.viewing.key, back.viewing.skillLine) end
    FP.AltProfs:Stop() -- turns the mode off
    UI:Show(back.page)
end

-- A menu of your enchanters under `anchor`, each opening Disenchanting Mode for them, then the main enchanter choice.
function UI:OpenDisenchantRecipientMenu(anchor)
    local items, to = {}, self.deMode and Recipient()
    local recipients = FP.Disenchant:Recipients()
    local function Name(r) return ("%s (%d)"):format(FP.Alts:Colored(r.rec.class, FP.Alts:Label(r.rec)), r.rank) end
    for _, r in ipairs(recipients) do
        items[#items + 1] = { text = Name(r), checked = to and to.key == r.key, dim = r.otherFaction,
            onSelect = function() UI:OpenDisenchantFor(r.key) end }
    end
    -- The main enchanter: picked here, the menu stays open with the tick moved.
    items[#items + 1] = { text = L["Main Enchanter"] .. ":", dim = true, keepOpen = true } -- a heading: clicking it does nothing
    local choices = {}
    local function Choice(text, key)
        local item = { text = text, indent = 1, checked = FP.db.mainEnchanter == key, keepOpen = true }
        item.onSelect = function()
            FP.Disenchant:SetMainEnchanter(key)
            for _, c in ipairs(choices) do c.checked = c == item end
        end
        choices[#choices + 1] = item
        items[#items + 1] = item
    end
    Choice(L["Automatic (Highest Skill)"], nil)
    for _, r in ipairs(FP.Disenchant:Enchanters(true)) do Choice(Name(r), r.key) end
    self:OpenMenu(anchor, items, 220)
end

-- The quick button and /pf de. Without Enchanting: the gear to send your best enchanter, or back from it. With
-- it: switches the mode while your Enchanting is shown in the window, and otherwise turns it on once Enchanting is
-- shown. `casting`: the quick button's secure cast is opening Enchanting (TRADE_SKILL_SHOW then shows the window).
-- Addon code can't open a profession, so when Enchanting isn't open and nothing casts it, the mode waits a few seconds
-- for it (a macro: /cast Enchanting, then /pf de), then says how to open it.
function UI:ToggleDisenchantMode(casting)
    if InCombatLockdown() then return FP:Print(L["Cannot do that in combat."]) end
    local f = self.frame
    local shown = f and f:IsShown() and self.page == "recipes"
    if not IsPlayerSpell(FP.Disenchant.SPELL) then
        if self.deMode and Recipient() and shown then return LeaveDisenchantFor() end
        return self:OpenDisenchantFor()
    end
    local base = C_TradeSkillUI.GetBaseProfessionInfo()
    local onEnchanting = base and base.professionID == ENCHANTING and not FP:IsReadOnly()
    -- A cast that opened Enchanting at once has shown the window already: the click asked for the mode, so it never
    -- turns off a mode left on by a minimized window.
    if onEnchanting and shown then return self:SetDisenchantMode(casting or not self.deMode) end
    pendingAt = GetTime()
    if onEnchanting then return self:Show("recipes") end
    if casting then return end
    local started = pendingAt
    C_Timer.After(1, function()
        if pendingAt == started then FP:Print(L["Open Enchanting first, or put /cast Enchanting before /pf de in a macro."]) end
    end)
end

function UI:QuickDisenchantClick(button, btn)
    if btn == "RightButton" then
        if not IsPlayerSpell(FP.Disenchant.SPELL) and not InCombatLockdown() then self:OpenDisenchantRecipientMenu(button) end
        return
    end
    -- The quick button and its key (UI/Launcher.lua) put the window away while it shows the mode, as a profession's
    -- button does; the footer's cell, in the window itself, switches the mode.
    if button.wasShowingMode then return self:PutAway() end
    self:ToggleDisenchantMode(button.castable)
end

-- The header button, left of the profession's spell buttons: on your own Enchanting once Disenchant is known, and on
-- another character's Enchanting (to list gear to send them), where there are no spell buttons and it sits by the
-- skill bar. Leaving Enchanting turns the mode off. `leftmost` is the leftmost spell button.
function UI:UpdateDisenchantModeButton(skillLine, leftmost)
    local f = self.frame
    local to = self.page == "recipes" and Recipient() or nil
    local show = (skillLine == ENCHANTING and IsPlayerSpell(FP.Disenchant.SPELL) and leftmost ~= nil) or to ~= nil
    if not show then self:SetDisenchantMode(false) end
    -- A card icon asked for the mode: turn it on once your Enchanting is shown, if that happened within a few seconds.
    if pendingAt and show and not to then
        if GetTime() - pendingAt < 5 then self:SetDisenchantMode(true) end
        pendingAt = nil
    end
    if not f.deModeBtn then
        if not show then return end
        -- The same dust icon as the Overview card's, lit while the mode is on.
        f.deModeBtn = self:Button(f.header, "", 22, 22, function()
            UI:SetDisenchantMode(not UI.deMode)
        end)
        local icon = f.deModeBtn:CreateTexture(nil, "ARTWORK")
        icon:SetPoint("TOPLEFT", 3, -3)
        icon:SetPoint("BOTTOMRIGHT", -3, 3)
        UI.TrimIcon(icon)
        icon:SetTexture(MODE_ICON)
        self:Tooltip(f.deModeBtn, function(tip)
            tip:AddLine(L["Disenchanting Mode"], 1, 1, 1)
            local recipient = Recipient()
            tip:AddLine(UI.deMode and L["Click to go back to the Enchanting recipes."]
                or recipient and L["Lists the gear in your bags you could send %s to disenchant, what each may give and what that is worth."]:format(recipient.owner)
                or L["Lists the gear in your bags that can be disenchanted, what each may give and what that is worth."], 0.8, 0.8, 0.8, true)
        end, "ANCHOR_BOTTOM")
    end
    f.deModeBtn:SetShown(show)
    if show then
        f.deModeBtn:ClearAllPoints()
        f.deModeBtn:SetPoint("RIGHT", leftmost or f.rank, "LEFT", leftmost and -4 or -6, 0)
    end
    self:ApplyDisenchantMode()
end
