#!/usr/bin/env python3
"""Voice Escape expansion builder.

Reads authored content JSON (scripts/expansion_content/<pack>.json, falling
back to ../../expansion/content/) and generates, for each of the 6 packs:
  packs/<id>/pack.json   16 rooms (S1-S8 seer, C1-C7 chanter, H hidden),
                         16 documents, 15 puzzle points per role,
                         6 spells (per role: unlock / ward / final),
                         layered hints, story beats, taboos.
  packs/<id>/images/*.jpg procedural room art for rooms without a photo.

Gameplay skeleton (identical graph, themed content):
  Ch1  tool -> use -> code clue -> keypad -> key use (ghost approaches)
       -> unlock spell opens Ch2 door
  Ch2  ritual item -> 3-step sequence -> use ritual -> silence challenge
  Ch3  final item -> use -> final_ready; either role's final spell wins
       (hidden ending when all 16 documents collected; H room at 13+ docs)
  Ward spells: repeatable, 20s cooldown, dispel ghost_approaching (+sanity).
Solo play: role switch remembers each role's room; both sides completable.
"""
import hashlib, json, math, os, random, sys
from PIL import Image, ImageDraw, ImageFilter, ImageFont, ImageEnhance

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CONTENT_DIRS = [os.path.join(ROOT, "scripts", "expansion_content"),
                os.path.join(ROOT, "..", "..", "expansion", "content")]
FONT = os.path.join(ROOT, "assets", "fonts", "DroidSansFallbackFull.ttf")

PACK_META = {
    "taiwan_old_house":   dict(ambience="amb_taiwan",   palette=((38,44,52),(16,18,24),(214,164,90))),
    "abandoned_hospital": dict(ambience="amb_hospital", palette=((34,52,50),(12,20,20),(150,220,200))),
    "occult_manor":       dict(ambience="amb_manor",    palette=((52,40,34),(20,14,12),(230,180,110))),
    "abandoned_school":   dict(ambience="amb_hospital", palette=((44,52,40),(16,20,16),(190,220,150))),
    "midnight_metro":     dict(ambience="amb_manor",    palette=((30,38,58),(10,12,22),(130,190,240))),
    "onsen_ryokan":       dict(ambience="amb_taiwan",   palette=((56,44,38),(22,16,14),(240,190,140))),
}
# Original photo rooms kept for the three legacy packs (room key -> image).
PHOTO_ROOMS = {
    "taiwan_old_house": {"S1": "altar_locked.jpg", "S2": "kitchen.jpg",
                         "S3": "grandma_room.jpg", "C1": "door_locked.jpg",
                         "C2": "courtyard.jpg", "H": "well_shrine.jpg"},
    "abandoned_hospital": {"S1": "records_room.jpg", "S2": "nurse_station.jpg",
                           "S3": "ward7.jpg", "C1": "corridor.jpg",
                           "C2": "pharmacy_locked.jpg", "H": "hidden_ward.jpg"},
    "occult_manor": {"S1": "manor_hall.jpg", "S2": "library.jpg",
                     "S3": "gallery.jpg", "C1": "wine_cellar.jpg",
                     "C2": "mirror_room.jpg", "H": "manor_crypt.jpg"},
}
ROOM_KEYS = [f"S{i}" for i in range(1, 9)] + [f"C{i}" for i in range(1, 8)] + ["H"]
DOC_NUM = {k: i + 1 for i, k in enumerate(ROOM_KEYS)}
# Ghost faces are key-moment only, never random (Chang 2026-12-31):
# per side exactly three — enter room 3 (face 1), enter room 6
# (face 2), pick up the final key item (face 3). See
# docs/ghost-face-moments.md.
FACE_MOMENTS = {1: (1, "enter_room_3", "轉身進入新區域的瞬間，一張臉貼了上來！"),
                4: (2, "enter_room_6", "深入腹地的瞬間，一張臉貼了上來！")}


def load_content(pid):
    for d in CONTENT_DIRS:
        p = os.path.join(d, pid + ".json")
        if os.path.exists(p):
            return json.load(open(p, encoding="utf-8"))
    raise SystemExit(f"missing content for {pid}")


def code_for(pid, role):
    h = int(hashlib.md5(f"{pid}:{role}".encode()).hexdigest()[:6], 16)
    return f"{h % 9000 + 1000:04d}"


# ---------------------------------------------------------------- images
def _font(size):
    try:
        return ImageFont.truetype(FONT, size)
    except Exception:
        return ImageFont.load_default()


def make_room_image(path, room_name, palette, seed, lit=False, base_path=None):
    """Photo-derived room art: crop/flip/grade a photographic base, then
    signage plaque + silhouettes + grain/vignette. Keeps photoreal texture
    (pure procedural rooms read as flat cartoons)."""
    rng = random.Random(seed)
    W, H = 960, 540
    wall, dark, accent = palette
    if base_path and os.path.exists(base_path):
        img = Image.open(base_path).convert("RGB")
        # random crop-zoom + optional flip so reused bases read as new rooms
        zoom = rng.uniform(1.05, 1.45)
        cw, ch = int(img.width / zoom), int(img.height / zoom)
        x0 = rng.randint(0, img.width - cw); y0 = rng.randint(0, img.height - ch)
        img = img.crop((x0, y0, x0 + cw, y0 + ch)).resize((W, H), Image.LANCZOS)
        if rng.random() < 0.5:
            img = img.transpose(Image.FLIP_LEFT_RIGHT)
    else:
        img = Image.new("RGB", (W, H), wall)
    # colour grade toward pack palette
    tint = Image.new("RGB", (W, H), wall)
    img = Image.blend(img, tint, 0.22)
    img = ImageEnhance.Color(img).enhance(0.72)
    img = ImageEnhance.Contrast(img).enhance(1.12)
    img = ImageEnhance.Brightness(img).enhance(1.02 if lit else 0.82)
    d = ImageDraw.Draw(img, "RGBA")
    # hanging lamp glow
    lx = W // 2 + rng.randint(-160, 160)
    for r, a in [(190, 26), (120, 34), (60, 44)]:
        d.ellipse([lx - r, 40 - r // 2, lx + r, 40 + r // 2],
                  fill=(accent[0], accent[1], accent[2], a if lit else a // 2))
    # dark furniture silhouettes along the bottom edge (depth cue)
    sil = (5, 5, 7, 175)
    x = rng.randint(-30, 60)
    while x < W - 80:
        w = rng.randint(90, 230); h = rng.randint(28, 78)
        d.polygon([(x, H), (x + 10, H - h), (x + w - 14, H - h + rng.randint(-8, 8)), (x + w, H)], fill=sil)
        x += w + rng.randint(40, 120)
    # faint standing figure in some rooms (never in lit variant)
    if not lit and seed % 3 == 0:
        fx = rng.randint(120, W - 180); fh = rng.randint(240, 330)
        d.ellipse([fx, H - fh - 54, fx + 54, H - fh], fill=(4, 4, 6, 165))
        d.polygon([(fx - 12, H), (fx + 8, H - fh), (fx + 46, H - fh), (fx + 66, H)],
                  fill=(4, 4, 6, 165))
    # cobwebs + stains
    for _ in range(26):
        x, y = rng.uniform(0, W), rng.uniform(0, H * 0.7)
        r = rng.uniform(16, 90)
        d.ellipse([x - r, y - r * 0.6, x + r, y + r * 0.6], fill=(0, 0, 0, rng.randint(8, 30)))
    # sign plaque with room name (scene identity)
    label = room_name.split("（")[0]
    f = _font(30)
    tw = d.textlength(label, font=f)
    px, py = W // 2 - tw / 2 - 18, 24
    d.rounded_rectangle([px, py, px + tw + 36, py + 52], 8, fill=(8, 8, 10, 212),
                        outline=(accent[0], accent[1], accent[2], 170), width=2)
    d.text((W // 2 - tw / 2, py + 8), label, font=f, fill=(240, 230, 208, 255))
    img = img.filter(ImageFilter.GaussianBlur(0.5))
    noise = Image.effect_noise((W, H), 22).convert("L")
    img = Image.blend(img, Image.merge("RGB", (noise, noise, noise)), 0.05)
    vig = Image.new("L", (W, H), 0)
    vd = ImageDraw.Draw(vig)
    vd.ellipse([-W * 0.25, -H * 0.3, W * 1.25, H * 1.3], fill=255)
    vig = vig.filter(ImageFilter.GaussianBlur(110))
    img = Image.composite(img, Image.new("RGB", (W, H), (2, 2, 4)), vig)
    img.save(path, quality=82)


# ---------------------------------------------------------------- pack build
def hs(id_, label, type_, rect, **kw):
    h = {"id": id_, "label": label, "type": type_, "rect": rect}
    h.update(kw)
    return h


def eff(action, **kw):
    e = {"action": action}; e.update(kw); return e


RECTS = {  # spread hotspots inside HUD safe area (avoid top HUD & bottom-right walkie)
    "doc": [0.16, 0.58, 0.15, 0.14], "prop": [0.62, 0.34, 0.16, 0.2],
    "puzzle": [0.42, 0.5, 0.16, 0.18], "puzzle2": [0.74, 0.58, 0.14, 0.14],
    "seq": [0.3, 0.3, 0.13, 0.16], "seq3": [0.46, 0.28, 0.13, 0.15],
    "silence": [0.06, 0.36, 0.14, 0.15], "final_pickup": [0.22, 0.3, 0.15, 0.16], "back": [0.03, 0.8, 0.17, 0.1],
    "next": [0.72, 0.82, 0.15, 0.1], "hidden": [0.5, 0.24, 0.1, 0.14],
}


def build_pack(pid, content):
    meta = PACK_META[pid]
    rooms_c = content["rooms"]
    items, spells_c, clues = content["items"], content["spells"], content["clues"]
    views, puzzles = {}, []

    def puzzle(role, n, room, hotspot):
        hotspot["puzzle_role"] = role
        hotspot["puzzle_no"] = n
        puzzles.append({"role": role, "no": n, "room": room, "hotspot": hotspot["id"]})
        return hotspot

    def base_room(key):
        rc = rooms_c[key]
        role = "見咒者" if key.startswith("S") else ("隱藏" if key == "H" else "唸咒者")
        img = PHOTO_ROOMS.get(pid, {}).get(key, f"{key.lower()}.jpg")
        v = {"title": f"{rc['name']}（{role}）", "base_image": f"images/{img}",
             "hotspots": []}
        v["hotspots"].append(hs(
            f"doc_{key.lower()}", rc["doc_title"].split("・")[-1], "inspect", RECTS["doc"],
            inspect_title=rc["doc_title"], clue_text=rc["doc_text"],
            effects=[eff("collect_doc", key=f"doc_{pid}_{DOC_NUM[key]}", sanity=3)]))
        v["hotspots"].append(hs(
            f"prop_{key.lower()}", rc["prop"], "inspect", RECTS["prop"],
            inspect_title=rc["prop"], clue_text=rc["prop_text"]))
        return v

    for k in ROOM_KEYS:
        views[k] = base_room(k)

    def nav(key, target, label, rect="next", when=None, locked="", face=None):
        h = hs(f"nav_{key.lower()}_to_{target.lower()}", label, "view_switch",
               RECTS[rect], target_view=target)
        if when: h["when"] = when; h["locked_message"] = locked
        if face:
            face_index, moment, message, role = face
            h["effects"] = [eff("jump_scare", kind="face", face_index=face_index,
                                role=role, moment=moment,
                                once_flag=f"scare_{pid}_{key}_{target}",
                                sanity=-4, message=message)]
        views[key]["hotspots"].append(h)

    def chain(role, keys):
        """keys: 8 seer rooms or 7 chanter rooms; identical puzzle graph."""
        pre = role  # seer / chanter
        tool, key_item = items[f"{pre}_tool"], items[f"{pre}_key"]
        ritual, final_item = items[f"{pre}_ritual"], items[f"{pre}_final"]
        code = code_for(pid, pre)
        R = {i: keys[i] for i in range(len(keys))}
        # linear navigation (chapter doors gated)
        for i in range(len(keys) - 1):
            a, b = keys[i], keys[i + 1]
            when = locked = None
            if i == 3:  # into ch2: unlock spell gate
                when = [{"has_flag": f"{pre}_gate_open"}]
                locked = "封印擋著路。先完成這一側的機關——開封咒藏在文件裡，自己組合，卡住就看提示。"
            if i == 5:  # into ch3
                when = [{"has_flag": f"{pre}_ch2_done"}, {"has_flag": f"{pre}_silence_done"}]
                locked = "門後的氣息太重。先完成順序機關與安靜挑戰，再往深處走。"
            nav(a, b, f"{rooms_c[b]['name']} →", "next", when, locked,
                face=(*FACE_MOMENTS[i], pre) if i in FACE_MOMENTS else None)
            nav(b, a, f"← {rooms_c[a]['name']}", "back")
        add = lambda room, h: views[room]["hotspots"].append(h)
        # 1 pickup tool / 2 use tool
        add(R[0], puzzle(pre, 1, R[0], hs(f"p_{pre}_1", f"拿起{tool}", "pickup", RECTS["puzzle"],
            item_id=tool, item_label=tool, visible_if=[{"not_item": tool}])))
        add(R[0], puzzle(pre, 2, R[0], hs(f"p_{pre}_2", rooms_c[R[0]]["prop"], "use_item", RECTS["puzzle2"],
            required_item=tool, consume_item=False,
            missing_item_message=f"需要先找到{tool}。",
            visible_if=[{"not_flag": f"{pre}_lit"}],
            effects=[eff("set_flag", key=f"{pre}_lit", value=True), eff("play_sfx", sfx="unlock"),
                     eff("show_toast", message="光亮起來了，牆上的字跡浮現出來。", color="#ffd166")])))
        # 3 code clue / 4 keypad -> key item
        add(R[1], puzzle(pre, 3, R[1], hs(f"p_{pre}_3", "刻著數字的痕跡", "inspect", RECTS["puzzle"],
            inspect_title="密碼線索",
            clue_text=clues[f"{pre}_code"].replace("{CODE}", code),
            when=[{"has_flag": f"{pre}_lit"}],
            locked_message="太暗了，看不清刻痕。先讓起點的房間亮起來。",
            effects=[eff("set_flag", key=f"{pre}_code_seen", value=True)])))
        add(R[1], puzzle(pre, 4, R[1], hs(f"p_{pre}_4", "密碼鎖", "keypad", RECTS["puzzle2"],
            code=code, hint="輸入線索裡的 4 位數字",
            on_success=[eff("give_item", item=key_item), eff("play_sfx", sfx="unlock"),
                        eff("show_toast", message=f"鎖開了，拿到{key_item}。", color="#80ed99")],
            on_fail=[eff("play_sfx", sfx="fail"),
                     eff("show_toast", message="密碼錯誤。回想刻痕上的數字順序。", color="#ff4d6d")])))
        # 5 use key -> ch1 ready + ghost approaches (ward tutorial moment)
        add(R[2], puzzle(pre, 5, R[2], hs(f"p_{pre}_5", rooms_c[R[2]]["prop"], "use_item", RECTS["puzzle"],
            required_item=key_item, consume_item=False,
            missing_item_message=f"需要{key_item}，密碼鎖後面應該有。",
            visible_if=[{"not_flag": f"{pre}_ch1_ready"}],
            effects=[eff("set_flag", key=f"{pre}_ch1_ready", value=True),
                     eff("play_sfx", sfx="bell"),
                     eff("ghost_approach", window_sec=30, penalty=8, kind="walk",
                         message="機關開啟的瞬間，腳步聲從背後逼近——唸退散咒自救！")])))
        # 6 spell gate (unlock spell)
        add(R[3], puzzle(pre, 6, R[3], hs(f"p_{pre}_6", "封印之門", "spell_gate", RECTS["puzzle"],
            gate_flag=f"{pre}_gate_open", inspect_title="封印之門",
            clue_text="門上刻著殘句，完整的開封咒藏在文件裡。\n\n（單人切換視角自己唸也行，雙人不必等對方；卡住就看提示的最後一階。）",
            open_message="封印已開，通往深處的路暢通了。")))
        # 7 pickup ritual item (ghost approaches again)
        add(R[4], puzzle(pre, 7, R[4], hs(f"p_{pre}_7", f"拿起{ritual}", "pickup", RECTS["puzzle"],
            item_id=ritual, item_label=ritual, visible_if=[{"not_item": ritual}],
            effects=[eff("ghost_approach", window_sec=25, penalty=8, kind="shadow",
                         message=f"拿起{ritual}的瞬間，寒氣貼上後頸——退散咒！")])))
        # 8-10 sequence levers (rooms R4, R5, R4) with clue in R4 doc/prop
        seq_labels = [f"{rooms_c[R[4]]['name']}的舊開關", f"{rooms_c[R[5]]['name']}的舊開關",
                      f"{rooms_c[R[4]]['name']}深處的舊開關"]
        seq_rooms = [R[4], R[5], R[4]]
        for i in range(3):
            add(seq_rooms[i], puzzle(pre, 8 + i, seq_rooms[i], hs(
                f"p_{pre}_{8+i}", seq_labels[i], "sequence",
                RECTS["seq"] if i == 0 else (RECTS["puzzle2"] if i == 1 else RECTS["seq3"]),
                sequence_group=f"{pid}_{pre}", sequence_step=i + 1, sequence_total=3,
                sequence_flag=f"{pre}_seq_done",
                done_message="三個開關依序咬合，機關鬆開了。",
                reset_message="順序錯了，開關全部彈回。文件裡寫了順序。")))
        # sequence clue hotspot (not counted) in R4
        add(R[4], hs(f"seq_clue_{pre}", "牆上的順序刻痕", "inspect", [0.08, 0.3, 0.13, 0.16],
            inspect_title="順序線索",
            clue_text=clues[f"{pre}_sequence"].replace("{A}", seq_labels[0])
                        .replace("{B}", seq_labels[1]).replace("{C}", seq_labels[2])))
        # 11 use ritual after sequence -> ch2 done
        add(R[5], puzzle(pre, 11, R[5], hs(f"p_{pre}_11", rooms_c[R[5]]["prop"], "use_item", RECTS["puzzle"],
            required_item=ritual, consume_item=False,
            missing_item_message=f"需要{ritual}。",
            when=[{"has_flag": f"{pre}_seq_done"}],
            locked_message="機關還沒鬆開——先依文件順序扳三個舊開關。",
            visible_if=[{"not_flag": f"{pre}_ch2_done"}],
            effects=[eff("set_flag", key=f"{pre}_ch2_done", value=True),
                     eff("play_sfx", sfx="bell"),
                     eff("show_toast", message="儀式完成了一半，深處的門鬆動了。", color="#80ed99")])))
        # 12 silence challenge
        add(R[5], puzzle(pre, 12, R[5], hs(f"p_{pre}_12", "門外的腳步聲", "silence_trigger", RECTS["silence"],
            duration_sec=5.0, max_db=-28.0,
            visible_if=[{"not_flag": f"{pre}_silence_done"}],
            on_success=[eff("set_flag", key=f"{pre}_silence_done", value=True),
                        eff("show_toast", message="腳步聲遠去了，你還活著。", color="#80ed99")],
            on_fail=[eff("modify_sanity", delta=-6), eff("play_sfx", sfx="scare"),
                     eff("show_toast", message="它聽見你了！（理智 -6）再試一次，保持安靜。", color="#ff4d6d")])))
        # 13 pickup final item / 14 use it -> final_ready
        add(R[6], puzzle(pre, 13, R[6], hs(f"p_{pre}_13", f"拿起{final_item}", "pickup", RECTS["final_pickup"] if R[6] == keys[-1] else RECTS["puzzle"],
            item_id=final_item, item_label=final_item, visible_if=[{"not_item": final_item}],
            effects=[eff("jump_scare", kind="face", face_index=3, role=pre,
                         moment="final_key_item",
                         once_flag=f"scare_{pid}_{pre}_final",
                         sanity=-5, message="拿起它的瞬間，一張臉貼了上來！")])))
        last = keys[-1]
        add(last, puzzle(pre, 14, last, hs(f"p_{pre}_14", rooms_c[last]["prop"], "use_item", RECTS["puzzle"],
            required_item=final_item, consume_item=False,
            missing_item_message=f"需要{final_item}。",
            visible_if=[{"not_flag": f"{pre}_final_ready"}],
            effects=[eff("set_flag", key=f"{pre}_final_ready", value=True),
                     eff("play_sfx", sfx="bell"),
                     eff("show_toast", message="這一側的儀式就緒。兩側都就緒後，任一終局咒都能結束這一切。", color="#ffd166")])))
        # 15 final spell gate
        add(last, puzzle(pre, 15, last, hs(f"p_{pre}_15", "終局祭壇", "spell_gate", RECTS["puzzle2"],
            gate_flag="__won__", inspect_title="終局祭壇",
            clue_text="兩側儀式都就緒後，唸出終局咒——咒文藏在文件裡。\n\n（見咒/唸咒任一句終局咒都能完成，不必前後配合；文件集滿 16 份有隱藏結局；卡住看提示最後一階。）",
            open_message="一切已經結束了。")))

    chain("seer", [f"S{i}" for i in range(1, 9)])
    chain("chanter", [f"C{i}" for i in range(1, 8)])
    # hidden room from both final rooms at 13+ docs
    for src in ("S8", "C7"):
        h = hs(f"nav_{src.lower()}_to_h", "暗處的縫隙", "view_switch", RECTS["hidden"],
               target_view="H", subtle=True,
               when=[{"docs_at_least": 13}],
               locked_message="暗處有什麼，但你還看不清。文件集到 13 份以上再回來。",
               effects=[eff("play_sfx", sfx="creak")])
        views[src]["hotspots"].append(h)
    nav("H", "S8", f"← {rooms_c['S8']['name']}", "back")
    nav("H", "C7", f"{rooms_c['C7']['name']} →", "next")

    story_c = content["story"]
    won_msg = "\n\n".join(story_c["won"])
    hidden_msg = "\n\n".join(story_c["won_hidden"])

    def spell(sid, role, kind, when, on_complete, **kw):
        c = spells_c[sid]
        s = {"id": f"{pid}_{sid}", "display_text": c["text"], "keywords": c["keywords"],
             "min_match_ratio": 0.5, "role": role, "kind": kind,
             "when": when, "on_complete": on_complete}
        s.update(kw)
        return s

    spells = [
        spell("seer_unlock", "seer", "unlock", [{"has_flag": "seer_ch1_ready"}],
              [eff("set_flag", key="seer_gate_open", value=True), eff("play_sfx", sfx="unlock"),
               eff("show_toast", message="開封咒生效，見咒側深處的門開了。", color="#80ed99")]),
        spell("chanter_unlock", "chanter", "unlock", [{"has_flag": "chanter_ch1_ready"}],
              [eff("set_flag", key="chanter_gate_open", value=True), eff("play_sfx", sfx="unlock"),
               eff("show_toast", message="開封咒生效，唸咒側深處的門開了。", color="#80ed99")]),
        spell("seer_ward", "seer", "ward", [],
              [eff("dispel_ghost", sanity=6)], repeatable=True, cooldown_sec=20),
        spell("chanter_ward", "chanter", "ward", [],
              [eff("dispel_ghost", sanity=6)], repeatable=True, cooldown_sec=20),
        spell("seer_final", "seer", "final",
              [{"has_flag": "seer_final_ready"}, {"has_flag": "chanter_final_ready"}],
              [eff("win_game", message=won_msg, hidden_when=[{"docs_at_least": 16}],
                   hidden_message=hidden_msg)]),
        spell("chanter_final", "chanter", "final",
              [{"has_flag": "seer_final_ready"}, {"has_flag": "chanter_final_ready"}],
              [eff("win_game", message=won_msg, hidden_when=[{"docs_at_least": 16}],
                   hidden_message=hidden_msg)]),
    ]

    def hint(until, when, levels):
        return {"until_flag": until, "when": when, "levels": levels}
    hints = []
    for pre, side in (("seer", "見咒"), ("chanter", "唸咒")):
        hints += [
            hint(f"{pre}_lit", [], [f"{side}側起點房間有工具，拿起來用在房裡的物件上。",
                                    f"拿{items[f'{pre}_tool']}，選中道具後點起點房間的{rooms_c['S1' if pre=='seer' else 'C1']['prop']}。"]),
            hint(f"{pre}_ch1_ready", [{"has_flag": f"{pre}_lit"}],
                 [f"{side}側第二間房有密碼線索，密碼鎖後是鑰匙道具。",
                  f"看刻痕線索（密碼 {code_for(pid, pre)}），開鎖拿{items[f'{pre}_key']}，到第三間房使用。鬼逼近時唸退散咒「{spells_c[f'{pre}_ward']['text']}」。"]),
            hint(f"{pre}_gate_open", [{"has_flag": f"{pre}_ch1_ready"}],
                 [f"{side}側封印門要用開封咒。", f"唸「{spells_c[f'{pre}_unlock']['text']}」（選單輸入或語音）。"]),
            hint(f"{pre}_ch2_done", [{"has_flag": f"{pre}_gate_open"}],
                 [f"{side}側深處：拿儀式道具、看順序刻痕、扳三個開關。",
                  f"拿{items[f'{pre}_ritual']}，依刻痕順序扳開關，再用道具完成儀式；同房還有安靜挑戰。"]),
            hint(f"{pre}_final_ready", [{"has_flag": f"{pre}_ch2_done"}],
                 [f"{side}側最深處拿終局道具並使用。", f"拿{items[f'{pre}_final']}到最後一間房使用，兩側都就緒後唸任一終局咒。"]),
        ]
    hints.append(hint("", [{"has_flag": "seer_final_ready"}, {"has_flag": "chanter_final_ready"}],
                      ["兩側儀式就緒，唸任一終局咒。文件 16 份全滿是隱藏結局，隱藏房在最後兩間房的暗處（13 份文件開啟）。",
                       f"終局咒（任一）：見咒「{spells_c['seer_final']['text']}」／唸咒「{spells_c['chanter_final']['text']}」。"]))

    pack = {
        "id": pid, "title": content["title"], "subtitle": content["subtitle"],
        "lang": "zh-TW", "initial_sanity": 100, "ambience": meta["ambience"],
        "documents_total": 16, "intro_title": content["intro_title"],
        "intro": content["intro"], "roles": ["seer", "chanter"],
        "role_start_views": {"seer": "S1", "chanter": "C1"},
        "views": views, "spells": spells, "puzzles": puzzles, "hints": hints,
        "taboos": [{"id": f"curse_{pid}", "words": content["taboo_words"],
                    "sanity_penalty": 15}],
        "story": {
            "prologue": {"title": story_c["prologue_title"],
                         "shared_lines": story_c["shared"],
                         "role_intro": {"seer": story_c["seer_intro"],
                                        "chanter": story_c["chanter_intro"]}},
            "room_whispers": {k: rooms_c[k]["whisper"] for k in ROOM_KEYS},
            "flag_beats": {
                "seer_gate_open": {"mode": "curtain", "title": story_c["mid_title"],
                                   "lines": story_c["mid"]},
                "chanter_gate_open": {"mode": "monologue",
                                      "text": "唸咒側的封印鬆開了。深處的氣息比想像中更近——但路，通了。"},
                "seer_ch2_done": {"mode": "monologue",
                                  "text": "儀式完成了一半。門後有什麼在等你把最後一步走完。"},
                "chanter_ch2_done": {"mode": "monologue",
                                     "text": "唸咒側的儀式完成了一半。安靜下來——最深處只剩最後一件事。"},
                "seer_final_ready": {"mode": "monologue",
                                     "text": "見咒側的儀式就緒了。只差唸咒側——或者，你自己切換過去完成它。"},
                "chanter_final_ready": {"mode": "monologue",
                                        "text": "唸咒側的儀式就緒了。兩側接上時，任一終局咒都能結束這一切。"},
            },
            "endings": {
                "won": {"title": "普通結局", "lines": story_c["won"]},
                "won_hidden": {"title": "隱藏真結局", "lines": story_c["won_hidden"]},
                "lost": {"title": "絕望結局", "lines": story_c["lost"]},
            },
        },
    }
    return pack


def main():
    only = sys.argv[1:] or list(PACK_META)
    for pid in only:
        content = load_content(pid)
        pack = build_pack(pid, content)
        pack_dir = os.path.join(ROOT, "packs", pid)
        img_dir = os.path.join(pack_dir, "images")
        os.makedirs(img_dir, exist_ok=True)
        photos = PHOTO_ROOMS.get(pid, {})
        for key in ROOM_KEYS:
            if key in photos:
                continue
            out = os.path.join(img_dir, f"{key.lower()}.jpg")
            seed = int(hashlib.md5(f"{pid}{key}".encode()).hexdigest()[:6], 16)
            pool = []
            for src_pid in ([pid] if pid in PHOTO_ROOMS else list(PHOTO_ROOMS)):
                imgd = os.path.join(ROOT, "packs", src_pid, "images")
                pool += [os.path.join(imgd, f) for f in sorted(os.listdir(imgd))
                         if f.endswith(".jpg") and not f.startswith(("s", "c", "h"))
                         or f in PHOTO_ROOMS.get(src_pid, {}).values()]
            pool = sorted(set(pool))
            base = pool[seed % len(pool)] if pool else None
            make_room_image(out, content["rooms"][key]["name"],
                            PACK_META[pid]["palette"], seed, base_path=base)
        with open(os.path.join(pack_dir, "pack.json"), "w", encoding="utf-8") as f:
            json.dump(pack, f, ensure_ascii=False, indent=2)
        print(pid, "rooms", len(pack["views"]), "spells", len(pack["spells"]),
              "puzzles", len(pack["puzzles"]))


if __name__ == "__main__":
    main()
