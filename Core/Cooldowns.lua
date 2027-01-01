local _, FP = ...
local L = FP.L
local Cooldowns = {}
FP.Cooldowns = Cooldowns

-- FP.db.characters[key].cooldowns[recipeID] = { name, icon, prof, readyAt }, kept for every character.
-- A recipe is tracked once it is seen on cooldown, or learned and listed in FP.CooldownData (Data/Cooldowns.lua: its
-- cooldown length and shared category). readyAt is a server timestamp, 0 once seen ready, so nothing is read from
-- the game again for it until the profession is next opened or the recipe is cast. `ignored` entries are the ones the
-- user turned off.
--
-- An item whose use has a cooldown (the Salt Shaker) is tracked the same way under its use spell's ID, which the data
-- lists with the item's ID (Data[id][4]) and the skill using it asks for (Data[id][5]). Its cooldown is the item's,
-- which the game tells at any time, so it is tracked while the character has that skill in its profession, whether
-- it holds the item or not (Probe, at login, and when the item is used). Below that skill it is listed as not seen
-- yet, as an unlearned recipe is.
--
-- A spell of no profession (Dedicated Study, a Legacy perk) is listed with its cooldown alone. Its cooldown can be
-- read at any time as well, so it is tracked while the character knows the spell (Probe, at login, and when it is cast).

local Data = FP.CooldownData
local floor, max = math.floor, math.max
local DAY, HOUR, MINUTE = 86400, 3600, 60
local MIN_SPELL_COOLDOWN = 60 -- the spell-cooldown fallback ignores the global cooldown and other short ones
Cooldowns.MIN_SPELL_COOLDOWN = MIN_SPELL_COOLDOWN
local SCAN_INTERVAL = 5 -- seconds before the same profession is scanned again
local CLOCK = "|TInterface\\Icons\\INV_Misc_PocketWatch_01:12|t"
local lastScan = {}

-- GetTime() counts from the computer's start, so a cooldown begun before a restart is reported with its start wrapped
-- by 2^32 ms: 49.7 days too long (seen in a player's saved file, 2026-12-06: every such time less exactly that was a
-- believable end). No cooldown is near half that, so a time over it is a wrapped one, and taking WRAP off gives the
-- real one. Camp.lua uses it too.
local WRAP = 2 ^ 32 / 1000
function Cooldowns.Unwrap(left)
    if left > WRAP / 2 then return left - WRAP end
    return left
end

-- Unwrapped, a reading still longer than the recipe's own cooldown is wrong, so it is thrown away like a secret one.
local function Plausible(recipeID, left)
    left = Cooldowns.Unwrap(left)
    local d = Data[recipeID]
    if d and left > d[1] then return false end
    if left > 0 then return left end
end

-- Seconds left on a recipe's cooldown, nil when it has none, or false when the game won't say right now: secret values
-- or a reading that can't be right. False leaves what is stored alone; the next scan or cast reads it again. The recipe
-- call needs the profession open; the spell cooldown is the fallback for a recipe cast from a macro with the window closed.
local function ReadRemaining(recipeID)
    local d = Data[recipeID]
    if d and d[4] then
        local start, duration = C_Container.GetItemCooldown(d[4])
        if issecretvalue(start) or issecretvalue(duration) then return false end
        if not start or start == 0 or duration <= MIN_SPELL_COOLDOWN then return nil end
        return Plausible(recipeID, start + duration - GetTime())
    end
    if not d or d[2] then -- a spell of no profession is no recipe to ask about
        local ok, cooldown, _, charges = pcall(C_TradeSkillUI.GetRecipeCooldown, recipeID)
        if ok and (issecretvalue(cooldown) or issecretvalue(charges)) then return false end
        if ok and cooldown then
            if (charges or 0) > 0 then return nil end -- a charge is available
            return Plausible(recipeID, cooldown)
        end
    end
    local info = C_Spell.GetSpellCooldown(recipeID)
    if info and (issecretvalue(info.duration) or issecretvalue(info.startTime)) then return false end
    if info and (info.duration or 0) > MIN_SPELL_COOLDOWN then
        return Plausible(recipeID, info.startTime + info.duration - GetTime())
    end
end

local function OpenProfession()
    local base = C_TradeSkillUI.GetBaseProfessionInfo()
    if base then return base.professionName, base.professionID end
end

-- The current character's tracked cooldowns, created on first use.
local function Mine()
    local rec = FP.Alts:Current()
    if not rec then return end
    rec.cooldowns = rec.cooldowns or {}
    return rec.cooldowns
end

local function Entry(recipeID)
    local rec = FP.db.characters[FP.Alts:GetCharacterKey()]
    return rec and rec.cooldowns and rec.cooldowns[recipeID]
end

-- The entry of a recipe that is tracked: one the user ignored still exists, but counts as untracked.
local function Active(recipeID)
    local c = Entry(recipeID)
    if c and not c.ignored then return c end
end

-- Stores what was read for a recipe: a cooldown starts tracking it, no cooldown marks a tracked one ready, and a
-- recipe with a known cooldown length is tracked as ready, and an unreadable cooldown (false) changes nothing. `src`
-- supplies name and icon. Returns whether anything changed.
local function Observe(mine, recipeID, src, remaining, prof)
    if remaining == false then return end
    local c = mine[recipeID]
    if remaining then
        c = c or {}
        mine[recipeID] = c
        c.name, c.icon, c.prof = src.name, src.icon, prof or c.prof
        c.readyAt = GetServerTime() + math.ceil(remaining)
        return true
    end
    if not c then
        if not Data[recipeID] then return end
        mine[recipeID] = { name = src.name, icon = src.icon, prof = prof, readyAt = 0 }
        return true
    end
    if c.readyAt ~= 0 then
        c.readyAt = 0
        return true
    end
end

-- "1d 23h", "3h", "12m": zero parts are left out.
function Cooldowns.Format(seconds)
    seconds = math.ceil(seconds)
    local d, h, m = floor(seconds / DAY), floor(seconds % DAY / HOUR), floor(seconds % HOUR / MINUTE)
    if d > 0 then return h > 0 and L["%dd %dh"]:format(d, h) or L["%dd"]:format(d) end
    if h > 0 then return m > 0 and L["%dh %dm"]:format(h, m) or L["%dh"]:format(h) end
    if m > 0 then return L["%dm"]:format(m) end
    return L["<1m"]
end

-- The item whose use this entry is, and the skill using it asks for; nil for a recipe.
function Cooldowns.ItemID(id)
    local d = Data[id]
    if d then return d[4], d[5] end
end

-- The skill it takes before the cooldown can be used: what an item's use asks, or what learning the recipe asks
-- (its recipe item's or its trainer's; nil where nothing says).
function Cooldowns.RequiredSkill(id)
    local d = Data[id]
    if d and d[5] then return d[5] end
    return FP.Guide:RequiredSkill(id)
end

-- Whether the entry is tracked without its profession's recipe list: an item's use, or a spell of no profession.
local function Standalone(id)
    local d = Data[id]
    return d ~= nil and (d[4] ~= nil or not d[2])
end

-- Whether the entry is a spell of no profession, which the Cooldowns window casts on a click.
function Cooldowns.IsSpell(id)
    local d = Data[id]
    return d ~= nil and not d[2]
end

-- Name and icon for such an entry: the spell's name (an item's own may not be loaded yet), and the item's icon or
-- the spell's.
local function Source(id)
    local item = Data[id][4]
    return { name = C_Spell.GetSpellName(id), icon = item and C_Item.GetItemIconByID(item) or C_Spell.GetSpellTexture(id) }
end

-- The recipe's cooldown in seconds, nil when the data doesn't know it.
function Cooldowns.Length(recipeID)
    local d = Data[recipeID]
    return d and d[1]
end

function Cooldowns:IsTracked(recipeID) return Active(recipeID) ~= nil end

-- The skill line a list entry's recipe belongs to: from the data, else the profession it was seen in.
function Cooldowns.SkillLine(entry)
    local d = Data[entry.id]
    if d then return d[2] end
    for _, p in ipairs(FP:GetProfessions()) do
        if p.name == entry.prof then return p.skillLine end
    end
end

-- Seconds until the current character can use the recipe again: 0 when ready, nil when it has no known cooldown.
function Cooldowns:Remaining(recipeID)
    local c = Active(recipeID)
    return c and max(0, c.readyAt - GetServerTime())
end

function Cooldowns:IsOnCooldown(recipeID)
    local left = self:Remaining(recipeID)
    return left ~= nil and left > 0
end

-- The detail pane line, colored: the cooldown's length, then ready or the time left. Empty for a recipe without one.
function Cooldowns:DetailText(recipeID)
    if FP:IsReadOnly() then return "" end
    local c = Entry(recipeID)
    if c and c.ignored then return "" end
    local length, left = self.Length(recipeID), self:Remaining(recipeID)
    if not (length or left) then return "" end
    local e = FP.Recipes.byID[recipeID]
    if left == nil and e and not e.learned then
        return FP.CODE.dim .. L["Cooldown: %s"]:format(self.Format(length)) .. "|r"
    end
    left = left or 0
    if left == 0 then
        return FP.CODE.good .. (length and L["Cooldown: %s - ready"]:format(self.Format(length)) or L["Cooldown ready"]) .. "|r"
    end
    local text = length and L["Cooldown: %s - %s left"]:format(self.Format(length), self.Format(left))
        or L["Cooldown: %s left"]:format(self.Format(left))
    return FP.CODE.bad .. text .. "|r"
end

-- Clock and time for a recipe-list row; only while the recipe is on cooldown.
function Cooldowns:RowText(recipeID)
    if FP:IsReadOnly() then return "" end -- someone else's recipes: your cooldowns say nothing about them
    local left = self:Remaining(recipeID)
    if not left or left == 0 then return "" end
    return CLOCK .. " " .. FP.CODE.bad .. self.Format(left) .. "|r  "
end

---------------------------------------------------------------------------
-- Reading the game
---------------------------------------------------------------------------
-- Reads the cooldown of every learned recipe in the open profession.
function Cooldowns:Scan()
    local T = C_TradeSkillUI
    if not (T.IsTradeSkillReady() and FP:IsOwnProfession()) then return end
    local prof, line = OpenProfession()
    local now = GetTime()
    if lastScan[line or 0] and now - lastScan[line or 0] < SCAN_INTERVAL then return end
    lastScan[line or 0] = now
    local mine = Mine()
    if not mine then return end
    local changed
    for _, e in ipairs(FP.Recipes.list) do
        if e.learned and Observe(mine, e.id, e, ReadRemaining(e.id), prof) then changed = true end
    end
    if changed then self:Changed() end
end

-- A craft of a recipe from the open profession, or one already tracked, starts or restarts its cooldown, and the
-- cooldown of every recipe sharing its category. The cooldown may not be set the moment the cast succeeds, so it is
-- read again shortly after.
function Cooldowns:OnCast(spellID)
    if not (FP.Recipes.byID[spellID] or Entry(spellID) or Standalone(spellID)) then return end
    local ids, category = { spellID }, Data[spellID] and Data[spellID][3]
    if category then
        wipe(ids)
        for id, d in pairs(Data) do
            if d[3] == category then ids[#ids + 1] = id end
        end
    end
    local function Read()
        local mine = Mine()
        if not mine then return end
        local changed
        for _, id in ipairs(ids) do
            local e = FP.Recipes.byID[id]
            local src = e and e.learned and e or mine[id] or Standalone(id) and Source(id)
            local remaining = src and ReadRemaining(id)
            if remaining and Observe(mine, id, src, remaining, e and (OpenProfession()) or nil) then changed = true end
        end
        if changed then self:Changed() end
    end
    Read()
    C_Timer.After(0.3, Read)
end

-- Tracks the cooldown recipes this character knows without opening their professions, so alts show up from the first
-- login. Only adds or extends: with the profession closed, "no cooldown" can't be trusted. First, a stored time further
-- off than the recipe's own cooldown (the 49 days saved before readings were checked) is reset to ready; the reading
-- below puts a cooldown that is really running back at once.
function Cooldowns:Probe()
    local mine = Mine()
    if not mine then return end
    local changed = self:RepairSaved()
    for id, d in pairs(Data) do
        local info = IsPlayerSpell(id) and C_Spell.GetSpellInfo(id)
        if d[4] then
            -- An item: tracked while the character has the skill to use it, with the item or without, so they
            -- know of it. Its cooldown can be read at any time, so "no cooldown" marks it ready.
            local prof = FP:Profession(d[2])
            if prof and prof.rank >= d[5] then
                if Observe(mine, id, Source(id), ReadRemaining(id), C_TradeSkillUI.GetTradeSkillDisplayName(d[2])) then
                    changed = true
                end
            elseif mine[id] then
                mine[id] = nil -- the profession is gone
                changed = true
            end
        elseif not d[2] then
            -- A spell of no profession: tracked while the character knows it, and read the same way.
            if IsPlayerSpell(id) then
                if Observe(mine, id, Source(id), ReadRemaining(id)) then changed = true end
            elseif mine[id] then
                mine[id] = nil -- the perk is gone
                changed = true
            end
        elseif info and info.name then
            local src = { name = info.name, icon = info.iconID }
            local remaining = ReadRemaining(id)
            if (remaining or not mine[id]) and Observe(mine, id, src, remaining, C_TradeSkillUI.GetTradeSkillDisplayName(d[2])) then
                changed = true
            end
        end
    end
    if changed then self:Changed() end
end

function Cooldowns:Changed()
    FP:Changed("cooldowns")
    FP.Link:OwnChanged()
end

-- End times saved wrapped (0.11.0 and earlier), on every character, so alts show right before they log in: WRAP comes
-- off, and what is still longer than the recipe's cooldown is set to ready. True when anything changed.
function Cooldowns:RepairSaved()
    local now, changed = GetServerTime(), false
    for _, rec in pairs(FP.db.characters) do
        for id, c in pairs(rec.cooldowns or {}) do
            local d = Data[id]
            if d and c.readyAt > now + d[1] then
                local fixed = c.readyAt - floor(WRAP)
                c.readyAt = (fixed > now and fixed <= now + d[1]) and fixed or 0
                changed = true
            end
        end
    end
    return changed
end

---------------------------------------------------------------------------
-- Every character
---------------------------------------------------------------------------
-- Several recipes ready in one shared category are named by what precedes the colon in the first such name:
-- "Transmute" for "Transmute: Arcanite".
local function GroupLabel(members)
    for _, name in ipairs(members) do
        local prefix = name:match("^(.-):")
        if prefix then return prefix end
    end
    return members[1]
end

-- Characters with tracked cooldowns, the current one first: { key, rec, ready, readyNames, entries }. Entries are
-- { id, name, icon, prof, readyAt, remaining }, ready ones first, then soonest. `ready` counts recipes sharing a
-- cooldown category once, and `readyNames` names those groups ("Transmute (9)"). The current character also lists every other recipe of its own professions in the data, last,
-- flagged `unknown` (not seen yet), with the skill each takes, so no cooldown of theirs is ever missing from the tracker.
-- Kept for as long as the data, the second and Show Ignored stand: the footer, the quick buttons and the window ask
-- for it in the same redraw. Treat it as read-only.
local listed, listedAt, listedNow, listedIgnored
function Cooldowns:List()
    local now, me = GetServerTime(), FP.Alts:GetCharacterKey()
    local version, ignored = FP.dataVersion, FP.db.showIgnoredCooldowns
    if listed and listedAt == version and listedNow == now and listedIgnored == ignored then return listed end
    local out = {}
    for key, rec in pairs(FP.db.characters) do
        if (rec.cooldowns and next(rec.cooldowns)) or key == me then
            local entries, readyGroups, ready = {}, {}, 0
            for id, c in pairs(rec.cooldowns or {}) do
                if not c.ignored or FP.db.showIgnoredCooldowns then
                    local remaining = max(0, c.readyAt - now)
                    if remaining == 0 and not c.ignored then
                        local group = Data[id] and Data[id][3] or id
                        local members = readyGroups[group]
                        if not members then
                            members = {}
                            readyGroups[group] = members
                            ready = ready + 1
                        end
                        members[#members + 1] = c.name
                    end
                    entries[#entries + 1] = { id = id, name = c.name, icon = c.icon, prof = c.prof, readyAt = c.readyAt,
                        remaining = remaining, ignored = c.ignored }
                end
            end
            if key == me then
                for id, d in pairs(Data) do
                    -- An item's use is among them until the character has the skill it asks for (Probe tracks it then).
                    -- `need` is the skill it takes and `short` whether the character is still below it.
                    local prof = FP:Profession(d[2])
                    if prof and not (rec.cooldowns and rec.cooldowns[id]) then
                        local info = C_Spell.GetSpellInfo(id)
                        if info and info.name then
                            local need = Cooldowns.RequiredSkill(id)
                            entries[#entries + 1] = { id = id, name = info.name, unknown = true,
                                need = need, short = need ~= nil and prof.rank < need,
                                icon = d[4] and C_Item.GetItemIconByID(d[4]) or info.iconID,
                                prof = C_TradeSkillUI.GetTradeSkillDisplayName(d[2]), remaining = 0 }
                        end
                    end
                end
            end
            table.sort(entries, function(a, b)
                if a.ignored ~= b.ignored then return b.ignored == true end
                if a.unknown ~= b.unknown then return b.unknown == true end
                if a.remaining ~= b.remaining then return a.remaining < b.remaining end
                return a.name < b.name
            end)
            local readyNames = {}
            for _, members in pairs(readyGroups) do
                table.sort(members)
                readyNames[#readyNames + 1] = #members == 1 and members[1] or L["%s (%d)"]:format(GroupLabel(members), #members)
            end
            table.sort(readyNames)
            if #entries > 0 or key == me then
                out[#out + 1] = { key = key, rec = rec, ready = ready, readyNames = readyNames, entries = entries }
            end
        end
    end
    table.sort(out, function(a, b)
        if (a.key == me) ~= (b.key == me) then return a.key == me end
        local na, nb = strlower(a.rec.name or a.key), strlower(b.rec.name or b.key)
        if na ~= nb then return na < nb end
        return a.key < b.key
    end)
    listed, listedAt, listedNow, listedIgnored = out, version, now, ignored
    return out
end

function Cooldowns:ReadyTotal()
    local total = 0
    for _, g in ipairs(self:List()) do total = total + g.ready end
    return total
end

-- Ignoring keeps the entry, so scans don't add the recipe back; it is still kept up to date but shows nowhere.
-- `src` ({ name, icon, prof }) is for a recipe that has no entry yet.
function Cooldowns:SetIgnored(key, recipeID, on, src)
    local rec = FP.db.characters[key]
    if not rec then return end
    rec.cooldowns = rec.cooldowns or {}
    local c = rec.cooldowns[recipeID]
    if not c and on and src then
        c = { name = src.name, icon = src.icon, prof = src.prof, readyAt = 0 }
        rec.cooldowns[recipeID] = c
    end
    if c then c.ignored = on and true or nil end
    self:Changed()
    FP.UI:QueueRefresh()
end

-- One chat line per character at login naming its ready cooldowns.
function Cooldowns:Announce()
    if not FP.db.cooldownNotice then return end
    for _, g in ipairs(self:List()) do
        if g.ready > 0 then
            local who = RGBToColorCode(FP.Alts:ClassColor(g.rec.class)) .. FP.Alts:Label(g.rec) .. "|r"
            FP:Print(L["Cooldowns ready on %s: %s"]:format(who, table.concat(g.readyNames, ", ")))
        end
    end
end
