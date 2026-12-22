#!/usr/bin/env python3
# Host-side generator (not part of the OS): reads Josef's Ark MUD text
# (tools/world/ark_mud_monolith6.txt, his Python, Monolith VI) and writes the
# world's Ark as data: phyllotaxis/manifold/world_ark.asm, a flat block that
# the world reads off the stick (LBA WORLD_LBA) into RAM at WA_BASE. All the
# behaviour is in world.asm; only the words and the layout come from here.
#
#   python tools/world/gen_world_ark.py
import os, re, sys, types, enum, typing

HERE = os.path.dirname(os.path.abspath(__file__))
SRC = os.path.join(HERE, "ark_mud_monolith6.txt")
OUT = os.path.join(HERE, "..", "..", "phyllotaxis", "manifold", "world_ark.asm")

lines = open(SRC, encoding="utf-8").read().split("\n")
# the data part of his script: from the imports to the end of the fauna registry
start = next(i for i, l in enumerate(lines) if l.startswith("import argparse"))
end = next(i for i, l in enumerate(lines) if l.startswith("@dataclass"))
code = "\n".join(lines[start:end])
ns = {}
exec(compile(code, "ark_mud_monolith6", "exec"), ns)
PROV = ns["KJV_PROVISION_TYPES"]
LIT = ns["KJV_PRAYER_LITURGY"]
LORE = ns["KJV_SPECIES_LORE"]
FAUNA = ns["KJV_FAUNA_REGISTRY"]
PHASES = ns["PHASE_ORDER"]
Story = ns["ArkStory"]

def ascii(s):
    return (s.replace("\u2014", " -- ").replace("\u2019", "'").replace("\u2018", "'")
             .replace("\u201c", '"').replace("\u201d", '"'))

strings = []          # (label, text)
def S(text):
    text = ascii(text)
    for lab, t in strings:
        if t == text:
            return lab
    lab = "wa_s%d" % len(strings)
    strings.append((lab, text))
    return lab

def db(text):
    out, cur = [], ""
    for ch in text:
        if ch == '"' or ord(ch) < 32 or ord(ch) > 126:
            if cur: out.append('"%s"' % cur); cur = ""
            out.append(str(ord(ch) if ord(ch) < 128 else ord("?")))
        else:
            cur += ch
    if cur: out.append('"%s"' % cur)
    out.append("0")
    return "    db " + ",".join(out)

# ── texts, from his KJVDescriptionGenerator and advance_phase ───────────────
ATMO = [
 "The door in the side of the ark yet standeth open, and living flesh entereth in two and two, male and female, as God commanded Noah (Genesis 7:9, 15).",
 "The LORD hath shut them in; a solemn stillness settleth over the pitch-sealed gopher wood as the seventh day draweth nigh (Genesis 7:10, 16).",
 "Beyond the hull pitched within and without with pitch, all the fountains of the great deep are broken up and rain beateth upon the earth forty days and forty nights (Genesis 7:11-12).",
 "The ark is lifted up above the earth and goeth upon the face of the waters, which prevail exceedingly upon the earth an hundred and fifty days (Genesis 7:17-18, 24).",
 "The fountains of the deep and the windows of heaven are stopped; the vessel resteth firm and unmoving upon the mountains of Ararat (Genesis 8:2, 4).",
 "Fresh air from the opened window above filtereth down through the stories as the waters are abated from off the earth (Genesis 8:6, 8).",
 "Every timber is wrought of gopher wood and pitched within and without with pitch (Genesis 6:14).",
 # 7: rain, third story; 8: window open, third story; 9: covering removed
 "Overhead against the covering and the finishing cubit above, the windows of heaven pour down rain forty days and forty nights without ceasing (Genesis 7:11-12).",
 "Clear daylight streameth down from the opened window finished in a cubit above, illuminating the gopher wood beams of the third story (Genesis 6:16, 8:6).",
 "The covering of the ark is removed and the face of the ground is dry; daylight floodeth the gopher wood timbers as the hour cometh to go forth (Genesis 8:13, 16).",
]
TXT = [
 "You stand within the entry chamber of the lower story, enclosed by massive planks of gopher wood thickly pitched within and without with pitch (Genesis 6:14, 16). ",
 "The great door set in the side of the ark is sealed fast -- for the LORD shut him in, and no hand within can move it (Genesis 6:16, 7:16). ",
 "The single door set in the side of the ark standeth open toward the dry ground (Genesis 6:16, 8:16). ",
 "A long, timbered passage runs through the lower story of the ark, its walls, floor, and overhead beams all hewn of gopher wood and coated within and without with dark pitch (Genesis 6:14, 16). Seventy-four enclosed rooms branch off this passage, housing the clean beasts by sevens and the beasts that are not clean by two, the male and his female (Genesis 7:2). ",
 "You stand in the middle tier of the vessel -- the second story -- framed entirely of gopher wood pitched within and without with pitch (Genesis 6:14, 16). Stacked along the timbers are sorted stores of 'all food that is eaten' (Genesis 6:21): grass and herbs for cattle, corn and barley for fowls, green herbs for creeping things, alongside figs, raisins, olive oil, honey, bread, and goats' milk. Twelve rooms open off this story for every creeping thing of the earth after his kind (Genesis 6:20, 7:8). ",
 "You walk the upper tier -- the third story of the ark -- where heavy ribs of gopher wood sealed within and without with pitch support the roof structure (Genesis 6:14, 16). Twenty-seven rooms line this story for the fowls of the air after their kind, while a climb upward leadeth directly to the window finished in a cubit above (Genesis 6:16, 7:3, 14). ",
 "At the highest reach of the third story, the pitched gopher wood walls narrow toward the roofline (Genesis 6:14, 16). ",
 "The window finished in a cubit above standeth open beneath the covering, looking out over the wide waters and the tops of the mountains (Genesis 6:16, 8:5-6). ",
 "Above you is the window finished in a cubit under the covering of the ark, still closed against the storm without (Genesis 6:16, 8:6, 13). ",
 "An enclosed room in the ",
 ", built of gopher wood and sealed within and without with pitch (Genesis 6:14, 16). ",
 "Inside abideth ",
 " of the ",
 " -- one male and one female, ",
 "Only the ",
 " remaineth within this stall, its mate having been sent forth through the window of the ark above (Genesis 8:7, 12). ",
 "This gopher wood stall standeth empty, its pair having gone forth from the ark. ",
 "A portion of ",
 " hath been laid before them today by ",
 ", and they eat in peace. ",
 "Their feeding trough is bare; they await their daily portion of ",
 " from the second story (",
 "the single pair",
 " of seven pairs",
]
ORD = ["the first", "the second", "the third", "the fourth", "the fifth", "the sixth", "the seventh"]
PHMSG = [
 "",
 "Genesis 7:16 -- And the LORD shut him in. The door in the side of the ark is sealed.",
 "Genesis 7:11-17 -- All the fountains of the great deep are broken up, and the windows of heaven are opened. Rain is upon the earth forty days and forty nights.",
 "Genesis 7:24 -- And the waters prevailed upon the earth an hundred and fifty days.",
 "Genesis 8:4 -- In the seventh month, on the seventeenth day of the month, the ark rested upon the mountains of Ararat.",
 "Genesis 8:6 -- At the end of forty days, Noah opened the window of the ark which he had made.",
 "Genesis 8:13-20 -- Noah removed the covering of the ark, and the face of the ground was dry. Noah builded an altar unto the LORD, and offered burnt offerings on the altar.",
]
NPCS = [("Noah", 1), ("Noah's wife", 2), ("Shem", 1), ("Shem's wife", 2),
        ("Ham", 1), ("Ham's wife", 1), ("Japheth", 3), ("Japheth's wife", 3)]
STORY_LABEL = {Story.LOWER: "lower story", Story.SECOND: "second story", Story.THIRD: "third story"}
STORY_LEVEL = {Story.LOWER: 1, Story.SECOND: 2, Story.THIRD: 3}

# ── layout: each story a grid 15 wide, 7 deep; the passage is row 3; the
# ladder (Up/Down) at column 7; the door chamber at the passage's west end;
# the window one level above the third story's ladder ──────────────────────
W, H, LEVELS = 15, 7, 5
grid = [[[0xFF] * W for _ in range(H)] for _ in range(LEVELS)]
rooms = []   # dicts
def room(level, x, y, kind, name, ref, species=0xFF, pair=0, total=0, food=0xFF):
    rooms.append(dict(level=level, x=x, y=y, kind=kind, name=name, ref=ref,
                      species=species, pair=pair, total=total, food=food))
    return len(rooms) - 1
KIND_DOOR, KIND_LHALL, KIND_SHALL, KIND_THALL, KIND_WIN, KIND_STALL = range(6)
r_door = room(1, 0, 3, KIND_DOOR, "The Door in the Side of the Ark", "Genesis 6:14, 6:16, 7:7, 7:13, 7:16")
r_lh = room(1, 1, 3, KIND_LHALL, "Lower Story Passage", "Genesis 6:14, 6:16")
r_sh = room(2, 0, 3, KIND_SHALL, "Second Story Passage and Provision Store", "Genesis 6:14, 6:16, 6:21")
r_th = room(3, 0, 3, KIND_THALL, "Third Story Passage", "Genesis 6:14, 6:16")
r_win = room(4, 7, 3, KIND_WIN, "The Window Finished in a Cubit Above", "Genesis 6:16, 8:6-13")
grid[1][3][0] = r_door
for x in range(1, W): grid[1][3][x] = r_lh
for x in range(W): grid[2][3][x] = r_sh
for x in range(W): grid[3][3][x] = r_th
grid[4][3][7] = r_win

species_list = list(LORE.keys())
prov_keys = list(PROV.keys())
fill_rows = [2, 4, 1, 5, 0, 6]
next_cell = {1: [], 2: [], 3: []}
for lv in (1, 2, 3):
    for y in fill_rows:
        for x in range(W):
            next_cell[lv].append((x, y))
for cat, g in FAUNA.items():
    lv = STORY_LEVEL[g["story"]]
    for sp in g["species"]:
        for p in range(1, g["pairs_per_kind"] + 1):
            x, y = next_cell[lv].pop(0)
            lab = " (Pair %d of %d)" % (p, g["pairs_per_kind"]) if g["pairs_per_kind"] > 1 else " (Single Pair)"
            r = room(lv, x, y, KIND_STALL, "Room of the %s%s" % (sp.title(), lab), g["kjv_ref"],
                     species=species_list.index(sp), pair=p, total=g["pairs_per_kind"],
                     food=prov_keys.index(g["required_food"]))
            grid[lv][y][x] = r

assert len(rooms) == 118, len(rooms)

# ── write ───────────────────────────────────────────────────────────────────
o = []
o.append("; world_ark.asm: GENERATED by tools/world/gen_world_ark.py from Josef's")
o.append("; Ark MUD text (Monolith VI, KJV Genesis 6-8, Leviticus 11, Deuteronomy 14).")
o.append("; Data only: the world reads this block off the stick into WA_BASE.")
o.append("; Do not edit by hand: change the generator or his text and run it again.")
o.append("WA_BASE equ 0x0E400000")
o.append("    org WA_BASE")
o.append("    db 'HDGLWRLD'")
hdr = ["%d" % len(rooms), "wa_rooms", "wa_grid", "wa_spec", "wa_prov", "wa_lit", "wa_atmo",
       "wa_txt", "wa_npc", "wa_story", "wa_phmsg", "wa_phname", "wa_ord",
       "%d" % next(i for i, r in enumerate(rooms) if r["species"] == species_list.index("raven")),
       "%d" % next(i for i, r in enumerate(rooms) if r["species"] == species_list.index("dove") and r["pair"] == 1)]
for h in hdr: o.append("    dq %s" % h)
o.append("align 8")
o.append("wa_rooms:")
for r in rooms:
    o.append("    db %d,%d,%d,%d,%d,%d,%d,%d" % (r["level"], r["x"], r["y"], r["kind"],
             r["species"], r["pair"], r["total"], r["food"]))
    o.append("    dq %s, %s" % (S(r["name"]), S(r["ref"])))
o.append("wa_grid:")
for lv in range(LEVELS):
    for y in range(H):
        o.append("    db " + ",".join("0x%02X" % v for v in grid[lv][y]))
o.append("align 8")
o.append("wa_spec:")
for sp in species_list:
    L = LORE[sp]
    o.append("    dq %s, %s, %s, %s" % (S(sp), S(L["trait"]), S(L["behavior"]), S(L["verse"])))
o.append("wa_prov:")
for k in prov_keys:
    P = PROV[k]
    o.append("    dq %s, %s, %s, %s" % (S(k), S(P["label"]), S(P["label"].lower()), S(P["kjv_ref"])))
o.append("wa_lit:")
for ph in PHASES:
    o.append("    dq %d, wa_lit_%s" % (len(LIT[ph]), ph.name))
for ph in PHASES:
    o.append("wa_lit_%s:" % ph.name)
    for who, text in LIT[ph]:
        o.append("    dq %s, %s" % (S(who), S(text)))
o.append("wa_atmo:")
for t in ATMO: o.append("    dq %s" % S(t))
o.append("wa_txt:")
for t in TXT: o.append("    dq %s" % S(t))
o.append("wa_npc:")
for name, lv in NPCS: o.append("    dq %s, %d" % (S(name), lv))
o.append("wa_story:")
o.append("    dq %s, %s, %s, %s, %s" % (S("dry ground"), S("lower story"), S("second story"), S("third story"), S("window above")))
o.append("wa_phmsg:")
for t in PHMSG: o.append("    dq %s" % S(t))
o.append("wa_phname:")
for ph in PHASES: o.append("    dq %s" % S(ph.value.replace("_", " ")))
o.append("wa_ord:")
for t in ORD: o.append("    dq %s" % S(t))
for lab, t in strings:
    o.append(lab + ":")
    o.append(db(t))
o.append("wa_end:")
open(OUT, "w", newline="\n").write("\n".join(o) + "\n")
print("rooms %d, species %d, strings %d -> %s" % (len(rooms), len(species_list), len(strings), OUT))
