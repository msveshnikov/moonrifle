"""Castle architecture parts on top of lib_geo.GB: arched openings, frames, tracery, balustrades, doors, stairs, vaults."""
import math
import random
from mathutils import Vector
from lib_geo import GB, MATS, arch_pts, round_pts


# ---------------------------------------------------------------- walls with an opening
def wall_open(g, x0, x1, z0, z1, y0, y1, pts, sill, m, reveal="stone_trim", ends=True, back=True, top=True, off=(0, 0)):
    """Wall slab x0..x1, z0..z1 between y0 (front, -Y) and y1 with an arched hole.
    pts = arch outline from the right spring to the left spring (lib_geo.arch_pts); sill = bottom of the hole."""
    xr, zs = pts[0]
    xl = pts[-1][0]

    def both(poly):
        g.face([(x, y0, z) for x, z in poly], m, off=off)
        if back:
            g.face([(x, y1, z) for x, z in poly][::-1], m, off=off)
    both([(x0, z0), (xl, z0), (xl, z1), (x0, z1)])
    both([(xr, z0), (x1, z0), (x1, z1), (xr, z1)])
    if sill > z0 + 1e-4:
        both([(xl, z0), (xr, z0), (xr, sill), (xl, sill)])
    for a, b in zip(pts[:-1], pts[1:]):       # right to left
        both([b, a, (a[0], z1), (b[0], z1)])
    # reveal
    loop = [(xr, sill)] + list(pts) + [(xl, sill)]
    run = 0.0
    t = MATS.get(reveal, 1.0)
    for a, b in zip(loop[:-1], loop[1:]):
        d = math.dist(a, b)
        if d < 1e-6:
            continue
        g.face([(a[0], y1, a[1]), (a[0], y0, a[1]), (b[0], y0, b[1]), (b[0], y1, b[1])], reveal,
               uvs=[((y1 - y0) / t, run / t), (0, run / t), (0, (run + d) / t), ((y1 - y0) / t, (run + d) / t)])
        run += d
    if sill > z0 + 1e-4:
        g.face([(xl, y0, sill), (xr, y0, sill), (xr, y1, sill), (xl, y1, sill)], reveal)
    if ends:
        g.face([(x0, y1, z0), (x0, y0, z0), (x0, y0, z1), (x0, y1, z1)], m)
        g.face([(x1, y0, z0), (x1, y1, z0), (x1, y1, z1), (x1, y0, z1)], m)
    if top:
        g.face([(x0, y0, z1), (x1, y0, z1), (x1, y1, z1), (x0, y1, z1)], m)


def offset_path(pts, d):
    """Offset an open 2D path to its right-hand/outer side (for outlines given right -> apex -> left: outwards)."""
    out = []
    P = [Vector(p) for p in pts]
    for i, p in enumerate(P):
        n = Vector((0, 0))
        if i > 0:
            t = (p - P[i - 1]).normalized()
            n += Vector((t.y, -t.x))
        if i < len(P) - 1:
            t = (P[i + 1] - p).normalized()
            n += Vector((t.y, -t.x))
        n.normalize()
        k = 1.0
        if 0 < i < len(P) - 1:
            t = (P[i + 1] - p).normalized()
            k = 1 / max(.45, n.dot(Vector((t.y, -t.x))))
        out.append(tuple(p + n * d * k))
    return out


def arch_frame(g, path, w, y, depth, m="stone_trim", blocks=True, seed=0, gap=0.012, back=False):
    """Voussoir frame along an outline (right -> left), standing `depth` in front of plane y (towards -Y)."""
    rng = random.Random(seed)
    # split long straight parts into blocks
    P = [Vector(p) for p in path]
    Q = [P[0]]
    for a, b in zip(P[:-1], P[1:]):
        n = max(1, round((b - a).length / .42))
        Q += [a + (b - a) * (i / n) for i in range(1, n + 1)]
    out = [Vector(p) for p in offset_path([tuple(q) for q in Q], w)]
    s = 1 if not back else -1
    for i in range(len(Q) - 1):
        a, b, B, A = Q[i], Q[i + 1], out[i + 1], out[i]
        k = gap if blocks else 0
        c = (a + b + A + B) / 4
        dd = depth + (rng.uniform(-.012, .016) if blocks else 0)
        a, b, A, B = [p + (c - p) * (k / max(.05, (p - c).length)) for p in (a, b, A, B)]
        yf = y - dd * s
        u0 = rng.random()
        L, wd = (b - a).length / 2, w / 2
        uv = [(u0, 0), (u0, wd), (u0 + L, wd), (u0 + L, 0)]
        f = [(a.x, yf, a.y), (A.x, yf, A.y), (B.x, yf, B.y), (b.x, yf, b.y)]
        base = [(p[0], y, p[2]) for p in f]
        if back:
            f, base = f[::-1], base[::-1]
        g.face(f, m, uvs=uv)
        for j in range(4):
            j2 = (j + 1) % 4
            g.face([f[j2], f[j], base[j], base[j2]], m)


def bar_path(g, pts, w, y0, y1, m, closed=False):
    """Flat bar (width w in the XZ plane, y0..y1 deep) along a path."""
    P = list(pts)
    if closed:
        P = P + [P[0], P[1]]
    A, B = offset_path(P, w / 2), offset_path(P, -w / 2)
    n = len(P) - 1 - (1 if closed else 0)
    if closed:
        A[0], B[0] = A[-2], B[-2]
    for i in range(n):
        a, b, c, d = A[i], A[i + 1], B[i + 1], B[i]   # a,b outer; c,d inner
        fr = [(a[0], y0, a[1]), (b[0], y0, b[1]), (c[0], y0, c[1]), (d[0], y0, d[1])]
        bk = [(p[0], y1, p[2]) for p in fr]
        g.face(fr, m)
        g.face(bk[::-1], m)
        g.face([fr[1], fr[0], bk[0], bk[1]], m)
        g.face([fr[3], fr[2], bk[2], bk[3]], m)


def bar_path_yz(g, pts, w, x0, x1, m):
    """Bar swept along a path in the YZ plane (w thick in that plane, x0..x1 wide)."""
    P = [(-p[1], p[2]) for p in pts]        # work in (u = -y, z)
    A, B = offset_path(P, w / 2), offset_path(P, -w / 2)
    V = lambda x, p: (x, -p[0], p[1])
    for i in range(len(P) - 1):
        a, b, c, d = A[i], A[i + 1], B[i + 1], B[i]
        for q, flip in (([V(x0, a), V(x0, b), V(x0, c), V(x0, d)], True), ([V(x1, a), V(x1, b), V(x1, c), V(x1, d)], False),
                        ([V(x0, a), V(x0, b), V(x1, b), V(x1, a)], False), ([V(x0, d), V(x0, c), V(x1, c), V(x1, d)], True)):
            g.face(q[::-1] if flip else q, m)


def tracery(g, w, sill, spring, rise, y, depth=.12, lights=2, m="stone_trim", bar=.07, transoms=1, rose=True):
    """Gothic tracery inside a lancet opening of width w: mullions, sub-arches, a ring in the head."""
    y0, y1 = y - depth / 2, y + depth / 2
    lw = w / lights
    sub_spring = spring - lw * .25
    sub_rise = lw * .85
    bar_path(g, arch_pts(w - bar, spring, rise - bar * .6, 8), bar, y0, y1, m)
    for i in range(1, lights):
        x = -w / 2 + i * lw
        g.box((x - bar / 2, y0, sill), (x + bar / 2, y1, sub_spring + .02), m, skip="zZ")
    for i in range(lights):
        x = -w / 2 + (i + .5) * lw
        bar_path(g, arch_pts(lw, sub_spring, sub_rise, 4, x), bar * .8, y0 + .01, y1 - .01, m)
    if rose:
        top = spring + rise
        lo = sub_spring + sub_rise * (1.0 if lights % 2 else .55)
        r = min((top - lo) * .30, w * .24)
        cz = lo + r + bar * (1.2 if lights % 2 else .9)
        ring = [(r * math.cos(2 * math.pi * k / 10), cz + r * math.sin(2 * math.pi * k / 10)) for k in range(10)]
        bar_path(g, ring[::-1], bar * .8, y0 + .01, y1 - .01, m, closed=True)
        for k in range(4):
            a = math.pi / 4 + k * math.pi / 2
            bar_path(g, [(0, cz), (r * math.cos(a), cz + r * math.sin(a))], bar * .5, y0 + .02, y1 - .02, m)
    for t in range(transoms):
        z = sill + (sub_spring - sill) * (t + 1) / (transoms + 1)
        g.box((-w / 2, y0 + .02, z - .025), (w / 2, y1 - .02, z + .025), m, skip="xX")


def glass(g, w, sill, spring, rise, y, m, x=0.0, flip=False, both=True):
    pts = [(x + w / 2, sill)] + arch_pts(w, spring, rise, 6, x) + [(x - w / 2, sill)]
    H = spring + rise - sill
    uv = [((px - x) / w + .5, (pz - sill) / H) for px, pz in pts]
    f = [(px, y, pz) for px, pz in pts]
    # outline runs right -> apex -> left = CCW seen from -Y
    if both or not flip:
        g.face(f, m, uvs=uv)
    if both or flip:
        g.face([(p[0], y + (.01 if both else 0), p[2]) for p in f][::-1], m, uvs=uv[::-1])


# ---------------------------------------------------------------- balustrades
STONE_BAL = [(.055, 0), (.055, .06), (.035, .10), (.075, .26), (.06, .36), (.032, .52), (.055, .60), (.055, .66)]
WOOD_BAL = [(.04, 0), (.04, .10), (.022, .14), (.05, .30), (.025, .44), (.045, .56), (.04, .66)]


def sweep_rect(g, pts, w, h, m, dz=0.0, caps=True):
    """Rail: vertical rectangular section w x h swept along a 3D path; dz lifts the bottom of the section."""
    P = [Vector(p) for p in pts]
    S = []
    for i, p in enumerate(P):
        a = P[max(i - 1, 0)]
        b = P[min(i + 1, len(P) - 1)]
        t = Vector((b.x - a.x, b.y - a.y, 0)).normalized()
        n = Vector((-t.y, t.x, 0))      # left of the travel direction
        lo = p + Vector((0, 0, dz))
        S.append([lo - n * w / 2, lo + n * w / 2, lo + n * w / 2 + Vector((0, 0, h)), lo - n * w / 2 + Vector((0, 0, h))])
    run = 0.0
    t_ = MATS.get(m, 1.0)
    side = [w, h, w, h]
    for i in range(len(P) - 1):
        L = (P[i + 1] - P[i]).length
        v = 0.0
        for j in range(4):
            k = (j + 1) % 4
            uv = [(v / t_, run / t_), (v / t_, (run + L) / t_), ((v + side[j]) / t_, (run + L) / t_), ((v + side[j]) / t_, run / t_)]
            g.face([S[i][j], S[i + 1][j], S[i + 1][k], S[i][k]][::-1], m, uvs=uv[::-1])
            v += side[j]
        run += L
    if caps:
        g.face(S[0], m)
        g.face(S[-1][::-1], m)


def post(g, x, y, z, h=1.12, w=.24, m="stone_trim", ball="iron", br=.13):
    g.push((x, y, z))
    g.box((-w / 2 - .03, -w / 2 - .03, 0), (w / 2 + .03, w / 2 + .03, .12), m, skip="z")
    g.box((-w / 2, -w / 2, .12), (w / 2, w / 2, h - .08), m, skip="zZ")
    g.box((-w / 2 - .04, -w / 2 - .04, h - .08), (w / 2 + .04, w / 2 + .04, h), m)
    if ball:
        g.push((0, 0, h))
        prof = [(br * .5, 0), (br * .35, .04)] + [(br * math.sin(a), .04 + br - br * math.cos(a)) for a in
                                                  [math.pi * k / 6 for k in range(1, 6)]] + [(0, .04 + 2 * br)]
        g.lathe(prof, ball, seg=8)
        g.pop()
    g.pop()


def balustrade(g, path, stone=True, h=1.0, step=.32, posts=(True, True), ball=True):
    """Along a 3D polyline (floor line). Balusters are lathed, rails follow the slope."""
    m = "stone_trim" if stone else "wood_dark"
    prof = STONE_BAL if stone else WOOD_BAL
    P = [Vector(p) for p in path]
    rw = .20 if stone else .13
    sweep_rect(g, P, rw, .12, m, dz=.02)
    sweep_rect(g, P, rw + .02, .11, m, dz=h - .11)
    zs = .14
    k = (h - .11 - zs) / prof[-1][1]
    seg = [(b - a).length for a, b in zip(P[:-1], P[1:])]
    total = sum(seg)
    n = max(1, int(total / step))
    for i in range(n):
        d = total * (i + .5) / n
        j = 0
        while j < len(seg) - 1 and d > seg[j]:
            d -= seg[j]
            j += 1
        p = P[j] + (P[j + 1] - P[j]) * (d / seg[j])
        g.push((p.x, p.y, p.z + zs))
        g.lathe([(r * (1.15 if stone else 1), z * k) for r, z in prof], m, seg=6)
        g.pop()
    for f, p in zip(posts, (P[0], P[-1])):
        if f:
            post(g, p.x, p.y, p.z, h + .1, .28 if stone else .18, m, ("iron" if stone else "wood_dark") if ball else None,
                 .14 if stone else .08)


# ---------------------------------------------------------------- doors
def gate_leaf(g, w, spring, rise, full_w, side, t=.14, bands=(.16, .5, .8), ring=True):
    """Half of a double pointed gate. Hinge at x=0; the leaf spans towards +x (side=1) or -x (side=-1).
    Front at y=-t/2. full_w = width of the whole opening."""
    # outline in opening coordinates, right half: from the centre (0) to hw
    hw = full_w / 2
    right = [p for p in arch_pts(full_w, spring, rise, 8) if p[0] >= -1e-6]     # hw -> 0 (apex)
    pl = [(0.0, 0.02), (hw, 0.02)] + right                    # CCW from the front for the right half
    conv = lambda p: (hw - p[0], p[1])                         # hinge at 0, meeting edge at hw
    poly = [conv(p) for p in pl]                               # now mirrored: CW from front
    poly = poly[::-1]
    if side < 0:
        poly = [(-x, z) for x, z in poly][::-1]
    g.prism(poly, "y", -t / 2, t / 2, "wood_dark")
    H = spring + rise

    def height_at(d):    # leaf height at distance d from the hinge
        x = hw - d
        for (xa, za), (xb, zb) in zip(right[:-1], right[1:]):
            if xb <= x <= xa:
                return za + (zb - za) * ((xa - x) / max(1e-6, xa - xb))
        return H
    s = side
    for b in bands:
        z = b * H
        L = hw * .94
        while L > .2 and height_at(0.02) < z + .1:
            break
        d0 = 0.0
        while height_at(d0) < z + .12 and d0 < hw * .9:
            d0 += .03
        x0, x1 = sorted((s * d0, s * L))
        for y0, y1 in ((-t / 2 - .025, -t / 2), (t / 2, t / 2 + .025)):
            g.box((x0, y0, z - .06), (x1, y1, z + .06), "iron")
        k = d0 + .12
        while k < L:
            for yy, sg in ((-t / 2 - .025, -1), (t / 2 + .025, 1)):
                r = .03
                a = [(s * k - r, yy, z - r), (s * k + r, yy, z - r), (s * k + r, yy, z + r), (s * k - r, yy, z + r)]
                tip = (s * k, yy + sg * .03, z)
                for i in range(4):
                    q = [a[i], a[(i + 1) % 4], tip]
                    g.face(q if sg < 0 else q[::-1], "iron")
            k += .28
    # meeting stile
    xa, xb = sorted((s * (hw - .1), s * (hw - .005)))
    g.box((xa, -t / 2 - .03, .02), (xb, -t / 2, H * .86), "wood_dark", skip="Y")
    if ring:
        z = 1.25
        cx = s * (hw - .42)
        for yy in (-t / 2 - .05, t / 2 + .05):
            pts = [(cx + .15 * math.cos(2 * math.pi * k / 10), yy, z - .15 + .15 * math.sin(2 * math.pi * k / 10)) for k in range(11)]
            g.tube(pts, .02, "iron", seg=5, caps=False)
            g.box((cx - .07, min(yy, yy + .02), z - .05), (cx + .07, max(yy, yy + .02), z + .09), "iron")


# ---------------------------------------------------------------- vaults
def cross_vault(g, a, b, rise, m, rib="stone_trim", n=8, pointed=True, ribs=True, wall_ribs=True, rib_w=.2):
    """Groin vault over a bay a x b centred on the origin; springs at z=0 in the corners, faces look down."""
    def prof(t):       # t in -1..1 across the span -> height 0..1
        t = min(1, abs(t))
        if pointed:
            c = .6
            R = 1 + c
            h = math.sqrt(max(0, R * R - (t + c) ** 2)) / math.sqrt(R * R - c * c)
            return h
        return math.sqrt(max(0, 1 - t * t))

    def zf(x, y):
        u, v = 2 * x / a, 2 * y / b
        return rise * max(prof(u), prof(v)) if ribs is not None else 0
    xs = [-a / 2 + a * i / n for i in range(n + 1)]
    ys = [-b / 2 + b * i / n for i in range(n + 1)]
    # surface height = min of the two barrels would be a cloister; a groin takes the max
    t = MATS.get(m, 1.0)
    for i in range(n):
        for j in range(n):
            q = [(xs[i], ys[j]), (xs[i], ys[j + 1]), (xs[i + 1], ys[j + 1]), (xs[i + 1], ys[j])]
            cx, cy = (xs[i] + xs[i + 1]) / 2, (ys[j] + ys[j + 1]) / 2
            along_x = prof(2 * cy / b) >= prof(2 * cx / a)      # this cell belongs to the barrel running along x
            # split along the diagonal so the groin is crisp
            tri = [(q[0], q[1], q[2]), (q[0], q[2], q[3])] if (cx * cy >= 0) else [(q[0], q[1], q[3]), (q[1], q[2], q[3])]
            for T in tri:
                P = [(x, y, zf(x, y)) for x, y in T]
                mx, my = sum(p[0] for p in P) / 3, sum(p[1] for p in P) / 3
                ax = prof(2 * my / b) >= prof(2 * mx / a)
                uv = [((p[0] if ax else p[1]) / t, (math.copysign(1, (p[1] if ax else p[0])) * (rise - p[2]) * 1.2 +
                                                    (p[1] if ax else p[0]) * .6) / t) for p in P]
                g.face(P, m, uvs=uv, smooth=False)
    if ribs:
        def rib_path(f, k=10):
            pts = [f(-1 + 2 * i / k) for i in range(k + 1)]
            sweep_rect(g, pts, rib_w, rib_w * .9, rib, dz=-rib_w * .75, caps=False)
        e = .001
        rib_path(lambda s: (s * (a / 2 - e), s * (b / 2 - e), zf(s * a / 2, s * b / 2)))
        rib_path(lambda s: (s * (a / 2 - e), -s * (b / 2 - e), zf(s * a / 2, -s * b / 2)))
        if wall_ribs:
            for sy in (-1, 1):
                rib_path(lambda s: (s * a / 2, sy * b / 2, rise * prof(s)))
            for sx in (-1, 1):
                rib_path(lambda s: (sx * a / 2, s * b / 2, rise * prof(s)))
        g.push((0, 0, rise - .22))
        g.lathe([(0, 0), (.16, .02), (.22, .12), (.18, .25)], rib, seg=8)
        g.pop()


def pillar(g, h, r=.32, shafts=True, m="stone_trim", base=True, sq=.95):
    """Clustered gothic column: square plinth, moulded base, shafts, leaf capital."""
    b = sq / 2
    g.box((-b, -b, 0), (b, b, .18), m, skip="z")
    g.push(rz=math.pi / 8)
    g.lathe([(r * 1.35, .18), (r * 1.35, .30), (r * 1.15, .36), (r * 1.2, .46), (r, .52)], m, seg=8, smooth=False)
    g.lathe([(r, .52), (r, h - .62)], m, seg=8, smooth=False)
    g.lathe([(r, h - .62), (r * 1.12, h - .58), (r * 1.02, h - .5), (r * 1.3, h - .28), (r * 1.5, h - .18)], m, seg=8,
            smooth=False, cap_top=True)
    g.pop()
    if shafts:
        for k in range(4):
            a = k * math.pi / 2
            g.push((r * 1.0 * math.cos(a), r * 1.0 * math.sin(a), 0))
            g.lathe([(r * .4, .3), (r * .4, h - .3)], m, seg=6)
            g.pop()
    g.box((-b, -b, h - .18), (b, b, h), m)


# ---------------------------------------------------------------- stairs
def straight_stairs(g, w, rise, run, n, m="stone_trim", carpet=True, solid=True, side="stone_wall"):
    """Goes up towards +Y from y=0; width w centred on x."""
    dh, dy = rise / n, run / n
    x0, x1 = -w / 2, w / 2
    for i in range(n):
        y, z = i * dy, i * dh
        g.face([(x0, y, z), (x1, y, z), (x1, y, z + dh), (x0, y, z + dh)], m)
        g.face([(x0, y - .03, z + dh), (x1, y - .03, z + dh), (x1, y + dy, z + dh), (x0, y + dy, z + dh)], m)
        g.face([(x0, y - .03, z + dh - .05), (x1, y - .03, z + dh - .05), (x1, y - .03, z + dh), (x0, y - .03, z + dh)], m)
        zb = 0 if solid else max(0, z - .35)
        for x, s in ((x0, -1), (x1, 1)):
            q = [(x, y + dy, zb), (x, y, zb if solid else max(0, z - dh - .35)), (x, y, z + dh), (x, y + dy, z + dh)]
            g.face(q if s < 0 else q[::-1], side)
        if carpet:
            c = w * .33
            v = i * (dh + dy) / 1.6
            e = .012
            g.face([(-c, y - .03 - e, z), (c, y - .03 - e, z), (c, y - .03 - e, z + dh + e), (-c, y - .03 - e, z + dh + e)], "rug_runner",
                   uvs=[(0, v), (1, v), (1, v + dh / 1.6), (0, v + dh / 1.6)])
            g.face([(-c, y - .03 - e, z + dh + e), (c, y - .03 - e, z + dh + e), (c, y + dy, z + dh + e), (-c, y + dy, z + dh + e)],
                   "rug_runner", uvs=[(0, v + dh / 1.6), (1, v + dh / 1.6), (1, v + (dh + dy) / 1.6), (0, v + (dh + dy) / 1.6)])
    if solid:
        g.face([(x1, run, 0), (x0, run, 0), (x0, run, rise), (x1, run, rise)], side)
    else:
        g.face([(x0, run, rise - .35), (x1, run, rise - .35), (x1, 0, -.0), (x0, 0, -.0)], side)
        g.face([(x1, run, rise - .35), (x0, run, rise - .35), (x0, run, rise), (x1, run, rise)], side)


def curved_stairs(g, r0, r1, a0, a1, rise, n, m="stone_trim", side="stone_wall", carpet=True, solid=False, th=.34):
    """Steps around the Z axis from angle a0 to a1 (CCW if a1 > a0), radii r0 (inner) .. r1 (outer)."""
    s = 1 if a1 > a0 else -1
    P = lambda r, a, z: (r * math.cos(a), r * math.sin(a), z)

    def F(q, mm, uvs=None):
        g.face(q if s > 0 else q[::-1], mm, uvs=None if uvs is None else (uvs if s > 0 else uvs[::-1]))
    dh, da = rise / n, (a1 - a0) / n
    rm = (r0 + r1) / 2
    for i in range(n):
        a, b, z = a0 + i * da, a0 + (i + 1) * da, i * dh
        nose = a - .03 / rm * s
        F([P(r1, a, z), P(r0, a, z), P(r0, a, z + dh), P(r1, a, z + dh)][::-1], m)
        F([P(r0, nose, z + dh), P(r1, nose, z + dh), P(r1, b, z + dh), P(r0, b, z + dh)], m)
        F([P(r1, nose, z + dh - .05), P(r0, nose, z + dh - .05), P(r0, nose, z + dh), P(r1, nose, z + dh)][::-1], m)
        b0 = 0 if solid else max(0, z - th)
        b1 = 0 if solid else max(0, z + dh - th)
        F([P(r1, a, b0), P(r1, b, b1), P(r1, b, z + dh), P(r1, a, z + dh)], side)
        F([P(r0, b, b1), P(r0, a, b0), P(r0, a, z + dh), P(r0, b, z + dh)], side)
        if not solid:
            F([P(r0, a, b0), P(r0, b, b1), P(r1, b, b1), P(r1, a, b0)], side)
        if carpet:
            c0, c1 = rm - (r1 - r0) * .3, rm + (r1 - r0) * .3
            e = .012
            dy = abs(da) * rm
            v = i * (dh + dy) / 1.6
            nn = nose - e / rm * s
            F([P(c1, nn, z), P(c0, nn, z), P(c0, nn, z + dh + e), P(c1, nn, z + dh + e)][::-1], "rug_runner",
              [(0, v), (0, v + dh / 1.6), (1, v + dh / 1.6), (1, v)][::1])
            F([P(c0, nn, z + dh + e), P(c1, nn, z + dh + e), P(c1, b, z + dh + e), P(c0, b, z + dh + e)], "rug_runner",
              [(0, v + dh / 1.6), (1, v + dh / 1.6), (1, v + (dh + dy) / 1.6), (0, v + (dh + dy) / 1.6)])
    z = rise
    F([P(r1, a1, z - th if not solid else 0), P(r0, a1, z - th if not solid else 0), P(r0, a1, z), P(r1, a1, z)], side)


def curve_line(r, a0, a1, rise, n, z0=0.0):
    return [(r * math.cos(a0 + (a1 - a0) * i / n), r * math.sin(a0 + (a1 - a0) * i / n), z0 + rise * i / n) for i in range(n + 1)]


def crenels(g, p0, p1, m="stone_ext", w=.8, gap=.6, h=.9, t=.4, cap=True):
    """Merlons along a straight horizontal line p0 -> p1 (3D points at the wall top)."""
    a, b = Vector(p0), Vector(p1)
    L = (b - a).length
    n = max(1, round((L + gap) / (w + gap)))
    k = L / (n * w + (n - 1) * gap)
    ang = math.atan2(b.y - a.y, b.x - a.x)
    g.push(a, rz=ang)
    x = 0
    for i in range(n):
        g.box((x, -t / 2, 0), (x + w * k, t / 2, h), m, skip="z")
        if cap:
            g.box((x - .05, -t / 2 - .05, h), (x + w * k + .05, t / 2 + .05, h + .1), "stone_trim", skip="z")
        x += (w + gap) * k
    g.pop()
