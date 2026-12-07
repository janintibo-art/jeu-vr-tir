class_name SangVisage
extends Node3D
## Du sang qui gicle sur le visage (comme sur la visière du casque) : des
## taches et des gouttes collées devant les yeux, qui coulent un peu vers le
## bas puis s'effacent.
##
## Léger pour le Quest : 16 petits carrés créés une fois pour toutes (pas de
## création en plein combat), cachés quand ils ne servent pas. Seuls ceux qui
## sont visibles coûtent quelque chose.

const COUNT := 16
const DIST := 0.3              # distance devant les yeux (m)
const LIFE := [2.5, 4.5]       # durée de vie d'une tache (s)

var _quads: Array[MeshInstance3D] = []
var _mats: Array[StandardMaterial3D] = []
var _life: Array[float] = []
var _max: Array[float] = []
var _drip: Array[float] = []   # vitesse de coulure
var _next := 0

static var _textures: Array[Texture2D] = []


func _ready() -> void:
	if _textures.is_empty():
		for seed_value in [11, 23, 37]:
			_textures.append(Kit._splat_tex(96, seed_value))
	var q := QuadMesh.new()
	q.size = Vector2(1, 1)
	for i in COUNT:
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.no_depth_test = true
		m.render_priority = 9           # sous le voile rouge et les messages
		m.albedo_texture = _textures[i % _textures.size()]
		m.albedo_color = Color(0.35, 0.0, 0.01, 0.0)
		var mi := MeshInstance3D.new()
		mi.mesh = q
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visible = false
		add_child(mi)
		_quads.append(mi)
		_mats.append(m)
		_life.append(0.0)
		_max.append(1.0)
		_drip.append(0.0)
	set_process(false)


## Éclaboussure : force 0..1 (quelques gouttes -> grosse giclée).
## "side" décale les taches vers la gauche (-1) ou la droite (+1).
func splash(force: float, side: float = 0.0) -> void:
	var n := clampi(int(round(1.0 + force * 4.0)), 1, 5)
	for k in n:
		var i := _next
		_next = (_next + 1) % COUNT
		var big := (k == 0 and force > 0.5) or randf() < force * 0.2
		var s := randf_range(0.035, 0.035 + 0.035 * force) if big else randf_range(0.012, 0.03)
		# Sur le bord de la vue, jamais au centre : on doit continuer à voir.
		var sx := signf(side) if absf(side) > 0.2 else (1.0 if randf() < 0.5 else -1.0)
		var x := sx * randf_range(0.09, 0.17)
		var y := randf_range(-0.11, 0.1)
		if randf() < 0.3:
			# Parfois en haut ou en bas plutôt que sur le côté.
			x = randf_range(-0.15, 0.15)
			y = (1.0 if randf() < 0.5 else -1.0) * randf_range(0.075, 0.11)
		var mi := _quads[i]
		mi.position = Vector3(x, y, -DIST)
		mi.rotation = Vector3(0, 0, randf() * TAU)
		mi.scale = Vector3(s, s * randf_range(0.8, 1.3), 1)
		mi.visible = true
		_max[i] = randf_range(LIFE[0], LIFE[1]) * (1.2 if big else 0.8)
		_life[i] = _max[i]
		# Les grosses taches coulent ; les petites gouttes restent en place.
		_drip[i] = randf_range(0.004, 0.012) if big else 0.0
		_mats[i].albedo_color = Color(randf_range(0.28, 0.42), 0.0, 0.01, randf_range(0.5, 0.7))
	set_process(true)


func _process(delta: float) -> void:
	var any := false
	for i in COUNT:
		if _life[i] <= 0.0:
			continue
		_life[i] -= delta
		var mi := _quads[i]
		if _life[i] <= 0.0:
			mi.visible = false
			continue
		any = true
		if _drip[i] > 0.0:
			# Elle coule : descend et s'allonge, de plus en plus lentement.
			var slow := _life[i] / _max[i]
			mi.position.y -= _drip[i] * slow * delta * 3.0
			mi.scale.y += _drip[i] * slow * delta * 2.0
		# Elle s'efface sur la dernière seconde (et fonce un peu en séchant).
		var c := _mats[i].albedo_color
		c.a = minf(c.a, clampf(_life[i], 0.0, 1.0) * 0.7)
		c.r = maxf(0.18, c.r - delta * 0.03)
		_mats[i].albedo_color = c
	if not any:
		set_process(false)


## Plus rien sur le visage (changement de niveau).
func clear() -> void:
	for i in COUNT:
		_life[i] = 0.0
		_quads[i].visible = false
	set_process(false)
