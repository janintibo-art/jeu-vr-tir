extends Node
## Surveille la fluidité et règle le budget CPU de construction.
##
## Idée : chaque image a un temps maximum (11,1 ms à 90 Hz). On réserve une
## petite part de ce temps (build_budget_ms) pour construire les décors et
## objets. Si le jeu ralentit, on construit moins par image ; s'il a de la
## marge, on construit un peu plus. Le GPU ne reçoit jamais une grosse vague
## d'objets d'un coup.

const MIN_BUILD_MS := 0.5
const MAX_BUILD_MS := 4.0
const LOG_EVERY_S := 5.0
const GPU_EVERY := 15         # lecture du temps GPU toutes les N images (elle coûte cher)

var is_quest := false
var target_hz := 90.0
var frame_budget_ms := 1000.0 / 90.0
var build_budget_ms := 2.0

var _avg_ms := 0.0
var _load_ms := 0.0       # travail réel (CPU ou GPU, le plus lent), sans l'attente de la V-Sync
var _gpu_ms := 0.0
var _worst_ms := 0.0
var _frames := 0
var _frames_late := 0
var _log_timer := 0.0
var _log_file: FileAccess
var _pd := 0
var _rapport_n := 0

# Résolution dynamique dans le casque (voir Qualite.vr_scale).
var _dyn := false
var _scale_min := 1.0
var _scale_max := 1.0
var _scale_t := 0.0
var _scale_frames := 0
var _scale_late := 0
var _scale_wait := 0.0    # après une baisse, on attend avant de remonter


func _ready() -> void:
	is_quest = OS.has_feature("android")
	process_mode = Node.PROCESS_MODE_ALWAYS
	var dir := "user://logs"
	DirAccess.make_dir_recursive_absolute(dir)
	var stamp := Time.get_datetime_string_from_system().replace(":", "-")
	# Mesure du temps de rendu (CPU et GPU) de la vue principale.
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	_log_file = FileAccess.open("%s/perf_%s.csv" % [dir, stamp], FileAccess.WRITE)
	if _log_file:
		_log_file.store_line("temps_s;moy_ms;charge_ms;gpu_ms;pire_ms;images_en_retard_pct;budget_construction_ms;draw_calls;objets;fps")
	print("[Perf] Journal : ", ProjectSettings.globalize_path(dir))
	Rapport.init()


func set_target_hz(hz: float) -> void:
	hz = roundf(hz)
	target_hz = hz
	frame_budget_ms = 1000.0 / hz
	print("[Perf] Cible : %d Hz (%.1f ms par image)" % [int(hz), frame_budget_ms])


## Dans le casque : la netteté (résolution) suit la marge du GPU, entre
## "lo" et "hi". On ne monte que si le GPU est bien mesuré et a de la marge ;
## on descend dès que des images arrivent en retard.
func enable_dynamic_scale(lo: float, start: float, hi: float) -> void:
	_dyn = true
	_scale_min = lo
	_scale_max = hi
	get_viewport().scaling_3d_scale = start
	print("[Perf] Résolution dynamique : %.2f (de %.2f à %.2f)" % [start, lo, hi])


## v35 : changer la résolution oblige la carte graphique à refaire toutes ses
## images de travail, ce qui peut coûter un à-coup. Cet à-coup faisait baisser
## la résolution encore, une seconde après (journal du 25/12 : à-coups espacés
## d'une seconde juste avant la forêt). Maintenant : on ne compte pas les images
## qui suivent un changement, on ne baisse que si c'est bien la carte graphique
## qui est chargée, et on remonte rarement.
func _update_scale(delta: float, late: bool) -> void:
	_scale_wait -= delta
	_scale_t += delta
	if _scale_t < 0.0:
		return                          # juste après un changement
	_scale_frames += 1
	if late:
		_scale_late += 1
	var charge := _gpu_ms / frame_budget_ms
	# Une image sur deux en retard : on n'attend pas une seconde entière (le
	# départ du grand huit restait à 36 images par seconde pendant 4 à 5 s).
	var urgence := _scale_t > 0.25 and _scale_late * 2 > _scale_frames and charge > 0.9
	if _scale_t < 1.0 and not urgence:
		return
	var vp := get_viewport()
	var sc := vp.scaling_3d_scale
	var late_pct := 100.0 * float(_scale_late) / maxf(1.0, float(_scale_frames))
	var want := sc
	if urgence:
		want = sc - 0.15
	elif charge > 0.92 or (late_pct > 4.0 and charge > 0.75):
		want = sc - 0.05
	elif _gpu_ms > 0.05 and charge < 0.6 and _scale_late == 0 and _scale_wait <= 0.0 and Streamer.pending_count() == 0:
		want = sc + 0.05
	want = clampf(want, _scale_min, _scale_max)
	_scale_t = 0.0
	_scale_frames = 0
	_scale_late = 0
	if absf(want - sc) > 0.001:
		vp.scaling_3d_scale = want
		_scale_t = -0.4
		_scale_wait = 15.0
		print("[Perf] netteté %.2f -> %.2f (GPU %.1f ms) à %.1f s" % [sc, want, _gpu_ms, Time.get_ticks_msec() / 1000.0])


func _process(delta: float) -> void:
	var ms := delta * 1000.0
	_avg_ms = ms if _avg_ms == 0.0 else lerpf(_avg_ms, ms, 0.05)
	_worst_ms = maxf(_worst_ms, ms)
	_frames += 1
	if ms > frame_budget_ms * 1.15:
		_frames_late += 1
	# Journal des à-coups (pour trouver ce qui les cause) : image de plus de
	# 25 ms, et shader préparé en plein jeu (la vitrine doit les éviter).
	if ms > 25.0 and Engine.get_process_frames() > 30:
		print("[Perf] à-coup de %.0f ms à %.1f s" % [ms, Time.get_ticks_msec() / 1000.0])
		Rapport.acoup(ms)
	var pd := int(Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_DRAW))
	if pd != _pd:
		print("[Perf] shader préparé en plein jeu (+%d, total %d) à %.1f s" % [pd - _pd, pd, Time.get_ticks_msec() / 1000.0])
		Rapport.shader(pd - _pd)
		_pd = pd

	# Charge mesurée (pour le journal) : le plus lent entre CPU et GPU.
	# Attention : avec la V-Sync, le temps CPU inclut l'attente de l'écran.
	var vp := get_viewport().get_viewport_rid()
	var cpu := Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
	cpu += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
	# Lire le temps GPU force le moteur à attendre la carte graphique
	# (surtout avec --render-thread separate, utilisé en VR) : une image sur 15.
	if Engine.get_process_frames() % GPU_EVERY == 0:
		var gpu := RenderingServer.viewport_get_measured_render_time_gpu(vp)
		_gpu_ms = lerpf(_gpu_ms, gpu, 0.5)
	_load_ms = lerpf(_load_ms, maxf(cpu, _gpu_ms), 0.05)

	# Réglage automatique du budget de construction, d'après les images en
	# retard : une image en retard = on construit nettement moins ; sinon on
	# remonte doucement. Ça marche avec ou sans V-Sync, et dans le casque
	# (où OpenXR cadence les images).
	if ms > frame_budget_ms * 1.15 and Streamer.pending_count() > 0:
		build_budget_ms = maxf(MIN_BUILD_MS, build_budget_ms * 0.7)
	elif _load_ms < frame_budget_ms * 0.9 or ms <= frame_budget_ms * 1.05:
		build_budget_ms = minf(MAX_BUILD_MS, build_budget_ms + 0.01)

	if _dyn:
		_update_scale(delta, ms > frame_budget_ms * 1.15)
	Rapport.image(ms, _gpu_ms, frame_budget_ms)

	_log_timer += delta
	if _log_timer >= LOG_EVERY_S:
		_write_log()
		_log_timer = 0.0
		_rapport_n += 1
		if _rapport_n % 6 == 0:
			Rapport.ecrire()
		_worst_ms = 0.0
		_frames = 0
		_frames_late = 0


func _write_log() -> void:
	var late_pct := 100.0 * float(_frames_late) / maxf(1.0, float(_frames))
	var draws := int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	var objs := int(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME))
	var fps := Engine.get_frames_per_second()
	var t := Time.get_ticks_msec() / 1000.0
	var res := get_viewport().scaling_3d_scale
	print("[Perf] image %.1f ms | charge %.1f ms (GPU %.1f) | pire %.1f ms | en retard %.0f%% | budget %.1f ms | draw calls %d | objets %d | %d fps | résolution %.2f"
		% [_avg_ms, _load_ms, _gpu_ms, _worst_ms, late_pct, build_budget_ms, draws, objs, fps, res])
	if _log_file:
		_log_file.store_line("%.0f;%.2f;%.2f;%.2f;%.2f;%.1f;%.2f;%d;%d;%d"
			% [t, _avg_ms, _load_ms, _gpu_ms, _worst_ms, late_pct, build_budget_ms, draws, objs, fps])
		_log_file.flush()


func _exit_tree() -> void:
	Rapport.ecrire()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		Rapport.ecrire()
