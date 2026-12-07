# IcÃ´ne CHARNIER : crÃ¢ne sanglant aux yeux rouges, sur des os croisÃ©s et un tas d'os.
# blender --background --python icone.py -- <dossier_sortie> [apercu]
import bpy, sys, os, math, random
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from mathutils import Vector
import commun as C

args = sys.argv[sys.argv.index('--') + 1:]
SORTIE = args[0]
APERCU = len(args) > 1 and args[1] == 'apercu'
random.seed(7)

C.vider_scene()
scene = bpy.context.scene
C.reglages_rendu(scene, 1024, 1024, 24 if APERCU else 192)
scene.view_settings.exposure = -0.2
if APERCU:
    scene.render.resolution_percentage = 50
VOX = 0.03 if APERCU else 0.016

os_mat = C.mat_organique('os', [
    (0.0, (0.18, 0.12, 0.07)),
    (0.45, (0.55, 0.44, 0.29)),
    (0.7, (0.86, 0.79, 0.62)),
    (1.0, (0.94, 0.9, 0.78)),
], echelle=3.0, sss=0.05, rugo=0.55, bosse=0.25, ao_dist=0.35)


def sphere(loc, echelle, seg=48):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=seg, ring_count=seg // 2, radius=1, location=loc)
    o = bpy.context.active_object
    o.scale = echelle
    bpy.ops.object.transform_apply(scale=True)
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


# --- Le crÃ¢ne (face vers +Z, haut vers +Y) ---
crane = C.joindre([
    sphere((0, 0.42, 0), (0.95, 1.0, 0.92)),
    sphere((0, -0.4, 0.22), (0.6, 0.55, 0.62)),
])
C.remesh(crane, VOX)
for sx in (-1, 1):
    C.soustraire(crane, sphere((0.32 * sx, -0.02, 0.86), (0.25, 0.27, 0.42)))
C.soustraire(crane, prisme([(-0.14, -0.52), (0.14, -0.52), (0.0, -0.2)], 0.3, 1.5))
C.deformer(crane, 0.02, 0.25)
C.lisser(crane)
C.donner_mat(crane, os_mat)

machoire = sphere((0, -1.0, 0.12), (0.52, 0.27, 0.5))
C.remesh(machoire, VOX)
C.lisser(machoire)
C.donner_mat(machoire, os_mat)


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


# dents du haut et du bas
dents = []
for rang, y in ((0, -0.82), (1, -0.97)):
    for k in range(7):
        x = -0.3 + k * 0.1
        z = surface([crane, machoire], x, y + (0.06 if rang == 0 else -0.06)) or 0.6
        bpy.ops.mesh.primitive_cube_add(size=1, location=(x, y, z + 0.02 - 0.15 * (abs(x) / 0.33) ** 2))
        d = bpy.context.active_object
        d.scale = (0.088, 0.15, 0.12)
        b = d.modifiers.new('biseau', 'BEVEL')
        b.width = 0.025
        b.segments = 3
        C.appliquer_modifs(d)
        dents.append(d)
dents = C.joindre(dents)
C.lisser(dents)
C.donner_mat(dents, os_mat)

# yeux rouges au fond des orbites
oeil = C.mat_emission('oeil', (1.0, 0.04, 0.01), 12.0)
for sx in (-1, 1):
    e = sphere((0.32 * sx, -0.04, 0.5), (0.075, 0.075, 0.075), 24)
    C.donner_mat(e, oeil)
    l = bpy.data.lights.new('lueur', 'POINT')
    l.energy = 0.4
    l.color = (1, 0.05, 0.02)
    l.shadow_soft_size = 0.05
    lo = bpy.data.objects.new('lueur', l)
    scene.collection.objects.link(lo)
    lo.location = (0.32 * sx, -0.04, 0.6)


# --- Les os ---
def os_long(longueur, r, centre, angle, inclinaison=0.0):
    parts = []
    bpy.ops.mesh.primitive_cylinder_add(vertices=32, radius=r, depth=longueur, location=(0, 0, 0),
                                        rotation=(0, math.radians(90), 0))
    parts.append(bpy.context.active_object)
    for bx in (-1, 1):
        for by in (-1, 1):
            parts.append(sphere((bx * longueur / 2, by * r * 0.95, 0), (r * 1.7, r * 1.7, r * 1.6), 32))
    o = C.joindre(parts)
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    C.remesh(o, VOX * 0.7)
    C.deformer(o, 0.01, 0.2)
    C.lisser(o)
    o.location = centre
    o.rotation_euler = (math.radians(inclinaison), 0, math.radians(angle))
    C.donner_mat(o, os_mat)
    return o


tas = [
    os_long(2.9, 0.12, (0, -0.15, -0.7), 38),
    os_long(2.9, 0.12, (0, -0.15, -0.55), -38),
    os_long(2.2, 0.1, (-0.35, -1.38, 0.05), 6, 10),
    os_long(2.0, 0.095, (0.45, -1.45, -0.1), -9, -12),
    os_long(1.6, 0.09, (0.05, -1.6, 0.25), 2),
]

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


# larmes de sang sous les yeux
for sx in (-1, 1):
    for dx, ln in ((-0.08, 0.55), (0.06, 0.8), (0.14, 0.4)):
        coulee(0.32 * sx + dx * sx, -0.26, -0.26 - ln, 0.035)
# flaque sur le haut du crÃ¢ne qui dÃ©gouline sur le front
for i in range(40):
    a = random.uniform(0, math.tau)
    rr = random.uniform(0, 0.38)
    x, y = 0.15 + math.cos(a) * rr, 1.05 + math.sin(a) * rr * 0.6
    z = surface([crane], x, y)
    if z is not None:
        sang.boule((x, y, z - 0.01), random.uniform(0.05, 0.09), aplati=(1.3, 1.0, 0.35))
for x, ln in ((-0.12, 0.5), (0.05, 0.75), (0.24, 0.35), (0.4, 0.6), (-0.3, 0.3)):
    coulee(x, 1.05, 1.05 - ln, 0.038)
# coulÃ©es sur les dents et le menton
for x in (-0.2, 0.1, 0.26):
    coulee(x, -0.78, -1.15 - random.uniform(0, 0.2), 0.03)
# Ã©claboussures
for i in range(120):
    x, y = random.uniform(-1.3, 1.3), random.uniform(-1.8, 1.4)
    z = surface(solides, x, y)
    if z is not None:
        r = random.choice([0.012, 0.02, 0.03, 0.05])
        sang.boule((x, y, z - r * 0.1), r, aplati=(random.uniform(0.8, 1.8), random.uniform(0.8, 1.4), 0.3))

# --- Fond : halo rouge sombre (masquÃ© pour l'icÃ´ne adaptative) ---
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
rp.color_ramp.elements[0].color = (0.004, 0.0, 0.0, 1)
rp.color_ramp.elements[1].color = (0.22, 0.008, 0.004, 1)
nt.links.new(gr.outputs['Fac'], rp.inputs['Fac'])
em = nt.nodes.new('ShaderNodeEmission')
nt.links.new(rp.outputs['Color'], em.inputs['Color'])
out = nt.nodes.new('ShaderNodeOutputMaterial')
nt.links.new(em.outputs['Emission'], out.inputs['Surface'])
C.donner_mat(fond, fm)
fond.visible_shadow = False
fond.visible_diffuse = False
fond.visible_glossy = False

# --- LumiÃ¨res et camÃ©ra ---
C.lumiere('cle', 'AREA', (-3, 4, 6), 1300, (1.0, 0.92, 0.82), 3.0, (0, 0, 0))
C.lumiere('remplissage', 'AREA', (4, -2, 5), 250, (0.7, 0.75, 1.0), 4.0, (0, 0, 0))
C.lumiere('contre_rouge', 'AREA', (0, 3, -2), 1200, (1.0, 0.06, 0.03), 4.0, (0, 0, 0))

# taille du symbole (sans le fond)
xs, ys = [], []
for o in solides:
    for c in o.bound_box:
        w = o.matrix_world @ Vector(c)
        xs.append(w.x)
        ys.append(w.y)
cx, cy = (min(xs) + max(xs)) / 2, (min(ys) + max(ys)) / 2
D = max(max(xs) - min(xs), max(ys) - min(ys))
print('[icone] symbole', cx, cy, D)
cam = C.camera_ortho((cx, cy), D * 1.1)

os.makedirs(SORTIE, exist_ok=True)
if not APERCU:
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(SORTIE, 'charnier_icone.blend'))

# 1024 et 512 sur fond sombre
scene.render.film_transparent = False
scene.render.image_settings.color_mode = 'RGB'
scene.render.filepath = os.path.join(SORTIE, 'icone_1024.png')
bpy.ops.render.render(write_still=True)
img = bpy.data.images.load(os.path.join(SORTIE, 'icone_1024.png'))
img.scale(512, 512)
img.filepath_raw = os.path.join(SORTIE, 'icone.png')
img.file_format = 'PNG'
img.save()

# icÃ´ne adaptative Android : 432 x 432, symbole dans le cercle central de 264 px, fond transparent
fond.hide_render = True
scene.render.film_transparent = True
scene.render.image_settings.color_mode = 'RGBA'
scene.render.resolution_x = scene.render.resolution_y = 432
cam.data.ortho_scale = D * 432 / 200
scene.render.filepath = os.path.join(SORTIE, 'icone_avant.png')
bpy.ops.render.render(write_still=True)
print('[icone] FINI')
