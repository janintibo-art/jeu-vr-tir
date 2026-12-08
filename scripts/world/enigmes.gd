class_name Enigmes
extends Node
## Les énigmes du donjon : leviers, clés, pierres à poser sur des dalles de
## pression, symboles à aligner (avec une fresque qui donne la solution).
##
## Une porte du plan peut avoir des "verrous" : les noms d'énigmes qui doivent
## être résolues pour qu'elle s'ouvre (voir donjon_plan.gd).
##
## Prendre / utiliser :
##  - VR : approcher la main et serrer la gâchette de saisie (grip). Pour une
##    clé ou une pierre au sol, on peut aussi la viser avec la manette (3 m) : elle vole jusqu'à la main.
##    Relâcher pour poser l'objet tenu.
##  - Écran : viser et appuyer sur E (E encore pour poser).
##
## Pour rester léger :
##  - L'état de chaque énigme est gardé ici (quelques nombres) : la salle peut
##    être détruite et reconstruite, leviers, pierres et symboles reviennent
##    à leur place.
##  - Les objets n'ont pas de physique : on les pose au sol avec un seul rayon.
##  - Matériaux et formes partagés, créés une seule fois.

const GRAB_VR := 0.45          # distance main-objet pour le saisir (VR)
const USE_VR := 0.45           # distance main-levier / main-symbole (VR)
const POINT_VR := 3.0          # VR : viser un objet au sol et serrer : il vole jusqu'à la main (3 m)
const REACH_SCREEN := 2.6      # portée de la touche E (écran)
const KEY_DOOR_DIST := 2.4     # la clé ouvre la porte quand on s'en approche
const PLATE_HALF := 0.6
const SYM_COUNT := 4

var donjon: Donjon
var defs := {}        # id -> définition (copie du plan, avec "zone" en indice)
var state := {}       # id -> état (levier : bool ; clé : "utilisee" ; symboles : Array)
var items := {}       # id -> {"zone": int, "pos": Vector3 local, "node": Node3D}
var held_id := ""
var held_hand: Node3D
var _pulling := false          # un objet vole vers la main
var _drop_after := false       # la main a été relâchée pendant le vol
var _nodes := {}      # id -> Node3D construit (levier, dalle, symboles, fresque)
var _solved_msg := {}

static var _mat_key: StandardMaterial3D
static var _mat_stone: StandardMaterial3D
static var _mat_plate: StandardMaterial3D
static var _mat_knob: StandardMaterial3D
static var _sym_tex: Array[ImageTexture] = []
static var _sym_mats: Array[StandardMaterial3D] = []
static var _sym_ok_mats: Array[StandardMaterial3D] = []
static var _fresco_mats: Array[StandardMaterial3D] = []
static var _mesh_stone: BoxMesh
static var _mesh_tile: BoxMesh
static var _mesh_glyph: QuadMesh


static func _init_shared() -> void:
	if _mat_key:
		return
	_mat_key = StandardMaterial3D.new()
	_mat_key.albedo_color = Color(0.62, 0.46, 0.16)
	_mat_key.metallic = 0.8
	_mat_key.roughness = 0.35
	_mat_key.emission_enabled = true
	_mat_key.emission = Color(0.35, 0.24, 0.05)   # brille un peu : on la trouve dans le noir
	_mat_stone = Kit.mat_pillar.duplicate() as StandardMaterial3D
	_mat_stone.albedo_color = Color(0.55, 0.52, 0.5)
	_mat_stone.emission_enabled = true
	_mat_stone.emission = Color(0.07, 0.05, 0.04)
	_mat_plate = StandardMaterial3D.new()
	_mat_plate.albedo_color = Color(0.2, 0.19, 0.18)
	_mat_plate.metallic = 0.5
	_mat_plate.roughness = 0.5
	_mat_knob = StandardMaterial3D.new()
	_mat_knob.albedo_color = Color(0.5, 0.05, 0.03)
	_mat_knob.emission_enabled = true
	_mat_knob.emission = Color(0.25, 0.02, 0.01)
	_mesh_stone = BoxMesh.new()
	_mesh_stone.size = Vector3(0.38, 0.38, 0.38)
	_mesh_stone.material = _mat_stone
	_mesh_tile = BoxMesh.new()
	_mesh_tile.size = Vector3(0.62, 0.62, 0.12)
	_mesh_tile.material = Kit.mat_pillar
	_mesh_glyph = QuadMesh.new()
	_mesh_glyph.size = Vector2(0.5, 0.5)
	for k in SYM_COUNT:
		var tex := _glyph_tex(k, 64)
		_sym_tex.append(tex)
		_sym_mats.append(_glyph_mat(tex, Color(0.9, 0.85, 0.7), Color(0.5, 0.42, 0.28)))
		_sym_ok_mats.append(_glyph_mat(tex, Color(0.4, 1.0, 0.5), Color(0.15, 0.6, 0.2)))
		_fresco_mats.append(_glyph_mat(tex, Color(0.45, 0.02, 0.02), Color(0.2, 0.0, 0.0)))


static func _glyph_mat(tex: Texture2D, col: Color, glow: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = tex
	m.albedo_color = col
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	m.alpha_scissor_threshold = 0.5
	m.emission_enabled = true
	m.emission = glow
	m.roughness = 0.8
	return m


## Les 4 signes, dessinés en code : lune, croix renversée, triangle, œil.
static func _glyph_tex(kind: int, size: int) -> ImageTexture:
	var img := Image.create(size, size, true, Image.FORMAT_RGBA8)
	for y in size:
		for x in size:
			var p := Vector2(x, y) / float(size) * 2.0 - Vector2.ONE
			var d := p.length()
			var inside := false
			match kind:
				0: inside = d < 0.75 and (p - Vector2(0.32, -0.18)).length() > 0.6
				1: inside = (absf(p.x) < 0.13 and absf(p.y) < 0.8) or (absf(p.y - 0.3) < 0.13 and absf(p.x) < 0.5)
				2: inside = p.y > -0.75 and p.y < 0.65 and absf(p.x) < (p.y + 0.75) * 0.55 and not (p.y > -0.3 and p.y < 0.45 and absf(p.x) < (p.y + 0.3) * 0.45)
				_: inside = (d > 0.5 and d < 0.72) or d < 0.22
			img.set_pixel(x, y, Color(1, 1, 1, 1.0 if inside else 0.0))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


# =====================================================================
#  Niveau
# =====================================================================

## Lit les énigmes du niveau. ids : nom de zone ("A") -> indice.
func setup(list: Array, ids: Dictionary) -> void:
	_init_shared()
	if held_id != "" and items.has(held_id):
		var n: Node = items[held_id]["node"]
		if is_instance_valid(n):
			n.queue_free()
	held_id = ""
	held_hand = null
	defs.clear()
	state.clear()
	items.clear()
	_nodes.clear()
	_solved_msg.clear()
	for e: Dictionary in list:
		var d := e.duplicate(true)
		d["zone"] = ids[e["zone"]]
		d["pos"] = Vector3(float(e["x"]), 0, float(e["z"]))
		var id: String = e["id"]
		defs[id] = d
		match String(d["type"]):
			"levier":
				state[id] = false
			"symboles":
				state[id] = (d.get("depart", [0, 0, 0]) as Array).duplicate()
			"cle", "pierre":
				var half := 0.05 if d["type"] == "cle" else 0.19
				items[id] = {"zone": d["zone"], "pos": d["pos"] + Vector3(0, half, 0), "node": null}


func is_key(id: String) -> bool:
	return defs.has(id) and defs[id]["type"] == "cle"


## Une énigme est-elle résolue ?
func verrou_ok(id: String) -> bool:
	if not defs.has(id):
		return true
	var d: Dictionary = defs[id]
	match String(d["type"]):
		"levier": return state.get(id, false)
		"cle": return state.get(id, "") == "utilisee"
		"plaque": return _plate_pressed(id)
		"symboles": return state[id] == d["code"]
	return true


## Points à laisser libres dans une zone (pas de pilier ni de caisse dessus).
func keep_points(zi: int) -> Array:
	var out := []
	for id: String in defs:
		var d: Dictionary = defs[id]
		# Les mots et les fresques sont peints au mur : pas besoin de passage.
		if d["zone"] == zi and not ["ecrit", "fresque"].has(d["type"]):
			out.append(d["pos"])
	return out


# =====================================================================
#  Construction et destruction (avec la salle)
# =====================================================================

func build_zone(zi: int, root: Node3D) -> void:
	for id: String in defs:
		var d: Dictionary = defs[id]
		if d["zone"] != zi:
			continue
		match String(d["type"]):
			"levier": _nodes[id] = _make_lever(id, root)
			"plaque": _nodes[id] = _make_plate(id, root)
			"symboles": _nodes[id] = _make_symbols(id, root)
			"fresque": _nodes[id] = _make_fresco(id, root)
			"ecrit": _nodes[id] = _make_writing(id, root)
	for id: String in items:
		var it: Dictionary = items[id]
		if it["zone"] == zi and it["node"] == null and id != held_id:
			it["node"] = _make_item(id)
			root.add_child(it["node"])
			(it["node"] as Node3D).position = it["pos"]


## La salle va être détruite : ses objets partent avec elle (sauf celui qu'on tient).
func unload_zone(zi: int) -> void:
	for id: String in _nodes.keys():
		if defs[id]["zone"] == zi:
			_nodes.erase(id)
	for id: String in items:
		var it: Dictionary = items[id]
		if it["zone"] == zi and id != held_id:
			it["node"] = null


## Sur une porte fermée à clé : une serrure dorée bien visible.
func decorate_door(node: Node3D, verrous: Array) -> void:
	_init_shared()
	for v: String in verrous:
		if is_key(v):
			for side: float in [-1.0, 1.0]:
				var lock := MeshInstance3D.new()
				var bm := BoxMesh.new()
				bm.size = Vector3(0.16, 0.24, 0.5)
				bm.material = _mat_key
				lock.mesh = bm
				lock.position = Vector3(side * (DonjonPlan.DOOR_W * 0.5 + 0.125), 1.2, 0)
				node.add_child(lock)
			return


## Point sur le mur le plus proche de (x, z), et la direction vers l'intérieur.
func _wall_spot(d: Dictionary) -> Array:
	var zn: Dictionary = donjon._zones[d["zone"]]
	var p: Vector3 = d["pos"]
	var cands := [
		[absf(p.x - zn["x0"]), Vector3(zn["x0"], 0, p.z), Vector3.RIGHT],
		[absf(p.x - zn["x1"]), Vector3(zn["x1"], 0, p.z), Vector3.LEFT],
		[absf(p.z - zn["z0"]), Vector3(p.x, 0, zn["z0"]), Vector3.BACK],
		[absf(p.z - zn["z1"]), Vector3(p.x, 0, zn["z1"]), Vector3.FORWARD],
	]
	cands.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	# Dehors, les murs en ruine sont épais : on pose l'objet sur leur face.
	var inset := DonjonBuilder.RUIN_T if zn["style"] == "ruines" else 0.0
	return [(cands[0][1] as Vector3) + (cands[0][2] as Vector3) * inset, cands[0][2]]


## Repère local : +Z = vers l'intérieur de la salle.
static func _facing(n: Vector3) -> Basis:
	return Basis.looking_at(-n, Vector3.UP)


func _make_lever(id: String, root: Node3D) -> Node3D:
	var spot := _wall_spot(defs[id])
	var node := Node3D.new()
	node.name = "Levier_" + id
	node.transform = Transform3D(_facing(spot[1]), (spot[0] as Vector3) + Vector3(0, 1.2, 0))
	root.add_child(node)
	var base := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.3, 0.5, 0.08)
	bm.material = Kit.mat_metal
	base.mesh = bm
	base.position.z = 0.04
	node.add_child(base)
	var pivot := Node3D.new()
	pivot.position.z = 0.09
	pivot.rotation.x = 2.4 if state[id] else 0.7
	node.add_child(pivot)
	var handle := MeshInstance3D.new()
	var hm := BoxMesh.new()
	hm.size = Vector3(0.05, 0.45, 0.05)
	hm.material = Kit.mat_metal
	handle.mesh = hm
	handle.position.y = 0.22
	pivot.add_child(handle)
	var knob := MeshInstance3D.new()
	var km := SphereMesh.new()
	km.radius = 0.06
	km.height = 0.12
	km.material = _mat_knob
	knob.mesh = km
	knob.position.y = 0.45
	pivot.add_child(knob)
	var lamp := MeshInstance3D.new()
	var lm := BoxMesh.new()
	lm.size = Vector3(0.1, 0.06, 0.06)
	lamp.mesh = lm
	lamp.position = Vector3(0, 0.36, 0.06)
	lamp.material_override = Donjon._mat_green if state[id] else Donjon._mat_red
	node.add_child(lamp)
	node.set_meta("pivot", pivot)
	node.set_meta("lamp", lamp)
	return node


func _make_plate(id: String, root: Node3D) -> Node3D:
	var node := Node3D.new()
	node.name = "Dalle_" + id
	node.position = defs[id]["pos"]
	root.add_child(node)
	var frame := MeshInstance3D.new()
	var fm := BoxMesh.new()
	fm.size = Vector3(PLATE_HALF * 2.0 + 0.2, 0.04, PLATE_HALF * 2.0 + 0.2)
	fm.material = Kit.mat_metal
	frame.mesh = fm
	frame.position.y = 0.02
	node.add_child(frame)
	var panel := MeshInstance3D.new()
	var pm := BoxMesh.new()
	pm.size = Vector3(PLATE_HALF * 2.0, 0.1, PLATE_HALF * 2.0)
	var mat := _mat_plate.duplicate() as StandardMaterial3D
	mat.emission_enabled = true
	pm.material = mat
	panel.mesh = pm
	panel.position.y = 0.05
	node.add_child(panel)
	# Un signe peint sur la dalle : on comprend qu'il faut y poser quelque chose.
	var glyph := MeshInstance3D.new()
	glyph.mesh = _mesh_glyph
	glyph.material_override = _fresco_mats[1]
	glyph.rotation.x = -PI * 0.5
	glyph.position.y = 0.051
	panel.add_child(glyph)
	node.set_meta("panel", panel)
	node.set_meta("mat", mat)
	return node


func _make_symbols(id: String, root: Node3D) -> Node3D:
	var spot := _wall_spot(defs[id])
	var node := Node3D.new()
	node.name = "Symboles_" + id
	node.transform = Transform3D(_facing(spot[1]), (spot[0] as Vector3) + Vector3(0, 1.5, 0))
	root.add_child(node)
	var tiles: Array[Node3D] = []
	for i in 3:
		var tile := MeshInstance3D.new()
		tile.mesh = _mesh_tile
		tile.position = Vector3((i - 1) * 0.85, 0, 0.06)
		node.add_child(tile)
		var g := MeshInstance3D.new()
		g.mesh = _mesh_glyph
		g.position.z = 0.061
		tile.add_child(g)
		tile.set_meta("glyph", g)
		tiles.append(tile)
	node.set_meta("tiles", tiles)
	_refresh_symbols(id, node)
	return node


func _refresh_symbols(id: String, node: Node3D) -> void:
	var ok := verrou_ok(id)
	var tiles: Array[Node3D] = node.get_meta("tiles")
	var st: Array = state[id]
	for i in 3:
		var g: MeshInstance3D = tiles[i].get_meta("glyph")
		g.material_override = (_sym_ok_mats if ok else _sym_mats)[int(st[i])]


## La fresque : la solution des symboles, peinte en rouge sur un mur.
func _make_fresco(id: String, root: Node3D) -> Node3D:
	var d: Dictionary = defs[id]
	var spot := _wall_spot(d)
	var node := Node3D.new()
	node.name = "Fresque_" + id
	node.transform = Transform3D(_facing(spot[1]), (spot[0] as Vector3) + Vector3(0, 1.7, 0.0))
	root.add_child(node)
	var code: Array = defs[d["de"]]["code"]
	for i in 3:
		var g := MeshInstance3D.new()
		g.mesh = _mesh_glyph
		g.scale = Vector3(1.6, 1.6, 1.6)
		g.material_override = _fresco_mats[int(code[i])]
		g.position = Vector3((i - 1) * 0.95, 0, 0.015)
		node.add_child(g)
	var label := Label3D.new()
	label.text = d.get("texte", "")
	label.font_size = 40
	label.pixel_size = 0.004
	label.modulate = Color(0.55, 0.05, 0.03)
	label.outline_size = 0
	label.position = Vector3(0, -0.75, 0.02)
	node.add_child(label)
	return node


## Des mots écrits au sang sur le mur (rien à résoudre : juste pour l'ambiance).
func _make_writing(id: String, root: Node3D) -> Node3D:
	var d: Dictionary = defs[id]
	var spot := _wall_spot(d)
	var label := Label3D.new()
	label.name = "Ecrit_" + id
	label.text = d.get("texte", "")
	label.font_size = int(d.get("taille", 110))
	label.pixel_size = 0.005
	label.modulate = Color(0.42, 0.01, 0.0)
	label.outline_size = 0
	label.shaded = true
	label.transform = Transform3D(_facing(spot[1]).rotated(spot[1], randf_range(-0.12, 0.12)),
			(spot[0] as Vector3) + (spot[1] as Vector3) * 0.02 + Vector3(0, float(d.get("y", 1.6)), 0))
	root.add_child(label)
	return label


func _make_item(id: String) -> Node3D:
	var node := Node3D.new()
	node.name = "Objet_" + id
	if defs[id]["type"] == "cle":
		_part(node, Vector3(0.025, 0.025, 0.22), Vector3(0, 0, -0.04), _mat_key)
		_part(node, Vector3(0.06, 0.025, 0.03), Vector3(0.035, 0, -0.13), _mat_key)
		var ring := MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = 0.03
		tm.outer_radius = 0.055
		tm.material = _mat_key
		ring.mesh = tm
		ring.position.z = 0.1
		node.add_child(ring)
		node.scale = Vector3.ONE * 1.8     # bien visible et facile à attraper en VR
	else:
		var mi := MeshInstance3D.new()
		mi.mesh = _mesh_stone
		node.add_child(mi)
	return node


static func _part(parent: Node3D, size: Vector3, pos: Vector3, mat: Material) -> void:
	var m := BoxMesh.new()
	m.size = size
	m.material = mat
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.position = pos
	parent.add_child(mi)


# =====================================================================
#  Prendre, poser, utiliser
# =====================================================================

## Appelé par le joueur. action : "press" / "release" (VR), "toggle" (touche E).
func on_hand(action: String, hand: Node3D, vr: bool) -> void:
	if action == "release":
		if _pulling and held_hand == hand:
			_drop_after = true
			return
		if held_id != "" and held_hand == hand:
			_drop()
		return
	if action == "toggle" and held_id != "":
		_drop()
		return
	if held_id != "":
		return                         # l'autre main est déjà occupée
	var t := _find(hand, vr)
	if t.is_empty() and vr:
		# Rien sous la main : on peut aussi viser un objet au sol avec la
		# manette et serrer (sinon il faut se baisser jusqu'au sol en vrai).
		t = _find_pointed_item(hand)
	if t.is_empty():
		if vr:
			_log_missed_grab(hand)
		return
	match String(t["kind"]):
		"levier": _pull(t["id"])
		"symbole": _turn(t["id"], t["i"])
		"objet":
			if t.get("pull", false):
				_pull_to_hand(t["id"], hand)
			else:
				_grab(t["id"], hand, vr)


## Ce que la main (VR) ou le regard (écran) peut attraper.
func _find(hand: Node3D, vr: bool) -> Dictionary:
	var cands := []
	for id: String in _nodes:
		var node: Node3D = _nodes[id]
		if not is_instance_valid(node):
			continue
		match String(defs[id]["type"]):
			"levier":
				var pivot: Node3D = node.get_meta("pivot")
				cands.append({"kind": "levier", "id": id, "pos": pivot.global_transform * Vector3(0, 0.4, 0), "r": USE_VR})
			"symboles":
				var tiles: Array[Node3D] = node.get_meta("tiles")
				for i in 3:
					cands.append({"kind": "symbole", "id": id, "i": i, "pos": tiles[i].global_position, "r": USE_VR})
	for id: String in items:
		var n: Node3D = items[id]["node"]
		if n and is_instance_valid(n) and id != held_id:
			cands.append({"kind": "objet", "id": id, "pos": n.global_position, "r": GRAB_VR})
	var best := {}
	var best_s := INF
	var o := hand.global_position
	var dir := -hand.global_basis.z
	for c: Dictionary in cands:
		var p: Vector3 = c["pos"]
		var s := INF
		if vr:
			var dist := o.distance_to(p)
			if dist < float(c["r"]):
				s = dist
		else:
			var t := (p - o).dot(dir)
			if t > 0.0 and t < REACH_SCREEN:
				var perp := (p - (o + dir * t)).length()
				if perp < 0.45:
					s = perp + t * 0.05
		if s < best_s:
			best_s = s
			best = c
	return best


## VR : l'objet (clé, pierre) visé par la manette, jusqu'à POINT_VR mètres,
## s'il n'y a pas de mur entre les deux.
func _find_pointed_item(hand: Node3D) -> Dictionary:
	var o := hand.global_position
	var dir := -hand.global_basis.z
	var best := {}
	var best_s := INF
	for id: String in items:
		var n: Node3D = items[id]["node"]
		if n == null or not is_instance_valid(n) or id == held_id:
			continue
		var p := n.global_position
		var t := (p - o).dot(dir)
		if t <= 0.0 or t > POINT_VR:
			continue
		var perp := (p - (o + dir * t)).length()
		if perp > 0.25 + t * 0.08:       # un peu plus large de loin
			continue
		var q := PhysicsRayQueryParameters3D.create(o, p + Vector3.UP * 0.1, 1)
		if not hand.get_world_3d().direct_space_state.intersect_ray(q).is_empty():
			continue
		var s := perp + t * 0.05
		if s < best_s:
			best_s = s
			best = {"kind": "objet", "id": id, "pos": p, "r": POINT_VR, "pull": true}
	return best


## Journal (compte rendu VR) : saisie ratée près d'un objet.
func _log_missed_grab(hand: Node3D) -> void:
	var o := hand.global_position
	for id: String in items:
		var n: Node3D = items[id]["node"]
		if n == null or not is_instance_valid(n) or id == held_id:
			continue
		var d := o.distance_to(n.global_position)
		if d < 4.0:
			print("[Enigmes] saisie ratée : %s à %.2f m de la main (main à %.2f m du sol, objet à %.2f m)"
				% [id, d, o.y - donjon._origin.y, n.global_position.y - donjon._origin.y])


func _pull(id: String) -> void:
	var node: Node3D = _nodes.get(id)
	if state[id]:
		return
	state[id] = true
	if node:
		Sons.play(&"ricochet", node.global_position, -4.0, 0.2)
		var pivot: Node3D = node.get_meta("pivot")
		create_tween().tween_property(pivot, "rotation:x", 2.4, 0.35)
		(node.get_meta("lamp") as MeshInstance3D).material_override = Donjon._mat_green
	_say(defs[id].get("message", "Un mécanisme grince au loin..."))
	_check_solved_doors()


func _turn(id: String, i: int) -> void:
	if verrou_ok(id):
		return                         # déjà résolue : les symboles sont bloqués
	var st: Array = state[id]
	st[i] = (int(st[i]) + 1) % SYM_COUNT
	var node: Node3D = _nodes.get(id)
	if node:
		var tile: Node3D = (node.get_meta("tiles") as Array)[i]
		tile.rotation.z = -PI * 0.5
		create_tween().tween_property(tile, "rotation:z", 0.0, 0.2)
		Sons.play(&"pas", tile.global_position, -2.0, 0.3)
		_refresh_symbols(id, node)
	if verrou_ok(id):
		_say(defs[id].get("message", "Les signes s'illuminent."))
		_check_solved_doors()


## L'objet visé vole jusqu'à la main (0,2 s), puis elle le prend.
func _pull_to_hand(id: String, hand: Node3D) -> void:
	var n: Node3D = items[id]["node"]
	held_id = id                     # réservé : l'autre main ne peut pas le prendre
	held_hand = hand
	_pulling = true
	_drop_after = false
	Sons.play(&"ricochet", n.global_position, -12.0, 0.3)
	if hand.has_method("trigger_haptic_pulse"):
		hand.call("trigger_haptic_pulse", &"haptic", 0.0, 0.5, 0.1, 0.0)
	var tw := create_tween()
	tw.tween_method(func(k: float) -> void:
		if is_instance_valid(n) and is_instance_valid(hand):
			n.global_position = n.global_position.lerp(hand.global_position, k), 0.0, 1.0, 0.22)
	await tw.finished
	_pulling = false
	held_id = ""
	if is_instance_valid(n) and is_instance_valid(hand) and items.has(id):
		_grab(id, hand, true)
		if _drop_after:
			_drop()


func _grab(id: String, hand: Node3D, vr: bool) -> void:
	var n: Node3D = items[id]["node"]
	n.reparent(hand, false)
	# En main, la clé reprend une taille normale (au sol elle est grossie pour se voir).
	var sc := n.scale
	if defs[id]["type"] == "cle":
		sc = Vector3.ONE * (0.9 if vr else 0.6)
	n.transform = Transform3D.IDENTITY.scaled(sc)
	if vr:
		n.position = Vector3(0, -0.03, -0.08) if defs[id]["type"] == "cle" else Vector3(0, -0.08, -0.18)
	else:
		n.position = Vector3(0.22, -0.2, -0.5) if defs[id]["type"] == "cle" else Vector3(0.32, -0.5, -0.95)
	held_id = id
	held_hand = hand
	items[id]["zone"] = -1
	Sons.play(&"pas", hand.global_position, -6.0, 0.2)
	if defs[id]["type"] == "cle":
		_say(defs[id].get("message", "Une vieille clé rouillée."))


## Pose l'objet tenu au sol, sous la main (ou à "at" si donné).
func _drop(at: Variant = null) -> void:
	var id := held_id
	var n: Node3D = items[id]["node"]
	var world: Vector3 = n.global_position if at == null else at
	var half := 0.05 if defs[id]["type"] == "cle" else 0.19
	var zi := donjon.zone_index_at(world)
	if zi < 0 or not donjon._loaded.has(zi):
		world = donjon.player.global_position
		zi = donjon.zone_index_at(world)
	# Un seul rayon vers le bas pour trouver le sol (ou une caisse).
	var q := PhysicsRayQueryParameters3D.create(world + Vector3.UP * 0.3, world + Vector3.DOWN * 5.0, 1)
	var hit := donjon.get_world_3d().direct_space_state.intersect_ray(q)
	world.y = (hit["position"] as Vector3).y if not hit.is_empty() else donjon._origin.y
	world.y += half
	var root: Node3D = donjon._loaded[zi]
	n.reparent(root, false)
	var sc := Vector3.ONE * 1.8 if defs[id]["type"] == "cle" else n.scale
	n.transform = Transform3D(Basis(Vector3.UP, randf() * TAU).scaled(sc), world - root.global_position)
	items[id]["zone"] = zi
	items[id]["pos"] = n.position
	held_id = ""
	held_hand = null
	Sons.play(&"pas", world, -2.0, 0.2)
	if defs[id]["type"] == "pierre":
		for pid: String in defs:
			if defs[pid]["type"] == "plaque" and _plate_pressed(pid) and _stone_on(pid) == id:
				_say(defs[pid].get("message", "La dalle s'enfonce dans un grondement."))
				_check_solved_doors()


func _stone_on(pid: String) -> String:
	var d: Dictionary = defs[pid]
	var p: Vector3 = d["pos"]
	for id: String in items:
		var it: Dictionary = items[id]
		if defs[id]["type"] != "pierre" or id == held_id or it["zone"] != d["zone"]:
			continue
		var ip: Vector3 = it["pos"]
		if absf(ip.x - p.x) < PLATE_HALF and absf(ip.z - p.z) < PLATE_HALF:
			return id
	return ""


## Une dalle est enfoncée par une pierre posée dessus, ou par le joueur.
func _plate_pressed(pid: String) -> bool:
	if _stone_on(pid) != "":
		return true
	var d: Dictionary = defs[pid]
	if donjon.player == null:
		return false
	var pp := donjon.player.global_position - donjon._origin
	var p: Vector3 = d["pos"]
	return absf(pp.x - p.x) < PLATE_HALF and absf(pp.z - p.z) < PLATE_HALF


## Un message quand une porte vient d'être débloquée par la dernière énigme.
func _check_solved_doors() -> void:
	for di in donjon._doors.size():
		var v: Array = donjon._doors[di].get("verrous", [])
		if v.is_empty() or _solved_msg.has(di):
			continue
		var all := true
		for id: String in v:
			if not verrou_ok(id):
				all = false
		if all:
			_solved_msg[di] = true
			donjon.player.message("Quelque part, une porte se déverrouille.", 3.0)


func _say(text: String) -> void:
	if donjon.player:
		donjon.player.message(text, 3.0)


func _process(_delta: float) -> void:
	if donjon == null or donjon.player == null:
		return
	# Dalles : elles descendent quand elles sont enfoncées.
	for id: String in _nodes:
		if defs[id]["type"] != "plaque":
			continue
		var node: Node3D = _nodes[id]
		if not is_instance_valid(node):
			continue
		var on := _plate_pressed(id)
		var panel: Node3D = node.get_meta("panel")
		panel.position.y = move_toward(panel.position.y, 0.01 if on else 0.05, _delta * 0.2)
		(node.get_meta("mat") as StandardMaterial3D).emission = Color(0.05, 0.35, 0.1) if on else Color(0.0, 0.0, 0.0)
	# Clé tenue près de sa porte : elle tourne dans la serrure.
	if held_id != "" and is_key(held_id):
		for di in donjon._doors.size():
			var d: Dictionary = donjon._doors[di]
			if (d.get("verrous", []) as Array).has(held_id) and donjon._door_dist(di, donjon.player.global_position) < KEY_DOOR_DIST:
				var n: Node3D = items[held_id]["node"]
				if is_instance_valid(n):
					n.queue_free()
				state[held_id] = "utilisee"
				items.erase(held_id)
				held_id = ""
				held_hand = null
				Sons.play(&"ricochet", donjon._origin + (d["pos"] as Vector3) + Vector3(0, 1.2, 0), -2.0, 0.1)
				_say("La clé tourne dans la serrure.")
				_check_solved_doors()
				break


# =====================================================================
#  Mode test : résoudre les énigmes tout seul
# =====================================================================

var _bench_cd := 0.0


## Si une porte du chemin vers la sortie a une énigme non résolue, renvoie
## {"goal": point où aller} et agit quand on est assez près. Sinon {}.
func bench_step(from: Vector3, path_doors: Array, delta: float) -> Dictionary:
	_bench_cd -= delta
	for di: int in path_doors:
		var d: Dictionary = donjon._doors[di]
		for v: String in d.get("verrous", []):
			if not verrou_ok(v):
				return _bench_solve(from, v, di)
	return {}


func _bench_solve(from: Vector3, v: String, di: int) -> Dictionary:
	var o := donjon._origin
	var d: Dictionary = defs[v]
	var player := donjon.player
	match String(d["type"]):
		"levier":
			var spot := _wall_spot(d)
			var front: Vector3 = o + (spot[0] as Vector3) + (spot[1] as Vector3) * 0.8
			if _flat(from, front) < 0.6 and _bench_cd <= 0.0:
				_bench_cd = 0.5
				_pull(v)
			return {"goal": front}
		"cle":
			if held_id == v:
				return {"goal": o + (donjon._doors[di]["pos"] as Vector3)}
			return _bench_fetch(from, v)
		"plaque":
			var stone := String(d.get("pierre", ""))
			var target: Vector3 = o + (d["pos"] as Vector3)
			if held_id == stone:
				if _flat(from, target) < 0.9:
					_drop(target)
				return {"goal": target}
			return _bench_fetch(from, stone)
		"symboles":
			var spot := _wall_spot(d)
			var front: Vector3 = o + (spot[0] as Vector3) + (spot[1] as Vector3) * 1.0
			if _flat(from, front) < 0.8 and _bench_cd <= 0.0:
				var st: Array = state[v]
				for i in 3:
					if st[i] != d["code"][i]:
						_bench_cd = 0.35
						_turn(v, i)
						break
			return {"goal": front}
	return {}


func _bench_fetch(from: Vector3, id: String) -> Dictionary:
	if held_id != "" and held_id != id:
		_drop()
	if not items.has(id):
		return {}
	var p: Vector3 = donjon._origin + (items[id]["pos"] as Vector3)
	var n: Node3D = items[id]["node"]
	if n and is_instance_valid(n):
		p = n.global_position
	if _flat(from, p) < 1.0 and n and is_instance_valid(n):
		_grab(id, donjon.player.head, false)
	return {"goal": p}


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


## Montre à la vitrine (début de niveau) les matières des énigmes.
func vitrine(v: Vitrine) -> void:
	_init_shared()
	for m: Material in [_mat_key, _mat_stone, _mat_plate, _mat_knob]:
		v.matiere(m)
	v.maillage(_mesh_stone)
	v.maillage(_mesh_tile)
	for list: Array in [_sym_mats, _sym_ok_mats, _fresco_mats]:
		if not list.is_empty():
			v.maillage(_mesh_glyph, list[0])
