local _, FP = ...
local L = FP.L
local UI = FP.UI
local O = FP.Options

-- The Linked Accounts page (General): name a character of another of your WoW accounts, and the accounts linked so
-- far, each with the characters it sent and how long ago, then the names still waited for (Alts/AccountLink.lua).
local ROW_H = 24
local LINK_W = 60

function O.BuildLink(page)
    local Link = FP.Link
    O.Section(page, L["Linked Accounts"])
    O.Note(page, L["Link two of your WoW accounts so each sees what the other's characters know. Log in a character on both accounts at the same time, then enter each one's name on the other. The name is the full name, first and last."])
    O.Note(page, L["Linking may not work on a trial account."])

    local label = O.Label(page, L["Character Name"])
    local box
    local function Submit()
        if Link:Request(box:GetText()) then box:SetText("") end
    end
    -- The box and its button together are as wide as any other control, so they end where the others do.
    box = UI:Edit(page, O.CTRL_W - LINK_W - 6, 22, { maxLetters = 48, onEnter = Submit })
    box:SetPoint("LEFT", page, "TOPLEFT", O.CTRL_X, page.y - O.ROW_H / 2)
    local go = UI:Button(page, L["Link"], LINK_W, 22, Submit)
    go:SetPoint("LEFT", box, "RIGHT", 6, 0)
    O.AddSearchEntry(page, box, label)
    page.y = page.y - O.ROW_H

    O.Section(page, L["Linked"])
    local top = page.y
    -- One gray line when there is nothing to list.
    local note = UI:Text(page, -1)
    note:SetPoint("RIGHT", page, "RIGHT", -8, 0)
    note:SetJustifyH("LEFT")
    note:SetWordWrap(true)
    note:SetTextColor(0.6, 0.6, 0.6)
    page.y = top - ROW_H

    local rows = {}
    local function Row(i)
        local row = rows[i]
        if row then return row end
        row = CreateFrame("Frame", nil, page)
        row:SetHeight(ROW_H)
        row:SetPoint("TOPLEFT", page, "TOPLEFT", O.LABEL_X, top - (i - 1) * ROW_H)
        row:SetPoint("RIGHT", page, "RIGHT", -8, 0)
        row.unlink = O.ResetButton(row, L["Unlink"], 150, function() Link:Unlink(row.id) end)
        row.unlink:SetHeight(20)
        row.unlink:SetPoint("RIGHT", 0, 0)
        UI:Tooltip(row.unlink, L["Forgets this account and its characters here. Unlink on the other account too."])
        -- A character's row has when it was last received where an account's row has its button.
        row.age = UI:Text(row, -1, "RIGHT")
        row.age:SetPoint("RIGHT", 0, 0)
        row.age:SetTextColor(0.6, 0.6, 0.6)
        -- A waited-for name's row has an x: nothing is lost by it, so one click does it.
        row.cancel = UI:Button(row, "x", 20, 18, function() Link:Cancel(row.name) end)
        row.cancel:SetPoint("RIGHT", 0, 0)
        UI:Tooltip(row.cancel, L["Stop waiting for this character."])
        row.text = UI:Text(row, 0)
        row.text:SetPoint("RIGHT", row.unlink, "LEFT", -6, 0)
        row.text:SetJustifyH("LEFT")
        row.text:SetWordWrap(false)
        rows[i] = row
        return row
    end

    -- An account's row (kind nil), one of its characters under it ("character"), or a name waited for ("waiting").
    local function Fill(i, id, text, kind, age)
        local row = Row(i)
        row.id = id
        row.text:SetPoint("LEFT", kind == "character" and 16 or 0, 0)
        row.text:SetText(text)
        row.unlink:SetShown(not kind)
        row.age:SetShown(kind == "character")
        row.age:SetText(age or "")
        row.cancel:SetShown(kind == "waiting")
        row:Show()
        return row
    end

    local function Refresh()
        local names = Link:Waiting()
        local accounts = Link:Accounts()
        local none = #names == 0 and #accounts == 0
        note:SetText(none and L["No linked accounts."] or "")
        local n, now = 0, GetServerTime()
        for _, account in ipairs(accounts) do
            n = n + 1
            Fill(n, account.id, L["%s's account"]:format(account.name))
            local characters = Link:Characters(account.id)
            for _, c in ipairs(characters) do
                n = n + 1
                Fill(n, account.id, FP.Alts:Colored(c.class, c.name), "character",
                    L["Updated %s ago"]:format(FP.Cooldowns.Format(now - c.synced)))
            end
            if #characters == 0 then
                n = n + 1
                Fill(n, account.id, "|cff999999" .. L["No characters received yet."] .. "|r", "character")
            end
        end
        for _, name in ipairs(names) do
            n = n + 1
            Fill(n, nil, "|cff999999" .. L["Waiting for: %s"]:format(name) .. "|r", "waiting").name = name
        end
        for i = n + 1, #rows do rows[i]:Hide() end
        note:SetPoint("TOPLEFT", O.LABEL_X, top - n * ROW_H - 4)
        -- The page is a scroll frame's content: it grows with the list.
        page:SetHeight(-top + (n + (none and 1 or 0)) * ROW_H)
    end
    O.AddRefresher(Refresh)
    Link.onChange = Refresh
end
