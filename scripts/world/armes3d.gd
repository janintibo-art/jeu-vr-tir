class_name Armes3D
## Modèles détaillés du pistolet et de la hache, fabriqués en code (v30).
##
## Chaque arme = UN maillage avec 2 ou 3 matières (2 ou 3 appels de dessin,
## moins qu'avant avec les boîtes séparées), environ 1 000 triangles :
## rien pour une carte graphique, même celle du Quest. La culasse du pistolet
## est un maillage à part : elle recule à chaque tir.
##
## Repère : l'avant de l'arme est vers -Z, le haut vers +Y, en mètres.

static var _inited := false
static var mat_acier: StandardMaterial3D     # acier bruni, usé
static var mat_poly: StandardMaterial3D      # crosse en polymère grenu
static var mat_bois: StandardMaterial3D      # manche de la hache
static var mat_cuir: StandardMaterial3D      # poignée en cuir
static var mat_lame: StandardMaterial3D      # fer de hache, sang séché
static var pistolet: ArrayMesh               # carcasse, canon, crosse
static var culasse: ArrayMesh                # partie qui recule
static var hache: ArrayMesh


static func init() -> void:
	if _inited:
		return
	_inited = true
	var grain := _bruit(64, 11, 0.75, 1.0)
	mat_acier = StandardMaterial3D.new()
	mat_acier.albedo_color = Color(0.34, 0.34, 0.36)
	mat_acier.albedo_texture = grain
	mat_acier.metallic = 0.75
	mat_acier.roughness = 0.35
	# Un très léger éclat : l'arme reste lisible dans le noir, sous les yeux.
	mat_acier.emission_enabled = true
	mat_acier.emission = Color(0.035, 0.035, 0.038)
	mat_acier.uv1_triplanar = true
	mat_acier.uv1_scale = Vector3(12, 12, 12)
	mat_poly = StandardMaterial3D.new()
	mat_poly.albedo_color = Color(0.13, 0.12, 0.11)
	mat_poly.albedo_texture = _bruit(64, 12, 0.5, 1.0)
	mat_poly.roughness = 0.85
	mat_poly.uv1_triplanar = true
	mat_poly.uv1_scale = Vector3(30, 30, 30)
	mat_bois = StandardMaterial3D.new()
	mat_bois.albedo_color = Color(0.42, 0.27, 0.15)
	mat_bois.albedo_texture = _veines(64, 128, 13)
	mat_bois.roughness = 0.75
	mat_cuir = StandardMaterial3D.new()
	mat_cuir.albedo_color = Color(0.16, 0.09, 0.06)
	mat_cuir.albedo_texture = grain
	mat_cuir.roughness = 0.7
	mat_lame = StandardMaterial3D.new()
	mat_lame.albedo_texture = _lame_tex(128, 14)
	mat_lame.metallic = 0.85
	mat_lame.roughness = 0.4
	mat_lame.roughness_texture = _bruit(64, 15, 0.6, 1.0)
	# Léger éclat : on voit la lame dans le noir.
	mat_lame.emission_enabled = true
	mat_lame.emission = Color(0.05, 0.045, 0.045)
	_pistolet()
	_hache()


# =====================================================================
#  Pistolet (genre semi-automatique de service)
# =====================================================================

static func _pistolet() -> void:
	var acier := _st()
	var poly := _st()
	var mire := _st()
	# Carcasse (sous la culasse) et rail avant.
	_boite(acier, Vector3(0, -0.006, -0.08), Vector3(0.028, 0.024, 0.25))
	_boite(acier, Vector3(0, -0.02, -0.17), Vector3(0.024, 0.012, 0.07))
	# Canon : dépasse un peu de la culasse, avec son trou noir.
	_cylindre(acier, Vector3(0, 0.025, -0.255), Vector3(0, 0, 1), 0.0095, 0.0095, 0.03, 12)
	_disque(mire, Vector3(0, 0.025, -0.2555), Vector3(0, 0, -1), 0.0055, 10)
	# Pontet : un anneau en 7 morceaux sous la carcasse.
	var c := Vector3(0, -0.018, -0.045)
	var prev := Vector3.ZERO
	for i in 8:
		var a := PI * float(i) / 7.0
		var p := c + Vector3(0, -sin(a) * 0.028, -cos(a) * 0.04)
		if i > 0:
			_barre(acier, prev, p, 0.022, 0.006)
		prev = p
	# Détente (courbe, en deux morceaux).
	_barre(acier, Vector3(0, -0.018, -0.035), Vector3(0, -0.038, -0.04), 0.008, 0.006)
	_barre(acier, Vector3(0, -0.038, -0.04), Vector3(0, -0.05, -0.032), 0.008, 0.006)
	# Crosse : profil incliné, extrudé sur 3,2 cm de large.
	var profil := PackedVector2Array([
		Vector2(0.01, -0.012), Vector2(0.075, -0.012), Vector2(0.088, -0.03),
		Vector2(0.11, -0.13), Vector2(0.102, -0.142), Vector2(0.06, -0.142),
		Vector2(0.044, -0.13), Vector2(0.02, -0.04)])
	_extruder(poly, profil, 0.016, 0.016)
	# Talon du chargeur, en acier.
	_boite(acier, Vector3(0, -0.146, 0.08), Vector3(0.034, 0.01, 0.052))
	# Chien (à l'arrière) et levier de sûreté.
	_barre(acier, Vector3(0, 0.02, 0.07), Vector3(0, 0.038, 0.083), 0.012, 0.009)
	_boite(acier, Vector3(0.016, 0.005, 0.045), Vector3(0.006, 0.008, 0.02))
	# Arrêtoir de culasse sur le côté.
	_boite(acier, Vector3(0.0155, 0.0, -0.03), Vector3(0.005, 0.006, 0.035))
	pistolet = _assembler([acier, poly, mire], [mat_acier, mat_poly, Kit.mat_sight])

	# Culasse : bloc principal, rainures de prise à l'arrière, fenêtre
	# d'éjection, mires (avant : un point ; arrière : deux points).
	var cu := _st()
	var mc := _st()
	_boite(cu, Vector3(0, 0.03, -0.095), Vector3(0.03, 0.04, 0.31))
	_boite(cu, Vector3(0, 0.048, -0.095), Vector3(0.024, 0.006, 0.31))     # dessus arrondi
	for i in 7:
		var z := 0.022 + i * 0.0065
		_boite(mc, Vector3(0, 0.03, z), Vector3(0.0315, 0.034, 0.0022))
	_boite(mc, Vector3(0.0135, 0.036, -0.06), Vector3(0.0045, 0.016, 0.045))  # fenêtre d'éjection
	_boite(cu, Vector3(0, 0.056, -0.24), Vector3(0.005, 0.01, 0.01))          # mire avant
	_boite(cu, Vector3(-0.009, 0.056, 0.045), Vector3(0.008, 0.01, 0.012))    # mire arrière
	_boite(cu, Vector3(0.009, 0.056, 0.045), Vector3(0.008, 0.01, 0.012))
	var pts := _st()
	_boite(pts, Vector3(0, 0.0615, -0.2445), Vector3(0.004, 0.004, 0.002))
	_boite(pts, Vector3(-0.009, 0.0615, 0.0385), Vector3(0.004, 0.004, 0.002))
	_boite(pts, Vector3(0.009, 0.0615, 0.0385), Vector3(0.004, 0.004, 0.002))
	culasse = _assembler([cu, mc, pts], [mat_acier, mat_poly, Kit.mat_sight])


# =====================================================================
#  Hache (manche en bois, poignée en cuir, fer à barbe)
# =====================================================================

static func _hache() -> void:
	var bois := _st()
	var cuir := _st()
	var fer := _st()
	# Manche : de la main (z = 0,05) jusqu'au fer (z = -0,53), un peu plus
	# épais en haut.
	_cylindre(bois, Vector3(0, 0, 0.06), Vector3(0, 0, -1), 0.016, 0.019, 0.6, 10)
	_disque(bois, Vector3(0, 0, 0.06), Vector3(0, 0, 1), 0.016, 10)
	# Poignée en cuir enroulé (5 bandes) et pommeau.
	for i in 5:
		_cylindre(cuir, Vector3(0, 0, 0.04 - i * 0.032), Vector3(0, 0, -1), 0.0185, 0.0185, 0.026, 10)
	_cylindre(fer, Vector3(0, 0, 0.075), Vector3(0, 0, -1), 0.021, 0.021, 0.018, 10)
	# Fer : profil « à barbe » dans le plan (z vers l'avant, y), le tranchant
	# en bas (sens du coup). Plus mince vers le tranchant.
	var profil := PackedVector2Array([
		Vector2(-0.43, 0.03), Vector2(-0.51, 0.03), Vector2(-0.51, -0.02),
		Vector2(-0.55, -0.09), Vector2(-0.6, -0.16), Vector2(-0.605, -0.195),
		Vector2(-0.575, -0.228), Vector2(-0.525, -0.246), Vector2(-0.46, -0.25),
		Vector2(-0.4, -0.24), Vector2(-0.385, -0.22), Vector2(-0.41, -0.17),
		Vector2(-0.43, -0.1)])
	_extruder_coin(fer, profil, -0.25, 0.0025, 0.014)
	# Talon du fer (au-dessus du manche) et l'œil qui entoure le manche.
	_boite(fer, Vector3(0, 0.035, -0.47), Vector3(0.03, 0.025, 0.06))
	_cylindre(fer, Vector3(0, 0, -0.44), Vector3(0, 0, -1), 0.024, 0.024, 0.06, 10)
	hache = _assembler([bois, cuir, fer], [mat_bois, mat_cuir, mat_lame])


# =====================================================================
#  Outils de construction (normales nettes, UV planes)
# =====================================================================

static func _st() -> SurfaceTool:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	return st


static func _assembler(parts: Array, mats: Array) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	for i in parts.size():
		var st: SurfaceTool = parts[i]
		st.generate_tangents()
		st.commit(mesh)
		mesh.surface_set_material(mesh.get_surface_count() - 1, mats[i])
	return mesh


static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, n: Vector3) -> void:
	for p: Vector3 in [a, b, c]:
		st.set_normal(n)
		st.set_uv(Vector2(p.z + p.x, p.y) * 4.0)
		st.add_vertex(p)


static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	var n := (b - a).cross(c - a).normalized()
	_tri(st, a, b, c, n)
	_tri(st, a, c, d, n)


## Boîte alignée, centre + taille.
static func _boite(st: SurfaceTool, c: Vector3, s: Vector3) -> void:
	var h := s * 0.5
	var p := [
		c + Vector3(-h.x, -h.y, -h.z), c + Vector3(h.x, -h.y, -h.z),
		c + Vector3(h.x, h.y, -h.z), c + Vector3(-h.x, h.y, -h.z),
		c + Vector3(-h.x, -h.y, h.z), c + Vector3(h.x, -h.y, h.z),
		c + Vector3(h.x, h.y, h.z), c + Vector3(-h.x, h.y, h.z)]
	_quad(st, p[0], p[3], p[2], p[1])  # avant (-z)
	_quad(st, p[4], p[5], p[6], p[7])  # arrière
	_quad(st, p[0], p[4], p[7], p[3])  # gauche
	_quad(st, p[1], p[2], p[6], p[5])  # droite
	_quad(st, p[3], p[7], p[6], p[2])  # dessus
	_quad(st, p[0], p[1], p[5], p[4])  # dessous


## Barre de section carrée entre deux points (dans le plan y-z).
static func _barre(st: SurfaceTool, a: Vector3, b: Vector3, larg: float, ep: float) -> void:
	var d := b - a
	var len := d.length()
	if len < 0.0001:
		return
	var ang := atan2(d.y, -d.z)
	var mid := (a + b) * 0.5
	var bs := Basis(Vector3.RIGHT, ang)
	var h := Vector3(larg, ep, len + ep * 0.5) * 0.5
	var p: Array[Vector3] = []
	for s: Vector3 in [Vector3(-1, -1, -1), Vector3(1, -1, -1), Vector3(1, 1, -1), Vector3(-1, 1, -1),
			Vector3(-1, -1, 1), Vector3(1, -1, 1), Vector3(1, 1, 1), Vector3(-1, 1, 1)]:
		p.append(mid + bs * (s * h))
	_quad(st, p[0], p[3], p[2], p[1])
	_quad(st, p[4], p[5], p[6], p[7])
	_quad(st, p[0], p[4], p[7], p[3])
	_quad(st, p[1], p[2], p[6], p[5])
	_quad(st, p[3], p[7], p[6], p[2])
	_quad(st, p[0], p[1], p[5], p[4])


## Cylindre (ou cône tronqué) de "base" vers "base + dir * long", normales lisses.
static func _cylindre(st: SurfaceTool, base: Vector3, dir: Vector3, r0: float, r1: float, long: float, seg: int) -> void:
	var u := dir.cross(Vector3.UP if absf(dir.y) < 0.9 else Vector3.RIGHT).normalized()
	var v := dir.cross(u).normalized()
	var top := base + dir * long
	for i in seg:
		var a0 := TAU * float(i) / seg
		var a1 := TAU * float(i + 1) / seg
		var n0 := u * cos(a0) + v * sin(a0)
		var n1 := u * cos(a1) + v * sin(a1)
		var p := [base + n0 * r0, base + n1 * r0, top + n1 * r1, top + n0 * r1]
		var ns := [n0, n1, n1, n0]
		for k: int in [0, 2, 1, 0, 3, 2]:
			st.set_normal(ns[k])
			st.set_uv(Vector2(float(i + (1 if k in [1, 2] else 0)) / seg, 0.0 if k < 2 else long * 4.0))
			st.add_vertex(p[k])


static func _disque(st: SurfaceTool, c: Vector3, n: Vector3, r: float, seg: int) -> void:
	var u := n.cross(Vector3.UP if absf(n.y) < 0.9 else Vector3.RIGHT).normalized()
	var v := n.cross(u).normalized()
	for i in seg:
		var a0 := TAU * float(i) / seg
		var a1 := TAU * float(i + 1) / seg
		_tri(st, c, c + (u * cos(a1) + v * sin(a1)) * r, c + (u * cos(a0) + v * sin(a0)) * r, n)


## Profil (x = z vers l'arrière, y = hauteur) extrudé sur la largeur (axe x).
static func _extruder(st: SurfaceTool, profil: PackedVector2Array, gauche: float, droite: float) -> void:
	var tris := Geometry2D.triangulate_polygon(profil)
	var P := func(q: Vector2, x: float) -> Vector3: return Vector3(x, q.y, q.x)
	for i in range(0, tris.size(), 3):
		var a := profil[tris[i]]
		var b := profil[tris[i + 1]]
		var c := profil[tris[i + 2]]
		_tri_auto(st, P.call(a, droite), P.call(b, droite), P.call(c, droite), Vector3.RIGHT)
		_tri_auto(st, P.call(a, -gauche), P.call(c, -gauche), P.call(b, -gauche), Vector3.LEFT)
	for i in profil.size():
		var a := profil[i]
		var b := profil[(i + 1) % profil.size()]
		_quad_auto(st, P.call(a, -gauche), P.call(b, -gauche), P.call(b, droite), P.call(a, droite))


## Comme _extruder, mais plus mince vers le bas (tranchant à y = bas).
static func _extruder_coin(st: SurfaceTool, profil: PackedVector2Array, bas: float, fin: float, epais: float) -> void:
	var w := func(q: Vector2) -> float: return lerpf(fin, epais, clampf((q.y - bas) / 0.1, 0.0, 1.0))
	var P := func(q: Vector2, s: float) -> Vector3: return Vector3(s * w.call(q), q.y, q.x)
	var tris := Geometry2D.triangulate_polygon(profil)
	for i in range(0, tris.size(), 3):
		var a := profil[tris[i]]
		var b := profil[tris[i + 1]]
		var c := profil[tris[i + 2]]
		_tri_auto(st, P.call(a, 1.0), P.call(b, 1.0), P.call(c, 1.0), Vector3.RIGHT)
		_tri_auto(st, P.call(a, -1.0), P.call(c, -1.0), P.call(b, -1.0), Vector3.LEFT)
	for i in profil.size():
		var a := profil[i]
		var b := profil[(i + 1) % profil.size()]
		_quad_auto(st, P.call(a, -1.0), P.call(b, -1.0), P.call(b, 1.0), P.call(a, 1.0))


## Triangle dont la normale est calculée, retourné s'il regarde du mauvais côté.
static func _tri_auto(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, want: Vector3) -> void:
	var n := (b - a).cross(c - a)
	if n.length() < 1e-10:
		return
	n = n.normalized()
	if n.dot(want) < 0.0:
		_tri(st, a, c, b, -n)
	else:
		_tri(st, a, b, c, n)


## Face de côté d'une extrusion : la normale doit pointer hors du profil.
static func _quad_auto(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	var n := (b - a).cross(c - a)
	if n.length() < 1e-10:
		n = (c - a).cross(d - a)
	_quad(st, a, b, c, d)


# =====================================================================
#  Textures fabriquées en code
# =====================================================================

static func _bruit(size: int, seed_value: int, lo: float, hi: float) -> ImageTexture:
	var n := FastNoiseLite.new()
	n.seed = seed_value
	n.frequency = 0.15
	var img := Image.create(size, size, true, Image.FORMAT_RGBA8)
	for y in size:
		for x in size:
			var v := lerpf(lo, hi, n.get_noise_2d(x, y) * 0.5 + 0.5)
			img.set_pixel(x, y, Color(v, v, v))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


static func _veines(w: int, h: int, seed_value: int) -> ImageTexture:
	var n := FastNoiseLite.new()
	n.seed = seed_value
	n.frequency = 0.08
	var img := Image.create(w, h, true, Image.FORMAT_RGBA8)
	for y in h:
		for x in w:
			var v := 0.75 + 0.25 * sin(x * 0.9 + n.get_noise_2d(x * 0.3, y) * 6.0)
			img.set_pixel(x, y, Color(v, v * 0.95, v * 0.9))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


## Fer de hache : acier gris, tranchant plus clair (affûté), taches de sang
## séché qui partent du tranchant.
static func _lame_tex(size: int, seed_value: int) -> ImageTexture:
	var n := FastNoiseLite.new()
	n.seed = seed_value
	n.frequency = 0.06
	var img := Image.create(size, size, true, Image.FORMAT_RGBA8)
	for y in size:
		for x in size:
			var g := 0.58 + 0.12 * n.get_noise_2d(x * 2.0, y * 2.0)
			var col := Color(g, g * 0.98, g * 0.96)
			var blood := n.get_noise_2d(x + 300.0, y * 0.6) + float(size - y) / size * 0.4 - 0.45
			if blood > 0.0:
				col = col.lerp(Color(0.22, 0.02, 0.015), clampf(blood * 3.0, 0.0, 0.75))
			img.set_pixel(x, y, col)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)
