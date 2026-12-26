local _, FP = ...
local L = FP.L
local Tips = FP.Tooltips
local UI = FP.UI

-- Who holds a planned item on your other characters, four parts: each character with what the plan takes from it
-- ("Has 66 (26 bank), Send 42"), the total on the enabled ones, what is still to buy, and the ignored characters.
-- They need the item's place in a plan, so they show where a
-- window gives one to Tips:Window (window.plan, a plan item from FP.Planner; window.missingShown when the window
-- says what is missing itself). The options' previewer shows its made-up alts (Tips.preview.alts).

local function Breakdown(it)
    return Tips.preview and Tips.preview.alts or FP.Alts:GetAltBreakdown(it.itemID)
end

-- Each writer calls `lead(tip)` before its first line, and returns true when it wrote any.
local send = {} -- [character key] = what the plan takes from it
local function Characters(tip, it, b, lead)
    local Alts, db = FP.Alts, FP.db
    if #b.enabled == 0 then return end
    wipe(send)
    for _, s in ipairs(it.sources) do send[s.key] = s.transfer end
    -- While alts don't count toward planning, a transfer is only a suggestion.
    local sendText = (Tips.preview or FP.Planner:Applies()) and L["Send %d"] or L["Could Send %d"]
    lead(tip)
    for _, e in ipairs(b.enabled) do
        local r, g, bl = Alts:ClassColor(e.class)
        local text = (db.altTipBank and e.bank > 0) and L["Has %d (%d bank)"]:format(e.count, e.bank)
            or L["Has %d"]:format(e.count)
        local n = send[e.key]
        if db.altTipSend and n and n > 0 then text = text .. ", " .. sendText:format(n) end
        tip:AddDoubleLine(Alts:Label(e), text, r, g, bl, 1, 1, 1)
    end
    return true
end

local function Total(tip, b, lead)
    -- With one character it would repeat their line.
    if #b.enabled < 2 then return end
    lead(tip)
    Tips:Field(tip, L["Available on Enabled Characters"], b.enabledTotal, UI.ALT_COLOR)
    return true
end

-- The shopping list's Buy column: after transfers while alts count toward planning, before them otherwise.
local function ToBuy(tip, it, b, lead)
    if #b.enabled == 0 or it.localShort <= 0 then return end
    lead(tip)
    Tips:Field(tip, L["Still to Buy"], it.shortage, UI.STATUS_COLORS[it.shortage > 0 and "missing" or "full"])
    return true
end

local function Ignored(tip, b, lead)
    if #b.ignored == 0 then return end
    lead(tip)
    tip:AddLine(L["Ignored Characters:"], 0.6, 0.6, 0.6)
    for _, e in ipairs(b.ignored) do
        Tips:Sub(tip, 1, FP.Alts:Label(e), e.count)
    end
    return true
end

-- The parts: one breakdown a draw between them.
local function Lead(tip) Tips:Lead(tip) end
local memo = { serial = -1 }
local function Plan(c)
    local it = c.window and c.window.plan
    if not it then return end
    if memo.serial ~= c.serial then memo.serial, memo.b = c.serial, Breakdown(it) end
    return it, memo.b
end

Tips:Part("altChars", function(tip, c)
    local it, b = Plan(c)
    if it then Characters(tip, it, b, Lead) end
end)
Tips:Part("altTotal", function(tip, c)
    local it, b = Plan(c)
    if it then Total(tip, b, Lead) end
end)
Tips:Part("altToBuy", function(tip, c)
    local it, b = Plan(c)
    if it and not c.window.missingShown then ToBuy(tip, it, b, Lead) end
end)
Tips:Part("altIgnored", function(tip, c)
    local it, b = Plan(c)
    if it then Ignored(tip, b, Lead) end
end)

-- For the layout's builder.
Tips:Describe("altChars", { label = L["Each Character"], value = L["Has %d"]:format(66), page = "tt_lines",
    desc = L["On a Shopping List row: each other character holding the item, and what to send."] })
Tips:Describe("altTotal", { label = L["Available on Enabled Characters"], value = "66", page = "tt_lines",
    desc = L["On a Shopping List row: everything your other characters hold."] })
Tips:Describe("altToBuy", { label = L["Still to Buy After Transfers"], value = "27", page = "tt_lines",
    desc = L["On a Shopping List row: what is still to buy after what your other characters can send."] })
Tips:Describe("altIgnored", { label = L["Ignored Characters"], style = "detail", page = "tt_lines",
    desc = L["On a Shopping List row: characters left out of planning who hold the item."] })

-- The same lines among a window's own, for a plan item its tooltip is not on (a reagent card's alts badge, the
-- Transfer Planner's missing rows): a blank line before them, and one before the ignored characters.
-- `missingShown`: the tooltip already says what is still missing, so Still to Buy is left off.
local function Blank(tip) tip:AddLine(" ") end
local function None() end
function UI:AddAltLines(tip, it, missingShown)
    local b = Breakdown(it)
    local wrote = Characters(tip, it, b, Blank)
    wrote = Total(tip, b, wrote and None or Blank) or wrote
    if not missingShown then wrote = ToBuy(tip, it, b, wrote and None or Blank) or wrote end
    Ignored(tip, b, Blank)
end
