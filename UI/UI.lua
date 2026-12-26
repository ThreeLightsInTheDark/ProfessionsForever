local _, FP = ...
local L = FP.L
local UI = FP.UI
local RecipeRowHeight = UI.RecipeRowHeight

---------------------------------------------------------------------------
-- State
---------------------------------------------------------------------------
UI.search = ""
UI.filtered = {}
UI.categoryName = nil -- category name filter (slot, armor type...)
UI.display = {}
UI.rows = {}
UI.numRows = 10

-- The library restyles every skinned frame and text on a skin, accent or font change; what this addon draws itself
-- follows here.
UI:OnSkinChanged(function()
    if UI.frame then
        UI:SyncFilters()
        UI:UpdateList()
        UI:RefreshProfessions()
        UI:RefreshFooterSelection()
        UI:FitTitleBar()
        UI:RefreshOverview() -- the profession cards' art
        UI:UpdateDetail() -- the recipe panel's tiles
    end
end)
-- The star beside a recipe's name is placed by the name's width, which follows the font.
UI:OnFontsChanged(function() if UI.frame and UI.frame.detail then UI:UpdateDetail() end end)

-- Rows that fit in the recipe list for a window `height` tall; the rest is the header, filter bar and margins.
function UI:SetNumRows(height)
    self.numRows = math.max(1, math.floor((height - 192 - self:FooterReserve()) / RecipeRowHeight()))
end

function UI:QueueRefresh()
    FP:Touch() -- whatever asked for the redraw (an option, a click) may have changed what the results rest on
    FP.Launcher:QueueUpdate()
    if self.pending or not self.frame or not self.frame:IsShown() then return end
    self.pending = true
    C_Timer.After(0.1, function()
        self.pending = false
        self:Refresh()
    end)
end

function UI:Refresh()
    if not self.frame or not self.frame:IsShown() then return end
    FP.Recipes:ResetEvalCache()
    self:RefreshProfessions()
    self:UpdateExtraSpellButtons()
    self:RefreshFilter()
    self:UpdateList()
    if self.scrollToSelected then
        self.scrollToSelected = false
        self:ScrollToSelected()
    end
    self:UpdateDetail()
    self:RefreshOverview()
    self:RefreshFooter()
end

function UI:Show(page)
    -- Not built in combat either, as the Camp and Queue windows aren't: its secure buttons made then did not work
    -- afterwards (a click was refused with "tried to call the protected function RunMacroText", 2026-12-01), and
    -- the window could not be closed by the fight.
    if (not self.frame and InCombatLockdown()) or (self.frame and not self.frame:IsShown() and self.CombatBlocked(self.frame)) then
        return FP:Print(L["Cannot do that in combat."])
    end
    -- New frames start shown, so IsShown() can't detect the first open.
    local new = not self.frame
    -- A new frame starts shown, so its OnShow never runs: move panels opened before it over from its stand-in.
    if new then self:Create() self.ScheduleSidePanelReflow() end
    local opening = new or not self.frame:IsShown()
    if opening then
        FP.Recipes:Reload()
        self.openedAt = GetTime()
        self.frame:Show()
    end
    if not self.stationTicker then self.stationTicker = C_Timer.NewTicker(0.75, function() UI:PollStations() end) end
    if page or new then self:SetPage(page or "overview") end
    if opening then
        PlaySound(self.page == "overview" and SOUNDKIT.IG_SPELLBOOK_OPEN or SOUNDKIT.IG_CHARACTER_INFO_OPEN)
    end
    self:Refresh()
    if opening and FP.db.minimized then self:EndMinimize() end -- after the window is up: the side panels dock to it
end

function UI:OnTradeSkillClosed()
    -- The overview and another character's profession have no trade skill open, so a close event isn't about them.
    if self.page == "overview" or FP.AltProfs.viewing then return end
    -- The game closed the profession: the window is put away (UI/Minimize.lua). Minimized, it comes back on the Overview.
    if self.frame and self.frame:IsShown() and not self.CombatBlocked(self.frame) then
        self.closedAt = GetTime()
        self:PutAway()
    end
end

function UI:ResetWindow()
    local db, d = FP.db, FP.defaults
    db.point, db.relPoint, db.x, db.y, db.width, db.height = d.point, d.relPoint, d.x, d.y, d.width, d.height
    db.minimizedBarPos = nil -- the minimized bar goes back to the window's corner (UI/Minimize.lua)
    db.deBannerPos = nil -- and the disenchant banner to the top of the screen (UI/DisenchantBanner.lua)
    self:PlaceDisenchantBanner()
    if self.frame then
        self.frame:ClearAllPoints()
        self.frame:SetPoint(db.point, UIParent, db.relPoint, db.x, db.y)
        self.frame:SetSize(db.width, db.height + self:FooterExtra())
    end
    self:SetScale(1)
end

-- The one place the window scale changes, so Ctrl+wheel and the options slider stay in step.
function UI:SetScale(scale)
    UI.SetOpt("scale", math.max(UI.SCALE_MIN, math.min(UI.SCALE_MAX, math.floor(scale * 20 + 0.5) / 20)))
    if self.frame then self.frame:SetScale(UI.Opt("scale")) end
    self:PlaceMinimizedBar()
    self:ScaleSidePanels() -- they take the same scale, and the docked ones may need other heights or places
    FP.Options:Refresh()
end

---------------------------------------------------------------------------
-- Frame construction
---------------------------------------------------------------------------
-- The saved height leaves out a second footer row, which the window adds while the footer has one.
local function SavePosition(f)
    local db = FP.db
    local point, _, relPoint, x, y = f:GetPoint()
    db.point, db.relPoint, db.x, db.y = point, relPoint, x, y
    db.width, db.height = math.floor(f:GetWidth() + 0.5), math.floor(f:GetHeight() - UI:FooterExtra() + 0.5)
end

-- How far the window can be resized; a second footer row raises both heights by its own.
function UI:SetWindowBounds()
    local extra = self:FooterExtra()
    self.frame:SetResizeBounds(920, 640 + extra, 1500, 1000 + extra)
end

-- What closing the window ends (its X, FP:Close): Disenchanting Mode, the craft amount, another character's
-- profession, and the open trade skill. Minimizing leaves them be; closing the minimized bar ends them then.
function UI:EndSession()
    self:SetDisenchantMode(false)
    self:ResetCraftQty()
    FP.AltProfs:Stop()
    self.overviewChar = nil
    -- With the replacement off, Blizzard's window shares this trade skill, so leave it open.
    if FP.db.replaceDefault then
        C_TradeSkillUI.CloseTradeSkill()
        FP:CloseBlizzard()
    end
end

function UI:Create()
    local db = FP.db
    local f = CreateFrame("Frame", "ProfessionsForeverFrame", UIParent, "BackdropTemplate")
    self.frame = f
    f:SetSize(db.width, db.height)
    f:SetPoint(db.point, UIParent, db.relPoint or db.point, db.x, db.y)
    f:SetScale(UI.Opt("scale"))
    f:SetFrameStrata("MEDIUM") -- same strata as Blizzard's panels; toplevel raises it on click
    f:SetToplevel(true)
    f:SetMovable(true)
    f:SetResizable(true)
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    self:SetWindowBounds()
    self:Skin(f, "window")
    -- Escape hides it, which minimizes or closes it (OnHide). First in the list, so it is hidden ahead of the side
    -- panels Escape hides too, and can still note how each stood.
    tinsert(UISpecialFrames, 1, "ProfessionsForeverFrame")
    UI.CloseInCombat(f)
    f:SetFrameLevel(UI.WINDOW_LEVEL)
    f:SetScript("OnHide", function()
        if f:IsShown() then return end -- the whole interface was hidden: the window is back with it
        FP:ReleaseGamepad()
        if UI.stationTicker then UI.stationTicker:Cancel() UI.stationTicker = nil end
        UI:CloseMenu()
        PlaySound(UI.page == "overview" and SOUNDKIT.IG_SPELLBOOK_CLOSE or SOUNDKIT.IG_CHARACTER_INFO_CLOSE)
        -- Minimized (UI/Minimize.lua): the side panels are put away already, and what the window shows stays.
        if UI.minimizing then UI.minimizing = false return end
        if UI.closingForGood or FP.db.dismissCloses then
            UI:CloseSidePanels(true)
            UI:EndSession()
            return
        end
        -- Anything else that hides the window (Escape) minimizes it, unless Close Instead of Minimizing is on.
        FP.db.minimized = { panels = UI:StowSidePanels() }
        UI:ShowMinimizedBar()
    end)

    -- Docked side panels move over from the mailbox or bank to the main window when it opens there.
    f:HookScript("OnShow", function()
        UI.ScheduleSidePanelReflow()
        FP:SyncGamepad()
    end)

    self:CreateTitleBar(f)
    self:CreateHeader(f)
    self:CreateRecipePanel(f)
    self:CreateDetailPanel(f)
    self:CreateResizeGrip(f)
    self:CreateOverview()
    self:CreateFooter(f)
    self:ApplySkin()
end

-- The title bar is the height of the skin's own: the game's window frame (the Forever skin) has a 20 high bar, where
-- the others have the library's title strip.
function UI:FitTitleBar(f)
    local art = self:ArtMetrics()
    local bar = (f or self.frame).titleBar
    bar:SetHeight(art and art.titleH - 2 or UI.TITLE_H - 4)
end

-- Title bar (drag to move, Ctrl+wheel to scale)
function UI:CreateTitleBar(f)
    local tb = CreateFrame("Frame", "ProfessionsForeverTitleBar", f)
    tb:SetPoint("TOPLEFT", 4, -2)
    tb:SetPoint("TOPRIGHT", -4, -2)
    f.titleBar = tb
    self:FitTitleBar(f)
    tb:EnableMouse(true)
    tb:RegisterForDrag("LeftButton")
    tb:SetScript("OnDragStart", function() if not UI.Opt("locked") then f:StartMoving() end end)
    tb:SetScript("OnDragStop", function()
        f:StopMovingOrSizing()
        SavePosition(f)
        UI:ReflowSidePanels() -- the room below and beside it changed
    end)
    tb:EnableMouseWheel(true)
    tb:SetScript("OnMouseWheel", function(_, delta)
        if IsControlKeyDown() and not UI.Opt("locked") then UI:SetScale(UI.Opt("scale") + delta * 0.05) end
    end)
    f.title = self:Text(tb, 2)
    f.titleBar = tb
    f.title:SetPoint("LEFT", tb, "LEFT", 8, 0)
    f.title:SetJustifyH("CENTER")
    f.title:SetText("ProfessionsForever")
    f.title:SetTextColor(1, 0.82, 0)

    local close = self:Button(tb, "X", 22, 20, function() FP:Close() end)
    close:SetPoint("RIGHT", -2, 0)
    local mini = UI.TitleButton(tb, "-", "Condense", function() UI:Minimize() end) -- UI/Minimize.lua
    mini:SetPoint("RIGHT", close, "LEFT", -4, 0)
    self:Tooltip(mini, L["Minimize"], "ANCHOR_BOTTOM")
    local opts = self:Button(tb, "", 22, 20, function() FP.Options:Toggle() end)
    opts:SetPoint("RIGHT", mini, "LEFT", -4, 0)
    local gear = opts:CreateTexture(nil, "ARTWORK")
    gear:SetSize(14, 14)
    gear:SetPoint("CENTER")
    gear:SetTexture("Interface\\Buttons\\UI-OptionsButton")
    self:Tooltip(opts, L["Options"], "ANCHOR_BOTTOM")
    local reagents = FP.ReagentSearch:CreateButton(tb, 20)
    reagents:SetPoint("RIGHT", opts, "LEFT", -4, 0)
    f.leftButton = reagents
    -- Under the game's art the close button sits over the frame's corner, with the others its size beside it.
    self:WindowChrome(f, nil, close, { mini, opts, reagents })
    f.clearWay = self:Button(tb, L["Clear Waypoint"], 110, 20, function() FP.Waypoint:Clear() end)
    f.clearWay:SetPoint("RIGHT", reagents, "LEFT", -4, 0)
    f.clearWay:SetShown(FP.Waypoint:HasActive())
    self:Tooltip(f.clearWay, function(tip)
        tip:AddLine(L["Clear Waypoint"])
        tip:AddLine(L["Removes the waypoint ProfessionsForever set in Polestar, Shortest Path Forever, WaypointUI or TomTom. It also clears itself when you arrive."], 1, 1, 1, true)
    end, "ANCHOR_BOTTOM")
    f.title:SetPoint("RIGHT", f.clearWay, "LEFT", -4, 0)
end

-- Resize grip, and the re-layout while resizing.
function UI:CreateResizeGrip(f)
    local grip = CreateFrame("Button", "ProfessionsForeverResizeGrip", f)
    grip:SetSize(16, 16)
    grip:SetPoint("BOTTOMRIGHT", -2, 2)
    grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
    grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
    grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
    local function Relayout()
        UI:SetNumRows(f:GetHeight())
        UI:UpdateList()
        UI:UpdateDetail()
        UI:RefreshProfessions()
        UI:LayoutOverview()
        UI:LayoutFooter()
    end
    grip:SetScript("OnMouseDown", function()
        f.resizing = true
        f:StartSizing("BOTTOMRIGHT")
    end)
    grip:SetScript("OnMouseUp", function()
        f:StopMovingOrSizing()
        f.resizing = false
        SavePosition(f)
        Relayout()
    end)
    f.grip = grip

    -- While the grip is held this fires every frame, so only sizes and positions change then (the list redraws only
    -- when a row is gained or lost); the full refresh follows on release. Other size changes refresh at once.
    f:SetScript("OnSizeChanged", function(_, _, h)
        if not f.resizing then return Relayout() end
        local rows = UI.numRows
        UI:SetNumRows(h)
        if UI.numRows ~= rows then UI:UpdateList() end
        UI:LayoutDetail()
        UI:LayoutProfessionBar()
        UI:LayoutOverview()
        UI:LayoutFooter()
    end)
    UI:SetNumRows(FP.db.height)
    UI:ApplyLock()
end

-- A locked window can't be moved, resized or scaled by the mouse; the resize grip is hidden.
function UI:ApplyLock()
    local f = self.frame
    if f and f.grip then f.grip:SetShown(not UI.Opt("locked")) end
end
