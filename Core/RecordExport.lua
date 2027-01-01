local addonName, FP = ...

-- What this account recorded in game, as one string to copy out and send in, so it can be merged into the data the
-- addon ships: the trainers, bankers and vendors met, what trainers teach and ask, the quests seen giving a recipe,
-- the items the server has not let anyone see yet, and the disenchant results. Nothing about the characters: no
-- names, inventory or queues. tools/decode_export.py reads the string back into a file tools/merge_npcs.lua takes.
local Export = {}
FP.RecordExport = Export

-- The string is "PF!<string version>!<length>!<packed data>!PF". The version says how the rest is packed, so a later
-- change of it can still be read. The length is the packed data's character count and "!PF" marks its end, so a
-- copy that lost its end or a piece of its middle is told apart from a whole one, and text after it is left out.
local PREFIX, SUFFIX = "PF!1!", "!PF"
-- The recording format: raised by hand when what an NPC's entry holds changes, so recordings can be told apart by
-- what they know and not by the addon version that made them.
local FORMAT = 1
local KEYS = { "trainers", "bankers", "vendors", "trainerRecipes", "trainerNot", "trainerLearn", "trainerRanks",
    "questRecipes", "hiddenItems", "deObserved" }

-- A random id for this install, made at the first export and kept (it has no default, so resetting the options
-- leaves it). It says nothing of the account: tools/merge_npcs.lua counts how many players recorded a thing, and by
-- this two strings from one player count once.
local function InstallId()
    if not FP.db.exportId then
        local parts = {}
        for i = 1, 4 do parts[i] = ("%04x"):format(math.random(0, 65535)) end
        FP.db.exportId = table.concat(parts)
    end
    return FP.db.exportId
end

-- The string: the tables as saved, with the addon version, game build and client language that sent them (NPC and
-- zone names are in that language), the install's id and the time, by which the newer of one player's two is told.
function Export:Text()
    local data = {}
    for _, key in ipairs(KEYS) do data[key] = FP.db[key] end
    local payload = { format = FORMAT, ver = C_AddOns.GetAddOnMetadata(addonName, "Version"),
        build = tonumber((select(2, GetBuildInfo()))), locale = GetLocale(), id = InstallId(), time = time(), data = data }
    local packed = C_EncodingUtil.EncodeBase64(C_EncodingUtil.CompressString(C_EncodingUtil.SerializeCBOR(payload)))
    return PREFIX .. #packed .. "!" .. packed .. SUFFIX
end
