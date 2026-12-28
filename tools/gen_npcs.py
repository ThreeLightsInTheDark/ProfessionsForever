#!/usr/bin/env python3
"""Writes Data/ClassicNpcs.lua: where the profession trainers, bankers and vendors stand, for players without
Questie, with the reagents the vendors sell and what a trainer asks to teach a recipe. It also writes
Data/RecipeSources.lua: who teaches, sells, drops or rewards each recipe, by recipe spell ID, and which recipes are
new or changed in Forever (tools/recipe_sources.py, which names the other sources read for it).

Spawns, trainers' spell lists, the 1.12 teaching spells and vendors' stock come from cmangos/classic-db (GPL-3.0),
read at its newest commit and cached in ~/.cache/professionsforever/classic-db. A trainer inside a dungeon is placed at
that dungeon's entrance. Trainer rows seen on a Forever build come from ForeverTDB (advocaite/TrinityCore, GPL-2.0 or later),
its newest forever-tdb release, cached in ~/.cache/professionsforever/forever-tdb (bsdtar unpacks it): the trainers
classic-db lacks with what they teach, and the skill and cost to learn a recipe, which win over 1.12's. Its rows
without a Forever build are its 1.12 base, which duplicates classic-db, and are not read. Spell names, skill, faction and map data come from the wago.tools
tables for the WoW: Forever build (product wowf), cached the same way gen_recipes.py does; run that first, since
the reagents come from its Data/Recipes.lua. Nothing is pinned: every run takes the newest of each source and names
it in the generated files. Run it by hand; leave the attribution in the generated file.

Usage: tools/gen_npcs.py [--build 1.60.1.70888] [--refresh]
    no --build   use the newest wowf build wago.tools lists
    --refresh    download the Wago tables and the classic-db dump again even if cached
"""
import argparse
import functools
import gzip
import re
import subprocess
import sys
from pathlib import Path

import recipe_sources
import wago
from gen_recipes import PROFESSIONS
from wago import CACHE, cached_table, fetch, latest_build, rows

wago.AGENT = "ProfessionsForever-npc-generator (run by hand)"

CLASSIC_DB = "cmangos/classic-db"
DUMP_FOLDER = "Full_DB"  # holds the one full dump, a .sql.gz
TDB = "advocaite/TrinityCore"
TDB_TAGS = "forever-tdb-"  # its ForeverTDB releases: forever-tdb-2026-10-14, with the dump as a .7z
TDB_SQL = "TDB_full_world_*.sql"  # the world database in that archive
ROOT = Path(__file__).resolve().parent.parent
TARGET = ROOT / "Data" / "ClassicNpcs.lua"
SOURCES = ROOT / "Data" / "RecipeSources.lua"
RECIPES = ROOT / "Data" / "Recipes.lua"
RECORDED = ROOT / "Data" / "Npcs.lua"  # players' recordings, merged by tools/merge_npcs.lua
VENDOR_QUESTS = ROOT / "tools" / "vendor_quests.tsv"  # vendors reviewed by hand as selling a recipe only after a quest
NOT_SOLD = ROOT / "tools" / "not_sold.tsv"  # vendors reviewed by hand as not selling a recipe a source names them for
NOT_VENDORS = ROOT / "tools" / "not_vendors.tsv"  # NPCs reviewed by hand as vendors a player puts down: never listed
NOT_IN_GAME = ROOT / "tools" / "not_in_game.tsv"  # vendors reviewed by hand as not in Forever yet
SEEN_IN_FOREVER = ("p", "t", "n", "s")  # source codes that mean a player saw it in Forever
GRANTED = ROOT / "tools" / "granted_recipes.tsv"  # recipes a player saw an NPC teach for free from a dialog choice
NPC_SPOTS = ROOT / "tools" / "npc_spots.tsv"  # the places of NPCs that stand in one of several, reviewed by hand
SAME_SPOT = 10  # thousandths of the map: two spots of an NPC nearer than this on both axes are one spot
RANK_RARE = 4  # forever-db's rank of a rare creature (1 elite, 3 boss)
OBJECT_SOURCES = ROOT / "tools" / "object_sources.tsv"  # objects a player saw teach a recipe when used: no source has them
SEEN = ROOT / "tools" / "seen_sources.tsv"  # trainers, vendors, drops and quests a player saw give a recipe and told of
SEEN_KINDS = {"T": "trainer", "V": "vendor", "L": "vendor", "D": "creature", "Q": "quest"}
# The reputation discount a trainer's price may have been recorded with: 10% from Honored, in 1.12 and in Forever
# (Friendly pays the full price there, as the WhatsTraining addon found on build 1.60.1.70205).
DISCOUNTS = (10,)
HONORED = 10

WAGO_TABLES = ("UiMap", "UiMapAssignment", "FactionTemplate", "SkillLine", "SkillLineAbility", "SpellName", "AreaTable", "Map",
               *recipe_sources.TABLES)
SQL_TABLES = ("creature", "creature_template", "npc_trainer", "npc_trainer_template", "npc_vendor",
              "npc_vendor_template", "item_template", "disenchant_loot_template", "spell_template", "areatrigger_teleport", "gameobject",
              "quest_template")

TDB_TABLES = ("trainer_spell", "creature_trainer", "creature", "creature_template", "gameobject", "conditions")
# TrinityCore conditions: SourceTypeOrReferenceId of a gossip option, ConditionTypeOrReference of a skill check
# (ConditionValue1 the skill line, ConditionValue2 the skill it asks for).
GOSSIP_OPTION, CONDITION_SKILL = 15, 7
FOREVER_BUILDS = 70000  # a ForeverTDB row's VerifiedBuild from here up was seen on a Forever client (1.60.1.70124, ...)

GENERAL_CONTAINER = 8  # an item that holds more recipes than this is general loot (a lockbox), not a recipe's source
FLAG_VENDOR, FLAG_TRAINER, FLAG_BANKER = 0x4, 0x10, 0x100  # UNIT_NPC_FLAG_* of the 1.12 client
# spell_template effect 36 learns a spell: most trainer rows are such 1.12 teaching spells ("Journeyman Mining",
# "Smelt Thorium"). Forever's client no longer has them, so they are decoded from the dump.
LEARN_SPELL = 36
# spell_template effect 118 raises a skill's cap: the spell a rank teaches ("Alchemy", learned by "Journeyman
# Alchemist"), its EffectMiscValue the skill line.
SKILL_STEP = 118
# Instance map -> (the areatrigger_teleport row that leaves it by its front door, the zone map that door is on), for
# Uldaman (Badlands) and Razorfen Downs (The Barrens): where a trainer inside that dungeon is placed.
DUNGEON_EXITS = {70: (288, 1418), 129: (444, 1413)}
# Mobs classic-db flags as trainers that teach nothing (Hillsbrad Tailor, Pyrewood Tailor).
NOT_TRAINERS = {2264, 3530}
# A primary profession's trainers are titled by its craft ("Expert Engineer", "Blacksmith"); the others, and the
# starter trainers, "<Profession> Trainer". Read for QuestieDB's NPCs, which have a title and no list of what they
# teach. Keep in step with TITLE_WORDS in Waypoints/WaypointTrainers.lua.
CRAFT_TITLES = {202: "engineer", 171: "alchemist", 164: "blacksmith", 186: "miner", 182: "herbalist", 393: "skinner",
                165: "leatherworker", 197: "tailor", 333: "enchanter"}
ZONE_MAP = "3"     # UiMap.Type of a zone or a city
WORLD_MAP = "0"    # UiMap.System of the maps a player opens (1 is the flight map's copy)
CAPITAL_FLAG = 0x8  # AreaTable.Flags_0 of a capital city
CITY_MARGIN = 0.04  # a city's map counts for points at least this far (of the map's size) from its edge
# NPC id -> the zone map seen in game where the rule above picks a neighbor (Goldshire, Ironforge's edge, ...).
ZONE_FIX = {1215: 1429, 1218: 1429, 12942: 1422, 2481: 1431}
# The Expert skill books of First Aid, Cooking and Fishing; a vendor sells each. Keep in step with Waypoints/WaypointTrainers.lua.
SKILL_BOOKS = {16084, 16072, 16083}
# Who finishes the Artisan quest of First Aid (Gustaf, Gregory), Cooking (Dirge) and Fishing (Nat Pagle). Keep in step with Waypoints/WaypointTrainers.lua.
ARTISAN_NPCS = {12939, 12920, 8125, 12919}
# npc_trainer.reqskillvalue of the spell that teaches a rank -> the skill cap that rank gives (Apprentice needs none).
RANK_CAPS = {0: 75, 50: 150, 125: 225, 200: 300}
RECIPE_CLASS = 9   # item class of patterns, plans and the like
# FactionTemplate ids of a Human (Alliance) and an Orc (Horde) player.
PLAYER_TEMPLATES = {"alliance": "1", "horde": "2"}

TOKEN = re.compile(r"'((?:[^'\\]|\\.|'')*)'|(-?\d+(?:\.\d+)?(?:[eE][-+]?\d+)?)|(NULL)|([(),;])")
ESCAPES = {"n": "\n", "r": "\r", "t": "\t", "0": "\0", "Z": "\x1a"}


def classic_commit():
    return recipe_sources.newest_commit(CLASSIC_DB)


def download_dump(refresh):
    """The path of classic-db's full dump at its newest commit, downloaded once."""
    commit = classic_commit()
    target = CACHE.parent / "classic-db" / commit / "ClassicDB.sql.gz"
    if refresh or not target.exists():
        dump, = recipe_sources.folder_files(CLASSIC_DB, commit, DUMP_FOLDER, ".sql.gz")
        print(f"downloading {dump} ({commit[:8]})")
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_bytes(fetch(f"https://raw.githubusercontent.com/{CLASSIC_DB}/{commit}/{dump}"))
    return target


@functools.lru_cache(maxsize=None)
def tdb_release():
    """The newest ForeverTDB release: (its tag, where its archive downloads from)."""
    newest = next(r for r in recipe_sources.github(f"{TDB}/releases") if r["tag_name"].startswith(TDB_TAGS))
    archive, = (a["browser_download_url"] for a in newest["assets"] if a["name"].endswith(".7z"))
    return newest["tag_name"], archive


def download_tdb():
    """The path of the newest ForeverTDB release's world database, downloaded and unpacked once."""
    tag, url = tdb_release()
    folder = CACHE.parent / "forever-tdb" / tag.removeprefix(TDB_TAGS)
    if not list(folder.glob(TDB_SQL)):
        print(f"downloading {url.rsplit('/', 1)[-1]} ({tag})")
        archive = folder / "tdb.7z"
        folder.mkdir(parents=True, exist_ok=True)
        archive.write_bytes(fetch(url))
        subprocess.run(["bsdtar", "-xf", archive, "-C", folder, TDB_SQL], check=True)
    sql, = folder.glob(TDB_SQL)
    return sql


def unescape(text):
    return re.sub(r"\\(.)|''", lambda m: "'" if m.group(0) == "''" else ESCAPES.get(m.group(1), m.group(1)), text)


def sql_rows(statement):
    """Yields each parenthesized row of an INSERT ... VALUES statement as a list of Python values."""
    row = None
    for m in TOKEN.finditer(statement, statement.index("VALUES")):
        string, number, null, punct = m.groups()
        if punct == "(":
            row = []
        elif punct == ")":
            yield row
            row = None
        elif punct is None and row is not None:
            if null:
                row.append(None)
            elif number is not None:
                row.append(float(number) if re.search(r"[.eE]", number) else int(number))
            else:
                row.append(unescape(string))


def load_dump(path, wanted):
    """Returns { table: (column names, rows) } for the wanted tables of a SQL dump."""
    columns, found, current = {}, {t: [] for t in wanted}, None
    with (gzip.open if path.suffix == ".gz" else open)(path, "rt", encoding="utf-8", errors="replace") as dump:
        for line in dump:
            if line.startswith("CREATE TABLE `"):
                current = line.split("`")[1]
                columns[current] = []
            elif current and line.startswith("  `"):
                columns[current].append(line.split("`")[1])
            elif line.startswith(")"):
                current = None
            elif line.startswith("INSERT INTO `"):
                table = line.split("`")[1]
                if table in found:
                    found[table].extend(sql_rows(line))
    return {t: (columns[t], found[t]) for t in wanted}


def records(table):
    names, data = table
    return (dict(zip(names, row)) for row in data)


def reagent_items():
    text = RECIPES.read_text(encoding="utf-8")
    block = text[text.index("FP.ReagentUses = {"):]
    return {int(m.group(1)) for m in re.finditer(r"^\s*\[(\d+)\] = \"", block, re.M)}


class Maps:
    """World positions to the zone map a player sees them on, as fractions of that map."""

    def __init__(self, tables):
        zones = {r["ID"]: r["Name_lang"] for r in rows(tables["UiMap"]) if r["Type"] == ZONE_MAP and r["System"] == WORLD_MAP}
        self.zones = {int(ui): name for ui, name in zones.items()}
        capitals = {r["ID"] for r in rows(tables["AreaTable"]) if int(r["Flags_0"]) & CAPITAL_FLAG}
        self.boxes = {}
        for r in rows(tables["UiMapAssignment"]):
            ui = r["UiMapID"]
            # Assignments for a WMO group or doodad place only cover part of a map.
            if ui not in zones or r["WMOGroupID"] != "0" or r["WMODoodadPlacementID"] != "0":
                continue
            x0, y0, x1, y1 = (float(r[k]) for k in ("Region_0", "Region_1", "Region_3", "Region_4"))
            self.boxes.setdefault(int(r["MapID"]), []).append((int(ui), zones[ui], r["AreaID"] in capitals, x0, y0, x1, y1))

    def locate(self, world_map, x, y, ui=None):
        """(ui map, zone name, map x, map y) of the point, or None. The art of neighboring zones overlaps, so a capital
        wins unless the point sits on the edge of its map, and otherwise the map the point is most central on.
        A given ui map wins when it holds the point."""
        held = []
        for box_ui, name, capital, x0, y0, x1, y1 in self.boxes.get(world_map, ()):
            if x0 <= x <= x1 and y0 <= y <= y1:
                mx, my = (y1 - y) / (y1 - y0), (x1 - x) / (x1 - x0)
                held.append((min(mx, 1 - mx, my, 1 - my), capital, box_ui, name, mx, my))
        pool = [h for h in held if h[2] == ui] or [h for h in held if h[1] and h[0] >= CITY_MARGIN] or held
        return max(pool)[2:] if pool else None


def has_word(text, word):
    return re.search(rf"(?<![a-z]){re.escape(word)}(?![a-z])", text) is not None


def add_questie(out, maps, area_ui, skill_names, skip):
    """Adds QuestieDB's profession trainers and bankers that no other source has, the lowest in rank: what a player
    records of one replaces it (Data/Npcs.lua). QuestieDB tells a trainer by its title alone, so it comes with its
    profession and no recipes. Only one its flags mark as a trainer or a banker is taken: a vendor can be titled
    "Alchemist" and a mob "Shadowforge Blacksmith". One with no spot on a zone map or no side it is friendly to is
    left out too. `skip`: NPC ids to leave out. Returns the lines
    to report."""
    report = []
    for npc_id, npc in sorted(recipe_sources.questie_npcs().items()):
        title, flags = npc["subName"].lower(), npc["npcFlags"]
        line = next((line for line, name in sorted(skill_names.items())
                     if has_word(title, name.lower()) and has_word(title, "trainer")
                     or line in CRAFT_TITLES and has_word(title, CRAFT_TITLES[line])), None)
        kinds = [kind for kind, wanted, flag in (("trainers", line is not None, FLAG_TRAINER), ("bankers", has_word(title, "banker"), FLAG_BANKER))
                 if wanted and npc_id not in out[kind] and npc_id not in skip and flags is not None and flags & flag]
        area = next((a for a in sorted(npc["spawns"]) if a in area_ui), None)
        side = npc["friendlyToFaction"]
        if not kinds or area is None or not side:
            continue
        x, y = npc["spawns"][area][0]
        ui = area_ui[area]
        for kind in kinds:
            out[kind][npc_id] = {"npc": npc["name"], "sub": npc["subName"], "line": line if kind == "trainers" else None,
                                 "zone": maps.zones[ui], "uiMap": ui, "x": x / 100, "y": y / 100, "alliance": "A" in side, "horde": "H" in side}
            report.append(f"{kind[:-1]} {npc_id} {npc['name']} <{npc['subName']}>, {maps.zones[ui]}, {side}"
                          + f", flags {flags}")
    return report


def hostile_to(player, npc):
    """FactionTemplateEntry::IsHostileTo of mangos: whether a creature of this template attacks that player."""
    if npc["ID"] == player["ID"]:
        return False
    faction = npc["Faction"]
    if faction != "0":
        if faction in [player[f"Enemies_{i}"] for i in range(8)]:
            return True
        if faction in [player[f"Friend_{i}"] for i in range(8)]:
            return False
    return int(player["EnemyGroup"]) & int(npc["FactionGroup"]) != 0


def base_price(cost):
    """A 1.12 trainer price with the Honored discount taken back out, when it looks recorded with one. Trainer prices
    are multiples of 50 copper from a silver up (209 of the 212 seen on a Forever build are), so one that is not, and
    is exactly 10% under such a multiple, was read by a character with the discount: 405 is 450."""
    if cost < 100 or cost % 50 == 0:
        return cost
    for base in range(cost * 100 // (100 - HONORED) // 50 * 50, cost * 2, 50):
        if base * (100 - HONORED) // 100 == cost:
            return base
        if base * (100 - HONORED) // 100 > cost:
            break
    return cost


def not_sold():
    """{recipe spell: {vendor npc}} from tools/not_sold.tsv."""
    out = {}
    for line in NOT_SOLD.read_text(encoding="utf-8").splitlines():
        if line.strip() and not line.startswith("#"):
            spell, npc = line.split("\t")[:2]
            out.setdefault(int(spell), set()).add(int(npc))
    return out


def not_vendors():
    """{npc: note} from tools/not_vendors.tsv."""
    out = {}
    for line in NOT_VENDORS.read_text(encoding="utf-8").splitlines():
        if line.strip() and not line.startswith("#"):
            npc, note = line.split("\t")[:2]
            out[int(npc)] = note
    return out


def not_in_game():
    """{npc: note} from tools/not_in_game.tsv."""
    out = {}
    for line in NOT_IN_GAME.read_text(encoding="utf-8").splitlines():
        if line.strip() and not line.startswith("#"):
            npc, note = line.split("\t")[:2]
            out[int(npc)] = note
    return out


def vendor_quests():
    """{recipe spell: {vendor npc: quest name}} from tools/vendor_quests.tsv."""
    out = {}
    for line in VENDOR_QUESTS.read_text(encoding="utf-8").splitlines():
        if line.strip() and not line.startswith("#"):
            spell, npc, _, quest = line.split("\t")[:4]
            out.setdefault(int(spell), {})[int(npc)] = quest
    return out


def granted():
    """{recipe spell: {"npcs": {npc}, "skill": the skill the line gives or None, "spec": the specialization or None}}
    from tools/granted_recipes.tsv."""
    out = {}
    for line in GRANTED.read_text(encoding="utf-8").splitlines():
        if line.strip() and not line.startswith("#"):
            spell, npc, skill, spec = line.split("\t")[:4]
            entry = out.setdefault(int(spell), {"npcs": set(), "skill": None, "spec": None})
            entry["npcs"].add(int(npc))
            entry["skill"] = int(skill) if skill else entry["skill"]
            entry["spec"] = int(spec) if spec else entry["spec"]
    return out


def object_sources():
    """{recipe spell: {object: where it is}} from tools/object_sources.tsv."""
    out = {}
    for line in OBJECT_SOURCES.read_text(encoding="utf-8").splitlines():
        if line.strip() and not line.startswith("#"):
            spell, obj, place = line.split("\t")[:3]
            out.setdefault(int(spell), {})[int(obj)] = place
    return out


def npc_spots():
    """{npc: [(ui map, x, y)]} from tools/npc_spots.tsv, x and y in thousandths of the map, in the file's order."""
    out = {}
    for line in NPC_SPOTS.read_text(encoding="utf-8").splitlines():
        if line.strip() and not line.startswith("#"):
            npc, ui, x, y = line.split("\t")[:4]
            out.setdefault(int(npc), []).append((int(ui), round(float(x) * 10), round(float(y) * 10)))
    return out


def recorded_spots():
    """The places players' addons saw an NPC stand in, from Data/Npcs.lua: {npc: [(ui map, x, y)]} in thousandths,
    and the NPCs the game called rare there."""
    spots, rare = {}, set()
    for npc, entry in re.findall(r"^        \[(\d+)\] = \{(.*)\},$", RECORDED.read_text(encoding="utf-8"), re.M):
        listed = re.search(r'\bspots = "([\d:,]+)"', entry)
        for ui, x, y in re.findall(r"(\d+):(\d+):(\d+)", listed.group(1) if listed else ""):
            spots.setdefault(int(npc), []).append((int(ui), int(x), int(y)))
        if re.search(r"\brare = true\b", entry):
            rare.add(int(npc))
    return spots, rare


def place_spots(out, forever_db):
    """Marks the rare NPCs (`rare`: forever-db's rank, or a player's recording) and gives an NPC that stands in one
    of several places all of them (`spots`): the ones tools/npc_spots.tsv lists, then for a rare NPC or one listed
    there forever-db's on the entry's own map and players' recordings, then the entry's own. forever-db's spots on
    another map are left out: zone maps overlap, and it has an NPC by a border once on each. Any other NPC with
    several spots in a source walks between them, and keeps its one position. Returns the lines to report."""
    listed, (seen, seen_rare) = npc_spots(), recorded_spots()
    report = []
    for kind in ("trainers", "bankers", "vendors"):
        for npc_id, entry in sorted(out[kind].items()):
            info = forever_db.get("npc", npc_id) or ()
            if (len(info) > 4 and info[4] == RANK_RARE) or npc_id in seen_rare:
                entry["rare"] = True
            if not (entry.get("rare") or npc_id in listed):
                continue
            spz = forever_db.get("spz", f"c{npc_id}") or {}
            found = [(ui, x, y) for ui in sorted(spz) if ui == entry["uiMap"] for x, y in zip(spz[ui][::2], spz[ui][1::2])]
            own = (entry["uiMap"], round(entry["x"] * 1000), round(entry["y"] * 1000))
            spots = []
            for ui, x, y in listed.get(npc_id, []) + found + seen.get(npc_id, []) + [own]:
                if not any(ui == u and abs(x - a) <= SAME_SPOT and abs(y - b) <= SAME_SPOT for u, a, b in spots):
                    spots.append((ui, x, y))
            if len(spots) > 1:
                entry["spots"] = spots
            report.append(f"  {kind[:-1]} {npc_id} {entry['npc']}: {'rare, ' if entry.get('rare') else ''}{len(spots)} "
                          f"spot{'s' if len(spots) != 1 else ''}")
    for npc_id in sorted(listed.keys() - {i for kind in ("trainers", "bankers", "vendors") for i in out[kind]}):
        sys.exit(f"{NPC_SPOTS.name}: NPC {npc_id} is no trainer, banker or vendor of the data")
    return report


def seen_sources():
    """[(recipe spell, kind, source id, detail)] from tools/seen_sources.tsv, in the file's order."""
    out = []
    for line in SEEN.read_text(encoding="utf-8").splitlines():
        if line.strip() and not line.startswith("#"):
            spell, kind, source_id, detail = (line.split("\t") + [""] * 4)[:4]
            out.append((int(spell), kind, int(source_id), detail.strip()))
    return out


def recorded():
    """What players' trainer windows showed, from Data/Npcs.lua: {recipe spell: {npc}} seen teaching it,
    {recipe spell: {npc}} whose full list lacked it, {recipe spell: (skill, cost)} asked for it."""
    text = RECORDED.read_text(encoding="utf-8")

    def block(name, entry):
        body = re.search(rf"^    {name} = \{{\n(.*?)^    \}},", text, re.S | re.M)
        return re.findall(rf"\[(\d+)\] = {entry}", body.group(1)) if body else []

    taught = {int(spell): {int(i) for i in ids.split(",")} for spell, ids in block("trainerRecipes", r'"([\d,]+)"')}
    absent = {int(spell): {int(i) for i in ids.split(",")} for spell, ids in block("trainerNot", r'"([\d,]+)"')}
    learn = {int(spell): (int(skill), int(cost)) for spell, skill, cost in block("trainerLearn", r"\{ (\d+), (\d+) \}")}
    return taught, absent, learn


def recorded_quests():
    """The quests players' addons saw give a recipe when handed in, from Data/Npcs.lua: {recipe spell: {quest}}."""
    body = re.search(r"^    questRecipes = \{\n(.*?)^    \},", RECORDED.read_text(encoding="utf-8"), re.S | re.M)
    return {int(spell): {int(i) for i in ids.split(",")}
            for spell, ids in re.findall(r'\[(\d+)\] = "([\d,]+)"', body.group(1) if body else "")}


def recorded_supply():
    """What players' vendor windows showed of a recipe item's supply, from Data/Npcs.lua: {(vendor, item): whether it
    was limited}. An item seen both ways counts as limited, as the addon has it."""
    text = RECORDED.read_text(encoding="utf-8")
    body = re.search(r"^    vendors = \{\n(.*?)^    \},", text, re.S | re.M)
    seen = {}
    for npc, entry in re.findall(r"^        \[(\d+)\] = \{(.*)\},$", body.group(1) if body else "", re.M):
        for field, limited in (("noLimit", False), ("limited", True)):
            ids = re.search(rf'\b{field} = "([\d,]+)"', entry)
            for item in re.findall(r"\d+", ids.group(1) if ids else ""):
                seen[int(npc), int(item)] = limited
    return seen


def apply_supply(sources, item_spell, names):
    """A vendor's supply of a recipe as players saw it replaces what the sources say of it (1.12's data, mostly):
    Forever's vendors don't always follow it. Only for a vendor some source lists. Returns the lines to report."""
    report = []
    for (npc, item), limited in sorted(recorded_supply().items()):
        spell = item_spell.get(item)
        if spell is None or npc not in sources.by_spell.get(spell, {}).get("V", {}):
            continue
        if ((spell, npc) in sources.limited) != limited:
            (sources.limited.add if limited else sources.limited.discard)((spell, npc))
            report.append(f"{names(spell)} ({spell}): vendor {npc}'s supply is {'limited' if limited else 'not limited'}"
                          f" (was {'not limited' if limited else 'limited'})")
    return report


def apply_recorded(sources, recipes, classic_learn, forever_learn, trainer_learn, names):
    """Players' recordings come before every other source. A trainer seen teaching a recipe is a source of it ("p"). A
    trainer whose full list lacked a recipe is taken off it, and a recipe left with no trainer loses the skill and cost
    1.12's trainers asked. The skill and cost a trainer asked replace any other. Returns the lines to report."""
    taught, absent, learn = recorded()
    report = []
    for spell, npcs in taught.items():
        if spell in recipes:
            for npc in npcs:
                sources.add(spell, "T", npc, "p")
    for spell, npcs in sorted(absent.items()):
        by_kind = sources.by_spell.get(spell, {})
        trainers = by_kind.get("T", {})
        gone = sorted(npc for npc in npcs if trainers.get(npc, "p") != "p")
        for npc in gone:
            del trainers[npc]
        if gone and not trainers:
            del by_kind["T"]
            if not by_kind:
                del sources.by_spell[spell]
            was = trainer_learn.pop(spell, None)
            classic_learn.pop(spell, None)
            forever_learn.pop(spell, None)
            report.append(f"{names(spell)} ({spell}): no trainer teaches it; taken off {gone}"
                          + (f", with its skill {was[0]} and cost {was[1]}" if was else ""))
        elif gone:
            report.append(f"{names(spell)} ({spell}): taken off {gone}; {len(trainers)} other trainers keep it")
    for spell, (skill, cost) in sorted(learn.items()):
        if spell in recipes and sources.by_spell.get(spell, {}).get("T"):
            was = trainer_learn.get(spell)
            forever_learn[spell] = (skill, cost)
            trainer_learn[spell] = (skill, cost, True)
            if not was or was[:2] != (skill, cost):
                report.append(f"{names(spell)} ({spell}): a trainer asks skill {skill}, {cost} copper"
                              + (f" (was skill {was[0]}, {was[1]} copper{'' if was[2] else ', from 1.12'})" if was else " (new)"))
    return report


def generate(tables, sql, tdb):
    spell_names = {r["ID"]: r["Name_lang"] for r in rows(tables["SpellName"])}
    skill_names = {int(r["ID"]): r["DisplayName_lang"] for r in rows(tables["SkillLine"]) if int(r["ID"]) in PROFESSIONS}
    recipe_skill = {}
    skill_set = set(skill_names.values())
    for r in rows(tables["SkillLineAbility"]):
        line, spell = int(r["SkillLine"]), int(r["Spell"])
        if line in PROFESSIONS and r["AcquireMethod"] != "3":
            recipe_skill.setdefault(spell, line)
    recipes = recipe_sources.recipes(tables)
    sources = recipe_sources.Sources()
    learns, classic_spells, skill_step = {}, {}, {}
    for r in records(sql["spell_template"]):
        if r["Id"] in recipes:
            classic_spells[r["Id"]] = r
        for i in "123":
            if r[f"Effect{i}"] == LEARN_SPELL and r[f"EffectTriggerSpell{i}"]:
                learns.setdefault(r["Id"], r[f"EffectTriggerSpell{i}"])
            if r[f"Effect{i}"] == SKILL_STEP and r[f"EffectMiscValue{i}"] in PROFESSIONS:
                skill_step[r["Id"]] = r[f"EffectMiscValue{i}"]
    teleports = {r["id"]: r for r in records(sql["areatrigger_teleport"])}
    exits = {instance: (teleports[trigger], ui) for instance, (trigger, ui) in DUNGEON_EXITS.items()}

    templates = {r["ID"]: r for r in rows(tables["FactionTemplate"])}
    players = {side: templates[tid] for side, tid in PLAYER_TEMPLATES.items()}
    maps = Maps(tables)
    reagents = reagent_items() | SKILL_BOOKS

    spawns = {}
    for c in sorted(records(sql["creature"]), key=lambda c: c["guid"]):
        spawns.setdefault(c["id"], []).append(c)

    # A 1.12 recipe item teaches through a teaching spell too: item -> recipe spell, joined by ID.
    item_recipe = {}
    for r in records(sql["item_template"]):
        for i in "12345":
            spell = learns.get(r[f"spellid_{i}"], r[f"spellid_{i}"])
            if r["class"] == RECIPE_CLASS and spell in recipes:
                item_recipe[r["entry"]] = spell

    # (from a template, entry) -> {item: whether its supply is limited}
    trainer_spells, vendor_items = {}, {}
    for table in ("npc_trainer", "npc_trainer_template"):
        for r in records(sql[table]):
            trainer_spells.setdefault((table.endswith("template"), r["entry"]), set()).add(r["spell"])
    for table in ("npc_vendor", "npc_vendor_template"):
        for r in records(sql[table]):
            vendor_items.setdefault((table.endswith("template"), r["entry"]), {})[r["item"]] = r["maxcount"] > 0
    stock_rows = [(item, limited) for stock in vendor_items.values() for item, limited in stock.items() if item in item_recipe]
    stats = {"classic recipes sold by a vendor": len({item_recipe[item] for item, _ in stock_rows}),
             "limited-supply rows": sum(limited for _, limited in stock_rows)}

    # (from a template, entry) -> {(spell, skill needed to learn it)}, to tell which ranks a trainer teaches.
    trainer_reqs = {}
    # recipe spell -> {(skill needed to learn it, cost in copper)} of 1.12's trainers, a price recorded with the
    # Honored discount put back to the trainer's own (base_price); `undiscounted` are the recipes that had one.
    classic_learn, undiscounted = {}, set()
    # A rank's teaching spell ("Journeyman Alchemist") learns the spell that raises its profession's cap; (skill
    # line, cap) for a rank's spell and the skill it asks, None for any other.
    def rank_of(spell, skill):
        line = skill_step.get(learns.get(spell))
        return (line, RANK_CAPS[skill]) if line and skill in RANK_CAPS else None
    # (skill line, cap) -> {cost in copper} of 1.12's trainers, discounted prices put back.
    classic_ranks = {}
    for table in ("npc_trainer", "npc_trainer_template"):
        for r in records(sql[table]):
            trainer_reqs.setdefault((table.endswith("template"), r["entry"]), set()).add((r["spell"], r["reqskillvalue"]))
            spell = learns.get(r["spell"], r["spell"])
            rank = rank_of(r["spell"], r["reqskillvalue"])
            if rank:
                classic_ranks.setdefault(rank, set()).add(base_price(r["spellcost"]))
            if spell in recipes:
                cost = base_price(r["spellcost"])
                undiscounted.update({spell} if cost != r["spellcost"] else ())
                classic_learn.setdefault(spell, set()).add((r["reqskillvalue"], cost))

    def sides_of(faction):
        npc = templates.get(str(faction))
        return {side: not (npc and hostile_to(p, npc)) for side, p in players.items()}

    # recipe spell -> the spell each of its 1.12 trainers only teaches to those who know it (0: to anyone)
    classic_spec = {}
    out = {"trainers": {}, "bankers": {}, "vendors": {}, "artisan": {}}
    for t in records(sql["creature_template"]):
        flags = t["NpcFlags"]
        if not flags & (FLAG_TRAINER | FLAG_VENDOR | FLAG_BANKER) and t["Entry"] not in ARTISAN_NPCS:
            continue
        spot = next(filter(None, (maps.locate(s["map"], s["position_x"], s["position_y"], ZONE_FIX.get(t["Entry"])) for s in spawns.get(t["Entry"], ()))), None)
        dungeon = None
        if not spot:
            dungeon = next((s["map"] for s in spawns.get(t["Entry"], ()) if s["map"] in exits), None)
            if not dungeon:
                continue
            door, door_ui = exits[dungeon]
            spot = maps.locate(door["target_map"], door["target_position_x"], door["target_position_y"], door_ui)
        ui, zone, x, y = spot
        sides = sides_of(t["Faction"])
        entry = {"npc": t["Name"], "sub": t["SubName"], "zone": zone, "uiMap": ui, "x": x, "y": y,
                 "alliance": sides["alliance"], "horde": sides["horde"], "dungeon": dungeon}
        if not (sides["alliance"] or sides["horde"]):
            continue

        if t["Entry"] in ARTISAN_NPCS:
            out["artisan"][t["Entry"]] = dict(entry)
        if flags & FLAG_TRAINER and t["Entry"] not in NOT_TRAINERS:
            spells = trainer_spells.get((False, t["Entry"]), set()) | trainer_spells.get((True, t["TrainerTemplateId"]), set())
            taught = {learns.get(s, s) for s in spells}
            # A profession trainer teaches the profession itself (a spell named like it) and its recipes.
            skills = [n for n in (spell_names.get(str(s)) for s in taught) if n in skill_set]
            skills = skills or [skill_names[recipe_skill[s]] for s in taught if s in recipe_skill]
            if skills:
                entry["skill"] = max(set(skills), key=skills.count)
                entry["line"] = next(line for line, name in skill_names.items() if name == entry["skill"])
                # The spells named like the profession are its ranks; the skill each needs says which rank.
                reqs = trainer_reqs.get((False, t["Entry"]), set()) | trainer_reqs.get((True, t["TrainerTemplateId"]), set())
                entry["ranks"] = sorted({RANK_CAPS[need] for s, need in reqs
                                         if spell_names.get(str(learns.get(s, s))) == entry["skill"] and need in RANK_CAPS})
                out["trainers"][t["Entry"]] = entry
                for s in taught & recipes.keys():
                    sources.add(s, "T", t["Entry"], "c")
                    classic_spec.setdefault(s, set()).add(t["TrainerSpell"])
        if flags & FLAG_BANKER:
            out["bankers"][t["Entry"]] = dict(entry)
        if flags & FLAG_VENDOR:
            stock = vendor_items.get((True, t["VendorTemplateId"]), {}) | vendor_items.get((False, t["Entry"]), {})
            items = sorted(stock.keys() & reagents)
            sold = {item: limited for item, limited in stock.items() if item in item_recipe}
            if items or sold:
                v = dict(entry)
                v["items"] = items
                # The reagents it sells in a limited supply: Have Main Materials counts only the rest as always for sale.
                v["limited"] = [item for item in items if stock[item]]
                out["vendors"][t["Entry"]] = v
            for item, limited in sold.items():
                sources.add(item_recipe[item], "L" if limited else "V", t["Entry"], "c")

    # A limited supply counts for a vendor classic-db has no spawn for too (Super-Seller 680, Vendor-Tron 1000 in
    # Desolace), which the loop above skips: QuestieDB or forever-db may list and place it.
    for t in records(sql["creature_template"]):
        if t["NpcFlags"] & FLAG_VENDOR:
            stock = vendor_items.get((True, t["VendorTemplateId"]), {}) | vendor_items.get((False, t["Entry"]), {})
            for item, limited in stock.items():
                if limited and item in item_recipe:
                    sources.mark_limited(item_recipe[item], t["Entry"])

    # ForeverTDB: trainer list -> {recipe spell: (skill, cost)} of the rows seen on a Forever build.
    forever, forever_learn = {}, {}
    # recipe spell -> the specialization a trainer asks for it (Goblin Engineer): every 1.12 trainer of the recipe
    # teaches only its specialists, or a trainer list asks for the ability.
    known_specs = specializations()
    specs = {spell: next(iter(asked)) for spell, asked in classic_spec.items() if len(asked) == 1 and 0 not in asked}
    for r in records(tdb["trainer_spell"]):
        spell = r["SpellId"]
        if spell in recipes:
            specs.update({spell: r[f"ReqAbility{i}"] for i in "123" if r[f"ReqAbility{i}"] in known_specs})
        if r["VerifiedBuild"] >= FOREVER_BUILDS and spell in recipes:
            learn = forever.setdefault(r["TrainerId"], {})[spell] = (r["ReqSkillRank"], r["MoneyCost"])
            forever_learn[spell] = min(learn, forever_learn.get(spell, learn))
    # recipe spell -> (skill needed to learn it, cost in copper, seen on a Forever build); the lowest skill listed.
    trainer_learn = {spell: (*min(learn), False) for spell, learn in classic_learn.items()}
    trainer_learn.update({spell: (*learn, True) for spell, learn in forever_learn.items()})
    # (skill line, cap) -> (cost in copper, seen on a Forever build) of each rank: Forever's rows, else 1.12's. Of
    # several prices the dearest, as a lower one is a discounted recording. 1.12 asks 10% less for some professions'
    # ranks (Journeyman Tailor 450, Expert Miner 4500) than for the rest, and wherever Forever's price of such a rank
    # was seen it is the round one (500, 5000), so a 1.12 price 10% under what Forever asks for the same rank of
    # another profession is taken to be that price.
    forever_ranks = {}
    for r in records(tdb["trainer_spell"]):
        rank = r["VerifiedBuild"] >= FOREVER_BUILDS and rank_of(r["SpellId"], r["ReqSkillRank"])
        if rank:
            forever_ranks.setdefault(rank, set()).add(r["MoneyCost"])
    forever_rank_costs = {(cap, max(costs)) for (_, cap), costs in forever_ranks.items()}
    def round_rank(cap, cost):
        return next((c for k, c in forever_rank_costs if k == cap and c * (100 - HONORED) // 100 == cost), cost)
    rank_prices = {rank: (round_rank(rank[1], max(costs)), False) for rank, costs in classic_ranks.items()}
    rank_prices.update({rank: (max(costs), True) for rank, costs in forever_ranks.items()})
    classic_npcs = {t["Entry"] for t in records(sql["creature_template"])}
    sources.classic_creatures = classic_npcs
    tdb_templates = {t["entry"]: t for t in records(tdb["creature_template"]) if t["npcflag"] & FLAG_TRAINER}
    tdb_spawns = {}
    for c in sorted(records(tdb["creature"]), key=lambda c: c["guid"]):
        if c["id"] in tdb_templates:
            tdb_spawns.setdefault(c["id"], []).append(c)
    for link in sorted(records(tdb["creature_trainer"]), key=lambda r: (r["CreatureID"], r["TrainerID"])):
        npc_id, taught = link["CreatureID"], forever.get(link["TrainerID"])
        # Only Forever's own trainers: which list a 1.12 NPC is tied to comes from the dump's 1.12 base.
        if not taught or npc_id in classic_npcs:
            continue
        if npc_id not in out["trainers"]:
            t = tdb_templates.get(npc_id)
            spot = next(filter(None, (maps.locate(s["map"], s["position_x"], s["position_y"]) for s in tdb_spawns.get(npc_id, ()))), None)
            sides = t and sides_of(t["faction"])
            if not spot or not (sides["alliance"] or sides["horde"]):
                continue
            lines = [recipes[s] for s in taught]
            out["trainers"][npc_id] = {"npc": t["name"], "sub": t["subname"], "line": max(set(lines), key=lines.count),
                                       "zone": spot[1], "uiMap": spot[0], "x": spot[2], "y": spot[3],
                                       "alliance": sides["alliance"], "horde": sides["horde"]}
        for s in taught:
            sources.add(s, "T", npc_id, "d")

    # The skill a trainer asks for before it trains you at all: the higher of what its "Train me" option's conditions
    # ask (Georgio Bolero, Artisan Tailor: 125) and the least any spell on its list asks (the blacksmithing
    # specialization trainers: 225). An NPC with more than one trainer option takes its lowest.
    option_skill, list_skill = {}, {}
    for c in records(tdb["conditions"]):
        if (c["SourceTypeOrReferenceId"], c["ConditionTypeOrReference"], c["NegativeCondition"]) == (GOSSIP_OPTION, CONDITION_SKILL, 0):
            key = (c["SourceGroup"], c["SourceEntry"])
            option_skill[key] = max(option_skill.get(key, 0), c["ConditionValue2"])
    for r in records(tdb["trainer_spell"]):
        list_skill[r["TrainerId"]] = min(list_skill.get(r["TrainerId"], r["ReqSkillRank"]), r["ReqSkillRank"])
    for link in records(tdb["creature_trainer"]):
        entry = out["trainers"].get(link["CreatureID"])
        if entry and link["TrainerID"] in list_skill:
            need = max(option_skill.get((link["MenuID"], link["OptionID"]), 0), list_skill[link["TrainerID"]])
            entry["min_skill"] = min(entry.get("min_skill", need), need)
    stats["trainers with a skill gate"] = sum(1 for e in out["trainers"].values() if e.get("min_skill"))

    stats["recorded"] = apply_recorded(sources, recipes, classic_learn, forever_learn, trainer_learn,
                                       lambda spell: spell_names.get(str(spell), "?"))

    # Recipes a player saw an NPC teach for free from a dialog choice: no trainer window opens, so no recording has
    # them. The NPC is a source seen in Forever, and the recipe costs nothing; the skill stays what the sources say,
    # and is the line's own where they have none, with the specialization it names.
    free = []
    for spell, grant in sorted(granted().items()):
        npcs = grant["npcs"]
        if spell not in recipes:
            sys.exit(f"{GRANTED.name}: {spell} is not a recipe")
        for npc in sorted(npcs):
            sources.add(spell, "T", npc, "p")
        was = trainer_learn.get(spell)
        if was and grant["skill"] not in (None, was[0]):
            sys.exit(f"{GRANTED.name}: the sources have skill {was[0]} for {spell}, the line {grant['skill']}")
        if not was and grant["skill"] is None:
            sys.exit(f"{GRANTED.name}: no source has the skill {spell} asks; give it on the line")
        skill = was[0] if was else grant["skill"]
        if grant["spec"]:
            if grant["spec"] not in known_specs:
                sys.exit(f"{GRANTED.name}: {grant['spec']} is not a specialization ({spell})")
            specs[spell] = grant["spec"]
        forever_learn[spell] = (skill, 0)
        trainer_learn[spell] = (skill, 0, True)
        free.append(f"{spell_names.get(str(spell), '?')} ({spell}): free from {sorted(npcs)}, skill {skill}"
                    + (f" (was {was[1]} copper)" if was else ", from the line")
                    + (f", specialization {grant['spec']}" if grant["spec"] else ""))
    stats["granted"] = free

    # Forever's recipe items, and who sells, drops or rewards them.
    item_spell = recipe_sources.recipe_items(tables, recipes)
    stats["QuestieDB sources"] = recipe_sources.questie(item_spell, sources)
    # A 1.12 quest that teaches a recipe itself, with no recipe item for the other sources to list: classic-db's
    # reward spells (the spell cast on the player, or the one shown as the reward), through the teaching spell.
    taught_by_quest = set()
    for q in records(sql["quest_template"]):
        for field in ("RewSpell", "RewSpellCast"):
            spell = learns.get(q[field], q[field])
            if spell in recipes:
                sources.add(spell, "Q", q["entry"], "c")
                taught_by_quest.add((spell, q["entry"]))
    stats["classic quests that teach a recipe"] = len(taught_by_quest)
    # A recipe item a profession crafts (Recipe: Goblin Rocket Fuel, which engineers make): the recipes that make it,
    # from the Forever client.
    crafted = recipe_sources.crafted_items(tables, recipes)
    for item, spell in item_spell.items():
        for maker in crafted.get(item, ()):
            sources.add(spell, "C", maker, "w")
    stats["recipe items a recipe crafts"] = sum(1 for item in item_spell if item in crafted)
    forever_db = recipe_sources.ForeverDB()
    forever_db.add(item_spell, sources)
    stats["forever-db sources"] = forever_db.count
    net = recipe_sources.ForeverDBNet()
    stats["net"] = (net.add(item_spell, sources, forever_db), net.unmatched, net.credit, net.version, net.unlimited)
    stats["boss loot"] = net.boss_loot(item_spell, sources, forever_db)
    stats["forever-db drops counted in Forever"] = forever_db.counted
    drop_tables = recipe_sources.DropTables()
    drop_tables.add(item_spell, sources, forever_db)
    stats["Drop Tables drops counted in Forever"] = drop_tables.counted
    stats["drop tables"] = drop_tables
    # Objects a player saw teach a recipe when used: they hold no recipe item, so no source above ties them to it.
    # Using one always teaches the recipe: a chance of 100%.
    taught_by, places = [], {}
    for spell, objects in sorted(object_sources().items()):
        if spell not in recipes:
            sys.exit(f"{OBJECT_SOURCES.name}: {spell} is not a recipe")
        for obj in sorted(objects):
            name = forever_db.get("obj", obj)
            if not name:
                sys.exit(f"{OBJECT_SOURCES.name}: forever-db has no name for object {obj}")
            sources.add(spell, "O", obj, "p", 10000)
            places[obj] = objects[obj]
            taught_by.append(f"{spell_names.get(str(spell), '?')} ({spell}): {name[0]} ({obj})")
    stats["object sources"] = (taught_by, places)
    stats["ptr"] = sorted(f"{npc} {text}" for npc, text in forever_db.ptr().items())
    # An area's zone map, as the client assigns it: QuestieDB places things by area.
    area_ui = {}
    for r in rows(tables["UiMapAssignment"]):
        if int(r["UiMapID"]) in maps.zones and r["AreaID"] != "0":
            area_ui.setdefault(int(r["AreaID"]), int(r["UiMapID"]))
    stats["questie npcs"] = add_questie(out, maps, area_ui, skill_names, NOT_TRAINERS | forever_db.ptr().keys())
    # An NPC that grants a recipe and that no source lists as a trainer (its dialog teaches, it has no trainer
    # window) is placed from QuestieDB. It trains nobody below the skill its recipe asks, and it is no trainer of the
    # profession (`grants`): the addon names it for its recipe only, never as a place to train a rank.
    questie_npcs = recipe_sources.questie_npcs()
    for spell, grant in sorted(granted().items()):
        for npc_id in sorted(grant["npcs"] - out["trainers"].keys()):
            npc = questie_npcs.get(npc_id)
            area = npc and next((a for a in sorted(npc["spawns"]) if a in area_ui), None)
            if area is None or not npc["friendlyToFaction"]:
                sys.exit(f"{GRANTED.name}: no source has a name, a place and a side for NPC {npc_id}")
            x, y = npc["spawns"][area][0]
            ui, side = area_ui[area], npc["friendlyToFaction"]
            out["trainers"][npc_id] = {"npc": npc["name"], "sub": npc["subName"], "line": recipes[spell], "zone": maps.zones[ui],
                                       "uiMap": ui, "x": x / 100, "y": y / 100, "alliance": "A" in side, "horde": "H" in side,
                                       "min_skill": trainer_learn[spell][0], "grants": True}
            stats["granted"].append(f"  NPC {npc_id} {npc['name']} <{npc['subName']}> placed from QuestieDB: {maps.zones[ui]}, {side}")
    stats["ForeverDB.net sources"] = net.count
    # A quest QuestieDB's players' traces saw turned in is live in Forever: its reward, where a Forever data set
    # names it, counts as traced there ("t").
    stats["traced quests"] = [f"{spell_names.get(str(spell), '?')} ({spell}): quest {quest}"
                              for spell, quest in recipe_sources.trace_quests(sources)]
    # Trainers, vendors, drops and quests a player saw give a recipe and told of: sources seen in Forever ("p"), as
    # the addon's recordings are. A line the other data can't show, or that a recording or another hand-reviewed file
    # speaks against, stops the run: nothing is guessed.
    told, never_taught, asked = [], recorded()[1], recorded()[2]
    spell_items = {}
    for item, spell in item_spell.items():
        spell_items.setdefault(spell, []).append(item)
    for spell, kind, source_id, detail in seen_sources():
        where = f"{SEEN.name}: {spell} {kind} {source_id}"
        if spell not in recipes:
            sys.exit(f"{where}: {spell} is not a recipe")
        if kind not in SEEN_KINDS:
            sys.exit(f"{where}: the kind is one of {', '.join(SEEN_KINDS)}")
        if detail and kind != "T":
            sys.exit(f"{where}: only a trainer has a detail (the skill and the cost in copper)")
        name = None
        if kind == "T":
            if source_id not in out["trainers"]:
                sys.exit(f"{where}: no source has this trainer's name and place; record it in game")
            if source_id in never_taught.get(spell, ()):
                sys.exit(f"{where}: a recording has this trainer's full list without the recipe")
            if detail:
                if not re.fullmatch(r"\d+ \d+", detail):
                    sys.exit(f"{where}: a trainer's detail is the skill and the cost in copper, as in 195 6500")
                learn = tuple(map(int, detail.split()))
                if asked.get(spell, learn) != learn:
                    sys.exit(f"{where}: a recording has skill {asked[spell][0]} and {asked[spell][1]} copper for the recipe")
                forever_learn[spell] = learn
                trainer_learn[spell] = (*learn, True)
            elif spell not in trainer_learn:
                sys.exit(f"{where}: no source has the skill and cost of the recipe; give them as the detail")
            name = out["trainers"][source_id]["npc"]
        elif kind in "VL":
            if source_id in not_vendors() or source_id in not_sold().get(spell, ()):
                sys.exit(f"{where}: {NOT_VENDORS.name} or {NOT_SOLD.name} says this vendor does not sell it")
            if source_id in not_in_game():
                sys.exit(f"{where}: {NOT_IN_GAME.name} says this vendor is not in Forever yet; take the line out there")
            entry = out["vendors"].get(source_id) or forever_db.npc(source_id, maps.zones) or net.npc(source_id, maps.zones)
            if not entry:
                sys.exit(f"{where}: no source has this vendor's name and place; record it in game")
            if any(recorded_supply().get((source_id, item), kind == "L") != (kind == "L") for item in spell_items.get(spell, ())):
                sys.exit(f"{where}: a recording has this vendor's supply of the recipe the other way")
            sources.limited.discard((spell, source_id))
            name = entry["npc"]
        elif kind == "D":
            name = (forever_db.get("npc", source_id) or [None])[0]
            if not name:
                sys.exit(f"{where}: forever-db has no name for this creature")
        sources.add(spell, kind, source_id, "p")
        told.append((spell, kind, source_id, name))
    # A quest a player's addon saw give a recipe when it was handed in is a source of it seen in Forever ("p").
    handed_in = [(spell, quest) for spell, ids in sorted(recorded_quests().items()) if spell in recipes for quest in sorted(ids)]
    for spell, quest in handed_in:
        sources.add(spell, "Q", quest, "p")
    # A vendor classic-db doesn't have selling a recipe or a reagent is placed from forever-db, else where
    # ForeverDB.net's players saw it.
    for by_kind in sources.by_spell.values():
        for npc_id in by_kind.get("V", ()):
            entry = npc_id not in out["vendors"] and (forever_db.npc(npc_id, maps.zones) or net.npc(npc_id, maps.zones))
            if entry:
                out["vendors"][npc_id] = entry
    # A creature or object another source names as dropping a recipe before forever-db has its name (QuestieDB's
    # traces do, of Forever's new creatures): there is nobody to show yet. It comes in with the run after its name does.
    nameless = set()
    for by_kind in sources.by_spell.values():
        for kind, table in recipe_sources.NAMED_IN.items():
            for source_id in [i for i in by_kind.get(kind, {}) if not forever_db.get(table, i)]:
                del by_kind[kind][source_id]
                nameless.add(source_id)
            if kind in by_kind and not by_kind[kind]:
                del by_kind[kind]
    for spell in [spell for spell, by_kind in sources.by_spell.items() if not by_kind]:
        del sources.by_spell[spell]
    stats["droppers without a name left out"] = len(nameless)
    # A lockbox, a junkbox or a fishing catch holds any world drop of its level, recipes among them: listing them
    # under every such recipe says nothing about where to look. An item that holds more than GENERAL_CONTAINER
    # recipes counts as one of those and comes off them, but for a recipe with no other source.
    held = {}
    for spell, by_kind in sources.by_spell.items():
        for item in by_kind.get("I", ()):
            held.setdefault(item, set()).add(spell)
    general = {item for item, spells in held.items() if len(spells) > GENERAL_CONTAINER}
    for by_kind in sources.by_spell.values():
        if len(by_kind) > 1 and "I" in by_kind:
            for item in general & by_kind["I"].keys():
                del by_kind["I"][item]
            if not by_kind["I"]:
                del by_kind["I"]
    stats["general loot containers left out"] = len(general)
    stats["items that hold a recipe"] = len(held) - len(general)
    # Who drops or holds each recipe, for the sources the file lists, from forever-db.
    # The dungeons, raids and battlegrounds each of them stands in, from the spawns of classic-db and ForeverTDB.
    instances = {int(r["ID"]): r["MapName_lang"] for r in rows(tables["Map"]) if r["InstanceType"] != "0"}
    inside = {"D": {}, "O": {}}
    for kind, table in (("D", "creature"), ("O", "gameobject")):
        for dump in (sql, tdb):
            for r in records(dump[table]):
                if r["map"] in instances:
                    inside[kind].setdefault(r["id"], set()).add(r["map"])
    droppers = {"D": {}, "O": {}}
    for spell in sources.by_spell:
        for part in sources.text(spell).split(";"):
            if part[:1] in droppers and ":" in part:
                for source_id in map(int, part.split(":")[1].split(",")):
                    if source_id not in droppers[part[0]]:
                        droppers[part[0]][source_id] = (*forever_db.dropper(source_id, part[0] == "O", maps.zones),
                                                         sorted(inside[part[0]].get(source_id, ())))
    stats["droppers"] = sum(len(d) for d in droppers.values())
    stats["droppers placed"] = sum(1 for d in droppers.values() for e in d.values() if e[2])
    stats["droppers in a dungeon"] = sum(1 for d in droppers.values() for e in d.values() if e[3])
    # Each of those dungeons, and its entrance on a zone map from QuestieDB: matched by the areas the client puts on
    # the instance's map, else by name.
    areas_on = {}
    for r in rows(tables["AreaTable"]):
        areas_on.setdefault(int(r["ContinentID"]), set()).add(int(r["ID"]))
    doors = [d for d in recipe_sources.dungeon_doors() if d[3] in area_ui]

    def entrance(m):
        here = areas_on.get(m, set())
        door = next((d for d in doors if here & {d[0], *d[2]}), None) or next((d for d in doors if d[1] == instances[m]), None)
        return {"name": instances[m], **({"uiMap": area_ui[door[3]], "x": door[4] / 100, "y": door[5] / 100} if door else {})}

    dungeons = {m: entrance(m) for m in sorted({m for d in droppers.values() for e in d.values() for m in e[3]})}
    stats["dungeons with an entrance"] = sum(1 for d in dungeons.values() if "uiMap" in d)

    # Where each quest that rewards a recipe is given, from forever-db. One whose giver stands in a dungeon is put at
    # that dungeon's entrance, as a trainer in one is.
    def giver_door(giver):
        for m in sorted(inside["O" if giver[0] == "o" else "D"].get(int(giver[1:]), ())):
            d = entrance(m)
            if "uiMap" in d:
                return d["uiMap"], d["x"], d["y"], m

    quests = {}
    for by_kind in sources.by_spell.values():
        for quest_id in by_kind.get("Q", ()):
            entry = quest_id not in quests and forever_db.quest(quest_id, maps.zones, giver_door)
            if entry:
                quests[quest_id] = entry
    stats["recipe quests placed"] = len(quests)
    # What each asks you to bring: 1.12's items with their counts where classic-db has the quest, else forever-db's
    # items without counts (a quest new in Forever).
    asked = {q["entry"]: q for q in records(sql["quest_template"]) if q["entry"] in quests}
    for quest_id, e in quests.items():
        q = asked.get(quest_id)
        e["bring"] = ([(q[f"ReqItemId{i}"], q[f"ReqItemCount{i}"]) for i in range(1, 5) if q[f"ReqItemId{i}"]] if q
                      else [(item, 0) for item in e["bring_ids"]])
    stats["recipe quests with a skill, a quest before, items to bring"] = [
        sum(1 for e in quests.values() if e[k] or k == "after" and e["after_all"]) for k in ("skill", "after", "bring")]
    stats["recipe quests in a dungeon"] = sum(1 for q in quests.values() if q["dungeon"])
    # What a player told of has to show: a creature with a spot or a dungeon, a quest with a giver that has one.
    seen = []
    for spell, kind, source_id, name in told:
        where = f"{SEEN.name}: {spell} {kind} {source_id}"
        if kind == "D" and not any(droppers["D"].get(source_id, ())[2:]):
            sys.exit(f"{where}: no source has a place for this creature")
        if kind == "Q":
            if source_id not in quests:
                sys.exit(f"{where}: forever-db has no quest of this id with a giver that has a place")
            name = quests[source_id]["quest"]
        seen.append(f"{spell_names.get(str(spell), '?')} ({spell}): {SEEN_KINDS[kind]} {name} ({source_id})"
                    + (", limited supply" if kind == "L" else ""))
    stats["seen"] = seen
    # A recorded quest no source has a placed giver for stays in the data, and shows once one has it.
    stats["handed in"] = [f"{spell_names.get(str(spell), '?')} ({spell}): quest "
                          + (f"{quests[quest]['quest']} ({quest})" if quest in quests else f"{quest}, not listed: no source has its giver's place")
                          for spell, quest in handed_in]
    # Vendors reviewed by hand as not selling a recipe come off it, whatever source named them.
    banned, dropped = not_sold(), []
    for spell, npcs in sorted(banned.items()):
        by_kind = sources.by_spell.get(spell, {})
        gone = sorted(npc for npc in npcs if by_kind.get("V", {}).pop(npc, None))
        for kind in "VD":  # forever-db also lists a vendor as dropping what it sells
            for npc in npcs:
                by_kind.get(kind, {}).pop(npc, None)
            if kind in by_kind and not by_kind[kind]:
                del by_kind[kind]
        if spell in sources.by_spell and not by_kind:
            del sources.by_spell[spell]
        dropped.append(f"{spell_names.get(str(spell), '?')} ({spell}): vendors {sorted(npcs)} do not sell it"
                       + (f"; taken off {gone}" if gone else "; no source named them"))
    stats["not sold"] = (banned, dropped)
    # Vendors a player puts down come off every recipe and out of the vendors, whatever source named them.
    placed, unlisted = not_vendors(), []
    for npc, note in sorted(placed.items()):
        spells = []
        for spell, by_kind in list(sources.by_spell.items()):
            for kind in "VD":  # forever-db also lists a vendor as dropping what it sells
                if by_kind.get(kind, {}).pop(npc, None) is not None and kind == "V":
                    spells.append(spell)
                if kind in by_kind and not by_kind[kind]:
                    del by_kind[kind]
            if not by_kind:
                del sources.by_spell[spell]
        was_vendor = out["vendors"].pop(npc, None) is not None
        unlisted.append(f"{npc} ({note}): taken off {len(spells)} recipes" + (" and out of the vendors" if was_vendor else ""))
    sources.limited = {(spell, npc) for spell, npc in sources.limited if npc not in placed}
    stats["not vendors"] = (placed, unlisted)
    # Vendors not in Forever yet come off every recipe and out of the vendors, whatever source named them. A recipe
    # left with no source waits for them.
    absent, waiting, later = not_in_game(), {}, []
    for npc, note in sorted(absent.items()):
        spells = []
        for spell, by_kind in list(sources.by_spell.items()):
            for kind in "VD":  # forever-db also lists a vendor as dropping what it sells
                code = by_kind.get(kind, {}).pop(npc, None)
                if code in SEEN_IN_FOREVER:
                    sys.exit(f"{NOT_IN_GAME.name}: {npc} was seen in Forever with {spell_names.get(str(spell), '?')} ({spell}); take the line out")
                if code is not None and kind == "V":
                    spells.append(spell)
                    waiting.setdefault(spell, set()).add(npc)
                if kind in by_kind and not by_kind[kind]:
                    del by_kind[kind]
            if not by_kind:
                del sources.by_spell[spell]
        was_vendor = out["vendors"].pop(npc, None) is not None
        later.append(f"{npc} ({note}): taken off {len(spells)} recipes" + (" and out of the vendors" if was_vendor else ""))
    waiting = {spell: npcs for spell, npcs in waiting.items() if spell not in sources.by_spell}
    sources.limited = {(spell, npc) for spell, npc in sources.limited if npc not in absent}
    later.append(f"{len(waiting)} recipes left with no source: not in Forever yet")
    stats["not in game"] = (absent, waiting, later)
    stats["supply"] = apply_supply(sources, item_spell, lambda spell: spell_names.get(str(spell), "?"))
    stats["undiscounted"] = len(undiscounted)
    tagged = recipe_sources.tags(tables, recipes, classic_spells, classic_learn, forever_learn, DISCOUNTS)
    stats.update({"recipes": len(recipes), "in 1.12": len(classic_spells), "with a source": len(sources.by_spell)})
    for kind in "TVDOQ":
        stats[f"with {kind}"] = sum(1 for by_kind in sources.by_spell.values() if by_kind.get(kind))
    stats.update({"new in Forever": sum(1 for t in tagged.values() if t == "N"), "changed in Forever": sum(1 for t in tagged.values() if t != "N")})
    stats["recipes asking a specialization"] = len(specs)
    stats["ranks with a price"] = len(rank_prices)
    stats["ranks seen on a Forever build"] = sum(1 for v in rank_prices.values() if v[1])
    stats["spots"] = place_spots(out, forever_db)
    return out, sources, (trainer_learn, rank_prices), tagged, item_spell, quests, specs, (droppers, dungeons), stats


def lua_string(text):
    return '"' + re.sub(r'[\\"]', r"\\\g<0>", re.sub(r"[\x00-\x1f]", "", text)) + '"'


def entry_text(e):
    parts = []
    # A trainer's profession is written as its skill line (`line`), which reads the same on every client.
    for k in ("npc", "sub", "line", "zone"):
        if e.get(k):
            parts.append(f"{k} = {e[k]}" if k == "line" else f"{k} = {lua_string(e[k])}")
    parts += [f"uiMap = {e['uiMap']}", f"x = {e['x']:.4f}", f"y = {e['y']:.4f}"]
    for side in ("alliance", "horde"):
        if e[side]:
            parts.append(f"{side} = true")
    if e.get("dungeon"):
        parts.append(f"dungeon = {e['dungeon']}")
    if e.get("min_skill"):
        parts.append(f"minSkill = {e['min_skill']}")
    if e.get("grants"):
        parts.append("grants = true")
    if e.get("rare"):
        parts.append("rare = true")
    if e.get("spots"):
        parts.append(f'spots = "{",".join(f"{ui}:{x}:{y}" for ui, x, y in e["spots"])}"')
    if e.get("ranks"):
        parts.append(f'ranks = ",{",".join(map(str, e["ranks"]))},"')
    if e.get("items"):
        parts.append(f'items = ",{",".join(map(str, e["items"]))},"')
    if e.get("limited"):
        parts.append(f'limited = ",{",".join(map(str, e["limited"]))},"')
    return "{ " + ", ".join(parts) + " }"


def credits(net_credit, net_version, drop_tables):
    return [
        net_credit,
        "-- Vendors seen selling a recipe item in Forever, their limited supplies, and single drops and quests: ForeverDB.net's addon,",
        f"-- version {net_version} (GPL-3.0 with an attribution term: keep the line above).",
        f"-- Trainers, vendors and their limited supplies: {CLASSIC_DB} (GPL-3.0), commit {classic_commit()}.",
        f"-- Forever's own trainers, and the skill and cost to learn a recipe seen on a Forever build: {TDB} ForeverTDB (GPL-2.0 or later), release {tdb_release()[0]}.",
        f"-- Vendors, drops, objects and quest rewards: {recipe_sources.FOREVER_DB} (GPL-3.0), commit {recipe_sources.newest_commit(recipe_sources.FOREVER_DB)},",
        f"-- and QuestieDB ({recipe_sources.QUESTIE}, commit {recipe_sources.newest_commit(recipe_sources.QUESTIE)}; also the dungeon entrances), whose team allows copying under the",
        "-- GPLv3 terms. QuestieDB's data will be removed from this file on request.",
        f"-- How often a creature's drop was counted in Forever: {drop_tables.attribution} ({drop_tables.license}),",
        f"-- commit {drop_tables.commit}. Changed here: only the recipe items' counts are kept, added up over group sizes. It includes",
        *(f"-- {line}{',' if i < len(drop_tables.imports) - 1 else '.'}" for i, line in enumerate(drop_tables.imports)),
        "-- Their notices are in its LICENSE-DATA.",
    ]


def render_vendor_quests(gated):
    lines = [
        "",
        "-- [recipe spell ID] = { [vendor NPC ID] = quest name in English }: vendors that sell the recipe only to a character",
        "-- who has done that quest for them, reviewed by hand (tools/vendor_quests.tsv).",
        "FP.RecipeVendorQuest = {",
    ]
    for spell in sorted(gated):
        vendors = ", ".join(f"[{npc}] = {lua_string(quest)}" for npc, quest in sorted(gated[spell].items()))
        lines.append(f"    [{spell}] = {{ {vendors} }},")
    lines.append("}")
    return "\n".join(lines) + "\n"


def render_object_places(places):
    lines = [
        "",
        "-- [object ID] = where in its zone or dungeon the object stands, in English: the objects of FP.DropObjects that teach",
        "-- a recipe when used, reviewed by hand (tools/object_sources.tsv).",
        "FP.ObjectPlaces = {",
    ]
    for obj in sorted(places):
        lines.append(f"    [{obj}] = {lua_string(places[obj])},")
    lines.append("}")
    return "\n".join(lines) + "\n"


def render_not_sold(banned):
    lines = [
        "",
        "-- [recipe spell ID] = \",npcId,npcId,\": vendors that do not sell the recipe in Forever although a source says so,",
        "-- reviewed by hand (tools/not_sold.tsv). Taken off FP.RecipeSources above; kept for the vendors Questie lists.",
        "FP.RecipeNotSold = {",
    ]
    for spell in sorted(banned):
        lines.append(f'    [{spell}] = ",{",".join(map(str, sorted(banned[spell])))},",')
    lines.append("}")
    return "\n".join(lines) + "\n"


def render_not_vendors(placed):
    lines = [
        "",
        "-- [npc ID] = true: vendors a player puts down, which stand wherever the last one was seen, reviewed by hand",
        "-- (tools/not_vendors.tsv). No source above names them; the addon doesn't record them or take them from Questie.",
        "FP.NotVendors = {",
    ]
    for npc in sorted(placed):
        lines.append(f"    [{npc}] = true, -- {placed[npc]}")
    lines.append("}")
    return "\n".join(lines) + "\n"


def render_not_in_game(absent, waiting):
    lines = [
        "",
        "-- [npc ID] = true: vendors that are not in Forever yet although a source lists them, reviewed by hand",
        "-- (tools/not_in_game.tsv). No source above names them, and the addon doesn't take them from Questie; it does",
        "-- record one a player meets, and lists it from then on.",
        "FP.VendorsNotInGame = {",
    ]
    for npc in sorted(absent):
        lines.append(f"    [{npc}] = true, -- {absent[npc]}")
    lines += [
        "}",
        "",
        "-- [recipe spell ID] = \",npcId,npcId,\": recipes only those vendors sell, shown as \"Not in Forever Yet\" until the",
        "-- player has met one of them.",
        "FP.RecipesNotInGame = {",
    ]
    for spell in sorted(waiting):
        lines.append(f'    [{spell}] = ",{",".join(map(str, sorted(waiting[spell])))},",')
    lines.append("}")
    return "\n".join(lines) + "\n"


def render_learn(learn):
    trainer_learn, rank_prices = learn
    lines = [
        "",
        "-- [recipe spell ID] = { skill needed to learn it from a trainer, cost in copper, true when seen on a Forever build (else 1.12's) }",
        "FP.RecipeTrainerLearn = {",
    ]
    for spell in sorted(trainer_learn):
        skill, cost, seen = trainer_learn[spell]
        lines.append(f"    [{spell}] = {{ {skill}, {cost}{', true' if seen else ''} }},")
    lines += ["}", "",
              "-- [skill line] = { [cap the rank gives] = { cost in copper, true when seen on a Forever build (else 1.12's) } }",
              "FP.RankTrainerPrices = {"]
    for line in sorted({line for line, _ in rank_prices}):
        caps = ", ".join(f"[{cap}] = {{ {rank_prices[(l, cap)][0]}{', true' if rank_prices[(l, cap)][1] else ''} }}"
                         for l, cap in sorted(rank_prices) if l == line)
        lines.append(f"    [{line}] = {{ {caps} }},")
    return "\n".join(lines + ["}"]) + "\n"


def render_quests(quests):
    lines = [
        "",
        "-- [quest ID] = the quest that rewards a recipe (a \"Q\" source above) and who gives it where: its name in English,",
        "-- the level it asks, the giver (npc, an NPC or an object) and the sides that may take it. A giver inside a",
        "-- dungeon is placed at its entrance, with dungeon (the instance's map ID). What else it asks, where a source",
        "-- says: skillLine and skill (the profession and rank), after (finish one of these quests first: id, name, ...),",
        "-- afterAll (finish each of these) and bring (\"item:count,...\", count 0 where it is not known).",
        "FP.RecipeQuests = {",
    ]
    for quest_id in sorted(quests):
        e = quests[quest_id]
        more = []
        if e["skill"]:
            more.append(f"skillLine = {e['skill'][0]}, skill = {e['skill'][1]}")
        for key, field in (("after", "after"), ("after_all", "afterAll")):
            if e[key]:
                more.append(f"{field} = {{ {', '.join(f'{q}, {lua_string(name)}' for q, name in e[key])} }}")
        if e["bring"]:
            more.append(f'bring = "{",".join(f"{item}:{count}" for item, count in e["bring"])}"')
        text = entry_text(e)[2:-2] + "".join(f", {m}" for m in more) + " }"
        lines.append(f"    [{quest_id}] = {{ quest = {lua_string(e['quest'])}, level = {e['level']}, {text},")
    return "\n".join(lines + ["}"]) + "\n"


def render_droppers(droppers, dungeons):
    lines = [
        "",
        "-- Who drops or holds the recipes above (their \"D\" and \"O\" sources): [ID] = \"name^the sides it is friendly to",
        "-- (A, H)^ui map:x:y;...;d36;...\": a spot on each zone map it stands on, in thousandths of the map, and each",
        "-- dungeon, raid or battleground it stands in (d and the instance's map ID, as GetInstanceInfo gives it).",
    ]
    for kind, table in (("D", "FP.DropCreatures"), ("O", "FP.DropObjects")):
        lines.append(f"{table} = {{")
        for source_id in sorted(droppers[kind]):
            name, side, spots, maps = droppers[kind][source_id]
            text = f"{name}^{side}^" + ";".join([f"{ui}:{x}:{y}" for ui, x, y in spots] + [f"d{m}" for m in maps])
            lines.append(f"    [{source_id}] = {lua_string(text)},")
        lines.append("}")
    lines += ["", "-- [instance map ID] = a dungeon, raid or battleground named above: its name in English, and where its entrance",
              "-- is on a zone map (none for a battleground)", "FP.Dungeons = {"]
    for m in sorted(dungeons):
        d = dungeons[m]
        door = f", uiMap = {d['uiMap']}, x = {d['x']:.4f}, y = {d['y']:.4f}" if "uiMap" in d else ""
        lines.append(f"    [{m}] = {{ name = {lua_string(d['name'])}{door} }},")
    lines.append("}")
    return "\n".join(lines) + "\n"


def specializations():
    """The specialization spells of every profession, from Data/Recipes.lua (FP.Specializations)."""
    block = RECIPES.read_text(encoding="utf-8").split("FP.Specializations = {")[1].split("\n}")[0]
    return {int(v) for line in block.splitlines() for v in re.findall(r"\d+", line.split("=", 1)[-1].split("--")[0])}


def render_specs(specs):
    lines = [
        "",
        "-- [recipe spell ID] = the specialization spell a character must know to learn the recipe (Goblin Engineer)",
        "FP.RecipeSpecialization = {",
    ]
    lines += [f"    [{spell}] = {specs[spell]}," for spell in sorted(specs)]
    return "\n".join(lines + ["}"]) + "\n"


def render(out, build):
    lines = [
        "-- Generated by tools/gen_npcs.py - do not edit.",
        f"-- Spawns, trainer spell lists and vendor stock: {CLASSIC_DB} (GPL-3.0), commit {classic_commit()}.",
        f"-- Forever's own trainers and the skill a trainer asks for before it trains you: {TDB} ForeverTDB (GPL-2.0 or later), release {tdb_release()[0]}.",
        f"-- Forever's own recipe vendors: {recipe_sources.FOREVER_DB} (GPL-3.0), commit {recipe_sources.newest_commit(recipe_sources.FOREVER_DB)}.",
        f"-- The trainers and bankers none of those has, told by their titles: QuestieDB ({recipe_sources.QUESTIE}, commit {recipe_sources.newest_commit(recipe_sources.QUESTIE)}),",
        "-- whose team allows copying under the GPLv3 terms. QuestieDB's data will be removed from this file on request.",
        f"-- Spells, skills, factions and maps: wago.tools DB2 tables (product wowf, build {build}).",
        "local _, FP = ...",
        "",
        "FP.ClassicNpcs = {",
    ]
    for kind in ("trainers", "bankers", "vendors", "artisan"):
        lines.append(f"    {kind} = {{")
        for npc_id in sorted(out[kind]):
            lines.append(f"        [{npc_id}] = {entry_text(out[kind][npc_id])},")
        lines.append("    },")
    lines.append("}")
    return "\n".join(lines) + "\n"


def main():
    parser = argparse.ArgumentParser(description="Generate Data/ClassicNpcs.lua and Data/RecipeSources.lua.")
    parser.add_argument("--build", help="Forever build, such as 1.60.1.70888 (default: the newest)")
    parser.add_argument("--refresh", action="store_true", help="download the data again")
    args = parser.parse_args()
    if not RECIPES.exists():
        sys.exit("Data/Recipes.lua is missing; run tools/gen_recipes.py first")

    build = args.build or latest_build()
    tables = {t: cached_table(build, t, args.refresh) for t in WAGO_TABLES}
    out, sources, trainer_learn, tagged, item_spell, quests, specs, droppers, stats = generate(
        tables, load_dump(download_dump(args.refresh), SQL_TABLES), load_dump(download_tdb(), TDB_TABLES))
    corrections = stats.pop("recorded")
    banned, dropped = stats.pop("not sold")
    placed, unlisted = stats.pop("not vendors")
    absent, waiting, later = stats.pop("not in game")
    undiscounted = stats.pop("undiscounted")
    supply = stats.pop("supply")
    net_added, net_unmatched, net_credit, net_version, net_unlimited = stats.pop("net")
    boss_counted, boss_report = stats.pop("boss loot")
    drop_tables = stats.pop("drop tables")
    ptr = stats.pop("ptr")
    traced_quests = stats.pop("traced quests")
    handed_in = stats.pop("handed in")
    taught_by, places = stats.pop("object sources")
    seen = stats.pop("seen")
    spots = stats.pop("spots")
    free = stats.pop("granted")
    questie_npcs = stats.pop("questie npcs")
    print(f"build {build}: " + ", ".join(f"{v} {k}" for k, v in stats.items()))
    print(f"{len(corrections)} corrections from players' recordings ({RECORDED.name}):")
    for line in corrections:
        print("  " + line)
    print(f"{len(dropped)} recipes with a vendor reviewed as not selling them ({NOT_SOLD.name}):")
    for line in dropped:
        print("  " + line)
    print(f"{len(unlisted)} vendors a player puts down, never listed ({NOT_VENDORS.name}):")
    for line in unlisted:
        print("  " + line)
    print(f"{len(absent)} vendors not in Forever yet ({NOT_IN_GAME.name}):")
    for line in later:
        print("  " + line)
    print(f"{sum(1 for line in free if not line.startswith('  '))} recipes an NPC teaches for free from a dialog choice ({GRANTED.name}):")
    for line in free:
        print("  " + line)
    print(f"{len(taught_by)} recipes an object teaches when used ({OBJECT_SOURCES.name}):")
    for line in taught_by:
        print("  " + line)
    print(f"{len(traced_quests)} quest rewards of quests QuestieDB's traces saw turned in:")
    for line in traced_quests:
        print("  " + line)
    print(f"{len(handed_in)} quests players' addons saw give a recipe when handed in ({RECORDED.name}):")
    for line in handed_in:
        print("  " + line)
    print(f"{len(seen)} sources a player saw and told of ({SEEN.name}):")
    for line in seen:
        print("  " + line)
    print(f"{len(supply)} vendor supplies corrected from players' recordings ({RECORDED.name}):")
    for line in supply:
        print("  " + line)
    print(f"ForeverDB.net {net_version}: {net_unlimited} vendor supplies 1.12 has as limited are not limited in Forever")
    print(f"{len(questie_npcs)} trainers and bankers only QuestieDB has, told by their titles:" + "".join(f"\n  {line}" for line in questie_npcs))
    print(f"{len(ptr)} test realm NPCs left out:" + "".join(f"\n  {line}" for line in ptr))
    print(f"{len(net_added)} sources new from ForeverDB.net {net_version}:")
    for line in net_added:
        print("  " + line)
    print(f"ForeverDB.net {net_version}: {boss_counted} boss drops of recipe items with a rate measured in Forever; {len(boss_report)} to note:")
    for line in boss_report:
        print("  " + line)
    print(f"{len(net_unmatched)} ForeverDB.net drops and quests not matched to one id by name:")
    for line in net_unmatched:
        print("  " + line)
    print(f"{len(spots)} rare NPCs and NPCs with listed spots ({NPC_SPOTS.name}):")
    for line in spots:
        print(line)
    print(f"{undiscounted} recipes had a 1.12 trainer price recorded with the Honored discount: put back to the trainer's own")
    texts = {TARGET: render(out, build),
             SOURCES: recipe_sources.render(sources, tagged, item_spell, build, credits(net_credit, net_version, drop_tables)) + render_learn(trainer_learn)
                      + render_quests(quests) + render_specs(specs) + render_droppers(*droppers) + render_object_places(places) + render_not_sold(banned) + render_not_vendors(placed)
                      + render_not_in_game(absent, waiting)
                      + render_vendor_quests(vendor_quests())}
    unseen = sorted((spell, i) for (spell, kind, i) in sources.order
                    if kind == "D" and (sources.counted(spell, kind, i) or (1,))[0] == 0)
    print(f"{len(unseen)} drops whose 1.12 rate Forever's kills make unlikely, shown with the count and no rate:")
    for spell, npc in unseen:
        print(f"  recipe {spell}: creature {npc}, {sources.order[spell, 'D', npc] / 100:g}% in 1.12, none in {sources.counted(spell, 'D', npc)[1]} looted")
    print(f"{len(sources.not_classic)} drop rates with no count in Forever for a creature 1.12 never had, left out:")
    for spell, npc in sorted(sources.not_classic):
        print(f"  recipe {spell}: creature {npc}, {sources.order[spell, 'D', npc] / 100:g}%")
    for target, text in texts.items():
        old = target.read_text(encoding="utf-8") if target.exists() else ""
        target.write_text(text, encoding="utf-8")
        print(f"{len(text) // 1024} KB -> {target}" + (" (unchanged)" if text == old else " (changed)"))
    print(f"{len(out['trainers'])} trainers, {len(out['bankers'])} bankers, {len(out['vendors'])} vendors, {len(trainer_learn[0])} recipes "
          f"with learn skill and cost ({sum(1 for v in trainer_learn[0].values() if v[2])} from a Forever build)")


if __name__ == "__main__":
    main()
