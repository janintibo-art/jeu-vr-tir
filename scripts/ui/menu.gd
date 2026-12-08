class_name Menu
extends Node3D
## Le menu : un panneau qui flotte devant le joueur.
##
## - Menu principal (au lancement) : continuer, nouvelle partie, choisir un
##   niveau déjà atteint, qualité graphique, quitter.
## - Pause (Échap, ou bouton menu de la manette gauche) : reprendre,
##   recommencer le niveau, menu principal, quitter. Le jeu est figé.
##
## On vise avec la manette droite (un rayon rouge) et on valide avec la
## gâchette ; à l'écran, avec la souris (clic gauche). Pas de physique : on
## calcule où le rayon coupe le panneau, ça marche même jeu figé.

signal chosen(action: String, arg: int)

const W := 1.1               # largeur du panneau (m)
const ROW := 0.105           # hauteur d'une ligne
const DIST := 1.4            # distance devant les yeux

var player: Player
var level_names: Array = []
## Mode testeur (v31) : vie illimitée (ou pas), départ dans n'importe quelle
## salle de n'importe quel niveau. zones_of(niveau) -> noms des salles.
static var testeur_vie := true
var zones_of := Callable()

var _panel: MeshInstance3D
var _title: Label3D
var _logo: Sprite3D
var _sub: Label3D
var _items: Array = []       # [{label, action, arg, y}]
var _hover := -1
var _laser: MeshInstance3D
var _trigger_was := false
var _mat_bg: StandardMaterial3D
var _mat_hl: StandardMaterial3D
var _hl: MeshInstance3D
var _page := ""
var _bruit_t := 3.0          # prochain bruit de monstre autour du joueur
var _premier_cri := true
var _nappe: AudioStreamPlayer   # ambiance sombre en boucle derrière le menu


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func setup(p: Player, names: Array) -> void:
	player = p
	level_names = names
	_mat_bg = StandardMaterial3D.new()
	_mat_bg.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat_bg.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat_bg.albedo_color = Color(0.07, 0.0, 0.0, 0.9)
	_mat_bg.no_depth_test = true
	_mat_bg.render_priority = 20
	_panel = MeshInstance3D.new()
	_panel.mesh = QuadMesh.new()
	_panel.material_override = _mat_bg
	add_child(_panel)
	_mat_hl = _mat_bg.duplicate() as StandardMaterial3D
	_mat_hl.albedo_color = Color(0.45, 0.02, 0.0, 0.8)
	_mat_hl.render_priority = 21
	_hl = MeshInstance3D.new()
	var hq := QuadMesh.new()
	hq.size = Vector2(W - 0.08, ROW * 0.9)
	_hl.mesh = hq
	_hl.material_override = _mat_hl
	_hl.visible = false
	add_child(_hl)
	_title = _label(64, Color(0.85, 0.08, 0.02))
	_title.outline_size = 14
	add_child(_title)
	# Le logo CHARNIER (fait dans Blender) au-dessus du menu principal.
	var tex: Texture2D = load("res://assets/interface/logo.png") if ResourceLoader.exists("res://assets/interface/logo.png") else null
	if tex:
		_logo = Sprite3D.new()
		_logo.texture = tex
		_logo.pixel_size = 1.05 / tex.get_width()
		_logo.no_depth_test = true
		_logo.render_priority = 22
		_logo.alpha_cut = SpriteBase3D.ALPHA_CUT_DISABLED
		_logo.shaded = false
		add_child(_logo)
	_sub = _label(26, Color(0.75, 0.68, 0.6))
	add_child(_sub)
	# Rayon de visée en VR.
	var lm := StandardMaterial3D.new()
	lm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lm.albedo_color = Color(1.0, 0.1, 0.05)
	lm.no_depth_test = true
	lm.render_priority = 23
	var bm := BoxMesh.new()
	bm.size = Vector3(0.004, 0.004, 1.0)
	_laser = MeshInstance3D.new()
	_laser.mesh = bm
	_laser.material_override = lm
	_laser.visible = false
	_laser.top_level = true
	add_child(_laser)
	visible = false
	var ogg: AudioStream = load("res://assets/sons/horreur/ambiance_menu_1.ogg") if ResourceLoader.exists("res://assets/sons/horreur/ambiance_menu_1.ogg") else null
	if ogg:
		if ogg is AudioStreamOggVorbis:
			(ogg as AudioStreamOggVorbis).loop = true
		_nappe = AudioStreamPlayer.new()
		_nappe.stream = ogg
		_nappe.volume_db = -14.0
		_nappe.bus = &"Musique"
		add_child(_nappe)


func _label(size: int, col: Color) -> Label3D:
	var l := Label3D.new()
	l.font_size = size
	l.pixel_size = 0.0011
	l.outline_size = 8
	l.modulate = col
	l.no_depth_test = true
	l.render_priority = 22
	l.outline_render_priority = 21
	return l


# =====================================================================
#  Pages
# =====================================================================

func show_main() -> void:
	if _premier_cri:
		# Un cri à l'ouverture du jeu (le temps que les sons soient chargés).
		_premier_cri = false
		get_tree().create_timer(0.8).timeout.connect(func() -> void: _bruit(&"hurlement", 6.0, 0.0))
	var rows := []
	if Sauvegarde.existe:
		rows.append(["Continuer : %s" % _short(Sauvegarde.niveau), "continuer", Sauvegarde.niveau])
	rows.append(["Nouvelle partie", "nouvelle", 0])
	if Sauvegarde.max_niveau > 0:
		rows.append(["Choisir un niveau", "page_niveaux", 0])
	rows.append(["Qualité : %s" % Qualite.NOMS[_quality()], "qualite", 0])
	rows.append([_assis_txt(), "assis", 0])
	rows.append(["Mode testeur", "page_testeur", 0])
	rows.append(["Quitter", "quitter", 0])
	var sub := "Monstres tués : %d    Morts : %d" % [Sauvegarde.tues, Sauvegarde.morts] if Sauvegarde.existe else ("Viser et appuyer sur la gâchette" if player.vr else "Clic gauche pour choisir")
	_open("main", "CHARNIER", sub, rows)


func show_pause() -> void:
	_open("pause", "PAUSE", _short(Sauvegarde.niveau), [
		["Reprendre", "reprendre", 0],
		["Recommencer le niveau", "recommencer", 0],
		[_assis_txt(), "assis", 1],
		["Mode testeur (changer de salle)", "page_testeur", 0],
		["Menu principal", "page_main", 0],
		["Quitter", "quitter", 0],
	])


func _show_levels() -> void:
	var rows := []
	for i in mini(Sauvegarde.max_niveau + 1, level_names.size()):
		rows.append([String(level_names[i]), "niveau", i])
	rows.append(["Retour", "page_main", 0])
	_open("niveaux", "CHOISIR UN NIVEAU", "Les niveaux déjà atteints", rows)


func _show_testeur() -> void:
	var rows := [["Vie illimitée : %s" % ("OUI" if testeur_vie else "NON"), "testeur_vie", 0]]
	for i in level_names.size():
		rows.append([String(level_names[i]), "page_zones", i])
	rows.append(["Retour", "page_main", 0])
	_open("testeur", "MODE TESTEUR", "Choisis le niveau, puis la salle de départ", rows)


func _show_zones(lv: int) -> void:
	var rows := []
	var names: Array = zones_of.call(lv) if zones_of.is_valid() else []
	if names.is_empty():
		rows.append(["Départ", "testeur", lv * 100 + 99])
	for z in names.size():
		rows.append([String(names[z]), "testeur", lv * 100 + z])
	rows.append(["Retour", "page_testeur", 0])
	_open("zones", _short(lv).to_upper(), "Où commencer ?", rows)


func _short(i: int) -> String:
	if i >= 0 and i < level_names.size():
		return String(level_names[i])
	return "Niveau %d" % (i + 1)


func _assis_txt() -> String:
	return "Je joue : %s" % ("ASSIS" if Sauvegarde.assis else "DEBOUT")


func _quality() -> int:
	return Sauvegarde.qualite if Sauvegarde.qualite >= 0 else Qualite.niveau


func _open(page: String, title: String, sub: String, rows: Array) -> void:
	_page = page
	for it: Dictionary in _items:
		(it["label"] as Node).queue_free()
	_items.clear()
	var h := 0.2 + 0.08 + rows.size() * ROW + 0.08
	(_panel.mesh as QuadMesh).size = Vector2(W, h)
	var y := h * 0.5 - 0.11
	_title.text = title
	_title.position = Vector3(0, y, 0.001)
	if _logo:
		# Menu principal : le logo remplace le titre, posé au-dessus du panneau.
		_logo.visible = page == "main"
		_title.visible = page != "main"
		_logo.position = Vector3(0, h * 0.5 + _logo.texture.get_height() * _logo.pixel_size * 0.5 - 0.06, 0.003)
	y -= 0.1
	_sub.text = sub
	_sub.position = Vector3(0, y, 0.001)
	y -= 0.1
	for r: Array in rows:
		var l := _label(40, Color(0.95, 0.9, 0.85))
		l.text = r[0]
		l.position = Vector3(0, y, 0.002)
		add_child(l)
		_items.append({"label": l, "action": r[1], "arg": r[2], "y": y})
		y -= ROW
	_hover = -1
	_hl.visible = false
	if not visible:
		_place()
	visible = true
	if _nappe and not _nappe.playing:
		_nappe.volume_db = -14.0
		_nappe.play()
	if player:
		player.in_menu = true
		player.show_weapons(false)
	_trigger_was = true          # la gâchette déjà serrée ne valide pas tout de suite
	if not player.vr:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func close() -> void:
	visible = false
	if _nappe and _nappe.playing:
		var tw := create_tween()
		tw.tween_property(_nappe, "volume_db", -50.0, 1.5)
		tw.tween_callback(_nappe.stop)
	_laser.visible = false
	if player:
		player.in_menu = false
		player.show_weapons(true)
		if not player.vr and not player.bench:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


## Le panneau se met devant les yeux, droit (seulement tourné vers le joueur).
func _place() -> void:
	var head := player.head.global_transform
	var fwd := -head.basis.z
	fwd.y = 0.0
	if fwd.length() < 0.01:
		fwd = Vector3.FORWARD
	fwd = fwd.normalized()
	var pos := head.origin + fwd * (DIST if player.vr else 1.0) + Vector3(0, -0.2 if player.vr else -0.16, 0)
	# looking_at tourne -z vers fwd : la face avant (+z) regarde le joueur.
	global_transform = Transform3D(Basis.looking_at(fwd, Vector3.UP), pos)


# =====================================================================
#  Visée et choix
# =====================================================================

func _process(delta: float) -> void:
	if not visible or player == null:
		return
	# Des monstres rôdent autour, dans le noir.
	_bruit_t -= delta
	if _bruit_t <= 0.0:
		_bruit_t = randf_range(5.0, 12.0)
		var r := randf()
		var key: StringName = &"cri" if r < 0.2 else (&"hurlement" if r < 0.4 else (&"chien" if r < 0.5 else &"grogne"))
		_bruit(key, randf_range(4.0, 9.0), -4.0)
	var from: Vector3
	var dir: Vector3
	if player.vr:
		var hand: Node3D = player.right_hand()
		from = hand.global_position
		dir = -hand.global_basis.z
	else:
		var cam := get_viewport().get_camera_3d()
		var mp := get_viewport().get_mouse_position()
		from = cam.project_ray_origin(mp)
		dir = cam.project_ray_normal(mp)
	var hit := _hit(from, dir)
	_set_hover(hit["item"])
	if player.vr:
		var end: Vector3 = hit["point"] if hit["item"] >= -1 and hit.has("point") else from + dir * 3.0
		var len := from.distance_to(end)
		_laser.visible = true
		_laser.global_transform = Transform3D(Basis.looking_at(dir, Vector3.UP if absf(dir.y) < 0.99 else Vector3.RIGHT), from + dir * len * 0.5)
		_laser.scale = Vector3(1, 1, len)
		var pressed: bool = player.right_hand().get_float("trigger") > 0.6
		if pressed and not _trigger_was:
			_click()
		_trigger_was = pressed


func _input(event: InputEvent) -> void:
	if not visible or player == null or player.vr:
		return
	if event is InputEventMouseButton and event.is_pressed() and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		_click()
		get_viewport().set_input_as_handled()
	elif event is InputEventKey and event.is_pressed() and not event.is_echo() and (event as InputEventKey).physical_keycode == KEY_ESCAPE:
		if _page == "pause":
			chosen.emit("reprendre", 0)
		elif _page == "niveaux":
			show_main()
		get_viewport().set_input_as_handled()


## Où le rayon coupe le panneau, et quelle ligne est visée (-1 : aucune).
func _hit(from: Vector3, dir: Vector3) -> Dictionary:
	var n := global_basis.z
	var denom := dir.dot(n)
	if absf(denom) < 0.0001:
		return {"item": -2}
	var t := (global_position - from).dot(n) / denom
	if t < 0.0:
		return {"item": -2}
	var p := from + dir * t
	var local := global_transform.affine_inverse() * p
	var size: Vector2 = (_panel.mesh as QuadMesh).size
	if absf(local.x) > size.x * 0.5 or absf(local.y) > size.y * 0.5:
		return {"item": -2, "point": p}
	for i in _items.size():
		if absf(local.y - float(_items[i]["y"])) < ROW * 0.5 and absf(local.x) < W * 0.5 - 0.04:
			return {"item": i, "point": p}
	return {"item": -1, "point": p}


func _set_hover(i: int) -> void:
	if i == _hover:
		return
	if _hover >= 0 and _hover < _items.size():
		(_items[_hover]["label"] as Label3D).modulate = Color(0.95, 0.9, 0.85)
	_hover = i
	if i >= 0:
		(_items[i]["label"] as Label3D).modulate = Color(1.0, 1.0, 1.0)
		_hl.position = Vector3(0, float(_items[i]["y"]), 0.0015)
		_hl.visible = true
		Sons.play(&"coup", global_position, -22.0, 0.3)
		if player.vr:
			player.right_hand().trigger_haptic_pulse(&"haptic", 0.0, 0.15, 0.03, 0.0)
	else:
		_hl.visible = false


## Un bruit de monstre quelque part autour de la tête (dist en mètres).
func _bruit(key: StringName, dist: float, db: float) -> void:
	if player == null:
		return
	var a := randf() * TAU
	Sons.play(key, player.head.global_position + Vector3(cos(a), randf_range(-0.5, 0.5), sin(a)) * dist, db, 0.12)


func _click() -> void:
	if _hover < 0 or _hover >= _items.size():
		return
	var it: Dictionary = _items[_hover]
	var act := String(it["action"])
	if act in ["continuer", "nouvelle", "niveau", "recommencer", "testeur"]:
		_bruit(&"cri", 1.5, 2.0)              # on y va...
	else:
		Sons.play(&"chair", global_position, -6.0, 0.2)
	match String(it["action"]):
		"page_niveaux":
			_show_levels()
		"page_main":
			show_main()
		"page_testeur":
			_show_testeur()
		"page_zones":
			_show_zones(int(it["arg"]))
		"testeur_vie":
			testeur_vie = not testeur_vie
			_show_testeur()
		"assis":
			player.set_assis(not Sauvegarde.assis)
			Sauvegarde.ecrire()
			if int(it["arg"]) == 1:
				show_pause()
			else:
				show_main()
			_sub.text = "Assis : la vue est remontée à hauteur d'adulte debout" if Sauvegarde.assis else "Debout : la vue suit ta vraie taille"
		"qualite":
			Sauvegarde.qualite = (_quality() + 1) % 4
			Sauvegarde.ecrire()
			show_main()
			_sub.text = "Qualité %s : au prochain lancement du jeu" % Qualite.NOMS[Sauvegarde.qualite]
		_:
			chosen.emit(String(it["action"]), int(it["arg"]))
