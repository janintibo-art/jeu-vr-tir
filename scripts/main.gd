extends Node3D
## Point d'entrée du jeu.
##
## Options de lancement (après "--" sur la ligne de commande) :
##   --capture        joue tout seul et prend 4 photos (une toutes les 7 s), puis quitte
##   --bench          test automatique de 40 s : avance, vise, tire, mesure, quitte
##   --dossier=CHEMIN range les photos dans ce dossier (sinon user://captures)
##   --niveau=N       commence au niveau N du donjon (1 à 7), sans passer par le menu
##   --menu           (avec --capture) photo du menu de départ
##   --mortel         en mode test, le joueur peut mourir (sinon il repart à 100 PV)
##   --duree=S        durée du test --bench en secondes (40 par défaut)
##   --photos=N       nombre de photos en mode --capture (4 par défaut)
##   --qualite=N      qualité graphique 0 à 3 (basse, moyenne, haute, ultra)
##   --propre         cache la petite montre de mesure (pour de belles photos / vidéos)
##   --couloir        ancien couloir sans fin du prototype (au lieu du donjon)
##   --testeur        mode testeur : vie illimitée, tous les niveaux dans le menu,
##                    la sauvegarde n'est pas touchée
##   --zone=X         (avec --niveau=N) commence dans la salle X (lettre du plan
##                    ou début du nom, ex. --zone=F ou --zone=morgue)
##   --journal        écrit toutes les 5 s où est le joueur (pour les comptes rendus VR)
## Exemple : Godot.exe --path . -- --capture --dossier=C:\photos

const THINK_PER_TICK := 4    # nombre de zombies qui "réfléchissent" par image physique

var vr := false
var bench := false
var capture := false
var player: Player
var world: ChunkStreamer
var donjon: Donjon
var env: Environment
var _think_i := 0
var _photo_dir := "user://captures"
var _photos_left := 4
var menu: Menu
var _playing := false
var _testeur_lance := false   # lancé avec --testeur : on reste en mode testeur


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	bench = args.has("--bench")
	capture = args.has("--capture")
	var start_level := -1
	var start_zone := ""
	var bench_s := 40.0
	for a in args:
		if a.begins_with("--dossier="):
			_photo_dir = a.trim_prefix("--dossier=").trim_prefix("\"").trim_suffix("\"")
		elif a.begins_with("--niveau="):
			start_level = a.trim_prefix("--niveau=").to_int() - 1
		elif a.begins_with("--duree="):
			bench_s = a.trim_prefix("--duree=").to_float()
		elif a.begins_with("--photos="):
			_photos_left = a.trim_prefix("--photos=").to_int()
		elif a.begins_with("--zone="):
			start_zone = a.trim_prefix("--zone=").trim_prefix("\"").trim_suffix("\"")
	var testeur := args.has("--testeur")
	_testeur_lance = testeur
	Sauvegarde.actif = not (bench or capture or testeur)
	if not (bench or capture):
		Sauvegarde.charger()
	if testeur:
		Sauvegarde.max_niveau = 99     # tous les niveaux dans « Choisir un niveau »
		print("[Main] Mode testeur : vie illimitée, sauvegarde non modifiée.")
	Kit.init()
	Qualite.init()
	_setup_xr()
	_setup_environment()
	Qualite.apply_viewport(get_viewport(), vr)
	if vr:
		var sc: Array = Qualite.vr_scale()
		Perf.enable_dynamic_scale(sc[0], sc[1], sc[2])
	_register_pools()
	Rapport.info("Casque VR", "oui" if vr else "non (écran)")
	Rapport.info("Qualité", Qualite.NOMS[Qualite.niveau])
	Rapport.info("Cible", "%d Hz (%.1f ms par image)" % [int(Perf.target_hz), Perf.frame_budget_ms])
	Rapport.info("Rendu", str(ProjectSettings.get_setting("rendering/renderer/rendering_method")))
	Rapport.info("Carte graphique", RenderingServer.get_video_adapter_name())

	player = Player.new()
	player.name = "Joueur"
	add_child(player)
	player.setup(vr, bench or capture)
	player.mortel = not (bench or capture) or args.has("--mortel")
	if testeur:
		player.set_testeur()
	player.global_position = Vector3(0, 0.05, -2.0)
	if args.has("--propre"):
		player.hide_hud()

	if args.has("--couloir"):
		world = ChunkStreamer.new()
		world.name = "Monde"
		add_child(world)
		world.player = player
		world.chunk_built.connect(_on_chunk_built)
	else:
		donjon = Donjon.new()
		donjon.name = "Donjon"
		add_child(donjon)
		donjon.player = player
		donjon.environment = env
		donjon.journal = args.has("--journal")
		if start_zone != "" and start_level >= 0:
			donjon.start_zone = start_zone
		player.guide = donjon.bench_goal
		player.on_hand = donjon.enigmes.on_hand
		player.pause_requested.connect(_on_pause)
		menu = Menu.new()
		menu.name = "Menu"
		add_child(menu)
		menu.setup(player, donjon.level_names())
		menu.zones_of = donjon.zone_names
		menu.chosen.connect(_on_menu)
		if args.has("--menu"):
			_show_title()           # pour photographier le menu
		elif start_level >= 0 or bench or capture:
			_start(maxi(start_level, 0))
		else:
			_show_title()

	if capture:
		var t := Timer.new()
		t.wait_time = 7.0
		t.autostart = true
		t.timeout.connect(_on_photo_timer)
		add_child(t)
	if bench:
		get_tree().create_timer(bench_s).timeout.connect(_end_bench)


## Au lancement : le joueur flotte dans le noir devant le menu.
func _show_title() -> void:
	player.frozen = true
	player.global_position = Vector3(0, -300, 0)
	var glow := OmniLight3D.new()
	glow.light_color = Color(0.8, 0.15, 0.05)
	glow.light_energy = 1.5
	glow.omni_range = 6.0
	glow.position = Vector3(0, -298.5, -1.5)
	glow.name = "LueurMenu"
	add_child(glow)
	# En VR, on attend un peu que le casque donne la position de la tête.
	await get_tree().create_timer(0.5 if vr else 0.05).timeout
	menu.show_main()


## Retour au jeu normal après le mode testeur : sauvegarde et vraie mort.
func _mode_normal() -> void:
	if bench or capture or _testeur_lance:
		return
	Sauvegarde.actif = true
	player.mortel = true
	player.set_testeur(false)


func _start(index: int, zone: int = -1) -> void:
	get_tree().paused = false
	menu.close()
	var glow := get_node_or_null("LueurMenu")
	if glow:
		glow.queue_free()
	_playing = true
	donjon.start_level(index, zone)


func _on_pause() -> void:
	if not _playing or menu.visible or player.dead:
		return
	get_tree().paused = true
	menu.show_pause()


func _on_menu(action: String, arg: int) -> void:
	match action:
		"continuer", "niveau":
			_mode_normal()
			_start(arg)
		"nouvelle":
			_mode_normal()
			_start(0)
		"testeur":
			Rapport.evenement("MODE TESTEUR, vie illimitée : %s" % ("oui" if Menu.testeur_vie else "non"))
			# Mode testeur : rien n'est sauvegardé, vie illimitée si choisie.
			Sauvegarde.actif = false
			player.mortel = not Menu.testeur_vie
			player.set_testeur(Menu.testeur_vie)
			var z := arg % 100
			_start(int(arg / 100.0), -1 if z == 99 else z)
		"reprendre":
			menu.close()
			get_tree().paused = false
		"recommencer":
			_start(donjon.level)
		"quitter":
			Sauvegarde.ecrire()
			get_tree().quit()


func _setup_xr() -> void:
	var xr := XRServer.find_interface("OpenXR") as OpenXRInterface
	if xr and xr.is_initialized():
		vr = true
		get_viewport().use_xr = true
		# Avec un casque, c'est OpenXR qui cadence les images, pas la V-Sync.
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		xr.session_begun.connect(_on_session_begun.bind(xr))
		Perf.set_target_hz(90.0)
		print("[Main] Casque VR détecté.")
	else:
		print("[Main] Pas de casque : mode écran (souris + clavier).")
		if bench:
			DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		else:
			DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED)
		var hz := DisplayServer.screen_get_refresh_rate()
		Perf.set_target_hz(hz if hz > 0.0 else 60.0)


func _on_session_begun(xr: OpenXRInterface) -> void:
	# Quest 3 : 72, 80, 90 ou 120 Hz. On vise 90 Hz.
	var want := 90.0
	var best := 0.0
	for r in xr.get_available_display_refresh_rates():
		var rate := float(r)
		if rate <= want + 0.5 and rate > best:
			best = rate
	if best > 0.0:
		xr.display_refresh_rate = best
		want = best
	# La physique tourne au même rythme que l'affichage : mouvements plus nets.
	Engine.physics_ticks_per_second = int(round(want))
	Perf.set_target_hz(want)


func _setup_environment() -> void:
	env = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.005, 0.004, 0.004)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.35, 0.22, 0.2)
	env.ambient_light_energy = 0.18
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	# Brouillard sombre : ambiance + cache le fond du couloir (moins à dessiner).
	env.fog_enabled = true
	env.fog_light_color = Color(0.02, 0.012, 0.01)
	env.fog_density = 0.07
	Qualite.apply_environment(env)
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)


func _register_pools() -> void:
	# Tout est créé d'avance, un peu à chaque image, avant d'en avoir besoin.
	Pool.register(&"blood_small", func() -> Node: return Gore.make_blood(24, 3.5), 12)
	Pool.register(&"blood_big", func() -> Node: return Gore.make_blood(90, 5.5), 10)
	Pool.register(&"dust", func() -> Node: return Gore.make_dust(), 10)
	Pool.register(&"stain", func() -> Node: return Gore.make_stain(), Gore.MAX_STAINS)
	Pool.register(&"splat", func() -> Node: return Gore.make_splat(), Gore.MAX_SPLATS)
	Pool.register(&"zombie", func() -> Node: return Zombie.create(), 40)
	Pool.register(&"crachat", func() -> Node: return Crachat.make(), 8)


func _on_chunk_built(index: int) -> void:
	if index == 0 and player.frozen:
		player.frozen = false
		print("[Main] Sol prêt, le joueur peut bouger.")


func _physics_process(_delta: float) -> void:
	# Répartition du travail : seuls quelques zombies réfléchissent à chaque
	# image, les autres gardent leur dernière direction.
	var list := Zombie.active
	if list.is_empty():
		return
	for i in mini(THINK_PER_TICK, list.size()):
		_think_i = (_think_i + 1) % list.size()
		list[_think_i].think()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.is_pressed() and (event as InputEventKey).physical_keycode == KEY_F12:
		_take_capture(false)


func _on_photo_timer() -> void:
	_photos_left -= 1
	await _take_capture(false)
	if _photos_left <= 0:
		print("[Main] Photos terminées.")
		get_tree().quit()


func _take_capture(quit_after: bool) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var dir := _photo_dir
	DirAccess.make_dir_recursive_absolute(dir)
	var stamp := Time.get_datetime_string_from_system().replace(":", "-")
	var path := "%s/capture_%s_%d.png" % [dir, stamp, Time.get_ticks_msec()]
	if img and img.save_png(path) == OK:
		print("[Main] Capture : ", ProjectSettings.globalize_path(path))
	else:
		push_error("[Main] Capture impossible (en VR, utiliser la capture du casque).")
	if quit_after:
		get_tree().quit()


func _end_bench() -> void:
	var where := ""
	if donjon:
		where = " | niveau %d, zone « %s »" % [donjon.level + 1, donjon.zone_name_at(player.global_position)]
	print("[Bench] Terminé. Tâches de construction : %d | zombies actifs : %d%s"
		% [Streamer.jobs_done_total, Zombie.active.size(), where])
	await _take_capture(false)
	get_tree().quit()
