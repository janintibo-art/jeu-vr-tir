"""Le rampant, modélisé dans Blender : un mort coupé à la taille qui se traîne
sur ses longs bras, coudes levés comme une araignée, la colonne et les boyaux
derrière lui. Un seul maillage avec un squelette de 13 os.

Repère : y vers l'avant, z en haut, 0 = le sol. La pose de départ est déjà la
pose rampante. Les os sont lus par scripts/enemies/rampant.gd.
    python rampant.py -- [dossier] [taille]
"""
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import geant  # noqa: E402
from geant import *  # noqa: E402,F403

OUT = out_dir("rampant")
random.seed(11)

material("peau", ((0.37, 0.34, 0.28), (0.17, 0.165, 0.15)), (0.4, 0.65), (0, 0), 0.003, 0.36)
material("nez", ((0.33, 0.29, 0.24), (0.17, 0.15, 0.135)), (0.45, 0.65), (0, 0), 0.002, 0.0)
material("plaie", ((0.34, 0.022, 0.016), (0.13, 0.008, 0.007)), (0.18, 0.38), (0, 0), 0.005, 0.5)
material("os", ((0.68, 0.58, 0.41), (0.46, 0.35, 0.21)), (0.45, 0.7), (0, 0), 0.002, 0.45)
material("noir", ((0.012, 0.006, 0.005), (0.035, 0.01, 0.008)), (0.25, 0.45), (0, 0), 0.001, 0.0)
material("linge", ((0.10, 0.09, 0.075), (0.05, 0.043, 0.036)), (0.88, 1.0), (0, 0), 0.006, 0.45)
material("cheveu", ((0.018, 0.014, 0.012), (0.04, 0.03, 0.024)), (0.3, 0.5), (0, 0), 0.002, 0.0)
material("oeil", ((0.8, 0.85, 0.75), (0.8, 0.85, 0.75)), (0.3, 0.3), (0, 0), 0, 0, emit=(0.75, 0.85, 0.6))

C = A((0, 0.02, 0.215))                       # milieu du torse
TILT = 0.30                                   # poitrine relevée
UP = A((0.0, math.sin(TILT), math.cos(TILT)))[[0, 1, 2]] * A((1, -1, 1))
AL = A((0.0, math.cos(TILT), math.sin(TILT)))
ARM = [(0.175, 0.25, 0.295), (0.395, 0.34, 0.41), (0.36, 0.56, 0.13), (0.36, 0.70, 0.035)]
ARMR = [0.043, 0.029, 0.02, 0.024]
H = A((0.0, 0.43, 0.41))                      # pivot de la tête


def loc(P):
    """x, le long du dos (avant = +), au-dessus du dos (+)."""
    Q = P - C
    return np.stack([Q[..., 0], Q @ AL, Q @ UP], -1)


def wor(x, s, t):
    return tuple(C + A((x, 0, 0)) + AL * s + UP * t)


def ribs(X):
    d = None
    for i in range(7):
        s = 0.235 - i * 0.052
        k = math.sqrt(max(0.1, 1.0 - ((s - 0.10) / 0.27) ** 2))
        c = chain(X, [(0.015, s + 0.01, 0.112 * k), (0.095 * k, s, 0.097 * k), (0.163 * k, s - 0.02, 0.022), (0.15 * k, s - 0.02, -0.05)], [0.009, 0.0105, 0.0105, 0.009], 0.005)
        d = c if d is None else np.minimum(d, c)
    return d


FING = fingers((0.36, 0.665, 0.042), (0, 1, 0), (1, 0, 0), (0.115, 0.135, 0.13, 0.11), 0.75, (0, 0, -0.026), 0.036)
HOLE = A((-0.10, -0.02, 0.09))                # dos ouvert, côté gauche


def body(P):
    L = loc(P)
    X = side(L)
    d = ell(X, (0, 0.10, 0), (0.158, 0.215, 0.105))
    d = smin(d, ell(X, (0, -0.15, -0.012), (0.10, 0.19, 0.07)), 0.06)
    d = smax(d, -(L[..., 1] + 0.275 + 0.018 * np.sin(L[..., 0] * 70) + 0.012 * np.sin(L[..., 2] * 95)), 0.012)
    d = smax(d, -ell(L, HOLE, (0.055, 0.12, 0.05)), 0.015)
    d = smin(d, ribs(X), 0.012)
    d = smin(d, cap(X, (0.05, 0.10, 0.105), (0.115, 0.23, 0.10), 0.022, 0.03), 0.02)      # omoplates
    d = smin(d, cap(X, (0.06, 0.09, 0.105), (0.13, 0.15, 0.085), 0.014, 0.014), 0.012)
    for k in range(13):                                                                   # échine
        s = 0.29 - k * 0.046
        z = float(np.interp(s, [-0.3, -0.15, 0.1, 0.3], [0.05, 0.062, 0.112, 0.085]))
        d = smin(d, np.linalg.norm(L - A((0, s, z)), axis=-1) - 0.0165, 0.014)
    W = side(P)
    d = smin(d, cap(P, (0, 0.27, 0.305), tuple(H - A((0, 0.02, 0.03))), 0.052, 0.042), 0.04)
    d = smin(d, chain(W, ARM, ARMR, 0.015), 0.028)
    d = smin(d, np.linalg.norm(W - A(ARM[1]), axis=-1) - 0.032, 0.012)                    # coude osseux
    d = smin(d, cap(W, (0.33, 0.635, 0.05), (0.39, 0.67, 0.04), 0.02, 0.02), 0.015)
    for b, q, t, _ in FING:
        d = smin(d, chain(W, [b, q + A((0, 0, 0.014)), t], [0.0115, 0.0105, 0.0065], 0.004), 0.007)
    d = smin(d, chain(W, [(0.325, 0.615, 0.05), (0.285, 0.655, 0.04), (0.275, 0.70, 0.018)], [0.013, 0.011, 0.007], 0.004), 0.008)
    d += 0.0022 * np.sin(P[..., 1] * 70 + 9 * P[..., 2]) * np.sin(P[..., 2] * 55 + P[..., 0] * 40)
    return d


def head(Q):
    P = Q - H
    X = side(P)
    d = ell(X, (0, 0.02, 0.055), (0.074, 0.096, 0.088))
    d = smin(d, ell(X, (0, 0.07, -0.005), (0.05, 0.048, 0.05)), 0.03)
    d = smin(d, cap(X, (0.012, 0.112, 0.055), (0.05, 0.094, 0.052), 0.013), 0.014)        # arcades
    d = smin(d, cap(X, (0.05, 0.085, 0.012), (0.067, 0.03, 0.02), 0.013), 0.015)          # pommettes
    d = smin(d, cap(X, (0, 0.116, 0.04), (0, 0.128, 0.012), 0.007, 0.01), 0.01)
    d = smin(d, ell(X, (0.073, 0.015, 0.025), (0.01, 0.02, 0.03)), 0.006)
    d = smax(d, -ell(X, (0.03, 0.118, 0.032), (0.02, 0.032, 0.015)), 0.007)               # orbites
    d = smax(d, -ell(X, (0, 0.10, -0.05), (0.036, 0.075, 0.032)), 0.008)                  # palais
    d = smax(d, -ell(X, (0.058, 0.075, -0.02), (0.014, 0.03, 0.02)), 0.008)               # joues creuses
    return d + 0.0012 * np.sin(P[..., 2] * 260) * np.clip(P[..., 2] - 0.06, 0, 0.03) * 33


J = [(0.052, 0.02, -0.012), (0.049, 0.045, -0.065), (0.025, 0.105, -0.098), (0.0, 0.118, -0.10)]


def jaw(Q):
    X = side(Q - H)
    d = chain(X, J, [0.013, 0.015, 0.013, 0.016], 0.012)
    return smin(d, ell(X, (0, 0.07, -0.088), (0.034, 0.05, 0.009)), 0.012)


v, f = sdf_mesh(body, (-0.47, -0.36, -0.01), (0.47, 0.84, 0.48), 0.0075)
v, f = decimated(v, f, 3900)
corps = add("corps", v, f, "peau", 1.0, 80)


def shirt(c):                      # lambeau de chemise sur les épaules
    L = loc(c)
    edge = 0.0 + 0.05 * np.sin(L[:, 0] * 34) + 0.02 * np.sin(L[:, 0] * 95 + 1)
    return (L[:, 1] > edge) & (L[:, 1] < 0.265) & (np.abs(c[:, 0]) < 0.235 + 0.02 * np.sin(c[:, 1] * 120)) & (c[:, 0] > -0.06 + 0.03 * np.sin(c[:, 1] * 60))


paint(corps, [("linge", shirt),
              ("plaie", lambda c: (ell(loc(c), HOLE, (0.066, 0.135, 0.075)) < 0) | (loc(c)[:, 1] < -0.215 + 0.025 * np.sin(c[:, 0] * 60))),
              ("os", lambda c: (ell(loc(c), HOLE, (0.063, 0.13, 0.075)) < 0) & (ribs(side(loc(c))) < 0.004)),
              ("plaie", lambda c: (np.abs(c[:, 0]) > 0.24) & (c[:, 1] > 0.735))])
v, f = sdf_mesh(head, tuple(H + A((-0.11, -0.1, -0.09))), tuple(H + A((0.11, 0.16, 0.17))), 0.0052)
v, f = decimated(v, f, 1250)
tete = add("tete", v, f, "peau", 1.8, 80)
paint(tete, [("cheveu", lambda c: ((c - H)[:, 2] > 0.03) & ((c - H)[:, 1] < 0.035 + 0.35 * np.maximum((c - H)[:, 2] - 0.10, 0) + 0.008 * np.sin(c[:, 0] * 160))),
             ("nez", lambda c: ell(c - H, (0, 0.13, 0.02), (0.022, 0.03, 0.04)) < 0),
             ("plaie", lambda c: ell(c - H, (-0.05, 0.07, -0.005), (0.035, 0.05, 0.035)) < 0),
             ("noir", lambda c: (ell(side(c - H), (0.03, 0.118, 0.032), (0.0215, 0.035, 0.0165)) < 0) | (ell(c - H, (0, 0.10, -0.05), (0.036, 0.077, 0.034)) < 0))])
v, f = sdf_mesh(jaw, tuple(H + A((-0.08, -0.01, -0.13))), tuple(H + A((0.08, 0.15, 0.01))), 0.005)
v, f = decimated(v, f, 320)
mach = add("machoire", v, f, "peau", 1.6, 80)
paint(mach, [("plaie", lambda c: ((c - H)[:, 2] > -0.087) & ((c - H)[:, 1] > 0.035))])

RIG = {"tete": "tete", "machoire": "machoire", "dent_h": "tete", "dent_b": "machoire", "langue": "machoire", "oeil": "tete", "meche": "tete"}
hp = lambda *p: Vector(H) + Vector(p)  # noqa: E731
for s in (-1, 1):
    lathe("oeil", [(0.001, -0.009), (0.0075, -0.005), (0.0095, 0.0), (0.0075, 0.005), (0.001, 0.009)], "oeil", 8, Matrix.Translation(hp(s * 0.03, 0.1, 0.032)), 0.6, angle=80)
    for k in range(4):
        x = 0.005 + 0.0095 * k
        y = 0.112 - 0.0085 * k * k * 0.42
        ln = random.uniform(0.014, 0.024)
        tube("dent_h", [hp(s * x, y, -0.026), hp(s * x, y + 0.002, -0.032 - ln)], [0.0048, 0.0022], "os", 4, 1.0)
        tube("dent_b", [hp(s * x, y - 0.002, -0.092 + 0.003 * k), hp(s * x, y, -0.078 + 0.003 * k + ln * 0.4)], [0.0046, 0.002], "os", 4, 1.0)
tube("langue", [hp(0, 0.04, -0.075), hp(0.004, 0.09, -0.074), hp(0.012, 0.137, -0.084), hp(0.018, 0.152, -0.118)], [0.014, 0.016, 0.013, 0.004], "plaie", 6, 1.0, angle=80)
# Cheveux mouillés, collés en mèches, qui pendent devant le visage.
for k in range(17):
    a = -2.35 + 4.7 * k / 16 + random.uniform(-0.1, 0.1)        # 0 = devant
    sx, cy = math.sin(a), math.cos(a)
    ln = random.uniform(0.10, 0.19) * (0.75 if abs(a) < 0.5 else 1.0)
    if abs(a) < 0.28:
        continue
    r0 = 0.02
    p = [hp(sx * 0.018, 0.02 + cy * 0.02, 0.143), hp(sx * 0.058, 0.02 + cy * 0.076, 0.112), hp(sx * 0.081, 0.02 + cy * 0.106, 0.055)]
    p += [hp(sx * 0.086 + random.uniform(-0.01, 0.01), 0.022 + cy * 0.114, 0.055 - ln * 0.55), hp(sx * 0.08 + random.uniform(-0.02, 0.02), 0.025 + cy * 0.115, 0.055 - ln)]
    tube("meche", p, [r0 * 0.7, r0, r0 * 0.8, r0 * 0.5, 0.0015], "cheveu", 4, 0.9, angle=80)

# Colonne arrachée et boyaux qui traînent au sol.
SP = [wor(0, -0.24, 0.035), (0.0, -0.33, 0.115), (0.012, -0.43, 0.075), (0.03, -0.53, 0.05)]
for k in range(8):
    t = k / 7 * 2.999
    i = int(t)
    a, b = Vector(SP[i]), Vector(SP[i + 1])
    c = a.lerp(b, t - i)
    u = (b - a).normalized()
    r = 0.024 - 0.0012 * k
    tube("colonne", [c - u * 0.014, c - u * 0.005, c + u * 0.005, c + u * 0.014], [r, r * 0.78, r * 0.78, r], "os", 7, 1.0)
    tube("colonne", [c, c + Vector((0, -0.012, 0.043))], [0.008, 0.003], "os", 4, 0.8)
tube("moelle", [Vector(p) for p in SP], [0.015, 0.014, 0.012, 0.005], "plaie", 5, 0.7)
for j, (x, y1, w, r) in enumerate(((0.055, -0.80, 0.05, 0.021), (-0.05, -0.93, 0.07, 0.0225), (0.0, -0.66, 0.035, 0.019), (-0.075, -0.60, 0.03, 0.017))):
    pts = []
    for k in range(13):
        t = k / 12
        y = -0.20 + (y1 + 0.20) * t
        z = max(r * 0.95, 0.10 * (1 - t * 4.5) + r)
        pts.append((x * (1 - 0.3 * t) + w * math.sin(k * 1.15 + j * 1.7) * min(1, t * 3), y, z))
    tube("boyau", pts, [r * (1.0 + 0.13 * (k % 2)) for k in range(12)] + [0.006], "plaie", 6, 0.9, angle=80)
for k in range(5):                 # lambeaux de peau au bord de la coupure
    a = math.tau * k / 5 + 0.4
    p0, p1 = wor(0.085 * math.cos(a), -0.24, -0.012 + 0.055 * math.sin(a)), wor(0.10 * math.cos(a), -0.34, -0.025 + 0.055 * math.sin(a))
    p1 = (p1[0], p1[1], max(p1[2], 0.012))
    tube("lambeau", [p0, tuple((A(p0) + A(p1)) / 2), p1], [0.026, 0.018, 0.002], "peau", 4, 0.8)

BONES = [("torse", (0, -0.06, 0.19), (0, 0.27, 0.30), None, 0.11), ("ventre", (0, -0.06, 0.19), (0, -0.27, 0.13), "torse", 0.07),
         ("cou", (0, 0.27, 0.30), tuple(H), "torse", 0.045), ("tete", tuple(H), tuple(H + A((0, 0.05, 0.12))), "cou", 0.07),
         ("machoire", tuple(H + A((0, 0.02, -0.012))), tuple(H + A((0, 0.115, -0.098))), "tete", 0.02),
         ("tripes1", (0, -0.27, 0.10), (0, -0.55, 0.03), "ventre", 0.03), ("tripes2", (0, -0.55, 0.03), (0, -0.92, 0.02), "tripes1", 0.03)]
BONES += limb_bones("bras", ARM, "torse", ARMR)


def weights(P, bones):
    names = [b[0] for b in bones]
    W = np.zeros((len(P), len(bones)))
    for i, (n, a, b, _, r) in enumerate(bones):
        if n in ("tete", "machoire", "tripes1", "tripes2"):
            continue
        a, b = A(a, float), A(b, float)
        if n.endswith("3"):
            b = b + (b - a) * 0.8
        d = np.maximum(cap(P, a, b, r), 0) + 0.012
        if n.startswith("bras"):
            d = np.where(P[:, 0] * a[0] < 0, 9.0, d + (0.02 if n.endswith("1") else 0.0))
        W[:, i] = d ** -3.5
    W /= W.sum(1, keepdims=True)
    # Tout ce qui dépasse derrière suit les boyaux, en douceur.
    y = P[:, 1]
    for hi, lo, n in ((-0.22, -0.33, "tripes1"), (-0.48, -0.62, "tripes2")):
        t = np.clip((hi - y) / (hi - lo), 0, 1)
        W *= (1 - t)[:, None]
        W[:, names.index(n)] += t
    t = np.clip((y - 0.385) / 0.05, 0, 1) * (np.abs(P[:, 0]) < 0.09) * (P[:, 2] > 0.3)
    W *= (1 - t)[:, None]
    W[:, names.index("tete")] += t
    low = np.sort(W, 1)[:, -3][:, None]
    W[W < low] = 0
    return W / W.sum(1, keepdims=True)


geant.auto_weights = weights
geant.finish("Rampant", OUT, BONES, RIG)
