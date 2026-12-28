local _, FP = ...
local L = FP.L
local UI = FP.UI
local O = FP.Options

-- The About page's links. A row with an empty URL still shows, so the place for it is visible.
local LINKS = {
    { label = "Discord", url = "https://discord.gg/Ay4E5GEhA2" },
    { label = "Issue Tracker", url = "https://github.com/ThreeLightsInTheDark/ProfessionsForever/issues" },
    { label = "Donate", url = "https://ko-fi.com/professionsforever" },
}

local WORKS_WITH = {
    { "Auctionator, Advanced Market Tool", "prices and cost totals" },
    { "Syndicator", "live bank counts and other characters' inventory" },
    { "Questie", "vendor locations" },
    { "Polestar, Shortest Path Forever, WaypointUI & TomTom", "waypoints" },
    { "EllesmereUI", "window skin" },
}


local DATA_CREDITS = {
    { "cmangos classic-db (GPL-3.0)", "trainers, vendors and bankers" },
    { "ForeverTDB (GPL-2.0 or later)", "trainers added in Forever" },
    { "forever-db (GPL-3.0), QuestieDB", "recipe vendors, drops and quest rewards" },
    { "Data from ForeverDB.net (https://foreverdb.net)", "recipe vendors, drops and quests seen in Forever" },
    { "Forever Drop Tables contributors (CC BY-SA 4.0)", "drops counted in Forever" },
    { "wago.tools", "recipe, skill and map data" },
}

-- The table's texts translated, for the library's About page and AddOns list entry.
local function Translated(list)
    local out = {}
    for i, a in ipairs(list) do out[i] = { a[1], L[a[2]] } end
    return out
end

-- What the About page and the AddOns list entry show.
local function About()
    local links = {}
    for i, link in ipairs(LINKS) do links[i] = { L[link.label], link.url } end
    return { icon = FP.ICON, button = { label = L["What's New"], onClick = function() UI:ShowWhatsNew() end },
        links = links, worksWith = Translated(WORKS_WITH), data = Translated(DATA_CREDITS) }
end

function O.BuildAbout(page) O.AboutPage(page, About()) end

-- Adds an entry to Blizzard's AddOns settings list: the same About content, plus a button that opens the options window.
function O:RegisterSettings() self:RegisterAddOnsPanel(About()) end
