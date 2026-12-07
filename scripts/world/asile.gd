class_name Asile
## L'asile (niveau 5) : carrelage sale, néons froids et meubles d'hôpital.
##
## Tout est fabriqué en code une seule fois, au lancement du jeu (comme
## Nature) : deux textures dessinées pixel par pixel (faïence des murs, damier
## du sol) et des meubles faits de boîtes et de cylindres. Chaque meuble est un
## seul ArrayMesh avec une surface par matière : il se dessine en MultiMesh
## (une seule instruction de dessin par matière pour toute la salle).

static var _inited := false

static var mat_wall: StandardMaterial3D      # faïence blanche, sale et cassée
static var mat_floor: StandardMaterial3D     # damier noir et blanc
static var mat_ceiling: StandardMaterial3D   # plâtre taché
static var mat_pillar: StandardMaterial3D
static var mat_neon: StandardMaterial3D      # tube de néon (lumière froide)

static var _m_metal: StandardMaterial3D      # métal peint écaillé
static var _m_chrome: StandardMaterial3D
static var _m_cloth: StandardMaterial3D      # matelas, draps jaunis
static var _m_wood: StandardMaterial3D
static var _m_enamel: StandardMaterial3D     # émail des baignoires
static var _m_bloodwater: StandardMaterial3D
static var _m_rubber: StandardMaterial3D

static var meshes := {}                      # "lits", "fauteuils", ... -> ArrayMesh

## Taille au sol de chaque meuble (x = largeur, z = longueur), pour le plan.
## Le plan tourne la boîte de collision quand le meuble est tourné.
const SIZES := {
	"lits": Vector3(0.95, 0.9, 2.05),
	"fauteuils": Vector3(0.7, 1.0, 0.75),
	"tables": Vector3(1.7, 0.8, 2.3),
	"baignoires": Vector3(0.8, 0.65, 1.75),
	"brancards": Vector3(0.7, 0.9, 2.0),
}
const KINDS := ["lits", "fauteuils", "tables", "baignoires", "brancards"]


static func init() -> void:
	if _inited:
		return
	_inited = true
	var grime := FastNoiseLite.new()
	grime.seed = 51
	grime.frequency = 0.012
	grime.fractal_octaves = 5
	var drips := FastNoiseLite.new()
	drips.seed = 52
	drips.frequency = 0.02

	mat_wall = StandardMaterial3D.new()
	var wall := _tiles_tex(256, 10, grime, drips)
	mat_wall.albedo_texture = wall[0]
	# Relief : joints creusés, carreaux tombés en creux (la lumière accroche).
	mat_wall.normal_enabled = true
	mat_wall.normal_texture = wall[1]
	mat_wall.normal_scale = 1.0
	mat_wall.roughness = 0.35
	mat_wall.metallic_specular = 0.7
	mat_floor = StandardMaterial3D.new()
	var floor_t := _checker_tex(256, 8, grime)
	mat_floor.albedo_texture = floor_t[0]
	mat_floor.normal_enabled = true
	mat_floor.normal_texture = floor_t[1]
	mat_floor.roughness_texture = floor_t[2]
	mat_floor.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	mat_floor.roughness = 1.0
	mat_floor.metallic_specular = 0.6
	mat_ceiling = StandardMaterial3D.new()
	mat_ceiling.albedo_color = Color(0.5, 0.48, 0.42)
	mat_ceiling.albedo_texture = Kit._noise_tex(0.05)
	mat_ceiling.roughness = 0.95
	# Vraies textures photo si elles sont là (sinon celles fabriquées en code).
	var ph := Kit.photo("asile_mur", 2.0, Color(0.85, 0.84, 0.76))
	if ph:
		mat_wall = ph
	ph = Kit.photo("asile_sol", 2.0, Color(0.72, 0.7, 0.64))
	if ph:
		mat_floor = ph
	ph = Kit.photo("asile_plafond", 1.0, Color(0.75, 0.73, 0.68))
	if ph:
		ph.normal_scale = 0.35          # relief doux : évite le scintillement au plafond
		mat_ceiling = ph
	mat_pillar = mat_wall.duplicate() as StandardMaterial3D
	mat_pillar.uv1_triplanar = true
	mat_pillar.uv1_world_triplanar = true
	mat_pillar.uv1_scale = Vector3(0.4, 0.4, 0.4)
	mat_neon = StandardMaterial3D.new()
	mat_neon.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat_neon.albedo_color = Color(0.8, 0.95, 1.0)

	_m_metal = _mat(Color(0.7, 0.78, 0.72), 0.6, 0.4)
	_m_metal.albedo_texture = Kit._noise_tex(0.2)
	_m_chrome = _mat(Color(0.55, 0.55, 0.55), 0.3, 0.9)
	_m_cloth = _mat(Color(1.0, 0.94, 0.75), 0.95, 0.0)
	_m_cloth.albedo_texture = Kit._noise_tex(0.15)       # tissu jauni, taché
	_m_wood = _mat(Color(0.3, 0.2, 0.13), 0.8, 0.0)
	var wood_ph := Kit.photo("bois", 1.0, Color(0.7, 0.62, 0.55))
	if wood_ph:
		wood_ph.uv1_triplanar = true
		wood_ph.uv1_scale = Vector3(1.2, 1.2, 1.2)
		_m_wood = wood_ph
	_m_enamel = _mat(Color(1.0, 0.98, 0.9), 0.2, 0.1)
	_m_enamel.albedo_texture = Kit._noise_tex(0.08)
	_m_bloodwater = _mat(Color(0.16, 0.01, 0.0), 0.05, 0.3)
	_m_rubber = _mat(Color(0.05, 0.05, 0.05), 0.9, 0.0)

	meshes["lits"] = _bed()
	meshes["fauteuils"] = _wheelchair()
	meshes["tables"] = _table()
	meshes["baignoires"] = _bathtub()
	meshes["brancards"] = _gurney()


static func _mat(c: Color, rough: float, metal: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic = metal
	return m


# =====================================================================
#  Textures
# =====================================================================

## Faïence : carreaux blancs avec joints, quelques carreaux tombés (béton
## gris dessous), crasse qui monte du sol et coulures de rouille.
static func _tiles_tex(size: int, count: int, grime: FastNoiseLite, drips: FastNoiseLite) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var missing := {}
	var shade := {}
	for i in count * count:
		missing[i] = rng.randf() < 0.025
		shade[i] = rng.randf_range(-0.05, 0.05)
	var cell := float(size) / count
	var img := Image.create(size, size, false, Image.FORMAT_RGB8)
	var bump := Image.create(size, size, false, Image.FORMAT_RGB8)
	for y in size:
		for x in size:
			var cx := int(x / cell)
			var cy := int(y / cell)
			var fx := fmod(x, cell)
			var fy := fmod(y, cell)
			var joint := fx < 1.5 or fy < 1.5
			var g := 0.5 + 0.5 * grime.get_noise_2d(x, y)
			var d := drips.get_noise_2d(x * 4.0, y * 0.25)      # coulures verticales
			var col: Color
			var k: int = cy * count + cx
			# Hauteur : carreau 1, joint 0,45, carreau tombé 0,2 (béton rugueux).
			var hgt := 1.0
			if missing[k]:
				col = Color(0.45, 0.43, 0.39) * (0.8 + 0.3 * g)
				hgt = 0.2 + 0.1 * g
			elif joint:
				col = Color(0.36, 0.36, 0.32)
				hgt = 0.45
			else:
				var b: float = 0.82 + shade[k]
				col = Color(b, b * 0.99, b * 0.92)
			col = col.lerp(Color(0.25, 0.22, 0.15), clampf(g * g * 0.9, 0.0, 0.75))
			if d > 0.35:
				col = col.lerp(Color(0.35, 0.18, 0.08), clampf((d - 0.35) * 2.5, 0.0, 0.6))
			img.set_pixel(x, y, col)
			bump.set_pixel(x, y, Color(hgt, hgt, hgt))
	img.generate_mipmaps()
	return [ImageTexture.create_from_image(img), _normal_from(bump, 3.0)]


## Carte de relief (gris) -> carte de normales.
static func _normal_from(bump: Image, strength: float) -> ImageTexture:
	bump.bump_map_to_normal_map(strength)
	bump.generate_mipmaps(true)
	return ImageTexture.create_from_image(bump)


## Damier noir et blanc, usé et taché.
static func _checker_tex(size: int, count: int, grime: FastNoiseLite) -> Array:
	var cell := float(size) / count
	var img := Image.create(size, size, false, Image.FORMAT_RGB8)
	var bump := Image.create(size, size, false, Image.FORMAT_RGB8)
	var rough := Image.create(size, size, false, Image.FORMAT_RGB8)
	for y in size:
		for x in size:
			var dark := (int(x / cell) + int(y / cell)) % 2 == 0
			var g := 0.5 + 0.5 * grime.get_noise_2d(x * 1.5 + 300.0, y * 1.5)
			var col := Color(0.09, 0.09, 0.08) if dark else Color(0.7, 0.68, 0.6)
			var hgt := 1.0
			if fmod(x, cell) < 1.0 or fmod(y, cell) < 1.0:
				col = Color(0.2, 0.19, 0.16)
				hgt = 0.5
			var dirt := clampf(g * g * 1.1, 0.0, 0.8)
			col = col.lerp(Color(0.2, 0.16, 0.1), dirt)
			img.set_pixel(x, y, col)
			bump.set_pixel(x, y, Color(hgt, hgt, hgt))
			# Carrelage propre = brillant (reflets des néons), crasse = mat.
			var r := 0.25 + 0.65 * dirt
			rough.set_pixel(x, y, Color(r, r, r))
	img.generate_mipmaps()
	rough.generate_mipmaps()
	return [ImageTexture.create_from_image(img), _normal_from(bump, 2.0), ImageTexture.create_from_image(rough)]


# =====================================================================
#  Meubles (origine = au sol, au centre ; long côté le long de z)
# =====================================================================

## Construit un ArrayMesh : parts = {matière: [[maillage simple, transform], ...]}.
static func _build(parts: Dictionary) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	for mat: Material in parts:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for p: Array in parts[mat]:
			st.append_from(p[0], 0, p[1])
		st.generate_tangents()
		st.commit(mesh)
		mesh.surface_set_material(mesh.get_surface_count() - 1, mat)
	return mesh


static func _box(size: Vector3) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = size
	return b


static func _cyl(r: float, h: float, seg := 12) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = r
	c.bottom_radius = r
	c.height = h
	c.radial_segments = seg
	c.rings = 1
	return c


static func _at(p: Vector3, b := Basis()) -> Transform3D:
	return Transform3D(b, p)


## Lit d'hôpital en fer : quatre pieds, cadre, tête de lit à barreaux, matelas
## taché, oreiller, et une sangle de contention qui pend.
static func _bed() -> ArrayMesh:
	var metal := []
	for sx: float in [-0.42, 0.42]:
		for sz: float in [-0.95, 0.95]:
			metal.append([_box(Vector3(0.04, 0.5, 0.04)), _at(Vector3(sx, 0.25, sz))])
		metal.append([_box(Vector3(0.04, 0.05, 1.94)), _at(Vector3(sx, 0.45, 0))])
	for sz: float in [-0.95, 0.95]:
		metal.append([_box(Vector3(0.88, 0.04, 0.04)), _at(Vector3(0, 0.45, sz))])
	# Tête de lit (vers -z) : montants et barreaux.
	for sx: float in [-0.42, 0.42]:
		metal.append([_box(Vector3(0.04, 0.6, 0.04)), _at(Vector3(sx, 0.8, -0.95))])
	metal.append([_box(Vector3(0.88, 0.04, 0.04)), _at(Vector3(0, 1.08, -0.95))])
	for i in 6:
		metal.append([_box(Vector3(0.02, 0.6, 0.02)), _at(Vector3(-0.3 + i * 0.12, 0.8, -0.95))])
	var cloth := [
		[_box(Vector3(0.84, 0.16, 1.86)), _at(Vector3(0, 0.55, 0.0))],
		[_box(Vector3(0.55, 0.1, 0.32)), _at(Vector3(0, 0.68, -0.72), Basis(Vector3.RIGHT, 0.15))],
	]
	var rubber := [
		[_box(Vector3(0.9, 0.012, 0.08)), _at(Vector3(0, 0.635, 0.25))],
		[_box(Vector3(0.012, 0.45, 0.08)), _at(Vector3(0.455, 0.42, 0.25))],
	]
	return _build({_m_metal: metal, _m_cloth: cloth, _m_rubber: rubber})


## Fauteuil roulant : siège, dossier, deux grandes roues, deux petites.
static func _wheelchair() -> ArrayMesh:
	var side := Basis(Vector3.FORWARD, PI * 0.5)
	var chrome := []
	for sx: float in [-0.25, 0.25]:
		chrome.append([_box(Vector3(0.025, 0.025, 0.5)), _at(Vector3(sx, 0.5, 0.0))])
		chrome.append([_box(Vector3(0.025, 0.55, 0.025)), _at(Vector3(sx, 0.75, -0.24))])
		chrome.append([_box(Vector3(0.025, 0.45, 0.025)), _at(Vector3(sx, 0.27, 0.22))])
		chrome.append([_box(Vector3(0.025, 0.025, 0.28)), _at(Vector3(sx, 0.72, 0.0))])
	var rubber := []
	for sx: float in [-0.31, 0.31]:
		rubber.append([_cyl(0.3, 0.035, 16), _at(Vector3(sx, 0.3, -0.08), side)])
		rubber.append([_cyl(0.07, 0.03, 8), _at(Vector3(sx * 0.8, 0.07, 0.3), side)])
	var cloth := [
		[_box(Vector3(0.46, 0.05, 0.44)), _at(Vector3(0, 0.52, 0.0))],
		[_box(Vector3(0.46, 0.42, 0.03)), _at(Vector3(0, 0.78, -0.23), Basis(Vector3.RIGHT, -0.12))],
	]
	return _build({_m_chrome: chrome, _m_rubber: rubber, _m_cloth: cloth})


## Table de réfectoire avec ses deux bancs (le long de z).
static func _table() -> ArrayMesh:
	var wood := [[_box(Vector3(0.85, 0.06, 2.2)), _at(Vector3(0, 0.76, 0))]]
	var metal := []
	for sx: float in [-0.35, 0.35]:
		for sz: float in [-0.95, 0.95]:
			metal.append([_box(Vector3(0.05, 0.73, 0.05)), _at(Vector3(sx, 0.365, sz))])
	for sx: float in [-0.75, 0.75]:
		wood.append([_box(Vector3(0.28, 0.05, 2.1)), _at(Vector3(sx, 0.45, 0))])
		for sz: float in [-0.85, 0.85]:
			metal.append([_box(Vector3(0.04, 0.43, 0.04)), _at(Vector3(sx, 0.215, sz))])
	# Une assiette en fer renversée et un gobelet.
	metal.append([_cyl(0.11, 0.015, 12), _at(Vector3(0.15, 0.8, 0.4))])
	metal.append([_cyl(0.035, 0.1, 8), _at(Vector3(-0.2, 0.84, -0.5))])
	return _build({_m_wood: wood, _m_metal: metal})


## Baignoire en fonte à pieds, pleine d'une eau rouge sombre.
static func _bathtub() -> ArrayMesh:
	var enamel := [
		[_box(Vector3(0.76, 0.06, 1.7)), _at(Vector3(0, 0.2, 0))],
		[_box(Vector3(0.06, 0.5, 1.7)), _at(Vector3(-0.35, 0.42, 0))],
		[_box(Vector3(0.06, 0.5, 1.7)), _at(Vector3(0.35, 0.42, 0))],
		[_box(Vector3(0.64, 0.5, 0.06)), _at(Vector3(0, 0.42, -0.82))],
		[_box(Vector3(0.64, 0.5, 0.06)), _at(Vector3(0, 0.42, 0.82))],
	]
	var metal := []
	for sx: float in [-0.3, 0.3]:
		for sz: float in [-0.7, 0.7]:
			metal.append([_box(Vector3(0.07, 0.2, 0.07)), _at(Vector3(sx, 0.1, sz))])
	# Sangles de cuir pour attacher le "patient".
	var rubber := []
	for sz: float in [-0.3, 0.35]:
		rubber.append([_box(Vector3(0.8, 0.02, 0.07)), _at(Vector3(0, 0.68, sz))])
	var water := [[_box(Vector3(0.64, 0.02, 1.58)), _at(Vector3(0, 0.55, 0))]]
	return _build({_m_enamel: enamel, _m_chrome: metal, _m_rubber: rubber, _m_bloodwater: water})


## Brancard à roulettes avec un drap jeté dessus.
static func _gurney() -> ArrayMesh:
	var chrome := []
	for sx: float in [-0.28, 0.28]:
		for sz: float in [-0.85, 0.85]:
			chrome.append([_box(Vector3(0.035, 0.78, 0.035)), _at(Vector3(sx, 0.47, sz))])
		chrome.append([_box(Vector3(0.035, 0.035, 1.8)), _at(Vector3(sx, 0.84, 0))])
		chrome.append([_box(Vector3(0.035, 0.035, 1.8)), _at(Vector3(sx, 0.2, 0))])
	var rubber := []
	for sx: float in [-0.28, 0.28]:
		for sz: float in [-0.85, 0.85]:
			rubber.append([_cyl(0.05, 0.03, 8), _at(Vector3(sx, 0.05, sz), Basis(Vector3.FORWARD, PI * 0.5))])
	var cloth := [
		[_box(Vector3(0.62, 0.05, 1.86)), _at(Vector3(0, 0.88, 0))],
		[_box(Vector3(0.02, 0.35, 1.5)), _at(Vector3(0.32, 0.72, 0.1))],
	]
	return _build({_m_chrome: chrome, _m_rubber: rubber, _m_cloth: cloth})
