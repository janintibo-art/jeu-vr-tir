"""Outils communs aux deux boss géants (gardien.py, patient.py) : squelette à
deux jambes, doigts, poids de peau et export.

Repère : y vers l'avant, z en haut, 0 = le sol, x > 0 = côté droit (_d).
Les os sont lus par scripts/enemies/boss.gd : bassin, torse, cou, tete,
machoire, bras_d1-3, jambe_d1-3 (et _g), plus les membres propres à chacun.
"""
from atelier import *  # noqa: F401,F403

A = np.array


def side(P):
    X = P.copy()
    X[..., 0] = np.abs(X[..., 0])
    return X


def fingers(p, f, across, lens, spread=0.9, curl=(0, 0, -0.1), palm=0.08):
    """Doigts : articulations [base, milieu, bout, direction] du côté droit."""
    p, f, across, curl = A(p, float), A(f, float), A(across, float), A(curl, float)
    f /= np.linalg.norm(f)
    across /= np.linalg.norm(across)
    out = []
    n = len(lens)
    for k, ln in enumerate(lens):
        a = -1 + 2 * k / (n - 1)
        d = f + across * a * spread * 0.5
        d /= np.linalg.norm(d)
        b = p + across * a * palm
        q = b + d * ln * 0.55
        out.append((b, q, q + d * ln * 0.5 + curl, d))
    return out


def limb_bones(name, pts, parent, radii):
    """Trois os par côté, le long de 4 points."""
    out = []
    for s, c in ((1, "d"), (-1, "g")):
        p = [(s * x, y, z) for x, y, z in pts]
        for k in range(3):
            out.append((f"{name}_{c}{k + 1}", p[k], p[k + 1], parent if k == 0 else f"{name}_{c}{k}", radii[k] * 0.8))
    return out


def auto_weights(P, bones, skip=("tete", "machoire")):
    W = np.zeros((len(P), len(bones)))
    for i, (n, a, b, _, r) in enumerate(bones):
        if n in skip:
            continue
        end = A(b, float)
        if n.endswith("3"):
            end = end + (end - A(a)) * 1.0
        d = np.maximum(cap(P, a, end, r), 0) + 0.06
        if n[-1] in "123" and "_" in n:
            d = np.where(P[:, 0] * a[0] < 0, 90.0, d + (0.12 if n.endswith("1") else 0.0))
        W[:, i] = d ** -3.5
    W /= W.sum(1, keepdims=True)
    low = np.sort(W, 1)[:, -3][:, None]
    W[W < low] = 0
    return W / W.sum(1, keepdims=True)


def finish(name, out, bones, rig, extra=()):
    """Poids, assemblage, cuisson, squelette, export. rig : pièce -> os
    (sinon poids automatiques). extra = [objets seuls, sur les mêmes images]."""
    names = [b[0] for b in bones]
    for o in PARTS:
        nm = o.name.split(".")[0]
        P = np.array([p.co[:] for p in o.data.vertices])
        if nm in rig:
            W = np.zeros((len(P), len(bones)))
            W[:, names.index(rig[nm])] = 1
        else:
            W = auto_weights(P, bones)
        for i, n in enumerate(names):
            g = o.vertex_groups.new(name=n)
            for j in np.nonzero(W[:, i] > 0.004)[0]:
                g.add([int(j)], float(W[j, i]), "REPLACE")
    ob = join(PARTS, name)
    objs = [ob, *extra]
    for k, e in enumerate(extra):
        e.location = (8 + 3 * k, 0, 0)          # pas d'ombre de l'un sur l'autre
    unwrap(objs, 0.0015)
    print(f"[{name}] triangles :", [len(o.data.polygons) for o in objs], flush=True)
    bake_all(objs, out)
    for e in extra:
        e.location = (0, 0, 0)
    ad = bpy.data.armatures.new("Squelette")
    arm = bpy.data.objects.new("Squelette", ad)
    scene.collection.objects.link(arm)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="EDIT")
    for n, a, b, par, _ in bones:
        e = ad.edit_bones.new(n)
        e.head, e.tail = a, b
        if par:
            e.parent = ad.edit_bones[par]
    bpy.ops.object.mode_set(mode="OBJECT")
    ob.parent = arm
    ob.modifiers.new("arm", "ARMATURE").object = arm
    export(objs, out / f"{name.lower()}.glb", armature=arm)
    print(f"[{name}] terminé :", out, flush=True)


def pustule():
    """Le point faible, à crever : un abcès lumineux aux veines sombres. Rayon
    0,3 m environ, centré sur l'origine, il sort vers +y. Objet « Pustule »."""
    g = []
    bosses = [((0, 0.06, 0), 0.25), ((0.17, 0.02, 0.10), 0.13), ((-0.15, 0.03, -0.12), 0.14), ((0.06, 0.02, -0.19), 0.10), ((-0.14, 0.02, 0.15), 0.09)]

    def fn(P):
        d = ell(P, (0, -0.05, 0), (0.36, 0.13, 0.36))
        for c, r in bosses:
            d = smin(d, np.linalg.norm(P - A(c), axis=-1) - r, 0.035)
        return d + 0.010 * np.sin(P[..., 0] * 40 + 3 * np.sin(P[..., 2] * 23)) * np.sin(P[..., 2] * 37)
    v, f = sdf_mesh(fn, (-0.42, -0.24, -0.42), (0.42, 0.40, 0.42), 0.018)
    v, f = decimated(v, f, 560)
    o = add("pustule", v, f, "plaie", 1.6, 80, g)

    def glow(c):
        m = np.zeros(len(c), bool)
        for p, r in bosses:
            m |= (np.linalg.norm(c - A(p), axis=1) < r * 1.06) & (c[:, 1] > p[1] - r * 0.15)
        return m
    paint(o, [("pus", glow)])
    for k in range(7):
        t = math.tau * k / 7 + random.uniform(-0.2, 0.2)
        u = Vector((math.cos(t), 0, math.sin(t)))
        tube("veine", [u * 0.44 + Vector((0, -0.10, 0)), u * 0.30 + Vector((0, 0.03, 0)), u * 0.2 + Vector((0.02, 0.17, 0.02)), u * 0.07 + Vector((0, 0.29, 0))], [0.012, 0.022, 0.014, 0.004], "plaie", 5, 1.0, group=g)
    return join(g, "Pustule")
