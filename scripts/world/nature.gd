class_name Nature
## Matériaux et formes du dehors (niveau 4 : les ruines) : herbe, arbres,
## buissons, lierre, colonnes et blocs de pierre.
##
## Tout est fabriqué en code une seule fois et partagé : chaque sorte d'objet
## est dessinée en un seul MultiMesh par salle (1 appel de dessin pour des
## centaines de touffes d'herbe). Pas de transparence mélangée (chère sur
## Quest) : le lierre utilise "alpha scissor", l'herbe est en vrais brins.

const CHENE_H := 4.5                  # hauteur du milieu de la couronne à l'échelle 1

static var _inited := false

static var mat_grass_floor: StandardMaterial3D
static var mat_leaves: ShaderMaterial
static var mat_bush: ShaderMaterial
static var mat_bark: StandardMaterial3D
static var mat_grass: ShaderMaterial
static var mat_ivy: StandardMaterial3D
static var mat_dirt: StandardMaterial3D
static var mat_path: StandardMaterial3D

static var arbres: Array[Mesh] = []   # arbres morts (Blender, outils/blender/arbre.py)
static var chenes: Array[Mesh] = []   # arbres feuillus des ruines (Blender, v36), couronne à CHENE_H
static var chene_loin: Mesh           # version légère, pour la forêt au loin
static var mesh_bush: Mesh
static var mesh_grass: ArrayMesh
static var mesh_ivy: QuadMesh
static var mesh_column: CylinderMesh
static var mesh_block: BoxMesh
static var mesh_cross: ArrayMesh
static var mesh_mound: ArrayMesh
static var mesh_dirt: QuadMesh

# Le vent : le haut des brins et du feuillage se balance. Tout se passe dans
# le shader des sommets (GPU), le CPU ne fait rien. Chaque touffe / arbre a
# son propre rythme selon sa place dans le monde.
const GRASS_SHADER := """
shader_type spatial;
render_mode cull_disabled;
uniform float strength = 0.10;
void vertex() {
	vec3 wp = MODEL_MATRIX[3].xyz;
	float w = VERTEX.y * VERTEX.y * 4.0;
	float s = sin(TIME * 1.7 + wp.x * 0.35 + wp.z * 0.27) + 0.4 * sin(TIME * 3.3 + wp.z * 0.9 + wp.x * 0.4);
	VERTEX.x += s * strength * w;
	VERTEX.z += s * strength * 0.5 * w;
}
void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 1.0;
}
"""

# Feuillage (v36) : des cartes avec un rameau dessiné dessus, découpé net (pas
# de transparence mélangée). Les normales partent du centre de la couronne :
# l'arbre s'éclaire comme un volume rond, et non comme des cartes plates.
const LEAVES_SHADER := """
shader_type spatial;
render_mode cull_disabled, specular_disabled;
uniform vec3 tint : source_color = vec3(0.88, 0.76, 0.74);
uniform sampler2D tex : source_color, filter_linear_mipmap, repeat_disable;
uniform float centre = 4.4;
uniform float rayon = 2.6;
uniform float strength = 0.035;
varying float ombre;
void vertex() {
	vec3 wp = MODEL_MATRIX[3].xyz;
	vec3 d = VERTEX - vec3(0.0, centre, 0.0);
	// Plus sombre au cœur et en dessous : les feuilles se font de l'ombre.
	ombre = mix(0.5, 1.15, smoothstep(0.2, 1.0, length(d) / rayon)) * mix(0.75, 1.0, smoothstep(-1.0, 0.6, d.y / rayon));
	NORMAL = normalize(d + vec3(0.0, 0.35 * rayon, 0.0));
	float w = clamp(1.0 + d.y / rayon, 0.0, 2.0);
	float s = sin(TIME * 1.1 + wp.x * 0.2 + wp.z * 0.15) + 0.5 * sin(TIME * 2.3 + VERTEX.x * 2.0 + VERTEX.z * 1.3 + wp.z);
	VERTEX.x += s * strength * w;
	VERTEX.z += s * strength * 0.6 * w;
}
void fragment() {
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
	vec4 c = texture(tex, UV);
	// De loin, l'image réduite devient floue et les feuilles disparaîtraient :
	// on regonfle un peu la découpe.
	vec2 px = UV * 512.0;
	float lod = max(0.0, log2(max(length(dFdx(px)), length(dFdy(px)))));
	ALBEDO = tint * c.rgb * ombre;
	ALPHA = c.a * (1.0 + 0.22 * lod);
	ALPHA_SCISSOR_THRESHOLD = 0.5;
	ROUGHNESS = 1.0;
}
"""


static func init() -> void:
	if _inited:
		return
	_inited = true

	# Sol d'herbe : bruit vert et brun, avec un léger relief.
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.35, 0.6, 0.8, 1.0])
	ramp.colors = PackedColorArray([
		Color(0.05, 0.07, 0.03), Color(0.11, 0.16, 0.05), Color(0.17, 0.23, 0.08),
		Color(0.2, 0.19, 0.11), Color(0.13, 0.11, 0.07)])
	var noise := FastNoiseLite.new()
	noise.frequency = 0.012
	noise.fractal_octaves = 5
	var tex := NoiseTexture2D.new()
	tex.width = 512
	tex.height = 512
	tex.seamless = true
	tex.noise = noise
	tex.color_ramp = ramp
	var bump_noise := FastNoiseLite.new()
	bump_noise.frequency = 0.05
	var bump := NoiseTexture2D.new()
	bump.width = 256
	bump.height = 256
	bump.seamless = true
	bump.as_normal_map = true
	bump.bump_strength = 6.0
	bump.noise = bump_noise
	mat_grass_floor = StandardMaterial3D.new()
	mat_grass_floor.albedo_texture = tex
	mat_grass_floor.normal_enabled = true
	mat_grass_floor.normal_texture = bump
	mat_grass_floor.roughness = 0.95
	mat_grass_floor.uv1_scale = Vector3(0.5, 0.5, 1)
	var ph := Kit.photo("herbe", 1.0, Color(0.62, 0.66, 0.55))
	if ph:
		mat_grass_floor = ph

	var leaves_shader := Shader.new()
	leaves_shader.code = LEAVES_SHADER
	mat_leaves = ShaderMaterial.new()
	mat_leaves.shader = leaves_shader
	mat_leaves.set_shader_parameter("tex", load("res://assets/modeles/arbres/feuilles.png"))
	mat_bush = mat_leaves.duplicate() as ShaderMaterial
	mat_bush.set_shader_parameter("centre", -0.3)
	mat_bush.set_shader_parameter("rayon", 1.0)
	mat_bush.set_shader_parameter("strength", 0.02)

	mat_bark = StandardMaterial3D.new()
	mat_bark.albedo_color = Color(0.17, 0.13, 0.1)
	mat_bark.albedo_texture = Kit.mat_skin.albedo_texture
	mat_bark.roughness = 1.0
	ph = Kit.photo("ecorce", 1.0, Color(0.8, 0.75, 0.7))
	if ph:
		ph.uv1_triplanar = true
		ph.uv1_scale = Vector3(1.5, 1.5, 1.5)
		mat_bark = ph

	var grass_shader := Shader.new()
	grass_shader.code = GRASS_SHADER
	mat_grass = ShaderMaterial.new()
	mat_grass.shader = grass_shader

	mat_dirt = StandardMaterial3D.new()
	mat_dirt.albedo_color = Color(0.22, 0.16, 0.1)
	mat_dirt.albedo_texture = Kit.mat_skin.albedo_texture
	mat_dirt.roughness = 1.0

	# Taches de terre du chemin : même dessin que les flaques, en brun.
	mat_path = StandardMaterial3D.new()
	mat_path.albedo_color = Color(0.16, 0.12, 0.08)
	mat_path.albedo_texture = Kit._splat_tex(128, 9)
	mat_path.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	mat_path.alpha_scissor_threshold = 0.5
	mat_path.roughness = 1.0

	mat_ivy = StandardMaterial3D.new()
	mat_ivy.albedo_texture = _ivy_tex(128, 5)
	mat_ivy.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	mat_ivy.alpha_scissor_threshold = 0.5
	mat_ivy.roughness = 0.9

	var am := Kit.maillages("res://assets/modeles/arbres/arbres.glb")
	for n: String in ["Arbre1", "Arbre2"]:
		(am[n] as Mesh).surface_set_material(0, mat_bark)
		arbres.append(am[n])
	# Arbres feuillus et buisson (outils/blender/arbre_vert.py).
	var av := Kit.maillages("res://assets/modeles/arbres/verts.glb")
	for n: String in av:
		(av[n] as Mesh).surface_set_material(0, mat_bark)
		(av[n] as Mesh).surface_set_material(1, mat_bush if n == "Buisson" else mat_leaves)
	chenes = [av["Chene1"], av["Chene2"]]
	chene_loin = av["CheneLoin"]
	mesh_bush = av["Buisson"]
	mesh_grass = _grass_clump(7)

	mesh_ivy = QuadMesh.new()
	mesh_ivy.size = Vector2(1.0, 1.0)
	mesh_ivy.orientation = PlaneMesh.FACE_Y
	mesh_ivy.material = mat_ivy

	mesh_column = CylinderMesh.new()
	mesh_column.top_radius = 0.34
	mesh_column.bottom_radius = 0.38
	mesh_column.height = 1.0
	mesh_column.radial_segments = 10
	mesh_column.rings = 1

	mesh_block = BoxMesh.new()
	mesh_block.size = Vector3.ONE

	# Croix de tombe : deux poutres fusionnées en un seul maillage.
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var post := BoxMesh.new()
	post.size = Vector3(0.12, 1.15, 0.12)
	var arm := BoxMesh.new()
	arm.size = Vector3(0.6, 0.12, 0.12)
	st.append_from(post, 0, Transform3D(Basis(), Vector3(0, 0.5, 0)))
	st.append_from(arm, 0, Transform3D(Basis(), Vector3(0, 0.78, 0)))
	mesh_cross = st.commit()

	mesh_mound = _blob(1.0, 8, 4, 31, 0.15, mat_dirt)

	mesh_dirt = QuadMesh.new()
	mesh_dirt.size = Vector2(1.0, 1.0)
	mesh_dirt.orientation = PlaneMesh.FACE_Y
	mesh_dirt.material = mat_path


## Une boule bosselée (tertre) : une sphère dont on pousse les
## sommets avec du bruit. Les sommets doublés à la couture ont la même
## position, donc le même bruit : pas de fente.
static func _blob(radius: float, seg: int, rings: int, seed_value: int, amount: float, mat: Material) -> ArrayMesh:
	var sm := SphereMesh.new()
	sm.radius = radius
	sm.height = radius * 2.0
	sm.radial_segments = seg
	sm.rings = rings
	var arr := sm.get_mesh_arrays()
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var noise := FastNoiseLite.new()
	noise.seed = seed_value
	noise.frequency = 0.9
	for i in verts.size():
		var v := verts[i]
		verts[i] = v * (1.0 + amount * noise.get_noise_3dv(v * 2.0))
	arr[Mesh.ARRAY_VERTEX] = verts
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	mesh.surface_set_material(0, mat)
	return mesh


## Une touffe d'herbe : quelques brins (un triangle chacun), sombres en bas,
## clairs en haut. Les normales pointent vers le ciel : éclairage doux.
static func _grass_clump(blades: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	for b in blades:
		var a := TAU * float(b) / blades + rng.randf_range(-0.3, 0.3)
		var dir := Vector3(cos(a), 0, sin(a))
		var side := Vector3(-dir.z, 0, dir.x)
		var root := dir * rng.randf_range(0.0, 0.08)
		var w := rng.randf_range(0.025, 0.045)
		var h := rng.randf_range(0.28, 0.55)
		v.append(root - side * w)
		v.append(root + side * w)
		v.append(root + dir * rng.randf_range(0.08, 0.2) + Vector3(0, h, 0))
		var tip := Color(0.24, 0.36, 0.1).lerp(Color(0.33, 0.33, 0.14), rng.randf())
		c.append(Color(0.04, 0.07, 0.02))
		c.append(Color(0.04, 0.07, 0.02))
		c.append(tip)
		for k in 3:
			n.append(Vector3.UP)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = n
	arr[Mesh.ARRAY_COLOR] = c
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	mesh.surface_set_material(0, mat_grass)
	return mesh


## Lierre : des feuilles (cellules) regroupées en une tache aux bords
## déchiquetés. Transparent par "alpha scissor" seulement.
static func _ivy_tex(size: int, seed_value: int) -> ImageTexture:
	var cells := FastNoiseLite.new()
	cells.seed = seed_value
	cells.noise_type = FastNoiseLite.TYPE_CELLULAR
	cells.frequency = 0.09
	cells.cellular_return_type = FastNoiseLite.RETURN_DISTANCE
	var edge := FastNoiseLite.new()
	edge.seed = seed_value + 1
	edge.frequency = 0.04
	var shade := FastNoiseLite.new()
	shade.seed = seed_value + 2
	shade.noise_type = FastNoiseLite.TYPE_CELLULAR
	shade.frequency = 0.09
	shade.cellular_return_type = FastNoiseLite.RETURN_CELL_VALUE
	var img := Image.create(size, size, true, Image.FORMAT_RGBA8)
	for y in size:
		for x in size:
			var p := Vector2(x, y) / float(size) * 2.0 - Vector2.ONE
			var r := 0.75 + 0.3 * edge.get_noise_2d(x, y)
			var leaf := cells.get_noise_2d(x, y) < 0.1
			var inside := p.length() < r and leaf
			var s := 0.5 + 0.5 * shade.get_noise_2d(x, y)
			var col := Color(0.07, 0.13, 0.03).lerp(Color(0.2, 0.3, 0.08), s)
			img.set_pixel(x, y, Color(col.r, col.g, col.b, 1.0 if inside else 0.0))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)
