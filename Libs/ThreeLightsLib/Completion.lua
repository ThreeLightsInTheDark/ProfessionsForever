--[[
ThreeLightsLib: completion for a text box (UI:AttachCompletion): a list of matches and gray text that finishes the
first one, accepted with Tab. Taken from ProfessionsForever.

Unlike UI:Suggest, Enter is left to the box's own script: the caller asks :Selected() for a row picked with the arrow
keys and otherwise uses what was typed.
]]
local _, ns = ...
local UI = ns.UI

local MAX_ROWS, ROW_H = 12, 20
local MAX_W = 420 -- the list grows past the box's width for a long name, up to this

-- Suggestions for edit box eb: a drop list of matches, as wide as its longest name needs and no narrower than the
-- box, and gray text completing the first one. More matches than MAX_ROWS scroll, with the wheel, the bar or the
-- arrow keys. Tab or a click
-- accepts; Up/Down pick a row. getMatches(text) returns the full names to offer, best first. The caller decides
-- when to call :Update() (so it can wait out typing) and :Clear() on every text change. up: the list opens above.
-- :Selected() is the row picked with the arrow keys, for a caller that handles Enter itself. With onPick, a click
-- on a row calls it with the name instead of filling the box. label(name), optional, gives a row's text (a name in
-- its item quality's color, say); the box and the gray text always take the plain name.
function UI:AttachCompletion(eb, getMatches, up, onPick, label)
    -- Its own frame, so skin addons restyling the edit box's regions can't hide the gray text.
    local holder = CreateFrame("Frame", nil, eb)
    holder:SetAllPoints(eb)
    holder:SetFrameLevel(eb:GetFrameLevel() + 1)
    local ghost = holder:CreateFontString(nil, "OVERLAY")
    ghost:SetTextColor(0.5, 0.5, 0.5)
    ghost:SetWordWrap(false)

    local g = {}
    local names, sel, accepted, list = {}, 0, nil, nil
    local offset = 0 -- how many names are scrolled off above the first row

    local function HideList()
        names, sel, offset = {}, 0, 0
        if list then list:Hide() end
    end

    local function DrawRows()
        local accent = UI:GetAccent()
        -- More names than rows: the rows make room for the bar, which shows where the list is scrolled to.
        local over = #names > MAX_ROWS
        local right = over and -(UI:BarGutter() + 1) or -2
        list.bar:Update(offset, #names, MAX_ROWS)
        list.bar.track:SetShown(over)
        for i, row in ipairs(list.rows) do
            local name = names[offset + i]
            row:SetPoint("TOPRIGHT", right, -2 - (i - 1) * ROW_H)
            row:SetShown(name ~= nil)
            row.text:SetText(name and (label and label(name) or name) or "")
            row.sel:SetColorTexture(accent[1], accent[2], accent[3], offset + i == sel and 0.35 or 0)
        end
    end

    local function ScrollTo(new)
        offset = math.max(0, math.min(#names - MAX_ROWS, new))
        DrawRows()
    end

    local function Accept(name)
        accepted = name
        eb:SetText(name)
        eb:SetCursorPosition(strlenutf8(name))
        ghost:Hide()
        HideList()
    end

    local function BuildList()
        list = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
        list:SetFrameStrata(UI.STRATA.popup)
        list:SetClampedToScreen(true) -- it can be wider than the box it hangs from
        list:EnableMouse(true)
        list:EnableMouseWheel(true)
        list:SetScript("OnMouseWheel", function(_, delta) ScrollTo(offset - delta * 3) end)
        UI:Skin(list, "button", true) -- solid: it opens over the controls and rows below the box
        list.bar = UI:RowScrollbar(list, ScrollTo, { top = 4, bottom = 4 })
        list.measure = UI:Text(list, 0) -- never shown: how wide a name is
        list.measure:Hide()
        list.rows = {}
        for i = 1, MAX_ROWS do
            local row = CreateFrame("Button", nil, list)
            row:SetHeight(ROW_H)
            row:SetPoint("TOPLEFT", 2, -2 - (i - 1) * ROW_H)
            row:SetPoint("TOPRIGHT", -2, -2 - (i - 1) * ROW_H)
            row.sel = row:CreateTexture(nil, "BACKGROUND")
            row.sel:SetAllPoints()
            row.hl = row:CreateTexture(nil, "HIGHLIGHT")
            row.hl:SetAllPoints()
            row.hl:SetColorTexture(1, 1, 1, 0.1)
            row.text = UI:Text(row, 0)
            row.text:SetPoint("LEFT", 6, 0)
            row.text:SetPoint("RIGHT", -6, 0)
            row.text:SetWordWrap(false)
            -- On press, before the click could take the keyboard focus from the box.
            row:SetScript("OnMouseDown", function()
                local name = names[offset + i]
                if not name then return end
                if onPick then
                    ghost:Hide()
                    HideList()
                    onPick(name)
                else
                    Accept(name)
                end
            end)
            list.rows[i] = row
        end
    end

    local function ShowList()
        if not list then BuildList() end
        -- The list hangs from UIParent, so it takes the scale of the window the box is in.
        list:SetScale(eb:GetEffectiveScale() / UIParent:GetEffectiveScale())
        local width = 0
        for _, name in ipairs(names) do
            list.measure:SetText(label and label(name) or name)
            width = math.max(width, list.measure:GetUnboundedStringWidth())
        end
        width = width + 14 + (#names > MAX_ROWS and UI:BarGutter() + 1 or 2)
        list:SetSize(math.max(eb:GetWidth(), math.min(width, MAX_W)), 4 + math.min(#names, MAX_ROWS) * ROW_H)
        DrawRows()
        list:ClearAllPoints()
        if up then list:SetPoint("BOTTOMLEFT", eb, "TOPLEFT", 0, 2) else list:SetPoint("TOPLEFT", eb, "BOTTOMLEFT", 0, -2) end
        list:Show()
    end

    local function ShowGhost(text)
        local match = names[1]
        if not match or #match <= #text or strlower(strsub(match, 1, #text)) ~= strlower(text) then return end
        if eb:GetCursorPosition() ~= strlenutf8(text) then return end
        local path, size, flags = eb:GetFont()
        -- Only on a change: a skin addon may react to every font set by re-styling the edit box.
        if ghost.libPath ~= path or ghost.libSize ~= size then
            ghost.libPath, ghost.libSize = path, size
            if not (path and ghost:SetFont(path, size, flags)) then ghost:SetFont(STANDARD_TEXT_FONT, size or 12, "") end
        end
        ghost:SetText(text)
        local typedWidth = ghost:GetStringWidth()
        ghost:SetText(strsub(match, #text + 1))
        local left, right = eb:GetTextInsets()
        if left + typedWidth + ghost:GetStringWidth() > eb:GetWidth() - right - 4 then return end
        ghost:ClearAllPoints()
        ghost:SetPoint("LEFT", eb, "LEFT", left + typedWidth, 0)
        ghost:Show()
    end

    -- The list stays until the next Update, so it doesn't flicker while typing; only the gray text goes at once.
    function g:Clear()
        ghost:Hide()
        if eb:GetText() ~= accepted then accepted = nil end
    end

    function g:Update()
        ghost:Hide()
        local text = eb:GetText()
        if not eb:HasFocus() or text == accepted then return HideList() end
        local found = getMatches(text)
        names, sel, offset = found, 0, 0
        if #names == 0 then return HideList() end
        ShowList()
        ShowGhost(text)
    end

    function g:Selected() return sel > 0 and names[sel] or nil end

    eb:HookScript("OnEditFocusLost", function()
        ghost:Hide()
        C_Timer.After(0.1, function() if not eb:HasFocus() then HideList() end end)
    end)
    eb:HookScript("OnHide", HideList)
    eb:HookScript("OnArrowPressed", function(_, key)
        if #names == 0 then return end
        if key == "DOWN" then sel = sel >= #names and 1 or sel + 1
        elseif key == "UP" then sel = sel <= 1 and #names or sel - 1
        else return end
        -- The row picked stays in view.
        ScrollTo(sel <= offset and sel - 1 or sel > offset + MAX_ROWS and sel - MAX_ROWS or offset)
    end)
    eb:SetScript("OnTabPressed", function(self)
        -- Fresh unless a row was picked: the shown list can lag a keystroke behind.
        local pick = sel > 0 and names[sel] or getMatches(self:GetText())[1]
        if pick then Accept(pick) end
    end)
    return g
end
