"""Validate all packs for:
1. Hotspot-to-hotspot overlap (mouse-click blocking).
2. HUD safe-zone overlap (top-left status, top-right buttons, bottom-right walkie-talkie).
3. Pre-gate spell discoverability in room documents/props.
4. Unreferenced image files in packs/*/images/.
"""
import glob, itertools, json, os, sys

bad = 0

HUD_ZONES = [
    ("hud_top_left",     [0.00, 0.00, 0.38, 0.23]),
    ("hud_top_right",    [0.55, 0.00, 0.45, 0.14]),
    ("hud_walkie_btn",   [0.88, 0.68, 0.12, 0.20]),
]

SPELL_WINDOWS = {
    "_seer_ward":      ["S1", "S2", "S3"],
    "_chanter_ward":   ["C1", "C2", "C3"],
    "_seer_unlock":    ["S1", "S2", "S3", "S4"],
    "_chanter_unlock": ["C1", "C2", "C3", "C4"],
    "_seer_final":     ["S5", "S6", "S7", "S8"],
    "_chanter_final":  ["C5", "C6", "C7"],
}

def overlap(ra, rb):
    ox = min(ra[0] + ra[2], rb[0] + rb[2]) - max(ra[0], rb[0])
    oy = min(ra[1] + ra[3], rb[1] + rb[3]) - max(ra[1], rb[1])
    return ox > 0.02 and oy > 0.02

for f in sorted(glob.glob("packs/*/pack.json")):
    d = json.load(open(f, encoding="utf-8"))
    raw = open(f, encoding="utf-8").read()
    pid = d["id"]

    for room, v in d["views"].items():
        for a, b in itertools.combinations(v["hotspots"], 2):
            if overlap(a["rect"], b["rect"]):
                print("OVERLAP", f, room, a["id"], b["id"]); bad += 1
        for h in v["hotspots"]:
            for zname, zrect in HUD_ZONES:
                if overlap(h["rect"], zrect):
                    print("HUD_OVERLAP", f, room, h["id"], zname, h["rect"]); bad += 1

    for s in d.get("spells", []):
        sid = s["id"]
        stext = s.get("display_text", "")
        for suffix, rooms in SPELL_WINDOWS.items():
            if sid.endswith(suffix):
                found = False
                for r in rooms:
                    for h in d["views"].get(r, {}).get("hotspots", []):
                        if h.get("type") == "spell_gate":
                            continue
                        txt = h.get("clue_text", "") or h.get("text", "")
                        if stext and stext in txt:
                            found = True
                            break
                if not found:
                    print("SPELL_MISSING_PREGATE", f, sid, stext, rooms); bad += 1

    img_dir = os.path.join(os.path.dirname(f), "images")
    if os.path.isdir(img_dir):
        for img in sorted(os.listdir(img_dir)):
            if img.endswith(".import"):
                continue
            if img not in raw:
                print("UNUSED_IMAGE", pid, img); bad += 1

print(f"pack integrity issues: {bad}")
sys.exit(1 if bad else 0)
