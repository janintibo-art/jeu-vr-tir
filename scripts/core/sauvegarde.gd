class_name Sauvegarde
## La sauvegarde : le niveau en cours, le plus loin atteint, la qualité
## choisie dans le menu et quelques chiffres. Un petit fichier texte
## (user://sauvegarde.cfg), écrit à chaque début de niveau.
##
## Sur PC : %APPDATA%\Godot\app_userdata\CHARNIER\sauvegarde.cfg
## Sur le Quest : /sdcard/Android/data/org.jeuvrtir.prototype/files/

const PATH := "user://sauvegarde.cfg"

static var niveau := 0          # niveau où reprendre (0 = niveau 1)
static var max_niveau := 0      # niveau le plus loin atteint
static var qualite := -1        # -1 = qualité par défaut de l'appareil
static var assis := false       # v32 : joueur assis (la vue est remontée en VR)
static var tues := 0            # monstres tués en tout
static var morts := 0           # nombre de morts du joueur
static var existe := false
static var actif := true        # false en mode test (bench, photos)


static func charger() -> void:
	var cf := ConfigFile.new()
	if cf.load(PATH) != OK:
		existe = false
		return
	existe = true
	niveau = int(cf.get_value("partie", "niveau", 0))
	max_niveau = maxi(niveau, int(cf.get_value("partie", "max", 0)))
	qualite = int(cf.get_value("reglages", "qualite", -1))
	assis = bool(cf.get_value("reglages", "assis", false))
	tues = int(cf.get_value("stats", "tues", 0))
	morts = int(cf.get_value("stats", "morts", 0))


static func ecrire() -> void:
	if not actif:
		return
	var cf := ConfigFile.new()
	cf.set_value("partie", "niveau", niveau)
	cf.set_value("partie", "max", max_niveau)
	cf.set_value("reglages", "qualite", qualite)
	cf.set_value("reglages", "assis", assis)
	cf.set_value("stats", "tues", tues)
	cf.set_value("stats", "morts", morts)
	if cf.save(PATH) == OK:
		existe = true


## Appelé au début de chaque niveau.
static func niveau_commence(index: int) -> void:
	niveau = index
	max_niveau = maxi(max_niveau, index)
	ecrire()
