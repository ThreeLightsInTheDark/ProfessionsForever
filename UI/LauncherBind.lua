local _, FP = ...
local L = FP.L
local UI = FP.UI
local Launcher = FP.Launcher -- UI/Launcher.lua

---------------------------------------------------------------------------
-- Bind mode (/pf bind, or Options, Quick Buttons): hover a quick button and press a key, mouse button or controller
-- button to bind it to that button's key binding, in its first slot. Right-click a button to unbind it, Escape to
-- finish. A tinted overlay on each button takes the mouse meanwhile, so clicks bind or unbind rather than click, and
-- the bar comes to the front, above the options window. Keys pressed while not over a button go to the game.
---------------------------------------------------------------------------
local bindCapture -- the frame that takes the key presses while bind mode is on
local hovered -- the button under the mouse in bind mode

-- What the hovered button is bound to, and how to change it.
local function BindTooltip(overlay)
    local b = overlay:GetParent()
    GameTooltip:SetOwner(overlay, "ANCHOR_TOP")
    GameTooltip:AddLine(b.prof and b.prof.name or L[b.item.label], 1, 1, 1)
    local keys = { GetBindingKey(b.action) }
    for i, key in ipairs(keys) do keys[i] = GetBindingText(key) end
    GameTooltip:AddLine(#keys > 0 and table.concat(keys, ", ") or L["Not Bound"], 1, 0.82, 0)
    UI.AddHint(GameTooltip, L["Press a key to bind it. Right-click to unbind. Escape to finish."], true)
    GameTooltip:Show()
end

local function Bind(key)
    UI.BindKey(hovered.action, 1, key)
    BindTooltip(hovered.bindOverlay)
end

local function CreateBindCapture()
    bindCapture = CreateFrame("Frame", nil, UIParent)
    bindCapture:Hide()
    bindCapture:SetScript("OnKeyDown", function(f, key)
        if key == "ESCAPE" then
            f:SetPropagateKeyboardInput(false)
            return Launcher:StopBindMode()
        end
        f:SetPropagateKeyboardInput(hovered == nil)
        if hovered and not UI.MODIFIER_KEYS[key] then Bind(UI.KeyWithModifiers(key)) end
    end)
    bindCapture:SetScript("OnGamePadButtonDown", function(f, key)
        f:SetPropagateGamePadInput(hovered == nil)
        if hovered then Bind(key) end
    end)
end

local function CreateBindOverlay(b)
    local o = CreateFrame("Button", nil, b)
    o:SetAllPoints()
    o:SetFrameLevel(b:GetFrameLevel() + 5)
    o:RegisterForClicks("AnyUp")
    o.tint = o:CreateTexture(nil, "OVERLAY") -- the accent color, set as bind mode starts
    o.tint:SetAllPoints()
    local hl = o:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(1, 1, 1, 0.25)
    o:SetScript("OnEnter", function(s)
        hovered = b
        BindTooltip(s)
    end)
    o:SetScript("OnLeave", function()
        hovered = nil
        GameTooltip:Hide()
    end)
    o:SetScript("OnClick", function(s, btn)
        if btn == "RightButton" then
            UI.UnbindKey(b.action)
            BindTooltip(s)
        elseif UI.MOUSE_KEYS[btn] then
            Bind(UI.MOUSE_KEYS[btn])
        end
    end)
    o:Hide()
    b.bindOverlay = o
end

function Launcher:StartBindMode()
    if InCombatLockdown() then return FP:Print(L["Cannot do that in combat."]) end
    if not (self.bar and self.bar:IsShown()) then return FP:Print(L["Turn on Show Quick Buttons first."]) end
    if self.binding then return end
    if not bindCapture then CreateBindCapture() end
    self.binding = true
    local accent = UI:GetAccent()
    for _, list in ipairs({ self.buttons, self.profButtons }) do
        for _, b in ipairs(list) do
            if not b.bindOverlay then CreateBindOverlay(b) end
            b.bindOverlay.tint:SetColorTexture(accent[1], accent[2], accent[3], 0.3)
            b.bindOverlay:Show()
        end
    end
    self.bar:SetFrameStrata("FULLSCREEN_DIALOG")
    bindCapture:Show()
    bindCapture:EnableKeyboard(true)
    bindCapture:EnableGamePadButton(true)
    FP:Print(L["Hover a quick button and press a key to bind it. Right-click a button to unbind it. Escape to finish."])
end

function Launcher:StopBindMode()
    if not self.binding then return end
    self.binding = false
    hovered = nil
    bindCapture:Hide()
    for _, list in ipairs({ self.buttons, self.profButtons }) do
        for _, b in ipairs(list) do b.bindOverlay:Hide() end
    end
    self.bar:SetFrameStrata("MEDIUM")
    GameTooltip:Hide()
    FP:Print(L["Key binding finished."])
end

function Launcher:ToggleBindMode()
    if self.binding then self:StopBindMode() else self:StartBindMode() end
end
