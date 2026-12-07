local _, FP = ...
local UI = FP.UI

---------------------------------------------------------------------------
-- The client's animated skill bar fill, drawn inside the addon's own flat bar in place of its plain color (Options,
-- Appearance, Theme, Animated Skill Bars). A fill is an animation sheet two frames wide, one per profession. It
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
