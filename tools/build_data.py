#!/usr/bin/env python3
"""Genera data/gen/*.json desde el datapack L2J Mobius High Five y copia los iconos
del cliente que se usen.

Uso: python3 tools/build_data.py <ruta stats del datapack> <carpeta de iconos PNG> <repo>
  stats:  .../L2J_Mobius_CT_2.6_HighFive/game/data/stats
  iconos: carpeta con los PNG extraídos de SysTextures/Icon.utx (subcarpetas skill_i, weapon_i...)
"""
import json, os, re, shutil, statistics, sys
import xml.etree.ElementTree as ET

STATS, ICONS, REPO = sys.argv[1], sys.argv[2], sys.argv[3]
OUT = os.path.join(REPO, "data", "gen")
ICON_OUT = os.path.join(REPO, "assets", "icons")
os.makedirs(OUT, exist_ok=True)
os.makedirs(ICON_OUT, exist_ok=True)

GRADES = {"NONE": "NG", "D": "D", "C": "C", "B": "B", "A": "A", "S": "S", "S80": "S80", "S84": "S84"}
used_icons = set()


def num(v):
    try:
        f = float(v)
        return int(f) if f.is_integer() else round(f, 4)
    except (TypeError, ValueError):
        return v


def icon_name(v):
    """'icon.skill0003' -> 'skill0003'"""
    if not v:
        return ""
    return v.split(".", 1)[1] if "." in v else v


def dump(name, data):
    with open(os.path.join(OUT, name), "w", encoding="utf-8") as f:
        json.dump(data, f, ensure_ascii=False, separators=(",", ":"))
    print(name, os.path.getsize(os.path.join(OUT, name)) // 1024, "KB")


# ------------------------------------------------------------ tablas base
def stat_bonus():
    root = ET.parse(os.path.join(STATS, "statBonus.xml")).getroot()
    out = {}
    for st in root:
        out[st.tag] = {int(s.get("value")): float(s.get("bonus")) for s in st.findall("stat")}
    return {k: [v.get(i, 0) for i in range(max(v) + 1)] for k, v in out.items()}


def experience():
    root = ET.parse(os.path.join(STATS, "players", "experience.xml")).getroot()
    return {int(e.get("level")): int(e.get("tolevel")) for e in root.findall("experience")}


# ------------------------------------------------------------ clases
def classes():
    root = ET.parse(os.path.join(STATS, "players", "classList.xml")).getroot()
    cl = {}
    for c in root.findall("class"):
        cid = int(c.get("classId"))
        cl[cid] = {"id": cid, "name": c.get("name"), "parent": int(c.get("parentClassId", -1))}
    # plantillas (stats base y ganancia por nivel)
    tdir = os.path.join(STATS, "players", "templates")
    for sub in os.listdir(tdir):
        if not os.path.isdir(os.path.join(tdir, sub)):
            continue
        for fn in os.listdir(os.path.join(tdir, sub)):
            r = ET.parse(os.path.join(tdir, sub, fn)).getroot()
            cid = int(r.findtext("classId"))
            sd = r.find("staticData")
            t = {k: num(sd.findtext("base" + k)) for k in ["STR", "CON", "DEX", "INT", "WIT", "MEN"]}
            t["pAtk"] = num(sd.findtext("basePAtk"))
            t["mAtk"] = num(sd.findtext("baseMAtk"))
            t["crit"] = num(sd.findtext("baseCritRate"))
            t["atkType"] = sd.findtext("baseAtkType")
            t["pAtkSpd"] = num(sd.findtext("basePAtkSpd"))
            t["pDef"] = {e.tag: num(e.text) for e in sd.find("basePDef")}
            t["mDef"] = {e.tag: num(e.text) for e in sd.find("baseMDef")}
            t["run"] = num(sd.find("baseMoveSpd").findtext("run"))
            lv = {}
            for l in r.find("lvlUpgainData").findall("level"):
                lv[int(l.get("val"))] = [num(l.findtext(k)) for k in ["hp", "mp", "cp", "hpRegen", "mpRegen"]]
            t["lvl"] = [lv[i] for i in sorted(lv)]
            if cid in cl:
                cl[cid]["tpl"] = t
    return cl


def race_of(name):
    for k, v in [("Dark", "Elfo Oscuro"), ("Elven", "Elfo"), ("Orc", "Orco"), ("Dwarven", "Enano"), ("Kamael", "Kamael")]:
        if name.startswith(k):
            return v
    return "Humano"


def skill_trees():
    """classId -> lista de [skillId, skillLevel, getLevel, autoGet]"""
    trees = {}
    base = os.path.join(STATS, "players", "skillTrees")
    for sub in ["StartingClass", "1stClass", "2ndClass", "3rdClass"]:
        for fn in os.listdir(os.path.join(base, sub)):
            r = ET.parse(os.path.join(base, sub, fn)).getroot()
            for t in r.findall("skillTree"):
                cid = int(t.get("classId"))
                lst = trees.setdefault(cid, [])
                for s in t.findall("skill"):
                    lst.append([int(s.get("skillId")), int(s.get("skillLevel")), int(s.get("getLevel")),
                                1 if s.get("autoGet") == "true" else 0])
    return trees


# ------------------------------------------------------------ skills
def parse_skills(wanted):
    out = {}
    sdir = os.path.join(STATS, "skills")
    for fn in sorted(os.listdir(sdir)):
        if not fn.endswith(".xml"):
            continue
        root = ET.parse(os.path.join(sdir, fn)).getroot()
        for sk in root.findall("skill"):
            sid = int(sk.get("id"))
            if sid not in wanted:
                continue
            levels = int(sk.get("levels", 1))
            tables = {}
            for t in sk.findall("table"):
                vals = (t.text or "").split()
                tables[t.get("name")] = vals

            def val(v, i):
                if v is None:
                    return None
                if v.startswith("#"):
                    arr = tables.get(v, [])
                    return num(arr[min(i, len(arr) - 1)]) if arr else None
                return num(v)

            sets = {s.get("name"): s.get("val") for s in sk.findall("set")}
            comments = [c.strip() for c in re.findall(r"<!--(.*?)-->", ET.tostring(sk, encoding="unicode"))] if False else []
            weapon_kinds = []
            cond = sk.find("conditions")
            if cond is not None:
                for u in cond.iter("using"):
                    weapon_kinds += (u.get("kind") or "").split(",")
            effects = []
            eff_root = sk.find("effects")
            lv_list = []
            for i in range(levels):
                mods = []
                if eff_root is not None:
                    for e in eff_root.findall("effect"):
                        for m in e:
                            if m.tag in ("add", "mul", "sub", "set", "div"):
                                kinds = []
                                for u in m.iter("using"):
                                    kinds += (u.get("kind") or "").split(",")
                                mods.append([m.get("stat"), m.tag, val(m.get("val"), i), kinds])
                lv_list.append({
                    "mp": val(sets.get("mpConsume"), i) or 0,
                    "hp": val(sets.get("hpConsume"), i) or 0,
                    "power": val(sets.get("power"), i) or 0,
                    "reuse": val(sets.get("reuseDelay"), i) or 0,
                    "range": val(sets.get("castRange"), i) or 0,
                    "time": val(sets.get("abnormalTime"), i) or 0,
                    "mlvl": val(sets.get("magicLevel"), i) or 0,
                    "mods": mods,
                })
            if eff_root is not None:
                effects = sorted({e.get("name") for e in eff_root.findall("effect")})
            ic = icon_name(sets.get("icon"))
            if ic:
                used_icons.add(ic)
            out[sid] = {
                "name": sk.get("name"),
                "icon": ic,
                "op": sets.get("operateType", "A1"),
                "target": sets.get("targetType", "SELF"),
                "magic": int(num(sets.get("isMagic", 0)) or 0),
                "aoe": num(sets.get("affectRange", 0)) or 0,
                "abnormal": sets.get("abnormalType", ""),
                "weapon": [k for k in weapon_kinds if k],
                "effects": effects,
                "lv": lv_list,
            }
    return out


# ------------------------------------------------------------ items
BAD_NAME = re.compile(r"Shadow|Common|Event|Test|Sealed|Hero|Lord's|Transform|Cursed|Zariche|Akamanah|"
                      r"Rune|Fishing|Wedding|Disguise|Party|Pumpkin|Baguette|Valentine|Santa|Flag|Pet|"
                      r"Teleport|Mount|Monster|Agathion|Freya|Mithril Gloves|Ceremonial| - |\(|Apprentice's",
                      re.I)


def initial_equipment():
    root = ET.parse(os.path.join(STATS, "players", "initialEquipment.xml")).getroot()
    out = {}
    for e in root.findall("equipment"):
        out[int(e.get("classId"))] = [[int(i.get("id")), i.get("equipped") == "true"] for i in e.findall("item")]
    return out


START_EQ = initial_equipment()
FORCE_IDS = {i for lst in START_EQ.values() for i, _ in lst}


def parse_items():
    out = {}
    idir = os.path.join(STATS, "items")
    for fn in sorted(os.listdir(idir)):
        if not fn.endswith(".xml"):
            continue
        root = ET.parse(os.path.join(idir, fn)).getroot()
        for it in root.findall("item"):
            typ = it.get("type")
            if typ not in ("Weapon", "Armor"):
                continue
            name = it.get("name")
            iid = int(it.get("id"))
            forced = iid in FORCE_IDS
            if BAD_NAME.search(name) and not forced:
                continue
            sets = {s.get("name"): s.get("val") for s in it.findall("set")}
            grade = GRADES.get(sets.get("crystal_type", "NONE"), "NG")
            if grade not in ("NG", "D", "B", "S"):
                continue
            if not forced and (sets.get("is_tradable") == "false" or int(sets.get("price", "0") or 0) <= 0):
                continue
            stats = {}
            st = it.find("stats")
            if st is not None:
                for s in st:
                    if s.tag in ("set", "add") and s.get("stat"):
                        stats[s.get("stat")] = num(s.get("val"))
            ic = icon_name(sets.get("icon"))
            d = {"name": name, "icon": ic, "grade": grade, "price": int(sets.get("price", 0))}
            if typ == "Weapon":
                wt = sets.get("weapon_type", "NONE")
                if wt in ("NONE", "ETC", "FISHINGROD", "ROD", "FLAG", "OWNTHING") or (wt == "FIST" and stats.get("pAtk", 0) == 0):
                    continue
                d.update({"slot": "weapon", "wtype": wt, "two_hand": sets.get("bodypart") == "lrhand",
                          "patk": stats.get("pAtk", 0), "matk": stats.get("mAtk", 0),
                          "crit": stats.get("critRate", 0), "spd": stats.get("pAtkSpd", 0),
                          "range": num(sets.get("attack_range", 40)), "ss": num(sets.get("soulshots", 1))})
            else:
                bp = sets.get("bodypart", "")
                slot = {"chest": "chest", "fullarmor": "chest", "legs": "legs", "head": "head", "gloves": "gloves",
                        "feet": "feet", "lhand": "shield", "neck": "neck", "rear;lear": "ear",
                        "rfinger;lfinger": "finger"}.get(bp)
                if slot is None:
                    continue
                d.update({"slot": slot, "full": bp == "fullarmor", "atype": sets.get("armor_type", "NONE"),
                          "pdef": stats.get("pDef", 0), "mdef": stats.get("mDef", 0)})
                if slot == "shield":
                    d["shield"] = stats.get("sDef", 0)
            d["drop"] = 0 if forced else 1
            if ic:
                used_icons.add(ic)
            out[iid] = d
    return out


# ------------------------------------------------------------ monstruos
def parse_npcs():
    allm = {}
    ndir = os.path.join(STATS, "npcs")
    for fn in sorted(os.listdir(ndir)):
        if not fn.endswith(".xml"):
            continue
        root = ET.parse(os.path.join(ndir, fn)).getroot()
        for n in root.findall("npc"):
            if n.get("type") not in ("Monster", "RaidBoss", "GrandBoss"):
                continue
            st = n.find("stats")
            if st is None or st.find("vitals") is None:
                continue
            a = st.find("attack")
            df = st.find("defence")
            acq = n.find("acquire")
            sp = st.find("speed")
            run = sp.find("run").get("ground") if sp is not None and sp.find("run") is not None else 120
            col = n.find("collision")
            radius = 12
            if col is not None and col.find("radius") is not None:
                radius = num(col.find("radius").get("normal", 12))
            adena = [0, 0]
            for drop in n.iter("item"):
                if drop.get("id") == "57":
                    adena = [int(float(drop.get("min"))), int(float(drop.get("max")))]
                    break
            allm[int(n.get("id"))] = {
                "name": n.get("name"), "lvl": int(n.get("level")), "type": n.get("type"),
                "race": n.findtext("race") or "",
                "hp": num(st.find("vitals").get("hp")), "mp": num(st.find("vitals").get("mp")),
                "patk": num(a.get("physical")), "matk": num(a.get("magical")),
                "aspd": num(a.get("attackSpeed")), "arange": num(a.get("range", 40)), "atype": a.get("type"),
                "pdef": num(df.get("physical")), "mdef": num(df.get("magical")),
                "run": num(run), "radius": radius,
                "exp": int(float(acq.get("exp", 0))) if acq is not None else 0,
                "sp": int(float(acq.get("sp", 0))) if acq is not None else 0,
                "adena": adena,
            }
    return allm


def curves(allm):
    """Mediana de stats por nivel (monstruos normales) para escalar monstruos al nivel del jugador."""
    by = {}
    for m in allm.values():
        if m["type"] != "Monster" or m["exp"] <= 0:
            continue
        by.setdefault(m["lvl"], []).append(m)
    out = {}
    for k in ["hp", "patk", "pdef", "matk", "mdef", "exp"]:
        arr = []
        last = None
        for lv in range(1, 86):
            if lv in by:
                last = statistics.median(float(m[k]) for m in by[lv])
            arr.append(round(last if last else 1.0, 3))
        # suavizar y forzar que no decrezca
        for i in range(1, len(arr)):
            arr[i] = max(arr[i], arr[i - 1])
        out[k] = arr
    return out


# ------------------------------------------------------------ zonas
ZONE_MONSTERS = {
    # Isla Parlante (Talking Island)
    "talking_island": [20545, 20481, 18342, 20432, 20544, 20120, 20003, 20004, 20130, 20006, 20132, 20093, 20025,
                       27002, 20342],
    # Ruins of Agony
    "ruins_of_agony": [20026, 20029, 20506, 20105, 20033, 20505, 20054, 20507, 20060, 25375, 25149],
}


def main():
    cl = classes()
    trees = skill_trees()
    wanted = set()
    for lst in trees.values():
        for s in lst:
            wanted.add(s[0])
    # buffs del Buffer (para la próxima versión)
    BUFFS = [1068, 1040, 1086, 1204, 1085, 1059, 1062, 1077, 1242, 1240, 1045, 1048, 1035, 1036, 1078, 1268,
             1087, 1397, 1356, 1355, 1357, 271, 272, 273, 274, 275, 276, 264, 265, 266, 267, 268, 269, 270, 304,
             305, 306, 308, 349, 363, 364, 365, 529, 530, 915, 914]
    wanted |= set(BUFFS)
    skills = parse_skills(wanted)
    items = parse_items()
    allm = parse_npcs()
    zone_ids = {i for z in ZONE_MONSTERS.values() for i in z}
    npcs = {i: allm[i] for i in zone_ids if i in allm}
    out_classes = {}
    for cid, c in cl.items():
        if "tpl" not in c:
            continue
        c["race"] = race_of(cl[_root(cl, cid)]["name"])
        c["mystic"] = "Mystic" in cl[_root(cl, cid)]["name"] or "Wizard" in c["name"]
        c["tree"] = trees.get(cid, [])
        if cid in START_EQ:
            c["start"] = [i for i, eq in START_EQ[cid] if i in items]
        out_classes[cid] = c
    dump("classes.json", out_classes)
    dump("skills.json", skills)
    dump("items.json", items)
    dump("npcs.json", npcs)
    dump("tables.json", {"stat_bonus": stat_bonus(), "exp": experience(), "curves": curves(allm),
                         "zones": ZONE_MONSTERS, "buffs": BUFFS})
    # iconos
    index = {}
    for dirpath, _, files in os.walk(ICONS):
        for f in files:
            index.setdefault(f[:-4].lower(), os.path.join(dirpath, f))
    used_icons.update(["etc_adena_i00", "etc_lesser_potion_red_i00"])
    missing = 0
    for ic in used_icons:
        src = index.get(ic.lower())
        if src:
            shutil.copyfile(src, os.path.join(ICON_OUT, ic + ".png"))
        else:
            missing += 1
    print("iconos:", len(used_icons) - missing, "copiados,", missing, "sin archivo")


def _root(cl, cid):
    while cl[cid]["parent"] >= 0:
        cid = cl[cid]["parent"]
    return cid


if __name__ == "__main__":
    main()
