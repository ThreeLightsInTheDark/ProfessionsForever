local _, FP = ...
local L = FP.L
local UI = FP.UI
local DIFF_COLORS, DIFF_LABELS = UI.DIFF_COLORS, UI.DIFF_LABELS

-- The skill up strip: a recipe's skill up colors laid along the skill axis, from the skill it is learned at to the
-- skill it turns gray, with a mark at the crafter's skill and a lighter band over the skills a number of crafts
-- should take it through. The bar has a thin outline and dark gaps between its stretches, the skills already behind
-- the crafter are dimmed, and under each stretch's start is the skill it starts at.

local BAR = 5 -- the bar inside its one-pixel border
local NUMBERS = 10 -- the line of numbers under it
local HEIGHT = BAR + 2 + 1 + NUMBERS
local TAIL = 0.14 -- the gray stretch's share of the bar: gray has no end
local NUMBER_MIN = 24 -- a stretch narrower than this has no number
local GAIN_GAP = 8 -- between the bar and the expected skill ups right of it
local BAR_MIN = 100 -- the bar is never squeezed below this for the label
local BAR_MAX = 255 -- nor longer than this, however wide the strip is
local GAIN_SHORT = 34 -- room for "+N" alone, where the strip is too narrow for the labeled line

local function Whole(x) return math.floor(x + 0.5) end

local function Layout(f)
    local d = f.data
    if not d then return end
    -- The expected skill ups stand just right of the bar, labeled. Their room is measured on a two-digit number, so
    -- the bar keeps its width from recipe to recipe and while a quantity is typed, short of a gain of a hundred.
    f.gain:SetText(L["Expected Skill Ups: +%d"]:format(math.max(88, d.gain)))
    local room = f.gain:GetStringWidth() + GAIN_GAP
    local labeled = f:GetWidth() >= room + BAR_MIN
    if not labeled then room = GAIN_SHORT end
    f.gain:SetText(d.gain > 0 and (labeled and L["Expected Skill Ups: +%d"]:format(d.gain) or "+" .. d.gain) or "")
    local width = math.min(BAR_MAX, f:GetWidth() - room - 2) -- inside the border
    if width <= 0 then return end
    f.gain:SetPoint("LEFT", f, "TOPLEFT", width + 2 + GAIN_GAP, -1 - BAR / 2)
    f.border:SetWidth(width + 2)
    f.trough:SetWidth(width)
    local span = width * (1 - TAIL)
    local function X(skill) return math.max(0, math.min(1, (skill - d.first) / (d.gray - d.first))) * span end
    local starts = { [0] = d.first, d.yellow, d.green, d.gray }
    for i = 0, 3 do
        local x0 = X(starts[i])
        local x1 = i == 3 and width or X(starts[i + 1])
        local seg, num = f.segs[i], f.nums[i]
        seg:SetShown(x1 - x0 >= 0.5)
        seg:SetPoint("TOPLEFT", f, "TOPLEFT", 1 + x0, -1)
        seg:SetWidth(math.max(x1 - x0 - (i < 3 and 1 or 0), 0.5)) -- a dark gap before the next stretch
        num:SetShown(x1 - x0 >= NUMBER_MIN)
        num:SetText(starts[i])
        num:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 1 + x0, 0)
    end
    local at = d.skill < d.gray and X(d.skill) or (span + width) / 2
    f.mark:SetPoint("CENTER", f, "TOPLEFT", 1 + at, -1 - BAR / 2)
    f.past:SetShown(at >= 1)
    f.past:SetWidth(math.max(at, 1))
    local reach = d.to and d.to > d.skill and X(d.to) - at or 0
    f.reach:SetShown(reach >= 1)
    f.reach:SetPoint("TOPLEFT", f, "TOPLEFT", 1 + at, -1)
    f.reach:SetWidth(math.max(reach, 1))
end

local function Tooltip(tip, f)
    local d = f.data
    tip:AddLine(L["Skill Ups by Skill"], 1, 1, 1)
    local starts = { [0] = d.first, d.yellow, d.green, d.gray }
    for i = 0, 3 do
        local lo, hi = starts[i], i < 3 and starts[i + 1] - 1
        if i == 3 or lo <= hi then
            local c = DIFF_COLORS[i]
            local range = i == 3 and (lo .. "+") or lo == hi and tostring(lo) or (lo .. " - " .. hi)
            tip:AddDoubleLine(L[DIFF_LABELS[i]], range, c[1], c[2], c[3], c[1], c[2], c[3])
        end
    end
    tip:AddDoubleLine(L["Current Skill"], d.skill, 0.8, 0.8, 0.8, 1, 1, 1)
    if d.chance and d.chance > 0 then
        tip:AddLine(L["Skill Up Chance: %d%%"]:format(Whole(d.chance * 100)), 1, 1, 1)
    end
    if d.to and d.to > d.skill then
        tip:AddLine(L["Expected Skill Ups: %s (%d to %d)"]:format(Whole((d.to - d.skill) * 10) / 10, d.skill, Whole(d.to)), 1, 1, 1)
    end
end

function UI:CreateSkillStrip(parent)
    local f = CreateFrame("Frame", nil, parent)
    f:SetHeight(HEIGHT)
    f:EnableMouse(true)
    f.segs, f.nums = {}, {}
    f.border = f:CreateTexture(nil, "BACKGROUND")
    f.border:SetColorTexture(1, 1, 1, 0.3)
    f.border:SetPoint("TOPLEFT")
    f.border:SetHeight(BAR + 2)
    f.trough = f:CreateTexture(nil, "BACKGROUND", nil, 1)
    f.trough:SetColorTexture(0, 0, 0)
    f.trough:SetPoint("TOPLEFT", 1, -1)
    f.trough:SetHeight(BAR)
    for i = 0, 3 do
        local c = DIFF_COLORS[i]
        local seg = f:CreateTexture(nil, "ARTWORK")
        seg:SetColorTexture(c[1], c[2], c[3])
        seg:SetHeight(BAR)
        f.segs[i] = seg
        local num = self:Text(f, -2)
        num:SetTextColor(c[1], c[2], c[3])
        f.nums[i] = num
    end
    f.past = f:CreateTexture(nil, "ARTWORK", nil, 1) -- dims the skills behind the mark
    f.past:SetColorTexture(0, 0, 0, 0.6)
    f.past:SetPoint("TOPLEFT", 1, -1)
    f.past:SetHeight(BAR)
    f.reach = f:CreateTexture(nil, "ARTWORK", nil, 1)
    f.reach:SetColorTexture(1, 1, 1, 0.4)
    f.reach:SetHeight(BAR)
    f.mark = f:CreateTexture(nil, "OVERLAY", nil, 1)
    f.mark:SetColorTexture(1, 1, 1)
    f.mark:SetSize(2, BAR + 6)
    local edge = f:CreateTexture(nil, "OVERLAY") -- a dark edge, so the mark stands out on every color
    edge:SetColorTexture(0, 0, 0)
    edge:SetPoint("TOPLEFT", f.mark, "TOPLEFT", -1, 1)
    edge:SetPoint("BOTTOMRIGHT", f.mark, "BOTTOMRIGHT", 1, -1)
    f.gain = self:Text(f, -1)
    f:SetScript("OnSizeChanged", Layout)
    self:Tooltip(f, Tooltip)
    f:Hide()
    return f
end

-- Shows the strip for the recipe at the crafter's `skill`; `crafts` (nil for none) is how many to show the expected
-- skill ups of, up to the rank's `cap`. Hidden, and false, for a recipe without skill up thresholds in the data and
-- while the profession's skill ups are hidden (R:SkillUpsHidden).
function UI.SetSkillStrip(f, recipeID, skill, crafts, cap)
    local R = FP.Recipes
    local yellow, gray = FP.RecipeYellow[recipeID], FP.RecipeGray[recipeID]
    local first = yellow and math.min(FP.Guide:LearnSkill(recipeID), yellow) -- as the leveling route takes it
    if not yellow or gray <= first or R:SkillUpsHidden(skill) then
        f:Hide()
        return false
    end
    local to = crafts and R:SkillAfter(recipeID, skill, crafts, cap)
    f.data = { first = first, yellow = yellow, green = math.ceil((yellow + gray) / 2), gray = gray, skill = skill,
        chance = R:SkillUpChance(recipeID, skill), to = to, gain = to and Whole(to - skill) or 0 }
    local c = DIFF_COLORS[R:DifficultyAt(recipeID, skill)]
    f.gain:SetTextColor(c[1], c[2], c[3])
    f:Show()
    Layout(f)
    return true
end
