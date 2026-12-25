"""Le Gardien, boss du donjon (niveau 3) : un geôlier de plus de 5 m, bossu,
cousu de partout, une cage de fer rivée sur la tête, une masse de fer à la
place de la main droite, ses clés et ses chaînes sur lui.

Points faibles (posés par boss.gd, qui lit les mêmes places) : trois pustules
et, quand il enrage, l'oeil unique qui brûle dans la cage.
    python gardien.py -- [dossier] [taille]
"""
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from geant import *  # noqa: E402,F403

OUT = out_dir("gardien")
random.seed(3)
material("peau", ((0.235, 0.165, 0.125), (0.09, 0.056, 0.05)), (0.45, 0.7), (0, 0), 0.03, 0.08)
material("plaie", ((0.34, 0.022, 0.015), (0.12, 0.008, 0.006)), (0.18, 0.36), (0, 0), 0.03, 0.4)
material("fer", ((0.115, 0.105, 0.095), (0.20, 0.075, 0.03)), (0.42, 0.85), (0.85, 0.15), 0.012, 0.12)
material("cuir", ((0.085, 0.045, 0.026), (0.035, 0.02, 0.013)), (0.5, 0.8), (0, 0), 0.012, 0.3)
material("os", ((0.60, 0.50, 0.35), (0.34, 0.25, 0.15)), (0.5, 0.75), (0, 0), 0.012, 0.0, cracks=3.0)
material("croc", ((0.62, 0.50, 0.30), (0.34, 0.24, 0.12)), (0.25, 0.45), (0, 0), 0.004, 0.0)
material("pus", ((0.75, 0.48, 0.08), (0.45, 0.16, 0.03)), (0.12, 0.3), (0, 0), 0.015, 0.0, emit=(0.95, 0.42, 0.04))
material("pupille", ((0.01, 0.005, 0.005), (0.02, 0.01, 0.01)), (0.2, 0.3), (0, 0), 0.0, 0.0)
material("braise", ((0.9, 0.35, 0.05), (0.6, 0.1, 0.02)), (0.2, 0.3), (0, 0), 0.01, 0.0, emit=(1.0, 0.22, 0.02))

H = A((0, 0.55, 4.12))                      # pivot de la tête
ARM = [(1.02, 0.02, 3.78), (1.62, -0.10, 2.70), (1.66, 0.30, 1.62), (1.68, 0.48, 1.28)]
LEG = [(0.46, 0.0, 2.12), (0.62, 0.20, 1.18), (0.62, -0.06, 0.24), (0.66, 0.46, 0.13)]
AR, LR = [0.44, 0.29, 0.235, 0.20], [0.54, 0.37, 0.27, 0.19]
FING = fingers(ARM[3], (0.02, 0.25, -1), (0.1, 1, 0.2), (0.42, 0.52, 0.50, 0.38), 0.5, (-0.14, 0.05, 0.0), 0.15)
THUMB = [A((1.55, 0.55, 1.42)), A((1.44, 0.80, 1.22)), A((1.42, 0.84, 1.0))]


def trunk(P):
    X = side(P)
    d = ell(X, (0, -0.02, 3.35), (1.12, 0.80, 0.98))
    d = smin(d, ell(X, (0, 0.16, 2.55), (1.02, 0.95, 0.82)), 0.25)                  # la panse
    d = smin(d, ell(X, (0, -0.02, 2.08), (0.88, 0.66, 0.42)), 0.2)
    d = smin(d, ell(P, (0.1, -0.52, 3.82), (0.72, 0.52, 0.52)), 0.3)                # la bosse
    d = smin(d, cap(P, (0, 0.05, 3.85), tuple(H + A((0, 0.1, 0.08))), 0.52, 0.38), 0.2)
    d = smin(d, ell(X, (0.42, 0.58, 3.42), (0.46, 0.22, 0.32)), 0.12)               # pectoraux
    return d


def body(P):
    X = side(P)
    d = trunk(P)
    d = smin(d, np.linalg.norm(X - A((1.02, 0.0, 3.80)), axis=-1) - 0.54, 0.2)      # épaules
    d = smin(d, chain(X, ARM, AR, 0.05), 0.15)
    for i, (t0, t1, k0, k1) in enumerate(((0.2, 0.75, 1.0, 1.15), (0.08, 0.55, 1.28, 1.05))):
        a, b = A(ARM[i]), A(ARM[i + 1])
        d = smin(d, cap(X, a + (b - a) * t0, a + (b - a) * t1, AR[i] * k0 * 0.95, AR[i + 1] * k1), 0.1)
    d = smin(d, chain(X, LEG, LR, 0.05), 0.15)
    d = smin(d, cap(X, (0.60, 0.02, 1.02), (0.62, -0.10, 0.55), 0.36, 0.26), 0.1)   # mollets
    d = smin(d, ell(X, (0.66, 0.26, 0.14), (0.30, 0.50, 0.17)), 0.08)               # pieds
    for k in range(4):
        d = smin(d, np.linalg.norm(X - A((0.48 + k * 0.13, 0.76 - abs(k - 1) * 0.05, 0.10)), axis=-1) - 0.10, 0.03)
    for f in FING:
        d = np.where(P[..., 0] < 0, smin(d, chain(X, f[:3], [0.115, 0.095, 0.07], 0.02), 0.05), d)
    d = np.where(P[..., 0] < 0, smin(d, chain(X, THUMB, [0.12, 0.10, 0.07], 0.02), 0.06), d)
    # Plis de graisse.
    d = d + 0.022 * np.sin(P[..., 2] * 13 + 1.5 * np.sin(P[..., 0] * 3)) * np.clip(1.6 - np.abs(P[..., 2] - 2.6) * 1.6, 0, 1)
    d = d + 0.014 * np.sin(P[..., 1] * 10 + 3 * P[..., 2]) * np.sin(P[..., 2] * 8 + P[..., 0] * 6)
    d = smax(d, -ell(P, (0.40, 0.98, 2.42), (0.34, 0.34, 0.30)), 0.05)               # ventre ouvert
    return d


def head(Q):
    P = Q - H
    X = side(P)
    d = ell(X, (0, 0.28, 0.36), (0.44, 0.46, 0.50))
    d = smin(d, cap(X, (0, 0.52, 0.08), (0, 0.70, 0.02), 0.27, 0.22), 0.12)
    d = smin(d, cap(X, (0.02, 0.62, 0.58), (0.36, 0.48, 0.52), 0.12, 0.10), 0.07)
    d = smax(d, -(np.linalg.norm(P - A((0, 0.76, 0.36)), axis=-1) - 0.20), 0.05)          # l'orbite unique
    d = smax(d, -ell(X, (0, 0.72, -0.12), (0.22, 0.42, 0.10)), 0.04)
    return d + 0.012 * np.sin(P[..., 0] * 17) * np.sin(P[..., 2] * 19)


def jaw(Q):
    X = side(Q - H)
    return smin(chain(X, [(0.36, 0.25, -0.05), (0.28, 0.55, -0.24), (0.0, 0.80, -0.30)], [0.12, 0.13, 0.14], 0.06), ell(X, (0, 0.5, -0.30), (0.24, 0.34, 0.08)), 0.08)


print("[gardien] formes...", flush=True)
v, f = sdf_mesh(body, (-2.2, -1.3, -0.1), (2.2, 1.45, 4.9), 0.042)
v, f = decimated(v, f, 6800)
corps = add("corps", v, f, "peau", 1.0, 80)


def stitch(c, a, b, w=0.05):
    """Près de la ligne a-b (couture)."""
    return cap(c, a, b, 0.0) < w


LINES = [((0.75, 0.55, 3.9), (-0.55, 0.95, 2.5)), ((-0.95, 0.35, 3.3), (-0.4, 0.95, 3.0)), ((-0.62, 0.62, 1.7), (-0.6, 0.55, 1.0)), ((0.9, -0.3, 2.9), (0.3, -0.9, 3.6))]
WM = [(A(ARM[1]) * 0.55 + A(ARM[2]) * 0.45, 0.33), (A((-1.35, 0.2, 3.3)), 0.34), (A((0.62, 0.4, 0.75)), 0.24)]
paint(corps, [("plaie", lambda c: np.any([np.linalg.norm(c - p, axis=1) < r for p, r in WM], axis=0)),
              ("plaie", lambda c: ell(c, (0.40, 0.95, 2.42), (0.42, 0.45, 0.38)) < 0),
              ("plaie", lambda c: np.any([stitch(c, *l, 0.12) for l in LINES], axis=0))])


def surface(p, d, fn=None):
    """Point de la peau en partant de p (dehors) vers d."""
    p, d = A(p, float), A(d, float) / np.linalg.norm(d)
    for _ in range(40):
        s = float((fn or body)(p[None, :])[0])
        if s < 0.004:
            break
        p = p + d * s * 0.8
    return p


# Agrafes de fer sur les coutures.
for a, b in LINES:
    a, b = A(a), A(b)
    n = max(3, int(np.linalg.norm(b - a) / 0.2))
    for k in range(n):
        m = a + (b - a) * (k + 0.5) / n
        c0 = A((0.0, 0.0, m[2])) if abs(m[2] - 1.35) > 0.5 else A((-0.62, 0.1, m[2]))
        o = (m - c0) / np.linalg.norm(m - c0)
        t = np.cross(b - a, o)
        t /= np.linalg.norm(t)
        p, q = surface(m + o * 0.6 + t * 0.09, -o), surface(m + o * 0.6 - t * 0.09, -o)
        tube("agrafe", [p - o * 0.02, p + o * 0.035, q + o * 0.035, q - o * 0.02], [0.013] * 4, "fer", 5, 0.8)
# Entrailles dans le ventre ouvert.
for k in range(3):
    pts = [(0.40 + 0.20 * math.cos(t * 1.3 + k * 2.1), 0.96 + 0.05 * math.sin(t * 2 + k), 2.44 - 0.05 * k + 0.17 * math.sin(t * 1.3 + k * 2.1)) for t in range(6)]
    if k == 0:
        pts += [(0.46, 1.10, 2.10), (0.50, 1.10, 1.75), (0.44, 1.02, 1.5)]
    tube("boyau", pts, [0.062] * (len(pts) - 1) + [0.03], "plaie", 7, 0.9, angle=80)

v, f = sdf_mesh(head, (-0.6, 0.2, 3.7), (0.6, 1.65, 5.1), 0.024)
v, f = decimated(v, f, 1500)
tete = add("tete", v, f, "os", 1.7, 80)
paint(tete, [("peau", lambda c: (c - H)[:, 2] + 0.12 * np.sin((c - H)[:, 0] * 9) > 0.62), ("peau", lambda c: ((c - H)[:, 0] < -0.12) & ((c - H)[:, 2] < 0.7)),
             ("plaie", lambda c: np.linalg.norm(c - H - A((0, 0.76, 0.36)), axis=1) < 0.25), ("plaie", lambda c: (c - H)[:, 1] < 0.1)])
v, f = sdf_mesh(jaw, (-0.6, 0.6, 3.5), (0.6, 1.6, 4.3), 0.026)
v, f = decimated(v, f, 420)
paint(add("machoire", v, f, "os", 1.4, 80), [("plaie", lambda c: np.sin(c[:, 0] * 13 + c[:, 1] * 6) > 0.4)])
HV = Vector(H)
lathe("oeil", [(0.01, 0.165), (0.09, 0.145), (0.15, 0.08), (0.17, 0.0), (0.14, -0.09), (0.02, -0.14)], "braise", 14,
      Matrix.Translation(HV + Vector((0, 0.70, 0.36))) @ Matrix.Rotation(-math.pi / 2, 4, "X"), 1.6)
E0 = HV + Vector((0, 0.70, 0.36))
tube("oeil", [E0 + Vector((0, 0.10, 0.13)), E0 + Vector((0, 0.152, 0.05)), E0 + Vector((0, 0.158, 0)), E0 + Vector((0, 0.150, -0.05)), E0 + Vector((0, 0.10, -0.13))], [0.004, 0.022, 0.028, 0.022, 0.004], "pupille", 6, 1.2)
for s in (-1, 1):
    for k in range(4):
        x = 0.045 + k * 0.066
        y = 0.86 - k * 0.075
        tube("dent_h", [HV + Vector((s * x, y, -0.02)), HV + Vector((s * x, y + 0.02, -0.12 - 0.03 * (k % 2)))], [0.034, 0.012], "croc", 5, 0.9, angle=80)
        tube("dent_b", [HV + Vector((s * x, y - 0.02, -0.22)), HV + Vector((s * x, y, -0.09 + 0.03 * (k % 2)))], [0.034, 0.012], "croc", 5, 0.9, angle=80)

# La cage rivée sur la tête : cercles, barreaux et collier.
C = HV + Vector((0, 0.36, 0))
rings = [(-0.20, 0.56), (0.18, 0.62), (0.58, 0.56), (0.86, 0.30)]
for z, r in rings:
    tube("cage", [C + Vector((r * math.cos(t * math.tau / 16), r * 1.02 * math.sin(t * math.tau / 16), z)) for t in range(16)], [0.030 if r > 0.5 else 0.024] * 16, "fer", 6, 0.8, True)
for k in range(10):
    t = math.tau * (k + 0.5) / 10
    u = Vector((math.cos(t), 1.02 * math.sin(t), 0))
    bent = 0.10 if k in (2,) else 0.0
    pts = [C + u * (r + (bent if i == 1 else 0)) + Vector((0, 0, z)) for i, (z, r) in enumerate(rings)] + [C + Vector((0, 0, 0.96))]
    tube("cage", pts, [0.024] * 5, "fer", 5, 0.8)
tube("cage", [C + Vector((0, 0, 0.94)), C + Vector((0, 0, 1.0)), C + Vector((0.02, 0, 1.22))], [0.07, 0.06, 0.008], "fer", 6, 0.8)
lathe("collier", [(0.60, -0.10), (0.68, -0.08), (0.68, 0.10), (0.60, 0.12), (0.54, 0.10), (0.54, -0.08)], "fer", 18,
      Matrix.Translation((0, 0.34, 3.98)) @ Matrix.Rotation(-0.5, 4, "X"), 0.8)
for k in range(9):
    t = math.tau * k / 9
    m = Matrix.Translation((0, 0.34, 3.98)) @ Matrix.Rotation(-0.5, 4, "X")
    u = Vector((math.cos(t), math.sin(t), 0))
    tube("collier", [m @ (u * 0.66), m @ (u * 0.72), m @ (u * 0.95)], [0.06, 0.05, 0.006], "fer", 5, 0.7)


def links(name, pts, size=0.11, r=0.02):
    """Chaîne : maillons le long d'une ligne."""
    pts = [Vector(p) for p in pts]
    run = [0.0]
    for a, b in zip(pts, pts[1:]):
        run.append(run[-1] + (b - a).length)
    n = max(2, int(run[-1] / (size * 1.25)))
    for k in range(n):
        s = run[-1] * (k + 0.5) / n
        i = max(j for j in range(len(pts) - 1) if run[j] <= s)
        a, b = pts[i], pts[i + 1]
        c = a.lerp(b, (s - run[i]) / max(run[i + 1] - run[i], 1e-6))
        d = (b - a).normalized()
        u = d.orthogonal().normalized()
        w = d.cross(u)
        u = (u * math.cos(k * 1.57) + w * math.sin(k * 1.57))
        tube(name, [c + d * size * 0.78 * math.cos(t * math.tau / 7) + u * size * 0.42 * math.sin(t * math.tau / 7) for t in range(7)], [r] * 7, "fer", 4, 0.6, True)


# Chaîne en bandoulière, posée sur la peau.
band = []
for k in range(15):
    t = math.tau * k / 14
    o = A((math.sin(t), math.cos(t), 0.0))
    z = 3.15 + 0.62 * math.sin(t)
    p = surface(A((0, 0, z)) + o * 2.0 * A((0.62 if z > 3.5 else 1.0, 1, 1)), -o, trunk if z < 3.5 else body)
    band.append(tuple(p + o * 0.05))
links("chaine", band, 0.12, 0.024)
for s in (-1,):                                        # fer au poignet gauche, chaîne brisée
    a, b = A(ARM[1]), A(ARM[2])
    c = Vector(a + (b - a) * 0.90)
    ax = Vector(b - a).to_track_quat("Z", "Y").to_matrix().to_4x4()
    c.x *= s
    m = Matrix.Translation(c) @ Matrix.Diagonal((s, 1, 1, 1)) @ ax
    lathe("fer_g", [(0.27, -0.13), (0.32, -0.12), (0.32, 0.12), (0.27, 0.13)], "fer", 14, m, 0.8)
    links("fer_g", [c + Vector((-0.30, 0, 0)), c + Vector((-0.40, 0.03, -0.35)), c + Vector((-0.38, 0.05, -0.95))], 0.12, 0.024)
# Plaque d'épaule à pointes (gauche).
v, f = sdf_mesh(lambda P: smax(np.abs(np.linalg.norm((P - A((-1.05, 0.0, 3.80))) * A((1, 1, 0.95)), axis=-1) - 0.64) - 0.03, 3.86 - P[..., 2] - 0.25 * (P[..., 0] + 1.05), 0.02),
                (-1.85, -0.8, 3.3), (-0.3, 0.8, 4.6), 0.045)
v, f = decimated(v, f, 420)
add("epaule", v, f, "fer", 0.9, 60)
for a, b in ((-0.5, 0.25), (0.35, 0.05), (-0.1, 0.75), (-0.75, 0.6), (0.4, 0.75)):
    u = Vector((-math.cos(b) * math.cos(a), math.cos(b) * math.sin(a), math.sin(b) + 0.25)).normalized()
    c = Vector((-1.05, 0, 3.80))
    tube("epaule", [c + u * 0.62, c + u * 0.72, c + u * 0.98], [0.09, 0.07, 0.006], "fer", 6, 0.7)

# La masse de fer, rivée au bras droit.
a, b = A(ARM[1]), A(ARM[2])
m = Matrix.Translation(Vector(b)) @ Vector(b - a).to_track_quat("Z", "Y").to_matrix().to_4x4()
lathe("masse", [(0.24, -0.45), (0.31, -0.43), (0.30, -0.12), (0.34, -0.10), (0.34, 0.02), (0.22, 0.05), (0.2, 0.30)], "fer", 12, m, 0.8)
R = (b - a) / np.linalg.norm(b - a)
MC = b + R * 0.62


def mace(P):
    q = P - MC
    z = q @ R
    e1 = np.cross(R, A((1.0, 0, 0)))
    e1 /= np.linalg.norm(e1)
    e2 = np.cross(R, e1)
    x, y = q @ e1, q @ e2
    d = np.maximum(np.maximum(np.abs(x) - 0.43, np.abs(y) - 0.40), np.abs(z) - 0.36)
    d = smax(d, (np.abs(x) + np.abs(y)) * 0.707 - 0.47, 0.02)
    for h in (-0.2, 0.2):
        d = np.minimum(d, np.maximum(np.maximum(np.abs(x) - 0.47, np.abs(y) - 0.44), np.abs(z - h) - 0.05))
    return d - 0.015 + 0.012 * np.sin(P[..., 0] * 21) * np.sin(P[..., 1] * 17 + P[..., 2] * 13)


v, f = sdf_mesh(mace, tuple(MC - 0.72), tuple(MC + 0.72), 0.03)
v, f = decimated(v, f, 900)
add("masse", v, f, "fer", 1.0, 35)
for k in range(8):
    t = math.tau * k / 8 + 0.39
    e1 = np.cross(R, A((1.0, 0, 0)))
    e1 /= np.linalg.norm(e1)
    u = e1 * math.cos(t) + np.cross(R, e1) * math.sin(t)
    p = Vector(MC + R * (0.1 if k % 2 else -0.08) + u * 0.42)
    tube("masse", [p, p + Vector(u) * 0.08, p + Vector(u) * 0.26], [0.085, 0.065, 0.006], "fer", 5, 0.7)

# Ceinture, tablier de cuir, trousseau de clés et têtes coupées.
belt = []
for k in range(24):
    t = math.tau * k / 24
    o = A((math.sin(t), math.cos(t), 0.0))
    belt.append(surface(A((0, 0, 2.08 - 0.07 * math.cos(t))) + o * 2.0, -o, trunk) + o * 0.05)
tube("ceinture", belt, [0.075] * 24, "cuir", 5, 0.9, True)
nu, nv = 12, 9
vv, ff = [], []
for i in range(nu + 1):
    t = -0.85 + 1.7 * i / nu
    o = A((math.sin(t), math.cos(t), 0.0))
    p0 = surface(A((0, 0, 2.06)) + o * 2.0, -o, trunk) + o * 0.09
    for j in range(nv + 1):
        w = j / nv
        ln = 1.10 + 0.10 * math.sin(i * 2.7) - 0.16 * abs(math.sin(i * 1.1))
        vv.append(Vector(p0 + o * (0.03 * math.sin(i * 1.9 + w * 3) * w + 0.02) + A((0, 0.03 * w, -ln * w))))
k = len(vv)
vv += [p - Vector((0, 0.03, 0)) for p in vv]
for i in range(nu):
    for j in range(nv):
        q = i * (nv + 1) + j
        ff += [(q, q + 1, q + nv + 2, q + nv + 1), (k + q, k + q + nv + 1, k + q + nv + 2, k + q + 1)]
    q = i * (nv + 1) + nv
    ff.append((q, k + q, k + q + nv + 1, q + nv + 1))
add("tablier", vv, ff, "cuir", 1.0, 60)
c = Vector((0.98, 0.42, 1.82))
tube("cles", [c + Vector((0.05 * math.sin(t * 0.5), 0.17 * math.cos(t * math.tau / 12), 0.17 * math.sin(t * math.tau / 12))) for t in range(12)], [0.017] * 12, "fer", 5, 0.8, True)
for k in range(5):
    t = -math.pi / 2 + (k - 2) * 0.35
    p = c + Vector((0, 0.17 * math.cos(t), 0.17 * math.sin(t)))
    d = Vector((0.04 * (k - 2), 0.28 * math.cos(t) * 0.8, -0.42))
    tube("cles", [p, p + d], [0.017, 0.015], "fer", 5, 0.8)
    box("cles", p + d * 0.88 + Vector((0, 0.045, 0)), (0.02, 0.09, 0.09), "fer", 0.8)
for x, y in ((-0.78, 0.72), (-1.02, 0.30)):
    v, f = sdf_mesh(lambda P: smax(smin(ell(P, (x, y, 1.62), (0.135, 0.16, 0.18)), cap(P, (x, y + 0.04, 1.52), (x, y + 0.09, 1.47), 0.085, 0.07), 0.05),
                                   -np.minimum(np.linalg.norm(P - A((x + 0.06, y + 0.17, 1.62)), axis=-1), np.linalg.norm(P - A((x - 0.06, y + 0.17, 1.62)), axis=-1)) + 0.045, 0.02),
                    (x - 0.25, y - 0.25, 1.3), (x + 0.25, y + 0.3, 1.9), 0.022)
    v, f = decimated(v, f, 320)
    paint(add("tetes", v, f, "peau", 1.3, 80), [("plaie", lambda c: c[:, 2] < 1.45)])
    links("tetes", [(x, y, 1.80), (x * 0.97, y * 0.95, 2.06)], 0.07, 0.014)

BONES = [("bassin", (0, 0, 2.1), (0, 0, 2.6), None, 0.6), ("torse", (0, 0, 2.6), (0, 0.05, 3.7), "bassin", 0.85),
         ("cou", (0, 0.05, 3.7), tuple(H), "torse", 0.4), ("tete", tuple(H), (0, 0.7, 5.0), "cou", 0.5),
         ("machoire", (0, 0.80, 4.08), (0, 1.35, 3.82), "tete", 0.1)]
BONES += limb_bones("bras", ARM, "torse", AR) + limb_bones("jambe", LEG, "bassin", LR)
RIG = {"tete": "tete", "machoire": "machoire", "oeil": "tete", "dent_h": "tete", "dent_b": "machoire", "cage": "tete", "collier": "cou",
       "masse": "bras_d3", "fer_g": "bras_g2", "epaule": "bras_g1", "ceinture": "bassin", "cles": "bassin", "tetes": "bassin"}
finish("Gardien", OUT, BONES, RIG, (pustule(),))
