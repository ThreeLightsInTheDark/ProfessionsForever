if GetLocale() ~= "ruRU" then return end

local _, FP = ...
local L = FP.L

L["Used in: %s"] = "Используется в: %s"
L["Show Professions That Use the Reagent"] = "Показывать профессии для реагента"
L["List the professions with recipes that use this item."] = "Показывает профессии, в рецептах которых используется предмет."
L["[tracked]"] = "[трек]"
L["Mark Tracked Recipes"] = "Отмечать отслеживаемые рецепты"
L["Mark professions with a tracked recipe that uses this item."] = "Отмечает профессии, если реагент нужен для отслеживаемого рецепта."
L["Mark Favorite Recipes"] = "Отмечать избранные рецепты"
L["Show a star if a favorite recipe uses this reagent."] = "Ставит звёздочку, если реагент нужен для избранного рецепта."
