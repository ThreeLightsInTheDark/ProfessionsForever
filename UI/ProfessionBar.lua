local _, FP = ...
local L = FP.L
local UI = FP.UI

---------------------------------------------------------------------------
-- Header: the open skill line's bar (colored per profession) and the chat link button beside it.
---------------------------------------------------------------------------
local PROFESSION_COLORS = {
    [171] = { 0.25, 0.8, 0.45 }, [164] = { 0.8, 0.45, 0.2 }, [333] = { 0.6, 0.4, 0.95 }, [202] = { 0.9, 0.7, 0.15 },
    [182] = { 0.3, 0.75, 0.25 }, [773] = { 0.7, 0.5, 0.3 }, [755] = { 0.9, 0.25, 0.4 }, [165] = { 0.65, 0.45, 0.25 },
    [186] = { 0.5, 0.6, 0.75 }, [393] = { 0.75, 0.6, 0.35 }, [197] = { 0.35, 0.6, 0.95 }, [185] = { 0.95, 0.55, 0.2 },
    [356] = { 0.25, 0.65, 0.9 }, [129] = { 0.8, 0.15, 0.15 },
}

local RankInfo = FP.RankInfo

-- Channels to post the profession link in, as Blizzard's link button offers.
function UI.LinkItems()
    local items = {}
    local function Add(slash, text, enabled)
        items[#items + 1] = { text = text, dim = not enabled, onSelect = enabled and function()
            local link = C_TradeSkillUI.GetTradeSkillListLink()
            if link then ChatFrameUtil.OpenChat(slash .. " " .. link, DEFAULT_CHAT_FRAME) end
        end or nil }
    end
    Add(SLASH_GUILD1 or "/g", GUILD, IsInGuild())
    Add(SLASH_PARTY1 or "/p", PARTY, GetNumSubgroupMembers() > 0)
    Add(SLASH_RAID1 or "/raid", RAID, IsInRaid())
    local channels = { GetChannelList() }
    for i = 1, #channels, 3 do
        Add("/" .. channels[i], ChatFrameUtil.ResolveChannelName(channels[i + 1]), not channels[i + 2])
    end
    return items
end

local function OnLinkClick(button)
    local link = C_TradeSkillUI.GetTradeSkillListLink()
    if link and ChatFrameUtil.GetActiveWindow() then
        ChatFrameUtil.InsertLink(link)
    else
        UI:OpenMenu(button, UI.LinkItems(), 160)
    end
end

---------------------------------------------------------------------------
-- The client's animated skill bar fill, drawn inside the addon's own flat bar in place of its plain color (Options,
-- Appearance, Skill Bars, Animated Skill Bars). A fill is an animation sheet two frames wide, one per profession. It
-- rests on its first frame and plays a few passes when the bar comes up, the profession changes or the skill goes up.
-- Which fills this client has is only known in game, so a profession without one takes the default fill, and the plain
-- color stays for a client with neither. A sheet of only two frames (the default fill, which the Overview's combined
-- bar uses) fades from one to the other and back instead: flipped through, it would only blink.
---------------------------------------------------------------------------
local SHEET_ROW = 34                    -- height of one animation frame in the sheet
local FILL_HEIGHT = 18                  -- the height the fill is drawn at in the game's own bar,
local FLARE_WIDTH, FLARE_HEIGHT = 53, 16 -- and the glow at its leading edge there
local END_CUT = 8                       -- how much of each tapered end of the fill is left outside the bar, at that height
local PASS_SECONDS, PASSES = 2, 2
local KITS = {
    [171] = "Alchemy", [164] = "Blacksmithing", [333] = "Enchanting", [202] = "Engineering", [182] = "Herbalism",
    [773] = "Inscription", [755] = "Jewelcrafting", [165] = "Leatherworking", [186] = "Mining", [393] = "Skinning",
    [197] = "Tailoring", [185] = "Cooking", [356] = "Fishing", [129] = "FirstAid",
}
local DEFAULT_KIT = "DefaultBlue"
local TAB_ART_H = 30 -- the height of a tab under the game's art
local PORTRAIT_W = 60 -- the room the window's corner portrait takes at the left of the title and tab rows

-- The game's own name for a profession in its art's names ("Mining", "FirstAid"); nil for one it has no art for.
function UI.ProfessionArtName(skillLine) return KITS[skillLine] end

local function FillKit(skillLine)
    local kit = KITS[skillLine]
    if kit and C_Texture.GetAtlasInfo("Skillbar_Fill_Flipbook_" .. kit) then return kit end
    return C_Texture.GetAtlasInfo("Skillbar_Fill_Flipbook_" .. DEFAULT_KIT) and DEFAULT_KIT or nil
end

local function ArtPlay(art)
    if not art:IsVisible() then return end
    art.passes = PASSES
    art.anim:Stop()
    art.fade:Stop()
    if art.fades then
        art.fade:Play()
    else
        art.flip:SetAlpha(1)
        art.anim:Play()
    end
end

local function ArtSetKit(art, kit)
    if art.kit == kit then return end
    art.kit = kit
    local atlas = "Skillbar_Fill_Flipbook_" .. kit
    local info = C_Texture.GetAtlasInfo(atlas)
    local rows = math.max(1, math.floor((info.height or SHEET_ROW) / SHEET_ROW))
    art.anim:Stop()
    art.fade:Stop()
    art.flip:SetAlpha(0)
    -- The resting frame: the sheet's first, cut from the sheet file (an atlas texture takes no sheet coordinates).
    local l, r, t, b = info.leftTexCoord, info.rightTexCoord, info.topTexCoord, info.bottomTexCoord
    art.idle:SetTexture(info.file)
    art.idle:SetTexCoord(l, l + (r - l) / 2, t, t + (b - t) / rows)
    art.fades = rows == 1
    if art.fades then
        -- The sheet's second frame, faded in over the first and out again.
        art.flip:SetTexture(info.file)
        art.flip:SetTexCoord(l + (r - l) / 2, r, t, b)
    else
        art.flip:SetAtlas(atlas, false)
        art.book:SetFlipBookRows(rows)
        art.book:SetFlipBookFrames(rows * 2)
    end
    local flare = "Skillbar_Flare_" .. kit
    art.hasFlare = C_Texture.GetAtlasInfo(flare) ~= nil
    if art.hasFlare then art.flare:SetAtlas(flare, false) end
end

-- The fill is drawn across the whole bar and cut off at the skill's share. Its ends taper, so it is drawn a little
-- wider than the bar and the bar's own square ends cut them off.
local function ArtFit(art)
    local bar = art.bar
    local width, height = bar:GetSize()
    if width <= 0 then return end -- not laid out yet
    art:SetWidth(math.max(0.01, width * art.frac))
    local scale = height / FILL_HEIGHT
    local cut = END_CUT * scale
    for _, tex in ipairs({ art.idle, art.flip }) do
        tex:ClearAllPoints()
        tex:SetPoint("TOPLEFT", bar, "TOPLEFT", -cut, 0)
        tex:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", cut, 0)
    end
    art.flare:SetSize(FLARE_WIDTH * scale, FLARE_HEIGHT * scale)
end

-- Shows `key`'s (a skill line, or "overview") fill; false when this client has no fill for it.
local function ArtSet(art, key, level, max)
    local kit = FillKit(key)
    if not kit then return false end
    ArtSetKit(art, kit)
    art.frac = math.min(level / math.max(max, 1), 1)
    ArtFit(art)
    art.flare:SetShown(art.hasFlare and art.frac > 0 and art.frac < 1)
    local changed = art.key ~= key or level > (art.level or level)
    art.key, art.level = key, level
    art:Show()
    if changed then ArtPlay(art) end
    return true
end

-- Builds the animated fill for the status bar `bar`, whose text `label` moves above it.
function UI.BuildArtBar(bar, label)
    local art = CreateFrame("Frame", nil, bar)
    art.bar, art.frac = bar, 0
    art:SetPoint("TOPLEFT")
    art:SetPoint("BOTTOMLEFT")
    art:SetWidth(0.01)
    art:SetClipsChildren(true)
    art:Hide()
    local function Fill(sub)
        return art:CreateTexture(nil, "ARTWORK", nil, sub) -- placed by ArtFit
    end
    art.idle, art.flip = Fill(2), Fill(3)
    art.flare = art:CreateTexture(nil, "ARTWORK", nil, 4)
    art.flare:SetBlendMode("ADD")
    art.flare:SetPoint("RIGHT")
    bar:HookScript("OnSizeChanged", function() ArtFit(art) end)

    art.anim = art:CreateAnimationGroup()
    art.book = art.anim:CreateAnimation("FlipBook")
    art.book:SetTarget(art.flip)
    art.book:SetFlipBookColumns(2)
    art.book:SetFlipBookFrameWidth(0)
    art.book:SetFlipBookFrameHeight(0)
    art.book:SetDuration(PASS_SECONDS)
    art.fade = art:CreateAnimationGroup()
    for order, to in ipairs({ 1, 0 }) do
        local alpha = art.fade:CreateAnimation("Alpha")
        alpha:SetTarget(art.flip)
        alpha:SetOrder(order)
        alpha:SetFromAlpha(1 - to)
        alpha:SetToAlpha(to)
        alpha:SetDuration(PASS_SECONDS / 2)
        alpha:SetSmoothing("IN_OUT")
    end
    local function OnPassDone(anim, stopped)
        if stopped then return end
        art.passes = art.passes - 1
        if art.passes > 0 then anim:Play() else art.flip:SetAlpha(0) end
    end
    art.anim:SetScript("OnFinished", OnPassDone)
    art.fade:SetScript("OnFinished", OnPassDone)
    art:SetScript("OnShow", ArtPlay)
    art:SetScript("OnHide", function()
        art.anim:Stop()
        art.fade:Stop()
        art.flip:SetAlpha(0)
    end)

    local over = CreateFrame("Frame", nil, bar)
    over:SetAllPoints()
    over:SetFrameLevel(art:GetFrameLevel() + 1)
    label:SetParent(over)
    return art
end

-- Shows `key`'s animated fill on the art's bar, over its plain color, or takes it off when `key` is nil or this client
-- has no fill for it. The bar's own value, color and text are the caller's.
function UI.SetArtBar(art, key, level, max)
    local drawn = key ~= nil and ArtSet(art, key, level, max)
    if not drawn then art:Hide() end
    art.bar:GetStatusBarTexture():SetAlpha(drawn and 0 or 1)
end

local function SetRankBar(rank, c, label, level, max, key)
    local flat = rank.flat
    flat.bar:SetStatusBarColor(c[1], c[2], c[3])
    flat.bar:SetMinMaxValues(0, math.max(max, 1))
    flat.bar:SetValue(math.min(level, math.max(max, 1)))
    flat.label:SetText(label)
    UI.SetArtBar(rank.art, FP.db.animatedSkillBars and key or nil, level, max)
end

-- The skill bar above the panels: the open profession's on the recipe page, all professions' combined on the Overview.
function UI:RefreshHeader()
    local f = self.frame
    local rank = f.rank
    if self.page == "overview" then
        local level, max = 0, 0
        local alt = self.overviewChar
        for _, p in ipairs(alt and FP.AltProfs:Professions(alt) or FP:GetProfessions()) do
            level, max = level + (p.rank or 0), max + (p.maxRank or 0)
        end
        rank:SetShown(max > 0)
        SetRankBar(rank, self:GetAccent(), ("%s %d/%d"):format(L["All Professions"], level, max), level, max, "overview")
        f.link:Hide()
        return
    end
    local T = C_TradeSkillUI
    local name, level, modifier, max, skillLine = RankInfo()
    rank:SetShown(name ~= nil)
    if name then
        local label = modifier > 0 and ("%s %d (+%d)/%d"):format(name, level, modifier, max) or ("%s %d/%d"):format(name, level, max)
        local linked, owner = FP:IsReadOnly()
        if linked and owner then label = label .. "  -  " .. owner end
        SetRankBar(rank, PROFESSION_COLORS[skillLine] or self:GetAccent(), label, level, max, skillLine)
    end
    f.link:SetShown(name ~= nil and T.CanTradeSkillListLink() and FP:IsOwnProfession())
end

-- Draws every skill bar again after Options, Appearance, Skill Bars, Animated Skill Bars changed.
function UI:RefreshSkillBars()
    if not self.frame then return end
    self:RefreshHeader()
    self:RefreshOverview()
end

---------------------------------------------------------------------------
-- Profession bar
---------------------------------------------------------------------------
function UI:RefreshProfessions()
    local f = self.frame
    self:RefreshHeader()
    local profs = FP:GetProfessions()
    local base = C_TradeSkillUI.GetBaseProfessionInfo()
    f.profButtons = f.profButtons or {}
    if not f.overviewTab then
        local t = self:Button(f.profBar, L["Overview"], 110, 24, function() UI.TabSound() UI:SetPage("overview") end)
        t.icon = t:CreateTexture(nil, "ARTWORK")
        t.icon:SetSize(18, 18)
        t.icon:SetPoint("LEFT", 4, 0)
        t.icon:SetTexture(FP.ICON)
        t.text:ClearAllPoints()
        t.text:SetPoint("LEFT", t.icon, "RIGHT", 4, 0)
        t.text:SetPoint("RIGHT", -4, 0)
        t.text:SetJustifyH("LEFT")
        t:SetPoint("LEFT", 0, 0)
        t.libTab = true -- the game's tab art under the Forever skin
        self:Reskin(t)
        f.overviewTab = t
    end
    local onOverview = self.page == "overview"
    local open -- the skill line of the profession whose recipes show
    f.clearWay:ClearAllPoints()
    f.clearWay:SetPoint("RIGHT", f.leftButton, "LEFT", -4, 0)
    local titleAnchor = f.clearWay:IsShown() and f.clearWay or f.leftButton
    -- Under the game's art (the Forever skin) the window has the round portrait in its top left corner, as the
    -- game's own professions window has: the open profession's icon, or the addon's on the Overview. The title and
    -- the tabs start right of it.
    local art = self:UsesGameArt()
    local portrait = art and FP.ICON or nil
    -- The skill bar under the tabs, centered in its strip: under the game's art it is the height of the game's own,
    -- which leaves its frame clear of the tabs' divider above and the panels below.
    f.rank:SetHeight(art and 16 or 22)
    -- The game's tabs are taller than our buttons, with room for the icon inside the rounded end.
    local tabH, iconX = art and TAB_ART_H or 24, art and 14 or 4
    f.profBar:SetHeight(tabH + 2)
    f.overviewTab:SetHeight(tabH)
    -- A resting tab's body sits low in the button and a selected one stands taller: icon and label follow it.
    f.overviewTab.icon:SetPoint("LEFT", iconX, art and (onOverview and -1 or -4) or 0)
    f.title:ClearAllPoints()
    f.title:SetPoint("LEFT", f.titleBar, "LEFT", portrait and PORTRAIT_W or 8, 0)
    f.title:SetPoint("RIGHT", titleAnchor, "LEFT", -4, 0)
    if self:UsesGameArt() then
        f.overviewTab.text:SetTextColor(1, onOverview and 1 or 0.82, onOverview and 1 or 0)
    else
        f.overviewTab.text:SetTextColor(onOverview and 1 or 0.8, onOverview and 0.82 or 0.8, onOverview and 0 or 0.8)
    end
    UI.SetSelected(f.overviewTab, onOverview)

    for i, p in ipairs(profs) do
        local b = f.profButtons[i]
        if not b then
            b = self:Button(f.profBar, "", 160, 24, UI.OnProfessionOpenerClick, true)
            b:HookScript("OnEnter", function(s)
                s.tipToken = (s.tipToken or 0) + 1
                local token = s.tipToken
                C_Timer.After(0.2, function()
                    if s.tipToken ~= token or not s:IsMouseOver() then return end
                    GameTooltip:SetOwner(s, "ANCHOR_BOTTOM")
                    GameTooltip:AddLine(s.profName, 1, 1, 1)
                    UI.AddSkillLine(GameTooltip, s.rank, s.maxRank)
                    UI.AddTrainerHint(GameTooltip, s.skillLine, s.rank, s.maxRank)
                    GameTooltip:Show()
                end)
            end)
            b:HookScript("OnLeave", function(s)
                s.tipToken = (s.tipToken or 0) + 1
                GameTooltip:Hide()
            end)
            b.icon = b:CreateTexture(nil, "ARTWORK")
            b.icon:SetSize(18, 18)
            b.icon:SetPoint("LEFT", 4, 0)
            b.text:ClearAllPoints()
            b.text:SetPoint("LEFT", b.icon, "RIGHT", 4, 0)
            b.text:SetPoint("RIGHT", -6, 0)
            b.text:SetWordWrap(false)
            b.text:SetJustifyH("LEFT")
            b.libTab = true -- the game's tab art under the Forever skin
            self:Reskin(b)
            f.profButtons[i] = b
        end
        self:SetProfessionOpener(b, p)
        b.rank, b.maxRank = p.rank, p.maxRank
        b.icon:SetTexture(p.icon)
        if not UI.CombatBlocked(b) then b:SetHeight(tabH) end
        b.text:SetText(p.name)
        if not UI.CombatBlocked(b) then b:Show() end
        local active = self.page == "recipes" and base and not FP:IsReadOnly() and (base.professionID == p.skillLine or base.professionName == p.name)
        if art then -- the game's tab colors: gold, and white on the selected tab
            b.text:SetTextColor(1, active and 1 or 0.82, active and 1 or 0)
        else
            b.text:SetTextColor(active and 1 or 0.8, active and 0.82 or 0.8, active and 0 or 0.8)
        end
        UI.SetSelected(b, active)
        b.icon:SetPoint("LEFT", iconX, art and (active and -1 or -4) or 0)
        if active and portrait then portrait = p.icon end
        if active then open = p.skillLine end
    end
    -- The recipe panel under the game's art: the game's own bronze-edged box over the open profession's picture.
    if f.right then -- nil while the window is still being built
        UI.PanelArt(f.right, open)
        -- The box the tabs stand on under the game's art, around the skill bar's strip and the panels below it.
        if not f.tabBox then
            f.tabBox = self:TabBox(f)
            f.tabBox:SetPoint("TOPLEFT", f, "TOPLEFT", 4, -60)
            f.tabBox:SetPoint("BOTTOMRIGHT", f.right, "BOTTOMRIGHT", 4, -4)
        end
    end
    if f.libPortrait ~= portrait then self:SetPortrait(f, portrait) end
    f.profBar:SetPoint("TOPLEFT", portrait and PORTRAIT_W or 8, -60 + f.profBar:GetHeight()) -- its bottom stays put
    f.profBar:SetPoint("TOPRIGHT", -8, -60 + f.profBar:GetHeight())
    for i = #profs + 1, #f.profButtons do
        if not UI.CombatBlocked(f.profButtons[i]) then f.profButtons[i]:Hide() end
    end
    self:LayoutProfessionBar()
end

-- The Overview tab and one tab per profession share the bar's width equally; the last tab takes what rounding leaves.
-- Layout only, so it also runs on its own while the window is being resized.
function UI:LayoutProfessionBar()
    local f = self.frame
    if not f.overviewTab then return end
    local n = #FP:GetProfessions()
    -- The bar's own width lags a change of its left edge by a frame, so it is worked out from the window's.
    local barW = f:GetWidth() - 8 - (f.libPortrait and PORTRAIT_W or 8)
    local gap = 4
    local w = (barW - n * gap) / (n + 1)
    f.overviewTab:SetWidth(w)
    local x = w + gap
    for i = 1, n do
        local b = f.profButtons[i]
        if not UI.CombatBlocked(b) then
            b:ClearAllPoints()
            b:SetWidth(i == n and barW - x or w)
            b:SetPoint("LEFT", x, 0)
        end
        x = x + w + gap
    end
end

-- Profession bar and the header above the recipe list and detail panel.
function UI:CreateHeader(f)
    -- Profession selector + skill display
    f.profBar = CreateFrame("Frame", "ProfessionsForeverProfBar", f, "BackdropTemplate")
    f.profBar:SetPoint("TOPLEFT", 8, -34)
    f.profBar:SetPoint("TOPRIGHT", -8, -34)
    f.profBar:SetHeight(26)

    -- Header above the panels: the skill bar and its chat link.
    f.header = CreateFrame("Frame", "ProfessionsForeverHeader", f)
    f.header:SetPoint("TOPLEFT", 8, -64)
    f.header:SetPoint("TOPRIGHT", -8, -64)
    f.header:SetHeight(25)

    -- The slot the bar sits in (the buttons beside it anchor to it).
    local rank = CreateFrame("Frame", nil, f.header)
    rank:SetSize(320, 22)
    f.rank = rank
    rank:SetPoint("CENTER")
    local flat = self:Button(rank, "", 320, 22)
    flat.libBare = true -- under the game's art (the Forever skin) the bar's own frame stands in for this box
    self:Reskin(flat)
    flat:EnableMouse(false)
    flat:SetAllPoints()
    flat.text:Hide()
    flat.bar = CreateFrame("StatusBar", nil, flat)
    flat.bar:SetPoint("TOPLEFT", 1, -1)
    flat.bar:SetPoint("BOTTOMRIGHT", -1, 1)
    self:SkinBar(flat.bar) -- flat, or EllesmereUI's bar texture under its skin
    flat.label = self:Text(flat.bar, 0, "CENTER")
    flat.label:SetPoint("CENTER")
    flat.label:SetTextColor(1, 1, 1)
    rank.flat = flat
    rank.art = UI.BuildArtBar(flat.bar, flat.label)

    f.link = self:Button(f.header, "", 22, 22, function(s) OnLinkClick(s) end)
    f.link:SetPoint("LEFT", rank, "RIGHT", 6, 0)
    f.link.text:Hide()
    f.link.icon = f.link:CreateTexture(nil, "ARTWORK")
    f.link.icon:SetSize(24, 24)
    f.link.icon:SetPoint("CENTER")
    f.link.icon:SetTexture("Interface\\ChatFrame\\UI-ChatIcon-Chat-Up")
    self:Tooltip(f.link, L["Link This Profession in Chat"])
end
