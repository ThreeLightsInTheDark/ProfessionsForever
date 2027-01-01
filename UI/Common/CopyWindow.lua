local _, FP = ...
local L = FP.L
local UI = FP.UI

-- A window with text to copy out of the game: the text comes selected, ready for Ctrl+C. One window for every
-- text (the Shopping List's export, the recorded data's).
local frame

local function Create()
    local f = CreateFrame("Frame", "ProfessionsForeverExportFrame", UIParent, "BackdropTemplate")
    f:SetSize(360, 300)
    f:SetPoint("CENTER")
    f:SetFrameStrata("FULLSCREEN")
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    UI:Skin(f, "window")
    tinsert(UISpecialFrames, "ProfessionsForeverExportFrame")
    f.title = UI:Text(f, 2)
    f.title:SetPoint("TOPLEFT", 12, -10)
    local sf = CreateFrame("ScrollFrame", "ProfessionsForeverExportScroll", f, "UIPanelScrollFrameTemplate")
    sf:SetPoint("TOPLEFT", 12, -34)
    sf:SetPoint("BOTTOMRIGHT", -32, 40)
    local scrollBar = sf.ScrollBar or _G["ProfessionsForeverExportScrollScrollBar"]
    local eb = CreateFrame("EditBox", nil, sf)
    eb:SetMultiLine(true)
    eb:SetAutoFocus(false)
    eb:SetFontObject(ChatFontNormal)
    eb:SetWidth(300)
    eb:SetScript("OnEscapePressed", function() f:Hide() end)
    -- A locked text is put back when a key changes it: one stray letter would replace the whole selection.
    eb:SetScript("OnTextChanged", function(s, user)
        if user and f.locked then
            s:SetText(f.locked)
            s:HighlightText()
        end
    end)
    sf:SetScrollChild(eb)
    sf:HookScript("OnSizeChanged", function(_, w) eb:SetWidth(w) end)
    UI:AttachScrollbar(sf, scrollBar, f, { top = 34, bottom = 40 }, eb)
    sf:SetPoint("BOTTOMRIGHT", -16, 40) -- the thin bar needs no gutter
    f.edit = eb
    local close = UI:Button(f, L["Close"], 80, 20, function() f:Hide() end)
    close:SetPoint("BOTTOM", 0, 10)
    return f
end

-- Shows `text` under `title`, selected. With `locked` the text can't be typed over (a string that must arrive whole).
function UI:ShowCopy(title, text, locked)
    frame = frame or Create()
    local f = frame
    f.locked = nil
    f.title:SetText(title)
    f.edit:SetText(text)
    f.locked = locked and text or nil
    f:Show()
    f.edit:SetFocus()
    f.edit:HighlightText()
end
