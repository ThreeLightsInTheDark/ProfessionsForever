local _, FP = ...
local L = FP.L

-- A creature's tooltip names the recipes it drops that this character has not learned, as Recipe Scout's Drops
-- setting lists them (FP.ZoneRecipes:DropsFrom): "Drops: Plans: Moonsteel Broadsword" with the recipe's icon, the profession on the
-- right, and on the line below "Drop Chance: ~0.5%" (W.ChanceText), or "Drop Chance: Unknown". Options, General, Recipe Scout turns it off. Inside a dungeon the game keeps a creature's identity from
-- addons, so nothing shows there.
local function Run(tip, data)
    if tip ~= GameTooltip or tip:IsForbidden() or not FP.db.zoneCreatureTips then return end
    local guid = data and data.guid
    -- Checked before anything tests the GUID: even its truth test errors while it is secret.
    if issecretvalue(guid) then return end
    if not guid then return end
    local kind, _, _, _, _, id = strsplit("-", guid)
    if kind ~= "Creature" then return end
    local drops = FP.ZoneRecipes:DropsFrom(tonumber(id))
    if #drops == 0 then return end
    local Tips = FP.Tooltips
    Tips:Begin(tip)
    Tips:Lead(tip)
    for _, d in ipairs(drops) do
        Tips:Sub(tip, 0, L["Drops: %s"]:format(Tips:WithIcon(d.icon, d.name)), d.profession, Tips.COLOR.value, Tips.COLOR.detail)
        Tips:Sub(tip, 0, FP.Waypoint.ChanceLine(d))
    end
    Tips:End(tip)
    tip:Show()
end

TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Unit, Run)
