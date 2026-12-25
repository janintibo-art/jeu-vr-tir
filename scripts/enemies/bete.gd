class_name Bete
extends Node3D
## La Bête de la gorge rouge, le boss du grand huit (niveau 7).
##
## Elle surgit derrière le wagon, le double en courant au plafond, puis se
## laisse tomber devant et galope à reculons en regardant le joueur : il joue
## assis, il n'a donc jamais à se retourner.
##
## Phase 1 : six yeux à crever.
## Phase 2 : aveugle et enragée, gueule ouverte : on tire dans son coeur, au
##           fond de la gorge.
## Attaque : elle rugit et lève un bras (le signal), puis bondit et griffe.
##           Assez de balles bien placées pendant le signal la font reculer.
## Mort    : elle lâche prise, dévale la dernière pente devant le wagon et
##           s'écrase contre le fond de la gare.
##
## Fluidité : un seul maillage (outils/blender/bete.py), pas de collision
## physique. Le pistolet demande ici si la balle touche un oeil (Gun.cible) :
## c'est exact même quand tout file à 80 km/h. Le grand huit appelle placer()
## juste après avoir placé le wagon : les deux avancent toujours ensemble.

const EYE_HP := 3
const HEART_HP := 14
const LOIN := 10.5              # distance au wagon quand elle court (m)
const SIGNAL := 7.8             # quand elle lève le bras
const GRIFFE := 5.7             # quand elle frappe (la gueule est 2,8 m devant)
const DEGATS := 15
const ARRET := 3                # touches pendant le signal pour la faire reculer
const PLAFOND := 6.9
const TETE := Vector3(0, 2.75, -1.35)     # pivot de la tête (bete.py : H)
# Les orbites, depuis ce pivot (bete.py : EYES) : [place, rayon], et en miroir.
const EYES := [[Vector3(0.36, 0.22, -0.86), 0.17], [Vector3(0.60, 0.42, -0.60), 0.135], [Vector3(0.23, 0.58, -0.74), 0.115]]
const COEUR := Vector3(0, -0.34, -0.62)
const COEUR_R := 0.26
const LIMBS := ["haut_d", "haut_g", "bas_d", "bas_g", "arr_d", "arr_g"]

static var _scene: PackedScene
static var _mat: StandardMaterial3D
static var _eye_shader: Shader
static var _sphere: SphereMesh

var g8: Grand8
var state := "cachee"           # cachee, entree, course, signal, frappe, recule, agonie, chute, morte
var phase := 1
var ecart := -8.0               # distance devant le wagon, le long du rail (m)

var _os: Squelette
var _skel: Skeleton3D
var _head: BoneAttachment3D
var _eyes: Array = []           # [noeud, rayon, vie, matière, éclat]
var _heart: MeshInstance3D
var _heart_mat: ShaderMaterial
var _heart_hp := HEART_HP
var _heart_flash := 0.0
var _light: OmniLight3D
var _voice: AudioStreamPlayer3D
var _bar: Node3D
var _bar_fill: MeshInstance3D
var _t := 0.0                   # temps dans l'état
var _wait := 3.0                # temps avant la prochaine attaque
var _side := 1.0                # bras qui frappe
var _touches := 0               # touches pendant le signal
var _frappe_ok := false
var _sol := 0.0                 # 0 = au plafond, 1 = sur le rail, face au wagon
var _s := 0.0
var _phase := 0.0
var _jaw := 0.0
var _arme := 0.0                # bras levé
var _coup := 0.0                # bras abattu
var _mou := 0.0                 # corps sans vie
var _recul := 0.0               # tête rejetée en arrière quand une balle touche
var _spasme := 0.0
var _hint_t := 0.0
var _hints := 0
var _time := 0.0
var _essai := false             # test --bete_essai : les balles ne lui font rien


static func _init_shared() -> void:
	if _scene:
		return
	_scene = load("res://assets/modeles/bete/bete.glb")
	_mat = Kit.cuit("bete", 1.5)
	_eye_shader = Shader.new()
	_eye_shader.code = """
shader_type spatial;
render_mode shadows_disabled;
uniform float eclat = 0.0;
uniform float fente = 1.0;
uniform float force = 1.0;
varying vec3 n;
void vertex() {
	n = normalize(VERTEX);
}
void fragment() {
	// L'iris regarde vers -Z ; la pupille est une fente verticale.
	float r = length(n.xy);
	float veine = 0.75 + 0.25 * sin(atan(n.y, n.x) * 23.0 + r * 9.0);
	vec3 iris = mix(vec3(1.0, 0.62, 0.08), vec3(0.95, 0.10, 0.01), smoothstep(0.15, 0.75, r)) * veine;
	float pupille = smoothstep(0.75, 1.0, length(vec2(n.x * 6.0, n.y * 1.5))) + step(0.0, n.z);
	iris *= mix(1.0, clamp(pupille, 0.0, 1.0), fente);
	ALBEDO = iris * 0.4;
	ROUGHNESS = 0.12;
	EMISSION = iris * 1.7 * force + vec3(3.0) * eclat;
}
"""
	_sphere = SphereMesh.new()
	_sphere.radius = 1.0
	_sphere.height = 2.0
	_sphere.radial_segments = 20
	_sphere.rings = 12


## Le corps seul, pour préparer la carte graphique pendant l'écran noir.
static func corps() -> Node3D:
	_init_shared()
	var m := _scene.instantiate() as Node3D
	for mi: MeshInstance3D in m.find_children("*", "MeshInstance3D", true, false):
		mi.material_override = _mat
	return m


func setup(rail: Grand8) -> void:
	g8 = rail
	name = "Bete"
	var model := corps()
	add_child(model)
	for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		# Les bras sortent de la boîte du modèle au repos : marge pour qu'elle
		# ne disparaisse jamais au bord de la vue.
		mi.extra_cull_margin = 4.0
	_skel = model.find_children("*", "Skeleton3D", true, false)[0]
	_os = Squelette.new(_skel)
	_head = BoneAttachment3D.new()
	_skel.add_child(_head)
	_head.bone_idx = _os.index(&"tete")
	# Depuis l'os de la tête, retrouver les axes du corps.
	var inv := _skel.get_bone_global_rest(_os.index(&"tete")).basis.orthonormalized().inverse()
	for e: Array in EYES:
		for sd: float in [1.0, -1.0]:
			var p: Vector3 = e[0]
			var eye := _boule(Vector3(p.x * sd, p.y, p.z), e[1], inv)
			_eyes.append([eye, float(e[1]), EYE_HP, eye.material_override, 0.0])
	_heart = _boule(COEUR, COEUR_R, inv)
	_heart_mat = _heart.material_override
	_heart_mat.set_shader_parameter("fente", 0.0)
	_heart.visible = false           # il ne se montre qu'en phase 2
	_light = OmniLight3D.new()
	_light.light_color = Color(1.0, 0.35, 0.12)
	_light.light_energy = 3.0
	_light.omni_range = 8.0
	_light.shadow_enabled = false
	_light.transform = Transform3D(inv, inv * Vector3(0, 0.3, -2.6))
	_head.add_child(_light)
	_voice = AudioStreamPlayer3D.new()
	_voice.bus = &"Effets"
	_voice.unit_size = 14.0
	_voice.max_distance = 90.0
	_voice.position = TETE
	add_child(_voice)
	_make_bar()
	_essai = OS.get_cmdline_user_args().has("--bete_essai")
	cacher()


## Vitrine (v36) : la vraie Bête, entière, avec ses yeux, sa barre de vie et sa
## lampe, se tient devant la vue pendant l'écran noir. Sa première apparition
## ne prépare donc plus rien en plein trajet.
func vitrine(v: Vitrine) -> void:
	if state != "cachee":
		return
	var cam := v.get_parent() as Node3D
	global_transform = Transform3D(Basis(Vector3.UP, cam.global_rotation.y + PI), cam.global_position + Vector3(0, -2.5, 0) - cam.global_basis.z * 12.0)
	visible = true
	_heart.visible = true
	v.tree_exiting.connect(func() -> void:
		_heart.visible = phase == 2
		if state == "cachee":
			visible = false)


func cacher() -> void:
	state = "cachee"
	visible = false


func _boule(pos: Vector3, radius: float, inv: Basis) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = _sphere
	var m := ShaderMaterial.new()
	m.shader = _eye_shader
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.transform = Transform3D(inv.scaled(Vector3.ONE * radius), inv * pos)
	_head.add_child(mi)
	return mi


func _make_bar() -> void:
	_bar = Node3D.new()
	_bar.position = Vector3(0, 5.0, -1.4)
	_bar.rotation.y = PI               # face au wagon
	add_child(_bar)
	for k in 2:
		var bm := BoxMesh.new()
		bm.size = Vector3(2.4, 0.14, 0.04) if k == 0 else Vector3(2.3, 0.1, 0.05)
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.disable_fog = true
		m.albedo_color = Color(0.05, 0.02, 0.02) if k == 0 else Color(0.85, 0.05, 0.03)
		var mi := MeshInstance3D.new()
		mi.mesh = bm
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_bar.add_child(mi)
		_bar_fill = mi


## Vie restante, de 0 à 1 (yeux = première moitié, coeur = seconde).
func vie() -> float:
	var h := 0.0
	for e: Array in _eyes:
		h += maxf(0.0, e[2])
	return 0.5 * h / (EYE_HP * _eyes.size()) + 0.5 * maxf(0.0, _heart_hp) / HEART_HP


## Vivante et déjà là : le wagon ne peut pas passer.
func barre_la_route() -> bool:
	return state in ["cachee", "entree", "course", "signal", "frappe", "recule", "agonie"]


func en_combat() -> bool:
	return state in ["course", "signal", "frappe", "recule"]


# =====================================================================
#  Déroulé
# =====================================================================

func surgir() -> void:
	visible = true
	ecart = -8.0
	_sol = 0.0
	_change("entree")
	_crie(&"hurlement", 0.6, 4.0)
	g8.player.message("La bête de la gorge !", 2.5)
	print("[Bete] Elle surgit.")


func _change(st: String) -> void:
	state = st
	_t = 0.0


## Sa voix : les vrais cris du jeu, joués beaucoup plus graves.
func _crie(key: StringName, pitch: float, db: float) -> void:
	var st := Sons.flux(key)
	if st == null:
		return
	_voice.stream = st
	_voice.pitch_scale = pitch * randf_range(0.93, 1.07)
	_voice.volume_db = db
	_voice.play()


## Appelé par le grand huit à chaque pas, juste après le wagon.
func placer(delta: float) -> void:
	if state == "cachee":
		return
	_t += delta
	var before := _s
	match state:
		"entree":
			# Elle double le wagon au plafond, puis se laisse tomber devant.
			# Assez loin avant de se retourner : sa queue ne balaie pas le joueur.
			ecart = move_toward(ecart, 15.0, 10.0 * delta)
			if ecart > 13.0:
				_sol = move_toward(_sol, 1.0, delta / 0.7)
			if _sol >= 1.0:
				_change("course")
				_wait = 2.5
				_crie(&"cri", 0.5, 2.0)
				g8.player.message("Vise ses yeux !", 2.5)
		"course":
			ecart = lerpf(ecart, LOIN + sin(_time * 0.9) * 1.2, minf(1.0, 2.0 * delta))
			_wait -= delta
			if _wait <= 0.0 and not g8.player.dead:
				_side = -_side
				_touches = 0
				_frappe_ok = false
				_change("signal")
				_crie(&"hurlement", 0.72, 3.0)
		"signal":
			ecart = lerpf(ecart, SIGNAL, minf(1.0, 3.0 * delta))
			if _touches >= ARRET:
				_change("recule")
				_crie(&"cri", 0.6, 2.0)
			elif _t > (1.3 if phase == 1 else 1.05):
				_change("frappe")
		"frappe":
			ecart = lerpf(ecart, GRIFFE, minf(1.0, 9.0 * delta))
			if _t > 0.28 and not _frappe_ok:
				_frappe_ok = true
				_griffe()
			if _t > 0.6:
				_change("recule")
		"recule":
			ecart = lerpf(ecart, LOIN + 1.0, minf(1.0, 2.5 * delta))
			if _t > 1.2:
				_wait = randf_range(2.6, 4.0) if phase == 1 else randf_range(1.6, 2.6)
				_change("course")
		"agonie":
			ecart = lerpf(ecart, LOIN, minf(1.0, 2.0 * delta))
			if _t > 1.8:
				_change("chute")
				_crie(&"mort", 0.45, 4.0)
		"chute":
			ecart = lerpf(ecart, 19.0, minf(1.0, 1.2 * delta))
	_s = g8.pos_rail() + ecart
	if state == "chute" and _s >= g8.fond_gare():
		_ecrase()
	if state == "morte":
		_s = g8.fond_gare()
	_time += delta
	_transforme()
	# À reculons : les bras tournent à l'envers. Vitesse par rapport au sol.
	var v := (_s - before) / maxf(delta, 0.0001)
	if absf(v) < 60.0:
		_phase += delta * (2.0 + absf(v) * 0.62) * (1.0 if _sol < 0.5 else -1.0)


func _transforme() -> void:
	var p := g8._at(_s)
	var yaw := g8._yaw_at(_s)
	var a := g8._at(_s - 3.0)
	var b := g8._at(_s + 3.0)
	var slope := atan2(b.y - a.y, maxf(0.1, Vector2(b.x - a.x, b.z - a.z).length()))
	if state in ["chute", "morte"]:
		# Elle roule et se cogne aux murs en dévalant.
		var k := 1.0 if state == "chute" else 0.0
		yaw += sin(_time * 2.3) * 0.35 * k + 0.16
		p += Grand8._right(g8._yaw_at(_s)) * sin(_time * 3.1) * 0.7 * k
		p.y += absf(sin(_time * 7.0)) * 0.5 * k
	var bs := Basis(Vector3.UP, yaw + PI * _sol) * Basis(Vector3.RIGHT, slope * cos(PI * _sol))
	bs = bs * Basis(Vector3.BACK, PI * (1.0 - _sol) + 0.42 * _mou + sin(_time * 5.0) * 0.12 * _mou * float(state == "chute"))
	# Plus haut encore au-dessus du wagon : elle le frôle sans le traverser.
	var haut := PLAFOND + 1.3 * (1.0 - smoothstep(5.0, 9.0, absf(ecart)))
	p.y += haut * (1.0 - _sol) - 1.15 * _mou
	global_transform = Transform3D(bs, p)


## Le coup de griffe : il touche si le joueur ne l'a pas arrêtée à temps.
func _griffe() -> void:
	var p := g8.player
	g8.secousse(1.0)
	Sons.play(&"coup", p.head.global_position, 2.0, 0.1)
	if p.dead:
		return
	p.hurt(DEGATS)
	p.blood_face(0.6, p.head.global_position + p.head.global_basis.x * _side)


func _ecrase() -> void:
	_change("morte")
	_s = g8.fond_gare()
	_transforme()
	g8.secousse(1.6)
	Sons.play(&"mort", g8.player.head.global_position, 4.0, 0.0)
	Sons.play(&"os", g8.player.head.global_position, 4.0, 0.1)
	for k in 5:
		var q := global_position + Vector3(randf_range(-2.0, 2.0), randf_range(0.4, 2.4), randf_range(-1.5, 1.5))
		Gore.impact(q, Vector3.UP)
		Gore.blood(q, Vector3.ZERO, true)
	print("[Bete] Elle s'écrase dans la gare.")


## Le wagon s'arrête devant elle : un dernier claquement de mâchoire.
func dernier_souffle() -> void:
	if state == "morte":
		_spasme = 1.0
		_crie(&"grogne", 0.45, 4.0)


# =====================================================================
#  Les balles
# =====================================================================

## Distance où le rayon entre dans une boule (-1 = raté).
static func _rayon(from: Vector3, dir: Vector3, c: Vector3, r: float) -> float:
	var to := c - from
	var along := to.dot(dir)
	var off2 := to.length_squared() - along * along
	if along < 0.0 or off2 > r * r:
		return -1.0
	return maxf(0.0, along - sqrt(r * r - off2))


## Appelé par le pistolet (Gun.cible). Renvoie true si la balle l'a touchée.
func tir(from: Vector3, dir: Vector3, dist: float) -> bool:
	if not visible or state == "morte":
		return false
	# Les points faibles d'abord, un peu plus larges qu'ils n'en ont l'air :
	# viser une cible qui bouge, depuis un wagon, c'est déjà assez dur.
	if en_combat() and not _essai:
		if phase == 2:
			var c := _heart.global_position
			if _rayon(from, dir, c, COEUR_R * 1.6) >= 0.0 and from.distance_to(c) < dist:
				_touche_coeur(c, dir)
				return true
		var best := -1
		var best_d := dist
		for i in _eyes.size():
			if _eyes[i][2] <= 0:
				continue
			var d := _rayon(from, dir, (_eyes[i][0] as Node3D).global_position, maxf(0.21, float(_eyes[i][1]) * 1.6))
			if d >= 0.0 and d < best_d:
				best = i
				best_d = d
		if best >= 0:
			_touche_oeil(best, dir)
			return true
	# Le reste du corps : trop dur.
	for part: Array in [[TETE + Vector3(0, 0.2, -0.3), 0.95], [Vector3(0, 2.55, 0.5), 1.15], [Vector3(0, 2.3, 2.4), 0.7]]:
		var c := global_transform * (part[0] as Vector3)
		var d := _rayon(from, dir, c, part[1])
		if d >= 0.0 and d < dist:
			Gore.blood(from + dir * d, dir, false)
			Sons.play(&"chair", from + dir * d, -4.0, 0.2)
			if en_combat() and _hint_t <= 0.0 and _hints < 4:
				_hint_t = 14.0
				_hints += 1
				g8.player.message("Sa peau est trop dure !\nVise ses yeux." if phase == 1 else "Vise le coeur, dans sa gueule !", 2.0)
			return true
	return false


func _touche_oeil(i: int, dir: Vector3) -> void:
	var e: Array = _eyes[i]
	var node: MeshInstance3D = e[0]
	var pos := node.global_position
	e[2] -= 1
	e[4] = 1.0
	_touches += 1
	_recul = 1.0
	Gore.blood(pos, dir, e[2] <= 0)
	Sons.play(&"chair", pos, 0.0, 0.1)
	if e[2] > 0:
		return
	node.visible = false
	var left := 0
	for x: Array in _eyes:
		left += int(x[2] > 0)
	print("[Bete] Oeil crevé, il en reste %d." % left)
	_crie(&"cri", 0.65, 1.0)
	if left == 0:
		phase = 2
		_heart.visible = true
		_change("recule")
		_crie(&"hurlement", 0.55, 5.0)
		g8.secousse(0.6)
		g8.player.message("Elle est aveugle !\nTire dans sa gueule, vise le coeur !", 3.5)


func _touche_coeur(pos: Vector3, dir: Vector3) -> void:
	_heart_hp -= 1
	_heart_flash = 1.0
	_touches += 1
	_recul = 1.0
	Gore.blood(pos, dir, _heart_hp <= 0)
	Sons.play(&"chair", pos, 0.0, 0.1)
	if _heart_hp > 0:
		return
	_heart.visible = false
	_light.light_energy = 1.2
	_bar.visible = false
	_change("agonie")
	_crie(&"hurlement", 0.42, 6.0)
	g8.bete_vaincue()
	print("[Bete] Coeur éclaté : elle est morte.")


## Où viser (pour le mode test).
func aim_point() -> Vector3:
	if phase == 2:
		return _heart.global_position
	for e: Array in _eyes:
		if e[2] > 0:
			return (e[0] as Node3D).global_position
	return global_transform * TETE


# =====================================================================
#  Animation
# =====================================================================

func _process(delta: float) -> void:
	if state == "cachee":
		return
	_hint_t -= delta
	_bar.visible = en_combat()
	_bar_fill.scale.x = maxf(0.001, vie())
	_bar_fill.position.x = -1.15 * (1.0 - vie())
	var pulse := 0.8 + 0.3 * sin(_time * 6.0)
	for e: Array in _eyes:
		if e[2] > 0:
			e[4] = move_toward(e[4], 0.0, 7.0 * delta)
			(e[3] as ShaderMaterial).set_shader_parameter("eclat", e[4])
	_heart_flash = move_toward(_heart_flash, 0.0, 7.0 * delta)
	if phase == 2:
		_heart_mat.set_shader_parameter("eclat", _heart_flash)
		_heart_mat.set_shader_parameter("force", pulse * 1.6)
		_heart.scale = Vector3.ONE * COEUR_R * (0.92 + 0.12 * maxf(0.0, sin(_time * 9.0)))
	if state == "morte" and _spasme <= 0.0 and _t > 1.0:
		return                         # elle ne bouge plus : rien à calculer
	_spasme = move_toward(_spasme, 0.0, 1.4 * delta)
	_recul = move_toward(_recul, 0.0, 5.0 * delta)
	_arme = move_toward(_arme, 1.0 if state == "signal" else 0.0, delta * (2.2 if state == "signal" else 5.0))
	_coup = move_toward(_coup, 1.0 if state == "frappe" else 0.0, delta * (4.5 if state == "frappe" else 2.0))
	_mou = move_toward(_mou, 1.0 if state in ["chute", "morte"] else 0.0, delta * 1.6)
	var rage := 1.0 if state == "agonie" else 0.0
	# Gueule : entrouverte en courant, grande ouverte au signal et en phase 2.
	var jaw := 0.16 + 0.10 * sin(_time * 5.0)
	if state in ["signal", "entree"]:
		jaw = 0.75
	elif phase == 2:
		jaw = 0.62 + 0.08 * sin(_time * 7.0)
	if rage > 0.0:
		jaw = 0.55 + 0.3 * sin(_time * 22.0)
	if state in ["chute", "morte"]:
		jaw = 0.45 - 0.45 * float(_spasme > 0.55)
	_jaw = lerpf(_jaw, jaw, minf(1.0, (26.0 if _spasme > 0.0 else 9.0) * delta))
	var alive := 1.0 - _mou
	var sway := sin(_time * 1.3) * 0.16 * alive
	_os.pose(&"bassin", sin(_phase) * 0.05 * alive, sin(_phase * 0.5) * 0.06 * alive)
	_os.pose(&"torse", sin(_phase + 0.8) * 0.06 * alive - 0.10 * _coup, -sin(_phase * 0.5) * 0.08 * alive, sin(_phase * 0.5) * 0.06 * alive)
	_os.pose(&"cou", 0.10 * _recul + 0.16 * _arme - 0.18 * _coup - 0.30 * _mou, sway + 0.5 * rage * sin(_time * 13.0), 0.0)
	_os.pose(&"tete", 0.12 * _recul + 0.12 * _arme - 0.20 * _mou + 0.10 * sin(_time * 2.1) * alive,
		-sway * 0.5 + 0.4 * rage * sin(_time * 17.0), sin(_time * 0.9) * 0.10 * alive + 0.35 * _mou)
	_os.pose(&"machoire", -_jaw)
	_os.pose(&"queue1", 0.12 * sin(_phase) * alive, 0.35 * sin(_phase * 0.5) * alive)
	_os.pose(&"queue2", 0.16 * sin(_phase - 0.8) * alive, 0.45 * sin(_phase * 0.5 - 0.8) * alive)
	for i in LIMBS.size():
		_limb(LIMBS[i], i, rage)


## Un bras : il balance d'avant en arrière et se lève quand il revient. Les
## voisins sont décalés d'un demi-tour, comme une araignée.
func _limb(limb: String, i: int, rage: float) -> void:
	var sd := 1.0 if limb.ends_with("d") else -1.0
	var ph := _phase + (0.0 if (i % 4) in [0, 3] else PI) + (0.5 if i > 3 else 0.0)
	var swing := sin(ph) * 0.34
	var lift := maxf(0.0, cos(ph)) * 0.24
	if rage > 0.0:
		swing = sin(_time * 19.0 + i * 1.7) * 0.4
		lift = 0.25 + 0.2 * sin(_time * 23.0 + i)
	var y1 := swing
	var z1 := lift
	var x2 := 0.0
	var z2 := -lift * 0.7
	if limb.begins_with("haut") and sd == _side:
		# Le bras qui frappe : levé au signal, abattu sur le wagon ensuite.
		var k := maxf(_arme, _coup)
		y1 = lerpf(y1, lerpf(0.35, 1.25, _coup), k)
		z1 = lerpf(z1, lerpf(0.42, -0.30, _coup), k)
		z2 = lerpf(z2, lerpf(0.75, 0.25, _coup), k)
		x2 = lerpf(0.0, 0.5, _coup)
	# Morte : les bras traînent, repliés n'importe comment.
	var o := 0.25 * sin(i * 2.7)
	y1 = lerpf(y1, -0.75 + o, _mou)
	z1 = lerpf(z1, -0.42 + o * 0.5, _mou)
	z2 = lerpf(z2, 0.55 - o, _mou)
	_os.pose(limb + "1", 0.0, sd * y1, sd * z1)
	_os.pose(limb + "2", x2, 0.0, sd * z2)
	_os.pose(limb + "3", 0.35 * lift * (1.0 - _mou), 0.0, 0.0)
