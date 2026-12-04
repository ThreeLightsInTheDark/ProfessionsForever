local _, FP = ...
local L = FP.L
local Panel = {}
FP.GuidePanel = Panel

-- The Skill Up Route window: the leveling route (Core/Guide.lua) of one profession, picked at the top: one of this
-- character's, one it has not learned, or another character's. The steps of the rank being leveled come first, with
-- everything they take in total, then the later ranks. Steps go to the Crafting Queue from here.
local ROWS, ROW_H = 18, 22
local RANK_NAMES = { "Apprentice", "Journeyman", "Expert", "Artisan" }
local GOALS = { { "cheapest", "Cheapest" }, { "profit", "Most Profit" }, { "crafts", "Fewest Crafts" } }
local GRAY, GOLD = { 0.6, 0.6, 0.6 }, { 1, 0.82, 0 }
local SIDE_W, COST_W = 84, 96 -- a row's two columns at the right: its skills or counts, and before it its cost

local subjects -- Guide:Subjects(), until something about the professions changes
local routes = {} -- [subject id] = its route, worked out on first use and dropped by Panel:Invalidate
-- The subject the window shows is kept for the character as chardb.guideSelected (its id; nil for the first), so the
-- window opens on it again and the footer cell shows it.

local function Id(who) return (who.key or "") .. ":" .. who.skillLine end

local function Subjects()
    subjects = subjects or FP.Guide:Subjects()
    return subjects
end

-- Whether the route is one of this character's own learned professions: those follow its skill ups, show in the
-- footer cell and can open their recipes.
local function IsOwn(who) return not who.key and not who.unlearned end

local function Whole(crafts) return math.ceil(crafts - 1e-6) end

-- What a step reads as: its line, and the short text at the right of its row.
local function StepText(s)
    if s.kind == "rank" then return L["Train %s"]:format(L[RANK_NAMES[s.rank]]), L["At Skill %d"]:format(s.skill) end
    local range = s.extra and (s.tool or s.kind == "buy") and L["Tool"] or s.extra and L["For Next Step"] or ("%d - %d"):format(s.from, s.to)
    if s.kind == "gap" then return L["No Recipe Gives a Skill Up"], range end
    if s.kind == "buy" then return L["Buy %s"]:format(FP.ItemName(s.itemID)), range end
    return ("%d x %s"):format(s.count or Whole(s.crafts), C_Spell.GetSpellName(s.recipeID) or ""), range
end

-- This character's level. The level-up event comes before UnitLevel changes, so its level is kept.
local leveledTo
local function Level() return leveledTo or UnitLevel("player") end

-- A rank this character is too low in level to train is marked (s.blocked) and says so in place of its skill.
-- Other characters' levels aren't known. The route lists a rank as soon as it can be trained; a blocked one goes
-- after the steps of the rank held instead, which can all still be done, so it doesn't read as a stop before them.
local function Label(route)
    local steps, held = {}, {}
    for _, s in ipairs(route.steps) do
        s.text, s.detail = StepText(s)
        s.blocked = s.kind == "rank" and not route.who.key and Level() < s.level or nil
        if s.blocked then
            s.detail = L["Requires Level %d"]:format(s.level)
            held[#held + 1] = s
        else
            while held[1] and s.bracket > held[1].bracket do steps[#steps + 1] = table.remove(held, 1) end
            steps[#steps + 1] = s
        end
    end
    for _, s in ipairs(held) do steps[#steps + 1] = s end
    route.steps = steps
    return route
end

local function RouteOf(who)
    local id = Id(who)
    local route = routes[id]
    if not route then
        route = Label(FP.Guide:For(who, FP.db.guideGoal))
        routes[id] = route
    end
    return route
end

-- The subject picked in the window, while it is still there to level (not at 300, not unlearned again); else nil.
local function Picked()
    local id = FP.chardb.guideSelected
    for _, who in ipairs(Subjects()) do
        if Id(who) == id then return who end
    end
end

-- The subject the window shows: the one picked, else the first.
local function Current() return Picked() or Subjects()[1] end

-- Every route is worked out again the next time something shows it: after a recipe learned, a rank trained, a talent
-- changed, a trainer's window read, new prices, or a changed goal or option.
function Panel:Invalidate()
    subjects = nil
    wipe(routes)
    self:Update()
    local UI = FP.UI
    if UI.frame and UI.frame:IsShown() then UI:RefreshFooter() end
end

-- After a skill up the routes of this character move on to the new skill; working them out again waits for the
-- window to be opened, so a run of crafts costs nothing here.
local function SkillChanged()
    local old = subjects or {}
    subjects = nil
    local now = {}
    for _, who in ipairs(Subjects()) do now[Id(who)] = who end
    for _, was in ipairs(old) do
        local id = Id(was)
        local route, who = routes[id], now[id]
        if route then
            local keep = who and IsOwn(was) and IsOwn(who) and who.maxRank == was.maxRank and who.rank >= route.from
            if keep and who.rank > route.from then
                keep = FP.Guide:Advance(route, who.rank)
                route.stale = true
            end
            if keep then
                route.who = who
                Label(route)
            else
                routes[id] = nil
            end
        end
    end
    Panel:Update()
    local UI = FP.UI
    if UI.frame and UI.frame:IsShown() then UI:RefreshFooter() end
end

local function DropStale()
    for id, route in pairs(routes) do
        if route.stale then routes[id] = nil end
    end
end

---------------------------------------------------------------------------
-- The footer cell and the tooltips of the cell and the quick button
---------------------------------------------------------------------------
-- This character's own routes: { { name, steps = { { text, detail } } } }.
function Panel:NextSteps()
    local out = {}
    for _, who in ipairs(Subjects()) do
        if IsOwn(who) then
            local route = RouteOf(who)
            if route.steps[1] then out[#out + 1] = { name = who.name, steps = route.steps } end
        end
    end
    return out
end

-- First line of the footer cell: the next thing to do in the route last picked in the window (another character's
-- is named with that character); with none picked, in the first of this character's professions with a route.
function Panel:Summary()
    local who = Picked()
    if who then
        local s = RouteOf(who).steps[1]
        if s then return who.key and (who.owner .. ": " .. who.name) or who.name, s.text, s.detail end
        return
    end
    for _, who in ipairs(Subjects()) do
        if IsOwn(who) then
            local s = RouteOf(who).steps[1]
            if s then return who.name, s.text, s.detail end
        end
    end
end

function Panel:Open() FP.UI:ShowSidePanel(self) end
Panel.Toggle = FP.UI.ToggleSidePanel

---------------------------------------------------------------------------
-- Rows
---------------------------------------------------------------------------
local function Money(copper) return FP.Prices:Format(copper) end

-- A cost that can be a gain (Most Profit): what is left to pay, or in green with a plus what comes back.
local function Net(copper)
    if copper < 0 then return "|cff33e633+" .. Money(-copper) .. "|r" end
    return Money(copper)
end

-- "Profit" in green or "Loss" in red with the amount, at the right of a tooltip line.
local function AddProfit(tip, copper)
    local c = copper >= 0 and FP.UI.STATUS_COLORS.full or FP.UI.STATUS_COLORS.missing
    tip:AddDoubleLine(L[copper >= 0 and "Profit" or "Loss"], Money(math.abs(copper)), 1, 0.82, 0, c[1], c[2], c[3])
end

-- What a rank's steps cost, or how many crafts they take when there are no prices.
local function BracketNote(route, b)
    if route.priced then return Net(b.cost + b.learn) end
    local crafts = 0
    for _, s in ipairs(route.steps) do
        if s.bracket == b.cap and s.count then crafts = crafts + s.count end
    end
    return L["%d Crafts"]:format(crafts)
end

-- Flat list for the scroll area: the rank being leveled (its steps, then its materials in total), then each later
-- rank's steps under its own header.
local function BuildRows(route)
    local rows = {}
    for i, b in ipairs(route.brackets) do
        rows[#rows + 1] = { kind = "head", text = L[i == 1 and "Now: to Skill %d" or "Later: to Skill %d"]:format(b.cap), note = BracketNote(route, b), b = b }
        for _, s in ipairs(route.steps) do
            if s.bracket == b.cap then rows[#rows + 1] = { kind = "step", s = s } end
        end
        if i == 1 and #b.items > 0 then
            rows[#rows + 1] = { kind = "head", text = L["Materials to Skill %d"]:format(b.cap), note = "" }
            for _, r in ipairs(b.items) do rows[#rows + 1] = { kind = "reagent", r = r, cap = b.cap } end
        end
    end
    return rows
end

-- A step's color: a step that gives skill ups has its recipe's skill up color (the game's orange, yellow or green) at
-- the skill it starts at; a part made only for the next step (s.extra) gives none and is plain.
local PLAIN = { 0.92, 0.92, 0.92 }
local function StepColor(s)
    local colors = FP.UI.STATUS_COLORS
    if s.kind == "rank" then return s.blocked and colors.missing or colors.partial end
    if s.kind == "gap" then return colors.none end
    if s.extra then return PLAIN end
    return FP.UI.DIFF_COLORS[FP.Recipes:DifficultyAt(s.recipeID, s.from)] or FP.UI.WHITE_RGB
end


local SALE_LINES = { { "vendor", "Sell to a Vendor" }, { "auction", "Sell at Auction" }, { "disenchant", "Disenchant" } }

local function StepTooltip(tip, route, s)
    tip:AddLine(s.text, 1, 1, 1, true)
    if s.kind == "rank" then
        tip:AddLine(L["Can be trained from skill %d."]:format(s.skill), 0.8, 0.8, 0.8, true)
        if s.level > 0 then
            local c = route.who.key and GRAY or s.blocked and FP.UI.STATUS_COLORS.missing or FP.UI.STATUS_COLORS.full
            tip:AddLine(L["Requires Level %d"]:format(s.level), c[1], c[2], c[3])
            if s.blocked then tip:AddLine(L["You are level %d. A trainer won't teach this rank until then, so the route stops at skill %d."]:format(Level(), s.bracket), 0.8, 0.8, 0.8, true) end
        end
        if not route.who.key then tip:AddLine(L["Right-click: waypoint to where it is trained"], 0.5, 0.8, 1) end
        return
    end
    if s.kind == "gap" then
        tip:AddLine(L["None of the recipes you know, a trainer teaches or a vendor always sells gives a skill up from %d to %d."]:format(s.from, s.to), 0.8, 0.8, 0.8, true)
        return
    end
    if s.kind == "buy" then
        tip:AddLine(L["A tool the steps after it need. A vendor sells it."], 0.8, 0.8, 0.8, true)
        if route.priced then tip:AddDoubleLine(L["Cost"], Money(s.price), 1, 0.82, 0, 1, 1, 1) end
        if not route.who.key then tip:AddLine(L["Right-click: waypoint to a vendor that sells it"], 0.5, 0.8, 1) end
        return
    end
    if s.tool and s.extra then
        tip:AddLine(L["A tool the steps after it need, made once. No skill up is counted on."], 0.8, 0.8, 0.8, true)
    elseif s.extra then
        tip:AddLine(L["Made for the next step: its materials cost less than buying it. No skill ups are counted on."], 0.8, 0.8, 0.8, true)
    else
        tip:AddLine(L["Skill %d to %d, about %d crafts."]:format(s.from, s.to, s.count), 0.8, 0.8, 0.8, true)
    end
    if s.tool and not s.extra then
        tip:AddLine(L["A tool the steps after it need, made here because the craft also gives a skill up."], 0.8, 0.8, 0.8, true)
    elseif s.kind == "part" and not s.extra then tip:AddLine(L["Later steps use what this makes. If your skill gets there sooner, the queue stops it and the rest is made just before the step that uses it."], 0.8, 0.8, 0.8, true) end
    if s.learn then
        local line
        if s.how == "vendor" then
            line = s.guess and L["Not learned: a vendor sells it, usable from about skill %d (estimated)."] or L["Not learned: a vendor sells it, usable from skill %d."]
        else
            line = s.guess and L["Not learned: a trainer teaches it at about skill %d (estimated)."] or L["Not learned: a trainer teaches it at skill %d."]
        end
        tip:AddLine(line:format(s.learnSkill), 1, 0.82, 0, true)
        if route.priced and (s.learnCost or 0) > 0 then tip:AddDoubleLine(L["Cost to Learn"], Money(s.learnCost), 0.8, 0.8, 0.8, 1, 1, 1) end
    end
    if route.priced then
        tip:AddLine(" ")
        tip:AddDoubleLine(L["Materials"], Money(s.cost), 1, 0.82, 0, 1, 1, 1)
        for _, m in ipairs(s.mats) do
            local right = m.buy == 0 and L["Made by an Earlier Step"] or Money(m.cost)
            tip:AddDoubleLine(("    %s x%d"):format(FP.ItemName(m.itemID), m.need), right, 0.8, 0.8, 0.8, 0.8, 0.8, 0.8)
        end
        if s.unpriced then tip:AddLine(L["Some reagents have no price, so the real cost is higher."], 1, 0.5, 0.3, true) end
        if s.sale then
            tip:AddLine(" ")
            tip:AddLine(L["What They Are Worth"], 1, 0.82, 0)
            for _, line in ipairs(SALE_LINES) do
                local value = s.sale[line[1]]
                if value then
                    local best = s.sale.best == line[1]
                    local c = best and FP.UI.STATUS_COLORS.full or { 0.8, 0.8, 0.8 }
                    tip:AddDoubleLine("    " .. L[line[2]] .. (best and ("  " .. L["(Best)"]) or ""), Money(value), c[1], c[2], c[3], 1, 1, 1)
                end
            end
            AddProfit(tip, s.sale.bestValue - s.cost)
        end
    end
    tip:AddLine(" ")
    if IsOwn(route.who) then tip:AddLine(L["Click: open this recipe"], 0.5, 0.8, 1) end
    tip:AddLine(L["Shift-click: queue this step"], 0.5, 0.8, 1)
    if s.learn and not route.who.key then tip:AddLine(L["Right-click: waypoint to where it is learned"], 0.5, 0.8, 1) end
end

local function RowTooltip(row)
    local e = row.entry
    local route = Panel.route
    if not e or not route or (e.kind == "head" and not (e.b and route.priced)) then return false end
    local tip = GameTooltip
    if e.kind == "head" then
        -- What the rank's steps take and give back, whatever the goal.
        local b = e.b
        tip:AddLine(e.text, 1, 1, 1)
        tip:AddDoubleLine(L["Materials"], Money(b.spend), 0.8, 0.8, 0.8, 1, 1, 1)
        if b.learn > 0 then tip:AddDoubleLine(L["Recipes to Learn"], Money(b.learn), 0.8, 0.8, 0.8, 1, 1, 1) end
        tip:AddDoubleLine(L["What the Crafts Sell For"], Money(b.sales), 0.8, 0.8, 0.8, 1, 1, 1)
        AddProfit(tip, b.sales - b.spend - b.learn)
        tip:AddLine(L["Each craft sold the best way: to a vendor, at auction less the cut, or disenchanted. Selling that many of one item may not fetch the price shown."], 0.6, 0.6, 0.6, true)
    elseif e.kind == "step" then
        StepTooltip(tip, route, e.s)
    else
        local r = e.r
        tip:AddLine(FP.ItemName(r.itemID), 1, 1, 1)
        tip:AddDoubleLine(L["Needed to Skill %d"]:format(e.cap), tostring(r.need), 0.8, 0.8, 0.8, 1, 1, 1)
        tip:AddDoubleLine(L["You Have"], tostring(FP.Guide:Held(route.who, r.itemID)), 0.8, 0.8, 0.8, 1, 1, 1)
        if route.priced then
            tip:AddDoubleLine(route.context.ownedFree and L["Cost of What Is Missing"] or L["Cost"], Money(r.cost), 0.8, 0.8, 0.8, 1, 1, 1)
            FP.Prices:AddUnitLine(tip, r.itemID)
            FP.Prices:AddVendorLine(tip, r.itemID)
        end
    end
end

-- Queues steps of the shown route and says so.
local function QueueSteps(steps)
    local route = Panel.route
    local who = route.who
    local recipes, crafts = FP.Guide:QueueSteps(route, steps)
    if recipes == 0 then return end
    if crafts == 0 then
        FP:Print(L["The queue already has these steps."])
    elseif who.key then
        FP:Print(L["Queued %d crafts of %d recipes for %s from the Skill Up Route."]:format(crafts, recipes, who.owner))
    else
        FP:Print(L["Queued %d crafts of %d recipes from the Skill Up Route."]:format(crafts, recipes))
    end
end

-- Waypoint to where a step's recipe is learned: its nearest trainer, else the vendor that always has it.
local function LearnWaypoint(s)
    local W = FP.Waypoint
    local name = C_Spell.GetSpellName(s.recipeID) or ""
    local trainer = W:TrainersFor(s.recipeID)[1]
    if trainer then return W:ForSpot(trainer, trainer.npc, name) end
    local vendor = W.SteadyVendor(s.recipeID)
    if vendor then return W:ForSpot(vendor, vendor.name, name) end
    FP:Print(L["No known location for %s."]:format(name))
end

-- A step with the steps just ahead of it that make its reagents: queued together, so nothing it uses is bought
-- that the route means to make.
local function WithMakers(route, step)
    local out = {}
    for _, s in ipairs(route.steps) do
        if s == step then
            out[#out + 1] = s
            return out
        end
        if s.extra then out[#out + 1] = s else out = {} end
    end
    return { step }
end

-- Right-click sets the waypoint, as everywhere else: to a rank's trainer, or to where a step's recipe is learned. A
-- plain click on a rank still does it too.
local function RowClick(row, button)
    local e, route = row.entry, Panel.route
    if not (e and route and e.kind == "step") then return end
    local s, who = e.s, route.who
    if s.kind == "rank" then
        if not who.key then FP.Waypoint:NearestTrainer(who.name, s.cap) end
    elseif s.kind == "buy" then
        local W = FP.Waypoint
        if button ~= "RightButton" or who.key then return end
        if W:VendorNavAvailable(s.itemID) then return W:NearestVendor(s.itemID) end
        FP:Print(L["No known location for %s."]:format(FP.ItemName(s.itemID)))
    elseif s.recipeID then
        if button == "RightButton" then
            if s.learn and not who.key then LearnWaypoint(s) end
        elseif IsShiftKeyDown() then
            QueueSteps(WithMakers(route, s))
        elseif IsOwn(who) then
            FP.UI:OpenRecipe(s.recipeID, who.skillLine)
        end
    end
end

local function RowIcon(e)
    if e.kind == "reagent" then return C_Item.GetItemIconByID(e.r.itemID) end
    local s = e.s
    if s.kind == "buy" then return C_Item.GetItemIconByID(s.itemID) end
    if not s.recipeID then return end
    local made = FP.RecipeOutputs[s.recipeID]
    return made and C_Item.GetItemIconByID(made) or C_Spell.GetSpellTexture(s.recipeID)
end

local function PaintRow(row, e)
    local colors = FP.UI.STATUS_COLORS
    local kind = e.kind
    row.bg:SetShown(kind == "head")
    local icon = kind ~= "head" and RowIcon(e)
    row.icon:SetShown(icon and true or false)
    row.icon:SetTexture(icon)
    row.name:ClearAllPoints()
    row.name:SetPoint("LEFT", icon and row.icon or row, icon and "RIGHT" or "LEFT", icon and 4 or 8, 0)
    row.name:SetPoint("RIGHT", row.cost, "LEFT", -4, 0)
    row.side:SetTextColor(GRAY[1], GRAY[2], GRAY[3])
    -- A rank's row has no cost, so its text at the right ("Requires Level 20") may run over that column.
    row.side:SetWidth((kind == "step" and e.s.kind == "rank") and SIDE_W + 4 + COST_W or SIDE_W)
    row.cost:SetText("")
    if kind == "head" then
        row.name:SetText(e.text)
        row.name:SetTextColor(GOLD[1], GOLD[2], GOLD[3])
        row.side:SetText(e.note)
        row.side:SetTextColor(0.9, 0.9, 0.9)
    elseif kind == "step" then
        local s = e.s
        local c = StepColor(s)
        row.name:SetText(s.text .. (s.learn and ("  |cffffd100" .. L["(Learn First)"] .. "|r") or ""))
        row.name:SetTextColor(c[1], c[2], c[3])
        row.side:SetText(s.detail)
        if s.blocked then row.side:SetTextColor(colors.missing[1], colors.missing[2], colors.missing[3]) end
        if Panel.route.priced and s.recipeID then row.cost:SetText(Net(s.net + (s.learnCost or 0))) end
        if Panel.route.priced and s.kind == "buy" then row.cost:SetText(Money(s.price)) end
    else
        local r = e.r
        local c = r.have >= r.need and colors.full or colors.missing
        row.name:SetText(FP.ItemName(r.itemID))
        row.name:SetTextColor(0.92, 0.92, 0.92)
        row.side:SetText(r.have .. " / " .. r.need)
        row.side:SetTextColor(c[1], c[2], c[3])
        if Panel.route.priced then row.cost:SetText(Money(r.cost)) end
    end
end

-- Draws the rows at the list's scroll position.
local function Paint()
    local f = Panel.frame
    local rows = Panel.rows or {}
    local shown = FP.UI.PanelRows(f) -- fewer than ROWS while the panel is docked shorter
    FauxScrollFrame_Update(f.scroll, #rows, shown, ROW_H)
    f.scroll.barSetRange(math.max(0, #rows - shown) * ROW_H)
    local offset = FauxScrollFrame_GetOffset(f.scroll)
    for i, row in ipairs(f.rows) do
        local e = i <= shown and rows[offset + i] or nil
        row.entry = e
        if e then
            PaintRow(row, e)
            row:Show()
        else
            row:Hide()
        end
    end
end

-- The steps the two queue buttons take: the first one to craft, with the steps ahead of it that make its reagents,
-- and every one of the rank being leveled.
local function NextSteps(route)
    local out = {}
    for _, s in ipairs(route.steps) do
        if s.recipeID then
            out[#out + 1] = s
            if not s.extra then return out end
        end
    end
    return out
end

local function RankSteps(route)
    local out, cap = {}, route.brackets[1] and route.brackets[1].cap
    for _, s in ipairs(route.steps) do
        if s.recipeID and s.bracket == cap then out[#out + 1] = s end
    end
    return out, cap
end

-- Redraws the window; what is held and what it costs are counted again.
function Panel:Update()
    local f = self.frame
    if not f or not f:IsShown() then return end
    local who = Current()
    local route = who and RouteOf(who)
    self.route = route
    f.pick:Refresh()
    f.goal:Refresh()
    f.empty:SetShown(not route or #route.steps == 0)
    if route then
        FP.Guide:Reprice(route)
        Label(route)
    end
    self.rows = route and BuildRows(route) or {}
    local status = ""
    if route and #route.brackets > 0 then
        local first = route.brackets[1]
        if route.priced then
            status = L["To %d: %s"]:format(first.cap, Net(first.cost + first.learn)) .. "     " .. L["To %d: %s"]:format(route.to, Net(route.cost))
            if route.unpriced then status = status .. "  |cffff8040" .. L["(Some Prices Unknown)"] .. "|r" end
        else
            local total = 0
            for _, s in ipairs(route.steps) do total = total + (s.count or 0) end
            status = L["To %d: %s"]:format(first.cap, BracketNote(route, first)) .. "     " .. L["To %d: %s"]:format(route.to, L["%d Crafts"]:format(total))
        end
    end
    f.status:SetText(status)
    local _, cap = RankSteps(route or { steps = {}, brackets = {} })
    f.queueRank:SetLabel(cap and L["Queue to Skill %d"]:format(cap) or L["Queue This Rank"])
    local can = route ~= nil and #NextSteps(route) > 0
    f.queueNext:SetActive(can)
    f.queueRank:SetActive(can)
    Paint()
end

local function GoalLabel(goal)
    for _, g in ipairs(GOALS) do
        if g[1] == goal then return L[g[2]] end
    end
end

local function SubjectLabel(who)
    if who.unlearned then return ("%s (%s)"):format(who.name, L["Not Learned"]) end
    local text = ("%s (%d)"):format(who.name, who.rank)
    return who.key and (who.owner .. ": " .. text) or text
end

function Panel:Create()
    local UI = FP.UI
    local f = UI:CreateSidePanel({ name = "ProfessionsForeverSkillUpFrame", key = "skillup", title = L["Skill Up Route"],
        width = 480, height = 520, onShow = function()
            DropStale()
            Panel:Update()
        end })
    self.frame = f

    -- Whose route and which profession.
    f.pick = UI:Dropdown(f, 270, 24, function()
        local who = Current()
        return who and SubjectLabel(who) or L["No Profession to Level"]
    end, function()
        local items, current = {}, Current()
        for _, who in ipairs(Subjects()) do
            items[#items + 1] = { text = SubjectLabel(who), icon = who.icon, checked = who == current, onSelect = function()
                FP.chardb.guideSelected = Id(who)
                f.scroll.barScrollTo(0)
                Panel:Update()
                if UI.frame and UI.frame:IsShown() then UI:RefreshFooter() end
            end }
        end
        return items
    end)
    f.pick:SetPoint("TOPLEFT", 10, -36)
    UI:Tooltip(f.pick, L["The profession whose leveling route is shown: one of yours, one you have not learned yet (the route and its cost from 1 to 300), or another of your characters'."], "ANCHOR_TOP")

    f.goal = UI:Dropdown(f, 170, 24, function() return L["Goal: %s"]:format(GoalLabel(FP.db.guideGoal)) end, function()
        local items = {}
        for _, g in ipairs(GOALS) do
            items[#items + 1] = { text = L[g[2]], checked = FP.db.guideGoal == g[1], onSelect = function()
                FP.db.guideGoal = g[1]
                Panel:Invalidate()
            end }
        end
        return items
    end)
    f.goal:SetPoint("TOPRIGHT", -UI.BAR_GUTTER, -36)
    UI:Tooltip(f.goal, function(tip)
        tip:AddLine(L["Goal"], 1, 1, 1)
        tip:AddLine(L["Cheapest: the route whose materials and recipes cost the least at your prices."], 0.8, 0.8, 0.8, true)
        tip:AddLine(L["Most Profit: the route that leaves the most after selling what you make, each craft the best way (vendor, auction less the cut, or disenchanting when one of your characters can). Amounts in green with a plus are a gain. A craft's gain is counted for no more than two crafts per skill point, and not at all once a recipe takes more than four."], 0.8, 0.8, 0.8, true)
        tip:AddLine(L["Fewest Crafts: the route with the fewest crafts, whatever they cost."], 0.8, 0.8, 0.8, true)
        if not FP.Prices:Available() then
            tip:AddLine(L["Cheapest and Most Profit need Auctionator's prices; without them the route is the one with the fewest crafts."], 1, 0.5, 0.3, true)
        end
    end, "ANCHOR_TOP")

    UI:AddPanelList(f, { name = "ProfessionsForeverSkillUpScroll", top = 66, bottom = 62, rows = ROWS, rowH = ROW_H,
        update = Paint, rowBg = true, tooltip = RowTooltip, onClick = RowClick, rightClick = true,
        build = function(row)
            row.icon = row:CreateTexture(nil, "ARTWORK")
            row.icon:SetSize(ROW_H - 4, ROW_H - 4)
            row.icon:SetPoint("LEFT", 6, 0)
            UI.TrimIcon(row.icon)
            row.side = UI:Text(row, -1, "RIGHT")
            row.side:SetPoint("RIGHT", -6, 0)
            row.side:SetWidth(SIDE_W)
            row.side:SetWordWrap(false)
            row.cost = UI:Text(row, -1, "RIGHT")
            row.cost:SetPoint("RIGHT", row.side, "LEFT", -4, 0)
            row.cost:SetWidth(COST_W)
            row.cost:SetWordWrap(false)
            row.cost:SetTextColor(0.85, 0.85, 0.85)
            row.name = UI:Text(row, 0)
            row.name:SetWordWrap(false)
        end })

    f.status = UI:Text(f, 0)
    f.status:SetPoint("BOTTOMLEFT", 12, 40)
    f.status:SetPoint("BOTTOMRIGHT", -12, 40)
    f.status:SetWordWrap(false)

    f.queueNext = UI:Button(f, L["Queue Next Step"], 150, 24, function()
        if Panel.route then QueueSteps(NextSteps(Panel.route)) end
    end)
    f.queueNext:SetPoint("BOTTOMLEFT", 10, 10)
    UI:Tooltip(f.queueNext, L["Puts the next step's crafts on the Crafting Queue. The queue stops the step at the skill it ends at, and keeps it going until then."], "ANCHOR_TOP")
    f.queueRank = UI:Button(f, L["Queue This Rank"], 170, 24, function()
        if Panel.route then QueueSteps((RankSteps(Panel.route))) end
    end)
    f.queueRank:SetPoint("LEFT", f.queueNext, "RIGHT", 8, 0)
    UI:Tooltip(f.queueRank, L["Puts every step up to the rank's cap on the Crafting Queue, so the Shopping List and the Transfer Planner cover the whole rank in one trip. Recipes still to learn are skipped by the queue until you learn them."], "ANCHOR_TOP")

    f.empty = UI:Text(f, 0, "CENTER")
    f.empty:SetPoint("CENTER", 0, 20)
    f.empty:SetWidth(340)
    f.empty:SetText(L["No leveling route. Every crafting profession here is at 300."])
end

FP:RegisterEvent("SKILL_LINES_CHANGED", SkillChanged)
local function Changed() Panel:Invalidate() end
FP:RegisterEvent("NEW_RECIPE_LEARNED", Changed)
FP:RegisterEvent("TRAIT_CONFIG_UPDATED", Changed)
FP:RegisterEvent("TRAIT_NODE_CHANGED", Changed)
FP:RegisterEvent("PLAYER_LEVEL_UP", function(_, level)
    leveledTo = level
    Changed()
end)
