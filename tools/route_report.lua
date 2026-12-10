-- Prints the leveling route Core/Guide.lua works out for every profession, from the shipped Data files, for
-- reading against what is known of each profession. A new character: skill 1, nothing learned, no talents, no
-- specialization, no prices (the route with the fewest crafts), trainer recipes and the ones a vendor sells with no
-- limit on its supply. Outside the game a craft is taken to make one item, so the counts of parts are rough where a
-- recipe makes more (the game gives the real number).
--
-- Usage: luajit tools/route_report.lua [skill line ID] [from] [to]
--   Recipe names come from the newest SpellName.csv that tools/gen_recipes.py cached; without one, spell IDs show.
local root = (arg[0]:match("^(.*)/tools/[^/]*$") or ".")
local FP = {}

local function Load(path)
    local chunk, err = loadfile(root .. "/" .. path)
    if not chunk then error(err, 0) end
    chunk("ProfessionsForever", FP)
end
for _, path in ipairs({ "Data/Cooldowns.lua", "Data/Recipes.lua", "Data/RecipeSources.lua", "Data/Npcs.lua", "Core/ReagentUses.lua" }) do Load(path) end
local guesses = 0

-- Core/Recipes.lua needs the game; this is its SkillUpChance.
FP.Recipes = {}
function FP.Recipes:SkillUpChance(recipeID, skill, bonus)
    local yellow, gray = FP.RecipeYellow[recipeID], FP.RecipeGray[recipeID]
    if not yellow then return end
    if skill < yellow then return 1 end
    if skill >= gray then return 0 end
    return math.min(1, (gray - skill) / (gray - yellow) + (bonus or 0))
end
-- Waypoints/WaypointTrainers.lua needs the game; this is its TrainerLearn without a character's own recordings.
FP.Waypoint = {}
function FP.Waypoint.TrainerLearn(recipeID)
    local seen = FP.NpcData.trainerLearn[recipeID]
    if seen then return seen[1], seen[2], true end
    local learn = FP.RecipeTrainerLearn[recipeID]
    if learn then return learn[1], learn[2], learn[3] or false end
end
-- Outside the game any vendor the data lists without a limited supply counts as one that always has the recipe.
function FP.Waypoint.SteadyVendor(recipeID)
    return (FP.RecipeSources[recipeID] or ""):find("V%l:") ~= nil
end
function FP.Waypoint.HasTrainer(recipeID)
    return (FP.RecipeSources[recipeID] or ""):find("T%l:") ~= nil or FP.NpcData.trainerRecipes[recipeID] ~= nil
end
-- Core/Professions.lua makes frames as it loads; this is its LineRecipes.
function FP.LineRecipes(skillLine)
    local ids = {}
    for id in (FP.RecipeLines[skillLine] or ""):gmatch("%d+") do ids[#ids + 1] = tonumber(id) end
    return ids
end
FP.Alts = { OnRemove = function() end } -- Alts/AltInventory.lua: no characters are removed here
function FP.RecipeHidden() return false end -- outside the game no item is hidden (Core/Core.lua)
function FP.RecipeOtherFaction(recipeID) return FP.RecipeFaction[recipeID] == "H" end -- the report is an Alliance character's
Load("Core/Guide.lua")

local NAMES = { [129] = "First Aid", [164] = "Blacksmithing", [165] = "Leatherworking", [171] = "Alchemy", [185] = "Cooking",
    [186] = "Mining", [197] = "Tailoring", [202] = "Engineering", [333] = "Enchanting" }
local RANK_NAMES = { "Apprentice", "Journeyman", "Expert", "Artisan" }

local spellNames = {}
local function LoadSpellNames()
    local home = os.getenv("HOME") or ""
    local list = io.popen('ls -d "' .. home .. '"/.cache/threelightslib/wago/*/SpellName.csv 2>/dev/null')
    local newest
    for line in list:lines() do newest = line end
    list:close()
    if not newest then return end
    for line in io.lines(newest) do
        local id, name = line:match('^(%d+),"?(.-)"?%s*$')
        if id then spellNames[tonumber(id)] = name:gsub('""', '"') end
    end
end
LoadSpellNames()

local function Name(recipeID) return spellNames[recipeID] or ("spell " .. recipeID) end

local function Report(skillLine, from, to)
    local route = FP.Guide:Route({ skillLine = skillLine, from = from, to = to, maxRank = 0, bonus = 0,
        known = function() return false end, hasSpec = function() return false end, made = function() return 1 end })
    print(("== %s, %d to %d: about %d crafts"):format(NAMES[skillLine] or skillLine, from, to, math.ceil(route.crafts)))
    for _, s in ipairs(route.steps) do
        if s.kind == "rank" then
            print(("   %3d       Train %s (to %d)%s"):format(s.skill, RANK_NAMES[s.rank], s.cap,
                s.level > 0 and (", character level " .. s.level) or ""))
        elseif s.kind == "gap" then
            print(("   %3d - %3d no recipe gives a skill up"):format(s.from, s.to))
        else
            if s.guess then guesses = guesses + 1 end
            print(("   %3d - %3d %4d x %s%s%s"):format(s.from, s.to, math.ceil(s.crafts - 1e-6), Name(s.recipeID),
                s.tool and "  (a tool the later steps need)" or s.kind == "part" and "  (parts for later steps)" or "",
                ("  [%s, yellow %d, gray %d]"):format(not s.learnSkill and "starts known"
                    or ((s.how or "trainer") .. (s.guess and " skill about %d?" or " skill %d")):format(s.learnSkill),
                    FP.RecipeYellow[s.recipeID], FP.RecipeGray[s.recipeID])))
        end
    end
    print("")
end

local only = tonumber(arg[1])
local from, to = tonumber(arg[2]) or 1, tonumber(arg[3]) or 300
local lines = {}
for line in pairs(NAMES) do lines[#lines + 1] = line end
table.sort(lines, function(a, b) return NAMES[a] < NAMES[b] end)
for _, line in ipairs(only and { only } or lines) do Report(line, from, to) end
if guesses > 0 then
    print(guesses .. " steps are marked \"about N?\": the trainer's skill for the recipe is only known from 1.12, where it is")
    print("above the skill Forever turns the recipe yellow at, so it is estimated.")
end
