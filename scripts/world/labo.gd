class_name Labo
## Le laboratoire secret (niveau 6), sous l'asile : béton froid, dalles
## techniques, néons, cuves vertes lumineuses avec des corps dedans, cages,
## paillasses et baies de serveurs.
##
## Même principe que Asile : préparé une fois au lancement, meubles faits de
## boîtes et de cylindres, une surface par matière, dessinés en MultiMesh.

static var _inited := false

static var mat_wall: StandardMaterial3D
static var mat_floor: StandardMaterial3D
static var mat_ceiling: StandardMaterial3D
static var mat_pillar: StandardMaterial3D

static var _m_steel: StandardMaterial3D      # acier brossé
static var _m_dark: StandardMaterial3D       # métal peint sombre
static var _m_white: StandardMaterial3D      # plan de travail
static var _m_liquid: StandardMaterial3D     # liquide vert lumineux des cuves
static var _m_body: StandardMaterial3D       # corps flottant dans la cuve
static var _m_led_g: StandardMaterial3D
static var _m_led_r: StandardMaterial3D
static var _m_flask: StandardMaterial3D

static var meshes := {}

## Taille au sol (x = profondeur / largeur, z = long côté) pour le plan.
const SIZES := {
	"cuves": Vector3(1.3, 2.7, 1.3),
	"cages": Vector3(1.0, 1.6, 1.25),
	"paillasses": Vector3(0.85, 1.1, 2.1),
	"serveurs": Vector3(1.0, 2.0, 0.62),
}
const KINDS := ["cuves", "cages", "paillasses", "serveurs"]


static func init() -> void:
	if _inited:
		return
	_inited = true
	Asile.init()

	# Murs : béton (texture photo du plafond des caves), froid et clair.
	mat_wall = Kit.photo("plafond", 1.0, Color(1.0, 1.04, 1.08))
	if mat_wall == null:
		mat_wall = StandardMaterial3D.new()
		mat_wall.albedo_color = Color(0.4, 0.43, 0.45)
		mat_wall.albedo_texture = Kit._noise_tex(0.06)
	mat_ceiling = mat_wall.duplicate() as StandardMaterial3D
	mat_ceiling.albedo_color = mat_wall.albedo_color * 0.6
	var floor_t := _panels_tex(256, 4)
	mat_floor = StandardMaterial3D.new()
	mat_floor.albedo_texture = floor_t[0]
	mat_floor.normal_enabled = true
	mat_floor.normal_texture = floor_t[1]
	mat_floor.roughness = 0.4
	mat_floor.metallic = 0.5
	mat_floor.metallic_specular = 0.7
	mat_floor.uv1_scale = Vector3(1, 1, 1)
	mat_pillar = Kit.photo("rouille", 1.0, Color(0.55, 0.58, 0.6))
	if mat_pillar == null:
		mat_pillar = mat_wall.duplicate() as StandardMaterial3D
	mat_pillar.uv1_triplanar = true
	mat_pillar.uv1_world_triplanar = true
	mat_pillar.uv1_scale = Vector3(0.5, 0.5, 0.5)
	mat_pillar.metallic = 0.6

	_m_steel = Asile._mat(Color(0.62, 0.64, 0.66), 0.35, 0.85)
	_m_steel.albedo_texture = Kit._noise_tex(0.3)
	_m_dark = Asile._mat(Color(0.12, 0.13, 0.14), 0.5, 0.6)
	_m_white = Asile._mat(Color(0.82, 0.83, 0.8), 0.3, 0.0)
	_m_white.albedo_texture = Kit._noise_tex(0.1)
	_m_liquid = StandardMaterial3D.new()
	_m_liquid.albedo_color = Color(0.2, 0.75, 0.3, 0.38)
	_m_liquid.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_m_liquid.emission_enabled = true
	_m_liquid.emission = Color(0.15, 0.85, 0.25)
	_m_liquid.emission_energy_multiplier = 0.45
	_m_liquid.roughness = 0.05
	_m_liquid.metallic_specular = 1.0
	_m_body = Asile._mat(Color(0.5, 0.52, 0.42), 0.6, 0.0)
	_m_body.emission_enabled = true
	_m_body.emission = Color(0.05, 0.16, 0.06)
	_m_led_g = _glow(Color(0.2, 1.0, 0.35))
	_m_led_r = _glow(Color(1.0, 0.15, 0.08))
	_m_flask = _glow(Color(0.3, 0.75, 1.0))

	meshes["cuves"] = _tank()
	meshes["cages"] = _cage()
	meshes["paillasses"] = _bench()
	meshes["serveurs"] = _rack()


static func _glow(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = c * 1.4
	return m


## Dalles techniques : grandes plaques gris-bleu, joints sombres, rivets,
## salissures et rayures.
static func _panels_tex(size: int, count: int) -> Array:
	var grime := FastNoiseLite.new()
	grime.seed = 61
	grime.frequency = 0.015
	grime.fractal_octaves = 5
	var scratch := FastNoiseLite.new()
	scratch.seed = 62
	scratch.frequency = 0.05
	var cell := float(size) / count
	var img := Image.create(size, size, false, Image.FORMAT_RGB8)
	var bump := Image.create(size, size, false, Image.FORMAT_RGB8)
	for y in size:
		for x in size:
			var fx := fmod(x, cell)
			var fy := fmod(y, cell)
			var g := 0.5 + 0.5 * grime.get_noise_2d(x, y)
			var s := scratch.get_noise_2d(x * 6.0, y * 0.3)
			var col := Color(0.36, 0.39, 0.42)
			var hgt := 0.8
			if fx < 2.0 or fy < 2.0:
				col = Color(0.08, 0.08, 0.09)
				hgt = 0.2
			else:
				# Rivets aux quatre coins de chaque plaque.
				for c: Vector2 in [Vector2(8, 8), Vector2(cell - 8, 8), Vector2(8, cell - 8), Vector2(cell - 8, cell - 8)]:
					if Vector2(fx, fy).distance_to(c) < 2.5:
						col = Color(0.5, 0.52, 0.54)
						hgt = 1.0
			if s > 0.6:
				col = col.lightened(0.12)
			col = col.lerp(Color(0.12, 0.11, 0.09), clampf(g * g * 0.9, 0.0, 0.7))
			img.set_pixel(x, y, col)
			bump.set_pixel(x, y, Color(hgt, hgt, hgt))
	img.generate_mipmaps()
	return [ImageTexture.create_from_image(img), Asile._normal_from(bump, 3.0)]


# =====================================================================
#  Meubles (origine au sol, long côté le long de z)
# =====================================================================

## Cuve : socle et couvercle en acier, cylindre de liquide vert lumineux,
## un corps qui flotte dedans, deux tuyaux.
static func _tank() -> ArrayMesh:
	var steel := [
		[Asile._cyl(0.62, 0.35, 16), Asile._at(Vector3(0, 0.175, 0))],
		[Asile._cyl(0.62, 0.3, 16), Asile._at(Vector3(0, 2.5, 0))],
		[Asile._cyl(0.05, 2.2, 6), Asile._at(Vector3(0.58, 1.45, 0))],
		[Asile._cyl(0.05, 2.2, 6), Asile._at(Vector3(-0.58, 1.45, 0))],
		[Asile._cyl(0.08, 0.5, 8), Asile._at(Vector3(0.25, 2.9, 0.2))],
	]
	var liquid := [[Asile._cyl(0.55, 2.15, 16), Asile._at(Vector3(0, 1.425, 0))]]
	# Le corps : tronc, tête, bras pendants (légèrement penché).
	var lean := Basis(Vector3.RIGHT, 0.12)
	var body := [
		[Asile._box(Vector3(0.36, 0.7, 0.22)), Asile._at(Vector3(0, 1.55, 0), lean)],
		[Asile._box(Vector3(0.2, 0.24, 0.22)), Asile._at(Vector3(0, 2.05, 0.06), Basis(Vector3.RIGHT, 0.5))],
		[Asile._box(Vector3(0.09, 0.62, 0.09)), Asile._at(Vector3(0.24, 1.45, 0.03), Basis(Vector3.FORWARD, 0.15))],
		[Asile._box(Vector3(0.09, 0.62, 0.09)), Asile._at(Vector3(-0.24, 1.45, 0.03), Basis(Vector3.FORWARD, -0.15))],
		[Asile._box(Vector3(0.12, 0.75, 0.12)), Asile._at(Vector3(0.1, 0.85, -0.04))],
		[Asile._box(Vector3(0.12, 0.7, 0.12)), Asile._at(Vector3(-0.1, 0.88, 0.06), Basis(Vector3.RIGHT, 0.2))],
	]
	# Le corps d'abord, le liquide (transparent) par-dessus.
	return Asile._build({_m_steel: steel, _m_body: body, _m_liquid: liquid})


## Cage d'animalerie : barreaux sur trois côtés, toit et fond pleins.
static func _cage() -> ArrayMesh:
	var bars := []
	var w := 1.2
	var d := 0.95
	for i in 9:
		var z := -w * 0.5 + w * i / 8.0
		bars.append([Asile._box(Vector3(0.025, 1.5, 0.025)), Asile._at(Vector3(d * 0.5, 0.8, z))])
	for i in 5:
		var x := -d * 0.5 + d * i / 4.0
		for sz: float in [-w * 0.5, w * 0.5]:
			bars.append([Asile._box(Vector3(0.025, 1.5, 0.025)), Asile._at(Vector3(x, 0.8, sz))])
	var dark := [
		[Asile._box(Vector3(d, 0.06, w)), Asile._at(Vector3(0, 0.03, 0))],
		[Asile._box(Vector3(d, 0.05, w)), Asile._at(Vector3(0, 1.57, 0))],
		[Asile._box(Vector3(0.04, 1.5, w)), Asile._at(Vector3(-d * 0.5, 0.8, 0))],
	]
	return Asile._build({_m_steel: bars, _m_dark: dark})


## Paillasse : meuble bas, plan de travail blanc, flacons lumineux, un écran.
static func _bench() -> ArrayMesh:
	var dark := [
		[Asile._box(Vector3(0.75, 0.85, 2.0)), Asile._at(Vector3(0, 0.425, 0))],
		[Asile._box(Vector3(0.05, 0.4, 0.55)), Asile._at(Vector3(-0.3, 1.15, 0.5))],
	]
	var white := [[Asile._box(Vector3(0.85, 0.06, 2.1)), Asile._at(Vector3(0, 0.88, 0))]]
	var flask := []
	for p: Vector3 in [Vector3(0.1, 0.98, -0.6), Vector3(0.2, 0.96, -0.45), Vector3(0.05, 1.0, -0.3), Vector3(0.18, 0.97, 0.1)]:
		flask.append([Asile._cyl(0.04, 0.16 + p.y - 0.96, 8), Asile._at(p)])
	var led := [[Asile._box(Vector3(0.01, 0.3, 0.48)), Asile._at(Vector3(-0.27, 1.15, 0.5))]]
	return Asile._build({_m_dark: dark, _m_white: white, _m_flask: flask, _m_led_g: led})


## Baie de serveurs : armoire sombre, rangées de voyants verts et rouges.
static func _rack() -> ArrayMesh:
	var dark := [[Asile._box(Vector3(0.95, 2.0, 0.6)), Asile._at(Vector3(0, 1.0, 0))]]
	var green := []
	var red := []
	var rng := RandomNumberGenerator.new()
	rng.seed = 9
	for row in 12:
		var y := 0.35 + row * 0.13
		for k in 4:
			var p := Vector3(0.48, y, -0.2 + k * 0.12)
			if rng.randf() < 0.2:
				red.append([Asile._box(Vector3(0.01, 0.025, 0.04)), Asile._at(p)])
			else:
				green.append([Asile._box(Vector3(0.01, 0.025, 0.04)), Asile._at(p)])
	return Asile._build({_m_dark: dark, _m_led_g: green, _m_led_r: red})
