"""The five rooms of stage 2 as layouts: observatory, armoury, potion room, family gallery, the mother's room.
Used by build_levels.py (python blender/scripts/build_levels.py observatory armory potions gallery mother). Art: concept/locations/observatory.png, secret_room.png."""
import math


def fwd(yaw, d=1.0, side=0.0):
    a = math.radians(yaw)
    return d * math.sin(a) + side * math.cos(a), d * math.cos(a) - side * math.sin(a)


# what the slit of the dome shows: stars and the moon
SKY = dict(top=[.010, .016, .060], horizon=[.05, .08, .24], haze=[.04, .07, .2], moon_dir=[.10, .62, -.78], moon_size=.075, clouds=.25, stars=1.0, moon_color=[.9, .95, 1.0])


def box(L, x, z, wall, y=0, skip=(), special={}):
    """Four walls of 4 m modules around x = [-x, x], z = [-z, z]. special = {(side, centre): asset}, side = n s w e."""
    for side, yaw, half in (("n", 0, x), ("s", 180, x), ("w", 90, z), ("e", -90, z)):
        for i in range(int(half / 2)):
            c = -half + 2 + 4 * i
            if (side, c) in skip:
                continue
            a = special.get((side, c), wall)
            px, pz = {"n": (c, -z), "s": (c, z), "w": (-x, c), "e": (x, c)}[side]
            L.K(a, px, y, pz, yaw, light="always" if "window" in a else None)


# ================================================================ observatory, round, 9 m, a dome with an open slit
def observatory(Level, presets):
    L = Level("observatory", "Observatory", rect=dict(x=[-4.6, 4.6], z=[-4.6, 4.6]), size=[9, 9, 8], kill_y=-4.0, music="castle")
    K, P = L.K, L.put

    def at(yaw, inset, side=0.0):
        return fwd(yaw, -(4.5 - inset), side)
    K("floor_round9", 0, 0, 0)
    K("roof_dome9", 0, 0, 0, light="always")
    for i in range(12):
        yaw = i * 30
        x, z = at(yaw, 0)
        if yaw == 180:
            L.door("hall", "wall_r9_door", x, 0, z, yaw, spawn_d=1.3)
        else:
            K("wall_r9_window" if yaw in (30, 330) else "wall_r9_plain", x, 0, z, yaw, light="always" if yaw in (30, 330) else None)
    P("telescope", .1, 0, -1.0, 205, id="telescope")
    L.station("telescope", "telescope", .1, 0, -1.0, 205, radius=1.9, stand=[.15, 0, 1.0], stand_yaw=180, fx=[.1, 2.2, -1.0])
    # left: books, the orb; right: the desk with the star atlas
    x, z = at(78, .42)
    P("bookshelf", x, 0, z, 78, s=1.05)
    x, z = at(102, .42)
    P("bookshelf", x, 0, z, 102, s=1.05)
    g1 = L.light_group(1, -2.6, 1.4, -2.7, 45, title="candelabrum by the armillary")
    P("candelabrum", -3.15, 0, -2.3, 50, light=g1)
    P("armillary", -2.05, 0, -3.1, 25, s=1.1)
    P("candle_trio", *(lambda p: (p[0], .95, p[1]))(at(292, .75, -.75)), 292, light=g1, no_light=True, s=.9)
    x, z = at(300, .72)
    P("desk", x, 0, z, 300, s=1.2)
    P("crystal_orb", *(lambda p: (p[0], 1.0, p[1]))(at(306, .62, .55)), 300, s=.5, light="always")
    x, z = at(296, 1.5)
    P("chair", x, 0, z, 296 + 160)
    g2 = L.light_group(2, 3.1, 1.4, 1.5, -110, title="candelabrum by the chest")
    P("candelabrum", 3.35, 0, 1.55, -115, light=g2)
    P("chest", 3.3, 0, .55, -95, s=.9)
    x, z = at(270, .03)
    K("map_forest", x, 2.35, z, 270)
    for yaw in (60, 300):
        x, z = at(yaw, .16)
        P("banner", x, 3.75, z, yaw, s=.6)
    for yaw, s in ((45, .8), (105, 1.0), (318, .9), (15, .7), (240, .9)):
        x, z = at(yaw, .1)
        P("ivy_hanging", x, 3.95, z, yaw, s=s, group="plants")
    K("rug_round", 0, .003, 2.5, s=.9)
    P("book_pile", -2.95, 0, 1.75, 30)
    P("library_clutter", -2.7, 0, 1.2, 140)
    x, z = at(135, .45)
    P("pedestal", x, 0, z, 135, s=.75)
    P("bust", x, .82, z, 135, s=.6)
    L.mark("MARK_spawn", 0, 0, 3.1, 180)
    L.mark("MARK_felix_observatory", *(lambda p: (p[0], 0, p[1]))(at(262, 1.55)), 250, note="beside the desk, looks at the slit")
    L.col("ceiling", [-4.6, 6.4, -4.6], [4.6, 6.8, 4.6])
    L.cam("concept", "observatory", [-.55, 1.75, 3.95], [.1, 2.35, -2.0], 88)
    L.cam("door", None, [1.9, 1.9, -3.1], [-.6, 1.6, 2.6], 84)
    n = dict(ambient=[.40, .43, .70], ambient_energy=.40, beams=.26, gain=dict(fire=1.4, candle=1.5, moon=1.9, magic=1.7), background="sky", sky=SKY)
    L.save(presets(n, dict(ambient_energy=.5)), "dark_room")


# ================================================================ armoury, 16 x 8 m: weapons, jackets, the bench, dummies to train on
def armory(Level, presets):
    L = Level("armory", "Armoury", rect=dict(x=[-8, 8], z=[-4, 4]), size=[16, 8, 4], kill_y=-4.0, music="castle", light_range=.85)
    K, P = L.K, L.put
    for x in (-6, -2, 2, 6):
        for z in (-2, 2):
            K("floor_flag_4x4", x, 0, z)
            K("ceiling_beams_4x4", x, 4.05, z)
    box(L, 8, 4, "wall_4x4", skip={("s", -2)}, special={("n", -6): "wall_window_4x4", ("n", 2): "wall_window_4x4", ("e", -2): "wall_niche_4x4", ("w", 2): "wall_niche_4x4"})
    box(L, 8, 4, "wall_4x4", y=4)                  # closes the gap above the beams
    L.door("hall", "wall_door_4x4", -2, 0, 4, 180, spawn_d=1.5)
    for x in (-4, 0, 4):
        for z, yaw in ((-3.99, 0), (3.99, 180)):
            K("pilaster_4", x, 0, z, yaw)
    # the bench of the swords in the middle of the long wall
    P("sword_bench", -2, 0, -2.75, 0, id="sword_bench", s=1.05)
    L.station("swordbench", "sword_bench", -2, 0, -2.75, 0, radius=1.8, stand=[-2, 0, -1.2], stand_yaw=180, fx=[-2, 1.2, -2.7])
    P("weapon_rack", -4.9, 0, -3.35, 0, s=1.05)
    P("weapon_rack", .7, 0, -3.35, 0, s=1.05)
    P("weapon_rack", 2.9, 0, -3.35, 0, s=1.05)
    # jackets on the short wall
    for i, z in enumerate((-1.5, -.1)):
        P("jacket_stand", -7.35, 0, z, 90, s=1.05, id="jackets" if i else None)
    L.station("jackets", "jackets", -7.35, 0, -.8, 90, radius=1.8, stand=[-5.95, 0, -.8], stand_yaw=270, fx=[-7.2, 1.3, -.8])
    P("armor_stand", -7.2, 0, -3.1, 45, s=1.05)
    P("armor_stand", -7.2, .9, 2.0, 90, s=.85)
    K("pedestal", -7.3, -.2, 2.0, 90, s=.8)
    # to train on: dummies along the far wall, free ground in front of them
    for i, (x, z, yaw) in enumerate(((6.3, -2.3, -75), (6.7, 0, -90), (5.9, 2.4, -110))):
        P("training_dummy", x, 0, z, yaw, id="dummy_%d" % (i + 1))
    K("rug_runner_4", -2, .002, 1.9)
    P("table", 1.4, 0, 3.15, 180)
    P("bullet_rack", 1.1, .82, 3.2, 180, s=1.15)
    P("candle_trio", 2.0, .82, 3.15, 180, light="base", s=.9)
    P("chest", 2.95, 0, 3.4, 175)
    P("barrel", -4.75, 0, 3.4, 20)
    P("barrel", -5.65, 0, 3.45, 80, s=.9)
    P("workbench", 4.5, 0, 3.3, 180, s=.9)
    for x in (-7, 0, 4.4):
        P("wall_torch", x if x else -.2, 2.3, -3.95, 0, light="base", range=4.6, no_light=x == 0 or None)
    for x in (-5.4, 5.6):
        P("wall_torch", x, 2.3, 3.95, 180, light="base", range=4.6, no_light=x > 0 or None)
    P("banner", -2, 3.7, -3.84, 0, s=.72)
    P("banner", 7.84, 3.7, 0, -90, s=.72)
    P("banner", -7.84, 3.7, -.8, 90, s=.72)
    P("portrait_lord", 2, 2.55, 3.96, 180, s=.9)
    g1 = L.light_group(1, -4.7, 1, 1.9, 0, title="brazier")
    K("brazier", -5.0, 0, 2.1, light=g1, range=5.2)
    g2 = L.light_group(2, 3.0, 1, .9, 180, title="brazier")
    K("brazier", 3.0, 0, 1.0, light=g2, range=4.8)
    L.mark("MARK_spawn", -2, 0, 2.3, 180)
    L.mark("MARK_felix_armory", .5, 0, 2.6, 215, note="by the table with the charges")
    L.col("ceiling", [-8, 4.2, -4], [8, 4.6, 4])
    L.cam("concept", None, [1.6, 2.0, 2.9], [-3.4, 1.2, -3.0], 82)
    L.cam("dummies", None, [-1.0, 1.9, 1.6], [6.6, 1.1, -.2], 74)
    n = dict(ambient=[.44, .42, .56], ambient_energy=.38, gain=dict(fire=1.5, candle=1.5, moon=1.3, magic=1.8))
    L.save(presets(n, dict(ambient_energy=.5)), "dark_room")


# ================================================================ potion room beside the forge, 8 x 8 m, a vaulted cellar
def potions(Level, presets):
    L = Level("potions", "Potion room", rect=dict(x=[-4, 4], z=[-4, 4]), size=[8, 8, 4], kill_y=-4.0, music="castle", light_range=.85)
    K, P = L.K, L.put
    for x in (-2, 2):
        for z in (-2, 2):
            K("floor_flag_4x4", x, 0, z)
    for z in (-2, 2):
        K("cellar_vault_8x4", 0, 2.3, z)
    box(L, 4, 4, "wall_cellar_4x4", skip={("e", 2)}, special={("n", 2): "wall_window_small_cellar_4x4"})
    L.door("forge", "wall_door_cellar_4x4", 4, 0, 2, -90, spawn_d=1.5)
    P("potion_table", -.6, 0, -2.85, 0, s=1.1, id="potion_table")
    L.station("potiontable", "potion_table", -.6, 0, -2.85, 0, radius=1.8, stand=[-.6, 0, -1.35], stand_yaw=180, fx=[-.6, 1.3, -2.75])
    P("potion_shelf", -2.7, 0, -3.5, 0, s=1.1)
    P("potion_shelf", 1.4, 0, -3.5, 0, s=1.1)
    P("potion_shelf", -3.5, 0, -1.4, 90, s=1.1)
    P("trophy_shelf", -3.6, 0, .9, 90, s=1.0)
    K("hearth_ring", 2.35, 0, -1.3, 0, s=.8)
    P("cauldron", 2.35, .05, -1.3, 0, s=.95, light="always")
    P("crystal_cluster", 3.4, 0, -3.3, 30, s=1.5, light="always")
    P("crystal_cluster", -3.4, 0, -2.9, 80, s=1.2, light="always", no_light=True)
    P("table", -.4, 0, 3.05, 180)
    P("book_pile", -.9, .82, 3.1, 20, s=.6)
    P("clay_pots", .1, .82, 3.2, 100, s=.7)
    P("lantern_hanging", -.4, 3.6, 2.2, 0, light="base", range=4.6)
    P("fern_red", 1.7, 0, 3.4, 0, s=1.0, group="plants")
    P("planter_box", -2.6, 0, 3.4, 180, s=.9)
    P("barrel", 3.4, 0, .25, 0, s=.85)
    P("chest", -3.35, 0, 2.5, 90, s=.9)
    P("wall_torch", -1.7, 2.1, -3.98, 0, light="base", range=4.4)
    P("wall_torch", 3.98, 2.1, 3.6, -90, light="base", range=4.0, no_light=True)
    g1 = L.light_group(1, -2.3, 1, 1.9, 120, title="brazier")
    K("brazier", -2.2, 0, 1.9, light=g1, range=4.6)
    L.mark("MARK_spawn", 2.4, 0, 2, 270)
    L.mark("MARK_felix_potions", 1.2, 0, 2.6, 215, note="keeps away from the cauldron")
    L.col("ceiling", [-4, 4.0, -4], [4, 4.3, 4])
    L.cam("concept", None, [2.5, 1.9, 2.9], [-1.4, 1.2, -3.0], 80)
    n = dict(ambient=[.40, .46, .54], ambient_energy=.34, gain=dict(fire=1.3, candle=1.4, moon=2.4, magic=2.2))
    L.save(presets(n, dict(ambient_energy=.5)), "dark_room")


# ================================================================ family gallery, 8 x 20 m: six portraits that wake, the locked door at its end
PORTRAITS = [("heirs", -1, 5.0), ("mother", 1, 1.0), ("leshy", -1, 0.0), ("mire", 1, -3.6), ("shooter", -1, -5.0), ("darkness", 1, -8.2)]


def gallery(Level, presets):
    L = Level("gallery", "Family gallery", rect=dict(x=[-4, 4], z=[-10, 10]), size=[8, 20, 7], kill_y=-4.0, music="castle", light_range=.9)
    K, P = L.K, L.put
    for x in (-2, 2):
        for z in (-8, -4, 0, 4, 8):
            K("floor_checker_4x4", x, 0, z)
            K("vault_4x4", x, 4, z)
    box(L, 4, 10, "wall_4x4", skip={("e", 4), ("n", -2), ("n", 2)}, special={("s", -2): "wall_window_4x4", ("s", 2): "wall_window_4x4"})
    box(L, 4, 10, "wall_4x4", y=4)
    # the end wall: a door between two halves of a wall
    K("wall_2x4", -3, 0, -10)
    K("wall_2x4", 3, 0, -10)
    L.door("hall", "wall_door_4x4", 4, 0, 4, -90, spawn_d=1.6)
    L.door("mother", "wall_door_4x4", 0, 0, -10, 0, spawn_d=1.8)
    L.doors[-1].update(needs="ring4", closed="mother_locked")
    for s in (-1, 1):
        for z in (-6, -2, 2, 6):
            K("pilaster_4", 4 * s, 0, z, -90 * s)
    L.d["portraits"] = []
    for who, s, z in PORTRAITS:
        yaw = -90 * s
        L.d["portraits"].append(dict(who=who, pos=[3.97 * s, 2.15, z], yaw=yaw % 360, scale=1.42))
        L.stations.append(dict(name="INT_station_p_" + who, instance="", portrait=who, pos=[3.6 * s, 0, z], yaw=yaw % 360, radius=1.5, stand=[2.3 * s, 0, z], stand_yaw=90 if s > 0 else 270,
                               fx=[3.7 * s, 2.2, z]))
    K("rug_runner_8", 0, .002, 4.6)
    K("rug_runner_8", 0, .002, -4.6)
    for s, z, a in ((1, -1.3, "bust"), (-1, -2.55, "armor_stand"), (1, -5.9, "bust"), (-1, 7.9, "armor_stand"), (1, 9.1, "bust")):
        K("pedestal", 3.35 * s, 0, z, -90 * s, s=.66)
        P(a, 3.35 * s, .72, z, -90 * s, s=.72)
    g1 = L.light_group(1, 3.0, 1.4, 7.5, -90, title="candelabra by the window")
    g2 = L.light_group(2, -3.0, 1.4, 2.5, 90, title="candelabra in the middle")
    g3 = L.light_group(3, -3.1, 1.4, -8.3, 90, title="candelabra by the locked door")
    for g, pts in ((g1, ((3.3, 7.5), (-3.3, 6.75))), (g2, ((-3.3, 2.5), (3.3, -.35))), (g3, ((-2.95, -8.6), (2.6, -9.3)))):
        for i, (x, z) in enumerate(pts):
            P("candelabrum", x, 0, z, 90 if x < 0 else -90, light=g, no_light=i > 0 or None)
    for z in (6, 2, -2, -6):
        P("wall_sconce", 3.62, 2.2, z, -90, light="base", range=3.4, no_light=z in (2, -6) or None)
        P("wall_sconce", -3.62, 2.2, z, 90, light="base", range=3.4, no_light=z in (6, -2) or None)
    P("banner", -2.9, 3.7, -9.84, 0, s=.72)
    P("banner", 2.9, 3.7, -9.84, 0, s=.72)
    P("chandelier", 0, 5.7, 3.0, 20, s=1.05, light=g1, no_light=True)
    P("chandelier", 0, 5.7, -4.6, 50, s=1.05, light=g3)
    P("armchair", -1.7, 0, 8.6, 160)
    P("table", 0, 0, 9.05, 180, s=.8)
    P("book_pile", .2, .66, 9.0, 30, s=.6)
    L.mark("MARK_spawn", 2.4, 0, 4, 270)
    L.mark("MARK_felix_gallery", 1.3, 0, 6.3, 215, note="on the rug, turned to the heirs")
    L.col("ceiling", [-4, 5.9, -10], [4, 6.4, 10])
    L.cam("concept", None, [.9, 1.8, 8.6], [-.5, 1.8, -6], 72)
    L.cam("door", None, [0, 1.8, -2.4], [0, 1.9, -10], 74)
    n = dict(ambient=[.42, .42, .62], ambient_energy=.42, beams=.18, gain=dict(fire=1.5, candle=1.8, moon=1.5, magic=1.8))
    L.save(presets(n, dict(ambient_energy=.66, beams=.2)), "dark_room")


# ================================================================ the mother's room, 20 x 20 m, 8 m high: her bed under the great window
def mother(Level, presets):
    L = Level("mother", "The mother's room", rect=dict(x=[-10, 10], z=[-10, 10]), size=[20, 20, 8], kill_y=-6.0, music="castle", high_y=7.5, light_range=.9)
    K, P = L.K, L.put
    for x in range(-8, 9, 4):
        for z in range(-8, 9, 4):
            K("floor_checker_4x4", x, 0, z)
            K("vault_4x4", x, 8, z)
    box(L, 10, 10, "wall_4x4", skip={("n", 0), ("s", 0)}, special={("w", 0): "wall_niche_4x4", ("e", 0): "wall_niche_4x4"})
    box(L, 10, 10, "wall_4x4", y=4, skip={("n", 0)}, special={("n", -4): "wall_window_4x4", ("n", 4): "wall_window_4x4", ("w", -4): "wall_window_violet_4x4", ("e", -4): "wall_window_violet_4x4",
                                                                ("w", 4): "wall_window_4x4", ("e", 4): "wall_window_4x4"})
    box(L, 10, 10, "wall_4x4", y=8)
    K("wall_window_tall_4x8", 0, 0, -10, light="always", range=14)
    L.door("gallery", "wall_door_4x4", 0, 0, 10, 180, spawn_d=1.8)
    for s in (-1, 1):
        for z in (-6, -2, 2, 6):
            for y in (0, 4):
                K("pilaster_4", 9.99 * s, y, z, -90 * s)
        for z in (-6, 0, 6):                       # to hide behind from the ray
            K("pillar_8", 6 * s, 0, z)
            L.mark("MARK_cover_%s%d" % ("w" if s < 0 else "e", z // 6 + 2), 6 * s, 0, z)
        for x in (4, 8):
            K("cornice_4", x * s, 4.1, -9.97)
        K("floor_checker_4x4", 12 * s, 0, 0)       # under the niche
        # the pillars: banners towards the door, candles towards the middle, her things around the feet
        for z in (-6, 0, 6):
            P("banner", 6 * s, 6.6, z + .66, 0, s=.62)
            P("wall_sconce", 5.35 * s, 2.6, z, -90 * s, light="base", range=3.6, no_light=z != 0 or None)
            P("candles_melted", 5.2 * s, 0, z + .75, 20 * z, s=1.3)
        P("ivy_hanging", 6 * s, 8.0, -5.3, 0, s=.9, group="plants")
        P("grave_angel", 9.0 * s, 0, -6.6, -70 * s, s=1.0)
    P("crystal_cluster", 6.95, 0, 6.5, 40, s=1.1)
    P("clay_pots", -6.95, 0, 6.4, 70, s=1.0)
    P("chest", 6.0, 0, -4.95, 8, s=.9)
    P("library_clutter", -6.1, 0, -4.9, 20, s=1.0)
    P("moon_shard", -6.95, 0, .3, 0, s=1.0)
    L.d["path"] = [[0, 0, 9], [0, 0, 3], [0, 0, -2.2]]
    # ---- she sleeps under the window
    K("dais_round", 0, 0, -6.4)
    P("mother_bed", 0, .45, -7.0, 0, id="mother_bed")
    K("night_veil", 0, .45, -7.7, 0, id="night_veil")
    L.d["mother"] = dict(bed=[0, 1.21, -7.0], yaw=0, veil="night_veil", stand=[1.9, .45, -5.2], stand_yaw=20)
    L.stations.append(dict(name="INT_station_mother", instance="", pos=[1.9, .45, -5.2], yaw=0, radius=1.9, stand=[2.3, 0, -3.6], stand_yaw=192, fx=[1.9, 1.9, -5.2]))
    for s in (-1, 1):                              # moon crystals light the dais from both sides
        P("crystal_orb", 3.05 * s, .45, -6.6, 0, s=.9, light="always", no_light=s > 0 or None, range=6.0)
    for s in (-1, 1):                              # two stone knights keep watch beside the window
        K("pedestal", 3.9 * s, 0, -8.9, 0, s=1.15)
        P("armor_stand", 3.9 * s, 1.25, -8.9, -10 * s, s=1.75)
        P("candelabrum", 2.75 * s, .3, -5.0, 180, light="base", no_light=s > 0 or None)
        P("banner", 7.9 * s, 7.3, -9.84, 0, s=1.15)
        P("banner", 9.84 * s, 7.4, 0, -90 * s, s=1.2)
    # ---- left: astronomy; right: vials, the book (secret_room.png)
    P("bookcase_wide", -9.45, 0, -4, 90, s=1.0)
    P("bookcase_wide", -9.45, 0, 4, 90, s=1.0)
    P("bookcase_wide", 9.45, 0, -4, -90, s=1.0)
    P("potion_shelf", 9.5, 0, 3.1, -90, s=1.3)
    P("potion_shelf", 9.5, 0, 5.2, -90, s=1.3)
    P("armillary", -7.7, 0, -8.2, 30, s=1.7)
    P("chest", -9.2, 0, 7.9, 90, s=1.2)
    P("table", -8.4, 0, 8.6, 180, s=1.05)
    P("candle_trio", -8.1, .86, 8.6, 180, light="base", no_light=True)
    P("book_pile", -8.9, .86, 8.6, 40, s=.7)
    K("pedestal", 8.3, 0, -8.2, -30)
    P("crystal_orb", 8.3, 1.1, -8.2, -30, s=1.2, light="always")
    P("lectern", 8.6, 0, 0, -90, s=1.15)
    P("crystal_cluster", 9.1, 0, 7.6, 60, s=1.8, light="always")
    P("clay_pots", 9.2, 0, 8.9, 0, s=1.3)
    P("desk", -8.8, 0, 0, 90, s=1.3)
    P("chair", -7.6, 0, .1, -95)
    P("bust", -4.4, 0, 9.3, 180, s=.9)
    P("bust", 4.4, 0, 9.3, 180, s=.9)
    K("rug_runner_8", 0, .002, 4.6)
    K("rug_round", 0, .003, -1.2, s=1.5)
    K("brazier", -8.6, 0, 6.2, light="base", range=6.5)
    K("brazier", 8.2, 0, 1.9, light="base", range=6.5)
    for s in (-1, 1):
        P("wall_torch", 2.9 * s, 2.7, 9.9, 180, light="base", s=1.2, no_light=s > 0 or None, range=5.5)
        P("wall_sconce", 9.62 * s, 2.4, -2, -90 * s, light="base", range=4.0)
        P("ivy_hanging", 9.9 * s, 7.9, -6.2, -90 * s, s=1.3, group="plants")
        P("ivy_hanging", 9.9 * s, 3.95, 2.1, -90 * s, s=1.1, group="plants")
        P("ivy_hanging", 5.9 * s, 7.9, -9.9, 0, s=1.2, group="plants")
    P("chandelier", 0, 9.4, 3.4, 15, s=1.6, light="base", range=9)
    L.mark("MARK_spawn", 0, 0, 8.0, 180)
    L.mark("MARK_beast_mother_darkness_1", 0, 0, -2.2, 0)
    L.mark("MARK_felix_mother", 1.6, 0, 7.6, 190, note="stays by the door")
    L.mark("MARK_felix_mother_bed", -.55, 1.31, -6.3, 20, note="on her blanket, afterwards", surface="bed")
    L.col("ceiling", [-10, 9.9, -10], [10, 10.4, 10])
    L.cam("concept", "secret_room", [-1.2, 2.2, 6.6], [.6, 2.6, -8], 74)
    L.cam("bed", "mother", [2.4, 2.6, -3.0], [-.2, 1.4, -7.0], 60)
    n = dict(ambient=[.40, .43, .72], ambient_energy=.42, beams=.30, gain=dict(fire=1.5, candle=1.8, moon=3.2, magic=2.0))
    p = presets(n)
    p["dawn"] = {**p["night"], **dict(ambient=[.86, .74, .62], ambient_energy=.62, background=[.75, .52, .34], beams=.55, saturation=1.12, glow=.6, day=[1.0, .74, .46],
                                      sun=dict(dir=[.12, .42, -.9], color=[1.0, .80, .54], energy=1.5, shadow=True), gain=dict(fire=1.0, candle=1.0, moon=3.4, magic=1.2))}
    L.save(p, "night")


ROOMS = dict(observatory=observatory, armory=armory, potions=potions, gallery=gallery, mother=mother)
