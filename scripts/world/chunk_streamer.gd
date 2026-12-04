class_name ChunkStreamer
extends Node3D
## Construit le couloir morceau par morceau, juste devant le joueur,
## et détruit les morceaux qu'il a laissés derrière lui.
##
## Pour chaque morceau (12 m de couloir) :
##  1. Un thread du processeur calcule le plan : positions des débris,
##     des flaques, des piliers, de la lampe et des zombies. Il prépare même
##     directement les tableaux de données des MultiMesh (voir _pack).
##  2. Le thread principal construit ensuite le morceau en petites tâches
##     (sol et murs, piliers, lampe, débris, sang, zombies), chacune dans le
##     budget de temps de l'image (Streamer.queue_build).
## Résultat : aucune image ne reçoit tout d'un coup, le GPU reste régulier.

signal chunk_built(index: int)

const CHUNK_LEN := 12.0
const WIDTH := 6.0
const HEIGHT := 3.5
const AHEAD := 4      # morceaux gardés devant le joueur
const BEHIND := 1     # morceaux gardés derrière

var player: Node3D

var _chunks := {}     # index -> Node3D
var _lights: Array[OmniLight3D] = []
var _time := 0.0
var _serial := 0     # numéro unique de chaque morceau demandé

var _floor_mesh: BoxMesh
var _ceil_mesh: BoxMesh
var _wall_mesh: BoxMesh
var _end_mesh: BoxMesh
var _shapes := {}     # BoxMesh -> BoxShape3D (formes de collision partagées)


func _ready() -> void:
	Kit.init()
	_floor_mesh = _box(Vector3(WIDTH, 0.2, CHUNK_LEN), Kit.mat_floor)
	_ceil_mesh = _box(Vector3(WIDTH, 0.2, CHUNK_LEN), Kit.mat_wall)
	_wall_mesh = _box(Vector3(0.3, HEIGHT, CHUNK_LEN), Kit.mat_wall)
	_end_mesh = _box(Vector3(WIDTH, HEIGHT, 0.3), Kit.mat_wall)


func _box(size: Vector3, mat: Material) -> BoxMesh:
	var m := BoxMesh.new()
	m.size = size
	m.material = mat
	var s := BoxShape3D.new()
	s.size = size
	_shapes[m] = s
	return m


func chunk_index_at(z: float) -> int:
	return int(floor(-z / CHUNK_LEN))


func is_built(index: int) -> bool:
	var root: Node3D = _chunks.get(index)
	return root != null and root.get_meta("built", false)


func _process(delta: float) -> void:
	_flicker(delta)
	if player == null:
		return
	var idx := chunk_index_at(player.global_position.z)
	# Demander d'abord le morceau du joueur, puis ceux de devant.
	for k in range(maxi(0, idx - BEHIND), idx + AHEAD + 1):
		if not _chunks.has(k):
			_request_chunk(k, idx)
	for k: int in _chunks.keys():
		if k < idx - BEHIND - 1 or k > idx + AHEAD + 1:
			_unload(k)


func _request_chunk(k: int, player_idx: int) -> void:
	var root := Node3D.new()
	root.name = "Morceau_%d" % k
	root.position = Vector3(0, 0, -(k + 0.5) * CHUNK_LEN)
	root.set_meta("enemies", [])
	_serial += 1
	root.set_meta("serial", _serial)
	add_child(root)
	_chunks[k] = root
	var data := {}
	# Plus le morceau est proche du joueur, plus il est prioritaire.
	var prio := 100 - absi(k - player_idx) * 10
	Streamer.run_in_thread(_plan_chunk.bind(k, data), _on_planned.bind(k, _serial, data, prio))


# ---------- 1. Calcul du plan (dans un thread, sans toucher à la scène) ----------

func _plan_chunk(k: int, data: Dictionary) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(k * 7919 + 13)
	var half_w := WIDTH * 0.5 - 0.4
	var half_l := CHUNK_LEN * 0.5

	var debris: Array[Transform3D] = []
	for i in rng.randi_range(15, 35):
		var b := Basis.from_euler(Vector3(rng.randf() * 0.4, rng.randf() * TAU, rng.randf() * 0.4))
		var s := rng.randf_range(0.4, 1.4)
		# Les débris s'entassent plutôt le long des murs.
		var x := signf(rng.randf() - 0.5) * (half_w - absf(rng.randfn(0.0, 0.6)))
		var pos := Vector3(x, 0.1 * s, rng.randf_range(-half_l, half_l))
		debris.append(Transform3D(b.scaled(Vector3(s, s, s)), pos))
	data["debris"] = _pack(debris)
	data["debris_count"] = debris.size()

	var stains: Array[Transform3D] = []
	for i in rng.randi_range(3, 8):
		var s := rng.randf_range(0.5, 2.0)
		var b := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, 1, s * rng.randf_range(0.6, 2.5)))
		stains.append(Transform3D(b, Vector3(rng.randf_range(-half_w, half_w), 0.011, rng.randf_range(-half_l, half_l))))
	for i in rng.randi_range(1, 4):
		# Traînées de sang sur les murs.
		var side := 1.0 if rng.randf() > 0.5 else -1.0
		var s := rng.randf_range(0.6, 1.5)
		var b := Basis(Vector3.BACK, side * PI * 0.5).scaled(Vector3(s, 1, s * 0.6))
		var pos := Vector3(side * (WIDTH * 0.5 - 0.011), rng.randf_range(0.4, 2.2), rng.randf_range(-half_l, half_l))
		stains.append(Transform3D(b, pos))
	data["stains"] = _pack(stains)
	data["stains_count"] = stains.size()

	var pillars: Array[Vector3] = []
	if rng.randf() < 0.6:
		pillars.append(Vector3(-WIDTH * 0.5 + 0.6, HEIGHT * 0.5, rng.randf_range(-3, 3)))
	if rng.randf() < 0.6:
		pillars.append(Vector3(WIDTH * 0.5 - 0.6, HEIGHT * 0.5, rng.randf_range(-3, 3)))
	data["pillars"] = pillars

	data["lamp_z"] = rng.randf_range(-3.0, 3.0)
	data["lamp_broken"] = rng.randf() < 0.45
	data["lamp_seed"] = rng.randf() * 100.0

	var enemies: Array[Vector3] = []
	if k >= 1:
		for i in mini(1 + k / 3, 4):
			enemies.append(Vector3(rng.randf_range(-half_w + 0.5, half_w - 0.5), 0.05, rng.randf_range(-half_l, half_l)))
	data["enemies"] = enemies


## Range des transformations dans le format brut attendu par MultiMesh.buffer
## (12 nombres par objet). Fait dans le thread : le thread principal n'a plus
## qu'à copier le tableau.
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


# ---------- 2. Construction étalée (thread principal, petit budget par image) ----------

func _on_planned(k: int, serial: int, data: Dictionary, prio: int) -> void:
	var root := _root_for(k, serial)
	if root == null:
		return
	Streamer.queue_build(_build_structure.bind(k, serial), prio + 5)
	Streamer.queue_build(_build_pillars.bind(k, serial, data), prio + 4)
	Streamer.queue_build(_build_lamp.bind(k, serial, data), prio + 3)
	Streamer.queue_build(_build_multimesh.bind(k, serial, Kit.mesh_debris, data["debris"], data["debris_count"], 35.0), prio)
	Streamer.queue_build(_build_multimesh.bind(k, serial, Kit.mesh_stain, data["stains"], data["stains_count"], 25.0), prio)
	# Les zombies en dernier : après que la réserve a eu le temps de se remplir.
	Streamer.queue_build(_spawn_enemies.bind(k, serial, data), prio - 200)


## Retrouve le morceau, ou null s'il a été déchargé entre-temps.
func _root_for(k: int, serial: int) -> Node3D:
	if not _chunks.has(k):
		return null
	var root: Node3D = _chunks[k]
	return root if root.get_meta("serial") == serial else null


func _build_structure(k: int, serial: int) -> void:
	var root := _root_for(k, serial)
	if root == null:
		return
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	root.add_child(body)
	_add_solid(root, body, _floor_mesh, Vector3(0, -0.1, 0))
	_add_solid(root, body, _ceil_mesh, Vector3(0, HEIGHT + 0.1, 0))
	_add_solid(root, body, _wall_mesh, Vector3(-WIDTH * 0.5 - 0.15, HEIGHT * 0.5, 0))
	_add_solid(root, body, _wall_mesh, Vector3(WIDTH * 0.5 + 0.15, HEIGHT * 0.5, 0))
	if k == 0:
		_add_solid(root, body, _end_mesh, Vector3(0, HEIGHT * 0.5, CHUNK_LEN * 0.5 + 0.15))
	root.set_meta("built", true)
	chunk_built.emit(k)


func _add_solid(root: Node3D, body: StaticBody3D, mesh: BoxMesh, pos: Vector3) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = pos
	root.add_child(mi)
	var cs := CollisionShape3D.new()
	cs.shape = _shapes[mesh]
	cs.position = pos
	body.add_child(cs)


func _build_pillars(k: int, serial: int, data: Dictionary) -> void:
	var root := _root_for(k, serial)
	if root == null:
		return
	var pillars: Array[Vector3] = data["pillars"]
	if pillars.is_empty():
		return
	var shape := BoxShape3D.new()
	shape.size = Kit.mesh_pillar.size
	var body := StaticBody3D.new()
	body.collision_mask = 0
	root.add_child(body)
	for p in pillars:
		var mi := MeshInstance3D.new()
		mi.mesh = Kit.mesh_pillar
		mi.position = p
		mi.visibility_range_end = 40.0
		root.add_child(mi)
		var cs := CollisionShape3D.new()
		cs.shape = shape
		cs.position = p
		body.add_child(cs)


func _build_lamp(k: int, serial: int, data: Dictionary) -> void:
	var root := _root_for(k, serial)
	if root == null:
		return
	var z: float = data["lamp_z"]
	var lamp := MeshInstance3D.new()
	lamp.mesh = Kit.mesh_lamp
	lamp.position = Vector3(0, HEIGHT - 0.03, z)
	root.add_child(lamp)
	var light := OmniLight3D.new()
	light.position = Vector3(0, HEIGHT - 0.4, z)
	light.light_color = Color(1.0, 0.8, 0.55)
	light.light_energy = 1.4
	light.omni_range = 8.0
	light.omni_attenuation = 1.5
	light.shadow_enabled = false
	light.distance_fade_enabled = true
	light.distance_fade_begin = 30.0
	light.distance_fade_length = 8.0
	light.set_meta("base", light.light_energy)
	light.set_meta("broken", data["lamp_broken"])
	light.set_meta("seed", data["lamp_seed"])
	light.set_meta("mesh", lamp)
	root.add_child(light)
	# Les néons cassés grésillent (son en boucle, coupé quand ils s'éteignent).
	if data["lamp_broken"]:
		var buzz := Sons.make_neon_player()
		if buzz:
			light.add_child(buzz)
			light.set_meta("buzz", buzz)
	_lights.append(light)
	root.set_meta("light", light)


func _build_multimesh(k: int, serial: int, mesh: Mesh, buffer: PackedFloat32Array, count: int, view_dist: float) -> void:
	var root := _root_for(k, serial)
	if root == null or count == 0:
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = count
	mm.buffer = buffer
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.visibility_range_end = view_dist
	root.add_child(mmi)


func _spawn_enemies(k: int, serial: int, data: Dictionary) -> void:
	var root := _root_for(k, serial)
	if root == null:
		return
	var list: Array = root.get_meta("enemies")
	var spots: Array[Vector3] = data["enemies"]
	for p in spots:
		var z := Pool.take(&"zombie") as Zombie
		z.global_position = root.global_position + p
		z.rotation.y = randf() * TAU
		z.set_meta("chunk", k)
		list.append(z)


# ---------- Déchargement et ambiance ----------

func _unload(k: int) -> void:
	var root: Node3D = _chunks[k]
	_chunks.erase(k)
	for z: Node in root.get_meta("enemies"):
		# Un zombie tué a pu être réutilisé ailleurs : on ne libère que les nôtres.
		if z.get_meta("chunk", -1) == k:
			Pool.release(z)
	if root.has_meta("light"):
		_lights.erase(root.get_meta("light"))
	root.queue_free()


## Lampes qui grésillent : un seul script pour toutes, c'est très léger.
func _flicker(delta: float) -> void:
	_time += delta
	for l in _lights:
		var s: float = l.get_meta("seed")
		var base: float = l.get_meta("base")
		var f := sin(_time * 23.0 + s) * sin(_time * 7.3 + s * 2.0) + sin(_time * 1.1 + s) * 0.5
		var on := true
		if l.get_meta("broken"):
			on = f > -0.35
			l.light_energy = base * (1.0 if on else 0.03)
		else:
			l.light_energy = base * (0.92 + 0.08 * f)
		(l.get_meta("mesh") as Node3D).visible = on
		if l.has_meta("buzz"):
			(l.get_meta("buzz") as AudioStreamPlayer3D).stream_paused = not on
