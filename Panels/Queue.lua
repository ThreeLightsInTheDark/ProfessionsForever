local _, FP = ...
local L = FP.L
local UI = FP.UI
local Queue = FP.Queue -- created in Core/Queue.lua

-- The crafting queue window.
local ROWS, ROW_H = 11, 28
Queue.ROWS, Queue.ROW_H = ROWS, ROW_H
local STOP_MACRO = "/stopcasting"
local MISSING, BANK, MAIL = UI.STATUS_COLORS.missing, UI.STATUS_COLORS.bank, UI.MAIL_COLOR
local COVERED = UI.STATUS_COLORS.partial -- missing, but another character's queue is making all of it
local ALTS = UI.ALT_COLOR -- materials another character sends
-- A row's marks: a "!" for each place its materials have to come from, in this order, then a space.
local WARN, BANK_MARK = RGBToColorCode(unpack(MISSING)) .. "!|r", RGBToColorCode(unpack(BANK)) .. "!|r"
local COVERED_MARK = RGBToColorCode(unpack(COVERED)) .. "!|r"
local MAIL_MARK = RGBToColorCode(unpack(MAIL)) .. "!|r"
local ALT_MARK = RGBToColorCode(unpack(ALTS)) .. "!|r"
local DIFF_COLORS, DIFF_LABELS, WHITE_RGB = UI.DIFF_COLORS, UI.DIFF_LABELS, UI.WHITE_RGB
local TURNS = { [1] = "Turns Yellow at %d", [2] = "Turns Green at %d", [3] = "Turns Gray at %d" }

-- An expected skill, or gain, as shown: whole skill points, rounded.
local function Whole(x) return math.floor(x + 0.5) end

---------------------------------------------------------------------------
-- Whose queue is shown
---------------------------------------------------------------------------
-- The queue window and the Transfer Planner show the same character's queue and plan: another character's key, or nil
-- for the current one. Opening either window while the other is closed goes back to the current character.
function Queue:ViewKey() return self.viewKey end

FP.Alts:OnRemove(function(key)
    if Queue.viewKey == key then Queue.viewKey = nil end
end)

function Queue:SetView(key)
    self.viewKey = key ~= FP.Alts:GetCharacterKey() and key or nil
    self:Update()
    FP.Transfer:Update()
end

-- For a window's OnShow; `other` is the other window's frame.
function Queue:ResetViewUnless(other)
    if not (other and other:IsShown()) then self.viewKey = nil end
end

local function CharacterName(key) return FP.Alts:CharacterName(key) end

-- The picker in a window's title bar: the current character first, then the others with saved professions or a queue.
-- Wide enough for a first name, surname and " (you)", so the label isn't cut off (a cut-off label gets a tooltip).
function Queue:AddViewPicker(f)
    f.pick = UI:Dropdown(f, 220, 20, function() return CharacterName(self:ViewKey() or FP.Alts:GetCharacterKey()) end, function()
        local me, keys, items = FP.Alts:GetCharacterKey(), {}, {}
        for key, rec in pairs(FP.db.characters) do
            if key ~= me and ((rec.professions and next(rec.professions)) or (rec.queue and #rec.queue > 0)) then
                keys[#keys + 1] = key
            end
        end
        table.sort(keys, function(a, b) return FP.Alts:Label(FP.db.characters[a]) < FP.Alts:Label(FP.db.characters[b]) end)
        table.insert(keys, 1, me)
        local view = self:ViewKey() or me
        for _, key in ipairs(keys) do
            items[#items + 1] = { text = CharacterName(key), checked = key == view, onSelect = function() self:SetView(key) end }
        end
        return items
    end)
    f.pick:SetPoint("RIGHT", f.pinBtn, "LEFT", -6, 0)
end

-- What other characters are to send for an entry: what this character doesn't hold of a reagent (Queue:EntryFetch)
-- less what nobody has (Queue:EntryShortages). nil when nothing.
local function FromAlts(notHeld, missing)
    if not notHeld then return nil end
    local short, out = {}, {}
    for _, m in ipairs(missing or {}) do short[m.itemID] = (short[m.itemID] or 0) + m.qty end
    for _, m in ipairs(notHeld) do
        local n = m.qty - (short[m.itemID] or 0)
        if n > 0 then out[#out + 1] = { itemID = m.itemID, qty = n } end
    end
    return #out > 0 and out or nil
end

-- Which of an entry's missing reagents other characters' queues are making (Queue:Cover): [itemID] = { text = "Name
-- (Recipe x221), ...", qty = how many they make beyond their own use }. The current character's own crafts already
-- count in what is missing.
local function MadeBy(missing, cover)
    local me, chars, out = FP.Alts:GetCharacterKey(), FP.db.characters, {}
    for _, m in ipairs(missing) do
        local by = cover[m.itemID] and cover[m.itemID].by or {}
        local keys = {}
        for key in pairs(by) do
            if key ~= me then keys[#keys + 1] = key end
        end
        if #keys > 0 then
            table.sort(keys, function(a, b) return FP.Alts:Label(chars[a]) < FP.Alts:Label(chars[b]) end)
            local parts, qty = {}, 0
            for i, key in ipairs(keys) do
                local recipes = {}
                for j, u in ipairs(by[key].recipes) do recipes[j] = u.name .. " x" .. u.crafts end
                parts[i] = CharacterName(key) .. " (" .. table.concat(recipes, ", ") .. ")"
                qty = qty + by[key].qty
            end
            out[m.itemID] = { text = table.concat(parts, ", "), qty = qty }
        end
    end
    return out
end

---------------------------------------------------------------------------
-- Window
---------------------------------------------------------------------------
function Queue:Open()
    local f = self.frame
    -- The craft buttons are secure: their attributes can't be set, nor the window shown, during combat.
    if (not f and InCombatLockdown()) or (f and not f:IsShown() and UI.CombatBlocked(f)) then
        return FP:Print(L["Cannot do that in combat."])
    end
    UI:ShowSidePanel(self)
end

-- After queueing: when alts hold materials the queue needs (and they count toward planning), opens the transfer planner.
function Queue:OpenTransferIfNeeded()
    if not FP.Planner:Applies() then return end
    local chars = self:TransferNeeds().totals.characters
    if chars == 0 then return end
    FP:Print(L["Materials for the queue are on %d other character(s). Opening the transfer planner."]:format(chars))
    FP.Transfer:Open()
end

-- Redraws the window only; a change to the queue redraws the other windows through FP:Changed("queue").
function Queue:Update()
    local f = self.frame
    if not f or not f:IsShown() then return end
    -- Another character's queue can be edited but only crafted on that character, and its shortages are worked out
    -- from its own bags, which the Transfer Planner shows.
    local view = self:ViewKey()
    local data = self:Data(view)
    f.pick:Sync()
    local busy = self.run and not self.run.ready
    f.craft.text:SetAlpha(busy and 0.4 or 1)
    if not InCombatLockdown() then
        local canSkip = self.run and self.run.entry and true or false
        f.stopQueue:SetAttribute("macrotext", busy and STOP_MACRO or "")
        f.stopCraft:SetAttribute("macrotext", busy and canSkip and STOP_MACRO or "")
        f.craft:SetShown(not view)
        f.stopQueue:SetShown(self.run and not view and true or false)
        f.stopCraft:SetShown(canSkip and not view)
    end
    local short, shortCount = view and {} or self:EntryShortages(), 0
    for _ in pairs(short) do shortCount = shortCount + 1 end
    local inBank, inMail, notHeld, bankCount, mailCount = {}, {}, {}, 0, 0
    if not view then inBank, inMail, notHeld = self:EntryFetch() end
    for _ in pairs(inBank) do bankCount = bankCount + 1 end
    for _ in pairs(inMail) do mailCount = mailCount + 1 end
    local unlearnedCount = 0
    for _, q in ipairs(data) do
        if not self:IsLearned(q, view) then unlearnedCount = unlearnedCount + 1 end
    end
    if view then
        f.status:SetText(L["Crafted on %s. The Transfer Planner shows who sends what."]:format(CharacterName(view)))
    else
        f.status:SetText(self.status or (unlearnedCount > 0 and L["%d queued recipe(s) not learned yet."]:format(unlearnedCount))
            or (shortCount > 0 and L["%d queued recipe(s) lack materials."]:format(shortCount))
            or (bankCount > 0 and L["%d queued recipe(s) need materials from the bank."]:format(bankCount))
            or (mailCount > 0 and L["%d queued recipe(s) need materials from your mailbox."]:format(mailCount)) or "")
    end
    local cover = shortCount > 0 and self:Cover() or {}
    local plan, totals = self:SkillPlan(view)
    local reach = {}
    for _, t in ipairs(totals) do
        if Whole(t.to) > t.from then reach[#reach + 1] = L["%s: %d to %d"]:format(t.name, t.from, Whole(t.to)) end
    end
    f.skill:SetText(table.concat(reach, ", "))
    f.skillTotals = totals
    -- What the queue's materials cost, over the expected skill; either takes the middle of the line alone.
    local cost
    if #data > 0 and FP.Prices:Available() then
        cost = {}
        cost.total, cost.missing, cost.unpriced = self:Cost(view)
        if cost.total == 0 then cost = nil end
    end
    f.costInfo = cost
    local costText = ""
    if cost then
        cost.shown = FP.db.ownedFree and cost.missing or cost.total
        cost.sales, cost.unsold = self:Sales(view)
        -- A profit only when something sells and every material has a price, as on the rows.
        if cost.sales > 0 and cost.unpriced == 0 then cost.profit = cost.sales - cost.shown end
        costText = L["Materials"] .. ": " .. FP.Prices:Format(cost.shown)
        if cost.profit then
            costText = costText .. "   " .. L[cost.profit >= 0 and "Profit" or "Loss"] .. ": "
                .. RGBToColorCode(unpack(cost.profit >= 0 and UI.STATUS_COLORS.full or MISSING)) .. FP.Prices:Format(math.abs(cost.profit)) .. "|r"
        end
    end
    f.cost:SetText(costText)
    local both = cost and #reach > 0
    f.cost:SetPoint("RIGHT", f, "BOTTOMRIGHT", -14, both and 93 or 86)
    f.skill:SetPoint("RIGHT", f, "BOTTOMRIGHT", -14, both and 79 or 86)
    f.status:SetPoint("RIGHT", f, "BOTTOMRIGHT", -22 - math.max(f.cost:GetStringWidth(), f.skill:GetStringWidth()), 86)
    local shown, offset = UI.PanelWindow(f, #data, ROW_H)
    f.empty:SetShown(#data == 0)
    for i, row in ipairs(f.rows) do
        local q = i <= shown and data[offset + i] or nil
        if q then
            row.index = offset + i
            row:SetAlpha(self.dragFrom == row.index and 0.4 or 1)
            row.icon:SetTexture(q.icon)
            row.missing, row.fromBank, row.fromMail = short[q], inBank[q], inMail[q]
            row.fromAlts = FromAlts(notHeld[q], row.missing)
            -- Only the open profession's requirements can be read, so other professions' rows show this once opened.
            local noTools = not view and self:IsOpen(q) and FP.Tools:Missing(q.id)
            row.noTools = noTools and #noTools > 0 and noTools or nil
            -- Unlearned recipes are gray with a star, as in the recipe list.
            row.unlearned = not self:IsLearned(q, view)
            row.enchant = q.enchant
            row.untilSkill = q.untilSkill
            row.madeBy = row.missing and MadeBy(row.missing, cover)
            local allCovered = row.madeBy and not row.noTools
            for _, m in ipairs(row.missing or {}) do
                local by = row.madeBy[m.itemID]
                if not (by and by.qty >= m.qty) then allCovered = false end
            end
            -- Skill up color, chance and expected gain at the skill the crafter will have when the row's turn comes.
            row.plan, row.recipeID = plan[q], q.id
            local diffColor = row.plan and DIFF_COLORS[row.plan.difficulty]
            local name = row.unlearned and (q.name .. " *") or q.name
            local showChance = row.plan and FP.db.showSkillChance and row.plan.chance > 0
            row.chance:SetText(showChance and (math.floor(row.plan.chance * 100 + 0.5) .. "%") or "")
            row.chance:SetTextColor(unpack(diffColor or WHITE_RGB))
            local gain = row.plan and Whole(row.plan.gain) or 0
            row.gain:SetText(gain > 0 and "+" .. gain or "")
            row.gain:SetTextColor(unpack(diffColor or WHITE_RGB))
            local marks = (allCovered and COVERED_MARK or (row.missing or row.noTools) and WARN or "")
                .. (row.fromBank and BANK_MARK or "") .. (row.fromMail and MAIL_MARK or "")
                .. (row.fromAlts and ALT_MARK or "")
            row.name:SetText(marks ~= "" and (marks .. " " .. name) or name)
            if row.unlearned then row.name:SetTextColor(0.5, 0.5, 0.5) else row.name:SetTextColor(unpack(diffColor or WHITE_RGB)) end
            row.icon:SetDesaturated(row.unlearned)
            local shade = row.unlearned and 0.5 or 1
            row.icon:SetVertexColor(shade, shade, shade)
            if not row.qty:HasFocus() then row.qty:SetText(q.qty) end
            row:Show()
        else
            row.index, row.missing, row.fromBank, row.fromMail, row.noTools, row.unlearned, row.enchant = nil, nil, nil, nil, nil, nil, nil
            row.fromAlts = nil
            row.madeBy, row.plan, row.recipeID, row.untilSkill = nil, nil, nil, nil
            row:Hide()
        end
    end
end

-- A count typed into a row's box is applied to the queue from the count the row had before the typing (Queue:SetQty),
-- so the prerequisites follow the whole change. The entry may have been crafted off the queue meanwhile.
local function SettleTyped(row)
    local q, from, key = row.typed, row.typedFrom, row.typedKey
    if not q then return end
    row.typed, row.typedFrom, row.typedKey = nil, nil, nil
    if not tContains(Queue:Data(key), q) then return end
    local to = q.qty
    q.qty = from
    Queue:SetQty(q, to, key)
end

-- Before anything else changes or crafts the queue.
local function SettleAllTyped()
    for _, row in ipairs(Queue.frame.rows) do SettleTyped(row) end
end

-- Whether a right-click on a row sets a waypoint: to where a recipe not learned yet is learned, as in the recipe list.
-- Not in another character's queue: the way there would be the wrong character's.
local function CanWaypoint(row, q, view)
    return row.unlearned and not view and FP.Waypoint:Available(q.id)
end

-- A click on a row opens its recipe; a chat-link click links it. A right-click sets the waypoint, and nothing else.
local function RowClick(row, button)
    local view = Queue:ViewKey()
    local q = row.index and Queue:Data(view)[row.index]
    if not q then return end
    if button == "RightButton" then
        if CanWaypoint(row, q, view) then FP.Waypoint:ForRecipe(q.id) end
        return
    end
    if UI.LinkToChat(C_TradeSkillUI.GetRecipeLink(q.id)) then return end
    -- Another character's recipe can't be opened here.
    if view or not q.skillLine then return end
    -- Switching profession would break a running queue; a recipe of the open one only changes what is shown.
    if Queue.run and not Queue:IsOpen(q) then
        return FP:Print(L["Stop the queue to open %s: it is in another profession."]:format(q.name))
    end
    UI:OpenRecipe(q.id, q.skillLine)
end

-- A row's tooltip: the item made and its icon, then RowDetail, then what a click does.
local RowDetail
local function RowTooltip(row)
    local view = Queue:ViewKey()
    local q = row.index and Queue:Data(view)[row.index]
    if not q then return false end
    -- The item it makes, as the recipe list shows it, under the recipe's name when it makes none (an enchant).
    if q.output then
        GameTooltip:SetItemByID(q.output.itemID)
        GameTooltip:AddLine(" ")
    else
        GameTooltip:AddLine(q.name, 1, 1, 1)
    end
    UI:ShowTooltipIcon(q.icon)
    RowDetail(row, q, view)
    if not view and q.skillLine then UI.AddHint(GameTooltip, L["Click: open this recipe"]) end
    -- Only with somewhere known to go: with Questie, a waypoint can be asked for any recipe.
    if CanWaypoint(row, q, view) and select(2, UI.SourceSummary(q.id)) then
        UI.AddHint(GameTooltip, L["Right-click: set a waypoint"])
    end
end

-- What the row's crafts cost in materials and what selling them brings, the recipe panel's lines for the row's count
-- (Queue:EntryCost, Queue:EntryProfit). Nothing without auction prices.
local function RowCost(q, view)
    if not FP.Prices:Available() then return end
    local cost, unpriced = Queue:EntryCost(q, view)
    GameTooltip:AddDoubleLine(L["Cost to Craft x%d"]:format(q.qty), FP.Prices:Format(cost), 1, 0.82, 0, 1, 1, 1)
    if unpriced > 0 then
        GameTooltip:AddLine(L["Some reagents have no price, so the real cost is higher."], 1, 0.5, 0.3, true)
    elseif FP.db.ownedFree and not view then
        GameTooltip:AddLine(L["Materials you hold are counted as free (Options, General, Costs)."], 0.6, 0.6, 0.6, true)
    end
    local r = Queue:EntryProfit(q, cost)
    if r and r.status == "ok" and unpriced == 0 then
        local c = r.profit >= 0 and UI.STATUS_COLORS.full or MISSING
        GameTooltip:AddDoubleLine(L["Profit on x%d"]:format(q.qty), UI.ProfitMoney(r.profit), 1, 0.82, 0, c[1], c[2], c[3])
    end
    if q.auto then GameTooltip:AddLine(L["Made for another queued recipe."], 0.6, 0.6, 0.6, true) end
end

-- Its skill up plan, its cost and profit, why it is marked, and what it still lacks from where.
-- Each list in the tooltip has its heading in the list's own color, and its lines a little in from it.
local INDENT = "  "
function RowDetail(row, q, view)
    local plan = row.plan
    if plan then
        local c = DIFF_COLORS[plan.difficulty] or WHITE_RGB
        if DIFF_LABELS[plan.difficulty] then GameTooltip:AddLine(L[DIFF_LABELS[plan.difficulty]], c[1], c[2], c[3]) end
        local from = Whole(plan.skill)
        GameTooltip:AddLine(L["Expected Skill Ups: %s (%d to %d)"]:format(math.floor(plan.gain * 10 + 0.5) / 10, from,
            Whole(plan.skill + plan.gain)), 1, 1, 1)
        local nextDiff, at = FP.Recipes:NextDifficulty(row.recipeID, plan.skill)
        if nextDiff then
            local n = DIFF_COLORS[nextDiff]
            GameTooltip:AddLine(L[TURNS[nextDiff]]:format(at), n[1], n[2], n[3])
        end
    end
    if row.untilSkill then
        UI.AddHint(GameTooltip, L["From the Skill Up Route: crafted until skill %d, however many crafts that takes."]:format(row.untilSkill), true)
    end
    RowCost(q, view)
    if row.enchant then
        GameTooltip:AddLine(L["Enchant"], 1, 1, 1)
        GameTooltip:AddLine(L["The queue plans and shops for this enchant's materials. Apply it with the Enchant button: each one applied comes off the queue."], 0.8, 0.8, 0.8, true)
    end
    if row.unlearned then
        GameTooltip:AddLine(L["Unlearned"], MISSING[1], MISSING[2], MISSING[3])
        GameTooltip:AddLine(L["The queue skips this recipe until it is learned. Its materials are still planned and put on the shopping list."], 0.8, 0.8, 0.8, true)
    end
    if row.noTools then
        GameTooltip:AddLine(L["Missing requirements:"], MISSING[1], MISSING[2], MISSING[3])
        for _, name in ipairs(row.noTools) do
            GameTooltip:AddLine(INDENT .. name, 1, 1, 1)
        end
    end
    if row.missing then
        GameTooltip:AddLine(L["Missing materials:"], MISSING[1], MISSING[2], MISSING[3])
        for _, m in ipairs(row.missing) do
            local by = row.madeBy[m.itemID]
            local c = by and by.qty >= m.qty and COVERED or MISSING
            GameTooltip:AddDoubleLine(INDENT .. FP.ItemName(m.itemID), m.qty, 1, 1, 1, c[1], c[2], c[3])
        end
        for _, m in ipairs(row.missing) do
            local by = row.madeBy[m.itemID]
            if by then
                GameTooltip:AddLine(INDENT .. L["%s: being made by %s"]:format(FP.ItemName(m.itemID), by.text), COVERED[1], COVERED[2], COVERED[3], true)
            end
        end
    end
    if row.fromBank then
        GameTooltip:AddLine(L["Needs from the bank:"], BANK[1], BANK[2], BANK[3])
        for _, m in ipairs(row.fromBank) do
            GameTooltip:AddDoubleLine(INDENT .. FP.ItemName(m.itemID), m.qty, 1, 1, 1, BANK[1], BANK[2], BANK[3])
        end
    end
    if row.fromMail then
        GameTooltip:AddLine(L["Waiting in your mailbox:"], MAIL[1], MAIL[2], MAIL[3])
        for _, m in ipairs(row.fromMail) do
            GameTooltip:AddDoubleLine(INDENT .. FP.ItemName(m.itemID), m.qty, 1, 1, 1, MAIL[1], MAIL[2], MAIL[3])
        end
    end
    if row.fromAlts then
        GameTooltip:AddLine(L["From your other characters (see the Transfer Planner):"], ALTS[1], ALTS[2], ALTS[3])
        for _, m in ipairs(row.fromAlts) do
            GameTooltip:AddDoubleLine(INDENT .. FP.ItemName(m.itemID), m.qty, 1, 1, 1, ALTS[1], ALTS[2], ALTS[3])
        end
    end
end

-- A row's own widgets: icon, remove button, count box with its stepper, the chance and gain columns, the name.
local function BuildRow(row)
    Queue:AttachDrag(row)
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(ROW_H - 6, ROW_H - 6)
    row.icon:SetPoint("LEFT", 18, 0)
    local rm = UI:Button(row, "x", 18, 18, function()
        SettleAllTyped()
        if row.index then Queue:Remove(row.index, Queue:ViewKey()) end
    end)
    rm:SetPoint("RIGHT", -2, 0)
    row.qty = CreateFrame("EditBox", nil, row, "InputBoxTemplate")
    row.qty:SetSize(36, 20)
    row.qty:SetPoint("RIGHT", rm, "LEFT", -32, 0)
    UI:SkinInput(row.qty, "numbox")
    row.qty:SetAutoFocus(false)
    row.qty:SetNumeric(true)
    row.qty:SetMaxLetters(3)
    -- A typed count shows at once, but its prerequisites follow only when the box is left: on the way from
    -- 7 to 12 the box reads 1, which is not a count to plan for.
    row.qty:SetScript("OnTextChanged", function(s, user)
        local q = user and row.index and Queue:Data(Queue:ViewKey())[row.index]
        if q then
            if row.typed ~= q then row.typed, row.typedFrom, row.typedKey = q, q.qty, Queue:ViewKey() end
            q.qty = math.max(1, tonumber(s:GetText()) or 1)
            FP:Changed("queue")
        end
    end)
    -- A frame later, so a click on the stepper (which leaves the box first) settles it with its own count.
    row.qty:HookScript("OnEditFocusLost", function() C_Timer.After(0, function() SettleTyped(row) end) end)
    row.qty:SetScript("OnEscapePressed", function(s) s:ClearFocus() end)
    row.qty:SetScript("OnEnterPressed", function(s) s:ClearFocus() end)
    UI:Stepper(row.qty, 1, 999, function(v)
        local q, key = row.typed, row.typedKey
        if q then
            q.qty = row.typedFrom
            row.typed, row.typedFrom, row.typedKey = nil, nil, nil
        else
            q, key = row.index and Queue:Data(Queue:ViewKey())[row.index], Queue:ViewKey()
        end
        if q then Queue:SetQty(q, v, key) end
    end)
    -- Expected skill ups from the row's crafts, "+3", and before it the skill up chance, "46%", both in its
    -- skill up color. Fixed widths keep the two columns lined up down the rows, as in the recipe list.
    row.gain = UI:Text(row, 0)
    row.gain:SetPoint("RIGHT", row.qty.minus, "LEFT", -6, 0)
    row.gain:SetJustifyH("RIGHT")
    row.gain:SetWidth(28)
    row.chance = UI:Text(row, 0)
    row.chance:SetPoint("RIGHT", row.gain, "LEFT", -4, 0)
    row.chance:SetJustifyH("RIGHT")
    row.chance:SetWidth(40)
    row.name = UI:Text(row, 0)
    row.name:SetPoint("LEFT", row.icon, "RIGHT", 4, 0)
    row.name:SetPoint("RIGHT", row.chance, "LEFT", -4, 0)
    row.name:SetWordWrap(false)
end

-- The window buttons, in the order they are used: Craft Queue at the left, the two stop buttons a run brings after
-- it, and Clear Queue alone at the right, away from the one clicked again and again.
local function BuildButtons(f)
    -- What the queue is short of goes on the shopping list by itself (Core/Shopping.lua).
    UI:AddWindowButtons(f, 46)
    f.craft = UI:Button(f, L["Craft Queue"], 104, 24, function() SettleAllTyped() Queue:StartRun() end, true)
    f.craft:SetPoint("BOTTOMLEFT", 14, 14)
    f.craft:SetAttribute("macrotext", "")
    f.stopQueue = UI:Button(f, L["Stop Queue"], 104, 24, function() Queue:StopRun() end, true)
    f.stopQueue:SetPoint("LEFT", f.craft, "RIGHT", 6, 0)
    f.stopCraft = UI:Button(f, L["Stop Craft"], 100, 24, function() Queue:SkipCurrent() end, true)
    -- Before their /stopcasting runs, so the interrupt it causes is known to be ours (Core/QueueRunner.lua).
    for _, b in ipairs({ f.stopQueue, f.stopCraft }) do b:SetScript("PreClick", function() Queue:MarkStopping() end) end
    f.stopCraft:SetPoint("LEFT", f.stopQueue, "RIGHT", 6, 0)
    local clear = UI:Button(f, L["Clear Queue"], 100, 24, function() SettleAllTyped() Queue:Clear(Queue:ViewKey()) end)
    clear:SetPoint("BOTTOMRIGHT", -14, 14)
    UI:Tooltip(f.stopCraft, L["Stops the current craft and moves on to the next recipe in the queue."], "ANCHOR_TOP")
    f.stopQueue:Hide()
    f.stopCraft:Hide()
end

-- The status line, and at its right the skill the queue should reach.
local function BuildStatus(f)
    -- The skill the whole queue should reach, per profession, at the right of the status line.
    f.skill = UI:Text(f, -1)
    f.skill:SetJustifyH("RIGHT")
    -- A text takes no mouse, so a frame over it shows what it means.
    local skillHover = CreateFrame("Frame", nil, f)
    skillHover:SetAllPoints(f.skill)
    skillHover:EnableMouse(true)
    UI:Tooltip(skillHover, function(tip)
        local gray = 0.8
        tip:AddLine(L["Expected Skill"], 1, 1, 1)
        tip:AddLine(L["The skill this queue should take each profession to, crafted from the top down, starting at the skill now. An estimate: each craft counts for its chance of a skill up, so the real result can end a little higher or lower."], gray, gray, gray, true)
        for _, t in ipairs(f.skillTotals or {}) do
            local to = Whole(t.to)
            if to > t.from then
                tip:AddLine(" ")
                tip:AddDoubleLine(t.name, L["%d to %d"]:format(t.from, to), 1, 0.82, 0, 1, 1, 1)
                if t.route then tip:AddLine(L["A Skill Up Route step counts no further than the skill it stops at. The queue keeps crafting it until then, so that skill is reached."], gray, gray, gray, true) end
                if t.cap > 0 and to >= t.cap and t.cap < FP.MAX_SKILL then tip:AddLine(L["%d is the cap of the rank trained. Crafts past it give no skill ups until the next rank is trained."]:format(t.cap), gray, gray, gray, true) end
            end
        end
        local unlearned = f.skillTotals and f.skillTotals.unlearned or 0
        if unlearned > 0 then
            tip:AddLine(" ")
            tip:AddLine(L["%d queued recipe(s) not learned yet are not counted."]:format(unlearned), 1, 0.82, 0, true)
        end
    end, "ANCHOR_TOP")
    -- What the whole queue's materials cost, at the right too (Queue:Update places the two).
    f.cost = UI:Text(f, -1)
    f.cost:SetJustifyH("RIGHT")
    local costHover = CreateFrame("Frame", nil, f)
    costHover:SetAllPoints(f.cost)
    costHover:EnableMouse(true)
    UI:Tooltip(costHover, function(tip)
        local c, P = f.costInfo, FP.Prices
        if not c then return false end
        tip:AddLine(L["Materials"], 1, 1, 1)
        tip:AddLine(L["What the materials for the whole queue cost. What one queued recipe makes for another is not counted twice."], 0.8, 0.8, 0.8, true)
        tip:AddLine(" ")
        tip:AddDoubleLine(L["All Materials"], P:Format(c.total), 1, 0.82, 0, 1, 1, 1)
        tip:AddDoubleLine(L["Already Held"], P:Format(c.total - c.missing), 1, 0.82, 0, 1, 1, 1)
        tip:AddDoubleLine(L["Still to Buy"], P:Format(c.missing), 1, 0.82, 0, 1, 1, 1)
        if c.sales > 0 or c.unsold > 0 then
            tip:AddLine(" ")
            if c.sales > 0 then tip:AddDoubleLine(L["Auction Sales After the 5% Cut"], P:Format(c.sales), 1, 0.82, 0, 1, 1, 1) end
            if c.profit then
                local color = c.profit >= 0 and UI.STATUS_COLORS.full or MISSING
                tip:AddDoubleLine(L[c.profit >= 0 and "Profit" or "Loss"], P:Format(math.abs(c.profit)), 1, 0.82, 0, color[1], color[2], color[3])
            end
            if c.unsold > 0 then
                tip:AddLine(L["%d item(s) the queue makes are soulbound or have no auction price, and count for nothing."]:format(c.unsold), 0.8, 0.8, 0.8, true)
            end
        end
        tip:AddLine(" ")
        if c.unpriced > 0 then tip:AddLine(L["Some reagents have no price, so the real cost is higher."], 1, 0.5, 0.3, true) end
        if FP.db.ownedFree then
            tip:AddLine(L["Materials you hold are counted as free (Options, General, Costs)."], 0.6, 0.6, 0.6, true)
        end
        tip:AddLine(L["The cheapest of the vendor price, the auction price and the cost of crafting it."], 0.6, 0.6, 0.6, true)
        local scan = P:ScanText()
        if scan then tip:AddLine(scan) end
    end, "ANCHOR_TOP")
    -- A long status takes a second line. Both texts hang on their middle, so two lines spread into the gaps above
    -- and below the one line: between the buttons under it and the list over it.
    f.status = UI:Text(f, -1)
    f.status:SetPoint("LEFT", f, "BOTTOMLEFT", 14, 86)
    f.status:SetWordWrap(true)
    f.status:SetMaxLines(2)
end

-- The notice box over the list: a prompt that waits for a click, or a note that fades.
local function BuildNotice(f)
    -- Own frame above the rows, so the list can't cover it; it never takes the mouse.
    local notice = CreateFrame("Frame", nil, f, "BackdropTemplate")
    notice:SetPoint("BOTTOMLEFT", 14, 104)
    notice:SetPoint("BOTTOMRIGHT", -14, 104)
    notice:SetHeight(44)
    notice:SetFrameLevel(f:GetFrameLevel() + 20)
    UI:Skin(notice, "button", true) -- solid: it lies over the list's rows, whose text would show through
    notice:SetBackdropBorderColor(1, 0.82, 0, 1)
    notice.text = UI:Text(notice, 1, "CENTER")
    notice.text:SetPoint("LEFT", 8, 0)
    notice.text:SetPoint("RIGHT", -8, 0)
    notice.text:SetTextColor(1, 0.82, 0)
    notice.text:SetText(L["Profession window changed. Click the game world to craft."])
    notice.anim = notice:CreateAnimationGroup()
    local fade = notice.anim:CreateAnimation("Alpha")
    fade:SetFromAlpha(1)
    fade:SetToAlpha(0)
    fade:SetStartDelay(3)
    fade:SetDuration(4)
    notice.anim:SetScript("OnFinished", function() notice:Hide() end)
    notice:Hide()
    f.notice = notice
end

function Queue:Create()
    local f = UI:CreateSidePanel({ name = "ProfessionsForeverQueueFrame", key = "queue", title = L["Crafting Queue"],
        width = 460, height = 460, onShow = function()
            Queue:ResetViewUnless(FP.Transfer.frame)
            Queue:Update()
        end })
    self.frame = f
    UI.CloseInCombat(f)
    self:AddViewPicker(f)

    UI:AddPanelList(f, { name = "ProfessionsForeverQueueScroll", top = 40, bottom = 100, rows = ROWS, rowH = ROW_H,
        update = function() Queue:Update() end, onClick = RowClick, rightClick = true, tooltip = RowTooltip, build = BuildRow })

    f.empty = UI:Text(f, 0, "CENTER")
    f.empty:SetPoint("CENTER", 0, 20)
    f.empty:SetText(L["Crafting queue is empty"])
    BuildButtons(f)
    BuildStatus(f)
    BuildNotice(f)
end

function Queue:ShowNotice(text)
    local n = self.frame and self.frame.notice
    if not n then return end
    n.text:SetText(text or L["Profession window changed. Click the game world to craft."])
    n.anim:Stop()
    n:SetAlpha(1)
    n:Show()
    if not text then n.anim:Play() end -- a waiting prompt stays until the click or Stop
end

function Queue:HideNotice()
    local n = self.frame and self.frame.notice
    if not n then return end
    n.anim:Stop()
    n:Hide()
end

Queue.Toggle = UI.ToggleSidePanel
