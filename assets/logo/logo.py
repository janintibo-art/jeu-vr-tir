# Logo CHARNIER : lettres taillÃ©es dans la chair et les os, sang qui coule, griffures.
# blender --background --python logo.py -- <dossier_sortie> [apercu]
import bpy, sys, os, math, random
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from mathutils import Vector
import commun as C

args = sys.argv[sys.argv.index('--') + 1:]
SORTIE = args[0]
APERCU = len(args) > 1 and args[1] == 'apercu'
random.seed(13)

C.vider_scene()
scene = bpy.context.scene
C.reglages_rendu(scene, 2048, 768, 24 if APERCU else 160)
scene.view_settings.exposure = -0.3
if APERCU:
    scene.render.resolution_percentage = 50

# --- Les lettres ---
cu = bpy.data.curves.new('titre', 'FONT')
cu.body = 'CHARNIER'
cu.font = bpy.data.fonts.load(r'C:\Windows\Fonts\impact.ttf')
cu.size = 1.0
cu.space_character = 1.04
cu.extrude = 0.11
cu.bevel_depth = 0.018
cu.bevel_resolution = 3
cu.align_x = 'CENTER'
titre = bpy.data.objects.new('CHARNIER', cu)
scene.collection.objects.link(titre)
bpy.context.view_layer.objects.active = titre
titre.select_set(True)
bpy.ops.object.convert(target='MESH')
titre = bpy.context.view_layer.objects.active

C.remesh(titre, 0.012 if APERCU else 0.006)

# bornes des lettres
xs = [v.co.x for v in titre.data.vertices]
ys = [v.co.y for v in titre.data.vertices]
zs = [v.co.z for v in titre.data.vertices]
xmin, xmax, ymin, ymax, zmax = min(xs), max(xs), min(ys), max(ys), max(zs)
haut = ymax - ymin
print('[logo] lettres', xmin, xmax, ymin, ymax, zmax)

# --- Griffures : 3 entailles parallÃ¨les en travers de "AR" et une autre sur "IE" ---
def griffes(cx, cy, angle, longueur, nb=3, ecart=0.11):
    for i in range(nb):
        bpy.ops.mesh.primitive_cube_add(size=1)
        g = bpy.context.active_object
        g.scale = (longueur * random.uniform(0.85, 1.1), 0.032, 0.2)
        g.rotation_euler = (math.radians(random.uniform(-8, 8)), 0, math.radians(angle))
        d = (i - (nb - 1) / 2) * ecart
        g.location = (cx + d * math.sin(math.radians(angle)) * -1,
                      cy + d * math.cos(math.radians(angle)), zmax + 0.02)
        bpy.ops.object.modifier_add(type='SIMPLE_DEFORM')
        g.modifiers[-1].deform_method = 'TAPER'
        g.modifiers[-1].factor = 0.9
        g.modifiers[-1].deform_axis = 'X'
        C.appliquer_modifs(g)
        C.soustraire(titre, g)

griffes(xmin + (xmax - xmin) * 0.42, ymin + haut * 0.55, -58, 1.15)
griffes(xmin + (xmax - xmin) * 0.83, ymin + haut * 0.45, -62, 0.8, nb=3, ecart=0.09)

C.deformer(titre, 0.012, 0.06)
C.remesh(titre, 0.012 if APERCU else 0.006)
C.deformer(titre, 0.006, 0.02)
C.lisser(titre)

chair = C.mat_organique('chair_os', [
    (0.0, (0.03, 0.0, 0.003)),
    (0.40, (0.17, 0.01, 0.01)),
    (0.53, (0.40, 0.04, 0.035)),
    (0.63, (0.58, 0.17, 0.13)),
    (0.67, (0.78, 0.64, 0.48)),
    (1.0, (0.88, 0.82, 0.66)),
], echelle=3.0, sss=0.25, rugo=0.38, bosse=0.45, ao_dist=0.05, fibres=14.0)
C.donner_mat(titre, chair)

# --- Le sang ---
sang = C.Gouttes(C.mat_sang())
depsg = bpy.context.evaluated_depsgraph_get()

def surface_avant(x, y):
    ok, loc, nrm, idx = titre.ray_cast(Vector((x, y, 5)), Vector((0, 0, -1)))
    return loc.z if ok else None

def bas_lettre(x):
    ok, loc, nrm, idx = titre.ray_cast(Vector((x, ymin - 1, 0)), Vector((0, 1, 0)))
    return loc.y if ok and loc.y < ymin + haut * 0.6 else None

drips_max = 0.0
essais = 0
nb = 0
while nb < (26 if not APERCU else 22) and essais < 400:
    essais += 1
    x = random.uniform(xmin + 0.05, xmax - 0.05)
    yb = bas_lettre(x)
    if yb is None:
        continue
    r = random.uniform(0.013, 0.03)
    longueur = random.choice([0.05, 0.1, 0.15, 0.22, 0.35]) * random.uniform(0.7, 1.2)
    y_haut = yb + random.uniform(0.08, haut * 0.7)
    zf = None
    # coulÃ©e sur la face avant
    y = y_haut
    pas = r * 0.5
    while y > yb + 0.004:
        z = surface_avant(x, y)
        if z is not None:
            zf = z
            sang.boule((x + random.uniform(-0.002, 0.002), y, z - r * 0.15), r * random.uniform(0.95, 1.15))
        y -= pas
    if zf is None:
        continue
    # bourrelet de sang le long du bord bas
    for k in range(0):
        xx = x + (k - 4) * r * 0.9
        zz = surface_avant(xx, yb + 0.012)
        if zz is not None:
            sang.boule((xx, yb + 0.01, zz - r * 0.2), r * random.uniform(0.9, 1.3))
    # goutte qui pend sous la lettre
    y = yb
    fin = yb - longueur
    while y > fin:
        t = (yb - y) / max(longueur, 1e-4)
        sang.boule((x, y, zf - 0.02 - r * 0.6 * t), r * (1.0 - 0.25 * t))
        y -= pas
    sang.boule((x, fin - r * 0.6, zf - 0.02 - r * 0.6), r * 1.75)
    drips_max = max(drips_max, longueur + r * 3)
    # flaque en haut de la coulÃ©e
    sang.boule((x, y_haut, surface_avant(x, y_haut) or zf), r * 2.2, aplati=(1.4, 1.0, 0.35))
    nb += 1

# Ã©claboussures sur les lettres
for i in range(90 if not APERCU else 50):
    x = random.uniform(xmin, xmax)
    y = random.uniform(ymin, ymax)
    z = surface_avant(x, y)
    if z is None:
        continue
    r = random.choice([0.006, 0.01, 0.016, 0.03])
    sang.boule((x, y, z - r * 0.1), r, aplati=(random.uniform(0.8, 1.8), random.uniform(0.8, 1.4), 0.3))

# --- LumiÃ¨res ---
cx = (xmin + xmax) / 2
cy = (ymin - drips_max + ymax) / 2
C.lumiere('cle', 'AREA', (cx - 2.5, ymax + 3.5, 5), 1100, (1.0, 0.9, 0.82), 3.0, (cx, cy, 0))
C.lumiere('remplissage', 'AREA', (cx + 4, ymin - 1, 4), 300, (0.75, 0.8, 1.0), 4.0, (cx, cy, 0))
C.lumiere('contre_rouge', 'AREA', (cx, ymax + 2.5, -2.5), 1400, (1.0, 0.08, 0.04), 4.0, (cx, cy, 0))
C.lumiere('rasante', 'AREA', (xmin - 2, cy, 1.0), 500, (1.0, 0.5, 0.35), 1.5, (cx, cy, 0))

largeur = (xmax - xmin) * 1.06
hauteur = (ymax - (ymin - drips_max)) * 1.12
C.camera_ortho((cx, cy), max(largeur, hauteur * 2048 / 768))

os.makedirs(SORTIE, exist_ok=True)
if not APERCU:
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(SORTIE, 'charnier_logo.blend'))

scene.render.film_transparent = True
scene.render.filepath = os.path.join(SORTIE, 'logo.png')
bpy.ops.render.render(write_still=True)
scene.render.film_transparent = False
scene.render.image_settings.color_mode = 'RGB'
scene.render.filepath = os.path.join(SORTIE, 'logo_noir.png')
bpy.ops.render.render(write_still=True)
print('[logo] FINI')
