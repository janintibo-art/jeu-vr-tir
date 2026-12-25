"""La Bête de la gorge rouge, boss du grand huit : un géant à six bras, crâne
cornu à nu, gueule fendue, qui court dans le tunnel devant le wagon.

Repère : y vers l'avant (vers le wagon), z en haut, 0 = le rail, en mètres.
Le tunnel fait 10 m de large et 7 m de haut. Les os sont lus par
scripts/enemies/bete.gd. Les six yeux et le coeur ne sont pas dans le modèle :
le jeu les pose lui-même (EYES dans bete.gd = les orbites ci-dessous).
    python bete.py -- [dossier] [taille]
"""
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from atelier import *  # noqa: E402,F403

OUT = out_dir("bete")
random.seed(8)

material("peau", ((0.185, 0.125, 0.10), (0.065, 0.036, 0.032)), (0.42, 0.68), (0, 0), 0.03, 0.18)
material("os", ((0.66, 0.55, 0.38), (0.38, 0.27, 0.15)), (0.5, 0.75), (0, 0), 0.012, -0.16, cracks=3.0)
material("plaie", ((0.36, 0.022, 0.015), (0.13, 0.008, 0.006)), (0.18, 0.36), (0, 0), 0.03, 0.4)
material("croc", ((0.74, 0.62, 0.40), (0.42, 0.29, 0.14)), (0.25, 0.45), (0, 0), 0.004, -0.1)
material("griffe", ((0.05, 0.04, 0.035), (0.13, 0.10, 0.08)), (0.25, 0.45), (0, 0), 0.004, -0.2)
material("gorge", ((0.5, 0.03, 0.01), (0.2, 0.01, 0.005)), (0.2, 0.3), (0, 0), 0.02, 0.0, emit=(0.30, 0.02, 0.0))

A = np.array
H = A((0, 1.35, 2.75))                    # pivot de la tête
EYES = [((0.36, 0.86, 0.22), 0.17), ((0.60, 0.60, 0.42), 0.135), ((0.23, 0.74, 0.58), 0.115)]
LIMBS = {                                 # épaule, coude, poignet, main
    "haut": [(0.85, 0.15, 3.15), (2.75, 0.05, 4.35), (4.15, 0.75, 3.35), (4.5, 1.15, 2.75)],
    "bas": [(0.80, -0.85, 2.35), (2.55, -0.95, 2.95), (3.35, -0.25, 0.95), (3.5, 0.1, 0.3)],
    "arr": [(0.55, -2.55, 2.05), (2.0, -2.9, 3.0), (2.75, -2.6, 0.9), (2.85, -2.2, 0.28)],
}
LR = {"haut": [0.36, 0.19, 0.13, 0.14], "bas": [0.30, 0.165, 0.115, 0.13], "arr": [0.30, 0.15, 0.10, 0.12]}
FWD = {"haut": A((0.12, 0.55, -0.83)), "bas": A((0.1, 0.95, -0.25)), "arr": A((0.1, 0.95, -0.25))}
SPINE = [(0, -2.6, 2.25), (0, -3.5, 2.2), (0, -4.4, 1.75), (0, -5.2, 1.3)]


def side(P):
    X = P.copy()
    X[..., 0] = np.abs(X[..., 0])
    return X


def rib(i):
    y = 0.35 - i * 0.30
    k = 1.0 - 0.07 * i
    return [(0.05, y, 3.42 - 0.08 * i), (0.72 * k, y - 0.03, 3.12 - 0.09 * i), (0.98 * k, y - 0.08, 2.5 - 0.07 * i),
            (0.72 * k, y - 0.02, 1.9 + 0.02 * i), (0.22 * k, y + 0.05, 1.66 + 0.05 * i)]


def ribs(X):
    d = None
    for i in range(7):
        c = chain(X, rib(i), [0.075, 0.08, 0.08, 0.07, 0.06], 0.03)
        d = c if d is None else np.minimum(d, c)
    return d


def fingers(n):
    """4 doigts : articulations (paume, phalange, bout) du côté droit."""
    p, f = A(LIMBS[n][3]), FWD[n] / np.linalg.norm(FWD[n])
    across = np.cross(f, A((1.0, 0, 0)) if n == "haut" else A((0, 0, 1.0)))
    across /= np.linalg.norm(across)
    lift = A((-0.10, 0, 0)) if n == "haut" else A((0, 0, 0.10))
    out = []
    for k, a in enumerate((-0.75, -0.25, 0.25, 0.8)):
        d = f + across * a * 0.9
        d /= np.linalg.norm(d)
        ln = (0.36, 0.44, 0.42, 0.32)[k]
        q = p + d * ln + lift
        t = q + d * ln * 0.85 - lift * 2.2
        out.append((p + d * 0.08, q, t, d))
    return out


# Petits bras humains qui poussent sur l'échine : ceux qu'elle a mangés.
ARMS = []
for s, y, z, u, v in ((1, 0.55, 3.45, 0.5, 0.75), (-1, 0.75, 3.35, 0.7, 0.62), (1, -0.3, 3.5, 0.25, 0.95),
                      (-1, -0.7, 3.4, 0.35, 0.9), (1, -1.5, 3.05, 0.55, 0.8), (-1, -1.9, 2.9, 0.4, 0.85), (-1, 0.1, 3.55, 0.15, 1.0)):
    a = A((s * 0.32, y, z))
    b = a + A((s * u * 0.42, 0.10, v * 0.42))
    c = b + A((s * u * 0.10, 0.36, v * 0.22))
    ARMS.append((a, b, c))


def body(P):
    X = side(P)
    d = ell(X, (0, -0.45, 2.6), (0.92, 1.25, 0.88))
    d = smin(d, ell(X, (0, -1.9, 2.4), (0.52, 1.0, 0.5)), 0.4)
    d = smin(d, ell(X, (0, -2.65, 2.2), (0.66, 0.62, 0.52)), 0.3)
    d = smin(d, cap(P, (0, 0.2, 2.95), (0, 1.3, 2.8), 0.62, 0.42), 0.3)
    # Ventre ouvert : la cage est creusée dessous et sur les flancs.
    d = smax(d, -ell(X, (0.62, -0.75, 2.2), (0.55, 0.85, 0.62)), 0.1)
    d = smin(d, ribs(X), 0.05)
    d = smin(d, chain(P, SPINE, [0.36, 0.25, 0.16, 0.05], 0.1), 0.2)
    for k in range(26):                                      # échine hérissée
        y = 0.9 - k * 0.235
        z = float(np.interp(y, [-5.0, -4.4, -3.5, -2.6, -1.9, -0.45, 0.9], [1.45, 1.9, 2.42, 2.68, 2.86, 3.45, 3.3]))
        h = 0.34 * math.sin(math.pi * min(1.0, (k + 3) / 24)) + 0.06
        d = smin(d, cap(P, (0, y, z - 0.08), (0, y - 0.16, z + h), 0.10, 0.02), 0.05)
    for n in LIMBS:
        d = smin(d, chain(X, LIMBS[n], LR[n], 0.05), 0.16)
        a, b = A(LIMBS[n][0]), A(LIMBS[n][1])
        d = smin(d, cap(X, a * 0.75 + b * 0.25, a * 0.3 + b * 0.7, LR[n][0] * 0.78, LR[n][1] * 1.2), 0.1)   # muscle
        b, c = A(LIMBS[n][1]), A(LIMBS[n][2])
        d = smin(d, cap(X, b * 0.9 + c * 0.1, b * 0.45 + c * 0.55, LR[n][1] * 1.35, LR[n][2] * 1.1), 0.08)
        d = smin(d, np.linalg.norm(X - b, axis=-1) - LR[n][1] * 1.3, 0.06)
        for f in fingers(n):
            d = smin(d, chain(X, f[:3], [0.085, 0.07, 0.05], 0.02), 0.04)
    for a, b, c in ARMS:
        d = smin(d, chain(P, [a, b, c], [0.085, 0.055, 0.042], 0.02), 0.07)
        for t in (-0.05, -0.017, 0.017, 0.05):
            d = smin(d, cap(P, c, c + A((t * 1.5, 0.13, 0.06 - abs(t))), 0.024, 0.014), 0.015)
    # Peau fripée, tendons.
    d += 0.018 * np.sin(P[..., 1] * 11 + 3 * P[..., 2]) * np.sin(P[..., 2] * 9 + P[..., 0] * 7)
    return d


def head(Q):
    P = Q - H
    X = side(P)
    d = ell(X, (0, 0.10, 0.34), (0.74, 0.80, 0.62))
    d = smin(d, cap(X, (0.0, 0.55, 0.12), (0, 1.22, -0.10), 0.46, 0.27), 0.22)
    d = smin(d, cap(X, (0.34, 0.80, -0.10), (0.16, 1.32, -0.20), 0.17, 0.13), 0.1)          # mâchoire du haut
    d = smin(d, cap(X, (0.10, 0.95, 0.52), (0.72, 0.62, 0.72), 0.13, 0.12), 0.08)           # arcades
    d = smin(d, cap(X, (0.52, 0.72, 0.0), (0.80, 0.05, 0.02), 0.13, 0.16), 0.1)            # pommettes
    d = smin(d, cap(X, (0, -0.35, 0.80), (0, 0.72, 0.86), 0.12, 0.06), 0.1)                 # crête
    for c, r in EYES:
        c = A(c)
        d = smin(d, np.linalg.norm(X - (c - A((0, 0.05, 0))), axis=-1) - r * 1.38, 0.05)
        d = smax(d, -(np.linalg.norm(X - (c + A((0, 0.07, 0.0))), axis=-1) - r * 1.18), 0.03)
    d = smax(d, -cap(X, (0.085, 1.42, 0.06), (0.05, 1.1, 0.16), 0.085, 0.03), 0.03)          # narines
    d = smax(d, -ell(X, (0, 0.55, -0.30), (0.40, 0.95, 0.20)), 0.05)                         # palais
    d += 0.010 * np.sin(P[..., 1] * 34) * np.clip((P[..., 1] - 0.6) * 4, 0, 1)
    return d


J = [(0.60, 0.0, -0.22), (0.52, 0.45, -0.46), (0.30, 1.0, -0.62), (0.0, 1.24, -0.62)]


def jaw(Q):
    X = side(Q - H)
    d = chain(X, J, [0.19, 0.17, 0.14, 0.16], 0.08)
    return smin(d, ell(X, (0, 0.55, -0.62), (0.40, 0.62, 0.08)), 0.08)


print("[bete] formes...", flush=True)
v, f = sdf_mesh(body, (-5.0, -5.6, -0.1), (5.0, 2.2, 4.9), 0.05)
v, f = decimated(v, f, 8200)
corps = add("corps", v, f, "peau", 1.0, 80)
Rn = lambda c: ribs(side(c))  # noqa: E731


def limb_wound(c, n, t0, t1, i, s):
    """Peau arrachée le long d'un membre."""
    a, b = A(LIMBS[n][i]), A(LIMBS[n][i + 1])
    p = a + (b - a) * (t0 + t1) / 2 + A((0, 0.12, 0.05))
    p[0] *= s
    return np.linalg.norm(c - p, axis=1) < np.linalg.norm(b - a) * (t1 - t0) / 2


wnd = lambda c, k=1.0: ell(side(c), (0.62, -0.75, 2.25), (0.72 * k, 1.0 * k, 0.78 * k)) < 0  # noqa: E731
paint(corps, [("plaie", lambda c: wnd(c, 1.04) | limb_wound(c, "haut", 0.3, 0.75, 1, 1) | limb_wound(c, "haut", 0.2, 0.6, 0, -1)
               | limb_wound(c, "bas", 0.25, 0.7, 1, -1) | ((c[:, 1] > 1.0) & (np.abs(c[:, 0]) < 0.5))),
              ("os", lambda c: wnd(c, 0.98) & (Rn(c) < 0.03)),
              ("os", lambda c: (c[:, 1] < -3.0) & (np.abs(c[:, 0]) < 0.6) & (c[:, 2] > 1.2))])
v, f = sdf_mesh(head, (-1.05, 0.4, 2.0), (1.05, 2.95, 3.95), 0.028)
v, f = decimated(v, f, 3600)
tete = add("tete", v, f, "os", 1.75, 80)


def socket(c):
    q = side(c - H)
    m = np.zeros(len(q), bool)
    for e, r in EYES:
        m |= np.linalg.norm(q - A(e) - A((0, 0.05, 0)), axis=1) < r * 1.25
    return m


paint(tete, [("peau", lambda c: ((c - H)[:, 0] + 0.10 * np.sin((c - H)[:, 1] * 9) > 0.18) & ((c - H)[:, 2] > -0.02)),
             ("plaie", lambda c: np.abs((c - H)[:, 0] + 0.10 * np.sin((c - H)[:, 1] * 9) - 0.16) < 0.055),
             ("plaie", lambda c: (c - H)[:, 1] < 0.0), ("plaie", socket),
             ("gorge", lambda c: ((c - H)[:, 2] < -0.13) & (np.abs((c - H)[:, 0]) < 0.33) & ((c - H)[:, 1] < 1.15))])
v, f = sdf_mesh(jaw, (-0.95, 1.05, 1.85), (0.95, 2.85, 2.8), 0.03)
v, f = decimated(v, f, 1000)
mach = add("machoire", v, f, "os", 1.5, 80)
paint(mach, [("plaie", lambda c: np.sin(c[:, 1] * 7 + c[:, 0] * 5) > 0.35),
             ("gorge", lambda c: ((c - H)[:, 2] > -0.585) & (np.abs((c - H)[:, 0]) < 0.34) & ((c - H)[:, 1] < 1.05))])

RIG = {"tete": "tete", "machoire": "machoire", "croc_h": "tete", "croc_b": "machoire", "langue": "machoire", "corne": "tete"}


def fang(name, p, q, r):
    p, q = Vector(H) + Vector(p), Vector(H) + Vector(q)
    tube(name, [p, p.lerp(q, 0.5) + Vector((0, 0.02, 0)), q], [r, r * 0.72, 0.004], "croc", 6, 1.1, angle=80)


for s in (-1, 1):
    for x, y, ln, r in ((0.07, 1.42, 0.24, 0.05), (0.19, 1.36, 0.50, 0.075), (0.27, 1.20, 0.27, 0.055), (0.33, 1.03, 0.34, 0.06),
                        (0.38, 0.86, 0.25, 0.055), (0.43, 0.68, 0.29, 0.055), (0.48, 0.50, 0.2, 0.05)):
        fang("croc_h", (s * x, y, -0.20), (s * x * 1.06, y + 0.05, -0.26 - ln), r)
    for x, y, z, ln, r in ((0.09, 1.28, -0.52, 0.22, 0.05), (0.22, 1.18, -0.52, 0.42, 0.07), (0.32, 0.98, -0.51, 0.26, 0.055),
                           (0.38, 0.80, -0.47, 0.3, 0.055), (0.44, 0.62, -0.42, 0.22, 0.05)):
        fang("croc_b", (s * x, y, z), (s * x * 1.1, y + 0.05, z + ln), r)
# Cornes de bélier : la gauche est cassée.
HORN = [(0.42, 0.05, 0.72), (0.80, -0.10, 1.0), (1.18, -0.02, 0.98), (1.38, 0.30, 0.72), (1.34, 0.66, 0.50), (1.16, 0.92, 0.46)]
HR = [0.19, 0.175, 0.15, 0.115, 0.07, 0.012]
tube("corne", [Vector(H) + Vector(p) for p in HORN], HR, "griffe", 9, 1.0, angle=70)
tube("corne", [Vector(H) + Vector((-x, y, z)) for x, y, z in HORN[:3]], [0.19, 0.17, 0.10], "griffe", 9, 1.0, angle=50)
tube("langue", [Vector(H) + Vector(p) for p in ((0, 0.3, -0.5), (0.03, 0.8, -0.46), (0.10, 1.25, -0.42), (0.20, 1.55, -0.62), (0.24, 1.62, -0.95))],
     [0.15, 0.16, 0.13, 0.08, 0.02], "plaie", 8, 1.0, angle=80)
for n in LIMBS:
    for s, c in ((1, "d"), (-1, "g")):
        RIG[f"g_{n}_{c}"] = f"{n}_{c}3"
        for _, q, t, d in fingers(n):
            t, d = A(t), A(d)
            bend = A((0.55, 0, 0)) if n == "haut" else A((0, 0, -0.5))
            p = [t - d * 0.05, t + (d + bend * 0.35) * 0.16, t + (d + bend) * 0.32]
            tube(f"g_{n}_{c}", [Vector((s * x, y, z)) for x, y, z in p], [0.062, 0.045, 0.004], "griffe", 6, 0.9, angle=80)

# ------------------------------------------------------------ squelette
BONES = [("bassin", (0, -2.6, 2.25), (0, -1.6, 2.45), None, 0.5), ("torse", (0, -1.6, 2.45), (0, 0.3, 2.85), "bassin", 0.8),
         ("cou", (0, 0.3, 2.85), tuple(H), "torse", 0.5), ("tete", tuple(H), (0, 2.6, 2.75), "cou", 0.5),
         ("machoire", (0, 1.38, 2.5), (0, 2.5, 2.15), "tete", 0.1)]
for n, par in (("haut", "torse"), ("bas", "torse"), ("arr", "bassin")):
    for s, c in ((1, "d"), (-1, "g")):
        p = [(s * x, y, z) for x, y, z in LIMBS[n]]
        for k in range(3):
            BONES.append((f"{n}_{c}{k + 1}", p[k], p[k + 1], par if k == 0 else f"{n}_{c}{k}", LR[n][k] * 0.8))
BONES += [("queue1", SPINE[0], SPINE[1], "bassin", 0.25), ("queue2", SPINE[1], SPINE[3], "queue1", 0.15)]
NAMES = [b[0] for b in BONES]


def auto_weights(P):
    W = np.zeros((len(P), len(BONES)))
    for i, (n, a, b, _, r) in enumerate(BONES):
        if n in ("tete", "machoire"):
            continue
        end = A(b)
        if n.endswith("3"):
            end = end + (end - A(a)) * 1.2                # jusqu'au bout des doigts
        d = np.maximum(cap(P, a, end, r), 0) + 0.06
        if n[-1] in "123" and "_" in n:
            d = np.where(P[:, 0] * a[0] < 0, 90.0, d + (0.12 if n.endswith("1") else 0.0))
        W[:, i] = d ** -3.5
    W /= W.sum(1, keepdims=True)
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
        W[:, NAMES.index(RIG[nm])] = 1
    for i, b in enumerate(BONES):
        g = o.vertex_groups.new(name=b[0])
        for j in np.nonzero(W[:, i] > 0.004)[0]:
            g.add([int(j)], float(W[j, i]), "REPLACE")
bete = join(PARTS, "Bete")
unwrap((bete,), 0.0015)
print("[bete] triangles :", len(bete.data.polygons), flush=True)
bake_all((bete,), OUT)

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
bete.parent = arm
bete.modifiers.new("arm", "ARMATURE").object = arm
export((bete,), OUT / "bete.glb", armature=arm)
print("[bete] terminé :", OUT)
