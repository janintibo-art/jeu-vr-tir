"""Le Patient zéro, boss du laboratoire (niveau 6) : le premier cobaye. Un
corps étiré de plus de 5 m, camisole déchirée, crâne scié sur un cerveau qui
luit, deux bras de trop dans le dos, des scalpels à la place des ongles, et
les bonbonnes du sérum vissées dans l'échine.

Points faibles (posés par boss.gd) : trois pustules et, quand il enrage, le
cerveau à nu.
    python patient.py -- [dossier] [taille]
"""
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from geant import *  # noqa: E402,F403

OUT = out_dir("patient")
random.seed(5)
material("peau", ((0.27, 0.275, 0.235), (0.10, 0.11, 0.10)), (0.38, 0.6), (0, 0), 0.02, 0.05)
material("plaie", ((0.32, 0.03, 0.022), (0.12, 0.012, 0.01)), (0.18, 0.36), (0, 0), 0.03, 0.4)
material("toile", ((0.47, 0.43, 0.32), (0.27, 0.22, 0.14)), (0.9, 1.0), (0, 0), 0.012, 0.30)
material("cuir", ((0.12, 0.06, 0.032), (0.05, 0.028, 0.016)), (0.45, 0.75), (0, 0), 0.008, 0.1)
material("acier", ((0.42, 0.42, 0.41), (0.22, 0.16, 0.12)), (0.25, 0.6), (0.95, 0.5), 0.004, 0.16)
material("os", ((0.62, 0.53, 0.38), (0.36, 0.27, 0.17)), (0.5, 0.75), (0, 0), 0.012, 0.0, cracks=4.0)
material("croc", ((0.62, 0.53, 0.34), (0.36, 0.27, 0.14)), (0.25, 0.45), (0, 0), 0.004, 0.0)
material("cerveau", ((0.42, 0.55, 0.20), (0.16, 0.30, 0.08)), (0.12, 0.3), (0, 0), 0.02, 0.0, emit=(0.20, 0.80, 0.14))
material("serum", ((0.15, 0.6, 0.12), (0.10, 0.45, 0.08)), (0.05, 0.1), (0, 0), 0.0, 0.0, emit=(0.10, 0.75, 0.10))
material("pus", ((0.35, 0.7, 0.12), (0.18, 0.40, 0.05)), (0.12, 0.3), (0, 0), 0.015, 0.0, emit=(0.32, 0.95, 0.10))
material("noir", ((0.012, 0.012, 0.012), (0.03, 0.028, 0.025)), (0.4, 0.7), (0, 0), 0.0, 0.0)

H = A((0, 0.72, 4.72))                      # pivot de la tête
HV = Vector(H)
ARM = [(0.72, 0.06, 4.28), (1.18, -0.22, 3.02), (1.30, 0.36, 1.92), (1.34, 0.50, 1.56)]
DOS = [(0.34, -0.36, 4.12), (1.22, -0.95, 4.78), (1.95, -0.10, 4.62), (2.12, 0.18, 4.42)]
LEG = [(0.32, 0.0, 2.78), (0.44, 0.34, 1.52), (0.44, -0.10, 0.24), (0.48, 0.40, 0.09)]
AR, DR, LR = [0.20, 0.115, 0.09, 0.085], [0.15, 0.09, 0.07, 0.065], [0.215, 0.14, 0.10, 0.09]
FA = fingers(ARM[3], (0.05, 0.30, -1), (0.05, 1, 0.3), (0.46, 0.56, 0.58, 0.44), 0.7, (-0.10, 0.02, -0.02), 0.085)
FD = fingers(DOS[3], (0.15, 0.75, -0.75), (1, 0, 0.2), (0.34, 0.42, 0.40, 0.32), 0.9, (0, 0.02, -0.12), 0.07)
SPINE = [(0, -0.10, 2.85), (0, -0.16, 3.25), (0, -0.34, 3.85), (0, -0.28, 4.35), (0, 0.18, 4.72)]


def ribs(X):
    d = None
    for i in range(7):
        z, k = 4.28 - i * 0.165, 1.0 - 0.055 * abs(i - 2)
        c = chain(X, [(0.04, -0.30, z + 0.08), (0.42 * k, -0.22, z + 0.05), (0.56 * k, 0.10, z - 0.08), (0.36 * k, 0.42, z - 0.17), (0.07, 0.50, z - 0.15)], [0.04, 0.045, 0.045, 0.04, 0.035], 0.02)
        d = c if d is None else np.minimum(d, c)
    return d


def trunk(P):
    X = side(P)
    d = ell(X, (0, 0.06, 3.82), (0.53, 0.42, 0.72))
    d = smin(d, cap(P, (0, 0.0, 2.75), (0, 0.02, 3.4), 0.25, 0.24), 0.16)
    d = smin(d, ell(X, (0, 0.0, 2.80), (0.42, 0.28, 0.24)), 0.12)
    d = smin(d, ribs(X), 0.045)
    return smin(d, cap(X, (0.05, 0.40, 4.38), (0.70, 0.10, 4.42), 0.055, 0.06), 0.05)          # clavicules


def body(P):
    X = side(P)
    d = trunk(P)
    d = smin(d, chain(P, [(0, 0.02, 4.32), (0, 0.32, 4.62), tuple(H + A((0, 0.05, 0.02)))], [0.22, 0.155, 0.15], 0.08), 0.12)
    for s in (0.09,):                                                                          # tendons du cou
        d = smin(d, cap(X, (s, 0.42, 4.36), (s * 1.4, 0.78, 4.70), 0.035, 0.03), 0.04)
    for k in range(17):                                                                        # vertèbres
        t = k / 16 * (len(SPINE) - 1)
        i = min(int(t), len(SPINE) - 2)
        c = A(SPINE[i]) * (1 - t + i) + A(SPINE[i + 1]) * (t - i)
        d = smin(d, cap(P, c, c + A((0, -0.10, 0.03)), 0.055, 0.03), 0.035)
    d = smin(d, np.linalg.norm(X - A(ARM[0]), axis=-1) - 0.215, 0.12)
    for pts, r, k in ((ARM, AR, 0.12), (DOS, DR, 0.10), (LEG, LR, 0.12)):
        d = smin(d, chain(X, pts, r, 0.03), k)
        d = smin(d, np.linalg.norm(X - A(pts[1]), axis=-1) - r[1] * 1.32, 0.05)
        d = smin(d, np.linalg.norm(X - A(pts[2]), axis=-1) - r[2] * 1.22, 0.04)
        a, b = A(pts[1]), A(pts[2])
        d = smin(d, cap(X, a + (b - a) * 0.12, a + (b - a) * 0.5, r[1] * 1.22, r[2] * 1.1), 0.06)
    d = smin(d, ell(X, (0.48, 0.22, 0.09), (0.15, 0.40, 0.09)), 0.05)
    for k in range(4):
        d = smin(d, cap(X, (0.40 + k * 0.055, 0.52, 0.06), (0.38 + k * 0.075, 0.74 - 0.03 * k, 0.045), 0.045, 0.032), 0.02)
    for f in FA:
        d = smin(d, chain(X, f[:3], [0.055, 0.042, 0.03], 0.01), 0.03)
    for f in FD:
        d = smin(d, chain(X, f[:3], [0.045, 0.035, 0.026], 0.01), 0.025)
    return d + 0.007 * np.sin(P[..., 2] * 17 + 4 * P[..., 0]) * np.sin(P[..., 1] * 15 + P[..., 2] * 5)


def skull(P):
    X = side(P)
    d = ell(X, (0, 0.20, 0.42), (0.34, 0.42, 0.42))
    d = smin(d, cap(X, (0, 0.44, 0.20), (0, 0.58, 0.05), 0.19, 0.145), 0.1)
    d = smin(d, cap(X, (0.04, 0.55, 0.44), (0.27, 0.42, 0.42), 0.075, 0.07), 0.05)
    d = smin(d, cap(X, (0.18, 0.50, 0.20), (0.32, 0.22, 0.20), 0.06, 0.07), 0.05)
    for c, r in EYES:
        d = smax(d, -(np.linalg.norm(X - A(c), axis=-1) - r), 0.03)
    d = smax(d, -cap(X, (0.035, 0.74, 0.17), (0.03, 0.55, 0.25), 0.032, 0.02), 0.015)
    return smax(d, -ell(X, (0, 0.55, -0.06), (0.15, 0.34, 0.075)), 0.03)


EYES = [((0.135, 0.60, 0.31), 0.095)]
SCIE = 0.55                                 # hauteur du trait de scie


def head(Q):
    P = Q - H
    d = skull(P)
    cut = P[..., 2] - SCIE - 0.02 * np.sin(np.arctan2(P[..., 0], P[..., 1] - 0.2) * 9)
    d = smax(d, cut, 0.012)
    d = smax(d, -ell(side(P), (0, 0.20, 0.50), (0.285, 0.36, 0.30)), 0.01)
    return d + 0.006 * np.sin(P[..., 0] * 31) * np.sin(P[..., 2] * 27)


def brain(Q):
    P = Q - H
    X = side(P)
    d = ell(X, (0.125, 0.20, 0.58), (0.165, 0.34, 0.25))
    w = np.sin(P[..., 0] * 38 + 3.0 * np.sin(P[..., 1] * 17 + P[..., 2] * 9)) * np.sin(P[..., 1] * 30 + 3.0 * np.sin(P[..., 2] * 19 + P[..., 0] * 11))
    return d + 0.017 * np.abs(w) ** 0.6 - 0.005


# La mâchoire pend, fendue en deux par le milieu.
def jaw(Q):
    P = Q - H
    X = side(P)
    d = chain(X, [(0.27, 0.18, 0.06), (0.25, 0.42, -0.16), (0.16, 0.66, -0.24)], [0.08, 0.078, 0.07], 0.04)
    return smin(d, cap(X, (0.17, 0.62, -0.24), (0.11, 0.72, -0.20), 0.06, 0.045), 0.04)


print("[patient] formes...", flush=True)
v, f = sdf_mesh(body, (-2.6, -1.25, -0.06), (2.6, 1.15, 5.15), 0.038)
v, f = decimated(v, f, 8200)
corps = add("corps", v, f, "peau", 1.0, 80)
WM = [(A(ARM[1]) * 0.5 + A(ARM[2]) * 0.5, 0.24), (A(ARM[1]) * A((-1, 1, 1)) * 0.55 + A(ARM[2]) * A((-1, 1, 1)) * 0.45, 0.24),
      (A((0, 0.45, 3.85)), 0.36), (A((-0.44, 0.2, 1.75)), 0.2)]
paint(corps, [("plaie", lambda c: np.any([np.linalg.norm(c - p, axis=1) < r for p, r in WM], axis=0)),
              ("os", lambda c: (np.linalg.norm(c - A((0, 0.45, 3.85)), axis=1) < 0.30) & (ribs(side(c)) < 0.02)),
              ("plaie", lambda c: cap(side(c), DOS[0], A(DOS[0]) * 0.75 + A(DOS[1]) * 0.25, 0.0) < 0.21)])
v, f = sdf_mesh(head, tuple(H - A((0.5, 0.4, 0.3))), tuple(H + A((0.5, 0.95, 0.8))), 0.018)
v, f = decimated(v, f, 1700)
tete = add("tete", v, f, "peau", 1.8, 80)
paint(tete, [("os", lambda c: (c - H)[:, 2] > SCIE - 0.09), ("plaie", lambda c: np.abs((c - H)[:, 2] - SCIE + 0.10) < 0.025),
             ("noir", lambda c: np.linalg.norm(side(c - H) - A(EYES[0][0]), axis=1) < 0.107),
             ("plaie", lambda c: ell(side(c - H), (0, 0.55, -0.06), (0.18, 0.36, 0.10)) < 0)])
v, f = sdf_mesh(brain, tuple(H - A((0.35, 0.25, -0.2))), tuple(H + A((0.35, 0.62, 0.92))), 0.0135)
v, f = decimated(v, f, 1700)
paint(add("cerveau", v, f, "cerveau", 1.8, 80), [("plaie", lambda c: np.abs((c - H)[:, 0]) < 0.022)])
v, f = sdf_mesh(jaw, tuple(H - A((0.45, 0.1, 0.45))), tuple(H + A((0.45, 0.9, 0.25))), 0.02)
v, f = decimated(v, f, 560)
paint(add("machoire", v, f, "peau", 1.4, 80), [("plaie", lambda c: np.abs((c - H)[:, 0]) < 0.17), ("os", lambda c: ((c - H)[:, 2] > -0.17) & ((c - H)[:, 1] > 0.45))])
for s in (-1, 1):                           # yeux : deux points verts au fond des trous
    lathe("yeux", [(0.004, 0.032), (0.022, 0.02), (0.028, 0.0), (0.004, -0.02)], "serum", 8, Matrix.Translation(HV + Vector((s * 0.135, 0.575, 0.31))) @ Matrix.Rotation(-math.pi / 2, 4, "X"), 1.4)
    for k in range(5):
        x, y = 0.03 + k * 0.035, 0.70 - k * 0.055
        tube("dent_h", [HV + Vector((s * x, y, 0.02)), HV + Vector((s * x, y + 0.01, -0.08 - 0.035 * (k % 2)))], [0.017, 0.004], "croc", 5, 0.9, angle=80)
        p = Vector((s * (0.13 + k * 0.022), 0.70 - k * 0.065, -0.19 + k * 0.008))
        tube("dent_b", [HV + p, HV + p + Vector((-s * 0.02, 0.015, 0.11 + 0.03 * (k % 2)))], [0.017, 0.004], "croc", 5, 0.9, angle=80)
    # Écarteurs vissés dans les tempes.
    tube("tete_fer", [HV + Vector((s * 0.27, 0.42, 0.44)), HV + Vector((s * 0.42, 0.40, 0.50)), HV + Vector((s * 0.42, 0.22, 0.86))], [0.014] * 3, "acier", 6, 0.8)
tube("tete_fer", [HV + Vector((0.45 * math.cos(t * math.tau / 20), 0.20 + 0.50 * math.sin(t * math.tau / 20), 0.47)) for t in range(20)], [0.017] * 20, "acier", 6, 0.8, True)
for k in range(6):
    t = math.tau * (k + 0.5) / 6
    p = HV + Vector((0.45 * math.cos(t), 0.20 + 0.50 * math.sin(t), 0.47))
    q = HV + Vector((0.27 * math.cos(t), 0.20 + 0.34 * math.sin(t), 0.45))
    tube("tete_fer", [p + (p - q) * 0.35, q], [0.016, 0.009], "acier", 6, 0.7)


def surface(p, d, fn=trunk):
    p, d = A(p, float), A(d, float) / np.linalg.norm(d)
    for _ in range(60):
        s = float(fn(p[None, :])[0])
        if s < 0.004:
            break
        p = p + d * s * 0.8
    return p


# Camisole : toile posée sur le torse, ouverte et déchirée devant.
def wrap(name, z0, z1, a0, a1, nu, nv, off, mat, rag=0.0, flare=0.0):
    vv, ff = [], []
    for i in range(nu + 1):
        t = a0 + (a1 - a0) * i / nu
        o = A((math.sin(t), math.cos(t), 0.0))
        for j in range(nv + 1):
            w = j / nv
            z = z0 + (z1 - z0 - rag * abs(math.sin(i * 2.3)) * (1 if z1 < z0 else 0)) * w
            p = surface(A((0, 0.0, max(z, 2.82))) + o * 1.6, -o)       # sous les hanches, la toile tombe droit
            p[2] = z
            vv.append(p + o * (off + 0.010 * math.sin(i * 1.7 + j * 2.1) + flare * w * w))
    k = len(vv)
    for i in range(nu + 1):
        t = a0 + (a1 - a0) * i / nu
        o = A((math.sin(t), math.cos(t), 0.0))
        vv += [vv[i * (nv + 1) + j] - o * 0.016 for j in range(nv + 1)]
    for i in range(nu):
        for j in range(nv):
            q = i * (nv + 1) + j
            ff += [(q, q + 1, q + nv + 2, q + nv + 1), (k + q, k + q + nv + 1, k + q + nv + 2, k + q + 1)]
    edge = [j for j in range(nv + 1)] + [i * (nv + 1) + nv for i in range(1, nu + 1)] + [nu * (nv + 1) + j for j in range(nv - 1, -1, -1)] + [i * (nv + 1) for i in range(nu - 1, 0, -1)]
    for a, b in zip(edge, edge[1:] + edge[:1]):
        ff.append((a, k + a, k + b, b))
    return add(name, [Vector(p) for p in vv], ff, mat, 1.0, 70)


wrap("toile", 4.22, 2.78, 0.62, math.tau - 0.62, 30, 12, 0.045, "toile", 0.0)
wrap("pagne", 2.92, 1.90, -0.7, 0.75, 12, 7, 0.06, "toile", 0.35, 0.05)
wrap("pagne", 2.92, 2.05, math.pi - 0.8, math.pi + 0.7, 12, 7, 0.06, "toile", 0.35, 0.05)
for z, t0, t1 in ((3.98, 0.75, math.tau - 0.35), (3.42, 0.35, math.tau - 0.75), (2.90, 0.0, math.tau * 0.97)):
    n = 22
    pts = []
    for i in range(n):
        t = t0 + (t1 - t0) * i / (n - 1)
        o = A((math.sin(t), math.cos(t), 0.0))
        pts.append(surface(A((0, 0, z)) + o * 1.6, -o) + o * 0.075)
    vv = [Vector(p + A((0, 0, dz))) for p in pts for dz in (-0.05, 0.05)]
    ff = [(2 * i, 2 * i + 1, 2 * i + 3, 2 * i + 2) for i in range(n - 1)]
    k = len(vv)
    vv += [Vector((p.x * 0.975, p.y * 0.975, p.z)) for p in vv]
    ff += [(k + a, k + d_, k + c_, k + b) for a, b, c_, d_ in ff]
    ff += [(2 * i + e, 2 * i + 2 + e, k + 2 * i + 2 + e, k + 2 * i + e) for i in range(n - 1) for e in (0, 1)]
    add("sangle", vv, ff, "cuir", 0.9, 60)
    e, u = pts[-1], pts[-1] - pts[-2]
    u = Vector(u / np.linalg.norm(u))
    tube("sangle", [Vector(e), Vector(e) + u * 0.12 + Vector((0, 0.05, -0.1)), Vector(e) + u * 0.12 + Vector((0, 0.06, -0.5))], [0.035, 0.03, 0.02], "cuir", 4, 0.9)
    box("boucle", pts[0], (0.12, 0.05, 0.13), "acier", 0.8)

# Bonbonnes de sérum dans le dos, et les tuyaux qui montent au crâne.
for s, z, ln in ((-1, 3.62, 0.62), (1, 3.50, 0.70)):
    c = Vector((s * 0.21, -0.60, z))
    m = Matrix.Translation(c) @ Matrix.Rotation(0.12, 4, "X")
    lathe("bonbonne", [(0.115, 0.03), (0.125, 0.07), (0.125, ln - 0.07), (0.115, ln - 0.03)], "serum", 14, m, 1.0)
    for z0, z1 in ((-0.04, 0.05), (ln * 0.5 - 0.025, ln * 0.5 + 0.025), (ln - 0.05, ln + 0.04)):
        lathe("bonbonne", [(0.06, z0 - 0.02), (0.145, z0), (0.145, z1), (0.06, z1 + 0.02)], "acier", 14, m, 0.8)
    for k in range(4):
        t = math.tau * (k + 0.5) / 4
        u = Vector((0.142 * math.cos(t), 0.142 * math.sin(t), 0))
        tube("bonbonne", [m @ u, m @ (u + Vector((0, 0, ln)))], [0.012] * 2, "acier", 5, 0.6)
    top = m @ Vector((0, 0, ln + 0.04))
    tube("tuyau", [top, top + Vector((s * 0.03, -0.06, 0.14)), Vector((s * 0.30, -0.42, 4.72)), Vector((s * 0.30, -0.05, 5.02))], [0.032] * 4, "noir", 7, 0.8)
    tube("tuyau_t", [Vector((s * 0.30, -0.05, 5.02)), Vector((s * 0.33, 0.30, 5.16)), Vector((s * 0.27, 0.62, 5.12)), Vector((s * 0.20, 0.72, 5.10))], [0.032, 0.032, 0.03, 0.026], "noir", 7, 0.8)
    tube("tuyau", [m @ Vector((0, 0, -0.04)), Vector((s * 0.24, -0.55, z - 0.25)), Vector((s * 0.15, -0.20, z - 0.45))], [0.03] * 3, "noir", 7, 0.8)
    box("bonbonne", (s * 0.12, -0.42, z + ln * 0.5), (0.20, 0.10, 0.12), "acier", 0.8)

# Scalpels au bout des doigts.
RIG = {n: "tete" for n in ("tete", "cerveau", "yeux", "dent_h", "tete_fer")}
RIG.update({"machoire": "machoire", "dent_b": "machoire", "bonbonne": "torse", "tuyau": "torse", "tuyau_t": "cou", "boucle": "torse"})
for nm, F, ln in (("bras", FA, 0.46), ("dos", FD, 0.30)):
    for s, c in ((1, "d"), (-1, "g")):
        RIG[f"lame_{nm}_{c}"] = f"{nm}_{c}3"
        for b, q, t, d in F:
            t, d = A(t), (A(t) - A(q)) / np.linalg.norm(A(t) - A(q))
            w = np.cross(d, A((1.0, 0, 0)))
            w /= np.linalg.norm(w)
            n = np.cross(d, w)
            M = lambda p: Vector((s * p[0], p[1], p[2]))  # noqa: E731
            tube(f"lame_{nm}_{c}", [M(t - d * 0.07), M(t + d * 0.05)], [0.040, 0.030], "acier", 6, 0.8)
            base = t + d * 0.03
            vv = [M(base + n * e + w * h + d * u) for e in (-0.005, 0.005) for h, u in ((-0.016, 0.0), (0.02, 0.0), (0.045, ln * 0.45), (0.0, ln), (-0.022, ln * 0.6))]
            ff = [(0, 1, 2, 3, 4), (5, 9, 8, 7, 6)] + [(i, 5 + i, 5 + (i + 1) % 5, (i + 1) % 5) for i in range(5)]
            add(f"lame_{nm}_{c}", vv, ff, "acier", 1.0, 30)

BONES = [("bassin", (0, 0, 2.7), (0, 0, 3.1), None, 0.3), ("torse", (0, 0, 3.1), (0, 0.05, 4.25), "bassin", 0.42),
         ("cou", (0, 0.05, 4.25), tuple(H), "torse", 0.16), ("tete", tuple(H), (0, 0.95, 5.5), "cou", 0.4),
         ("machoire", tuple(H + A((0, 0.18, 0.05))), tuple(H + A((0, 0.7, -0.24))), "tete", 0.1)]
BONES += limb_bones("bras", ARM, "torse", AR) + limb_bones("dos", DOS, "torse", DR) + limb_bones("jambe", LEG, "bassin", LR)
finish("Patient", OUT, BONES, RIG, (pustule(),))
