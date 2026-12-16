-- Prints the leveling route Core/Guide.lua works out for every profession, from the shipped Data files, for
-- reading against what is known of each profession. A new character: skill 1, nothing learned, no talents, no
-- specialization, no prices (the route with the fewest crafts), trainer recipes and the ones a vendor sells with no
-- limit on its supply. Outside the game a craft is taken to make one item, so the counts of parts are rough where a
-- recipe makes more (the game gives the real number).
--
-- Usage: luajit tools/route_report.lua [skill line ID] [from] [to]
--   Recipe names come from the newest SpellName.csv that tools/gen_recipes.py cached; without one, spell IDs show.
local root = (arg[0]:match("^(.*)/tools/[^/]*$") or ".")
local FP, NAMES, Name = dofile(root .. "/tools/route_env.lua")(root)
local guesses = 0
local RANK_NAMES = { "Apprentice", "Journeyman", "Expert", "Artisan" }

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
