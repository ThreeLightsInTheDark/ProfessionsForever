local _, FP = ...
local L = FP.L
local UI = FP.UI
local Mode = UI.DEMode -- UI/DisenchantMode.lua

-- Disenchanting Mode's right panel: the selected item, what it may give and what that is worth, and the Disenchant,
-- Mail, Collect and Transfer Plan buttons.

local ENCHANTING = FP.ENCHANTING
local CARD_H, CARD_GAP, RESULT_CARDS = 32, 3, 3 -- no loot table has more than three results
local COL_GAP, COL_PAD = 8, 10
local DASH = "|cff808080-|r"
local BEST_COLOR, OTHER_COLOR = { 0.2, 0.9, 0.2 }, { 0.4, 0.4, 0.4 }
-- The result cards' and value cards' columns: key, width, header. Fixed widths keep every card and its header lined up.
-- Chance is a little wider: your seen rate ("seen 75%") sits under it in small text, as your average amount
-- ("seen 1.7") does under Amount.
local RESULT_COLS = { { "chance", 64, "Chance" }, { "amount", 56, "Amount" }, { "price", 92, "Price Each" }, { "expected", 92, "Expected" } }
local VALUE_COLS = { { "gross", 92, "Value" }, { "cut", 92, "5% Cut" }, { "neutral", 92, "15% Cut" } }
local BANK_COLOR = Mode.BANK_COLOR
-- Where another character's item is, in the detail panel.
local OTHER_PLACES = { bags = "In %s's bags", bank = "In %s's bank", mail = "In %s's mailbox" }
local FOLLOW_WAIT = 2 -- seconds a collected piece is waited for
local display = Mode.display
local Key, OwnerName, MyName, Recipient, InPlan, QualityHex = Mode.Key, Mode.OwnerName, Mode.MyName, Mode.Recipient, Mode.InPlan, Mode.QualityHex
local Warnings, AddWarningLines, Values, Passes, Place, Selected = Mode.Warnings, Mode.AddWarningLines, Mode.Values, Mode.Passes, Mode.Place, Mode.Selected

---------------------------------------------------------------------------
-- Right panel
---------------------------------------------------------------------------
local function Money(c) return FP.Prices:Format(c) end

local function MailboxOpen() return MailFrame:IsShown() end

-- Puts the selected bag item on a new mail to the recipient, as dragging it to the first free attachment slot does,
-- and fills in their name and a subject where those boxes are empty. Only while a mailbox is open.
local function MailSelected()
    local it, to = Selected(), Recipient()
    if not (it and to and not it.inBank and not it.inMail and MailboxOpen()) then return end
    FP.Outgoing.StartMail(to.owner, L["Gear to Disenchant"])
    FP.Outgoing.AttachSlot(it.bag, it.slot)
end

-- Your own mailbox pieces the list shows (the filters let through), for Collect All.
local function ShownMailPieces()
    local out = {}
    for _, it in ipairs(Mode.items) do
        if it.inMail and not it.owner and Passes(it) then out[#out + 1] = it end
    end
    return out
end

-- Takes the selected mailbox piece, or every shown one, into the bags; the selection follows the selected piece.
local function CollectSelected(all)
    local it = Selected()
    if not (it and it.inMail and not it.owner) then return end
    local links, count = {}, 0
    for _, piece in ipairs(all and ShownMailPieces() or { it }) do
        links[piece.link], count = (links[piece.link] or 0) + 1, count + 1
    end
    if not FP.Outgoing:CollectLinks(links) then return end
    Mode.following = it
    for i, row in ipairs(display) do
        if row == it then Mode.followRow = i end
    end
    -- With Collect All the selected piece may be taken last, a step per piece.
    C_Timer.After(FOLLOW_WAIT + count * FP.Outgoing.COLLECT_STEP, function()
        if Mode.following ~= it then return end
        Mode.following = nil
        UI:UpdateDisenchantMode(true)
    end)
end

-- Adds another character's selected piece to the transfer plan, so that character is asked to send it to you, or
-- takes it out again.
local function TogglePlan()
    local it = Selected()
    if not (it and it.owner and it.guid) then return end
    FP.Outgoing:SetGearAsked(FP.Alts:GetCharacterKey(), it.owner, it.guid, not InPlan(it) and it.link or nil)
end

-- Fixed-width, right-aligned columns along a row's right edge, so the cards and their header line up. Returns the
-- leftmost column, for the name to stop at.
local function Columns(row, cols, delta)
    row.cols = {}
    local x, left = -COL_PAD, nil
    for i = #cols, 1, -1 do
        local t = UI:Text(row, delta or 0, "RIGHT")
        t:SetWidth(cols[i][2])
        t:SetPoint("RIGHT", row, "RIGHT", x, 0)
        t:SetWordWrap(false)
        t.fpX = x -- for moving it up when a second line goes under it
        row.cols[cols[i][1]] = t
        x = x - cols[i][2] - COL_GAP
        left = t
    end
    return left
end

-- A section: a gold title, a gray header line with the column names, and `count` cards under it in one column.
-- `seenKeys`: the columns that get a small gray "seen ..." line under their value (see SetSeen).
local function Section(parent, title, cols, count, seenKeys)
    local sec = CreateFrame("Frame", nil, parent)
    sec:SetHeight(1)
    sec.title = UI:Text(sec, 1)
    sec.title:SetPoint("TOPLEFT")
    sec.title:SetText(title)
    sec.title:SetTextColor(1, 0.82, 0)
    local header = CreateFrame("Frame", nil, sec)
    header:SetHeight(16)
    header:SetPoint("TOPLEFT", sec.title, "BOTTOMLEFT", 0, -6)
    header:SetPoint("RIGHT", sec, "RIGHT")
    Columns(header, cols, -1)
    for _, col in ipairs(cols) do
        header.cols[col[1]]:SetText(L[col[3]])
        header.cols[col[1]]:SetTextColor(0.6, 0.6, 0.6)
    end
    sec.header = header
    sec.cards = {}
    for i = 1, count do
        local card = UI:CreateCard(sec, CARD_H)
        card:SetPoint("TOPLEFT", header, "BOTTOMLEFT", 0, -2 - (i - 1) * (CARD_H + CARD_GAP))
        card:SetPoint("RIGHT", sec, "RIGHT")
        UI.TrimIcon(card.icon)
        local left = Columns(card, cols)
        card.left = left
        card.seen = {}
        for _, key in ipairs(seenKeys or {}) do
            local col = card.cols[key]
            local t = UI:Text(card, -2, "RIGHT")
            t:SetWidth(col:GetWidth())
            t:SetPoint("TOPRIGHT", col, "BOTTOMRIGHT", 0, -1)
            t:SetWordWrap(false)
            card.seen[key] = t
        end
        card.name:ClearAllPoints()
        card.name:SetPoint("LEFT", card.icon, "RIGHT", 8, 0)
        card.name:SetPoint("RIGHT", left, "LEFT", -COL_GAP, 0)
        card.note = UI:Text(card, -1)
        card.note:SetPoint("BOTTOMLEFT", card.icon, "BOTTOMRIGHT", 8, 0)
        card.note:SetPoint("RIGHT", left, "LEFT", -COL_GAP, 0)
        card.note:SetWordWrap(false)
        card.note:SetTextColor(0.6, 0.6, 0.6)
        card.note:Hide()
        sec.cards[i] = card
    end
    return sec
end

-- The best choice's card: a thin gold outline and a faint gold fill, on layers of their own so the card's hover border
-- (which resets when the mouse leaves) can't clear them.
local BEST_GOLD = { 1, 0.82, 0 }
local function SetBestHighlight(card, on)
    if not card.bestFill then
        if not on then return end
        card.bestFill = card:CreateTexture(nil, "BORDER")
        card.bestFill:SetPoint("TOPLEFT", 1, -1)
        card.bestFill:SetPoint("BOTTOMRIGHT", -1, 1)
        card.bestFill:SetColorTexture(BEST_GOLD[1], BEST_GOLD[2], BEST_GOLD[3], 0.08)
        card.bestEdges = {}
        for _, side in ipairs({ { "TOPLEFT", "TOPRIGHT" }, { "BOTTOMLEFT", "BOTTOMRIGHT" }, { "TOPLEFT", "BOTTOMLEFT" },
            { "TOPRIGHT", "BOTTOMRIGHT" } }) do
            local e = card:CreateTexture(nil, "OVERLAY")
            e:SetColorTexture(BEST_GOLD[1], BEST_GOLD[2], BEST_GOLD[3], 0.7)
            e:SetPoint(side[1])
            e:SetPoint(side[2])
            if side[1]:sub(1, 3) == side[2]:sub(1, 3) then e:SetHeight(1) else e:SetWidth(1) end
            card.bestEdges[#card.bestEdges + 1] = e
        end
    end
    card.bestFill:SetShown(on)
    for _, e in ipairs(card.bestEdges) do e:SetShown(on) end
end

-- What you've seen, small under a card's value in column `key`: gray while there are too few disenchants to rely on,
-- lighter once there are enough. `text` nil (or the option off) shows nothing, and the value sits in the middle.
local function SetSeen(card, key, text, enough)
    local line, col = card.seen[key], card.cols[key]
    local shown = FP.db.deShowObserved and text ~= nil
    line:SetText(shown and L["seen %s"]:format(text) or "")
    if enough then line:SetTextColor(0.8, 0.8, 0.8) else line:SetTextColor(0.5, 0.5, 0.5) end
    col:ClearAllPoints()
    col:SetPoint("RIGHT", card, "RIGHT", col.fpX, shown and 6 or 0)
end

-- A card's gray second line; without one the name sits in the middle of the card.
local function SetNote(card, text)
    local has = text and text ~= ""
    card.note:SetText(text or "")
    card.note:SetShown(has)
    card.name:ClearAllPoints()
    if has then card.name:SetPoint("TOPLEFT", card.icon, "TOPRIGHT", 8, 0)
    else card.name:SetPoint("LEFT", card.icon, "RIGHT", 8, 0) end
    card.name:SetPoint("RIGHT", card.left, "LEFT", -COL_GAP, 0)
end

-- Sets a secure button to cast Disenchant on an item in your bags (nil: to do nothing). Not a "/cast" then "/use"
-- macro: when the cast can't start (another cast running, the global cooldown), the "/use" would run alone and put the
-- gear on. A spell button with a target item only uses the item while the spell is waiting for one.
local function SetCast(b, d, it)
    b:SetAttribute("type", it and "spell" or nil)
    b:SetAttribute("spell", it and d.spellName or nil)
    b:SetAttribute("target-bag", it and it.bag or nil)
    b:SetAttribute("target-slot", it and it.slot or nil)
end

-- The box the Disenchant button opens for an item with warnings: the item, its warnings in red, and a Disenchant
-- button of its own that casts. Only a secure button can cast, so the box has its own and the main one doesn't cast
-- while the item has warnings. Escape is caught here: the game's list of windows closed by Escape would close the main
-- window along with it.
local CONFIRM_W, CONFIRM_PAD = 340, 14
local function CreateConfirm(d)
    local box = CreateFrame("Frame", nil, d, "BackdropTemplate")
    box:SetWidth(CONFIRM_W)
    box:SetPoint("CENTER")
    box:SetFrameLevel(d:GetFrameLevel() + 30)
    box:EnableMouse(true)
    UI:Skin(box, "panel", true) -- a solid layer under the skin, readable over the panel in see-through skins
    box:Hide()
    box.title = UI:Text(box, 1, "CENTER")
    box.title:SetWidth(CONFIRM_W - 2 * CONFIRM_PAD)
    box.title:SetPoint("TOP", 0, -CONFIRM_PAD)
    box.warn = UI:Text(box, 0, "CENTER")
    box.warn:SetWidth(CONFIRM_W - 2 * CONFIRM_PAD)
    box.warn:SetPoint("TOP", box.title, "BOTTOM", 0, -10)
    box.warn:SetTextColor(1, 0.3, 0.3)
    box.accept = UI:Button(box, L["Disenchant"], 120, 24, function()
        box:Hide()
        C_Timer.After(0.5, function() UI:UpdateDisenchantMode(true) end)
    end, "up")
    box.accept:SetPoint("BOTTOMRIGHT", box, "BOTTOM", -4, CONFIRM_PAD)
    box.cancel = UI:Button(box, L["Cancel"], 120, 24, function() box:Hide() end)
    box.cancel:SetPoint("BOTTOMLEFT", box, "BOTTOM", 4, CONFIRM_PAD)
    box:EnableKeyboard(true)
    box:SetScript("OnKeyDown", function(s, key)
        if InCombatLockdown() then return end
        s:SetPropagateKeyboardInput(key ~= "ESCAPE")
        if key == "ESCAPE" then s:Hide() end
    end)
    d:HookScript("OnHide", function() box:Hide() end) -- the mode turned off or the window closed
    d.confirm = box
end

local function ShowConfirm(it, warnings)
    if InCombatLockdown() then return end -- a secure button can't be set up in combat (the window closes then anyway)
    local d = UI.frame.deRight
    if not d.confirm then CreateConfirm(d) end
    local box = d.confirm
    box.key = Key(it)
    box.title:SetText(L["Disenchant %s?"]:format(QualityHex(it.quality) .. it.name .. "|r"))
    box.warn:SetText(table.concat(warnings, "\n"))
    SetCast(box.accept, d, it)
    box:SetHeight(CONFIRM_PAD + box.title:GetStringHeight() + 10 + box.warn:GetStringHeight() + 16 + 24 + CONFIRM_PAD)
    box:Show()
end

-- The item's icon, name and where it is, and its warnings in red. Returns the warnings.
local function UpdateHeader(d, it)
    local c = d.content
    d.icon:SetTexture(it.icon)
    d.name:SetText(QualityHex(it.quality) .. it.name .. "|r")
    -- Where it is only when that matters: the bank, the mailbox or another character, not a bag slot of yours.
    local where = it.owner and L[OTHER_PLACES[Place(it)]]:format(OwnerName(it))
        or it.inBank and (BANK_COLOR .. L["In your bank"] .. "|r")
        or it.inMail and (BANK_COLOR .. L["In your mailbox"] .. "|r")
    d.sub:SetText(L["Item level %d"]:format(it.level) .. "  -  " .. (it.bound and L["Soulbound"] or L["Not bound"])
        .. (where and ("  -  " .. where) or ""))
    local warnings = Warnings(it)
    d.warn:SetText(table.concat(warnings, "\n"))
    d.warn:SetShown(#warnings > 0)
    -- The results follow the warning lines, or sit where one line would end without them.
    d.resultsSec:ClearAllPoints()
    if #warnings > 0 then d.resultsSec:SetPoint("TOPLEFT", d.warn, "BOTTOMLEFT", 0, -10)
    else d.resultsSec:SetPoint("TOPLEFT", d.icon, "BOTTOMLEFT", 0, -34) end
    d.resultsSec:SetPoint("RIGHT", c, "RIGHT", -12, 0)
    return warnings
end

-- The possible results' cards, the note on your own seen rates under them, and where the value cards start.
local function UpdateResults(d, it)
    local c = d.content
    -- Possible results: one card each, with its chance, amount, price and what it adds to one disenchant.
    local P = FP.Prices
    local priced = P:Available()
    local results = FP.Disenchant:Results(it.tableID)
    local observed = FP.db.deShowObserved
    local last
    for i, card in ipairs(d.results) do
        local res = results[i]
        card.itemID = res and res.itemID
        if res then
            card.icon:SetTexture(C_Item.GetItemIconByID(res.itemID))
            card.name:SetText(C_Item.GetItemNameByID(res.itemID) or ("item " .. res.itemID))
            local q = ITEM_QUALITY_COLORS[C_Item.GetItemQualityByID(res.itemID) or -1]
            card.stripe:SetColorTexture(q and q.r or 0.4, q and q.g or 0.4, q and q.b or 0.4, 1)
            card.cols.chance:SetText(("%g%%"):format(res.chance * 100))
            SetSeen(card, "chance", FP.Disenchant:ObservedChance(it.tableID, res.itemID))
            SetSeen(card, "amount", FP.Disenchant:ObservedAmount(it.tableID, res.itemID))
            card.cols.amount:SetText(res.min == res.max and tostring(res.min) or (res.min .. "-" .. res.max))
            local unit = priced and P:Unit(res.itemID)
            card.cols.price:SetText(unit and Money(unit) or DASH)
            card.cols.expected:SetText(unit and Money(res.chance * (res.min + res.max) / 2 * unit) or DASH)
            card:Show()
            last = card
        else
            card:Hide()
        end
    end
    -- Under the results: how many disenchants your rates come from, and anything else you've had from this table.
    local note, also = FP.Disenchant:ObservedNote(it.tableID, results)
    local _, _, unpricedSeen = FP.Disenchant:ObservedValue(it.tableID)
    if unpricedSeen and unpricedSeen > 0 then note = note .. " " .. L["%d seen results without a price."]:format(unpricedSeen) end
    d.observed:SetText(observed and (also and (note .. "\n" .. also) or note) or "")
    d.observed:SetShown(observed)
    d.observed:ClearAllPoints()
    d.observed:SetPoint("TOPLEFT", last or d.resultsHeader, "BOTTOMLEFT", 0, -6)
    d.observed:SetPoint("RIGHT", c, "RIGHT", -12, 0)
    d.values:ClearAllPoints()
    d.values:SetPoint("TOPLEFT", observed and d.observed or last or d.resultsHeader, "BOTTOMLEFT", 0, observed and -12 or -14)
    d.values:SetPoint("RIGHT", c, "RIGHT", -12, 0)
end

-- The three value cards, the best one lit, and the verdict line under them.
local function UpdateValues(d, it)
    local P = FP.Prices
    local priced = P:Available()
    -- What it's worth each way, before the auction house cut and after the standard and neutral cuts.
    local v = Values(it)
    it.values = v
    local scan = P:ScanText() -- how old the prices behind it are
    d.values.title:SetText(L["What It's Worth"] .. (scan and ("    " .. scan) or ""))
    local rows = {
        vendor = { v.vendor, v.vendor, v.vendor },
        disenchant = priced and { v.deGross, v.deGross * (1 - P.CUT), v.deGross * (1 - P.NEUTRAL_CUT) },
        auction = v.auctionGross and { v.auctionGross, v.auction, v.auctionGross * (1 - P.NEUTRAL_CUT) },
    }
    local notes = { vendor = "" }
    if not priced then
        notes.disenchant, notes.auction = L["Needs Auctionator or Advanced Market Tool for prices"], L["Needs Auctionator or Advanced Market Tool for prices"]
    else
        notes.disenchant = v.unpriced > 0 and L["%d results without a price"]:format(v.unpriced) or ""
        notes.auction = it.bound and L["Soulbound, can't be sold"] or (not v.auction and L["No auction price"]) or ""
    end
    for _, card in ipairs(d.valueCards) do
        local k, row = card.key, rows[card.key]
        if k == "auction" then card.icon:SetTexture(it.icon) end
        local best = priced and k == v.best
        local col = best and BEST_COLOR or OTHER_COLOR
        card.stripe:SetColorTexture(col[1], col[2], col[3], 1)
        SetBestHighlight(card, best)
        -- The Disenchant card also shows what your disenchants of this kind were really worth at today's prices
        -- (display only: the verdict above uses the table's chances).
        local realized, enough = nil, nil
        if k == "disenchant" then realized, enough = FP.Disenchant:ObservedValue(it.tableID) end
        local cuts = { 1, 1 - P.CUT, 1 - P.NEUTRAL_CUT }
        for n, vc in ipairs(VALUE_COLS) do
            card.cols[vc[1]]:SetText(row and ((k == "disenchant" and "~" or "") .. Money(row[n])) or DASH)
            SetSeen(card, vc[1], realized and Money(realized * cuts[n]), enough)
        end
        SetNote(card, notes[k])
    end
    if priced then
        local second = 0
        for _, k in ipairs({ "vendor", "disenchant", "auction" }) do
            if k ~= v.best and v[k] and v[k] > second then second = v[k] end
        end
        local to = Recipient()
        local label = ({ vendor = L["Sell to a vendor"], auction = L["Sell it at auction"],
            disenchant = to and L["Send it to %s to disenchant"]:format(to.owner) or L["Disenchant it"] })[v.best]
        d.verdict:SetText(FP.CODE.good .. L["Best: %s"]:format(label) .. "|r" .. (v.bestValue > second
            and ("  " .. L["(%s more than the next best)"]:format(Money(v.bestValue - second))) or ""))
    else
        d.verdict:SetText("")
    end
end

-- The buttons along the bottom and the note beside them, by where the item is and whose it is.
local function UpdateActions(d, it, warnings)
    -- The button casts Disenchant on the item's bag slot; bank and mailbox items have to be taken out first. Gear for
    -- another character gets a Mail button instead, which attaches it to a mail to them while a mailbox is open.
    local to = Recipient()
    local inBags = not it.inBank and not it.inMail
    local usable = inBags and not to and not it.owner
    -- Your own mailbox piece gets Collect from Mailbox and Collect All in place of Disenchant or Mail.
    local collect = it.inMail and not it.owner
    -- Another character's piece can't be disenchanted from here: it can be added to the transfer plan instead.
    if it.owner then
        local asked = InPlan(it)
        d.plan.text:SetText(asked and L["Remove from Transfer Plan"] or L["Add to Transfer Plan"])
        d.plan:SetActive(it.guid ~= nil)
        d.castNote:SetText(it.inMail and L["Log in on %s and take it from the mailbox to add it to the transfer plan."]:format(OwnerName(it))
            or not it.guid and L["Log in on %s once to add it to the transfer plan."]:format(OwnerName(it))
            or asked and L["%s will be asked to send it to %s."]:format(OwnerName(it), MyName())
            or L["Send from %s to %s to disenchant."]:format(OwnerName(it), MyName()))
    elseif to then
        d.mail.text:SetText(L["Mail to %s"]:format(to.owner:match("^%S+")))
        d.mail:SetActive(inBags and MailboxOpen())
        d.castNote:SetText(it.inBank and L["Withdraw from bank, then mail it to %s to disenchant it."]:format(to.owner)
            or it.inMail and (MailboxOpen() and L["Collect it, then mail it to %s to disenchant it."]
                or L["Open a mailbox to collect it, then mail it to %s to disenchant it."]):format(to.owner)
            or not MailboxOpen() and L["Open a mailbox to send it to %s."]:format(to.owner)
            or L["Attaches it to a mail to %s."]:format(to.owner))
    else
        d.castNote:SetText(usable and "" or it.inMail and (MailboxOpen() and "" or L["Open a mailbox to collect it."])
            or L["Withdraw from bank to disenchant it."])
    end
    d.mail:SetShown(to ~= nil and not collect)
    d.plan:SetShown(it.owner ~= nil)
    d.collect:SetShown(collect)
    d.collectAll:SetShown(collect)
    if collect then
        d.collect:SetActive(MailboxOpen())
        d.collectAll.text:SetText(L["Collect All (%d)"]:format(#ShownMailPieces()))
        d.collectAll:SetActive(MailboxOpen())
    end
    d.castNote:ClearAllPoints()
    d.castNote:SetPoint("LEFT", collect and d.collectAll or to and d.mail or it.owner and d.plan or d.cast, "RIGHT", 10, 0)
    d.castNote:SetPoint("RIGHT", d.content, "RIGHT", -12, 0)
    -- With warnings the button opens the confirmation box instead of casting.
    d.cast.confirm = usable and #warnings > 0
    local box = d.confirm
    if box and box:IsShown() and (box.key ~= Key(it) or not d.cast.confirm) then box:Hide() end
    if not InCombatLockdown() then
        d.cast:SetShown(not to and not it.owner and not collect)
        d.cast:SetActive(usable)
        SetCast(d.cast, d, usable and #warnings == 0 and it or nil)
        -- The item may have moved to another slot while the box is open.
        if box and box:IsShown() then SetCast(box.accept, d, it) end
    end
end

local function UpdateDetail()
    local d = UI.frame.deRight
    local it = Selected()
    d.content:SetShown(it ~= nil)
    d.hint:SetShown(it == nil)
    if not it then
        d.hint:SetText(#Mode.items == 0 and "" or L["Select an item to disenchant."])
        if not InCombatLockdown() then SetCast(d.cast) end
        if d.confirm then d.confirm:Hide() end
        return
    end
    local warnings = UpdateHeader(d, it)
    UpdateResults(d, it)
    UpdateValues(d, it)
    UpdateActions(d, it, warnings)
end

-- The item's icon (its tooltip and chat link), name, where it is, and the warning line.
local function CreateHeader(p, c)
    p.icon = c:CreateTexture(nil, "ARTWORK")
    p.icon:SetSize(40, 40)
    p.icon:SetPoint("TOPLEFT", 12, -12)
    UI.TrimIcon(p.icon)
    local iconHit = CreateFrame("Frame", nil, c)
    iconHit:SetAllPoints(p.icon)
    iconHit:EnableMouse(true)
    UI:Tooltip(iconHit, function(tip)
        local it = Selected()
        if not it then return false end
        tip:SetHyperlink(it.link)
    end)
    iconHit:SetScript("OnMouseUp", function()
        local it = Selected()
        if it then UI.LinkToChat(it.link) end
    end)
    p.name = UI:Text(c, 4)
    p.name:SetPoint("TOPLEFT", p.icon, "TOPRIGHT", 8, -2)
    p.name:SetPoint("RIGHT", c, "RIGHT", -12, 0)
    p.name:SetWordWrap(false)
    p.sub = UI:Text(c, -1)
    p.sub:SetPoint("TOPLEFT", p.name, "BOTTOMLEFT", 0, -4)
    p.sub:SetPoint("RIGHT", c, "RIGHT", -12, 0)
    p.sub:SetWordWrap(false)
    p.sub:SetTextColor(0.8, 0.8, 0.8)
    p.warn = UI:Text(c, 0)
    p.warn:SetPoint("TOPLEFT", p.icon, "BOTTOMLEFT", 0, -10)
    p.warn:SetPoint("RIGHT", c, "RIGHT", -12, 0)
    p.warn:SetTextColor(1, 0.3, 0.3)
end

-- The Possible Results and What It's Worth sections, the seen-rates note between them and the verdict line.
local function CreateSections(p, c)
    local results = Section(c, L["Possible Results"], RESULT_COLS, RESULT_CARDS, { "chance", "amount" }) -- placed on each update, under the warnings
    p.results, p.resultsHeader, p.resultsSec = results.cards, results.header, results
    for _, card in ipairs(p.results) do
        UI:Tooltip(card, function(tip, s)
            if not s.itemID then return false end
            tip:SetItemByID(s.itemID)
        end)
        card:SetScript("OnClick", function(s) UI.LinkItemToChat(s.itemID) end)
    end

    p.observed = UI:Text(c, -1) -- placed under the last result card on each update
    p.observed:SetTextColor(0.6, 0.6, 0.6)
    p.observed:SetJustifyH("LEFT")

    -- Placed under the last result card (or the note above) on each update.
    p.values = Section(c, L["What It's Worth"], VALUE_COLS, 3, { "gross", "cut", "neutral" })
    local VALUE_ROWS = {
        { "vendor", L["Vendor"], "Interface\\Icons\\INV_Misc_Coin_01", L["What a vendor pays for it. Vendors take no cut."] },
        { "disenchant", L["Disenchant"], C_Spell.GetSpellTexture(FP.Disenchant.SPELL),
            L["The disenchant value is what its results are expected to sell for, from their chances and Auctionator's prices."] },
        { "auction", L["Auction"], nil, L["What the item itself sells for at auction, from Auctionator's prices. It's only best when it beats the others by more than the deposit picked under Options, Disenchanting."] },
    }
    p.valueCards = p.values.cards
    for i, card in ipairs(p.valueCards) do
        local row = VALUE_ROWS[i]
        card.key = row[1]
        card.name:SetText(row[2])
        card.name:SetTextColor(0.92, 0.92, 0.92)
        if row[3] then card.icon:SetTexture(row[3]) end
        UI:Tooltip(card, function(tip)
            tip:AddLine(row[2], 1, 1, 1)
            tip:AddLine(row[4], 0.8, 0.8, 0.8, true)
            tip:AddLine(L["5% is the standard auction house cut, 15% the neutral auction house's."], 0.6, 0.6, 0.6, true)
        end)
    end
    p.verdict = UI:Text(c, 0)
    p.verdict:SetPoint("TOPLEFT", p.valueCards[3], "BOTTOMLEFT", 0, -10)
    p.verdict:SetPoint("RIGHT", c, "RIGHT", -12, 0)
    p.verdict:SetWordWrap(false)
end

-- Disenchant, Mail, the Transfer Plan button and the two Collect buttons, which take each other's place, and the note beside them.
local function CreateButtons(p, c)
    p.spellName = C_Spell.GetSpellInfo(FP.Disenchant.SPELL).name
    p.cast = UI:Button(c, L["Disenchant"], 140, 24, function(s)
        if s.confirm then
            local it = Selected()
            if it then ShowConfirm(it, Warnings(it)) end
            return
        end
        C_Timer.After(0.5, function() UI:UpdateDisenchantMode(true) end)
    end, "up")
    p.cast:SetPoint("BOTTOMLEFT", 12, 18)
    UI:Tooltip(p.cast, function(tip)
        local it = Selected()
        if not it then return false end
        tip:AddLine(L["Disenchant"], 1, 1, 1)
        tip:AddLine(L["Destroys the item and gives enchanting materials."], 0.8, 0.8, 0.8, true)
        local warnings = Warnings(it)
        AddWarningLines(tip, warnings)
        if #warnings > 0 then tip:AddLine(L["You'll be asked to confirm first."], 0.8, 0.8, 0.8, true) end
    end, "ANCHOR_TOP")
    p.mail = UI:Button(c, "", 140, 24, MailSelected)
    p.mail:SetPoint("BOTTOMLEFT", 12, 18)
    p.mail:Hide()
    UI:Tooltip(p.mail, function(tip)
        local to = Recipient()
        if not to then return false end
        tip:AddLine(L["Mail to %s"]:format(to.owner), 1, 1, 1)
        tip:AddLine(L["Attaches the item to a new mail and fills in their name. Review it and press Send."], 0.8, 0.8, 0.8, true)
    end, "ANCHOR_TOP")
    p.plan = UI:Button(c, "", 180, 24, TogglePlan)
    p.plan:SetPoint("BOTTOMLEFT", 12, 18)
    p.plan:Hide()
    UI:Tooltip(p.plan, function(tip)
        local it = Selected()
        if not (it and it.owner) then return false end
        tip:AddLine(InPlan(it) and L["Remove from Transfer Plan"] or L["Add to Transfer Plan"], 1, 1, 1)
        if not it.guid then
            tip:AddLine(L["Log in on %s once to add it to the transfer plan."]:format(OwnerName(it)), 1, 0.6, 0.2, true)
        else
            tip:AddLine(L["%s is asked to send you this exact piece: it shows in their Transfer Planner, login reminder and mailbox prompt, and their Mail button attaches it. It drops from the plan once they no longer hold it."]
                :format(OwnerName(it)), 0.8, 0.8, 0.8, true)
        end
    end, "ANCHOR_TOP")
    p.collect = UI:Button(c, L["Collect from Mailbox"], 160, 24, function() CollectSelected(false) end)
    p.collect:SetPoint("BOTTOMLEFT", 12, 18)
    p.collect:Hide()
    UI:Tooltip(p.collect, function(tip)
        tip:AddLine(L["Collect from Mailbox"], 1, 1, 1)
        tip:AddLine(MailboxOpen() and L["Takes it from your mailbox into your bags."] or L["Open a mailbox to collect it."],
            0.8, 0.8, 0.8, true)
    end, "ANCHOR_TOP")
    p.collectAll = UI:Button(c, "", 120, 24, function() CollectSelected(true) end)
    p.collectAll:SetPoint("LEFT", p.collect, "RIGHT", 6, 0)
    p.collectAll:Hide()
    UI:Tooltip(p.collectAll, function(tip)
        tip:AddLine(L["Collect All (%d)"]:format(#ShownMailPieces()), 1, 1, 1)
        tip:AddLine(MailboxOpen()
            and L["Takes every piece listed under In Your Mailbox into your bags, one at a time. Mail with a cash-on-delivery charge is left alone."]
            or L["Open a mailbox to collect it."], 0.8, 0.8, 0.8, true)
    end, "ANCHOR_TOP")
    p.castNote = UI:Text(c, -1)
    p.castNote:SetPoint("LEFT", p.cast, "RIGHT", 10, 0)
    p.castNote:SetPoint("RIGHT", c, "RIGHT", -12, 0)
    p.castNote:SetTextColor(unpack(UI.HINT_COLOR))
end

local function CreateRight(f)
    local p = CreateFrame("Frame", "ProfessionsForeverDisenchantPanel", f, "BackdropTemplate")
    p:SetPoint("TOPLEFT", f.right, "TOPLEFT")
    p:SetPoint("BOTTOMRIGHT", f.right, "BOTTOMRIGHT")
    UI:Skin(p, "panel")
    f.deRight = p
    -- The same box and picture as the recipe panel it stands in for, under the Forever skin.
    UI.PanelArt(p, ENCHANTING)
    UI:OnSkinChanged(function() UI.PanelArt(p, ENCHANTING) end)
    p.hint = UI:Text(p, 1, "CENTER")
    p.hint:SetPoint("CENTER")
    p.content = CreateFrame("Frame", nil, p)
    p.content:SetAllPoints()
    local c = p.content

    CreateHeader(p, c)
    CreateSections(p, c)
    CreateButtons(p, c)
end

Mode.UpdateDetail, Mode.CreateRight = UpdateDetail, CreateRight
