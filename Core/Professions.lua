local _, FP = ...
local L = FP.L

---------------------------------------------------------------------------
-- Blizzard window replacement
---------------------------------------------------------------------------
-- The default frame must stay "shown" (hiding it closes the trade skill, and we need the
-- profession open for recipe data), so it is made transparent and shrunk to a speck, which
-- keeps its invisible buttons from eating clicks. Its strata is dropped below our windows as a second guard.
-- Its parent and anchors are never touched: re-parenting it left it off screen once restored.
local hiddenFrame, hookedFrame, savedScale, savedStrata
local SPECK = 0.001

local function Squash(pf)
    if hiddenFrame ~= pf then return end
    pf:SetAlpha(0)
    pf:SetScale(SPECK)
    pf:SetFrameStrata("BACKGROUND")
end

-- The game adds the window to its gamepad list, and turns its pages, after these scripts: look a frame later.
local function SyncSoon() C_Timer.After(0, function() FP:SyncGamepad() end) end

function FP:SuppressBlizzard()
    if not FP.db.replaceDefault then return end
    local pf = _G.ProfessionsFrame
    if pf and hiddenFrame ~= pf then
        hiddenFrame = pf
        savedScale, savedStrata = pf:GetScale(), pf:GetFrameStrata()
        pf:EnableMouse(false)
        Squash(pf)
        SyncSoon()
        -- Blizzard resets the scale when the window shows and when its panel layout updates.
        if hookedFrame ~= pf then
            hookedFrame = pf
            pf:HookScript("OnShow", Squash)
            pf:HookScript("OnShow", SyncSoon)
            if pf.BookPage then
                pf.BookPage:HookScript("OnShow", SyncSoon)
                pf.BookPage:HookScript("OnHide", SyncSoon)
            end
            hooksecurefunc(pf, "SetScale", function(s, scale)
                if hiddenFrame == s and scale ~= SPECK then s:SetScale(SPECK) end
            end)
        end
    end
end

-- With a gamepad the game moves the focus between the windows it has open, and the invisible one is one of them. While
-- it has the focus its buttons work unseen: with this window put away the pad no longer moved the character, and on a
-- profession's recipes the button for the wheel opened the unseen filter menu, drawn as a bar across the screen (seen
-- 2026-12-26). So the game's list of windows holds it only while this window is open and it shows its overview page,
-- where the pad's close button closes both. Otherwise the list is told that it closed, and it stays open for the
-- profession in it. The list's own FrameHidden and FrameShown are the game's way for addons to do that (they keep
-- taint out); they do nothing for a window that is off the list or on it already, and are refused in combat.
local function GamepadWindows()
    if InCombatLockdown() or not (_G.InputUtil and _G.InputUtil.IsGamepadUIEnabled()) then return end
    return _G.GamepadMode and _G.GamepadMode.FrameControlsManager
end

function FP:SyncGamepad()
    local pf, f = hiddenFrame, self.UI.frame
    local windows = pf and pf:IsShown() and GamepadWindows()
    if not windows then return end
    if f and f:IsShown() and pf.BookPage and pf.BookPage:IsShown() then windows:FrameShown(pf) else windows:FrameHidden(pf) end
end

-- This window was put away. The game's overview page has no profession open that needs it, so it closes.
function FP:ReleaseGamepad()
    local pf = hiddenFrame
    if pf and pf:IsShown() and GamepadWindows() and pf.BookPage and pf.BookPage:IsShown() and not C_TradeSkillUI.IsTradeSkillReady() then
        _G.HideUIPanel(pf)
    else
        self:SyncGamepad()
    end
end

-- Closes the invisible window with this one: the game leaves it open when the profession closes behind its overview page.
function FP:CloseBlizzard()
    if hiddenFrame and hiddenFrame:IsShown() and not InCombatLockdown() then _G.HideUIPanel(hiddenFrame) end
end

function FP:RestoreBlizzard()
    if hiddenFrame then
        local pf = hiddenFrame
        hiddenFrame = nil
        pf:SetScale(savedScale or 1)
        pf:SetFrameStrata(savedStrata or "MEDIUM")
        pf:SetAlpha(1)
        pf:EnableMouse(true)
        -- An open one was laid out at the speck scale, and shown again at the real one its art is stretched across
        -- the screen (seen 2026-12-02). So it is closed: the next time a profession opens it is laid out afresh.
        if pf:IsShown() then C_TradeSkillUI.CloseTradeSkill() end
    end
end

-- True while the window shows a profession that isn't yours to craft from: another player's (a chat link), or one of
-- your other characters' (Alts/AltProfessions.lua). The second value is the owner's name.
function FP:IsReadOnly()
    local viewing = FP.AltProfs.viewing
    if viewing then return true, viewing.owner end
    local linked, name = C_TradeSkillUI.IsTradeSkillLinked()
    return linked and true or false, name
end

function FP:IsOwnProfession()
    return not self:IsReadOnly()
end

-- Whether your own profession `skillLine` is the one open in the game now, with its recipes ready.
function FP:ProfessionOpen(skillLine)
    local base = C_TradeSkillUI.GetBaseProfessionInfo()
    return base ~= nil and base.professionID == skillLine and C_TradeSkillUI.IsTradeSkillReady() and not self:IsReadOnly()
end

---------------------------------------------------------------------------
-- Professions
---------------------------------------------------------------------------
-- Skill lines to look for when GetProfessions() leaves a profession out, and to offer as learnable.
-- The three secondary professions every character can have beside its two primary ones, in the Overview's order.
local SECONDARY_SKILLS = { 185, 356, 129 } -- Cooking, Fishing, First Aid
local PRIMARY_SKILLS = { 171, 164, 333, 202, 182, 773, 755, 165, 186, 393, 197 }
FP.PRIMARY_SKILLS, FP.SECONDARY_SKILLS = PRIMARY_SKILLS, SECONDARY_SKILLS
FP.ENCHANTING = 333 -- the skill line whose spells include Disenchant (Core/Disenchant.lua)
local isSecondary = {}
for _, id in ipairs(SECONDARY_SKILLS) do isSecondary[id] = true end

-- Forever has four ranks, Apprentice to Artisan; each raises a profession's skill cap by 75, up to 300. The names
-- are the game's own (localized) globals, by rank: _G[FP.RANK_GLOBALS[cap / FP.RANK_STEP]].
FP.MAX_SKILL, FP.RANK_STEP = 300, 75
FP.RANK_GLOBALS = { "APPRENTICE", "JOURNEYMAN", "EXPERT", "ARTISAN" }

-- An item's bindType (C_Item.GetItemInfo) when it binds as it is picked up, or is a quest item: neither can be sold.
FP.BIND_PICKUP, FP.BIND_QUEST = 1, 4

-- Every recipe of a profession as spell IDs, in the data's order, from the game data (FP.RecipeLines, a "id,id" text per
-- skill line), read once. Empty for a profession without recipes. Treat the list as read-only.
local lineRecipes = {}
function FP.LineRecipes(skillLine)
    local ids = lineRecipes[skillLine]
    if not ids then
        ids = {}
        for id in (FP.RecipeLines[skillLine] or ""):gmatch("%d+") do ids[#ids + 1] = tonumber(id) end
        lineRecipes[skillLine] = ids
    end
    return ids
end

function FP:IsSecondary(skillLine) return isSecondary[skillLine] == true end

-- The learned professions, built once and kept until a skill line changes (SKILL_LINES_CHANGED, which also fires on
-- every skill up), since many places read it on each refresh. Treat the result as read-only.
local professions, byLine

function FP:ForgetProfessions() professions, byLine = nil, nil end

-- The learned profession with this skill line (an entry of FP:GetProfessions), or nil when the character lacks it.
function FP:Profession(skillLine)
    if not byLine then
        byLine = {}
        for _, p in ipairs(self:GetProfessions()) do byLine[p.skillLine] = p end
    end
    return byLine[skillLine]
end

function FP:GetProfessions()
    if professions then return professions end
    local out, seen = {}, {}
    -- Up to two primary and five secondary profession indices, with gaps.
    local indices = { GetProfessions() }
    for i = 1, 7 do
        local idx = indices[i]
        if idx and idx > 0 then
            local name, icon, rank, maxRank, numSpells, spellOffset, skillLine = GetProfessionInfo(idx)
            if name then
                out[#out + 1] = { name = name, icon = icon, rank = rank, maxRank = maxRank, skillLine = skillLine,
                    numSpells = numSpells, spellOffset = spellOffset }
                seen[name] = true
            end
        end
    end

    -- Add any learned profession (rank > 0) the API above left out. Not while another player's profession is open
    -- from a chat link: the game then answers with their skill (a reload with one open made a character an
    -- enchanter, 2026-12-26), and it stays open through a reload. The call above lists every profession on Forever,
    -- so nothing is missing from the list meanwhile.
    local T = C_TradeSkillUI
    local ids = {}
    if T.IsTradeSkillLinked() then
        professions = out
        return out
    end
    for _, id in ipairs(PRIMARY_SKILLS) do ids[#ids + 1] = id end
    for _, id in ipairs(SECONDARY_SKILLS) do ids[#ids + 1] = id end
    table.sort(ids)
    for _, id in ipairs(ids) do
        local ok, info = pcall(T.GetProfessionInfoBySkillLineID, id)
        local name = ok and info and info.professionName
        if name and (info.skillLevel or 0) > 0 and not seen[name] then
            seen[name] = true
            out[#out + 1] = {
                name = name,
                icon = T.GetTradeSkillTexture(id) or "Interface\\Icons\\INV_Misc_QuestionMark",
                rank = info.skillLevel,
                maxRank = info.maxSkillLevel,
                skillLine = id,
            }
        end
    end
    professions = out
    return out
end

-- The open profession's name, level, modifier, cap and skill line ID; while another character's profession is
-- viewed, its saved ones.
function FP.RankInfo()
    local viewing = FP.AltProfs.viewing
    if viewing then return viewing.name, viewing.rank, viewing.modifier, viewing.maxRank, viewing.skillLine end
    local base = C_TradeSkillUI.GetBaseProfessionInfo()
    if not base then return end
    local name = base.professionName or ""
    local level, max = base.skillLevel or 0, base.maxSkillLevel or 0
    if max == 0 then
        for _, p in ipairs(FP:GetProfessions()) do
            if p.name == name then level, max = p.rank or 0, p.maxRank or 0 break end
        end
    end
    return name, level, base.skillModifier or 0, max, base.professionID
end

-- The spell of the specialization the character has in a profession (Gnomish Engineer, Armorsmith...), if any: the
-- last one known, as a Master Swordsmith is also a Weaponsmith.
function FP:Specialization(skillLine)
    local known
    for _, id in ipairs(FP.Specializations[skillLine] or {}) do
        if IsPlayerSpell(id) then known = id end
    end
    return known
end

-- Professions the player doesn't have yet, for the Overview's "visit a trainer" cards.
function FP:GetLearnableProfessions()
    local T = C_TradeSkillUI
    local known, out = {}, {}
    for _, profession in ipairs(self:GetProfessions()) do known[profession.name] = true end
    local function Add(skillLine, secondary)
        local info = T.GetProfessionInfoBySkillLineID(skillLine)
        local name = info and info.professionName or T.GetTradeSkillDisplayName(skillLine)
        local icon = T.GetTradeSkillTexture(skillLine)
        if name and icon and not known[name] and (info == nil or (info.skillLevel or 0) == 0) then
            known[name] = true
            out[#out + 1] = { name = name, icon = icon, skillLine = skillLine, learnable = true, secondary = secondary }
        end
    end
    for _, skillLine in ipairs(PRIMARY_SKILLS) do Add(skillLine) end
    for _, skillLine in ipairs(SECONDARY_SKILLS) do Add(skillLine, true) end
    table.sort(out, function(a, b) return a.name < b.name end)
    return out
end

function FP:OpenProfession(skillLine)
    if InCombatLockdown() then return FP:Print(L["Cannot do that in combat."]) end
    local ok, opened = pcall(C_TradeSkillUI.OpenTradeSkill, skillLine)
    if not ok then return FP:Print(opened) end
    if not opened then
        FP:Print(L["Could not open %s."]:format(C_TradeSkillUI.GetTradeSkillDisplayName(skillLine) or tostring(skillLine)))
    end
    return opened
end

function FP:Open()
    if FP.db.minimized then return FP.UI:Restore() end
    if C_TradeSkillUI.IsTradeSkillReady() then
        FP:SuppressBlizzard()
        FP.UI:Show("recipes")
    else
        FP.UI:Show("overview") -- the overview is the starting tab
    end
end

-- Closes the window for good, as its X does. What else puts it away goes by the options (UI:PutAway, UI/Minimize.lua).
function FP:Close()
    local UI = FP.UI
    local f = UI.frame
    if not (f and f:IsShown()) then return end
    if UI.CombatBlocked(f) then return FP:Print(L["Cannot do that in combat."]) end
    UI.closingForGood = true
    f:Hide()
    UI.closingForGood = false
end

-- Puts the open window away, and opens or restores it otherwise.
function FP:Toggle()
    if FP.UI.frame and FP.UI.frame:IsShown() then FP.UI:PutAway() else FP:Open() end
end

---------------------------------------------------------------------------
-- Opening this window instead of Blizzard's book: the micro button and the keybind
---------------------------------------------------------------------------
-- The micro-menu Professions button and ToggleProfessionsBook open Blizzard's book page, which stays
-- invisible (see SuppressBlizzard); show this window instead. Both fire, so ignore the second.
local lastBookOpen = 0
local function OpenInsteadOfBook()
    if not (FP.db and FP.db.replaceDefault) or GetTime() - lastBookOpen < 0.3 then return end
    lastBookOpen = GetTime()
    -- This press closed the profession, which put this window away; or the game cast the last profession again as its
    -- window came up, which opened this one already (seen 2026-12-26: it was put away at once, and took a second press).
    if FP.UI.closedAt == GetTime() or FP.UI.openedAt == GetTime() then return end
    FP:Toggle()
end

function FP:HookProfessionButtons()
    if self.buttonsHooked then return end
    if ProfessionMicroButton then ProfessionMicroButton:HookScript("OnClick", OpenInsteadOfBook) self.buttonsHooked = true end
    if type(ToggleProfessionsBook) == "function" then hooksecurefunc("ToggleProfessionsBook", OpenInsteadOfBook) self.buttonsHooked = true end
end

-- Routes the default professions keybind to this addon instead of Blizzard's spellbook tab.
local bindBtn = CreateFrame("Button", "ProfessionsForeverBindButton", UIParent)
bindBtn:SetScript("OnClick", function() FP:Toggle() end)

function FP:UpdateBindings()
    if InCombatLockdown() then self.bindingsPending = true return end
    self.bindingsPending = false
    ClearOverrideBindings(bindBtn)
    if not self.db or not self.db.replaceDefault then return end
    for _, key in ipairs({ GetBindingKey("TOGGLEPROFESSIONBOOK") }) do
        SetOverrideBindingClick(bindBtn, true, key, "ProfessionsForeverBindButton")
    end
end
