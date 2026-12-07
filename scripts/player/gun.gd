class_name Gun
extends Node3D
## Pistolet "hitscan" : la balle est un simple rayon (instantané).
## Bien moins coûteux qu'un projectile physique, idéal pour le Quest.

const RANGE := 60.0
const FIRE_DELAY := 0.12
const MASK := 1 | 4  # monde + ennemis

var shooter: CollisionObject3D
var muzzle: Marker3D
var _flash: MeshInstance3D
var _light: OmniLight3D
var _flash_t := 0.0
var _cooldown := 0.0
var _model: Node3D


func _ready() -> void:
	_model = Node3D.new()
	add_child(_model)
	_part(Vector3(0.04, 0.09, 0.2), Vector3(0, 0, 0), 0.0)        # carcasse
	_part(Vector3(0.028, 0.028, 0.16), Vector3(0, 0.025, -0.17), 0.0) # canon
	_part(Vector3(0.035, 0.12, 0.05), Vector3(0, -0.08, 0.06), 0.3)   # crosse
	# Points de visée lumineux (comme du tritium).
	_part(Vector3(0.008, 0.008, 0.008), Vector3(0, 0.05, -0.24), 0.0, Kit.mat_sight)
	_part(Vector3(0.008, 0.008, 0.008), Vector3(-0.012, 0.05, 0.08), 0.0, Kit.mat_sight)
	_part(Vector3(0.008, 0.008, 0.008), Vector3(0.012, 0.05, 0.08), 0.0, Kit.mat_sight)

	muzzle = Marker3D.new()
	muzzle.position = Vector3(0, 0.025, -0.26)
	add_child(muzzle)

	var q := QuadMesh.new()
	q.size = Vector2(0.14, 0.14)
	q.material = Kit.mat_flash
	_flash = MeshInstance3D.new()
	_flash.mesh = q
	_flash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_flash.visible = false
	muzzle.add_child(_flash)

	_light = OmniLight3D.new()
	_light.light_color = Color(1.0, 0.7, 0.35)
	_light.light_energy = 2.5
	_light.omni_range = 5.0
	_light.shadow_enabled = false
	_light.visible = false
	muzzle.add_child(_light)


func _part(size: Vector3, pos: Vector3, tilt: float, mat: Material = null) -> void:
	var m := BoxMesh.new()
	m.size = size
	m.material = mat if mat else Kit.mat_metal
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.position = pos
	mi.rotation.x = tilt
	_model.add_child(mi)


func _process(delta: float) -> void:
	_cooldown -= delta
	if _flash_t > 0.0:
		_flash_t -= delta
		if _flash_t <= 0.0:
			_flash.visible = false
			_light.visible = false
	# Le recul revient doucement.
	_model.rotation.x = lerpf(_model.rotation.x, 0.0, 12.0 * delta)
	_model.position.z = lerpf(_model.position.z, 0.0, 12.0 * delta)


## Tire. Renvoie true si le coup est parti.
func fire() -> bool:
	if _cooldown > 0.0:
		return false
	_cooldown = FIRE_DELAY
	_flash.visible = true
	_light.visible = true
	_flash.rotation.z = randf() * TAU
	_flash_t = 0.05
	_model.rotation.x = 0.25
	_model.position.z = 0.04

	Sons.play(&"tir", muzzle.global_position, 0.0, 0.05)
	Zombie.alert(muzzle.global_position, 14.0)
	var from := muzzle.global_position
	var dir := -muzzle.global_basis.z
	var query := PhysicsRayQueryParameters3D.create(from, from + dir * RANGE, MASK)
	# Tir à bout portant : le canon peut être DANS le zombie, il faut quand même le toucher.
	query.hit_from_inside = true
	if shooter:
		var ex: Array[RID] = [shooter.get_rid()]
		query.exclude = ex
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		var col: Object = hit["collider"]
		var pos: Vector3 = hit["position"]
		if col and col.has_method("hit"):
			col.call("hit", pos, dir)
			# Tir à bout portant : le sang gicle jusqu'au visage.
			var d := pos.distance_to(from)
			if d < 2.5 and shooter and shooter.has_method("blood_face") and randf() < 0.35:
				shooter.call("blood_face", 0.1 + 0.3 * (1.0 - d / 2.5), pos)
		else:
			Gore.impact(pos, hit["normal"])
			Sons.play(&"ricochet", pos, -6.0, 0.15)
	return true
