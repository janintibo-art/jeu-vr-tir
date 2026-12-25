"""Les arbres feuillus et le buisson des ruines (niveau 4) : Chene1, Chene2,
CheneLoin (version légère pour la forêt au loin), Buisson.

Chaque modèle a 2 matières posées par le jeu (scripts/world/nature.gd) :
  0 = écorce photo, 1 = feuillage (feuilles.png, dessinée ici : un rameau).
Le feuillage est fait de cartes, pas de boules : peu de triangles, et on voit
le ciel à travers. Hauteur 6 m environ, origine au sol, feuilles au-dessus de
2,8 m. Le buisson tient dans une boule de rayon 1, centrée sur l'origine.
    python arbre_vert.py -- [dossier]
"""
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from atelier import *  # noqa: E402,F403
from PIL import ImageDraw, ImageFilter

OUT = out_dir("arbres")
material("ecorce", ((0.1, 0.08, 0.06), (0.05, 0.04, 0.03)), (1, 1), (0, 0), 0.0, 0.0)
material("feuilles", ((0.1, 0.2, 0.05), (0.05, 0.1, 0.03)), (1, 1), (0, 0), 0.0, 0.0)


# ------------------------------------------------------------ image d'un rameau
def draw_leaves(path, px=512, k=3):
    """Un rameau touffu vu de face, dessiné 3 fois trop grand puis réduit."""
    rng = random.Random(9)
    n = px * k
    img = Image.new("RGBA", (n, n), (30, 42, 16, 0))
    dr = ImageDraw.Draw(img)
    twigs = []

    def twig(p, a, ln, w, depth):
        pts = [p]
        for _ in range(6):
            a += rng.uniform(-0.22, 0.22)
            p = (p[0] + math.cos(a) * ln / 6, p[1] - math.sin(a) * ln / 6)
            pts.append(p)
        dr.line(pts, fill=(44, 32, 22, 255), width=int(w), joint="curve")
        twigs.append(pts)
        if depth:
            for q in (1, 2, 3, 4, 5):
                twig(pts[q], a + rng.choice((-1, 1)) * rng.uniform(0.5, 1.1), ln * rng.uniform(0.38, 0.55), w * 0.55, depth - 1)
    for a in (0.35, 0.8, 1.2, 1.57, 1.95, 2.35, 2.8):
        twig((n * 0.5, n * 0.95), a, n * (0.40 + 0.34 * math.sin(a) ** 2), n * 0.010, 1)
    leaves = [(p, rng.random()) for t in twigs for p in t[1:] for _ in range(5)]
    leaves.sort(key=lambda e: e[1])
    for p, depth in leaves:                       # les plus sombres d'abord, au fond
        a, ln = rng.uniform(0, math.tau), n * rng.uniform(0.05, 0.085)
        c = (p[0] + rng.uniform(-1, 1) * n * 0.035, p[1] + rng.uniform(-1, 1) * n * 0.035)
        ux, uy = math.cos(a), math.sin(a)
        out = []
        for i in range(17):                       # feuille de chêne : bords ondulés
            t = i / 8.0
            s = 1 if t <= 1 else -1
            t = t if t <= 1 else 2 - t
            w = ln * 0.30 * math.sin(math.pi * min(1, t * 0.95 + 0.03)) ** 0.7 * (1 + 0.22 * math.sin(t * 19))
            out.append((c[0] + ux * ln * (t - 0.5) - uy * w * s, c[1] + uy * ln * (t - 0.5) + ux * w * s))
        sh = 0.42 + 0.75 * depth
        dead = rng.random() < 0.10
        base = (100, 78, 42) if dead else (rng.randint(66, 92), rng.randint(84, 106), rng.randint(36, 50))
        dr.polygon(out, fill=tuple(int(min(255, v * sh)) for v in base) + (255,))
        m = tuple(int(min(255, v * sh * 1.25)) for v in base) + (255,)
        dr.line([(c[0] - ux * ln * 0.5, c[1] - uy * ln * 0.5), (c[0] + ux * ln * 0.45, c[1] + uy * ln * 0.45)], fill=m, width=max(1, int(n * 0.002)))
    img = img.resize((px, px), Image.LANCZOS)
    # Couleur étalée sous le transparent : pas de liseré clair au bord des feuilles.
    a = np.asarray(img).astype(np.float32)
    rgb, al = a[..., :3], a[..., 3:] / 255
    acc, wt = rgb * al, al.copy()
    for r in (2, 6, 18, 50):
        b = np.asarray(Image.fromarray(np.clip(acc, 0, 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(r))).astype(np.float32)
        w = np.asarray(Image.fromarray((np.clip(wt[..., 0], 0, 1) * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(r))).astype(np.float32)[..., None] / 255
        hole = wt < 0.05
        fill = b / np.maximum(w, 0.02)
        ok = hole & (w > 0.02)
        acc = np.where(ok, fill, acc)
        wt = np.where(ok, 1.0, wt)
    out = np.where(al > 0.05, rgb, np.where(wt > 0.05, acc / np.maximum(wt, 0.05), (45, 60, 22)))
    Image.fromarray(np.dstack([np.clip(out, 0, 255), al[..., 0] * 255]).astype(np.uint8), "RGBA").save(path)


draw_leaves(OUT / "feuilles.png")


# ------------------------------------------------------------ cartes de feuillage
class Cards:
    def __init__(self):
        self.v, self.uv = [], []

    def add(self, p, up, face, s):
        """Une carte : p = attache du rameau, up = où il pousse, face = vers où elle regarde."""
        up = up.normalized()
        side = up.cross(face)
        side = (side if side.length > 0.01 else up.orthogonal()).normalized() * (s * 0.5) * random.choice((-1, 1))
        a = p - up * s * 0.12
        self.v += [a - side, a + side, a + side + up * s, a - side + up * s]
        self.uv += [(0, 0), (1, 0), (1, 1), (0, 1)]

    def build(self, group):
        me = bpy.data.meshes.new("feuilles")
        me.from_pydata([tuple(p) for p in self.v], [], [(i, i + 1, i + 2, i + 3) for i in range(0, len(self.v), 4)])
        me.uv_layers.new(name="UVMap").data.foreach_set("uv", [c for uv in self.uv for c in uv])
        me.materials.append(MATS["feuilles"]["mat"])
        ob = bpy.data.objects.new("feuilles", me)
        scene.collection.objects.link(ob)
        a = me.attributes.new("poids", "FLOAT", "FACE")
        a.data.foreach_set("value", [1.0] * len(me.polygons))
        group.append(ob)


def rnd(a=1.0):
    return Vector((random.uniform(-a, a), random.uniform(-a, a), random.uniform(-a, a)))


def oak(seed, name, light=False):
    random.seed(seed)
    g, cards = [], Cards()
    pts = [Vector((0, 0, -0.5))]
    lean = Vector((random.uniform(-0.12, 0.12), random.uniform(-0.12, 0.12), 0))
    for k in range(5):
        pts.append(pts[-1] + lean + Vector((random.uniform(-0.12, 0.12), random.uniform(-0.12, 0.12), 0.72)))
    tube("tronc", pts, [0.36, 0.25, 0.215, 0.20, 0.19, 0.15], "ecorce", 5 if light else 8, angle=80, group=g)
    if not light:
        for k in range(5):
            a = math.tau * k / 5 + random.uniform(-0.35, 0.35)
            u = Vector((math.cos(a), math.sin(a), 0))
            tube("racine", [u * 0.12 + Vector((0, 0, 0.45)), u * 0.36 + Vector((0, 0, 0.12)), u * 0.85 + Vector((0, 0, -0.08))], [0.1, 0.09, 0.02], "ecorce", 4, angle=80, group=g)
    top = pts[-1]
    mid = Vector((top.x, top.y, 4.55))
    n = 5 if light else 7
    for k in range(n):
        a = math.tau * k / n + random.uniform(-0.3, 0.3)
        rise = random.uniform(0.25, 0.95)
        d = Vector((math.cos(a), math.sin(a), rise)).normalized()
        base = pts[random.choice((3, 4, 5))]
        ln = random.uniform(1.5, 2.1) * (0.6 if light else 1.0)     # de loin, pas de branche nue qui dépasse
        p, bp, br = base.copy(), [base.copy()], [0.115]
        for j in range(4):
            d = (d + rnd(0.24) + Vector((0, 0, 0.05))).normalized()
            p = p + d * ln / 4
            bp.append(p.copy())
            br.append(0.115 * (1 - (j + 1) / 4.6))
        tube("branche", bp, br, "ecorce", 3 if light else 5, angle=80, group=g)
        if not light:
            for j in (2, 3):
                e = (d + rnd(0.9)).normalized()
                tube("rameau", [bp[j], bp[j] + e * 0.4, bp[j] + e * 0.75 + rnd(0.1)], [br[j] * 0.6, 0.02, 0.006], "ecorce", 3, angle=80, group=g)
        for j in range(3 if light else 9):
            q = bp[random.randint(2, 4)] + rnd(0.1 if light else 0.42)
            q.z = max(q.z, 3.0)
            o = (q - mid).normalized()
            up = (o + rnd(0.55) + Vector((0, 0, 0.25))).normalized()
            cards.add(q, up, rnd(1.0) + o * 0.5, random.uniform(2.0, 2.5) if light else random.uniform(1.15, 1.6))
    for j in range(5 if light else 14):          # sommet
        q = mid + Vector((random.uniform(-0.8, 0.8), random.uniform(-0.8, 0.8), random.uniform(-0.3, 0.7)))
        cards.add(q, (q - mid).normalized() * 0.6 + Vector((0, 0, 0.7)) + rnd(0.4), rnd(1.0), random.uniform(2.0, 2.4) if light else random.uniform(1.2, 1.6))
    if not light:                                # lierre du tronc : quelques touffes
        for j in range(5):
            a = random.uniform(0, math.tau)
            u = Vector((math.cos(a), math.sin(a), 0))
            z = random.uniform(0.3, 2.2)
            c = pts[1].lerp(pts[4], z / 2.9)
            cards.add(Vector((c.x, c.y, z)) + u * 0.24, Vector((0, 0, 1)) + rnd(0.3), u, 0.5)
    cards.build(g)
    return join(g, name)


def bush():
    random.seed(21)
    g, cards = [], Cards()
    for k in range(5):
        a = math.tau * k / 5
        tube("tige", [Vector((0, 0, -0.5)), Vector((math.cos(a) * 0.3, math.sin(a) * 0.3, 0.0)), Vector((math.cos(a) * 0.6, math.sin(a) * 0.6, 0.45))], [0.04, 0.028, 0.006], "ecorce", 3, angle=80, group=g)
    for k in range(17):
        a = math.tau * k / 17 * 2.0 + random.uniform(-0.3, 0.3)
        r = random.uniform(0.1, 0.62)
        q = Vector((math.cos(a) * r, math.sin(a) * r, random.uniform(-0.45, 0.1)))
        u = Vector((math.cos(a), math.sin(a), 0))
        cards.add(q, u * random.uniform(0.2, 0.8) + Vector((0, 0, 1)), u + rnd(0.5), random.uniform(0.85, 1.15))
    cards.build(g)
    return join(g, "Buisson")


objs = [oak(4, "Chene1"), oak(17, "Chene2"), oak(8, "CheneLoin", True), bush()]
for o in objs:
    print("[arbres verts]", o.name, sum(len(p.vertices) - 2 for p in o.data.polygons), "triangles", [m.name for m in o.data.materials])
    o.data.attributes.remove(o.data.attributes["poids"])
bpy.ops.object.select_all(action="DESELECT")
for o in objs:
    # Matière 0 = écorce, 1 = feuilles, quel que soit l'ordre après l'assemblage.
    names = [m.name for m in o.data.materials]
    idx = np.empty(len(o.data.polygons), np.int32)
    o.data.polygons.foreach_get("material_index", idx)
    leaf = np.array([n.startswith("feuilles") for n in names])[idx]
    o.data.materials.clear()
    for n in ("ecorce", "feuilles"):
        o.data.materials.append(MATS[n]["mat"])
    o.data.polygons.foreach_set("material_index", leaf.astype(np.int32))
    o.select_set(True)
bpy.ops.export_scene.gltf(filepath=str(OUT / "verts.glb"), export_format="GLB", use_selection=True, export_materials="PLACEHOLDER", export_animations=False)
print("[arbres verts] terminé :", OUT)
