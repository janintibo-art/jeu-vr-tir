class_name Hache
extends Node3D
## La hache : arme de corps à corps, silencieuse (elle ne réveille personne).
##
## - En VR : on frappe pour de vrai. À chaque image, on regarde où est passé
##   le tranchant depuis l'image d'avant (2 petits rayons) ; si la main va
##   assez vite et que le trajet traverse un monstre, il est touché. Plus le
##   geste est rapide, plus le coup fait mal.
## - À l'écran (et en mode test) : clic = coup de hache animé devant soi.
##
## Coût : 2 rayons par image quand la main bouge vite, rien sinon.

const MASK := 1 | 4             # monde + ennemis
const MIN_SPEED := 2.2          # m/s : en dessous, ce n'est pas un coup
const HARD_SPEED := 4.5         # m/s : au-dessus, coup très fort
const COOLDOWN := 0.3
const SWING_TIME := 0.42
const REACH := 2.0              # portée du coup à l'écran

var shooter: CollisionObject3D
var vr := false
## Appelé quand la hache touche (vibration de la manette).
var on_hit := Callable()

var _pivot: Node3D
var _edge: Marker3D             # milieu du tranchant
var _mid: Marker3D              # milieu du manche
var _prev_edge := Vector3.ZERO
var _prev_mid := Vector3.ZERO
var _has_prev := false
var _cd := 0.0
var _swing_t := -1.0            # >= 0 : coup animé en cours (écran)
var _struck := false

static var _mat_wood: StandardMaterial3D
static var _mat_blade: StandardMaterial3D


func _ready() -> void:
	if _mat_wood == null:
		_mat_wood = StandardMaterial3D.new()
		_mat_wood.albedo_color = Color(0.36, 0.23, 0.13)
		_mat_wood.albedo_texture = Kit.mat_skin.albedo_texture
		_mat_wood.roughness = 0.8
		_mat_blade = StandardMaterial3D.new()
		_mat_blade.albedo_color = Color(0.62, 0.6, 0.58)
		_mat_blade.metallic = 0.8
		_mat_blade.roughness = 0.35
		# Un peu de sang séché sur la lame, et un léger éclat pour la voir dans le noir.
		_mat_blade.albedo_texture = Kit.mat_skin.albedo_texture
		_mat_blade.emission_enabled = true
		_mat_blade.emission = Color(0.07, 0.06, 0.06)
	# Le manche part de la main vers l'avant et vers le haut ; le tranchant
	# regarde vers l'avant-bas (le sens du coup).
	_pivot = Node3D.new()
	_pivot.rotation.x = 0.9
	add_child(_pivot)
	_part(Vector3(0.035, 0.035, 0.56), Vector3(0, 0, -0.21), _mat_wood)               # manche
	_part(Vector3(0.045, 0.045, 0.06), Vector3(0, 0, 0.05), _mat_wood)                # pommeau
	_part(Vector3(0.022, 0.2, 0.13), Vector3(0, -0.08, -0.47), _mat_blade)            # fer
	_part(Vector3(0.012, 0.07, 0.24), Vector3(0, -0.2, -0.47), _mat_blade)            # tranchant
	_part(Vector3(0.04, 0.05, 0.08), Vector3(0, 0.04, -0.47), _mat_blade)             # talon
	_edge = Marker3D.new()
	_edge.position = Vector3(0, -0.21, -0.47)
	_pivot.add_child(_edge)
	_mid = Marker3D.new()
	_mid.position = Vector3(0, -0.05, -0.3)
	_pivot.add_child(_mid)


func _part(size: Vector3, pos: Vector3, mat: Material) -> void:
	var m := BoxMesh.new()
	m.size = size
	m.material = mat
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_pivot.add_child(mi)


## On sort la hache (ou on la range) : le suivi du geste repart de zéro.
func set_active(on: bool) -> void:
	visible = on
	_has_prev = false
	_swing_t = -1.0
	if _pivot:
		_pivot.rotation.x = 0.9


## Coup animé (écran, mode test). Renvoie true si le coup part.
func swing() -> bool:
	if _swing_t >= 0.0 or _cd > 0.0:
		return false
	_swing_t = 0.0
	_struck = false
	Sons.play(&"hache", global_position, -4.0, 0.12)
	return true


func _physics_process(delta: float) -> void:
	_cd -= delta
	if not visible:
		return
	if _swing_t >= 0.0:
		_animate_swing(delta)
	if vr:
		_track_hand(delta)


## Écran : on lève (0,1 s), on abat (0,12 s), on revient.
func _animate_swing(delta: float) -> void:
	_swing_t += delta
	var t := _swing_t
	if t < 0.1:
		_pivot.rotation.x = lerpf(0.9, 1.9, t / 0.1)
	elif t < 0.22:
		_pivot.rotation.x = lerpf(1.9, -0.5, (t - 0.1) / 0.12)
		if not _struck and t > 0.16:
			_struck = true
			_strike_ahead()
	elif t < SWING_TIME:
		_pivot.rotation.x = lerpf(-0.5, 0.9, (t - 0.22) / (SWING_TIME - 0.22))
	else:
		_pivot.rotation.x = 0.9
		_swing_t = -1.0
		_cd = 0.1


## Le coup à l'écran : un rayon droit devant la caméra, sinon une petite
## sphère devant soi (pour ne pas rater un chien au ras du sol).
func _strike_ahead() -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var from := cam.global_position
	var fwd := -cam.global_basis.z
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(from, from + fwd * REACH, MASK)
	q.hit_from_inside = true
	q.exclude = _exclude()
	var hit := space.intersect_ray(q)
	if not hit.is_empty() and hit["collider"] and (hit["collider"] as Object).has_method("hit"):
		_deal(hit["collider"], hit["position"], fwd, 2)
		return
	var sphere := SphereShape3D.new()
	sphere.radius = 0.6
	var sq := PhysicsShapeQueryParameters3D.new()
	sq.shape = sphere
	var flat := Vector3(fwd.x, 0, fwd.z).normalized()
	sq.transform = Transform3D(Basis(), from + flat * 1.1 + Vector3(0, -0.7, 0))
	sq.collision_mask = 4
	sq.exclude = _exclude()
	for r: Dictionary in space.intersect_shape(sq, 4):
		var col: Object = r["collider"]
		if col and col.has_method("hit"):
			var p: Vector3 = (col as Node3D).global_position + Vector3(0, 0.6, 0)
			if col.has_method("aim_point"):
				p = col.call("aim_point")
			_deal(col, p, fwd, 2)
			return
	if not hit.is_empty():
		Gore.impact(hit["position"], hit["normal"])
		Sons.play(&"ricochet", hit["position"], -8.0, 0.2)


## VR : on suit le tranchant d'une image à l'autre.
func _track_hand(delta: float) -> void:
	var e := _edge.global_position
	var m := _mid.global_position
	if not _has_prev:
		_prev_edge = e
		_prev_mid = m
		_has_prev = true
		return
	var speed := (e - _prev_edge).length() / maxf(delta, 0.001)
	if speed > MIN_SPEED and _cd <= 0.0:
		var power := 3 if speed > HARD_SPEED else 2
		var dir := (e - _prev_edge).normalized()
		var space := get_world_3d().direct_space_state
		for seg: Array in [[_prev_edge, e], [_prev_mid, m]]:
			var a: Vector3 = seg[0]
			var b: Vector3 = seg[1]
			var q := PhysicsRayQueryParameters3D.create(a, b + (b - a).normalized() * 0.05, MASK)
			q.hit_from_inside = true
			q.exclude = _exclude()
			var hit := space.intersect_ray(q)
			if hit.is_empty():
				continue
			var col: Object = hit["collider"]
			if col and col.has_method("hit"):
				_deal(col, hit["position"], dir, power)
			else:
				# La lame tape un mur : étincelles, petite vibration.
				Gore.impact(hit["position"], hit["normal"])
				Sons.play(&"ricochet", hit["position"], -10.0, 0.2)
				_cd = COOLDOWN
				if on_hit.is_valid():
					on_hit.call(0.3)
			break
	_prev_edge = e
	_prev_mid = m


func _deal(col: Object, pos: Vector3, dir: Vector3, power: int) -> void:
	col.call("hit", pos, dir, power)
	Sons.play(&"chair", pos, 4.0, 0.15)
	# Un coup de hache, ça gicle : sang sur le visage.
	if shooter and shooter.has_method("blood_face"):
		shooter.call("blood_face", 0.45 if power < 3 else 0.7, pos)
	_cd = COOLDOWN
	if on_hit.is_valid():
		on_hit.call(0.9)


func _exclude() -> Array[RID]:
	var ex: Array[RID] = []
	if shooter:
		ex.append(shooter.get_rid())
	return ex
