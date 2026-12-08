extends Node
## Réserve d'objets (pooling).
##
## Créer un objet en plein combat coûte cher (mémoire, shaders, physique) et
## provoque des saccades. Ici, on crée les objets à l'avance, petit à petit
## pendant les temps calmes, puis on les "allume" et "éteint" au lieu de les
## créer et détruire.
##
## Un objet de la réserve peut avoir deux méthodes facultatives :
##   on_take()    appelée quand il sort de la réserve
##   on_release() appelée quand il y retourne

var _free := {}       # nom -> Array[Node]
var _factory := {}    # nom -> Callable qui fabrique un Node
var _created := {}    # nom -> nombre créé au total
var _all := {}        # nom -> Array de tous les objets créés


func register(kind: StringName, factory: Callable, prewarm: int) -> void:
	_factory[kind] = factory
	_free[kind] = []
	_created[kind] = 0
	_all[kind] = []
	for i in prewarm:
		Streamer.queue_build(_prewarm_one.bind(kind), -10)


func take(kind: StringName) -> Node:
	var list: Array = _free[kind]
	var n: Node
	if list.is_empty():
		push_warning("[Pool] Réserve '%s' vide, création en urgence (à augmenter)." % kind)
		n = _make(kind)
	else:
		n = list.pop_back()
	_set_active(n, true)
	if n.has_method("on_take"):
		n.call("on_take")
	return n


func release(n: Node) -> void:
	if not is_instance_valid(n) or not n.has_meta("pool_kind"):
		return
	if not n.get_meta("pool_active", false):
		return
	if n.has_method("on_release"):
		n.call("on_release")
	_set_active(n, false)
	(_free[n.get_meta("pool_kind")] as Array).append(n)


## Les objets de cette sorte actuellement sortis de la réserve.
func all_active(kind: StringName) -> Array:
	var out := []
	for n: Node in _all.get(kind, []):
		if n.get_meta("pool_active", false):
			out.append(n)
	return out


func free_count(kind: StringName) -> int:
	return (_free[kind] as Array).size()


func _prewarm_one(kind: StringName) -> void:
	var n := _make(kind)
	_set_active(n, false)
	(_free[kind] as Array).append(n)


func _make(kind: StringName) -> Node:
	var n: Node = (_factory[kind] as Callable).call()
	n.set_meta("pool_kind", kind)
	add_child(n)
	(_all[kind] as Array).append(n)
	_created[kind] = int(_created[kind]) + 1
	return n


func _set_active(n: Node, active: bool) -> void:
	n.set_meta("pool_active", active)
	# PROCESS_MODE_DISABLED coupe aussi la physique des corps (ils sortent du monde physique).
	n.process_mode = Node.PROCESS_MODE_INHERIT if active else Node.PROCESS_MODE_DISABLED
	if n is Node3D:
		(n as Node3D).visible = active
		if not active:
			(n as Node3D).global_position = Vector3(0, -500, 0)


## Au moins un exemplaire de chaque sorte existe (pour la vitrine).
func pret() -> bool:
	for kind: StringName in _created:
		if int(_created[kind]) == 0:
			return false
	return true


func sortes() -> Array:
	return _all.keys()


## Un exemplaire (actif ou non) de cette sorte, pour le montrer à la vitrine.
func exemple(kind: StringName) -> Node:
	var list: Array = _all.get(kind, [])
	return list[0] if not list.is_empty() else null
