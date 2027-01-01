local _, FP = ...
local L = FP.L
local UI = FP.UI

-- The main window minimized: it hides, and with Show a Bar While Minimized on (FP.db.minimizedBar) a small bar stands
-- in for it. The side panels that were open hide with it and are remembered (UI:StowSidePanels), and so is the open
-- profession, which stays open in the game. Showing the main window again, by the bar or by anything else that opens
-- it, takes the bar away and brings the window and the panels back where they were. FP.db.minimized = { panels = ... }
-- while it is minimized, so it is still minimized after a reload or the next login; the bar's X closes the window for
-- good.
--
-- The window's minimize button and combat (UI:CombatMinimize) always minimize it, and its X always closes it. What
-- else puts it away (UI:PutAway: Escape, the key, the slash command, the minimap and micro buttons, a quick button of
-- the profession it shows, the game closing the profession) minimizes it too, or closes it with Close Instead of
-- Minimizing on (FP.db.dismissCloses). With Reopen After Combat on (FP.db.reopenAfterCombat) a window that combat
-- minimized comes back when the fight ends (UI:AfterCombat).
--
-- The bar has a place of its own, apart from the window's: FP.db.minimizedBarPos = { x, y } of its top left corner in
-- UIParent's units (as a side panel's pin is saved), once it has been dragged. Until then it sits on the window's top
-- left corner.
--
-- It looks like a small window's title bar: the addon's emblem, the title, and a restore and a close button. Under
-- the game's art (the Forever skin) the frame is the game's dialog border and the buttons are its own window buttons;
-- under the other skins it is the skin's window frame with the library's buttons.
local BAR_H = 30
local ICON = 20
local DOUBLE_CLICK = 0.4 -- seconds between two clicks on the bar that restore the window
local bar

---------------------------------------------------------------------------
-- Title bar buttons
---------------------------------------------------------------------------
-- A title bar button that is one of the game's own under its art, as its windows have them (the atlases
-- RedButton-<glyph>, RedButton-<glyph>-Pressed and RedButton-Highlight; glyph: "Exit", "Expand" or "Condense"), and
-- the library's button with `label` under the other skins.
local titleButtons = {}

local function PaintTitleButton(b)
    local art = UI:UsesGameArt()
    b.art:SetShown(art)
    b.glow:SetShown(art)
    b.text:SetAlpha(art and 0 or 1)
    if art then b.art:SetAtlas("RedButton-" .. b.glyph .. (b.down and "-Pressed" or "")) end
end

function UI.TitleButton(parent, label, glyph, onClick)
    local b = UI:Button(parent, label, 22, 20, onClick)
    UI:SetLook(b, "bare") -- under the game's art the button is the art below
    b.glyph = glyph
    b.art = b:CreateTexture(nil, "ARTWORK")
    b.art:SetAllPoints()
    b.glow = b:CreateTexture(nil, "HIGHLIGHT")
    b.glow:SetAtlas("RedButton-Highlight")
    b.glow:SetBlendMode("ADD")
    b.glow:SetAllPoints()
    b:HookScript("OnMouseDown", function(s) s.down = true PaintTitleButton(s) end)
    b:HookScript("OnMouseUp", function(s) s.down = nil PaintTitleButton(s) end)
    b:HookScript("OnHide", function(s) s.down = nil end)
    titleButtons[#titleButtons + 1] = b
    PaintTitleButton(b)
    return b
end

UI:OnSkinChanged(function()
    for _, b in ipairs(titleButtons) do PaintTitleButton(b) end
end)

---------------------------------------------------------------------------
-- The bar
---------------------------------------------------------------------------

function UI:PlaceMinimizedBar()
    if not bar then return end
    local scale = UI.Opt("scale")
    bar:SetScale(scale)
    -- The game's window buttons are square; the library's are a little wider than high.
    local art = UI:UsesGameArt()
    local w, h = art and 24 or 22, art and 24 or 20
    bar.close:SetSize(w, h)
    bar.restore:SetSize(w, h)
    bar:SetSize(8 + ICON + 6 + math.ceil(bar.title:GetStringWidth()) + 12 + w + 2 + w + 6, BAR_H)
    bar:ClearAllPoints()
    local pos = FP.db.minimizedBarPos
    if pos then
        bar:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", pos[1] / scale, pos[2] / scale)
    else
        bar:SetPoint("TOPLEFT", self.frame or UI.MainStandIn(), "TOPLEFT")
    end
end

-- The bar moves whatever Lock Window Position and Size says: that lock is the main window's.
local function OnDragStart() bar:StartMoving() end

local function OnDragStop()
    bar:StopMovingOrSizing()
    local s = bar:GetScale()
    FP.db.minimizedBarPos = { bar:GetLeft() * s, bar:GetTop() * s }
    UI:PlaceMinimizedBar()
end

local function CreateBar()
    bar = CreateFrame("Frame", "ProfessionsForeverMinimized", UIParent, "BackdropTemplate")
    bar:Hide()
    bar:SetFrameStrata("MEDIUM")
    bar:SetFrameLevel(UI.WINDOW_LEVEL)
    bar:SetMovable(true)
    bar:SetClampedToScreen(true)
    bar:EnableMouse(true)
    bar:RegisterForDrag("LeftButton")
    UI:Skin(bar, "window")
    -- Under the game's art the window frame's metal corners are taller than the bar: the dialog border instead.
    local box = CreateFrame("Frame", nil, bar, "BackdropTemplate")
    box:SetAllPoints()
    box:SetBackdrop({ bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
        edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border", tile = true, tileSize = 16, edgeSize = 12,
        insets = { left = 3, right = 3, top = 3, bottom = 3 } })
    bar.box = box
    -- What the bar shows stands above that border.
    local face = CreateFrame("Frame", nil, bar)
    face:SetAllPoints()
    face:SetFrameLevel(box:GetFrameLevel() + 1)
    bar:SetScript("OnDragStart", OnDragStart)
    bar:SetScript("OnDragStop", OnDragStop)
    bar:SetScript("OnMouseUp", function(s, button)
        if button ~= "LeftButton" then return end
        local now = GetTime()
        if s.lastClick and now - s.lastClick < DOUBLE_CLICK then
            s.lastClick = nil
            UI:Restore()
        else
            s.lastClick = now
        end
    end)

    local icon = face:CreateTexture(nil, "ARTWORK")
    icon:SetSize(ICON, ICON)
    icon:SetPoint("LEFT", 8, 0)
    icon:SetTexture("Interface\\AddOns\\ProfessionsForever\\Media\\icon")
    local title = UI:Text(face, 1)
    title:SetPoint("LEFT", icon, "RIGHT", 6, 0)
    title:SetText("ProfessionsForever")
    title:SetTextColor(1, 0.82, 0)
    bar.title = title
    bar.close = UI.TitleButton(face, "X", "Exit", function() UI:CloseMinimized() end)
    bar.close:SetPoint("RIGHT", -6, 0)
    UI:Tooltip(bar.close, L["Close"], "ANCHOR_BOTTOM")
    bar.restore = UI.TitleButton(face, "+", "Expand", function() UI:Restore() end)
    bar.restore:SetPoint("RIGHT", bar.close, "LEFT", -2, 0)
    UI:Tooltip(bar.restore, L["Restore"], "ANCHOR_BOTTOM")
end

-- The frame and the buttons follow the skin, and the bar's width its title's font.
local function RefreshBar()
    if not bar then return end
    local art = UI:UsesGameArt()
    UI:SetLook(bar, art and "bare" or nil)
    bar.box:SetShown(art)
    UI:PlaceMinimizedBar()
end
UI:OnSkinChanged(RefreshBar)
UI:OnFontsChanged(RefreshBar)

function UI:ShowMinimizedBar()
    if not FP.db.minimizedBar then return end
    if not bar then CreateBar() end
    RefreshBar()
    bar:Show()
end

-- Show a Bar While Minimized was switched: a window minimized just now gets its bar, or loses it.
function UI:UpdateMinimizedBar()
    if FP.db.minimized and FP.db.minimizedBar then
        self:ShowMinimizedBar()
    elseif bar then
        bar:Hide()
    end
end

-- Puts the open window away as the options say: minimized, or closed as by its X.
function UI:PutAway()
    if FP.db.dismissCloses then FP:Close() else self:Minimize() end
end

function UI:Minimize()
    local f = self.frame
    if UI.CombatBlocked(f) then return FP:Print(L["Cannot do that in combat."]) end
    FP.db.minimized = { panels = self:StowSidePanels() }
    self.minimizing = true -- the window's OnHide then leaves the profession, the mode and the side panels alone
    f:Hide()
    self.minimizing = false
    self:ShowMinimizedBar()
end

-- Combat is starting and is about to hide the main window (UI/Common/CombatClose.lua): that counts as minimizing
-- it. The windows with secure buttons can't be hidden from here any more; the combat close hides them next.
function UI:CombatMinimize()
    local f = self.frame
    if not (f and f:IsShown()) then return end
    FP.db.minimized = { panels = self:StowSidePanels() }
    self.minimizing = true
    self.combatMinimized = true
    self:ShowMinimizedBar()
end

-- Combat ended: the window it minimized comes back, with Reopen After Combat on and unless it was reopened or closed
-- in the meantime.
function UI:AfterCombat()
    local reopen = self.combatMinimized and FP.db.reopenAfterCombat
    self.combatMinimized = nil
    if reopen then self:Restore() end
    -- What couldn't be done in the fight.
    if self.frame and self.frame:IsShown() then FP:SyncGamepad() else FP:ReleaseGamepad() end
end

-- Brings the window back as it was. A profession that closed in the game meanwhile has nothing left to show: the
-- window then comes back on the Overview.
function UI:Restore()
    local page
    if self.frame and self.page == "recipes" and not FP.AltProfs.viewing and not C_TradeSkillUI.IsTradeSkillReady() then
        if InCombatLockdown() then return FP:Print(L["Cannot do that in combat."]) end
        self:SetDisenchantMode(false)
        page = "overview"
    end
    self:Show(page)
end

-- The main window was shown again (UI:Show): the bar goes and the side panels come back.
function UI:EndMinimize()
    local panels = FP.db.minimized.panels
    FP.db.minimized = nil
    self.combatMinimized = nil
    if bar then bar:Hide() end
    self:UnstowSidePanels(panels)
end

-- The bar's X: closes the minimized window, as closing the window itself would have.
function UI:CloseMinimized()
    FP.db.minimized = nil
    self.combatMinimized = nil
    bar:Hide()
    if self.frame then self:EndSession() end
end
