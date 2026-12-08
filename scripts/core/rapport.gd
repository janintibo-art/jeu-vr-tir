class_name Rapport
## Compte rendu de partie (v31), pour analyser une session au casque.
##
## Activé par l'option --rapport=CHEMIN (ou --rapport tout court : fichier
## dans user://logs/). Le fichier est réécrit toutes les 30 s (rien n'est
## perdu si le jeu plante) et à la fermeture du jeu.
##
## Il contient : le résumé (fluidité, à-coups, shaders préparés en plein
## jeu), un tableau par lieu (niveau + salle : temps passé, temps d'image
## moyen et pire, images en retard, GPU), la liste des à-coups et des
## shaders avec l'endroit, et tous les événements (messages du jeu : clés,
## leviers, portes, boss, morts...).
##
## Coût : quelques additions par image, rien d'autre.

static var actif := false
static var chemin := ""
static var _debut := 0
static var _lieu := "Menu"
static var _lieux := {}          # lieu -> {t, n, somme, pire, retard, gpu}
static var _ordre: Array[String] = []
static var _acoups: Array[String] = []
static var _shaders: Array[String] = []
static var _evts: Array[String] = []
static var _infos := {}
static var _n := 0
static var _somme := 0.0
static var _pire := 0.0
static var _retard := 0
static var _morts := 0


static func init() -> void:
	for a in OS.get_cmdline_user_args():
		if a == "--rapport" or a.begins_with("--rapport="):
			actif = true
			chemin = a.trim_prefix("--rapport").trim_prefix("=").trim_prefix("\"").trim_suffix("\"")
	if not actif:
		return
	if chemin == "":
		DirAccess.make_dir_recursive_absolute("user://logs")
		chemin = "user://logs/rapport_%s.txt" % Time.get_datetime_string_from_system().replace(":", "-")
	_debut = Time.get_ticks_msec()
	print("[Rapport] Compte rendu dans : ", ProjectSettings.globalize_path(chemin) if chemin.begins_with("user://") else chemin)


static func info(cle: String, valeur: Variant) -> void:
	_infos[cle] = str(valeur)


static func _t() -> String:
	var s := (Time.get_ticks_msec() - _debut) / 1000.0
	return "%02d:%04.1f" % [int(s / 60.0), fmod(s, 60.0)]


## Le joueur change d'endroit.
static func lieu(niveau: String, salle: String) -> void:
	if not actif:
		return
	var l := "%s / %s" % [niveau, salle]
	if l == _lieu:
		return
	_lieu = l
	_evts.append("%s  [entre] %s" % [_t(), l])


## Chaque image (appelé par Perf).
static func image(ms: float, gpu_ms: float, budget_ms: float) -> void:
	if not actif:
		return
	if not _lieux.has(_lieu):
		_lieux[_lieu] = {"t": 0.0, "n": 0, "somme": 0.0, "pire": 0.0, "retard": 0, "gpu": 0.0}
		_ordre.append(_lieu)
	var d: Dictionary = _lieux[_lieu]
	d["t"] = float(d["t"]) + ms / 1000.0
	d["n"] = int(d["n"]) + 1
	d["somme"] = float(d["somme"]) + ms
	d["gpu"] = float(d["gpu"]) + gpu_ms
	d["pire"] = maxf(float(d["pire"]), ms)
	_n += 1
	_somme += ms
	_pire = maxf(_pire, ms)
	if ms > budget_ms * 1.15:
		d["retard"] = int(d["retard"]) + 1
		_retard += 1


static func acoup(ms: float) -> void:
	if actif:
		_acoups.append("%s  %3.0f ms  %s" % [_t(), ms, _lieu])


static func shader(n: int) -> void:
	if actif:
		_shaders.append("%s  +%d  %s" % [_t(), n, _lieu])


static func evenement(texte: String) -> void:
	if not actif:
		return
	if texte.begins_with("Tu es mort"):
		_morts += 1
	_evts.append("%s  %s  (%s)" % [_t(), texte.replace("\n", " "), _lieu])


static func ecrire() -> void:
	if not actif:
		return
	var f := FileAccess.open(chemin, FileAccess.WRITE)
	if f == null:
		return
	var duree := (Time.get_ticks_msec() - _debut) / 1000.0
	f.store_line("COMPTE RENDU CHARNIER - %s" % Time.get_datetime_string_from_system(false, true))
	f.store_line("Durée de la partie : %d min %02d s" % [int(duree / 60.0), int(duree) % 60])
	for k: String in _infos:
		f.store_line("%s : %s" % [k, _infos[k]])
	f.store_line("")
	f.store_line("== RÉSUMÉ ==")
	f.store_line("Images : %d | temps moyen %.2f ms | pire %.1f ms | en retard %.2f %%"
		% [_n, _somme / maxf(1.0, _n), _pire, 100.0 * _retard / maxf(1.0, _n)])
	f.store_line("À-coups (image de plus de 25 ms) : %d | shaders préparés en plein jeu : %d | morts : %d"
		% [_acoups.size(), _shaders.size(), _morts])
	f.store_line("")
	f.store_line("== PAR LIEU (niveau / salle) ==")
	f.store_line("temps | images | moyenne ms | pire ms | retard % | GPU ms | lieu")
	for l: String in _ordre:
		var d: Dictionary = _lieux[l]
		var n := maxf(1.0, float(d["n"]))
		f.store_line("%5.0f s | %6d | %6.2f | %6.1f | %5.1f | %5.2f | %s"
			% [d["t"], d["n"], float(d["somme"]) / n, d["pire"], 100.0 * int(d["retard"]) / n, float(d["gpu"]) / n, l])
	f.store_line("")
	f.store_line("== À-COUPS ==")
	for a in _acoups:
		f.store_line(a)
	f.store_line("")
	f.store_line("== SHADERS PRÉPARÉS EN PLEIN JEU ==")
	for s in _shaders:
		f.store_line(s)
	f.store_line("")
	f.store_line("== ÉVÉNEMENTS ==")
	for e in _evts:
		f.store_line(e)
	f.close()
