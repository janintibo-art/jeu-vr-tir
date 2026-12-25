"""Le chien zombie, modélisé dans Blender : un dogue décharné, flanc ouvert sur
les côtes, moitié du crâne à nu, crocs, yeux rouges. Un seul maillage avec un
squelette (20 os) : un seul objet à dessiner par chien.

Repère : y vers l'avant, z en haut, 0 = le sol, taille d'avant agrandissement
(ChienCorps.SIZE). Les os sont lus par scripts/enemies/chien.gd.
    python chien.py -- [dossier] [taille]
"""
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from atelier import *  # noqa: E402,F403

OUT = out_dir("chien")
random.seed(4)

material("pelage", ((0.10, 0.08, 0.065), (0.25, 0.185, 0.15)), (0.75, 0.95), (0, 0), 0.004, 0.3)
material("os", ((0.68, 0.58, 0.41), (0.46, 0.35, 0.21)), (0.5, 0.75), (0, 0), 0.002, 0.3, cracks=16.0)
material("plaie", ((0.34, 0.025, 0.018), (0.15, 0.01, 0.008)), (0.22, 0.4), (0, 0), 0.006, 0.4)
material("croc", ((0.72, 0.62, 0.42), (0.5, 0.38, 0.2)), (0.3, 0.5), (0, 0), 0.0005, 0.25)
material("truffe", ((0.03, 0.025, 0.025), (0.06, 0.045, 0.04)), (0.25, 0.4), (0, 0), 0.001, 0.0)
material("oeil", ((1, 0.05, 0), (1, 0.05, 0)), (1, 1), (0, 0), 0, 0, emit=(1.0, 0.04, 0.0))

A = np.array
LEGS = {
    "av": [(0.10, 0.23, 0.56), (0.108, 0.15, 0.36), (0.10, 0.20, 0.155), (0.10, 0.235, 0.035)],
    "ar": [(0.085, -0.31, 0.57), (0.105, -0.20, 0.375), (0.098, -0.41, 0.2), (0.098, -0.36, 0.035)],
}
LEGR = {"av": [0.066, 0.036, 0.024, 0.025], "ar": [0.088, 0.042, 0.021, 0.024]}
TAIL = [(0, -0.42, 0.66), (0, -0.55, 0.61), (0, -0.66, 0.49), (0, -0.7, 0.38)]
WOUND = A((0.13, 0.1, 0.57))


def side(P):
    X = P.copy()
    X[..., 0] = np.abs(X[..., 0])
    return X


def rib(i):
    y = 0.30 - i * 0.062
    k = math.sqrt(1.0 - ((y - 0.17) / 0.27) ** 2)      # suit la cage thoracique
    return [(0.015, y, 0.71 + 0.03 * k), (0.095 * k, y - 0.01, 0.565 + 0.125 * k), (0.132 * k, y - 0.022, 0.565 + 0.02 * k),
            (0.108 * k, y - 0.018, 0.565 - 0.095 * k), (0.05 * k, y + 0.005, 0.565 - 0.162 * k)]


def ribs(X):
    d = None
    for i in range(6):
        c = chain(X, rib(i), [0.012, 0.013, 0.013, 0.012, 0.01], 0.004)
        d = c if d is None else np.minimum(d, c)
    return d


def body(P):
    X = side(P)
    d = ell(X, (0, 0.17, 0.565), (0.125, 0.25, 0.185))
    d = smin(d, ell(X, (0, -0.1, 0.625), (0.078, 0.2, 0.085)), 0.09)
    d = smin(d, ell(X, (0, -0.31, 0.6), (0.105, 0.145, 0.115)), 0.07)
    d = smin(d, cap(P, (0, 0.27, 0.63), (0, 0.55, 0.775), 0.098, 0.07), 0.07)
    # Plaie : le flanc droit est creusé, les côtes restent.
    d = smax(d, -(ell(P, WOUND, (0.075, 0.16, 0.115))), 0.02)
    d = smin(d, ribs(X), 0.012)
    for k in range(17):                                        # échine
        y = 0.36 - k * 0.048
        z = float(np.interp(y, [-0.42, -0.31, -0.1, 0.05, 0.17, 0.3, 0.36], [0.68, 0.712, 0.708, 0.722, 0.748, 0.745, 0.76]))
        d = smin(d, np.linalg.norm(P - A((0, y, z)), axis=-1) - 0.018, 0.02)
    d = smin(d, cap(X, (0.05, 0.2, 0.73), (0.112, 0.24, 0.55), 0.03, 0.045), 0.03)    # omoplates
    d = smin(d, cap(X, (0.04, -0.27, 0.70), (0.075, -0.37, 0.64), 0.028, 0.03), 0.02)  # hanches saillantes
    for n in ("av", "ar"):
        d = smin(d, chain(X, LEGS[n], LEGR[n], 0.012), 0.03)
        x, y, z = LEGS[n][2]
        d = smin(d, np.linalg.norm(X - A((x, y - (0.012 if n == "ar" else 0), z)), axis=-1) - 0.029, 0.012)
        x, y, z = LEGS[n][3]
        d = smin(d, ell(X, (x, y + 0.02, 0.032), (0.034, 0.045, 0.028)), 0.015)
        for t in (-0.024, -0.008, 0.008, 0.024):
            d = smin(d, cap(X, (x + t, y + 0.035, 0.03), (x + t * 1.35, y + 0.075, 0.016), 0.0125, 0.011), 0.006)
    d = smin(d, chain(P, TAIL, [0.03, 0.02, 0.015, 0.007], 0.01), 0.02)
    # Peau fripée, tirée sur les os.
    d += 0.0035 * np.sin(P[..., 1] * 60 + 9 * P[..., 2]) * np.sin(P[..., 2] * 47 + P[..., 0] * 30)
    return d


H = A((0, 0.55, 0.78))          # pivot de la tête


def head(Q):
    P = Q - H
    X = side(P)
    d = ell(X, (0, 0.02, 0.02), (0.082, 0.105, 0.078))
    d = smin(d, cap(X, (0, 0.09, 0.0), (0, 0.29, -0.018), 0.058, 0.036), 0.035)
    d = smin(d, cap(X, (0.0, 0.10, 0.045), (0.0, 0.27, 0.01), 0.022, 0.02), 0.02)          # chanfrein
    d = smin(d, cap(X, (0.03, 0.095, 0.052), (0.066, 0.055, 0.045), 0.02, 0.018), 0.015)   # arcades
    d = smin(d, cap(X, (0.062, 0.09, -0.005), (0.085, -0.02, -0.01), 0.018, 0.02), 0.02)   # pommettes
    d = smin(d, cap(X, (0, -0.06, 0.05), (0, 0.03, 0.092), 0.022, 0.012), 0.02)            # crête
    d = smax(d, -ell(X, (0.062, 0.108, 0.026), (0.026, 0.028, 0.019)), 0.008)              # orbites
    d = smin(d, ell(X, (0, 0.31, 0.0), (0.024, 0.02, 0.018)), 0.008)
    d = smax(d, -(np.linalg.norm(X - A((0.012, 0.332, 0.0)), axis=-1) - 0.007), 0.004)
    # Babines retroussées : plis le long du museau.
    d += 0.0035 * np.sin(P[..., 1] * 150) * np.clip((P[..., 1] - 0.12) * 12, 0, 1) * np.clip(np.abs(P[..., 0]) * 40, 0, 1)
    # Oreille droite dressée, oreille gauche déchirée.
    for s, tip, r in ((1, (0.085, -0.05, 0.215), 0.032), (-1, (0.115, -0.05, 0.12), 0.03)):
        Y = P.copy()
        Y[..., 0] *= s
        e = cap(Y, (0.058, -0.015, 0.07), tip, r, 0.006)
        e = smax(e, -cap(Y, (0.066, 0.018, 0.09), (tip[0] + 0.005, tip[1] + 0.026, tip[2] + 0.005), r * 0.75, 0.006), 0.006)
        d = smin(d, e, 0.012)
    return d


J = [(0.055, 0.0, -0.045), (0.05, 0.08, -0.075), (0.024, 0.22, -0.115), (0.0, 0.262, -0.118)]


def jaw(Q):
    X = side(Q - H)
    d = chain(X, J, [0.022, 0.024, 0.017, 0.02], 0.015)
    d = smin(d, ell(X, (0, 0.13, -0.106), (0.034, 0.11, 0.012)), 0.015)
    return d


v, f = sdf_mesh(body, (-0.2, -0.74, -0.01), (0.2, 0.6, 0.86), 0.0075)
v, f = decimated(v, f, 3000)
corps = add("corps", v, f, "pelage", 1.0, 80)
Rn = lambda c: ribs(side(c))  # noqa: E731
wnd = lambda c, s=1.0: ell(c, WOUND, (0.10 * s, 0.17 * s, 0.128 * s)) < 0  # noqa: E731
paint(corps, [("plaie", lambda c: wnd(c, 1.04) | (ell(c, A((-0.1, -0.3, 0.55)), A((0.06, 0.07, 0.09))) < 0)),
              ("os", lambda c: wnd(c, 0.97) & (Rn(c) < 0.004))])
v, f = sdf_mesh(head, (-0.16, 0.42, 0.68), (0.16, 0.9, 1.02), 0.005)
v, f = decimated(v, f, 1300)
tete = add("tete", v, f, "pelage", 1.7, 80)


def bare(c):                      # moitié gauche du crâne à nu
    q = c - H
    return (q[:, 0] < -0.012 + 0.012 * np.sin(q[:, 1] * 60)) & (q[:, 1] > 0.015) & (q[:, 1] < 0.25) & (q[:, 2] > -0.02)


paint(tete, [("plaie", lambda c: (bare(c) & (np.abs((c - H)[:, 0] + 0.012) < 0.012)) | ((c - H)[:, 2] < -0.036)),
             ("os", lambda c: bare(c) & ((c - H)[:, 0] < -0.02)),
             ("truffe", lambda c: (c - H)[:, 1] > 0.3)])
v, f = sdf_mesh(jaw, (-0.1, 0.5, 0.6), (0.1, 0.86, 0.79), 0.005)
v, f = decimated(v, f, 360)
mach = add("machoire", v, f, "pelage", 1.4, 80)
paint(mach, [("plaie", lambda c: ((c - H)[:, 2] > -0.092) & ((c - H)[:, 1] > 0.05))])

RIG = {"corps": None, "tete": "tete", "machoire": "machoire", "croc_h": "tete", "croc_b": "machoire", "langue": "machoire", "oeil": "tete"}


def fang(name, p, q, r):
    p, q = Vector(H) + Vector(p), Vector(H) + Vector(q)
    tube(name, [p, p.lerp(q, 0.55), q], [r, r * 0.7, 0.0008], "croc", 5, 1.2, angle=80)


for s in (-1, 1):
    for y, x, ln, r in ((0.29, 0.012, 0.022, 0.006), (0.272, 0.028, 0.058, 0.0095), (0.235, 0.034, 0.026, 0.007), (0.2, 0.037, 0.03, 0.0075), (0.165, 0.041, 0.034, 0.0085), (0.13, 0.045, 0.026, 0.008)):
        fang("croc_h", (s * x, y, -0.038 - 0.06 * (0.29 - y) * 0), (s * x * 1.04, y + 0.004, -0.044 - ln), r)
    for y, x, ln, r in ((0.262, 0.01, 0.02, 0.0055), (0.248, 0.022, 0.05, 0.009), (0.2, 0.028, 0.024, 0.007), (0.165, 0.034, 0.028, 0.0075), (0.13, 0.04, 0.024, 0.0075)):
        z = -0.115 + (0.25 - y) * 0.27 + 0.008
        fang("croc_b", (s * x, y, z), (s * x * 1.05, y, z + ln), r)
    lathe("oeil", [(0.002, -0.0125), (0.008, -0.0095), (0.0122, 0.0), (0.008, 0.0095), (0.002, 0.0125)], "oeil", 10,
          Matrix.Translation(Vector(H) + Vector((s * 0.05, 0.1, 0.026))), 0.6, angle=80)
tube("langue", [Vector(H) + Vector(p) for p in ((0, 0.06, -0.08), (0.004, 0.16, -0.092), (0.018, 0.25, -0.098), (0.032, 0.285, -0.128))], [0.02, 0.021, 0.018, 0.006], "plaie", 6, 1.0, angle=80)

# ------------------------------------------------------------ squelette
BONES = [("bassin", (0, -0.3, 0.62), (0, -0.05, 0.63), None, 0.11), ("torse", (0, -0.05, 0.63), (0, 0.28, 0.64), "bassin", 0.13),
         ("cou", (0, 0.28, 0.64), (0, 0.54, 0.77), "torse", 0.08), ("tete", tuple(H), (0, 0.88, 0.77), "cou", 0.07),
         ("machoire", (0, 0.565, 0.735), (0, 0.8, 0.67), "tete", 0.02)]
for n, par in (("av", "torse"), ("ar", "bassin")):
    for s, c in ((1, "d"), (-1, "g")):
        p = [(s * x, y, z) for x, y, z in LEGS[n]]
        p[3] = (p[3][0], p[3][1] + 0.05, 0.03)
        for k in range(3):
            BONES.append((f"{n}_{c}{k + 1}", p[k], p[k + 1], par if k == 0 else f"{n}_{c}{k}", LEGR[n][k] * 0.8))
BONES += [("queue1", TAIL[0], TAIL[1], "bassin", 0.025), ("queue2", TAIL[1], TAIL[3], "queue1", 0.015)]


def auto_weights(P):
    """Poids selon la distance à chaque os (3 os au plus) ; tête à part."""
    W = np.zeros((len(P), len(BONES)))
    for i, (n, a, b, _, r) in enumerate(BONES):
        if n in ("tete", "machoire"):
            continue
        d = np.maximum(cap(P, a, b, r), 0) + 0.012
        if n[:3] in ("av_", "ar_"):
            wrong = (P[:, 0] * a[0]) < 0.0
            d = np.where(wrong, 9.0, d + (0.03 if n.endswith("1") else 0.0))
        W[:, i] = d ** -3.5
    # Le bout du cou suit la tête.
    t = np.clip((P[:, 1] - 0.46) / 0.08, 0, 1) * (P[:, 2] > 0.6)
    W /= W.sum(1, keepdims=True)
    W *= (1 - t)[:, None]
    W[:, 3] += t
    low = np.sort(W, 1)[:, -3][:, None]
    W[W < low] = 0
    return W / W.sum(1, keepdims=True)


for o in PARTS:
    nm = o.name.split(".")[0]
    P = np.array([p.co[:] for p in o.data.vertices])
    if nm == "corps":
        W = auto_weights(P)
    else:
        W = np.zeros((len(P), len(BONES)))
        W[:, [b[0] for b in BONES].index(RIG[nm])] = 1
    for i, b in enumerate(BONES):
        idx = np.nonzero(W[:, i] > 0.004)[0]
        g = o.vertex_groups.new(name=b[0])
        for j in idx:
            g.add([int(j)], float(W[j, i]), "REPLACE")
chien = join(PARTS, "Chien")
unwrap((chien,), 0.002)
print("[chien] triangles :", len(chien.data.polygons))
bake_all((chien,), OUT)

ad = bpy.data.armatures.new("Squelette")
arm = bpy.data.objects.new("Squelette", ad)
scene.collection.objects.link(arm)
bpy.context.view_layer.objects.active = arm
bpy.ops.object.mode_set(mode="EDIT")
for n, a, b, par, _ in BONES:
    e = ad.edit_bones.new(n)
    e.head, e.tail = a, b
    if par:
        e.parent = ad.edit_bones[par]
bpy.ops.object.mode_set(mode="OBJECT")
chien.parent = arm
chien.modifiers.new("arm", "ARMATURE").object = arm
export((chien,), OUT / "chien.glb", armature=arm)
print("[chien] terminé :", OUT)
