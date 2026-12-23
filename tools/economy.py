"""The whole game as a budget: python tools/economy.py [shots per kill, 1.9] [runs, 3000]
Reads the same files as the game. One run: ring after ring a player kills what the task asks for (random beasts of the ring, then the boss),
brews, loads the rifle and pays: first the door the story asks for, then the other doors, then the upgrades. Tells for each ring how many beasts more
than the task asks for had to be hunted (= repetition), what was bought and what is left. Selena pays for charges, Leo does not."""
import json, random, sys
SHOTS = float(sys.argv[1]) if len(sys.argv) > 1 else 1.9
RUNS = int(sys.argv[2]) if len(sys.argv) > 2 else 3000
L = json.load(open("assets/data/loot.json", encoding="utf8"))
RINGS = ["outside", "ring2", "ring3", "ring4"]
NEED = {"outside": 12, "ring2": 8, "ring3": 8, "ring4": 8}
BOSS = {"outside": "bear", "ring2": "leshy", "ring3": "mire", "ring4": "shooter"}
MUST = {"outside": ["INT_door_greenhouse", "INT_door_library"], "ring2": ["INT_door_observatory"], "ring3": [], "ring4": []}
MORE = {"outside": [], "ring2": ["INT_door_potions", "INT_door_armory"], "ring3": ["INT_door_potions", "INT_door_armory"], "ring4": ["INT_door_potions", "INT_door_armory"]}
ROOM = {"runebench": "INT_door_library", "swordbench": "INT_door_armory", "jackets": "INT_door_armory", "potiontable": "INT_door_potions"}
FOR = {"selena": ["moon_reservoir", "steady_rune", "runed_barrel", "sturdy_jacket", "potion_belt"], "leo": ["moon_blade", "light_grip", "sturdy_jacket", "potion_belt"]}
POOL = {r: [(z["who"], z["curse"]) for z in json.load(open(f"assets/levels/{r}_population.json", encoding="utf8"))["zones"] if z["who"] != BOSS[r] for _ in range(z["count"])] for r in RINGS}
TROPHIES = list(L["trophies"])
MOON = [("fang", 1, 1), ("tuft", 2, 1), ("dust", 1, 3), ("feather", 1, 2), ("antler", 1, 2), ("claw", 3, 4), ("crystal", 1, 2)]


def run(rng, hero):
    inv, opened, level, log = {}, set(), {}, {}
    ammo = L["ammo"]["ammo_moon"]["start"]

    def drop(kind, curse):
        for d in L["drops"][kind]:
            if rng.random() < d["chance"] + d.get("curse", 0) * curse:
                inv[d["item"]] = inv.get(d["item"], 0) + rng.randint(*d["count"])

    def can(cost):
        if any(inv.get(k, 0) < n for k, n in cost.items() if k != "trophy_any"):
            return False
        return sum(inv.get(t, 0) for t in TROPHIES) - sum(n for k, n in cost.items() if k in TROPHIES) >= cost.get("trophy_any", 0)

    def pay(cost):
        for k, n in cost.items():
            if k != "trophy_any":
                inv[k] -= n
        n = cost.get("trophy_any", 0)
        for t in TROPHIES:
            k = min(n, inv.get(t, 0))
            inv[t] = inv.get(t, 0) - k
            n -= k

    def brew(want):
        for k, n, m in MOON:
            while inv.get("essence_moon", 0) < want and inv.get(k, 0) >= n + (max([c.get(k, 0) for c in next_steps()] + [0]) if "INT_door_library" in opened else 0):
                inv[k] -= n
                inv["essence_moon"] = inv.get("essence_moon", 0) + m

    def next_steps():                          # what the coming steps want is not boiled down
        return [u["levels"][level.get(u["id"], 0)]["cost"] for u in L["upgrades"] if u["id"] in FOR[hero] and level.get(u["id"], 0) < len(u["levels"])]

    for ring in RINGS:
        kills = more = 0
        must = [d for d in MUST[ring]]
        while kills < NEED[ring] or must:
            k, c = rng.choice(POOL[ring])
            if hero == "selena":
                ammo -= SHOTS
                ammo += min(2.0, 32 / L["ammo"]["ammo_moon"]["recharge"]["seconds"])      # what the moonlight gives back between two beasts
            drop(k, c)
            kills += 1
            if kills % 4 == 0:                    # home
                if ammo < 6 and hero == "selena":
                    brew(3)
                    while ammo < 9 and inv.get("essence_moon", 0) > 0:
                        inv["essence_moon"] -= 1
                        ammo += 3
                if must:
                    brew(L["doors"][must[0]]["essence_moon"])
                    if can(L["doors"][must[0]]):
                        pay(L["doors"][must[0]])
                        opened.add(must.pop(0))
            more += kills > NEED[ring]
        drop(BOSS[ring], 1.0)
        if ring == "outside":
            opened.add("shards")
        for d in MORE[ring]:
            if d not in opened:
                brew(L["doors"][d]["essence_moon"])
                if can(L["doors"][d]):
                    pay(L["doors"][d])
                    opened.add(d)
        bought = 0
        for u in L["upgrades"]:
            if u["id"] in FOR[hero]:
                while ROOM[u["station"]] in opened and level.get(u["id"], 0) < len(u["levels"]):
                    cost = u["levels"][level.get(u["id"], 0)]["cost"]
                    brew(cost.get("essence_moon", 0))
                    if not can(cost):
                        break
                    pay(cost)
                    level[u["id"]] = level.get(u["id"], 0) + 1
                    bought += 1
        log[ring] = (more, bought, len(opened & set(L["doors"])), ammo, sum(inv.get(t, 0) for t in TROPHIES))
    log["inv"], log["level"] = inv, level
    return log


for hero in FOR:
    rng = random.Random(1)
    logs = [run(rng, hero) for _ in range(RUNS)]
    total = sum(len(u["levels"]) for u in L["upgrades"] if u["id"] in FOR[hero])
    for r in RINGS:
        v = [x[r] for x in logs]
        m = sorted(x[0] for x in v)
        print("%-6s %-8s beasts more than asked: %2d (90 %% of the runs: up to %2d)   steps bought %.1f of %d so far %.1f   doors %.1f   charges %4.1f   trophies left %.0f" % (
            hero, r, m[len(m) // 2], m[len(m) * 9 // 10], sum(x[1] for x in v) / RUNS, total, sum(sum(l[q][1] for q in RINGS[:RINGS.index(r) + 1]) for l in logs) / RUNS,
            sum(x[2] for x in v) / RUNS, sum(x[3] for x in v) / RUNS, sum(x[4] for x in v) / RUNS))
    print("       left at the end: " + ", ".join("%s %.1f" % (t, sum(x["inv"].get(t, 0) for x in logs) / RUNS) for t in TROPHIES + ["essence_moon"]))
    print("       steps: " + ", ".join("%s %.1f" % (u, sum(x["level"].get(u, 0) for x in logs) / RUNS) for u in FOR[hero]))
