class_name DonjonPlan
## Le plan du donjon, écrit à la main : 3 niveaux sous terre, les ruines dehors,
## puis le vieil asile psychiatrique.
##
## Coordonnées en mètres, vues de dessus : x vers la droite, z vers le bas
## (on avance vers les z négatifs, comme dans le couloir du prototype).
##
## Une zone (salle ou couloir) est un rectangle "r" = [x0, z0, x1, z1].
## Deux zones qui se touchent sont reliées par une porte posée sur leur bord
## commun : ["A", "B", x, z] (le point (x, z) est le milieu de la porte).
##
## Champs d'une zone :
##   nom      nom affiché dans le journal
##   r        rectangle [x0, z0, x1, z1]
##   h        hauteur sous plafond (m)
##   style    "couloir", "salle", "arene" (décor, lampes, piliers)
##            ou "ruines" (dehors : pas de plafond, murs cassés, verdure)
##   deco     "", "caisses", "cercueils", "chaines" (objets le long des murs)
##            ou "blocs" (pierres tombées, un peu partout)
##            asile : "lits", "baignoires", "tables", "fauteuils", "brancards"
##            labo : "cuves", "cages", "paillasses", "serveurs"
##   lumiere  (facultatif) couleur des lampes de cette zone
##   zombies  nombre de monstres qui y dorment
##   monstres (facultatif) proportions de sortes de monstres pour cette zone
##   boss     (facultatif) [x, z] : le Gardien attend ici (voir boss.gd)
##
## Champs d'un niveau :
##   dehors   (facultatif) true : ciel brumeux, soleil, forêt autour
##   ciel     couleur du ciel et de la brume (dehors)
##   asile    (facultatif) true : faïence, damier, néons froids (voir asile.gd)
##   labo     (facultatif) true : béton, dalles techniques, acier (voir labo.gd)
##   boss_nom, boss_modele : le boss de ce niveau (Boss.MODELES)
##   lumiere  (facultatif) couleur des lampes ; pannes : part des lampes qui clignotent
##   fin      (facultatif) message quand on quitte le niveau par la sortie
##   monstres proportions des sortes de monstres (voir Zombie.KINDS) :
##            zombie, cadavre (faux mort qui se relève), cracheur, colosse, chien,
##            rampant (à plat ventre, il attend qu'on approche)
##   sortie   {"zone", "x", "z", "vider": [zones à nettoyer avant de pouvoir sortir]}
##   portes   [A, B, x, z] ou [A, B, x, z, [zones à nettoyer pour l'ouvrir]]
##            ou [A, B, x, z, {"vider": [...], "verrous": [énigmes], "indice": "..."}]
##   enigmes  liste d'énigmes (voir enigmes.gd) :
##            {"type": "levier",   "id", "zone", "x", "z"}          posé sur le mur le plus proche
##            {"type": "cle",      "id", "zone", "x", "z"}          objet à prendre en main
##            {"type": "pierre",   "id", "zone", "x", "z"}          objet lourd à porter
##            {"type": "plaque",   "id", "zone", "x", "z", "pierre"} dalle à enfoncer
##            {"type": "symboles", "id", "zone", "x", "z", "code", "depart"} 3 signes à aligner
##            {"type": "fresque",  "id", "zone", "x", "z", "de", "texte"} la solution, peinte
##            {"type": "ecrit",    "id", "zone", "x", "z", "texte"} mots écrits au sang (ambiance)

const DOOR_W := 1.8      # largeur d'une porte
const DOOR_H := 2.6      # hauteur d'une porte


static func niveaux() -> Array:
	return [
		{
			"nom": "Niveau 1 : les caves",
			"teinte": Color(1.0, 1.0, 1.0),
			"ambiance": Color(0.35, 0.22, 0.2),
			"coureurs": 0.1,
			"monstres": {"zombie": 0.6, "cadavre": 0.25, "chien": 0.15},
			"depart": Vector3(0, 0, -1.5),
			"zones": {
				"A": {"nom": "Cellule de départ", "r": [-3, -6, 3, 0], "h": 3.2, "style": "salle", "deco": "caisses", "zombies": 0},
				"B": {"nom": "Couloir nord", "r": [-1.5, -18, 1.5, -6], "h": 3.2, "style": "couloir", "deco": "", "zombies": 1},
				"C": {"nom": "Salle des piliers", "r": [-8, -32, 8, -18], "h": 5.0, "style": "salle", "deco": "", "zombies": 4},
				"D": {"nom": "Couloir est", "r": [8, -26.5, 22, -23.5], "h": 3.2, "style": "couloir", "deco": "", "zombies": 1},
				"E": {"nom": "Réserve", "r": [-16, -32, -8, -24], "h": 3.6, "style": "salle", "deco": "caisses", "zombies": 3},
				"F": {"nom": "Morgue", "r": [22, -30, 34, -18], "h": 4.0, "style": "salle", "deco": "cercueils", "zombies": 4},
				"G": {"nom": "Couloir du puits", "r": [26.5, -42, 29.5, -30], "h": 3.2, "style": "couloir", "deco": "", "zombies": 1},
				"H": {"nom": "Le puits", "r": [22, -52, 34, -42], "h": 6.0, "style": "salle", "deco": "chaines", "zombies": 3},
			},
			"portes": [
				["A", "B", 0, -6],
				["B", "C", 0, -18],
				["C", "D", 8, -25, {"verrous": ["lev1", "lev2"],
					"indice": "La grille est bloquée.\nDeux leviers doivent être baissés."}],
				["C", "E", -8, -28],
				["D", "F", 22, -25],
				["F", "G", 28, -30, {"verrous": ["cle1"],
					"indice": "Fermée à clé.\nLes morts gardent peut-être la clé..."}],
				["G", "H", 28, -42],
			],
			"sortie": {"zone": "H", "x": 28, "z": -49, "vider": ["H"]},
			"enigmes": [
				{"type": "levier", "id": "lev1", "zone": "C", "x": 4, "z": -32},
				{"type": "levier", "id": "lev2", "zone": "E", "x": -16, "z": -28,
					"message": "Un second mécanisme grince au loin..."},
				{"type": "cle", "id": "cle1", "zone": "F", "x": 32.5, "z": -19.5,
					"message": "Une clé rouillée, collée par le sang."},
			],
		},
		{
			"nom": "Niveau 2 : les catacombes",
			"teinte": Color(0.82, 0.78, 0.72),
			"ambiance": Color(0.3, 0.24, 0.18),
			"coureurs": 0.2,
			"monstres": {"zombie": 0.35, "cadavre": 0.1, "cracheur": 0.25, "chien": 0.15, "rampant": 0.15},
			"depart": Vector3(0, 0, -1.5),
			"zones": {
				"A": {"nom": "Descente", "r": [-3, -6, 3, 0], "h": 3.5, "style": "salle", "deco": "", "zombies": 0},
				"B": {"nom": "Galerie", "r": [-1.5, -20, 1.5, -6], "h": 3.2, "style": "couloir", "deco": "", "zombies": 1},
				"C": {"nom": "Ossuaire", "r": [-7, -30, 7, -20], "h": 4.5, "style": "salle", "deco": "cercueils", "zombies": 4},
				"D": {"nom": "Galerie ouest", "r": [-19, -26.5, -7, -23.5], "h": 3.2, "style": "couloir", "deco": "", "zombies": 1},
				"E": {"nom": "Galerie est", "r": [7, -26.5, 19, -23.5], "h": 3.2, "style": "couloir", "deco": "", "zombies": 1},
				"F": {"nom": "Cryptes ouest", "r": [-27, -40, -19, -20], "h": 4.0, "style": "salle", "deco": "cercueils", "zombies": 4},
				"G": {"nom": "Cryptes est", "r": [19, -40, 27, -20], "h": 4.0, "style": "salle", "deco": "cercueils", "zombies": 4},
				"H": {"nom": "Passage ouest", "r": [-24.5, -52, -21.5, -40], "h": 3.2, "style": "couloir", "deco": "", "zombies": 1},
				"I": {"nom": "Passage est", "r": [21.5, -52, 24.5, -40], "h": 3.2, "style": "couloir", "deco": "", "zombies": 1},
				"J": {"nom": "Grande nef", "r": [-27, -66, 27, -52], "h": 7.0, "style": "salle", "deco": "chaines", "zombies": 6},
				"K": {"nom": "Couloir de l'escalier", "r": [-1.5, -78, 1.5, -66], "h": 3.2, "style": "couloir", "deco": "", "zombies": 0},
				"L": {"nom": "Escalier", "r": [-5, -86, 5, -78], "h": 5.0, "style": "salle", "deco": "", "zombies": 2},
			},
			"portes": [
				["A", "B", 0, -6],
				["B", "C", 0, -20],
				["C", "D", -7, -25],
				["C", "E", 7, -25],
				["D", "F", -19, -25],
				["E", "G", 19, -25],
				["F", "H", -23, -40],
				["G", "I", 23, -40],
				["H", "J", -23, -52],
				["I", "J", 23, -52],
				# La porte de l'escalier reste fermée tant que la nef n'est pas nettoyée.
				["J", "K", 0, -66, {"vider": ["J"], "verrous": ["pl1", "pl2"],
					"indice": "La porte ne bouge pas.\nDeux dalles, dans les cryptes, attendent un poids."}],
				["K", "L", 0, -78],
			],
			"sortie": {"zone": "L", "x": 0, "z": -83, "vider": ["L"]},
			"enigmes": [
				{"type": "pierre", "id": "p1", "zone": "C", "x": -5, "z": -28.5},
				{"type": "pierre", "id": "p2", "zone": "C", "x": 5, "z": -28.5},
				{"type": "plaque", "id": "pl1", "zone": "F", "x": -25, "z": -32, "pierre": "p1"},
				{"type": "plaque", "id": "pl2", "zone": "G", "x": 25, "z": -32, "pierre": "p2"},
			],
		},
		{
			"nom": "Niveau 3 : le sanctuaire",
			"teinte": Color(0.85, 0.62, 0.58),
			"ambiance": Color(0.45, 0.12, 0.1),
			"coureurs": 0.3,
			"monstres": {"zombie": 0.25, "cadavre": 0.1, "cracheur": 0.2, "colosse": 0.2, "chien": 0.1, "rampant": 0.15},
			"depart": Vector3(0, 0, -1.5),
			"zones": {
				"A": {"nom": "Seuil", "r": [-3, -6, 3, 0], "h": 3.5, "style": "salle", "deco": "", "zombies": 0},
				"B": {"nom": "Couloir des cris", "r": [-1.5, -14, 1.5, -6], "h": 3.2, "style": "couloir", "deco": "", "zombies": 1},
				"C": {"nom": "Chapelle", "r": [-6, -28, 6, -14], "h": 6.0, "style": "salle", "deco": "cercueils", "zombies": 5},
				"D": {"nom": "Couloir rouge", "r": [-1.5, -40, 1.5, -28], "h": 3.2, "style": "couloir", "deco": "", "zombies": 1},
				"E": {"nom": "Salle des chaînes", "r": [-10, -52, 10, -40], "h": 5.0, "style": "salle", "deco": "chaines", "zombies": 6},
				"F": {"nom": "Couloir de l'antichambre", "r": [-22, -47.5, -10, -44.5], "h": 3.2, "style": "couloir", "deco": "", "zombies": 1},
				"G": {"nom": "Antichambre", "r": [-30, -60, -22, -38], "h": 5.0, "style": "salle", "deco": "caisses", "zombies": 4},
				"H": {"nom": "Dernier couloir", "r": [-27.5, -72, -24.5, -60], "h": 3.2, "style": "couloir", "deco": "", "zombies": 0},
				"I": {"nom": "Arène du boss", "r": [-40, -100, -12, -72], "h": 9.0, "style": "arene", "deco": "chaines", "zombies": 3, "boss": [-26, -88],
					"monstres": {"colosse": 0.5, "cracheur": 0.3, "zombie": 0.2}},
			},
			"portes": [
				["A", "B", 0, -6],
				["B", "C", 0, -14],
				["C", "D", 0, -28],
				["D", "E", 0, -40],
				["E", "F", -10, -46, {"verrous": ["sym1"],
					"indice": "Trois signes gravés gardent ce passage.\nLa chapelle en connaît l'ordre."}],
				["F", "G", -22, -46],
				# L'antichambre doit être vide pour entrer dans l'arène.
				["G", "H", -26, -60, {"vider": ["G"], "verrous": ["cle2"],
					"indice": "Fermée à clé. Elle doit être dans cette salle."}],
				["H", "I", -26, -72],
			],
			# La sortie s'ouvre quand le Gardien (le boss) et ses gardes sont morts.
			"sortie": {"zone": "I", "x": -26, "z": -96, "vider": ["I"]},
			"fin": "Le Gardien est mort.\nUn escalier remonte vers la surface...",
			"enigmes": [
				{"type": "fresque", "id": "fr1", "zone": "C", "x": -6, "z": -21, "de": "sym1",
					"texte": "dans cet ordre, les morts te laisseront passer"},
				{"type": "symboles", "id": "sym1", "zone": "E", "x": -4, "z": -52,
					"code": [1, 3, 2], "depart": [0, 0, 0]},
				{"type": "cle", "id": "cle2", "zone": "G", "x": -29, "z": -39.5,
					"message": "Une clé noire, froide comme la mort."},
			],
		},
		{
			"nom": "Niveau 4 : les ruines",
			"dehors": true,
			"ciel": Color(0.3, 0.34, 0.35),
			"brume": 0.035,
			"teinte": Color(0.85, 0.9, 0.82),
			"ambiance": Color(0.55, 0.62, 0.62),
			"coureurs": 0.35,
			"monstres": {"zombie": 0.3, "cadavre": 0.1, "cracheur": 0.15, "colosse": 0.15, "chien": 0.2, "rampant": 0.1},
			"depart": Vector3(0, 0, -1.5),
			"zones": {
				"A": {"nom": "Sortie du souterrain", "r": [-4, -8, 4, 0], "h": 4.0, "style": "ruines", "deco": "", "zombies": 0},
				"B": {"nom": "Cour effondrée", "r": [-12, -30, 12, -8], "h": 4.5, "style": "ruines", "deco": "blocs", "zombies": 5},
				"C": {"nom": "Cloître", "r": [-10, -50, 10, -30], "h": 5.0, "style": "ruines", "deco": "blocs", "zombies": 5},
				"D": {"nom": "Allée des tombes", "r": [-3, -64, 3, -50], "h": 3.6, "style": "ruines", "deco": "blocs", "zombies": 2},
				"E": {"nom": "Chapelle sans toit", "r": [-14, -90, 14, -64], "h": 5.0, "style": "ruines", "deco": "blocs", "zombies": 7,
					"monstres": {"colosse": 0.35, "cracheur": 0.25, "zombie": 0.4}},
				"F": {"nom": "Chemin creux", "r": [14, -81, 26, -75], "h": 3.4, "style": "ruines", "deco": "", "zombies": 1},
				# Les tombes cachent des faux cadavres : ils sortent quand on passe.
				"G": {"nom": "Cimetière", "r": [26, -96, 50, -64], "h": 3.2, "style": "ruines", "deco": "tombes", "zombies": 9,
					"monstres": {"cadavre": 0.55, "zombie": 0.3, "cracheur": 0.15}},
				"H": {"nom": "Village abandonné", "r": [22, -132, 54, -96], "h": 4.0, "style": "ruines", "deco": "maisons", "zombies": 9,
					"monstres": {"chien": 0.4, "zombie": 0.3, "cracheur": 0.15, "colosse": 0.15}},
				"I": {"nom": "Tour en ruine", "r": [32, -148, 48, -132], "h": 9.0, "style": "ruines", "deco": "blocs", "zombies": 5,
					"monstres": {"colosse": 0.5, "cracheur": 0.3, "zombie": 0.2}},
			},
			"portes": [
				["A", "B", 0, -8],
				["B", "C", 0, -30],
				["C", "D", 0, -50, {"verrous": ["lev3"],
					"indice": "Le portail est bloqué.\nUn levier, quelque part dans le cloître..."}],
				["D", "E", 0, -64],
				["E", "F", 14, -78, {"vider": ["E"]}],
				["F", "G", 26, -78],
				["G", "H", 38, -96],
				["H", "I", 40, -132, {"verrous": ["cle3"],
					"indice": "La porte de la tour est fermée à clé.\nQuelqu'un l'a perdue au cimetière..."}],
			],
			# La dernière sortie, en haut de la tour : quand la tour est nettoyée.
			"sortie": {"zone": "I", "x": 40, "z": -144, "vider": ["I"]},
			"fin": "Au bout du chemin, derrière la tour,\nun vieil asile t'attend...",
			"enigmes": [
				{"type": "levier", "id": "lev3", "zone": "C", "x": 10, "z": -44,
					"message": "Le portail grince au bout du cloître..."},
				{"type": "cle", "id": "cle3", "zone": "G", "x": 46, "z": -70,
					"message": "Une vieille clé, sur une tombe fraîchement ouverte."},
			],
		},
		{
			"nom": "Niveau 5 : l'asile",
			"asile": true,
			"teinte": Color(1.0, 1.0, 1.0),
			"ambiance": Color(0.22, 0.27, 0.3),
			"lumiere": Color(0.72, 0.9, 1.0),
			"pannes": 0.55,
			"coureurs": 0.3,
			"monstres": {"zombie": 0.35, "cadavre": 0.1, "cracheur": 0.1, "colosse": 0.1, "chien": 0.1, "rampant": 0.25},
			"depart": Vector3(0, 0, -1.5),
			"zones": {
				"A": {"nom": "Perron de l'asile", "r": [-4, -8, 4, 0], "h": 4.0, "style": "salle", "deco": "", "zombies": 0},
				"B": {"nom": "Hall d'accueil", "r": [-10, -24, 10, -8], "h": 6.0, "style": "salle", "deco": "fauteuils", "zombies": 4},
				"C": {"nom": "Couloir des cellules", "r": [-1.5, -48, 1.5, -24], "h": 3.2, "style": "couloir", "deco": "", "zombies": 1},
				# Six cellules : un patient enfermé dans chacune. Il sort quand on passe.
				"W1": {"nom": "Cellule 1", "r": [-5.5, -30, -1.5, -26], "h": 3.0, "style": "salle", "deco": "lits", "zombies": 1},
				"W2": {"nom": "Cellule 3", "r": [-5.5, -36, -1.5, -32], "h": 3.0, "style": "salle", "deco": "lits", "zombies": 1},
				"W3": {"nom": "Cellule 5", "r": [-5.5, -42, -1.5, -38], "h": 3.0, "style": "salle", "deco": "lits", "zombies": 1},
				"E1": {"nom": "Cellule 2", "r": [1.5, -30, 5.5, -26], "h": 3.0, "style": "salle", "deco": "lits", "zombies": 1},
				"E2": {"nom": "Cellule 4", "r": [1.5, -36, 5.5, -32], "h": 3.0, "style": "salle", "deco": "lits", "zombies": 1},
				"E3": {"nom": "Cellule 6", "r": [1.5, -42, 5.5, -38], "h": 3.0, "style": "salle", "deco": "lits", "zombies": 1},
				"D": {"nom": "Réfectoire", "r": [-12, -62, 12, -48], "h": 4.5, "style": "salle", "deco": "tables", "zombies": 6},
				"E": {"nom": "Couloir de l'infirmerie", "r": [12, -56.5, 26, -53.5], "h": 3.2, "style": "couloir", "deco": "", "zombies": 1},
				# Les "morts" sur les lits de l'infirmerie se relèvent.
				"F": {"nom": "Infirmerie", "r": [26, -68, 38, -44], "h": 4.0, "style": "salle", "deco": "lits", "zombies": 6,
					"monstres": {"cadavre": 0.6, "zombie": 0.3, "cracheur": 0.1}},
				"G": {"nom": "Couloir des bains", "r": [-26, -56.5, -12, -53.5], "h": 3.2, "style": "couloir", "deco": "", "zombies": 1},
				"H": {"nom": "Hydrothérapie", "r": [-38, -68, -26, -44], "h": 4.0, "style": "salle", "deco": "baignoires", "zombies": 5},
				"I": {"nom": "Couloir du bloc", "r": [-1.5, -74, 1.5, -62], "h": 3.2, "style": "couloir", "deco": "", "zombies": 1},
				"J": {"nom": "Bloc opératoire", "r": [-9, -88, 9, -74], "h": 4.0, "style": "salle", "deco": "brancards", "zombies": 6,
					"monstres": {"colosse": 0.3, "zombie": 0.4, "cracheur": 0.3}},
				"K": {"nom": "Couloir des agités", "r": [-1.5, -102, 1.5, -88], "h": 3.2, "style": "couloir", "deco": "", "zombies": 2},
				"L": {"nom": "Pavillon des agités", "r": [-10, -120, 10, -102], "h": 5.0, "style": "salle", "deco": "fauteuils", "zombies": 8,
					"monstres": {"chien": 0.3, "zombie": 0.4, "colosse": 0.15, "cracheur": 0.15}},
			},
			"portes": [
				["A", "B", 0, -8],
				["B", "C", 0, -24],
				["C", "W1", -1.5, -28],
				["C", "W2", -1.5, -34],
				["C", "W3", -1.5, -40],
				["C", "E1", 1.5, -28],
				["C", "E2", 1.5, -34],
				["C", "E3", 1.5, -40],
				["C", "D", 0, -48],
				["D", "E", 12, -55],
				["E", "F", 26, -55],
				["D", "G", -12, -55, {"verrous": ["cle5"],
					"indice": "Les bains sont fermés à clé.\nL'infirmière l'avait toujours sur elle..."}],
				["G", "H", -26, -55],
				["D", "I", 0, -62, {"verrous": ["sym5"],
					"indice": "Trois signes gardent le bloc opératoire.\nLes patients des bains les connaissaient."}],
				["I", "J", 0, -74],
				["J", "K", 0, -88, {"vider": ["J"]}],
				["K", "L", 0, -102],
			],
			"sortie": {"zone": "L", "x": 0, "z": -117, "vider": ["L"]},
			"fin": "Sous le pavillon, un escalier de service\ndescend vers un laboratoire secret...",
			"enigmes": [
				{"type": "cle", "id": "cle5", "zone": "F", "x": 36.5, "z": -66,
					"message": "La clé de l'infirmière, poisseuse de sang."},
				{"type": "fresque", "id": "fr5", "zone": "H", "x": -38, "z": -50, "de": "sym5",
					"texte": "ils nous ont appris ces signes avant de nous noyer"},
				{"type": "symboles", "id": "sym5", "zone": "D", "x": -7, "z": -61.9,
					"code": [2, 0, 3], "depart": [0, 0, 0]},
				{"type": "ecrit", "id": "ec1", "zone": "B", "x": 6, "z": -24, "texte": "ILS NE SONT PAS MORTS"},
				{"type": "ecrit", "id": "ec2", "zone": "C", "x": 1.5, "z": -45, "texte": "AIDEZ-MOI", "taille": 90},
				{"type": "ecrit", "id": "ec3", "zone": "D", "x": 12, "z": -53.5, "texte": "NE MANGEZ PAS", "taille": 90},
				{"type": "ecrit", "id": "ec4", "zone": "J", "x": -9, "z": -80, "texte": "LE DOCTEUR\nN'EST JAMAIS PARTI", "taille": 80},
				{"type": "ecrit", "id": "ec5", "zone": "L", "x": 10, "z": -110, "texte": "PERSONNE NE SORT"},
			],
		},
		{
			"nom": "Niveau 6 : le laboratoire",
			"labo": true,
			"teinte": Color(1.0, 1.0, 1.0),
			"ambiance": Color(0.38, 0.44, 0.48),
			"lumiere": Color(0.85, 0.97, 1.0),
			"pannes": 0.3,
			"coureurs": 0.35,
			"monstres": {"zombie": 0.3, "cadavre": 0.1, "cracheur": 0.2, "colosse": 0.1, "chien": 0.1, "rampant": 0.2},
			"boss_nom": "Le Patient zéro",
			"boss_modele": "patient",
			"depart": Vector3(0, 0, -1.5),
			"zones": {
				"A": {"nom": "Escalier de service", "r": [-3, -6, 3, 0], "h": 3.5, "style": "salle", "deco": "", "zombies": 0},
				"B": {"nom": "Sas de décontamination", "r": [-1.5, -14, 1.5, -6], "h": 3.0, "style": "couloir", "deco": "", "zombies": 0,
					"lumiere": Color(1.0, 0.55, 0.2)},
				"C": {"nom": "Hall du laboratoire", "r": [-10, -30, 10, -14], "h": 5.0, "style": "salle", "deco": "paillasses", "zombies": 5},
				"D": {"nom": "Couloir technique", "r": [10, -23.5, 24, -20.5], "h": 3.2, "style": "couloir", "deco": "", "zombies": 1},
				"E": {"nom": "Salle des serveurs", "r": [24, -32, 34, -12], "h": 3.5, "style": "salle", "deco": "serveurs", "zombies": 4,
					"lumiere": Color(0.5, 0.75, 1.0)},
				"F": {"nom": "Couloir de l'animalerie", "r": [-24, -23.5, -10, -20.5], "h": 3.2, "style": "couloir", "deco": "", "zombies": 1},
				"G": {"nom": "Animalerie", "r": [-36, -34, -24, -10], "h": 4.0, "style": "salle", "deco": "cages", "zombies": 6,
					"monstres": {"chien": 0.6, "zombie": 0.25, "cracheur": 0.15}},
				"H": {"nom": "Couloir des cuves", "r": [-1.5, -44, 1.5, -30], "h": 3.2, "style": "couloir", "deco": "", "zombies": 1},
				# Les cuves vertes : la lumière vient surtout du liquide.
				"I": {"nom": "Salle des cuves", "r": [-12, -64, 12, -44], "h": 6.0, "style": "salle", "deco": "cuves", "zombies": 7,
					"lumiere": Color(0.45, 1.0, 0.55), "monstres": {"cadavre": 0.35, "zombie": 0.3, "colosse": 0.2, "cracheur": 0.15}},
				"J": {"nom": "Couloir du confinement", "r": [-1.5, -76, 1.5, -64], "h": 3.2, "style": "couloir", "deco": "", "zombies": 0,
					"lumiere": Color(1.0, 0.2, 0.12)},
				"K": {"nom": "Salle de confinement", "r": [-14, -102, 14, -76], "h": 9.0, "style": "arene", "deco": "serveurs", "zombies": 3,
					"boss": [0, -90], "lumiere": Color(1.0, 0.3, 0.2),
					"monstres": {"colosse": 0.4, "cracheur": 0.3, "chien": 0.3}},
			},
			"portes": [
				["A", "B", 0, -6],
				["B", "C", 0, -14],
				["C", "D", 10, -22],
				["D", "E", 24, -22],
				["C", "F", -10, -22, {"verrous": ["lev6"],
					"indice": "Plus de courant dans cette aile.\nLe disjoncteur doit être à la salle des serveurs."}],
				["F", "G", -24, -22],
				["C", "H", 0, -30, {"verrous": ["cle6"],
					"indice": "Accès réservé au personnel.\nIl faut un badge. Quelqu'un l'a perdu à l'animalerie."}],
				["H", "I", 0, -44],
				["I", "J", 0, -64, {"vider": ["I"]}],
				["J", "K", 0, -76],
			],
			"sortie": {"zone": "K", "x": 0, "z": -99, "vider": ["K"]},
			"fin": "Le Patient zéro est mort.\nAu fond du labo, un vieux wagon de mine attend sur ses rails...",
			"enigmes": [
				{"type": "levier", "id": "lev6", "zone": "E", "x": 34, "z": -28,
					"message": "Le courant revient dans l'aile ouest..."},
				{"type": "cle", "id": "cle6", "zone": "G", "x": -34.5, "z": -31,
					"message": "Un badge : « Dr Morel - Projet Lazare »."},
				{"type": "ecrit", "id": "ec61", "zone": "C", "x": -10, "z": -18, "texte": "PROJET LAZARE"},
				{"type": "ecrit", "id": "ec62", "zone": "H", "x": -1.5, "z": -37, "texte": "ILS ONT OUVERT\nLES CUVES", "taille": 80},
				{"type": "ecrit", "id": "ec63", "zone": "I", "x": 12, "z": -50, "texte": "PATIENT ZÉRO"},
				{"type": "ecrit", "id": "ec64", "zone": "J", "x": 1.5, "z": -70, "texte": "NE L'OUVREZ PAS", "taille": 80},
			],
		},
		{
			# Le grand huit : pas de salles, un wagon qui file sur un rail (grand8.gd).
			"nom": "Niveau 7 : le grand huit",
			"rail": true,
			"ambiance": Color(0.3, 0.25, 0.22),
			"fin": "Le wagon s'arrête enfin.\nTu as survécu !",
		},
	]
