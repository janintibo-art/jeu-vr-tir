class_name Zombie
extends CharacterBody3D
## Ennemi de base : un mort-vivant lent qui avance vers le joueur.
##
## Optimisations :
## - Tout le corps est fusionné en UNE seule forme 3D à 3 matériaux
##   (3 appels de dessin au lieu de 10 par zombie).
## - La "réflexion" (où aller) n'est faite que quelques fois par seconde,
##   à tour de rôle entre zombies (voir main.gd). Le déplacement, lui, est
##   fait à chaque image avec la dernière direction connue.
## - Les zombies viennent de la réserve (Pool) : jamais créés en plein combat.

const MAX_HP := 3
const HEAD_HEIGHT := 1.55
const ATTACK_RANGE := 1.1
const GRAVITY := 9.8

static var active: Array[Zombie] = []
static var _body_mesh: ArrayMesh

var hp := MAX_HP
var speed := 1.4
var _dir := Vector3.ZERO
var _dist := 99.0
var _target: Node3D
var _phase := 0.0
var _flinch := 0.0
var _attack_cd := 0.0
var _visual: MeshInstance3D
var _growl_t := 0.0


static func create() -> Zombie:
	var z := Zombie.new()
	z.collision_layer = 4          # couche 3 : ennemis
	z.collision_mask = 1 | 4       # monde + autres ennemis
	var shape := CapsuleShape3D.new()
	shape.radius = 0.3
	shape.height = 1.8
	var cs := CollisionShape3D.new()
	cs.shape = shape
	cs.position = Vector3(0, 0.9, 0)
	z.add_child(cs)
	z._visual = MeshInstance3D.new()
	z._visual.mesh = _get_body_mesh()
	z._visual.visibility_range_end = 40.0
	z.add_child(z._visual)
	return z


func on_take() -> void:
	hp = MAX_HP
	velocity = Vector3.ZERO
	_flinch = 0.0
	_attack_cd = 1.0
	_dist = 99.0
	_dir = Vector3.ZERO
	_growl_t = randf_range(1.0, 6.0)
	speed = randf_range(0.9, 2.1)
	_phase = randf() * TAU
	_visual.rotation = Vector3.ZERO
	_target = get_tree().get_first_node_in_group("player") as Node3D
	active.append(self)


func on_release() -> void:
	active.erase(self)


## Appelé à tour de rôle, quelques fois par seconde.
func think() -> void:
	if _target == null:
		return
	var to := _target.global_position - global_position
	to.y = 0.0
	_dist = to.length()
	_dir = to / _dist if _dist > 0.01 else Vector3.ZERO


func _physics_process(delta: float) -> void:
	_phase += delta * speed * 3.0
	_flinch = maxf(0.0, _flinch - delta * 2.5)
	_attack_cd -= delta
	_growl_t -= delta
	if _growl_t <= 0.0:
		_growl_t = randf_range(3.0, 8.0)
		if _dist < 18.0:
			Sons.play(&"grogne", global_position + Vector3(0, 1.6, 0), -2.0, 0.15)

	var move := _dir * speed * (1.0 - _flinch)
	if _dist < ATTACK_RANGE:
		move = Vector3.ZERO
		if _attack_cd <= 0.0 and _target and _target.has_method("hurt"):
			_target.call("hurt", 10)
			Sons.play(&"grogne", global_position + Vector3(0, 1.6, 0), 2.0, 0.1)
			_attack_cd = 1.3
	velocity.x = move.x
	velocity.z = move.z
	if is_on_floor():
		velocity.y = -0.1
	else:
		velocity.y -= GRAVITY * delta
	move_and_slide()

	if _dir != Vector3.ZERO:
		rotation.y = lerp_angle(rotation.y, atan2(-_dir.x, -_dir.z), 4.0 * delta)
	# Démarche titubante + recul quand il est touché.
	_visual.rotation.z = sin(_phase) * 0.12
	_visual.rotation.x = -0.6 * _flinch + 0.08 * sin(_phase * 0.5)


## Appelé par l'arme quand une balle touche.
func hit(pos: Vector3, dir: Vector3) -> void:
	var headshot := pos.y - global_position.y > HEAD_HEIGHT
	hp -= MAX_HP if headshot else 1
	_flinch = 1.0
	Gore.blood(pos, dir, headshot)
	Sons.play(&"chair", pos, 0.0, 0.12)
	if hp <= 0:
		_die(pos, dir)


func _die(pos: Vector3, dir: Vector3) -> void:
	Gore.blood(pos, dir, true)
	Gore.stain(global_position)
	Sons.play(&"mort", global_position + Vector3(0, 1.4, 0), 2.0, 0.1)
	Pool.release(self)


# --- Fabrication du corps (une seule fois pour tous les zombies) ---

static func _get_body_mesh() -> ArrayMesh:
	if _body_mesh:
		return _body_mesh
	var torso := CapsuleMesh.new()
	torso.radius = 0.24
	torso.height = 1.0
	var head := SphereMesh.new()
	head.radius = 0.15
	head.height = 0.32
	var limb := BoxMesh.new()
	limb.size = Vector3(0.09, 0.09, 0.62)
	var leg := BoxMesh.new()
	leg.size = Vector3(0.13, 0.85, 0.13)
	var wound := BoxMesh.new()
	wound.size = Vector3(0.16, 0.22, 0.06)
	var eye := SphereMesh.new()
	eye.radius = 0.025
	eye.height = 0.05
	eye.radial_segments = 8
	eye.rings = 4

	var tilt := Basis(Vector3.RIGHT, 0.25)
	var skin := [
		[torso, Transform3D(tilt, Vector3(0, 1.1, 0))],
		[head, Transform3D(Basis(Vector3.FORWARD, 0.3), Vector3(0.03, 1.7, -0.1))],
		[limb, Transform3D(Basis(Vector3.RIGHT, 0.2), Vector3(-0.3, 1.35, -0.32))],
		[limb, Transform3D(Basis(Vector3.RIGHT, -0.1), Vector3(0.3, 1.3, -0.3))],
		[leg, Transform3D(Basis(), Vector3(-0.13, 0.42, 0))],
		[leg, Transform3D(Basis(), Vector3(0.13, 0.42, 0.05))],
	]
	var flesh := [
		[wound, Transform3D(tilt, Vector3(0.08, 1.2, -0.24))],
		[wound, Transform3D(Basis(), Vector3(-0.05, 1.82, -0.02))],
	]
	var eyes := [
		[eye, Transform3D(Basis(), Vector3(-0.05, 1.73, -0.23))],
		[eye, Transform3D(Basis(), Vector3(0.08, 1.72, -0.22))],
	]
	_body_mesh = ArrayMesh.new()
	_merge_into(_body_mesh, skin, Kit.mat_skin)
	_merge_into(_body_mesh, flesh, Kit.mat_flesh)
	_merge_into(_body_mesh, eyes, Kit.mat_eye)
	return _body_mesh


static func _merge_into(target: ArrayMesh, parts: Array, mat: Material) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for part: Array in parts:
		var m: Mesh = part[0]
		var xf: Transform3D = part[1]
		st.append_from(m, 0, xf)
	st.commit(target)
	target.surface_set_material(target.get_surface_count() - 1, mat)
