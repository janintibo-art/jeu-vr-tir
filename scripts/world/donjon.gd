class_name Donjon
extends Node3D
## Le donjon : des salles et des couloirs reliés par des portes, d'après le
## plan écrit à la main (donjon_plan.gd), sur 3 niveaux.
##
## Le CPU prépare, le GPU reçoit au compte-gouttes :
##  - Seules la zone du joueur et celles dont il approche la porte existent.
##    Quand on s'approche d'une porte (LOAD_DIST), la salle derrière est
##    calculée puis construite ; la porte ne s'ouvre que quand elle est prête.
##    Une salle laissée derrière une porte fermée est détruite (UNLOAD_DIST).
##  - Le plan d'une salle est calculé dans un thread (WorkerThreadPool) :
##    sommets du sol, des murs et du plafond (déjà avec UV et tangentes),
##    boîtes de collision, piliers, objets, lampes, places des zombies,
##    tableaux MultiMesh prêts à copier.
##  - Le thread principal construit ensuite la salle en petites tâches
##    (Streamer.queue_build), dans le budget de temps de chaque image.
##  - Une salle entière = 1 maillage à 3 matériaux (3 appels de dessin),
##    + 1 MultiMesh par sorte d'objet.
##  - Les portes fermées cachent ce qui est derrière : rien à dessiner.
##  - Portails (v29) : une salle voisine n'est dessinée que si sa porte est
##    ouverte ET dans le champ de vision (voir _update_portals). Ses monstres
##    aussi. Ses lampes restent allumées tant que la porte est ouverte.
##  - Vitrine (v29) : au début de chaque niveau, derrière l'écran noir, tout ce
##    que le niveau dessinera est montré une fois à la carte graphique
##    (voir vitrine.gd) : plus d'à-coup la première fois qu'on voit un objet.

signal level_started(index: int)

const LOAD_DIST := 9.0       # à cette distance d'une porte, la salle derrière se prépare
const UNLOAD_DIST := 13.0    # au-delà (porte fermée), la salle derrière est détruite
const OPEN_DIST := 4.2       # la porte s'ouvre quand le joueur est à moins de 4,2 m
const ZOMBIE_DOOR := 1.8     # un zombie réveillé ouvre aussi la porte
const WAKE_DIST := 10.0
const TILE := 2.5            # une tuile de texture = 2,5 m
const WALL_T := 0.2          # épaisseur des boîtes de collision des murs
const LEVEL_SPACING := 400.0 # chaque niveau est construit loin du précédent
const EXIT_RADIUS := 1.4
const PORTAIL_ANGLE := 80.0  # une porte est « en vue » à moins de 80° du regard (large : casque + marge)
const PORTAIL_PRES := 2.5    # tout près d'une porte, la salle derrière est toujours dessinée

var player: Player
var environment: Environment
var level := 0

var _levels: Array = DonjonPlan.niveaux()
var _lv: Dictionary
var _origin := Vector3.ZERO
var _zones: Array = []       # voir _load_level
var _doors: Array = []
var _next_hop: Array = []    # [a][b] -> zone suivante sur le chemin de a vers b
var _loaded := {}            # indice de zone -> Node3D
var _serial := 0
var _cz := -1                # zone du joueur
var _lights: Array[OmniLight3D] = []
var _shadow_t := 0.0
var _time := 0.0
var _mats := {}
var _exit := {}
var _exit_node: Node3D
var _exit_mat: StandardMaterial3D
var _exit_light: OmniLight3D
var _exit_label: Label3D
var _exit_open := false
var _rail: Grand8 = null    # niveau du grand huit (voir grand8.gd)
var _busy := false           # changement de niveau en cours
var _waiting_start := false
var _locked_msg_t := 0.0
var _log_t := 0.0
var enigmes: Enigmes
var _zone_time := 0.0
var _boss: Boss
var _boss_state := {}       # phase et points de vie du boss, gardés entre deux chargements
var _check_t := 0.0
var _outside: Node3D         # dehors : forêt lointaine + soleil (un niveau "dehors" seulement)
var _env_default := {}       # réglages de l'ambiance des caves, remis en quittant le dehors
var portails := true         # false avec --sans_portails (pour comparer)
var journal := false         # --journal : position du joueur toutes les 5 s (comme en mode test)
var start_zone := ""         # --zone=X : salle de départ du premier niveau lancé (mode testeur)
var _vue := {}               # zone -> dessinée cette image ?
var _start_token := 0        # change à chaque lancement de niveau
var _preparing := false      # vitrine en cours
var _depart := Vector3.ZERO  # point de départ du niveau (ou de la zone choisie en mode testeur)

# Ressources partagées par toutes les salles.
static var _door_panel: BoxMesh
static var _door_post: BoxMesh
static var _door_beam: BoxMesh
static var _door_shape: BoxShape3D
static var _mat_door: StandardMaterial3D
static var _mat_red: StandardMaterial3D
static var _mat_green: StandardMaterial3D
static var _mesh_crate: BoxMesh
static var _mesh_coffin: BoxMesh
static var _mesh_chain: BoxMesh
static var _mesh_pillar: BoxMesh


func _ready() -> void:
	Kit.init()
	# Textures du dehors préparées dès le départ : sinon un à-coup d'une
	# demi-seconde en arrivant au niveau 4.
	Nature.init()
	Asile.init()
	Labo.init()
	_init_shared()
	enigmes = Enigmes.new()
	enigmes.name = "Enigmes"
	enigmes.donjon = self
	add_child(enigmes)
	Zombie.guide = self
	Zombie.on_killed = _on_zombie_killed
	portails = not OS.get_cmdline_user_args().has("--sans_portails")


func _exit_tree() -> void:
	if Zombie.guide == self:
		Zombie.guide = null
		Zombie.on_killed = Callable()


static func _init_shared() -> void:
	if _door_panel:
		return
	_mat_door = Kit.mat_pillar.duplicate() as StandardMaterial3D
	_mat_door.albedo_color = Color(0.35, 0.3, 0.27)
	_mat_door.metallic = 0.35
	_mat_door.uv1_world_triplanar = true
	var rust := Kit.photo("rouille", 1.0, Color(0.8, 0.75, 0.72))
	if rust:
		rust.uv1_triplanar = true
		rust.uv1_world_triplanar = true
		rust.uv1_scale = Vector3(0.6, 0.6, 0.6)
		rust.metallic = 0.4
		_mat_door = rust
	_door_panel = BoxMesh.new()
	_door_panel.size = Vector3(DonjonPlan.DOOR_W, DonjonPlan.DOOR_H, 0.14)
	_door_panel.material = _mat_door
	_door_post = BoxMesh.new()
	_door_post.size = Vector3(0.25, DonjonPlan.DOOR_H + 0.25, 0.4)
	_door_post.material = Kit.mat_metal
	_door_beam = BoxMesh.new()
	_door_beam.size = Vector3(DonjonPlan.DOOR_W + 0.5, 0.25, 0.4)
	_door_beam.material = Kit.mat_metal
	_door_shape = BoxShape3D.new()
	_door_shape.size = _door_panel.size
	_mat_red = StandardMaterial3D.new()
	_mat_red.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat_red.albedo_color = Color(1.0, 0.08, 0.04)
	_mat_green = StandardMaterial3D.new()
	_mat_green.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat_green.albedo_color = Color(0.2, 1.0, 0.3)

	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.16, 0.1, 0.07)
	wood.albedo_texture = Kit.mat_skin.albedo_texture
	wood.roughness = 0.85
	var wood_ph := Kit.photo("bois", 1.0, Color(0.6, 0.5, 0.42))
	if wood_ph:
		wood_ph.uv1_triplanar = true
		wood = wood_ph
	_mesh_crate = BoxMesh.new()
	_mesh_crate.size = Vector3(1.0, 1.0, 1.0)
	_mesh_crate.material = wood
	_mesh_coffin = BoxMesh.new()
	_mesh_coffin.size = Vector3(0.8, 0.6, 2.1)
	_mesh_coffin.material = _mat_door
	_mesh_chain = BoxMesh.new()
	_mesh_chain.size = Vector3(0.05, 1.0, 0.05)
	_mesh_chain.material = Kit.mat_metal
	_mesh_pillar = BoxMesh.new()
	_mesh_pillar.size = Vector3(0.6, 1.0, 0.6)


# =====================================================================
#  Niveaux
# =====================================================================

## Lance un niveau (0, 1 ou 2). Le joueur reste figé jusqu'à ce que la
## première salle soit construite.
## zone >= 0 (mode testeur) : on commence au milieu de cette zone.
func start_level(index: int, zone: int = -1) -> void:
	_unload_all()
	_boss_state = {}
	_start_token += 1
	_preparing = false
	# Écran noir jusqu'à ce que la première salle et la vitrine soient prêtes.
	player.fade(1.0, 0.0)
	level = clampi(index, 0, _levels.size() - 1)
	_lv = _levels[level]
	Sauvegarde.niveau_commence(level)
	if not player.died.is_connected(_on_player_died):
		player.died.connect(_on_player_died)
	player.revive()
	_origin = Vector3(LEVEL_SPACING * level, 0, 0)
	if _lv.get("rail", false):
		_start_rail()
		_preparer_rail()
		return
	_load_level()
	_setup_level_materials()
	for m: Material in _mats.values():
		if m is BaseMaterial3D:
			(m as BaseMaterial3D).texture_filter = Qualite.texture_filter()
	Zombie.run_chance = float(_lv.get("coureurs", 0.15))
	_setup_sky()
	# Départ : celui du plan, ou (mode testeur) une salle choisie dans le
	# menu (zone) ou par --zone=X (start_zone, premier niveau lancé seulement).
	_depart = _lv["depart"]
	var look := 0.0
	var which := start_zone
	if zone >= 0 and zone < _zones.size():
		which = String(_zones[zone]["id"])
	if which != "":
		start_zone = ""
		var r := _zone_start(which)
		if not r.is_empty():
			_depart = r[0]
			look = r[1]
	var start: Vector3 = _origin + _depart
	player.frozen = true
	player.velocity = Vector3.ZERO
	player.global_position = start + Vector3(0, 0.05, 0)
	player.rotation = Vector3(0, look, 0)
	_cz = zone_index_at(player.global_position)
	_waiting_start = true
	_exit_open = false
	print("[Donjon] %s : %d zones, %d portes." % [_lv["nom"], _zones.size(), _doors.size()])


## Mode testeur : point de départ dans la salle "which" (lettre du plan ou
## début du nom). On se place 1,2 m à l'intérieur de sa première porte (un
## passage toujours libre), tourné vers le milieu de la salle.
## Renvoie [position locale, angle] ou [] si la salle n'existe pas.
func _zone_start(which: String) -> Array:
	var w := which.strip_edges().to_lower()
	for zn: Dictionary in _zones:
		if String(zn["id"]).to_lower() != w and not String(zn["nom"]).to_lower().begins_with(w):
			continue
		var center := Vector3((zn["x0"] + zn["x1"]) * 0.5, 0, (zn["z0"] + zn["z1"]) * 0.5)
		var p := center
		var doors: Array = zn["doors"]
		if not doors.is_empty():
			var dp: Vector3 = _doors[doors[0]]["pos"]
			p = dp + (center - dp).normalized() * 1.2
		var to := center - p
		var look := atan2(-to.x, -to.z) if to.length() > 0.1 else 0.0
		print("[Donjon] Mode testeur : départ dans « %s »." % zn["nom"])
		return [p, look]
	push_warning("[Donjon] Salle « %s » introuvable dans %s : départ normal." % [which, _lv["nom"]])
	return []


## Lit le plan du niveau : zones, portes, et pour chaque paire de zones,
## la prochaine zone sur le chemin (pour guider zombies et mode test).
func _load_level() -> void:
	_zones.clear()
	_doors.clear()
	var ids := {}
	var zdefs: Dictionary = _lv["zones"]
	for id: String in zdefs:
		var d: Dictionary = zdefs[id]
		var r: Array = d["r"]
		ids[id] = _zones.size()
		_zones.append({
			"id": id, "nom": d["nom"],
			"x0": float(r[0]), "z0": float(r[1]), "x1": float(r[2]), "z1": float(r[3]),
			"h": float(d["h"]), "style": d["style"], "deco": d["deco"],
			"vivants": int(d["zombies"]), "max": int(d["zombies"]),
			"doors": [], "monstres": d.get("monstres", {}), "boss": d.get("boss", []),
			"lumiere": d.get("lumiere", _lv.get("lumiere", Color(1.0, 0.8, 0.55))),
		})
	for p: Array in _lv["portes"]:
		var a: int = ids[p[0]]
		var b: int = ids[p[1]]
		var pos := Vector3(float(p[2]), 0, float(p[3]))
		var door := {"a": a, "b": b, "pos": pos, "open": 0.0, "node": null,
			"vider": [], "verrous": [], "indice": "", "lamp": null}
		if p.size() > 4:
			# Soit une liste de zones à vider, soit {"vider", "verrous", "indice"}.
			var opt: Variant = p[4]
			var vider: Array = opt if opt is Array else (opt as Dictionary).get("vider", [])
			for zid: String in vider:
				(door["vider"] as Array).append(ids[zid])
			if opt is Dictionary:
				door["verrous"] = (opt as Dictionary).get("verrous", [])
				door["indice"] = (opt as Dictionary).get("indice", "")
		# Le mur de la porte : le long de x (porte qui regarde vers z) ou le long de z.
		var za: Dictionary = _zones[a]
		door["along_x"] = absf(pos.z - za["z0"]) < 0.01 or absf(pos.z - za["z1"]) < 0.01
		if not _on_edge(za, pos) or not _on_edge(_zones[b], pos):
			push_error("[Donjon] Porte %s-%s pas sur le bord commun !" % [p[0], p[1]])
		(za["doors"] as Array).append(_doors.size())
		(_zones[b]["doors"] as Array).append(_doors.size())
		_doors.append(door)
	var ex: Dictionary = _lv["sortie"]
	_exit = {"zone": ids[ex["zone"]], "pos": Vector3(float(ex["x"]), 0, float(ex["z"])), "vider": []}
	for zid: String in ex["vider"]:
		(_exit["vider"] as Array).append(ids[zid])
	_compute_paths()
	enigmes.setup(_lv.get("enigmes", []), ids)


static func _on_edge(z: Dictionary, p: Vector3) -> bool:
	var e := 0.01
	var in_x: bool = p.x >= z["x0"] - e and p.x <= z["x1"] + e
	var in_z: bool = p.z >= z["z0"] - e and p.z <= z["z1"] + e
	var on_x: bool = absf(p.x - z["x0"]) < e or absf(p.x - z["x1"]) < e
	var on_z: bool = absf(p.z - z["z0"]) < e or absf(p.z - z["z1"]) < e
	return (on_x and in_z) or (on_z and in_x)


## Plus courts chemins entre zones (parcours en largeur depuis chaque zone).
## Une dizaine de zones : calcul instantané, fait une fois par niveau.
func _compute_paths() -> void:
	var n := _zones.size()
	_next_hop = []
	for target in n:
		var row: Array[int] = []
		row.resize(n)
		row.fill(-1)
		# Parcours depuis la cible : row[z] = voisin de z qui rapproche de la cible.
		var seen := {target: true}
		var queue: Array[int] = [target]
		while not queue.is_empty():
			var cur: int = queue.pop_front()
			for di: int in _zones[cur]["doors"]:
				var nb := _other(di, cur)
				if not seen.has(nb):
					seen[nb] = true
					row[nb] = cur
					queue.append(nb)
		_next_hop.append(row)


func _other(door_i: int, zone_i: int) -> int:
	var d: Dictionary = _doors[door_i]
	return d["b"] if d["a"] == zone_i else d["a"]


func _door_between(a: int, b: int) -> int:
	for di: int in _zones[a]["doors"]:
		if _other(di, a) == b:
			return di
	return -1


## Matériaux du niveau : mêmes textures (donc mêmes shaders, rien à
## recompiler), teinte différente. UV calculés en mètres dans le maillage.
func _setup_level_materials() -> void:
	var tint: Color = _lv.get("teinte", Color.WHITE)
	_mats.clear()
	for key: String in ["sol", "mur", "plafond"]:
		var src: StandardMaterial3D = {"sol": Kit.mat_floor, "mur": Kit.mat_wall, "plafond": Kit.mat_ceiling}[key]
		var m := src.duplicate() as StandardMaterial3D
		m.uv1_scale = Vector3.ONE
		m.albedo_color = src.albedo_color * tint
		_mats[key] = m
	var p := Kit.mat_pillar.duplicate() as StandardMaterial3D
	p.uv1_world_triplanar = true
	p.albedo_color = Kit.mat_pillar.albedo_color * tint
	_mats["pilier"] = p
	if _lv.get("dehors", false):
		# Dehors : sol d'herbe, murs en vieille pierre moussue.
		Nature.init()
		_mats["sol"] = Nature.mat_grass_floor
		var stone := Kit.mat_ceiling.duplicate() as StandardMaterial3D
		stone.uv1_scale = Vector3.ONE
		stone.albedo_color = Color(0.4, 0.42, 0.37) * tint
		var ph := Kit.photo("pierre", 1.0, Color(0.75, 0.78, 0.72) * tint)
		if ph:
			stone = ph
		_mats["mur"] = stone
		var col := stone.duplicate() as StandardMaterial3D
		col.uv1_triplanar = true
		col.uv1_world_triplanar = true
		col.uv1_scale = Vector3(0.4, 0.4, 0.4)
		_mats["pilier"] = col
	if _lv.get("asile", false):
		# L'asile : faïence sale, damier, plâtre taché, néons froids.
		Asile.init()
		_mats["mur"] = Asile.mat_wall
		_mats["sol"] = Asile.mat_floor
		_mats["plafond"] = Asile.mat_ceiling
		_mats["pilier"] = Asile.mat_pillar
		_mats["lampe"] = Asile.mat_neon
	if _lv.get("labo", false):
		# Le laboratoire : béton froid, dalles techniques, piliers d'acier.
		Labo.init()
		_mats["mur"] = Labo.mat_wall
		_mats["sol"] = Labo.mat_floor
		_mats["plafond"] = Labo.mat_ceiling
		_mats["pilier"] = Labo.mat_pillar
		_mats["lampe"] = Asile.mat_neon


## L'ambiance du niveau : noir des caves, ou ciel brumeux du dehors avec un
## soleil pâle et une forêt tout autour (dessinée une fois pour tout le niveau).
func _setup_sky() -> void:
	if _outside:
		_outside.queue_free()
		_outside = null
	if environment == null:
		return
	if _env_default.is_empty():
		_env_default = {
			"bg": environment.background_color, "fog": environment.fog_light_color,
			"density": environment.fog_density, "ambient": environment.ambient_light_energy,
		}
	environment.ambient_light_color = _lv.get("ambiance", Color(0.35, 0.22, 0.2))
	if not _lv.get("dehors", false):
		environment.background_color = _env_default["bg"]
		environment.fog_light_color = _env_default["fog"]
		environment.fog_density = _env_default["density"]
		environment.ambient_light_energy = _env_default["ambient"]
		environment.volumetric_fog_density = 0.025
		return
	var sky: Color = _lv.get("ciel", Color(0.3, 0.34, 0.36))
	environment.background_color = sky
	environment.fog_light_color = sky
	environment.fog_density = float(_lv.get("brume", 0.035))
	environment.ambient_light_energy = 0.45
	# Dehors, la brume est déjà là : le brouillard volumétrique (PC) reste léger.
	environment.volumetric_fog_density = 0.006
	_outside = Node3D.new()
	_outside.name = "Dehors"
	add_child(_outside)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-32, 35, 0)
	sun.light_color = Color(0.85, 0.88, 0.95)
	sun.light_energy = 0.85
	# Ombres du soleil : sur PC, et sur Quest en qualité haute (une seule
	# carte d'ombre, sur 18 m autour du joueur : assez pour les arbres proches).
	sun.shadow_enabled = Qualite.pc_plus or not Perf.is_quest or Qualite.niveau >= 2
	if Perf.is_quest:
		sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
		sun.directional_shadow_max_distance = 18.0
	else:
		sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
		sun.directional_shadow_max_distance = 30.0
	_outside.add_child(sun)
	_build_forest()


## Les grands arbres autour des ruines : on les voit par-dessus les murs,
## à moitié noyés dans la brume. 2 MultiMesh pour toute la forêt.
func _build_forest() -> void:
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for zn: Dictionary in _zones:
		lo = Vector2(minf(lo.x, zn["x0"]), minf(lo.y, zn["z0"]))
		hi = Vector2(maxf(hi.x, zn["x1"]), maxf(hi.y, zn["z1"]))
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242 + level
	var trunks: Array[Transform3D] = []
	var crowns: Array[Transform3D] = []
	var margin := 26.0
	var tries := 0
	while trunks.size() < 150 and tries < 2000:
		tries += 1
		var p := Vector3(rng.randf_range(lo.x - margin, hi.x + margin), 0, rng.randf_range(lo.y - margin, hi.y + margin))
		var clear := true
		for zn: Dictionary in _zones:
			if p.x > zn["x0"] - 4.5 and p.x < zn["x1"] + 4.5 and p.z > zn["z0"] - 4.5 and p.z < zn["z1"] + 4.5:
				clear = false
				break
		if not clear:
			continue
		var ht := rng.randf_range(7.0, 13.0)
		var k := rng.randf_range(1.8, 3.0)
		trunks.append(Transform3D(Basis.from_scale(Vector3(k, ht, k)), p + Vector3(0, ht * 0.5 - 1.0, 0)))
		for c in 3:
			var r := rng.randf_range(2.4, 4.2)
			var cp := p + Vector3(rng.randf_range(-1.5, 1.5), ht - 1.0 + rng.randf_range(-1.0, 1.2), rng.randf_range(-1.5, 1.5))
			crowns.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(r, r * 0.8, r)), cp))
	for pair: Array in [[Nature.mesh_trunk, trunks], [Nature.mesh_crown, crowns]]:
		var list: Array[Transform3D] = []
		list.assign(pair[1])
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = pair[0]
		mm.instance_count = list.size()
		mm.buffer = DonjonBuilder._pack(list)
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.position = _origin
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_outside.add_child(mmi)


# =====================================================================
#  Où est-on ? (utilisé par le joueur, les zombies et le mode test)
# =====================================================================

func zone_index_at(world: Vector3) -> int:
	var x := world.x - _origin.x
	var z := world.z - _origin.z
	for i in _zones.size():
		var zn: Dictionary = _zones[i]
		if x >= zn["x0"] and x < zn["x1"] and z >= zn["z0"] and z < zn["z1"]:
			return i
	return -1


func zone_name_at(world: Vector3) -> String:
	var i := zone_index_at(world)
	return _zones[i]["nom"] if i >= 0 else "?"


## Un zombie en "a" peut-il repérer le joueur en "b" ?
## Même zone, ou zone voisine avec la porte ouverte.
func can_see(a: Vector3, b: Vector3, max_dist: float = WAKE_DIST) -> bool:
	if a.distance_squared_to(b) > max_dist * max_dist:
		return false
	var za := zone_index_at(a)
	var zb := zone_index_at(b)
	if za < 0 or zb < 0:
		return false
	if za == zb:
		return true
	var di := _door_between(za, zb)
	return di >= 0 and float(_doors[di]["open"]) > 0.6


## Point vers lequel marcher pour aller de "a" à "b" en passant par les portes.
func waypoint(a: Vector3, b: Vector3) -> Vector3:
	var za := zone_index_at(a)
	var zb := zone_index_at(b)
	if za < 0 or zb < 0 or za == zb:
		return b
	var nz: int = _next_hop[zb][za]
	if nz < 0:
		return b
	var di := _door_between(za, nz)
	if di < 0:
		return b
	var dp: Vector3 = _origin + (_doors[di]["pos"] as Vector3)
	dp.y = a.y
	var into := _into(di, nz)
	var off := a - dp
	var depth := off.dot(into)                 # < 0 : encore de notre côté
	var lateral := (off - into * depth).length()
	if depth < -0.3 and lateral > 0.45:
		return dp - into * 1.0                 # d'abord se placer face à la porte
	return dp + into * 1.6                     # puis la traverser


## Direction qui entre dans la zone "zi" à travers la porte "di".
func _into(di: int, zi: int) -> Vector3:
	var d: Dictionary = _doors[di]
	var zn: Dictionary = _zones[zi]
	var p: Vector3 = d["pos"]
	var c := Vector3((zn["x0"] + zn["x1"]) * 0.5, 0, (zn["z0"] + zn["z1"]) * 0.5)
	if d["along_x"]:
		return Vector3(0, 0, signf(c.z - p.z))
	return Vector3(signf(c.x - p.x), 0, 0)


## Pour le mode test : où le joueur doit aller (vers la sortie du niveau).
## D'abord les énigmes qui bloquent une porte du chemin, puis la sortie.
func bench_goal(from: Vector3) -> Vector3:
	if _rail:
		return from
	# But : la sortie. Si une porte fermée par une énigme barre le chemin, le
	# but devient l'énigme (levier, clé...) ; et si le chemin vers cette
	# énigme est lui-même barré, on remonte encore (jusqu'à 4 fois).
	var target := _origin + (_exit["pos"] as Vector3)
	var delta := get_physics_process_delta_time()
	# Salle à vider avant de passer : on va chercher les monstres qui restent
	# (un faux cadavre couché derrière une cuve ne viendra pas tout seul).
	var cz := zone_index_at(from)
	var ez: int = _exit["zone"]
	if cz >= 0 and int(_zones[cz]["vivants"]) > 0:
		var blocked := cz == ez and not (_exit["vider"] as Array).is_empty()
		if cz != ez and _next_hop[ez][cz] >= 0:
			var di := _door_between(cz, _next_hop[ez][cz])
			blocked = di >= 0 and _door_needs_kill(_doors[di]) and not _door_needs_puzzle(_doors[di])
		if blocked:
			var best: Zombie = null
			for zb in Zombie.active:
				if zone_index_at(zb.global_position) == cz and (best == null
						or zb.global_position.distance_squared_to(from) < best.global_position.distance_squared_to(from)):
					best = zb
			if best and best.global_position.distance_to(from) > 2.0:
				return best.global_position
	for depth in 4:
		var tz := zone_index_at(target)
		var path: Array = []
		var z := zone_index_at(from)
		var guard := 0
		while z >= 0 and tz >= 0 and z != tz and guard < 64:
			guard += 1
			var nz: int = _next_hop[tz][z]
			if nz < 0:
				break
			path.append(_door_between(z, nz))
			z = nz
		var step := enigmes.bench_step(from, path, delta if depth == 0 else 0.0)
		if not step.has("goal"):
			break
		target = step["goal"]
	return waypoint(from, target)


# =====================================================================
#  Chaque image : quelles salles garder, portes, sortie
# =====================================================================

func _process(delta: float) -> void:
	_flicker(delta)
	if _rail:
		return
	_shadow_t -= delta
	if _shadow_t <= 0.0:
		_shadow_t = 0.3
		_update_lamp_shadows()
	if player == null or _lv.is_empty():
		return
	var pz := zone_index_at(player.global_position)
	if pz >= 0 and pz != _cz:
		_cz = pz
		_zone_time = 0.0
		Rapport.lieu(String(_lv["nom"]), String(_zones[pz]["nom"]))
		_on_enter_zone(pz)
	if _cz < 0:
		return
	_stream_zones()
	_update_doors(delta)
	_update_exit(delta)
	_zone_time += delta
	_check_t -= delta
	if _check_t <= 0.0:
		_check_t = 1.0
		_check_zone_monsters()
	if portails:
		_update_portals()
	if _waiting_start and _is_built(_cz) and not _busy and not _preparing:
		_preparer_niveau()
	if player.bench or journal:
		_log_t -= delta
		if _log_t <= 0.0:
			_log_t = 5.0
			var lp := player.global_position - _origin
			var drawn := 0
			for zi: int in _loaded:
				if (_loaded[zi] as Node3D).visible:
					drawn += 1
			print("[Donjon] %.0f s | joueur dans « %s » (%.1f, %.1f) | zones chargées %d, dessinées %d | zombies %d | PV %d"
				% [Time.get_ticks_msec() / 1000.0, _zones[_cz]["nom"], lp.x, lp.z, _loaded.size(), drawn, Zombie.active.size(), player.hp])


func _on_enter_zone(zi: int) -> void:
	# Une zone à nettoyer (porte ou sortie verrouillée) : tous ses zombies se réveillent.
	if _must_clear(zi):
		for z in Zombie.active:
			if z.get_meta("zone", -1) == zi and not z._fake:
				z.wake()


## Une fois par seconde, pour la zone du joueur :
## - un zombie de cette zone parti ailleurs (et rangé quand cette autre zone a
##   été détruite) revient à sa place ;
## - dans une zone à nettoyer, tout le monde est réveillé.
func _check_zone_monsters() -> void:
	if not _is_built(_cz) or _busy:
		return
	var root: Node3D = _loaded[_cz]
	var missing := int(_zones[_cz]["vivants"])
	for z in Zombie.active:
		if z.get_meta("zone", -1) == _cz and z.get_meta("level", -1) == level:
			missing -= 1
	if missing > 0 and root.has_meta("spawns"):
		var spots: Array[Vector3] = root.get_meta("spawns")
		for i in spots.size():
			if missing <= 0:
				break
			var wp := _origin + spots[i]
			if wp.distance_to(player.global_position) > 6.0:
				_spawn_one(_cz, wp, _kind_for(_cz, i))
				missing -= 1
	if _must_clear(_cz):
		for z in Zombie.active:
			if z.get_meta("zone", -1) != _cz:
				continue
			# Les faux cadavres attendent qu'on s'approche (ou qu'on traîne).
			if z._fake and z.global_position.distance_to(player.global_position) > 7.0 and _zone_time < 12.0:
				continue
			z.wake()


func _spawn_one(zi: int, pos: Vector3, kind: String) -> void:
	var z := Pool.take(&"zombie") as Zombie
	z.global_position = pos
	z.rotation.y = randf() * TAU
	z.set_meta("zone", zi)
	z.set_meta("level", level)
	z.set_kind(kind)


## La sorte de monstre de la place n° i d'une zone : tirée au hasard selon
## les proportions du niveau (ou de la zone), mais toujours la même.
func _kind_for(zi: int, i: int) -> String:
	var mix: Dictionary = _zones[zi].get("monstres", {})
	if mix.is_empty():
		mix = _lv.get("monstres", {"zombie": 1.0})
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("%d/%d/%d" % [level, zi, i])
	var total := 0.0
	for k: String in mix:
		total += float(mix[k])
	var r := rng.randf() * total
	for k: String in mix:
		r -= float(mix[k])
		if r <= 0.0:
			return k
	return "zombie"


func _must_clear(zi: int) -> bool:
	if (_exit["vider"] as Array).has(zi):
		return true
	for d: Dictionary in _doors:
		if (d["vider"] as Array).has(zi):
			return true
	return false


func _stream_zones() -> void:
	var p := player.global_position
	# 1. Ce qu'il faut : la zone du joueur + celles dont il approche la porte.
	if not _loaded.has(_cz):
		_request_zone(_cz, 100)
	for di: int in _zones[_cz]["doors"]:
		var nb := _other(di, _cz)
		if _loaded.has(nb):
			continue
		if _door_dist(di, p) < LOAD_DIST:
			_request_zone(nb, 80)
	# 2. Ce qu'on peut détruire : derrière une porte fermée et loin, ou plus voisine.
	for zi: int in _loaded.keys():
		if zi == _cz:
			continue
		var di := _door_between(_cz, zi)
		if di < 0:
			if not _zone_has_open_door(zi):
				_unload_zone(zi)
		elif float(_doors[di]["open"]) <= 0.0 and _door_dist(di, p) > UNLOAD_DIST:
			_unload_zone(zi)


func _zone_has_open_door(zi: int) -> bool:
	for di: int in _zones[zi]["doors"]:
		if float(_doors[di]["open"]) > 0.0:
			return true
	return false


func _door_dist(di: int, p: Vector3) -> float:
	var dp: Vector3 = _origin + (_doors[di]["pos"] as Vector3)
	return Vector2(p.x - dp.x, p.z - dp.z).length()


func _is_built(zi: int) -> bool:
	var root: Node3D = _loaded.get(zi)
	return root != null and root.get_meta("built", false)


func _door_locked(d: Dictionary) -> bool:
	return _door_needs_kill(d) or _door_needs_puzzle(d)


func _door_needs_kill(d: Dictionary) -> bool:
	for zi: int in d["vider"]:
		if int(_zones[zi]["vivants"]) > 0:
			return true
	return false


func _door_needs_puzzle(d: Dictionary) -> bool:
	for v: String in d["verrous"]:
		if not enigmes.verrou_ok(v):
			return true
	return false


func _update_doors(delta: float) -> void:
	var p := player.global_position
	for di in _doors.size():
		var d: Dictionary = _doors[di]
		var node: Node3D = d["node"]
		if node == null:
			continue
		var locked := _door_locked(d)
		var want := false
		if not locked and _is_built(d["a"]) and _is_built(d["b"]):
			var dp: Vector3 = _origin + (d["pos"] as Vector3)
			want = _door_dist(di, p) < OPEN_DIST
			if not want:
				for z in Zombie.active:
					if z.awake and Vector2(z.global_position.x - dp.x, z.global_position.z - dp.z).length() < ZOMBIE_DOOR:
						want = true
						break
		var o: float = d["open"]
		var target := 1.0 if want else 0.0
		if o != target:
			var before := o
			# Monte vite (0,5 s) pour être en haut avant que le joueur passe dessous.
			o = move_toward(o, target, delta / (0.5 if want else 0.9))
			d["open"] = o
			var panel: Node3D = node.get_meta("panel")
			panel.position.y = DonjonPlan.DOOR_H * 0.5 + o * (DonjonPlan.DOOR_H - 0.15)
			if before == 0.0 or o == 0.0:
				Sons.play(&"ricochet", _origin + (d["pos"] as Vector3) + Vector3(0, 2.4, 0), -14.0, 0.3)
		# Voyant : rouge = verrouillée, vert = libre.
		var lamp: MeshInstance3D = node.get_meta("lamp")
		lamp.material_override = _mat_red if locked else _mat_green
		if locked and _door_dist(di, p) < 2.5 and _locked_msg_t <= 0.0:
			_locked_msg_t = 5.0
			if _door_needs_puzzle(d):
				var hint: String = d["indice"]
				player.message(hint if hint != "" else "La porte est verrouillée.", 4.0)
			else:
				player.message("La porte est scellée.\nTuez tous les monstres de la salle.", 3.0)
	_locked_msg_t -= delta


func _update_exit(delta: float) -> void:
	if _exit_node == null or not is_instance_valid(_exit_node):
		return
	var open := not _boss_alive()
	for zi: int in _exit["vider"]:
		if int(_zones[zi]["vivants"]) > 0:
			open = false
	if open != _exit_open:
		_exit_open = open
		_exit_mat.albedo_color = Color(0.3, 1.0, 0.45) if open else Color(1.0, 0.1, 0.05)
		_exit_light.light_color = _exit_mat.albedo_color
		_exit_label.text = "SORTIE" if open else "SORTIE SCELLÉE"
		if open:
			player.message("La sortie est ouverte !", 3.0)
	_exit_label.modulate.a = 0.6 + 0.4 * sin(_time * 3.0)
	var ep: Vector3 = _origin + (_exit["pos"] as Vector3)
	var dist := Vector2(player.global_position.x - ep.x, player.global_position.z - ep.z).length()
	if dist < EXIT_RADIUS and not _busy:
		if open:
			_next_level()
		elif _locked_msg_t <= 0.0:
			_locked_msg_t = 5.0
			player.message("Sortie scellée : tuez tous les monstres.", 3.0)


func _boss_alive() -> bool:
	for zn: Dictionary in _zones:
		if not (zn["boss"] as Array).is_empty():
			return not _boss_state.get("mort", false)
	return false


## Noms des niveaux (pour le menu).
## Noms des zones d'un niveau, dans l'ordre (mode testeur). Vide : grand huit.
func zone_names(index: int) -> Array:
	var out := []
	var lv: Dictionary = _levels[index]
	if lv.get("rail", false):
		return out
	for id: String in lv["zones"]:
		out.append(String(lv["zones"][id]["nom"]))
	return out


func level_names() -> Array:
	var out := []
	for lv: Dictionary in _levels:
		out.append(String(lv["nom"]))
	return out


## Le joueur est mort : fondu au noir, puis on recommence le niveau.
func _on_player_died() -> void:
	if _busy:
		return
	_busy = true
	player.frozen = true
	Sauvegarde.morts += 1
	print("[Donjon] Le joueur est mort, on recommence %s." % _lv.get("nom", ""))
	player.message("Tu es mort...", 3.5)
	await player.fade(1.0, 1.5)
	await get_tree().create_timer(2.0).timeout
	if _rail:
		_rail.garder_reprise()         # mort face à la Bête : on repart juste avant elle
	start_level(level)
	_busy = false
	player.message("On recommence...", 2.0)


func _next_level() -> void:
	_busy = true
	player.frozen = true
	await player.fade(1.0, 0.8)
	var last := level >= _levels.size() - 1
	var fin: String = _lv.get("fin", "")
	if fin != "":
		print("[Donjon] %s" % fin.replace("\n", " "))
		player.message(fin, 5.0)
		await get_tree().create_timer(5.0).timeout
	if last:
		print("[Donjon] Fin du donjon : retour au début.")
	start_level(0 if last else level + 1)
	_busy = false


# =====================================================================
#  Chargement d'une zone : calcul dans un thread, construction étalée
# =====================================================================

func _request_zone(zi: int, prio: int) -> void:
	var root := Node3D.new()
	root.name = "Zone_%s" % _zones[zi]["id"]
	root.position = _origin
	_serial += 1
	root.set_meta("serial", _serial)
	add_child(root)
	_loaded[zi] = root
	# Tout ce dont le thread a besoin, copié : il ne touche jamais à la scène.
	var zn: Dictionary = _zones[zi]
	var inp := {
		"x0": zn["x0"], "z0": zn["z0"], "x1": zn["x1"], "z1": zn["z1"], "h": zn["h"],
		"style": zn["style"], "deco": zn["deco"], "max": zn["max"],
		"seed": hash(str(level) + zn["id"]),
		"pannes": float(_lv.get("pannes", 0.35)),
		"doors": [], "keep": [],
	}
	for di: int in zn["doors"]:
		var d: Dictionary = _doors[di]
		(inp["doors"] as Array).append({"pos": d["pos"], "along_x": d["along_x"]})
		(inp["keep"] as Array).append(d["pos"])
	if _exit["zone"] == zi:
		(inp["keep"] as Array).append(_exit["pos"])
		inp["exit"] = _exit["pos"]
	if zi == zone_index_at(_origin + _depart):
		(inp["keep"] as Array).append(_depart)
	(inp["keep"] as Array).append_array(enigmes.keep_points(zi))
	var data := {}
	Streamer.run_in_thread(DonjonBuilder.plan.bind(inp, data), _on_planned.bind(zi, _serial, data, prio))


func _root_for(zi: int, serial: int) -> Node3D:
	var root: Node3D = _loaded.get(zi)
	if root == null or root.get_meta("serial") != serial:
		return null
	return root


func _on_planned(zi: int, serial: int, data: Dictionary, prio: int) -> void:
	if _root_for(zi, serial) == null:
		return
	Streamer.queue_build(_build_shell.bind(zi, serial, data), prio + 6)
	Streamer.queue_build(_build_collisions.bind(zi, serial, data), prio + 6)
	Streamer.queue_build(_build_doors.bind(zi, serial), prio + 5)
	Streamer.queue_build(_build_objects.bind(zi, serial, data), prio + 4)
	Streamer.queue_build(_build_lamps.bind(zi, serial, data), prio + 3)
	if data.has("exit"):
		Streamer.queue_build(_build_exit.bind(zi, serial, data), prio + 3)
	Streamer.queue_build(_build_scatter.bind(zi, serial, Kit.mesh_debris, data["debris"], data["debris_count"], 35.0), prio + 1)
	Streamer.queue_build(_build_scatter.bind(zi, serial, Kit.mesh_stain, data["stains"], data["stains_count"], 25.0), prio + 1)
	if data.get("ruines", false):
		Streamer.queue_build(_build_nature.bind(zi, serial, data), prio + 2)
	Streamer.queue_build(_build_enigmes.bind(zi, serial), prio + 2)
	Streamer.queue_build(_mark_built.bind(zi, serial), prio)
	# Les zombies en dernier : la réserve a eu le temps de se remplir.
	Streamer.queue_build(_spawn_enemies.bind(zi, serial, data), prio - 200)


## Sol, murs et plafond : un seul maillage, 3 surfaces (3 appels de dessin).
func _build_shell(zi: int, serial: int, data: Dictionary) -> void:
	var root := _root_for(zi, serial)
	if root == null:
		return
	var mesh := ArrayMesh.new()
	for key: String in ["sol", "mur", "plafond"]:
		var arr: Array = data["surf_" + key]
		if arr.is_empty():
			continue
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		mesh.surface_set_material(mesh.get_surface_count() - 1, _mats[key])
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	root.add_child(mi)


func _build_collisions(zi: int, serial: int, data: Dictionary) -> void:
	var root := _root_for(zi, serial)
	if root == null:
		return
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	root.add_child(body)
	for box: Array in data["boxes"]:
		var shape := BoxShape3D.new()
		shape.size = box[1]
		var cs := CollisionShape3D.new()
		cs.shape = shape
		cs.position = box[0]
		body.add_child(cs)


func _build_doors(zi: int, serial: int) -> void:
	if _root_for(zi, serial) == null:
		return
	for di: int in _zones[zi]["doors"]:
		if _doors[di]["node"] == null:
			_doors[di]["node"] = _make_door(di)


## Une porte : cadre en métal, battant en pierre qui monte dans le plafond,
## et un petit voyant (rouge = scellée, vert = libre).
func _make_door(di: int) -> Node3D:
	var d: Dictionary = _doors[di]
	var node := Node3D.new()
	node.name = "Porte_%d" % di
	node.position = _origin + (d["pos"] as Vector3)
	if not d["along_x"]:
		node.rotation.y = PI * 0.5
	add_child(node)
	var hw := DonjonPlan.DOOR_W * 0.5
	for x: float in [-hw - 0.125, hw + 0.125]:
		var post := MeshInstance3D.new()
		post.mesh = _door_post
		post.position = Vector3(x, (DonjonPlan.DOOR_H + 0.25) * 0.5, 0)
		node.add_child(post)
	enigmes.decorate_door(node, d["verrous"])
	var beam := MeshInstance3D.new()
	beam.mesh = _door_beam
	beam.position = Vector3(0, DonjonPlan.DOOR_H + 0.125, 0)
	node.add_child(beam)
	var lamp := MeshInstance3D.new()
	var lm := BoxMesh.new()
	lm.size = Vector3(0.12, 0.08, 0.45)
	lamp.mesh = lm
	lamp.position = Vector3(0, DonjonPlan.DOOR_H + 0.3, 0)
	node.add_child(lamp)
	node.set_meta("lamp", lamp)
	# Le battant bouge : AnimatableBody3D pousse correctement ce qu'il touche.
	var panel := AnimatableBody3D.new()
	panel.collision_layer = 1
	panel.collision_mask = 0
	panel.sync_to_physics = false
	panel.position = Vector3(0, DonjonPlan.DOOR_H * 0.5 + float(d["open"]) * (DonjonPlan.DOOR_H - 0.15), 0)
	var pm := MeshInstance3D.new()
	pm.mesh = _door_panel
	panel.add_child(pm)
	var cs := CollisionShape3D.new()
	cs.shape = _door_shape
	panel.add_child(cs)
	node.add_child(panel)
	node.set_meta("panel", panel)
	return node


func _build_objects(zi: int, serial: int, data: Dictionary) -> void:
	var root := _root_for(zi, serial)
	if root == null:
		return
	var pillar: Mesh = Nature.mesh_column if data.get("ruines", false) else _mesh_pillar
	_multimesh(root, pillar, data["pillars"], data["pillars_count"], 45.0, _mats["pilier"])
	var deco_mesh := _deco_mesh(String(data["deco_kind"]))
	if deco_mesh:
		var stone_deco: bool = ["blocs", "tombes", "maisons"].has(data["deco_kind"])
		var deco_mat: Material = _mats["pilier"] if stone_deco else null
		_multimesh(root, deco_mesh, data["deco"], data["deco_count"], 60.0 if stone_deco else 35.0, deco_mat)
	# Objets en plus (croix et tertres du cimetière...).
	for ex: Array in data["extra"]:
		match String(ex[0]):
			"croix": _multimesh(root, Nature.mesh_cross, ex[1], ex[2], 50.0, _mats["pilier"])
			"tertre": _multimesh(root, Nature.mesh_mound, ex[1], ex[2], 40.0, null)


func _deco_mesh(kind: String) -> Mesh:
	match kind:
		"caisses": return _mesh_crate
		"cercueils": return _mesh_coffin
		"chaines": return _mesh_chain
		"blocs", "tombes", "maisons": return Nature.mesh_block
	return Asile.meshes.get(kind, Labo.meshes.get(kind))


## Dehors : arbres, buissons, herbe et lierre. Seuls les arbres font de
## l'ombre ; l'herbe disparaît au-delà de 18 m (on ne la verrait plus).
func _build_nature(zi: int, serial: int, data: Dictionary) -> void:
	var root := _root_for(zi, serial)
	if root == null:
		return
	_multimesh(root, Nature.mesh_trunk, data["trunks"], data["trunks_count"], 70.0, null)
	_multimesh(root, Nature.mesh_crown, data["crowns"], data["crowns_count"], 70.0, null)
	_build_scatter(zi, serial, Nature.mesh_bush, data["bushes"], data["bushes_count"], 40.0)
	_build_scatter(zi, serial, Nature.mesh_grass, data["grass"], data["grass_count"], 18.0)
	_build_scatter(zi, serial, Nature.mesh_ivy, data["ivy"], data["ivy_count"], 30.0)
	_build_scatter(zi, serial, Nature.mesh_dirt, data["dirt"], data["dirt_count"], 30.0)


func _multimesh(root: Node3D, mesh: Mesh, buffer: PackedFloat32Array, count: int, view: float, mat: Material) -> void:
	if count == 0:
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = count
	mm.buffer = buffer
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.visibility_range_end = view
	if mat:
		mmi.material_override = mat
	root.add_child(mmi)


func _build_scatter(zi: int, serial: int, mesh: Mesh, buffer: PackedFloat32Array, count: int, view: float) -> void:
	var root := _root_for(zi, serial)
	if root == null or count == 0:
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = count
	mm.buffer = buffer
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.visibility_range_end = view
	root.add_child(mmi)


func _build_lamps(zi: int, serial: int, data: Dictionary) -> void:
	var root := _root_for(zi, serial)
	if root == null:
		return
	var lights: Array[OmniLight3D] = []
	# Les lumières vont dans un nœud à part : la salle peut être cachée
	# (hors de vue) tout en éclairant encore le pas de sa porte ouverte.
	var lroot := Node3D.new()
	lroot.name = "Lumieres_%s" % _zones[zi]["id"]
	lroot.position = _origin
	add_child(lroot)
	root.set_meta("lroot", lroot)
	for l: Dictionary in data["lamps"]:
		var pos: Vector3 = l["pos"]
		var lamp := MeshInstance3D.new()
		lamp.mesh = Kit.mesh_lamp
		if _mats.has("lampe"):
			lamp.material_override = _mats["lampe"]
		lamp.position = pos + Vector3(0, 0.35, 0)
		root.add_child(lamp)
		if l["chain"] > 0.0:
			var ch := MeshInstance3D.new()
			ch.mesh = _mesh_chain
			ch.scale = Vector3(1, l["chain"], 1)
			ch.position = pos + Vector3(0, 0.38 + l["chain"] * 0.5, 0)
			root.add_child(ch)
		var light := OmniLight3D.new()
		light.position = pos
		light.light_color = _zones[zi].get("lumiere", _lv.get("lumiere", Color(1.0, 0.8, 0.55)))
		light.light_energy = l["energy"]
		light.omni_range = l["range"]
		light.omni_attenuation = 1.5
		light.shadow_enabled = false
		# Ombre douce et cheap sur Quest (deux hémisphères au lieu d'un cube).
		light.omni_shadow_mode = OmniLight3D.SHADOW_CUBE if Qualite.pc_plus else OmniLight3D.SHADOW_DUAL_PARABOLOID
		light.shadow_bias = 0.06
		light.shadow_normal_bias = 1.5
		light.distance_fade_enabled = true
		light.distance_fade_begin = 30.0
		light.distance_fade_length = 8.0
		light.set_meta("base", light.light_energy)
		light.set_meta("broken", l["broken"])
		light.set_meta("seed", l["seed"])
		light.set_meta("mesh", lamp)
		lroot.add_child(light)
		if l["broken"]:
			var buzz := Sons.make_neon_player()
			if buzz:
				light.add_child(buzz)
				light.set_meta("buzz", buzz)
		_lights.append(light)
		lights.append(light)
	root.set_meta("lights", lights)


## La sortie : une trappe lumineuse au sol (rouge = scellée, verte = ouverte).
func _build_exit(zi: int, serial: int, data: Dictionary) -> void:
	var root := _root_for(zi, serial)
	if root == null:
		return
	var pos: Vector3 = data["exit"]
	_exit_node = Node3D.new()
	_exit_node.position = pos
	root.add_child(_exit_node)
	_exit_mat = StandardMaterial3D.new()
	_exit_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_exit_mat.albedo_color = Color(1.0, 0.1, 0.05)
	var q := PlaneMesh.new()
	q.size = Vector2(1.6, 1.6)
	q.material = _exit_mat
	var plate := MeshInstance3D.new()
	plate.mesh = q
	plate.position.y = 0.02
	_exit_node.add_child(plate)
	for i in 4:
		var rim := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(2.0, 0.15, 0.2)
		bm.material = Kit.mat_metal
		rim.mesh = bm
		rim.rotation.y = i * PI * 0.5
		rim.position = Vector3(0, 0.075, 0.9).rotated(Vector3.UP, i * PI * 0.5)
		_exit_node.add_child(rim)
	_exit_light = OmniLight3D.new()
	_exit_light.position.y = 0.8
	_exit_light.light_color = _exit_mat.albedo_color
	_exit_light.light_energy = 1.2
	_exit_light.omni_range = 5.0
	_exit_light.shadow_enabled = false
	_exit_node.add_child(_exit_light)
	_exit_label = Label3D.new()
	_exit_label.text = "SORTIE SCELLÉE"
	_exit_label.font_size = 64
	_exit_label.pixel_size = 0.006
	_exit_label.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	_exit_label.position.y = 2.0
	_exit_label.modulate = Color(1, 0.85, 0.7)
	_exit_node.add_child(_exit_label)
	_exit_open = false


func _build_enigmes(zi: int, serial: int) -> void:
	var root := _root_for(zi, serial)
	if root:
		enigmes.build_zone(zi, root)


func _mark_built(zi: int, serial: int) -> void:
	var root := _root_for(zi, serial)
	if root:
		root.set_meta("built", true)


func _spawn_enemies(zi: int, serial: int, data: Dictionary) -> void:
	var root := _root_for(zi, serial)
	if root == null:
		return
	root.set_meta("spawns", data["spawns"])
	# Combien dorment encore ici ? (les morts ne reviennent pas, ceux qui
	# sont partis chasser ailleurs non plus)
	var want := int(_zones[zi]["vivants"])
	for z in Zombie.active:
		if z.get_meta("zone", -1) == zi and z.get_meta("level", -1) == level:
			want -= 1
	var bp: Array = _zones[zi]["boss"]
	if not bp.is_empty() and _boss == null and not _boss_state.get("mort", false):
		Boss.titre = _lv.get("boss_nom", "Le Gardien")
		Boss.peau = _lv.get("boss_peau", Color(0.55, 0.42, 0.45))
		Boss.lueur = _lv.get("boss_lueur", Color(0.06, 0.0, 0.0))
		Boss.rage = _lv.get("boss_rage", Color(0.25, 0.0, 0.0))
		_boss = Boss.spawn(self, zi, _origin + Vector3(float(bp[0]), 0.05, float(bp[1])), _boss_state)
	var spots: Array[Vector3] = data["spawns"]
	for i in mini(want, spots.size()):
		_spawn_one(zi, _origin + spots[i], _kind_for(zi, i))


func _on_zombie_killed(z: Zombie) -> void:
	Sauvegarde.tues += 1
	if z.get_meta("level", -1) != level:
		return
	var zi: int = z.get_meta("zone", -1)
	if zi >= 0:     # -2 = appelé par le boss : ne compte pas
		_zones[zi]["vivants"] = maxi(0, int(_zones[zi]["vivants"]) - 1)


# =====================================================================
#  Déchargement
# =====================================================================

func _unload_zone(zi: int) -> void:
	var root: Node3D = _loaded[zi]
	_loaded.erase(zi)
	# Les zombies (vivants ou corps) qui sont dans cette zone retournent dans
	# la réserve. Les vivants reviendront quand la zone sera rechargée.
	for z: Zombie in Pool.all_active(&"zombie"):
		if zone_index_at(z.global_position) == zi or zone_index_at(z.global_position) < 0:
			Pool.release(z)
	if root.has_meta("lights"):
		for l: OmniLight3D in root.get_meta("lights"):
			_lights.erase(l)
	if root.has_meta("lroot"):
		(root.get_meta("lroot") as Node).queue_free()
	if _exit_node and _exit_node.get_parent() == root:
		_exit_node = null
	enigmes.unload_zone(zi)
	if _boss and _boss.zone == zi:
		_boss.save_state()
		_boss.queue_free()
		_boss = null
	# Les portes que plus aucune zone chargée ne touche disparaissent aussi.
	for di: int in _zones[zi]["doors"]:
		var d: Dictionary = _doors[di]
		if d["node"] != null and not _loaded.has(d["a"]) and not _loaded.has(d["b"]):
			(d["node"] as Node).queue_free()
			d["node"] = null
	root.queue_free()


## Le grand huit : pas de salles ni de portes, un wagon sur un rail.
func _start_rail() -> void:
	_zones.clear()
	_doors.clear()
	_setup_sky()
	print("[Donjon] %s : le grand huit." % _lv["nom"])
	Rapport.lieu(String(_lv["nom"]), "wagon")
	player.message(_lv["nom"], 3.0)
	_rail = Grand8.new()
	_rail.name = "GrandHuit"
	add_child(_rail)
	_rail.finished.connect(func(_k: int, _t: int) -> void: _next_level())
	_rail.setup(self, player, player.vr, player.bench)


func _unload_all() -> void:
	if _rail:
		_rail.queue_free()
		_rail = null
		player.rail = false
		Zombie.guide = self
		Zombie.on_killed = _on_zombie_killed
	for zi: int in _loaded.keys():
		_unload_zone(zi)
	for z: Zombie in Pool.all_active(&"zombie"):
		Pool.release(z)
	for d: Dictionary in _doors:
		if d["node"] != null:
			(d["node"] as Node).queue_free()
			d["node"] = null
	_lights.clear()
	_exit_node = null
	if _boss:
		_boss.queue_free()
		_boss = null
	if _outside:
		_outside.queue_free()
		_outside = null
	_cz = -1


## Ombres des lampes : seulement les plus proches du joueur (Qualite dit
## combien). Une ombre de lampe coûte un rendu de plus : on en garde peu.
func _update_lamp_shadows() -> void:
	var n := Qualite.lamp_shadows()
	if n <= 0 or player == null or _lights.is_empty():
		return
	var p := player.global_position
	# Les lampes des salles fermées sont éteintes : elles ne comptent pas.
	var sorted := _lights.filter(func(l: OmniLight3D) -> bool: return l.is_visible_in_tree())
	for l: OmniLight3D in _lights:
		if l.shadow_enabled and not l.is_visible_in_tree():
			l.shadow_enabled = false
	sorted.sort_custom(func(a: OmniLight3D, b: OmniLight3D) -> bool:
		return a.global_position.distance_squared_to(p) < b.global_position.distance_squared_to(p))
	for i in sorted.size():
		var l: OmniLight3D = sorted[i]
		var want := i < n and l.global_position.distance_to(p) < l.omni_range
		if l.shadow_enabled != want:
			l.shadow_enabled = want


## Lampes qui grésillent : un seul script pour toutes, c'est très léger.
func _flicker(delta: float) -> void:
	_time += delta
	for l in _lights:
		var s: float = l.get_meta("seed")
		var base: float = l.get_meta("base")
		var f := sin(_time * 23.0 + s) * sin(_time * 7.3 + s * 2.0) + sin(_time * 1.1 + s) * 0.5
		var on := true
		if l.get_meta("broken"):
			on = f > -0.35
			l.light_energy = base * (1.0 if on else 0.03)
		else:
			l.light_energy = base * (0.92 + 0.08 * f)
		(l.get_meta("mesh") as Node3D).visible = on
		if l.has_meta("buzz"):
			(l.get_meta("buzz") as AudioStreamPlayer3D).stream_paused = not on


# =====================================================================
#  Début de niveau : vitrine derrière l'écran noir (v29)
# =====================================================================

## La première salle est construite : on montre tout le niveau une fois à la
## carte graphique (vitrine), puis on rallume l'écran.
func _preparer_niveau() -> void:
	_preparing = true
	var token := _start_token
	var t0 := Time.get_ticks_msec()
	# La réserve (monstres, sang...) se remplit petit à petit : il faut au
	# moins un exemplaire de chaque pour le montrer.
	while not Pool.pret() and Time.get_ticks_msec() - t0 < 4000:
		await get_tree().process_frame
	if token != _start_token:
		return
	var v := Vitrine.creer(player.head)
	_remplir_vitrine(v)
	for i in Vitrine.IMAGES:
		await get_tree().process_frame
	var n := v.compte()
	v.queue_free()
	if token != _start_token:
		return
	print("[Donjon] Vitrine : %d objets montrés à la carte graphique, niveau prêt en %d ms."
		% [n, Time.get_ticks_msec() - t0])
	_preparing = false
	_waiting_start = false
	player.frozen = false
	player.message(_lv["nom"], 4.0)
	level_started.emit(level)
	print("[Donjon] Première salle prête, le joueur peut bouger.")
	Rapport.lieu(String(_lv["nom"]), String(_zones[_cz]["nom"]))
	player.fade(0.0, 0.6)


## Grand huit (v31) : lui aussi a sa vitrine, derrière le noir.
func _preparer_rail() -> void:
	var token := _start_token
	var t0 := Time.get_ticks_msec()
	while not Pool.pret() and Time.get_ticks_msec() - t0 < 4000:
		await get_tree().process_frame
	if token != _start_token or _rail == null:
		return
	var v := Vitrine.creer(player.head)
	_rail.vitrine(v)
	for m: Material in [Kit.mat_blood, Kit.mat_flesh, Kit.mat_gore, Kit.mat_metal, Kit.mat_flash]:
		v.matiere(m)
	for kind: StringName in Pool.sortes():
		if kind != &"zombie" and Pool.exemple(kind):
			v.copier(Pool.exemple(kind))
	v.copier(player)
	Zombie.vitrine(v)
	for i in Vitrine.IMAGES:
		await get_tree().process_frame
	var n := v.compte()
	v.queue_free()
	if token != _start_token:
		return
	print("[Donjon] Vitrine du grand huit : %d objets, prêt en %d ms." % [n, Time.get_ticks_msec() - t0])
	player.fade(0.0, 0.8)


## Tout ce que ce niveau peut dessiner.
func _remplir_vitrine(v: Vitrine) -> void:
	# Murs, sols, plafonds, piliers du niveau.
	for m: Material in _mats.values():
		v.matiere(m)
	v.maillage(_mesh_pillar, _mats.get("pilier"))
	# Décor de chaque zone (même celles qu'on n'a pas encore vues : la Morgue...).
	var dehors := false
	for zn: Dictionary in _zones:
		var kind := String(zn["deco"])
		var dm := _deco_mesh(kind)
		if dm:
			var stone: bool = ["blocs", "tombes", "maisons"].has(kind)
			v.maillage(dm, _mats.get("pilier") if stone else null)
		if zn["style"] == "ruines":
			dehors = true
	if dehors:
		for m: Mesh in [Nature.mesh_column, Nature.mesh_trunk, Nature.mesh_crown, Nature.mesh_bush,
				Nature.mesh_grass, Nature.mesh_ivy, Nature.mesh_dirt]:
			v.maillage(m)
		v.maillage(Nature.mesh_cross, _mats.get("pilier"))
		v.maillage(Nature.mesh_mound)
	# Débris, taches, lampes, portes, sortie.
	v.maillage(Kit.mesh_debris)
	v.maillage(Kit.mesh_stain)
	v.maillage(Kit.mesh_lamp, _mats.get("lampe"))
	v.maillage(Kit.mesh_lamp)
	for m: Mesh in [_door_panel, _door_post, _door_beam, _mesh_crate, _mesh_coffin, _mesh_chain]:
		v.maillage(m)
	for m: Material in [_mat_red, _mat_green, Kit.mat_blood, Kit.mat_flesh, Kit.mat_gore, Kit.mat_eye,
			Kit.mat_metal, Kit.mat_flash, Kit.mat_lamp, Kit.mat_skin, Kit.mat_sight, Kit.mat_debris]:
		v.matiere(m)
	# Énigmes de tout le niveau (clés, pierres, symboles...).
	enigmes.vitrine(v)
	# Tout ce qui sort de la réserve : sang, poussière, taches, crachats...
	for kind: StringName in Pool.sortes():
		if kind == &"zombie":
			continue
		var ex := Pool.exemple(kind)
		if ex:
			v.copier(ex)
	# Le joueur : armes, hache rangée, sang sur le visage, messages.
	v.copier(player)
	# Les monstres : un vrai modèle animé de chaque sorte (même shader pour
	# toutes les couleurs), le chien, et le boss s'il y en a un.
	Zombie.vitrine(v)
	var boss := false
	for zn: Dictionary in _zones:
		if not (zn["boss"] as Array).is_empty():
			boss = true
	if boss:
		Boss.vitrine(v)


# =====================================================================
#  Portails : ne dessiner que les salles qu'on peut voir (v29)
# =====================================================================

## Une salle voisine est dessinée seulement si sa porte est ouverte et dans
## le champ de vision (ou si on est tout près de la porte). Une salle vue à
## travers deux portes ouvertes aussi. Dehors (ruines), on voit par-dessus
## les murs cassés : tout reste dessiné. Les monstres suivent leur salle.
func _update_portals() -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null or _cz < 0:
		return
	var eye := cam.global_position
	var fwd := -cam.global_basis.z
	var lim := cos(deg_to_rad(PORTAIL_ANGLE))
	_vue.clear()
	_vue[_cz] = true
	var lit := {_cz: true}
	var front: Array[int] = [_cz]
	for depth in 3:
		var nxt: Array[int] = []
		for zi in front:
			for di: int in _zones[zi]["doors"]:
				var nb := _other(di, zi)
				if _vue.has(nb) or not _loaded.has(nb):
					continue
				var open := float(_doors[di]["open"]) > 0.0
				if open:
					lit[nb] = true
				var ruins: bool = _zones[zi]["style"] == "ruines" or _zones[nb]["style"] == "ruines"
				if ruins or (open and _door_seen(di, eye, fwd, lim)):
					_vue[nb] = true
					nxt.append(nb)
		front = nxt
	for zi: int in _loaded:
		var root: Node3D = _loaded[zi]
		var see: bool = _vue.get(zi, false)
		if root.visible != see:
			root.visible = see
		if root.has_meta("lroot"):
			var lr: Node3D = root.get_meta("lroot")
			var on: bool = see or lit.has(zi)
			if lr.visible != on:
				lr.visible = on
	for z in Zombie.active:
		var zz := zone_index_at(z.global_position)
		var show: bool = zz < 0 or _vue.get(zz, false)
		if z.visible != show:
			z.visible = show


func _door_seen(di: int, eye: Vector3, fwd: Vector3, lim: float) -> bool:
	var d: Dictionary = _doors[di]
	var hh := DonjonPlan.DOOR_H * 0.5
	var c: Vector3 = _origin + (d["pos"] as Vector3) + Vector3(0, hh, 0)
	if Vector2(eye.x - c.x, eye.z - c.z).length() < PORTAIL_PRES:
		return true
	var hw := DonjonPlan.DOOR_W * 0.5
	var side := Vector3(hw, 0, 0) if d["along_x"] else Vector3(0, 0, hw)
	var up := Vector3(0, hh, 0)
	for off: Vector3 in [Vector3.ZERO, side + up, side - up, -side + up, -side - up]:
		if (c + off - eye).normalized().dot(fwd) > lim:
			return true
	return false
