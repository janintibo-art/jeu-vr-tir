class_name Gun
extends Node3D
## Pistolet "hitscan" : la balle est un simple rayon (instantané).
## Bien moins coûteux qu'un projectile physique, idéal pour le Quest.

const RANGE := 60.0
const FIRE_DELAY := 0.12
const MASK := 1 | 4  # monde + ennemis
const MAG := 12      # balles par chargeur
const RELOAD_TIME := 1.1

var shooter: CollisionObject3D
var muzzle: Marker3D
var _flash: MeshInstance3D
var _light: OmniLight3D
var _flash_t := 0.0
var _cooldown := 0.0
var _model: Node3D
var _slide: MeshInstance3D   # culasse : recule à chaque tir, reste ouverte à vide
var _slide_z := 0.0
var ammo := MAG
var reloading := false
var _reload_t := 0.0
var _count: Label3D
var _shown := -1
## Appelé quand on tire à vide (pour afficher l'aide au rechargement).
var on_empty := Callable()
## Cible sans collision physique (la Bête du grand huit) : reçoit le départ de
## la balle, sa direction et la distance du mur ; renvoie true si elle a touché.
static var cible := Callable()


func _ready() -> void:
	_model = Node3D.new()
	add_child(_model)
	# Modèle détaillé (v30, armes3d.gd) : carcasse + crosse + canon, et la
	# culasse à part (points de visée lumineux comme du tritium).
	Armes3D.init()
	var body := MeshInstance3D.new()
	body.mesh = Armes3D.pistolet
	body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_model.add_child(body)
	_slide = MeshInstance3D.new()
	_slide.mesh = Armes3D.culasse
	_slide.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_model.add_child(_slide)
	# Petite lumière douce au-dessus de l'arme (v31) : sans elle, le pistolet
	# n'était qu'une silhouette noire dans les caves. Portée 45 cm : elle
	# n'éclaire que l'arme et la main, sans ombre (presque gratuit).
	var glow := OmniLight3D.new()
	glow.position = Vector3(0.07, 0.13, 0.1)
	glow.omni_range = 0.45
	glow.light_energy = 0.45
	glow.light_color = Color(0.85, 0.82, 0.78)
	glow.shadow_enabled = false
	glow.light_specular = 0.6
	_model.add_child(glow)

	# Compteur de balles à l'arrière, au-dessus de la crosse (face au tireur).
	_count = Label3D.new()
	_count.font_size = 32
	_count.pixel_size = 0.0005
	_count.outline_size = 4
	_count.modulate = Color(0.55, 1.0, 0.6)
	_count.position = Vector3(0, 0.082, 0.075)
	_model.add_child(_count)
	_update_count()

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
	if reloading:
		# Rechargement : l'arme bascule sur le côté puis revient.
		_reload_t -= delta
		var k := sin(clampf(1.0 - _reload_t / RELOAD_TIME, 0.0, 1.0) * PI)
		_model.rotation.z = k * 0.9
		_model.rotation.x = -k * 0.3
		if _reload_t <= 0.0:
			reloading = false
			ammo = MAG
			_model.rotation.z = 0.0
			Sons.play(&"ricochet", global_position, -10.0, 0.2)
	# Culasse : revient vite en place, sauf à vide (elle reste ouverte).
	var want := 0.035 if ammo <= 0 and not reloading else 0.0
	_slide_z = want if want > _slide_z else lerpf(_slide_z, want, 30.0 * delta)
	_slide.position.z = _slide_z
	if not reloading:
		# Le recul revient doucement.
		_model.rotation.x = lerpf(_model.rotation.x, 0.0, 12.0 * delta)
		_model.position.z = lerpf(_model.position.z, 0.0, 12.0 * delta)
	_update_count()


func _update_count() -> void:
	var v := -2 if reloading else ammo
	if v == _shown:
		return
	_shown = v
	_count.text = "..." if reloading else str(ammo)
	_count.modulate = Color(1.0, 0.25, 0.15) if ammo <= 3 and not reloading else Color(0.55, 1.0, 0.6)


## Recharge (si le chargeur n'est pas plein). Renvoie true si ça commence.
func reload() -> bool:
	if reloading or ammo >= MAG:
		return false
	reloading = true
	_reload_t = RELOAD_TIME
	Sons.play(&"ricochet", global_position, -14.0, 0.35)
	return true


## Chargeur plein, tout de suite (nouveau niveau, après la mort).
func refill() -> void:
	reloading = false
	ammo = MAG
	_model.rotation = Vector3.ZERO


## Tire. Renvoie true si le coup est parti.
func fire() -> bool:
	if _cooldown > 0.0 or reloading:
		return false
	_cooldown = FIRE_DELAY
	if ammo <= 0:
		# À vide : juste un clic.
		Sons.play(&"ricochet", muzzle.global_position, -20.0, 0.4)
		_model.rotation.x = 0.05
		if on_empty.is_valid():
			on_empty.call()
		return false
	ammo -= 1
	_flash.visible = true
	_light.visible = true
	_flash.rotation.z = randf() * TAU
	_flash_t = 0.05
	_slide_z = 0.035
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
	var wall := from.distance_to(hit["position"]) if not hit.is_empty() else RANGE
	if cible.is_valid() and cible.call(from, dir, wall):
		return true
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
