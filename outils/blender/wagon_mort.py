"""Le wagon de la mort (grand huit, niveau 7), modélisé dans Blender.

Un cercueil de fer et de planches monté sur roues : crâne cornu à l'avant
avec le phare dans la gueule, côtes le long des flancs, pierre tombale basse
qui porte le compteur, bougies, mains coupées agrippées au rebord.

Tout est fabriqué par ce script, puis « cuit » : un seul maillage par pièce,
une seule matière, 4 images (couleur, relief, orm = ombre / rugosité / métal,
lueur). Le jeu n'a donc que 3 objets à dessiner (caisse + 2 essieux).

    blender -b -P outils/blender/wagon_mort.py -- [dossier de sortie] [taille]
ou  python wagon_mort.py -- [dossier] [taille]     (module bpy)
Demande numpy et scikit-image (crâne et mains : formes lissées).

Repère Blender : x à droite, y vers l'avant, z en haut, 0 = le rail.
(Dans Godot : avant = -Z.) Le joueur est assis vers y = 0,1 ; il joue ASSIS :
rien ne dépasse 0,76 m et les flancs restent sous 0,6 m.
"""
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from atelier import *  # noqa: E402,F403

OUT = out_dir("wagon")
random.seed(13)
FLOOR = 0.34          # dessus du plancher
RIM = 0.46            # dessus du rebord
AXLE_Z, AXLE_Y = 0.28, 0.6

material("fer", ((0.13, 0.12, 0.115), (0.30, 0.115, 0.045)), (0.42, 0.88), (0.85, 0.15), 0.004, 0.25)
material("acier", ((0.33, 0.32, 0.31), (0.15, 0.08, 0.05)), (0.3, 0.6), (0.95, 0.6), 0.002, 0.2)
material("bois", ((0.21, 0.125, 0.07), (0.085, 0.047, 0.027)), (0.7, 0.9), (0.0, 0.0), 0.006, 0.5, wood=True)
material("os", ((0.68, 0.58, 0.41), (0.46, 0.35, 0.21)), (0.5, 0.75), (0.0, 0.0), 0.003, 0.24, cracks=11.0)
material("corne", ((0.085, 0.066, 0.052), (0.2, 0.15, 0.105)), (0.4, 0.65), (0.0, 0.0), 0.003, 0.12)
material("pierre", ((0.17, 0.17, 0.16), (0.09, 0.095, 0.08)), (0.8, 0.95), (0.0, 0.0), 0.005, 0.0, cracks=5.0)
material("chair", ((0.42, 0.33, 0.26), (0.27, 0.22, 0.19)), (0.5, 0.7), (0.0, 0.0), 0.0015, 0.42)
material("plaie", ((0.3, 0.02, 0.015), (0.12, 0.006, 0.006)), (0.25, 0.4), (0.0, 0.0), 0.004, 0.8)
material("cire", ((0.68, 0.6, 0.45), (0.55, 0.45, 0.3)), (0.35, 0.5), (0.0, 0.0), 0.001, 0.18, emit=(0.10, 0.035, 0.006))
material("lettres", ((0.33, 0.012, 0.008), (0.2, 0.006, 0.004)), (0.3, 0.5), (0.0, 0.0), 0.001, 0.0, emit=(0.55, 0.03, 0.01))
material("flamme", ((1, 0.6, 0.2), (1, 0.6, 0.2)), (1, 1), (0.0, 0.0), 0.0, 0.0, emit=(1.0, 0.55, 0.14))
material("phare", ((1, 0.8, 0.5), (1, 0.8, 0.5)), (1, 1), (0.0, 0.0), 0.0, 0.0, emit=(1.0, 0.78, 0.42))
material("oeil", ((1, 0.05, 0.0), (1, 0.05, 0.0)), (1, 1), (0.0, 0.0), 0.0, 0.0, emit=(1.0, 0.03, 0.0))


# ------------------------------------------------------------ crâne
def skull(P):
    X = P.copy()
    X[..., 0] = np.abs(X[..., 0])           # symétrique
    d = ell(X, (0, -0.12, 0.2), (0.35, 0.46, 0.36))
    d = smin(d, ell(X, (0, 0.12, -0.06), (0.25, 0.22, 0.27)), 0.1)
    d = smin(d, cap(X, (0.05, 0.29, 0.15), (0.25, 0.2, 0.14), 0.065), 0.06)       # arcades
    d = smin(d, cap(X, (0.22, 0.24, -0.07), (0.31, 0.02, -0.05), 0.05), 0.05)     # pommettes
    d = smin(d, cap(X, (0.31, 0.02, -0.05), (0.3, -0.18, 0.0), 0.035), 0.04)
    d = smin(d, ell(X, (0, 0.22, -0.23), (0.17, 0.15, 0.11)), 0.06)               # mâchoire du haut
    d = smax(d, -ell(X, (0.4, 0.08, 0.1), (0.11, 0.2, 0.2)), 0.08)                # tempes
    d = smax(d, -ell(X, (0.135, 0.34, 0.035), (0.095, 0.17, 0.088)), 0.025)       # orbites
    d = smax(d, -ell(X, (0.03, 0.37, -0.125), (0.04, 0.13, 0.075)), 0.02)         # nez
    d = smax(d, -ell(X, (0, 0.04, -0.4), (0.15, 0.2, 0.12)), 0.03)                # palais
    j = cap(X, (0.27, -0.06, -0.14), (0.235, -0.02, -0.43), 0.05, 0.055)          # mandibule
    j = smin(j, cap(X, (0.235, -0.02, -0.43), (0.1, 0.27, -0.53), 0.055), 0.04)
    j = smin(j, cap(X, (0.1, 0.27, -0.53), (0, 0.3, -0.54), 0.06), 0.04)
    d = smin(d, j, 0.02)
    for k in range(5):                                                            # dents
        a = 0.17 + k * 0.33
        x, y = 0.15 * math.sin(a), 0.19 + 0.16 * math.cos(a)
        r = 0.026 if k != 2 else 0.029
        d = smin(d, cap(X, (x, y, -0.29), (x, y, -0.375 - (0.045 if k == 2 else 0)), r, 0.018 if k != 2 else 0.007), 0.008)
        d = smin(d, cap(X, (x, y - 0.02, -0.5), (x, y - 0.02, -0.43 + (0.03 if k == 2 else 0)), r, 0.018 if k != 2 else 0.008), 0.008)
    return d


SV, SF = sdf_mesh(skull, (-0.48, -0.66, -0.68), (0.48, 0.52, 0.64), 0.0125)


def put_skull(name, mtx, tris, weight):
    v, f = decimated(SV, SF, tris)
    return add(name, [mtx @ p for p in v], f, "os", weight, 75)


SK = Matrix.Translation((0, 1.24, 0.455)) @ Matrix.Rotation(math.radians(-6), 4, "X") @ Matrix.Scale(0.46, 4)
put_skull("crane", SK, 3400, 1.5)
for sd in (-1, 1):
    # Cornes : partent des tempes, vont vers le dehors puis remontent.
    base = [(0.27, -0.02, 0.36), (0.42, -0.08, 0.44), (0.62, -0.18, 0.42), (0.84, -0.3, 0.36), (1.02, -0.36, 0.38), (1.14, -0.32, 0.5), (1.18, -0.22, 0.62)]
    pts, rad = [], []
    N = 22
    for i in range(N + 1):
        t = i / N * (len(base) - 1)
        k = min(int(t), len(base) - 2)
        u = t - k
        P = [Vector(base[max(0, min(len(base) - 1, q))]) for q in (k - 1, k, k + 1, k + 2)]
        p = 0.5 * ((2 * P[1]) + (P[2] - P[0]) * u + (2 * P[0] - 5 * P[1] + 4 * P[2] - P[3]) * u * u + (3 * P[1] - P[0] - 3 * P[2] + P[3]) * u ** 3)
        pts.append(SK @ Vector((p.x * sd, p.y, p.z)))
        rad.append(0.058 * (1 - i / N) ** 0.75 * (1.0 + (0.1 if i % 2 else -0.05)) + 0.002)
    tube("corne", pts, rad, "corne", 9, 1.2, angle=80)
    # Lueur au fond des orbites.
    lathe("oeil", [(0.002, -0.05), (0.045, -0.02), (0.045, 0.02), (0.002, 0.05)], "oeil", 8,
          SK @ Matrix.Translation((sd * 0.13, 0.235, 0.035)), 0.6, angle=80)
# Le phare : une lanterne ronde coincée entre les mâchoires.
lathe("phare", [(0.004, 0.33), (0.06, 0.315), (0.095, 0.285), (0.1, 0.25)], "phare", 14,
      SK @ Matrix.Translation((0, 0, -0.42)) @ Matrix.Rotation(-math.pi / 2, 4, "X"), 0.7, angle=80)
lathe("phare_fer", [(0.09, 0.06), (0.118, 0.1), (0.118, 0.27), (0.1, 0.27), (0.1, 0.252)], "fer", 14,
      SK @ Matrix.Translation((0, 0, -0.42)) @ Matrix.Rotation(-math.pi / 2, 4, "X"), 0.7)

# ------------------------------------------------------------ caisse : un cercueil
OUTLINE = [(-0.44, -1.0), (0.44, -1.0), (0.67, 0.42), (0.43, 1.0), (-0.43, 1.0), (-0.67, 0.42)]


def clip(poly, x0, x1):
    for sgn, lim in ((1, x0), (-1, -x1)):
        out = []
        for i, a in enumerate(poly):
            b = poly[(i + 1) % len(poly)]
            ia, ib = a[0] * sgn >= lim, b[0] * sgn >= lim
            if ia:
                out.append(a)
            if ia != ib:
                t = (lim * sgn - a[0]) / (b[0] - a[0])
                out.append((lim * sgn, a[1] + t * (b[1] - a[1])))
        poly = out
    return poly


def prism(name, poly, z0, z1, mat, weight, tilt=(0, 0)):
    n = len(poly)
    v = [(x, y, z0) for x, y in poly] + [(x, y, z1 + x * tilt[0] + y * tilt[1]) for x, y in poly]
    f = [tuple(range(n)), tuple(range(n, 2 * n))] + [(i, (i + 1) % n, n + (i + 1) % n, n + i) for i in range(n)]
    return add(name, v, f, mat, weight)


W = 1.34 / 8
for i in range(8):
    x0 = -0.67 + i * W
    g = 0.005
    prism("planche", clip(OUTLINE, x0 + g, x0 + W - g), 0.305, FLOOR + random.uniform(-0.005, 0.002), "bois", 1.35,
          (random.uniform(-0.02, 0.02), random.uniform(-0.002, 0.002)))
prism("tole", [(x * 0.97, y * 0.98) for x, y in OUTLINE], 0.285, 0.3, "fer", 0.3)
for sd in (-1, 1):
    box("longeron", (sd * 0.3, 0, 0.24), (0.07, 2.12, 0.09), "fer", 0.45)
for y in (-0.95, 0.0, 0.93):
    box("traverse", (0, y, 0.25), (0.8, 0.07, 0.07), "fer", 0.4)
# Clous des planches et deux ferrures en travers du plancher.
for y in (-0.72, 0.18):
    hw = 0.6 if y > 0 else 0.45
    box("ferrure", (0, y, FLOOR + 0.004), (2 * hw, 0.055, 0.01), "fer", 1.0)
    for i in range(8):
        x = -hw + 0.06 + i * (2 * hw - 0.12) / 7
        lathe("clou", [(0.011, 0), (0.009, 0.005), (0.003, 0.008)], "acier", 6, Matrix.Translation((x, y, FLOOR + 0.008)), 1.0, angle=80)

# Rebord : tôle basse, boudin sur le dessus, rivets.
n = len(OUTLINE)
v, f = [], []
for k, (off, z) in enumerate(((0.0, 0.25), (0.022, 0.25), (0.022, RIM), (0.0, RIM))):
    for x, y in OUTLINE:
        L = math.hypot(x, y)
        v.append((x * (1 + off / 0.6), y * (1 + off / 0.9), z))
for k in range(4):
    q = (k + 1) % 4
    for i in range(n):
        j = (i + 1) % n
        f.append((k * n + i, k * n + j, q * n + j, q * n + i))
add("rebord", v, f, "fer", 0.9)
ring = []
for i in range(n):
    a, b = Vector((*OUTLINE[i], 0)) * 1.02, Vector((*OUTLINE[(i + 1) % n], 0)) * 1.02
    for t in (0.04, 0.5, 0.96):
        ring.append(a.lerp(b, t) + Vector((0, 0, RIM)))
tube("boudin", ring, [0.019] * len(ring), "acier", 8, 1.0, closed=True)
for i in range(n):
    a, b = Vector((*OUTLINE[i], 0)), Vector((*OUTLINE[(i + 1) % n], 0))
    d = (b - a)
    out = Vector((d.y, -d.x, 0)).normalized()
    cnt = max(3, int(d.length / 0.17))
    rot = out.to_track_quat("Z", "Y").to_matrix().to_4x4()
    for k in range(cnt):
        p = a.lerp(b, (k + 0.5) / cnt)
        for sgn, o in ((1, 0.024 * 1.1), (-1, 0.0)):
            q = p * 1.0 + out * o * (1 if sgn > 0 else 0)
            m = Matrix.Translation(q + Vector((0, 0, 0.405))) @ (out * sgn).to_track_quat("Z", "Y").to_matrix().to_4x4()
            lathe("rivet", [(0.014, 0), (0.011, 0.007), (0.004, 0.011)], "acier", 6, m, 0.8, angle=80)

# Garde-boue des roues (demi-cylindres, pas plus hauts que le rebord).
for sx in (-1, 1):
    for sy in (-1, 1):
        v, f = [], []
        K = 10
        for ring_ in ((0.185, 0.455), (0.2, 0.455), (0.2, 0.675), (0.185, 0.675)):
            for k in range(K + 1):
                t = math.pi * k / K
                v.append((sx * ring_[1], sy * AXLE_Y + ring_[0] * math.cos(t), AXLE_Z + 0.005 + ring_[0] * math.sin(t)))
        for a in range(4):
            b = (a + 1) % 4
            for k in range(K):
                f.append((a * (K + 1) + k, a * (K + 1) + k + 1, b * (K + 1) + k + 1, b * (K + 1) + k))
        # joue intérieure : ferme le trou côté joueur
        c0 = len(v)
        for k in range(K + 1):
            t = math.pi * k / K
            v.append((sx * 0.456, sy * AXLE_Y + 0.19 * math.cos(t), AXLE_Z + 0.005 + 0.19 * math.sin(t)))
        f.append(tuple(range(c0, c0 + K + 1)))
        add("garde_boue", v, f, "fer", 0.9)

# ------------------------------------------------------------ côtes le long des flancs
def half_width(y):
    if y > 0.42:
        return 0.67 + (y - 0.42) / 0.58 * (0.43 - 0.67)
    return 0.44 + (y + 1.0) / 1.42 * (0.67 - 0.44)


RIBS = [-0.88, -0.36, -0.2, -0.04, 0.12, 0.28]
for sd in (-1, 1):
    for i, y in enumerate(RIBS):
        w = half_width(y) + 0.03
        top = 0.59 - 0.012 * abs(i - 3) + random.uniform(-0.012, 0.008)
        ctl = [(w - 0.16, 0.225), (w - 0.02, 0.215), (w + 0.06, 0.28), (w + 0.092, 0.38), (w + 0.075, 0.48), (w + 0.03, 0.55), (w - 0.035, top)]
        if i == 2 and sd == 1:
            ctl = ctl[:5]                        # une côte cassée
        N = len(ctl)
        lean = random.uniform(-0.03, 0.03)
        pts = [(sd * a, y + lean * k / N, z) for k, (a, z) in enumerate(ctl)]
        rad = [0.02, 0.023, 0.022, 0.02, 0.018, 0.014, 0.004][:N]
        tube("cote", pts, rad, "os", 7, 1.0, angle=80)
# Vertèbres sur l'arrière du rebord.
for k in range(7):
    x = -0.36 + k * 0.12
    m = Matrix.Translation((x, -1.03, RIM + 0.012))
    lathe("vertebre", [(0.02, -0.042), (0.034, -0.036), (0.026, 0), (0.034, 0.036), (0.02, 0.042)], "os", 8, m @ Matrix.Rotation(math.pi / 2, 4, "Y"), 0.9, angle=60)
    tube("epine", [(x, -1.04, RIM + 0.03), (x, -1.085, RIM + 0.075), (x, -1.12, RIM + 0.09)], [0.016, 0.011, 0.003], "os", 5, 0.8, angle=80)

# ------------------------------------------------------------ pierre tombale du compteur
TILT = Matrix.Translation((0, 0.8, 0.565)) @ Matrix.Rotation(0.5, 4, "X")
poly = [(-0.3, -0.13), (0.3, -0.13), (0.3, 0.06)]
poly += [(0.3 * math.cos(t), 0.06 + 0.11 * math.sin(t)) for t in [math.pi * k / 12 for k in range(1, 12)]] + [(-0.3, 0.06)]
v = [TILT @ Vector((x, y, z)) for z in (-0.045, 0.0) for x, y in poly]
m = len(poly)
add("tombe", v, [tuple(range(m)), tuple(range(m, 2 * m))] + [(i, (i + 1) % m, m + (i + 1) % m, m + i) for i in range(m)], "pierre", 2.2)
frame = [TILT @ Vector((x * 1.02, y * 1.03, 0.0)) for x, y in poly]
tube("cadre", frame, [0.012] * m, "fer", 6, 1.2, closed=True, angle=80)
for sd in (-1, 1):
    box("pied", (sd * 0.22, 0.86, 0.44), (0.05, 0.05, 0.22), "fer", 0.6)
cu = bpy.data.curves.new("titre", "FONT")
cu.body = "MONSTRES VAINCUS"
cu.align_x, cu.align_y = "CENTER", "CENTER"
cu.size, cu.offset, cu.resolution_u = 0.062, 0.0012, 2
to = bpy.data.objects.new("titre", cu)
scene.collection.objects.link(to)
bpy.context.view_layer.update()
em = to.evaluated_get(bpy.context.evaluated_depsgraph_get()).to_mesh()
wd = max(p.co.x for p in em.vertices) - min(p.co.x for p in em.vertices)
k = 0.5 / wd
add("lettres", [TILT @ Vector((p.co.x * k, p.co.y * k + 0.088, 0.0025)) for p in em.vertices], [tuple(p.vertices) for p in em.polygons], "lettres", 2.2)
bpy.data.objects.remove(to)
# Lettres tournées vers le haut (une surface plate n'a pas de « dehors »).
L_ = PARTS[-1].data
if L_.polygons[0].normal.z < 0:
    L_.flip_normals()

# ------------------------------------------------------------ crânes, bougies
def candle(x, y, z, h, r):
    prof = [(r * 1.5, 0), (r * 1.15, 0.008), (r, 0.02), (r * 0.97, h), (r * 0.6, h - 0.004)]
    lathe("bougie", prof, "cire", 9, Matrix.Translation((x, y, z)), 0.9, angle=70)
    for k in range(3):
        a = random.uniform(0, math.tau)
        q = Vector((math.cos(a), math.sin(a), 0)) * r
        ln = random.uniform(0.3, 0.8) * h
        tube("coulure", [(x + q.x * 0.9, y + q.y * 0.9, z + h), (x + q.x * 1.08, y + q.y * 1.08, z + h - ln * 0.5), (x + q.x * 1.1, y + q.y * 1.1, z + h - ln)],
             [0.003, 0.005, 0.006], "cire", 5, 0.6, angle=80)
    lathe("flamme", [(0.0015, 0), (0.0065, 0.009), (0.005, 0.02), (0.0008, 0.038)], "flamme", 6, Matrix.Translation((x, y, z + h + 0.002)), 0.5, angle=80)


for sd in (-1, 1):
    ms = Matrix.Translation((sd * 0.43, 0.88, 0.545)) @ Matrix.Rotation(sd * 2.7, 4, "Z") @ Matrix.Scale(0.17, 4)
    put_skull("petit_crane", ms, 620, 1.5)       # ils regardent le joueur
    box("socle", (sd * 0.43, 0.88, 0.445), (0.15, 0.17, 0.02), "fer", 0.7)
    candle(sd * 0.43, 0.895, 0.64, 0.05, 0.02)
    candle(sd * 0.515, 0.80, RIM - 0.005, 0.085, 0.017)
    candle(sd * 0.345, 0.905, RIM - 0.005, 0.06, 0.015)


# ------------------------------------------------------------ mains coupées
def hand(P):
    d = cap(P, (0.10, 0.0, -0.105), (0.062, 0, -0.04), 0.021, 0.024)
    for y in (-0.022, 0.0, 0.022):
        d = smin(d, cap(P, (0.058, y * 0.8, -0.03), (0.03, y * 1.25, 0.03), 0.0145), 0.012)
    for i, y in enumerate((-0.036, -0.012, 0.012, 0.036)):
        s = (0.92, 1.05, 1.0, 0.8)[i]
        a = np.array((0.03, y * 0.95, 0.031))
        b = np.array((-0.012 * s, y * 1.08, 0.037))
        c = np.array((-0.036 * s, y * 1.12, 0.018))
        e = np.array((-0.034 * s, y * 1.1, -0.012 * s))
        d = smin(d, cap(P, a, b, 0.0115, 0.0098), 0.006)
        d = smin(d, smin(cap(P, b, c, 0.0098, 0.0088), cap(P, c, e, 0.0088, 0.0072), 0.003), 0.003)
        d = smin(d, np.linalg.norm(P - b, axis=-1) - 0.0112, 0.004)
    d = smin(d, cap(P, (0.06, -0.026, -0.03), (0.04, -0.058, 0.008), 0.0135, 0.0115), 0.012)
    d = smin(d, cap(P, (0.04, -0.058, 0.008), (0.006, -0.066, 0.031), 0.0112, 0.0085), 0.004)
    return d


HV, HF = sdf_mesh(hand, (-0.06, -0.09, -0.14), (0.14, 0.07, 0.06), 0.003)
for x_s, y, turn in ((1, 0.02, 0.1), (-1, 0.2, -0.15), (-1, -0.52 + 0.24, 0.12)):
    m = Matrix.Translation((x_s * (half_width(y) + 0.018), y, RIM + 0.017)) @ Matrix.Rotation((0 if x_s > 0 else math.pi) + turn, 4, "Z")
    v, f = decimated(HV, HF, 700)
    add("main", [m @ p for p in v], f, "chair", 2.0, 75)
    tube("moignon", [m @ Vector(p) for p in ((0.097, 0, -0.1), (0.103, 0, -0.113), (0.106, 0, -0.121))], [0.0225, 0.0215, 0.012], "plaie", 9, 1.6, angle=80)
    tube("os_main", [m @ Vector(p) for p in ((0.104, 0.004, -0.115), (0.113, 0.005, -0.14), (0.114, 0.005, -0.147))], [0.008, 0.0075, 0.003], "os", 6, 1.2, angle=80)

# ------------------------------------------------------------ chasse-corps : lames à l'avant
for i in range(6):
    x = -0.4 + i * 0.16
    y1 = 1.44 - abs(x) * 0.55
    bl = [(x * 0.92, 1.0, 0.27), (x, y1 - 0.12, 0.2), (x * 1.05, y1, 0.175)]
    v, f = [], []
    for (px, py, pz), wd_, th in zip(bl, (0.045, 0.036, 0.003), (0.02, 0.014, 0.003)):
        v += [(px - wd_, py, pz), (px, py, pz + th), (px + wd_, py, pz), (px, py, pz - th)]
    for k in range(2):
        for q in range(4):
            r = (q + 1) % 4
            f.append((k * 4 + q, k * 4 + r, k * 4 + 4 + r, k * 4 + 4 + q))
    f += [(0, 1, 2, 3), (8, 9, 10, 11)]
    add("lame", v, f, "acier", 0.9, 20)
box("pare_choc", (0, 1.03, 0.29), (0.86, 0.07, 0.1), "fer", 0.8)

# ------------------------------------------------------------ chaînes pendues aux flancs
def link(p, d, flip, s=0.021):
    q = d.to_track_quat("X", "Z").to_matrix().to_4x4() @ Matrix.Rotation(math.pi / 2 * flip, 4, "X")
    mt = Matrix.Translation(p) @ q
    pts = [mt @ Vector((math.cos(t) * s * 1.45, math.sin(t) * s, 0)) for t in [math.tau * k / 8 for k in range(8)]]
    tube("maillon", pts, [0.0055] * 8, "acier", 4, 0.6, closed=True, angle=80)


for sd in (-1, 1):
    for ya, yb in ((-0.2, 0.28),):
        N = 11
        P = []
        for k in range(N + 1):
            t = k / N
            y = ya + (yb - ya) * t
            P.append(Vector((sd * (half_width(y) + 0.128), y, 0.39 - 0.36 * t * (1 - t))))
        for k in range(N):
            link((P[k] + P[k + 1]) / 2, P[k + 1] - P[k], k % 2)
# Bout de chaîne et bracelet de fer posés sur le plancher.
P = [Vector((0.33 - 0.035 * k, -0.55 + 0.06 * math.sin(k * 0.8), FLOOR + 0.012)) for k in range(9)]
for k in range(8):
    link((P[k] + P[k + 1]) / 2, P[k + 1] - P[k], 0.18 if k % 2 else -0.18, 0.018)
c = P[-1] + Vector((-0.055, 0, 0.012))
tube("bracelet", [c + Vector((math.cos(t) * 0.05, math.sin(t) * 0.05, 0)) for t in [math.tau * k / 14 for k in range(14)]], [0.013] * 14, "fer", 6, 1.0, closed=True, angle=80)

# ------------------------------------------------------------ essieu (séparé : il tourne)
AXLE = []
mx = Matrix.Rotation(math.pi / 2, 4, "Y")
lathe("arbre", [(0.024, -0.5), (0.024, 0.5)], "acier", 8, mx, 0.5, AXLE)
for sd in (-1, 1):
    mm = Matrix.Translation((sd * 0.55, 0, 0)) @ (mx if sd > 0 else Matrix.Rotation(-math.pi / 2, 4, "Y"))
    # boudin côté intérieur, bande de roulement, jante, moyeu
    lathe("roue", [(0.10, -0.05), (0.182, -0.05), (0.182, -0.036), (0.16, -0.03), (0.157, 0.05), (0.132, 0.05), (0.126, 0.025), (0.05, 0.02)], "acier", 24, mm, 0.9, AXLE)
    lathe("moyeu", [(0.05, 0.0), (0.05, 0.045), (0.036, 0.062), (0.01, 0.066)], "fer", 10, mm, 0.8, AXLE)
    for k in range(6):
        a = math.tau * k / 6
        box("rayon", mm @ Vector((math.cos(a) * 0.088, math.sin(a) * 0.088, 0.03)), (0.1, 0.022, 0.022), "fer", 0.7,
            (mm.to_3x3() @ Matrix.Rotation(a, 3, "Z")), AXLE)


# ------------------------------------------------------------ assemblage et dépliage
compte = {}
for o in PARTS:
    k = o.name.split(".")[0]
    compte[k] = compte.get(k, 0) + sum(len(p.vertices) - 2 for p in o.data.polygons)
print("[wagon]", sorted(compte.items(), key=lambda c: -c[1])[:12])
wagon = join(PARTS, "Caisse")
axle = join(AXLE, "Essieu")
unwrap((wagon, axle))
tri = [len(o.data.polygons) for o in (wagon, axle)]
xs = [v.co for v in wagon.data.vertices]
print("[wagon] triangles : caisse %d, essieu %d (x2)" % tuple(tri))
print("[wagon] largeur %.2f, y de %.2f à %.2f, z de %.2f à %.2f" % (2 * max(abs(c.x) for c in xs), min(c.y for c in xs), max(c.y for c in xs), min(c.z for c in xs), max(c.z for c in xs)))
if "--sans-cuisson" in ARGS:
    bpy.ops.wm.save_as_mainfile(filepath=str(OUT / "brouillon.blend"))
    sys.exit()

axle.location = (0, -5, 0)       # loin de la caisse : pas d'ombre sur elle
bake_all((wagon, axle), OUT)
axle.location = (0, 0, 0)
export((wagon, axle), OUT / "wagon.glb")
print("[wagon] terminé :", OUT)
