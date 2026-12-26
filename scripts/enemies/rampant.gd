class_name RampantCorps
extends Node3D
## Le corps du rampant : un mort coupé à la taille, fait dans Blender
## (outils/blender/rampant.py), animé ici en code. Comme le chien, il vit dans
## un zombie de la réserve dont la sorte est "rampant" : même IA, mêmes salles.
##
## Il se tire sur ses bras. Chaque main se pose, reste collée au sol pendant
## que le corps avance (petit calcul "deux os" épaule-coude-main), puis se lève
## et va se planter plus loin. Endormi, il est à plat ventre comme un cadavre.
##
## Coût : un objet, une matière, 13 os. Il regarde vers -Z.

const STRIDE := 0.78             # mètres parcourus par cycle des deux bras
const STANCE := 0.6              # part du cycle où la main tient le sol
const REACH := 0.78              # la main se pose à cette distance devant

static var _scene: PackedScene
static var _mat: StandardMaterial3D

var _skel: Skeleton3D
var _os: Squelette
var _arms: Array[Dictionary] = []
var _phase := 0.0
var _state := "run"              # run, idle, bite, flinch, dead
var _state_t := 0.0
var _dead_t := 0.0
var _rise := 1.0                 # 0 = à plat ventre, 1 = dressé sur les bras
var _still := 0                  # images déjà calculées sans bouger


func _init() -> void:
	if _scene == null:
		_scene = load("res://assets/modeles/rampant/rampant.glb")
		_mat = Kit.cuit("rampant", 1.6)
	var model := _scene.instantiate()
	add_child(model)
	_skel = model.find_children("*", "Skeleton3D", true, false)[0]
	for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		mi.material_override = _mat
		mi.visibility_range_end = Zombie.VIEW_DIST
	_os = Squelette.new(_skel)
	for s: String in ["d", "g"]:
		var b: Array[int] = [_os.index("bras_%s1" % s), _os.index("bras_%s2" % s), _os.index("bras_%s3" % s)]
		var r: Array[Transform3D] = [_skel.get_bone_global_rest(b[0]), _skel.get_bone_global_rest(b[1]), _skel.get_bone_global_rest(b[2])]
		_arms.append({"os": b, "repos": r, "cote": signf(r[0].origin.x),
			"l1": r[0].origin.distance_to(r[1].origin), "l2": r[1].origin.distance_to(r[2].origin)})


## Remet le rampant en état (il sort de la réserve).
func reset() -> void:
	_state = "run"
	_state_t = 0.0
	_dead_t = 0.0
	_rise = 1.0
	_still = 0
	_phase = randf()
	rotation = Vector3.ZERO
	position = Vector3.ZERO


## Une "animation" demandée par l'IA du zombie. Renvoie sa durée.
func play(what: String) -> float:
	match what:
		"Attack":
			_state = "bite"
			_state_t = 0.75
			return 0.75
		"HitRecieve":
			if _state != "dead":
				_state = "flinch"
				_state_t = 0.3
			return 0.3
		"Death", "Death2":
			_state = "dead"
			_dead_t = 0.0
			return 0.8
		"Idle":
			if _state != "dead":
				_state = "idle"
				_rise = 0.0
				_still = 0
			return 1.0
	if _state != "dead":
		_state = "run"
	return 0.5


## Allure par à-coups : il se tire, il glisse, il se tire (0,55 à 1,45).
func surge() -> float:
	return 1.0 + 0.45 * sin(_phase * TAU * 2.0)


## Chaque image calculée. "speed" = vitesse au sol (m/s).
func animate(delta: float, speed: float) -> void:
	_state_t -= delta
	if _state_t <= 0.0 and (_state == "bite" or _state == "flinch"):
		_state = "run"
	var down := _state == "idle" or _state == "dead"
	if down:
		if _still > 2 and _rise <= 0.0:
			return                       # à plat et immobile : rien à calculer
		_still += 1
	_rise = move_toward(_rise, 0.0 if down else 1.0, delta * (3.5 if _state == "dead" else 2.2))
	var k := smoothstep(0.0, 1.0, _rise)
	_phase = fposmod(_phase + delta * speed / STRIDE, 1.0)
	var a := _phase * TAU
	var amount := clampf(speed / 0.8, 0.0, 1.0) * k
	var t := Time.get_ticks_msec() * 0.001
	# Le buste se soulève à chaque traction et roule vers le bras qui tire.
	var lift := 0.05 * sin(a * 2.0) * amount
	var roll := sin(a) * 0.16 * amount
	var yaw := cos(a) * 0.2 * amount
	var head := 0.12 * sin(a * 2.0 + 1.0) * amount + 0.04 * sin(t * 1.7) * k
	var head_roll := 0.22 * sin(t * 0.9) * k
	var jaw := (0.16 + 0.12 * sin(t * 7.0)) * k
	var b := 0.0
	if _state == "bite":
		# Il se dresse sur un bras, l'autre griffe, la gueule claque.
		b = sin(clampf((0.75 - _state_t) / 0.75, 0.0, 1.0) * PI)
		lift += 0.62 * b
		roll += 0.18 * b
		head += 0.1 * b
		jaw = 0.5 * b
	elif _state == "flinch":
		var f := _state_t / 0.3
		yaw += sin(f * 9.0) * 0.3 * f
		head += 0.5 * f
	# À plat ventre : la poitrine touche le sol, la joue aussi.
	_skel.position.y = lerpf(-0.05, 0.03 * sin(a * 2.0) * amount, k)
	_os.pose(&"torse", lerpf(-0.42, lift, k), yaw, roll)
	_os.pose(&"ventre", lerpf(0.0, -lift * 0.95, k), -yaw * 1.5, -roll * 0.6)
	_os.pose(&"cou", lerpf(-0.15, head * 0.5 - lift * 0.35, k), -yaw * 0.5)
	_os.pose(&"tete", lerpf(-0.1, head * 0.5 - lift * 0.35 + 0.1, k), -yaw * 0.5 + (1.0 - k) * 0.7, head_roll)
	_os.pose(&"machoire", -jaw)
	# Les boyaux suivent avec du retard, comme une corde mouillée.
	_os.pose(&"tripes1", lerpf(0.47, 0.02, k), sin(a - 1.0) * 0.28 * amount, 0.0)
	_os.pose(&"tripes2", 0.0, sin(a - 2.1) * 0.4 * amount, 0.0)
	for i in 2:
		_arm(_arms[i], fposmod(_phase + 0.5 * i, 1.0), k, b if i == 0 else 0.0, amount)


## Place une main : au sol pendant la traction, en l'air pour revenir devant.
func _arm(arm: Dictionary, p: float, k: float, claw: float, amount: float) -> void:
	var side: float = arm["cote"]
	var ahead: float
	var up := 0.0
	var back := STANCE * STRIDE
	if p < STANCE:
		ahead = REACH - p * STRIDE
	else:
		var u := (p - STANCE) / (1.0 - STANCE)
		ahead = REACH - back + back * smoothstep(0.0, 1.0, u)
		up = sin(u * PI) * 0.2 * amount
	var wrist := Vector3(side * (0.34 + up * 0.35), 0.13 + up, -ahead)
	# À plat : les bras traînent, étalés, l'un devant, l'autre sur le côté.
	var flat := Vector3(side * 0.42, 0.05, -0.62) if side > 0.0 else Vector3(side * 0.6, 0.05, -0.22)
	wrist = flat.lerp(wrist, k)
	if claw > 0.0:
		wrist = wrist.lerp(Vector3(side * 0.12, 0.85, -0.78), claw)
	wrist.y -= _skel.position.y
	var b: Array[int] = arm["os"]
	var r: Array[Transform3D] = arm["repos"]
	var par := _skel.get_bone_global_pose(_skel.get_bone_parent(b[0]))
	var s := par * _skel.get_bone_rest(b[0]).origin
	var l1: float = arm["l1"]
	var l2: float = arm["l2"]
	var to := wrist - s
	var d := clampf(to.length(), 0.12, (l1 + l2) * 0.985)
	var dir := to.normalized()
	# Coude levé et écarté, comme une patte d'araignée.
	var pole := Vector3(side * 0.75, lerpf(-0.2, 1.0, k), 0.25)
	pole = (pole - dir * pole.dot(dir)).normalized()
	var c := (l1 * l1 + d * d - l2 * l2) / (2.0 * l1 * d)
	var elbow := s + dir * (l1 * c) + pole * (l1 * sqrt(maxf(0.0, 1.0 - c * c)))
	var hand := s + dir * d
	var q1 := _aim(r[0], r[1].origin - r[0].origin, elbow - s)
	var q2 := _aim(r[1], r[2].origin - r[1].origin, hand - elbow)
	# La main reste à plat ; elle se casse vers le bas en l'air.
	var bend := -2.2 * up + 0.5 * claw + 0.5 * (1.0 - k)
	var q3 := Quaternion(Vector3.RIGHT, bend) * r[2].basis.get_rotation_quaternion()
	_skel.set_bone_pose_rotation(b[0], par.basis.get_rotation_quaternion().inverse() * q1)
	_skel.set_bone_pose_rotation(b[1], q1.inverse() * q2)
	_skel.set_bone_pose_rotation(b[2], q2.inverse() * q3)


## Rotation d'un os pour que sa direction de repos vise "want".
func _aim(rest: Transform3D, was: Vector3, want: Vector3) -> Quaternion:
	return Quaternion(was.normalized(), want.normalized()) * rest.basis.get_rotation_quaternion()
