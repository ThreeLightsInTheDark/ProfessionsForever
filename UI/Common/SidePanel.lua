local _, FP = ...
local L = FP.L
local UI = FP.UI

-- Shared by the crafting queue, transfer planner and shopping list windows: docked beside the main window (or the
-- mailbox or bank while the main window is closed), or pinned to the screen.

local panels, openCount = {}, 0 -- [key] = frame; counts dockings so panels stack in the order they were opened

-- A pinned side panel reopens at its saved screen position instead of docking to the main window.
local function SavePin(f)
    -- A docked panel's anchor is relative to the main window, so save its screen position instead: in UIParent's
    -- units, not the panel's own, so the place holds whatever the window scale is when it reopens.
    local x, y = f:GetLeft(), f:GetTop()
    if not (x and y) then return end
    local s = f:GetScale()
    FP.db.sidePanels[f.fpPanelKey] = { "TOPLEFT", "BOTTOMLEFT", x * s, y * s }
    f.floating, f.dockX, f.followHost = nil, nil, nil
    f:ClearAllPoints()
    f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x, y)
end

-- The pin button shows the game's gray map pin while the panel docks, the gold one while it is pinned.
local function RefreshPin(f)
    local b = f.pinBtn
    if not b then return end
    b.icon:SetAtlas(FP.db.sidePanels[f.fpPanelKey] and "waypoint-mappin-minimap-tracked" or "waypoint-mappin-minimap-untracked")
end

-- Docked panels sit beside the main window in two rows. A panel takes the leftmost free position, top row first: the
-- preferred order is column 1 top, column 1 bottom, column 2 top. A position starts GAP from the main window or GAP past
-- the right edge of an open panel, so a blocker never leaves a gap after it. Opening a panel moves nothing else;
-- closing or unpinning one reflows the docked panels, in the order they opened. Pinned and hand-dragged panels never
-- move and block whatever they cover.
--
-- Docked panels stay on the screen, whatever its size and UI scale (DockLayout): when two full-height rows don't fit
-- below the main window's top, both rows get shorter (the lists show fewer rows); when even short rows wouldn't leave
-- room for a useful list, there is one row. A position that would run off the right edge isn't used; when nothing is
-- left on screen, a panel docks over the right side of the main window instead.
local GAP = 6
local MIN_ROW_H = 300 -- shorter than this, two stacked panels would show too few rows: one row instead
local BASE_H = 460 -- the side panels' own height (UI:CreateSidePanel's o.height; Recipe Search is a little shorter)

-- {left, bottom, right, top} in screen pixels for a pinned panel, from its saved position.
local function PinnedRect(p)
    local pin = FP.db.sidePanels[p.fpPanelKey]
    if not pin then return end
    local us, s = UIParent:GetEffectiveScale(), p:GetEffectiveScale()
    return pin[3] * us, pin[4] * us - p:GetHeight() * s, pin[3] * us + p:GetWidth() * s, pin[4] * us
end

-- Where a panel the user dragged but did not pin currently sits.
local function FloatingRect(p)
    local l, b, w, h = p:GetRect()
    if not l then return end
    local s = p:GetEffectiveScale()
    return l * s, b * s, (l + w) * s, (b + h) * s
end

-- A docked panel's height: its own, or the row height when the rows had to be made shorter than BASE_H to fit.
local function DockedHeight(p, h)
    local base = p.fpBaseHeight or p:GetHeight()
    return h < BASE_H and math.min(base, h) or base
end

-- The same rectangle for `p` if it were docked x to the right of the main window (negative: over it), in this row.
local function SlotRect(main, p, x, row, h)
    local ms, ps = main:GetEffectiveScale(), p:GetEffectiveScale()
    local right, top = main:GetRight(), main:GetTop()
    if not (right and top) then return end
    local left = right * ms + x * ps
    local t = top * ms - row * (h + GAP) * ps
    return left, t - DockedHeight(p, h) * ps, left + p:GetWidth() * ps, t
end

-- The screen's right edge, in the same screen pixels as the rectangles.
local function ScreenRight() return UIParent:GetRight() * UIParent:GetEffectiveScale() end

local function Overlap(a, b)
    return a[1] < b[3] - 2 and b[1] < a[3] - 2 and a[2] < b[4] - 2 and b[2] < a[4] - 2
end

-- The docked rows' height and how many rows there are, from the room between the main window's top and the bottom of
-- the screen, in the panels' own units (they have the window scale): two full rows when they fit, else two shorter
-- ones, else one.
local function DockLayout(main)
    local top = main:GetTop()
    if not top then return BASE_H, 2 end
    local room = top * main:GetEffectiveScale() / (UIParent:GetEffectiveScale() * UI.Opt("scale"))
    if 2 * BASE_H + GAP <= room then return BASE_H, 2 end
    local half = math.floor((room - GAP) / 2)
    if half >= MIN_ROW_H then return half, 2 end
    return math.min(BASE_H, math.floor(room)), 1
end

-- Pinned and hand-dragged panels stay put; every other open panel is docked.
local function IsDocked(q)
    return not (q.floating or FP.db.sidePanels[q.fpPanelKey])
end

-- Other addons' windows that dock beside the auction house themselves, at the spot the docked panels start from.
-- While one is shown it blocks what it covers and everything under it, so the panels dock to the right of it; its
-- showing and hiding re-docks them (WatchForeign).
local FOREIGN_WINDOWS = { "PolestarAuctionBuys", "AdvancedMarketToolFrame" } -- Polestar's list, Advanced Market Tool

-- Screen rectangles of the other open panels that don't move: pinned or dragged, plus docked ones unless fixedOnly;
-- and of the other addons' windows.
local function BlockedRects(main, except, h, fixedOnly)
    local blocked = {}
    for _, name in ipairs(FOREIGN_WINDOWS) do
        local w = _G[name]
        if w and w ~= main and w:IsShown() then
            -- Down to the bottom of the screen: a panel goes to the right of it, never into the row under it, which
            -- would leave a hole between the two when the other window is short (seen 2026-12-22).
            local l, _, r, t = FloatingRect(w)
            if l then blocked[#blocked + 1] = { l, 0, r, t } end
        end
    end
    for _, q in pairs(panels) do
        if q ~= except and q:IsShown() then
            local l, b, r, t
            if not IsDocked(q) then
                if q.floating then l, b, r, t = FloatingRect(q) else l, b, r, t = PinnedRect(q) end
            elseif not fixedOnly and q.dockX then
                l, b, r, t = SlotRect(main, q, q.dockX, q.dockRow, h)
            end
            if l then blocked[#blocked + 1] = { l, b, r, t } end
        end
    end
    return blocked
end

local function Free(rect, blocked)
    for _, other in ipairs(blocked) do
        if Overlap(rect, other) then return false end
    end
    return true
end

-- The leftmost free position for `p` (top row first at equal x) as an offset from the main window and a row: beside
-- the main window while it stays on the screen, else over the main window's right side, then further left over it.
local function FirstFreeSlot(main, p, h, rows, blocked)
    local right = main:GetRight()
    if not (right and main:GetTop()) then return GAP, 0 end
    local ms, ps = main:GetEffectiveScale(), p:GetEffectiveScale()
    local xs = { GAP }
    for _, rect in ipairs(blocked) do
        local x = (rect[3] - right * ms) / ps + GAP
        if x > GAP then xs[#xs + 1] = x end
    end
    table.sort(xs)
    local edge = ScreenRight()
    for _, x in ipairs(xs) do
        for row = 0, rows - 1 do
            local l, b, r, t = SlotRect(main, p, x, row, h)
            if r > edge + 2 then break end -- off the screen: so is everything further right
            if Free({ l, b, r, t }, blocked) then return x, row end
        end
    end
    -- No room beside it: over the main window, its right side first.
    local step = p:GetWidth() + GAP
    for k = 1, 3 do
        for row = 0, rows - 1 do
            local l, b, r, t = SlotRect(main, p, -k * step, row, h)
            if Free({ l, b, r, t }, blocked) then return -k * step, row end
        end
    end
    return -step, 0
end

-- Where the main window would be, before it is first built (a quick button or key binding opened a panel first): an
-- empty frame at its saved position, size and scale.
local standIn
local function MainStandIn()
    local db = FP.db
    standIn = standIn or CreateFrame("Frame", nil, UIParent)
    standIn:ClearAllPoints()
    standIn:SetPoint(db.point, UIParent, db.relPoint or db.point, db.x, db.y)
    standIn:SetSize(db.width, db.height + UI:FooterExtra())
    standIn:SetScale(UI.Opt("scale"))
    return standIn
end
UI.MainStandIn = MainStandIn -- the minimized bar sits on it too (UI/Minimize.lua)

-- What docked panels sit beside: the auction house while it is open (the Shopping List opens there by itself, and
-- beside the main window it would cover the auction house), else the main window while it is shown, else the game's
-- open mailbox or bank (the Transfer Planner opens at either by itself), else where the main window would be. Opening or closing any of them re-docks the
-- panels (see the events below); the main window closing closes them anyway (UI:CloseSidePanels).
-- Bag addons' bank windows come before the game's, which they may leave shown but out of sight.
local BANK_FRAMES = { "EUI_BankFrame", "BankFrame" } -- EllesmereUI Bags, then the game's

-- The auction window in view. An addon that replaces the game's window can't close it (that ends the auction
-- session), so it leaves it shown but invisible and shrunk to a speck in the screen's corner: then its own window
-- is the one in view, and nothing is while that is closed. The shrinking tells, not the alpha: with an alpha test the
-- list opened as if the game's window were not there while it was in plain view (seen 2026-12-22, /pf debug dock).
local AUCTION_REPLACEMENTS = { "AdvancedMarketToolAuctionHouse", "AdvancedMarketToolFrame" } -- Advanced Market Tool
local function AuctionWindow()
    local ah = _G.AuctionHouseFrame
    if not (ah and ah:IsShown()) then return end
    if ah:GetScale() >= 0.1 then return ah end
    for _, name in ipairs(AUCTION_REPLACEMENTS) do
        local f = _G[name]
        if f and f:IsShown() then return f end
    end
end

local function DockHost()
    local ah = AuctionWindow()
    if ah then return ah end
    local main = UI.frame
    if main and main:IsShown() then return main end
    if MailFrame and MailFrame:IsShown() then return MailFrame end
    for _, name in ipairs(BANK_FRAMES) do
        local bank = _G[name]
        if bank and bank:IsShown() then return bank end
    end
    return main or MainStandIn()
end
UI.sidePanels, UI.DockHost = panels, DockHost -- for /pf debug dock (Core/Debug.lua)
UI.AuctionWindow = AuctionWindow

-- The main window and the side panels share a strata and are all toplevel, so whichever was clicked last is on top.
-- A panel docked over the main window has to stay above it even after the main window is clicked (opening a panel
-- from its footer does that), so it goes one strata up; panels beside it, pinned or dragged stay with the main window.
local function SetOverMain(f, over)
    local strata = over and "HIGH" or "MEDIUM"
    if f:GetFrameStrata() == strata then return end
    f:SetFrameStrata(strata)
    f:SetFrameLevel(UI.WINDOW_LEVEL)
end

local function AnchorDocked(f, host, x, row, h)
    f.dockHost, f.dockX, f.dockRow, f.dockH = host, x, row, h
    f:ClearAllPoints()
    f:SetPoint("TOPLEFT", host, "TOPRIGHT", x, -row * (h + GAP))
    f:SetHeight(DockedHeight(f, h))
    SetOverMain(f, x < 0)
end

-- Opens a panel: pinned ones at their saved spot, others in the first free slot without moving any other panel.
function UI:PlaceSidePanel(f)
    f:ClearAllPoints()
    f.floating, f.dockX, f.followHost = nil, nil, nil
    local pin = FP.db.sidePanels[f.fpPanelKey]
    if pin then
        f:SetHeight(f.fpBaseHeight)
        SetOverMain(f, false)
        f:SetPoint(pin[1], UIParent, pin[2], pin[3] / f:GetScale(), pin[4] / f:GetScale())
        RefreshPin(f)
        return
    end
    RefreshPin(f)
    local host = DockHost()
    openCount = openCount + 1
    f.dockSeq = openCount
    local h, rows = DockLayout(host)
    local x, row = FirstFreeSlot(host, f, h, rows, BlockedRects(host, f, h))
    AnchorDocked(f, host, x, row, h)
end

local WatchForeign -- below, with the events that re-dock

-- A dragged panel dropped against a window is anchored to it, so it moves with that window (Follow, below). Back to
-- a place on the screen, where it is now: when that window closes, or before the panel is scaled.
local function Unfollow(p)
    p.followHost = nil
    local left, top = p:GetLeft(), p:GetTop()
    if not left then return end
    p:ClearAllPoints()
    p:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left, top)
end

-- Re-packs the open docked panels, in the order they opened, into the earliest positions the fixed panels leave free.
-- Safe to call at any time: a panel is only re-anchored when its position or height changes. Run when a panel closes
-- or is unpinned, when the main window moves or changes scale, when it, the mailbox or the bank opens or closes (they
-- can change what the panels dock to), and when the screen or UI scale changes.
function UI:ReflowSidePanels()
    WatchForeign()
    local main = DockHost()
    local docked = {}
    for _, p in pairs(panels) do
        if p.followHost and not p.followHost:IsShown() then Unfollow(p) end
        if p:IsShown() and IsDocked(p) then
            if not p.dockSeq then openCount = openCount + 1 p.dockSeq = openCount end
            docked[#docked + 1] = p
        end
    end
    table.sort(docked, function(a, b) return a.dockSeq < b.dockSeq end)
    local h, rows = DockLayout(main)
    local blocked = BlockedRects(main, nil, h, true)
    for _, p in ipairs(docked) do
        local x, row = FirstFreeSlot(main, p, h, rows, blocked)
        if not (p.dockHost == main and p.dockX and math.abs(p.dockX - x) < 0.5 and p.dockRow == row and p.dockH == h)
            and not UI.CombatBlocked(p) then
            AnchorDocked(p, main, x, row, h)
        end
        local l, b, r, t = SlotRect(main, p, p.dockX, p.dockRow, h)
        if l then blocked[#blocked + 1] = { l, b, r, t } end
    end
end

-- The side panels have the main window's scale. After it changed: a pinned or dragged panel keeps its top left
-- corner where it is on the screen, the docked ones are packed again. A panel with secure buttons can't be scaled
-- during combat, so it follows when combat ends.
function UI:ScaleSidePanels()
    local scale = UI.Opt("scale")
    for _, p in pairs(panels) do
        local old = p:GetScale()
        if math.abs(old - scale) > 0.001 and not UI.CombatBlocked(p) then
            if p.followHost then Unfollow(p) end
            local left, top = p:GetLeft(), p:GetTop()
            p:SetScale(scale)
            if left and p:IsShown() and not IsDocked(p) then
                p:ClearAllPoints()
                p:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left * old / scale, top * old / scale)
            end
        end
    end
    self:ReflowSidePanels()
end
FP:RegisterEvent("PLAYER_REGEN_ENABLED", function() UI:ScaleSidePanels() end)

local reflowPending
local function ScheduleReflow()
    if reflowPending then return end
    reflowPending = true
    C_Timer.After(0, function()
        reflowPending = false
        UI:ReflowSidePanels()
    end)
end

-- A new screen size or UI scale changes the room the docked panels have; the mailbox or bank opening or closing can
-- change what they dock to (a frame later, once the game has shown or hidden its window).
for _, e in ipairs({ "UI_SCALE_CHANGED", "DISPLAY_SIZE_CHANGED", "MAIL_SHOW", "MAIL_CLOSED", "BANKFRAME_OPENED",
    "BANKFRAME_CLOSED", "AUCTION_HOUSE_SHOW", "AUCTION_HOUSE_CLOSED" }) do
    FP:RegisterEvent(e, ScheduleReflow)
end
UI.ScheduleSidePanelReflow = ScheduleReflow

-- The other addons' windows are built when first needed, some only on a click, and nothing says when. So while the
-- auction house is open they are looked for twice a second until each is found; from then on its showing and hiding
-- re-docks the panels.
local watched, foreignTicker = {}, nil
local function FindForeign()
    local all = true
    for _, name in ipairs(FOREIGN_WINDOWS) do
        local w = _G[name]
        if not w then
            all = false
        elseif not watched[w] then
            watched[w] = true
            w:HookScript("OnShow", ScheduleReflow)
            w:HookScript("OnHide", ScheduleReflow)
            if w:IsShown() then ScheduleReflow() end
        end
    end
    return all
end
function WatchForeign()
    if FindForeign() or foreignTicker or not AuctionWindow() then return end
    foreignTicker = C_Timer.NewTicker(0.5, function()
        if FindForeign() or not AuctionWindow() then
            foreignTicker:Cancel()
            foreignTicker = nil
        end
    end)
end

-- Hides the docked side panels; pinned ones stay open. When it is the main window closing (mainClosed), so does a
-- panel that belongs with a game window that is still open: one that window opened, or one that says it stays
-- with it (o.staysWith: the Shopping List at the auction house). It then closes with that window.
function UI:CloseSidePanels(mainClosed)
    for _, p in pairs(panels) do
        if not FP.db.sidePanels[p.fpPanelKey] then
            local stays = mainClosed and p:IsShown() and (p.fpOpenedBy or p.fpStaysWith and p.fpStaysWith())
            if stays then
                p.fpOpenedBy = stays
            elseif not UI.CombatBlocked(p) then
                p:Hide()
            end
        end
    end
end

-- Minimizing the main window (UI/Minimize.lua) hides every open side panel, the pinned ones too, and returns how each
-- stood, to be saved: [key] = { "pin" }, { "dock", the order it opened in } or, for one dragged somewhere without a
-- pin, { "float", x, y } in UIParent's units as a pin is saved. A panel a game window opened (fpOpenedBy) stays with
-- that window instead.
function UI:StowSidePanels()
    local states = {}
    for key, p in pairs(panels) do
        -- One that stays with an open game window (UI:CloseSidePanels) is left there, to close with it.
        if p:IsShown() and not p.fpOpenedBy and not FP.db.sidePanels[key] then
            p.fpOpenedBy = p.fpStaysWith and p.fpStaysWith() or nil
        end
        if p:IsShown() and not p.fpOpenedBy then
            if FP.db.sidePanels[key] then
                states[key] = { "pin" }
            elseif p.floating then
                local s = p:GetScale()
                states[key] = { "float", p:GetLeft() * s, p:GetTop() * s }
            else
                states[key] = { "dock", p.dockSeq }
            end
            if not UI.CombatBlocked(p) then p:Hide() end -- as combat starts, the combat close hides those
        end
    end
    return states
end

-- Opens them again as they stood. The panels that don't move go first, so the docked ones, in the order they first
-- opened, pack around them as they did. One opened again in the meantime is left where it is.
function UI:UnstowSidePanels(states)
    local keys = {}
    for key in pairs(states) do keys[#keys + 1] = key end
    table.sort(keys, function(a, b)
        local dockA, dockB = states[a][1] == "dock", states[b][1] == "dock"
        if dockA ~= dockB then return dockB end
        if dockA then return states[a][2] < states[b][2] end
        return a < b
    end)
    for _, key in ipairs(keys) do
        local state = states[key]
        local panel = UI.FooterWindows()[key] or FP.ReagentSearch -- Recipe Search is the one panel without a footer cell
        if not (panel.frame and panel.frame:IsShown()) then
            panel:Open()
            if state[1] == "float" then
                local f = panel.frame
                f.floating, f.dockX = true, nil
                f:SetHeight(f.fpBaseHeight)
                SetOverMain(f, false)
                f:ClearAllPoints()
                f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", state[2] / f:GetScale(), state[3] / f:GetScale())
            end
        end
    end
end

---------------------------------------------------------------------------
-- Dragging, with snapping
---------------------------------------------------------------------------
-- A dragged panel follows the mouse by this code, not the game's, so it can snap: an edge that comes within SNAP of
-- another window's jumps into line with it and holds until the mouse pulls it clear. It snaps beside, above or below
-- a window with the docked panels' gap, and with its edges in line with that window's; to the other open side
-- panels, the main window, the mailbox, the bank and the auction house; and flush to the screen's edges. Shift held
-- moves it freely. A panel dropped against the auction house, the main window, the mailbox or the bank moves with that
-- window from then on (Follow); snapped to anything else it is only placed there.
local SNAP = 12
local dragger = CreateFrame("Frame") -- shown while a panel is dragged: its OnUpdate moves the panel
dragger:Hide()
local dragged, grabX, grabY, targets -- the panel, where the mouse holds it (from its top left), the other windows

-- The windows `f` can snap to, as screen rectangles; they stay put while it is dragged.
local function SnapTargets(f)
    local rects = {}
    local function Add(w, follow)
        if w and w ~= f and w:IsShown() then
            local l, b, r, t = FloatingRect(w)
            if l then rects[#rects + 1] = { l, b, r, t, follow = follow and w or nil } end
        end
    end
    Add(AuctionWindow(), true)
    Add(UI.frame, true)
    Add(_G.MailFrame, true)
    for _, name in ipairs(BANK_FRAMES) do Add(_G[name], true) end
    for _, p in pairs(panels) do Add(p) end
    for _, name in ipairs(FOREIGN_WINDOWS) do Add(_G[name]) end
    return rects
end

-- After a drag: a panel left against one of the windows it can follow (touching it, or the docked panels' gap away)
-- is anchored to that window where it lies, so it moves when the window does. It stays a dragged panel: it keeps
-- its place and the docked ones pack around it.
local function Follow(f, rects)
    local s = f:GetEffectiveScale()
    local left, top = f:GetLeft() * s, f:GetTop() * s
    local right, bottom, reach = left + f:GetWidth() * s, top - f:GetHeight() * s, GAP * s + 1
    for _, r in ipairs(rects) do
        local w = r.follow
        if w and left <= r[3] + reach and right >= r[1] - reach and bottom <= r[4] + reach and top >= r[2] - reach then
            local ws = w:GetEffectiveScale()
            f.followHost = w
            f:ClearAllPoints()
            f:SetPoint("TOPLEFT", w, "TOPLEFT", (left - w:GetLeft() * ws) / s, (top - w:GetTop() * ws) / s)
            return
        end
    end
end

-- `c` in place of `best` when it is nearer to `v` than `d`, the nearest so far.
local function Pick(c, v, best, d)
    local dc = math.abs(c - v)
    if dc < d then return c, dc end
    return best, d
end

dragger:SetScript("OnUpdate", function()
    local f = dragged
    local s = f:GetEffectiveScale()
    local cx, cy = GetCursorPosition()
    local left, top = cx + grabX, cy + grabY -- where the mouse puts it, in screen pixels like the rectangles
    if not IsShiftKeyDown() then
        local w, h, gap, reach = f:GetWidth() * s, f:GetHeight() * s, GAP * s, SNAP * s
        local x, dx, y, dy = left, reach, top, reach
        for _, r in ipairs(targets) do
            -- A window's sides count while the panel is level with it, its top and bottom while it is above or below.
            if top > r[2] - gap - reach and top - h < r[4] + gap + reach then
                x, dx = Pick(r[3] + gap, left, x, dx) -- right of it
                x, dx = Pick(r[1] - gap - w, left, x, dx) -- left of it
                x, dx = Pick(r[1], left, x, dx) -- left edges in line
                x, dx = Pick(r[3] - w, left, x, dx) -- right edges in line
            end
            if left < r[3] + gap + reach and left + w > r[1] - gap - reach then
                y, dy = Pick(r[2] - gap, top, y, dy) -- below it
                y, dy = Pick(r[4] + gap + h, top, y, dy) -- above it
                y, dy = Pick(r[4], top, y, dy) -- tops in line
                y, dy = Pick(r[2] + h, top, y, dy) -- bottoms in line
            end
        end
        local screenTop = UIParent:GetTop() * UIParent:GetEffectiveScale()
        x, dx = Pick(0, left, x, dx)
        x = Pick(ScreenRight() - w, left, x, dx)
        y, dy = Pick(screenTop, top, y, dy)
        y = Pick(h, top, y, dy)
        left, top = x, y
    end
    f:ClearAllPoints()
    f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left / s, top / s)
end)

-- Ends the drag; returns the windows the panel could snap to.
local function StopDrag()
    local rects = targets
    dragged, targets = nil, nil
    dragger:Hide()
    return rects
end

-- key names the panel in the saved pin positions.
function UI:MakeSidePanelDraggable(f, key)
    f.fpPanelKey = key
    panels[key] = f
    f:SetFrameLevel(UI.WINDOW_LEVEL)
    f:HookScript("OnHide", function(s)
        if dragged == s then StopDrag() end
        s.dockSeq, s.dockX, s.floating, s.fpOpenedBy, s.followHost = nil, nil, nil, nil, nil
        UI:RefreshFooterSelection()
        ScheduleReflow()
    end)
    f:HookScript("OnShow", function() UI:RefreshFooterSelection() end)
    f:SetScript("OnDragStart", function(s)
        s.floating, s.dockX, s.followHost = true, nil, nil
        s:SetHeight(s.fpBaseHeight) -- a panel dragged away from the dock gets its full height back
        SetOverMain(s, false)
        local scale = s:GetEffectiveScale()
        local cx, cy = GetCursorPosition()
        dragged, grabX, grabY, targets = s, s:GetLeft() * scale - cx, s:GetTop() * scale - cy, SnapTargets(s)
        dragger:Show()
    end)
    f:SetScript("OnDragStop", function(s)
        if dragged ~= s then return end
        local rects = StopDrag()
        if FP.db.sidePanels[key] then SavePin(s) else Follow(s, rects) end
    end)
end

function UI:AddPinButton(f, closeButton)
    local b = self:Button(f, "", 20, 20, function()
        local pins = FP.db.sidePanels
        if pins[f.fpPanelKey] then
            pins[f.fpPanelKey] = nil
            UI:ReflowSidePanels()
        else
            SavePin(f)
            f.fpOpenedBy = nil -- pinned: kept open when the window that opened it closes
        end
        RefreshPin(f)
    end)
    b:SetPoint("RIGHT", closeButton, "LEFT", -4, 0)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetPoint("TOPLEFT", 0, 0)
    b.icon:SetPoint("BOTTOMRIGHT", 0, 0)
    self:Tooltip(b, function(tip)
        tip:AddLine(FP.db.sidePanels[f.fpPanelKey] and L["Unpin (Dock to Main Window)"] or L["Pin Position"], 1, 1, 1)
    end, "ANCHOR_BOTTOM")
    f.pinBtn = b
    RefreshPin(f)
    return b
end

---------------------------------------------------------------------------
-- Building, opening and closing a side panel
---------------------------------------------------------------------------
-- The window every side panel starts from: named so Escape closes it, skinned, draggable and pinnable under o.key,
-- with its title and its close and pin buttons. Returns the frame and the close button.
-- o: name, key, title, width, height, onShow(f), onHide(f), openSound, closeSound (default: the quest log's).
function UI:CreateSidePanel(o)
    local f = CreateFrame("Frame", o.name, UIParent, "BackdropTemplate")
    f:Hide() -- frames start shown, which would skip OnShow and leave unpopulated rows visible
    f:SetSize(o.width, o.height)
    f:SetScale(UI.Opt("scale")) -- the main window's (UI:ScaleSidePanels follows its changes)
    f.fpStaysWith = o.staysWith -- see UI:CloseSidePanels
    f.fpBaseHeight = o.height -- docked panels can be shorter (DockLayout); pinned and dragged ones get this back
    f:SetFrameStrata("MEDIUM")
    f:SetToplevel(true)
    f:SetMovable(true)
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    self:Skin(f, "window")
    tinsert(UISpecialFrames, o.name)
    local openSound = o.openSound or SOUNDKIT.IG_QUEST_LIST_OPEN
    local closeSound = o.closeSound or SOUNDKIT.IG_QUEST_LIST_CLOSE
    f:SetScript("OnShow", function(s)
        PlaySound(openSound)
        if o.onShow then o.onShow(s) end
    end)
    f:SetScript("OnHide", function(s)
        PlaySound(closeSound)
        if o.onHide then o.onHide(s) end
    end)
    -- After the scripts are set: it hooks OnShow and OnHide, and setting a script later would drop those hooks.
    self:MakeSidePanelDraggable(f, o.key)

    local title = self:Text(f, 2)
    title:SetPoint("LEFT", f, "TOPLEFT", 12, -UI.TITLE_H / 2)
    title:SetText(o.title)
    title:SetTextColor(1, 0.82, 0)
    f.titleText = title -- for a window that changes its title (the Transfer Planner's Manual Transfers view)
    local close = self:Button(f, "X", 22, 20, function() f:Hide() end)
    close:SetPoint("RIGHT", f, "TOPRIGHT", -6, -UI.TITLE_H / 2)
    local pin = self:AddPinButton(f, close)
    self:WindowChrome(f, title, close, { pin }) -- under the game's art they sit as on the game's own windows
    return f, close
end

-- A side panel's scrolling list: up to o.rows rows of o.rowH from o.top below the window's top edge, the list ending
-- o.bottom above its bottom edge, with the thin scrollbar and mouse-wheel scrolling. Sets f.scroll and f.rows. A docked
-- panel can be shorter than its own height, so only the rows that fit are used: UI.PanelWindow says how many, and the
-- list redraws when the height changes.
-- o: name (of the scroll frame), top, bottom, rows, rowH, update(), build(row, i) adds a row's own widgets,
--    rowBg (rows get a background texture to show on header rows), tooltip(row) (fills GameTooltip;
--    returning false shows none), onClick(row, button), rightClick (rows also take right clicks).
-- How far a side window's list stops short of the window's right edge, for its scroll bar, and how far in from the
-- left it starts. The game's own bar (the Forever skin) is wider than the library's thin one and sits inside the
-- window frame's border, so it needs more room; and a window whose tabs stand on a box (f.fpBoxed, UI:TabBox)
-- keeps its list and scroll bar inside that box.
function UI.PanelGutter(f)
    if not UI:UsesGameArt() then return UI.BAR_GUTTER end
    return f.fpBoxed and 31 or 26 -- the bar (8 wide) and a clear gap before the rows
end
function UI.PanelLeft(f)
    return UI:UsesGameArt() and f.fpBoxed and 16 or 8
end
-- Marks a side window as boxed; call it before UI:AddPanelList.
function UI.BoxPanel(f)
    f.fpBoxed = true
    f.libBarInset = 16 -- the library's scroll bar, clear of the box's right edge
end

function UI:AddPanelList(f, o)
    local rowH, top = o.rowH, o.top
    local scroll = CreateFrame("ScrollFrame", o.name, f, "FauxScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", UI.PanelLeft(f), -top)
    scroll:SetPoint("BOTTOMRIGHT", -UI.PanelGutter(f), o.bottom)
    scroll:SetScript("OnVerticalScroll", function(s, offset)
        FauxScrollFrame_OnVerticalScroll(s, offset, rowH, o.update)
    end)
    f.scroll = scroll
    self:AttachScrollbar(scroll, scroll.ScrollBar or _G[o.name .. "ScrollBar"], f, { top = top, bottom = o.bottom })

    f.rows = {}
    for i = 1, o.rows do
        local row = CreateFrame("Button", nil, f)
        -- Above the scroll frame, which lies over the rows while the list is long enough to scroll: where it takes
        -- the mouse (the Transfer Planner's, for items dropped on it), the rows got no highlight, tooltip or click.
        row:SetFrameLevel(scroll:GetFrameLevel() + 1)
        row:SetHeight(rowH)
        row:SetPoint("TOPLEFT", f, "TOPLEFT", UI.PanelLeft(f), -top - (i - 1) * rowH)
        row:SetPoint("TOPRIGHT", f, "TOPRIGHT", -UI.PanelGutter(f), -top - (i - 1) * rowH)
        if o.rowBg then
            row.bg = row:CreateTexture(nil, "BACKGROUND")
            row.bg:SetAllPoints()
            row.bg:SetColorTexture(1, 1, 1, 0.07)
        end
        row.hl = row:CreateTexture(nil, "HIGHLIGHT")
        row.hl:SetAllPoints()
        row.hl:SetColorTexture(1, 1, 1, 0.08)
        if o.tooltip then
            row:SetScript("OnEnter", function(s)
                GameTooltip:SetOwner(s, "ANCHOR_RIGHT")
                if o.tooltip(s) == false then GameTooltip:Hide() return end
                GameTooltip:Show()
            end)
            row:SetScript("OnLeave", function() GameTooltip:Hide() end)
        end
        if o.rightClick then row:RegisterForClicks("LeftButtonUp", "RightButtonUp") end
        if o.onClick then row:SetScript("OnClick", o.onClick) end
        o.build(row, i)
        f.rows[i] = row
    end
    f:EnableMouseWheel(true)
    f:SetScript("OnMouseWheel", function(_, delta)
        scroll.barScrollTo(scroll:GetVerticalScroll() - delta * rowH * 3)
    end)
    f.fpListBottom = o.bottom
    f.fpListFit = function()
        f.fpVisibleRows = math.max(1, math.min(o.rows, math.floor((f:GetHeight() - top - f.fpListBottom) / rowH)))
    end
    f.fpListFit()
    -- The gutter follows the skin: rows and the scroll frame are set against it again when the skin changes.
    UI:OnSkinChanged(function()
        local left, gutter = UI.PanelLeft(f), UI.PanelGutter(f)
        scroll:SetPoint("TOPLEFT", left, -top)
        scroll:SetPoint("BOTTOMRIGHT", -gutter, f.fpListBottom)
        for i, row in ipairs(f.rows) do
            row:SetPoint("TOPLEFT", f, "TOPLEFT", left, -top - (i - 1) * rowH)
            row:SetPoint("TOPRIGHT", f, "TOPRIGHT", -gutter, -top - (i - 1) * rowH)
        end
    end)
    f:HookScript("OnSizeChanged", function(s)
        local before = s.fpVisibleRows
        s.fpListFit()
        if s.fpVisibleRows ~= before and s:IsShown() then o.update() end
    end)
end

-- Moves the bottom edge of side panel `f`'s list (UI:AddPanelList) to `bottom` above the window's bottom, for a window
-- whose controls under the list change. The caller redraws the list.
function UI.SetPanelListBottom(f, bottom)
    f.fpListBottom = bottom
    f.scroll:SetPoint("BOTTOMRIGHT", -UI.PanelGutter(f), bottom)
    f.scroll.barSetBottom(bottom)
    f.fpListFit()
end

-- Sets side panel `f`'s list up for `count` entries of `rowH` each, at the start of its redraw. Returns how many rows
-- show (fewer than it has while the panel is docked shorter) and how many entries are scrolled past: row i shows
-- entry offset + i.
function UI.PanelWindow(f, count, rowH)
    local shown = f.fpVisibleRows
    FauxScrollFrame_Update(f.scroll, count, shown, rowH)
    f.scroll.barSetRange(math.max(0, count - shown) * rowH)
    return shown, FauxScrollFrame_GetOffset(f.scroll)
end

-- Shows a side panel (a table with a frame and Create), building its window on first use.
function UI:ShowSidePanel(panel)
    if not panel.frame then panel:Create() end
    if not panel.frame:IsShown() then
        self:PlaceSidePanel(panel.frame)
        panel.frame:Show()
    end
end

-- A panel opened because a game window opened (the Transfer Planner at a mailbox or bank) closes with that window.
-- `reason` names it ("mail", "bank", "ah"). A panel that was already open is left alone and isn't tied to it; pinning it, or
-- closing it, unties it.
function UI:OpenSidePanelFor(panel, reason)
    if panel.frame and panel.frame:IsShown() then return end
    panel:Open()
    panel.frame.fpOpenedBy = reason
end

function UI:CloseSidePanelsOpenedBy(reason)
    for _, p in pairs(panels) do
        if p.fpOpenedBy == reason and p:IsShown() and not UI.CombatBlocked(p) then p:Hide() end
    end
end

-- The game windows themselves say when they close: on WoW: Forever MAIL_CLOSED doesn't reliably arrive (seen
-- 2026-11-13: a planner opened by the mailbox stayed open). So their OnShow and OnHide re-dock the panels, and OnHide
-- closes what they opened. The events stay as well; doing either twice changes nothing. A bag addon's bank window is
-- hooked once it exists (EllesmereUI creates its own at load).
local function WatchGameWindow(frame, reason)
    if not frame or frame.fpWatched then return end
    frame.fpWatched = true
    -- The Transfer Planner's Withdraw and Collect buttons follow the bank and the mailbox; nothing follows the auction house.
    local changed = reason == "mail" and "sends" or reason == "bank" and "inventory" or nil
    frame:HookScript("OnShow", function()
        UI.ScheduleSidePanelReflow()
        if changed then FP:Changed(changed) end
    end)
    frame:HookScript("OnHide", function()
        UI:CloseSidePanelsOpenedBy(reason)
        UI.ScheduleSidePanelReflow()
        if changed then FP:Changed(changed) end
    end)
end
UI.WatchGameWindow = WatchGameWindow

FP:RegisterEvent("PLAYER_LOGIN", function()
    WatchGameWindow(_G.MailFrame, "mail")
    WatchGameWindow(_G.BankFrame, "bank")
    WatchGameWindow(_G.EUI_BankFrame, "bank")
end)

-- Every side panel's Toggle: Panel.Toggle = UI.ToggleSidePanel.
function UI.ToggleSidePanel(panel)
    if panel.frame and panel.frame:IsShown() then panel.frame:Hide() else panel:Open() end
end

---------------------------------------------------------------------------
-- Window buttons
---------------------------------------------------------------------------
-- The same row in the crafting queue, transfer planner and shopping list: a button for each of the three, lit while
-- its window is open, each opening or closing its window like the footer cells do (the window it sits in included).
local NAV = { { "queue", "Crafting Queue" }, { "transfer", "Transfer Planner" }, { "shop", "Shopping List" } }
local NAV_GAP = 6
local navRows = {}

local function NavPanel(key) return key == "queue" and FP.Queue or key == "transfer" and FP.Transfer or FP.Shop end

-- Lights each button whose window is open; run whenever a side panel opens or closes (UI:RefreshFooterSelection).
function UI:SyncWindowButtons()
    for _, row in ipairs(navRows) do
        for _, b in ipairs(row) do
            local panel = NavPanel(b.key)
            UI.SetSelected(b, panel.frame ~= nil and panel.frame:IsShown())
        end
    end
end

-- Adds the row to side panel `f`, `y` above its bottom edge, the three buttons sharing its width.
function UI:AddWindowButtons(f, y)
    local row, w = {}, (f:GetWidth() - 28 - 2 * NAV_GAP) / 3
    for i, n in ipairs(NAV) do
        local key = n[1]
        local b = self:Button(f, L[n[2]], w, 24, function() NavPanel(key):Toggle() end)
        b.key = key
        b:SetPoint("BOTTOMLEFT", 14 + (i - 1) * (w + NAV_GAP), y)
        row[i] = b
    end
    navRows[#navRows + 1] = row
    self:SyncWindowButtons()
    return row
end
