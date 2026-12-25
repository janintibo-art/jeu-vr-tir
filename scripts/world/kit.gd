class_name Kit
## Matériaux et formes partagés par tout le jeu.
##
## Partager une même ressource entre des centaines d'objets économise la
## mémoire vidéo et évite de recompiler des shaders en plein jeu.
## Pour l'instant tout est fabriqué en code (pas encore de modèles 3D) :
## on remplacera ces formes par de vrais modèles plus tard.

static var _inited := false

static var mat_wall: StandardMaterial3D
static var mat_ceiling: StandardMaterial3D
static var mat_pillar: StandardMaterial3D
static var mat_floor: StandardMaterial3D
static var mat_blood: StandardMaterial3D
static var mat_lamp: StandardMaterial3D
static var mat_skin: StandardMaterial3D
static var mat_flesh: StandardMaterial3D
static var mat_eye: StandardMaterial3D
static var mat_metal: StandardMaterial3D
static var mat_flash: StandardMaterial3D
static var mat_debris: StandardMaterial3D
static var mat_gore: StandardMaterial3D
static var mat_sight: StandardMaterial3D

static var mesh_debris: BoxMesh
static var mesh_stain: QuadMesh
static var mesh_pillar: BoxMesh
static var mesh_lamp: BoxMesh
static var mesh_gib: BoxMesh


static func init() -> void:
	if _inited:
		return
	_inited = true

	var grime := _noise_tex(0.08)

	# Murs, sol, plafond : vraies textures (ambientCG, CC0) si elles sont là,
	# sinon la texture de crasse fabriquée en code.
	# Échelle des UV = nombre de répétitions sur la face (une tuile ≈ 2,5 m).
	mat_wall = _pbr("mur", Color(0.85, 0.88, 0.8), grime, Vector3(4.8, 1.4, 1), 1.0)
	mat_ceiling = _pbr("plafond", Color(0.6, 0.6, 0.6), grime, Vector3(2.4, 4.8, 1), 1.0)
	mat_floor = _pbr("sol", Color(0.75, 0.72, 0.7), grime, Vector3(2.4, 4.8, 1), 0.75)
	# Piliers : boîtes, donc projection "triplanaire" pour que la texture tombe juste.
	mat_pillar = mat_wall.duplicate() as StandardMaterial3D
	mat_pillar.uv1_scale = Vector3(0.4, 0.4, 0.4)
	mat_pillar.uv1_triplanar = true

	# Flaque : une tache ronde aux bords irréguliers, dessinée en code.
	# "Alpha scissor" = bords nets sans vrai mélange transparent (moins cher sur Quest).
	mat_blood = StandardMaterial3D.new()
	mat_blood.albedo_color = Color(0.30, 0.0, 0.01)
	mat_blood.albedo_texture = _splat_tex(128, 7)
	mat_blood.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	mat_blood.alpha_scissor_threshold = 0.5
	mat_blood.roughness = 0.15
	mat_blood.metallic_specular = 0.8

	mat_lamp = StandardMaterial3D.new()
	mat_lamp.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat_lamp.albedo_color = Color(1.0, 0.85, 0.6)

	mat_skin = StandardMaterial3D.new()
	mat_skin.albedo_color = Color(0.45, 0.48, 0.40)
	mat_skin.albedo_texture = grime
	mat_skin.roughness = 0.7

	mat_flesh = StandardMaterial3D.new()
	mat_flesh.albedo_color = Color(0.45, 0.03, 0.03)
	mat_flesh.roughness = 0.3

	mat_gore = StandardMaterial3D.new()
	mat_gore.albedo_color = Color(0.22, 0.0, 0.0)
	mat_gore.roughness = 0.25
	mat_gore.metallic_specular = 0.3

	mat_eye = StandardMaterial3D.new()
	mat_eye.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat_eye.albedo_color = Color(1.0, 0.1, 0.05)

	mat_metal = StandardMaterial3D.new()
	mat_metal.albedo_color = Color(0.32, 0.32, 0.34)
	mat_metal.metallic = 0.6
	mat_metal.roughness = 0.4
	# Un léger éclat pour qu'on voie l'arme même dans le noir.
	mat_metal.emission_enabled = true
	mat_metal.emission = Color(0.05, 0.05, 0.06)

	mat_sight = StandardMaterial3D.new()
	mat_sight.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat_sight.albedo_color = Color(0.3, 1.0, 0.4)

	mat_flash = StandardMaterial3D.new()
	mat_flash.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat_flash.albedo_color = Color(1.0, 0.75, 0.3)
	mat_flash.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	# Éclair rond aux rayons irréguliers (avant : un carré jaune).
	# Mélange "additif" : il ne fait qu'ajouter de la lumière, sans tri coûteux.
	mat_flash.albedo_texture = _flash_tex(64)
	mat_flash.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat_flash.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat_flash.no_depth_test = false

	mat_debris = StandardMaterial3D.new()
	mat_debris.albedo_color = Color(0.14, 0.13, 0.12)
	mat_debris.roughness = 0.9

	mesh_debris = BoxMesh.new()
	mesh_debris.size = Vector3(0.4, 0.25, 0.3)
	mesh_debris.material = mat_debris

	mesh_stain = QuadMesh.new()
	mesh_stain.size = Vector2(1.2, 1.2)
	mesh_stain.orientation = PlaneMesh.FACE_Y
	mesh_stain.material = mat_blood

	mesh_pillar = BoxMesh.new()
	mesh_pillar.size = Vector3(0.5, 3.5, 0.5)
	mesh_pillar.material = mat_pillar

	mesh_lamp = BoxMesh.new()
	mesh_lamp.size = Vector3(0.8, 0.06, 0.25)
	mesh_lamp.material = mat_lamp

	mesh_gib = BoxMesh.new()
	mesh_gib.size = Vector3(0.05, 0.05, 0.05)
	mesh_gib.material = mat_gore


## Tache de sang : un disque dont le bord ondule, plus quelques gouttes autour.
static func _splat_tex(size: int, seed_value: int) -> ImageTexture:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var waves: Array[float] = []
	for i in 6:
		waves.append(rng.randf_range(0.0, TAU))
	var drops: Array[Vector3] = []
	for i in 7:
		var a := rng.randf() * TAU
		var d := rng.randf_range(0.55, 0.9)
		drops.append(Vector3(cos(a) * d, sin(a) * d, rng.randf_range(0.04, 0.1)))
	var img := Image.create(size, size, true, Image.FORMAT_RGBA8)
	for y in size:
		for x in size:
			var p := Vector2(x, y) / float(size) * 2.0 - Vector2.ONE
			var ang := p.angle()
			var r := 0.5
			for i in waves.size():
				r += 0.06 * sin(ang * float(i + 2) + waves[i]) / float(i + 1)
			var inside := p.length() < r
			for dr in drops:
				if p.distance_to(Vector2(dr.x, dr.y)) < dr.z:
					inside = true
			var shade := 1.0 - 0.35 * clampf(p.length() / maxf(r, 0.01), 0.0, 1.0)
			img.set_pixel(x, y, Color(shade, shade, shade, 1.0 if inside else 0.0))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


## Éclair du canon : cœur blanc, halo orangé et quelques rayons.
static func _flash_tex(size: int) -> ImageTexture:
	var img := Image.create(size, size, true, Image.FORMAT_RGBA8)
	for y in size:
		for x in size:
			var p := Vector2(x, y) / float(size) * 2.0 - Vector2.ONE
			var d := p.length()
			var rays := 0.5 + 0.5 * absf(sin(p.angle() * 3.0))
			var a := clampf(1.0 - d / (0.35 + 0.6 * rays * rays), 0.0, 1.0)
			a = a * a
			var core := clampf(1.0 - d * 3.0, 0.0, 1.0)
			img.set_pixel(x, y, Color(a + core, a * 0.8 + core, a * 0.5 + core, a))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


## Matériau "PBR" : couleur + relief (normal map) + rugosité.
static func _pbr(dir: String, tint: Color, fallback: Texture2D, uv: Vector3, rough: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.uv1_scale = uv
	m.roughness = rough
	var base := "res://assets/textures/%s/" % dir
	if ResourceLoader.exists(base + "couleur.jpg"):
		m.albedo_color = tint
		m.albedo_texture = load(base + "couleur.jpg")
		if ResourceLoader.exists(base + "normal.jpg"):
			m.normal_enabled = true
			m.normal_texture = load(base + "normal.jpg")
		if ResourceLoader.exists(base + "rugosite.jpg"):
			m.roughness_texture = load(base + "rugosite.jpg")
			m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	else:
		m.albedo_color = Color(0.3, 0.3, 0.27)
		m.albedo_texture = fallback
		m.roughness = 0.9
	return m


## Vraie texture photo (ambientCG, CC0) rangée dans assets/textures/<nom>/ :
## couleur.jpg, normal.jpg, rugosite.jpg. Renvoie null si elle n'est pas là
## (le jeu garde alors la texture fabriquée en code).
## "repeat" = nombre de répétitions par tuile de 2,5 m.
static func photo(nom: String, repeat := 1.0, tint := Color.WHITE) -> StandardMaterial3D:
	var base := "res://assets/textures/%s/" % nom
	if not ResourceLoader.exists(base + "couleur.jpg"):
		return null
	var m := StandardMaterial3D.new()
	m.albedo_color = tint
	m.albedo_texture = load(base + "couleur.jpg")
	if ResourceLoader.exists(base + "normal.jpg"):
		m.normal_enabled = true
		m.normal_texture = load(base + "normal.jpg")
	if ResourceLoader.exists(base + "rugosite.jpg"):
		m.roughness_texture = load(base + "rugosite.jpg")
		m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	m.uv1_scale = Vector3(repeat, repeat, 1)
	return m


static func _noise_tex(freq: float) -> NoiseTexture2D:
	var noise := FastNoiseLite.new()
	noise.frequency = freq
	noise.fractal_octaves = 4
	var tex := NoiseTexture2D.new()
	tex.width = 256
	tex.height = 256
	tex.seamless = true
	tex.noise = noise
	return tex


## Matière d'un modèle fait dans Blender (outils/blender) : les 4 images cuites
## de assets/modeles/<nom>/ : couleur, normal (relief), orm (rouge = ombre,
## vert = rugosité, bleu = métal) et lueur (facultative).
static func cuit(nom: String, lueur := 2.5) -> StandardMaterial3D:
	var base := "res://assets/modeles/%s/" % nom
	var m := StandardMaterial3D.new()
	m.albedo_texture = load(base + "couleur.jpg")
	m.normal_enabled = true
	m.normal_texture = load(base + "normal.jpg")
	var orm: Texture2D = load(base + "orm.jpg")
	m.ao_enabled = true
	m.ao_texture = orm
	m.ao_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	m.roughness = 1.0
	m.roughness_texture = orm
	m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
	m.metallic = 1.0
	m.metallic_texture = orm
	m.metallic_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_BLUE
	if ResourceLoader.exists(base + "lueur.jpg"):
		m.emission_enabled = true
		m.emission = Color.BLACK
		m.emission_texture = load(base + "lueur.jpg")
		m.emission_energy_multiplier = lueur
	m.texture_filter = Qualite.texture_filter()
	return m


## Les maillages d'un .glb, par nom d'objet Blender.
static func maillages(chemin: String) -> Dictionary:
	var root := (load(chemin) as PackedScene).instantiate()
	var out := {}
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		out[String(mi.name)] = mi.mesh
	root.free()
	return out
