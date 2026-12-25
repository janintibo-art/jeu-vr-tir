"""Les meubles de l'asile, sur les mêmes 4 images : Lits, Fauteuils, Tables,
Baignoires, Brancards (noms lus par scripts/world/asile.gd).

Repère : x = largeur, y = longueur, z en haut, 0 = le sol au centre du meuble.
Dans le jeu, y devient -z : la tête du lit est donc vers +y, et le fauteuil
roulant regarde vers -y. Tailles au sol à garder : Asile.SIZES.
    python meubles.py -- [dossier] [taille]
"""
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from atelier import *  # noqa: E402,F403

OUT = out_dir("meubles")
random.seed(12)
material("fer", ((0.40, 0.43, 0.36), (0.20, 0.085, 0.04)), (0.45, 0.85), (0.0, 0.15), 0.003, 0.1)
material("chrome", ((0.42, 0.42, 0.40), (0.23, 0.12, 0.07)), (0.25, 0.7), (0.9, 0.3), 0.001, -0.1)
material("tissu", ((0.52, 0.46, 0.33), (0.30, 0.22, 0.12)), (0.92, 1.0), (0, 0), 0.006, 0.45)
material("drap", ((0.56, 0.54, 0.47), (0.36, 0.32, 0.24)), (0.9, 1.0), (0, 0), 0.004, 0.42)
material("cuir", ((0.13, 0.06, 0.03), (0.05, 0.025, 0.015)), (0.4, 0.7), (0, 0), 0.002, 0.0)
material("caoutchouc", ((0.03, 0.03, 0.03), (0.075, 0.07, 0.06)), (0.8, 0.95), (0, 0), 0.001, 0.0)
material("bois", ((0.25, 0.155, 0.085), (0.10, 0.06, 0.035)), (0.6, 0.9), (0, 0), 0.004, 0.2, wood=True)
material("email", ((0.74, 0.72, 0.63), (0.42, 0.33, 0.21)), (0.14, 0.45), (0, 0), 0.001, 0.2)
material("eau", ((0.075, 0.004, 0.003), (0.035, 0.002, 0.002)), (0.04, 0.1), (0, 0), 0.004, 0.0)
material("peau", ((0.36, 0.34, 0.27), (0.2, 0.21, 0.17)), (0.45, 0.65), (0, 0), 0.003, 0.35)
A = np.array


def rod(g, pts, r=0.017, mat="fer", sides=7, w=1.0, closed=False):
    return tube("tube", pts, [r] * len(pts), mat, sides, w, closed, g, 60)


def arc(c, r, a0, a1, n, axis="y"):
    """Arc de cercle dans le plan perpendiculaire à axis."""
    out = []
    for k in range(n + 1):
        t = a0 + (a1 - a0) * k / n
        u, v = r * math.cos(t), r * math.sin(t)
        out.append((c[0] + u, c[1], c[2] + v) if axis == "y" else (c[0], c[1] + u, c[2] + v))
    return out


def sheet(g, fn, nu, nv, mat, thick=0.008, w=1.0):
    """Tissu ou cuir : surface fn(u, v) -> (x, y, z), avec une épaisseur."""
    P = [[Vector(fn(i / nu, j / nv)) for j in range(nv + 1)] for i in range(nu + 1)]
    top, bot = [], []
    for i in range(nu + 1):
        for j in range(nv + 1):
            du = P[min(i + 1, nu)][j] - P[max(i - 1, 0)][j]
            dv = P[i][min(j + 1, nv)] - P[i][max(j - 1, 0)]
            n = du.cross(dv).normalized()
            top.append(P[i][j] + n * thick / 2)
            bot.append(P[i][j] - n * thick / 2)
    m, N = nv + 1, len(top)
    f = []
    for i in range(nu):
        for j in range(nv):
            a = i * m + j
            f += [(a, a + m, a + m + 1, a + 1), (N + a, N + a + 1, N + a + m + 1, N + a + m)]
    edge = [i * m for i in range(nu)] + [nu * m + j for j in range(nv)] + [i * m + nv for i in range(nu, 0, -1)] + list(range(nv, 0, -1))
    for k, a in enumerate(edge):
        b = edge[(k + 1) % len(edge)]
        f.append((a, N + a, N + b, b))
    return add("tissu", top + bot, f, mat, w, 60, g)


def rbox(P, c, h, r):
    q = np.abs(P - A(c)) - (A(h) - r)
    return np.linalg.norm(np.maximum(q, 0), axis=-1) + np.minimum(q.max(-1), 0) - r


def soft(g, fn, lo, hi, step, tris, mat, w=1.0):
    v, f = sdf_mesh(fn, lo, hi, step)
    v, f = decimated(v, f, tris)
    return add("mou", v, f, mat, w, 80, g)


def caster(g, x, y, r=0.05, top=0.16):
    lathe("roue", [(r * 0.55, -0.016), (r, -0.011), (r, 0.011), (r * 0.55, 0.016)], "caoutchouc", 12,
          Matrix.Translation((x, y, r)) @ Matrix.Rotation(math.pi / 2, 4, "Y"), 0.8, g)
    for s in (-1, 1):
        box("fourche", (x + s * 0.021, y, r + 0.03), (0.005, 0.024, 0.09), "chrome", 0.7, group=g)
    rod(g, [(x, y, r + 0.075), (x, y, top)], 0.012, "chrome", 6)


def strap(g, pts, width=0.05, mat="cuir"):
    """Sangle plate le long d'une ligne (dans le plan x-z)."""
    n = len(pts) - 1

    def fn(u, v):
        t = u * n
        i = min(int(t), n - 1)
        p = Vector(pts[i]).lerp(Vector(pts[i + 1]), t - i)
        return (p.x, p.y + (v - 0.5) * width, p.z)
    return sheet(g, fn, n * 2, 1, mat, 0.006, 1.1)


def folds(x, y, k=1.0):
    return k * (0.012 * math.sin(y * 21 + 3 * math.sin(x * 7)) + 0.008 * math.sin(x * 26 + y * 11) + 0.006 * math.sin(y * 47 - x * 13))


# ------------------------------------------------------------ lit de contention
def bed():
    g = []
    for y, top, bars in ((0.95, 1.12, 5), (-0.95, 0.86, 5)):
        k = 0.13
        rod(g, [(-0.43, y, 0.03), (-0.43, y, top - k)] + arc((-0.43 + k, y, top - k), k, math.pi * 0.85, math.pi / 2, 3)
            + arc((0.43 - k, y, top - k), k, math.pi / 2, math.pi * 0.15, 3) + [(0.43, y, top - k), (0.43, y, 0.03)], 0.02, sides=8)
        rod(g, [(-0.43, y, 0.42), (0.43, y, 0.42)], 0.014)
        rod(g, [(-0.43, y, top - 0.2), (0.43, y, top - 0.2)], 0.012)
        for i in range(bars):
            x = -0.29 + i * 0.145
            # Un barreau tordu : quelqu'un a tiré dessus.
            bend = 0.06 if (i == 1 and y > 0) else 0.0
            rod(g, [(x, y, 0.42), (x + bend, y - bend * 0.8, (0.42 + top) / 2), (x, y, top - 0.012)], 0.009, sides=5)
        for x in (-0.43, 0.43):
            lathe("pied", [(0.012, 0.0), (0.027, 0.006), (0.027, 0.03), (0.02, 0.04)], "caoutchouc", 8, Matrix.Translation((x, y, 0)), 0.7, g)
            lathe("boule", [(0.004, 0.026), (0.018, 0.018), (0.026, 0.0), (0.018, -0.018), (0.004, -0.026)], "fer", 8, Matrix.Translation((x, y, 0.42)), 0.7, g)
    for x in (-0.42, 0.42):
        box("cadre", (x, 0, 0.42), (0.03, 1.88, 0.045), "fer", group=g)
    for i in range(9):
        y = -0.84 + i * 0.21
        rod(g, [(-0.41, y, 0.425), (0, y, 0.40), (0.41, y, 0.425)], 0.005, "chrome", 4, 0.6)

    def matelas(P):
        d = rbox(P, (0, 0, 0.525), (0.415, 0.925, 0.085), 0.05)
        sag = 0.05 * np.exp(-(P[..., 0] / 0.28) ** 2 - (P[..., 1] / 0.65) ** 2)
        d = d + np.where(P[..., 2] > 0.5, sag, 0.0)
        tuft = np.cos(P[..., 0] * math.pi / 0.2) * np.cos(P[..., 1] * math.pi / 0.23)
        return d + 0.011 * np.clip(tuft, 0, 1) ** 5 + 0.003 * np.sin(P[..., 1] * 31 + P[..., 0] * 17)
    soft(g, matelas, (-0.46, -0.98, 0.41), (0.46, 0.98, 0.64), 0.0145, 760, "tissu")

    def oreiller(P):
        d = rbox(P, (0.02, 0.70, 0.655), (0.27, 0.165, 0.06), 0.058)
        d = d + 0.05 * np.exp(-((P[..., 0] - 0.02) / 0.12) ** 2 - ((P[..., 1] - 0.69) / 0.09) ** 2) * (P[..., 2] > 0.65)
        return d + 0.005 * np.sin(P[..., 0] * 43) * np.sin(P[..., 1] * 37 + 1)
    soft(g, oreiller, (-0.3, 0.5, 0.57), (0.34, 0.9, 0.75), 0.011, 380, "drap", 1.1)

    # Drap froissé, repoussé vers les pieds, qui pend d'un côté.
    def drap(u, v):
        y = -0.88 + 0.86 * v + 0.10 * math.sin(u * 5 + 1) * v
        s = -0.40 + 1.22 * u
        if s < 0.40:
            x, z = s, 0.625 - 0.04 * math.exp(-(s / 0.28) ** 2) * (0.4 + 0.6 * v) + abs(folds(s, y, 1.6))
        else:
            t = s - 0.40
            x, z = 0.435 + folds(t, y, 1.3) + 0.02, 0.615 - t * (0.9 + 0.12 * math.sin(y * 9))
        return (x, y, z)
    sheet(g, drap, 15, 13, "drap", 0.01)
    for y, hang in ((0.38, 0.30), (-0.02, 0.42)):
        strap(g, [(-0.44, y, 0.45), (-0.435, y, 0.60), (-0.3, y, 0.635), (0.0, y, 0.60), (0.3, y, 0.635), (0.437, y, 0.60), (0.452, y + 0.02, 0.6 - hang * 0.6), (0.47, y + 0.03, 0.6 - hang)], 0.055)
        box("boucle", (0.12, y, 0.625), (0.05, 0.075, 0.012), "chrome", 0.7, group=g)
    # Menotte de cuir au montant.
    rod(g, arc((-0.40, 0.55, 0.66), 0.045, 0, math.tau * 0.95, 9, "x"), 0.014, "cuir", 5)
    return g


# ------------------------------------------------------------ fauteuil roulant (regarde vers -y)
def chair():
    g = []
    for s in (-1, 1):
        x = s * 0.305
        c = (x, 0.09, 0.30)
        n = 22
        rod(g, arc(c, 0.285, 0, math.tau * (n - 1) / n, n - 1, "x"), 0.015, "caoutchouc", 6, 0.8, True)
        rod(g, arc(c, 0.262, 0, math.tau * (n - 1) / n, n - 1, "x"), 0.009, "chrome", 4, 0.6, True)
        rod(g, arc((x + s * 0.035, 0.09, 0.30), 0.235, 0, math.tau * (n - 1) / n, n - 1, "x"), 0.007, "chrome", 5, 0.6, True)
        lathe("moyeu", [(0.012, -0.03), (0.028, -0.022), (0.028, 0.022), (0.012, 0.03)], "chrome", 8,
              Matrix.Translation(c) @ Matrix.Rotation(math.pi / 2, 4, "Y"), 0.7, g)
        for k in range(12):
            if s > 0 and k in (3, 4, 8):
                continue                                   # rayons cassés
            t = math.tau * k / 12
            o = 0.018 * (1 if k % 2 else -1)
            rod(g, [(x + o, 0.09, 0.30), (x, 0.09 + 0.26 * math.cos(t), 0.30 + 0.26 * math.sin(t))], 0.0028, "chrome", 3, 0.4)
        for k in range(3):
            t = math.tau * k / 3 + 0.4
            rod(g, [(x, 0.09 + 0.255 * math.cos(t), 0.30 + 0.255 * math.sin(t)), (x + s * 0.035, 0.09 + 0.235 * math.cos(t), 0.30 + 0.235 * math.sin(t))], 0.004, "chrome", 3, 0.4)
        x = s * 0.24
        rod(g, [(x, 0.24, 0.20), (x, 0.245, 0.50), (x, 0.27, 0.92), (x, 0.31, 0.985), (x, 0.40, 0.985)], 0.013, "chrome")
        rod(g, [(x, 0.33, 0.985), (x, 0.42, 0.985)], 0.018, "caoutchouc", 7, 0.8)
        rod(g, [(x, 0.25, 0.70), (x, -0.16, 0.70), (x, -0.215, 0.65), (x, -0.23, 0.48), (x, -0.25, 0.20)], 0.012, "chrome")
        rod(g, [(x, 0.24, 0.485), (x, -0.23, 0.485)], 0.012, "chrome")
        rod(g, [(x, 0.24, 0.22), (x, -0.25, 0.22)], 0.011, "chrome")
        rod(g, [(x, -0.23, 0.47), (x * 0.95, -0.33, 0.22), (x * 0.95, -0.37, 0.10)], 0.010, "chrome")
        box("cale", (s * 0.135, -0.40, 0.09 + (0.03 if s > 0 else 0)), (0.17, 0.15, 0.012), "chrome", 0.8, Matrix.Rotation(0.25 if s < 0 else -0.5, 3, "X"), g)
        soft_pad = [(x, 0.17, 0.722), (x, -0.13, 0.722)]
        tube("accoudoir", soft_pad, [0.026, 0.026], "cuir", 7, 1.0, group=g)
        caster(g, x, -0.26, 0.065, 0.22)
        strap(g, [(x - 0.045, -0.03, 0.735), (x - 0.02, -0.03, 0.765), (x + 0.02, -0.03, 0.765), (x + 0.045, -0.03, 0.735)], 0.05)
    rod(g, [(-0.24, 0.20, 0.22), (0.24, -0.18, 0.47)], 0.009, "chrome", 5)
    rod(g, [(0.24, 0.20, 0.22), (-0.24, -0.18, 0.47)], 0.009, "chrome", 5)
    sheet(g, lambda u, v: (-0.235 + 0.47 * u, 0.235 - 0.46 * v, 0.50 - 0.055 * math.sin(math.pi * u) + 0.006 * math.sin(v * 17 + u * 9)), 9, 7, "cuir", 0.014)
    # Dossier fendu : un coin s'est décousu et pend.
    def back(u, v):
        z = 0.53 + 0.40 * v
        tear = max(0.0, v - 0.62) * max(0.0, u - 0.6) * 2.6
        return (-0.235 + 0.47 * u - tear * 0.12, 0.25 + 0.03 * v + 0.05 * math.sin(math.pi * u) - tear * 0.30, z - tear * 0.42)
    sheet(g, back, 10, 8, "cuir", 0.012)
    strap(g, [(-0.24, 0.17, 0.60), (-0.15, 0.10, 0.585), (0.02, 0.05, 0.545), (0.16, -0.05, 0.50), (0.21, -0.22, 0.47), (0.215, -0.26, 0.33)], 0.045)
    return g


# ------------------------------------------------------------ table du réfectoire et ses bancs
def plank(g, x, y0, y1, z, w, h, mat="bois", tilt=0.0):
    n = 5
    v, f = [], []
    for i in range(n + 1):
        y = y0 + (y1 - y0) * i / n
        dz = 0.006 * math.sin(y * 3 + x * 17)
        dx = random.uniform(-0.004, 0.004)
        for a, b in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
            v.append(Vector((x + dx + a * w / 2, y + (random.uniform(-0.012, 0.012) if i in (0, n) else 0), z + dz + b * h / 2 + a * tilt)))
    for i in range(n):
        for k in range(4):
            q = (k + 1) % 4
            f.append((i * 4 + k, i * 4 + q, i * 4 + 4 + q, i * 4 + 4 + k))
    f += [(0, 1, 2, 3), tuple(range(n * 4, n * 4 + 4))]
    add("planche", v, f, mat, 1.0, 40, g)


def table():
    g = []
    for i in range(5):
        plank(g, -0.344 + i * 0.172, -1.1, 1.1 - (0.24 if i == 3 else 0), 0.765, 0.162, 0.045, tilt=random.uniform(-0.003, 0.003))
    for y in (-0.85, 0.85):
        box("traverse", (0, y, 0.72), (0.78, 0.07, 0.045), "bois", group=g)
        for s in (-1, 1):
            rod(g, [(s * 0.33, y, 0.71), (s * 0.35, y, 0.35), (s * 0.40, y, 0.015)], 0.02, sides=8)
            rod(g, [(s * 0.345, y, 0.42), (0, y * 0.45, 0.70)], 0.009, sides=5)
        rod(g, [(-0.36, y, 0.28), (0.36, y, 0.28)], 0.012)
    rod(g, [(0, -0.85, 0.28), (0, 0.85, 0.28)], 0.012)
    for s in (-1, 1):
        for k in (-1, 1):
            plank(g, s * 0.75 + k * 0.071, -1.05, 1.05, 0.452, 0.132, 0.038)
        for y in (-0.8, 0.8):
            rod(g, [(s * 0.75 - 0.12, y, 0.012), (s * 0.75 - 0.10, y, 0.43), (s * 0.75 + 0.10, y, 0.43), (s * 0.75 + 0.12, y, 0.012)], 0.016)
    top = 0.79
    for x, y, a in ((0.18, -0.42, 0.0), (-0.2, 0.45, 0.0), (0.15, 0.78, 2.6)):     # assiettes de fer, une retournée
        m = Matrix.Translation((x, y, top + (0.0 if a == 0 else 0.028))) @ Matrix.Rotation(math.pi if a else 0.0, 4, "X")
        lathe("assiette", [(0.02, 0.0), (0.075, 0.002), (0.115, 0.024), (0.118, 0.026), (0.113, 0.027), (0.072, 0.007), (0.01, 0.006)], "chrome", 14, m, 0.8, g)
    lathe("gobelet", [(0.03, 0.0), (0.036, 0.09), (0.038, 0.092), (0.033, 0.09), (0.028, 0.008), (0.004, 0.007)], "chrome", 10, Matrix.Translation((-0.22, -0.28, top)), 0.7, g)
    lathe("gobelet", [(0.03, 0.0), (0.036, 0.09), (0.038, 0.092), (0.033, 0.09), (0.028, 0.008), (0.004, 0.007)], "chrome", 10,
          Matrix.Translation((-0.05, 0.62, top + 0.036)) @ Matrix.Rotation(0.7, 4, "Z") @ Matrix.Rotation(math.pi / 2, 4, "X"), 0.7, g)
    # Ce qu'il y avait à manger, et un couteau planté.
    soft(g, lambda P: smin(ell(P, (0.18, -0.42, top + 0.015), (0.07, 0.06, 0.022)), ell(P, (0.21, -0.40, top + 0.03), (0.03, 0.035, 0.02)), 0.02)
         + 0.004 * np.sin(P[..., 0] * 90) * np.sin(P[..., 1] * 80), (0.09, -0.5, top - 0.01), (0.27, -0.34, top + 0.06), 0.006, 160, "eau", 1.0)
    box("lame", (0.02, 0.1, top + 0.06), (0.003, 0.024, 0.13), "chrome", 0.8, Matrix.Rotation(0.2, 3, "Y"), g)
    tube("manche", [(0.033, 0.1, top + 0.12), (0.055, 0.1, top + 0.225)], [0.013, 0.015], "bois", 6, 0.8, group=g)
    return g


# ------------------------------------------------------------ baignoire d'hydrothérapie
def bath():
    g = []

    def tub(P, grow):
        q = A((0.355 + grow, 0.83 + grow, 0.0))
        z = P[..., 2]
        k = np.clip((z - 0.14) / 0.45, 0, 1) ** 0.45               # s'évase vers le haut
        qx, qy = np.abs(P[..., 0]) / (q[0] * (0.62 + 0.38 * k)), np.abs(P[..., 1]) / (q[1] * (0.80 + 0.20 * k))
        r = (qx ** 3.2 + qy ** 3.2) ** (1 / 3.2)
        return (r - 1) * 0.33

    def shell(P):
        out = np.maximum(tub(P, 0.0), 0.13 - P[..., 2])
        out = smax(out, P[..., 2] - 0.63, 0.01)
        d = smax(out, -np.maximum(tub(P, -0.035), 0.17 - P[..., 2]), 0.012)
        rim = np.sqrt((tub(P, 0.0) + 0.006) ** 2 + (P[..., 2] - 0.63) ** 2) - 0.024
        return smin(d, rim, 0.015)
    soft(g, shell, (-0.44, -0.92, 0.10), (0.44, 0.92, 0.68), 0.0155, 1500, "email", 1.1)
    n = 26
    v = [Vector((0, 0, 0.535))]
    for k in range(n):
        t = math.tau * k / n
        c, s = math.cos(t), math.sin(t)
        r = (abs(c / 0.325) ** 3.2 + abs(s / 0.80) ** 3.2) ** (-1 / 3.2)
        v.append(Vector((c * r, s * r, 0.535)))
    add("eau", v, [(0, 1 + k, 1 + (k + 1) % n) for k in range(n)], "eau", 1.0, 40, g)
    for sx in (-1, 1):
        for sy in (-1, 1):                                       # pattes de lion
            tube("patte", [(sx * 0.21, sy * 0.60, 0.20), (sx * 0.30, sy * 0.66, 0.13), (sx * 0.29, sy * 0.67, 0.05), (sx * 0.33, sy * 0.69, 0.015)], [0.045, 0.038, 0.022, 0.032], "fer", 7, 0.9, group=g)
    # Robinet et tuyau.
    rod(g, [(0.0, -0.875, 0.02), (0.0, -0.875, 0.76), (0.0, -0.85, 0.80), (0.0, -0.76, 0.80), (0.0, -0.735, 0.77), (0.0, -0.735, 0.74)], 0.015, "chrome", 7)
    for s in (-1, 1):
        rod(g, [(0, -0.875, 0.70), (s * 0.09, -0.875, 0.70)], 0.012, "chrome", 6)
        for a in (0, math.pi / 2):
            rod(g, [(s * 0.1, -0.875 + 0.032 * math.cos(a), 0.70 + 0.032 * math.sin(a)), (s * 0.1, -0.875 - 0.032 * math.cos(a), 0.70 - 0.032 * math.sin(a))], 0.007, "chrome", 5, 0.7)

    # La toile sanglée par-dessus, comme dans les vrais asiles.
    def toile(u, v):
        y = -0.72 + 0.98 * v
        s = -1.18 + 2.36 * u
        half = 0.395
        if abs(s) < 1.0:
            x = s * half
            z = 0.668 - 0.055 * (1 - s * s) * (0.6 + 0.4 * v) + abs(folds(x, y, 0.8))
        else:
            x = math.copysign(half + 0.012 + abs(folds(0.2, y, 0.8)), s)
            z = 0.66 - (abs(s) - 1.0) * 0.75 - 0.012 * math.sin(y * 19)
        return (x, y + 0.03 * math.sin(u * 7) * v, z)
    sheet(g, toile, 18, 13, "tissu", 0.01)
    for y in (-0.5, 0.02):
        strap(g, [(-0.425, y, 0.36), (-0.43, y, 0.60), (-0.40, y, 0.69), (-0.2, y, 0.65), (0, y, 0.635), (0.2, y, 0.65), (0.40, y, 0.69), (0.43, y, 0.60), (0.425, y, 0.36)], 0.055)
        box("boucle", (0.24, y, 0.675), (0.05, 0.078, 0.012), "chrome", 0.7, group=g)

    # Il est encore dedans : un bras pend par-dessus le bord.
    arm = [(0.16, 0.50, 0.55), (0.33, 0.49, 0.695), (0.44, 0.47, 0.62), (0.47, 0.455, 0.40)]

    def bras(P):
        d = chain(P, arm, [0.05, 0.042, 0.035, 0.024], 0.02)
        b = A(arm[3])
        d = smin(d, cap(P, b, b + A((0.005, -0.005, -0.07)), 0.027, 0.034), 0.015)
        for k, t in enumerate((-0.028, -0.009, 0.01, 0.028)):
            q = b + A((0.006, t, -0.09))
            d = smin(d, chain(P, [q, q + A((0.012, t * 0.2, -0.05)), q + A((-0.004, t * 0.3, -0.088))], [0.0105, 0.0095, 0.008], 0.004), 0.008)
        return smin(d, chain(P, [b + A((0, -0.03, -0.03)), b + A((0.01, -0.058, -0.07)), b + A((0.005, -0.062, -0.10))], [0.013, 0.011, 0.009], 0.005), 0.01)
    soft(g, bras, (0.08, 0.36, 0.18), (0.56, 0.6, 0.78), 0.0085, 620, "peau", 1.2)
    return g


# ------------------------------------------------------------ brancard, avec un mort sous le drap
def gurney():
    g = []
    for s in (-1, 1):
        x = s * 0.285
        for y in (-0.80, 0.80):
            rod(g, [(x, y, 0.80), (x, y, 0.16)], 0.015, "chrome")
            caster(g, x, y, 0.055, 0.17)
        rod(g, [(x, -0.93, 0.80), (x, 0.93, 0.80)], 0.016, "chrome")
        rod(g, [(x, -0.80, 0.26), (x, 0.80, 0.26)], 0.012, "chrome")
        rod(g, [(x, -0.78, 0.28), (x, 0.0, 0.79)], 0.008, "chrome", 5)
        rod(g, [(x, 0.78, 0.28), (x, 0.0, 0.79)], 0.008, "chrome", 5)
    for y in (-0.93, 0.93):
        rod(g, [(-0.285, y, 0.80), (-0.25, y * 1.05, 0.87), (0.25, y * 1.05, 0.87), (0.285, y, 0.80)], 0.013, "chrome")
    box("plateau", (0, 0, 0.255), (0.56, 1.58, 0.012), "chrome", group=g)
    soft(g, lambda P: rbox(P, (0, 0, 0.85), (0.29, 0.90, 0.04), 0.03), (-0.32, -0.94, 0.79), (0.32, 0.94, 0.91), 0.0145, 200, "cuir")

    def corps(x, y):
        """Hauteur du mort sous le drap (tête vers +y)."""
        def b(cx, cy, rx, ry, h):
            q = 1 - ((x - cx) / rx) ** 2 - ((y - cy) / ry) ** 2
            return h * math.sqrt(q) if q > 0 else 0.0
        h = max(b(0, 0.70, 0.105, 0.125, 0.20), b(0, 0.30, 0.215, 0.33, 0.175), b(0, -0.02, 0.18, 0.24, 0.13),
                b(-0.085, -0.40, 0.095, 0.44, 0.115), b(0.085, -0.40, 0.095, 0.44, 0.115), b(-0.09, -0.74, 0.055, 0.09, 0.20), b(0.10, -0.74, 0.055, 0.09, 0.19))
        return h

    def drap(u, v):
        y = -0.90 + 1.80 * v
        s = -0.68 + 1.36 * u
        long_ = 0.92 + 0.16 * math.sin(v * 9 + (2 if s > 0 else 0))
        if abs(s) <= 0.31:
            # Le tissu est tendu d'une bosse à l'autre : on moyenne autour.
            h = sum(corps(s + a, y + b) for a in (-0.045, 0, 0.045) for b in (-0.05, 0, 0.05)) / 9
            return (s, y, 0.903 + max(h, corps(s, y) * 0.97) + 0.35 * abs(folds(s, y)))
        t = (abs(s) - 0.31) * long_
        return (math.copysign(0.322 + 0.022 * abs(math.sin(y * 13 + s)) + 0.03 * t, s), y, 0.895 - t)
    sheet(g, drap, 26, 34, "drap", 0.008, 1.15)
    # La main dépasse, avec l'étiquette au doigt.
    hand = [(-0.33, 0.12, 0.90), (-0.375, 0.07, 0.82), (-0.385, 0.04, 0.64)]

    def main(P):
        d = chain(P, hand, [0.035, 0.032, 0.022], 0.02)
        b = A(hand[2])
        d = smin(d, cap(P, b, b + A((0, 0, -0.07)), 0.025, 0.032), 0.015)
        for t in (-0.026, -0.009, 0.009, 0.026):
            q = b + A((0, t, -0.09))
            d = smin(d, chain(P, [q, q + A((-0.012, t * 0.2, -0.045)), q + A((0.0, t * 0.3, -0.08))], [0.01, 0.009, 0.0075], 0.004), 0.008)
        return d
    soft(g, main, (-0.46, -0.03, 0.43), (-0.28, 0.2, 0.96), 0.008, 420, "peau", 1.2)
    box("etiquette", (-0.40, 0.03, 0.47), (0.003, 0.05, 0.08), "drap", 1.0, Matrix.Rotation(0.2, 3, "X"), g)
    for y in (0.36, -0.42):
        h = 0.905
        strap(g, [(-0.33, y, 0.70), (-0.345, y, 0.90), (-0.24, y, h + 0.10), (-0.1, y, h + corps(-0.1, y) + 0.02), (0.1, y, h + corps(0.1, y) + 0.02), (0.24, y, h + 0.10), (0.345, y, 0.90), (0.33, y, 0.70)], 0.05)
    return g


objs = []
for n, (name, fn) in enumerate((("Lits", bed), ("Fauteuils", chair), ("Tables", table), ("Baignoires", bath), ("Brancards", gurney))):
    ob = join(fn(), name)
    ob.location = (n * 4.0, 0, 0)          # pas d'ombre de l'un sur l'autre
    objs.append(ob)
    co = np.array([v.co[:] for v in ob.data.vertices])
    print("[meubles]", name, len(ob.data.polygons), "faces ; taille", np.round(co.max(0) - co.min(0), 2), flush=True)
unwrap(objs, 0.0012)
print("[meubles] triangles :", [len(o.data.polygons) for o in objs], flush=True)
bake_all(objs, OUT)
for o in objs:
    o.location = (0, 0, 0)
export(objs, OUT / "meubles.glb")
print("[meubles] terminé :", OUT)
