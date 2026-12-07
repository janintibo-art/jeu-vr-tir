# Icône CHARNIER : crâne réaliste, fêlé et ensanglanté, sur un tas d'os.
# blender --background --python icone.py -- <dossier_sortie> [apercu]
import bpy, sys, os, math, random
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from mathutils import Vector
import commun as C

args = sys.argv[sys.argv.index('--') + 1:]
SORTIE = args[0]
APERCU = len(args) > 1 and args[1] == 'apercu'
random.seed(21)

C.vider_scene()
scene = bpy.context.scene
C.reglages_rendu(scene, 1024, 1024, 24 if APERCU else 200)
scene.view_settings.exposure = -0.1
if APERCU:
    scene.render.resolution_percentage = 50
VOX = 0.022 if APERCU else 0.011


# --- Matières ---
def mat_os_sale(nom, clair, sombre, ao=0.3):
    """Os sale : rampe de bruit + crasse dans les creux + taches de sang séché."""
    m = C.mat_organique(nom, [
        (0.0, sombre),
        (0.5, tuple((a + b) / 2 for a, b in zip(sombre, clair))),
        (0.8, clair),
        (1.0, tuple(min(1, c * 1.08) for c in clair)),
    ], echelle=2.5, sss=0.04, rugo=0.6, bosse=0.35, ao_dist=ao)
    nt = m.node_tree
    p = nt.nodes['Principled BSDF']
    ao_n = [n for n in nt.nodes if n.type == 'AMBIENT_OCCLUSION'][0]
    tc = [n for n in nt.nodes if n.type == 'TEX_COORD'][0]
    tache = nt.nodes.new('ShaderNodeTexNoise')
    tache.inputs['Scale'].default_value = 3.5
    tache.inputs['Detail'].default_value = 12.0
    tache.inputs['Roughness'].default_value = 0.7
    nt.links.new(tc.outputs['Object'], tache.inputs['Vector'])
    seuil = nt.nodes.new('ShaderNodeValToRGB')
    seuil.color_ramp.elements[0].position = 0.64
    seuil.color_ramp.elements[1].position = 0.7
    nt.links.new(tache.outputs['Fac'], seuil.inputs['Fac'])
    mix = nt.nodes.new('ShaderNodeMix')
    mix.data_type = 'RGBA'
    mix.inputs['B'].default_value = (0.12, 0.004, 0.002, 1)
    nt.links.new(seuil.outputs['Color'], mix.inputs['Factor'])
    nt.links.new(ao_n.outputs['Color'], mix.inputs['A'])
    nt.links.new(mix.outputs['Result'], p.inputs['Base Color'])
    return m


os_mat = mat_os_sale('os', (0.82, 0.74, 0.56), (0.16, 0.11, 0.06))
dent_mat = mat_os_sale('dent', (0.86, 0.78, 0.5), (0.3, 0.22, 0.1), ao=0.08)


def sphere(loc, echelle, seg=48, rot=(0, 0, 0)):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=seg, ring_count=seg // 2, radius=1, location=loc,
                                         rotation=tuple(math.radians(a) for a in rot))
    o = bpy.context.active_object
    o.scale = echelle
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    return o


def boite(loc, echelle, rot=(0, 0, 0), biseau=0.0):
    bpy.ops.mesh.primitive_cube_add(size=2, location=loc, rotation=tuple(math.radians(a) for a in rot))
    o = bpy.context.active_object
    o.scale = echelle
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    if biseau:
        b = o.modifiers.new('biseau', 'BEVEL')
        b.width = biseau
        b.segments = 5
        C.appliquer_modifs(o)
    return o


def prisme(points, z0, z1):
    me = bpy.data.meshes.new('prisme')
    n = len(points)
    vs = [(x, y, z0) for x, y in points] + [(x, y, z1) for x, y in points]
    faces = [list(range(n))[::-1], list(range(n, 2 * n))]
    for i in range(n):
        j = (i + 1) % n
        faces.append([i, j, n + j, n + i])
    me.from_pydata(vs, [], faces)
    o = bpy.data.objects.new('prisme', me)
    scene.collection.objects.link(o)
    return o


def surface(objs, x, y):
    best = None
    for o in objs:
        inv = o.matrix_world.inverted()
        ok, loc, n, i = o.ray_cast(inv @ Vector((x, y, 6)), inv.to_3x3() @ Vector((0, 0, -1)))
        if ok:
            wz = (o.matrix_world @ loc).z
            if best is None or wz > best:
                best = wz
    return best


# --- Le crâne (face vers +Z, haut vers +Y) ---
crane = C.joindre([
    sphere((0, 0.48, -0.12), (0.8, 0.9, 0.95)),                 # boîte crânienne
    sphere((0, 0.14, 0.6), (0.6, 0.11, 0.2)),                 # arcade sourcilière
    sphere((0.47, -0.2, 0.45), (0.15, 0.12, 0.28), rot=(0, 0, 18)),   # pommettes
    sphere((-0.47, -0.2, 0.45), (0.15, 0.12, 0.28), rot=(0, 0, -18)),
    sphere((0.56, -0.14, 0.05), (0.07, 0.07, 0.38)),               # arcades zygomatiques
    sphere((-0.56, -0.14, 0.05), (0.07, 0.07, 0.38)),
    sphere((0, -0.43, 0.42), (0.42, 0.33, 0.44)),                 # maxillaire
])
C.remesh(crane, VOX)
# tempes creusées
for sx in (-1, 1):
    C.soustraire(crane, sphere((0.95 * sx, 0.15, 0.1), (0.25, 0.35, 0.45)))
# orbites anguleuses et profondes
for sx in (-1, 1):
    C.soustraire(crane, boite((0.29 * sx, -0.04, 0.8), (0.225, 0.2, 0.5), rot=(0, 0, 13 * sx), biseau=0.15))
# cavité nasale en poire renversée
C.soustraire(crane, prisme([(-0.12, -0.52), (0.12, -0.52), (0.09, -0.38), (0.035, -0.2), (0, -0.17),
                            (-0.035, -0.2), (-0.09, -0.38)], 0.3, 1.6))
# creux sous les pommettes
for sx in (-1, 1):
    C.soustraire(crane, sphere((0.5 * sx, -0.52, 0.72), (0.14, 0.14, 0.14)))

# fêlures : lignes brisées creusées dans l'os
def felure(points, larg=0.016):
    for (x0, y0), (x1, y1) in zip(points, points[1:]):
        mx, my = (x0 + x1) / 2, (y0 + y1) / 2
        z = surface([crane], mx, my)
        if z is None:
            continue
        lg = math.hypot(x1 - x0, y1 - y0) / 2 + larg
        ang = math.degrees(math.atan2(y1 - y0, x1 - x0))
        C.soustraire(crane, boite((mx, my, z), (lg, larg, 0.06), rot=(0, 0, ang)))

felure([(0.12, 1.32), (0.2, 1.1), (0.14, 0.95), (0.27, 0.78), (0.24, 0.6), (0.33, 0.42)])
felure([(0.2, 1.1), (0.42, 1.02), (0.5, 0.86)], 0.011)
felure([(-0.55, 0.95), (-0.42, 0.8), (-0.47, 0.62), (-0.36, 0.48)], 0.012)
C.deformer(crane, 0.012, 0.15)
C.lisser(crane)
C.donner_mat(crane, os_mat)

# mâchoire en U, un peu ouverte
machoire = C.joindre([
    sphere((0, -1.0, 0.3), (0.42, 0.13, 0.38)),
    sphere((0, -1.05, 0.62), (0.18, 0.1, 0.1)),
    sphere((0.43, -0.72, 0.06), (0.09, 0.3, 0.16), rot=(0, 0, -10)),
    sphere((-0.43, -0.72, 0.06), (0.09, 0.3, 0.16), rot=(0, 0, 10)),
])
C.remesh(machoire, VOX)
C.soustraire(machoire, sphere((0, -0.98, 0.05), (0.3, 0.3, 0.3)))
C.deformer(machoire, 0.01, 0.15)
C.lisser(machoire)
C.donner_mat(machoire, os_mat)

# vraies dents, quelques-unes manquantes
dents = []
for y, objs, manq in ((-0.74, [crane], {2, 7}), (-0.92, [machoire], {5})):
    for k in range(10):
        if k in manq:
            continue
        x = -0.31 + k * 0.069
        z = surface(objs, x, y + (0.08 if y > -0.8 else -0.08))
        if z is None:
            continue
        haut = 0.085 if 2 < k < 7 else 0.07
        d = sphere((x, y, z - 0.035), (0.032, haut, 0.04), 16,
                   rot=(random.uniform(-8, 8), 0, random.uniform(-7, 7)))
        dents.append(d)
dents = C.joindre(dents)
C.lisser(dents)
C.donner_mat(dents, dent_mat)

# lueur rouge tout au fond des orbites
oeil = C.mat_emission('oeil', (1.0, 0.03, 0.01), 9.0)
for sx in (-1, 1):
    e = sphere((0.29 * sx, -0.06, 0.42), (0.05, 0.05, 0.05), 16)
    C.donner_mat(e, oeil)


# --- Le tas d'os ---
def os_long(longueur, r, centre, rot):
    parts = []
    bpy.ops.mesh.primitive_cylinder_add(vertices=32, radius=r, depth=longueur, location=(0, 0, 0),
                                        rotation=(0, math.radians(90), 0))
    parts.append(bpy.context.active_object)
    for bx in (-1, 1):
        for by in (-1, 1):
            parts.append(sphere((bx * longueur / 2, by * r * 0.9, 0), (r * 1.6, r * 1.6, r * 1.5), 32))
    o = C.joindre(parts)
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    C.remesh(o, VOX * 0.8)
    C.deformer(o, 0.012, 0.2)
    C.lisser(o)
    o.location = centre
    o.rotation_euler = tuple(math.radians(a) for a in rot)
    C.donner_mat(o, os_mat)
    return o


tas = [
    os_long(1.5, 0.085, (-0.45, -1.25, -0.25), (10, 25, 22)),
    os_long(1.5, 0.09, (0.5, -1.3, -0.2), (-8, -20, -26)),
    os_long(1.7, 0.095, (-0.1, -1.5, 0.1), (5, 15, 4)),
    os_long(1.3, 0.08, (0.25, -1.62, 0.35), (0, -10, -8)),
    os_long(1.0, 0.07, (-0.6, -1.55, 0.25), (0, 30, -35)),
    os_long(1.0, 0.075, (0.65, -1.6, 0.15), (10, -35, 40)),
    os_long(1.0, 0.065, (0.0, -1.18, -0.55), (0, 0, 70)),
]
# deux petits crânes à moitié enfouis derrière
for sx in (-1, 1):
    pc = sphere((0.82 * sx, -1.15, -0.6), (0.3, 0.28, 0.32))
    C.remesh(pc, VOX)
    for ex in (-1, 1):
        C.soustraire(pc, sphere((0.82 * sx + 0.1 * ex, -1.17, -0.32), (0.07, 0.065, 0.1)))
    C.lisser(pc)
    C.donner_mat(pc, os_mat)
    tas.append(pc)

# --- Le sang ---
sang = C.Gouttes(C.mat_sang())
solides = [crane, machoire, dents] + tas


def coulee(x, y0, y1, r, goutte=True):
    y = y0
    z = None
    while y > y1:
        zz = surface(solides, x, y)
        if zz is not None:
            z = zz
            sang.boule((x + random.uniform(-0.004, 0.004), y, zz - r * 0.2), r * random.uniform(0.95, 1.12))
        y -= r * 0.5
    if goutte and z is not None:
        sang.boule((x, y1 - r * 0.6, z - r * 0.3), r * 1.7)


# larmes de sang qui débordent des orbites
for sx in (-1, 1):
    for dx, ln, r in ((-0.1, 0.5, 0.03), (0.0, 0.85, 0.038), (0.09, 0.62, 0.032), (0.15, 0.3, 0.026)):
        coulee(0.29 * sx + dx * sx, -0.2, -0.2 - ln, r)
# sang qui sort du nez et de la bouche
for x, ln in ((-0.05, 0.5), (0.04, 0.35)):
    coulee(x, -0.5, -0.5 - ln, 0.03)
for x in (-0.22, -0.08, 0.1, 0.2):
    coulee(x, -0.8, -1.1 - random.uniform(0, 0.25), 0.026)
# flaque sur le dessus du crâne
for i in range(70):
    a = random.uniform(0, math.tau)
    rr = random.uniform(0, 0.45)
    x, y = -0.1 + math.cos(a) * rr, 1.15 + math.sin(a) * rr * 0.5
    z = surface([crane], x, y)
    if z is not None:
        sang.boule((x, y, z - 0.01), random.uniform(0.05, 0.1), aplati=(1.3, 1.0, 0.35))
for x, ln in ((-0.42, 0.45), (-0.28, 0.7), (-0.1, 0.42), (0.05, 0.6), (0.4, 0.38), (0.55, 0.55)):
    coulee(x, 1.1, 1.1 - ln, 0.036)
# sang sur le tas d'os
for i in range(70):
    x, y = random.uniform(-1.2, 1.2), random.uniform(-1.8, -0.9)
    z = surface(tas, x, y)
    if z is not None:
        sang.boule((x, y, z - 0.01), random.uniform(0.04, 0.1), aplati=(1.6, 1.0, 0.3))
# éclaboussures
for i in range(150):
    x, y = random.uniform(-1.3, 1.3), random.uniform(-1.9, 1.4)
    z = surface(solides, x, y)
    if z is not None:
        r = random.choice([0.01, 0.018, 0.028, 0.045])
        sang.boule((x, y, z - r * 0.1), r, aplati=(random.uniform(0.8, 1.8), random.uniform(0.8, 1.4), 0.3))

# --- Fond : halo rouge sombre (masqué pour l'icône adaptative) ---
bpy.ops.mesh.primitive_plane_add(size=30, location=(0, 0, -3))
fond = bpy.context.active_object
fm = bpy.data.materials.new('fond')
fm.use_nodes = True
nt = fm.node_tree
for n in list(nt.nodes):
    nt.nodes.remove(n)
tc = nt.nodes.new('ShaderNodeTexCoord')
sc = nt.nodes.new('ShaderNodeVectorMath')
sc.operation = 'SCALE'
sc.inputs['Scale'].default_value = 1 / 2.4
nt.links.new(tc.outputs['Object'], sc.inputs[0])
gr = nt.nodes.new('ShaderNodeTexGradient')
gr.gradient_type = 'SPHERICAL'
nt.links.new(sc.outputs['Vector'], gr.inputs['Vector'])
rp = nt.nodes.new('ShaderNodeValToRGB')
rp.color_ramp.elements[0].color = (0.003, 0.0, 0.0, 1)
rp.color_ramp.elements[1].color = (0.2, 0.006, 0.003, 1)
nt.links.new(gr.outputs['Fac'], rp.inputs['Fac'])
em = nt.nodes.new('ShaderNodeEmission')
nt.links.new(rp.outputs['Color'], em.inputs['Color'])
out = nt.nodes.new('ShaderNodeOutputMaterial')
nt.links.new(em.outputs['Emission'], out.inputs['Surface'])
C.donner_mat(fond, fm)
fond.visible_shadow = False
fond.visible_diffuse = False
fond.visible_glossy = False

# --- Lumières : éclairage dramatique par le haut, contre-jour rouge ---
C.lumiere('cle', 'AREA', (-2.5, 5, 5), 1500, (1.0, 0.9, 0.78), 2.0, (0, 0, 0))
C.lumiere('remplissage', 'AREA', (4, -3, 5), 120, (0.6, 0.7, 1.0), 4.0, (0, 0, 0))
C.lumiere('contre_rouge', 'AREA', (0, 3, -2.5), 1600, (1.0, 0.05, 0.02), 4.0, (0, 0, 0))
C.lumiere('bas_rouge', 'AREA', (0, -4, 3), 220, (1.0, 0.1, 0.05), 3.0, (0, 0, 0))

xs, ys = [], []
for o in solides:
    for c in o.bound_box:
        w = o.matrix_world @ Vector(c)
        xs.append(w.x)
        ys.append(w.y)
cx, cy = (min(xs) + max(xs)) / 2, (min(ys) + max(ys)) / 2
D = max(max(xs) - min(xs), max(ys) - min(ys))
print('[icone] symbole', cx, cy, D)
cam = C.camera_ortho((cx, cy), D * 1.08)

os.makedirs(SORTIE, exist_ok=True)
if not APERCU:
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(SORTIE, 'charnier_icone.blend'))

scene.render.film_transparent = False
scene.render.image_settings.color_mode = 'RGB'
scene.render.filepath = os.path.join(SORTIE, 'icone_1024.png')
bpy.ops.render.render(write_still=True)
img = bpy.data.images.load(os.path.join(SORTIE, 'icone_1024.png'))
img.scale(512, 512)
img.filepath_raw = os.path.join(SORTIE, 'icone.png')
img.file_format = 'PNG'
img.save()

# icône adaptative Android : 432 x 432, symbole dans le cercle central de 264 px, fond transparent
fond.hide_render = True
scene.render.film_transparent = True
scene.render.image_settings.color_mode = 'RGBA'
scene.render.resolution_x = scene.render.resolution_y = 432
cam.data.ortho_scale = D * 432 / 205
scene.render.filepath = os.path.join(SORTIE, 'icone_avant.png')
bpy.ops.render.render(write_still=True)
print('[icone] FINI')
