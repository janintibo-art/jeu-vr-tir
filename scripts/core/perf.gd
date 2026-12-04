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


func set_target_hz(hz: float) -> void:
	hz = roundf(hz)
	target_hz = hz
	frame_budget_ms = 1000.0 / hz
	print("[Perf] Cible : %d Hz (%.1f ms par image)" % [int(hz), frame_budget_ms])


func _process(delta: float) -> void:
	var ms := delta * 1000.0
	_avg_ms = ms if _avg_ms == 0.0 else lerpf(_avg_ms, ms, 0.05)
	_worst_ms = maxf(_worst_ms, ms)
	_frames += 1
	if ms > frame_budget_ms * 1.15:
		_frames_late += 1

	# Charge réelle = le plus lent entre le CPU (scripts + physique) et le GPU.
	# (Le temps CPU du rendu n'est pas compté : il inclut l'attente de la V-Sync.) On ne regarde pas le temps total de l'image, car avec
	# la V-Sync il est toujours égal au budget même si la machine ne fait rien.
	var vp := get_viewport().get_viewport_rid()
	var cpu := Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
	cpu += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
	var gpu := RenderingServer.viewport_get_measured_render_time_gpu(vp)
	_gpu_ms = lerpf(_gpu_ms, gpu, 0.05)
	_load_ms = lerpf(_load_ms, maxf(cpu, gpu), 0.05)

	# Réglage automatique du budget de construction.
	if _load_ms > frame_budget_ms * 0.85:
		build_budget_ms = maxf(MIN_BUILD_MS, build_budget_ms - 0.1)
	elif _load_ms < frame_budget_ms * 0.6:
		build_budget_ms = minf(MAX_BUILD_MS, build_budget_ms + 0.02)

	_log_timer += delta
	if _log_timer >= LOG_EVERY_S:
		_write_log()
		_log_timer = 0.0
		_worst_ms = 0.0
		_frames = 0
		_frames_late = 0


func _write_log() -> void:
	var late_pct := 100.0 * float(_frames_late) / maxf(1.0, float(_frames))
	var draws := int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	var objs := int(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME))
	var fps := Engine.get_frames_per_second()
	var t := Time.get_ticks_msec() / 1000.0
	print("[Perf] image %.1f ms | charge %.1f ms (GPU %.1f) | pire %.1f ms | en retard %.0f%% | budget %.1f ms | draw calls %d | objets %d | %d fps"
		% [_avg_ms, _load_ms, _gpu_ms, _worst_ms, late_pct, build_budget_ms, draws, objs, fps])
	if _log_file:
		_log_file.store_line("%.0f;%.2f;%.2f;%.2f;%.2f;%.1f;%.2f;%d;%d;%d"
			% [t, _avg_ms, _load_ms, _gpu_ms, _worst_ms, late_pct, build_budget_ms, draws, objs, fps])
		_log_file.flush()
