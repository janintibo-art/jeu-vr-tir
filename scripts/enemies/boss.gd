class_name Boss
extends CharacterBody3D
## Les deux boss des salles : le Gardien (niveau 3), geôlier à la tête en cage
## et à la masse de fer, et le Patient zéro (niveau 6), le premier cobaye.
##
## Phase 1 : le corps est trop dur, les balles ricochent. Trois pustules
##           lumineuses (poitrine, avant-bras) sont les points faibles :
##           il faut les crever toutes.
## Phase 2 : il entre en rage. Il court, crache de l'acide en éventail et
##           appelle des zombies. Sa tête s'illumine : c'est là qu'il faut tirer
##           (l'oeil dans la cage, ou le cerveau à nu).
## Attaque : il frappe le sol ; près de lui, l'onde de choc blesse.
##
## Modèles faits dans Blender (outils/blender/gardien.py et patient.py, v37) :
## un seul maillage et une seule matière chacun, os animés ici en code.
## Points faibles = 4 petites sphères de collision qui suivent les os.
## Son état (phase, points de vie) est gardé par le donjon : si on quitte
## l'arène, il revient comme on l'a laissé.

const TAILLE := 5.2             # hauteur (m)
const SPEED_1 := 1.1
const SPEED_2 := 2.5
const SLAM_RANGE := 3.2        # il frappe quand on est à moins de 3,2 m
const SLAM_HURT := 3.9         # l'onde de choc blesse jusqu'à 3,9 m
const SLAM_DMG := 20
const PUSTULE_HP := 5
const HEAD_HP := 20
const GRAVITY := 9.8

static var current: Boss
# Le boss change selon le niveau (champs "boss_nom" et "boss_modele").
static var titre := "Le Gardien"
static var modele := "gardien"
# Durée de chaque geste à vitesse 1 (s).
const GESTES := {"Attack": 3.17, "Spit": 3.17, "HitRecieve": 2.83, "Death": 2.2}
# Pour chaque modèle, places lues dans le repère Blender (x droite, y avant,
# z haut) : [os, place] des trois pustules, puis de la tête ; "tronc" = là où
# les balles ricochent ; "jambe" = longueur ; "marche" = ampleur du pas.
const MODELES := {
	"gardien": {
		"pustules": [["torse", Vector3(0.36, 0.90, 3.42)], ["bras_d2", Vector3(1.86, 0.36, 2.18)], ["bras_g2", Vector3(-1.86, 0.36, 2.25)]],
		"tete": Vector3(0.0, 1.42, 4.48), "tete_r": 0.40,
		"tronc": [Vector3(0, 0.05, 3.3), 1.02, Vector3(0, 0.1, 2.45), 0.92],
		"jambe": 2.0, "pas": 0.36, "penche": 0.0, "lampe": Color(1.0, 0.35, 0.08),
	},
	"patient": {
		"pustules": [["torse", Vector3(0.0, 0.55, 3.80)], ["bras_d2", Vector3(1.36, 0.16, 2.48)], ["bras_g2", Vector3(-1.36, 0.16, 2.48)]],
		"tete": Vector3(0.0, 0.98, 5.34), "tete_r": 0.40,
		"tronc": [Vector3(0, 0.05, 3.85), 0.56, Vector3(0, 0.0, 2.9), 0.42],
		"jambe": 2.6, "pas": 0.42, "penche": -0.10, "lampe": Color(0.4, 1.0, 0.25),
	},
}
static var _corps := {}        # modèle -> scène
static var _peau := {}         # modèle -> matière du corps
static var _abces := {}        # modèle -> [maillage de la pustule, matière]

var donjon: Donjon
var zone := -1
var phase := 1
var dead := false
var state := {}                # gardé par le donjon entre deux chargements
var _model: Node3D
var _os: Squelette
var _def := {}
var _mat: StandardMaterial3D
var _mat_weak: StandardMaterial3D
var _lampe: OmniLight3D
var _geste := ""               # geste en cours (GESTES), "" = marche ou attente
var _geste_t := 0.0            # avancement, de 0 à 1
var _geste_v := 1.0
var _pas := 0.0                # où en est le pas
var _allure := 0.0             # 0 = immobile, 1 = marche, 2 = court
var _cote := 1.0               # bras qui frappe (le Patient alterne)
var _tronc: Tronc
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
var _vitesse := 0.0


## Point faible : une petite sphère de collision qui suit un os.
## Le pistolet appelle hit() dessus comme sur un zombie.
class WeakPoint extends StaticBody3D:
	var boss: Boss
	var follow: Node3D
	var hp := 0
	var mesh: MeshInstance3D

	func hit(pos: Vector3, dir: Vector3, power: int = 1) -> void:
		boss._hit_weak(self, pos, dir, power)


## Le tronc : les balles y ricochent (il est bien plus large que la capsule
## qui sert à marcher).
class Tronc extends StaticBody3D:
	var boss: Boss

	func hit(pos: Vector3, dir: Vector3, power: int = 1) -> void:
		boss.hit(pos, dir, power)


## Charge un modèle (une seule fois) : pendant l'écran noir du niveau.
static func charger(nom: String) -> void:
	if _corps.has(nom):
		return
	var base := "res://assets/modeles/%s/" % nom
	_corps[nom] = load(base + nom + ".glb")
	var peau := Kit.cuit(nom, 0.6)
	peau.albedo_color = Color(1.4, 1.4, 1.4)      # les arènes sont très sombres
	_peau[nom] = peau
	var abces: StandardMaterial3D = peau.duplicate()
	abces.albedo_color = Color.WHITE
	abces.emission_energy_multiplier = 1.5
	var root := (_corps[nom] as PackedScene).instantiate()
	var mi := root.find_child("Pustule", true, false) as MeshInstance3D
	_abces[nom] = [mi.mesh, abces]
	root.free()


## Le corps seul (sans la pustule, qui est un objet à part dans le fichier).
static func corps(nom: String) -> Node3D:
	charger(nom)
	var m := (_corps[nom] as PackedScene).instantiate() as Node3D
	var p := m.find_child("Pustule", true, false)
	p.get_parent().remove_child(p)
	p.free()
	for mi: MeshInstance3D in m.find_children("*", "MeshInstance3D", true, false):
		mi.material_override = _peau[nom]
	return m


## Crée le boss. st : son état sauvegardé (vide la première fois).
static func spawn(d: Donjon, zi: int, pos: Vector3, st: Dictionary) -> Boss:
	var b := Boss.new()
	b.donjon = d
	b.zone = zi
	b.state = st
	b.collision_layer = 4
	b.collision_mask = 1
	var cap := CapsuleShape3D.new()
	cap.radius = 0.6
	cap.height = TAILLE
	var cs := CollisionShape3D.new()
	cs.shape = cap
	cs.position.y = TAILLE * 0.5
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
	b._pose(0.0)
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


## Du repère Blender (x droite, y avant, z haut) à celui du corps dans le jeu.
static func _bl(p: Vector3) -> Vector3:
	return Vector3(p.x, p.z, -p.y)


func _build_model() -> void:
	_def = MODELES[modele]
	_model = corps(modele)
	add_child(_model)
	_mat = _peau[modele]
	_mat_weak = _abces[modele][1]
	for mi: MeshInstance3D in _model.find_children("*", "MeshInstance3D", true, false):
		mi.extra_cull_margin = 3.0          # bras levés : hors de la boîte au repos
	var skel: Skeleton3D = _model.find_children("*", "Skeleton3D", true, false)[0]
	_os = Squelette.new(skel)
	for s: Array in _def["pustules"]:
		_weak.append(_make_weak(skel, s[0], _bl(s[1]), 0.36, true))
	_head = _make_weak(skel, "tete", _bl(_def["tete"]), _def["tete_r"], false)
	_head.collision_layer = 0
	# Le tronc, qui se penche avec lui.
	var tr := Tronc.new()
	tr.boss = self
	tr.collision_layer = 4
	tr.collision_mask = 0
	var d: Array = _def["tronc"]
	for k in 2:
		var sh := SphereShape3D.new()
		sh.radius = d[k * 2 + 1]
		var cs := CollisionShape3D.new()
		cs.shape = sh
		cs.position = _bl(d[k * 2])
		tr.add_child(cs)
	_accroche(skel, "torse", Vector3.ZERO).add_child(tr)
	_tronc = tr
	_lampe = OmniLight3D.new()
	_lampe.light_color = _def["lampe"]
	_lampe.light_energy = 0.6          # sa lueur éclaire son visage et sa poitrine
	_lampe.omni_range = 3.5
	_lampe.shadow_enabled = false
	_accroche(skel, "tete", _bl(_def["tete"]) + Vector3(0, 0, -0.7)).add_child(_lampe)


## Un noeud qui suit un os. p : sa place au repos, dans le repère du corps ;
## ses axes sont alors ceux du corps.
func _accroche(skel: Skeleton3D, bone: String, p: Vector3) -> Node3D:
	var att := BoneAttachment3D.new()
	skel.add_child(att)
	att.bone_idx = _os.index(bone)
	var n := Node3D.new()
	n.transform = skel.get_bone_global_rest(att.bone_idx).affine_inverse() * Transform3D(Basis(), p)
	att.add_child(n)
	return n


func _make_weak(skel: Skeleton3D, bone: String, place: Vector3, r: float, pustule: bool) -> WeakPoint:
	var w := WeakPoint.new()
	w.boss = self
	w.top_level = true
	w.collision_layer = 4
	w.collision_mask = 0
	var shape := SphereShape3D.new()
	shape.radius = r
	var cs := CollisionShape3D.new()
	cs.shape = shape
	w.add_child(cs)
	w.follow = _accroche(skel, bone, place)
	if pustule:
		w.mesh = MeshInstance3D.new()
		w.mesh.mesh = _abces[modele][0]
		w.mesh.material_override = _mat_weak
		# Elle sort de la chair vers l'extérieur du corps.
		if absf(place.x) > 0.8:
			w.mesh.rotation.y = -signf(place.x) * 0.9
		w.follow.add_child(w.mesh)
	add_child(w)
	return w


func _build_bar() -> void:
	_bar_root = Node3D.new()
	_bar_root.position.y = TAILLE + 1.15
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
	_pose(delta)
	for w: WeakPoint in _weak + [_head]:
		w.global_position = w.follow.global_position
	_mat_weak.emission_energy_multiplier = 0.45 + 0.3 * sin(_time * 5.0)
	if phase >= 2 and not dead:
		# Le point faible bat comme un coeur : on ne voit plus que lui.
		var k := 0.5 + 0.5 * sin(_time * 7.0)
		_mat.emission_energy_multiplier = 1.6 + 1.6 * k
		_lampe.light_energy = 1.0 + 0.8 * k
	_bar_fill.scale.x = maxf(0.001, life())
	_bar_fill.position.x = -1.15 * (1.0 - life())
	_vitesse = 0.0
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
			_busy_t = _play("Spit", 1.1)
			get_tree().create_timer(_busy_t * 0.45, false).timeout.connect(_spit_volley)
		elif phase >= 2 and _summon_cd <= 0.0:
			_summon_cd = 14.0
			_summon()
		else:
			move = dir * (SPEED_2 if phase >= 2 else SPEED_1)
			if dist < SLAM_RANGE * 0.8:
				move = Vector3.ZERO
	_vitesse = move.length()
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
	w.mesh.visible = false          # dessous, le modèle montre une plaie
	if fx:
		Gore.blood(w.global_position, Vector3.UP, true)
		Gore.blood(w.global_position, Vector3.DOWN, true)
		Sons.play(&"mort", w.global_position, 4.0, 0.2)


func _enter_phase_2(fx: bool) -> void:
	phase = 2
	_head.collision_layer = 4
	if fx:
		_busy_t = _play("HitRecieve", 0.5)
		_summon_cd = 5.0
		Sons.play(&"mort", global_position + Vector3(0, 4, 0), 10.0, 0.0)
		donjon.player.message(titre + " entre en rage !\nVisez sa tête !", 4.0)
	save_state()


func _die() -> void:
	dead = true
	_head.collision_layer = 0
	_lampe.visible = false
	_mat.emission_energy_multiplier = 0.0
	_tronc.collision_layer = 0
	_bar_root.visible = false
	collision_layer = 0
	Gore.blood(_head.global_position, Vector3.UP, true)
	Gore.stain(global_position)
	Sons.play(&"mort", global_position + Vector3(0, 4, 0), 10.0, 0.0)
	_play("Death", 0.8)
	save_state()
	donjon.player.message(titre + " s'effondre !", 4.0)
	# Les morts qu'il avait appelés tombent avec lui.
	for z in Zombie.active.duplicate():
		if z.get_meta("zone", -1) == -2:
			z.hit(z.global_position + Vector3(0, 1.7, 0), Vector3.DOWN)


# =====================================================================
#  Animation (en code, avec squelette.gd)
# =====================================================================

## Lance un geste ; renvoie sa durée (s).
func _play(nom: String, vitesse: float) -> float:
	_geste = nom
	_geste_t = 0.0
	_geste_v = vitesse / float(GESTES[nom])
	if nom == "Attack":
		_cote = -_cote
	return 1.0 / _geste_v


## De 0 à 1 entre a et b, en douceur.
static func _rampe(t: float, a: float, b: float) -> float:
	return smoothstep(a, b, t)


## Place tous les os. Angles positifs : un membre qui pend va vers l'avant, le
## dos se cambre. Le coup tombe à la moitié du geste (voir _slam).
func _pose(delta: float) -> void:
	if _geste != "":
		_geste_t = minf(1.0, _geste_t + delta * _geste_v)
		if _geste_t >= 1.0 and _geste != "Death":
			_geste = ""
	var gros := modele == "gardien"
	var vise := 0.0 if _vitesse < 0.1 else (1.0 if _vitesse < 1.8 else 2.0)
	_allure = move_toward(_allure, vise, 2.5 * delta)
	var amp: float = float(_def["pas"]) * (minf(_allure, 1.0) + 0.45 * maxf(0.0, _allure - 1.0))
	# Le pied ne glisse pas : la cadence suit la vitesse et la taille du pas.
	_pas = wrapf(_pas + delta * _vitesse * PI / maxf(0.4, 4.0 * float(_def["jambe"]) * sin(maxf(amp, 0.1)) * 0.9), 0.0, TAU)
	var souffle := sin(_time * 1.7) if not dead else 0.0
	var sw := sin(_pas)
	var t := _geste_t
	var leve := 0.0              # bras levé avant le coup
	var frappe := 0.0            # bras abattu
	var crache := 0.0
	var recul := 0.0
	var mort := 0.0
	match _geste:
		"Attack":
			leve = _rampe(t, 0.0, 0.36) * (1.0 - _rampe(t, 0.42, 0.50))
			frappe = _rampe(t, 0.42, 0.50) * (1.0 - _rampe(t, 0.66, 1.0))
		"Spit":
			leve = 0.0
			crache = _rampe(t, 0.0, 0.34) * (1.0 - _rampe(t, 0.38, 0.46)) - _rampe(t, 0.38, 0.46) * (1.0 - _rampe(t, 0.6, 1.0))
		"HitRecieve":
			recul = _rampe(t, 0.0, 0.10) * (1.0 - _rampe(t, 0.25, 1.0))
		"Death":
			mort = t
	var genou := _rampe(mort, 0.05, 0.40)              # tombe à genoux
	var chute := pow(_rampe(mort, 0.45, 0.82), 1.6)    # puis face contre terre
	var rage := 1.0 if phase >= 2 else 0.0

	# Tronc.
	var dos: float = float(_def["penche"]) - 0.10 * maxf(0.0, _allure - 1.0) + 0.02 * souffle
	var bassin := 0.10 * leve - 0.22 * frappe + 0.10 * recul - 0.05 * genou
	_os.pose(&"bassin", bassin, 0.10 * sw * amp * 2.0, 0.07 * sw * minf(_allure, 1.0))
	_os.pose(&"torse", dos + 0.28 * leve - 0.55 * frappe + 0.30 * recul + 0.18 * crache - 0.25 * genou * (1.0 - chute),
			-0.16 * sw * minf(_allure, 1.0) + _cote * (0.22 * leve - 0.30 * frappe), -0.05 * sw * minf(_allure, 1.0))
	_os.pose(&"cou", 0.10 * leve + 0.18 * frappe + 0.22 * crache - 0.20 * genou + 0.40 * chute, 0.08 * sin(_time * 0.7))
	var tremble := rage * 0.05 * sin(_time * 31.0) * (1.0 - mort)
	_os.pose(&"tete", 0.12 * leve + 0.25 * frappe + 0.35 * maxf(crache, 0.0) + 0.45 * recul - 0.35 * genou + 0.65 * chute + 0.03 * souffle,
			0.10 * sin(_time * 0.9) * (1.0 - mort) + tremble + 0.5 * chute, 0.10 * sin(_time * 0.6) + (0.0 if gros else 0.18 * sin(_time * 2.3)) + tremble)
	_os.pose(&"machoire", -(0.06 + 0.05 * souffle + 0.16 * rage + 0.40 * leve + 0.55 * absf(crache) + 0.35 * recul + 0.3 * mort))

	# Bras. Le Gardien frappe avec sa masse (à droite), le Patient alterne.
	for sd: float in [1.0, -1.0]:
		var c := "d" if sd > 0.0 else "g"
		var fort := 1.0
		if gros:
			fort = 1.0 if sd > 0.0 else 0.45
		elif sd != _cote:
			fort = 0.55
		var bal := -sd * sw * amp * 0.8
		var ouvre := 0.05 * souffle + 0.25 * absf(crache) + 0.35 * recul + 0.10 * rage
		_os.pose("bras_%s1" % c, bal + (2.55 * leve + 0.95 * frappe) * fort + 0.15 * _allure - 0.35 * crache + 0.5 * genou * (1.0 - chute) + (2.2 if gros or sd < 0.0 else 2.75) * chute,
				0.0, sd * (ouvre + 0.18 * leve + 0.35 * chute))
		_os.pose("bras_%s2" % c, 0.10 + 0.12 * maxf(0.0, _allure - 0.5) + (0.75 * leve - 0.10 * frappe) * fort + 0.15 * absf(bal) + 0.4 * recul)
		_os.pose("bras_%s3" % c, -0.25 * leve * fort + 0.35 * frappe * fort + 0.06 * sin(_time * 2.1 + sd))
		if not gros:
			# Les deux bras du dos : ils s'agitent tout seuls.
			var a := 0.12 * sin(_time * 1.9 + sd * 1.3) + 0.10 * rage * sin(_time * 6.0 + sd)
			_os.pose("dos_%s1" % c, a + 0.35 * leve - 0.45 * frappe + 0.2 * recul - 0.6 * mort, sd * (0.25 * leve + 0.55 * frappe), sd * (0.12 * sin(_time * 1.3 + sd) - 0.5 * mort))
			_os.pose("dos_%s2" % c, a * 1.5 - 0.25 * frappe, sd * (0.2 + 0.5 * frappe + 0.25 * sin(_time * 1.6 + sd * 2.0)))
			_os.pose("dos_%s3" % c, 0.35 * sin(_time * 3.1 + sd) - 0.3 * mort)

	# Jambes : la cuisse avance, le genou plie quand le pied passe devant.
	var plie := 0.10 + 0.22 * frappe + 0.10 * leve + 0.08 * souffle * 0.3
	for sd: float in [1.0, -1.0]:
		var c := "d" if sd > 0.0 else "g"
		var ph := _pas + (0.0 if sd > 0.0 else PI)
		var leve_pied := maxf(0.0, cos(ph)) * minf(1.0, _allure)
		var cuisse := sin(ph) * amp + 0.55 * amp * leve_pied + plie
		var tibia := -(1.5 * amp * leve_pied + 2.0 * plie)
		cuisse = lerpf(lerpf(cuisse, 0.15, genou), 0.15, chute)
		tibia = lerpf(lerpf(tibia, -1.65, genou), -0.15, chute)
		_os.pose("jambe_%s1" % c, cuisse - bassin)          # les pieds restent au sol
		_os.pose("jambe_%s2" % c, tibia)
		_os.pose("jambe_%s3" % c, lerpf(-(cuisse + tibia) * 0.8, -0.7, genou))
	var l: float = _def["jambe"]
	var bas := l * 0.5 * (1.0 - cos(plie)) * 2.0 + l * (1.0 - cos(amp)) * 0.5 * absf(sw) + l * 0.46 * genou * (1.0 - chute)
	# Mort : à genoux, puis tout le corps bascule en avant et s'allonge.
	var pivot := Vector3(0, 0.35, -0.1)
	var b := Basis(Vector3.RIGHT, (-1.38 if gros else -1.5) * chute)
	var sol := 0.02 if gros else -0.15          # la panse du Gardien le tient plus haut
	_model.transform = Transform3D(b, pivot - b * pivot + Vector3(0, sol * chute - bas * (1.0 - chute), 0))


## Montre à la vitrine (début de niveau) : le boss, sa pustule et sa lampe.
static func vitrine(v: Vitrine) -> void:
	charger(modele)
	v.maillage(_abces[modele][0], _abces[modele][1])
	v.modele(corps(modele), 6.0)
