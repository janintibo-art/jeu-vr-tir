class_name Boss
extends CharacterBody3D
## Le boss final : le Gardien, un géant de plus de 5 m tiré du zombie de Tibo.
##
## Phase 1 : son corps est trop dur, les balles ricochent. Trois pustules
##           lumineuses (poitrine, avant-bras) sont ses points faibles :
##           il faut les crever toutes.
## Phase 2 : il entre en rage. Il court, crache de l'acide en éventail et
##           appelle des zombies. Sa tête s'illumine : c'est là qu'il faut tirer.
## Attaque : il frappe le sol ; près de lui, l'onde de choc blesse.
##
## Pour rester fluide : même modèle et mêmes animations que les zombies
## (rien de nouveau à charger), points faibles = 4 petites sphères de
## collision qui suivent les os, une barre de vie faite de 2 boîtes.
## Son état (phase, points de vie) est gardé par le donjon : si on quitte
## l'arène, il revient comme on l'a laissé.

const SIZE := 3.1
const SPEED_1 := 1.1
const SPEED_2 := 2.5
const SLAM_RANGE := 3.2        # il frappe quand on est à moins de 3,2 m
const SLAM_HURT := 3.9         # l'onde de choc blesse jusqu'à 3,9 m
const SLAM_DMG := 20
const PUSTULE_HP := 5
const HEAD_HP := 20
const GRAVITY := 9.8

static var current: Boss
# Le boss change selon le niveau (champ "boss_nom", "boss_peau", "boss_lueur").
static var titre := "Le Gardien"
static var peau := Color(0.55, 0.42, 0.45)
static var lueur := Color(0.06, 0.0, 0.0)
static var rage := Color(0.25, 0.0, 0.0)
static var _mat_skin: StandardMaterial3D
static var _mat_weak: StandardMaterial3D
static var _mesh_weak: SphereMesh

var donjon: Donjon
var zone := -1
var phase := 1
var dead := false
var state := {}                # gardé par le donjon entre deux chargements
var _model: Node3D
var _anim: AnimationPlayer
var _names := {}
var _weak: Array = []          # [WeakPoint] pustules
var _head: WeakPoint
var _busy_t := 0.0
var _slam_cd := 2.0
var _spit_cd := 4.0
var _summon_cd := 8.0
var _hint_t := 0.0
var _roared := false
var _bar_fill: MeshInstance3D
var _bar_root: Node3D
var _time := 0.0


## Point faible : une petite sphère de collision qui suit un os.
## Le pistolet appelle hit() dessus comme sur un zombie.
class WeakPoint extends StaticBody3D:
	var boss: Boss
	var follow: Node3D
	var offset := Vector3.ZERO
	var hp := 0
	var mesh: MeshInstance3D

	func hit(pos: Vector3, dir: Vector3, power: int = 1) -> void:
		boss._hit_weak(self, pos, dir, power)


static func _init_shared() -> void:
	if _mat_weak:
		return
	_mat_weak = StandardMaterial3D.new()
	_mat_weak.albedo_color = Color(0.85, 0.75, 0.2)
	_mat_weak.emission_enabled = true
	_mat_weak.emission = Color(0.9, 0.55, 0.05)
	_mat_weak.roughness = 0.2
	_mesh_weak = SphereMesh.new()
	_mesh_weak.radius = 0.28
	_mesh_weak.height = 0.5
	_mesh_weak.radial_segments = 12
	_mesh_weak.rings = 6
	_mesh_weak.material = _mat_weak


## Crée le Gardien. st : son état sauvegardé (vide la première fois).
static func spawn(d: Donjon, zi: int, pos: Vector3, st: Dictionary) -> Boss:
	_init_shared()
	var b := Boss.new()
	b.donjon = d
	b.zone = zi
	b.state = st
	b.collision_layer = 4
	b.collision_mask = 1
	var cap := CapsuleShape3D.new()
	cap.radius = 0.6
	cap.height = 1.7 * SIZE
	var cs := CollisionShape3D.new()
	cs.shape = cap
	cs.position.y = 0.85 * SIZE
	b.add_child(cs)
	d.add_child(b)
	b.global_position = pos
	b._build_model()
	b._build_bar()
	b.phase = int(st.get("phase", 1))
	var hps: Array = st.get("pustules", [PUSTULE_HP, PUSTULE_HP, PUSTULE_HP])
	for i in b._weak.size():
		var w: WeakPoint = b._weak[i]
		w.hp = int(hps[i]) if i < hps.size() else PUSTULE_HP
		if w.hp <= 0:
			b._kill_weak(w, false)
	b._head.hp = int(st.get("tete", HEAD_HP))
	if b.phase >= 2:
		b._enter_phase_2(false)
	b._play("Idle", 0.7)
	current = b
	return b


func _exit_tree() -> void:
	if current == self:
		current = null


func save_state() -> void:
	state["phase"] = phase
	var hps := []
	for w: WeakPoint in _weak:
		hps.append(w.hp)
	state["pustules"] = hps
	state["tete"] = _head.hp
	state["mort"] = dead


## Le modèle du zombie, en géant et plus sombre (on emprunte celui d'un zombie neuf).
func _build_model() -> void:
	var z := Zombie.create()
	_model = z._model
	_anim = z._anim
	_names = z._names
	z.remove_child(_model)
	z.free()
	add_child(_model)
	_model.scale = Vector3.ONE * Zombie._scale * SIZE
	_model.rotation.y = PI
	for mi: MeshInstance3D in _model.find_children("*", "MeshInstance3D", true, false):
		mi.visibility_range_end = 0.0
		if _mat_skin == null and mi.material_override is StandardMaterial3D:
			_mat_skin = (mi.material_override as StandardMaterial3D).duplicate() as StandardMaterial3D
			_mat_skin.emission_enabled = true
		if _mat_skin:
			_mat_skin.albedo_color = peau
			_mat_skin.emission = lueur
			mi.material_override = _mat_skin
	# Points faibles accrochés aux os (poitrine, avant-bras, tête).
	var skel: Skeleton3D = null
	var sk := _model.find_children("*", "Skeleton3D", true, false)
	if not sk.is_empty():
		skel = sk[0]
	var spots := [["Spine2", Vector3(0, 0.1, -0.55), Vector3(0, 3.2, -0.6)],
		["LeftForeArm", Vector3.ZERO, Vector3(-1.2, 2.6, 0.3)],
		["RightForeArm", Vector3.ZERO, Vector3(1.2, 2.6, 0.3)]]
	for s: Array in spots:
		_weak.append(_make_weak(skel, s[0], s[1], s[2], true))
	_head = _make_weak(skel, "Head", Vector3(0, 0.25, -0.1), Vector3(0, 4.3, -0.2), false)
	_head.collision_layer = 0
	_head.mesh.visible = false


func _make_weak(skel: Skeleton3D, bone: String, off: Vector3, fallback: Vector3, visible_now: bool) -> WeakPoint:
	var w := WeakPoint.new()
	w.boss = self
	w.top_level = true
	w.collision_layer = 4
	w.collision_mask = 0
	var shape := SphereShape3D.new()
	shape.radius = 0.36
	var cs := CollisionShape3D.new()
	cs.shape = shape
	w.add_child(cs)
	w.mesh = MeshInstance3D.new()
	w.mesh.mesh = _mesh_weak
	w.mesh.visible = visible_now
	w.add_child(w.mesh)
	w.offset = off
	var bi := -1
	if skel:
		for i in skel.get_bone_count():
			if skel.get_bone_name(i).ends_with(bone):
				bi = i
				break
	if bi >= 0:
		var att := BoneAttachment3D.new()
		att.bone_idx = bi
		skel.add_child(att)
		w.follow = att
	else:
		# Os introuvable : position fixe sur le corps.
		var n := Node3D.new()
		n.position = fallback
		add_child(n)
		w.follow = n
		w.offset = Vector3.ZERO
	add_child(w)
	return w


func _build_bar() -> void:
	_bar_root = Node3D.new()
	_bar_root.position.y = 2.1 * SIZE
	add_child(_bar_root)
	var back := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(2.4, 0.14, 0.04)
	var dark := StandardMaterial3D.new()
	dark.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dark.albedo_color = Color(0.05, 0.02, 0.02)
	bm.material = dark
	back.mesh = bm
	_bar_root.add_child(back)
	_bar_fill = MeshInstance3D.new()
	var fm := BoxMesh.new()
	fm.size = Vector3(2.3, 0.1, 0.05)
	var red := StandardMaterial3D.new()
	red.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	red.albedo_color = Color(0.85, 0.05, 0.03)
	fm.material = red
	_bar_fill.mesh = fm
	_bar_root.add_child(_bar_fill)
	var label := Label3D.new()
	label.text = titre.to_upper()
	label.font_size = 48
	label.pixel_size = 0.006
	label.outline_size = 10
	label.modulate = Color(0.9, 0.75, 0.6)
	label.position.y = 0.3
	label.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	_bar_root.add_child(label)


## Vie restante, de 0 à 1 (pustules = première moitié, tête = seconde).
func life() -> float:
	var p := 0.0
	for w: WeakPoint in _weak:
		p += maxf(0.0, w.hp)
	var a := p / (PUSTULE_HP * _weak.size())
	var b := maxf(0.0, _head.hp) / float(HEAD_HP)
	return 0.5 * a + 0.5 * b


## Où viser (pour le mode test).
func aim_point() -> Vector3:
	if phase >= 2:
		return _head.global_position
	for w: WeakPoint in _weak:
		if w.hp > 0:
			return w.global_position
	return global_position + Vector3(0, 3.0, 0)


func _player() -> Player:
	return donjon.player if donjon else null


func _physics_process(delta: float) -> void:
	_time += delta
	if _anim:
		_anim.advance(delta)
	for w: WeakPoint in _weak + [_head]:
		if w.follow and is_instance_valid(w.follow):
			var wp: Vector3 = w.follow.global_position + global_basis * w.offset
			# Toujours un peu hors du corps : le tir doit pouvoir l'atteindre.
			var out := wp - global_position
			out.y = 0.0
			var r := out.length()
			if w != _head and r < 1.0:
				wp += (out / r if r > 0.01 else -global_basis.z) * (1.0 - r)
			w.global_position = wp
	_mat_weak.emission_energy_multiplier = 1.0 + 0.6 * sin(_time * 5.0)
	_bar_fill.scale.x = maxf(0.001, life())
	_bar_fill.position.x = -1.15 * (1.0 - life())
	var p := _player()
	if dead or p == null:
		return
	_bar_root.visible = true
	_hint_t -= delta
	_busy_t -= delta
	_slam_cd -= delta
	_spit_cd -= delta
	_summon_cd -= delta
	var in_arena := donjon.zone_index_at(p.global_position) == zone
	if not in_arena and not _roared:
		_gravity(delta)
		return
	if not _roared:
		_roared = true
		Sons.play(&"mort", global_position + Vector3(0, 4, 0), 8.0, 0.0)
		p.message(titre.to_upper() + " s'éveille !\nCrevez ses pustules lumineuses.", 4.0)
	var to := p.global_position - global_position
	to.y = 0.0
	var dist := to.length()
	var dir := to / dist if dist > 0.01 else Vector3.ZERO
	var move := Vector3.ZERO
	if in_arena and _busy_t <= 0.0:
		if dist < SLAM_RANGE and _slam_cd <= 0.0:
			_slam_cd = 2.6 if phase == 1 else 1.8
			_busy_t = _play("Attack", 0.75 if phase == 1 else 1.0)
			get_tree().create_timer(_busy_t * 0.5, false).timeout.connect(_slam)
		elif phase >= 2 and dist > 6.0 and _spit_cd <= 0.0:
			_spit_cd = 5.0
			_busy_t = _play("Attack", 1.1)
			get_tree().create_timer(_busy_t * 0.45, false).timeout.connect(_spit_volley)
		elif phase >= 2 and _summon_cd <= 0.0:
			_summon_cd = 14.0
			_summon()
		else:
			move = dir * (SPEED_2 if phase >= 2 else SPEED_1)
			if dist < SLAM_RANGE * 0.8:
				move = Vector3.ZERO
			var gait := "Run" if phase >= 2 and _names.has("Run") else "Walk"
			if move == Vector3.ZERO:
				gait = "Idle"
			if _current() != gait:
				_play(gait, 0.6 if gait == "Walk" else 0.8)
	if dir != Vector3.ZERO:
		rotation.y = lerp_angle(rotation.y, atan2(-dir.x, -dir.z), 2.5 * delta)
	velocity.x = move.x
	velocity.z = move.z
	_gravity(delta)


func _gravity(delta: float) -> void:
	velocity.y = -0.1 if is_on_floor() else velocity.y - GRAVITY * delta
	if not (velocity.x == 0.0 and velocity.z == 0.0 and is_on_floor()):
		move_and_slide()


## Coup au sol : onde de choc autour de lui.
func _slam() -> void:
	if dead or not is_inside_tree():
		return
	var front := global_position - global_basis.z * 1.6
	for i in 6:
		var a := TAU * i / 6.0
		Gore.impact(front + Vector3(cos(a), 0.05, sin(a)) * 1.2, Vector3.UP)
	Sons.play(&"coup", front, 6.0, 0.05)
	var p := _player()
	if p and Vector2(p.global_position.x - front.x, p.global_position.z - front.z).length() < SLAM_HURT:
		p.hurt(SLAM_DMG)


## Trois crachats en éventail.
func _spit_volley() -> void:
	if dead or not is_inside_tree():
		return
	var p := _player()
	if p == null:
		return
	var from := global_position + Vector3(0, 4.0, 0) - global_basis.z * 0.8
	var aim := p.global_position + Vector3(0, 1.3, 0)
	var side := (aim - from).cross(Vector3.UP).normalized()
	for k in [-1.0, 0.0, 1.0]:
		var c := Pool.take(&"crachat") as Crachat
		c.launch(from, aim + side * k * 1.6)
	Sons.play(&"grogne", from, 6.0, 0.1)


## Il appelle deux zombies, qui sortent des coins de l'arène.
func _summon() -> void:
	var zn: Dictionary = donjon._zones[zone]
	var o := donjon._origin
	var corners := [Vector3(zn["x0"] + 2, 0.05, zn["z0"] + 2), Vector3(zn["x1"] - 2, 0.05, zn["z0"] + 2),
		Vector3(zn["x0"] + 2, 0.05, zn["z1"] - 4), Vector3(zn["x1"] - 2, 0.05, zn["z1"] - 4)]
	corners.shuffle()
	for i in 2:
		if Zombie.active.size() >= 14:
			break
		var z := Pool.take(&"zombie") as Zombie
		z.global_position = o + corners[i]
		z.set_meta("zone", -2)          # invoqué : ne compte pas pour vider la salle
		z.set_meta("level", donjon.level)
		z.set_kind("zombie")
		z.wake()
	Sons.play(&"grogne", global_position + Vector3(0, 4, 0), 8.0, 0.0)
	donjon.player.message(titre + " appelle ses morts !", 2.5)


## Tir sur le corps : rien (phase 1 et 2), juste un indice.
func hit(pos: Vector3, dir: Vector3, _power: int = 1) -> void:
	if dead:
		return
	Gore.impact(pos, -dir)
	Sons.play(&"ricochet", pos, -6.0, 0.2)
	if _hint_t <= 0.0:
		_hint_t = 6.0
		donjon.player.message("Sa peau est trop dure !\n" + ("Visez la tête !" if phase >= 2 else "Visez les pustules lumineuses."), 2.5)


func _hit_weak(w: WeakPoint, pos: Vector3, dir: Vector3, power: int = 1) -> void:
	if dead or w.hp <= 0:
		return
	Gore.blood(pos, dir, true)
	Sons.play(&"chair", pos, 2.0, 0.1)
	w.hp -= power
	if w == _head:
		if w.hp <= 0:
			_die()
		elif _busy_t <= 0.0 and randf() < 0.15:
			_busy_t = _play("HitRecieve", 0.8)
		return
	if w.hp <= 0:
		_kill_weak(w, true)
		var left := 0
		for x: WeakPoint in _weak:
			if x.hp > 0:
				left += 1
		if left == 0:
			_enter_phase_2(true)
		else:
			_busy_t = _play("HitRecieve", 0.7)


func _kill_weak(w: WeakPoint, fx: bool) -> void:
	w.hp = 0
	w.collision_layer = 0
	w.mesh.visible = false
	if fx:
		Gore.blood(w.global_position, Vector3.UP, true)
		Gore.blood(w.global_position, Vector3.DOWN, true)
		Sons.play(&"mort", w.global_position, 4.0, 0.2)


func _enter_phase_2(fx: bool) -> void:
	phase = 2
	_head.collision_layer = 4
	_head.mesh.visible = true
	_mat_skin.emission = rage
	if fx:
		_busy_t = _play("HitRecieve", 0.5)
		_summon_cd = 5.0
		Sons.play(&"mort", global_position + Vector3(0, 4, 0), 10.0, 0.0)
		donjon.player.message(titre + " entre en rage !\nVisez sa tête !", 4.0)
	save_state()


func _die() -> void:
	dead = true
	_head.collision_layer = 0
	_head.mesh.visible = false
	_bar_root.visible = false
	collision_layer = 0
	Gore.blood(_head.global_position, Vector3.UP, true)
	Gore.stain(global_position)
	Sons.play(&"mort", global_position + Vector3(0, 4, 0), 10.0, 0.0)
	_play("Death" if _names.has("Death") else "Death2", 0.6)
	save_state()
	donjon.player.message(titre + " s'effondre !", 4.0)
	# Les morts qu'il avait appelés tombent avec lui.
	for z in Zombie.active.duplicate():
		if z.get_meta("zone", -1) == -2:
			z.hit(z.global_position + Vector3(0, 1.7, 0), Vector3.DOWN)


func _play(short: String, speed_scale: float) -> float:
	if _anim == null or not _names.has(short):
		return 0.8
	var full: String = _names[short]
	_anim.speed_scale = speed_scale
	_anim.play(full, 0.25)
	return _anim.get_animation(full).length / maxf(speed_scale, 0.01)


func _current() -> String:
	if _anim == null:
		return ""
	var c := String(_anim.current_animation)
	c = c.get_slice("/", c.get_slice_count("/") - 1)
	return c.get_slice("|", c.get_slice_count("|") - 1)



## Montre à la vitrine (début de niveau) : la peau du boss (elle brille :
## un autre shader que celle des zombies), ses points faibles, sa barre.
static func vitrine(v: Vitrine) -> void:
	_init_shared()
	v.maillage(_mesh_weak)
	if _mat_skin == null and Zombie._skin:
		_mat_skin = Zombie._skin.duplicate() as StandardMaterial3D
		_mat_skin.emission_enabled = true
	if _mat_skin == null:
		return
	var m := Zombie._scene.instantiate() as Node3D
	for mi: MeshInstance3D in m.find_children("*", "MeshInstance3D", true, false):
		mi.material_override = _mat_skin
	v.modele(m, 1.0 / maxf(Zombie._scale, 0.001) * 1.8)
