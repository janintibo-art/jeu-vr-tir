extends SceneTree
## Fabrique assets/modeles/zombie_tibo/zombie.scn à partir des fichiers Meshy.
##
## Pourquoi : chaque FBX de Meshy pèse 10 Mo et contient ses propres textures
## (4 images 2048 px). Avec 6 FBX, le casque aurait chargé 24 grandes textures
## inutiles. Ici on garde seulement le squelette, le maillage et les
## mouvements, dans un seul petit fichier. Les FBX restent sur le PC.
##
## Lancer (depuis le dossier du projet) :
##   godot --headless --path . --script res://outils/cuire_zombie.gd

const DIR := "res://assets/modeles/zombie_tibo/"
const ANIMS := {"marche": "Walk", "attaque": "Attack", "touche": "HitRecieve", "repos": "Idle", "mort2": "Death2", "course": "Run"}


func _init() -> void:
	var root := (load(DIR + "modele.fbx") as PackedScene).instantiate() as Node3D
	var ap := root.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer
	var lib := AnimationLibrary.new()
	var death := _first_anim(ap)
	if death:
		death.loop_mode = Animation.LOOP_NONE
		lib.add_animation(&"Death", death)
	for file: String in ANIMS:
		var key: String = ANIMS[file]
		var path := DIR + "anims/" + file + ".fbx"
		if not ResourceLoader.exists(path):
			continue
		var inst := (load(path) as PackedScene).instantiate()
		var a := _first_anim(inst.find_children("*", "AnimationPlayer", true, false)[0])
		inst.free()
		if a == null:
			continue
		if key in ["Walk", "Idle", "Run"]:
			a.loop_mode = Animation.LOOP_LINEAR
		if key != "Death2":
			_lock_root(a)
		lib.add_animation(key, a)
	for n: StringName in ap.get_animation_library_list():
		ap.remove_animation_library(n)
	ap.add_animation_library(&"z", lib)

	# Maillages copiés sans leurs matériaux : la peau est posée par le jeu.
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		var m := mi.mesh.duplicate() as ArrayMesh
		for s in m.get_surface_count():
			m.surface_set_material(s, null)
		mi.mesh = m
		if mi.skin:
			mi.skin = mi.skin.duplicate()
		for s in mi.get_surface_override_material_count():
			mi.set_surface_override_material(s, null)
		mi.material_override = null

	var packed := PackedScene.new()
	var err := packed.pack(root)
	if err == OK:
		err = ResourceSaver.save(packed, DIR + "zombie.scn", ResourceSaver.FLAG_COMPRESS)
	print("[Cuisson] Animations : ", lib.get_animation_list())
	print("[Cuisson] zombie.scn : ", "OK" if err == OK else "ERREUR %d" % err)
	root.free()
	quit(0 if err == OK else 1)


func _first_anim(ap: AnimationPlayer) -> Animation:
	for n: String in ap.get_animation_list():
		if not n.ends_with("RESET"):
			return ap.get_animation(n).duplicate(true) as Animation
	return null


## Empêche le bassin d'avancer tout seul : c'est le code qui déplace le zombie.
func _lock_root(a: Animation) -> void:
	for t in a.get_track_count():
		if a.track_get_type(t) != Animation.TYPE_POSITION_3D:
			continue
		if not String(a.track_get_path(t)).ends_with("Hips"):
			continue
		if a.track_get_key_count(t) == 0:
			continue
		var p0: Vector3 = a.track_get_key_value(t, 0)
		for k in a.track_get_key_count(t):
			var p: Vector3 = a.track_get_key_value(t, k)
			a.track_set_key_value(t, k, Vector3(p0.x, p.y, p0.z))
