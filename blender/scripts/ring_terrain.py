"""Ground of the rings 2 to 4 -> assets/architecture/ringN_terrain.gltf (ground, closed border; ring 3 also its water).

blender -b --factory-startup -P blender/scripts/ring_terrain.py -- [ring2 ring3 ring4]
The shape is rings_shape.py; vertex colours are the splat weights of terrain.gdshader, see terrain.py.
"""
import os
import sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy
import numpy as np
import lib_geo as G
import outside_shape as S
import terrain as T
from rings_shape import RINGS, CELL, CHUNK


def build(r):
    G.reset()
    xs = np.arange(r.X[0], r.X[1] + .01, CELL)
    ys = np.arange(-r.Z[1], -r.Z[0] + .01, CELL)              # Blender y = -z
    X, Y = np.meshgrid(xs, ys)
    f = lambda x, y: r.ground(x, -y)
    Z = f(X, Y)
    e = .4
    N = np.stack([f(X - e, Y) - f(X + e, Y), f(X, Y - e) - f(X, Y + e), np.full_like(X, 2 * e)], -1)
    N /= np.linalg.norm(N, axis=-1, keepdims=True)
    C = r.splat(X, -Y, Z, N[..., 2])
    root = G.empty(r.id + "_terrain")
    m = T.terrain_material()
    objs = []
    nx, ny = len(xs) - 1, len(ys) - 1
    for a in range(0, ny, CHUNK):
        for b in range(0, nx, CHUNK):
            sy, sx = slice(a, min(a + CHUNK, ny) + 1), slice(b, min(b + CHUNK, nx) + 1)
            o = T.grid_mesh("terrain_%d_%d-col" % (b // CHUNK, a // CHUNK), xs[sx], ys[sy], Z[sy, sx], C[sy, sx], np.ones((ny, nx), bool)[a:a + CHUNK, b:b + CHUNK], m, 2.0, N[sy, sx])
            o.parent = root
            objs.append(o)
    x0, x1, z0, z1 = r.play
    P = [(x0, -z0), (x1, -z0), (x1, -z1), (x0, -z1), (x0, -z0)]
    walls = []
    for (ax, ay), (bx, by) in zip(P[:-1], P[1:]):
        q = [(ax, ay, -6), (bx, by, -6), (bx, by, 24), (ax, ay, 24)]
        walls += [q, q[::-1]]
    G.col_faces("border", walls, parent=root)
    if r.water is not None:
        wx, wy = np.arange(r.X[0], r.X[1] + .1, 2.0), np.arange(-r.Z[1], -r.Z[0] + .1, 2.0)
        A, B = np.meshgrid(wx, wy)
        g = f(A, B)
        depth = np.clip((r.water - g + .03) / 1.2, 0, 1) ** .6      # 8 bits in the game: ankle-deep water must not round to nothing
        low = g < .35
        mask = low[:-1, :-1] | low[1:, :-1] | low[:-1, 1:] | low[1:, 1:]
        w = T.grid_mesh("swamp_water", wx, wy, np.full_like(A, r.water), np.stack([depth] * 3, -1), mask, G.tex_material("M_moat", color=(.012, .022, .045), rough=.08), 4.0)
        w.parent = root
    G.export(os.path.join(T.OUT, r.id + "_terrain.gltf"), [root])
    print("RING", r.id, "tris", G.tris(objs), "chunks", len(objs), "y %.1f..%.1f" % (Z.min(), Z.max()))


for k in [a for a in sys.argv[sys.argv.index("--") + 1:]] or list(RINGS):
    build(RINGS[k])
