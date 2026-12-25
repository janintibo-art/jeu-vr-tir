class_name Qualite
## Niveau de qualité graphique, réglé une fois au lancement.
##
##   0 basse    : le minimum (pour un vieux casque ou si ça rame)
##   1 moyenne
##   2 haute    : par défaut sur le Quest 3 (casque seul, .apk)
##   3 ultra    : par défaut sur PC (écran, ou casque branché par Link / Air Link)
##
## Option de lancement : --qualite=0 à 3 (ou basse / moyenne / haute / ultra).
## Sinon, celle choisie dans le menu (sauvegardée, prise au lancement suivant).
##
## Sur le Quest, le GPU est celui d'un téléphone : on ajoute surtout ce qui
## rend la lumière crédible (ombres de la lampe torche et de la lampe la plus
## proche, éclat des néons, filtrage des textures) et on laisse Perf régler la
## netteté (résolution) en direct pour rester à 90 images par seconde.
## Sur PC (rendu Forward+), on ajoute en plus l'occlusion ambiante, la lumière
## indirecte, le brouillard volumétrique (halos autour des lampes) et les
## reflets sur le carrelage.

const NOMS := ["basse", "moyenne", "haute", "ultra"]

static var niveau := 2
static var pc_plus := false       # rendu Forward+ (PC) : effets d'écran disponibles


static func init() -> void:
	niveau = 2 if OS.has_feature("android") else 3
	if Sauvegarde.qualite >= 0:
		niveau = clampi(Sauvegarde.qualite, 0, 3)      # choisie dans le menu
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--qualite="):
			var v := a.trim_prefix("--qualite=").to_lower()
			niveau = NOMS.find(v) if NOMS.has(v) else clampi(v.to_int(), 0, 3)
	pc_plus = RenderingServer.get_current_rendering_method() == "forward_plus"
	print("[Qualité] %s (%d), rendu %s" % [NOMS[niveau], niveau, RenderingServer.get_current_rendering_method()])


## Combien de lampes du décor font des ombres (les plus proches du joueur).
static func lamp_shadows() -> int:
	if pc_plus:
		return [0, 1, 3, 4][niveau]
	return [0, 0, 1, 1][niveau]


static func flashlight_shadow() -> bool:
	return niveau >= 2 or (pc_plus and niveau >= 1)


## Filtrage anisotrope : le sol et les murs restent nets vus de biais.
static func texture_filter() -> BaseMaterial3D.TextureFilter:
	if niveau >= 2:
		return BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS


## Résolution dans le casque : [minimum, départ, maximum] (1,0 = résolution
## normale du Quest 3). Perf monte ou descend dans cet intervalle selon la
## marge du GPU. On part bas (v35) : mesuré au casque sur une RTX 4070, 1,4
## au départ faisait ramer les premières secondes.
static func vr_scale() -> Array:
	if pc_plus:
		return [[1.0, 1.0, 1.0], [1.0, 1.1, 1.3], [1.0, 1.1, 1.5], [1.0, 1.1, 1.7]][niveau]
	return [[0.8, 0.9, 1.0], [0.85, 1.0, 1.15], [0.9, 1.0, 1.3], [0.9, 1.0, 1.4]][niveau]


## Réglages de l'ambiance (appelé une fois, l'environnement est partagé).
static func apply_environment(env: Environment) -> void:
	# AgX : couleurs et hautes lumières plus proches d'une vraie caméra.
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.3
	env.glow_enabled = niveau >= 2 or (pc_plus and niveau >= 1)
	env.glow_intensity = 0.55
	env.glow_bloom = 0.04
	env.glow_hdr_threshold = 0.9
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	env.adjustment_enabled = niveau >= 2
	env.adjustment_contrast = 1.08
	env.adjustment_saturation = 0.9
	if not pc_plus:
		return
	# --- PC seulement (Forward+) ---
	env.ssao_enabled = niveau >= 1
	env.ssao_radius = 1.2
	env.ssao_intensity = 2.2
	env.ssil_enabled = niveau >= 2
	env.ssr_enabled = niveau >= 3
	env.ssr_max_steps = 48
	env.ssr_fade_in = 0.2
	env.ssr_depth_tolerance = 0.3
	env.volumetric_fog_enabled = niveau >= 2
	env.volumetric_fog_density = 0.025
	env.volumetric_fog_albedo = Color(0.8, 0.78, 0.75)
	env.volumetric_fog_length = 40.0
	env.volumetric_fog_detail_spread = 1.5
	env.volumetric_fog_ambient_inject = 0.15


## Réglages de la vue (anti-crénelage, ombres).
static func apply_viewport(vp: Viewport, vr: bool) -> void:
	vp.msaa_3d = Viewport.MSAA_4X if niveau >= 1 else Viewport.MSAA_2X
	if pc_plus and niveau >= 3 and not vr:
		vp.msaa_3d = Viewport.MSAA_8X
	vp.positional_shadow_atlas_size = 2048 if not pc_plus else 4096
	vp.positional_shadow_atlas_16_bits = true
	# Modèles simplifiés au loin (LOD) : on passe plus tôt au modèle simplifié
	# sur le Quest (2 pixels d'erreur tolérés au lieu de 1).
	vp.mesh_lod_threshold = 1.0 if pc_plus else 2.0
	if vr:
		vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
		vp.scaling_3d_scale = float(vr_scale()[1])
