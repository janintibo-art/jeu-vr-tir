"""Arbres morts de la forêt des pendus (2 formes). Rien à cuire : ils prennent
l'écorce photo du jeu (Nature.mat_bark). Hauteur 6 m environ, origine au sol ;
l'arbre 1 a une grosse branche à 3,4 m vers la droite (+x) pour y pendre un mort.
    python arbre.py -- [dossier]
"""
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from atelier import *  # noqa: E402,F403

OUT = out_dir("arbres")
material("ecorce", ((0.1, 0.08, 0.06), (0.05, 0.04, 0.03)), (1, 1), (0, 0), 0.0, 0.0)


def branch(p, d, ln, r, depth, group, n=4, sides=5):
    """Branche tordue qui s'amincit ; pousse 2 ou 3 rameaux."""
    pts, rad = [p.copy()], [r]
    for i in range(n):
        d = (d + Vector((random.uniform(-0.3, 0.3), random.uniform(-0.3, 0.3), random.uniform(-0.12, 0.25)))).normalized()
        pts.append(pts[-1] + d * ln / n)
        rad.append(max(r * (1 - (i + 1) / n) ** 0.8, 0.006))
    tube("b", pts, rad, "ecorce", sides, 1.0, angle=80, group=group)
    if depth:
        for k in range(3 if depth == 2 else 2):
            t = random.randint(1, n - 1)
            q = (d + Vector((random.uniform(-1, 1), random.uniform(-1, 1), random.uniform(-0.1, 0.6)))).normalized()
            branch(pts[t], q, ln * 0.55, rad[t] * 0.6, depth - 1, group, 3, 4 if depth > 1 else 3)


objs = []
for i, seed in enumerate((5, 11)):
    random.seed(seed)
    g = []
    pts = [Vector((0, 0, -0.4))]
    for k in range(7):
        pts.append(pts[-1] + Vector((random.uniform(-0.17, 0.17), random.uniform(-0.17, 0.17), 0.85)))
    rad = [0.34, 0.25, 0.2, 0.175, 0.15, 0.115, 0.07, 0.012]
    tube("tronc", pts, rad, "ecorce", 7, 1.0, angle=80, group=g)
    for k in range(5):                                   # racines
        a = math.tau * k / 5 + random.uniform(-0.3, 0.3)
        u = Vector((math.cos(a), math.sin(a), 0))
        tube("racine", [u * 0.12 + Vector((0, 0, 0.42)), u * 0.32 + Vector((0, 0, 0.12)), u * 0.75 + Vector((0, 0, -0.08))], [0.1, 0.085, 0.02], "ecorce", 4, 1.0, angle=80, group=g)
    if i == 0:
        c = pts[4].lerp(pts[5], 0.05)
        tube("potence", [c, Vector((0.6, 0.05, 3.3)), Vector((1.3, 0.0, 3.42)), Vector((2.0, -0.1, 3.36)), Vector((2.5, 0.1, 3.7))], [0.13, 0.1, 0.08, 0.05, 0.008], "ecorce", 6, 1.0, angle=80, group=g)
        branch(Vector((2.0, -0.1, 3.36)), Vector((0.6, -0.6, 0.3)), 0.9, 0.04, 0, g, 3, 4)
    for k in range(5):
        a = math.tau * k / 5 + random.uniform(-0.5, 0.5)
        h = 3 + k * 0.7 if i else 3.6 + k * 0.6
        j = min(int(h / 0.85), 6)
        branch(pts[j], Vector((math.cos(a), math.sin(a), 0.55)), random.uniform(1.3, 2.1), rad[j] * 0.55, 1, g)
    objs.append(join(g, "Arbre%d" % (i + 1)))
unwrap(objs)
print("[arbres] triangles :", [len(o.data.polygons) for o in objs])
export(objs, OUT / "arbres.glb")
print("[arbres] terminé :", OUT)
