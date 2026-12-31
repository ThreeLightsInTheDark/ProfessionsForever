--[[
Linked accounts: two of the player's WoW accounts that share what their characters know while both are online.

An addon reads only its own account's saved variables, so nothing crosses accounts unless the accounts talk to each
other in game. They do so with whispered addon messages, which is why linking takes a character of each account
online at the same time.

Linking is mutual: the player names a character of the other account on each side (Options, General, Linked
Accounts, or /pf link <name>). Nothing is ever shown to a player who was only named by someone else, so a stranger
can't make a window or a chat line appear.
  FP.db.accountId                  this account's id, made at the first login
  FP.db.linkedAccounts[account id] = { secret, k = this side's half of it, names = { character name, ... },
                                       name = the character it was linked through }
Each side makes half of the secret; the whole is both halves, the lower account id's first. Every message after
the link carries it, so only the linked account is listened to.

One side can lose its half (a reload while waiting) or unlink and link again, and then makes a new one. A request
from a character already known to belong to a linked account is therefore taken as that account's new half, and
answered with this side's, so both end up with the same secret again.

A message is a table, serialized with AceSerializer and compressed with LibDeflate. Addon messages sent together do
not arrive in the order they were sent, so the text is cut into numbered parts here, each sent on its own through
AceComm a moment after the one before, and put together by number where they arrive:
  <session>:<message>:<part>:<parts>:<text>   session: made at each login; message: counted up from 1
The messages:
  R  { id, k, names, reply }   a link request: the sender's account id, its half of the secret and its characters
  H  { id, s, names, reply }   hello from a linked account: its id, the secret and its characters. Sent at login to
                               every character of the other account, since only the game knows which one is online;
                               the one that is answers, and each side then sends all it has
  D  { id, s, key, c, pd }     one character of the sender's account: its record key and c = { name, realm, class,
                               faction, professions, known, cooldowns }, as those are kept in FP.db.characters. pd =
                               { [skill line] = FP.db.professionData's entry } goes with a full send only, and is
                               taken where this account has none.

What is received is kept as a character record like any other, with `account` = the account id it came from and
`synced` = the server time it was last received, so every list of "your characters" has it. Records of this account's own characters are never written from a message.
After the first exchange, the current character is sent again a few seconds after its professions, known recipes
or cooldowns change. Bags, bank and mail are not sent: Syndicator shares those between accounts.

A whisper to a character that is offline makes the game print "No player named ...". Those lines are hidden for
the characters this file whispered in the last few seconds. For a name the player typed, the addon prints its own
line in its place.

Chat messaging lockdown (boss encounters) blocks addon messages and can make incoming ones secret: outgoing messages
wait in the outbox, secret incoming ones are dropped.
]]
local _, FP = ...
local L = FP.L

local AceComm = LibStub("AceComm-3.0")
local AceSerializer = LibStub("AceSerializer-3.0")
local LibDeflate = LibStub("LibDeflate")

local Link = {}
FP.Link = Link

local PREFIX = "ProfForeverLnk"
local MAX_NAMES, MAX_NAME_LEN = 100, 64 -- the most a request may carry; a longer one is not from this addon

local pending = {}  -- [lowercase name] = { name, k }: characters the player named here, waiting for their request
local incoming = {} -- [lowercase name] = { id, k, names, name }: requests from characters not named here yet
local outbox = {}   -- { target, text, quiet }: one part each, oldest first
local inbox = {}    -- [sender] = { session, messages = { [message] = { n, got, parts } } }: parts received so far
local flushing = false
local peers = {}    -- [account id] = the character of that linked account heard from this session
local quiet = {}    -- [lowercase name] = GetTime() of the last whisper whose "No player named" line is hidden
local asked = {}    -- [lowercase name] = a name the player just typed, as typed: told if it is not online
local QUIET_SECONDS = 20
local HELLO_DELAY, RESEND_DELAY = 10, 5
local PART_SIZE, MAX_PARTS = 230, 500 -- with its numbers a part stays under the 255 bytes of one addon message
local PART_DELAY = 0.4                -- seconds between parts: sent closer together they can overtake each other
local session, sentCount              -- this login's tag (Link:Init) and the number of messages sent in it


local function Locked()
    return C_ChatInfo.InChatMessagingLockdown ~= nil and C_ChatInfo.InChatMessagingLockdown() == true
end

-- Sends the oldest part and comes back for the next.
local function Flush()
    flushing = false
    local item = outbox[1]
    if not item then return end
    flushing = true
    if Locked() then
        C_Timer.After(2, Flush)
        return
    end
    table.remove(outbox, 1)
    local lower = item.quiet and strlower(item.target)
    if lower then quiet[lower] = GetTime() end
    local onSent = lower and function() quiet[lower] = GetTime() end or nil
    Link:SendCommMessage(PREFIX, item.text, "WHISPER", item.target, "NORMAL", onSent)
    C_Timer.After(PART_DELAY, Flush)
end

-- silent: the game's line for an offline character is hidden.
local function Send(target, msg, silent)
    local text = LibDeflate:EncodeForWoWAddonChannel(LibDeflate:CompressDeflate(AceSerializer:Serialize(msg)))
    sentCount = sentCount + 1
    local parts = math.ceil(#text / PART_SIZE)
    for i = 1, parts do
        outbox[#outbox + 1] = { target = target, quiet = silent,
            text = ("%s:%x:%x:%x:%s"):format(session, sentCount, i, parts, text:sub((i - 1) * PART_SIZE + 1, i * PART_SIZE)) }
    end
    if not flushing then Flush() end
end

local function Hex16() return ("%08x%08x"):format(math.random(0, 0x7fffffff), math.random(0, 0x7fffffff)) end

local function IsHex16(v) return type(v) == "string" and v:match("^%x+$") ~= nil and #v == 16 end

-- The names of this account's characters: the ones that have logged in with the addon here. Records read from
-- Syndicator alone, or received from a linked account, are someone else's to announce.
local function OwnNames()
    local names = {}
    for _, rec in pairs(FP.db.characters) do
        if not rec.fromSyndicator and not rec.account then names[#names + 1] = rec.name end
    end
    return names
end

local function Changed()
    if Link.onChange then Link.onChange() end
end

local function SendRequest(target, k, reply)
    Send(target, { t = "R", id = FP.db.accountId, k = k, names = OwnNames(), reply = reply }, true)
end

local function Secret(k, theirId, theirK)
    return FP.db.accountId < theirId and (k .. theirK) or (theirK .. k)
end

local SendAll -- defined with the sharing below

-- Both sides have named each other: `mine` is this side's pending entry, `theirs` the other side's request.
local function Complete(lower, mine, theirs)
    FP.db.linkedAccounts[theirs.id] = {
        secret = Secret(mine.k, theirs.id, theirs.k),
        k = mine.k,
        names = theirs.names,
        name = theirs.name,
    }
    pending[lower], incoming[lower] = nil, nil
    FP:Print(L["Linked with %s's account."]:format(theirs.name))
    Changed()
    -- Both are online now: each side sends all it has.
    peers[theirs.id] = theirs.name
    SendAll(theirs.id)
end

-- Whether the sender is a character the linked account named as its own.
local function Knows(account, lower)
    if strlower(account.name) == lower then return true end
    for _, name in ipairs(account.names) do
        if strlower(name) == lower then return true end
    end
    return false
end

-- The character names a message carries, or nil when it is not a list this addon would send.
local function Names(list)
    if type(list) ~= "table" or #list > MAX_NAMES then return nil end
    local names = {}
    for i, name in ipairs(list) do
        if type(name) ~= "string" or #name > MAX_NAME_LEN then return nil end
        names[i] = name
    end
    return names
end

---------------------------------------------------------------------------
-- Sharing what this account's characters know
---------------------------------------------------------------------------
-- A character's cooldowns without `ignored`, which is each account's own choice.
local function CooldownsOf(rec)
    local out = {}
    for id, c in pairs(rec.cooldowns or {}) do
        out[id] = { name = c.name, icon = c.icon, prof = c.prof, readyAt = c.readyAt }
    end
    return out
end

-- sentLines: the professions whose category tree this send has carried already; nil sends none.
local function SendCharacter(id, key, sentLines)
    local account, rec, target = FP.db.linkedAccounts[id], FP.db.characters[key], peers[id]
    if not (account and rec and target) then return end
    local pd
    if sentLines then
        for line in pairs(rec.professions or {}) do
            if not sentLines[line] and FP.db.professionData[line] then
                pd = pd or {}
                pd[line], sentLines[line] = FP.db.professionData[line], true
            end
        end
    end
    Send(target, { t = "D", id = FP.db.accountId, s = account.secret, key = key, pd = pd, c = {
        name = rec.name, realm = rec.realm, class = rec.class, faction = rec.faction,
        professions = rec.professions, known = rec.known, cooldowns = CooldownsOf(rec),
    } }, true)
end

-- Every character of this account, to the linked account's character that is online.
function SendAll(id)
    local sentLines = {}
    for key, rec in pairs(FP.db.characters) do
        if not rec.fromSyndicator and not rec.account then SendCharacter(id, key, sentLines) end
    end
end

local function Hello(target, account, reply)
    Send(target, { t = "H", id = FP.db.accountId, s = account.secret, names = OwnNames(), reply = reply }, true)
end

-- At login: a hello to every character of each linked account. The one online answers.
local function HelloAll()
    for _, account in pairs(FP.db.linkedAccounts) do
        local said = {}
        for _, name in ipairs(account.names) do
            said[strlower(name)] = true
            Hello(name, account)
        end
        if not said[strlower(account.name)] then Hello(account.name, account) end
    end
end

-- The current character's professions, known recipes or cooldowns changed: it is sent again shortly, once for
-- however many changes come together.
local resend = false
function Link:OwnChanged()
    if resend or not next(peers) then return end
    resend = true
    C_Timer.After(RESEND_DELAY, function()
        resend = false
        local key = FP.Alts:GetCharacterKey()
        for id in pairs(peers) do SendCharacter(id, key) end
    end)
end

-- What a D message may hold, read field by field: anything else in it is left behind.
local function Str(v, max) return type(v) == "string" and #v <= (max or 200) and v or nil end
local function Num(v) return type(v) == "number" and v or nil end
local function Icon(v) return Num(v) or Str(v) end

local function ReadProfessions(t)
    local out = {}
    for line, p in pairs(type(t) == "table" and t or {}) do
        if Num(line) and type(p) == "table" and Str(p.name) then
            out[line] = { name = p.name, icon = Icon(p.icon), rank = Num(p.rank), maxRank = Num(p.maxRank),
                modifier = Num(p.modifier), bonus = Num(p.bonus), specs = Str(p.specs) }
        end
    end
    return out
end

local function ReadKnown(t)
    local out = {}
    for line, list in pairs(type(t) == "table" and t or {}) do
        if Num(line) and type(list) == "string" and not list:find("[^%d,]") then out[line] = list end
    end
    return out
end

-- old: the cooldowns kept for the character so far, for the ones ignored on this account.
local function ReadCooldowns(t, old)
    local out = {}
    for id, c in pairs(type(t) == "table" and t or {}) do
        if Num(id) and type(c) == "table" and Str(c.name) and Num(c.readyAt) then
            out[id] = { name = c.name, icon = Icon(c.icon), prof = Str(c.prof), readyAt = c.readyAt,
                ignored = old and old[id] and old[id].ignored }
        end
    end
    return out
end

local function ReadProfessionData(d)
    if type(d) ~= "table" or type(d.recipeCategory) ~= "string" or d.recipeCategory:find("[^%d,;]") then return nil end
    local categories = {}
    for id, c in pairs(type(d.categories) == "table" and d.categories or {}) do
        if Num(id) and type(c) == "table" and Str(c.name) then
            categories[id] = { name = c.name, parent = Num(c.parent), order = Num(c.order) }
        end
    end
    return { recipeCategory = d.recipeCategory, categories = categories }
end

local handlers = {}

-- The linked account a message is from, when it carries that account's secret.
local function From(msg)
    local account = IsHex16(msg.id) and FP.db.linkedAccounts[msg.id]
    return account and msg.s == account.secret and account or nil
end

function handlers.H(msg, sender)
    local account, names = From(msg), Names(msg.names)
    if not account or not names then return end
    account.names = names
    peers[msg.id] = sender
    if not msg.reply then Hello(sender, account, true) end
    SendAll(msg.id)
end

function handlers.D(msg)
    local account, key, c = From(msg), Str(msg.key), msg.c
    if not account or not key or type(c) ~= "table" or not Str(c.name) then return end
    local chars = FP.db.characters
    local rec = chars[key]
    -- Not a character removed under Options, and never one of this account's own.
    if FP.db.skipImport[key] or (rec and not rec.fromSyndicator and rec.account ~= msg.id) then return end
    if not rec then
        rec = { enabled = true, bags = {}, bank = {} }
        chars[key] = rec
    end
    rec.account, rec.synced = msg.id, GetServerTime()
    rec.name, rec.realm, rec.class, rec.faction = c.name, Str(c.realm), Str(c.class), Str(c.faction)
    rec.professions, rec.known = ReadProfessions(c.professions), ReadKnown(c.known)
    rec.cooldowns = ReadCooldowns(c.cooldowns, rec.cooldowns)
    for line, d in pairs(type(msg.pd) == "table" and msg.pd or {}) do
        if Num(line) and not FP.db.professionData[line] then FP.db.professionData[line] = ReadProfessionData(d) end
    end
    FP.Known:Invalidate()
    FP.Alts:RecordsChanged()
    FP:Changed("cooldowns")
    Changed()
end

function handlers.R(msg, sender)
    if not IsHex16(msg.id) or not IsHex16(msg.k) or msg.id == FP.db.accountId then return end
    local names = Names(msg.names)
    if not names then return end
    local lower = strlower(sender)
    local theirs = { id = msg.id, k = msg.k, names = names, name = sender }
    local mine = pending[lower]
    if not mine then
        local account = FP.db.linkedAccounts[msg.id]
        if account and Knows(account, lower) then
            account.secret, account.names = Secret(account.k, msg.id, msg.k), names
            peers[msg.id] = sender
            -- The other side linked again, having unlinked here or lost its half: it has none of this account's
            -- characters now.
            if not msg.reply then
                SendRequest(sender, account.k, true)
                SendAll(msg.id)
            end
        elseif not msg.reply then
            incoming[lower] = theirs -- kept without a word until the player names this character
        end
        return
    end
    -- A request sent before this side was named got no answer then: the other side still needs this half.
    if not msg.reply then SendRequest(sender, mine.k, true) end
    Complete(lower, mine, theirs)
end

-- One part of a message. Returns the whole text once every part of it is here.
local function Collect(text, sender)
    local tag, message, part, parts, chunk = text:match("^(%x+):(%x+):(%x+):(%x+):(.*)$")
    if not tag then return nil end
    part, parts = tonumber(part, 16), tonumber(parts, 16)
    if part < 1 or part > parts or parts > MAX_PARTS then return nil end
    if parts == 1 then return chunk end
    local from = inbox[sender]
    if not from or from.session ~= tag then -- it logged in again: what its last login left unfinished is dropped
        from = { session = tag, messages = {} }
        inbox[sender] = from
    end
    local entry = from.messages[message]
    if not entry then
        entry = { n = parts, got = 0, parts = {} }
        from.messages[message] = entry
    end
    if entry.n ~= parts or entry.parts[part] then return nil end
    entry.parts[part], entry.got = chunk, entry.got + 1
    if entry.got < parts then return nil end
    from.messages[message] = nil
    return table.concat(entry.parts)
end

local function Receive(_, text, _, sender)
    if issecretvalue(text) or issecretvalue(sender) then return end
    text = Collect(text, sender)
    if not text then return end
    local decoded = LibDeflate:DecodeForWoWAddonChannel(text)
    local inflated = decoded and LibDeflate:DecompressDeflate(decoded)
    if not inflated then return end
    local ok, msg = AceSerializer:Deserialize(inflated)
    if not ok or type(msg) ~= "table" then return end
    local fn = handlers[msg.t]
    if fn then fn(msg, sender) end
end

-- The player names a character of the other account. Returns false with nothing done when the name is empty or
-- this character's own.
function Link:Request(name)
    name = strtrim(name)
    local lower = strlower(name)
    if name == "" or lower == strlower(FP.Alts:PlayerName()) then return false end
    local mine = pending[lower] or { name = name, k = Hex16() }
    pending[lower] = mine
    asked[lower] = name
    SendRequest(name, mine.k)
    local theirs = incoming[lower]
    if theirs then
        Complete(lower, mine, theirs)
    else
        FP:Print(L["Waiting for %s. On that character, enter %s under Options, General, Linked Accounts."]:format(name, FP.Alts:PlayerName()))
        Changed()
    end
    return true
end

-- The names the player entered that the other side has not answered yet, sorted.
function Link:Waiting()
    local out = {}
    for _, entry in pairs(pending) do out[#out + 1] = entry.name end
    table.sort(out)
    return out
end

-- The player no longer waits for a name entered here: a request from that character is kept without a word again.
function Link:Cancel(name)
    pending[strlower(name)], asked[strlower(name)] = nil, nil
    Changed()
end

-- The linked accounts as { id, name }, sorted by name. name: the character it was linked through.
function Link:Accounts()
    local out = {}
    for id, account in pairs(FP.db.linkedAccounts) do
        out[#out + 1] = { id = id, name = account.name }
    end
    table.sort(out, function(a, b) return a.name < b.name end)
    return out
end

-- A linked account's characters received so far, as { key, name, class, synced }, sorted by name.
function Link:Characters(id)
    local out = {}
    for key, rec in pairs(FP.db.characters) do
        if rec.account == id then out[#out + 1] = { key = key, name = rec.name, class = rec.class, synced = rec.synced } end
    end
    table.sort(out, function(a, b) return a.name < b.name end)
    return out
end

-- Forgets a linked account here, and what it sent of its characters. The other account keeps its side until it
-- is unlinked there too.
function Link:Unlink(id)
    FP.db.linkedAccounts[id] = nil
    peers[id] = nil
    FP.Alts:RemoveAccount(id)
    FP.Known:Invalidate()
    FP:Changed("cooldowns")
    Changed()
end

function Link:Init()
    FP.db.accountId = FP.db.accountId or Hex16()
    session, sentCount = Hex16():sub(1, 6), 0
    AceComm:Embed(Link)
    Link:RegisterComm(PREFIX, Receive)
    C_Timer.After(HELLO_DELAY, HelloAll)

    -- The game's "No player named 'X' is currently playing." for a character this file whispered in the
    -- last QUIET_SECONDS: returns the name in lowercase, else nil.
    local pattern = "^" .. ERR_CHAT_PLAYER_NOT_FOUND_S:gsub("[%^%$%(%)%%%.%[%]%*%+%-%?]", "%%%0"):gsub("%%%%s", "(.+)") .. "$"
    local function Offline(text)
        if type(text) ~= "string" or issecretvalue(text) then return nil end
        local name = text:match(pattern)
        local lower = name and strlower(name)
        local at = lower and quiet[lower]
        return at and GetTime() - at <= QUIET_SECONDS and lower or nil
    end
    -- That character is not the one online: nothing more is sent to it until it says hello.
    FP:RegisterEvent("CHAT_MSG_SYSTEM", function(_, text)
        local lower = Offline(text)
        if not lower then return end
        if asked[lower] then
            FP:Print(L["%s is not online. Check the name."]:format(asked[lower]))
            asked[lower] = nil
        end
        for id, name in pairs(peers) do
            if strlower(name) == lower then peers[id] = nil end
        end
        for i = #outbox, 1, -1 do
            if strlower(outbox[i].target) == lower then table.remove(outbox, i) end
        end
    end)
    ChatFrameUtil.AddMessageEventFilter("CHAT_MSG_SYSTEM", function(_, _, text) return Offline(text) ~= nil end)
end
