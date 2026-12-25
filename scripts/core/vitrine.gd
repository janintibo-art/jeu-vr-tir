class_name Vitrine
extends Node3D
## La vitrine : on montre UNE FOIS à la carte graphique tout ce qu'elle
## devra dessiner pendant le niveau, pendant l'écran noir du début.
##
## Pourquoi : la première fois qu'une matière apparaît à l'écran (un cercueil,
## une clé, un chien, du sang...), la carte graphique doit préparer son
## programme de dessin (un « shader »). Ça prend de 20 à 60 ms : un à-coup
## en plein jeu (mesuré : 55 ms à la première salle, 44 ms dans la Morgue).
## Ici, tout est préparé derrière le noir, avant que le joueur voie quoi que
## ce soit. Les objets sont minuscules, collés devant les yeux, et le fondu
## noir est dessiné par-dessus.
##
## Chaque matière est montrée de 3 façons, car chacune a son propre shader :
## objet seul, objet en MultiMesh (décor en série), et son ombre.

const TAILLE := 0.02        # chaque objet fait 2 cm
const PAS := 0.026          # écart entre deux objets
const COLONNES := 24
const IMAGES := 6           # images à dessiner avant de tout retirer

var _n := 0
var _vus := {}              # matière/maillage déjà ajoutés


## Crée la vitrine devant la caméra (enfant de la caméra : toujours en vue).
static func creer(cam: Node3D) -> Vitrine:
	var v := Vitrine.new()
	v.name = "Vitrine"
	v.position = Vector3(0, 0, -0.9)
	cam.add_child(v)
	# Une lampe avec ombre, comme les lampes du donjon : prépare aussi les ombres.
	var l := OmniLight3D.new()
	l.position = Vector3(0, 0.2, 0.35)
	l.omni_range = 3.0
	l.light_energy = 0.5
	l.shadow_enabled = true
	l.omni_shadow_mode = OmniLight3D.SHADOW_CUBE if Qualite.pc_plus else OmniLight3D.SHADOW_DUAL_PARABOLOID
	v.add_child(l)
	var s := SpotLight3D.new()
	s.position = Vector3(0, 0, 0.5)
	s.spot_range = 3.0
	s.light_energy = 0.3
	s.shadow_enabled = true
	v.add_child(s)
	return v


## Une matière seule : posée sur un petit cube.
func matiere(m: Material) -> void:
	if m == null or _vus.has(m):
		return
	_vus[m] = true
	var b := BoxMesh.new()
	b.size = Vector3.ONE
	_poser(b, m)


## Un maillage avec ses propres matières (ou une matière imposée).
func maillage(mesh: Mesh, force: Material = null) -> void:
	if mesh == null:
		return
	var cle := [mesh, force]
	if _vus.has(cle):
		return
	_vus[cle] = true
	_poser(mesh, force)


## Copie les objets visibles d'une branche de la scène (même cachés : la
## hache rangée, le sang sur le visage...). Les maillages animés par un
## squelette sont mis à part : voir modele().
func copier(n: Node) -> void:
	if n is MeshInstance3D:
		var mi := n as MeshInstance3D
		if mi.mesh and mi.skin == null and String(mi.skeleton) == "":
			var mat: Material = mi.material_override
			if mat == null and mi.mesh.get_surface_count() > 0:
				mat = mi.get_surface_override_material(0)
			maillage(mi.mesh, mat)
	elif n is MultiMeshInstance3D:
		var mm := (n as MultiMeshInstance3D).multimesh
		if mm and mm.mesh:
			maillage(mm.mesh, (n as MultiMeshInstance3D).material_override)
	elif n is CPUParticles3D:
		# Une vraie copie qui émet (les particules ont leur propre format
		# de MultiMesh, avec couleurs) ; ses enfants sont copiés avec elle.
		var p := n as CPUParticles3D
		if p.mesh and not _vus.has(p.mesh):
			_vus[p.mesh] = true
			var c := p.duplicate(0) as CPUParticles3D
			for q: Node in [c] + c.find_children("*", "CPUParticles3D", true, false):
				var cp := q as CPUParticles3D
				cp.one_shot = false
				cp.local_coords = true
				cp.emitting = true
			_placer(c, 0.05)
			add_child(c)
		return
	elif n is Label3D or n is Sprite3D:
		var c := n.duplicate(0) as Node3D
		_placer(c, 1.0)
		add_child(c)
	for c in n.get_children():
		copier(c)


## Un modèle complet (avec squelette et animation), réduit.
func modele(n: Node3D, aabb_size: float) -> void:
	_placer(n, TAILLE / maxf(aabb_size, 0.01))
	add_child(n)


## Un texte 3D (matière et lettres préparées).
func texte(l: Label3D) -> void:
	_placer(l, 0.02)
	add_child(l)


func compte() -> int:
	return _n


func _poser(mesh: Mesh, mat: Material) -> void:
	var size := mesh.get_aabb().size
	var k := TAILLE / maxf(maxf(size.x, size.y), maxf(size.z, 0.01))
	# 1. Objet seul.
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	if mat:
		mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	_placer(mi, k)
	add_child(mi)
	# 2. Le même en MultiMesh (décor posé en série).
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = 1
	mm.set_instance_transform(0, Transform3D.IDENTITY)
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	if mat:
		mmi.material_override = mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	_placer(mmi, k)
	add_child(mmi)


func _placer(n: Node3D, k: float) -> void:
	var col := _n % COLONNES
	var row := _n / COLONNES
	n.position = Vector3((col - COLONNES * 0.5) * PAS, 0.15 - row * PAS, 0)
	n.scale = Vector3.ONE * k
	_n += 1
