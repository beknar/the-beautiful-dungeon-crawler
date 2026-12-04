"""Generates data/items.json from the item tables in game-design-doc.md §11 (ITM-03, NFR-DAT-01).

The GDD stays the one place item stats are written down: edit a table there, then run

    python -I tools/gen_items.py

and commit both files. Running it twice gives the same file. The rules block (stack sizes, pack size,
weight limit, class gear limits, two-handed types) mirrors GDD §11.1 and INV-01..09.
"""
from __future__ import annotations

import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
GDD = ROOT / "game-design-doc.md"
OUT = ROOT / "data" / "items.json"

SATIETY_PER_FOOD_WEIGHT = 10   # balance.md §5 (tools/balance_model.py)
AMMO_WEIGHT = 0.1              # GDD §11.2b
MATERIAL_VALUE = 1             # family parts and essences (Q-104)

RULES = {
    "pack_slots": 25,
    "weight_limit": 240,
    "shared_slots": 60,
    "stack": {"potion": 30, "food": 30, "ammo": 30, "scroll": 30, "light": 30, "material": 60},
    "rarity_names": ["Common", "Uncommon", "Rare", "Very Rare", "Legendary"],
    "rarity_bonus": [0, 1, 2, 3, 5],
    "slots": ["head", "body", "main_hand", "off_hand", "ring_1", "ring_2", "amulet", "cloak"],
    "slot_names": {"head": "Head", "body": "Body", "main_hand": "Main Hand", "off_hand": "Off Hand",
                   "ring_1": "Ring", "ring_2": "Ring", "amulet": "Amulet", "cloak": "Cloak"},
    "two_handed_types": ["2h Sword", "Heavy (2h)"],
    # INV-08. "weapons": the weapon types the class can hold ("all" = every type). Unarmed gear is the
    # Martial Artist's only (GDD §11.2a).
    "class_gear": {
        "Soldier": {"armor": ["light", "medium", "heavy"], "weapons": "all", "shields": ["wood", "metal"], "unarmed": False},
        "Assassin": {"armor": ["light", "medium"], "weapons": "all", "shields": ["wood"], "unarmed": False},
        "Occultist": {"armor": [], "weapons": ["Short Blade"], "shields": [], "unarmed": False},
        "Martial Artist": {"armor": ["light"], "weapons": ["Short Blade"], "shields": [], "unarmed": True},
        "Doctor": {"armor": ["light", "medium", "heavy"], "weapons": ["Short Blade", "Short Sword"], "shields": ["wood", "metal"], "unarmed": False},
    },
}

RING_TYPES = [("hp", "HP Potency Ring"), ("magic", "Magic Potency Ring"), ("dex", "Dexterity Ring")]
ROMAN = ["I", "II", "III", "IV", "V", "VI", "VII", "VIII", "IX", "X"]


def slug(name: str) -> str:
    return re.sub(r"[^a-z0-9]+", "_", name.lower().replace("'", "")).strip("_")


def num(cell: str) -> float:
    """The first signed number in a cell: '−3 (was +4)' -> -3, '+1' -> 1, '10% (1%/s)' -> 10."""
    m = re.search(r"[+\-−]?\d+(?:\.\d+)?", cell)
    if not m:
        raise ValueError(f"no number in {cell!r}")
    return float(m.group(0).replace("−", "-"))


def floors(cell: str) -> list[int]:
    """'1–29' -> [1, 29]; '28–29 (note)' -> [28, 29]; a single floor '3' -> [3, 29] (Q-23 proposal)."""
    m = re.search(r"(\d+)\s*[–-]\s*(\d+)", cell)
    if m:
        return [int(m.group(1)), int(m.group(2))]
    return [int(num(cell)), 29]


def tables(text: str, heading: str) -> list[list[dict]]:
    """Every markdown table under `heading` (up to the next heading of any level), as lists of rows."""
    lines = text.splitlines()
    start = next(i for i, l in enumerate(lines) if l.startswith("#") and heading in l)
    out: list[list[dict]] = []
    cur: list[dict] = []
    header: list[str] = []
    for l in lines[start + 1:]:
        if l.startswith("#"):
            break
        if l.startswith("|"):
            cells = [c.strip() for c in l.strip().strip("|").split("|")]
            if not header:
                header = cells
            elif set("".join(cells)) <= set("-: "):
                continue
            else:
                cur.append(dict(zip(header, cells)))
        elif header:
            out.append(cur)
            cur, header = [], []
    if header:
        out.append(cur)
    return out


def build() -> dict:
    text = GDD.read_text(encoding="utf-8")
    items: dict[str, dict] = {}

    def add(item: dict) -> None:
        iid = item.pop("id", None) or slug(item["name"])
        if iid in items:
            raise ValueError(f"duplicate item id {iid}")
        items[iid] = item

    ammo_of: dict[str, str] = {}
    for row in tables(text, "11.2b Ammunition")[0]:
        aid = slug(row["Ammunition"])
        users = [u.strip() for u in row["Used by"].split(",")]
        for u in users:
            ammo_of[u] = aid
        add({"id": aid, "name": row["Ammunition"], "kind": "ammo", "slot": "", "weight": AMMO_WEIGHT, "value": 0,
             "used_by": [slug(u) for u in users]})

    medieval, modern = tables(text, "11.2 Weapons")
    for row in medieval + modern:
        wtype = row["Type"]
        add({"name": row["Item"], "kind": "weapon", "slot": "main_hand", "type": wtype,
             "weight": num(row["Wt"]), "value": num(row["Value"]), "speed": int(num(row["Speed"])),
             "die": int(num(row["Damage"])), "floors": floors(row["Floors"]),
             "hands": 2 if wtype in RULES["two_handed_types"] else 1, "ranged": wtype == "Ranged",
             "ammo": ammo_of.get(row["Item"], "")})

    for row in tables(text, "11.2a Unarmed gear")[0]:
        add({"name": row["Item"], "kind": "unarmed", "slot": "main_hand", "type": row["Type"],
             "weight": num(row["Wt"]), "value": num(row["Value"]), "speed": int(num(row["Speed"])),
             "flat": int(num(row["Bonus per hit"])), "floors": floors(row["Floors"]),
             "stun_on_crit_s": 0.5 if "Stuns" in row["Bonus per hit"] else 0.0})

    for row in tables(text, "11.3 Armor")[0]:
        add({"name": row["Item"], "kind": "armor", "slot": "body", "armor_class": row["Class"].lower(),
             "weight": num(row["Wt"]), "value": num(row["Value"]), "speed": int(num(row["Speed"])),
             "taken": round(abs(num(row["Damage taken"])) / 100.0, 2), "floors": floors(row["Floors"])})

    for row in tables(text, "11.4 Shields")[0]:
        add({"name": row["Item"], "kind": "shield", "slot": "off_hand", "material": row["Material"].lower(),
             "weight": num(row["Wt"]), "value": num(row["Value"]), "speed": 0,
             "block": round(num(row["Blocks"]) / 100.0, 2), "floors": floors(row["Floor"])})

    # Healing and mana potions. The table's Speed column is the matching Speed potion's cooldown
    # points; Speed potions wait for their duration (Q-35), so they aren't generated yet.
    for tier, row in enumerate(tables(text, "11.5 Potions")[0], start=1):
        for kind, col, word in (("hp", "Healing", "Healing"), ("pool", "Mana", "Mana")):
            add({"name": f"{row['Tier']} {word} Potion", "kind": "potion", "slot": "", "restores": kind,
                 "amount": round(num(row[col]) / 100.0, 2), "tier": tier, "weight": 1.0,
                 "value": num(row["Value"]), "floors": floors(row["Floors"])})
        # CMB-12: a speed potion takes cooldown points off for a while (duration: SPEED_POTION_S, Q-35 open)
        add({"name": f"{row['Tier']} Speed Potion", "kind": "potion", "slot": "", "restores": "speed",
             "points": int(num(row["Speed (cooldown)"])), "tier": tier, "weight": 1.0,
             "value": num(row["Value"]), "floors": floors(row["Floors"])})

    for row in tables(text, "11.5a Scrolls")[0]:   # Q-99
        add({"name": row["Item"], "kind": "scroll", "slot": "", "revive_hp": round(num(row["Revive HP"]) / 100.0, 2),
             "weight": num(row["Wt"]), "value": num(row["Value"]), "floors": floors(row["Floors"])})

    for row in tables(text, "11.5b Light")[0]:   # MOV-07: torches burn down (Q-110)
        add({"name": row["Item"], "kind": "light", "slot": "", "burn_s": num(row["Burns (min)"]) * 60.0,
             "radius": int(num(row["Light radius"])), "weight": num(row["Wt"]), "value": num(row["Value"]),
             "floors": floors(row["Floors"])})

    found, grass = tables(text, "11.6 Food")
    for source, rows, col in (("found", found, "Found food"), ("grass", grass, "Found in grass")):
        for row in rows:
            wt = num(row["Wt"])
            add({"name": row[col], "kind": "food", "slot": "", "source": source, "weight": wt,
                 "value": num(row["Value"]), "heal": round(num(row["Heal"]) / 100.0, 2), "heal_s": 10.0,
                 "satiety": wt * SATIETY_PER_FOOD_WEIGHT, "floors": floors(row["Floors"])})

    for row in tables(text, "11.7 Quest items")[0]:
        add({"name": row["Item"], "kind": "quest", "slot": "", "weight": 0.0, "value": 0,
             "floor": int(num(row["Floor"])), "purpose": row["Purpose"]})

    for row in tables(text, "11.7a Quest rewards")[0]:   # QST-08: fixed items, never found at random
        wtype = row["Type"]
        add({"name": row["Item"], "kind": "weapon", "slot": "main_hand", "type": wtype,
             "weight": num(row["Wt"]), "value": num(row["Value"]), "speed": int(num(row["Speed"])),
             "die": int(num(row["Damage"])), "floors": [0, 0], "quest_reward": True,
             "rarity": RULES["rarity_names"].index(row["Rarity"]), "hit_bonus": int(num(row["Hit bonus"])),
             "hands": 2 if wtype in RULES["two_handed_types"] else 1, "ranged": False, "ammo": ""})

    for row in tables(text, "11.8 Magic rings")[0]:
        tier = int(num(row["Tier"]))
        for (rtype, rname), col in zip(RING_TYPES, ("HP Potency", "Magic Potency", "Dexterity")):
            add({"id": f"{rtype}_ring_{tier}", "name": f"{rname} {ROMAN[tier - 1]}", "kind": "ring", "slot": "ring",
                 "ring_type": rtype, "tier": tier, "bonus": round(num(row[col]) / 100.0, 2), "weight": 0.0,
                 "value": num(row["Value"]), "floors": [int(num(row["Floor"])), 29]})

    # Monster drops (MON-02, Q-101): the family parts and essences of the crafting design (GDD §11.9,
    # data/recipes.json). Common materials come with crafting. Value 1 (Q-104).
    recipes = json.loads((ROOT / "data" / "recipes.json").read_text(encoding="utf-8"))
    for mid, m in recipes["materials"].items():
        if m["kind"] in ("family", "essence"):
            item = {"id": mid, "name": m["name"], "kind": "material", "slot": "", "material": m["kind"],
                    "weight": float(recipes["material_weight"]), "value": MATERIAL_VALUE}
            if "acts" in m:   # essences: the acts whose tier-4 monsters drop them
                item["acts"] = m["acts"]
            add(item)

    return {
        "_about": "Generated by tools/gen_items.py from game-design-doc.md §11 and the materials in data/recipes.json. "
                  "Don't edit by hand: change the GDD tables and re-run the script (ITM-03).",
        "rules": RULES,
        "items": items,
    }


def main() -> int:
    data = build()
    OUT.write_text(json.dumps(data, indent="\t", ensure_ascii=False) + "\n", encoding="utf-8", newline="\n")
    kinds: dict[str, int] = {}
    for it in data["items"].values():
        kinds[it["kind"]] = kinds.get(it["kind"], 0) + 1
    print(f"wrote {OUT.relative_to(ROOT)}: {len(data['items'])} items {kinds}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
