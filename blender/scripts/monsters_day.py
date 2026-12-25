"""The living animals that stand in the forest after the dawn: stag, lynx, owl and frog (Tripo bodies, own skeletons).

The beasts of stage 2 are rotten in their very shape, so without the curse they still looked like corpses. These take their places at sunrise
(CreatureVisuals.DAY). They never fight: idle, eat, walk, run. Tripo's own rigs of these bodies had no neck or head, so the bones are set here
by hand in the raw axes (front +X, left +Y) and the skin is bound with bone heat.
"""
import math

import bpy
import numpy as np
from mathutils import Matrix, Vector

import beast_clips as bc
import build_selena as bs
import lib_anim as la
import lib_beast as lb
import lib_monster as lm
from beast_clips import seq
from lib_anim import smooth
from lib_beast import K, LEGS

V = Vector
sin, cos, pi = math.sin, math.cos, math.pi


def begin(name, raw_file, scale, bones, target, fine, before=None, repaint=None):
    """bones {name: (head, tail, parent)} raw; fine = (raw point, radius) that keeps its detail; before(P) moves raw vertices;
    repaint(names, W, P) on raw points. -> armature, mesh, rig, raw()"""
    arm, mesh, _, _ = lm.load(raw_file)
    if arm:
        mw = mesh.matrix_world.copy()
        mesh.parent = None
        mesh.modifiers.clear()
        mesh.vertex_groups.clear()
        mesh.matrix_world = Matrix.Identity(4)
        mesh.data.transform(mw)
        bpy.data.objects.remove(arm, do_unlink=True)
    if before:
        P = np.array([v.co[:] for v in mesh.data.vertices])
        mesh.data.vertices.foreach_set("co", before(P).ravel())
        mesh.data.update()
    T, _ = lm.stand(None, mesh, None, scale, (0, 0), {})
    f = T @ V(fine[0])
    bs.decimate(mesh, target, lambda p: .75 if (p - f).length < fine[1] * scale else .3)
    arm = lm.new_armature(name, {"root": (V((0, 0, 0)), V((0, 0, .15)), None), **{n: (T @ V(h), T @ V(t), p) for n, (h, t, p) in bones.items()}})
    arm.data.bones["root"].use_deform = False
    bpy.ops.object.select_all(action="DESELECT")
    mesh.select_set(True)
    arm.select_set(True)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.parent_set(type="ARMATURE_AUTO")
    names, W = lm.weights(mesh)
    lost = W.sum(1) < 1e-4
    print("   %s: %d of %d vertices without heat" % (name, lost.sum(), len(W)))
    if lost.any():                                                      # tufts and claws that float: from the nearest bones
        P = np.array([v.co[:] for v in mesh.data.vertices])
        cn, C = lm.capsule_weights(P, {n: (T @ V(h), T @ V(t), 1.0) for n, (h, t, p) in bones.items()}, 6.0)
        for j, n in enumerate(cn):
            W[lost, names.index(n)] = C[lost, j]
    if repaint:
        Ti = T.inverted()
        W = repaint(names, W, np.array([(Ti @ v.co)[:] for v in mesh.data.vertices]))
    lm.set_weights(mesh, names, W)
    arm.data.bones["root"].use_deform = True
    return arm, mesh, la.Rig(arm), lambda o, d: ("abs", T @ V(o), T.to_3x3() @ V(d))


def tone(mesh, sat, gain):
    """Tripo paints fur like a traffic cone: less saturation and another balance (r, g, b) in the colour texture."""
    for n in mesh.data.materials[0].node_tree.nodes:
        if n.type == "TEX_IMAGE" and "basecolor" in n.image.name:
            px = np.empty(len(n.image.pixels), np.float32)
            n.image.pixels.foreach_get(px)
            c = px.reshape(-1, 4)
            g = c[:, :3] @ np.array([.30, .59, .11], np.float32)
            c[:, :3] = np.clip((g[:, None] + (c[:, :3] - g[:, None]) * sat) * np.array(gain, np.float32), 0, 1)
            n.image.pixels.foreach_set(px)
            n.image.update()


def limbs(tab):
    """{leg: (up, low, paw, tip)} -> bones"""
    out = {}
    for l, (a, b, c, d) in tab.items():
        n = "leg_%s_" % l
        out.update({n + "up": (a, b, "spine2" if l[0] == "f" else "hips"), n + "low": (b, c, n + "up"), n + "paw": (c, d, n + "low")})
    return out


def rigid(bone, test):
    """All of the skin where test(P) holds hangs on one bone: antlers, ears."""
    def f(names, W, P):
        k = test(P)
        W[k] = 0
        W[k, names.index(bone)] = 1
        return W
    return f


def calm(w):
    return dict(shoulder_m=w, hp=1, damage=0, sight_m=10, dawn="calm")


# ------------------------------------------------------------------ stag
def stag_day():
    bones = {"hips": ((-.22, 0, .46), (-.07, 0, .47), "root"), "spine1": ((-.07, 0, .47), (.07, 0, .46), "hips"), "spine2": ((.07, 0, .46), (.19, 0, .49), "spine1"),
             "neck": ((.19, 0, .49), (.275, -.01, .66), "spine2"), "head": ((.275, -.01, .66), (.42, -.03, .60), "neck"),
             "tail1": ((-.325, 0, .50), (-.375, 0, .465), "hips"), "tail2": ((-.375, 0, .465), (-.43, 0, .43), "tail1"),
             **limbs({"fl": ((.14, .05, .42), (.15, .06, .17), (.135, .07, .05), (.17, .07, .01)), "fr": ((.14, -.055, .42), (.16, -.06, .17), (.15, -.06, .05), (.185, -.06, .01)),
                      "bl": ((-.22, .065, .42), (-.33, .06, .20), (-.28, .08, .05), (-.24, .08, .01)), "br": ((-.22, -.065, .42), (-.36, -.05, .22), (-.335, -.07, .055), (-.30, -.07, .01))})}
    arm, mesh, rig, raw = begin("stag_day", "stag_day_rigged.glb", 2.25, bones, 15000, ((.33, -.02, .64), .16), repaint=rigid("head", lambda P: P[:, 2] > .725))
    tone(mesh, .60, (.92, .95, .90))
    B = lb.Beast(rig, mesh)
    h = B.lh
    C = {"idle": bc.idle_eat(B)["idle"]}

    def graze(t):
        w = 2 * pi * t
        return B.pose({"spine1": (-3, 0, 0), "spine2": (-10, 0, 0), "neck": (-62, 4 * sin(w), 0), "head": (-18 + 5 * sin(4 * w), 6 * sin(w), 0), **B.tail(2 * w, 14, 3)},
                      (0, .05 * h, -.09 * h), (-7, 0, 0))
    C["eat"] = ([graze(i / 60) for i in range(60)], True, {})
    S = dict(walk=(1.15, .62), run=(.52, 1.05, .28))
    C["walk"] = bc.walk("stag", S, B)
    C["run"] = bc.run("stag", S, B, *S["run"])
    spec = dict(weak=[dict(ray=raw((1, 0, .44), (-1, 0, 0)), r=.15, bone="spine2")],
                eyes=[raw((.30, -1, .645), (0, 1, 0)), raw((.30, 1, .645), (0, -1, 0))], eye_r=.03, data=calm(1.2))
    return lm.finish("stag_day", arm, mesh, rig, C, spec)


# ------------------------------------------------------------------ lynx
def lynx_day():
    def bobtail(P):
        """Tripo gave it the tail of a leopard."""
        k = (P[:, 0] < -.215) & (P[:, 2] > .37)
        P[k, 0] = -.215 + (P[k, 0] + .215) * .42
        return P
    bones = {"hips": ((-.14, 0, .42), (0, 0, .42), "root"), "spine1": ((0, 0, .42), (.12, 0, .42), "hips"), "spine2": ((.12, 0, .42), (.23, 0, .49), "spine1"),
             "neck": ((.23, 0, .49), (.32, 0, .55), "spine2"), "head": ((.32, 0, .55), (.48, 0, .53), "neck"),
             "tail1": ((-.205, 0, .435), (-.265, 0, .435), "hips"), "tail2": ((-.265, 0, .435), (-.335, 0, .44), "tail1"),
             **limbs({"fl": ((.215, .06, .37), (.21, .07, .19), (.23, .065, .05), (.28, .065, .02)), "fr": ((.215, -.06, .37), (.21, -.07, .19), (.23, -.065, .05), (.28, -.065, .02)),
                      "bl": ((-.14, .06, .37), (-.25, .085, .17), (-.20, .085, .045), (-.14, .085, .02)), "br": ((-.14, -.06, .37), (-.25, -.08, .17), (-.20, -.08, .045), (-.14, -.08, .02))})}
    arm, mesh, rig, raw = begin("lynx_day", "lynx_day_rigged.glb", 1.45, bones, 14000, ((.42, 0, .55), .15), before=bobtail, repaint=rigid("head", lambda P: (P[:, 2] > .60) & (P[:, 0] > .30)))
    B = lb.Beast(rig, mesh)
    C = bc.idle_eat(B)
    S = dict(walk=(1.0, .70), run=(.44, 1.2, .30))
    C["walk"] = bc.walk("lynx", S, B)
    C["run"] = bc.run("lynx", S, B, *S["run"])
    spec = dict(weak=[dict(ray=raw((1, 0, .36), (-1, 0, 0)), r=.12, bone="spine2")],
                eyes=[raw((1, -.045, .56), (-1, 0, 0)), raw((1, .045, .56), (-1, 0, 0))], eye_r=.015, data=calm(.7))
    return lm.finish("lynx_day", arm, mesh, rig, C, spec)


# ------------------------------------------------------------------ frog
def toad_day():
    leg = lambda s: {"f": ((.09, .17 * s, .50), (.13, .22 * s, .25), (.19, .18 * s, .07), (.29, .17 * s, .02)), "b": ((-.16, .20 * s, .16), (.08, .38 * s, .33), (-.14, .30 * s, .08), (.06, .36 * s, .03))}
    bones = {"hips": ((-.20, 0, .22), (-.12, 0, .45), "root"), "spine2": ((-.12, 0, .45), (.05, 0, .68), "hips"), "head": ((.05, 0, .68), (.38, 0, .78), "spine2"),
             **limbs({"fl": leg(1)["f"], "fr": leg(-1)["f"], "bl": leg(1)["b"], "br": leg(-1)["b"]})}
    arm, mesh, rig, raw = begin("toad_day", "toad_day_rigged.glb", .62, bones, 11000, ((.20, 0, .85), .30), repaint=rigid("head", lambda P: (P[:, 2] > .84) & (P[:, 0] > .02)))
    B = lb.Beast(rig, mesh)
    rest = {l: (0, 0, 0, 0) for l in LEGS}
    tall = .62

    def idle(t):
        w = 2 * pi * t
        a = sin(4 * w)
        return B.pose({"spine2": (1.5 * a, 0, 0), "head": (-1.2 * a + 2 * sin(w), 10 * sin(w), 0)}, (0, 0, .008 * tall * a), feet=rest)

    def snap(t):
        """Something flew by."""
        k = K(t, (.2, 0), (.28, 1), (.36, 0)) + K(t, (.62, 0), (.70, 1), (.78, 0))
        return B.pose({"spine2": (-9 * k, 0, 0), "head": (12 * k, 14 * sin(2 * pi * t), 0)}, (0, .05 * tall * k, 0), feet=rest)

    def hop(T, high):
        def f(t):
            u = min(1, max(0, (t - .30) / .42))
            up = 4 * u * (1 - u) * high
            air = smooth(min(1, up / (.3 * high)))
            cr = K(t, (0, 0), (.22, 1), (.33, 0), (.70, 0), (.80, 1), (1, 0))
            pit = K(t, (.24, 0), (.36, 16), (.62, -8), (.78, 0))
            ft = {l: (0, ((.10 if u > .4 else .02) if l[0] == "f" else -.16 * sin(pi * min(1, u * 1.2))) * tall * air, up, (10 if l[0] == "f" else 35) * air) for l in LEGS}
            return B.pose({"head": (-.5 * pit, 0, 0)}, (0, 0, up - .06 * tall * cr), (pit, 0, 0), None, ft)
        return seq(T, f)[:-1]
    C = {"idle": (seq(3.0, idle)[:-1], True, {}), "eat": (seq(3.0, snap)[:-1], True, {}),
         "walk": (hop(.95, .22 * tall), True, {"speed": .55, "hop": [.29, .68]}), "run": (hop(.70, .42 * tall), True, {"speed": 1.6, "hop": [.21, .50]})}
    spec = dict(weak=[dict(ray=raw((1, 0, .30), (-1, 0, 0)), r=.10, bone="spine2")],
                eyes=[raw((1, -.18, .90), (-1, 0, 0)), raw((1, .18, .90), (-1, 0, 0))], eye_r=.03, data=calm(.45))
    return lm.finish("toad_day", arm, mesh, rig, C, spec)


# ------------------------------------------------------------------ owl
def owl_day():
    bones = {"feet": ((.02, 0, .02), (.02, 0, .12), "root"), "chest": ((0, 0, .14), (0, 0, .52), "root"), "head": ((0, 0, .55), (0, 0, .95), "chest"),
             "wing_l": ((.02, .27, .56), (-.10, .33, .20), "chest"), "wing_r": ((.02, -.27, .56), (-.10, -.33, .20), "chest")}

    def paint(names, W, P):
        """Round as a ball: the head turns above the ruff, the wings hang at the sides, the feet stay on the ground."""
        step = lambda x, a, b: (lambda q: q * q * (3 - 2 * q))(np.clip((x - a) / (b - a), 0, 1))
        z = P[:, 2]
        wing = step(np.abs(P[:, 1]), .25, .31) * step(z, .10, .16) * (1 - step(z, .57, .63)) * (1 - step(P[:, 0], .13, .20))
        head = step(z, .53, .64) * (1 - wing)
        foot = (1 - step(z, .10, .15)) * (P[:, 0] > -.12) * (1 - wing)
        W[:] = 0
        W[:, names.index("wing_l")] = wing * (P[:, 1] > 0)
        W[:, names.index("wing_r")] = wing * (P[:, 1] <= 0)
        W[:, names.index("head")] = head
        W[:, names.index("feet")] = foot
        W[:, names.index("chest")] = np.clip(1 - wing - head - foot, 0, 1)
        return W
    tall = .80
    arm, mesh, rig, raw = begin("owl_day", "owl_day.glb", tall, bones, 11000, ((.25, 0, .74), .28), repaint=paint)

    def pose(chest=(0, 0, 0), head=(0, 0, 0), wing=0.0, up=0.0, sink=0.0):
        """chest, head = (pitch, yaw, roll); wing = degrees off the body; up = the whole bird, sink = the body over the feet."""
        r = {"chest": chest, "head": head, "wing_l": (0, 0, -wing), "wing_r": (0, 0, wing)}
        p = {b: (rig.R[b].to_3x3().inverted() @ lb.E3(*a) @ rig.R[b].to_3x3()).to_4x4() for b, a in r.items()}
        p["root"] = rig.loc("root", (0, 0, up))
        p["chest"] = rig.loc("chest", (0, 0, -sink)) @ p["chest"]
        return p

    def idle(t):
        w = 2 * pi * t
        a = sin(3 * w)
        turn = 62 * K(t, (.12, 0), (.18, 1), (.40, 1), (.47, 0)) - 55 * K(t, (.58, 0), (.64, 1), (.84, 1), (.91, 0))
        return pose((.8 * a, 0, 0), (0, turn, 0), 1.5 + 1.2 * a, 0, .004 * a)

    def preen(t):
        """Tilts its head at whoever comes, then shakes its feathers."""
        k = K(t, (.08, 0), (.16, 1), (.34, 1), (.42, 0)) - K(t, (.42, 0), (.50, 1), (.60, 1), (.68, 0))
        s = K(t, (.72, 0), (.76, 1), (.90, 1), (.95, 0))
        return pose((0, 5 * s * sin(60 * t), 0), (0, 8 * k + 9 * s * sin(60 * t + 1), 24 * k), 1.5 + s * (13 + 6 * sin(75 * t)), 0, -.01 * s)

    def hop(T, high, flap):
        def f(t):
            u = min(1, max(0, (t - .22) / .50))
            up = 4 * u * (1 - u) * high
            cr = K(t, (0, 0), (.16, 1), (.26, 0), (.70, 0), (.80, 1), (1, 0))
            return pose((-7 * sin(pi * u) - 3 * cr, 0, 0), (5 * sin(pi * u), 0, 0), 1.5 + flap * sin(pi * u) * (1 + .5 * sin(26 * t)), up, .03 * cr)
        return seq(T, f)[:-1]
    C = {"idle": (seq(5.0, idle)[:-1], True, {}), "eat": (seq(4.0, preen)[:-1], True, {}),
         "walk": (hop(.75, .10, 14), True, {"speed": .55, "hop": [.17, .54]}), "run": (hop(.55, .22, 38), True, {"speed": 1.6, "hop": [.12, .40]})}
    spec = dict(weak=[dict(ray=raw((1, 0, .35), (-1, 0, 0)), r=.10, bone="chest")],
                eyes=[raw((1, -.125, .74), (-1, 0, 0)), raw((1, .125, .74), (-1, 0, 0))], eye_r=.03, data=calm(.5))
    return lm.finish("owl_day", arm, mesh, rig, C, spec)
