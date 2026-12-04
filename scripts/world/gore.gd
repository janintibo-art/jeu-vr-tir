class_name Gore
## Effets gore : giclées de sang, flaques, poussière d'impact.
##
## Les particules sont calculées par le PROCESSEUR (CPUParticles3D) : le GPU
## n'a qu'à dessiner une poignée de petits cubes en un seul appel.
## Tout vient de la réserve (Pool) : rien n'est créé en plein combat.

const MAX_STAINS := 40

static var _stains: Array[Node3D] = []


static func blood(pos: Vector3, dir: Vector3, big: bool) -> void:
	var p := Pool.take(&"blood_big" if big else &"blood_small") as CPUParticles3D
	p.global_position = pos
	# Le sang gicle vers le tireur et un peu vers le haut.
	p.direction = (-dir + Vector3.UP * 0.4).normalized()
	p.restart()


static func impact(pos: Vector3, normal: Vector3) -> void:
	var p := Pool.take(&"dust") as CPUParticles3D
	p.global_position = pos + normal * 0.02
	p.direction = normal
	p.restart()


static func stain(pos: Vector3) -> void:
	if _stains.size() >= MAX_STAINS:
		Pool.release(_stains.pop_front())
	var s := Pool.take(&"stain") as Node3D
	s.global_position = Vector3(pos.x, 0.012, pos.z)
	s.rotation = Vector3(0, randf() * TAU, 0)
	var k := randf_range(0.8, 1.6)
	s.scale = Vector3(k, 1, k)
	_stains.append(s)


# --- Fabriques utilisées par Pool.register (voir main.gd) ---

static func make_blood(amount: int, speed: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.emitting = false
	p.amount = amount
	p.lifetime = 0.9
	p.explosiveness = 0.95
	p.local_coords = false
	p.mesh = Kit.mesh_gib
	p.spread = 40.0
	p.initial_velocity_min = speed * 0.4
	p.initial_velocity_max = speed
	p.gravity = Vector3(0, -9.8, 0)
	p.scale_amount_min = 0.6
	p.scale_amount_max = 2.2
	p.finished.connect(func() -> void: Pool.release(p))
	return p


static func make_dust() -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.emitting = false
	p.amount = 10
	p.lifetime = 0.5
	p.explosiveness = 1.0
	p.local_coords = false
	var m := BoxMesh.new()
	m.size = Vector3(0.025, 0.025, 0.025)
	m.material = Kit.mat_debris
	p.mesh = m
	p.spread = 50.0
	p.initial_velocity_min = 1.0
	p.initial_velocity_max = 3.0
	p.gravity = Vector3(0, -6.0, 0)
	p.finished.connect(func() -> void: Pool.release(p))
	return p


static func make_stain() -> MeshInstance3D:
	var s := MeshInstance3D.new()
	s.mesh = Kit.mesh_stain
	s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	s.visibility_range_end = 30.0
	return s
