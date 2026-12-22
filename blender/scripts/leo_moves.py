"""Key poses of Leo's sword fight (used by build_leo.py). No Blender needed here.

Axes: front = -Y, his left = +X, up = +Z, metres. A key: t = time; hip = (x, y, height against standing, yaw); T = world
(yaw + = to his left, pitch + = forward, roll) of waist, chest, neck, head; L / R = foot (x, y, yaw) in the world; root = y
of the moving body in the world (the game moves him by it, so the feet do not slide); g, b, e = grip point, blade direction,
direction of the leading edge; pole = where the right elbow points; lh, lf, lp, lc = left fist, its fingers, palm, curl;
two = left hand on the grip; sh = shoulders (right forward, left forward, up) in degrees.
What a key does not say stays as in the key before.
"""

# the guard: left foot in front, sword low right pointing up at the enemy, left hand free
GUARD = dict(hip=(0.0, 0.0, -0.055, -24), T=((-24, 5, 0), (-28, 7, 0), (-12, 8, 0), (-2, 4, 0)),
             L=(0.12, -0.21, 6), R=(-0.13, 0.20, -48), sh=(6, 12, 0),
             g=(-0.25, -0.33, 1.10), b=(0.26, -0.66, 0.70), e=(0.0, -0.72, -0.68), pole=(-0.7, 0.5, -0.7),
             lh=(0.25, -0.31, 1.16), lf=(-0.45, -0.55, 0.70), lp=(-0.70, -0.35, -0.50), lc=0.45, two=0.0, root=0.0)

# block: the left palm holds up the rune shield, the sword stands across behind it
BLOCK = dict(GUARD, hip=(0, 0, -.085, -22), T=((-20, 6, 0), (-22, 8, 0), (-10, 8, 0), (0, 5, 0)), sh=(8, 24, 2),
             g=(-.24, -.36, 1.12), b=(.52, -.22, .82), e=(-.1, -.95, -.2), pole=(-.8, .4, -.6),
             lh=(.10, -.56, 1.33), lf=(.12, -.28, .95), lp=(.05, -.96, -.28), lc=.08)

# walking with the drawn sword
CARRY = dict(GUARD, T=((-8, 4, 0), (-10, 5, 0), (-5, 5, 0), (0, 3, 0)), hip=(0, 0, 0, 0), g=(-.33, -.20, 1.00),
             b=(.10, -.80, .30), e=(0, -.35, -.94), lh=(.30, -.22, 1.06))

# hit window, earliest next attack, end of the lock; seconds
TIMING = {"slash_1": dict(hit=(.15, .33), chain=.36, free=.50), "slash_2": dict(hit=(.12, .30), chain=.36, free=.48),
          "slash_3": dict(hit=(.19, .36), chain=.62, free=.72), "heavy": dict(hit=(.555, .74), chain=1.0, free=1.12),
          "lunge": dict(hit=(.14, .46), chain=.62, free=.74)}


def pchip(ts, vs, t):
    """Monotone cubic through the keys (no overshoot): vs are lists of floats."""
    n = len(ts)
    if t <= ts[0]:
        return list(vs[0])
    if t >= ts[-1]:
        return list(vs[-1])
    i = max(j for j in range(n - 1) if ts[j] <= t)
    h = ts[i + 1] - ts[i]
    u = (t - ts[i]) / h
    out = []
    for c in range(len(vs[0])):
        def slope(j):
            return (vs[j + 1][c] - vs[j][c]) / (ts[j + 1] - ts[j])

        def tang(j):
            if j == 0 or j == n - 1:
                return 0.0
            a, b = slope(j - 1), slope(j)
            if a * b <= 0:
                return 0.0
            w1, w2 = 2 * (ts[j + 1] - ts[j]) + (ts[j] - ts[j - 1]), (ts[j + 1] - ts[j]) + 2 * (ts[j] - ts[j - 1])
            return (w1 + w2) / (w1 / a + w2 / b)
        m0, m1 = tang(i), tang(i + 1)
        out.append((2 * u**3 - 3 * u**2 + 1) * vs[i][c] + (u**3 - 2 * u**2 + u) * h * m0 +
                   (-2 * u**3 + 3 * u**2) * vs[i + 1][c] + (u**3 - u**2) * h * m1)
    return out


def end(t, root):
    """Back in the guard, `root` further."""
    return dict(GUARD, t=t, root=root, L=(0.12, -0.21 + root, 6), R=(-0.13, 0.20 + root, -48))


def attacks():
    K = {}
    # 1: forehand, from the right shoulder down to the left hip
    K["slash_1"] = [
        dict(t=0),
        dict(t=.13, g=(-0.40, 0.03, 1.60), b=(-0.25, .75, .6), e=(-.35, -.55, .6), pole=(-.8, .3, -.3), hip=(0, .03, -.06, -36),
             T=((-40, 1, 0), (-52, 0, 4), (-24, 4, 0), (-6, 4, 0)), sh=(-12, 18, 6), lh=(.20, -.42, 1.28), root=0),
        dict(t=.215, g=(-0.16, -0.50, 1.34), b=(-.25, -.92, .30), e=(.75, -.35, -.55), pole=(-.7, .3, -.6), hip=(0, -.05, -.10, -12),
             T=((-8, 10, 0), (-2, 14, 0), (-2, 10, 0), (-2, 6, 0)), sh=(16, 0, 0), lh=(.34, -.22, 1.16), root=-.18,
             L=(.13, -.50, 4)),
        dict(t=.29, g=(.19, -.43, 1.00), b=(.80, -.42, -.42), e=(.1, .8, -.6), pole=(-.6, .1, -.8), hip=(0, -.05, -.13, 6),
             T=((16, 14, 0), (32, 18, -3), (16, 12, 0), (4, 8, 0)), sh=(26, -14, 0), lh=(.40, .02, 1.10), root=-.32,
             L=(.13, -.60, 4)),
        dict(t=.37, g=(.25, -.29, .97), b=(.82, .28, -.35), e=(-.35, .93, 0), T=((20, 13, 0), (38, 16, -3), (18, 12, 0), (4, 8, 0)),
             lh=(.42, .10, 1.08), root=-.36, R=(-.13, .10, -48)),
        end(.62, -.38)]
    # 2: backhand, from the left hip up to the right
    K["slash_2"] = [
        dict(t=0, g=(.25, -.29, 1.00), b=(.80, .38, -.10), e=(.42, -.88, .0), hip=(0, 0, -.09, 4),
             T=((18, 9, 0), (34, 12, 0), (16, 10, 0), (4, 6, 0)), sh=(24, -8, 0), lh=(.42, .05, 1.10), pole=(-.6, .0, -.8)),
        dict(t=.10, g=(.22, -.22, 1.16), b=(.70, .70, .10), e=(.65, -.72, .3), hip=(0, .02, -.09, 12),
             T=((28, 6, 0), (48, 7, 0), (22, 8, 0), (4, 5, 0)), pole=(-.6, -.2, -.6), root=0),
        dict(t=.18, g=(.02, -.53, 1.24), b=(.12, -.98, .12), e=(-.97, -.12, .15), hip=(0, -.05, -.10, -8),
             T=((4, 9, 0), (4, 11, 0), (2, 9, 0), (0, 6, 0)), sh=(12, 0, 0), lh=(.38, .02, 1.16), pole=(-.7, .2, -.6), root=-.18,
             L=(.13, -.45, 4)),
        dict(t=.255, g=(-.40, -.38, 1.36), b=(-.88, -.25, .38), e=(-.2, .9, .35), hip=(0, -.05, -.10, -26),
             T=((-26, 6, 0), (-44, 5, 2), (-20, 6, 0), (-4, 5, 0)), sh=(-10, 14, 4), lh=(.30, -.25, 1.18), pole=(-.6, .5, -.6),
             root=-.29, L=(.13, -.52, 4)),
        dict(t=.33, g=(-.47, -.15, 1.40), b=(-.66, .64, .38), e=(.6, .75, -.2), T=((-32, 4, 0), (-54, 3, 2), (-24, 5, 0), (-4, 5, 0)),
             root=-.32),
        end(.60, -.34)]
    # 3: over the head, straight down, with a long step
    K["slash_3"] = [
        dict(t=0, g=(-.44, -.12, 1.42), b=(-.60, .66, .45), e=(.5, -.2, .8), hip=(0, .0, -.06, -30),
             T=((-30, 3, 0), (-48, 2, 0), (-20, 5, 0), (-4, 5, 0)), sh=(-8, 12, 4)),
        dict(t=.17, g=(-.20, -.04, 1.86), b=(-.12, .76, .62), e=(.0, -.62, .76), hip=(0, .06, -.03, -24),
             T=((-24, -6, 0), (-30, -10, 0), (-14, -2, 0), (-3, 2, 0)), sh=(-6, 16, 16), lh=(.20, -.46, 1.42), lc=.2,
             pole=(-.8, -.2, .1), root=.02),
        dict(t=.255, g=(-.12, -.50, 1.58), b=(-.06, -.80, .60), e=(.04, -.60, -.80), hip=(0, -.04, -.13, -14),
             T=((-12, 12, 0), (-12, 18, 0), (-6, 12, 0), (0, 8, 0)), sh=(14, 4, 8), lh=(.36, -.22, 1.20), pole=(-.7, .2, -.5),
             root=-.28, L=(.14, -.68, 4)),
        dict(t=.32, g=(-.02, -.56, .98), b=(.02, -.90, -.44), e=(.0, .44, -.90), hip=(0, -.08, -.24, -6),
             T=((2, 26, 0), (8, 36, 0), (4, 24, 0), (0, 14, 0)), sh=(20, -10, -4), lh=(.42, .06, 1.00), root=-.50, L=(.14, -.90, 4)),
        dict(t=.40, g=(.02, -.50, .88), b=(.06, -.84, -.54), hip=(0, -.08, -.27, -5), T=((4, 29, 0), (11, 40, 0), (6, 26, 0), (0, 15, 0)),
             root=-.55, lh=(.44, .10, .98)),
        dict(t=.52, g=(.02, -.49, .88), root=-.56, R=(-.13, .02, -48)),
        end(.85, -.58)]
    # heavy: both hands, a leap, down to the ground
    K["heavy"] = [
        dict(t=0),
        dict(t=.16, g=(-.30, -.05, 1.10), b=(-.30, .50, -.80), e=(-.3, .75, .58), hip=(0, .06, -.13, -34),
             T=((-34, 8, 0), (-46, 10, 0), (-20, 8, 0), (-4, 6, 0)), pole=(-.8, .5, -.2), two=.0, lh=(.14, -.42, 1.10)),
        dict(t=.42, g=(-.04, .04, 1.90), b=(-.02, .92, -.10), e=(0, .10, .92), hip=(0, .10, -.03, -12),
             T=((-10, -9, 0), (-10, -15, 0), (-5, -6, 0), (0, 0, 0)), sh=(4, 4, 18), pole=(-.9, -.3, .2), two=1.0, root=.03),
        dict(t=.54, g=(-.04, .08, 1.91), b=(-.02, .90, -.24), e=(0, .24, .90), hip=(0, .11, -.02, -12),
             T=((-10, -11, 0), (-10, -19, 0), (-5, -8, 0), (0, -2, 0)), root=.03, L=(.12, -.25, 6)),
        dict(t=.625, g=(-.03, -.44, 1.66), b=(0, -.60, .80), e=(0, -.80, -.60), hip=(0, -.02, -.10, -8),
             T=((-4, 14, 0), (-4, 20, 0), (-2, 14, 0), (0, 8, 0)), sh=(14, 14, 8), pole=(-.8, .2, -.4), root=-.34, L=(.15, -.80, 4)),
        dict(t=.69, g=(0, -.56, .84), b=(0, -.90, -.44), e=(0, .44, -.90), hip=(0, -.06, -.30, -4),
             T=((0, 32, 0), (2, 46, 0), (0, 30, 0), (0, 16, 0)), sh=(20, 20, -4), root=-.62, L=(.15, -1.02, 4)),
        dict(t=.76, g=(.01, -.52, .70), b=(0, -.86, -.50), hip=(0, -.06, -.34, -4),
             T=((0, 35, 0), (2, 51, 0), (0, 33, 0), (0, 17, 0)), root=-.66),
        dict(t=.96, g=(.01, -.51, .71), root=-.67, R=(-.13, -.10, -48), two=1.0),
        end(1.30, -.70)]
    # parry: the shield hand throws the attack aside, the sword is ready to strike
    K["parry"] = [
        dict(BLOCK, t=0),
        dict(BLOCK, t=.07, lh=(.02, -.60, 1.36), lf=(.35, -.25, .90), lp=(.55, -.80, .1), hip=(0, -.06, -.09, -8),
             T=((-2, 9, 0), (6, 11, 0), (4, 8, 0), (0, 5, 0)), sh=(0, 26, 4)),
        dict(BLOCK, t=.17, lh=(.52, -.34, 1.42), lf=(.55, -.35, .75), lp=(.70, -.60, .2), lc=.05, hip=(0, -.05, -.09, 6),
             T=((10, 5, 0), (26, 4, 0), (12, 6, 0), (0, 4, 0)), g=(-.40, -.16, 1.30), b=(-.35, .30, .88), e=(.0, -.93, .32),
             pole=(-.8, .4, -.4), sh=(-6, 0, 6)),
        dict(t=.30, lh=(.50, -.30, 1.40), hip=(0, -.03, -.08, 2), T=((6, 5, 0), (20, 4, 0), (10, 6, 0), (0, 4, 0)),
             g=(-.42, -.12, 1.32)),
        end(.55, 0)]
    # the block is hit: pushed half a step back, the shield gives way
    K["block_hit"] = [
        dict(BLOCK, t=0),
        dict(BLOCK, t=.07, lh=(.10, -.36, 1.26), g=(-.20, -.26, 1.16), hip=(0, .10, -.12, -26),
             T=((-26, -5, 0), (-32, -6, 0), (-14, 2, 0), (0, 8, 0)), root=.10),
        dict(BLOCK, t=.20, lh=(.10, -.42, 1.28), g=(-.21, -.32, 1.18), hip=(0, .06, -.11, -25), root=.20, R=(-.14, .38, -48)),
        dict(BLOCK, t=.38, root=.22, R=(-.14, .42, -48), L=(.12, .01, 6))]
    return K
