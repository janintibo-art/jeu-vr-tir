# Outils communs pour les scripts du logo et de l'icÃ´ne CHARNIER.
import bpy, math, random
from mathutils import Vector


def vider_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def activer_gpu(scene):
    scene.render.engine = 'CYCLES'
    try:
        prefs = bpy.context.preferences.addons['cycles'].preferences
        for typ in ('OPTIX', 'CUDA'):
            try:
                prefs.compute_device_type = typ
                prefs.get_devices()
                ok = False
                for d in prefs.devices:
                    d.use = d.type != 'CPU'
                    ok = ok or d.use
                if ok:
                    scene.cycles.device = 'GPU'
                    print('[logo] rendu GPU', typ)
                    return
            except Exception:
                pass
    except Exception as e:
        print('[logo] pas de GPU', e)
    scene.cycles.device = 'CPU'


def reglages_rendu(scene, w, h, echantillons=128):
    activer_gpu(scene)
    scene.cycles.samples = echantillons
    scene.cycles.use_denoising = True
    scene.render.resolution_x = w
    scene.render.resolution_y = h
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = 'PNG'
    scene.render.image_settings.color_mode = 'RGBA'
    scene.view_settings.view_transform = 'AgX'
    try:
        scene.view_settings.look = 'AgX - Punchy'
    except Exception:
        pass
    monde = bpy.data.worlds.new('noir')
    monde.use_nodes = True
    bg = monde.node_tree.nodes.get('Background')
    bg.inputs[0].default_value = (0, 0, 0, 1)
    bg.inputs[1].default_value = 0.0
    scene.world = monde


def appliquer_modifs(obj):
    bpy.ops.object.select_all(action='DESELECT')
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    for m in list(obj.modifiers):
        bpy.ops.object.modifier_apply(modifier=m.name)


def joindre(objs):
    bpy.ops.object.select_all(action='DESELECT')
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.join()
    return objs[0]


def remesh(obj, voxel):
    m = obj.modifiers.new('remesh', 'REMESH')
    m.mode = 'VOXEL'
    m.voxel_size = voxel
    appliquer_modifs(obj)


def soustraire(obj, outil):
    m = obj.modifiers.new('bool', 'BOOLEAN')
    m.operation = 'DIFFERENCE'
    m.solver = 'EXACT'
    m.object = outil
    appliquer_modifs(obj)
    bpy.data.objects.remove(outil, do_unlink=True)


def lisser(obj):
    for p in obj.data.polygons:
        p.use_smooth = True


def deformer(obj, force, taille):
    tex = bpy.data.textures.new('bosses', 'CLOUDS')
    tex.noise_scale = taille
    m = obj.modifiers.new('displace', 'DISPLACE')
    m.texture = tex
    m.strength = force
    m.mid_level = 0.5
    appliquer_modifs(obj)


def _n(nt, typ, x, y):
    n = nt.nodes.new(typ)
    n.location = (x, y)
    return n


def mat_sang():
    m = bpy.data.materials.new('sang')
    m.use_nodes = True
    p = m.node_tree.nodes['Principled BSDF']
    p.inputs['Base Color'].default_value = (0.09, 0.0, 0.002, 1)
    p.inputs['Roughness'].default_value = 0.07
    try:
        p.inputs['Coat Weight'].default_value = 0.8
    except KeyError:
        pass
    try:
        p.inputs['Subsurface Weight'].default_value = 0.15
        p.inputs['Subsurface Radius'].default_value = (1.0, 0.1, 0.05)
    except KeyError:
        pass
    return m


def mat_organique(nom, couleurs, echelle=5.0, sss=0.2, rugo=0.4, bosse=0.3, ao_dist=0.05, fibres=0.0):
    """couleurs : liste de (position, (r, g, b)) pour la rampe de bruit."""
    m = bpy.data.materials.new(nom)
    m.use_nodes = True
    nt = m.node_tree
    p = nt.nodes['Principled BSDF']
    tc = _n(nt, 'ShaderNodeTexCoord', -1200, 0)
    bruit = _n(nt, 'ShaderNodeTexNoise', -1000, 0)
    bruit.inputs['Scale'].default_value = echelle
    bruit.inputs['Detail'].default_value = 10.0
    bruit.inputs['Roughness'].default_value = 0.62
    nt.links.new(tc.outputs['Object'], bruit.inputs['Vector'])
    rampe = _n(nt, 'ShaderNodeValToRGB', -780, 0)
    els = rampe.color_ramp.elements
    els[0].position, els[0].color = couleurs[0][0], (*couleurs[0][1], 1)
    els[1].position, els[1].color = couleurs[-1][0], (*couleurs[-1][1], 1)
    for pos, c in couleurs[1:-1]:
        e = els.new(pos)
        e.color = (*c, 1)
    if fibres:
        vague = _n(nt, 'ShaderNodeTexWave', -1000, 300)
        vague.inputs['Scale'].default_value = fibres
        vague.inputs['Distortion'].default_value = 14.0
        vague.inputs['Detail'].default_value = 4.0
        vague.bands_direction = 'DIAGONAL'
        nt.links.new(tc.outputs['Object'], vague.inputs['Vector'])
        mix = _n(nt, 'ShaderNodeMix', -900, 150)
        mix.data_type = 'FLOAT'
        mix.inputs['Factor'].default_value = 0.1
        nt.links.new(bruit.outputs['Fac'], mix.inputs['A'])
        nt.links.new(vague.outputs['Fac'], mix.inputs['B'])
        nt.links.new(mix.outputs['Result'], rampe.inputs['Fac'])
    else:
        nt.links.new(bruit.outputs['Fac'], rampe.inputs['Fac'])
    ao = _n(nt, 'ShaderNodeAmbientOcclusion', -500, 0)
    ao.inputs['Distance'].default_value = ao_dist
    nt.links.new(rampe.outputs['Color'], ao.inputs['Color'])
    nt.links.new(ao.outputs['Color'], p.inputs['Base Color'])
    p.inputs['Roughness'].default_value = rugo
    try:
        p.inputs['Subsurface Weight'].default_value = sss
        p.inputs['Subsurface Radius'].default_value = (1.0, 0.25, 0.12)
        p.inputs['Subsurface Scale'].default_value = 0.03
    except KeyError:
        pass
    bruit2 = _n(nt, 'ShaderNodeTexNoise', -700, -400)
    bruit2.inputs['Scale'].default_value = echelle * 8
    bruit2.inputs['Detail'].default_value = 8.0
    nt.links.new(tc.outputs['Object'], bruit2.inputs['Vector'])
    bump = _n(nt, 'ShaderNodeBump', -300, -400)
    bump.inputs['Strength'].default_value = bosse
    nt.links.new(bruit2.outputs['Fac'], bump.inputs['Height'])
    nt.links.new(bump.outputs['Normal'], p.inputs['Normal'])
    return m


def mat_emission(nom, couleur, force):
    m = bpy.data.materials.new(nom)
    m.use_nodes = True
    nt = m.node_tree
    for n in list(nt.nodes):
        nt.nodes.remove(n)
    out = _n(nt, 'ShaderNodeOutputMaterial', 200, 0)
    em = _n(nt, 'ShaderNodeEmission', 0, 0)
    em.inputs['Color'].default_value = (*couleur, 1)
    em.inputs['Strength'].default_value = force
    nt.links.new(em.outputs['Emission'], out.inputs['Surface'])
    return m


def donner_mat(obj, mat):
    obj.data.materials.clear()
    obj.data.materials.append(mat)


def lumiere(nom, typ, loc, energie, couleur=(1, 1, 1), taille=2.0, cible=(0, 0, 0)):
    d = bpy.data.lights.new(nom, typ)
    d.energy = energie
    d.color = couleur
    if typ == 'AREA':
        d.size = taille
    if typ == 'SPOT':
        d.spot_size = math.radians(70)
    o = bpy.data.objects.new(nom, d)
    bpy.context.scene.collection.objects.link(o)
    o.location = loc
    direction = Vector(cible) - Vector(loc)
    o.rotation_euler = direction.to_track_quat('-Z', 'Y').to_euler()
    return o


def camera_ortho(centre, echelle):
    cd = bpy.data.cameras.new('cam')
    cd.type = 'ORTHO'
    cd.ortho_scale = echelle
    cd.clip_end = 100
    c = bpy.data.objects.new('cam', cd)
    bpy.context.scene.collection.objects.link(c)
    c.location = (centre[0], centre[1], 20)
    c.rotation_euler = (0, 0, 0)
    bpy.context.scene.camera = c
    return c


class Gouttes:
    """Sang liquide en mÃ©taballes (les boules se fondent entre elles)."""

    def __init__(self, mat):
        self.mb = bpy.data.metaballs.new('sang')
        self.mb.resolution = 0.006
        self.mb.render_resolution = 0.003
        self.mb.threshold = 0.6
        self.obj = bpy.data.objects.new('sang', self.mb)
        bpy.context.scene.collection.objects.link(self.obj)
        self.mb.materials.append(mat)

    def boule(self, p, r, aplati=None):
        e = self.mb.elements.new()
        e.co = p
        e.radius = r
        if aplati:
            e.type = 'ELLIPSOID'
            e.size_x, e.size_y, e.size_z = aplati
        return e
