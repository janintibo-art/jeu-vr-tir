class_name Grand8
extends Node3D
## Le niveau 7 : le grand huit de l'horreur.
##
## Le joueur est assis dans un vieux wagon de mine qui file sur un rail,
## pendant un peu plus de 3 minutes, à travers 8 décors (gare, mine, gouffre,
## asile, forêt, grotte, laboratoire, enfer), jusqu'à la Bête de la gorge rouge
## (bete.gd), qu'il faut tuer pour atteindre la gare. Il ne marche pas : il tire sur les
## monstres qui surgissent devant et sur les côtés. Un compteur sur l'avant
## du wagon affiche le nombre de monstres vaincus.
##
## Le trajet est écrit à l'avance (SCENES) puis transformé en une suite de
## points, un par mètre : position, direction, décor, vitesse. Comme le
## trajet est connu, on ne construit que les 110 m de décor devant le wagon
## (un morceau de 24 m par image au plus) et on détruit ce qui est derrière.
##
## Confort en VR : le joueur reste toujours droit (seul le wagon penche),
## les vitesses changent doucement, et les bords de la vue s'assombrissent
## dans les virages et les accélérations.

signal finished(kills: int, total: int)

const STEP := 1.0           # un point de trajet par mètre
const CHUNK := 24           # points par morceau de décor
const VIEW := 110.0         # décor construit devant le wagon (m)
const BEHIND := 30.0        # décor gardé derrière (m)
const SPAWN_AHEAD := 75.0   # les monstres apparaissent à cette distance devant
const ACCEL := 2.5          # m/s² (démarrage, remise en vitesse)
const BRAKE := 4.0          # m/s² (freins avant une chaîne, arrivée)
const GRAV := 8.3           # gravité utile (9,81 moins les frottements)
const VMAX := 24.0          # vitesse maximale (m/s), environ 86 km/h
const CHAIN_V := 3.5        # vitesse de la chaîne dans les montées
const MAX_ZOMBIES := 14
const WHEEL_R := 0.157      # rayon des roues du wagon (m)
const BUTOIR := 17           # le wagon s'arrête à cette distance du fond de la gare (m)
const BEAM := 2.5           # bas des poutres qui frôlent la tête (au-dessus du rail)

## Les décors. w = demi-largeur, h = hauteur du plafond au-dessus du rail,
## sol = hauteur du sol sous le point le plus bas de la scène (décors ouverts :
## forêt, gouffre ; les tunnels ont leur sol sous le rail), v = vitesse de
## croisière sur le plat (m/s), mix = sortes de monstres, dens = un groupe de
## monstres tous les "dens" mètres, ouvert = le sol ne suit pas le rail.
const THEMES := {
	"gare": {"w": 6.0, "h": 6.0, "sol": 0.0, "murs": true, "toit": true, "v": 5.0,
		"brume": Color(0.02, 0.025, 0.03), "dens": 0.0, "lampes": 10.0, "lumiere": Color(0.85, 0.95, 1.0)},
	"mine": {"w": 2.3, "h": 4.0, "sol": 0.0, "murs": true, "toit": true, "v": 9.0,
		"brume": Color(0.02, 0.012, 0.008), "dens": 22.0, "lampes": 14.0, "lumiere": Color(1.0, 0.7, 0.4),
		"mix": {"zombie": 0.7, "chien": 0.3}},
	"gouffre": {"w": 26.0, "h": 24.0, "sol": -14.0, "murs": true, "toit": true, "v": 9.0, "ouvert": true,
		"brume": Color(0.09, 0.025, 0.01), "dens": 26.0, "lampes": 22.0, "lumiere": Color(1.0, 0.5, 0.25),
		"mix": {"chien": 0.6, "zombie": 0.4}},
	"asile": {"w": 2.6, "h": 3.4, "sol": 0.0, "murs": true, "toit": true, "v": 8.5,
		"brume": Color(0.02, 0.025, 0.03), "dens": 16.0, "lampes": 7.0, "lumiere": Color(0.72, 0.9, 1.0),
		"mix": {"zombie": 0.75, "colosse": 0.1, "cracheur": 0.15}},
	"foret": {"w": 40.0, "h": 0.0, "sol": 0.0, "murs": false, "toit": false, "v": 10.0, "ouvert": true,
		"brume": Color(0.12, 0.165, 0.225), "dens": 18.0, "lampes": 0.0, "lumiere": Color(0.6, 0.7, 1.0),
		"mix": {"zombie": 0.5, "chien": 0.35, "colosse": 0.15}},
	"grotte": {"w": 2.0, "h": 3.1, "sol": 0.0, "murs": true, "toit": true, "v": 11.0,
		"brume": Color(0.004, 0.003, 0.002), "dens": 20.0, "lampes": 0.0, "lumiere": Color(0.5, 0.35, 0.25),
		"mix": {"zombie": 0.6, "chien": 0.4}},
	"labo": {"w": 3.2, "h": 4.0, "sol": 0.0, "murs": true, "toit": true, "v": 9.0,
		"brume": Color(0.01, 0.03, 0.015), "dens": 16.0, "lampes": 9.0, "lumiere": Color(0.45, 1.0, 0.55),
		"mix": {"zombie": 0.5, "cracheur": 0.25, "colosse": 0.25}},
	"enfer": {"w": 5.0, "h": 7.0, "sol": 0.0, "murs": true, "toit": true, "v": 10.0,
		"brume": Color(0.05, 0.005, 0.0), "dens": 0.0, "lampes": 11.0, "lumiere": Color(1.0, 0.25, 0.1)},   # le domaine de la Bête
}

## Le trajet, scène par scène : [décor, morceaux]. Morceaux :
##   ["droit", longueur, montée]   ["virage", angle en degrés, rayon, montée]
##   ["chaine", longueur, montée] : montée lente tirée par la chaîne (clac clac)
## La vitesse vient de la pente (on prend de la vitesse en descendant), comme
## un vrai grand huit : après chaque chaîne, une grosse chute.
const SCENES := [
	["gare", [["droit", 25.0, 0.0]]],
	["mine", [["chaine", 55.0, 22.0], ["droit", 8.0, 0.0], ["droit", 38.0, -28.0], ["virage", 90.0, 14.0, 0.0],
		["droit", 25.0, 6.0], ["droit", 22.0, -6.0], ["virage", -110.0, 13.0, -4.0], ["droit", 30.0, 0.0],
		["virage", 60.0, 30.0, 3.0], ["droit", 30.0, -3.0], ["virage", -60.0, 25.0, 0.0], ["droit", 25.0, 0.0]]],
	["gouffre", [["droit", 20.0, 0.0], ["droit", 45.0, -36.0], ["virage", -180.0, 40.0, -12.0], ["droit", 30.0, 10.0],
		["droit", 30.0, -10.0], ["virage", -90.0, 40.0, 0.0], ["chaine", 50.0, 26.0], ["droit", 15.0, 0.0]]],
	["asile", [["droit", 30.0, 0.0], ["virage", 90.0, 12.0, 0.0], ["droit", 28.0, -18.0], ["droit", 12.0, 0.0],
		["virage", -90.0, 12.0, 0.0], ["droit", 25.0, 5.0], ["droit", 25.0, -5.0], ["virage", -60.0, 20.0, 0.0],
		["droit", 30.0, 0.0]]],
	["foret", [["droit", 15.0, 0.0], ["chaine", 55.0, 28.0], ["droit", 8.0, 0.0], ["droit", 42.0, -30.0],
		["virage", 120.0, 14.0, 0.0], ["droit", 25.0, 9.0], ["droit", 25.0, -9.0], ["virage", -90.0, 16.0, 6.0],
		["droit", 28.0, -6.0], ["chaine", 45.0, 24.0], ["droit", 8.0, 0.0], ["droit", 40.0, -26.0]]],
	["grotte", [["droit", 20.0, 0.0], ["virage", 90.0, 10.0, -3.0], ["droit", 30.0, -4.0], ["virage", -100.0, 10.0, 0.0],
		["droit", 25.0, 3.0], ["droit", 25.0, -6.0], ["virage", 70.0, 12.0, 0.0], ["droit", 30.0, 0.0]]],
	["labo", [["droit", 30.0, 0.0], ["virage", 90.0, 15.0, 0.0], ["droit", 40.0, 0.0], ["droit", 30.0, -16.0],
		["virage", -70.0, 14.0, 4.0], ["droit", 30.0, 0.0]]],
	["enfer", [["droit", 15.0, 0.0], ["droit", 40.0, -32.0], ["virage", 160.0, 22.0, -8.0], ["droit", 25.0, 8.0],
		["droit", 25.0, -8.0], ["virage", -90.0, 16.0, 0.0], ["droit", 30.0, 0.0], ["chaine", 45.0, 20.0],
		["virage", 90.0, 20.0, 0.0], ["droit", 40.0, -18.0]]],
	["gare", [["droit", 52.0, 0.0]]],
]
const MOTS := ["TROP TARD", "DEMI-TOUR", "ILS T'ATTENDENT", "AU SECOURS"]
const NOMS := {"gare": "La gare", "mine": "La mine", "gouffre": "Le gouffre", "asile": "Les souterrains de l'asile",
	"foret": "La forêt des pendus", "labo": "Les égouts du laboratoire", "enfer": "La gorge rouge", "grotte": "La grotte"}

var donjon: Donjon
var player: Player
var vr := false
var bench := false

## La Bête (null hors du grand huit).
static var bete: Bete
## Mort face à elle : [mètre du trajet, vaincus, apparus] pour repartir juste avant.
static var reprise := []

var kills := 0
var spawned := 0

var _pts := PackedVector3Array()
var _yaw := PackedFloat32Array()
var _theme := PackedInt32Array()      # index dans _theme_names
var _speed := PackedFloat32Array()
var _floor := PackedFloat32Array()    # hauteur du sol sous chaque point
var _len := PackedFloat32Array()      # longueur réelle (3D) du segment i -> i+1
var _chain := PackedByteArray()       # 1 = montée à la chaîne
var _theme_names: Array[String] = []
var _events: Array = []               # [s, côté, nombre, sorte, en hauteur]
var _next_event := 0

var _s := 0.0                         # distance parcourue sur le rail
var _v := 0.0
var _started := false
var _done := false
var _last_yaw := 0.0
var _cur_theme := -1
var _chunks := {}                     # index -> Node3D
var _wagon: Node3D
var _wagon_body: Node3D
var _counter: Label3D
var _pendu: Mesh                      # mort pendu (Blender, voir Labo.corps)
var _axles: Array[MeshInstance3D] = []  # les 2 essieux : ils tournent avec la vitesse
var _candles: OmniLight3D             # lueur des bougies (vacille)
var _vignette: ShaderMaterial
var _rumble: AudioStreamPlayer3D
var _turn_rate := 0.0
var _accel := 0.0
var _chain_snd: AudioStreamPlayer3D
var _mats := {}
var _tasks := {}                      # morceau -> [tâche, résultat, noeud, début]
static var _box_arr := []             # boîte de 1 m (sommets lus une fois)
static var _cyl_arr := []             # cylindre de rayon 1, hauteur 1
var _env_from := {}
var _fin := 0                         # point d'arrêt du wagon en gare
var _antre := 0.0                     # début de la gorge rouge (m)
var _barrage := 0.0                   # là où la Bête bloque la chaîne (m)
var _bloque := false
var _choc := 0.0                      # secousse du wagon


# =====================================================================
#  Démarrage
# =====================================================================

func setup(d: Donjon, p: Player, is_vr: bool, is_bench: bool) -> void:
	donjon = d
	player = p
	vr = is_vr
	bench = is_bench
	_init_prims()
	_make_materials()
	_build_track()
	_build_wagon()
	bete = Bete.new()
	add_child(bete)
	bete.setup(self)
	Gun.cible = bete.tir
	Zombie.guide = null
	Zombie.on_killed = _on_kill
	Zombie.run_chance = 0.4
	player.rail = true
	player.frozen = false
	if not reprise.is_empty():
		_partir_de(reprise[0])
		kills = reprise[1]
		spawned = reprise[2]
		reprise = []
	# Pour tester : --rail_depart=M part à M mètres, --rail_fige reste immobile.
	var fige := false
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--rail_depart="):
			_partir_de(a.trim_prefix("--rail_depart=").to_float())
		elif a == "--rail_fige":
			fige = true
			_next_event = _events.size()      # pas de monstres : photos du décor
		elif a.begins_with("--rail_regard="):
			player.set("_pitch", a.trim_prefix("--rail_regard=").to_float())
			player.head.rotation.x = a.trim_prefix("--rail_regard=").to_float()
	_last_yaw = _yaw_at(_s)
	_place_wagon()
	player.global_position = _seat()
	player.rotation = Vector3(0, _last_yaw, 0)
	if vr:
		_make_vignette()
	_rumble = _make_rumble()
	_wagon.add_child(_rumble)
	_chain_snd = _make_chain_sound()
	_wagon.add_child(_chain_snd)
	var secs := _ride_time()
	print("[Grand8] Trajet : %d m, environ %d s, %d groupes de monstres." % [_pts.size(), int(secs), _events.size()])
	if bench:
		_report_track()
	for i in 6:
		_build_chunk(int(_s / CHUNK) + i - 1 if _s > CHUNK else i)
	player.message("Accroche-toi...", 2.5)
	await get_tree().create_timer(2.5).timeout
	# On attend que les monstres soient prêts dans la réserve (sinon ils
	# seraient fabriqués en pleine course : à-coups).
	var wait := 0.0
	while is_inside_tree() and Pool.free_count(&"zombie") < MAX_ZOMBIES + 6 and wait < 15.0:
		await get_tree().process_frame
		wait += get_process_delta_time()
	if not is_inside_tree() or fige:
		return
	_started = true


func _partir_de(s: float) -> void:
	_s = clampf(s, 0.0, _fin - 2.0)
	_v = _speed[int(_s)]
	_next_event = 0
	while _next_event < _events.size() and float(_events[_next_event][0]) < _s:
		_next_event += 1


## Le joueur vient de mourir : si la Bête est déjà sortie, on repartira juste
## avant elle, pas du début (3 minutes de trajet).
func garder_reprise() -> void:
	if bete.state != "cachee":
		reprise = [_antre - 20.0, kills, spawned]


func _exit_tree() -> void:
	if bete and bete.g8 == self:
		bete = null
		Gun.cible = Callable()
	for t: Array in _tasks.values():
		WorkerThreadPool.wait_for_task_completion(t[0])
	_tasks.clear()
	if Zombie.on_killed == Callable(self, "_on_kill"):
		Zombie.on_killed = Callable()
	if player and is_instance_valid(player):
		player.rail = false


# =====================================================================
#  Le trajet
# =====================================================================

func _build_track() -> void:
	var pos := Vector3.ZERO
	var yaw := 0.0
	for si in SCENES.size():
		var tn: String = SCENES[si][0]
		var ti := _theme_names.find(tn)
		if ti < 0:
			ti = _theme_names.size()
			_theme_names.append(tn)
		var th: Dictionary = THEMES[tn]
		var scene_start := _pts.size()
		for piece: Array in SCENES[si][1]:
			var length := 0.0
			var turn := 0.0
			var rise := 0.0
			var chain: bool = piece[0] == "chaine"
			if piece[0] == "virage":
				turn = deg_to_rad(float(piece[1]))
				length = absf(turn) * float(piece[2])
				rise = float(piece[3])
			else:
				length = float(piece[1])
				rise = float(piece[2])
			var n := maxi(1, int(round(length / STEP)))
			for i in n:
				yaw += turn / n
				# La chaîne monte à pente constante ; le reste en douceur
				# (pente nulle aux raccords, raide au milieu).
				var a := float(i) / n
				var b := float(i + 1) / n
				if not chain:
					a = smoothstep(0.0, 1.0, a)
					b = smoothstep(0.0, 1.0, b)
				pos += _fwd(yaw) * STEP
				pos.y += rise * (b - a)
				_pts.append(pos)
				_yaw.append(yaw)
				_theme.append(ti)
				_speed.append(float(th["v"]))
				_chain.append(1 if chain else 0)
				_floor.append(pos.y)
		# Décors ouverts : un sol plat sous le point le plus bas de la scène,
		# le rail passe au-dessus sur des pylônes.
		if th.get("ouvert", false):
			var low := INF
			for i in range(scene_start, _pts.size()):
				low = minf(low, _pts[i].y)
			for i in range(scene_start, _pts.size()):
				_floor[i] = low + float(th["sol"])
		# Monstres de la scène (pas dans les chaînes raides ni les chutes).
		var dens: float = th["dens"]
		if dens > 0.0:
			var rng := RandomNumberGenerator.new()
			rng.seed = 700 + si
			var s := float(scene_start) + 18.0
			while s < _pts.size() - 10:
				var side: int = ([-1, 1, 0][rng.randi_range(0, 2)] as int) if tn != "gouffre" else 0
				var count := rng.randi_range(1, 3 if tn != "enfer" else 4)
				var up := tn in ["mine", "asile", "labo", "grotte"] and rng.randf() < 0.18
				_events.append([s, side, count, _pick(th["mix"], rng), up])
				s += dens * rng.randf_range(0.7, 1.3)
	_len.resize(_pts.size())
	for i in _pts.size() - 1:
		_len[i] = _pts[i].distance_to(_pts[i + 1])
	_len[_pts.size() - 1] = STEP
	_fin = _pts.size() - 1 - BUTOIR
	_antre = _theme.find(_theme_names.find("enfer"))
	# Elle barre la dernière montée, 12 m avant le sommet.
	_barrage = _chain.rfind(1) - 12.0
	_compute_speed()


## La vitesse en chaque point, comme un vrai grand huit : l'énergie se garde
## (on descend : on accélère, on monte : on ralentit), un peu de frottement
## ramène vers la vitesse de croisière sur le plat, des "pneus" relancent le
## wagon s'il est trop lent, la chaîne monte à vitesse fixe, et on freine
## avant la chaîne et à l'arrivée.
func _compute_speed() -> void:
	var n := _fin + 1                     # après, le wagon n'y va jamais
	var cruise := _speed.duplicate()
	_speed[0] = 0.0
	for i in range(1, n):
		if _chain[i]:
			_speed[i] = CHAIN_V
			continue
		var v0 := _speed[i - 1]
		var dy := _pts[i].y - _pts[i - 1].y
		var v2 := v0 * v0 - 2.0 * GRAV * dy
		var c := cruise[i]
		if v2 > c * c and dy > -0.05:
			v2 -= (v2 - c * c) * 0.012 * _len[i - 1]      # frottement
		var boost := v0 * v0 + 2.0 * ACCEL * _len[i - 1]  # pneus de relance
		if v2 < c * c:
			v2 = maxf(v2, minf(c * c, boost))
		_speed[i] = clampf(sqrt(maxf(v2, 0.0)), 1.2, VMAX)
	for i in range(n - 1, _speed.size()):
		_speed[i] = 0.0
	# Freinage : avant les chaînes et à l'arrivée (la gravité aide en montée).
	for i in range(n - 2, -1, -1):
		var dy := _pts[i + 1].y - _pts[i].y
		var dec := BRAKE + maxf(0.0, GRAV * dy / _len[i])
		_speed[i] = minf(_speed[i], sqrt(_speed[i + 1] * _speed[i + 1] + 2.0 * dec * _len[i]))
	for i in n - 1:
		_speed[i] = maxf(_speed[i], 1.2)


## Pour les tests : vitesse maxi, plus grosse chute, et morceaux du trajet
## qui se croisent (deux tunnels qui se traversent).
func _report_track() -> void:
	var vmax := 0.0
	var lo := INF
	var hi := -INF
	for i in _pts.size():
		vmax = maxf(vmax, _speed[i])
		lo = minf(lo, _pts[i].y)
		hi = maxf(hi, _pts[i].y)
	print("[Grand8] vitesse maxi %.1f m/s (%d km/h), altitude de %.0f à %.0f m" % [vmax, int(vmax * 3.6), lo, hi])
	var bad := 0
	for i in range(0, _pts.size(), 3):
		var ti: Dictionary = THEMES[_theme_names[_theme[i]]]
		for j in range(i + 80, mini(i + int(VIEW + BEHIND) + 10, _pts.size()), 3):
			var tj: Dictionary = THEMES[_theme_names[_theme[j]]]
			var a := _pts[i]
			var b := _pts[j]
			var dh := Vector2(a.x - b.x, a.z - b.z).length()
			var lim := float(ti["w"]) + float(tj["w"]) if (ti["murs"] or tj["murs"]) else 3.0
			var hv := maxf(float(ti["h"]), float(tj["h"])) + 2.0
			if dh < lim and absf(a.y - b.y) < hv:
				bad += 1
				if bad <= 8:
					print("[Grand8] croisement : %d (%s) et %d (%s), %.1f m" % [i, _theme_names[_theme[i]], j, _theme_names[_theme[j]], dh])
	print("[Grand8] croisements : %d" % bad)


func _pick(mix: Dictionary, rng: RandomNumberGenerator) -> String:
	var total := 0.0
	for k: String in mix:
		total += float(mix[k])
	var r := rng.randf() * total
	for k: String in mix:
		r -= float(mix[k])
		if r <= 0.0:
			return k
	return "zombie"


func _ride_time() -> float:
	var t := 0.0
	for i in _speed.size() - 1:
		t += _len[i] / maxf(0.5, (_speed[i] + _speed[i + 1]) * 0.5)
	return t


static func _fwd(yaw: float) -> Vector3:
	return Vector3(-sin(yaw), 0, -cos(yaw))


static func _right(yaw: float) -> Vector3:
	return Vector3(cos(yaw), 0, -sin(yaw))


## Point du rail à la distance s (interpolé).
func _at(s: float) -> Vector3:
	var i := clampi(int(s / STEP), 0, _pts.size() - 2)
	var f := clampf(s / STEP - i, 0.0, 1.0)
	return _pts[i].lerp(_pts[i + 1], f)


func _yaw_at(s: float) -> float:
	var i := clampi(int(s / STEP), 0, _pts.size() - 2)
	var f := clampf(s / STEP - i, 0.0, 1.0)
	return lerp_angle(_yaw[i], _yaw[i + 1], f)


# =====================================================================
#  Chaque image
# =====================================================================

func _physics_process(delta: float) -> void:
	if _pts.is_empty():
		return
	if _started and not _done:
		var i := clampi(int(_s / STEP), 0, _speed.size() - 2)
		var f := clampf(_s / STEP - i, 0.0, 1.0)
		var target := lerpf(_speed[i], _speed[i + 1], f)
		if _s >= _barrage and bete.barre_la_route():
			target = 0.0              # la Bête retient le wagon tant qu'elle vit
			if not _bloque:
				_bloque = true
				player.message("Elle bloque la chaîne !\nAchève-la !", 3.0)
		elif bete.state == "chute":
			target = maxf(target, 7.0 if _chain[i] else 0.0)   # plus rien ne retient la chaîne
		var before_v := _v
		_v = move_toward(_v, target, 20.0 * delta)
		_accel = lerpf(_accel, (_v - before_v) / maxf(delta, 0.001), 0.15)
		# _s compte les points du trajet ; un segment raide est plus long.
		_s = minf(_s + _v * delta * STEP / _len[i], _fin * STEP)
		if _s >= _antre + 9.0 and bete.state == "cachee":
			bete.surgir()
		if _s >= _fin * STEP - 0.5 and _v < 1.5:
			_finish()
	var before := _last_yaw
	_place_wagon()
	bete.placer(delta)
	# Le joueur suit le wagon (position) et ses virages (cap), mais garde
	# son propre regard : à la souris, ou la tête dans le casque.
	var y := _yaw_at(_s)
	var dy := wrapf(y - before, -PI, PI)
	_last_yaw = y
	player.rotation.y += dy
	player.global_position = _seat()
	player.velocity = Vector3.ZERO
	_turn_rate = lerpf(_turn_rate, absf(dy) / maxf(delta, 0.001), 0.1)


func _process(delta: float) -> void:
	if _pts.is_empty():
		return
	_stream_chunks()
	# Pas de monstre avant le départ : la réserve n'est peut-être pas prête (v31).
	if _started:
		_spawn_events()
	_tidy_zombies()
	_update_theme(delta)
	_counter.text = str(kills)
	for ax in _axles:
		ax.rotation.x = fposmod(ax.rotation.x - _v * delta / WHEEL_R, TAU)
	var tc := Time.get_ticks_msec() * 0.001
	_candles.light_energy = 0.7 + 0.1 * sin(tc * 9.0) + 0.07 * sin(tc * 23.0 + 1.0)
	var on_chain := _chain[clampi(int(_s / STEP), 0, _chain.size() - 1)] == 1 and _started and not _done and _v > 0.3
	if _rumble:
		_rumble.pitch_scale = 0.5 + _v / 14.0
		_rumble.volume_db = linear_to_db(clampf(_v / 8.0, 0.05, 1.0)) - (14.0 if on_chain else 6.0)
	if _chain_snd and _chain_snd.playing != on_chain:
		_chain_snd.playing = on_chain
	if _vignette:
		var k := clampf(_turn_rate * 0.9 + absf(_accel) * 0.05, 0.0, 0.75)
		var cur: float = _vignette.get_shader_parameter("force")
		_vignette.set_shader_parameter("force", lerpf(cur, k, 3.0 * delta))


func _place_wagon() -> void:
	var p := _at(_s)
	var y := _yaw_at(_s)
	_wagon.global_position = p
	_wagon.rotation.y = y
	# Le wagon (pas le joueur) penche dans les pentes.
	var ahead := _at(_s + 1.5)
	var pitch := atan2(ahead.y - p.y, Vector2(ahead.x - p.x, ahead.z - p.z).length())
	_wagon_body.rotation.x = lerpf(_wagon_body.rotation.x, pitch, 0.25)
	# Et se couche dans les virages (plus fort quand ça va vite).
	var curv := wrapf(_yaw_at(_s + 2.0) - _yaw_at(_s - 2.0), -PI, PI) / 4.0
	var roll := clampf(curv * _v * _v * 0.025, -0.75, 0.75)
	_wagon_body.rotation.z = lerpf(_wagon_body.rotation.z, roll, 0.15)
	# Secousse (coup de griffe, choc) : le wagon tremble, jamais la vue.
	_choc = maxf(0.0, _choc - 0.02)
	var t := Time.get_ticks_msec() * 0.001
	_wagon_body.position = Vector3(sin(t * 47.0), absf(sin(t * 61.0)), 0.0) * 0.05 * _choc


func secousse(force: float) -> void:
	_choc = maxf(_choc, force)


## Où en est le wagon, en mètres de trajet.
func pos_rail() -> float:
	return _s


## Là où la Bête finit sa chute, au fond de la gare.
func fond_gare() -> float:
	return _fin + 9.5


func bete_vaincue() -> void:
	kills += 1
	spawned += 1
	Sauvegarde.tues += 1
	player.message("Le coeur a éclaté !", 2.5)


func _seat() -> Vector3:
	return _wagon.global_position + Vector3(0, 0.35, 0) + _fwd(_wagon.rotation.y) * 0.1


func _finish() -> void:
	_done = true
	_v = 0.0
	bete.dernier_souffle()
	var msg := "La bête est morte. Fin du voyage !\nMonstres vaincus : %d sur %d" % [kills, spawned]
	print("[Grand8] %s" % msg.replace("\n", " "))
	player.message(msg, 6.0)
	await get_tree().create_timer(6.0).timeout
	finished.emit(kills, spawned)


func _on_kill(_z: Zombie) -> void:
	kills += 1
	Sauvegarde.tues += 1


# =====================================================================
#  Décor : morceaux de 24 m construits devant, détruits derrière
# =====================================================================

func _stream_chunks() -> void:
	_poll_tasks()
	var first := maxi(0, int((_s - BEHIND) / (CHUNK * STEP)))
	var last := mini(int((_s + VIEW) / (CHUNK * STEP)), (_pts.size() - 2) / CHUNK)
	for ci: int in _chunks.keys():
		if ci < first or ci > last:
			(_chunks[ci] as Node).queue_free()
			_chunks.erase(ci)
	for ci in range(first, last + 1):
		if not _chunks.has(ci) and _tasks.size() < 2:
			_request_chunk(ci)


## v32 : le calcul d'un morceau (des milliers de sommets) se fait dans un
## fil à part ; le jeu n'ajoute ensuite que le résultat, par petits bouts,
## dans le budget de temps de chaque image (Streamer.queue_build).
func _request_chunk(ci: int) -> void:
	var root := Node3D.new()
	root.name = "Rail_%d" % ci
	add_child(root)
	_chunks[ci] = root
	var out := {}
	var id := WorkerThreadPool.add_task(_plan_chunk.bind(ci, out), false, "morceau de rail")
	_tasks[ci] = [id, out, root, Time.get_ticks_usec()]


func _poll_tasks() -> void:
	for ci: int in _tasks.keys():
		var t: Array = _tasks[ci]
		if not WorkerThreadPool.is_task_completed(t[0]):
			continue
		WorkerThreadPool.wait_for_task_completion(t[0])
		_tasks.erase(ci)
		var root: Node3D = t[2]
		if not is_instance_valid(root) or root.is_queued_for_deletion():
			continue
		var out: Dictionary = t[1]
		var prio := 900 - ci
		for m: Array in out["meshes"]:
			Streamer.queue_build(_apply_mesh.bind(root, m[0], m[1]), prio)
		if not (out["col"] as PackedVector3Array).is_empty():
			Streamer.queue_build(_apply_col.bind(root, out["col"]), prio)
		var nodes: Array = out["nodes"]
		var k := 0
		while k < nodes.size():
			Streamer.queue_build(_apply_nodes.bind(root, nodes.slice(k, k + 12)), prio)
			k += 12


## Construit un morceau tout de suite (au début du niveau, écran noir).
func _build_chunk(ci: int) -> void:
	if _chunks.has(ci):
		return
	var root := Node3D.new()
	root.name = "Rail_%d" % ci
	add_child(root)
	_chunks[ci] = root
	var out := {}
	_plan_chunk(ci, out)
	for m: Array in out["meshes"]:
		_apply_mesh(root, m[0], m[1])
	_apply_col(root, out["col"])
	_apply_nodes(root, out["nodes"])


func _apply_mesh(root: Node3D, mat: Material, arrays: Array) -> void:
	if not is_instance_valid(root) or root.is_queued_for_deletion():
		return
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mi := MeshInstance3D.new()
	mi.mesh = am
	mi.material_override = mat
	root.add_child(mi)


func _apply_col(root: Node3D, col: PackedVector3Array) -> void:
	if col.is_empty() or not is_instance_valid(root) or root.is_queued_for_deletion():
		return
	var body := StaticBody3D.new()
	body.collision_layer = 1
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(col)
	shape.backface_collision = true
	var cs := CollisionShape3D.new()
	cs.shape = shape
	body.add_child(cs)
	root.add_child(body)


## Les objets du décor décrits par le fil de calcul : ["mi", maillage,
## matière, transformation, distance max], ["omni", couleur, énergie,
## portée, atténuation, position, en panne], ["texte", texte, transformation].
func _apply_nodes(root: Node3D, nodes: Array) -> void:
	if not is_instance_valid(root) or root.is_queued_for_deletion():
		return
	for nd: Array in nodes:
		match String(nd[0]):
			"mi":
				var mi := MeshInstance3D.new()
				mi.mesh = nd[1]
				if nd[2] != null:
					mi.material_override = nd[2]
				mi.transform = nd[3]
				if float(nd[4]) > 0.0:
					mi.visibility_range_end = nd[4]
				root.add_child(mi)
			"omni":
				var light := OmniLight3D.new()
				light.light_color = nd[1]
				light.light_energy = nd[2]
				light.omni_range = nd[3]
				light.omni_attenuation = nd[4]
				light.position = nd[5]
				if nd[6]:
					light.set_meta("broken", true)
				root.add_child(light)
			"texte":
				var lb := _mot(nd[1])
				lb.transform = nd[2]
				root.add_child(lb)


## Un mot écrit au sang sur un mur.
static func _mot(txt: String) -> Label3D:
	var lb := Label3D.new()
	lb.text = txt
	lb.font_size = 100
	lb.pixel_size = 0.005
	lb.modulate = Color(0.45, 0.01, 0.0)
	lb.shaded = true
	return lb


## Calcul d'un morceau (fil à part : aucun noeud, aucun appel au rendu).
## Remplit out : meshes = [[matière, tableaux]], col = triangles du sol,
## nodes = objets à poser (voir _apply_nodes).
func _plan_chunk(ci: int, out: Dictionary) -> void:
	out["meshes"] = []
	out["col"] = PackedVector3Array()
	out["nodes"] = []
	var a := ci * CHUNK
	var b := mini(a + CHUNK, _pts.size() - 1)
	if a >= b:
		return
	var nodes: Array = out["nodes"]
	var rng := RandomNumberGenerator.new()
	rng.seed = 9100 + ci
	var surf := {}                    # matière -> SurfaceTool
	var col := PackedVector3Array()   # triangles du sol (collision)
	for i in range(a, b):
		var th: Dictionary = THEMES[_theme_names[_theme[i]]]
		var th2: Dictionary = THEMES[_theme_names[_theme[i + 1]]]
		var tn: String = _theme_names[_theme[i]]
		var p0 := _pts[i]
		var p1 := _pts[i + 1]
		var r0 := _right(_yaw[i])
		var r1 := _right(_yaw[i + 1])
		if _theme[i] != _theme[i + 1]:
			th2 = th
		var w0: float = th["w"]
		var w1: float = th2["w"]
		var f0 := _floor[i] - p0.y         # sol par rapport au rail (0 ou négatif)
		var f1 := (_floor[i + 1] if _theme[i] == _theme[i + 1] else _floor[i]) - p1.y
		var h0: float = th["h"]
		var h1: float = th2["h"]
		var u0 := float(i) / 2.5
		var u1 := float(i + 1) / 2.5
		# Sol (ou fond du gouffre).
		var fl := [p0 - r0 * w0 + Vector3(0, f0, 0), p0 + r0 * w0 + Vector3(0, f0, 0),
			p1 + r1 * w1 + Vector3(0, f1, 0), p1 - r1 * w1 + Vector3(0, f1, 0)]
		if th["murs"]:
			_quad(_st(surf, _mat(tn, "sol")), fl, Vector3.UP, [Vector2(u0, 0), Vector2(u0, w0 * 0.8), Vector2(u1, w1 * 0.8), Vector2(u1, 0)])
		else:
			_open_floor(_st(surf, _mat(tn, "sol")), i, p0 + Vector3(0, f0, 0), p1 + Vector3(0, f1, 0), r0, r1, w0)
		col.append_array(PackedVector3Array([fl[0], fl[1], fl[2], fl[0], fl[2], fl[3]]))
		if f0 < -0.5:
			# Pont : un tablier étroit sous le rail, et des pylônes jusqu'en bas.
			var dk := [p0 - r0 * 0.9 + Vector3(0, -0.05, 0), p0 + r0 * 0.9 + Vector3(0, -0.05, 0),
				p1 + r1 * 0.9 + Vector3(0, -0.05, 0), p1 - r1 * 0.9 + Vector3(0, -0.05, 0)]
			_quad(_st(surf, _mats["bois"]), dk, Vector3.UP, [Vector2(u0, 0), Vector2(u0, 0.7), Vector2(u1, 0.7), Vector2(u1, 0)])
			col.append_array(PackedVector3Array([dk[0], dk[1], dk[2], dk[0], dk[2], dk[3]]))
			if i % 4 == 0:
				var metal := tn == "foret"
				var pm: Material = _mats["rail"] if metal else _mats["bois"]
				for sd: float in [-0.8, 0.8]:
					var post := p0 + r0 * sd
					_box(_st(surf, pm), post + Vector3(0, f0 * 0.5 - 0.1, 0), Vector3(0.22, -f0, 0.22), _yaw[i])
				var y := -2.5
				while y > f0 + 1.0:
					_box(_st(surf, pm), p0 + Vector3(0, y, 0), Vector3(1.9, 0.18, 0.18), _yaw[i])
					y -= 6.0
		if th["murs"]:
			for sd: float in [-1.0, 1.0]:
				var top0 := h0 if th["toit"] else 3.0
				var top1 := h1 if th2["toit"] else 3.0
				var wl := [p0 + r0 * w0 * sd + Vector3(0, f0, 0), p0 + r0 * w0 * sd + Vector3(0, top0, 0),
					p1 + r1 * w1 * sd + Vector3(0, top1, 0), p1 + r1 * w1 * sd + Vector3(0, f1, 0)]
				_quad(_st(surf, _mat(tn, "mur")), wl, -r0 * sd, [Vector2(u0, (p0.y + f0) / 2.5), Vector2(u0, (p0.y + top0) / 2.5), Vector2(u1, (p1.y + top1) / 2.5), Vector2(u1, (p1.y + f1) / 2.5)])
		if th["toit"]:
			var cl := [p0 - r0 * w0 + Vector3(0, h0, 0), p0 + r0 * w0 + Vector3(0, h0, 0),
				p1 + r1 * w1 + Vector3(0, h1, 0), p1 - r1 * w1 + Vector3(0, h1, 0)]
			_quad(_st(surf, _mat(tn, "plafond")), cl, Vector3.DOWN, [Vector2(u0, 0), Vector2(u0, w0 * 0.8), Vector2(u1, w1 * 0.8), Vector2(u1, 0)])
		# Rails et traverses (inclinés comme la pente), chaîne au milieu.
		var pitch := atan2(p1.y - p0.y, STEP)
		for sd: float in [-0.55, 0.55]:
			_box(_st(surf, _mats["rail"]), (p0 + p1) * 0.5 + r0 * sd + Vector3(0, 0.07, 0), Vector3(0.07, 0.1, _len[i] + 0.04), _yaw[i], pitch)
		_box(_st(surf, _mats["bois"]), p0 + Vector3(0, 0.02, 0), Vector3(1.6, 0.06, 0.22), _yaw[i], pitch)
		if _chain[i]:
			_box(_st(surf, _mats["chaine"]), (p0 + p1) * 0.5 + Vector3(0, 0.1, 0), Vector3(0.08, 0.05, _len[i] + 0.04), _yaw[i], pitch)
		# Entrée de grotte : on sort du dehors et on plonge dans un trou noir.
		if i > 0 and _theme[i - 1] != _theme[i] and THEMES[_theme_names[_theme[i - 1]]].get("ouvert", false) and not th.get("ouvert", false):
			_cave_mouth(surf, tn, p0, r0, _yaw[i], w0, h0, f0)
		# Ce qui frôle la tête.
		_near_miss(nodes, surf, tn, i, p0, r0, th, rng)
		# Décor du thème.
		_decorate(nodes, surf, tn, i, p0, r0, th, rng)
	if b == _pts.size() - 1:
		# Le fond de la gare : c'est là que la Bête finit sa chute.
		var e := _pts[b]
		var er := _right(_yaw[b]) * 6.0
		_quad(_st(surf, _mat("gare", "mur")), [e - er, e + er, e + er + Vector3(0, 6, 0), e - er + Vector3(0, 6, 0)],
			-_fwd(_yaw[b]), [Vector2(0, 0), Vector2(4.8, 0), Vector2(4.8, 2.4), Vector2(0, 2.4)])
	for mat: Material in surf:
		var st: SurfaceTool = surf[mat]
		st.generate_tangents()
		(out["meshes"] as Array).append([mat, st.commit_to_arrays()])
	out["col"] = col


## Sol d'un décor sans murs (forêt), plus large que le rayon des virages :
## au-delà du centre du virage la bande se retourne, et on voyait des rayures
## vides. On la coupe au centre et on remet l'autre moitié à l'endroit. La
## texture suit le monde (x, z) : les bandes qui se recouvrent sont identiques.
func _open_floor(st: SurfaceTool, i: int, c0: Vector3, c1: Vector3, r0: Vector3, r1: Vector3, w: float) -> void:
	var turn := wrapf(_yaw[i + 1] - _yaw[i], -PI, PI)
	var radius := STEP / maxf(absf(turn), 0.0001)
	for sd: float in [-1.0, 1.0]:
		# Virage à gauche (turn > 0) : le centre est du côté gauche (sd = -1).
		var cuts: Array[float] = [0.0, w]
		if turn * sd < 0.0 and radius < w:
			cuts = [0.0, radius, w]
		for k in cuts.size() - 1:
			var q: Array = [c0 + r0 * cuts[k] * sd, c0 + r0 * cuts[k + 1] * sd, c1 + r1 * cuts[k + 1] * sd, c1 + r1 * cuts[k] * sd]
			for t: Array in [[0, 1, 2], [0, 2, 3]]:
				var area := ((q[t[1]] - q[t[0]]) as Vector3).cross(q[t[2]] - q[t[0]]).y
				if absf(area) < 0.0001:
					continue              # au centre du virage : triangle vide
				if area > 0.0:
					t = [t[0], t[2], t[1]]
				for j: int in t:
					var v: Vector3 = q[j]
					st.set_normal(Vector3.UP)
					st.set_uv(Vector2(v.x, v.z) / 2.5)
					st.add_vertex(v)


## Objets propres à chaque décor : étais de mine, lits de l'asile, cuves du
## labo, arbres et tombes de la forêt, chaînes de l'enfer, lampes.
func _decorate(nodes: Array, surf: Dictionary, tn: String, i: int, p: Vector3, r: Vector3, th: Dictionary, rng: RandomNumberGenerator) -> void:
	var w: float = th["w"]
	var yaw := _yaw[i]
	var fy := _floor[i] - p.y           # sol sous le rail (0 dans les tunnels)
	match tn:
		"mine":
			if i % 4 == 0:
				for sd: float in [-1.0, 1.0]:
					_box(_st(surf, _mats["bois"]), p + r * (w - 0.15) * sd + Vector3(0, 1.9, 0), Vector3(0.2, 3.8, 0.2), yaw)
				_box(_st(surf, _mats["bois"]), p + Vector3(0, 3.8, 0), Vector3(w * 2.0, 0.22, 0.22), yaw)
		"gouffre":
			# Au fond du gouffre, des braises : on voit le vide sous le pont.
			if i % 20 == 0:
				nodes.append(["omni", Color(1.0, 0.35, 0.1), 5.0, 30.0, 1.2, p + r * rng.randf_range(-8.0, 8.0) + Vector3(0, fy + 3.0, 0), false])
			if i % 7 == 0:
				for sd: float in [-1.0, 1.0]:
					var q := p + r * rng.randf_range(6.0, w - 2.0) * sd + Vector3(0, fy, 0)
					var k := rng.randf_range(1.0, 4.0)
					_box(_st(surf, _mat(tn, "mur")), q + Vector3(0, k * 1.5, 0), Vector3(k, k * 3.0, k), rng.randf() * TAU)
		"asile":
			if i % 6 == 0:
				var sd := 1.0 if (i / 6) % 2 == 0 else -1.0
				_mesh(nodes, Asile.meshes["lits"], p + r * (w - 1.1) * sd, yaw + (PI * 0.5 if sd > 0 else -PI * 0.5))
			if i % 37 == 5:
				var txt: String = MOTS[rng.randi_range(0, 3)]
				var sd := 1.0 if rng.randf() < 0.5 else -1.0
				nodes.append(["texte", txt, Transform3D(Basis(Vector3.UP, yaw - sd * PI * 0.5), p + r * (w - 0.02) * sd + Vector3(0, 1.8, 0))])
		"labo":
			if i % 5 == 0:
				for sd: float in [-1.0, 1.0]:
					_mesh(nodes, Labo.meshes["cuves"], p + r * (w - 0.8) * sd, yaw)
		"foret":
			if i % 2 == 0:
				for sd: float in [-1.0, 1.0]:
					var d := rng.randf_range(5.0, 36.0)
					var q := p + r * d * sd + Vector3(0, fy, 0)
					var k := rng.randf_range(0.8, 1.5)
					# Arbres morts (Blender) ; près du rail, un mort pend parfois
					# à la grosse branche (3,4 m de haut, 1,3 m à droite du tronc).
					var pendu := d < 14.0 and rng.randf() < 0.45
					var a := rng.randf() * TAU
					_mesh(nodes, Nature.arbres[0 if pendu else rng.randi_range(0, 1)], q, a, Vector3.ONE * k)
					if pendu:
						_mesh(nodes, _pendu, q + Vector3(1.3, 0, 0).rotated(Vector3.UP, a) * k + Vector3(0, 3.4 * k - 0.74, 0), rng.randf() * TAU)
			if i % 5 == 0:
				var sd := 1.0 if rng.randf() < 0.5 else -1.0
				var q := p + r * rng.randf_range(3.0, 9.0) * sd + Vector3(0, fy, 0)
				_box(_st(surf, _mats["pierre"]), q + Vector3(0, 0.45, 0), Vector3(0.6, 0.9, 0.14), yaw + rng.randf_range(-0.3, 0.3))
		"enfer":
			if i % 3 == 0:
				# Sur les côtés : le milieu est à la Bête.
				var q := p + r * rng.randf_range(3.0, w - 0.5) * (1.0 if rng.randf() < 0.5 else -1.0)
				var ln := rng.randf_range(1.0, 3.5)
				_box(_st(surf, _mats["chaine"]), q + Vector3(0, float(th["h"]) - ln * 0.5, 0), Vector3(0.05, ln, 0.05), yaw)
				if rng.randf() < 0.25:
					# Un corps pendu au bout de la chaîne.
					_mesh(nodes, _pendu, q + Vector3(0, float(th["h"]) - ln - 0.72, 0), rng.randf() * TAU)
		"grotte":
			# Stalagmites et stalactites le long des parois.
			if i % 3 == 0:
				var sd := 1.0 if rng.randf() < 0.5 else -1.0
				var k := rng.randf_range(0.3, 0.7)
				var ln := rng.randf_range(0.6, 1.6)
				var top := rng.randf() < 0.5
				var q := p + r * (w - k * 0.5) * sd + Vector3(0, float(th["h"]) - ln * 0.5 if top else ln * 0.5, 0)
				_box(_st(surf, _mat(tn, "mur")), q, Vector3(k, ln, k), rng.randf() * TAU)
		"gare":
			if i % 8 == 0:
				for sd: float in [-1.0, 1.0]:
					_box(_st(surf, _mat(tn, "mur")), p + r * (w - 1.5) * sd + Vector3(0, float(th["h"]) * 0.5, 0), Vector3(0.6, float(th["h"]), 0.6), yaw)
	var spacing: float = th["lampes"]
	if spacing > 0.0 and i % int(spacing) == 0:
		var lp := p + Vector3(0, minf(float(th["h"]) - 0.3, 3.6), 0)
		if tn == "gouffre":
			lp = p + Vector3(0, 2.2, 0) + r * 1.0
		nodes.append(["mi", Kit.mesh_lamp, Asile.mat_neon if tn in ["asile", "labo", "gare"] else Kit.mat_lamp,
			Transform3D(Basis(Vector3.UP, yaw), lp + Vector3(0, 0.1, 0)), 0.0])
		var broken := tn == "asile" and rng.randf() < 0.5
		nodes.append(["omni", th["lumiere"], 2.6, 14.0, 1.4, lp, broken])


## La bouche d'une grotte : une falaise de roche avec juste le trou du
## tunnel, posée en travers du rail à l'entrée.
func _cave_mouth(surf: Dictionary, tn: String, p: Vector3, r: Vector3, yaw: float, w: float, h: float, f: float) -> void:
	var m := _mat(tn, "mur")
	var big := 30.0
	var depth := 2.5
	var c := p + _fwd(yaw) * (depth * 0.5)
	var bottom := minf(f, 0.0) - 20.0
	for sd: float in [-1.0, 1.0]:
		_box(_st(surf, m), c + r * (w + big * 0.5) * sd + Vector3(0, (bottom + h + 25.0) * 0.5, 0), Vector3(big, h + 25.0 - bottom, depth), yaw)
	_box(_st(surf, m), c + Vector3(0, h + 12.5, 0), Vector3(w * 2.0 + 0.2, 25.0, depth), yaw)
	_box(_st(surf, m), c + Vector3(0, (bottom - 0.05) * 0.5, 0), Vector3(w * 2.0 + 0.2, -bottom - 0.05, depth), yaw)
	# Quelques rochers qui dépassent autour du trou.
	for k in 6:
		var a := TAU * k / 6.0
		var q := c + r * cos(a) * (w + 1.2) + Vector3(0, h * 0.5 + sin(a) * (h * 0.5 + 1.0), 0) - _fwd(yaw) * 1.2
		_box(_st(surf, m), q, Vector3(1.6, 1.4, 1.2), yaw + a)


## Des objets qui passent juste au-dessus ou à côté de la tête : poutres de
## mine, tuyaux du labo, roches de la grotte, corps pendus de l'enfer. Le bas
## reste à BEAM m au-dessus du rail (la tête est vers 2 m) : ça frôle sans
## jamais toucher. Plus serrés là où le wagon va vite.
func _near_miss(nodes: Array, surf: Dictionary, tn: String, i: int, p: Vector3, r: Vector3, th: Dictionary, rng: RandomNumberGenerator) -> void:
	if _chain[i] or i < 30:
		return
	var every := 11 if _speed[i] > 13.0 else 19
	if (i + 5) % every != 0:
		return
	var yaw := _yaw[i]
	var h: float = th["h"]
	match tn:
		"mine", "gare":
			if h > BEAM + 0.3:
				var w: float = th["w"]
				_box(_st(surf, _mats["bois"]), p + Vector3(0, BEAM + 0.13, 0), Vector3(w * 2.0, 0.26, 0.3), yaw)
				if h > BEAM + 0.5:
					for sd: float in [-1.0, 1.0]:
						_box(_st(surf, _mats["bois"]), p + r * (w - 0.12) * sd + Vector3(0, (BEAM + 0.26) * 0.5, 0), Vector3(0.24, BEAM + 0.26, 0.24), yaw)
		"labo", "asile":
			# Un gros tuyau en travers, presque à toucher.
			var b := Basis(Vector3.UP, yaw) * Basis(Vector3.FORWARD, PI * 0.5) * Basis.from_scale(Vector3(0.16, float(th["w"]) * 2.0, 0.16))
			_prim(_st(surf, _mats["rail"]), _cyl_arr, Transform3D(b, p + Vector3(0, BEAM + 0.16, 0)))
		"grotte":
			# Une roche qui pend du plafond, pile dans l'axe.
			var ln := h - BEAM
			if ln > 0.2:
				_box(_st(surf, _mat(tn, "mur")), p + Vector3(0, BEAM + ln * 0.5, 0) + r * rng.randf_range(-0.3, 0.3), Vector3(0.9, ln, 0.7), yaw + rng.randf_range(-0.4, 0.4))
		"enfer":
			if (i / every) % 2 == 0:
				return                    # moins serrés : il faut voir la Bête pour viser
			# Un pendu juste à côté de la tête (le wagon fait 1,3 m de large).
			var sd := 1.0 if rng.randf() < 0.5 else -1.0
			var q := p + r * 1.15 * sd
			var top := 2.45               # haut de la chaîne du mort (tête vers 2,2 m)
			_box(_st(surf, _mats["chaine"]), q + Vector3(0, (h + top) * 0.5, 0), Vector3(0.05, h - top, 0.05), yaw)
			# Tourné vers le wagon qui arrive : on voit son visage passer.
			_mesh(nodes, _pendu, q + Vector3(0, top - 0.74, 0), yaw + PI + rng.randf_range(-0.5, 0.5))


func _st(surf: Dictionary, mat: Material) -> SurfaceTool:
	if not surf.has(mat):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		surf[mat] = st
	return surf[mat]


func _quad(st: SurfaceTool, c: Array, n: Vector3, uv: Array) -> void:
	# Même sens de rotation que DonjonBuilder._quad (faces avant vers n).
	var order := [0, 2, 1, 0, 3, 2] if ((c[1] - c[0]) as Vector3).cross(c[2] - c[0]).dot(n) > 0.0 else [0, 1, 2, 0, 2, 3]
	for k: int in order:
		st.set_normal(n)
		st.set_uv(uv[k])
		st.add_vertex(c[k])


## Une boîte orientée (cap "yaw", et inclinaison "pitch" vers le haut).
func _box(st: SurfaceTool, c: Vector3, size: Vector3, yaw: float, pitch := 0.0) -> void:
	var b := Basis(Vector3.UP, yaw)
	if pitch != 0.0:
		b = b * Basis(Vector3.RIGHT, pitch)
	_prim(st, _box_arr, Transform3D(b * Basis.from_scale(size), c))


## v32 : ajoute les sommets d'une forme toute faite (boîte ou cylindre de
## taille 1, lus une seule fois au début), transformés. Avant, chaque boîte
## était un BoxMesh lu par append_from : le jeu attendait la carte graphique
## à chaque fois (des dizaines par morceau : saccades dans le casque).
static func _prim(st: SurfaceTool, arr: Array, xf: Transform3D) -> void:
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var n: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var uv: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV]
	var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	var nb := xf.basis.inverse().transposed()
	for k in idx:
		st.set_normal((nb * n[k]).normalized())
		st.set_uv(uv[k])
		st.add_vertex(xf * v[k])


static func _init_prims() -> void:
	if not _box_arr.is_empty():
		return
	var bm := BoxMesh.new()
	_box_arr = bm.get_mesh_arrays()
	var c := CylinderMesh.new()
	c.top_radius = 1.0
	c.bottom_radius = 1.0
	c.height = 1.0
	c.radial_segments = 10
	c.rings = 0
	_cyl_arr = c.get_mesh_arrays()


func _mesh(nodes: Array, mesh: Mesh, pos: Vector3, yaw: float, scale := Vector3.ONE) -> void:
	nodes.append(["mi", mesh, null, Transform3D(Basis(Vector3.UP, yaw).scaled(scale), pos), 60.0])


# =====================================================================
#  Matières et ambiance
# =====================================================================

func _make_materials() -> void:
	Asile.init()
	Labo.init()
	Nature.init()
	_pendu = Labo.corps["Pendu"]
	var rock := Kit.mat_wall.duplicate() as StandardMaterial3D
	rock.uv1_scale = Vector3.ONE
	var cave_floor := Kit.mat_floor.duplicate() as StandardMaterial3D
	cave_floor.uv1_scale = Vector3.ONE
	var cave_top := Kit.mat_ceiling.duplicate() as StandardMaterial3D
	cave_top.uv1_scale = Vector3.ONE
	var stone: StandardMaterial3D = Kit.photo("pierre", 1.0, Color(0.6, 0.55, 0.5))
	if stone == null:
		stone = rock
	var dirt := stone.duplicate() as StandardMaterial3D
	dirt.albedo_color = Color(0.42, 0.33, 0.25)
	var red := stone.duplicate() as StandardMaterial3D
	red.albedo_color = Color(0.55, 0.18, 0.12)
	red.emission_enabled = true
	red.emission = Color(0.2, 0.025, 0.0)
	var wood: StandardMaterial3D = Kit.photo("bois", 1.0, Color(0.55, 0.45, 0.38))
	if wood == null:
		wood = StandardMaterial3D.new()
		wood.albedo_color = Color(0.2, 0.13, 0.08)
	wood.uv1_triplanar = true
	wood.uv1_world_triplanar = true
	wood.uv1_scale = Vector3(0.8, 0.8, 0.8)
	var rail: StandardMaterial3D = Kit.photo("rouille", 1.0, Color(0.7, 0.65, 0.6))
	if rail == null:
		rail = Kit.mat_metal
	else:
		rail.uv1_triplanar = true
		rail.uv1_world_triplanar = true
		rail.metallic = 0.6
	_mats = {
		"bois": wood, "rail": rail, "pierre": stone, "chaine": Kit.mat_metal, "chair": Kit.mat_flesh,
		"gare/sol": Labo.mat_floor, "gare/mur": Labo.mat_wall, "gare/plafond": Labo.mat_ceiling,
		"mine/sol": dirt, "mine/mur": stone, "mine/plafond": stone,
		"gouffre/sol": red, "gouffre/mur": stone, "gouffre/plafond": stone,
		"asile/sol": Asile.mat_floor, "asile/mur": Asile.mat_wall, "asile/plafond": Asile.mat_ceiling,
		"foret/sol": Nature.mat_grass_floor, "foret/mur": stone, "foret/plafond": stone,
		"labo/sol": Labo.mat_floor, "labo/mur": Labo.mat_wall, "labo/plafond": Labo.mat_ceiling,
		"grotte/sol": dirt, "grotte/mur": stone, "grotte/plafond": stone,
		"enfer/sol": red, "enfer/mur": red, "enfer/plafond": red,
	}
	for m: Material in _mats.values():
		if m is BaseMaterial3D:
			(m as BaseMaterial3D).texture_filter = Qualite.texture_filter()


func _mat(theme: String, part: String) -> Material:
	return _mats[theme + "/" + part]


## Brume et lumière ambiante suivent le décor (en douceur).
func _update_theme(delta: float) -> void:
	var ti := _theme[clampi(int(_s / STEP), 0, _theme.size() - 1)]
	var tn := _theme_names[ti]
	var th: Dictionary = THEMES[tn]
	var env := donjon.environment
	if ti != _cur_theme:
		_cur_theme = ti
		if _started and NOMS.has(tn):
			player.message(NOMS[tn], 2.5)
	if env == null:
		return
	var fog: Color = th["brume"]
	var dehors := tn == "foret"
	var grotte := tn == "grotte"
	# Entrer dans la grotte : le noir tombe d'un coup.
	var k := (6.0 if grotte else 1.5) * delta
	env.fog_light_color = env.fog_light_color.lerp(fog, k)
	env.background_color = env.background_color.lerp(fog if (dehors or tn == "gouffre") else Color(0.005, 0.004, 0.004), k)
	env.fog_density = lerpf(env.fog_density, 0.045 if dehors else (0.009 if tn == "gouffre" else (0.09 if grotte else 0.06)), k)
	env.ambient_light_color = env.ambient_light_color.lerp((th["lumiere"] as Color) * 0.5, k)
	env.ambient_light_energy = lerpf(env.ambient_light_energy, 1.0 if dehors else (0.08 if grotte else 0.32), k)


# =====================================================================
#  Monstres
# =====================================================================

func _spawn_events() -> void:
	while _next_event < _events.size():
		var ev: Array = _events[_next_event]
		var s: float = ev[0]
		if s > _s + SPAWN_AHEAD:
			return
		_next_event += 1
		if s < _s + 15.0:
			continue                      # trop tard : déjà passé
		for k in int(ev[2]):
			if Zombie.active.size() >= MAX_ZOMBIES:
				break
			var i := clampi(int(s / STEP) + k * 2, 0, _pts.size() - 1)
			var tn := _theme_names[_theme[i]]
			var th: Dictionary = THEMES[tn]
			var side: int = ev[1]
			var lateral := 0.0
			if side != 0:
				lateral = side * minf(float(th["w"]) - 0.6, randf_range(1.6, 3.5) if tn != "foret" else randf_range(3.0, 9.0))
			else:
				lateral = randf_range(-0.6, 0.6)
			# Pas de monstre debout dans une pente trop raide.
			var slope := absf(_pts[mini(i + 1, _pts.size() - 1)].y - _pts[i].y) / STEP
			if slope > 0.6:
				continue
			var pos := _pts[i] + _right(_yaw[i]) * lateral + Vector3(0, 0.1, 0)
			var under := _floor[i] - _pts[i].y
			if under < -1.0:
				if tn == "foret":
					# Rail en l'air : les monstres sont en bas, sur l'herbe.
					pos = _pts[i] + _right(_yaw[i]) * (signf(lateral if lateral != 0.0 else 1.0) * randf_range(4.0, 10.0)) + Vector3(0, under + 0.1, 0)
				else:
					pos = _pts[i] + _right(_yaw[i]) * clampf(lateral, -0.5, 0.5) + Vector3(0, 0.1, 0)
			if ev[4]:
				pos.y += 2.4                # il tombe du plafond
			var z := Pool.take(&"zombie") as Zombie
			z.global_position = pos
			z.rotation.y = _yaw[i]
			z.set_meta("rail_s", s)
			z.set_kind(String(ev[3]))
			spawned += 1


## Les monstres restés loin derrière retournent dans la réserve. Ceux qui
## sont sur le rail quand le wagon arrive sont fauchés.
func _tidy_zombies() -> void:
	var fwd := _fwd(_wagon.rotation.y)
	var front := _wagon.global_position + fwd * 1.0
	for z: Zombie in Zombie.active.duplicate():
		var to := z.global_position - _wagon.global_position
		if to.dot(fwd) < -18.0 or to.length() > 120.0 or z.global_position.y < _wagon.global_position.y - 70.0:
			Pool.release(z)
			continue
		if _v > 3.0 and z._dead_t < 0.0:
			var d := z.global_position - front
			var dy := absf(d.y)
			d.y = 0.0
			if d.length() < 0.9 and dy < 1.5:
				z.hit(z.global_position + Vector3(0, 1.0, 0), fwd, 99)
				player.blood_face(0.5, z.global_position)


# =====================================================================
#  Le wagon
# =====================================================================

## v33 : le wagon de la mort, modélisé dans Blender
## (outils/blender/wagon_mort.py -> assets/modeles/wagon/). Un cercueil de fer
## toujours bas (Tibo joue assis) : flancs sous 0,6 m, crâne de l'avant sous
## 0,76 m. Une seule matière, 3 objets à dessiner : la caisse et 2 essieux.
func _build_wagon() -> void:
	_wagon = Node3D.new()
	_wagon.name = "Wagon"
	add_child(_wagon)
	_wagon_body = Node3D.new()
	_wagon.add_child(_wagon_body)
	var mat := Kit.cuit("wagon")
	var model := Kit.maillages("res://assets/modeles/wagon/wagon.glb")
	var body := MeshInstance3D.new()
	body.mesh = model["Caisse"]
	body.material_override = mat
	_wagon_body.add_child(body)
	var axle: Mesh = model["Essieu"]
	for sz: float in [-0.6, 0.6]:
		var ax := MeshInstance3D.new()
		ax.mesh = axle
		ax.material_override = mat
		ax.position = Vector3(0, 0.28, sz)
		_wagon_body.add_child(ax)
		_axles.append(ax)
	# Le nombre de monstres vaincus, sur la pierre tombale (le titre
	# « MONSTRES VAINCUS » est gravé dans le modèle).
	_counter = Label3D.new()
	_counter.font_size = 96
	_counter.pixel_size = 0.0013
	_counter.modulate = Color(1.0, 0.75, 0.2)
	_counter.outline_size = 14
	_counter.position = Vector3(0, 0.557, -0.777)
	_counter.rotation.x = -1.07
	_counter.text = "0"
	_wagon_body.add_child(_counter)
	# Phare : la lanterne dans la gueule du crâne.
	var spot := SpotLight3D.new()
	spot.position = Vector3(0, 0.45, -1.5)
	spot.light_color = Color(1.0, 0.9, 0.7)
	spot.light_energy = 5.0
	spot.spot_range = 45.0
	spot.spot_angle = 34.0
	spot.shadow_enabled = Qualite.flashlight_shadow()
	_wagon_body.add_child(spot)
	# Lueur des bougies : une seule petite lampe, sans ombre.
	_candles = OmniLight3D.new()
	_candles.position = Vector3(0, 1.0, -0.85)
	_candles.light_color = Color(1.0, 0.62, 0.3)
	_candles.light_energy = 0.7
	_candles.omni_range = 2.3
	_wagon_body.add_child(_candles)


## Bruit de roulement : un bruit grave fabriqué en code, joué en boucle, plus
## aigu quand le wagon va vite.
func _make_rumble() -> AudioStreamPlayer3D:
	var rate := 22050
	var n := rate * 2
	var data := PackedByteArray()
	data.resize(n * 2)
	var lp := 0.0
	var lp2 := 0.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for i in n:
		lp = lerpf(lp, rng.randf_range(-1.0, 1.0), 0.04)
		lp2 = lerpf(lp2, lp, 0.1)
		# Le "clac" des jointures de rail, 4 fois par boucle.
		var clack := 0.0
		var t := i % (n / 4)
		if t < 600:
			clack = sin(t * 0.35) * exp(-t / 120.0) * 0.6
		var v := clampf(lp2 * 6.0 + clack, -1.0, 1.0)
		data.encode_s16(i * 2, int(v * 20000.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.stereo = false
	wav.data = data
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_begin = 0
	wav.loop_end = n
	var p := AudioStreamPlayer3D.new()
	p.stream = wav
	p.unit_size = 4.0
	p.autoplay = true
	p.position = Vector3(0, 0.3, 0)
	return p


## Le clac clac de la chaîne dans les montées : des cliquetis métalliques
## secs, 8 par seconde.
func _make_chain_sound() -> AudioStreamPlayer3D:
	var rate := 22050
	var n := rate
	var data := PackedByteArray()
	data.resize(n * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 6
	var period := n / 8
	for i in n:
		var t := i % period
		var v := 0.0
		if t < 900:
			var e := exp(-t / 140.0)
			v = (sin(t * 0.9) * 0.6 + sin(t * 2.3) * 0.3 + rng.randf_range(-0.4, 0.4)) * e
		data.encode_s16(i * 2, int(clampf(v, -1.0, 1.0) * 18000.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.stereo = false
	wav.data = data
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_begin = 0
	wav.loop_end = n
	var p := AudioStreamPlayer3D.new()
	p.stream = wav
	p.unit_size = 4.0
	p.volume_db = -4.0
	p.position = Vector3(0, 0.2, 0)
	return p


## Dans le casque : les bords de la vue s'assombrissent dans les virages et
## quand la vitesse change (réduit le mal des transports).
func _make_vignette() -> void:
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_test_disabled, blend_mix, shadows_disabled;
uniform float force = 0.0;
void fragment() {
	float d = distance(UV, vec2(0.5));
	ALBEDO = vec3(0.0);
	ALPHA = smoothstep(0.5 - force * 0.32, 0.62, d) * force * 1.3;
}
"""
	_vignette = ShaderMaterial.new()
	_vignette.shader = sh
	_vignette.render_priority = 120
	_vignette.set_shader_parameter("force", 0.0)
	var q := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(0.5, 0.5)
	q.mesh = qm
	q.material_override = _vignette
	q.position = Vector3(0, 0, -0.12)
	q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	player.head.add_child(q)



## Montre à la vitrine (début du niveau, écran noir) tout ce que le trajet
## dessinera : matières de tous les décors, meubles, arbres, lampes, et le
## wagon avec les premiers morceaux de rail (v31).
func vitrine(v: Vitrine) -> void:
	for m: Material in _mats.values():
		v.matiere(m)
	v.maillage(Asile.meshes.get("lits"))
	v.maillage(Labo.meshes.get("cuves"))
	for a: Mesh in Nature.arbres:
		v.maillage(a)
	v.maillage(_pendu)
	v.modele(Bete.corps(), 9.0)
	bete.vitrine(v)
	# Les mots au sang de l'asile : leur matière et leurs lettres (v35).
	for txt: String in MOTS:
		v.texte(_mot(txt))
	v.maillage(Kit.mesh_lamp, Asile.mat_neon)
	v.maillage(Kit.mesh_lamp, Kit.mat_lamp)
	v.copier(self)
