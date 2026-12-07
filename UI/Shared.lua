local _, FP = ...
local L = FP.L
local UI = FP.UI

-- Constants, colors and small helpers shared by the main window, the side panels and the options.
local ROW_DENSITIES = { compact = 18, normal = 22, roomy = 26, spacious = 30 }
local CARD_H = 44
local TILE_W, TILE_H, TILE_GAP = 54, 36, 3 -- craftable-count tiles
UI.CARD_H, UI.TILE_W, UI.TILE_H, UI.TILE_GAP = CARD_H, TILE_W, TILE_H, TILE_GAP

local function RecipeRowHeight()
    return ROW_DENSITIES[FP.db.recipeDensity] or ROW_DENSITIES.normal
end
UI.RecipeRowHeight = RecipeRowHeight

-- Windows sit at this frame level. Other addons nest frames under siblings of ours (EllesmereUI's unit frames are at 3
-- to 30), and Raise() only reorders siblings, so a fresh window at level 1 draws under them until the user clicks it.
-- Blizzard's action button text (counts, keybinds) is at 500.
UI.WINDOW_LEVEL = 600

-- Drop-down menus are at least this wide, so a short dropdown's choices still show in full.
UI.MENU_MIN_W = 160

-- Same sound Blizzard's own tabs play.
function UI.TabSound() PlaySound(SOUNDKIT.IG_CHARACTER_INFO_TAB) end

-- The color code for an { r, g, b } color, from Blizzard's own helper.
-- Kept per color table: the lists ask for the same few colors on every row.
local hexCodes = setmetatable({}, { __mode = "k" })
function UI.Hex(c)
    local code = hexCodes[c]
    if not code then
        code = RGBToColorCode(unpack(c))
        hexCodes[c] = code
    end
    return code
end

-- Chat-link click (shift by default): hands the link to the game's own item-click handler, as Blizzard's windows do,
-- which puts it in the active chat box. Auctionator's Shopping tab searches it from there, and TSM, which replaces
-- the handler, searches it in its open auction tab when no chat box took it. True whenever the modifier is held, so
-- the click is spent and the row's own click doesn't run as well. The second result: whether a chat box (or TSM)
-- took it.
function UI.LinkToChat(link)
    if not (link and IsModifiedClick("CHATLINK")) then return false end
    return true, HandleModifiedItemClick(link) and true or false
end

function UI.LinkItemToChat(itemID)
    if not (itemID and IsModifiedClick("CHATLINK")) then return false end
    local link = select(2, C_Item.GetItemInfo(itemID))
    if link then HandleModifiedItemClick(link) end
    return true
end

-- A framed icon beside the game tooltip; it hides whenever the tooltip is cleared so other tooltips never show it.
local TIP_ICON_SIZE = 48
local tipIcon
function UI:ShowTooltipIcon(texture)
    if not texture then return end
    if not tipIcon then
        tipIcon = CreateFrame("Frame", nil, GameTooltip, "BackdropTemplate")
        tipIcon:SetSize(TIP_ICON_SIZE, TIP_ICON_SIZE)
        tipIcon:SetFrameStrata("TOOLTIP")
        self:Skin(tipIcon, "button")
        tipIcon.tex = tipIcon:CreateTexture(nil, "ARTWORK")
        tipIcon.tex:SetPoint("TOPLEFT", 3, -3)
        tipIcon.tex:SetPoint("BOTTOMRIGHT", -3, 3)
        UI.TrimIcon(tipIcon.tex)
        GameTooltip:HookScript("OnTooltipCleared", function() tipIcon:Hide() end)
    end
    tipIcon:ClearAllPoints()
    tipIcon:SetPoint("TOPRIGHT", GameTooltip, "TOPLEFT", -4, 0) -- the right side is taken by the equipped-item comparison tooltips
    tipIcon.tex:SetTexture(texture)
    tipIcon:Show()
end

local STATUS_COLORS = {
    full = { 0.2, 0.9, 0.2 }, bank = { 0.2, 0.8, 0.9 }, partial = { 1, 0.82, 0 },
    missing = { 0.9, 0.2, 0.2 }, none = { 0.5, 0.5, 0.5 },
}
UI.STATUS_COLORS = STATUS_COLORS
UI.ALT_COLOR = { 0.75, 0.6, 1 } -- materials on other characters
UI.MAIL_COLOR = { 1, 0.55, 0.75 } -- materials waiting in the mailbox
UI.CHAIN_COLOR = { 1, 0.6, 0.25 } -- craftable after crafting its reagents

-- Tooltip section for one planned item (a plan item from FP.Planner): who holds it, what the plan takes from each,
-- and what is still missing, each part as Options, Tooltips, Alts and Transfers says. Returns false when it adds
-- nothing. `missingShown`: the tooltip already says what is still missing, so Still to Buy is left off. `b`: the alt
-- breakdown to show instead of the real one (the options' previewer).
function UI:AddAltLines(tip, it, missingShown, b)
    local Alts, db, Tips = FP.Alts, FP.db, FP.Tooltips
    b = b or Alts:GetAltBreakdown(it.itemID)
    if #b.enabled == 0 and #b.ignored == 0 then return false end
    local send = {}
    for _, s in ipairs(it.sources) do send[s.key] = s.transfer end
    -- While alts don't count toward planning, a transfer is only a suggestion.
    local sendText = (Tips.preview or FP.Planner:Applies()) and L["Send %d"] or L["Could Send %d"]
    local alt = self.ALT_COLOR
    -- Gathered first, so a block with nothing to show adds no blank line either.
    local lines = {}
    local function Line(...)
        local args = { ... }
        lines[#lines + 1] = function() tip:AddDoubleLine(unpack(args)) end
    end
    if #b.enabled > 0 then
        -- One line per character: "Has 66 (26 bank), Send 42".
        if db.altTipChars then
            for _, e in ipairs(b.enabled) do
                local r, g, bl = Alts:ClassColor(e.class)
                local text = (db.altTipBank and e.bank > 0) and L["Has %d (%d bank)"]:format(e.count, e.bank)
                    or L["Has %d"]:format(e.count)
                if db.altTipSend and send[e.key] and send[e.key] > 0 then text = text .. ", " .. sendText:format(send[e.key]) end
                Line(Alts:Label(e), text, r, g, bl, 1, 1, 1)
            end
        end
        local total = db.altTipTotal
        if total == "always" or (total == "multi" and #b.enabled > 1) then
            Line(L["Available on Enabled Characters"], b.enabledTotal, 0.8, 0.8, 0.8, alt[1], alt[2], alt[3])
        end
        -- The shopping list's Buy column: after transfers while alts count toward planning, before them otherwise.
        if db.altTipToBuy and it.localShort > 0 and not missingShown then
            local c = it.shortage > 0 and STATUS_COLORS.missing or STATUS_COLORS.full
            Line(L["Still to Buy"], it.shortage, 0.8, 0.8, 0.8, c[1], c[2], c[3])
        end
    end
    if db.altTipIgnored and #b.ignored > 0 then
        if #lines > 0 and db.tipSpacing then lines[#lines + 1] = function() tip:AddLine(" ") end end
        lines[#lines + 1] = function() tip:AddLine(L["Ignored Characters:"], 0.6, 0.6, 0.6) end
        for _, e in ipairs(b.ignored) do
            Line(Tips:Indent(1) .. Alts:Label(e), e.count, 0.6, 0.6, 0.6, 0.6, 0.6, 0.6)
        end
    end
    if #lines == 0 then return false end
    Tips:Space(tip)
    for _, add in ipairs(lines) do add() end
    return true
end

-- The pale blue of every line that says what a click does or what to do next, and such a line on a tooltip.
UI.HINT_COLOR = { 0.5, 0.8, 1 }
function UI.AddHint(tip, text, wrap) tip:AddLine(text, 0.5, 0.8, 1, wrap) end

-- Click hints at the bottom of an item tooltip in the addon's windows, as Options, Tooltips, Prices and Hints says:
-- one line ("Click: Quantity, Ctrl: Auction House"), a line per action, or none. hints: { { short, full }, ... }.
-- `keyHidden`: the tooltip holds back detail for the detail key, so the key goes in too.
function UI:AddHints(tip, hints, keyHidden, color)
    local db, Tips = FP.db, FP.Tooltips
    local keyHint = keyHidden and db.tipKeyHint
    if db.tipHints == "line" then
        local parts = {}
        for _, h in ipairs(hints) do parts[#parts + 1] = h[1] end
        if keyHint then parts[#parts + 1] = L["%s: Details"]:format(Tips:KeyName()) end
        if #parts > 0 then tip:AddLine(table.concat(parts, ", "), 0.6, 0.6, 0.6, true) end
        return
    end
    if db.tipHints == "full" then
        for _, h in ipairs(hints) do tip:AddLine(h[2], color[1], color[2], color[3]) end
    end
    if keyHint then Tips:AddKeyHint(tip) end
end

-- The "Skill: 120 / 150" tooltip line of a profession; nothing when it has no cap to show.
function UI.AddSkillLine(tip, rank, maxRank)
    if maxRank and maxRank > 0 then
        tip:AddLine(("%s: %d / %d"):format(L["Skill"], rank or 0, maxRank), 0.8, 0.8, 0.8)
    end
end

-- A learned profession's waypoint hint; a secondary profession past Journeyman needs a vendor's skill book, and later a quest, not a trainer.
function UI.AddTrainerHint(tip, skillLine, rank, maxRank)
    local W = FP.Waypoint
    local book, quest = W.SkillBook(skillLine, rank, maxRank), W.ArtisanQuest(skillLine, rank, maxRank)
    if book then
        tip:AddLine(L["The next rank needs a skill book from a vendor: %s."]:format(W.SkillBookName(book)), 1, 0.82, 0, true)
    elseif quest then
        tip:AddLine(L["The next rank needs a quest, finished with %s."]:format(quest.name), 1, 0.82, 0, true)
    end
    if W:NavAvailable() then
        tip:AddLine(book and L["Right-click: waypoint to the nearest skill book vendor"]
            or quest and L["Right-click: waypoint to the quest giver"] or L["Right-click: waypoint to the nearest trainer"], 0.5, 0.8, 1)
    end
end

-- Enum.TradeskillRelativeDifficulty: 0 optimal, 1 medium, 2 easy, 3 trivial, in the game's own difficulty colors (the
-- ones Blizzard's professions window uses), as { r, g, b }.
local DIFF_COLORS = {
    [0] = { DIFFICULT_DIFFICULTY_COLOR:GetRGB() }, [1] = { FAIR_DIFFICULTY_COLOR:GetRGB() },
    [2] = { EASY_DIFFICULTY_COLOR:GetRGB() }, [3] = { TRIVIAL_DIFFICULTY_COLOR:GetRGB() },
}
local DIFF_LABELS = { [0] = "Skill Up: Optimal", [1] = "Skill Up: Medium", [2] = "Skill Up: Easy", [3] = "Skill Up: Trivial" }
local WHITE_RGB = { 1, 1, 1 }
UI.DIFF_COLORS, UI.DIFF_LABELS, UI.WHITE_RGB = DIFF_COLORS, DIFF_LABELS, WHITE_RGB

-- A recipe panel under the game's art (the Forever skin): the game's own bronze-edged box with its corner ornaments
-- ("common-insideframe", as around its crafting window's recipe), over the picture the game has for the profession
-- (skillLine; none without one). Under any other skin the panel is the skin's own box. For the recipe panel and
-- Disenchanting Mode's panel; call it again when the skin or the profession changes.
function UI.PanelArt(panel, skillLine)
    local art = UI:UsesGameArt()
    if art and not panel.box then
        panel.box = panel:CreateTexture(nil, "BORDER")
        panel.box:SetAtlas("common-insideframe")
        panel.box:SetAllPoints()
        panel.picture = panel:CreateTexture(nil, "BACKGROUND")
        panel.picture:SetPoint("TOPLEFT", 4, -4)
        panel.picture:SetPoint("BOTTOMRIGHT", -4, 4)
    end
    if panel.box then
        local name = art and skillLine and UI.ProfessionArtName(skillLine) or nil
        local picture = name and "Professions-Recipe-Background-" .. name
        local has = picture ~= nil and C_Texture.GetAtlasInfo(picture) ~= nil
        if has then panel.picture:SetAtlas(picture) end
        panel.picture:SetShown(has)
        panel.box:SetShown(art)
    end
    UI:SetLook(panel, art and "bare" or nil)
end
