extends Node
## Chargeur en flux : le CPU prépare, le GPU reçoit au compte-gouttes.
##
## Trois outils :
## 1. load_async()   : charge un fichier (scène, texture, son) dans un thread
##                     du processeur, sans bloquer l'image en cours.
## 2. run_in_thread(): lance un calcul lourd (plan d'une salle, positions des
##                     objets) sur un autre cœur du processeur.
## 3. queue_build()  : met en file une petite tâche de construction (ajouter
##                     un mur, un groupe d'objets...). Ces tâches sont faites
##                     sur le thread principal, mais seulement pendant
##                     Perf.build_budget_ms millisecondes par image.

var _loads := {}          # chemin -> Array de Callable
var _threads: Array = []  # [{id, on_done}]
var _jobs: Array = []     # [{p, fn}]
var _jobs_dirty := false

var jobs_done_total := 0


func load_async(path: String, on_done: Callable) -> void:
	if ResourceLoader.has_cached(path):
		queue_build(on_done.bind(ResourceLoader.load(path)), 10)
		return
	if _loads.has(path):
		(_loads[path] as Array).append(on_done)
		return
	var err := ResourceLoader.load_threaded_request(path, "", true)
	if err != OK:
		push_error("[Streamer] Impossible de charger %s (erreur %d)" % [path, err])
		return
	_loads[path] = [on_done]


func run_in_thread(work: Callable, on_done: Callable) -> void:
	var id := WorkerThreadPool.add_task(work, false, "calcul en fond")
	_threads.append({"id": id, "on_done": on_done})


func queue_build(fn: Callable, priority: int = 0) -> void:
	_jobs.append({"p": priority, "fn": fn})
	_jobs_dirty = true


func pending_count() -> int:
	return _jobs.size() + _loads.size() + _threads.size()


func _process(_delta: float) -> void:
	_poll_loads()
	_poll_threads()
	_run_jobs()


func _poll_loads() -> void:
	for path: String in _loads.keys():
		var status := ResourceLoader.load_threaded_get_status(path)
		if status == ResourceLoader.THREAD_LOAD_LOADED:
			var res: Resource = ResourceLoader.load_threaded_get(path)
			for cb: Callable in _loads[path]:
				queue_build(cb.bind(res), 10)
			_loads.erase(path)
		elif status == ResourceLoader.THREAD_LOAD_FAILED or status == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
			push_error("[Streamer] Échec du chargement : " + path)
			_loads.erase(path)


func _poll_threads() -> void:
	var i := _threads.size() - 1
	while i >= 0:
		var t: Dictionary = _threads[i]
		var id: int = t["id"]
		if WorkerThreadPool.is_task_completed(id):
			WorkerThreadPool.wait_for_task_completion(id)
			queue_build(t["on_done"], 5)
			_threads.remove_at(i)
		i -= 1


func _run_jobs() -> void:
	if _jobs.is_empty():
		return
	if _jobs_dirty:
		_jobs.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["p"] > b["p"])
		_jobs_dirty = false
	var start := Time.get_ticks_usec()
	var budget_us := int(Perf.build_budget_ms * 1000.0)
	while not _jobs.is_empty():
		var job: Dictionary = _jobs.pop_front()
		var fn: Callable = job["fn"]
		if fn.is_valid():
			var t0 := Time.get_ticks_usec()
			fn.call()
			var dt := (Time.get_ticks_usec() - t0) / 1000.0
			if dt > 8.0:
				print("[Streamer] tâche lente %.1f ms : %s" % [dt, fn.get_method()])
		jobs_done_total += 1
		if Time.get_ticks_usec() - start >= budget_us:
			break
