"""Where each recipe is learned from, by recipe spell ID, for tools/gen_npcs.py, which writes it as Data/RecipeSources.lua
beside the NPCs those sources name. Not run by itself.

Every source is a (kind, id) pair with the code of the best source that has it. Sources in priority order:

    p  a player's recording on a Forever build (Data/Npcs.lua, merged by tools/merge_npcs.lua): the trainers seen
       teaching a recipe; a trainer seen not to teach one is taken off it whatever source named it. Also a quest seen
       giving a recipe when it was handed in (the same file's questRecipes). Also an object
       a player saw teach a recipe when used (tools/object_sources.tsv, reviewed by hand), and any trainer, vendor,
       drop or quest a player saw give a recipe and told of (tools/seen_sources.tsv, reviewed by hand)
    w  the Forever client (wago.tools, product wowf)
    t  QuestieDB Forever, traced in game by players: what its item traces name, and a quest reward a Forever data
       set ("q", "f") names for a quest its quest traces saw players turn in. That quest is live in Forever; the
       reward itself is the data set's word, no trace has it
    q  QuestieDB Forever, its base and generated Forever delta
    n  ForeverDB.net, what its players' addons recorded in Forever: vendors seen selling a recipe item, and whether
       its supply there is limited (which replaces what 1.12's data says), and a recipe item's one known drop or quest
    s  forever-db, a drop its players' addons counted in Forever: its `seen` table has how often the item came out
       of how many looted corpses. Also a drop the Drop Tables project's players counted in Forever (below)
    f  forever-db, a merge of open databases (it does not say which of them has a given vendor or drop)
    d  ForeverTDB, rows seen on a Forever build
    c  cmangos classic-db: a 1.12 fact, not confirmed in Forever

Kinds: T trainer, V vendor, L vendor with a limited supply, D creature drop, O object (a chest or node that holds the
recipe item, or one that teaches the recipe when used), Q quest reward (of the recipe's item, or a quest that teaches
the recipe itself: classic-db's reward spells), I item the recipe item comes out of when opened, C recipe (its spell
ID) that crafts the recipe item, which is the Forever client's own fact ("w").

A creature drop's chance is forever-db's figure, which has three origins it does not tell apart: 1.12's server databases,
its own players' counts, and the counts of the Drop Tables project (valcheffnet/DropTables, CC BY-SA 4.0). Its `seen`
table has the sample behind its own players' counts only, so Drop Tables' counts are read here from Drop Tables itself
(data/shared.json at its newest commit): how often each creature was killed and looted in Forever and how often the
recipe's item dropped. A figure with no count behind it from either is 1.12's. Where Forever's kills with no drop make
1.12's figure unlikely (UNSEEN), the figure is left out and the count is shown; a figure with no count for a creature
1.12 never had is left out and reported.

No source is pinned to a version: every run takes the newest of each, and the generated files name what they were made
from. QuestieDB (Questie/QuestieDB) and forever-db (foreverfraddons/forever-db) are read at the newest commit of their
main branch, cached by commit. ForeverDB.net's data (another project than forever-db) is read from its ForeverDB addon
as installed in the AddOns folder in .addons-path, whatever version that is. It is GPL-3.0 with an attribution term:
the generated file keeps its "-- Data: ForeverDB.net" line, and the addon credits "Data from ForeverDB.net
(https://foreverdb.net)" (About, README). Recipe items are joined to recipe spells by ID with the Forever client's
item effects.
"""
import difflib
import functools
import json
import re
import sys
from pathlib import Path

from wago import CACHE, fetch, rows

QUESTIE = "Questie/QuestieDB"
QUESTIE_BASE = "data/Forever/foreverItemDB.lua"
# Applied over the base in this order, as QuestieDB does: its generated Forever delta, its hand-written fixes, traces.
QUESTIE_DELTAS = ("src/corrections/Forever/generated/foreverBaseItem.lua", "src/corrections/Forever/foreverItemFixes.lua")
QUESTIE_DUNGEONS = "support/Forever/Zones/dungeons.lua"  # where each dungeon's entrance is, in Forever percentages
QUESTIE_TRACES = "src/corrections/Forever/traces/foreverItemTraces.lua"
QUESTIE_QUEST_TRACES = "src/corrections/Forever/traces/foreverQuestTraces.lua"
# Its NPCs, for the trainers and bankers no other source has: the same layers, traces last.
QUESTIE_NPC_BASE = "data/Forever/foreverNpcDB.lua"
QUESTIE_NPC_DELTAS = ("src/corrections/Forever/generated/foreverBaseNpc.lua", "src/corrections/Forever/foreverNPCFixes.lua",
                      "src/corrections/Forever/traces/foreverNpcTraces.lua")
QUESTIE_ZONES = "src/corrections/enum/zones.lua"  # the names its hand-written fixes give area IDs (zoneIDs.THE_BARRENS)
# QuestieDB.npcKeys: the fields read here -> their place in a base entry.
QUESTIE_NPC_INDEX = {"name": 1, "spawns": 7, "friendlyToFaction": 13, "subName": 14, "npcFlags": 15}
# The npcFlags its fixes name where the other layers give a number; any other name counts as no trainer and no banker.
QUESTIE_NPC_FLAGS = {"VENDOR": 0x4, "TRAINER": 0x10, "BANKER": 0x100}
# QuestieDB.itemKeys: the field of an item's entry -> the kind of source it lists.
QUESTIE_FIELDS = {"npcDrops": "D", "objectDrops": "O", "itemDrops": "I", "questRewards": "Q", "vendors": "V"}
QUESTIE_INDEX = {"npcDrops": 2, "objectDrops": 3, "itemDrops": 4, "questRewards": 6, "vendors": 14}

FOREVER_DB = "foreverfraddons/forever-db"
FOREVER_DB_FOLDERS = ("ForeverDB", "ForeverDB_Full")  # its data is split over the .lua files of these two addons
# Its tables read here: vendors, creature drops, object drops, the items it comes out of and quest rewards per item; an
# item's name; an NPC's name, the side it is
# friendly to and its spots on Forever's maps (uiMap -> x, y, ... in thousandths); a quest's name and levels, who gives
# it ("c" creature or "o" object, then the id) and who may take it; an object's name.
FOREVER_DB_TABLES = {"vend": "V", "drop": "D", "odrop": "O", "idrop": "I", "rew": "Q", "npc": None, "nfac": None, "spz": None,
                     "quest": None, "qg": None, "qx": None, "obj": None, "item": None, "seen": None}
# `seen`, per creature ("c<id>"), object ("o<id>") or opened item ("i<id>"): [item] = {times it dropped, times looted},
# counted in Forever by its players' addons and the Drop Tables project. A drop's chance in its drop tables is that
# rate from the first loot on, so one drop in one corpse reads 100% there.
SEEN_KEY = {"D": "c", "O": "o", "I": "i"}
# The fewest looted corpses a Forever rate is shown for: below it the count is shown and no rate (forever-db's own
# cutoff for other players' counts).
MIN_LOOTED = 20
DROP_TABLES = "valcheffnet/DropTables"
DROP_TABLES_DATA = "data/shared.json"  # its merged counts: data/README.md there describes the format
# 1.12's figure for a drop is left out when Forever's kills without one would be this unlikely at that figure.
UNSEEN = 0.05
# The table that names what a kind's drop table lists: a creature, an object, an item that is opened.
NAMED_IN = {"D": "npc", "O": "obj", "I": "item"}
# A quest's first qx value: the side in the high 32 bits (1 Alliance, 2 Horde, 0 by race), the races in the low ones.
ALLIANCE_RACES, HORDE_RACES = 77, 178

FOREVERDB_NET_CREDIT = "-- Data: ForeverDB.net"

TABLES = ("SkillLineAbility", "SpellReagents", "SpellEffect", "ItemEffect", "ItemXItemEffect")
LEARN_TRIGGER = "6"  # ItemEffect.TriggerType of a recipe item's "learn" effect
CREATE_ITEM = "24"   # SpellEffect.Effect that makes an item
PRIORITY = "pwtnsqfdc"  # the best first: what was seen in Forever before what was not
KINDS = "TVLDOQIC"
MOST = 10  # creatures, objects or items listed for one recipe, the likeliest first: a world drop has hundreds

LUA_TOKEN = re.compile(r"""\s*(?:(-?\d+(?:\.\d+)?)|'((?:[^'\\]|\\.)*)'|"((?:[^"\\]|\\.)*)"|(nil|true|false)|\[(-?\d+)\]\s*=|([{},]))""")


def github(path):
    return json.loads(fetch(f"https://api.github.com/repos/{path}"))


@functools.lru_cache(maxsize=None)
def newest_commit(repo):
    """The newest commit of a GitHub repository's main branch: what a run reads the repository at."""
    return github(f"{repo}/commits?per_page=1")[0]["sha"]


def folder_files(repo, commit, folder, ending):
    """The paths of a folder's files with that ending, at a commit."""
    return sorted(e["path"] for e in github(f"{repo}/contents/{folder}?ref={commit}") if e["name"].endswith(ending))


def cached_file(repo, commit, path):
    """A file of a GitHub repository at a commit, downloaded once."""
    target = CACHE.parent / repo.split("/")[1].lower() / commit / path.rsplit("/", 1)[-1]
    if not target.exists():
        print(f"downloading {path} ({repo} {commit[:8]})")
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_bytes(fetch(f"https://raw.githubusercontent.com/{repo}/{commit}/{path}"))
    return target


def lua_value(text):
    """A Lua literal as Python: a table with [n] = keys becomes a dict, any other a list."""
    tokens = LUA_TOKEN.finditer(text)

    def value(m):
        number, single, double, word, _, punct = m.groups()
        if number is not None:
            return float(number) if "." in number else int(number)
        if word:
            return {"nil": None, "true": True, "false": False}[word]
        if punct != "{":
            return re.sub(r"\\(.)", r"\1", single if single is not None else double)
        items, keyed = [], {}
        for m in tokens:
            if m.group(6) == "}":
                break
            if m.group(6) == ",":
                continue
            if m.group(5) is not None:
                keyed[int(m.group(5))] = value(next(tokens))
            else:
                items.append(value(m))
        return keyed or items

    return value(next(tokens))


def recipes(tables):
    """{recipe spell: skill line} of the professions' recipes, as tools/gen_recipes.py picks them."""
    from gen_recipes import PROFESSIONS
    has_reagents = {int(r["SpellID"]) for r in rows(tables["SpellReagents"])}
    out = {}
    for r in rows(tables["SkillLineAbility"]):
        line, spell = int(r["SkillLine"]), int(r["Spell"])
        if line in PROFESSIONS and r["AcquireMethod"] != "3" and spell in has_reagents:
            out.setdefault(spell, line)
    return out


def recipe_items(tables, recipe_spells):
    """{item: recipe spell} of the patterns, plans and the like that teach a recipe in the Forever client."""
    effects = {r["ID"]: int(r["SpellID"]) for r in rows(tables["ItemEffect"])
               if r["TriggerType"] == LEARN_TRIGGER and int(r["SpellID"]) in recipe_spells}
    return {int(r["ItemID"]): effects[r["ItemEffectID"]] for r in rows(tables["ItemXItemEffect"]) if r["ItemEffectID"] in effects}


def crafted_items(tables, recipe_spells):
    """{item: [recipe spells that make it]} in the Forever client, for the recipe items a profession crafts."""
    out = {}
    for r in rows(tables["SpellEffect"]):
        spell = int(r["SpellID"])
        if spell in recipe_spells and r["Effect"] == CREATE_ITEM and int(r["EffectItemType"] or 0) > 0:
            made = out.setdefault(int(r["EffectItemType"]), [])
            if spell not in made:
                made.append(spell)
    return out


# Season of Discovery's Supply Officers, carried over in QuestieDB's base and forever-db with the recipes they sold
# there. Forever's own Supply Officers have their own ids (256384, 256389), stand elsewhere and sell no recipes
# (Tamelyn Aldridge seen in game, 2026-11-21: Redridge Mountains, three Merchant's Favor items).
SOD_SUPPLY_OFFICERS = {213077, 214070, 214096, 214098, 214099, 214101}


class Sources:
    """{recipe spell: {kind: {id: source code}}}: each source keeps the code of the best source that has it."""

    def __init__(self):
        self.by_spell = {}
        self.order = {}     # (spell, kind, id) -> how likely the source is, for the ones that say
        self.limited = set()  # (spell, vendor) whose supply of the recipe is limited
        self.counts = {}  # (spell, kind, source) = { recorder: (times dropped, times looted, kills behind them) } in Forever
        self.looted_creatures = {}  # creature = (times looted, kills behind them) in Forever by Drop Tables, whatever dropped
        self.classic_creatures = None  # the creature ids 1.12 has (classic-db's), set by the caller
        self.not_classic = set()  # (spell, creature): a figure with no Forever count for a creature 1.12 never had

    def add(self, spell, kind, source_id, code, chance=0):
        if kind in "VLD" and source_id in SOD_SUPPLY_OFFICERS:
            return
        if kind == "L":
            kind = "V"
            self.limited.add((spell, source_id))
        ids = self.by_spell.setdefault(spell, {}).setdefault(kind, {})
        ids[source_id] = min(code, ids.get(source_id, code), key=PRIORITY.index)
        key = (spell, kind, source_id)
        self.order[key] = max(self.order.get(key, 0), chance)

    def count(self, spell, kind, source_id, hits, looted, recorder, kills=None):
        """Notes how often a recorder (a project whose players count loot) saw the recipe's item come out of a source
        looted in Forever. `kills` is how many kills those looted corpses stand for, where some kills leave nothing
        to loot (Drop Tables); the looted count itself otherwise."""
        self.counts.setdefault((spell, kind, source_id), {})[recorder] = (hits, looted, kills or looted)

    def counted(self, spell, kind, source_id):
        """(times dropped, times looted, kills) in Forever, or None where nothing counted says anything. Of several
        recorders' counts the largest stays, since a player may run two of them; when that one never saw the drop
        and another did, they are added up, so a drop somebody saw is never shown as none. Kills without a drop
        only count where they make 1.12's figure unlikely (UNSEEN): at 0.3%, 70 kills with none say nothing."""
        counts = dict(self.counts.get((spell, kind, source_id), ()))
        if kind == "D" and source_id in self.looted_creatures:
            counts.setdefault("Drop Tables", (0, *self.looted_creatures[source_id]))
        if not counts:
            return None
        hits, looted, kills = max(counts.values(), key=lambda c: c[1])
        if not hits and any(c[0] for c in counts.values()):
            hits, looted, kills = (sum(c[i] for c in counts.values()) for i in range(3))
        if hits:
            return hits, looted, kills
        classic = self.order.get((spell, kind, source_id), 0) / 10000
        return (0, looted, kills) if classic and (1 - classic) ** kills < UNSEEN else None

    def chance(self, spell, kind, source_id):
        """The chance shown, in ten-thousandths: the rate per kill counted in Forever from MIN_LOOTED looted on and
        none (0) below it, else the sources' own figure (1.12's)."""
        counted = self.counted(spell, kind, source_id)
        if counted:
            return round(counted[0] / counted[2] * 10000) if counted[1] >= MIN_LOOTED else 0
        return self.order[spell, kind, source_id]

    def rank(self, spell, kind, source_id):
        """Sorts the likeliest first: the ones with a rate counted in Forever, then the ones counted too little for
        one (the most looted first), then by 1.12's figure, then the ones Forever's kills never saw drop."""
        counted = self.counted(spell, kind, source_id)
        if not counted:
            return 2, -self.order[spell, kind, source_id]
        if not counted[0]:
            return 3, -counted[1]
        return (0, -self.chance(spell, kind, source_id)) if counted[1] >= MIN_LOOTED else (1, -counted[1])

    def mark_limited(self, spell, source_id):
        """Notes a vendor's limited supply of the recipe without listing the vendor: it only shows where some
        source lists that vendor."""
        self.limited.add((spell, source_id))

    def text(self, spell):
        """"Tc:514,957;Td:257003;Vq:3413": per kind and source code, the ids."""
        parts = []
        for kind in KINDS:
            ids = self.by_spell[spell].get("V" if kind == "L" else kind, {})
            # The likeliest first, after the ones a player saw: those stay listed whether or not their chance is known.
            listed = sorted(ids, key=lambda i: (ids[i] != "p", self.rank(spell, kind, i), PRIORITY.index(ids[i]), i)) if kind in "DOI" else list(ids)
            if kind == "D":  # forever-db also lists a vendor as dropping what it sells
                listed = [i for i in listed if i not in self.by_spell[spell].get("V", {})]
            if kind in "DOI":
                listed = listed[:MOST]
            elif kind in "VL":
                listed = [i for i in listed if ((spell, i) in self.limited) == (kind == "L")]
            for code in PRIORITY:
                group = sorted(i for i in listed if ids[i] == code)
                if group:
                    parts.append(f"{kind}{code}:{','.join(map(str, group))}")
        return ";".join(parts)

    def chances(self, spell):
        """"D113:50,2173:74:3:405;O2847:14;I20469:500": the chance, in ten-thousandths, of each creature, object and item
        text() lists that a source gives one for; "" with none. One counted in Forever has "<times dropped>:<times
        looted>" after it, and a chance of 0 below MIN_LOOTED looted. A figure with no count for a creature 1.12 never
        had is not 1.12's, whatever it is: it is left out and noted in self.not_classic."""
        parts = []
        for kind in "DOI":
            ids = sorted(int(i) for part in self.text(spell).split(";") if part[:1] == kind for i in part.split(":")[1].split(","))
            known = []
            for i in ids:
                counted = self.counted(spell, kind, i)
                if counted:
                    known.append(f"{i}:{self.chance(spell, kind, i)}:{counted[0]}:{counted[1]}")
                elif self.order[spell, kind, i] > 0:
                    if kind == "D" and self.classic_creatures is not None and i not in self.classic_creatures:
                        self.not_classic.add((spell, i))
                    else:
                        known.append(f"{i}:{self.order[spell, kind, i]}")
            if known:
                parts.append(kind + ",".join(known))
        return ";".join(parts)


def questie(item_spell, sources):
    """Adds what QuestieDB's Forever data lists for the recipe items; returns how many sources it gave."""
    lists = {}  # (item, field) -> ids
    with open(cached_file(QUESTIE, newest_commit(QUESTIE), QUESTIE_BASE), encoding="utf-8") as f:
        for line in f:
            m = re.match(r"\[(\d+)\] = (\{.*\}),$", line)
            if m and int(m.group(1)) in item_spell:
                entry = lua_value(m.group(2))
                for field, index in QUESTIE_INDEX.items():
                    if index <= len(entry) and entry[index - 1]:
                        lists[int(m.group(1)), field] = set(entry[index - 1])

    def changes(path):
        text = cached_file(QUESTIE, newest_commit(QUESTIE), path).read_text(encoding="utf-8")
        for block in re.finditer(r"^        \[(\d+)\] = \{(.*?)^        \},", text, re.M | re.S):
            item = int(block.group(1))
            if item in item_spell:
                for m in re.finditer(r"\[itemKeys\.(\w+?)(_add|_remove)?\] = \{([\d, ]*)\}", block.group(2)):
                    if m.group(1) in QUESTIE_FIELDS:
                        yield item, m.group(1), m.group(2), {int(i) for i in re.findall(r"\d+", m.group(3))}

    for path in QUESTIE_DELTAS:
        for item, field, how, ids in changes(path):
            old = lists.get((item, field), set())
            lists[item, field] = old | ids if how == "_add" else old - ids if how == "_remove" else ids
    traced = set()
    for item, field, _, ids in changes(QUESTIE_TRACES):
        lists[item, field] = lists.get((item, field), set()) | ids
        traced |= {(item, field, i) for i in ids}
    count = 0
    for (item, field), ids in lists.items():
        for source_id in ids:
            sources.add(item_spell[item], QUESTIE_FIELDS[field], source_id, "t" if (item, field, source_id) in traced else "q")
            count += 1
    return count


def trace_quests(sources):
    """Marks as traced ("t") each quest reward a Forever data set ("q", "f") names for a quest QuestieDB's players'
    traces saw turned in (a finisher the traces added); returns [(recipe spell, quest)] of the ones marked. The
    traces only hold what QuestieDB's base lacked, so a quest that is not in them is not thereby unseen."""
    text = cached_file(QUESTIE, newest_commit(QUESTIE), QUESTIE_QUEST_TRACES).read_text(encoding="utf-8")
    turned_in = {int(block.group(1)) for block in re.finditer(r"^        \[(\d+)\] = \{(.*?)^        \},", text, re.M | re.S)
                 if "[questKeys.finishedBy_add]" in block.group(2)}
    marked = []
    for spell, by_kind in sorted(sources.by_spell.items()):
        for quest, code in sorted(by_kind.get("Q", {}).items()):
            if code in ("q", "f") and quest in turned_in:
                sources.add(spell, "Q", quest, "t")
                marked.append((spell, quest))
    return marked


def questie_npcs():
    """QuestieDB's Forever NPCs that have a title: {npc id: {"name", "subName", "friendlyToFaction" ("A", "H", "AH" or
    ""), "npcFlags" (None where no layer says), "spawns": {area ID: [[x, y], ...]}}}, x and y in hundredths of the
    area's zone map. An NPC's title and position are all QuestieDB knows of what it does: it has no list of what a
    trainer teaches, and its flags are partly calculated from the title."""
    commit = newest_commit(QUESTIE)
    npcs = {}
    with open(cached_file(QUESTIE, commit, QUESTIE_NPC_BASE), encoding="utf-8") as f:
        for line in f:
            m = re.match(r"\[(\d+)\] = (\{.*\}),$", line)
            if m:
                entry = lua_value(m.group(2))
                npcs[int(m.group(1))] = {k: entry[i - 1] if i <= len(entry) else None for k, i in QUESTIE_NPC_INDEX.items()}
    zones = dict(re.findall(r"^\s*(\w+) = (\d+),", cached_file(QUESTIE, commit, QUESTIE_ZONES).read_text(encoding="utf-8"), re.M))

    def spots(text):
        return lua_value(re.sub(r"zoneIDs\.(\w+)", lambda m: zones[m.group(1)], text)) or {}

    for path in QUESTIE_NPC_DELTAS:
        text = cached_file(QUESTIE, commit, path).read_text(encoding="utf-8")
        for block in re.finditer(r"^        \[(\d+)\] = \{[^\n]*\n(.*?)^        \},", text, re.M | re.S):
            npc = npcs.setdefault(int(block.group(1)), dict.fromkeys(QUESTIE_NPC_INDEX))
            for m in re.finditer(r"^\s*\[npcKeys\.(\w+?)(_add|_remove)?\] = (.*?),?\s*(?:--.*)?$", block.group(2), re.M):
                field, how, value = m.groups()
                if field == "spawns":
                    old = {} if how is None else {area: list(points) for area, points in (npc["spawns"] or {}).items()}
                    for area, points in spots(value).items():
                        if how == "_remove":
                            old[area] = [p for p in old.get(area, []) if p not in points]
                        else:
                            old[area] = old.get(area, []) + points
                    npc["spawns"] = {area: points for area, points in old.items() if points}
                elif field == "npcFlags":
                    npc[field] = int(value) if value.isdigit() else sum(QUESTIE_NPC_FLAGS.get(n, 0) for n in re.findall(r"npcFlags\.(\w+)", value))
                elif field in QUESTIE_NPC_INDEX and how is None:
                    npc[field] = lua_value(value)
    return {npc_id: {**npc, "friendlyToFaction": npc["friendlyToFaction"] or "", "spawns": npc["spawns"] or {}}
            for npc_id, npc in npcs.items() if npc["name"] and npc["subName"]}


def dungeon_doors():
    """QuestieDB's dungeon entrances: [(the dungeon's area ID, its name, its other area IDs, the zone's area ID, x, y)],
    x and y in hundredths of the zone's map. The first entrance of each; a battleground's depends on the side and is left out."""
    text = open(cached_file(QUESTIE, newest_commit(QUESTIE), QUESTIE_DUNGEONS), encoding="utf-8").read()
    entry = re.compile(r'^\s*\[(\d+)\] = \{"([^"]*)",(?:nil|\{([\d,]*)\}),\d+,\{\{(\d+), ?([\d.]+), ?([\d.]+)\}', re.M)
    return [(int(m[1]), m[2], [int(a) for a in (m[3] or "").split(",") if a], int(m[4]), float(m[5]), float(m[6]))
            for m in entry.finditer(text)]


class ForeverDB:
    """forever-db's tables as { table: { key: the Lua text of its value } }, parsed when asked for."""

    def __init__(self, tables=FOREVER_DB_TABLES):
        self.raw = {t: {} for t in tables}
        commit = newest_commit(FOREVER_DB)
        for path in (p for folder in FOREVER_DB_FOLDERS for p in folder_files(FOREVER_DB, commit, folder, ".lua")):
            current = None
            with open(cached_file(FOREVER_DB, commit, path), encoding="utf-8") as f:
                for line in f:
                    if line.startswith("D."):
                        current = self.raw.get(line[2:line.index(" ")])
                    elif current is not None and line.startswith("t["):
                        key, value = line[2:].split("]=", 1)
                        current[key.strip('"')] = value
        self.count = 0

    def get(self, table, key):
        raw = self.raw[table].get(str(key))
        return lua_value(raw) if raw else None

    def ptr(self):
        """{npc id: "name <title>"} of the test realm's NPCs (Happy Camper, "PTR Camping Vendor"), by their title here.
        Its players' uploads reach ForeverDB.net too, marked seen in Forever, but nobody on the live realm can find
        them, so neither source credits them with anything."""
        if not hasattr(self, "_ptr"):
            self._ptr = {}
            for key, raw in self.raw["npc"].items():
                value = lua_value(raw) if key.isdigit() else None
                if value and len(value) > 1 and isinstance(value[1], str) and re.search(r"\bPTR\b", value[1]):
                    self._ptr[int(key)] = f"{value[0]} <{value[1]}>"
        return self._ptr

    def add(self, item_spell, sources):
        ptr = self.ptr()
        for table, kind in FOREVER_DB_TABLES.items():
            for item, spell in item_spell.items() if kind else ():
                ids = self.get(table, item) or []
                # A drop table lists each source with its chance in ten-thousandths.
                pairs = zip(ids[::2], ids[1::2]) if kind in NAMED_IN else ((i, 0) for i in ids)
                for source_id, chance in pairs:
                    if kind in "VLD" and source_id in ptr:
                        continue
                    # A creature, object or item the drop table names before anyone has uploaded its name: there is
                    # nobody to show yet. It comes in with the run after its name does.
                    if kind in NAMED_IN and not self.get(NAMED_IN[kind], source_id):
                        print(f"  item {item}: dropped by {NAMED_IN[kind]} {source_id}, which forever-db has no name for: left out")
                        continue
                    sources.add(spell, kind, source_id, "f", chance)
                    self.count += 1
        # What its players counted in Forever, whether or not a drop table lists it.
        self.counted = 0
        kinds = {prefix: kind for kind, prefix in SEEN_KEY.items()}
        for key, raw in self.raw["seen"].items():
            kind, source_id = kinds[key[0]], int(key[1:])
            if (kind == "D" and source_id in ptr) or not self.get(NAMED_IN[kind], source_id):
                continue
            for item, hits, looted in re.findall(r"\[(\d+)\]=\{(\d+),(\d+)\}", raw):
                spell = item_spell.get(int(item))
                if spell and int(hits) and int(looted):
                    sources.add(spell, kind, source_id, "s")
                    sources.count(spell, kind, source_id, int(hits), int(looted), "forever-db")
                    self.counted += 1

    def npc(self, npc_id, zones):
        """An NPC's entry for Data/ClassicNpcs.lua on the first zone map it has a spot on, or None."""
        name, side, spots = self.get("npc", npc_id), self.get("nfac", npc_id), self.get("spz", f"c{npc_id}")
        for ui in sorted(spots or {}):
            if name and side and ui in zones:
                return {"npc": name[0], "sub": name[1], "zone": zones[ui], "uiMap": ui, "x": spots[ui][0] / 1000,
                        "y": spots[ui][1] / 1000, "alliance": "A" in side, "horde": "H" in side}

    def dropper(self, source_id, is_object, zones):
        """A creature that drops a recipe or an object that holds one: its name, the sides it is friendly to ("A",
        "H", "AH" or ""), and a spot (ui map, x, y in thousandths) on each zone map it stands on. No spot in a dungeon."""
        name = self.get("obj" if is_object else "npc", source_id)
        side = "" if is_object else self.get("nfac", source_id) or ""
        spots = self.get("spz", f"{'o' if is_object else 'c'}{source_id}") or {}
        return name[0], side, [(ui, spots[ui][0], spots[ui][1]) for ui in sorted(spots) if ui in zones and spots[ui]]

    def quest(self, quest_id, zones, door=None):
        """A quest's entry for FP.RecipeQuests on the first zone map a giver of it has a spot on, or None: its name,
        the level it asks, the sides that may take it, and who gives it where. A quest an item starts has no place.
        With what it asks besides: `skill` (skill line, rank), `after` and `after_all` (the quests to finish first, one
        of the former and each of the latter, as (id, name)), and `bring_ids` (the items it wants, without counts).
        A giver with no spot that stands in a dungeon is put at the dungeon's entrance, with `dungeon` (the instance's
        map ID), as a trainer in one is: door(giver) gives (ui map, x, y, instance map ID) for it, or None."""
        info, extra = self.get("quest", quest_id), self.get("qx", quest_id)
        if not (info and info[0]):  # listed before anyone has uploaded its name: it comes in with the run after
            return None
        who = extra[0] if extra and isinstance(extra[0], int) else 0
        side, races = who >> 32, who & 0xffffffff
        givers = [g for g in self.get("qg", quest_id) or () if g[0] in "co"]
        names = {g: self.get("npc" if g[0] == "c" else "obj", g[1:]) for g in givers}

        more = list(extra or ()) + [None] * 14

        def named(ids):
            found = ((q, self.get("quest", q)) for q in ids or ())
            return [(q, row[0]) for q, row in found if row]

        def entry(giver, ui, x, y, dungeon=None):
            return {"quest": info[0], "level": info[2], "npc": names[giver][0], "zone": zones[ui], "uiMap": ui, "x": x, "y": y,
                    "skill": tuple(more[13]) if more[13] and len(more[13]) == 2 and more[13][1] > 1 else None,
                    "after": named(more[2]), "after_all": named(more[3]), "bring_ids": list(more[9] or ()),
                    "alliance": side == 1 or side == 0 and (not races or bool(races & ALLIANCE_RACES)),
                    "horde": side == 2 or side == 0 and (not races or bool(races & HORDE_RACES)), "dungeon": dungeon}

        for giver in givers:
            spots = self.get("spz", giver) or {}
            for ui in sorted(spots):
                if info and names[giver] and ui in zones:
                    return entry(giver, ui, spots[ui][0] / 1000, spots[ui][1] / 1000)
        for giver in givers:
            at = door and info and names[giver] and door(giver)
            if at:
                return entry(giver, *at)


class DropTables:
    """The Drop Tables project's counts of what creatures dropped in Forever, merged from its players' exports and its
    imports (CC BY-SA 4.0: the generated file credits it and them)."""

    def __init__(self):
        self.commit = newest_commit(DROP_TABLES)
        with open(cached_file(DROP_TABLES, self.commit, DROP_TABLES_DATA), encoding="utf-8") as f:
            data = json.load(f)
        self.mobs, self.attribution, self.license = data["mobs"], data["attribution"], data["license"]
        self.imports = [f"{i['name']} ({i['copyright']}, {i['license']})" for i in data["imports"]]
        self.counted = 0

    def add(self, item_spell, sources, forever_db):
        """Notes every creature it has looted corpses of, and how often each recipe item dropped from one. A creature
        that dropped one is a source by that alone ("s"), unless forever-db has no name to show for it yet; one that
        never did only matters where another source says it does (Sources.counted). A chance there is per kill, the
        share of kills that left loot times the share of opened corpses that held the item, so the kills the opened
        corpses stand for are passed along."""
        ptr = forever_db.ptr()
        for npc, mob in self.mobs.items():
            npc, buckets = int(npc), list(mob["buckets"].values())
            kills, lootable, opened = (sum(b[field] for b in buckets) for field in ("kills", "lootable", "opened"))
            if not opened or not lootable or npc in ptr or npc in SOD_SUPPLY_OFFICERS or not forever_db.get("npc", npc):
                continue
            stands_for = round(opened / min(1, lootable / kills)) if kills else opened
            sources.looted_creatures[npc] = (opened, stands_for)
            dropped = {}
            for bucket in buckets:
                for item, counts in bucket["items"].items():
                    if int(item) in item_spell:
                        dropped[int(item)] = dropped.get(int(item), 0) + counts["drops"]
            for item, hits in dropped.items():
                if hits:
                    sources.add(item_spell[item], "D", npc, "s")
                    sources.count(item_spell[item], "D", npc, hits, opened, "Drop Tables", stands_for)
                    self.counted += 1


class ForeverDBNet:
    """ForeverDB.net's vendors and item facts, from its addon's Data folder as installed."""

    def __init__(self):
        paths = Path(__file__).resolve().parent.parent / ".addons-path"
        addons = next((line.strip() for line in paths.read_text(encoding="utf-8").splitlines()
                       if line.strip() and not line.startswith("#")), None) if paths.exists() else None
        addon = Path(addons or "") / "ForeverDB"
        toc = addon / "ForeverDB.toc"
        if not (addons and toc.exists()):
            sys.exit("The ForeverDB addon (ForeverDB.net) is not in the AddOns folder in .addons-path: install it to generate")
        self.version = re.search(r"^## Version: (\S+)", toc.read_text(encoding="utf-8"), re.M).group(1)
        npcs = (addon / "Data" / "NPCs.lua").read_text(encoding="utf-8")
        items = (addon / "Data" / "Items.lua").read_text(encoding="utf-8")
        self.loot = (addon / "Data" / "Loot.lua").read_text(encoding="utf-8")
        self.credit = next((line for line in npcs.splitlines() if line.startswith(FOREVERDB_NET_CREDIT)), None)
        if not self.credit:
            sys.exit("ForeverDB.net's credit line is missing from its data; refusing to use it without it")

        def table(name):
            return lua_value(next(line for line in npcs.splitlines() if line.startswith(f"ns.{name} = "))[len(name) + 6:])
        # [npc] = [name, title, ui map, x, y (percent), side ("A", "H" or ""), 1 when seen in Forever]
        self.npcs = table("npcs")
        # [item] = [npc, price, stack, limited supply (how many; 0 for none), npc, ...]
        self.sold = table("sold")
        # [item] = "fact|fact": d<source>~<chance x10>~<classic>~<sources>~<chance x100>, q<quest>~<classic>, ...
        # A name can hold escaped quotes (Eric \"The Swift\" Thompson).
        self.facts = {int(item): re.sub(r'\\(.)', r'\1', text).split("|")
                      for item, text in re.findall(r'\[(\d+)\]="((?:[^"\\]|\\.)*)"', items)}
        self.count, self.unmatched, self.unlimited = 0, [], 0

    def add(self, item_spell, sources, forever_db):
        """Adds, for the recipe items: each vendor seen selling it in Forever, whose supply is limited or not as seen
        there, whatever 1.12's data says (an item whose vendor fact is not marked seen in Forever has its 1.12 vendors
        here, although those vendors were seen selling other things: that row is skipped); and its one drop or quest seen in Forever, where the name it is given by matches one creature or quest
        of forever-db (the item facts carry names, not ids). A name that matches none or several is listed in
        self.unmatched, unless the sources added before this one already have the recipe from one of them. Returns
        the lines to report."""
        npc_ids, quest_ids = {}, {}
        for table, index in (("npc", npc_ids), ("quest", quest_ids)):
            for key, raw in forever_db.raw[table].items():
                value = lua_value(raw)
                if key.isdigit() and value and isinstance(value[0], str):
                    index.setdefault(value[0], []).append(int(key))
        report = []
        for item, spell in sorted(item_spell.items()):
            row = self.sold.get(item, ())
            if not any(fact[:1] == "v" and fact.rsplit("~", 1)[-1] == "1" for fact in self.facts.get(item, ())):
                row = ()
            for npc, limited in zip(row[::4], row[3::4]):
                if self.npcs.get(npc, [0] * 7)[6] == 1 and npc not in SOD_SUPPLY_OFFICERS and npc not in forever_db.ptr():
                    new = npc not in sources.by_spell.get(spell, {}).get("V", {})
                    sources.add(spell, "L" if limited else "V", npc, "n")
                    if not limited and (spell, npc) in sources.limited:
                        sources.limited.discard((spell, npc))
                        self.unlimited += 1
                    self.count += 1
                    if new:
                        report.append(f"item {item}: vendor {npc} {self.npcs[npc][0]}" + (" (limited supply)" if limited else ""))
            for fact in self.facts.get(item, ()):
                parts = fact[1:].split("~")
                if fact[:1] == "d" and parts[2] != "1" and parts[3] == "1":
                    ids, kind, chance = npc_ids.get(parts[0], ()), "D", int(parts[4])
                elif fact[:1] == "q" and parts[1] != "1":
                    named = re.fullmatch(r"Quest (\d+)", parts[0])
                    ids, kind, chance = [int(named.group(1))] if named else quest_ids.get(parts[0], ()), "Q", 0
                else:
                    continue
                if len(ids) != 1:
                    # Several creatures or quests share the name (forever-db keeps entries the world doesn't use,
                    # such as a second Mekgineer Thermaplugg). When another source already credits one of them with
                    # this recipe, the fact is that same drop or quest and there is nothing left to report.
                    if not any(i in sources.by_spell.get(spell, {}).get(kind, {}) for i in ids):
                        self.unmatched.append(f"item {item}: {fact} ({len(ids)} of that name)")
                elif ids[0] not in sources.by_spell.get(spell, {}).get(kind, {}):
                    sources.add(spell, kind, ids[0], "n", chance)
                    self.count += 1
                    report.append(f"item {item}: {'drop' if kind == 'D' else 'quest'} {ids[0]} {parts[0]}")
        return report

    def boss_loot(self, item_spell, sources, forever_db):
        """Adds the recipe items its loot browser has players seeing drop from a dungeon or raid boss in Forever
        (Data/Loot.lua, "item:pct:src:hidden:kills:seen" with src f), with the rate measured over the looted kills
        where it has one. A boss forever-db names otherwise, or not at all, is listed in the lines to report and left
        out. Returns (how many were counted, the lines to report)."""
        counted, report = 0, []
        for npc, name, loot in re.findall(r'\{ npc = (\d+), name = "((?:[^"\\]|\\.)*)", loot = "([^"]*)"', self.loot):
            npc, name = int(npc), re.sub(r"\\(.)", r"\1", name)
            for entry in loot.split(";"):
                parts = (entry.split(":") + [""] * 6)[:6]
                spell = item_spell.get(int(parts[0])) if parts[0].isdigit() else None
                kills, seen = int(parts[4] or 0), int(parts[5] or 0)
                if not spell or parts[2] != "f" or not (kills or seen) or npc in SOD_SUPPLY_OFFICERS or npc in forever_db.ptr():
                    continue
                known = forever_db.get("npc", npc)
                # The two spell a few names apart (Geilhast and Gelihast, Kirtonos and Kirtonos the Herald); an id that
                # is another creature there, or an object's, has another name altogether.
                ours, theirs = (known[0] if known else "").lower(), name.lower()
                if not known or not (ours.startswith(theirs) or theirs.startswith(ours)
                                     or difflib.SequenceMatcher(None, ours, theirs).ratio() >= 0.6):
                    report.append(f"item {parts[0]}: boss {npc} {name} is {known[0] if known else 'not'} in forever-db: left out")
                    continue
                if npc not in sources.by_spell.get(spell, {}).get("D", {}):
                    report.append(f"item {parts[0]}: new drop, boss {npc} {name}")
                sources.add(spell, "D", npc, "n")
                hits = round(float(parts[1]) / 100 * kills)
                if hits:
                    sources.count(spell, "D", npc, hits, kills, "ForeverDB.net")
                    counted += 1
        return counted, report

    def npc(self, npc_id, zones):
        """A vendor's entry for Data/ClassicNpcs.lua where it was seen in Forever, or None."""
        info = self.npcs.get(npc_id)
        if info and info[6] == 1 and info[2] in zones:
            return {"npc": info[0], "sub": info[1], "zone": zones[info[2]], "uiMap": info[2], "x": info[3] / 100,
                    "y": info[4] / 100, "alliance": info[5] in ("A", ""), "horde": info[5] in ("H", "")}


def tags(tables, recipe_spells, classic_spells, classic_learn, forever_learn, discounts=()):
    """{recipe spell: "N" for one new in Forever, or "C" and what changed since 1.12: r reagents, o the item it makes,
    s the skill a trainer asks, c what a trainer charges}. A 1.12 recipe that is the same has none. The skill and cost
    count as changed only where a Forever build's value is none of the ones 1.12's trainers have; nor is the cost
    changed when a 1.12 price is the Forever one less a reputation discount (`discounts`, in percent), which is how
    that 1.12 price was recorded."""
    def same_price(now, then):
        return now == then or any(abs(then - now * (100 - d) / 100) <= 1 for d in discounts)

    reagents, outputs = {}, {}
    for r in rows(tables["SpellReagents"]):
        spell = int(r["SpellID"])
        if spell in recipe_spells and spell not in reagents:
            pairs = ((int(r[f"Reagent_{i}"] or 0), int(r[f"ReagentCount_{i}"] or 0)) for i in range(8))
            reagents[spell] = {p for p in pairs if p[0] > 0 and p[1] > 0}
    for r in rows(tables["SpellEffect"]):
        spell = int(r["SpellID"])
        if spell in recipe_spells and r["Effect"] == CREATE_ITEM and int(r["EffectItemType"] or 0) > 0:
            outputs.setdefault(spell, int(r["EffectItemType"]))
    out = {}
    for spell in recipe_spells:
        old = classic_spells.get(spell)
        if not old:
            out[spell] = "N"
            continue
        was = {(old[f"Reagent{i}"], old[f"ReagentCount{i}"]) for i in range(1, 9) if old[f"Reagent{i}"] > 0 and old[f"ReagentCount{i}"] > 0}
        made = next((old[f"EffectItemType{i}"] for i in "123" if old[f"Effect{i}"] == int(CREATE_ITEM) and old[f"EffectItemType{i}"] > 0), None)
        changed = "r" if was != reagents.get(spell, set()) else ""
        changed += "o" if made != outputs.get(spell) else ""
        now, then = forever_learn.get(spell), classic_learn.get(spell)
        if now and then:
            changed += "s" if now[0] not in {skill for skill, _ in then} else ""
            changed += "c" if not any(same_price(now[1], cost) for _, cost in then) else ""
        if changed:
            out[spell] = "C" + changed
    return out


def render(sources, tagged, item_spell, build, credits):
    lines = [
        "-- Generated by tools/gen_npcs.py (tools/recipe_sources.py) - do not edit.",
        *credits,
        f"-- Recipes, reagents and recipe items: wago.tools DB2 tables (product wowf, build {build}).",
        "local _, FP = ...",
        "",
        "-- [recipe spell ID] = \"<kind><source>:id,id;...\": who or what the recipe is learned from.",
        "-- Kinds: T trainer, V vendor, L vendor with a limited supply, D creature that drops its recipe item (the "
        f"likeliest {MOST}),",
        f"-- O object that holds it or teaches the recipe when used (the likeliest {MOST}), Q quest that rewards it or teaches the recipe,",
        f"-- I item the recipe item comes out of when opened (the likeliest {MOST}), C recipe (spell ID) that crafts the recipe item.",
        "-- T, V, L and D are NPC ids.",
        "-- Sources: p seen by a player in Forever (recorded by the addon, or told of and reviewed by hand), w the Forever client's own data, t QuestieDB Forever (traced in game; for a quest, seen turned in), q QuestieDB Forever (base), n ForeverDB.net (seen in",
        "-- Forever by its players), s a drop counted in Forever (forever-db's players or Drop Tables'), f forever-db, d ForeverTDB (seen on a",
        "-- Forever build), c classic-db (1.12, not confirmed in Forever). Each id is under the best source that has it.",
        "FP.RecipeSources = {",
    ]
    for spell in sorted(sources.by_spell):
        lines.append(f'    [{spell}] = "{sources.text(spell)}",')
    lines += [
        "}",
        "",
        "-- [recipe spell ID] = \"D<creature>:<chance>,...;O<object>:<chance>,...;I<item>:<chance>,...\": how likely each creature,",
        "-- object and item above is to give the recipe's item, in ten-thousandths (50 is 0.5%), where a source says. \"<id>:<chance>\" is 1.12's",
        "-- figure (forever-db's drop tables), not measured in Forever. \"<id>:<chance>:<dropped>:<looted>\" was counted in Forever (forever-db's",
        "-- players, Drop Tables' and ForeverDB.net's boss kills): the item dropped that often in that many looted; the chance, per kill, is 0",
        f"-- under {MIN_LOOTED} looted. \"<id>:0:0:<looted>\" never dropped in that many looted, where 1.12's figure would have made one likely.",
        "FP.DropChances = {",
        *(f'    [{spell}] = "{sources.chances(spell)}",' for spell in sorted(sources.by_spell) if sources.chances(spell)),
        "}",
        "",
        "-- [recipe spell ID] = \"N\" new in Forever (not in 1.12), or \"C\" changed in Forever and what changed: r reagents,",
        "-- o the item it makes, s the skill a trainer asks, c what a trainer charges. A 1.12 recipe that is the same has none.",
        "FP.RecipeForever = {",
    ]
    for spell in sorted(tagged):
        lines.append(f'    [{spell}] = "{tagged[spell]}",')
    lines += [
        "}",
        "",
        "-- [recipe item ID] = recipe spell ID it teaches: the patterns, plans and the like in a vendor's stock",
        "FP.RecipeItems = {",
    ]
    for item in sorted(item_spell):
        lines.append(f"    [{item}] = {item_spell[item]},")
    lines.append("}")
    return "\n".join(lines) + "\n"
