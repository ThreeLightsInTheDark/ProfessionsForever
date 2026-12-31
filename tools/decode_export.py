#!/usr/bin/env python3
"""Reads the string a player copied out of the game (Options, Recorded Data, or /pf export) and writes
it as a Lua file tools/merge_npcs.lua takes like a SavedVariables file.

The string is "PF!1!<length>!<packed data>!PF" (Core/RecordExport.lua writes it): the packed data is Base64 of
deflated CBOR (the game's C_EncodingUtil), { format, ver, build, locale, id, time, data = { trainers, ... } },
and the length is its character count. A string without its "!PF" end or with another length was cut off or lost a
piece when it was copied, and is refused. Each file given holds one string, with whatever stands around it left out
(Discord sends a long paste as message.txt). The Lua file written beside it,
<name>.lua, sets ProfessionsForeverDB to the data: numbers, strings, true and false and tables of them, nothing else,
whatever the string held. merge_npcs.lua still validates every value. It also sets ProfessionsForeverExport to who sent
it (format, ver, build, locale, id, time), by which merge_npcs.lua knows the file as another player's and not yours.

Usage: tools/decode_export.py <file with the string>...
       then: luajit tools/merge_npcs.lua <your SavedVariables file> submissions/*.lua   and tools/gen_npcs.py

A player's file is theirs: keep it out of the repository (the submissions folder is not committed). Keep every file
sent in there and give them all to merge_npcs.lua each time: it counts how many players agree afresh on every run.
"""
import base64
import re
import struct
import sys
import zlib
from pathlib import Path

MAX_BYTES = 64 * 1024 * 1024  # what a string may unpack to: far above any real one, and a stop for a crafted one
MAX_DEPTH = 32


def inflate(data):
    """The game's default method is a bare deflate stream; a zlib or gzip wrapper is read too."""
    for wbits in (-15, 47):
        try:
            unpacker = zlib.decompressobj(wbits)
            out = unpacker.decompress(data, MAX_BYTES)
            if unpacker.unconsumed_tail:
                raise ValueError("it unpacks to more than %d MB" % (MAX_BYTES // 1024 // 1024))
            return out
        except zlib.error:
            continue
    raise ValueError("it is not deflated data: was the whole string copied?")


def cbor(data):
    """Decodes one CBOR value: maps become dicts, arrays lists, both kinds of string bytes."""
    pos = 0

    def take(n):
        nonlocal pos
        if pos + n > len(data):
            raise ValueError("the data ends early: was the whole string copied?")
        chunk = data[pos:pos + n]
        pos += n
        return chunk

    def length(info):
        if info < 24:
            return info
        if info in (24, 25, 26, 27):
            return int.from_bytes(take(1 << (info - 24)), "big")
        raise ValueError("CBOR: length code %d" % info)

    def chunks(major, info):
        """A string given in pieces (indefinite length), which the game may write for a long one."""
        out = b""
        while data[pos:pos + 1] != b"\xff":
            head = take(1)[0]
            if head >> 5 != major:
                raise ValueError("CBOR: a string piece of another type")
            out += take(length(head & 31))
        take(1)
        return out

    def item(depth):
        if depth > MAX_DEPTH:
            raise ValueError("CBOR: nested deeper than %d" % MAX_DEPTH)
        head = take(1)[0]
        major, info = head >> 5, head & 31
        if major == 0:
            return length(info)
        if major == 1:
            return -1 - length(info)
        if major in (2, 3):
            return chunks(major, info) if info == 31 else take(length(info))
        if major == 4:
            out = []
            if info == 31:
                while data[pos:pos + 1] != b"\xff":
                    out.append(item(depth + 1))
                take(1)
            else:
                for _ in range(length(info)):
                    out.append(item(depth + 1))
            return out
        if major == 5:
            out = {}
            if info == 31:
                while data[pos:pos + 1] != b"\xff":
                    key = item(depth + 1)
                    out[key] = item(depth + 1)
                take(1)
            else:
                for _ in range(length(info)):
                    key = item(depth + 1)
                    out[key] = item(depth + 1)
            return out
        if major == 6:  # a tag: its value alone
            length(info)
            return item(depth + 1)
        if info == 20:
            return False
        if info == 21:
            return True
        if info in (22, 23):
            return None
        if info == 25:
            return struct.unpack(">e", take(2))[0]
        if info == 26:
            return struct.unpack(">f", take(4))[0]
        if info == 27:
            return struct.unpack(">d", take(8))[0]
        raise ValueError("CBOR: type %d/%d" % (major, info))

    value = item(0)
    if pos != len(data):
        raise ValueError("CBOR: %d bytes left over" % (len(data) - pos))
    return value


def lua_string(raw):
    out = []
    for byte in raw:
        if byte in (0x22, 0x5C):
            out.append("\\" + chr(byte))
        elif 32 <= byte < 127:
            out.append(chr(byte))
        else:
            out.append("\\%03d" % byte)  # three digits, so a digit after it is not read into the escape
    return '"' + "".join(out) + '"'


def lua_number(value):
    if isinstance(value, float):
        if value != value or value in (float("inf"), float("-inf")):
            raise ValueError("a number that is not one (nan or inf)")
        if value == int(value) and abs(value) < 2 ** 53:
            return str(int(value))
        return repr(value)
    return str(value)


def lua(value, indent=""):
    """Lua source for the value. A key that is neither a number nor a string, and a nil, are left out."""
    if value is True:
        return "true"
    if value is False:
        return "false"
    if isinstance(value, (int, float)):
        return lua_number(value)
    if isinstance(value, bytes):
        return lua_string(value)
    inner = indent + "    "
    lines = []
    if isinstance(value, list):
        pairs = list(enumerate(value, 1))
    elif isinstance(value, dict):
        pairs = list(value.items())
    else:
        raise ValueError("a value of type %s" % type(value).__name__)
    for key, item in pairs:
        if item is None:
            continue
        if isinstance(key, bool) or not isinstance(key, (int, float, bytes)):
            continue
        name = lua_string(key) if isinstance(key, bytes) else lua_number(key)
        lines.append("%s[%s] = %s," % (inner, name, lua(item, inner)))
    if not lines:
        return "{}"
    return "{\n" + "\n".join(lines) + "\n" + indent + "}"


def text(value):
    """A header field for the comment and the report: plain characters only."""
    if isinstance(value, bytes):
        value = value.decode("utf-8", "replace")
    return re.sub(r"[^\w.\- ]", "?", str(value))[:40]


# What the game writes of the sender, and what each has to look like to go into the Lua file as it is.
HEAD = (("format", r"\d{1,4}", False), ("ver", r"[\w.\-]{1,20}", True), ("build", r"\d{1,9}", False),
        ("locale", r"[a-z]{2}[A-Z]{2}", True), ("id", r"[0-9a-f]{16}", True), ("time", r"\d{1,12}", False))


def header(payload):
    """The sender's fields as Lua text, each checked: a string without one of them is not from this version."""
    head = {}
    for key, pattern, quoted in HEAD:
        value = payload.get(key.encode())
        if isinstance(value, bytes):
            value = value.decode("ascii", "replace")
        elif isinstance(value, int) and not isinstance(value, bool):
            value = str(value)
        if not isinstance(value, str) or not re.fullmatch(pattern, value) or quoted != isinstance(payload[key.encode()], bytes):
            raise ValueError("its %s is missing or not as the game writes it" % key)
        head[key] = value
    return head


def decode(path):
    content = path.read_text(encoding="utf-8", errors="replace")
    start = re.search(r"PF!(\d+)!", content)
    if not start:
        raise ValueError('no "PF!1!..." string in it')
    if start.group(1) != "1":
        raise ValueError("string version %s: this tool reads version 1" % start.group(1))
    found = re.compile(r"(\d+)!([A-Za-z0-9+/=\s]*)(!PF)?").match(content, start.end())
    if not found:
        raise ValueError('no length after "PF!1!": was the start of the string copied whole?')
    packed = re.sub(r"\s", "", found.group(2))
    if not found.group(3):
        raise ValueError('the "!PF" at its end is missing: the string was cut off (%d of %s characters are there)'
                         % (len(packed), found.group(1)))
    if len(packed) != int(found.group(1)):
        raise ValueError("it holds %d characters and says %s: a piece of the string was lost or added"
                         % (len(packed), found.group(1)))
    try:
        raw = base64.b64decode(packed, validate=True)
    except ValueError:
        raise ValueError("it is not whole Base64: was the whole string copied?") from None
    payload = cbor(inflate(raw))
    if not isinstance(payload, dict) or not isinstance(payload.get(b"data"), dict):
        raise ValueError("it holds no recorded data")
    return payload


def main():
    paths = [Path(arg) for arg in sys.argv[1:]]
    if not paths:
        sys.exit(__doc__.strip())
    failed = False
    for path in paths:
        try:
            payload = decode(path)
            data = payload[b"data"]
            head = header(payload)
            target = path.with_suffix(".lua")
            if target == path:
                raise ValueError("it is named .lua already: the Lua file would be written over it")
            body = lua(data)
        except (ValueError, OSError, RecursionError) as problem:
            print("%s: %s" % (path, problem), file=sys.stderr)
            failed = True
            continue
        target.write_bytes((
            "-- Written by tools/decode_export.py from %s. Recording format %s, addon %s, build %s, locale %s.\n"
            "ProfessionsForeverExport = { %s }\n"
            "ProfessionsForeverDB = %s\n" % (
                text(path.name), head["format"], head["ver"], head["build"], head["locale"],
                ", ".join(("%s = \"%s\"" if quoted else "%s = %s") % (key, head[key]) for key, _, quoted in HEAD), body)
        ).encode("ascii"))
        counts = ", ".join("%s %d" % (text(key), len(value)) for key, value in sorted(data.items())
                           if isinstance(value, (dict, list)))
        print("%s: addon %s, build %s, locale %s, format %s" % (path, head["ver"], head["build"], head["locale"], head["format"]))
        print("  %s" % counts)
        if head["locale"] not in ("enUS", "enGB"):
            print("  NPC and zone names in it are in that language, not English.")
        print("  -> %s" % target)
    sys.exit(1 if failed else 0)


if __name__ == "__main__":
    main()
