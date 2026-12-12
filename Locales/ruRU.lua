if GetLocale() ~= "ruRU" then return end

local _, FP = ...
local L = FP.L

L["Used in: %s"] = "Используется в: %s"
L["Show Professions That Use the Reagent"] = "Показывать профессии для реагента"
L["List the professions with recipes that use this item."] = "Показывает профессии, в рецептах которых используется предмет."
L["Mark Queued Reagents"] = "Отмечать реагенты из очереди"
L["Mark professions whose recipes in your crafting queue need this reagent."] = "Ставит оранжевый значок списка, если реагент нужен для рецепта в очереди изготовления."
L["Mark Tracked Reagents"] = "Отмечать реагенты из трекера целей"
L["Mark professions whose recipes in the objective tracker need this reagent."] = "Ставит голубую галочку, если реагент нужен для рецепта в трекере целей WoW."
L["Mark Favorite Recipes"] = "Отмечать избранные рецепты"
L["Show a star if a favorite recipe uses this reagent."] = "Ставит звёздочку, если реагент нужен для избранного рецепта."
