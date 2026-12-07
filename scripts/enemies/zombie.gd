class_name Zombie
extends CharacterBody3D
## Ennemi de base : un mort-vivant animé.
##
## Deux modèles possibles :
## - le zombie de Tibo (Meshy, squelette Mixamo) : zombie.scn, "cuit" à partir
##   des FBX de Meshy par outils/cuire_zombie.gd (maillage + mouvements seulement) ;
## - sinon le zombie Quaternius (CC0) en secours.
##
## Optimisations :
## - Modèle léger (3 550 triangles, une seule texture-palette minuscule).
## - Animation à la carte : près du joueur, elle est calculée à chaque image ;
##   au loin, une image sur 3 seulement, et plus du tout quand le zombie est
##   hors de vue (au-delà de la distance d'affichage).
## - La "réflexion" (où aller) n'est faite que quelques fois par seconde,
##   à tour de rôle entre zombies (voir main.gd).
## - Les zombies viennent de la réserve (Pool) : jamais créés en plein combat.

const MODEL_SECOURS := "res://assets/modeles/zombie/zombie.glb"
const TIBO_DIR := "res://assets/modeles/zombie_tibo/"
const TIBO_SCENE := TIBO_DIR + "zombie.scn"
const RUN_SPEED := 3.0         # au-dessus : il court au lieu de marcher
# fichier d'animation -> nom utilisé dans le code
const TIBO_ANIMS := {"marche": "Walk", "attaque": "Attack", "touche": "HitRecieve", "repos": "Idle", "mort2": "Death2", "course": "Run"}
const MAX_HP := 3
const HEIGHT := 1.8            # taille voulue du zombie, en mètres
const HEAD_HEIGHT := 1.45      # au-dessus de cette hauteur : tir dans la tête
const ATTACK_RANGE := 1.2
const GRAVITY := 9.8
const VIEW_DIST := 40.0
const NEAR_ANIM := 10.0        # en dessous : animation à chaque image
const CORPSE_TIME := 4.0       # le corps reste au sol avant de disparaître

static var active: Array[Zombie] = []
## Le donjon (s'il y en a un) : dit par où passer et qui voit qui.
## Sans donjon (couloir du prototype), les zombies foncent tout droit.
static var guide: Object = null
## Appelé à chaque mort (le donjon compte les monstres restants par salle).
static var on_killed := Callable()
static var run_chance := 0.15    # part de coureurs (change selon le niveau)
static var _scale := 0.0
static var _skin: StandardMaterial3D
static var _scene: PackedScene
static var _tibo := false
static var _lib: AnimationLibrary     # animations du zombie de Tibo, partagées

var hp := MAX_HP
var awake := true          # false : il dort dans sa salle jusqu'à ce qu'il nous repère
var _can_reach := true     # false : le joueur est derrière un mur
var speed := 1.4
var _dir := Vector3.ZERO
var _dist := 99.0
var _target: Node3D
var _attack_cd := 0.0
var _growl_t := 0.0
var _model: Node3D
var _anim: AnimationPlayer
var _names := {}           # "Walk" -> nom complet dans le fichier
var _anim_skip := 0
var _anim_acc := 0.0
var _busy_t := 0.0         # temps restant d'une animation "attaque" ou "touché"
var _dead_t := -1.0        # >= 0 : il est mort, compte à rebours du corps
var _shape: CollisionShape3D
var _stuck_t := 0.0        # temps passé à pousser contre un obstacle
var _side_t := 0.0         # > 0 : il contourne l'obstacle par le côté
var _side := 1.0


static func create() -> Zombie:
	var z := Zombie.new()
	z.collision_layer = 4          # couche 3 : ennemis
	z.collision_mask = 1 | 4       # monde + autres ennemis
	var shape := CapsuleShape3D.new()
	shape.radius = 0.3
	shape.height = 1.8
	z._shape = CollisionShape3D.new()
	z._shape.shape = shape
	z._shape.position = Vector3(0, 0.9, 0)
	z.add_child(z._shape)

	if _scene == null:
		_choose_model()
	z._model = _scene.instantiate() as Node3D
	if _scale == 0.0:
		_scale = _measure_scale(z._model)
	z._model.scale = Vector3.ONE * _scale
	# Le modèle regarde vers +Z ; nos zombies avancent vers -Z.
	z._model.rotation.y = PI
	z.add_child(z._model)
	for mi: MeshInstance3D in z._model.find_children("*", "MeshInstance3D", true, false):
		mi.visibility_range_end = VIEW_DIST
		if _tibo:
			_apply_tibo_skin(mi)
		else:
			_apply_skin(mi)

	var players := z._model.find_children("*", "AnimationPlayer", true, false)
	if not players.is_empty() and _tibo:
		z._anim = players[0] as AnimationPlayer
		if not z._anim.has_animation_library(&"z"):
			# Pas encore cuit : on lit les FBX directement (plus lent, pour tester).
			if _lib == null:
				_lib = _build_tibo_library(z._anim)
			z._anim.add_animation_library(&"z", _lib)
		for key: String in z._anim.get_animation_library(&"z").get_animation_list():
			z._names[key] = "z/" + key
		z._anim.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	elif not players.is_empty():
		z._anim = players[0] as AnimationPlayer
		# Les noms dans le fichier sont du genre "EnemyArmature|...|Walk".
		for full: String in z._anim.get_animation_list():
			var short := full.get_slice("|", full.get_slice_count("|") - 1)
			z._names[short] = full
			if short in ["Walk", "Idle", "Run"]:
				z._anim.get_animation(full).loop_mode = Animation.LOOP_LINEAR
		# C'est nous qui faisons avancer l'animation (voir _animate).
		z._anim.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	return z


## Zombie de Tibo si ses animations sont là (ou si on le force avec
## --zombie-tibo pour le regarder), sinon le zombie de secours.
static func _choose_model() -> void:
	var force := OS.get_cmdline_user_args().has("--zombie-tibo")
	var ok := ResourceLoader.exists(TIBO_DIR + "modele.fbx")
	if ResourceLoader.exists(TIBO_SCENE):
		_scene = load(TIBO_SCENE) as PackedScene
		_tibo = _scene != null
	elif ok and (force or ResourceLoader.exists(TIBO_DIR + "anims/marche.fbx")):
		_scene = load(TIBO_DIR + "modele.fbx") as PackedScene
		_tibo = _scene != null
	if not _tibo:
		_scene = load(MODEL_SECOURS) as PackedScene
	print("[Zombie] Modèle : ", _scene.resource_path if _scene else "aucun")


## Rassemble toutes les animations dans une bibliothèque partagée.
## Elles ont toutes le même squelette Mixamo, donc elles s'appliquent telles quelles.
static func _build_tibo_library(own: AnimationPlayer) -> AnimationLibrary:
	var lib := AnimationLibrary.new()
	var death := _first_anim(own)
	if death:
		death.loop_mode = Animation.LOOP_NONE
		lib.add_animation(&"Death", death)
	for file: String in TIBO_ANIMS:
		var key: String = TIBO_ANIMS[file]
		var path := TIBO_DIR + "anims/" + file + ".fbx"
		if not ResourceLoader.exists(path):
			continue
		var inst := (load(path) as PackedScene).instantiate()
		var aps := inst.find_children("*", "AnimationPlayer", true, false)
		if not aps.is_empty():
			var a := _first_anim(aps[0] as AnimationPlayer)
			if a:
				if key in ["Walk", "Idle", "Run"]:
					a.loop_mode = Animation.LOOP_LINEAR
				if key != "Death2":
					_lock_root(a)
				lib.add_animation(key, a)
		inst.free()
	print("[Zombie] Animations : ", lib.get_animation_list())
	return lib


static func _first_anim(ap: AnimationPlayer) -> Animation:
	for n: String in ap.get_animation_list():
		if not n.ends_with("RESET"):
			return (ap.get_animation(n).duplicate(true)) as Animation
	return null


## Empêche le bassin d'avancer tout seul : c'est le code qui déplace le zombie.
static func _lock_root(a: Animation) -> void:
	for t in a.get_track_count():
		if a.track_get_type(t) != Animation.TYPE_POSITION_3D:
			continue
		if not String(a.track_get_path(t)).ends_with("Hips"):
			continue
		if a.track_get_key_count(t) == 0:
			continue
		var p0: Vector3 = a.track_get_key_value(t, 0)
		for k in a.track_get_key_count(t):
			var p: Vector3 = a.track_get_key_value(t, k)
			a.track_set_key_value(t, k, Vector3(p0.x, p.y, p0.z))


static func _apply_tibo_skin(mi: MeshInstance3D) -> void:
	if _skin == null:
		_skin = StandardMaterial3D.new()
		_skin.albedo_texture = load(TIBO_DIR + "couleur.jpg")
		_skin.normal_enabled = true
		_skin.normal_texture = load(TIBO_DIR + "normal.jpg")
		_skin.roughness_texture = load(TIBO_DIR + "rugosite.jpg")
		_skin.roughness = 1.0
		_skin.metallic_texture = load(TIBO_DIR + "metal.jpg")
		_skin.metallic = 1.0
	mi.material_override = _skin


## Met le modèle à la bonne taille, quelle que soit celle du fichier.
static func _measure_scale(model: Node3D) -> float:
	var top := 0.0
	for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		var xf := Transform3D.IDENTITY
		var n: Node = mi
		while n != null and n != model:
			if n is Node3D:
				xf = (n as Node3D).transform * xf
			n = n.get_parent()
		var box := xf * mi.get_aabb()
		top = maxf(top, box.end.y)
	return HEIGHT / top if top > 0.01 else 1.0


## Peau plus sale et plus sombre que l'original (un peu trop "dessin animé").
static func _apply_skin(mi: MeshInstance3D) -> void:
	if mi.mesh == null or mi.mesh.get_surface_count() == 0:
		return
	if _skin == null:
		var src := mi.mesh.surface_get_material(0) as StandardMaterial3D
		_skin = (src.duplicate() if src else StandardMaterial3D.new()) as StandardMaterial3D
		_skin.albedo_color = Color(0.62, 0.58, 0.55)
		_skin.roughness = 0.65
		_skin.metallic = 0.0
	mi.material_override = _skin


func on_take() -> void:
	hp = MAX_HP
	velocity = Vector3.ZERO
	_attack_cd = 1.0
	_dist = 99.0
	_dir = Vector3.ZERO
	_busy_t = 0.0
	_dead_t = -1.0
	awake = guide == null
	_can_reach = true
	_shape.set_deferred("disabled", false)
	_growl_t = randf_range(1.0, 6.0)
	speed = randf_range(0.9, 2.1)
	if _names.has("Run") and randf() < run_chance:
		speed = randf_range(3.2, 3.8)   # quelques coureurs, plus effrayants
	_target = get_tree().get_first_node_in_group("player") as Node3D
	if awake or not _names.has("Idle"):
		_move_anim()
	else:
		_play("Idle", randf_range(0.8, 1.1))
	if _anim:
		# Chaque zombie commence à un moment différent de sa marche.
		_anim.seek(randf() * 1.0, true)
	active.append(self)


func on_release() -> void:
	active.erase(self)


## Appelé à tour de rôle, quelques fois par seconde.
func think() -> void:
	if _target == null or _dead_t >= 0.0:
		return
	var tp := _target.global_position
	var to := tp - global_position
	to.y = 0.0
	_dist = to.length()
	if guide == null:
		_dir = to / _dist if _dist > 0.01 else Vector3.ZERO
		return
	if not awake:
		if guide.call("can_see", global_position, tp, 10.0):
			wake()
		return
	# Dans le donjon : on passe par les portes.
	_can_reach = _dist < 3.0 and guide.call("can_see", global_position, tp, 3.0)
	var goal: Vector3 = guide.call("waypoint", global_position, tp)
	var g := goal - global_position
	g.y = 0.0
	_dir = g.normalized() if g.length() > 0.05 else Vector3.ZERO


## Il se réveille et part en chasse.
func wake() -> void:
	if awake or _dead_t >= 0.0:
		return
	awake = true
	_move_anim()
	Sons.play(&"grogne", global_position + Vector3(0, 1.6, 0), 0.0, 0.15)


## Un bruit (un tir) réveille les zombies proches qui sont dans la même salle.
static func alert(pos: Vector3, radius: float) -> void:
	if guide == null:
		return
	for z in active:
		if not z.awake and guide.call("can_see", z.global_position, pos, radius):
			z.wake()


func _physics_process(delta: float) -> void:
	_animate(delta)
	if _dead_t >= 0.0:
		_dead_t -= delta
		if _dead_t < 0.0:
			Pool.release(self)
		return

	if not awake:
		velocity = Vector3(0, -0.1 if is_on_floor() else velocity.y - GRAVITY * delta, 0)
		move_and_slide()
		return

	_attack_cd -= delta
	_busy_t -= delta
	_growl_t -= delta
	if _growl_t <= 0.0:
		_growl_t = randf_range(3.0, 8.0)
		if _dist < 18.0:
			Sons.play(&"grogne", global_position + Vector3(0, 1.6, 0), -2.0, 0.15)

	var move := _dir * speed
	if _busy_t > 0.0:
		move *= 0.15   # il ralentit pendant qu'il frappe ou encaisse
	if _dist < ATTACK_RANGE and _can_reach:
		move = Vector3.ZERO
		if _attack_cd <= 0.0 and _target and _target.has_method("hurt"):
			_attack_cd = 1.6
			_busy_t = _play("Attack", 1.0)
			# Le coup arrive au milieu de l'animation.
			get_tree().create_timer(maxf(0.2, _busy_t * 0.45), false).timeout.connect(_land_blow)
	elif _busy_t <= 0.0 and _current() != _gait():
		_move_anim()
	# Coincé contre un pilier ou une caisse ? Il contourne un moment par le côté.
	if _side_t > 0.0:
		_side_t -= delta
		move = move.rotated(Vector3.UP, _side * 1.2)
	velocity.x = move.x
	velocity.z = move.z
	velocity.y = -0.1 if is_on_floor() else velocity.y - GRAVITY * delta
	var before := global_position
	move_and_slide()
	var wanted := Vector2(move.x, move.z).length() * delta
	if wanted > 0.001 and Vector2(global_position.x - before.x, global_position.z - before.z).length() < wanted * 0.3:
		_stuck_t += delta
		if _stuck_t > 0.8:
			_stuck_t = 0.0
			_side_t = randf_range(0.6, 1.2)
			_side = 1.0 if randf() < 0.5 else -1.0
	else:
		_stuck_t = maxf(0.0, _stuck_t - delta)

	if _dir != Vector3.ZERO:
		rotation.y = lerp_angle(rotation.y, atan2(-_dir.x, -_dir.z), 4.0 * delta)


func _gait() -> String:
	return "Run" if speed > RUN_SPEED and _names.has("Run") else "Walk"


func _move_anim() -> void:
	var g := _gait()
	_play(g, speed / (3.5 if g == "Run" else 1.4))


func _land_blow() -> void:
	if _dead_t >= 0.0 or not get_meta("pool_active", false):
		return
	if _dist < ATTACK_RANGE + 0.3 and _can_reach and _target and _target.has_method("hurt"):
		_target.call("hurt", 10)
		Sons.play(&"grogne", global_position + Vector3(0, 1.6, 0), 2.0, 0.1)


## Fait avancer l'animation, plus ou moins souvent selon la distance.
func _animate(delta: float) -> void:
	if _anim == null:
		return
	_anim_acc += delta
	if _dist > VIEW_DIST:
		return                          # invisible : pas d'animation du tout
	if _dist > NEAR_ANIM:
		_anim_skip = (_anim_skip + 1) % 3
		if _anim_skip != 0:
			return                      # loin : une image sur 3
	_anim.advance(_anim_acc)
	_anim_acc = 0.0


## Joue une animation par son nom court. Renvoie sa durée (en secondes).
func _play(short: String, speed_scale: float) -> float:
	if _anim == null or not _names.has(short):
		return 0.5
	var full: String = _names[short]
	_anim.speed_scale = speed_scale
	_anim.play(full, 0.2)
	return _anim.get_animation(full).length / maxf(speed_scale, 0.01)


func _current() -> String:
	if _anim == null:
		return ""
	var c := String(_anim.current_animation)
	c = c.get_slice("/", c.get_slice_count("/") - 1)
	return c.get_slice("|", c.get_slice_count("|") - 1)


## Appelé par l'arme quand une balle touche.
func hit(pos: Vector3, dir: Vector3) -> void:
	if _dead_t >= 0.0:
		return
	wake()
	var headshot := pos.y - global_position.y > HEAD_HEIGHT
	hp -= MAX_HP if headshot else 1
	Gore.blood(pos, dir, headshot)
	Sons.play(&"chair", pos, 0.0, 0.12)
	if hp <= 0:
		_die(pos, dir)
	elif _current() != "Attack":
		_busy_t = _play("HitRecieve", 1.3)


func _die(pos: Vector3, dir: Vector3) -> void:
	Gore.blood(pos, dir, true)
	Gore.stain(global_position)
	Sons.play(&"mort", global_position + Vector3(0, 1.4, 0), 2.0, 0.1)
	active.erase(self)
	if on_killed.is_valid():
		on_killed.call(self)
	_dist = 0.0    # garder l'animation de chute bien fluide
	_dir = Vector3.ZERO
	velocity = Vector3.ZERO
	# Plus de collision : on peut marcher sur le corps, les balles le traversent.
	_shape.set_deferred("disabled", true)
	var death := "Death2" if _names.has("Death2") and randf() < 0.5 else "Death"
	_dead_t = _play(death, 1.0) + CORPSE_TIME
