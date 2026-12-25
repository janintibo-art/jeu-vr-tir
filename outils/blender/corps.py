"""Deux morts faits dans Blender, sur les mêmes images : « Noye » flotte dans les
cuves du laboratoire, « Pendu » pend par le cou dans la gorge rouge du grand
huit. Repère : y vers l'avant (le visage), z en haut, 0 = le milieu du torse.
    python corps.py -- [dossier] [taille]
"""
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from atelier import *  # noqa: E402,F403

OUT = out_dir("corps")
material("peau", ((0.36, 0.34, 0.27), (0.2, 0.21, 0.17)), (0.45, 0.65), (0, 0), 0.003, 0.32)
material("plaie", ((0.32, 0.02, 0.015), (0.14, 0.008, 0.007)), (0.2, 0.4), (0, 0), 0.006, 0.5)
material("os", ((0.68, 0.58, 0.41), (0.46, 0.35, 0.21)), (0.5, 0.75), (0, 0), 0.002, 0.3)
material("noir", ((0.012, 0.006, 0.005), (0.03, 0.01, 0.008)), (0.4, 0.6), (0, 0), 0.001, 0.0)
material("linge", ((0.075, 0.062, 0.05), (0.035, 0.03, 0.026)), (0.9, 1.0), (0, 0), 0.007, 0.2)
material("fer", ((0.13, 0.12, 0.115), (0.30, 0.115, 0.045)), (0.42, 0.88), (0.6, 0.1), 0.003, 0.2)
A = np.array


def human(P, pose, k=0.03):
    """Corps décharné. pose : positions des articulations (bras et jambes g / d)."""
    d = ell(P, (0, 0.01, 0.16), (0.155, 0.105, 0.2))                 # cage thoracique
    d = smin(d, ell(P, (0, 0.0, -0.08), (0.105, 0.07, 0.16)), 0.06)  # ventre creux
    d = smin(d, ell(P, (0, -0.01, -0.24), (0.145, 0.095, 0.1)), 0.06)
    X = P.copy()
    X[..., 0] = np.abs(X[..., 0])
    d = smin(d, cap(X, (0.03, 0.05, 0.31), (0.17, 0.0, 0.32), 0.025, 0.04), 0.03)
    for i in range(5):                                               # côtes
        z = 0.24 - i * 0.05
        w = 0.15 - 0.006 * i
        d = smin(d, chain(X, [(0.02, 0.108, z - 0.02), (w * 0.72, 0.08, z - 0.035), (w, 0.0, z)], [0.008, 0.01, 0.009], 0.005), 0.01)
    d = smin(d, cap(P, (0, -0.01, 0.32), pose["cou"], 0.05, 0.046), 0.03)
    for s in ("g", "d"):
        d = smin(d, chain(P, pose["bras_" + s], [0.046, 0.034, 0.024], 0.02), 0.03)
        d = smin(d, chain(P, pose["jambe_" + s], [0.08, 0.045, 0.029], 0.025), 0.04)
        a, b = Vector(pose["bras_" + s][1]), Vector(pose["bras_" + s][2])
        u = (b - a).normalized()
        n = u.cross(Vector((0, 1, 0))).normalized()
        d = smin(d, cap(P, b, b + u * 0.075, 0.024, 0.028), 0.012)
        for t in (-0.024, -0.008, 0.008, 0.024):
            q = b + u * 0.08 + n * t
            r = q + u * 0.05 + n * t * 0.3 + Vector((0, 0.012, 0))
            d = smin(d, chain(P, [q, r, r + u * 0.03 + Vector((0, 0.018, 0))], [0.0095, 0.0085, 0.007], 0.004), 0.008)
        a, b = Vector(pose["jambe_" + s][1]), Vector(pose["jambe_" + s][2])
        d = np.where((P[..., 2] < -0.19) & (P[..., 2] > -0.62), d - 0.006, d)
        tip = b + pose["pied"]
        d = smin(d, cap(P, b + Vector((0, -0.02, -0.03)), tip, 0.034, 0.024), 0.025)
    return d


def face(P, M):
    """Tête : M place la tête (repère local : y = visage)."""
    I = np.array(M.inverted())
    Q = P @ I[:3, :3].T + I[:3, 3]
    X = Q.copy()
    X[..., 0] = np.abs(X[..., 0])
    d = ell(X, (0, -0.01, 0.03), (0.074, 0.094, 0.09))
    d = smin(d, ell(X, (0, 0.03, -0.045), (0.05, 0.058, 0.075)), 0.035)
    d = smin(d, cap(X, (0.01, 0.083, 0.03), (0.05, 0.065, 0.028), 0.013), 0.015)
    d = smin(d, cap(X, (0.05, 0.05, -0.012), (0.066, 0.0, 0.0), 0.014), 0.018)
    d = smin(d, cap(X, (0, 0.088, 0.015), (0, 0.108, -0.022), 0.008, 0.012), 0.012)
    d = smin(d, ell(X, (0.074, -0.005, 0.0), (0.01, 0.02, 0.032)), 0.006)
    d = smax(d, -ell(X, (0.03, 0.093, 0.008), (0.019, 0.028, 0.013)), 0.008)
    d = smax(d, -ell(X, (0, 0.095, -0.075), (0.022, 0.045, 0.026)), 0.008)    # bouche ouverte
    return d


def inside(M, c, r):
    I = np.array(M.inverted())
    return lambda P: ell(P @ I[:3, :3].T + I[:3, 3], c, r) < 0


def rot(x=0, y=0, z=0):
    return Matrix.Rotation(z, 4, "Z") @ Matrix.Rotation(y, 4, "Y") @ Matrix.Rotation(x, 4, "X")


POSES = {
    # Flotte, un peu recroquevillé, bras écartés, tête penchée en avant.
    "Noye": {"cou": (0.005, 0.03, 0.4), "tete": Matrix.Translation((0.01, 0.07, 0.475)) @ rot(-0.55, 0.15, 0.2), "tris": 1500,
             "bras_g": [(-0.18, 0.0, 0.3), (-0.31, 0.06, 0.09), (-0.25, 0.22, -0.08)],
             "bras_d": [(0.18, 0.0, 0.3), (0.29, -0.02, 0.06), (0.33, 0.14, -0.14)],
             "jambe_g": [(-0.08, 0.0, -0.28), (-0.12, 0.2, -0.62), (-0.1, 0.02, -0.98)],
             "jambe_d": [(0.08, 0.0, -0.28), (0.1, 0.06, -0.69), (0.12, -0.14, -1.05)], "pied": Vector((0, 0.07, -0.12))},
    # Pend par le cou : tête cassée sur le côté, membres mous.
    "Pendu": {"cou": (0.02, 0.0, 0.42), "tete": Matrix.Translation((0.065, 0.025, 0.49)) @ rot(-0.45, 0.55, -0.25), "tris": 2400,
              "bras_g": [(-0.18, 0.0, 0.29), (-0.215, -0.01, 0.0), (-0.2, 0.05, -0.25)],
              "bras_d": [(0.18, 0.0, 0.29), (0.225, 0.0, 0.0), (0.215, 0.06, -0.25)],
              "jambe_g": [(-0.08, 0.0, -0.28), (-0.085, 0.03, -0.7), (-0.075, -0.02, -1.1)],
              "jambe_d": [(0.08, 0.0, -0.28), (0.09, 0.05, -0.69), (0.07, -0.03, -1.08)], "pied": Vector((0, 0.06, -0.13))},
}
objs = []
for n, (name, ps) in enumerate(POSES.items()):
    M = ps["tete"]
    parts = []
    v, f = sdf_mesh(lambda P: human(P, ps), (-0.42, -0.3, -1.3), (0.42, 0.36, 0.46), 0.012)
    v, f = decimated(v, f, int(ps["tris"] * 0.68))
    ob = add("corps", v, f, "peau", 1.0, 80, parts)
    # Pantalon en loques : une jambe plus courte que l'autre.
    def cloth(c):
        low = np.where(c[:, 0] > 0, -0.9, -0.66) + 0.05 * np.sin(c[:, 0] * 90 + c[:, 1] * 60)
        return (c[:, 2] < -0.17) & (c[:, 2] > low) & ((np.abs(c[:, 0]) < 0.17) | (c[:, 2] < -0.35))
    zones = [("linge", cloth)]
    if name == "Pendu":
        zones.append(("plaie", lambda c: ell(c, A((0.035, 0.07, 0.0)), (0.075, 0.08, 0.105)) < 0.0))
    paint(ob, zones)
    c0 = np.array(M.translation)
    v, f = sdf_mesh(lambda P: face(P, M), tuple(c0 - 0.17), tuple(c0 + 0.17), 0.0065)
    v, f = decimated(v, f, int(ps["tris"] * 0.32))
    hd = add("tete", v, f, "peau", 1.8, 80, parts)
    eyes = [inside(M, (s * 0.03, 0.088, 0.008), (0.021, 0.032, 0.015)) for s in (-1, 1)]
    mouth = inside(M, (0, 0.09, -0.075), (0.024, 0.045, 0.028))
    paint(hd, [("noir", lambda c: eyes[0](c) | eyes[1](c) | mouth(c))])
    if name == "Pendu":
        # Boyaux qui pendent et chaîne autour du cou (elle monte vers le plafond).
        for j, (x, ln) in enumerate(((0.075, 0.24), (0.045, 0.13), (0.005, 0.17))):
            pts = [(x + 0.018 * math.sin(k * 1.5 + j), 0.075 + 0.02 * math.sin(k * 0.9 + j), -0.02 - ln * k / 8) for k in range(9)]
            tube("boyau", pts, [0.016 + 0.003 * (k % 2) for k in range(8)] + [0.005], "plaie", 6, 0.9, angle=80, group=parts)
        ring = [(0.02 + 0.062 * math.cos(t), 0.002 + 0.062 * math.sin(t), 0.405 + 0.012 * math.cos(t + 2)) for t in [math.tau * k / 14 for k in range(14)]]
        tube("collier", ring, [0.012] * 14, "fer", 6, 1.0, closed=True, angle=80, group=parts)
        tube("attache", [(-0.03, -0.055, 0.41), (-0.03, -0.085, 0.52), (0.0, -0.06, 0.66), (0, -0.0, 0.76)], [0.012] * 4, "fer", 6, 0.9, angle=80, group=parts)
    ob = join(parts, name)
    ob.location = (n * 3.0, 0, 0)       # pas d'ombre de l'un sur l'autre
    objs.append(ob)
unwrap(objs, 0.002)
print("[corps] triangles :", [len(o.data.polygons) for o in objs])
bake_all(objs, OUT)
for o in objs:
    o.location = (0, 0, 0)
export(objs, OUT / "corps.glb")
print("[corps] terminé :", OUT)
