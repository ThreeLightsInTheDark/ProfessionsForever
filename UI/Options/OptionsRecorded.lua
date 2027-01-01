local _, FP = ...
local L = FP.L
local UI = FP.UI
local O = FP.Options

-- The Recorded Data page: what this account recorded as a string to send in (Core/RecordExport.lua).
function O.BuildRecorded(page)
    O.Section(page, L["Recorded Data"])
    O.Note(page, L["The trainers, vendors, bankers and disenchant results you recorded, as one string to send to the addon's author for the next version's data. It holds no character names or inventory. Press Ctrl+C in the window that opens, then paste it in Discord."])
    O.ActionButton(page, L["Export Recorded Data"], 200, function() UI:ShowCopy(L["Export Recorded Data"], FP.RecordExport:Text(), true) end)
end
