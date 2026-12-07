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

local TAB_ART_H = 30 -- the height of a tab under the game's art
local PORTRAIT_W = 60 -- the room the window's corner portrait takes at the left of the title and tab rows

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

-- Draws every skill bar again after Options, Appearance, Theme, Animated Skill Bars changed.
function UI:RefreshSkillBars()
    if not self.frame then return end
    self:RefreshHeader()
    self:RefreshOverview()
end

---------------------------------------------------------------------------
-- Profession bar
---------------------------------------------------------------------------
-- The Overview tab, at the left of the tab bar.
local function CreateOverviewTab(f)
    local t = UI:Button(f.profBar, L["Overview"], 110, 24, function() UI.TabSound() UI:SetPage("overview") end)
    t.icon = t:CreateTexture(nil, "ARTWORK")
    t.icon:SetSize(18, 18)
    t.icon:SetPoint("LEFT", 4, 0)
    t.icon:SetTexture(FP.ICON)
    t.text:ClearAllPoints()
    t.text:SetPoint("LEFT", t.icon, "RIGHT", 4, 0)
    t.text:SetPoint("RIGHT", -4, 0)
    t.text:SetJustifyH("LEFT")
    t:SetPoint("LEFT", 0, 0)
    UI:SetLook(t, "tab")
    f.overviewTab = t
end

-- A profession's tab: a secure button that casts the profession, with its icon and a tooltip that waits a moment.
local function CreateProfessionTab(f)
    local b = UI:Button(f.profBar, "", 160, 24, UI.OnProfessionOpenerClick, true)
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
    UI:SetLook(b, "tab")
    return b
end

function UI:RefreshProfessions()
    local f = self.frame
    self:RefreshHeader()
    local profs = FP:GetProfessions()
    local base = C_TradeSkillUI.GetBaseProfessionInfo()
    f.profButtons = f.profButtons or {}
    if not f.overviewTab then CreateOverviewTab(f) end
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
    -- Gold on the open tab, gray on the rest; under the game's art the tab look sets the game's own tab colors.
    f.overviewTab.text:SetTextColor(onOverview and 1 or 0.8, onOverview and 0.82 or 0.8, onOverview and 0 or 0.8)
    UI.SetSelected(f.overviewTab, onOverview)

    for i, p in ipairs(profs) do
        local b = f.profButtons[i]
        if not b then
            b = CreateProfessionTab(f)
            f.profButtons[i] = b
        end
        self:SetProfessionOpener(b, p)
        b.rank, b.maxRank = p.rank, p.maxRank
        b.icon:SetTexture(p.icon)
        if not UI.CombatBlocked(b) then b:SetHeight(tabH) end
        b.text:SetText(p.name)
        if not UI.CombatBlocked(b) then b:Show() end
        local active = self.page == "recipes" and base and not FP:IsReadOnly() and (base.professionID == p.skillLine or base.professionName == p.name)
        b.text:SetTextColor(active and 1 or 0.8, active and 0.82 or 0.8, active and 0 or 0.8)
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
    self:SetLook(flat, "bare") -- under the game's art (the Forever skin) the bar's own frame stands in for this box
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
