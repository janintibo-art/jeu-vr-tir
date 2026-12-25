"""Outils communs aux modèles de CHARNIER faits dans Blender : matières
procédurales, formes, dépliage, cuisson en 4 images et export.

Chaque modèle (wagon_mort.py, chien.py, corps.py...) fait `from atelier import *`,
fabrique ses pièces avec add / box / tube / lathe / sdf_mesh, puis appelle
join, unwrap, bake_all et export.
    python <modèle>.py -- [dossier de sortie] [taille] [--images=couleur,lueur]
"""
import math
import random
import sys
from pathlib import Path

import bpy
import numpy as np
from mathutils import Matrix, Vector
from PIL import Image
from skimage import measure

ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
RACINE = Path(__file__).resolve().parents[2]
SIZE = int(ARGS[1]) if len(ARGS) > 1 else 2048
# --images=couleur,lueur : ne refait que ces images (retouche de couleurs)
IMAGES = next((a.split("=")[1].split(",") for a in ARGS if a.startswith("--images=")), ["normal", "orm", "couleur", "lueur"])


def out_dir(name):
    d = Path(ARGS[0]) if ARGS else RACINE / "assets/modeles" / name
    d.mkdir(parents=True, exist_ok=True)
    return d


bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
MATS = {}
PARTS = []            # pièces de l'objet principal


# ------------------------------------------------------------ matières
def material(name, base, rough, metal, bump, blood, emit=None, wood=False, cracks=0.0):
    """Matière procédurale. base = 2 couleurs mélangées par un bruit ;
    rough / metal = (valeur couleur 1, valeur couleur 2) ; blood = quantité
    de sang (0 à 1). Les sorties sont gardées pour la cuisson."""
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    t = m.node_tree
    t.nodes.clear()
    L = t.links.new

    def node(kind, **kw):
        n = t.nodes.new(kind)
        for k, v in kw.items():
            if hasattr(n, k):
                setattr(n, k, v)
            else:
                n.inputs[k.replace("_", " ")].default_value = v
        return n

    def math_(op, a, b, clamp=False):
        n = t.nodes.new("ShaderNodeMath")
        n.operation, n.use_clamp = op, clamp
        for i, v in enumerate((a, b)):
            if isinstance(v, (int, float)):
                n.inputs[i].default_value = v
            else:
                L(v, n.inputs[i])
        return n.outputs[0]

    def ramp(v, a, b):
        n = t.nodes.new("ShaderNodeMapRange")
        n.interpolation_type = "SMOOTHSTEP"
        L(v, n.inputs["Value"])
        n.inputs["From Min"].default_value, n.inputs["From Max"].default_value = a, b
        return n.outputs["Result"]

    def mix(f, a, b):
        n = t.nodes.new("ShaderNodeMix")
        n.data_type = "RGBA"
        socks = [s for s in n.inputs if s.type == "RGBA"]
        for s, v in ((n.inputs[0], f), (socks[0], a), (socks[1], b)):
            if isinstance(v, bpy.types.NodeSocket):
                L(v, s)
            else:
                s.default_value = v if isinstance(v, float) else (*v, 1.0)
        return [o for o in n.outputs if o.type == "RGBA"][0]

    def lerp(f, a, b):
        return math_("ADD", a, math_("MULTIPLY", f, b - a if not isinstance(a, bpy.types.NodeSocket) else math_("SUBTRACT", b, a)))

    co = node("ShaderNodeTexCoord").outputs["Object"]
    sc = node("ShaderNodeMapping")
    sc.inputs["Scale"].default_value = (22, 1.6, 22) if wood else (1, 1, 1)
    L(co, sc.inputs["Vector"])
    big = node("ShaderNodeTexNoise", Scale=2.2 if wood else 9.0, Detail=8.0, Roughness=0.65)
    L(sc.outputs[0], big.inputs["Vector"])
    fine = node("ShaderNodeTexNoise", Scale=5.0 if wood else 70.0, Detail=6.0, Roughness=0.7)
    L(sc.outputs[0], fine.inputs["Vector"])
    f = ramp(math_("ADD", math_("MULTIPLY", big.outputs["Fac"], 0.7), math_("MULTIPLY", fine.outputs["Fac"], 0.3)), 0.4, 0.6)
    col = mix(f, base[0], base[1])
    ro = lerp(f, rough[0], rough[1])
    me = lerp(f, metal[0], metal[1])
    height = math_("ADD", math_("MULTIPLY", big.outputs["Fac"], 0.6), math_("MULTIPLY", fine.outputs["Fac"], 0.5))
    if cracks:
        v = node("ShaderNodeTexVoronoi", feature="DISTANCE_TO_EDGE", Scale=cracks)
        warp = node("ShaderNodeVectorMath", operation="ADD")
        L(co, warp.inputs[0])
        sca = node("ShaderNodeVectorMath", operation="SCALE")
        L(big.outputs["Color"], sca.inputs[0])
        sca.inputs["Scale"].default_value = 0.12
        L(sca.outputs[0], warp.inputs[1])
        L(warp.outputs[0], v.inputs["Vector"])
        c = ramp(v.outputs["Distance"], 0.0, 0.035)
        col = mix(c, tuple(x * 0.25 for x in base[0]), col)
        height = math_("ADD", height, math_("MULTIPLY", c, 0.35))
    # Crasse dans les creux.
    ao = node("ShaderNodeAmbientOcclusion", samples=8, Distance=0.09)
    occ = ramp(ao.outputs["AO"], 0.15, 0.95)
    col = mix(occ, tuple(x * 0.16 for x in base[0]), col)
    # Sang : grandes taches + gouttes, plus à l'avant.
    if blood:
        n1 = node("ShaderNodeTexNoise", Scale=3.6, Detail=5.0, Roughness=0.62)
        L(co, n1.inputs["Vector"])
        n2 = node("ShaderNodeTexNoise", Scale=26.0, Detail=2.0)
        L(co, n2.inputs["Vector"])
        xyz = node("ShaderNodeSeparateXYZ")
        L(co, xyz.inputs[0])
        front = math_("MULTIPLY", xyz.outputs["Y"], 0.055)
        s = math_("ADD", math_("ADD", n1.outputs["Fac"], front), blood * 0.24 - 0.12)
        mask = ramp(s, 0.53, 0.56)
        drops = ramp(math_("ADD", n2.outputs["Fac"], blood * 0.1), 0.74, 0.76)
        mask = math_("MAXIMUM", mask, drops)
        thick = ramp(s, 0.55, 0.72)
        col = mix(mask, col, mix(thick, (0.2, 0.007, 0.005), (0.085, 0.003, 0.002)))
        ro = lerp(mask, ro, 0.2)
        me = lerp(mask, me, 0.0)
        height = math_("ADD", math_("MULTIPLY", height, lerp(mask, 1.0, 0.25)), math_("MULTIPLY", mask, 0.3))
    bev = node("ShaderNodeBevel", samples=6)
    bev.inputs["Radius"].default_value = 0.006
    bp = node("ShaderNodeBump", Strength=0.75, Distance=bump)
    L(height, bp.inputs["Height"])
    L(bev.outputs[0], bp.inputs["Normal"])
    b = node("ShaderNodeBsdfPrincipled")
    L(col, b.inputs["Base Color"])
    L(ro, b.inputs["Roughness"])
    L(me, b.inputs["Metallic"])
    L(bp.outputs[0], b.inputs["Normal"])
    if emit:
        b.inputs["Emission Color"].default_value = (*emit, 1)
        b.inputs["Emission Strength"].default_value = 1.0
    out = node("ShaderNodeOutputMaterial")
    L(b.outputs[0], out.inputs["Surface"])
    MATS[name] = {"mat": m, "col": col, "ro": ro, "me": me, "emit": emit, "bsdf": b, "out": out}


# ------------------------------------------------------------ outils de forme
def add(name, verts, faces, mat, weight=1.0, angle=40.0, group=None):
    """Ajoute une pièce ; weight = finesse de texture (1 = normale)."""
    me = bpy.data.meshes.new(name)
    me.from_pydata([tuple(v) for v in verts], [], [tuple(int(i) for i in f) for f in faces])
    me.validate()
    me.materials.append(MATS[mat]["mat"])
    ob = bpy.data.objects.new(name, me)
    scene.collection.objects.link(ob)
    bpy.context.view_layer.objects.active = ob
    ob.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.normals_make_consistent(inside=False)
    bpy.ops.object.mode_set(mode="OBJECT")
    ob.select_set(False)
    me.shade_smooth()
    me.set_sharp_from_angle(angle=math.radians(angle))
    a = me.attributes.new("poids", "FLOAT", "FACE")
    a.data.foreach_set("value", [weight] * len(me.polygons))
    (PARTS if group is None else group).append(ob)
    return ob


def box(name, c, s, mat, weight=1.0, rot=None, group=None):
    v = [Vector((((i & 1) - 0.5) * s[0], (((i >> 1) & 1) - 0.5) * s[1], ((i >> 2) - 0.5) * s[2])) for i in range(8)]
    if rot:
        v = [rot @ p for p in v]
    v = [p + Vector(c) for p in v]
    f = [(0, 2, 3, 1), (4, 5, 7, 6), (0, 1, 5, 4), (2, 6, 7, 3), (0, 4, 6, 2), (1, 3, 7, 5)]
    return add(name, v, f, mat, weight, group=group)


def tube(name, pts, radii, mat, sides=8, weight=1.0, closed=False, group=None, angle=50.0):
    """Tube le long d'une ligne, rayon variable, bouts fermés."""
    pts = [Vector(p) for p in pts]
    n = len(pts)
    verts, faces = [], []
    up = None
    for i, p in enumerate(pts):
        a = pts[(i - 1) % n] if closed or i > 0 else p
        b = pts[(i + 1) % n] if closed or i < n - 1 else p
        d = (b - a).normalized()
        if up is None:
            up = d.orthogonal().normalized()
        up = (up - d * up.dot(d)).normalized()
        side = d.cross(up)
        for k in range(sides):
            t = math.tau * k / sides
            verts.append(p + (up * math.cos(t) + side * math.sin(t)) * radii[i])
    for i in range(n if closed else n - 1):
        j = (i + 1) % n
        for k in range(sides):
            q = (k + 1) % sides
            faces.append((i * sides + k, i * sides + q, j * sides + q, j * sides + k))
    if not closed:
        faces.append(tuple(range(sides)))
        faces.append(tuple(range((n - 1) * sides, n * sides)))
    return add(name, verts, faces, mat, weight, angle, group)


def lathe(name, prof, mat, sides=16, mtx=None, weight=1.0, group=None, angle=40.0):
    """Solide tourné autour de z : prof = [(rayon, hauteur)]."""
    verts, faces = [], []
    for r, z in prof:
        for k in range(sides):
            t = math.tau * k / sides
            verts.append(Vector((r * math.cos(t), r * math.sin(t), z)))
    for i in range(len(prof) - 1):
        for k in range(sides):
            q = (k + 1) % sides
            faces.append((i * sides + k, i * sides + q, (i + 1) * sides + q, (i + 1) * sides + k))
    faces += [tuple(range(sides)), tuple(range((len(prof) - 1) * sides, len(prof) * sides))]
    if mtx:
        verts = [mtx @ v for v in verts]
    return add(name, verts, faces, mat, weight, angle, group)


# --- formes lissées (distance signée -> maillage)
def smin(a, b, k):
    h = np.clip(0.5 + 0.5 * (b - a) / k, 0, 1)
    return b + (a - b) * h - k * h * (1 - h)


def smax(a, b, k):
    return -smin(-a, -b, k)


def ell(P, c, r):
    q = (P - np.array(c)) / np.array(r)
    k0 = np.linalg.norm(q, axis=-1)
    k1 = np.linalg.norm(q / np.array(r), axis=-1)
    return k0 * (k0 - 1) / np.maximum(k1, 1e-6)


def cap(P, a, b, r, r2=None):
    a, b = np.array(a, float), np.array(b, float)
    ba = b - a
    h = np.clip(((P - a) @ ba) / max(ba @ ba, 1e-9), 0, 1)
    return np.linalg.norm(P - a - h[..., None] * ba, axis=-1) - (r + ((r2 if r2 is not None else r) - r) * h)


def sdf_mesh(fn, lo, hi, step):
    ax = [np.arange(l, h + step, step) for l, h in zip(lo, hi)]
    P = np.stack(np.meshgrid(*ax, indexing="ij"), -1)
    v, f, _, _ = measure.marching_cubes(fn(P), 0.0, spacing=(step,) * 3)
    return v + np.array(lo), f


def decimated(verts, faces, tris):
    me = bpy.data.meshes.new("tmp")
    me.from_pydata(verts.tolist(), [], faces.tolist())
    ob = bpy.data.objects.new("tmp", me)
    scene.collection.objects.link(ob)
    md = ob.modifiers.new("d", "DECIMATE")
    md.ratio = min(1.0, tris / len(faces))
    ev = ob.evaluated_get(bpy.context.evaluated_depsgraph_get())
    em = ev.to_mesh()
    v = [x.co.copy() for x in em.vertices]
    f = [tuple(p.vertices) for p in em.polygons]
    ev.to_mesh_clear()
    bpy.data.objects.remove(ob)
    return v, f


# ------------------------------------------------------------ assemblage et dépliage
def join(obs, name):
    bpy.ops.object.select_all(action="DESELECT")
    for o in obs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = obs[0]
    bpy.ops.object.join()
    o = bpy.context.view_layer.objects.active
    o.name = o.data.name = name
    return o


def unwrap(objs, margin=0.0015):
    """Un seul dépliage pour tous les objets ; la finesse suit « poids »."""
    for o in objs:
        bpy.ops.object.select_all(action="DESELECT")
        o.select_set(True)
        bpy.context.view_layer.objects.active = o
        o.data.uv_layers.new(name="UVMap")
        bpy.ops.object.mode_set(mode="EDIT")
        bpy.ops.mesh.select_all(action="SELECT")
        bpy.ops.mesh.quads_convert_to_tris()
        bpy.ops.object.mode_set(mode="OBJECT")
    for o in objs:
        o.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(60), island_margin=0.0)
    bpy.ops.uv.select_all(action="SELECT")
    bpy.ops.uv.average_islands_scale()
    bpy.ops.object.mode_set(mode="OBJECT")
    for o in objs:
        w = np.empty(len(o.data.polygons), np.float32)
        o.data.attributes["poids"].data.foreach_get("value", w)
        uv = np.empty(len(o.data.loops) * 2, np.float32)
        o.data.uv_layers[0].uv.foreach_get("vector", uv)
        uv = uv.reshape(-1, 2) * np.repeat(w, 3)[:, None]
        o.data.uv_layers[0].uv.foreach_set("vector", uv.ravel())
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.uv.select_all(action="SELECT")
    bpy.ops.uv.pack_islands(rotate=True, scale=True, margin_method="FRACTION", margin=margin)
    bpy.ops.object.mode_set(mode="OBJECT")


# ------------------------------------------------------------ cuisson
scene.render.engine = "CYCLES"
scene.cycles.device = "CPU"
scene.cycles.use_denoising = False
scene.render.bake.margin = max(4, SIZE // 256)
scene.world = bpy.data.worlds.new("w")


def bake(name, kind, samples, colorspace="Non-Color"):
    im = bpy.data.images.new(name, SIZE, SIZE, alpha=False, float_buffer=False)
    im.colorspace_settings.name = colorspace
    for d in MATS.values():
        t = d["mat"].node_tree
        nd = t.nodes.get("cuisson") or t.nodes.new("ShaderNodeTexImage")
        nd.name = "cuisson"
        nd.image = im
        t.nodes.active = nd
    scene.cycles.samples = samples
    bpy.ops.object.bake(type=kind, use_clear=True, normal_space="TANGENT") if kind == "NORMAL" else bpy.ops.object.bake(type=kind, use_clear=True)
    a = np.empty(SIZE * SIZE * 4, np.float32)
    im.pixels.foreach_get(a)
    return a.reshape(SIZE, SIZE, 4)[::-1, :, :3]


def through_emission(key):
    """Branche une valeur de la matière sur une émission (cuisson exacte)."""
    for d in MATS.values():
        t = d["mat"].node_tree
        e = t.nodes.get("emi") or t.nodes.new("ShaderNodeEmission")
        e.name = "emi"
        for l in list(e.inputs[0].links):
            t.links.remove(l)
        if key == "emit":
            e.inputs[0].default_value = (*(d["emit"] or (0, 0, 0)), 1)
        else:
            t.links.new(d[key], e.inputs[0])
        t.links.new(e.outputs[0], d["out"].inputs["Surface"])


def save(out, name, a, size=None):
    im = Image.fromarray((np.clip(a, 0, 1) * 255 + 0.5).astype(np.uint8))
    if size:
        im = im.resize((size, size), Image.LANCZOS)
    im.save(out / name, quality=92, subsampling=0)


def bake_all(objs, out):
    """Cuit couleur, relief, orm (ombre, rugosité, métal) et lueur."""
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    if "normal" in IMAGES:
        save(out, "normal.jpg", bake("n", "NORMAL", 8))
    if "orm" in IMAGES:
        ao = bake("ao", "AO", 16)[..., 0]
        through_emission("ro")
        ro = bake("r", "EMIT", 2)[..., 0]
        through_emission("me")
        save(out, "orm.jpg", np.stack([ao, ro, bake("m", "EMIT", 2)[..., 0]], -1))
    if "couleur" in IMAGES:
        through_emission("col")
        save(out, "couleur.jpg", bake("c", "EMIT", 4, "sRGB"))
    if "lueur" in IMAGES:
        through_emission("emit")
        scene.render.bake.margin = 1            # sinon la lueur déborde sur les petites pièces voisines
        save(out, "lueur.jpg", bake("e", "EMIT", 1, "sRGB"), SIZE // 2)


def export(objs, path, armature=None):
    """Géométrie seule : la matière est faite dans le jeu (Kit.cuit)."""
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    if armature:
        armature.select_set(True)
    one = bpy.data.materials.new("Cuit")
    for o in objs:
        o.data.materials.clear()
        o.data.materials.append(one)
        o.data.polygons.foreach_set("material_index", [0] * len(o.data.polygons))
        o.data.attributes.remove(o.data.attributes["poids"])
    bpy.ops.export_scene.gltf(filepath=str(path), export_format="GLB", use_selection=True, export_materials="PLACEHOLDER",
                              export_tangents=True, export_animations=False)


# ------------------------------------------------------------ corps faits d'une seule forme lissée
def chain(P, pts, radii, k=0.01):
    """Membre : suite de capsules fondues."""
    d = None
    for i in range(len(pts) - 1):
        c = cap(P, pts[i], pts[i + 1], radii[i], radii[i + 1])
        d = c if d is None else smin(d, c, k)
    return d


def paint(ob, zones):
    """Change la matière des faces : zones = [(matière, fonction(centres) -> booléens)]."""
    me = ob.data
    c = np.empty(len(me.polygons) * 3, np.float32)
    me.polygons.foreach_get("center", c)
    c = c.reshape(-1, 3)
    idx = np.zeros(len(c), np.int32)
    for mat, fn in zones:
        me.materials.append(MATS[mat]["mat"])
        idx[fn(c)] = len(me.materials) - 1
    me.polygons.foreach_set("material_index", idx)
