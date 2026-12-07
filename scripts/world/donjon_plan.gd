class_name DonjonPlan
## Le plan du donjon, écrit à la main : 3 niveaux de salles et de couloirs.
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
##   style    "couloir", "salle" ou "arene" (décor, lampes, piliers)
##   deco     "", "caisses", "cercueils", "chaines" (objets le long des murs)
##   zombies  nombre de morts-vivants qui y dorment
##
## Champs d'un niveau :
##   sortie   {"zone", "x", "z", "vider": [zones à nettoyer avant de pouvoir sortir]}
##   portes   [A, B, x, z] ou [A, B, x, z, [zones à nettoyer pour l'ouvrir]]
##
## Plus tard (étape 6) : leviers, clés et symboles s'ajouteront ici comme
## conditions d'ouverture des portes, à côté de "vider".

const DOOR_W := 1.8      # largeur d'une porte
const DOOR_H := 2.6      # hauteur d'une porte


static func niveaux() -> Array:
	return [
		{
			"nom": "Niveau 1 : les caves",
			"teinte": Color(1.0, 1.0, 1.0),
			"ambiance": Color(0.35, 0.22, 0.2),
			"coureurs": 0.1,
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
				["C", "D", 8, -25],
				["C", "E", -8, -28],
				["D", "F", 22, -25],
				["F", "G", 28, -30],
				["G", "H", 28, -42],
			],
			"sortie": {"zone": "H", "x": 28, "z": -49, "vider": ["H"]},
		},
		{
			"nom": "Niveau 2 : les catacombes",
			"teinte": Color(0.82, 0.78, 0.72),
			"ambiance": Color(0.3, 0.24, 0.18),
			"coureurs": 0.2,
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
				["J", "K", 0, -66, ["J"]],
				["K", "L", 0, -78],
			],
			"sortie": {"zone": "L", "x": 0, "z": -83, "vider": ["L"]},
		},
		{
			"nom": "Niveau 3 : le sanctuaire",
			"teinte": Color(0.85, 0.62, 0.58),
			"ambiance": Color(0.45, 0.12, 0.1),
			"coureurs": 0.3,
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
				"I": {"nom": "Arène du boss", "r": [-40, -100, -12, -72], "h": 9.0, "style": "arene", "deco": "chaines", "zombies": 6},
			},
			"portes": [
				["A", "B", 0, -6],
				["B", "C", 0, -14],
				["C", "D", 0, -28],
				["D", "E", 0, -40],
				["E", "F", -10, -46],
				["F", "G", -22, -46],
				# L'antichambre doit être vide pour entrer dans l'arène.
				["G", "H", -26, -60, ["G"]],
				["H", "I", -26, -72],
			],
			# Le boss viendra ici (étape 8). Pour l'instant : vider l'arène.
			"sortie": {"zone": "I", "x": -26, "z": -96, "vider": ["I"]},
		},
	]
