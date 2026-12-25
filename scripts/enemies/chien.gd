class_name ChienCorps
extends Node3D
## Le corps du chien zombie : modèle fait dans Blender (outils/blender/chien.py)
## avec un squelette de 19 os, animé ici en code (pas d'animation à charger).
## Il vit dans un zombie de la réserve dont la sorte est "chien" : même IA,
## même réserve, mêmes portes et salles que les autres.
##
## Peu coûteux : un seul objet et une seule matière par chien (il y en avait 9
## avant la v34), maillage partagé par tous. L'animation, ce sont quelques
## rotations d'os par image : galop avec les genoux qui plient, dos qui se
## creuse, tête qui cherche, gueule qui claque.
##
## Le chien regarde vers -Z (comme les zombies). Angle positif = vers l'avant
## pour une patte, vers le haut pour la tête.

const SIZE := 1.35

static var _scene: PackedScene
static var _mat: StandardMaterial3D

var _skel: Skeleton3D
var _bones := {}                 # nom -> [index, axe x, axe y, axe z, repos]
var _head_x := 0.0
var _roll := 0.0
var _phase := 0.0
var _state := "run"              # run, idle, bite, flinch, dead
var _state_t := 0.0
var _dead_t := 0.0


func _init() -> void:
	if _scene == null:
		_scene = load("res://assets/modeles/chien/chien.glb")
		_mat = Kit.cuit("chien", 4.0)
	# Un gros chien (taille d'un dogue) : tout le corps est agrandi.
	scale = Vector3.ONE * SIZE
	var model := _scene.instantiate()
	add_child(model)
	_skel = model.find_children("*", "Skeleton3D", true, false)[0]
	for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		mi.material_override = _mat
		mi.visibility_range_end = Zombie.VIEW_DIST
	# Les axes du chien (droite, haut, arrière) vus depuis chaque os : on peut
	# ensuite tourner n'importe quel os autour des axes du corps.
	for i in _skel.get_bone_count():
		var par := _skel.get_bone_parent(i)
		var b := (_skel.get_bone_global_rest(par).basis if par >= 0 else Basis()).orthonormalized().inverse()
		_bones[_skel.get_bone_name(i)] = [i, b * Vector3.RIGHT, b * Vector3.UP, b * Vector3.BACK,
			_skel.get_bone_rest(i).basis.get_rotation_quaternion()]


## Tourne un os autour des axes du corps (x = plier, y = tourner, z = pencher).
func _pose(bone: StringName, x: float, y := 0.0, z := 0.0) -> void:
	var b: Array = _bones[bone]
	var q := Quaternion(b[1], x)
	if y != 0.0:
		q = Quaternion(b[2], y) * q
	if z != 0.0:
		q = Quaternion(b[3], z) * q
	_skel.set_bone_pose_rotation(b[0], q * (b[4] as Quaternion))


## Remet le chien debout (il sort de la réserve).
func reset() -> void:
	_state = "run"
	_state_t = 0.0
	_dead_t = 0.0
	_phase = randf() * TAU
	rotation = Vector3.ZERO
	position = Vector3.ZERO
	scale = Vector3.ONE * SIZE
	_head_x = 0.0
	_roll = 0.0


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
		if _dead_t > 1.5:
			return                    # il ne bouge plus : plus rien à calculer
		var k := clampf(_dead_t / 0.5, 0.0, 1.0)
		rotation.z = lerpf(0.0, PI * 0.5, k * k)
		position.y = lerpf(0.0, 0.12, k)
		_skel.position.y = 0.0
		for s: String in ["d", "g"]:
			var o := 0.12 if s == "d" else -0.1      # pas toutes pareilles
			_leg("av_" + s, (0.55 + o) * k, 0.3 * k, -0.9 * k)
			_leg("ar_" + s, (-0.45 + o) * k, -0.35 * k, 0.3 * k)
		_pose(&"torse", -0.18 * k)
		_pose(&"cou", 0.3 * k)
		_pose(&"tete", 0.35 * k)
		_pose(&"machoire", -0.45 * k)
		_pose(&"queue1", -0.3 * k)
		return
	# Galop : les pattes avant ensemble, les pattes arrière ensemble, décalées.
	var gallop := clampf(speed / 4.0, 0.0, 1.2)
	_phase += delta * (4.0 + speed * 3.2)
	_gait("av_g", _phase, gallop, true)
	_gait("av_d", _phase + 0.35, gallop, true)
	_gait("ar_g", _phase + 2.2, gallop, false)
	_gait("ar_d", _phase + 2.55, gallop, false)
	# Le dos se creuse et s'arrondit, le corps monte et descend à chaque foulée.
	_skel.position.y = absf(sin(_phase)) * 0.07 * gallop
	var flex := sin(_phase + 1.0) * 0.16 * gallop
	var body := sin(_phase + 1.0) * 0.08 * gallop
	var jaw := 0.12 + 0.1 * sin(_phase * 3.0)
	var head_x := sin(_phase) * 0.08
	var neck := -flex * 0.6
	if _state == "idle":
		neck = -0.75                                     # renifle le sol
		head_x = -0.35 + sin(_phase * 0.6) * 0.12
	elif _state == "bite":
		var b := clampf(sin((0.45 - _state_t) / 0.45 * PI) * 1.5, 0.0, 1.0)
		jaw = 0.75 * b
		head_x = 0.3 * b
		neck = 0.15 * b
		body = 0.22 * b                                  # se jette vers le haut
	elif _state == "flinch":
		_roll = sin(_state_t * 40.0) * 0.15
		head_x = 0.3
	if _state != "flinch":
		_roll = lerpf(_roll, 0.0, minf(1.0, 10.0 * delta))
	_head_x = lerpf(_head_x, head_x, minf(1.0, 10.0 * delta))
	_pose(&"bassin", body - flex * 0.5, 0.0, _roll)
	_pose(&"torse", flex)
	_pose(&"cou", neck, sin(_phase * 0.31) * 0.12)
	_pose(&"tete", _head_x, sin(_phase * 0.31) * 0.12)
	_pose(&"machoire", 0.22 - jaw)
	_pose(&"queue1", 0.5 + sin(_phase * 2.0) * 0.2, sin(_phase * 0.7) * 0.4)
	_pose(&"queue2", 0.2 + sin(_phase * 2.0 - 0.8) * 0.25, sin(_phase * 0.7 - 0.6) * 0.3)


## Une patte au galop : la cuisse balance ; quand elle revient vers l'avant,
## la patte se plie pour passer au-dessus du sol.
func _gait(leg: String, p: float, amount: float, front: bool) -> void:
	var fold := maxf(0.0, cos(p)) * amount
	if front:
		_leg(leg, sin(p) * 0.75 * amount, 0.45 * fold, -1.3 * fold)
	else:
		_leg(leg, sin(p) * 0.75 * amount, -0.75 * fold, 0.7 * fold)


func _leg(leg: String, a: float, b: float, c: float) -> void:
	_pose(leg + "1", a)
	_pose(leg + "2", b)
	_pose(leg + "3", c)
