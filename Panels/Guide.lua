local _, FP = ...
local L = FP.L
local UI = FP.UI
local Tips = FP.Tooltips
local Panel = {}
FP.GuidePanel = Panel

-- The Skill Up Route window: the leveling route (Core/Guide.lua) of one profession, picked at the top: one of this
-- character's, one it has not learned, or another character's. The steps of the rank being leveled come first, with
-- everything they take in total, then the later ranks. Steps go to the Crafting Queue from here.
local ROWS, ROW_H = 17, 22
local RANK_NAMES = { "Apprentice", "Journeyman", "Expert", "Artisan" }
local GOALS = { { "cheapest", "Cheapest" }, { "profit", "Most Profit" }, { "crafts", "Fewest Crafts" } }
local GRAY, GOLD = { 0.6, 0.6, 0.6 }, { 1, 0.82, 0 }
local SIDE_W, COST_W = 84, 96 -- a row's two columns at the right: its skills or counts, and before it its cost
-- The totals under the list: two rows of two columns, each a label ("To 150:") and its amount, right-aligned.
local TOTAL_LABEL_W, TOTAL_AMOUNT_W, TOTAL_GAP, TOTAL_ROW_H = 50, 106, 16, 18

local subjects -- Guide:Subjects(), until something about the professions changes
local routes = {} -- [subject id] = its route, from Guide:For on first use and dropped by Panel:Invalidate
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
    local range = s.extra and (s.tool or s.kind == "buy") and L["Tool"] or s.extra and L["For Next Step"]
        or s.added and s.from == s.to and L["No Skill Up"] or ("%d - %d"):format(s.from, s.to)
    if s.kind == "gap" then return L["No Recipe Gives a Skill Up"], range end
    if s.kind == "buy" then return L["Buy %s"]:format(FP.ItemName(s.itemID)), range end
    return ("%dx %s"):format(s.count or Whole(s.crafts), C_Spell.GetSpellName(s.recipeID) or ""), range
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

-- Every route is asked for again the next time something shows it: after a recipe learned, a rank trained, a talent
-- changed, a trainer's window read, new prices, or a changed goal or option. A route the player has acted on comes
-- back with the same steps (Guide:Lock), at the new prices; the others are calculated again.
function Panel:Invalidate()
    subjects = nil
    wipe(routes)
    self:Update()
    if UI.frame and UI.frame:IsShown() then UI:RefreshFooter() end
end

-- After a skill up the routes of this character move on to the new skill and are not calculated again: the plan
-- holds until something it rests on changes (Panel:Invalidate). Calculating it again when the window opened swapped
-- the list on players who had bought its materials (seen 2026-12-08).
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
                if keep then FP.Guide:Lock(route) end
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
    if UI.frame and UI.frame:IsShown() then UI:RefreshFooter() end
end

---------------------------------------------------------------------------
-- The footer cell and the tooltips of the cell and the quick button
---------------------------------------------------------------------------
-- This character's own routes: { { name, icon (the profession's), steps = { { text, detail } } } }.
function Panel:NextSteps()
    local out = {}
    for _, who in ipairs(Subjects()) do
        if IsOwn(who) then
            local route = RouteOf(who)
            if route.steps[1] then out[#out + 1] = { name = who.name, icon = who.icon, steps = route.steps } end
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

function Panel:Open() UI:ShowSidePanel(self) end
Panel.Toggle = UI.ToggleSidePanel

---------------------------------------------------------------------------
-- Rows
---------------------------------------------------------------------------
local function Money(copper) return FP.Prices:Format(copper) end

-- A cost that can be a gain (Most Profit): what is left to pay, or in green with a plus what comes back.
local function Net(copper)
    if copper < 0 then return FP.CODE.good .. "+" .. Money(-copper) .. "|r" end
    return Money(copper)
end

-- "Profit" in green or "Loss" in red with the amount, at the right of a tooltip line.
local function AddProfit(tip, copper)
    local c = copper >= 0 and UI.STATUS_COLORS.full or UI.STATUS_COLORS.missing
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
    -- With Show Skipped, the profession's skipped recipes by name under their own header at the end.
    local list = FP.db.guideShowSkipped and FP.Guide:Skipped(route.who)
    if list then
        local skipped = {}
        for _, id in ipairs(FP.LineRecipes(route.who.skillLine)) do
            if list[id] then skipped[#skipped + 1] = { kind = "skipped", id = id, name = C_Spell.GetSpellName(id) or "" } end
        end
        if #skipped > 0 then
            table.sort(skipped, function(a, b) return a.name < b.name end)
            rows[#rows + 1] = { kind = "head", text = L["Skipped"], note = "" }
            for _, e in ipairs(skipped) do rows[#rows + 1] = e end
        end
    end
    return rows
end

-- A step's color: a step that gives skill ups has its recipe's skill up color (the game's orange, yellow or green) at
-- the skill it starts at; a part made only for the next step (s.extra) gives none and is plain.
local PLAIN = { 0.92, 0.92, 0.92 }
local function StepColor(s)
    local colors = UI.STATUS_COLORS
    if s.kind == "rank" then return s.blocked and colors.missing or colors.partial end
    if s.kind == "gap" then return colors.none end
    if s.extra then return PLAIN end
    return UI.DIFF_COLORS[FP.Recipes:DifficultyAt(s.recipeID, s.from)] or UI.WHITE_RGB
end


local SALE_LINES = { { "vendor", "Sell to a Vendor" }, { "auction", "Sell at Auction" }, { "disenchant", "Disenchant" } }

local function StepTooltip(tip, route, s)
    tip:AddLine(s.text, 1, 1, 1, true)
    if s.kind == "rank" then
        tip:AddLine(L["Can be trained from skill %d."]:format(s.skill), 0.8, 0.8, 0.8, true)
        if s.level > 0 then
            local c = route.who.key and GRAY or s.blocked and UI.STATUS_COLORS.missing or UI.STATUS_COLORS.full
            tip:AddLine(L["Requires Level %d"]:format(s.level), c[1], c[2], c[3])
            if s.blocked then tip:AddLine(L["You are level %d. A trainer won't teach this rank until then, so the route stops at skill %d."]:format(Level(), s.bracket), 0.8, 0.8, 0.8, true) end
        end
        if s.book then tip:AddLine(L["Learned from a skill book a vendor sells: %s."]:format(FP.Waypoint.SkillBookName(s.book)), 0.8, 0.8, 0.8, true) end
        if route.priced then
            if s.cost and s.cost > 0 then
                tip:AddDoubleLine(L[s.classic and "Cost to Train (Classic Value)" or "Cost to Train"], Money(s.cost), 0.8, 0.8, 0.8, 1, 1, 1)
            elseif not s.cost and not s.book then
                tip:AddLine(L["Its price isn't known, so the totals leave it out. Open a trainer that teaches it to note it."], 1, 0.5, 0.3, true)
            end
        end
        if not route.who.key then
            Tips:Hint(L["Right: Waypoint"], L["Right-click: waypoint to where it is trained"])
            Tips:Finish(tip)
        end
        return
    end
    if s.kind == "gap" then
        tip:AddLine(L["None of the recipes you know, a trainer teaches or a vendor always sells gives a skill up from %d to %d."]:format(s.from, s.to), 0.8, 0.8, 0.8, true)
        return
    end
    if s.kind == "buy" then
        tip:AddLine(L["A tool the steps after it need. A vendor sells it."], 0.8, 0.8, 0.8, true)
        if route.priced then tip:AddDoubleLine(L["Cost"], Money(s.price), 1, 0.82, 0, 1, 1, 1) end
        if not route.who.key then
            Tips:Hint(L["Right: Waypoint"], L["Right-click: waypoint to a vendor that sells it"])
            Tips:Finish(tip)
        end
        return
    end
    if s.tool and s.extra then
        tip:AddLine(L["A tool the steps after it need, made once. No skill up is counted on."], 0.8, 0.8, 0.8, true)
    elseif s.extra then
        tip:AddLine(L["Made for the next step: its materials cost less than buying it. No skill ups are counted on."], 0.8, 0.8, 0.8, true)
    elseif s.added and s.from == s.to then
        tip:AddLine(L["Added by you. No skill ups are counted on."], 0.8, 0.8, 0.8, true)
    else
        tip:AddLine(L["Skill %d to %d, about %d crafts."]:format(s.from, s.to, s.count), 0.8, 0.8, 0.8, true)
        if s.added then tip:AddLine(L["Added by you: the route is calculated around these crafts."], 0.8, 0.8, 0.8, true) end
    end
    if s.tool and not s.extra then
        tip:AddLine(L["A tool the steps after it need, made here because the craft also gives a skill up."], 0.8, 0.8, 0.8, true)
    elseif s.kind == "part" and not s.extra then tip:AddLine(L["Later steps use what this makes. If your skill gets there sooner, the queue stops it and the rest is made just before the step that uses it."], 0.8, 0.8, 0.8, true) end
    if s.learn then
        local line
        if s.how == "vendor" then
            line = s.guess and L["Unlearned: Available from Vendor, usable from about skill %d (estimated)"] or L["Unlearned: Available from Vendor, usable from skill %d"]
        elseif s.how == "other" then
            line = s.guess and L["Unlearned: not taught by a trainer or always sold by a vendor, usable from about skill %d (estimated)"] or L["Unlearned: not taught by a trainer or always sold by a vendor, usable from skill %d"]
        else
            line = s.guess and L["Unlearned: Available from Trainer at about skill %d (estimated)"] or L["Unlearned: Available from Trainer at skill %d"]
        end
        tip:AddLine(line:format(s.learnSkill), 1, 0.82, 0, true)
        -- A vendor's recipe that can be traded also shows what it sells for at auction: often quicker than the trip.
        local auction, item
        if route.priced and s.how == "vendor" then auction, item = FP.Guide:RecipeAuction(s.recipeID) end
        if route.priced and (s.learnCost or 0) > 0 then
            tip:AddDoubleLine(auction and L["Cost to Learn (Vendor)"] or L["Cost to Learn"], Money(s.learnCost), 0.8, 0.8, 0.8, 1, 1, 1)
        end
        if auction then
            tip:AddDoubleLine(L["Recipe at Auction"], Money(auction) .. FP.Prices:AgeNote(item), 0.8, 0.8, 0.8, 1, 1, 1)
        end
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
            tip:AddLine(L["Craft Value"], 1, 0.82, 0)
            for _, line in ipairs(SALE_LINES) do
                local value = s.sale[line[1]]
                if value then
                    local best = s.sale.best == line[1]
                    local c = best and UI.STATUS_COLORS.full or { 0.8, 0.8, 0.8 }
                    tip:AddDoubleLine("    " .. L[line[2]] .. (best and ("  " .. L["(Best)"]) or ""), Money(value), c[1], c[2], c[3], 1, 1, 1)
                end
            end
            AddProfit(tip, s.sale.bestValue - s.cost)
        end
    end
    tip:AddLine(" ")
    if IsOwn(route.who) then Tips:Hint(Tips.HINT.open) end
    Tips:Hint(L["Shift: Queue"], L["Shift-click: queue this step"])
    if s.added then
        Tips:Hint(L["Alt: Remove"], L["Alt-click: remove this added craft"])
    else
        Tips:Hint(L["Alt: Skip"], L["Alt-click: skip this recipe"])
    end
    if s.learn and not route.who.key then Tips:Hint(L["Right: Waypoint"], L["Right-click: waypoint to where it is learned"]) end
    Tips:Finish(tip)
end

-- On total i at the bottom ("To 300:"): what makes it up from your skill now to that rank's cap (materials with the
-- tools to buy, recipes, rank training, and with Most Profit what the crafts sell for), then what the totals are: an
-- estimate at the last auction prices seen, and why the real cost runs higher.
local function StatusTooltip(tip, i)
    local route = Panel.route
    if not (route and route.priced and route.brackets[i]) then return false end
    local spend, recipes, train, sales = 0, 0, 0, 0
    for k = 1, i do
        local b = route.brackets[k]
        spend, recipes, train, sales = spend + b.spend, recipes + b.learn - b.train, train + b.train, sales + b.sales
    end
    local sold = route.goal == "profit" and sales or 0 -- only Most Profit takes the sales off the cost
    tip:AddLine(L["Estimated Cost to Skill %d"]:format(route.brackets[i].cap), 1, 1, 1)
    tip:AddDoubleLine(L["Materials"], Money(spend), 0.8, 0.8, 0.8, 1, 1, 1)
    if recipes > 0 then tip:AddDoubleLine(L["Recipes to Learn"], Money(recipes), 0.8, 0.8, 0.8, 1, 1, 1) end
    if train > 0 then tip:AddDoubleLine(L["Rank Training"], Money(train), 0.8, 0.8, 0.8, 1, 1, 1) end
    if sold > 0 then tip:AddDoubleLine(L["What the Crafts Sell For"], Net(-sold), 0.8, 0.8, 0.8, 1, 1, 1) end
    tip:AddDoubleLine(L["Total"], Net(spend + recipes + train - sold), 1, 0.82, 0, 1, 1, 1)
    tip:AddLine(" ")
    tip:AddLine(L["What the materials, recipes and training cost at the lowest auction prices Auctionator last saw."], 0.8, 0.8, 0.8, true)
    tip:AddLine(L["The real cost is usually higher: only the cheapest listing's price is known, not how many are for sale at it, and the number of crafts is an average."], 0.8, 0.8, 0.8, true)
    if route.goal == "profit" then
        tip:AddLine(L["What you make is counted as sold the best way at those prices. Selling that many of one item may not fetch them."], 0.8, 0.8, 0.8, true)
    end
    if route.unpriced then tip:AddLine(L["Some reagents have no price, so the real cost is higher."], 1, 0.5, 0.3, true) end
    if route.locked and route.time then
        local days = math.floor((time() - route.time) / 86400)
        tip:AddLine(days == 0 and L["This route was calculated today. Its steps are kept; its costs follow the prices."]
            or days == 1 and L["This route was calculated 1 day ago. Its steps are kept; its costs follow the prices."]
            or L["This route was calculated %d days ago. Its steps are kept; its costs follow the prices."]:format(days), 0.8, 0.8, 0.8, true)
    end
    if route.oldDays then
        tip:AddLine((route.oldDays == 1 and L["Some auction prices are old: the oldest was last seen 1 day ago."]
            or L["Some auction prices are old: the oldest was last seen %d days ago."]:format(route.oldDays)), 1, 0.5, 0.3, true)
    end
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
        if b.learn > b.train then tip:AddDoubleLine(L["Recipes to Learn"], Money(b.learn - b.train), 0.8, 0.8, 0.8, 1, 1, 1) end
        if b.train > 0 then tip:AddDoubleLine(L["Rank Training"], Money(b.train), 0.8, 0.8, 0.8, 1, 1, 1) end
        tip:AddDoubleLine(L["What the Crafts Sell For"], Money(b.sales), 0.8, 0.8, 0.8, 1, 1, 1)
        AddProfit(tip, b.sales - b.spend - b.learn)
        tip:AddLine(L["Each craft sold the best way: to a vendor, at auction less the cut, or disenchanted. Selling that many of one item may not fetch the price shown."], 0.6, 0.6, 0.6, true)
    elseif e.kind == "step" then
        StepTooltip(tip, route, e.s)
    elseif e.kind == "skipped" then
        tip:AddLine(e.name, 1, 1, 1)
        tip:AddLine(L["Skipped: the route leaves this recipe out."], 0.8, 0.8, 0.8, true)
        tip:AddLine(" ")
        if IsOwn(route.who) then Tips:Hint(Tips.HINT.open) end
        Tips:Hint(L["Alt: Stop Skipping"], L["Alt-click: stop skipping this recipe"])
        Tips:Finish(tip)
    else
        local r = e.r
        tip:AddLine(FP.ItemName(r.itemID), 1, 1, 1)
        tip:AddDoubleLine(L["Needed to Skill %d"]:format(e.cap), tostring(r.need), 0.8, 0.8, 0.8, 1, 1, 1)
        tip:AddDoubleLine(L["You Have"], tostring(FP.Guide:Held(route.who, r.itemID)), 0.8, 0.8, 0.8, 1, 1, 1)
        if route.priced then
            tip:AddDoubleLine(route.context.ownedFree and L["Cost of What Is Missing"] or L["Cost"], Money(r.cost), 0.8, 0.8, 0.8, 1, 1, 1)
            Tips:AddPrices(tip, r.itemID)
        end
    end
end

-- Queues steps of the shown route and says so.
local function QueueSteps(steps)
    local route = Panel.route
    local who = route.who
    local recipes, crafts, listed = FP.Guide:QueueSteps(route, steps)
    if recipes == 0 then return end
    FP.Guide:Lock(route)
    -- Queuing opens the queue, on the character the route is for, and the transfer planner when other characters
    -- hold materials it needs, as the recipe panel's Queue button does.
    FP.Queue:Open()
    if FP.Queue.frame and FP.Queue.frame:IsShown() then
        FP.Queue:SetView(who.key)
        if not who.key then FP.Queue:OpenTransferIfNeeded() end
    end
    -- The first of them to learn from a trainer who teaches it at the skill now: the waypoint there.
    if FP.db.guideTrainerWaypoint and not who.key then
        for _, s in ipairs(steps) do
            if s.learn and s.how == "trainer" and s.recipeID and (s.learnSkill or 0) <= (who.rank or 0) then
                FP.Waypoint:ToTrainerOf(s.recipeID)
                break
            end
        end
    end
    for _, b in ipairs(listed) do
        FP:Print((b.bound and L["Added %s to the shopping list. Binds when Picked Up: buy it from its vendor."]
            or L["Added %s to the shopping list."]):format(FP.ItemName(b.itemID)))
    end
    if crafts == 0 then
        FP:Print(L["The queue already has these steps."])
    elseif who.key then
        FP:Print(L["Queued %d crafts of %d recipes for %s from the Skill Up Route."]:format(crafts, recipes, who.owner))
    else
        FP:Print(L["Queued %d crafts of %d recipes from the Skill Up Route."]:format(crafts, recipes))
    end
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

local function SetSkipped(who, recipeID, skipped)
    FP.Guide:SetSkipped(who, recipeID, skipped)
    Panel:Invalidate()
end

---------------------------------------------------------------------------
-- Added crafts: a number of crafts of a recipe the player picks, which the route is calculated around
-- (Guide:SetAdded). Added from the window's Add Craft button, or with Alt-click on a recipe in the main window.
---------------------------------------------------------------------------
local function SetAdded(who, recipeID, crafts)
    FP.Guide:SetAdded(who, recipeID, crafts)
    local name = C_Spell.GetSpellName(recipeID) or ""
    if crafts and crafts > 0 then
        FP:Print(L["Added to the Skill Up Route: %dx %s."]:format(crafts, name))
    else
        FP:Print(L["Removed %s from the Skill Up Route."]:format(name))
    end
    Panel:Invalidate()
end

-- Asks how many crafts of the recipe the route of `who` should hold: what it holds now, else 1. 0 takes it off.
local function AskCrafts(who, recipeID)
    local added = FP.Guide:Added(who)
    local now = added and added[recipeID]
    UI:Prompt(L["Add Craft"], L["How many crafts of %s should the route include? 0 removes it."]:format(C_Spell.GetSpellName(recipeID) or ""),
        tostring(now or 1), function(value)
            local crafts = tonumber(value) or 0
            if crafts > 0 or now then SetAdded(who, recipeID, crafts) end
        end, { numeric = true })
end

-- The Add Craft button: asks for a recipe of the shown profession by name, with suggestions, then for the crafts.
local SUGGESTED = 8
local function AskRecipe(who)
    local names = {}
    for _, id in ipairs(FP.Guide:Addable(who)) do
        local name = C_Spell.GetSpellName(id)
        if name then names[#names + 1] = { id = id, name = name, lower = name:lower() } end
    end
    table.sort(names, function(a, b) return a.name < b.name end)
    -- The recipes whose name has the text, those that start with it first.
    local function Matches(text)
        local out, rest = {}, {}
        text = strtrim(text):lower()
        if text == "" then return out end
        for _, e in ipairs(names) do
            local at = e.lower:find(text, 1, true)
            if at == 1 then out[#out + 1] = e elseif at then rest[#rest + 1] = e end
        end
        for _, e in ipairs(rest) do out[#out + 1] = e end
        return out
    end
    UI:Prompt(L["Add Craft"], L["Type the name of a recipe to add to the route."], "", function(value)
        local e = Matches(value)[1]
        if not e then return FP:Print(L["No recipe named %s can be added to this route."]:format(value)) end
        AskCrafts(who, e.id)
    end, { suggest = function(text)
        local out = {}
        for i, e in ipairs(Matches(text)) do
            if i > SUGGESTED then break end
            out[i] = { label = e.name, value = e.name }
        end
        return out
    end })
end

-- Alt-click on a recipe of this character's own profession in the main window: asks for the crafts to add to that
-- profession's route, or says the recipe can't be added (gray, or the profession is at 300).
function Panel:AddRecipe(recipeID)
    local who, can = self:AddState(recipeID)
    if can then return AskCrafts(who, recipeID) end
    FP:Print(L["%s can't be added to the Skill Up Route."]:format(C_Spell.GetSpellName(recipeID) or ""))
end

-- For the recipe panel's Add to Route button: this character's own profession the recipe belongs to, while it has
-- a route (below 300), then whether the recipe can be added to it, and the crafts of it the route holds now. Nil for
-- a recipe of no such profession.
function Panel:AddState(recipeID)
    local line = FP.Guide:LineOf(recipeID)
    for _, who in ipairs(line and Subjects() or {}) do
        if IsOwn(who) and who.skillLine == line then
            local added = FP.Guide:Added(who)
            return who, FP.Guide:CanAdd(who, recipeID), added and added[recipeID]
        end
    end
end

-- The button itself: the route of the recipe's profession holds `crafts` of it from now on.
function Panel:AddCrafts(recipeID, crafts)
    local who, can = self:AddState(recipeID)
    if can then SetAdded(who, recipeID, crafts) end
end

-- Right-click sets the waypoint, as everywhere else: to a rank's trainer, or to where a step's recipe is learned. A
-- plain click on a rank still does it too. Alt-click skips a step's recipe, or puts a skipped one back; on a step of
-- added crafts it takes them off the route.
local function RowClick(row, button)
    local e, route = row.entry, Panel.route
    if not (e and route) then return end
    local who = route.who
    if e.kind == "skipped" then
        if IsAltKeyDown() then return SetSkipped(who, e.id, false) end
        if button ~= "RightButton" and IsOwn(who) then UI:OpenRecipe(e.id, who.skillLine) end
        return
    end
    if e.kind ~= "step" then return end
    local s = e.s
    if s.recipeID and button ~= "RightButton" and IsAltKeyDown() then
        if s.added then return SetAdded(who, s.recipeID, nil) end
        return SetSkipped(who, s.recipeID, true)
    end
    if s.kind == "rank" then
        if not who.key then FP.Waypoint:NearestTrainer(who.skillLine, s.cap) end
    elseif s.kind == "buy" then
        local W = FP.Waypoint
        if button ~= "RightButton" or who.key then return end
        if W:VendorNavAvailable(s.itemID) then return W:NearestVendor(s.itemID) end
        FP:Print(L["No known location for %s."]:format(FP.ItemName(s.itemID)))
    elseif s.recipeID then
        if button == "RightButton" then
            if s.learn and not who.key then FP.Waypoint:ForRecipe(s.recipeID, true) end
        elseif IsShiftKeyDown() then
            QueueSteps(WithMakers(route, s))
        elseif IsOwn(who) then
            UI:OpenRecipe(s.recipeID, who.skillLine)
        end
    end
end

local function RecipeIcon(recipeID)
    local made = FP.RecipeOutputs[recipeID]
    return made and C_Item.GetItemIconByID(made) or C_Spell.GetSpellTexture(recipeID)
end

-- A step's icon: what it buys or what its recipe makes; nil for a rank to train and a gap.
function Panel.StepIcon(s)
    if s.kind == "buy" then return C_Item.GetItemIconByID(s.itemID) end
    if s.recipeID then return RecipeIcon(s.recipeID) end
end

local function RowIcon(e)
    if e.kind == "reagent" then return C_Item.GetItemIconByID(e.r.itemID) end
    if e.kind == "skipped" then return RecipeIcon(e.id) end
    return Panel.StepIcon(e.s)
end

local function PaintRow(row, e)
    local colors = UI.STATUS_COLORS
    local kind = e.kind
    row.bg:SetShown(kind == "head")
    local icon = kind ~= "head" and RowIcon(e)
    row.icon:SetShown(icon and true or false)
    row.icon:SetTexture(icon)
    row.name:ClearAllPoints()
    row.name:SetPoint("LEFT", icon and row.icon or row, icon and "RIGHT" or "LEFT", icon and 4 or 8, 0)
    row.name:SetPoint("RIGHT", row.cost, "LEFT", -4, 0)
    row.side:SetTextColor(GRAY[1], GRAY[2], GRAY[3])
    -- Headers and rank rows without a price can use both right-hand columns.
    local wide = kind == "head"
        or (kind == "step" and e.s.kind == "rank" and not (Panel.route.priced and (e.s.cost or 0) > 0))
    row.side:SetWidth(wide and SIDE_W + 4 + COST_W or SIDE_W)
    row.cost:SetText("")
    if kind == "head" then
        row.name:SetText(e.text)
        row.name:SetTextColor(GOLD[1], GOLD[2], GOLD[3])
        row.side:SetText(e.note)
        row.side:SetTextColor(0.9, 0.9, 0.9)
    elseif kind == "step" then
        local s = e.s
        local c = StepColor(s)
        row.name:SetText(s.text .. (s.added and ("  |cffffd100" .. L["(Added)"] .. "|r") or "")
            .. (s.learn and ("  |cffffd100" .. L["(Learn First)"] .. "|r") or ""))
        row.name:SetTextColor(c[1], c[2], c[3])
        row.side:SetText(s.detail)
        if s.kind == "rank" and not wide and s.blocked then row.side:SetText(L["Level %d"]:format(s.level)) end
        if s.blocked then row.side:SetTextColor(colors.missing[1], colors.missing[2], colors.missing[3]) end
        if Panel.route.priced and s.recipeID then row.cost:SetText(Net(s.net + (s.learnCost or 0))) end
        if Panel.route.priced and s.kind == "buy" then row.cost:SetText(Money(s.price)) end
        if s.kind == "rank" and not wide then row.cost:SetText(Money(s.cost)) end
    elseif kind == "skipped" then
        row.name:SetText(e.name)
        row.name:SetTextColor(GRAY[1], GRAY[2], GRAY[3])
        row.side:SetText(L["Skipped"])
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
    local shown, offset = UI.PanelWindow(f, #rows, ROW_H)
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

-- The steps the two queue buttons take, neither past the cap of the rank being leveled: what comes after it is
-- queued once the rank is trained. Queue Next Step: the first one to craft, with the steps ahead of it that make its
-- reagents, and the steps right after it of the same recipe (with theirs) in that rank.
local function NextSteps(route)
    local out, first, bracket, held = {}, nil, nil, {}
    for _, s in ipairs(route.steps) do
        if s.recipeID then
            if first and s.bracket ~= bracket then
                return out
            elseif s.extra then
                held[#held + 1] = s
            elseif first and s.recipeID ~= first then
                return out
            else
                first, bracket = s.recipeID, s.bracket
                for _, h in ipairs(held) do out[#out + 1] = h end
                out[#out + 1] = s
                held = {}
            end
        end
    end
    if not first then return held end
    return out
end

-- The other button: every step of the rank being leveled. Then that rank's cap.
local function RankSteps(route)
    local b = route.brackets[1]
    local cap = b and b.cap
    local out = {}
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
    f.showSkipped:SetChecked(FP.db.guideShowSkipped)
    f.empty:SetShown(not route or #route.steps == 0)
    if route then
        -- Whether a kept route would come out cheaper calculated again, looked at once per pricing.
        if route.locked and not route.checked then
            route.checked = true
            route.saving = FP.Guide:Better(route)
        end
        FP.Guide:Reprice(route)
        Label(route)
    end
    self.rows = route and BuildRows(route) or {}
    -- The totals: from here to each rank's cap on the way, its cost with the recipes and the training (or its
    -- crafts, without prices).
    local cells, note = {}, nil
    if route then
        local cost, crafts = 0, 0
        for i, b in ipairs(route.brackets) do
            cost = cost + b.cost + b.learn
            for _, s in ipairs(route.steps) do
                if s.bracket == b.cap then crafts = crafts + (s.count or 0) end
            end
            cells[i] = { b.cap, route.priced and Net(cost) or L["%d Crafts"]:format(crafts) }
        end
        if route.priced then
            note = route.unpriced and (route.oldDays and "(Some Prices Unknown or Old)" or "(Some Prices Unknown)")
                or route.oldDays and "(Some Prices Old)"
        end
    end
    for i, t in ipairs(f.totals) do
        local cell = cells[i]
        t.label:SetText(cell and L["To %d:"]:format(cell[1]) or "")
        t.amount:SetText(cell and cell[2] or "")
    end
    f.status:SetText(note and ("|cffff8040" .. L[note] .. "|r") or "")
    local kept = route ~= nil and route.locked or false
    f.recalc:SetShown(kept)
    f.kept:SetText(not kept and "" or route.saving and ("|cff40ff40" .. L["A new route would save about %s."]:format(Money(route.saving)) .. "|r")
        or ("|cff999999" .. L["Steps are kept while you work through the route."] .. "|r"))
    local _, cap = RankSteps(route or { steps = {}, brackets = {} })
    f.queueRank:SetLabel(cap and L["Queue to Skill %d"]:format(cap) or L["Queue This Rank"])
    local can = route ~= nil and #NextSteps(route) > 0
    f.queueNext:SetActive(can)
    f.queueRank:SetActive(can)
    f.addCraft:SetActive(route ~= nil)
    Paint()
end

local function GoalLabel(goal)
    for _, g in ipairs(GOALS) do
        if g[1] == goal then return L[g[2]] end
    end
end

local function SubjectLabel(who)
    if who.unlearned then return ("%s (%s)"):format(who.name, L["Unlearned"]) end
    local text = ("%s (%d)"):format(who.name, who.rank)
    return who.key and (who.owner .. ": " .. text) or text
end

function Panel:Create()
    local f = UI:CreateSidePanel({ name = "ProfessionsForeverSkillUpFrame", key = "skillup", title = L["Skill Up Route"],
        width = 480, height = 538, onShow = function()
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
    -- A choice's name, up to its colon (a full-width one in Chinese), in gold ahead of its gray description.
    local function Choice(tip, text)
        local wide, plain = text:find("\239\188\154", 1, true), text:find(":", 1, true)
        local last = wide and (not plain or wide < plain) and wide + 2 or plain
        tip:AddLine("|cffffd100" .. text:sub(1, last) .. "|r" .. text:sub(last + 1), 0.8, 0.8, 0.8, true)
    end
    UI:Tooltip(f.goal, function(tip)
        tip:AddLine(L["Goal"], 1, 1, 1)
        Choice(tip, L["Cheapest: the route whose materials and recipes cost the least at your prices."])
        Choice(tip, L["Most Profit: the route that leaves the most after selling what you make, each craft the best way (vendor, auction less the cut, or disenchanting when one of your characters can). Amounts in green with a plus are a gain. A craft's gain is counted for no more than two crafts per skill point, and not at all once a recipe takes more than four."])
        Choice(tip, L["Fewest Crafts: the route with the fewest crafts, whatever they cost."])
        if not FP.Prices:Available() then
            tip:AddLine(L["Cheapest and Most Profit need auction prices; without them the route is the one with the fewest crafts."], 1, 0.5, 0.3, true)
        end
    end, "ANCHOR_TOP")

    UI:AddPanelList(f, { name = "ProfessionsForeverSkillUpScroll", top = 66, bottom = 102, rows = ROWS, rowH = ROW_H,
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

    -- What it takes from here to each rank's cap: the first two one over the other, the next two in a second column.
    f.totals = {}
    for i = 1, 4 do
        local col, line = math.floor((i - 1) / 2), (i - 1) % 2
        local label = UI:Text(f, 0)
        label:SetPoint("BOTTOMLEFT", 12 + col * (TOTAL_LABEL_W + TOTAL_AMOUNT_W + TOTAL_GAP), 40 + (1 - line) * TOTAL_ROW_H)
        label:SetWidth(TOTAL_LABEL_W)
        label:SetWordWrap(false)
        local amount = UI:Text(f, 0, "RIGHT")
        amount:SetPoint("LEFT", label, "RIGHT", 0, 0)
        amount:SetWidth(TOTAL_AMOUNT_W)
        amount:SetWordWrap(false)
        f.totals[i] = { label = label, amount = amount }
    end
    -- At their right, what is wrong with the prices behind them, if anything.
    local totalsW = 2 * (TOTAL_LABEL_W + TOTAL_AMOUNT_W) + TOTAL_GAP
    f.status = UI:Text(f, -1, "RIGHT")
    f.status:SetPoint("BOTTOMRIGHT", -12, 40)
    f.status:SetPoint("BOTTOMLEFT", 12 + totalsW + 8, 40)
    f.status:SetWordWrap(true)
    f.status:SetJustifyV("BOTTOM")
    -- Hovering a total shows what makes it up, and what the estimates assume.
    for i, t in ipairs(f.totals) do
        local hover = CreateFrame("Frame", nil, f)
        hover:SetPoint("TOPLEFT", t.label, "TOPLEFT", 0, 2)
        hover:SetPoint("BOTTOMRIGHT", t.amount, "BOTTOMRIGHT", 0, -2)
        hover:EnableMouse(true)
        UI:Tooltip(hover, function(tip) return StatusTooltip(tip, i) end, "ANCHOR_TOP")
    end

    -- Above them, for a route whose steps are kept: that they are, or what a new one would save, and the button
    -- that calculates it again.
    f.recalc = UI:Button(f, L["Recalculate"], 100, 20, function()
        if not Panel.route then return end
        FP.Guide:Forget(Panel.route.who)
        f.scroll.barScrollTo(0)
        Panel:Invalidate()
    end)
    -- At their right, always there: a craft of the player's own choosing added to the route.
    f.addCraft = UI:Button(f, L["Add Craft"], 90, 20, function()
        if Panel.route then AskRecipe(Panel.route.who) end
    end)
    f.addCraft:SetPoint("BOTTOMRIGHT", -10, 80)
    UI:Tooltip(f.addCraft, L["Manually add a craft to the route: something you were going to make anyway, like a bag or a piece of gear. The route is calculated again around it. Alt-click its step to remove it."], "ANCHOR_TOP")
    f.recalc:SetPoint("RIGHT", f.addCraft, "LEFT", -6, 0)
    UI:Tooltip(f.recalc, L["Calculates the route again from your skill now, at the prices now. Its steps may change, so materials you bought for later steps may no longer be needed."], "ANCHOR_TOP")
    f.kept = UI:Text(f, -1)
    f.kept:SetPoint("LEFT", f, "BOTTOMLEFT", 12, 90)
    f.kept:SetPoint("RIGHT", f.recalc, "LEFT", -8, 0)
    f.kept:SetWordWrap(false)

    -- Left to right: the whole rank first, as the usual thing to queue, then the one step.
    f.queueRank = UI:Button(f, L["Queue This Rank"], 170, 24, function()
        if Panel.route then QueueSteps((RankSteps(Panel.route))) end
    end)
    f.queueRank:SetPoint("BOTTOMLEFT", 10, 10)
    UI:Tooltip(f.queueRank, L["Puts every step up to the rank's cap on the Crafting Queue, so the Shopping List and the Transfer Planner cover the whole rank in one trip. Recipes still to learn are skipped by the queue until you learn them."], "ANCHOR_TOP")
    f.queueNext = UI:Button(f, L["Queue Next Step"], 150, 24, function()
        if Panel.route then QueueSteps(NextSteps(Panel.route)) end
    end)
    f.queueNext:SetPoint("LEFT", f.queueRank, "RIGHT", 8, 0)
    UI:Tooltip(f.queueNext, L["Puts the next step's crafts on the Crafting Queue, with the steps right after it of the same recipe. The queue stops at the skill they end at. Steps past the rank's cap are left for after you train."], "ANCHOR_TOP")

    -- The skipped recipes, listed at the end of the route so they can be put back (as Recipe Scout's Show Ignored).
    f.showSkipped = UI:CheckBox(f)
    f.showSkipped:SetScript("OnClick", function(s)
        FP.db.guideShowSkipped = s:GetChecked() and true or false
        Panel:Update()
    end)
    UI:Tooltip(f.showSkipped, L["Alt-click a step to skip its recipe: the route is calculated again without it. Each character has its own skipped recipes. Show Skipped lists them at the end of the route; Alt-click one there to put it back."], "ANCHOR_TOP")
    local skippedLabel = UI:Text(f, 0)
    f.showSkipped:SetPoint("LEFT", f.queueNext, "RIGHT", 8, 0)
    skippedLabel:SetPoint("LEFT", f.showSkipped, "RIGHT", 2, 0)
    skippedLabel:SetPoint("RIGHT", f, "BOTTOMRIGHT", -12, 22)
    skippedLabel:SetWordWrap(false)
    skippedLabel:SetText(L["Show Skipped"])

    f.empty = UI:Text(f, 0, "CENTER")
    f.empty:SetPoint("CENTER", 0, 20)
    f.empty:SetWidth(340)
    f.empty:SetText(L["No leveling route. Every crafting profession here is at 300."])
end

FP:RegisterEvent("SKILL_LINES_CHANGED", SkillChanged)

-- The window follows the profession you open: opening one of this character's own that has a route picks it here,
-- once per opening, so a pick made in the window afterwards stays. Another character's or player's doesn't.
local followed -- the skill line last followed; nil while no profession is open
local function Follow()
    local base = C_TradeSkillUI.GetBaseProfessionInfo()
    local line = base and base.professionID
    if not line or line == followed or not FP:ProfessionOpen(line) then return end
    followed = line
    for _, who in ipairs(Subjects()) do
        if IsOwn(who) and who.skillLine == line then
            if FP.chardb.guideSelected == Id(who) then return end
            FP.chardb.guideSelected = Id(who)
            if Panel.frame then Panel.frame.scroll.barScrollTo(0) end
            Panel:Update()
            if UI.frame and UI.frame:IsShown() then UI:RefreshFooter() end
            return
        end
    end
end
-- TRADE_SKILL_LIST_UPDATE catches the profession becoming ready, which TRADE_SKILL_SHOW can come before.
for _, e in ipairs({ "TRADE_SKILL_SHOW", "TRADE_SKILL_LIST_UPDATE", "TRADE_SKILL_DATA_SOURCE_CHANGED" }) do
    FP:RegisterEvent(e, Follow)
end
FP:RegisterEvent("TRADE_SKILL_CLOSE", function() followed = nil end)
local function Changed() Panel:Invalidate() end
FP:RegisterEvent("NEW_RECIPE_LEARNED", Changed)
-- A craft of an added recipe is one less to hold a place for: the route is calculated again around what is left.
FP:RegisterEvent("UNIT_SPELLCAST_SUCCEEDED", function(_, _, _, spellID)
    if FP.Guide:Crafted(spellID) then Panel:Invalidate() end
end, "player")
FP:RegisterEvent("TRAIT_CONFIG_UPDATED", Changed)
FP:RegisterEvent("TRAIT_NODE_CHANGED", Changed)
FP:RegisterEvent("PLAYER_LEVEL_UP", function(_, level)
    leveledTo = level
    Changed()
end)
