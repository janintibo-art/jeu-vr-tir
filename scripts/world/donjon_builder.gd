class_name DonjonBuilder
## Calcul du plan d'une zone du donjon. Tourne dans un THREAD du processeur
## (WorkerThreadPool) : n'utilise que des nombres et des tableaux, ne touche
## jamais à la scène. Le thread principal n'a plus qu'à copier le résultat.
##
## Entrée (inp) : rectangle, hauteur, style, déco, portes, points à garder
## libres (portes, sortie, départ), graine du hasard.
## Sortie (data) :
##   surf_sol / surf_mur / surf_plafond  tableaux prêts pour ArrayMesh
##                                       (sommets, normales, tangentes, UV)
##   boxes      [[centre, taille], ...] boîtes de collision
##   pillars    tableau MultiMesh des piliers (+ pillars_count)
##   deco       tableau MultiMesh des objets (+ deco_count, deco_kind)
##   lamps      [{pos, energy, range, broken, seed, chain}, ...]
##   debris / stains  tableaux MultiMesh (+ _count)
##   spawns     places des zombies

const TILE := 2.5
const WALL_T := 0.2
const SUB := 4.0           # les grandes faces sont découpées en carrés de 4 m
const RUIN_T := 0.5        # épaisseur des murs en ruine (vers l'intérieur)
const GATE_H := 5.4        # hauteur des murs autour d'une porte, dehors (cache le battant levé)


static func plan(inp: Dictionary, data: Dictionary) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(inp["seed"])
	var x0: float = inp["x0"]
	var z0: float = inp["z0"]
	var x1: float = inp["x1"]
	var z1: float = inp["z1"]
	var h: float = inp["h"]
	var style: String = inp["style"]
	var keep: Array = inp["keep"]
	var boxes: Array = []
	var ruines := style == "ruines"     # dehors : pas de plafond, murs cassés
	data["extra"] = []                  # MultiMesh en plus : [nom, tableau, nombre]

	# ---------- Sol, plafond, murs ----------
	var sol := _new_surf()
	var plafond := _new_surf()
	var mur := _new_surf()
	_grid(sol, x0, z0, x1, z1, 0.0, Vector3.UP, 1.0)
	if not ruines:
		_grid(plafond, x0, z0, x1, z1, h, Vector3.DOWN, -1.0)
	var cx := (x0 + x1) * 0.5
	var cz := (z0 + z1) * 0.5
	boxes.append([Vector3(cx, -0.2, cz), Vector3(x1 - x0 + 0.4, 0.4, z1 - z0 + 0.4)])
	if not ruines:
		boxes.append([Vector3(cx, h + 0.2, cz), Vector3(x1 - x0 + 0.4, 0.4, z1 - z0 + 0.4)])

	# 4 côtés : [fixe, de, à, le long de x ?, normale vers l'intérieur]
	var sides := [
		[z0, x0, x1, true, Vector3(0, 0, 1)],
		[z1, x0, x1, true, Vector3(0, 0, -1)],
		[x0, z0, z1, false, Vector3(1, 0, 0)],
		[x1, z0, z1, false, Vector3(-1, 0, 0)],
	]
	var all_gaps := []
	for sd: Array in sides:
		var fixed: float = sd[0]
		var along_x: bool = sd[3]
		var n: Vector3 = sd[4]
		var gaps: Array[float] = []
		for dr: Dictionary in inp["doors"]:
			var p: Vector3 = dr["pos"]
			if dr["along_x"] == along_x and absf((p.z if along_x else p.x) - fixed) < 0.01:
				gaps.append(p.x if along_x else p.z)
		gaps.sort()
		all_gaps.append(gaps)
		var hw := DonjonPlan.DOOR_W * 0.5
		var s: float = sd[1]
		if ruines:
			for g in gaps:
				_ruin_wall(mur, boxes, rng, fixed, along_x, n, s, g - hw, gaps, h)
				_ruin_piece(mur, boxes, fixed, along_x, n, g - hw, g + hw, DonjonPlan.DOOR_H, GATE_H)
				s = g + hw
			_ruin_wall(mur, boxes, rng, fixed, along_x, n, s, sd[2], gaps, h)
			continue
		for g in gaps:
			_wall(mur, boxes, fixed, along_x, n, s, g - hw, 0.0, h)
			_wall(mur, boxes, fixed, along_x, n, g - hw, g + hw, DonjonPlan.DOOR_H, h)  # linteau
			s = g + hw
		_wall(mur, boxes, fixed, along_x, n, s, sd[2], 0.0, h)
	data["boxes"] = boxes
	data["surf_sol"] = _finish(sol)
	data["surf_mur"] = _finish(mur)
	data["surf_plafond"] = _finish(plafond)

	# ---------- Piliers ----------
	var pillars: Array[Transform3D] = []
	var pillar_pos: Array[Vector3] = []
	var w := x1 - x0
	var d := z1 - z0
	if style == "arene":
		var step := 6.0
		var px := x0 + 5.0
		while px <= x1 - 5.0:
			var pz := z0 + 5.0
			while pz <= z1 - 5.0:
				pillar_pos.append(Vector3(px, 0, pz))
				pz += step
			px += step
	elif (style == "salle" or ruines) and minf(w, d) >= 10.0:
		# Deux rangées le long du grand côté, à 2,5 m des murs.
		var long_x := w >= d
		var length := w if long_x else d
		var count := int(floor((length - 4.0) / 4.0)) + 1
		for i in count:
			var t := 2.0 + (length - 4.0) * (float(i) / maxf(1.0, count - 1))
			for off: float in [2.5, (d if long_x else w) - 2.5]:
				pillar_pos.append(Vector3(x0 + t, 0, z0 + off) if long_x else Vector3(x0 + off, 0, z0 + t))
	for p in pillar_pos:
		if _near_path(p, keep, 1.9):
			continue
		# Dehors : colonnes brisées à des hauteurs différentes.
		var ph := rng.randf_range(0.8, h) if ruines else h
		if ruines and rng.randf() < 0.2:
			continue                      # colonne tombée : il n'en reste rien
		pillars.append(Transform3D(Basis.from_scale(Vector3(1, ph, 1)), p + Vector3(0, ph * 0.5, 0)))
		boxes.append([p + Vector3(0, ph * 0.5, 0), Vector3(0.6, ph, 0.6)])
	data["ruines"] = ruines
	data["pillars"] = _pack(pillars)
	data["pillars_count"] = pillars.size()
	var obstacles: Array[Vector3] = []
	for t in pillars:
		obstacles.append(t.origin)

	# ---------- Objets le long des murs ----------
	var deco: Array[Transform3D] = []
	var kind: String = inp["deco"]
	var area := w * d
	if kind == "caisses" or kind == "cercueils":
		var tries := int(clampf(area / 12.0, 3.0, 14.0))
		for i in tries:
			var side := rng.randi_range(0, 3)
			var along_x := side < 2
			var gap := 0.75 if kind == "caisses" else 0.9
			var p := Vector3()
			if along_x:
				p = Vector3(rng.randf_range(x0 + 1.0, x1 - 1.0), 0, (z0 + gap) if side == 0 else (z1 - gap))
			else:
				p = Vector3((x0 + gap) if side == 2 else (x1 - gap), 0, rng.randf_range(z0 + 1.0, z1 - 1.0))
			if _near_path(p, keep, 1.6) or _near_any(p, obstacles, 1.3):
				continue
			var size := Vector3()
			var b := Basis()
			if kind == "caisses":
				var k := rng.randf_range(0.6, 1.1)
				b = Basis(Vector3.UP, rng.randf_range(-0.3, 0.3)).scaled(Vector3(k, k, k))
				size = Vector3(k, k, k)
			else:
				# Cercueil couché le long du mur.
				if along_x:
					b = Basis(Vector3.UP, PI * 0.5)
					size = Vector3(2.1, 0.6, 0.8)
				else:
					size = Vector3(0.8, 0.6, 2.1)
			deco.append(Transform3D(b, p + Vector3(0, size.y * 0.5, 0)))
			boxes.append([p + Vector3(0, size.y * 0.5, 0), size])
			obstacles.append(p)
			# Parfois une caisse sur une autre.
			if kind == "caisses" and rng.randf() < 0.3:
				var k2 := size.y * 0.7
				deco.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(k2, k2, k2)), p + Vector3(0, size.y + k2 * 0.5, 0)))
	elif kind == "blocs":
		# Blocs de pierre tombés des murs, un peu partout.
		for i in int(clampf(area / 22.0, 3.0, 16.0)):
			var p := Vector3(rng.randf_range(x0 + 1.4, x1 - 1.4), 0, rng.randf_range(z0 + 1.4, z1 - 1.4))
			if _near_path(p, keep, 1.8) or _near_any(p, obstacles, 1.6):
				continue
			var k := rng.randf_range(0.5, 1.1)
			var size := Vector3(k * rng.randf_range(1.0, 1.9), k * rng.randf_range(0.5, 0.8), k)
			var b := Basis(Vector3.UP, rng.randf_range(-0.2, 0.2)).scaled(size)
			deco.append(Transform3D(b, p + Vector3(0, size.y * 0.45, 0)))
			boxes.append([p + Vector3(0, size.y * 0.45, 0), size])
			obstacles.append(p)
	elif kind == "tombes":
		_graves(data, deco, rng, x0, z0, x1, z1, keep, obstacles, boxes)
	elif kind == "maisons":
		_houses(deco, rng, x0, z0, x1, z1, keep, obstacles, boxes)
	elif Asile.KINDS.has(kind) or Labo.KINDS.has(kind):
		_furniture(kind, deco, rng, x0, z0, x1, z1, keep, obstacles, boxes)
	elif kind == "chaines":
		# Chaînes qui pendent du plafond (pas de collision : on passe au travers).
		for i in int(clampf(area / 10.0, 6.0, 40.0)):
			var ln := rng.randf_range(1.0, minf(3.0, h - 2.2))
			var p := Vector3(rng.randf_range(x0 + 0.6, x1 - 0.6), h - ln * 0.5, rng.randf_range(z0 + 0.6, z1 - 0.6))
			deco.append(Transform3D(Basis.from_scale(Vector3(1, ln, 1)), p))
	data["deco_kind"] = kind
	data["deco"] = _pack(deco)
	data["deco_count"] = deco.size()

	# ---------- Lampes ----------
	var lamps: Array = []
	var lamp_y := minf(h - 0.4, 4.2)
	var spots: Array[Vector3] = []
	if ruines:
		pass                              # dehors : la lumière vient du ciel
	elif style == "couloir":
		var long_x := w > d
		var length := w if long_x else d
		var count := maxi(1, int(round(length / 8.0)))
		for i in count:
			var t := length * (float(i) + 0.5) / count
			spots.append(Vector3(x0 + t, lamp_y, cz) if long_x else Vector3(cx, lamp_y, z0 + t))
	else:
		var count := clampi(int(round(area / 60.0)), 1, 4)
		var long_x := w >= d
		if count == 4:
			for fx: float in [0.25, 0.75]:
				for fz: float in [0.25, 0.75]:
					spots.append(Vector3(x0 + w * fx, lamp_y, z0 + d * fz))
		else:
			for i in count:
				var f := (float(i) + 0.5) / count
				spots.append(Vector3(x0 + w * f, lamp_y, cz) if long_x else Vector3(cx, lamp_y, z0 + d * f))
	var big := style != "couloir"
	for s in spots:
		lamps.append({
			"pos": s,
			"energy": 2.2 if style == "arene" else (1.7 if big else 1.4),
			"range": 16.0 if style == "arene" else (clampf(sqrt(area / spots.size()) * 1.15, 8.0, 13.0) if big else 8.0),
			"broken": rng.randf() < float(inp.get("pannes", 0.35)),
			"seed": rng.randf() * 100.0,
			"chain": maxf(0.0, h - 0.4 - s.y - 0.35),
		})
	data["lamps"] = lamps

	# ---------- Débris et sang ----------
	var debris: Array[Transform3D] = []
	for i in int(clampf(area * 0.25, 12.0, 70.0)):
		var bs := Basis.from_euler(Vector3(rng.randf() * 0.4, rng.randf() * TAU, rng.randf() * 0.4))
		var k := rng.randf_range(0.4, 1.4)
		var side := rng.randi_range(0, 3)
		var inset := absf(rng.randfn(0.0, 0.6)) + 0.3 + (RUIN_T if ruines else 0.0)
		var p := Vector3()
		match side:
			0: p = Vector3(rng.randf_range(x0 + 0.3, x1 - 0.3), 0, z0 + inset)
			1: p = Vector3(rng.randf_range(x0 + 0.3, x1 - 0.3), 0, z1 - inset)
			2: p = Vector3(x0 + inset, 0, rng.randf_range(z0 + 0.3, z1 - 0.3))
			_: p = Vector3(x1 - inset, 0, rng.randf_range(z0 + 0.3, z1 - 0.3))
		if _near_path(p, keep, 0.9):
			continue
		p.y = 0.1 * k
		debris.append(Transform3D(bs.scaled(Vector3(k, k, k)), p))
	data["debris"] = _pack(debris)
	data["debris_count"] = debris.size()

	var stains: Array[Transform3D] = []
	for i in int(clampf(area / 12.0, 3.0, 14.0)):
		var k := rng.randf_range(0.5, 2.0)
		var b := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(k, 1, k * rng.randf_range(0.6, 2.5)))
		stains.append(Transform3D(b, Vector3(rng.randf_range(x0 + 0.5, x1 - 0.5), 0.011, rng.randf_range(z0 + 0.5, z1 - 0.5))))
	for i in rng.randi_range(1, 4):
		# Traînées de sang sur les murs (pas devant une porte).
		var si := rng.randi_range(0, 3)
		var sd: Array = sides[si]
		var along: float = rng.randf_range(float(sd[1]) + 0.8, float(sd[2]) - 0.8)
		var blocked := false
		for g: float in all_gaps[si]:
			if absf(along - g) < DonjonPlan.DOOR_W * 0.5 + 0.9:
				blocked = true
		if blocked:
			continue
		var n: Vector3 = sd[4]
		var k := rng.randf_range(0.6, 1.5)
		var p := _side_point(sd[0], sd[3], along, rng.randf_range(0.4, 2.2)) + n * (0.011 + (RUIN_T if ruines else 0.0))
		# Le quad de tache regarde vers +Y : on le tourne vers l'intérieur de la salle.
		var b := Basis(Quaternion(Vector3.UP, n)).scaled(Vector3(k, 1, k * 0.6))
		stains.append(Transform3D(b, p))
	data["stains"] = _pack(stains)
	data["stains_count"] = stains.size()

	# ---------- Verdure (dehors) ----------
	if ruines:
		_nature(data, rng, x0, z0, x1, z1, keep, obstacles, boxes, sides, all_gaps)

	# ---------- Places des zombies ----------
	var spawns: Array[Vector3] = []
	var tries := 0
	while spawns.size() < int(inp["max"]) and tries < 200:
		tries += 1
		var p := Vector3(rng.randf_range(x0 + 1.0, x1 - 1.0), 0.05, rng.randf_range(z0 + 1.0, z1 - 1.0))
		var ok := not _near_any(p, obstacles, 1.1) and not _near_any(p, spawns, 1.0)
		for kp: Vector3 in keep:
			if Vector2(p.x - kp.x, p.z - kp.z).length() < 3.0:
				ok = false
		if ok:
			spawns.append(p)
	data["spawns"] = spawns
	if inp.has("exit"):
		data["exit"] = inp["exit"]


# ---------- Dehors : verdure et murs en ruine ----------

## Arbres (tronc + 3 boules de feuillage), buissons, touffes d'herbe et
## lierre sur les murs. Tout part en MultiMesh ; seuls les troncs bloquent.
static func _nature(data: Dictionary, rng: RandomNumberGenerator, x0: float, z0: float, x1: float, z1: float,
		keep: Array, obstacles: Array[Vector3], boxes: Array, sides: Array, all_gaps: Array) -> void:
	var area := (x1 - x0) * (z1 - z0)
	var trunks: Array[Transform3D] = []
	var crowns: Array[Transform3D] = []
	var want := clampi(int(area / 70.0), 1, 6)
	var tries := 0
	while trunks.size() < want and tries < 60:
		tries += 1
		var p := Vector3(rng.randf_range(x0 + 2.0, x1 - 2.0), 0, rng.randf_range(z0 + 2.0, z1 - 2.0))
		if _near_path(p, keep, 2.6) or _near_any(p, obstacles, 2.6):
			continue
		var ht := rng.randf_range(3.5, 6.0)
		var k := rng.randf_range(0.9, 1.4)
		var tilt := Basis.from_euler(Vector3(rng.randf_range(-0.08, 0.08), rng.randf() * TAU, rng.randf_range(-0.08, 0.08)))
		trunks.append(Transform3D(tilt.scaled(Vector3(k, ht, k)), p + Vector3(0, ht * 0.5, 0)))
		boxes.append([p + Vector3(0, ht * 0.5, 0), Vector3(0.4 * k, ht, 0.4 * k)])
		obstacles.append(p)
		for c in 3:
			var r := rng.randf_range(1.1, 1.9)
			var cp := p + Vector3(rng.randf_range(-0.9, 0.9), ht + rng.randf_range(-0.4, 0.5), rng.randf_range(-0.9, 0.9))
			crowns.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(r, r * 0.75, r)), cp))
	data["trunks"] = _pack(trunks)
	data["trunks_count"] = trunks.size()
	data["crowns"] = _pack(crowns)
	data["crowns_count"] = crowns.size()

	# Buissons : surtout au pied des murs et autour des arbres.
	var bushes: Array[Transform3D] = []
	for i in int(clampf(area / 14.0, 4.0, 30.0)):
		var p := Vector3()
		if i % 3 == 0 and not trunks.is_empty():
			var t: Vector3 = trunks[rng.randi_range(0, trunks.size() - 1)].origin
			p = Vector3(t.x + rng.randf_range(-1.5, 1.5), 0, t.z + rng.randf_range(-1.5, 1.5))
		else:
			var inset := RUIN_T + rng.randf_range(0.4, 1.6)
			match rng.randi_range(0, 3):
				0: p = Vector3(rng.randf_range(x0 + 0.5, x1 - 0.5), 0, z0 + inset)
				1: p = Vector3(rng.randf_range(x0 + 0.5, x1 - 0.5), 0, z1 - inset)
				2: p = Vector3(x0 + inset, 0, rng.randf_range(z0 + 0.5, z1 - 0.5))
				_: p = Vector3(x1 - inset, 0, rng.randf_range(z0 + 0.5, z1 - 0.5))
		if _near_path(p, keep, 1.3):
			continue
		var k := rng.randf_range(0.45, 1.0)
		bushes.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(k * 1.2, k * 0.8, k)), p + Vector3(0, k * 0.35, 0)))
	data["bushes"] = _pack(bushes)
	data["bushes_count"] = bushes.size()

	# Herbe haute : des centaines de touffes, en un seul appel de dessin.
	var grass: Array[Transform3D] = []
	for i in int(clampf(area * 0.7, 60.0, 450.0)):
		var p := Vector3(rng.randf_range(x0 + 0.6, x1 - 0.6), 0, rng.randf_range(z0 + 0.6, z1 - 0.6))
		if _near_any(p, obstacles, 0.45) or (_near_path(p, keep, 0.5) and rng.randf() < 0.85):
			continue                      # le chemin est piétiné : presque pas d'herbe
		var k := rng.randf_range(0.6, 1.4)
		grass.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(k, k * rng.randf_range(0.8, 1.3), k)), p))
	data["grass"] = _pack(grass)
	data["grass_count"] = grass.size()

	# Chemin de terre entre les portes (et vers la sortie).
	var dirt: Array[Transform3D] = []
	for i in keep.size():
		for j in range(i + 1, keep.size()):
			var a: Vector3 = keep[i]
			var b: Vector3 = keep[j]
			var steps := int(a.distance_to(b) / 1.3)
			for st in steps:
				var p := a.lerp(b, (float(st) + 0.5) / steps)
				p += Vector3(rng.randf_range(-0.3, 0.3), 0, rng.randf_range(-0.3, 0.3))
				if p.x < x0 + 0.6 or p.x > x1 - 0.6 or p.z < z0 + 0.6 or p.z > z1 - 0.6:
					continue
				var k := rng.randf_range(1.2, 1.9)
				p.y = 0.008 + 0.001 * (st % 4)
				dirt.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(k, 1, k * rng.randf_range(0.7, 1.2))), p))
	data["dirt"] = _pack(dirt)
	data["dirt_count"] = dirt.size()

	# Lierre sur les murs (pas devant une porte).
	var ivy: Array[Transform3D] = []
	for i in rng.randi_range(4, 9):
		var si := rng.randi_range(0, 3)
		var sd: Array = sides[si]
		var along: float = rng.randf_range(float(sd[1]) + 1.0, float(sd[2]) - 1.0)
		var blocked := false
		for g: float in all_gaps[si]:
			if absf(along - g) < DonjonPlan.DOOR_W * 0.5 + 1.2:
				blocked = true
		if blocked:
			continue
		var n: Vector3 = sd[4]
		var k := rng.randf_range(1.1, 1.8)
		var p := _side_point(sd[0], sd[3], along, rng.randf_range(0.7, 2.4 - k * 0.5)) + n * (RUIN_T + 0.02)
		var b := Basis(Quaternion(Vector3.UP, n)).scaled(Vector3(k * rng.randf_range(1.0, 1.6), 1, k))
		ivy.append(Transform3D(b, p))
	data["ivy"] = _pack(ivy)
	data["ivy_count"] = ivy.size()


## Cimetière : rangées de tombes (stèle, parfois une croix, un tertre de
## terre), penchées au hasard. Les stèles vont dans "deco", croix et tertres
## dans "extra" (un MultiMesh chacun).
static func _graves(data: Dictionary, deco: Array[Transform3D], rng: RandomNumberGenerator, x0: float, z0: float,
		x1: float, z1: float, keep: Array, obstacles: Array[Vector3], boxes: Array) -> void:
	var crosses: Array[Transform3D] = []
	var mounds: Array[Transform3D] = []
	var z := z0 + 2.5
	while z < z1 - 2.0:
		var x := x0 + 2.0 + rng.randf_range(0.0, 1.0)
		while x < x1 - 1.5:
			var p := Vector3(x + rng.randf_range(-0.3, 0.3), 0, z + rng.randf_range(-0.3, 0.3))
			x += rng.randf_range(2.0, 3.2)
			if _near_path(p, keep, 1.6) or _near_any(p, obstacles, 1.4) or rng.randf() < 0.15:
				continue
			var lean := Basis.from_euler(Vector3(rng.randf_range(-0.25, 0.25), rng.randf_range(-0.2, 0.2), rng.randf_range(-0.15, 0.15)))
			# La stèle regarde vers +z, le tertre de terre est couché devant elle.
			mounds.append(Transform3D(Basis(Vector3.UP, rng.randf_range(-0.1, 0.1)).scaled(Vector3(0.7, 0.2, 1.4)), p + Vector3(0, 0.03, 1.0)))
			if rng.randf() < 0.35:
				crosses.append(Transform3D(lean, p))
			else:
				var hh := rng.randf_range(0.7, 1.2)
				deco.append(Transform3D(lean.scaled(Vector3(0.7, hh, 0.16)), p + Vector3(0, hh * 0.45, 0)))
			boxes.append([p + Vector3(0, 0.5, 0), Vector3(0.7, 1.0, 0.25)])
			obstacles.append(p)
		z += rng.randf_range(3.6, 4.4)
	(data["extra"] as Array).append(["croix", _pack(crosses), crosses.size()])
	(data["extra"] as Array).append(["tertre", _pack(mounds), mounds.size()])


## Village : quelques maisons sans toit (4 murs cassés, une porte, parfois
## une fenêtre), loin du chemin. Les murs sont des blocs dans "deco".
static func _houses(deco: Array[Transform3D], rng: RandomNumberGenerator, x0: float, z0: float, x1: float, z1: float,
		keep: Array, obstacles: Array[Vector3], boxes: Array) -> void:
	var placed: Array[Rect2] = []
	var tries := 0
	while placed.size() < 6 and tries < 80:
		tries += 1
		var w := rng.randf_range(4.0, 6.0)
		var d := rng.randf_range(3.5, 5.0)
		var rect := Rect2(rng.randf_range(x0 + 1.2, x1 - 1.2 - w), rng.randf_range(z0 + 1.2, z1 - 1.2 - d), w, d)
		var ok := true
		for other in placed:
			if other.grow(1.8).intersects(rect):
				ok = false
		# Aucun bout du mur près du chemin.
		var samples: Array[Vector3] = []
		var t := 0.0
		var per := 2.0 * (w + d)
		while t < per:
			var q := Vector2()
			if t < w: q = rect.position + Vector2(t, 0)
			elif t < w + d: q = rect.position + Vector2(w, t - w)
			elif t < 2.0 * w + d: q = rect.position + Vector2(w - (t - w - d), d)
			else: q = rect.position + Vector2(0, d - (t - 2.0 * w - d))
			samples.append(Vector3(q.x, 0, q.y))
			t += 0.8
		for sp in samples:
			if _near_path(sp, keep, 2.2) or _near_any(sp, obstacles, 1.0):
				ok = false
				break
		if not ok:
			continue
		placed.append(rect)
		obstacles.append_array(samples)
		# 4 murs ; la porte est sur un côté au hasard.
		var door_side := rng.randi_range(0, 3)
		var wt := 0.35
		var segs := [
			[rect.position, rect.position + Vector2(w, 0)],
			[rect.position + Vector2(w, 0), rect.end],
			[rect.end, rect.position + Vector2(0, d)],
			[rect.position + Vector2(0, d), rect.position],
		]
		for si in 4:
			var a: Vector2 = segs[si][0]
			var b: Vector2 = segs[si][1]
			var length := a.distance_to(b)
			var dir := (b - a) / length
			var gap_at := length * 0.5 if si == door_side else -10.0
			var u := 0.0
			while u < length - 0.01:
				var e := minf(length, u + rng.randf_range(0.8, 1.8))
				if length - e < 0.4:
					e = length
				# Pas de mur devant la porte (1,2 m de large).
				if e > gap_at - 0.6 and u < gap_at + 0.6:
					if u < gap_at - 0.6:
						e = gap_at - 0.6
					else:
						u = gap_at + 0.6
						continue
				var top := rng.randf_range(1.2, 3.6) if rng.randf() < 0.8 else rng.randf_range(0.4, 1.0)
				var mid := a + dir * (u + e) * 0.5
				var along := e - u
				var size := Vector3(along if absf(dir.x) > 0.5 else wt, top, wt if absf(dir.x) > 0.5 else along)
				var c := Vector3(mid.x, top * 0.5, mid.y)
				deco.append(Transform3D(Basis.from_scale(size), c))
				boxes.append([c, size])
				u = e


## L'asile : lits et baignoires le long des murs, tables du réfectoire en
## rangées, fauteuils roulants et brancards abandonnés n'importe où (parfois
## renversés). Les meubles ont leur origine au sol ; leur long côté suit z.
static func _furniture(kind: String, deco: Array[Transform3D], rng: RandomNumberGenerator, x0: float, z0: float,
		x1: float, z1: float, keep: Array, obstacles: Array[Vector3], boxes: Array) -> void:
	var size: Vector3 = Asile.SIZES[kind] if Asile.SIZES.has(kind) else Labo.SIZES[kind]
	var spots: Array = []          # [position, axe du long côté]
	# Pas entre deux meubles posés contre le mur.
	var wall_step := {"lits": 1.5, "baignoires": 2.4, "serveurs": 0.68, "cages": 1.4}
	if wall_step.has(kind):
		var step: float = wall_step[kind]
		var out := size.z * 0.5 + 0.05 if kind == "lits" else size.x * 0.5 + 0.1
		for sd: Array in [[Vector3(0, 0, z0), Vector3(0, 0, 1), true], [Vector3(0, 0, z1), Vector3(0, 0, -1), true],
				[Vector3(x0, 0, 0), Vector3(1, 0, 0), false], [Vector3(x1, 0, 0), Vector3(-1, 0, 0), false]]:
			var n: Vector3 = sd[1]
			var a: float = (x0 if sd[2] else z0) + 1.0
			var b: float = (x1 if sd[2] else z1) - 1.0
			var t := a + rng.randf_range(0.0, step * 0.5)
			while t <= b:
				var base: Vector3 = sd[0]
				var p := Vector3(t, 0, base.z) if sd[2] else Vector3(base.x, 0, t)
				p += n * out
				# Lit : la tête contre le mur. Les autres : couchés le long du mur,
				# leur face avant (+x) tournée vers la salle.
				var axis := n if kind == "lits" else n.cross(Vector3.UP)
				spots.append([p, axis])
				t += step
	elif kind == "tables" or kind == "paillasses" or kind == "cuves":
		# En rangées au milieu de la salle.
		var g: Vector2 = {"tables": Vector2(2.2, 3.0), "paillasses": Vector2(2.6, 3.4), "cuves": Vector2(3.2, 3.2)}[kind]
		var px := x0 + 2.0
		while px <= x1 - 2.0:
			var pz := z0 + 2.6
			while pz <= z1 - 2.4:
				spots.append([Vector3(px, 0, pz), Vector3(0, 0, 1)])
				pz += g.y
			px += g.x
	else:
		for i in int(clampf((x1 - x0) * (z1 - z0) / 16.0, 2.0, 9.0)):
			var p := Vector3(rng.randf_range(x0 + 1.0, x1 - 1.0), 0, rng.randf_range(z0 + 1.0, z1 - 1.0))
			var ang := rng.randf() * TAU
			spots.append([p, Vector3(sin(ang), 0, cos(ang))])
	for sp: Array in spots:
		var p: Vector3 = sp[0]
		var clear := 1.5 if kind == "tables" else 1.2
		if rng.randf() < 0.12 or _near_path(p, keep, clear) or _near_any(p, obstacles, 1.2):
			continue
		var axis: Vector3 = sp[1]
		var b := Basis.looking_at(-axis, Vector3.UP).rotated(Vector3.UP, rng.randf_range(-0.1, 0.1))
		var tipped := kind == "fauteuils" and rng.randf() < 0.3
		if tipped:
			b = b.rotated(axis.cross(Vector3.UP).normalized(), 1.45)
			p.y = 0.33
		deco.append(Transform3D(b, p))
		var along_z := absf(axis.z) >= absf(axis.x)
		var bs := Vector3(size.x, size.y, size.z) if along_z else Vector3(size.z, size.y, size.x)
		if tipped:
			bs = Vector3(0.8, 0.6, 0.8)
		boxes.append([Vector3(p.x, bs.y * 0.5, p.z), bs])
		obstacles.append(p)


## Un côté de mur en ruine, de "a" à "b" : des morceaux de 0,7 à 2 m, chacun
## d'une hauteur différente (bord du haut cassé). Autour des portes, le mur
## monte jusqu'à GATE_H pour cacher le battant levé.
static func _ruin_wall(s: Surf, boxes: Array, rng: RandomNumberGenerator, fixed: float, along_x: bool, n: Vector3,
		a: float, b: float, gaps: Array[float], h: float) -> void:
	var hw := DonjonPlan.DOOR_W * 0.5
	var x := a
	while x < b - 0.01:
		var e := minf(b, x + rng.randf_range(0.7, 2.0))
		if b - e < 0.5:
			e = b
		var top := lerpf(2.6, h, pow(rng.randf(), 0.7))
		for g in gaps:
			if e > g - hw - 1.2 and x < g + hw + 1.2:
				top = maxf(top, GATE_H + rng.randf_range(0.0, 0.5))
		_ruin_piece(s, boxes, fixed, along_x, n, x, e, 0.0, top)
		x = e


## Un bloc de mur plein : de "a" à "b" le long du côté, de y0 à y1, épais de
## RUIN_T vers l'intérieur. 5 faces (pas le dessous) + sa collision.
static func _ruin_piece(s: Surf, boxes: Array, fixed: float, along_x: bool, n: Vector3,
		a: float, b: float, y0: float, y1: float) -> void:
	if b - a < 0.01 or y1 - y0 < 0.01:
		return
	var inner := fixed + (n.z if along_x else n.x) * RUIN_T
	var c0 := minf(fixed, inner)
	var c1 := maxf(fixed, inner)
	var lo := Vector3(a, y0, c0) if along_x else Vector3(c0, y0, a)
	var hi := Vector3(b, y1, c1) if along_x else Vector3(c1, y1, b)
	_box_faces(s, lo, hi)
	boxes.append([(lo + hi) * 0.5, hi - lo])


static func _box_faces(s: Surf, lo: Vector3, hi: Vector3) -> void:
	var faces := [
		[Vector3.UP, [Vector3(lo.x, hi.y, lo.z), Vector3(hi.x, hi.y, lo.z), Vector3(hi.x, hi.y, hi.z), Vector3(lo.x, hi.y, hi.z)]],
		[Vector3.LEFT, [Vector3(lo.x, lo.y, lo.z), Vector3(lo.x, lo.y, hi.z), Vector3(lo.x, hi.y, hi.z), Vector3(lo.x, hi.y, lo.z)]],
		[Vector3.RIGHT, [Vector3(hi.x, lo.y, lo.z), Vector3(hi.x, lo.y, hi.z), Vector3(hi.x, hi.y, hi.z), Vector3(hi.x, hi.y, lo.z)]],
		[Vector3.FORWARD, [Vector3(lo.x, lo.y, lo.z), Vector3(hi.x, lo.y, lo.z), Vector3(hi.x, hi.y, lo.z), Vector3(lo.x, hi.y, lo.z)]],
		[Vector3.BACK, [Vector3(lo.x, lo.y, hi.z), Vector3(hi.x, lo.y, hi.z), Vector3(hi.x, hi.y, hi.z), Vector3(lo.x, hi.y, hi.z)]],
	]
	for f: Array in faces:
		var n: Vector3 = f[0]
		var c: Array[Vector3] = []
		c.assign(f[1])
		var t := Vector3.RIGHT if n == Vector3.UP else Vector3.UP.cross(n)
		var uv: Array[Vector2] = []
		for p in c:
			uv.append((Vector2(p.x, p.z) if n == Vector3.UP else Vector2(p.dot(t), -p.y)) / TILE)
		_quad(s, c, n, t, 1.0, uv)


# ---------- Outils de géométrie ----------

## Une surface en construction (les tableaux sont modifiés sur place).
class Surf:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var t := PackedFloat32Array()
	var uv := PackedVector2Array()
	var i := PackedInt32Array()


static func _new_surf() -> Surf:
	return Surf.new()


## Ajoute un rectangle (4 coins dans l'ordre du tour). UV en mètres / TILE.
## Godot dessine les faces dont les sommets tournent dans le sens des
## aiguilles d'une montre vues de face : on vérifie avec la normale.
static func _quad(s: Surf, c: Array[Vector3], n: Vector3, t: Vector3, w: float, uvs: Array[Vector2]) -> void:
	var base := s.v.size()
	for k in 4:
		s.v.append(c[k])
		s.n.append(n)
		s.t.append(t.x)
		s.t.append(t.y)
		s.t.append(t.z)
		s.t.append(w)
		s.uv.append(uvs[k])
	if (c[1] - c[0]).cross(c[2] - c[0]).dot(n) > 0.0:
		s.i.append_array(PackedInt32Array([base, base + 2, base + 1, base, base + 3, base + 2]))
	else:
		s.i.append_array(PackedInt32Array([base, base + 1, base + 2, base, base + 2, base + 3]))


## Sol (n = haut) ou plafond (n = bas), découpé en carrés de SUB mètres.
static func _grid(s: Surf, x0: float, z0: float, x1: float, z1: float, y: float, n: Vector3, w: float) -> void:
	var nx := maxi(1, int(ceil((x1 - x0) / SUB)))
	var nz := maxi(1, int(ceil((z1 - z0) / SUB)))
	for i in nx:
		for j in nz:
			var ax := lerpf(x0, x1, float(i) / nx)
			var bx := lerpf(x0, x1, float(i + 1) / nx)
			var az := lerpf(z0, z1, float(j) / nz)
			var bz := lerpf(z0, z1, float(j + 1) / nz)
			var c: Array[Vector3] = [Vector3(ax, y, az), Vector3(bx, y, az), Vector3(bx, y, bz), Vector3(ax, y, bz)]
			var uv: Array[Vector2] = []
			for p in c:
				uv.append(Vector2(p.x, p.z) / TILE)
			_quad(s, c, n, Vector3.RIGHT, w, uv)


static func _side_point(fixed: float, along_x: bool, along: float, y: float) -> Vector3:
	return Vector3(along, y, fixed) if along_x else Vector3(fixed, y, along)


## Un morceau de mur (de "a" à "b" le long du côté, de y0 à y1) + sa collision.
static func _wall(s: Surf, boxes: Array, fixed: float, along_x: bool, n: Vector3, a: float, b: float, y0: float, y1: float) -> void:
	if b - a < 0.01 or y1 - y0 < 0.01:
		return
	var t := Vector3.UP.cross(n)          # tangente : direction de u
	var pieces := maxi(1, int(ceil((b - a) / SUB)))
	for k in pieces:
		var pa := lerpf(a, b, float(k) / pieces)
		var pb := lerpf(a, b, float(k + 1) / pieces)
		var c: Array[Vector3] = [
			_side_point(fixed, along_x, pa, y0), _side_point(fixed, along_x, pb, y0),
			_side_point(fixed, along_x, pb, y1), _side_point(fixed, along_x, pa, y1)]
		var uv: Array[Vector2] = []
		for p in c:
			uv.append(Vector2(p.dot(t), -p.y) / TILE)
		_quad(s, c, n, t, 1.0, uv)
	var center := _side_point(fixed, along_x, (a + b) * 0.5, (y0 + y1) * 0.5)
	var size := Vector3(b - a, y1 - y0, WALL_T) if along_x else Vector3(WALL_T, y1 - y0, b - a)
	boxes.append([center, size])


static func _finish(s: Surf) -> Array:
	if s.v.is_empty():
		return []
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = s.v
	arr[Mesh.ARRAY_NORMAL] = s.n
	arr[Mesh.ARRAY_TANGENT] = s.t
	arr[Mesh.ARRAY_TEX_UV] = s.uv
	arr[Mesh.ARRAY_INDEX] = s.i
	return arr


## Vrai si p est trop près d'un des segments reliant deux points à garder
## libres (portes, sortie, départ) : on ne bouche pas le passage.
static func _near_path(p: Vector3, keep: Array, dist: float) -> bool:
	var q := Vector2(p.x, p.z)
	for i in keep.size():
		var a := Vector2((keep[i] as Vector3).x, (keep[i] as Vector3).z)
		if q.distance_to(a) < dist + 0.6:
			return true
		for j in range(i + 1, keep.size()):
			var b := Vector2((keep[j] as Vector3).x, (keep[j] as Vector3).z)
			var ab := b - a
			var t := clampf((q - a).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
			if q.distance_to(a + ab * t) < dist:
				return true
	return false


static func _near_any(p: Vector3, list: Array, dist: float) -> bool:
	for o: Vector3 in list:
		if Vector2(p.x - o.x, p.z - o.z).length() < dist:
			return true
	return false


## Range des transformations dans le format brut de MultiMesh.buffer.
static func _pack(list: Array[Transform3D]) -> PackedFloat32Array:
	var buf := PackedFloat32Array()
	buf.resize(list.size() * 12)
	var i := 0
	for t in list:
		var b := t.basis
		buf[i + 0] = b.x.x
		buf[i + 1] = b.y.x
		buf[i + 2] = b.z.x
		buf[i + 3] = t.origin.x
		buf[i + 4] = b.x.y
		buf[i + 5] = b.y.y
		buf[i + 6] = b.z.y
		buf[i + 7] = t.origin.y
		buf[i + 8] = b.x.z
		buf[i + 9] = b.y.z
		buf[i + 10] = b.z.z
		buf[i + 11] = t.origin.z
		i += 12
	return buf
