class_name ChienCorps
extends Node3D
## Le corps du chien zombie, fabriqué et animé en code (pas de modèle ni
## d'animation à charger). Il vit dans un zombie de la réserve dont la sorte
## est "chien" : même IA, même réserve, mêmes portes et salles que les autres.
##
## Peu coûteux : les formes et matériaux sont partagés par tous les chiens,
## 9 morceaux par chien ; l'animation, ce sont quelques rotations par image
## (pattes en sinus, dos qui ondule, tête qui cherche), rien pour le GPU.
##
## Le chien regarde vers -Z (comme les zombies).

const SIZE := 1.35

static var _m_body: ArrayMesh
static var _m_head: ArrayMesh
static var _m_leg: ArrayMesh
static var _m_tail: CylinderMesh
static var _mat_fur: StandardMaterial3D
static var _mat_bone: StandardMaterial3D

var _torso: Node3D
var _head: Node3D
var _jaw: Node3D
var _tail: Node3D
var _legs: Array[Node3D] = []    # avant gauche, avant droite, arrière gauche, arrière droite
var _phase := 0.0
var _state := "run"              # run, idle, bite, flinch, dead
var _state_t := 0.0
var _dead_t := 0.0


static func _init_shared() -> void:
	if _m_body:
		return
	_mat_fur = StandardMaterial3D.new()
	_mat_fur.albedo_color = Color(0.3, 0.25, 0.21)
	_mat_bone = StandardMaterial3D.new()
	_mat_bone.albedo_color = Color(0.75, 0.68, 0.55)
	_mat_bone.roughness = 0.6
	_mat_fur.albedo_texture = Kit.mat_skin.albedo_texture
	_mat_fur.roughness = 0.85

	# Corps : cage thoracique maigre + ventre creux + plaies à vif, en un
	# seul maillage à 2 matériaux (peau, chair).
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_blob(st, Vector3(0, 0.0, -0.2), Vector3(0.15, 0.2, 0.3), 1)    # poitrine profonde
	_add_blob(st, Vector3(0, 0.03, 0.2), Vector3(0.11, 0.12, 0.3), 2)   # ventre creux, arrière-train
	_add_blob(st, Vector3(0, 0.12, -0.44), Vector3(0.09, 0.1, 0.17), 3) # cou
	_add_box(st, Vector3(0, 0.17, -0.05), Vector3(0.05, 0.05, 0.6))       # échine qui ressort
	st.set_material(_mat_fur)
	var fur := st.commit()
	var st2 := SurfaceTool.new()
	st2.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_blob(st2, Vector3(0.1, 0.0, -0.14), Vector3(0.06, 0.13, 0.17), 4)   # flanc ouvert
	_add_blob(st2, Vector3(-0.08, 0.08, 0.2), Vector3(0.05, 0.06, 0.12), 5)
	st2.set_material(Kit.mat_flesh)
	var body := st2.commit(fur)
	var sb := SurfaceTool.new()
	sb.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 4:                                                            # côtes à nu
		_add_box(sb, Vector3(0.135, -0.01, -0.26 + i * 0.065), Vector3(0.025, 0.24, 0.02), Vector3(0.25, 0, 0.15))
	sb.set_material(_mat_bone)
	_m_body = sb.commit(body)

	# Tête : crâne, museau, oreilles déchirées (peau) + yeux rouges.
	var sh := SurfaceTool.new()
	sh.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_blob(sh, Vector3(0, 0.02, 0), Vector3(0.12, 0.11, 0.13), 6)
	_add_box(sh, Vector3(0, -0.01, -0.19), Vector3(0.1, 0.09, 0.24))       # long museau
	_add_box(sh, Vector3(0, 0.035, -0.31), Vector3(0.05, 0.035, 0.03))     # truffe
	_add_box(sh, Vector3(0.07, 0.13, 0.04), Vector3(0.035, 0.12, 0.07), Vector3(0.2, 0, -0.25))  # oreille dressée
	_add_box(sh, Vector3(-0.08, 0.1, 0.05), Vector3(0.035, 0.09, 0.07), Vector3(0.6, 0, 0.7))   # oreille déchirée
	sh.set_material(_mat_fur)
	var skull := sh.commit()
	var se := SurfaceTool.new()
	se.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_box(se, Vector3(0.058, 0.045, -0.09), Vector3(0.035, 0.025, 0.02))
	_add_box(se, Vector3(-0.058, 0.045, -0.09), Vector3(0.035, 0.025, 0.02))
	se.set_material(Kit.mat_eye)
	_m_head = se.commit(skull)

	# Patte : cuisse + jambe fine + pied, pivot en haut.
	var sl := SurfaceTool.new()
	sl.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_blob(sl, Vector3(0, -0.1, 0.01), Vector3(0.065, 0.16, 0.09), 7)   # cuisse
	_add_box(sl, Vector3(0, -0.32, 0.03), Vector3(0.05, 0.22, 0.05))       # jambe
	_add_box(sl, Vector3(0, -0.45, -0.02), Vector3(0.06, 0.035, 0.1))      # pied
	sl.set_material(_mat_fur)
	_m_leg = sl.commit()

	_m_tail = CylinderMesh.new()
	_m_tail.top_radius = 0.015
	_m_tail.bottom_radius = 0.03
	_m_tail.height = 0.32
	_m_tail.radial_segments = 5
	_m_tail.rings = 1
	_m_tail.material = _mat_fur


static func _add_blob(st: SurfaceTool, center: Vector3, size: Vector3, seed_value: int) -> void:
	var sm := SphereMesh.new()
	sm.radius = 1.0
	sm.height = 2.0
	sm.radial_segments = 8
	sm.rings = 5
	var noise := FastNoiseLite.new()
	noise.seed = seed_value
	noise.frequency = 1.3
	var arr := sm.get_mesh_arrays()
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	for i in v.size():
		var p := v[i] * (1.0 + 0.18 * noise.get_noise_3dv(v[i] * 2.0))
		v[i] = center + p * size
	arr[Mesh.ARRAY_VERTEX] = v
	var tmp := ArrayMesh.new()
	tmp.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	st.append_from(tmp, 0, Transform3D.IDENTITY)


static func _add_box(st: SurfaceTool, center: Vector3, size: Vector3, rot := Vector3.ZERO) -> void:
	var bm := BoxMesh.new()
	bm.size = size
	st.append_from(bm, 0, Transform3D(Basis.from_euler(rot), center))


func _init() -> void:
	_init_shared()
	# Un gros chien (taille d'un dogue) : tout le corps est agrandi.
	scale = Vector3.ONE * SIZE
	_torso = Node3D.new()
	_torso.position = Vector3(0, 0.55, 0)
	add_child(_torso)
	var body := MeshInstance3D.new()
	body.mesh = _m_body
	_torso.add_child(body)
	_head = Node3D.new()
	_head.position = Vector3(0, 0.2, -0.55)
	_torso.add_child(_head)
	var hm := MeshInstance3D.new()
	hm.mesh = _m_head
	_head.add_child(hm)
	# Mâchoire du bas : s'ouvre pour mordre.
	_jaw = Node3D.new()
	_jaw.position = Vector3(0, -0.06, -0.06)
	_head.add_child(_jaw)
	var jm := MeshInstance3D.new()
	var jb := BoxMesh.new()
	jb.size = Vector3(0.08, 0.035, 0.22)
	jb.material = Kit.mat_flesh
	jm.mesh = jb
	jm.position = Vector3(0, -0.01, -0.12)
	_jaw.add_child(jm)
	for p: Vector3 in [Vector3(0.11, -0.05, -0.28), Vector3(-0.11, -0.05, -0.28), Vector3(0.1, -0.05, 0.3), Vector3(-0.1, -0.05, 0.3)]:
		var leg := Node3D.new()
		leg.position = p
		_torso.add_child(leg)
		var lm := MeshInstance3D.new()
		lm.mesh = _m_leg
		leg.add_child(lm)
		_legs.append(leg)
	_tail = Node3D.new()
	_tail.position = Vector3(0, 0.08, 0.48)
	_torso.add_child(_tail)
	var tm := MeshInstance3D.new()
	tm.mesh = _m_tail
	tm.position = Vector3(0, 0, 0.15)
	tm.rotation.x = PI * 0.5
	_tail.add_child(tm)
	for mi: MeshInstance3D in find_children("*", "MeshInstance3D", true, false):
		mi.visibility_range_end = Zombie.VIEW_DIST


## Remet le chien debout (il sort de la réserve).
func reset() -> void:
	_state = "run"
	_state_t = 0.0
	_dead_t = 0.0
	_phase = randf() * TAU
	rotation = Vector3.ZERO
	position = Vector3.ZERO
	scale = Vector3.ONE * SIZE


## Une "animation" demandée par l'IA du zombie. Renvoie sa durée.
func play(what: String) -> float:
	match what:
		"Attack":
			_state = "bite"
			_state_t = 0.45
			return 0.45
		"HitRecieve":
			if _state != "dead":
				_state = "flinch"
				_state_t = 0.25
			return 0.25
		"Death", "Death2":
			_state = "dead"
			_dead_t = 0.0
			return 0.8
		"Idle":
			if _state != "dead":
				_state = "idle"
			return 1.0
	if _state != "dead":
		_state = "run"
	return 0.5


## Chaque image : pattes, dos, tête, queue. "speed" = vitesse au sol (m/s).
func animate(delta: float, speed: float) -> void:
	_state_t -= delta
	if _state_t <= 0.0 and (_state == "bite" or _state == "flinch"):
		_state = "run"
	if _state == "dead":
		# Il bascule sur le flanc, pattes raides, et se tasse.
		_dead_t += delta
		var k := clampf(_dead_t / 0.5, 0.0, 1.0)
		rotation.z = lerpf(0.0, PI * 0.5, k * k)
		position.y = lerpf(0.0, -0.18, k)
		for i in 4:
			_legs[i].rotation.x = lerpf(_legs[i].rotation.x, 0.4 if i < 2 else -0.4, 5.0 * delta)
		_jaw.rotation.x = 0.5
		_head.rotation.x = lerpf(_head.rotation.x, 0.3, 4.0 * delta)
		return
	# Galop : les pattes avant ensemble, les pattes arrière ensemble, décalées.
	var gallop := clampf(speed / 4.0, 0.0, 1.2)
	_phase += delta * (4.0 + speed * 3.2)
	var swing := 0.9 * gallop
	var s1 := sin(_phase)
	var s2 := sin(_phase + 2.2)
	_legs[0].rotation.x = s1 * swing
	_legs[1].rotation.x = sin(_phase + 0.35) * swing
	_legs[2].rotation.x = s2 * swing
	_legs[3].rotation.x = sin(_phase + 2.55) * swing
	# Le dos ondule, le corps monte et descend à chaque foulée.
	_torso.position.y = 0.55 + absf(sin(_phase)) * 0.07 * gallop
	_torso.rotation.x = sin(_phase + 1.0) * 0.12 * gallop
	_tail.rotation.x = -0.9 + sin(_phase * 2.0) * 0.25
	_tail.rotation.y = sin(_phase * 0.7) * 0.4
	var jaw := 0.15 + 0.1 * sin(_phase * 3.0)
	var head_x := -0.1 + sin(_phase) * 0.08
	if _state == "idle":
		head_x = 0.25 + sin(_phase * 0.3) * 0.15        # renifle le sol
		_torso.position.y = 0.55
	elif _state == "bite":
		jaw = 0.7 * clampf(sin((0.45 - _state_t) / 0.45 * PI) * 1.5, 0.0, 1.0)
		head_x = -0.35
		_torso.rotation.x = -0.25
	elif _state == "flinch":
		_torso.rotation.z = sin(_state_t * 40.0) * 0.15
		head_x = 0.3
	_jaw.rotation.x = jaw
	_head.rotation.x = lerpf(_head.rotation.x, head_x, 10.0 * delta)
	if _state != "flinch":
		_torso.rotation.z = lerpf(_torso.rotation.z, 0.0, 10.0 * delta)
