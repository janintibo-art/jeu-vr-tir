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
const FAR_ANIM := 20.0         # au-delà : une image sur 6 seulement
const SHADOW_DIST := 12.0      # au-delà, pas d'ombre (un modèle animé de moins à redessiner par lampe)
const CORPSE_TIME := 4.0       # le corps reste au sol avant de disparaître

## Les sortes de monstres. Même modèle et mêmes animations (une seule réserve,
## un seul jeu de shaders) : taille, couleur, force et comportement changent.
##   taille   échelle du modèle et de la collision
##   pv       points de vie ; tete = dégâts d'un tir dans la tête
##   coup     dégâts d'un coup ; portee = distance d'attaque
##   vitesse  [min, max] ; course = peut courir ; recul = chance de reculer quand touché
const KINDS := {
	"zombie": {"taille": 1.0, "pv": 3, "tete": 3, "coup": 10, "portee": 1.2, "vitesse": [0.9, 2.1], "course": true, "recul": 1.0, "teinte": Color(1, 1, 1)},
	# Faux cadavre : couché comme un mort, il se relève quand on passe à côté.
	"cadavre": {"taille": 1.0, "pv": 3, "tete": 3, "coup": 12, "portee": 1.2, "vitesse": [1.6, 2.4], "course": false, "recul": 1.0, "teinte": Color(0.8, 0.72, 0.68)},
	# Cracheur : reste à distance et crache de l'acide.
	"cracheur": {"taille": 0.95, "pv": 3, "tete": 3, "coup": 8, "portee": 1.2, "vitesse": [1.0, 1.4], "course": false, "recul": 1.0, "teinte": Color(0.62, 0.85, 0.5)},
	# Colosse : énorme, lent, très résistant, frappe fort.
	"colosse": {"taille": 1.4, "pv": 14, "tete": 4, "coup": 25, "portee": 1.75, "vitesse": [0.8, 1.05], "course": false, "recul": 0.2, "teinte": Color(0.72, 0.5, 0.45)},
	# Chien zombie : petit, très rapide, bondit pour mordre. Corps fait en code (chien.gd).
	"chien": {"taille": 1.0, "pv": 2, "tete": 2, "tete_h": 0.75, "coup": 7, "portee": 1.0, "vitesse": [3.8, 4.6], "course": false, "recul": 0.7, "teinte": Color(1, 1, 1)},
	# Rampant : coupé à la taille, il se traîne sur les bras. Bas, dur à voir (rampant.gd).
	"rampant": {"taille": 1.0, "pv": 3, "tete": 3, "tete_h": 0.4, "coup": 9, "portee": 1.15, "vitesse": [1.15, 1.7], "course": false, "recul": 0.5, "teinte": Color(1, 1, 1)},
}
const CRAWL_WAKE := 6.5        # le rampant, à plat ventre, attend qu'on soit à 6,5 m
const LEAP_DIST := 3.2         # le chien bondit quand il est à moins de 3,2 m
const LEAP_SPEED := 7.5
const LEAP_TIME := 0.32
const SPIT_MIN := 4.5          # le cracheur crache entre 4,5 et 12 m
const SPIT_MAX := 12.0
const SPIT_DELAY := 2.4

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
static var _kind_mats := {}           # sorte -> matériau teinté (partagé)

var hp := MAX_HP
var kind := "zombie"
var _k: Dictionary = KINDS["zombie"]
var _meshes: Array[MeshInstance3D] = []
var _fake := false         # faux cadavre encore couché
var _frozen_pose := false  # animation arrêtée (couché)
var _rising_t := 0.0       # se relève : ne bouge pas encore
var _sees := false         # le joueur est en vue (cracheur)
var _spit_cd := 0.0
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
var _shadow_on := true
var _anim_acc := 0.0
var _busy_t := 0.0         # temps restant d'une animation "attaque" ou "touché"
var _dead_t := -1.0        # >= 0 : il est mort, compte à rebours du corps
var _shape: CollisionShape3D
var _stuck_t := 0.0        # temps passé à pousser contre un obstacle
var _side_t := 0.0         # > 0 : il contourne l'obstacle par le côté
var _side := 1.0
var _dog: ChienCorps       # corps de chien (créé la première fois qu'il sert)
var _crawler: RampantCorps # corps de rampant (créé la première fois qu'il sert)
var _leap_t := 0.0         # > 0 : le chien est en plein bond
var _leap_dir := Vector3.ZERO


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
		z._meshes.append(mi)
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
	_fake = false
	_frozen_pose = false
	_rising_t = 0.0
	_sees = false
	_spit_cd = randf_range(0.5, 1.5)
	_apply_kind("zombie")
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


## Change la sorte de monstre (juste après Pool.take).
func set_kind(k: String) -> void:
	if not KINDS.has(k):
		return
	_apply_kind(k)
	var v: Array = _k["vitesse"]
	speed = randf_range(v[0], v[1])
	if _k["course"] and _names.has("Run") and randf() < run_chance:
		speed = randf_range(3.2, 3.8)
	if k == "cadavre" and (_names.has("Death") or _names.has("Death2")):
		# Couché, dans la pose de fin de sa chute.
		_fake = true
		awake = false
		var death := "Death" if _names.has("Death") else "Death2"
		_play(death, 1.0)
		_anim.seek(_anim.get_animation(_names[death]).length, true)
		_frozen_pose = true
		_shape.position.y = 0.3
		(_shape.shape as CapsuleShape3D).height = 0.6
		(_shape.shape as CapsuleShape3D).radius = 0.3
	elif not awake:
		_play("Idle", randf_range(0.8, 1.1))
	else:
		_move_anim()


func _apply_kind(k: String) -> void:
	kind = k
	_k = KINDS[k]
	hp = int(_k["pv"])
	var t: float = _k["taille"]
	_model.scale = Vector3.ONE * _scale * t
	var cap := _shape.shape as CapsuleShape3D
	cap.radius = 0.3 * t
	cap.height = 1.8 * t
	_shape.position = Vector3(0, 0.9 * t, 0)
	_shape.rotation = Vector3.ZERO
	_leap_t = 0.0
	var dog := k == "chien"
	var crawl := k == "rampant"
	_model.visible = not dog and not crawl
	if _dog:
		_dog.visible = false
	if _crawler:
		_crawler.visible = false
	if crawl:
		if _crawler == null:
			_crawler = RampantCorps.new()
			add_child(_crawler)
		_crawler.visible = true
		_crawler.reset()
		# Capsule couchée le long du corps, de la tête à la taille.
		cap.radius = 0.27
		cap.height = 1.05
		_shape.position = Vector3(0, 0.28, -0.1)
		_shape.rotation.x = PI * 0.5
		return
	if dog:
		if _dog == null:
			_dog = ChienCorps.new()
			add_child(_dog)
		_dog.visible = true
		_dog.reset()
		# Capsule couchée en hauteur : le chien est bas sur pattes.
		cap.radius = 0.4
		cap.height = 1.05
		_shape.position = Vector3(0, 0.55, 0)
		return
	if not _kind_mats.has(k):
		var base: Material = _meshes[0].material_override if not _meshes.is_empty() else null
		if k == "zombie" or not (base is StandardMaterial3D):
			_kind_mats[k] = base
		else:
			var m := (base as StandardMaterial3D).duplicate() as StandardMaterial3D
			m.albedo_color = _k["teinte"]
			_kind_mats[k] = m
	for mi in _meshes:
		mi.material_override = _kind_mats[k]


## Appelé à tour de rôle, quelques fois par seconde.
func think() -> void:
	if _target == null or _dead_t >= 0.0:
		return
	var tp := _target.global_position
	var to := tp - global_position
	to.y = 0.0
	_dist = to.length()
	_update_shadow()
	if guide == null:
		_dir = to / _dist if _dist > 0.01 else Vector3.ZERO
		return
	if not awake:
		if _fake:
			if _dist < 3.2 and guide.call("can_see", global_position, tp, 3.2):
				wake()
		elif guide.call("can_see", global_position, tp, CRAWL_WAKE if kind == "rampant" else 10.0):
			wake()
		return
	if kind == "cracheur":
		_sees = _dist < SPIT_MAX and guide.call("can_see", global_position, tp, SPIT_MAX)
		if _sees:
			# Vraie ligne de vue (un pilier peut nous cacher) : sinon il s'approche.
			var q := PhysicsRayQueryParameters3D.create(global_position + Vector3(0, 1.5, 0), tp + Vector3(0, 1.3, 0), 1)
			_sees = get_world_3d().direct_space_state.intersect_ray(q).is_empty()
	# Dans le donjon : on passe par les portes.
	_can_reach = _dist < 3.0 and guide.call("can_see", global_position, tp, 3.0)
	var goal: Vector3 = guide.call("waypoint", global_position, tp)
	var g := goal - global_position
	g.y = 0.0
	_dir = g.normalized() if g.length() > 0.05 else Vector3.ZERO


## Il se réveille et part en chasse.
func wake() -> void:
	if _dead_t >= 0.0:
		return
	if _fake:
		_rise()
		return
	if awake:
		return
	awake = true
	_move_anim()
	Sons.play(&"grogne", global_position + Vector3(0, 1.6, 0), 0.0, 0.15)


## Le faux cadavre se relève (sa chute jouée à l'envers).
func _rise() -> void:
	_fake = false
	_frozen_pose = false
	awake = true
	var t: float = _k["taille"]
	_shape.position.y = 0.9 * t
	(_shape.shape as CapsuleShape3D).height = 1.8 * t
	var death := "Death" if _names.has("Death") else "Death2"
	if _anim and _names.has(death):
		_anim.speed_scale = 1.4
		_anim.play_backwards(_names[death], 0.0)
		_rising_t = _anim.get_animation(_names[death]).length / 1.4
		_busy_t = _rising_t
	_dist = minf(_dist, 5.0)   # animation fluide tout de suite
	Sons.play(&"grogne", global_position + Vector3(0, 1.0, 0), 4.0, 0.1)


## Un bruit (un tir) réveille les zombies proches qui sont dans la même salle.
static func alert(pos: Vector3, radius: float) -> void:
	if guide == null:
		return
	for z in active:
		# Les faux cadavres ne se trahissent pas au bruit : ils attendent qu'on passe.
		if not z.awake and not z._fake and guide.call("can_see", z.global_position, pos, radius):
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
			if kind == "chien":
				Sons.play(&"chien", global_position + Vector3(0, 0.6, 0), -2.0, 0.15)
			else:
				Sons.play(&"grogne", global_position + Vector3(0, 1.6, 0), -2.0, 0.15)

	var move := _dir * speed
	if kind == "rampant":
		move *= _crawler.surge()
	if _busy_t > 0.0 and kind != "chien":
		move *= 0.15   # il ralentit pendant qu'il frappe ou encaisse
	if _rising_t > 0.0:
		_rising_t -= delta
		move = Vector3.ZERO
	var reach: float = _k["portee"]
	if kind == "chien" and _rising_t <= 0.0:
		# Le chien bondit sur nous quand il est assez près.
		if _leap_t > 0.0:
			_leap_t -= delta
			move = _leap_dir * LEAP_SPEED
			if _leap_t <= 0.0:
				_land_blow()
		elif _dist < LEAP_DIST and _dist > 0.9 and _can_reach and _attack_cd <= 0.0:
			_attack_cd = 1.4
			_leap_t = LEAP_TIME
			var to := _target.global_position - global_position
			to.y = 0.0
			_leap_dir = to.normalized()
			_dir = _leap_dir
			_busy_t = _play("Attack", 1.0)
			velocity.y = 2.2
			Sons.play(&"chien", global_position + Vector3(0, 0.6, 0), 3.0, 0.1)
	_spit_cd -= delta
	if kind == "cracheur" and _sees and _dist > SPIT_MIN and _rising_t <= 0.0:
		# Il s'arrête, se tourne vers nous et crache.
		move = Vector3.ZERO
		var to := _target.global_position - global_position
		to.y = 0.0
		if to.length() > 0.01:
			_dir = to.normalized()
		if _spit_cd <= 0.0:
			_spit_cd = SPIT_DELAY + randf() * 0.8
			_busy_t = _play("Attack", 1.2)
			get_tree().create_timer(maxf(0.2, _busy_t * 0.45), false).timeout.connect(_spit)
		elif _busy_t <= 0.0 and _current() != "Idle":
			_play("Idle", 1.0)
	elif _leap_t > 0.0:
		pass
	elif _dist < reach and _can_reach:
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
	if velocity.y > 0.0 or not is_on_floor():
		velocity.y -= GRAVITY * delta
	else:
		velocity.y = -0.1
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


## Où viser sur ce monstre (mode test, hache).
func aim_point() -> Vector3:
	if kind == "chien":
		return global_position + Vector3(0, 0.85, 0) - global_basis.z * 0.6
	if kind == "rampant":
		return global_position + Vector3(0, 0.38, 0) - global_basis.z * 0.3
	return global_position + Vector3(0, 1.3 * float(_k["taille"]) * (1.0 if not _fake else 0.2), 0)


func _gait() -> String:
	return "Run" if speed > RUN_SPEED and _names.has("Run") else "Walk"


func _move_anim() -> void:
	var g := _gait()
	_play(g, speed / (3.5 if g == "Run" else 1.4))


func _land_blow() -> void:
	if _dead_t >= 0.0 or not get_meta("pool_active", false):
		return
	if _target == null:
		return
	var d := Vector2(_target.global_position.x - global_position.x, _target.global_position.z - global_position.z).length()
	if d < float(_k["portee"]) + 0.3 and _can_reach and _target.has_method("hurt"):
		_target.call("hurt", int(_k["coup"]))
		if kind == "chien":
			Sons.play(&"chair", _target.global_position + Vector3(0, 1.0, 0), 0.0, 0.1)
		else:
			Sons.play(&"grogne", global_position + Vector3(0, 1.6, 0), 2.0, 0.1)


func _spit() -> void:
	if _dead_t >= 0.0 or not get_meta("pool_active", false) or _target == null:
		return
	var from := global_position + Vector3(0, 1.55 * float(_k["taille"]), 0) - global_basis.z * 0.35
	var aim := _target.global_position + Vector3(0, 1.3, 0)
	var c := Pool.take(&"crachat") as Crachat
	c.launch(from, aim)
	Sons.play(&"grogne", from, 0.0, 0.25)


## Fait avancer l'animation, plus ou moins souvent selon la distance.
func _animate(delta: float) -> void:
	if kind == "chien":
		if _dist < VIEW_DIST:
			_dog.animate(delta, Vector2(velocity.x, velocity.z).length())
		return
	if kind == "rampant":
		_anim_acc += delta
		if _dist > VIEW_DIST or not visible:
			return
		if _dist > NEAR_ANIM:
			_anim_skip = (_anim_skip + 1) % 3
			if _anim_skip != 0:
				return
		_crawler.animate(minf(_anim_acc, 0.1), Vector2(velocity.x, velocity.z).length())
		_anim_acc = 0.0
		return
	if _anim == null or _frozen_pose:
		return
	_anim_acc += delta
	if _dist > VIEW_DIST or not visible:
		return                          # invisible (loin, ou salle cachée) : pas d'animation du tout
	if _dist > NEAR_ANIM:
		_anim_skip = (_anim_skip + 1) % (6 if _dist > FAR_ANIM else 3)
		if _anim_skip != 0:
			return                      # loin : une image sur 3 (très loin : sur 6)
	_anim.advance(_anim_acc)
	_anim_acc = 0.0


## Joue une animation par son nom court. Renvoie sa durée (en secondes).
func _play(short: String, speed_scale: float) -> float:
	if kind == "chien":
		return _dog.play(short)
	if kind == "rampant":
		return _crawler.play(short)
	if _anim == null or not _names.has(short):
		return 0.5
	var full: String = _names[short]
	_anim.speed_scale = speed_scale
	_anim.play(full, 0.2)
	return _anim.get_animation(full).length / maxf(speed_scale, 0.01)


func _current() -> String:
	if _anim == null or kind == "chien" or kind == "rampant":
		return ""
	var c := String(_anim.current_animation)
	c = c.get_slice("/", c.get_slice_count("/") - 1)
	return c.get_slice("|", c.get_slice_count("|") - 1)


## Appelé par l'arme quand une balle touche (power = 1), ou par la hache
## (power plus fort : un coup bien donné vaut plusieurs balles).
func hit(pos: Vector3, dir: Vector3, power: int = 1) -> void:
	if _dead_t >= 0.0:
		return
	wake()
	var head_h: float = _k.get("tete_h", HEAD_HEIGHT * float(_k["taille"]))
	var headshot := pos.y - global_position.y > head_h
	if kind == "rampant" and headshot:
		headshot = (pos - global_position).dot(-global_basis.z) > 0.22   # sa tête est devant, pas en haut
	hp -= (int(_k["tete"]) if headshot else 1) * power
	_leap_t = 0.0
	Gore.blood(pos, dir, headshot)
	Sons.play(&"chair", pos, 0.0, 0.12)
	if hp <= 0:
		_die(pos, dir)
	elif _current() != "Attack" and _rising_t <= 0.0 and randf() < float(_k["recul"]):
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
	_frozen_pose = false
	_rising_t = 0.0
	var death := "Death2" if _names.has("Death2") and randf() < 0.5 else "Death"
	_dead_t = _play(death, 1.0) + CORPSE_TIME



## Au loin, le monstre ne fait plus d'ombre (écart de 2 m pour ne pas clignoter).
func _update_shadow() -> void:
	var want := _dist < (SHADOW_DIST if not _shadow_on else SHADOW_DIST + 2.0)
	if want == _shadow_on:
		return
	_shadow_on = want
	var mode := GeometryInstance3D.SHADOW_CASTING_SETTING_ON if want else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for mi in _meshes:
		mi.cast_shadow = mode


## Montre à la vitrine (début de niveau) : un vrai modèle animé (même
## shader pour toutes les sortes de zombies), le chien, le crachat.
static func vitrine(v: Vitrine) -> void:
	if _scene == null:
		_choose_model()
	var m := _scene.instantiate() as Node3D
	for mi: MeshInstance3D in m.find_children("*", "MeshInstance3D", true, false):
		if _tibo:
			_apply_tibo_skin(mi)
		else:
			_apply_skin(mi)
	v.modele(m, 1.0 / maxf(_scale, 0.001) * 1.8)
	var dog := ChienCorps.new()
	v.modele(dog, 1.2)
	v.modele(RampantCorps.new(), 0.6)
