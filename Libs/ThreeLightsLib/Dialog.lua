--[[
ThreeLightsLib: the confirmation and the text prompt (UI:Confirm, UI:Prompt). One frame, shown for either.
]]
local _, ns = ...
local L = ns.LibHost.L
local UI = ns.UI

---------------------------------------------------------------------------
-- Dialogs: a confirmation and a text prompt, as our own frames.
---------------------------------------------------------------------------
local dialog

local DIALOG_W, DIALOG_PAD = 400, 16
local ROW_H, ROW_SUB_H, ROW_ICON, ROW_CHECK, ROW_GAP = 24, 14, 20, 24, 8

local FillRows

-- Ticks or unticks a row with a check box, lets the host follow (opts.onCheck, which may change the rows' texts),
-- and draws the rows again.
local function Toggle(row)
    local r, opts = row.data, dialog.opts
    if r.checked == nil then return end
    r.checked = not r.checked
    if opts.onCheck then opts.onCheck(opts.rows) end
    FillRows()
end

-- A row of a confirmation's list (opts.rows): a check box, an icon, a text beside it with a smaller one under it,
-- and a text at the right.
local function Row(i)
    local row = dialog.rows[i]
    if row then return row end
    row = CreateFrame("Frame", nil, dialog)
    row:SetWidth(DIALOG_W - 2 * DIALOG_PAD)
    row:EnableMouse(true)
    row:SetScript("OnMouseUp", Toggle)
    row.band = row:CreateTexture(nil, "BACKGROUND")
    row.band:SetAllPoints()
    row.band:SetColorTexture(1, 1, 1, 0.04)
    row.rule = row:CreateTexture(nil, "ARTWORK")
    row.rule:SetColorTexture(1, 1, 1, 0.12)
    row.rule:SetHeight(1)
    row.rule:SetPoint("TOPLEFT")
    row.rule:SetPoint("TOPRIGHT")
    row.check = UI:CheckBox(row)
    row.check:SetSize(ROW_CHECK, ROW_CHECK)
    row.check:SetPoint("TOPLEFT", 0, 0)
    row.check:SetScript("OnClick", function() Toggle(row) end)
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(ROW_ICON, ROW_ICON)
    row.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    row.right = UI:Text(row, "normal", "RIGHT")
    row.right:SetPoint("TOPRIGHT", -6, 0)
    row.right:SetHeight(ROW_H)
    row.text = UI:Text(row, "normal")
    row.text:SetWordWrap(false)
    row.text:SetHeight(ROW_H)
    row.sub = UI:Text(row, "small")
    row.sub:SetWordWrap(false)
    row.sub:SetTextColor(0.7, 0.7, 0.7)
    row.sub:SetPoint("TOPLEFT", row.text, "BOTTOMLEFT", 0, 4)
    row.sub:SetPoint("RIGHT", -6, 0)
    UI:Tooltip(row, function(tip)
        if not row.data.tip then return false end
        row.data.tip(tip)
    end)
    dialog.rows[i] = row
    return row
end

-- Draws the confirmation's rows and footer under its text and sizes the dialog to them. A row not ticked is dimmed,
-- and with check boxes and none ticked there is nothing to say yes to.
FillRows = function()
    local opts = dialog.opts
    local rows = opts.rows or {}
    local textH = math.ceil(dialog.text:GetStringHeight())
    local y, checks, ticked = #rows > 0 and ROW_GAP or 0, false, false
    for i, r in ipairs(rows) do
        local row = Row(i)
        local h = ROW_H + (r.sub and ROW_SUB_H or 0)
        local x = r.checked ~= nil and ROW_CHECK + 8 or 4
        row.data = r
        row:SetHeight(h)
        row:SetPoint("TOPLEFT", dialog.text, "BOTTOMLEFT", 0, -y)
        row.band:SetShown(not r.rule and i % 2 == 1)
        row.rule:SetShown(r.rule or false)
        row.check:SetShown(r.checked ~= nil)
        row.check:SetChecked(r.checked or false)
        row.icon:SetShown(r.icon ~= nil)
        row.icon:SetTexture(r.icon)
        row.icon:SetPoint("TOPLEFT", x, -(ROW_H - ROW_ICON) / 2)
        row.icon:SetDesaturated(r.checked == false)
        row.right:SetText(r.right or "")
        row.text:ClearAllPoints()
        row.text:SetPoint("TOPLEFT", r.icon and x + ROW_ICON + 8 or 6, 0)
        row.text:SetPoint("RIGHT", row.right, "LEFT", -8, 0)
        row.text:SetText(r.text)
        row.sub:SetText(r.sub or "")
        row:SetAlpha(r.checked == false and 0.45 or 1)
        row:Show()
        y = y + h
        if r.checked ~= nil then checks, ticked = true, ticked or r.checked end
    end
    for i = #rows + 1, #dialog.rows do dialog.rows[i]:Hide() end
    dialog.footer:SetShown(opts.footer ~= nil)
    if opts.footer then
        dialog.footer:SetText(opts.footer)
        dialog.footer:SetPoint("TOPLEFT", dialog.text, "BOTTOMLEFT", 0, -y - ROW_GAP)
        y = y + ROW_GAP + math.ceil(dialog.footer:GetStringHeight())
    end
    dialog.ok:SetActive(ticked or not checks)
    dialog:SetHeight(46 + textH + y + (dialog.edit:IsShown() and 32 or 0) + 16 + 24 + 14)
end

local function MakeDialog()
    dialog = CreateFrame("Frame", ns.LibHost.name .. "Dialog", UIParent, "BackdropTemplate")
    dialog:SetSize(DIALOG_W, 160)
    dialog:SetPoint("CENTER", 0, 120)
    UI:Layer(dialog, "popup")
    dialog:EnableMouse(true)
    UI:Skin(dialog, "window", true)
    UI:Shadow(dialog)
    UI:RegisterDialog(dialog)
    -- Title bar: what the dialog is for, a rule, and a close button.
    dialog.title = UI:Text(dialog, "title")
    dialog.title:SetWordWrap(false)
    dialog.title:SetPoint("TOPLEFT", 12, -10)
    dialog.title:SetPoint("RIGHT", -40, 0)
    UI:TitleBar(dialog, dialog.title)
    local rule = dialog:CreateTexture(nil, "ARTWORK")
    rule:SetColorTexture(1, 1, 1, 0.12)
    rule:SetHeight(1)
    rule:SetPoint("TOPLEFT", 8, -34)
    rule:SetPoint("TOPRIGHT", -8, -34)
    -- Body: the message or question, then the answer box when there is one.
    dialog.text = UI:Text(dialog, "normal")
    dialog.text:SetPoint("TOPLEFT", DIALOG_PAD, -46)
    dialog.text:SetWidth(DIALOG_W - 2 * DIALOG_PAD)
    dialog.text:SetWordWrap(true)
    dialog.edit = UI:Edit(dialog, DIALOG_W - 2 * DIALOG_PAD, 22, { onEnter = function() dialog.ok:Click() end })
    dialog.edit:SetPoint("TOPLEFT", dialog.text, "BOTTOMLEFT", 0, -10)
    dialog.rows = {}
    dialog.footer = UI:Text(dialog, "normal")
    dialog.footer:SetWidth(DIALOG_W - 2 * DIALOG_PAD)
    dialog.footer:SetWordWrap(true)
    dialog.ok = UI:Button(dialog, L["OK"], 110, 24, function()
        local fn, text = dialog.onOk, dialog.edit:GetText()
        dialog:Hide()
        if fn then fn(text) end
    end)
    dialog.ok:SetPoint("BOTTOMRIGHT", dialog, "BOTTOM", -6, 14)
    dialog.cancel = UI:Button(dialog, L["Cancel"], 110, 24, function() dialog:Hide() end)
    dialog.cancel:SetPoint("BOTTOMLEFT", dialog, "BOTTOM", 6, 14)
    -- Prompts that pass opts.suggest get suggestions; picking one answers the prompt.
    dialog.suggestions = UI:Suggest(dialog.edit, function(text) return dialog.suggest and dialog.suggest(text) end,
        function(m)
            dialog.edit:SetText(m.value)
            dialog.ok:Click()
        end)
    tinsert(UISpecialFrames, ns.LibHost.name .. "Dialog")
end

-- Fills the title and body and sizes the dialog to them. opts: a confirmation's rows, footer and key (UI:Confirm).
local function Open(title, text, withEdit, opts)
    if not dialog then MakeDialog() end
    dialog.title:SetText(title)
    dialog.text:SetText(text)
    dialog.edit:SetShown(withEdit)
    dialog.suggest = nil
    dialog.suggestions:Hide()
    dialog.opts = opts or {}
    FillRows()
end

-- A yes/no question. title names the action ("Delete Team"); text asks it in full.
-- opts: rows (a list under the text: { { icon, text, sub (a smaller text under it), right, rule (a line above it, as
--   before a total), tip (function(tip) filling the row's tooltip), checked (true or false gives the row a check box;
--   the row's `checked` follows it) } }), onCheck (function(rows) after a box is clicked, to change the rows' texts),
--   footer (a text under the rows), key (a name to close it by: UI:CloseConfirm)
-- With check boxes, OK is off while none is ticked.
function UI:Confirm(title, text, onYes, opts)
    Open(title, text, false, opts)
    dialog.onOk = function() onYes() end
    dialog:Show()
end

-- Closes the confirmation opened with opts.key = `key`, if it is the one showing: for a question about something
-- that has gone away (a vendor walked away from).
function UI:CloseConfirm(key)
    if dialog and dialog:IsShown() and dialog.opts.key == key then dialog:Hide() end
end

-- A question with a typed answer. title names the action; text says what to enter.
-- opts: numeric, suggest (function(text) -> { { label, value } } shown under the box as you type)
function UI:Prompt(title, text, default, onOk, opts)
    Open(title, text, true)
    dialog.edit:SetNumeric(opts and opts.numeric or false)
    dialog.edit:SetText(default or "")
    dialog.suggest = opts and opts.suggest
    dialog.onOk = function(value)
        if value and strtrim(value) ~= "" then onOk(strtrim(value)) end
    end
    dialog:Show()
    dialog.edit:SetFocus()
    dialog.edit:HighlightText()
end
