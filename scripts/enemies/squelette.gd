class_name Squelette
extends RefCounted
## Tourne les os d'un modèle fait dans Blender (chien, bête du grand huit)
## autour des axes du corps, sans se soucier du sens propre à chaque os.

var skel: Skeleton3D
var _bones := {}                 # nom -> [index, axe x, axe y, axe z, repos]


func _init(s: Skeleton3D) -> void:
	skel = s
	# Les axes du corps (droite, haut, arrière) vus depuis chaque os.
	for i in skel.get_bone_count():
		var par := skel.get_bone_parent(i)
		var b := (skel.get_bone_global_rest(par).basis if par >= 0 else Basis()).orthonormalized().inverse()
		_bones[skel.get_bone_name(i)] = [i, b * Vector3.RIGHT, b * Vector3.UP, b * Vector3.BACK,
			skel.get_bone_rest(i).basis.get_rotation_quaternion()]


## x = plier (positif : vers le haut), y = tourner, z = pencher.
func pose(bone: StringName, x: float, y := 0.0, z := 0.0) -> void:
	var b: Array = _bones[bone]
	var q := Quaternion(b[1], x)
	if y != 0.0:
		q = Quaternion(b[2], y) * q
	if z != 0.0:
		q = Quaternion(b[3], z) * q
	skel.set_bone_pose_rotation(b[0], q * (b[4] as Quaternion))


func index(bone: StringName) -> int:
	return _bones[bone][0]
