class_name Crachat
extends MeshInstance3D
## Boule d'acide lancée par le cracheur.
##
## Léger : pas de corps physique. Le processeur la déplace lui-même et lance
## un seul petit rayon par image pour savoir si elle touche un mur.
## Elle vient de la réserve (Pool) comme le sang et les zombies.

const SPEED := 8.0
const GRAVITY := 5.0
const DAMAGE := 8
const LIFE := 3.0

static var _mesh: SphereMesh

var _vel := Vector3.ZERO
var _life := 0.0


static func make() -> Crachat:
	if _mesh == null:
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = Color(0.55, 1.0, 0.15)
		_mesh = SphereMesh.new()
		_mesh.radius = 0.09
		_mesh.height = 0.18
		_mesh.radial_segments = 8
		_mesh.rings = 4
		_mesh.material = m
	var c := Crachat.new()
	c.mesh = _mesh
	c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return c


## Lance la boule de "from" vers "to", en cloche (elle retombe un peu).
func launch(from: Vector3, to: Vector3) -> void:
	global_position = from
	var flat := to - from
	var t := maxf(0.2, flat.length() / SPEED)
	_vel = flat / t
	_vel.y += 0.5 * GRAVITY * t       # compense la chute pendant le vol
	_life = LIFE


func _physics_process(delta: float) -> void:
	_life -= delta
	if _life <= 0.0:
		Pool.release(self)
		return
	_vel.y -= GRAVITY * delta
	var from := global_position
	var to := from + _vel * delta
	# Le joueur ?
	var player := get_tree().get_first_node_in_group("player") as Node3D
	if player:
		var body := player.global_position
		var p := to
		if Vector2(p.x - body.x, p.z - body.z).length() < 0.4 and p.y > body.y and p.y < body.y + 1.9:
			if player.has_method("hurt"):
				player.call("hurt", DAMAGE)
			Sons.play(&"chair", p, -4.0, 0.2)
			Pool.release(self)
			return
	# Un mur ?
	var q := PhysicsRayQueryParameters3D.create(from, to, 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if not hit.is_empty():
		Gore.impact(hit["position"], hit["normal"])
		Sons.play(&"chair", hit["position"], -10.0, 0.3)
		Pool.release(self)
		return
	global_position = to
