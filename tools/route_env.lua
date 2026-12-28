-- What tools/route_report.lua and tools/route_prices.lua share: the shipped Data files and Core/Guide.lua loaded
-- outside the game, with stand-ins for what the route asks of the rest of the addon. A new Alliance character:
-- nothing learned, no talents, no specialization, trainer recipes and the ones a vendor sells with no limit on its
-- supply. Outside the game a craft is taken to make one item.
--
-- Returns a function (root, before, patch): `root` is the repository's folder, `before(FP, Load)` runs ahead of
-- Core/Guide.lua (for more stand-ins; Load(path) loads one of the addon's files) and `patch(source)` may change that file's text as it is loaded. It gives
-- FP, the professions' names by skill line, and Name(recipeID).
return function(root, before, patch)
    local FP = {}

    local function Load(path)
        local chunk, err = loadfile(root .. "/" .. path)
        if not chunk then error(err, 0) end
        chunk("ProfessionsForever", FP)
    end
    for _, path in ipairs({ "Data/Cooldowns.lua", "Data/Recipes.lua", "Data/RecipeSources.lua", "Data/Npcs.lua", "Core/ReagentUses.lua" }) do Load(path) end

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
    function FP.RecipeNotInGame(recipeID) return FP.RecipesNotInGame[recipeID] ~= nil end -- and no vendor has been met
    function FP.RecipeOtherFaction(recipeID) return FP.RecipeFaction[recipeID] == "H" end -- the report is an Alliance character's
    if before then before(FP, Load) end
    local file = assert(io.open(root .. "/Core/Guide.lua"))
    local source = file:read("*a")
    file:close()
    assert(loadstring(patch and patch(source) or source, "@Core/Guide.lua"))("ProfessionsForever", FP)
    local NAMES = { [129] = "First Aid", [164] = "Blacksmithing", [165] = "Leatherworking", [171] = "Alchemy", [185] = "Cooking",
        [186] = "Mining", [197] = "Tailoring", [202] = "Engineering", [333] = "Enchanting" }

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
    return FP, NAMES, Name
end
