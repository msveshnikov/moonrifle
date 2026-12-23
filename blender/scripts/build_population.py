"""Who and what lives in the levels -> assets/levels/<id>_population.json, assets/data/{effects,behaviours,loot}.json.

python blender/scripts/build_population.py            (system Python + numpy; run it after build_levels.py)

Reads the markers and the instances of the layouts. The formats are described in README.md ("Population, loot and effects").
scripts/population.gd puts everything into a level, scripts/effects.gd makes the particles; tools/level_check/run.sh checks both.
"""
import json
import math
import os
import random
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import outside_shape as S

ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
LEVELS = os.path.join(ROOT, "assets", "levels")
DATA = os.path.join(ROOT, "assets", "data")
CREATURES = json.load(open(os.path.join(ROOT, "assets", "characters", "creatures.json")))
BOSSES = json.load(open(os.path.join(ROOT, "assets", "characters", "bosses.json")))
IDS = [f[:-12] for f in sorted(os.listdir(LEVELS)) if f.endswith("_layout.json")]
LAYOUT = {i: json.load(open(os.path.join(LEVELS, i + "_layout.json"))) for i in IDS}


def write(path, d, rows=()):
    """Lists named in `rows` go one item per line, so that a diff stays readable."""
    ks = list(d)
    with open(path, "w", encoding="utf8") as f:
        f.write("{\n")
        for n, k in enumerate(ks):
            v, e = d[k], ",\n" if n < len(ks) - 1 else "\n"
            if k in rows and v and isinstance(v, list):
                f.write(' "%s": [\n  ' % k + ",\n  ".join(json.dumps(i, ensure_ascii=False) for i in v) + "\n ]" + e)
            elif k in rows and v:
                f.write(' "%s": {\n  ' % k + ",\n  ".join('"%s": %s' % (a, json.dumps(b, ensure_ascii=False)) for a, b in v.items()) + "\n }" + e)
            else:
                f.write(' "%s": ' % k + json.dumps(v, ensure_ascii=False) + e)
        f.write("}\n")
    json.load(open(path, encoding="utf8"))


def r3(*a):
    return [round(float(v), 3) for v in a]


# ================================================================ effects
# Colours are sRGB 0..1, sizes metres, times seconds. alpha / size_curve: [[time 0..1, value], ...].
WARM, CRIMSON, SILVER, BREW = [1.0, .62, .28], [1.0, .10, .13], [.66, .78, 1.0], [.25, .66, 1.0]
INOUT = [[0, 0], [.2, 1], [.7, 1], [1, 0]]
TWINKLE = [[0, 0], [.12, 1], [.3, .25], [.5, 1], [.68, .3], [.85, .9], [1, 0]]
KINDS = {
    # ---- forest
    "mist_crimson": dict(note="low crimson mist between the trees; thicker towards ring 2", texture="fx_mist", frames=[2, 2], blend="mix", amount=6, lifetime=16,
                         shape="points", offset=[0, .75, 0], direction=[1, 0, .3], spread=30, speed=[.05, .22], size=[5.0, 8.5], spin=[-2, 2],
                         color=[.36, .045, .11], alpha=[[0, 0], [.3, .27], [.7, .27], [1, 0]], near_fade=[1.5, 7.0], view_range=70, compat=dict(alpha=1.15)),
    "mist_moat": dict(note="cold mist lying on the moat", texture="fx_mist", frames=[2, 2], blend="mix", amount=8, lifetime=18, shape="points", offset=[0, .5, 0],
                      direction=[1, 0, 0], spread=40, speed=[.05, .2], size=[5.0, 9.0], spin=[-1.5, 1.5], color=[.38, .46, .72],
                      alpha=[[0, 0], [.3, .42], [.7, .42], [1, 0]], near_fade=[1.5, 6.0], view_range=90),
    "embers": dict(note="crimson sparks drifting between the trees", texture="fx_glow", blend="add", amount=14, lifetime=8, shape="box", box=[8, 1.6, 8],
                   direction=[.3, 1, 0], spread=50, speed=[.1, .4], turbulence=dict(strength=.9, scale=3.0), size=[.05, .12], color=[1.0, .16, .10], energy=2.6,
                   alpha=TWINKLE, near_fade=[.5, 1.8], view_range=45),
    "moon_motes": dict(note="silver dust in the moonlight", texture="fx_glow", blend="add", amount=16, lifetime=10, shape="box", box=[7, 2.0, 7], direction=[0, 1, 0],
                       spread=180, speed=[.02, .12], turbulence=dict(strength=.35, scale=4.0), size=[.035, .085], color=SILVER, energy=1.5, alpha=TWINKLE, near_fade=[.5, 1.8], view_range=40),
    "fireflies": dict(note="dawn: the forest is alive again", texture="fx_glow", blend="add", amount=12, lifetime=9, shape="box", box=[7, .9, 7], direction=[0, 1, 0],
                      spread=180, speed=[.1, .4], turbulence=dict(strength=1.4, scale=2.2), size=[.09, .17], color=[.86, 1.0, .30], energy=2.4,
                      alpha=[[0, 0], [.1, 1], [.22, .05], [.38, 1], [.5, .05], [.68, 1], [.8, .05], [.92, .9], [1, 0]], near_fade=[.5, 1.8], view_range=45),
    "dawn_haze": dict(note="dawn: the crimson mist has turned to gold", texture="fx_mist", frames=[2, 2], blend="mix", amount=5, lifetime=18, shape="points",
                      offset=[0, .6, 0], direction=[1, 0, .2], spread=30, speed=[.04, .16], size=[5.0, 8.0], spin=[-1.5, 1.5], color=[1.0, .74, .50],
                      alpha=[[0, 0], [.3, .13], [.7, .13], [1, 0]], near_fade=[1.5, 7.0], view_range=70),
    # ---- cursed beasts (parents: the beast; amount follows the curse)
    "beast_smoke": dict(note="dark smoke off the back of a cursed beast", texture="fx_smoke", frames=[2, 2], blend="mix", amount=14, lifetime=1.9, shape="box",
                        box=[.16, .16, .45], direction=[0, 1, 0], spread=25, speed=[.12, .35], gravity=[0, .18, 0], size=[.45, .85], size_curve=[[0, .45], [1, 1.25]],
                        spin=[-30, 30], color=[.42, .08, .16], alpha=[[0, 0], [.2, .50], [1, 0]], near_fade=[.3, 1.0], view_range=45),
    "beast_sparks": dict(note="red sparks in that smoke", texture="fx_glow", blend="add", amount=7, lifetime=1.4, shape="box", box=[.18, .2, .45], direction=[0, 1, 0],
                         spread=35, speed=[.25, .7], turbulence=dict(strength=.8, scale=1.2), size=[.025, .06], color=[1.0, .14, .08], energy=3.0, alpha=TWINKLE, near_fade=[.5, 1.8], view_range=35),
    "curse_lift": dict(note="one shot: the curse leaves a beast (a kill or the dawn)", texture="fx_smoke", frames=[2, 2], blend="add", amount=22, lifetime=1.6, one_shot=True,
                       explosiveness=.85, shape="sphere", radius=.35, direction=[0, 1, 0], spread=60, speed=[.5, 1.5], damping=[.6, 1.0], size=[.35, .7],
                       size_curve=[[0, .4], [1, 1.3]], spin=[-40, 40], color=[1.0, .20, .22], color_end=[.55, .75, 1.0], energy=1.0, alpha=[[0, 0], [.08, .6], [1, 0]]),
    "trophy_glow": dict(note="a dropped trophy or the lost cache, glows until it is picked up; the colour comes from loot.json", texture="fx_glow", blend="add", amount=16, lifetime=1.8, shape="ring",
                        radius=.22, inner=.05, height=.05, direction=[0, 1, 0], spread=8, speed=[.35, .75], size=[.07, .17], color=[1.0, .75, .4], energy=3.0, alpha=INOUT, view_range=40),
    # ---- fire
    "torch_sparks": dict(texture="fx_glow", blend="add", amount=5, lifetime=1.1, shape="sphere", radius=.06, direction=[0, 1, 0], spread=16, speed=[.5, 1.1],
                         turbulence=dict(strength=.7, scale=.8), size=[.014, .03], color=[1.0, .55, .16], energy=3.0, alpha=TWINKLE, view_range=18),
    "torch_smoke": dict(texture="fx_smoke", frames=[2, 2], blend="mix", amount=5, lifetime=2.2, shape="sphere", radius=.05, direction=[0, 1, 0], spread=8, speed=[.35, .6],
                        size=[.16, .28], size_curve=[[0, .4], [1, 1.6]], spin=[-25, 25], color=[.10, .085, .09], alpha=[[0, 0], [.25, .30], [1, 0]], view_range=18),
    "fire_sparks": dict(note="hearths, braziers and the fire under the cauldron", texture="fx_streak", blend="add", align="velocity", amount=12, lifetime=1.5, shape="sphere",
                        radius=.25, direction=[0, 1, 0], spread=22, speed=[.7, 1.7], turbulence=dict(strength=1.1, scale=.9), size=[.03, .055], stretch=2.2,
                        color=[1.0, .50, .13], energy=3.2, alpha=[[0, 0], [.1, 1], [.6, .8], [1, 0]], view_range=30),
    "halo": dict(note="soft glow round a flame, one card, no particles", type="halo", texture="fx_halo", size=[1.0, 1.0], color=WARM, energy=.34, view_range=40),
    # ---- castle
    "beam_dust": dict(note="dust in a moonbeam", texture="fx_glow", blend="add", amount=16, lifetime=11, shape="box", box=[.6, 1.4, 1.5], direction=[0, -1, 0], spread=60,
                      speed=[.02, .09], turbulence=dict(strength=.18, scale=2.5), size=[.016, .036], color=SILVER, energy=1.7, alpha=TWINKLE, near_fade=[.5, 1.8], view_range=26),
    "brew_steam": dict(note="blue steam over the cauldron", texture="fx_smoke", frames=[2, 2], blend="add", amount=18, lifetime=3.6, shape="ring", radius=.55, inner=.0,
                       height=.05, direction=[0, 1, 0], spread=10, speed=[.32, .62], turbulence=dict(strength=.35, scale=1.6), size=[.55, .95],
                       size_curve=[[0, .5], [1, 1.5]], spin=[-18, 18], color=[.30, .56, 1.0], energy=.55, alpha=[[0, 0], [.18, .34], [.55, .18], [1, 0]], view_range=40),
    "brew_bubbles": dict(note="bubbles that rise, swell and pop on the brew", texture="fx_bubble", blend="add", amount=14, lifetime=1.2, shape="ring", radius=.56, inner=.0,
                         height=.01, direction=[0, 1, 0], spread=5, speed=[.02, .09], size=[.10, .22], size_curve=[[0, .15], [.85, 1], [1, 1.35]],
                         color=[.45, .85, 1.0], energy=1.5, alpha=[[0, .2], [.3, .9], [.9, .9], [1, 0]], view_range=20),
    "brew_sparks": dict(note="silver-blue essence sparks above the brew", texture="fx_glow", blend="add", amount=10, lifetime=2.4, shape="ring", radius=.5, inner=.0, height=.05,
                        direction=[0, 1, 0], spread=14, speed=[.3, .8], turbulence=dict(strength=.6, scale=1.2), size=[.03, .065], color=BREW, energy=2.6, alpha=TWINKLE, near_fade=[.5, 1.8], view_range=30),
    "brew_glow": dict(note="light of the essence on its surface", type="halo", texture="fx_halo", size=[2.5, 1.5], color=[.16, .50, 1.0], energy=.55, view_range=60),
    "rune_motes": dict(note="small glyphs rising from runes: anvil, lectern, rune bench, door seals", texture="fx_rune", frames=[4, 2], blend="add", amount=5, lifetime=3.2,
                       shape="box", box=[.35, .08, .2], direction=[0, 1, 0], spread=10, speed=[.10, .24], size=[.07, .12], color=[.40, .80, 1.0], energy=1.8, alpha=INOUT, view_range=16),
    "seal_motes": dict(note="glyphs of a locked door", texture="fx_rune", frames=[4, 2], blend="add", amount=7, lifetime=3.0, shape="ring", radius=.72, inner=.6, height=.02,
                       axis=[0, 0, 1], direction=[0, 1, 0], spread=20, speed=[.04, .14], size=[.08, .13], color=[.45, .72, 1.0], energy=1.7, alpha=INOUT, view_range=20),
    "fire_spores": dict(note="glowing pollen of the fire flower", texture="fx_glow", blend="add", amount=8, lifetime=3.4, shape="sphere", radius=.3, direction=[0, 1, 0], spread=35,
                        speed=[.10, .32], turbulence=dict(strength=.5, scale=1.2), size=[.025, .055], color=[1.0, .42, .10], energy=2.8, alpha=TWINKLE, near_fade=[.5, 1.8], view_range=18),
    "pod_spores": dict(note="violet spores of the burst pod", texture="fx_glow", blend="add", amount=8, lifetime=4.0, shape="sphere", radius=.35, direction=[0, 1, 0], spread=60,
                       speed=[.06, .22], turbulence=dict(strength=.6, scale=1.4), size=[.025, .055], color=[.72, .30, 1.0], energy=2.6, alpha=TWINKLE, near_fade=[.5, 1.8], view_range=18),
    "fountain_fall": dict(note="water falling from a basin of the fountain", texture="fx_streak", blend="add", align="velocity", amount=150, lifetime=.5, shape="ring", radius=.5,
                          inner=.47, height=.01, direction=[0, 1, 0], spread=20, speed=[.05, .3], radial=[.6, 1.0], gravity=[0, -6.5, 0], size=[.022, .036], stretch=3.4, color=[.60, .76, 1.0],
                          energy=.6, alpha=[[0, .4], [.2, .8], [.85, .7], [1, 0]], view_range=25),
    "fountain_splash": dict(note="rings on the water of the fountain", texture="fx_ring", blend="add", align="ground", amount=10, lifetime=1.1, shape="ring", radius=.85, inner=.6,
                            height=.01, direction=[0, 1, 0], spread=0, speed=[0, 0], size=[.28, .45], size_curve=[[0, .15], [1, 1]], color=[.45, .62, 1.0], energy=.5,
                            alpha=[[0, .7], [1, 0]], view_range=18),
    # ---- one shots of the stations and of light
    "brew_done": dict(note="one shot: essence is ready", texture="fx_glow", blend="add", amount=46, lifetime=1.5, one_shot=True, explosiveness=.9, shape="ring", radius=.5, inner=.1,
                      height=.05, direction=[0, 1, 0], spread=28, speed=[1.2, 3.0], gravity=[0, -1.4, 0], damping=[.4, .9], size=[.05, .12], color=BREW, energy=3.2, alpha=TWINKLE),
    "anvil_strike": dict(note="one shot: a blow of the hammer", texture="fx_streak", blend="add", align="velocity", amount=34, lifetime=.75, one_shot=True, explosiveness=.95,
                         shape="sphere", radius=.06, direction=[0, 1, 0], spread=72, speed=[1.6, 4.2], gravity=[0, -7.0, 0], size=[.022, .04], stretch=4.0, color=[.55, .85, 1.0],
                         energy=3.6, alpha=[[0, 1], [.6, .9], [1, 0]]),
    "anvil_runes": dict(note="one shot: runes fly up with the blow", texture="fx_rune", frames=[4, 2], blend="add", amount=9, lifetime=1.3, one_shot=True, explosiveness=.85, shape="box",
                        box=[.35, .05, .15], direction=[0, 1, 0], spread=30, speed=[.5, 1.3], damping=[.5, .9], size=[.10, .18], color=[.45, .85, 1.0], energy=2.6, alpha=INOUT),
    "harvest": dict(note="one shot: a flower or a pod is picked", texture="fx_glow", blend="add", amount=30, lifetime=1.2, one_shot=True, explosiveness=.9, shape="sphere", radius=.30,
                    direction=[0, 1, 0], spread=60, speed=[.4, 1.4], damping=[.5, 1.0], size=[.07, .17], color=[1.0, .5, .2], energy=3.0, alpha=TWINKLE),
    "ignite": dict(note="one shot: a lamp catches fire", texture="fx_glow", blend="add", amount=18, lifetime=.9, one_shot=True, explosiveness=.95, shape="sphere", radius=.08,
                   direction=[0, 1, 0], spread=55, speed=[.5, 1.6], gravity=[0, -1.0, 0], size=[.03, .07], color=[1.0, .66, .26], energy=3.2, alpha=[[0, 1], [.5, .8], [1, 0]]),
    "room_lights_up": dict(note="the sweep: lamps catch one after another by their distance from the lit one, a warm ring runs over the floor, the ambient light warms up. "
                                "Effects.light_sweep(level, groups, to_preset)", type="sweep", texture="fx_ring", speed=7.0, radius=15.0, ring=[1.0, .62, .26], ring_energy=.5, wave_energy=2.4,
                           overshoot=1.7, settle=.7, ambient_time=2.2, spark="ignite"),
}
# Effects that belong to a prop wherever it stands. `node` = a point of the glTF, `at` = metres in its axes, lit = goes out with the lamp,
# lamp = only where the instance really has its light (not `no_light`).
ATTACH = [
    dict(asset="wall_torch", kind="torch_sparks", at=[0, .72, .27], lit=True, lamp=True), dict(asset="wall_torch", kind="torch_smoke", at=[0, .80, .27], lit=True, lamp=True),
    dict(asset="wall_torch_angled", kind="torch_sparks", at=[0, .62, .62], lit=True, lamp=True), dict(asset="wall_torch_angled", kind="torch_smoke", at=[0, .72, .62], lit=True, lamp=True),
    dict(asset="brazier", kind="fire_sparks", at=[0, 1.25, 0], lit=True), dict(asset="brazier", kind="halo", at=[0, 1.4, 0], size=2.6, lit=True),
    dict(asset="fireplace", kind="fire_sparks", at=[0, .55, .35], amount=.7, lit=True), dict(asset="fireplace", kind="halo", at=[0, .62, .75], size=1.9, lit=True),
    dict(asset="fireplace_grand", kind="fire_sparks", at=[0, .95, .45], amount=1.2, lit=True), dict(asset="fireplace_grand", kind="halo", at=[0, 1.1, 1.0], size=3.2, lit=True),
    dict(asset="wall_torch", kind="halo", at=[0, .52, .3], size=1.5, lit=True), dict(asset="wall_torch_angled", kind="halo", at=[0, .46, .66], size=1.5, lit=True),
    dict(asset="candelabrum", kind="halo", at=[0, 1.74, 0], size=1.35, lit=True), dict(asset="candle_trio", kind="halo", at=[0, .43, 0], size=.95, lit=True),
    dict(asset="candles_melted", kind="halo", at=[0, .40, 0], size=.75, lit=True), dict(asset="wall_sconce", kind="halo", at=[0, .36, .26], size=1.0, lit=True),
    dict(asset="desk", kind="halo", at=[-.34, 1.36, -.12], size=.8, lit=True), dict(asset="chandelier", kind="halo", at=[0, -1.15, 0], size=1.35, lit=True),
    dict(asset="lantern_hanging", kind="halo", at=[0, -.6, 0], size=1.5, lit=True), dict(asset="lantern_post", kind="halo", at=[0, 1.95, 0], size=1.9, lit=True),
    dict(asset="lantern_pillar", kind="halo", at=[0, .55, 0], size=1.6, lit=True),
    dict(asset="wall_window_4x4", kind="beam_dust", at=[0, 1.5, 1.7]), dict(asset="wall_window_tall_4x8", kind="beam_dust", at=[0, 2.6, 2.9], box=[1.1, 2.4, 2.4], amount=1.8),
    dict(asset="wall_window_small_cellar_4x4", kind="beam_dust", at=[0, 1.6, 1.8]), dict(asset="wall_r9_window", kind="beam_dust", at=[0, 1.4, 1.6]),
    dict(asset="rune_seal", kind="seal_motes", at=[0, 1.5, .3]),
    dict(asset="fire_plant", kind="fire_spores", at=[0, .8, 0]), dict(asset="burst_pod", kind="pod_spores", at=[0, .85, 0]),
]


def effects():
    write(os.path.join(DATA, "effects.json"), dict(
        format=1, note="Generated by blender/scripts/build_population.py. sRGB colours, metres, seconds. scripts/effects.gd reads it.",
        flicker=dict(note="LIGHT_D_* of the class fire: energy * (1 + depth * noise)", depth=.22, speed=7.0), kinds=KINDS, attach=ATTACH), rows=("kinds", "attach"))


# ================================================================ behaviours
BEHAVIOURS = {
    # Felix
    "sit": dict(clips=["sit", "sit_idle"], look_at_hero=6.0, note="turns the head / body towards her inside this distance"),
    "idle": dict(clips=["idle"], extra=["stretch"], extra_every=[14, 30], look_at_hero=6.0),
    "lie": dict(clips=["lie_down", "lie"], look_at_hero=0),
    "walk_loop": dict(clips=["walk"], speed=.55, pause=[2, 6], pause_clip="idle", pause_chance=.5, note="along `path`, closed; speed_scale = speed / walk_speed"),
    "follow": dict(clips=["walk"], start=4.0, stop=1.6, leash=9.0, speed=1.0, then="sit",
                   note="walks after Selena while she is between stop and leash (metres from the post), then goes back; never through a door"),
    # beasts at night; `sense` factors are on sight_m of creatures.json, speeds are factors on run_speed / walk_speed
    "skittish": dict(notice=.8, wander_pause=[2, 7], flee_at=.55, flee_speed=1.0, calm_after=8, calm_distance=16, cornered=dict(distance=2.0, blocked_for=1.2, attacks=1, then="flee"),
                     alarm=dict(radius=9, kinds=["hare", "squirrel", "hedgehog"]), note="flees to the farthest of `flee_to`; bites once when cornered"),
    "curl_up": dict(notice=.7, wander_pause=[3, 9], curl_at=3.0, curl_clip="idle", flee_at=.45, flee_speed=1.6, cornered=dict(distance=1.3, blocked_for=2.0, attacks=1, then="flee"),
                    note="too slow to run: freezes when she comes near, rears up and bites when touched, which is the moment its belly is open"),
    "circle_lunge": dict(notice=1.0, wander_pause=[3, 8], alert=.8, circle_radius=[4.5, 6.5], circle_speed=.55, circle_time=[1.6, 3.4], lunge_from=5.5, lunge_speed=1.15, retreat=3.0,
                         max_attackers=1, howl=dict(chance=.35, calls="pack"), give_up=26, note="the pack circles, one lunges at a time, then steps back"),
    "hit_and_run": dict(notice=1.0, wander_pause=[2, 6], alert=.9, circle_radius=[5.0, 8.0], circle_speed=.75, circle_time=[1.0, 2.4], lunge_from=6.0, lunge_speed=1.2, retreat=6.0,
                        max_attackers=1, give_up=22, note="the fox: like the wolves, but alone, faster and farther away"),
    "charge": dict(notice=.9, wander_pause=[4, 10], windup=.9, windup_clip="idle", charge_from=[5, 13], charge_clip="charge", charge_speed=1.35, overrun=5.0, turn_deg_s=35, stun_on_tree=2.0,
                   stun_clip="hurt", rest=1.6, give_up=24, note="scrapes the ground, runs in a straight line and hardly turns; a trunk stuns it"),
    "heavy": dict(notice=1.0, wander_pause=[5, 12], roar=dict(on="notice", every=14, clip="roar"), chase_speed=.8, swipe_from=2.4, swipes=[1, 2], rest=1.8, weak_only_open=True,
                  give_up=30, note="the mini-boss of ring 1: slow, long pauses. One precise shot kills it too, but the chest is open only during weak_open of `roar` and `attack`"),
    # beasts of the rings 2 to 4 (scripts/wild.gd)
    "stag_charge": dict(notice=1.0, wander_pause=[4, 10], windup=1.0, windup_clip="roar", charge_from=[6, 18], charge_clip="charge", charge_speed=1.35, overrun=7.0, turn_deg_s=30, stun_on_tree=2.6,
                        stun_clip="hurt", rest=1.5, give_up=30, note="like the boar, faster and from farther away; antlers down is the warning"),
    "pounce": dict(notice=1.0, wander_pause=[3, 8], alert=.5, circle_radius=[5.0, 7.0], circle_speed=.7, circle_time=[1.2, 2.6], lunge_from=7.0, lunge_speed=1.1, retreat=5.0, max_attackers=1, give_up=26,
                   leap=dict(clip="pounce", **{"from": [3.0, 9.0]}, up=1.5, reach=1.5), ambush=9.0, note="the lynx: waits on high places, leaps from above or out of the circle"),
    "swoop": dict(notice=1.1, wander_pause=[3, 7], alert=.6, height=3.6, circle_radius=[6.0, 9.0], circle_time=[1.8, 3.4], dive=1.15, reach=1.7, down=1.5, screech=dict(every=11, radius=9.0, stun=1.1),
                  max_attackers=1, give_up=34, note="the owl: circles above, dives; in the dive and on the ground its breast is open"),
    "lurk": dict(notice=1.0, wander_pause=[4, 9], rise_at=7.5, chase_speed=.85, swipe_from=2.0, rest=1.3, give_up=20, sink_after=6.0, note="the drowned: lies under water, rises before the hero, wades after him"),
    "tongue": dict(notice=1.0, wander_pause=[3, 8], alert=.7, keep=[3.2, 6.0], tongue=dict(reach=6.0, every=4.2, pull=6.5, width=.55), leap=dict(clip="leap", **{"from": [2.0, 6.5]}, up=1.6, ring=3.0, every=6.0), rest=1.2,
                   give_up=22, note="the toad: pulls the hero with its tongue and falls on him"),
    "burrow": dict(notice=1.1, wander_pause=[4, 9], alert=.3, dig_speed=1.25, dig_time=[1.4, 3.0], stay=4.5, swipe_from=1.7, give_up=24, note="the crawler: a mound runs under the ground, then it bursts out under his feet"),
    "statue": dict(notice=.55, wake_at=6.5, chase_speed=.62, rush=1.25, swipe_from=2.3, swipes=[1, 2], rest=1.5, sweep=.45, give_up=26, weak_only_open=True, wander_pause=[9, 9],
                   note="the stone knight: a statue until someone comes near; only the visor, only after its blows"),
    "blink": dict(notice=1.1, wander_pause=[3, 7], alert=.6, chase_speed=.7, swipe_from=1.9, gone=[1.0, 1.9], behind=2.4, stay=5.0, rest=.9, give_up=28,
                  note="the shade: melts away, comes back behind the hero; it can be hit only while it is solid"),
    "boss": dict(notice=1.0, wander_pause=[9, 9], give_up=60, chase_speed=1.0, weak_only_open=True, note="bosses.json says the rest, scripts/boss.gd plays it"),
    # beasts at dawn
    "still": dict(clips=["idle"], notice=0, wander_pause=[9, 9], step_aside=0, note="at dawn: stone, asleep or gone (creatures.json, dawn)"),
    "peaceful": dict(clips=["idle", "eat", "walk"], notice=0, wander_pause=[4, 12], step_aside=1.5, note="clean animals: graze, walk between the points, look at her, never attack"),
}


# ================================================================ loot, crafting
TROPHIES = {
    "tuft": dict(name=dict(ru="Клок порченой шерсти", en="Cursed fur tuft"), color=[.62, .55, .70], rarity="common"),
    "fang": dict(name=dict(ru="Клык", en="Fang"), color=[.95, .90, .75], rarity="common"),
    "acorn": dict(name=dict(ru="Светящийся жёлудь", en="Glowing acorn"), color=[1.0, .66, .20], rarity="common"),
    "quill": dict(name=dict(ru="Огненная игла", en="Burning quill"), color=[1.0, .32, .22], rarity="common"),
    "bristle": dict(name=dict(ru="Кабанья щетина", en="Boar bristle"), color=[.72, .45, .28], rarity="uncommon"),
    "antler": dict(name=dict(ru="Осколок рога", en="Antler shard"), color=[.95, .80, .62], rarity="uncommon"),
    "feather": dict(name=dict(ru="Ночное перо", en="Night feather"), color=[.62, .66, 1.0], rarity="uncommon"),
    "algae": dict(name=dict(ru="Болотная тина", en="Bog weed"), color=[.35, .90, .55], rarity="uncommon"),
    "chitin": dict(name=dict(ru="Пластина хитина", en="Chitin plate"), color=[.55, .78, .72], rarity="uncommon"),
    "dust": dict(name=dict(ru="Каменная пыль", en="Stone dust"), color=[.80, .82, .92], rarity="rare"),
    "claw": dict(name=dict(ru="Медвежий коготь", en="Bear claw"), color=[.80, .78, .95], rarity="rare"),
    "crystal": dict(name=dict(ru="Багровый кристалл", en="Crimson crystal"), color=[1.0, .12, .18], rarity="rare"),
}
PLANTS = {
    "flower_fire": dict(name=dict(ru="Огнецвет", en="Fire flower"), color=[1.0, .45, .12]),
    "pod_burst": dict(name=dict(ru="Разрывной стручок", en="Burst pod"), color=[.72, .32, 1.0]),
}
ESSENCES = {
    "essence_moon": dict(name=dict(ru="Лунная эссенция", en="Moon essence"), color=[.55, .78, 1.0]),
    "essence_fire": dict(name=dict(ru="Огненная эссенция", en="Fire essence"), color=[1.0, .50, .16]),
    "essence_burst": dict(name=dict(ru="Разрывная эссенция", en="Burst essence"), color=[.76, .36, 1.0]),
    "essence_pierce": dict(name=dict(ru="Звёздная эссенция", en="Star essence"), color=[.35, 1.0, .86]),
}
AMMO = {
    "ammo_moon": dict(name=dict(ru="Лунный заряд", en="Moon charge"), essence="essence_moon", start=6, max=12, recharge=dict(where="outside", seconds=25, up_to=3), damage_weak=1, damage_body=.15),
    "ammo_fire": dict(name=dict(ru="Огненный заряд", en="Fire charge"), essence="essence_fire", start=0, max=8, unlocked_by="INT_station_fireflower", damage_weak=1, damage_body=.25,
                      burn=dict(per_second=.12, seconds=4)),
    "ammo_burst": dict(name=dict(ru="Разрывной заряд", en="Burst charge"), essence="essence_burst", start=0, max=6, unlocked_by="INT_station_burstpod", damage_weak=1, damage_body=.4,
                       area=dict(radius=3.0, damage=.6)),
    # pierce = metres it flies on behind the first wall, trunk or stone
    "ammo_pierce": dict(name=dict(ru="Пронзающий заряд", en="Piercing charge"), essence="essence_pierce", start=0, max=6, unlocked_by="INT_station_telescope", damage_weak=1, damage_body=.35, pierce=14.0),
}
# up to 3 of a kind in the bag; what they do is in assets/data/coop.json ("potions")
POTIONS = {
    "potion_heal": dict(name=dict(ru="Лечебное зелье", en="Healing potion"), color=[1.0, .22, .26], max=3),
    "potion_moon": dict(name=dict(ru="Лунное зелье", en="Moon potion"), color=[.55, .78, 1.0], max=3),
    "potion_stone": dict(name=dict(ru="Каменная кожа", en="Stone skin"), color=[.72, .66, .52], max=3),
    "potion_speed": dict(name=dict(ru="Зелье быстроты", en="Swiftness potion"), color=[.45, 1.0, .5], max=3),
    "potion_torch": dict(name=dict(ru="Зелье факела", en="Torch potion"), color=[1.0, .62, .18], max=3),
}
# real chance = chance + curse * (curse of the beast)
DROPS = {
    "hare": [dict(item="tuft", count=[1, 1], chance=1.0), dict(item="crystal", count=[1, 1], chance=0, curse=.06)],
    "squirrel": [dict(item="acorn", count=[1, 2], chance=1.0), dict(item="crystal", count=[1, 1], chance=0, curse=.06)],
    "hedgehog": [dict(item="quill", count=[1, 2], chance=1.0), dict(item="crystal", count=[1, 1], chance=0, curse=.06)],
    "fox": [dict(item="tuft", count=[1, 1], chance=1.0), dict(item="fang", count=[1, 1], chance=.5), dict(item="crystal", count=[1, 1], chance=0, curse=.15)],
    "wolf": [dict(item="fang", count=[1, 2], chance=1.0), dict(item="tuft", count=[1, 1], chance=.5), dict(item="crystal", count=[1, 1], chance=0, curse=.15)],
    "boar": [dict(item="bristle", count=[2, 3], chance=1.0), dict(item="fang", count=[1, 1], chance=.5), dict(item="crystal", count=[1, 1], chance=.1, curse=.3)],
    "stag": [dict(item="antler", count=[1, 2], chance=1.0), dict(item="tuft", count=[1, 1], chance=.6), dict(item="crystal", count=[1, 1], chance=.1, curse=.2)],
    "lynx": [dict(item="fang", count=[1, 2], chance=1.0), dict(item="tuft", count=[1, 2], chance=.7), dict(item="crystal", count=[1, 1], chance=0, curse=.25)],
    "owl": [dict(item="feather", count=[1, 2], chance=1.0), dict(item="crystal", count=[1, 1], chance=0, curse=.2)],
    "drowned": [dict(item="algae", count=[1, 2], chance=1.0), dict(item="crystal", count=[1, 1], chance=0, curse=.25)],
    "toad": [dict(item="algae", count=[1, 3], chance=1.0), dict(item="bristle", count=[1, 1], chance=.4), dict(item="crystal", count=[1, 1], chance=0, curse=.2)],
    "crawler": [dict(item="chitin", count=[1, 2], chance=1.0), dict(item="crystal", count=[1, 1], chance=.1, curse=.2)],
    "knight": [dict(item="dust", count=[1, 2], chance=1.0), dict(item="crystal", count=[1, 1], chance=.3, curse=.3)],
    "shade": [dict(item="dust", count=[1, 1], chance=.8), dict(item="crystal", count=[1, 1], chance=.2, curse=.4)],
    "leshy": [dict(item="antler", count=[3, 3], chance=1.0), dict(item="crystal", count=[4, 4], chance=1.0), dict(item="acorn", count=[4, 5], chance=1.0)],
    "mire": [dict(item="algae", count=[4, 5], chance=1.0), dict(item="crystal", count=[5, 5], chance=1.0)],
    "shooter": [dict(item="dust", count=[4, 4], chance=1.0), dict(item="crystal", count=[6, 6], chance=1.0)],
    "darkness": [dict(item="crystal", count=[8, 8], chance=1.0)],
    "bear": [dict(item="claw", count=[3, 3], chance=1.0), dict(item="crystal", count=[2, 2], chance=1.0), dict(item="tuft", count=[1, 2], chance=1.0)],
}
RECIPES = [
    dict(id="moon_tuft", station="cauldron", use=dict(tuft=2), make=dict(essence_moon=1)),
    dict(id="moon_fang", station="cauldron", use=dict(fang=1), make=dict(essence_moon=1)),
    dict(id="moon_claw", station="cauldron", use=dict(claw=3), make=dict(essence_moon=4)),
    dict(id="moon_crystal", station="cauldron", use=dict(crystal=1), make=dict(essence_moon=2)),
    dict(id="moon_antler", station="cauldron", use=dict(antler=1), make=dict(essence_moon=2)),
    dict(id="moon_feather", station="cauldron", use=dict(feather=1), make=dict(essence_moon=2)),
    dict(id="moon_dust", station="cauldron", use=dict(dust=1), make=dict(essence_moon=3)),
    dict(id="moon_plants", station="cauldron", use=dict(flower_fire=1, pod_burst=1), make=dict(essence_moon=1), needs="INT_station_burstpod", note="plants grow again: nobody stands before a seal for ever"),
    dict(id="moon_any", station="cauldron", use=dict(trophy_any=4), make=dict(essence_moon=1), note="any four trophies; keeps the player from getting stuck"),
    dict(id="fire_acorn", station="cauldron", use=dict(flower_fire=1, acorn=1), make=dict(essence_fire=1), needs="INT_station_fireflower"),
    dict(id="fire_bristle", station="cauldron", use=dict(flower_fire=1, bristle=2), make=dict(essence_fire=2), needs="INT_station_fireflower"),
    dict(id="burst_quill", station="cauldron", use=dict(pod_burst=1, quill=1), make=dict(essence_burst=1), needs="INT_station_burstpod"),
    dict(id="burst_crystal", station="cauldron", use=dict(pod_burst=1, crystal=1), make=dict(essence_burst=3), needs="INT_station_burstpod"),
    dict(id="fire_antler", station="cauldron", use=dict(flower_fire=1, antler=1), make=dict(essence_fire=3), needs="INT_station_fireflower"),
    dict(id="burst_chitin", station="cauldron", use=dict(pod_burst=1, chitin=1), make=dict(essence_burst=2), needs="INT_station_burstpod"),
    dict(id="pierce_feather", station="cauldron", use=dict(feather=1, quill=1), make=dict(essence_pierce=1), needs="INT_station_telescope"),
    dict(id="pierce_antler", station="cauldron", use=dict(antler=1, crystal=1), make=dict(essence_pierce=3), needs="INT_station_telescope"),
    dict(id="heal_algae", station="cauldron", use=dict(algae=1, tuft=1), make=dict(potion_heal=2)),
    dict(id="heal", station="cauldron", use=dict(essence_moon=1, tuft=1), make=dict(potion_heal=2)),
    dict(id="moon", station="cauldron", use=dict(essence_moon=1, acorn=1), make=dict(potion_moon=1)),
    dict(id="stone", station="cauldron", use=dict(essence_moon=1, bristle=1), make=dict(potion_stone=2)),
    dict(id="speed", station="cauldron", use=dict(pod_burst=1, fang=1), make=dict(potion_speed=2), needs="INT_station_burstpod"),
    dict(id="torch", station="cauldron", use=dict(flower_fire=1, acorn=1), make=dict(potion_torch=2), needs="INT_station_fireflower"),
    dict(id="charge_moon", station="anvil", use=dict(essence_moon=1), make=dict(ammo_moon=3)),
    dict(id="charge_fire", station="anvil", use=dict(essence_fire=1), make=dict(ammo_fire=2), needs="INT_station_fireflower"),
    dict(id="charge_burst", station="anvil", use=dict(essence_burst=1), make=dict(ammo_burst=2), needs="INT_station_burstpod"),
    dict(id="charge_pierce", station="anvil", use=dict(essence_pierce=1), make=dict(ammo_pierce=2), needs="INT_station_telescope"),
]
HARVEST = {"INT_station_fireflower": dict(item="flower_fire", count=2, regrow_s=240), "INT_station_burstpod": dict(item="pod_burst", count=2, regrow_s=300)}
STARLIGHT = dict(item="essence_pierce", count=2, regrow_s=300)       # the telescope: gathered in its panel, not at the prompt
# Leo's sword: the share of a life a cut takes, times what the body of a beast makes of it; `shell` for a light cut on a curled hedgehog
SWORD = dict(damage=dict(light=.34, heavy=.7, lunge=.55), body=dict(hare=2.0, squirrel=2.0, hedgehog=1.6, fox=1.25, wolf=1.0, boar=.8, bear=.4, stag=.8, lynx=1.1, owl=1.3, drowned=.9, toad=.8, crawler=.7, knight=.5, shade=1.1, leshy=1, mire=1, shooter=1, darkness=1), shell=.2)
UPGRADES = [
    dict(id="moon_reservoir", station="runebench", levels=[dict(cost=dict(essence_moon=4, crystal=1), effect=dict(ammo_moon_max=15, ammo_moon_recharge_up_to=4)),
                                                           dict(cost=dict(essence_moon=6, crystal=2), effect=dict(ammo_moon_max=18, ammo_moon_recharge_up_to=5))],
         name=dict(ru="Лунный резервуар", en="Moon reservoir")),
    dict(id="steady_rune", station="runebench", levels=[dict(cost=dict(essence_moon=3, claw=3), effect=dict(aim_time_scale=.25))], name=dict(ru="Руна твёрдой руки", en="Steady hand rune")),
    dict(id="moon_blade", station="swordbench", levels=[dict(cost=dict(essence_moon=3, claw=2), effect=dict(sword_damage=1.2)), dict(cost=dict(antler=3, crystal=3), effect=dict(sword_damage=1.4)),
                                                        dict(cost=dict(dust=4, crystal=4), effect=dict(sword_damage=1.6))], name=dict(ru="Лунный клинок", en="Moon blade")),
    dict(id="light_grip", station="swordbench", levels=[dict(cost=dict(essence_moon=2, fang=4), effect=dict(stamina_cost=.85)), dict(cost=dict(feather=3, crystal=2), effect=dict(stamina_cost=.7))],
         name=dict(ru="Лёгкая рукоять", en="Light grip")),
    dict(id="runed_barrel", station="swordbench", levels=[dict(cost=dict(essence_moon=4, bristle=3), effect=dict(body_damage=1.3)), dict(cost=dict(chitin=3, crystal=3), effect=dict(body_damage=1.6))],
         name=dict(ru="Рунный ствол", en="Runed barrel")),
    dict(id="sturdy_jacket", station="jackets", levels=[dict(cost=dict(tuft=6, bristle=3), effect=dict(health_max=120)), dict(cost=dict(antler=2, tuft=6), effect=dict(health_max=140)),
                                                        dict(cost=dict(chitin=4, crystal=3), effect=dict(health_max=160))], name=dict(ru="Крепкая куртка", en="Sturdy jacket")),
    dict(id="potion_belt", station="potiontable", levels=[dict(cost=dict(essence_moon=3, tuft=4), effect=dict(potion_more=1)), dict(cost=dict(algae=4, crystal=2), effect=dict(potion_more=2))],
         name=dict(ru="Пояс зельевара", en="Potion belt")),
]


def loot():
    doors = {d["name"]: d["cost"] for l in LAYOUT.values() for d in l["doors"] if d.get("cost")}
    d = dict(format=1, note="Generated by blender/scripts/build_population.py. trophy_any in a price = any trophies, taken from the most common first.",
             trophies=TROPHIES, plants=PLANTS, essences=ESSENCES, ammo=AMMO, potions=POTIONS, drops=DROPS, recipes=RECIPES, harvest=HARVEST, starlight=STARLIGHT, sword=SWORD, upgrades=UPGRADES, doors=doors,
             death=dict(lose="everything collected on this trip", keep=["essence_*", "ammo_*"], cache_fx="trophy_glow", cache_color=[1.0, .30, .25], fallback="MARK_trophy_cache"))
    known = {**TROPHIES, **PLANTS, **ESSENCES, **AMMO, **POTIONS, "trophy_any": 1}
    for k in [i["item"] for v in DROPS.values() for i in v] + [a for r in RECIPES for a in (*r["use"], *r["make"])] + [a for c in doors.values() for a in c]:
        assert k in known, k
    assert set(DROPS) == set(CREATURES) | set(BOSSES)
    for t in TROPHIES:
        assert any(i["item"] == t for v in DROPS.values() for i in v) and any(t in r["use"] for r in RECIPES), "useless trophy " + t
    write(os.path.join(DATA, "loot.json"), d, rows=("trophies", "plants", "essences", "ammo", "potions", "drops", "recipes", "harvest", "upgrades"))
    economy({k: v for k, v in doors.items() if k in ("INT_door_greenhouse", "INT_door_library")})


def economy(doors, runs=2000):
    """How many trips until the rooms open. A trip: 60 % of the shots kill, small beasts first, the player keeps six charges back for the next trip."""
    rng = random.Random(1)
    order = [(z["who"], z["curse"]) for z in OUTSIDE_ZONES for _ in range(z["count"])]
    got = {"INT_door_greenhouse": [], "INT_door_library": [], "bear": []}
    for _ in range(runs):
        inv, ammo, open_, bear = {}, AMMO["ammo_moon"]["start"], set(), None
        for trip in range(1, 40):
            shots = ammo + rng.randint(3, 6)                  # plus what the moon gives back on the way
            alive = list(order)
            depth = min(len(alive), 6 + 3 * trip)             # the first trips stay near the gate
            while shots > 0 and depth > 0:
                shots -= 1
                if rng.random() < .6:
                    k, c = alive.pop(rng.randrange(depth))
                    depth -= 1
                    if k == "bear":
                        bear = bear or trip
                    for i in DROPS[k]:
                        if rng.random() < i["chance"] + i.get("curse", 0) * c:
                            inv[i["item"]] = inv.get(i["item"], 0) + rng.randint(*i["count"])
            ammo = min(shots, 12)
            moon = inv.pop("essence_moon", 0) + inv.pop("fang", 0) + inv.get("tuft", 0) // 2 + inv.pop("crystal", 0) * 2 + inv.get("claw", 0) // 3 * 4
            inv["tuft"], inv["claw"] = inv.get("tuft", 0) % 2, inv.get("claw", 0) % 3
            while ammo < 6 and moon > 0:
                ammo, moon = ammo + 3, moon - 1
            for n, c in doors.items():
                rest = sum(inv.get(t, 0) for t in TROPHIES)
                if n not in open_ and moon >= c["essence_moon"] and rest >= c.get("trophy_any", 0):
                    moon -= c["essence_moon"]
                    need = c.get("trophy_any", 0)
                    for t in TROPHIES:
                        k = min(need, inv.get(t, 0))
                        inv[t], need = inv.get(t, 0) - k, need - k
                    open_.add(n)
                    got[n].append(trip)
                elif n not in open_:
                    break
            while ammo < 12 and moon > 0 and len(open_) == len(doors):
                ammo, moon = ammo + 3, moon - 1
            inv["essence_moon"] = moon
            if len(open_) == len(doors) and bear:
                break
        if bear:
            got["bear"].append(bear)
    for k, v in got.items():
        v.sort()
        print("ECONOMY %-20s trip %d (10 %% by %d, 90 %% by %d), reached in %.0f %% of the runs" % (k, v[len(v) // 2], v[len(v) // 10], v[len(v) * 9 // 10], 100 * len(v) / runs))


# ================================================================ population
def marker(level, name):
    return next(m for m in LAYOUT[level]["markers"] + LAYOUT[level]["stations"] if m["name"] == name)


class Pop:
    def __init__(self, id):
        self.id = id
        self.d = dict(level=id, format=1, note="Generated by blender/scripts/build_population.py. Godot coordinates, metres, yaw in degrees around +Y. See README.md.",
                      actors=[], fx=[], triggers=[], cameras=[])

    def felix(self, name, at, behaviour, trigger, preview=None, **kw):
        """at = marker name, or [x, y, z, yaw]"""
        if isinstance(at, str):
            m = marker(self.id, at)
            kw = dict(marker=at, **kw)
            at = m["pos"] + [m["yaw"]]
        a = dict(name=name, who="felix", pos=r3(*at[:3]), yaw=at[3], behaviour=behaviour, trigger=trigger, clip=BEHAVIOURS[behaviour]["clips"][-1], **kw)
        if preview:
            a["preview"] = preview
        self.d["actors"].append(a)

    def fx(self, name, kind, pos, amount=1.0, **kw):
        assert kind in KINDS, kind
        self.d["fx"].append(dict(name="FX_" + name, kind=kind, pos=r3(*pos), **(dict(amount=amount) if amount != 1.0 else {}), **kw))

    def trigger(self, on, kind, pos, **kw):
        assert kind in KINDS, kind
        self.d["triggers"].append(dict(on=on, kind=kind, pos=r3(*pos), **kw))

    def cam(self, name, pos, target, fov, **kw):
        self.d["cameras"].append(dict(name=name, pos=pos, target=target, fov=fov, **kw))

    def save(self, **kw):
        self.d.update(kw)
        lay = LAYOUT[self.id]
        for g in lay["lights"]:
            self.trigger("light:" + g["name"], "room_lights_up", g["pos"], group=g["name"])
        write(os.path.join(LEVELS, self.id + "_population.json"), self.d, rows=("actors", "zones", "fx", "triggers", "cameras"))
        z = self.d.get("zones", [])
        print("POPULATION %-10s %2d Felix posts, %2d beast zones with %2d beasts, %3d effects, %2d triggers" % (
            self.id, len(self.d["actors"]), len(z), sum(len(a["members"]) for a in z), len(self.d["fx"]), len(self.d["triggers"])))


IN = ["night", "dark_room", "lit_room"]


def hall():
    P = Pop("hall")
    loop = [[2.2, 0, 5.2], [3.4, 0, 6.6], [1.0, 0, 8.0], [-3.6, 0, 6.2], [-5.0, 0, 3.2], [-5.6, 0, 0], [-3.6, 0, -2.4], [0, 0, -1.6], [3.0, 0, 1.4]]
    P.felix("FELIX_hall_loop", "MARK_felix_hall", "walk_loop", dict(on="enter", weight=3), preview=IN, path=loop)
    P.felix("FELIX_hall_follow", "MARK_felix_hall", "follow", dict(on="enter", weight=2), area=dict(min=[-9, -.5, -8], max=[9, 1, 13]),
            note="a few metres after her, on the ground floor only")
    P.felix("FELIX_hall_fire", [-6.35, 0, 0, 270], "sit", dict(on="enter", weight=2, needs="lit:base"), note="on the rug before the fire")
    P.cam("felix", [4.6, 1.1, 8.6], [1.6, .3, 4.6], 50, presets=["night"])
    P.save(felix=dict(first="FELIX_hall_loop"))


def bedroom():
    P = Pop("bedroom")
    P.felix("FELIX_bed", "MARK_felix_bed", "lie", dict(on="enter"), preview=IN, lines="bedroom")
    P.felix("FELIX_bedside", "MARK_felix_bedside", "sit", dict(on="wake_after_death"), lines="again")
    P.fx("crystal", "brew_sparks", [2.6, 2.95, 1.9], amount=.4, scale=.5, color=[1.0, .2, .25])
    P.cam("felix", [-.2, 1.75, .3], [-2.2, 1.0, -1.7], 55, presets=["night"])
    P.save(felix=dict(first="FELIX_bed"))


def forge():
    P = Pop("forge")
    P.felix("FELIX_stairs", "MARK_felix_forge", "sit", dict(on="enter"), preview=IN, lines="forge")
    c = marker("forge", "INT_station_cauldron")["fx"]
    a = marker("forge", "INT_station_anvil")["fx"]
    top = [c[0], c[1] - .06, c[2]]
    P.fx("brew_glow", "brew_glow", [c[0], c[1] + .12, c[2]])
    P.fx("brew_steam", "brew_steam", [c[0], c[1], c[2]])
    P.fx("brew_bubbles", "brew_bubbles", top)
    P.fx("brew_sparks", "brew_sparks", [c[0], c[1], c[2]])
    P.fx("cauldron_fire", "fire_sparks", [c[0], .42, c[2] + .55], box=[.8, .05, .2])
    P.fx("anvil_runes", "rune_motes", [a[0], a[1] - .1, a[2]], yaw=-28)
    P.trigger("station:INT_station_cauldron", "brew_done", c, clip="cast")
    P.trigger("station:INT_station_anvil", "anvil_strike", a, times=3, every=.55, clip="cast")
    P.trigger("station:INT_station_anvil", "anvil_runes", a)
    P.cam("felix", [4.9, 1.7, -4.4], [7.0, 2.2, -10.7], 42, presets=["night"])
    P.cam("cauldron", [1.6, 2.35, 1.0], [0, 1.45, -1.7], 55, presets=["night", "dark_room"])
    P.cam("anvil", [2.0, 1.6, 4.9], [3.0, .9, 2.7], 50, presets=["night"])
    P.save(felix=dict(first="FELIX_stairs"))


def greenhouse():
    P = Pop("greenhouse")
    loop = [[1.6, 0, 1.4], [-1.6, 0, 1.6], [-2.4, 0, -.9], [-1.5, 0, -3.2], [1.2, 0, -4.3], [3.1, 0, -2.6], [3.0, 0, 0]]
    P.felix("FELIX_greenhouse", "MARK_felix_greenhouse", "sit", dict(on="enter", weight=2), preview=IN, lines="greenhouse")
    P.felix("FELIX_greenhouse_loop", "MARK_felix_greenhouse", "walk_loop", dict(on="enter", weight=1), path=loop, note="round the fountain")
    f = [1.0, 0, -1.7]
    k = 1.15                                                   # scale of the fountain in the layout
    for n, (y, r, t, am) in enumerate(((2.62, .10, .32, .4), (2.06, .39, .40, .7), (1.40, .53, .47, 1.0))):
        P.fx("fountain_%d" % (n + 1), "fountain_fall", [f[0], y * k, f[2]], amount=am, radius=round(r * k, 3), inner=round(r * k * .9, 3), lifetime=t)
    P.fx("fountain_rings", "fountain_splash", [f[0], .60 * k, f[2]])
    P.fx("motes", "moon_motes", [0, 3.0, -1.0], box=[5, 2.5, 5], amount=1.4)
    for kind, col in (("fireflower", [1.0, .45, .12]), ("burstpod", [.72, .32, 1.0])):
        P.trigger("station:INT_station_" + kind, "harvest", marker("greenhouse", "INT_station_" + kind)["fx"], color=col)
    P.cam("fountain", [-1.6, 1.8, 1.6], [1.0, 1.2, -1.7], 55, presets=["lit_room"])
    P.save(felix=dict(first="FELIX_greenhouse"))


def library():
    P = Pop("library")
    P.felix("FELIX_books", "MARK_felix_library", "lie", dict(on="enter"), preview=IN, lines="lore")
    l, b = marker("library", "INT_station_lectern"), marker("library", "INT_station_runebench")
    P.fx("lectern", "rune_motes", [l["fx"][0], l["fx"][1] - .1, l["fx"][2]], yaw=-12)
    P.fx("runebench", "rune_motes", [b["fx"][0], b["fx"][1] - .12, b["fx"][2]], yaw=-14, box=[.7, .05, .35])
    P.trigger("station:INT_station_lectern", "anvil_runes", l["fx"])
    P.trigger("station:INT_station_runebench", "anvil_strike", b["fx"])
    P.trigger("station:INT_station_runebench", "anvil_runes", b["fx"])
    P.cam("felix", [.9, 1.5, -1.4], [-.2, .95, -3.4], 45, presets=["night"])
    P.cam("lectern", [.9, 1.75, -.7], [1.75, 1.35, -2.5], 50, presets=["dark_room"])
    P.save(felix=dict(first="FELIX_books"))


# ---------------------------------------------------------------- outside
def gy(x, z):
    return float(S.ground(x, -z))


TRUNKS = []
for i in LAYOUT["outside"]["instances"]:
    if i["lib"] == "props" and not i["asset"].startswith(("fern", "ivy", "banner", "wall_", "candles", "gargoyle")):
        s_ = i.get("scale", 1.0)
        TRUNKS.append((i["pos"][0], i["pos"][2], {"tree": 1.4 if "oak" in i["asset"] else .75, "rock": 1.1, "clif": 1.6, "log": 1.7, "bush": .5}.get(i["asset"][:4].rstrip("_"), .4) * s_))
TR = np.array(TRUNKS)


def free(x, z, r):
    return bool(np.all(np.hypot(TR[:, 0] - x, TR[:, 1] - z) > r + TR[:, 2])) and abs(x) < 49.5 and 28.5 < z < 94 and gy(x, z) > -2.2


def clear_line(a, b, r):
    n = max(2, int(math.hypot(b[0] - a[0], b[1] - a[1]) / .4))
    return all(free(a[0] + (b[0] - a[0]) * t / n, a[1] + (b[1] - a[1]) * t / n, r) for t in range(n + 1))


BODY = dict(hare=.3, squirrel=.25, hedgehog=.25, fox=.45, wolf=.55, boar=.6, bear=.85)
NIGHT = dict(hare="skittish", squirrel="skittish", hedgehog="curl_up", fox="hit_and_run", wolf="circle_lunge", boar="charge", bear="heavy")
RESPAWN = dict(near=4, mid=7, far=12)
OUTSIDE_ZONES = []


def zones():
    rng = random.Random(11)
    for m in LAYOUT["outside"]["markers"]:
        if "kind" not in m:
            continue
        k, r, (cx, _, cz) = m["kind"], BODY[m["kind"]], m["pos"]
        members, wander, flee = [], [], []
        for _ in range(4000):                      # standing places, apart from each other
            if len(members) == m["count"]:
                break
            a, q = rng.uniform(0, 2 * math.pi), rng.uniform(0, 1) * min(3.6, m["radius"] * .5) if members else 0.0
            x, z = cx + q * math.cos(a), cz + q * math.sin(a)
            if free(x, z, r) and all(math.hypot(x - p[0], z - p[1]) > 1.9 + r for p in members):
                members.append((x, z))
        assert len(members) == m["count"], m["name"]
        for _ in range(6000):                      # a closed walk without trunks in the way
            if len(wander) == 5:
                break
            a, q = rng.uniform(0, 2 * math.pi), m["radius"] * math.sqrt(rng.uniform(.08, 1))
            p = (cx + q * math.cos(a), cz + q * math.sin(a))
            if free(*p, r) and clear_line(wander[-1] if wander else (cx, cz), p, r) and all(math.hypot(p[0] - w[0], p[1] - w[1]) > m["radius"] * .45 for w in wander) \
                    and (len(wander) < 4 or clear_line(p, wander[0], r)):
                wander.append(p)
        assert len(wander) >= 3, (m["name"], len(wander))
        while len(wander) > 3 and not clear_line(wander[-1], wander[0], r):
            wander.pop()
        if m["band"] == "near":
            for _ in range(20000):                 # hiding places: off the path, not towards the bridge
                if len(flee) == 3:
                    break
                a, q = rng.uniform(0, 2 * math.pi), rng.uniform(11, 20)
                p = (cx + q * math.cos(a), cz + q * math.sin(a))
                if free(*p, r) and S.path_dist(p[0], -p[1]) > 5 and p[1] > 32 and (abs(p[0]) > 9 or p[1] > 45) and clear_line((cx, cz), p, r) and all(math.hypot(p[0] - f[0], p[1] - f[1]) > 7 for f in flee):
                    flee.append(p)
            assert len(flee) >= 2, m["name"]
        curse = round(min(1.0, .45 + .55 * max(0, m["distance"] - 42) / 46), 2)
        P = lambda p: r3(p[0], gy(*p), p[1])
        yaw0 = m["yaw"]
        zone = dict(name=m["name"].replace("MARK_beast_", "ZONE_"), marker=m["name"], who=k, band=m["band"], pos=m["pos"], radius=m["radius"], count=m["count"], curse=curse,
                    behaviour=NIGHT[k], dawn=dict(behaviour="peaceful", curse=0.0),
                    members=[dict(pos=P(p), yaw=round((yaw0 + (0 if n == 0 else rng.uniform(-60, 60))) % 360, 1)) for n, p in enumerate(members)],
                    wander=[P(p) for p in wander], leash=round(m["radius"] + {"near": 10, "mid": 14, "far": 12}[m["band"]], 1),
                    respawn=dict(minutes=15 if k == "bear" else RESPAWN[m["band"]], on_return=k != "bear", min_hero_distance=30), fx=["beast_smoke", "beast_sparks"])
        if flee:
            zone["flee_to"] = [P(p) for p in flee]
        if k == "wolf":
            zone["pack"] = "wolves"
        if k == "bear":
            zone["boss"] = True
        OUTSIDE_ZONES.append(zone)


def ground_points(x0, x1, z0, z1, step, test):
    return [r3(x, gy(x, z), z) for x in np.arange(x0 + step / 2, x1, step) for z in np.arange(z0 + step / 2, z1, step) if test(x, z)]


def outside():
    P = Pop("outside")
    P.felix("FELIX_gate", "MARK_felix_gate", "sit", dict(on="enter"), preview=["night", "dawn"], lines="gate", area=dict(min=[-3, -1, -2], max=[3, 3, 5.5]),
            note="waits here for the whole trip and greets her on return; never beyond the bridge head at the gate")
    # crimson mist: cells of 16 m, nothing at the bridge, thick at ring 2
    for i, x in enumerate(range(-48, 48, 16)):
        for j, z in enumerate((32, 48, 64, 80)):
            mid = z + 8
            d = float(S.smooth(38, 92, mid)) * .85 + .15 * float(S.smooth(8, 40, abs(x + 8)))
            if d < .14:
                continue
            pts = ground_points(x, x + 16, z, z + 16, 3.2, lambda a, b: b < 97 and gy(a, b) < 1.5 and free(a, b, .2) or False)
            if len(pts) < 4:
                continue
            P.fx("mist_%d_%d" % (i, j), "mist_crimson", [x + 8, 0, mid], amount=dict(night=round(.35 + 1.0 * d, 2), dawn=0), points=pts)
            P.fx("haze_%d_%d" % (i, j), "dawn_haze", [x + 8, 0, mid], amount=dict(night=0, dawn=1.0 if (i + j) % 2 else 0), points=pts) if (i + j) % 2 else None
            if d > .3:
                P.fx("embers_%d_%d" % (i, j), "embers", [x + 8, gy(x + 8, min(mid, 92)) + 1.4, mid], amount=dict(night=round(.3 + 1.1 * d, 2), dawn=0))
    for n, (x, z) in enumerate(((0, 32), (-6, 44), (6, 56), (36, 44), (-36, 60), (12, 37))):
        P.fx("motes_%d" % n, "moon_motes", [x, gy(x, z) + 1.8, z], amount=dict(night=1.0, dawn=0))
    for n, (x, z) in enumerate(((-3, 38), (4, 50), (-10, 52), (22, 53), (36, 44), (-36, 60), (6, 64), (-8, 78), (26, 84), (-22, 70))):
        P.fx("fireflies_%d" % n, "fireflies", [x, gy(x, z) + 1.0, z], amount=dict(night=0, dawn=1.0))
    for n, (x0, x1) in enumerate(((-34, -18), (-18, -3.5), (3.5, 18), (18, 34))):
        pts = [[p[0], S.WATER_Z, p[2]] for p in ground_points(x0, x1, 3, 26, 2.6, lambda a, b: gy(a, b) < S.WATER_Z - 1.0)]
        if len(pts) > 5:
            P.fx("moat_%d" % n, "mist_moat", [(x0 + x1) / 2, 0, 14], amount=dict(night=1.0, dawn=.7), points=pts)
    for n, x in enumerate((-1.6, 1.6)):
        P.fx("gate_%d" % n, "moon_motes", [x * 2.2, 1.6, 10], box=[1.2, 1.2, 9], amount=dict(night=.5, dawn=0))
    P.trigger("beast_killed", "curse_lift", [0, 0, 0], at="WEAK_spot")
    P.trigger("trophy_dropped", "trophy_glow", [0, 0, 0], at="drop", color="loot")
    P.trigger("death_cache", "trophy_glow", [0, 0, 0], at="cache", color=[1.0, .30, .25], scale=2.0)
    P.trigger("ring_cleared", "curse_lift", [0, 0, 0], at="every beast", then="preset:dawn")
    c = {}
    for z in OUTSIDE_ZONES:
        c.setdefault(z["who"], z)

    def look(kind, dist, high, fov, **kw):
        """A camera in front of the first zone of a kind that sees the beasts between the trees."""
        z = c[kind]
        x, y, q = [sum(m["pos"][k] for m in z["members"]) / len(z["members"]) for k in range(3)]
        h = CREATURES[kind]["shoulder_m"]
        def seen(a):
            e = (x + dist * math.sin(a), q + dist * math.cos(a))
            ok = sum(clear_line(e, (m["pos"][0], m["pos"][2]), .3) for m in z["members"]) + 2.0 * free(*e, 1.5)
            near = min(math.hypot(e[0] - m["pos"][0], e[1] - m["pos"][2]) for m in z["members"])
            return ok + .9 * math.cos(a - math.radians(z["members"][0]["yaw"] + 25)) + min(near, dist * .7) / dist
        best = max((seen(a), a) for a in np.arange(0, 2 * math.pi, .1))
        a = best[1]
        cx, cz = x + dist * math.sin(a), q + dist * math.cos(a)
        P.cam(kind, r3(cx, max(gy(cx, cz), y) + high, cz), r3(x, y + h * .6, q), fov, **kw)
    look("wolf", 8.0, 1.5, 52, presets=["night", "dawn"])
    look("bear", 6.0, 1.4, 50, presets=["night", "dawn"])
    look("fox", 4.5, 1.0, 50, presets=["night"])
    look("boar", 5.0, 1.1, 48, presets=["night"])
    look("hare", 4.8, .9, 48, presets=["night", "dawn"])
    look("squirrel", 2.6, .6, 45, presets=["night"])
    look("hedgehog", 2.4, .6, 45, presets=["night"])
    P.cam("felix", [.4, 1.7, 7.4], [-2.4, 1.5, 3.9], 45, presets=["night"])
    P.cam("moat", [-1.6, 2.4, 20.5], [-22, -3.5, 7], 70, presets=["night"])
    n = sum(z["count"] for z in OUTSIDE_ZONES)
    P.save(zones=OUTSIDE_ZONES, felix=dict(first="FELIX_gate"),
           ring=dict(id="ring1", clear=dict(kills=12, must=["ZONE_bear_1"], note="kills add up over the trips; %d beasts live here at once" % n), on_clear=dict(preset="dawn", beasts="dawn", respawn=False)),
           rules=dict(respawn="a zone refills `minutes` after its last beast died or, with on_return, when she comes back from the castle; only while no hero is within min_hero_distance",
                      curse="0.45 at the edge, 1.0 at ring 2, by the walking distance from the gate", bridge="beasts turn back at AREA_bridge"))


# ------------------------------------------------------------------ the rooms of stage 2
def observatory():
    P = Pop("observatory")
    P.felix("FELIX_observatory", "MARK_felix_observatory", "sit", dict(on="enter"), preview=IN, lines="observatory")
    t = marker("observatory", "INT_station_telescope")["fx"]
    P.fx("beam", "moon_motes", [.4, 2.6, -1.6])
    P.fx("lens", "rune_motes", t, amount=.6)
    P.trigger("station:INT_station_telescope", "anvil_runes", t, clip="cast")
    P.save(felix=dict(first="FELIX_observatory"))


def armory():
    P = Pop("armory")
    P.felix("FELIX_armory", "MARK_felix_armory", "sit", dict(on="enter"), preview=IN, lines="armory")
    b, j = marker("armory", "INT_station_swordbench")["fx"], marker("armory", "INT_station_jackets")["fx"]
    P.fx("bench", "rune_motes", b, amount=.6)
    P.trigger("station:INT_station_swordbench", "anvil_strike", b, times=3, every=.55, clip="cast")
    P.trigger("station:INT_station_swordbench", "anvil_runes", b)
    P.trigger("station:INT_station_jackets", "anvil_runes", j, clip="cast")
    P.save(felix=dict(first="FELIX_armory"))


def potions():
    P = Pop("potions")
    P.felix("FELIX_potions", "MARK_felix_potions", "sit", dict(on="enter"), preview=IN, lines="potions")
    t = marker("potions", "INT_station_potiontable")["fx"]
    for n, k, y in (("glow", "brew_glow", .98), ("steam", "brew_steam", 1.05), ("bubbles", "brew_bubbles", 1.0)):
        P.fx(n, k, [2.35, y, -1.3], color=[.45, 1.0, .5], scale=.62)
    P.fx("table", "brew_sparks", [t[0], t[1] + .1, t[2]], amount=.5, scale=.5, color=[.55, .78, 1.0])
    P.trigger("station:INT_station_potiontable", "brew_done", t, clip="cast")
    P.save(felix=dict(first="FELIX_potions"))


def gallery():
    P = Pop("gallery")
    P.felix("FELIX_gallery", "MARK_felix_gallery", "sit", dict(on="enter"), preview=IN, lines="gallery")
    for i, z in enumerate((5.5, -2.5)):
        P.fx("dust_%d" % i, "moon_motes", [0, 2.0, z], amount=.7)
    P.save(felix=dict(first="FELIX_gallery"))


def mother():
    P = Pop("mother")
    ND = ["night", "dawn"]
    P.felix("FELIX_mother", "MARK_felix_mother", "sit", dict(on="enter"), preview=ND, lines="mother")
    P.felix("FELIX_mother_bed", "MARK_felix_mother_bed", "lie", dict(on="morning"), preview=["dawn"], lines="mother_awake", note="on her blanket, once she is awake")
    P.fx("motes_bed", "moon_motes", [0, 2.6, -6.4], amount=dict(night=1.0, dawn=0))
    P.fx("motes_room", "moon_motes", [0, 2.2, 1.0], amount=dict(night=.8, dawn=0))
    P.fx("mist_bed", "mist_crimson", [0, .5, -6.0], amount=dict(night=.5, dawn=0), color=[.18, .10, .42], points=[[x, .3, z] for x in (-5, -2.5, 0, 2.5, 5) for z in (-8, -5.5, -3)])
    P.fx("haze", "dawn_haze", [0, 1.0, -4], amount=dict(night=0, dawn=1.0), points=[[x, .4, z] for x in (-3, 0, 3) for z in (-8, -4, 0)])
    P.trigger("beast_killed", "curse_lift", [0, 0, 0], at="WEAK_spot")
    P.trigger("trophy_dropped", "trophy_glow", [0, 0, 0], at="drop", color="loot")
    P.trigger("ring_cleared", "curse_lift", [0, 0, 0], at="every beast", then="preset:dawn")
    m = marker("mother", "MARK_beast_mother_darkness_1")["pos"]
    z = dict(name="ZONE_mother_darkness_1", marker="MARK_beast_mother_darkness_1", who="darkness", band="far", pos=m, radius=6.0, count=1, curse=1.0, behaviour="boss",
             dawn=dict(behaviour="still", curse=0.0), members=[dict(pos=[m[0], m[1] + .02, m[2]], yaw=0)],
             wander=[[-3, 0, -1], [0, 0, 2.5], [3, 0, -1], [2.5, 0, 3.5], [-2.5, 0, 3.5]], leash=30, respawn=dict(minutes=0, on_return=False, min_hero_distance=30), fx=["beast_smoke"], boss=True)
    P.save(zones=[z], felix=dict(first="FELIX_mother"),
           ring=dict(id="mother", clear=dict(kills=1, must=[z["name"]], note="the darkness alone"), on_clear=dict(preset="dawn", beasts="dawn", respawn=False)), rules=dict(curse="1.0"))


if __name__ == "__main__":
    os.makedirs(DATA, exist_ok=True)
    only = sys.argv[1:]                          # `build_population.py ring3`: this level alone, the rest stays as it is
    if only:
        import rings_population
        rings_population.build(sys.modules[__name__], only)
        sys.exit()
    zones()
    effects()
    write(os.path.join(DATA, "behaviours.json"), dict(format=1, note="Generated by blender/scripts/build_population.py. Parameters of the behaviours named in *_population.json.",
                                                      behaviours=BEHAVIOURS), rows=("behaviours",))
    for f in (hall, bedroom, forge, greenhouse, library, outside, observatory, armory, potions, gallery, mother):
        f()
    import rings_population
    rings_population.build(sys.modules[__name__])
    loot()
