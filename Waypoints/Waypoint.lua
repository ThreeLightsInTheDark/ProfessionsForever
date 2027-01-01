local _, FP = ...
local L = FP.L
local W = {}
FP.Waypoint = W

local sqrt = math.sqrt

-- The Questie database comes from whichever provider is installed, with the same db/zone shape either way:
-- the QuestieDB addon (LibQuestieDB) read directly, or older Questie releases that bundle the database.
local function IsFriendlyToPlayer(faction) -- "A", "H", "AH" or nil
    if not faction or faction == "AH" then return true end
    local player = UnitFactionGroup("player")
    return (faction == "A" and player == "Alliance") or (faction == "H" and player == "Horde")
end

-- QuestieDB ships the area -> map tables as Lua source strings; the override table wins.
local function DecodeAreaMaps(lib)
    local data = lib.Support.Get("ZoneDB")
    local private = type(data) == "table" and data.private
    if type(private) ~= "table" then return end
    local map = {}
    for _, key in ipairs({ "areaIdToUiMapId", "areaIdToUiMapIdOverride" }) do
        local chunk = type(private[key]) == "string" and loadstring(private[key])
        local ok, decoded
        if chunk then ok, decoded = pcall(chunk) end
        if not (ok and type(decoded) == "table") then return end
        for areaId, uiMap in pairs(decoded) do map[areaId] = uiMap end
    end
    return map
end

local function FromLibrary()
    local lib = _G.LibQuestieDB
    if not (type(lib) == "table" and lib.Npc and lib.Item and lib.Support) then return end
    if lib.RequireContract and not lib.RequireContract(1) then return end
    local ok, areaMap = pcall(DecodeAreaMaps, lib)
    if not (ok and areaMap) then return end
    local npc, item = lib.Npc, lib.Item
    -- The id maps are replaced when corrections change, so they are read fresh each time.
    local db = setmetatable({
        QueryNPCSingle = npc.Get, QueryItemSingle = item.Get,
        IsFriendlyToPlayer = IsFriendlyToPlayer,
    }, { __index = function(_, k)
        if k == "NPCPointers" then return npc.GetAllIds(true) end
        if k == "ItemPointers" then return item.GetAllIds(true) end
    end })
    return db, { GetUiMapIdByAreaId = function(_, areaId) return areaMap[areaId] end }
end

local function FromLoader()
    if not _G.QuestieLoader then return end
    local ok, db = pcall(QuestieLoader.ImportModule, QuestieLoader, "QuestieDB")
    local okZ, zone = pcall(QuestieLoader.ImportModule, QuestieLoader, "ZoneDB")
    if ok and okZ and db and zone and db.NPCPointers and db.ItemPointers and db.QueryNPCSingle and db.QueryItemSingle then
        return db, zone
    end
end

-- Neither provider changes once found, so a successful lookup is cached.
local questieDB, questieZone
---@return any db, any zone
local function Questie()
    if not FP.db.useQuestie then return end
    if not questieDB then questieDB, questieZone = FromLibrary() end
    if not questieDB then questieDB, questieZone = FromLoader() end
    return questieDB, questieZone
end
W.Questie = Questie

local OWNER = "ProfessionsForever"

-- Everything here is optional: a navigator is used only when installed and, for Polestar, enabled.
local function PolestarAPI()
    local api = _G.Polestar and Polestar.Nav and Polestar.Nav.API
    if api and type(api.Navigate) == "function" and type(api.Cancel) == "function" then return api end
end

-- Real TomTom only: Polestar can install a stand-in under the same global name.
local function TomTomInstalled()
    return C_AddOns.IsAddOnLoaded("TomTom") and _G.TomTom and TomTom.AddWaypoint and true or false
end

-- Polestar steers only when its own integration setting is on: "Follow TomTom's arrow" with TomTom
-- installed, "Let other addons set waypoints" without it.
local function PolestarEnabled()
    if not (PolestarAPI() and type(Polestar.Get) == "function") then return false end
    local ok, on = pcall(Polestar.Get, TomTomInstalled() and "nav.followTomTom" or "nav.answerTomTom")
    return ok and on and true or false
end

-- Shortest Path Forever's public API (ShortestPathForever.API, documented in its docs/api.md). Versions 1 and 2 are
-- the known ones: a later one is left alone, as its documentation asks of callers.
local function ShortestPathAPI()
    local api = _G.ShortestPathForever and ShortestPathForever.API
    if api and (api.version == 1 or api.version == 2) and type(api.NavigateRoute) == "function"
        and type(api.Cancel) == "function" and type(api.CurrentStop) == "function" then return api end
end

-- WaypointUI's public API (WaypointUIAPI.Navigation, documented in its API.lua).
local function WaypointUINav()
    local api = C_AddOns.IsAddOnLoaded("WaypointUI") and _G.WaypointUIAPI and WaypointUIAPI.Navigation
    if api and type(api.NewUserNavigation) == "function" and type(api.ClearUserNavigation) == "function"
        and type(api.IsUserNavigationFlagged) == "function" then return api end
end

-- Our waypoints in WaypointUI carry this flag, as its other integrations tag theirs ("TomTom_Waypoint"). It keeps one
-- waypoint, so the flagged one is ours.
local WAYPOINTUI_FLAG = "ProfessionsForever_Waypoint"

-- WaypointUI's "Track TomTom Waypoints" setting: then TomTom's waypoints show in WaypointUI too. Its API has no
-- settings getter, so this reads its saved variable, where a setting never changed is absent and its default (on)
-- applies.
local function WaypointUITracksTomTom()
    local db = _G.WaypointDB_Global
    local on = type(db) == "table" and db.TomTomSupportEnabled
    return on == nil or on == true
end

-- The navigators in Automatic's order, with whether each can take a waypoint now. FP.db.navigator picks one;
-- "auto", or a pick that can't be used, takes the first usable one.
local NAVIGATORS = {
    { key = "polestar", name = "Polestar", usable = PolestarEnabled },
    { key = "shortestpath", name = "Shortest Path Forever", usable = function() return ShortestPathAPI() ~= nil end },
    { key = "waypointui", name = "WaypointUI", usable = function() return WaypointUINav() ~= nil end },
    { key = "tomtom", name = "TomTom", usable = TomTomInstalled },
}
W.NAVIGATORS = NAVIGATORS

local function Navigator()
    local pick = FP.db.navigator
    for _, n in ipairs(NAVIGATORS) do
        if n.key == pick and n.usable() then return pick end
    end
    for _, n in ipairs(NAVIGATORS) do
        if n.usable() then return n.key end
    end
end

function W:NavAvailable()
    return Navigator() ~= nil
end

-- Why the navigator picked in the options can't be used.
local function PickProblem(pick)
    for _, n in ipairs(NAVIGATORS) do
        if n.key == pick then
            if pick == "polestar" and PolestarAPI() then
                return L[TomTomInstalled() and "Polestar's \"Follow TomTom's arrow\" setting is off, so it can't be used. Turn it on in Polestar's options."
                    or "Polestar's \"Let other addons set waypoints\" setting is off, so it can't be used. Turn it on in Polestar's options."]
            end
            return L["%s isn't loaded."]:format(n.name)
        end
    end
end

-- For the options: which navigator waypoints go to and why, and whether that is the setup asked for.
-- Polestar is used only while its own integration setting is on (see PolestarEnabled).
function W:NavigatorStatus()
    local pick, nav = FP.db.navigator, Navigator()
    local parts = {}
    local fellBack = pick ~= "auto" and nav ~= pick
    if fellBack then
        parts[1] = PickProblem(pick)
        if nav then parts[2] = L["Automatic is used instead."] end
    end
    local tomtom = TomTomInstalled()
    if nav == "polestar" then
        parts[#parts + 1] = L[tomtom and "Using Polestar: its \"Follow TomTom's arrow\" setting is on."
            or "Using Polestar: its \"Let other addons set waypoints\" setting is on."]
    elseif nav == "shortestpath" then
        parts[#parts + 1] = L["Using Shortest Path Forever."]
    elseif nav == "waypointui" then
        parts[#parts + 1] = L["Using WaypointUI."]
    elseif nav == "tomtom" then
        parts[#parts + 1] = L[(pick == "auto" and PolestarAPI())
            and "Using TomTom. To use Polestar instead, turn on \"Follow TomTom's arrow\" in Polestar's options."
            or "Using TomTom."]
        if WaypointUINav() and WaypointUITracksTomTom() then
            parts[#parts + 1] = L["Its waypoints also show in WaypointUI, whose \"Track TomTom Waypoints\" setting is on."]
        end
    elseif pick == "auto" and PolestarAPI() then
        parts[#parts + 1] = L["Polestar's \"Let other addons set waypoints\" setting is off, so waypoints can't be set. Turn it on in Polestar's options."]
    else
        parts[#parts + 1] = L["Polestar, Shortest Path Forever, WaypointUI or TomTom is needed for waypoints."]
    end
    return table.concat(parts, " "), nav ~= nil and not fellBack
end

-- For commands: explains what is missing when there is no navigator.
function W:CheckNav()
    if Navigator() then return true end
    FP:Print(L["Polestar, Shortest Path Forever, WaypointUI or TomTom is needed for waypoints."])
end

function W:Available(recipeID)
    if not Navigator() then return false end
    if Questie() then return true end
    local e = recipeID and FP.Recipes.byID[recipeID]
    return e ~= nil and (#W:TrainersFor(recipeID) > 0 or #W.KnownRecipeVendors(recipeID) > 0 or #W:QuestsFor(recipeID) > 0
        or #W:DropTargets(recipeID) > 0)
end

local function WorldPos(uiMap, x, y)
    local continent, pos = C_Map.GetWorldPosFromMapPos(uiMap, CreateVector2D(x, y))
    if not pos then return end
    local wx, wy = pos:GetXY()
    return continent, wx, wy
end

-- Nil where the map has no position (instances).
local function PlayerMapPos()
    local map = C_Map.GetBestMapForUnit("player")
    local pos = map and C_Map.GetPlayerMapPosition(map, "player")
    if pos then return map, pos:GetXY() end
end

-- The continent and world position you stand at, as WorldPos gives a map point's; nil in instances. UnitPosition
-- returns plain numbers: going through the map (PlayerMapPos, then WorldPos) made three tables a call, 5 KB, and
-- Recipe Scout's arrows ask 20 times a second (7 MB in 81 seconds, measured 2026-12-04).
local function PlayerWorldPos()
    local x, y, _, continent = UnitPosition("player")
    if x then return continent, x, y end
end

-- Nearest candidate ({ uiMap, x, y, ... }) on the player's continent plus its distance in yards;
-- otherwise the first candidate found elsewhere, with no distance.
local function PickNearest(cands)
    local pc, px, py = PlayerWorldPos()
    local best, bestDist, other
    for _, cand in ipairs(cands) do
        local c, wx, wy = WorldPos(cand.uiMap, cand.x, cand.y)
        if c and c == pc and px then
            local d = sqrt((wx - px) ^ 2 + (wy - py) ^ 2)
            if not bestDist or d < bestDist then best, bestDist = cand, d end
        else
            other = other or cand
        end
    end
    if best then return best, bestDist end
    return other
end
W.PickNearest = PickNearest

-- For a window that follows the player frame by frame: the player's continent and world position (x north, y west,
-- in yards), and a spot's ({ uiMap, x, y }; nil for one with no place on a map).
W.PlayerWorldPos = PlayerWorldPos

function W.SpotWorldPos(spot)
    if spot.uiMap and spot.x then return WorldPos(spot.uiMap, spot.x, spot.y) end
end

-- How far the player is from a spot ({ uiMap, x, y }), in yards; nil for one with no place on a map (inside a
-- dungeon), on another continent, or while the player has no map position.
function W.DistanceTo(spot)
    if not (spot.uiMap and spot.x) then return end
    local pc, px, py = PlayerWorldPos()
    local c, wx, wy = WorldPos(spot.uiMap, spot.x, spot.y)
    if c and c == pc and px then return sqrt((wx - px) ^ 2 + (wy - py) ^ 2) end
end

-- Sorts candidates ({ uiMap, x, y, ... }) in place: the ones on the player's continent nearest first, then the rest in
-- the order given. Returns the list.
function W.SortNearest(cands)
    local pc, px, py = PlayerWorldPos()
    local dist, order = {}, {}
    for i, cand in ipairs(cands) do
        local c, wx, wy = WorldPos(cand.uiMap, cand.x, cand.y)
        dist[cand] = c and c == pc and px and sqrt((wx - px) ^ 2 + (wy - py) ^ 2) or math.huge
        order[cand] = i
    end
    table.sort(cands, function(a, b)
        if dist[a] ~= dist[b] then return dist[a] < dist[b] end
        return order[a] < order[b]
    end)
    return cands
end

-- Only one waypoint of ours at a time. TomTom's own clearing is unreliable here, so we remove it on arrival too.
local active

-- How close counts as arriving, in yards: the navigator's own distance where it has one, else 5.
-- TomTom: its "Clear waypoint distance" setting (0: it never clears them, and neither do we).
-- Polestar: the radius its arrow shows Arrived within (Polestar.Nav.DEFAULT_RADIUS, an internal; 5 if it goes).
-- Shortest Path Forever ends its journey itself, at its own "Arrival distance" setting: 0, so we never do.
-- WaypointUI has no such distance.
local ARRIVE_YARDS = 5
local function ArriveYards(mine)
    if mine.uid then
        local p = TomTom.profile and TomTom.profile.persistence
        return type(p) == "table" and tonumber(p.cleardistance) or ARRIVE_YARDS
    elseif mine.polestar then
        local r = Polestar.Nav and Polestar.Nav.DEFAULT_RADIUS
        return type(r) == "number" and r or ARRIVE_YARDS
    elseif mine.shortestpath then
        return 0
    end
    return ARRIVE_YARDS
end

function W:HasActive() return active ~= nil end

-- Whether WaypointUI's waypoint is still ours: not cleared there, nor replaced by another.
local function IsOurWaypointUI()
    local api = WaypointUINav()
    return api ~= nil and api.IsUserNavigationFlagged(WAYPOINTUI_FLAG)
end

-- WaypointUI keeps its waypoint over a reload or logout, but which waypoint is ours is forgotten then. Cleared as the
-- UI unloads, as TomTom's are (placed with persistent = false) and as WaypointUI does for its TomTom ones.
FP:RegisterEvent("ADDONS_UNLOADING", function()
    if IsOurWaypointUI() then pcall(WaypointUINav().ClearUserNavigation) end
end)

-- The recipe the active waypoint leads to where it is learned (W:ForRecipe set it); nil for any other waypoint.
function W:ActiveRecipe() return active and active.recipe end

-- A waypoint placed within this long of W:ForRecipe is that recipe's; its vendor lookup can take a moment.
local RECIPE_WINDOW = 10
local wanted -- { recipe ID, when asked }
function W.WantRecipe(recipeID) wanted = { recipeID, GetTime() } end

local function RefreshButton()
    local f = FP.UI and FP.UI.frame
    if f and f.clearWay then f.clearWay:SetShown(active ~= nil) end
    if f then FP.UI:QueueRefresh() end -- the recipe panel's Track Location check box follows the waypoint
end

function W:Clear()
    if not active then return end
    if active.ticker then active.ticker:Cancel() end
    if active.polestar then
        local api = PolestarAPI()
        if api then
            local ok, canceled = pcall(api.Cancel, OWNER)
            -- Cancel refuses when Polestar swapped its target table; drop it directly if it is still ours.
            local N = Polestar.Nav
            local t = N and N.GetTarget and N.GetTarget()
            if not (ok and canceled) and t and t.label == active.title and N.IsOverride and N.IsOverride() and N.ReleaseTarget then
                pcall(N.ReleaseTarget)
            end
        end
    elseif active.shortestpath then
        pcall(ShortestPathAPI().Cancel, OWNER) -- clears only a journey of ours; it refuses once ours is gone
    elseif active.waypointui then
        if IsOurWaypointUI() then pcall(WaypointUINav().ClearUserNavigation) end
    elseif _G.TomTom and TomTom.RemoveWaypoint then
        pcall(TomTom.RemoveWaypoint, TomTom, active.uid)
    end
    active = nil
    RefreshButton()
end

-- Right-clicking Polestar's arrow clears our waypoint, like its own "mark done" on travel legs.
local arrowHooked
local function HookArrow()
    local arrow = _G.PolestarNavArrow
    if arrowHooked or not (arrow and arrow.HookScript) then return end
    arrowHooked = true
    arrow:HookScript("OnMouseUp", function(_, button)
        if button == "RightButton" and active and active.polestar then
            W:Clear()
            GameTooltip:Hide()
            -- Redraw at once so the clear hint disappears without moving the mouse.
            local onEnter = arrow:IsShown() and arrow:IsMouseOver() and arrow:GetScript("OnEnter")
            if onEnter then onEnter(arrow) end
        end
    end)
    arrow:HookScript("OnEnter", function()
        if active and active.polestar then
            FP.UI.AddHint(GameTooltip, L["Right-click: clear the ProfessionsForever waypoint"])
            GameTooltip:Show()
        end
    end)
end

-- Polestar's route to our waypoint, printed once when it has more than one step. Polestar.Nav.GetRoute and its
-- ROUTE_CHANGED message (Polestar.On / Off) are Polestar internals, not its public API, so a Polestar update can
-- take them away; the route is then just not printed.
local routeHandle
local function StopRouteWatch()
    if routeHandle then
        Polestar.Off(routeHandle)
        routeHandle = nil
    end
end

local function PrintRoute(legs, title)
    if #legs < 2 then return end
    FP:Print(L["Route to %s:"]:format(title))
    for i, leg in ipairs(legs) do print(("   %d. %s"):format(i, leg.label or "?")) end
end

-- Runs after the caller's own chat line, so the route follows it. The route is usually planned already (Polestar
-- plans as the target is set); when it isn't, it is printed with the first plan that arrives for this waypoint.
local function WatchRoute(mine, title)
    StopRouteWatch()
    if not FP.db.printRoutes then return end
    local N = Polestar.Nav
    if not (type(N.GetRoute) == "function" and type(Polestar.On) == "function" and type(Polestar.Off) == "function") then return end
    C_Timer.After(0, function()
        if active ~= mine then return end
        -- On a flight or in a fight Polestar plans later and still holds the route to its last target: a route is
        -- ours only when its last leg carries our title (the walk into the target is labeled with the target's).
        local legs = N.GetRoute()
        if legs and legs[#legs] and legs[#legs].label == title then return PrintRoute(legs, title) end
        routeHandle = Polestar.On("ROUTE_CHANGED", function(planned)
            if active ~= mine then return StopRouteWatch() end
            if not planned then return end
            StopRouteWatch()
            PrintRoute(planned, title)
        end)
    end)
end

-- [trainer entry] = its NPC id: W:TrainersFor hands the entries out as they are stored, and those carry no id.
local trainerIds = setmetatable({}, { __mode = "k" })
W.trainerIds = trainerIds

-- The NPC a candidate stands for, for a navigator that marks it (Shortest Path Forever): a vendor, trainer or
-- banker, or the creature that drops a recipe. None for a quest (its id is the quest's), an object, or a dungeon's
-- entrance standing in for what is inside.
local function NpcOf(pick)
    if pick.quest or pick.kind == "O" or pick.dungeon then return end
    return pick.id or trainerIds[pick]
end
W.NpcOf = NpcOf

-- Says in chat that the navigator refused the waypoint.
local function Refused(nav)
    for _, n in ipairs(NAVIGATORS) do
        if n.key == nav then FP:Print(L["%s didn't take the waypoint."]:format(n.name)) end
    end
end

-- `npc` is the ID of the NPC standing there, when there is one. Returns whether the waypoint was placed; when the
-- navigator refuses it, chat says so.
local function Place(uiMap, x, y, title, npc)
    W:Clear()
    local nav = Navigator()
    local mine
    if nav == "polestar" then
        if not PolestarAPI().Navigate(OWNER, uiMap, x, y, title) then return Refused(nav) end
        mine = { polestar = true, title = title }
        HookArrow()
    elseif nav == "shortestpath" then
        -- It takes no journey in combat, with its journeys turned off, or where the player has no map position.
        -- With `npc` it marks that NPC's nameplate while the journey runs, and takes the floor the NPC stands on.
        local ok, took = pcall(ShortestPathAPI().NavigateRoute, OWNER, { { map = uiMap, x = x, y = y, title = title, npc = npc } })
        if not (ok and took) then
            FP:Print(L[InCombatLockdown() and "Shortest Path Forever takes no waypoint in combat. Set it again after the fight."
                or "Shortest Path Forever didn't take the waypoint. Its journeys may be turned off in its settings."])
            return
        end
        mine = { shortestpath = true }
    elseif nav == "tomtom" then
        -- No clear or arrival distance: TomTom's own settings apply.
        local uid = TomTom:AddWaypoint(uiMap, x, y, { title = title, persistent = false, crazy = true })
        if not uid then return Refused(nav) end
        mine = { uid = uid }
    elseif nav == "waypointui" then
        local ok, placed = pcall(WaypointUINav().NewUserNavigation,
            { name = title, mapID = uiMap, x = x * 100, y = y * 100, flags = WAYPOINTUI_FLAG })
        if not (ok and placed) then return Refused(nav) end
        mine = { waypointui = true }
    else
        return
    end
    if wanted and GetTime() - wanted[2] <= RECIPE_WINDOW then mine.recipe = wanted[1] end
    wanted = nil
    active = mine
    RefreshButton()
    if mine.polestar then WatchRoute(mine, title) end
    local tc, tx, ty = WorldPos(uiMap, x, y)
    local yards = ArriveYards(mine)
    mine.ticker = C_Timer.NewTicker(1, function()
        if active ~= mine then return end
        -- Cleared or replaced in WaypointUI: ours is gone (W:Clear leaves another waypoint there alone).
        if mine.waypointui and not IsOurWaypointUI() then return W:Clear() end
        -- Shortest Path Forever's journey of ours is over: arrived, cleared there, or replaced by another.
        if mine.shortestpath and not ShortestPathAPI().CurrentStop(OWNER) then return W:Clear() end
        local pc, px, py = PlayerWorldPos()
        if yards > 0 and pc and pc == tc and sqrt((px - tx) ^ 2 + (py - ty) ^ 2) <= yards then W:Clear() end
    end)
    return true
end
W.Place = Place

-- "Name in Zone" for waypoint titles and chat; just the name when the zone isn't known.
function W.Where(name, area)
    return area and L["%s in %s"]:format(name, area) or name
end

-- Places a pick from PickNearest and prints nearKey (distance appended as its last argument) or farKey.
function W.PlaceNearest(pick, dist, title, nearKey, farKey, ...)
    if not Place(pick.uiMap, pick.x, pick.y, title, NpcOf(pick)) then return end
    local args = { ... }
    if dist then args[#args + 1] = dist end
    FP:Print(L[dist and nearKey or farKey]:format(unpack(args)))
end

-- Places a waypoint at one of `cands` ({ uiMap, x, y, name or npc, area or zone }, in the order to offer them: the
-- nearest first) and says in chat who it leads to and how far that is. `key` names what the waypoint is for: asked
-- again for the same key while that waypoint stands, the next one is taken, and after the last the first again, so
-- a place the nearest-first order can't know is out of reach (a level 10 and the Defias Profiteer) is clicked past.
-- `title(where)` is the waypoint's title, `what` an optional lead for the chat line ("Coal: Name in Zone"), and
-- `nameOf(pick)` the name of a candidate that carries none. With `stay`, asking again keeps the one it is on.
-- Returns the candidate, or nil when the navigator didn't take the waypoint.
function W.PlaceNext(key, cands, title, what, stay)
    local n = #cands
    local at = active and active.cycle == key and (stay and math.min(active.at, n) or active.at % n + 1) or 1
    local pick = cands[at]
    local where = W.Where(pick.name or pick.npc or "?", pick.area or pick.zone)
    if not Place(pick.uiMap, pick.x, pick.y, title(where, pick), NpcOf(pick)) then return end
    active.cycle, active.at, active.pick = key, at, pick
    local dist = W.DistanceTo(pick)
    local text = what and ("%s: %s"):format(what, where) or where
    if n > 1 then
        FP:Print(dist and L["Waypoint set: %s (about %d yards). %d of %d: click again for the next."]:format(text, dist, at, n)
            or L["Waypoint set: %s (on another continent). %d of %d: click again for the next."]:format(text, at, n))
    else
        FP:Print(dist and L["Waypoint set: %s (about %d yards)"]:format(text, dist) or L["Waypoint set: %s (on another continent)"]:format(text))
    end
    return pick
end

-- Where a rare spawn vendor's spot leads now: the place of its that the standing waypoint was clicked on to (W.PlaceNext),
-- else the spot itself. For what points at the vendor besides the navigator (Recipe Scout's arrow and distance).
function W.SpotPlace(spot)
    local pick = spot.rare and active and active.pick
    return pick and not pick.quest and pick.id == spot.id and pick or spot
end

-- A copy of `cands` nearest first (W.SortNearest), for lists that are kept and must not be reordered.
function W.Nearest(cands) return W.SortNearest({ unpack(cands) }) end

---------------------------------------------------------------------------
-- Helpers shared by the vendor, trainer and banker files, most of them for Questie
---------------------------------------------------------------------------
function W.HasWord(text, word)
    return text:find("%f[%a]" .. word:gsub("%p", "%%%0") .. "%f[%A]") ~= nil
end

function W.Friendly(db, npcId)
    local faction = db.QueryNPCSingle(npcId, "friendlyToFaction")
    return faction == nil or db.IsFriendlyToPlayer(faction)
end

-- One spot per area the NPC spawns in, as map fractions.
function W.Spawns(db, zoneDB, npcId)
    local out = {}
    for areaId, points in pairs(db.QueryNPCSingle(npcId, "spawns") or {}) do
        local uiMap, pt = zoneDB:GetUiMapIdByAreaId(areaId), points[1]
        if uiMap and uiMap ~= 0 and pt then -- map 0 marks areas Questie never displays
            out[#out + 1] = { uiMap = uiMap, x = pt[1] / 100, y = pt[2] / 100, area = C_Map.GetAreaInfo(areaId) }
        end
    end
    return out
end

function W.NpcID()
    local guid = UnitGUID("npc")
    -- Checked before anything tests the GUID: inside a dungeon the game keeps the NPC's identity from addons.
    if issecretvalue(guid) then return end
    return guid and tonumber((select(6, strsplit("-", guid))))
end

-- Where you are standing (you're next to the NPC), else Questie's spawn where the game gives no position (instances).
function W.NpcLocation(npcId)
    local map, x, y = PlayerMapPos()
    if map then return map, x, y end
    local db, zoneDB = Questie()
    local spot = db and W.Spawns(db, zoneDB, npcId)[1]
    if spot then return spot.uiMap, spot.x, spot.y end
end

-- Questie scans run over several frames so the client doesn't hitch. onFound(name, id) is called for each name keep() accepts.
local CHUNK = 3000
local function Scan(db, pointerKey, queryKey, field, keep, onFound, onDone)
    local pointers, query, id = db[pointerKey], db[queryKey], nil
    local function Step()
        for _ = 1, CHUNK do
            id = next(pointers, id)
            if not id then return onDone() end
            local name = query(id, field)
            if name and keep(name) then onFound(name, id) end
        end
        C_Timer.After(0, Step)
    end
    Step()
end

-- Only the names the lookups can match are kept; indexing all of Questie's items and NPCs costs megabytes.
W.RECIPE_PREFIXES = { "Recipe", "Plans", "Pattern", "Schematic", "Formula", "Manual", "Design", "Technique", "Book" }
local recipePrefix = {}
for _, p in ipairs(W.RECIPE_PREFIXES) do recipePrefix[p] = true end

local INDEX_SOURCES = { -- kind = { Questie pointer table, query function, field indexed, name filter }
    item = { "ItemPointers", "QueryItemSingle", "name", function(name)
        return recipePrefix[name:match("^(%a+): ")] == true
    end },
}

local indexes = {} -- [kind] = { map = name -> ids | nil, building = bool, waiting = {} }
W.indexes = indexes

function W.Index(kind, db, onDone)
    local st = indexes[kind]
    if not st then st = { waiting = {} } indexes[kind] = st end
    if st.map then if onDone then onDone() end return end
    if onDone then st.waiting[#st.waiting + 1] = onDone end
    if st.building then return end
    st.building = true
    local map = {}
    local pointerKey, queryKey, field, keep = unpack(INDEX_SOURCES[kind])
    Scan(db, pointerKey, queryKey, field, keep, function(name, id)
        local list = map[name]
        if not list then list = {} map[name] = list end
        list[#list + 1] = id
    end, function()
        st.map, st.building = map, false
        for _, fn in ipairs(st.waiting) do fn() end
        wipe(st.waiting)
    end)
end

-- Same, announcing the wait. Without Questie there is nothing to build and onDone runs at once.
function W.Search(kind, db, onDone)
    if not db then return onDone() end
    FP:Print(L["Searching Questie's database..."])
    W.Index(kind, db, onDone)
end

-- Ids of the NPCs with exactly this name; the NPC names are not indexed, only the asked-for ones are remembered.
local npcsByName = {}
function W.SearchNpc(db, name, onDone)
    if npcsByName[name] then return onDone(npcsByName[name]) end
    FP:Print(L["Searching Questie's database..."])
    local ids = {}
    Scan(db, "NPCPointers", "QueryNPCSingle", "name", function(n) return n == name end,
        function(_, id) ids[#ids + 1] = id end,
        function() npcsByName[name] = ids onDone(ids) end)
end
