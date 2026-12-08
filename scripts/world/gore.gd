class_name Gore
## Effets gore : giclées de sang, flaques, poussière d'impact.
##
## Les particules sont calculées par le PROCESSEUR (CPUParticles3D) : le GPU
## n'a qu'à dessiner une poignée de petits cubes en un seul appel.
## Tout vient de la réserve (Pool) : rien n'est créé en plein combat.
##
## v30 (plus réaliste) : gouttes étirées dans le sens de leur vitesse au lieu
## de petits cubes, nuage de sang fin, éclaboussures sur le mur derrière le
## monstre touché (le sang qui ressort), flaques qui s'étalent sous les corps,
## 4 formes de taches différentes. Toujours le même shader pour tout le sang
## (montré par la vitrine au début du niveau) : aucun à-coup.

const MAX_STAINS := 40
const MAX_SPLATS := 30         # éclaboussures sur les murs
const SPLAT_REACH := 2.6       # le sang qui ressort atteint un mur jusqu'à 2,6 m

static var _stains: Array[Node3D] = []
static var _splats: Array[Node3D] = []
static var _inited := false
static var mat_drop: StandardMaterial3D        # gouttes (sang frais, brillant)
static var mat_mist: StandardMaterial3D        # nuage fin
static var mats_splat: Array[StandardMaterial3D] = []   # 4 formes de taches
static var mesh_drop: SphereMesh
static var mesh_mist: QuadMesh
static var mesh_splat: QuadMesh


static func init() -> void:
	if _inited:
		return
	_inited = true
	mat_drop = StandardMaterial3D.new()
	mat_drop.albedo_color = Color(0.32, 0.0, 0.01)
	mat_drop.roughness = 0.12
	mat_drop.metallic_specular = 0.9
	mesh_drop = SphereMesh.new()
	mesh_drop.radius = 0.012
	mesh_drop.height = 0.05          # goutte allongée (alignée sur sa vitesse)
	mesh_drop.radial_segments = 6
	mesh_drop.rings = 3
	mesh_drop.material = mat_drop
	mat_mist = StandardMaterial3D.new()
	mat_mist.albedo_color = Color(0.35, 0.01, 0.01, 0.55)
	mat_mist.albedo_texture = Kit.mat_blood.albedo_texture
	mat_mist.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat_mist.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat_mist.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat_mist.vertex_color_use_as_albedo = true
	mesh_mist = QuadMesh.new()
	mesh_mist.size = Vector2(0.3, 0.3)
	mesh_mist.material = mat_mist
	for i in 4:
		var m := Kit.mat_blood.duplicate() as StandardMaterial3D
		m.albedo_texture = Kit._splat_tex(128, 31 + i * 17)
		m.albedo_color = Color(0.3, 0.0, 0.01).darkened(0.15 * i)
		mats_splat.append(m)
	mesh_splat = QuadMesh.new()
	mesh_splat.size = Vector2(1.0, 1.0)


static func blood(pos: Vector3, dir: Vector3, big: bool) -> void:
	var p := Pool.take(&"blood_big" if big else &"blood_small") as CPUParticles3D
	p.global_position = pos
	# Le sang gicle surtout vers l'arrière du monstre (là où la balle ressort)
	# et un peu vers le haut : plus jamais de goutte collée devant les yeux
	# (v31). Les éclaboussures au visage, c'est sang_visage.gd.
	p.direction = (dir * 0.8 + Vector3.UP * 0.35).normalized() if dir.length() > 0.1 else Vector3.UP
	p.restart()
	var mist := p.get_node_or_null("Brume") as CPUParticles3D
	if mist:
		mist.direction = p.direction
		mist.restart()
	# Le sang qui ressort derrière : éclaboussure sur le mur s'il est assez près.
	if dir.length() > 0.1:
		var space := p.get_world_3d().direct_space_state
		var q := PhysicsRayQueryParameters3D.create(pos, pos + dir.normalized() * SPLAT_REACH, 1)
		var hit := space.intersect_ray(q)
		if not hit.is_empty():
			splat(hit["position"], hit["normal"], 0.5 if big else 0.3)
	# Quelques gouttes au sol, juste en dessous.
	if big or randf() < 0.4:
		stain(pos + Vector3(randf_range(-0.4, 0.4), 0, randf_range(-0.4, 0.4)), 0.35)


## Éclaboussure collée sur un mur (ou un pilier, une caisse...).
static func splat(pos: Vector3, normal: Vector3, size: float) -> void:
	if _splats.size() >= MAX_SPLATS:
		Pool.release(_splats.pop_front())
	var s := Pool.take(&"splat") as MeshInstance3D
	s.material_override = mats_splat[randi() % mats_splat.size()]
	var up := Vector3.UP if absf(normal.y) < 0.9 else Vector3.FORWARD
	s.global_transform = Transform3D(Basis.looking_at(-normal, up), pos + normal * 0.012)
	s.rotate_object_local(Vector3.BACK, randf() * TAU)
	var k := size * randf_range(0.7, 1.4)
	s.scale = Vector3(k, k, 1)
	_splats.append(s)


static func impact(pos: Vector3, normal: Vector3) -> void:
	var p := Pool.take(&"dust") as CPUParticles3D
	p.global_position = pos + normal * 0.02
	p.direction = normal
	p.restart()


## Tache au sol. taille 1 = flaque sous un corps : elle s'étale en 4 s.
static func stain(pos: Vector3, taille: float = 1.0) -> void:
	if _stains.size() >= MAX_STAINS:
		Pool.release(_stains.pop_front())
	var s := Pool.take(&"stain") as MeshInstance3D
	s.material_override = mats_splat[randi() % mats_splat.size()]
	s.global_position = Vector3(pos.x, 0.012 + 0.001 * (_stains.size() % 5), pos.z)
	s.rotation = Vector3(0, randf() * TAU, 0)
	var k := randf_range(0.8, 1.6) * taille
	if taille >= 1.0:
		s.scale = Vector3(k * 0.25, 1, k * 0.25)
		if s.has_meta("tw") and (s.get_meta("tw") as Tween).is_valid():
			(s.get_meta("tw") as Tween).kill()
		var tw := s.create_tween()
		s.set_meta("tw", tw)
		tw.tween_property(s, "scale", Vector3(k, 1, k), 4.0).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	else:
		s.scale = Vector3(k, 1, k)
	_stains.append(s)


# --- Fabriques utilisées par Pool.register (voir main.gd) ---

static func make_blood(amount: int, speed: float) -> CPUParticles3D:
	init()
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.emitting = false
	p.amount = amount
	p.lifetime = 0.9
	p.explosiveness = 0.95
	p.local_coords = false
	p.mesh = mesh_drop
	p.particle_flag_align_y = true     # la goutte s'étire dans le sens où elle vole
	p.spread = 40.0
	p.initial_velocity_min = speed * 0.4
	p.initial_velocity_max = speed
	p.gravity = Vector3(0, -9.8, 0)
	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.8
	var c := Curve.new()
	c.add_point(Vector2(0, 1))
	c.add_point(Vector2(0.7, 0.8))
	c.add_point(Vector2(1, 0))
	p.scale_amount_curve = c
	p.finished.connect(func() -> void: Pool.release(p))
	# Nuage fin qui reste une fraction de seconde (quelques quads seulement).
	var m := CPUParticles3D.new()
	m.name = "Brume"
	m.one_shot = true
	m.emitting = false
	m.amount = 5 if amount < 50 else 9
	m.lifetime = 0.45
	m.explosiveness = 1.0
	m.local_coords = false
	m.mesh = mesh_mist
	m.spread = 30.0
	m.initial_velocity_min = 0.3
	m.initial_velocity_max = 1.2
	m.gravity = Vector3(0, -1.0, 0)
	m.scale_amount_min = 0.6
	m.scale_amount_max = 1.6 if amount < 50 else 2.6
	m.angle_min = 0.0
	m.angle_max = 360.0
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	m.color_ramp = g
	p.add_child(m)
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
	init()
	var s := MeshInstance3D.new()
	s.mesh = Kit.mesh_stain
	s.material_override = mats_splat[0]
	s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	s.visibility_range_end = 30.0
	return s


static func make_splat() -> MeshInstance3D:
	init()
	var s := MeshInstance3D.new()
	s.mesh = mesh_splat
	s.material_override = mats_splat[0]
	s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	s.visibility_range_end = 25.0
	return s
