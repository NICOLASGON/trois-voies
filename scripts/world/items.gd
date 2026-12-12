class_name Items
extends RefCounted
## Catalogue de la boutique : composants et objets assemblés par recette.
##
## Modèle (inspiré des cartes d'arène de Warcraft III, noms et recettes propres à ce jeu) :
##   - un *composant* s'achète tel quel (trois paliers de prix) ;
##   - un *objet assemblé* = des composants (`recipe`) + une recette payante (`recette`, le parchemin
##     d'assemblage). L'acheter consomme les composants déjà dans la besace et fait payer ceux qui
##     manquent : on peut donc avancer pièce par pièce. Son prix total (`cost`) est la somme des deux.
##   - `passive` : effet unique (deux objets au même passif ne le cumulent pas, leurs stats si) ;
##   - `active` : effet à déclencher (touches 1 à 6, selon l'emplacement dans la besace).
##
## Clés de stats : hp, ad, armor, as (fraction), ms, mana, regen (PV/s), mregen (mana/s),
## et les attributs str (Force), agi (Agilité), int (Intelligence).
##   - `charges` : consommable. L'achat donne ce nombre d'usages ; en racheter garnit la pile déjà
##     dans la besace (sans prendre d'emplacement) et l'objet disparaît au dernier usage.
## Catégories (`cat`) : "comp" (avec `tier` 1 à 3), "str", "agi", "int", "misc".
## L'icône de chaque objet est dessinée par UiIcons.draw_item(id).

const ATTRS: Array[String] = ["str", "agi", "int"]
const ATTR_NAMES := {"str": "Force", "agi": "Agilité", "int": "Intelligence"}
const ATTR_SHORT := {"str": "For", "agi": "Agi", "int": "Int"}
const CATEGORIES: Array[String] = ["comp", "str", "agi", "int", "misc"]
const CATEGORY_NAMES := {"comp": "Composants", "str": "Force", "agi": "Agilité", "int": "Intelligence", "misc": "Divers"}
const TIER_NAMES := ["", "Menus articles", "Pièces d'équipement", "Pièces rares"]
const SELL_RATIO := 0.5

const DATA := [
	# --- Composants, palier 1 ------------------------------------------------------------------
	{"id": "fer", "name": "Poing de fer", "cat": "comp", "tier": 1, "cost": 150, "stats": {"str": 3.0},
		"lore": "Un gantelet de forgeron, lourd comme une promesse."},
	{"id": "plume", "name": "Plume d'épervier", "cat": "comp", "tier": 1, "cost": 150, "stats": {"agi": 3.0},
		"lore": "Qui la porte au chapeau n'entend plus ses propres pas."},
	{"id": "grimoire", "name": "Grimoire d'apprenti", "cat": "comp", "tier": 1, "cost": 150, "stats": {"int": 3.0},
		"lore": "Les marges sont pleines de ratures, et de quelques vérités."},
	{"id": "diademe", "name": "Diadème de cuivre", "cat": "comp", "tier": 1, "cost": 180, "stats": {"str": 2.0, "agi": 2.0, "int": 2.0},
		"lore": "Un cercle sans prétention, qui sied à toutes les têtes."},
	{"id": "anneau", "name": "Anneau de jouvence", "cat": "comp", "tier": 1, "cost": 175, "stats": {"regen": 1.5},
		"lore": "Taillé dans une branche qui refuse de mourir."},
	{"id": "fiole", "name": "Fiole de rosée", "cat": "comp", "tier": 1, "cost": 175, "stats": {"mregen": 1.5},
		"lore": "Recueillie à l'aube sur les pierres levées."},
	# --- Composants, palier 2 ------------------------------------------------------------------
	{"id": "sword", "name": "Épée longue", "cat": "comp", "tier": 2, "cost": 350, "stats": {"ad": 12.0},
		"lore": "Acier franc, trempé à la forge du donjon. Simple, droite, fidèle."},
	{"id": "mail", "name": "Cotte de mailles", "cat": "comp", "tier": 2, "cost": 320, "stats": {"armor": 18.0},
		"lore": "Dix mille anneaux rivés un à un par les frères forgerons."},
	{"id": "gants", "name": "Gants d'escrime", "cat": "comp", "tier": 2, "cost": 300, "stats": {"as": 0.12},
		"lore": "Un cuir si fin que la main oublie qu'elle est gantée."},
	{"id": "boots", "name": "Bottes de marche", "cat": "comp", "tier": 2, "cost": 300, "stats": {"ms": 0.8},
		"lore": "Cousues pour les courriers du roi : qui les chausse devance son ombre."},
	{"id": "ruby", "name": "Cristal de rubis", "cat": "comp", "tier": 2, "cost": 400, "stats": {"hp": 160.0},
		"lore": "Un éclat du sang de la terre ; il bat doucement au creux de la paume."},
	{"id": "orb", "name": "Orbe de mana", "cat": "comp", "tier": 2, "cost": 350, "stats": {"mana": 180.0},
		"lore": "L'eau d'un puits sans fond, prise dans le verre un soir d'orage."},
	# --- Composants, palier 3 ------------------------------------------------------------------
	{"id": "masse", "name": "Masse du colosse", "cat": "comp", "tier": 3, "cost": 900, "stats": {"str": 10.0},
		"lore": "Il faut deux hommes pour la porter, ou un seul qui la mérite."},
	{"id": "griffe", "name": "Griffe de lynx", "cat": "comp", "tier": 3, "cost": 900, "stats": {"agi": 10.0},
		"lore": "La bête ne l'a pas donnée de bon cœur."},
	{"id": "sceptre", "name": "Sceptre d'augure", "cat": "comp", "tier": 3, "cost": 900, "stats": {"int": 10.0},
		"lore": "Il vibre avant l'orage, et avant les mauvaises nouvelles."},
	{"id": "larme", "name": "Larme d'étoile", "cat": "comp", "tier": 3, "cost": 1300, "stats": {"str": 7.0, "agi": 7.0, "int": 7.0},
		"lore": "Tombée du ciel une nuit sans lune, encore tiède au matin."},

	# --- Force ---------------------------------------------------------------------------------
	{"id": "brassard", "name": "Brassard du bûcheron", "cat": "str", "recipe": ["fer", "diademe"], "recette": 120,
		"stats": {"str": 6.0, "agi": 3.0, "int": 3.0, "regen": 1.0},
		"lore": "Le cuir a pris la forme du bras, et le bras celle de la cognée."},
	{"id": "cognee", "name": "Cognée du défricheur", "cat": "str", "recipe": ["sword", "ruby", "anneau"], "recette": 275,
		"stats": {"ad": 16.0, "hp": 200.0, "regen": 2.0},
		"passive": {"id": "cleave", "name": "Fauchage", "pct": 0.35, "radius": 3.2,
			"text": "Les attaques de mêlée infligent aussi 35 % de leurs dégâts aux ennemis autour de la cible."},
		"lore": "Elle a ouvert des clairières ; elle ouvrira bien une mêlée."},
	{"id": "maillet", "name": "Maillet du carrier", "cat": "str", "recipe": ["masse", "sword"], "recette": 300,
		"stats": {"str": 10.0, "ad": 15.0},
		"passive": {"id": "bash", "name": "Commotion", "chance": 0.2, "chance_ranged": 0.1, "stun": 0.9, "damage": 40.0, "cooldown": 2.5,
			"text": "20 % de chances à l'impact (10 % à distance) d'étourdir 0,9 s et d'infliger 40 dégâts. Recharge 2,5 s."},
		"lore": "Ce qui fend le granit fend aussi les heaumes."},
	{"id": "haubert", "name": "Haubert du croisé", "cat": "str", "recipe": ["mail", "ruby", "fer"], "recette": 280,
		"stats": {"armor": 24.0, "hp": 200.0, "str": 4.0},
		"passive": {"id": "block", "name": "Garde haute", "amount": 14.0,
			"text": "Chaque attaque subie perd 14 dégâts (la moitié du coup au plus)."},
		"lore": "Béni trois fois, cabossé cent fois, jamais percé."},
	{"id": "heart", "name": "Cœur de géant", "cat": "str", "recipe": ["masse", "ruby", "ruby"], "recette": 400,
		"stats": {"str": 12.0, "hp": 420.0},
		"passive": {"id": "giant", "name": "Sang épais", "pct": 0.015, "delay": 5.0,
			"text": "Hors combat (5 s sans subir de dégâts), rend 1,5 % des PV max par seconde."},
		"lore": "Il bat encore, lentement, comme un tambour sous la montagne."},

	# --- Agilité -------------------------------------------------------------------------------
	{"id": "bandeau", "name": "Bandeau du rôdeur", "cat": "agi", "recipe": ["plume", "diademe"], "recette": 120,
		"stats": {"str": 3.0, "agi": 6.0, "int": 3.0, "ad": 3.0},
		"lore": "Noué serré, il garde la sueur des yeux et les doutes de la tête."},
	{"id": "masque", "name": "Masque du loup", "cat": "agi", "recipe": ["sword", "gants"], "recette": 400,
		"stats": {"ad": 12.0, "as": 0.12},
		"passive": {"id": "lifesteal", "name": "Morsure", "pct": 0.1,
			"text": "Les attaques rendent 10 % des dégâts infligés en PV."},
		"active": {"id": "frenzy", "name": "Frénésie", "cooldown": 25.0, "mana": 25.0, "aim": "self", "duration": 5.0, "as": 0.4, "ms": 0.1, "vulnerability": 1.15,
			"text": "5 s : +40 % de vitesse d'attaque et +10 % de vitesse, mais +15 % de dégâts subis."},
		"lore": "Derrière le masque, on ne sait plus très bien qui mord."},
	{"id": "cape", "name": "Cape de brume", "cat": "agi", "recipe": ["griffe", "mail"], "recette": 230,
		"stats": {"agi": 10.0, "armor": 18.0},
		"passive": {"id": "evasion", "name": "Insaisissable", "chance": 0.18,
			"text": "18 % de chances d'esquiver une attaque."},
		"lore": "Tissée un matin d'automne ; les lames y cherchent encore leur cible."},
	{"id": "croc", "name": "Croc de vouivre", "cat": "agi", "recipe": ["sword", "sword", "gants"], "recette": 500,
		"stats": {"ad": 26.0, "as": 0.12},
		"passive": {"id": "crit", "name": "Coup fatal", "chance": 0.2, "mult": 1.75,
			"text": "20 % de chances d'infliger 175 % des dégâts d'une attaque (hors bâtiments)."},
		"lore": "Il garde un peu du venin, et beaucoup de la rancune."},
	{"id": "jumelles", "name": "Lames jumelles", "cat": "agi", "recipe": ["griffe", "gants", "gants"], "recette": 600,
		"stats": {"agi": 14.0, "as": 0.28},
		"passive": {"id": "flurry", "name": "Rafale", "every": 4, "pct": 0.6,
			"text": "Une attaque sur quatre frappe une seconde fois (60 % des dégâts)."},
		"lore": "Forgées dans la même coulée, elles ne supportent pas d'être séparées."},

	# --- Intelligence --------------------------------------------------------------------------
	{"id": "talisman", "name": "Talisman du novice", "cat": "int", "recipe": ["grimoire", "diademe"], "recette": 120,
		"stats": {"str": 3.0, "agi": 3.0, "int": 6.0, "mregen": 1.0},
		"lore": "Le premier sortilège qu'on réussit, on le garde autour du cou."},
	{"id": "encensoir", "name": "Encensoir des veilleurs", "cat": "int", "recipe": ["orb", "fiole"], "recette": 275,
		"stats": {"mana": 200.0, "mregen": 2.0},
		"passive": {"id": "mana_aura", "name": "Recueillement", "amount": 2.0, "radius": 12.0,
			"text": "Aura : les héros alliés proches (vous compris) regagnent +2 mana par seconde."},
		"lore": "Sa fumée tient les veilleurs éveillés, et les esprits tranquilles."},
	{"id": "codex", "name": "Codex des braises", "cat": "int", "recipe": ["sceptre", "grimoire"], "recette": 350,
		"stats": {"int": 14.0},
		"passive": {"id": "spell_amp", "name": "Embrasement", "pct": 0.15,
			"text": "Vos sorts, tourelles et pièges infligent 15 % de dégâts en plus."},
		"lore": "On le lit avec des gants, et jamais près des rideaux."},
	{"id": "ronces", "name": "Sceptre des ronces", "cat": "int", "recipe": ["sceptre", "orb"], "recette": 350,
		"stats": {"int": 10.0, "mana": 200.0, "mregen": 1.0},
		"active": {"id": "snare", "name": "Entrave", "cooldown": 30.0, "mana": 70.0, "aim": "point", "range": 9.0, "duration": 2.0, "damage": 80.0,
			"text": "Des ronces immobilisent 2 s le héros ennemi visé (portée 9) et lui infligent 80 dégâts."},
		"lore": "Planté en terre, il prend racine. Pointé sur un homme, aussi."},
	{"id": "couronne", "name": "Couronne de l'archimage", "cat": "int", "recipe": ["larme", "sceptre", "fiole"], "recette": 325,
		"stats": {"str": 7.0, "agi": 7.0, "int": 18.0, "mregen": 2.5},
		"passive": {"id": "cdr", "name": "Clairvoyance", "pct": 0.2,
			"text": "Vos sorts se rechargent 20 % plus vite."},
		"lore": "Elle pèse peu ; ce sont les secrets qu'elle garde qui courbent la nuque."},

	# --- Divers --------------------------------------------------------------------------------
	{"id": "errant", "name": "Bottes de l'errant", "cat": "misc", "recipe": ["boots", "gants"], "recette": 200,
		"stats": {"ms": 1.2, "as": 0.12}, "toggle_attr": 6.0,
		"active": {"id": "toggle", "name": "Changer de pas", "cooldown": 0.0, "mana": 0.0, "aim": "self",
			"text": "+6 à un attribut au choix : l'activer passe de Force à Agilité, puis à Intelligence."},
		"lore": "Elles connaissent tous les chemins, et s'accommodent de chacun."},
	{"id": "scapulaire", "name": "Scapulaire de l'exorciste", "cat": "misc", "recipe": ["ruby", "anneau"], "recette": 325,
		"stats": {"hp": 180.0, "regen": 2.5},
		"passive": {"id": "spell_resist", "name": "Conjuration", "pct": 0.25,
			"text": "Réduit de 25 % les dégâts des sorts subis."},
		"lore": "Deux carrés de laine et une prière : les maléfices s'y prennent les pieds."},
	{"id": "reliquaire", "name": "Reliquaire du pèlerin", "cat": "misc", "recipe": ["diademe", "anneau", "mail"], "recette": 325,
		"stats": {"str": 3.0, "agi": 3.0, "int": 3.0, "regen": 2.0, "armor": 18.0},
		"active": {"id": "blessing", "name": "Bénédiction", "cooldown": 45.0, "mana": 80.0, "aim": "self", "radius": 8.0, "heal": 150.0, "heal_pct": 0.08,
			"text": "Soigne les héros alliés proches (vous compris) de 150 PV + 8 % de leurs PV max."},
		"lore": "On ne sait plus quel saint y repose, mais il veille encore."},
	{"id": "passage", "name": "Pierre de passage", "cat": "misc", "recipe": ["plume", "grimoire"], "recette": 900,
		"stats": {"agi": 4.0, "int": 4.0},
		"active": {"id": "blink", "name": "Passage", "cooldown": 14.0, "mana": 40.0, "aim": "point", "range": 8.0, "lock": 3.0,
			"text": "Vous transporte jusqu'à 8 m vers le curseur. Inutilisable 3 s après avoir été blessé par un héros."},
		"lore": "Un galet troué : on y regarde un lieu, et l'on y est."},
	{"id": "lanterne", "name": "Lanterne de guet", "cat": "misc", "cost": 150, "stats": {}, "charges": 2,
		"active": {"id": "ward", "name": "Planter", "cooldown": 1.0, "mana": 0.0, "aim": "point", "range": 6.0, "radius": 14.0, "duration": 180.0,
			"text": "Plante une lanterne jusqu'à 6 m vers le curseur : elle éclaire le brouillard alentour pendant 3 min, invisible pour l'adversaire. 3 lanternes au plus par équipe."},
		"lore": "Les guetteurs la plantent au carrefour et s'en vont : elle veille pour eux."},
	{"id": "cierge", "name": "Cierge de vérité", "cat": "misc", "cost": 100, "stats": {}, "charges": 2,
		"active": {"id": "sentry", "name": "Planter", "cooldown": 1.0, "mana": 0.0, "aim": "point", "range": 6.0, "radius": 9.0, "duration": 180.0,
			"text": "Plante un cierge jusqu'à 6 m vers le curseur : pendant 3 min, il révèle les lanternes et cierges adverses à 9 m, là où votre équipe voit. Une balise révélée tombe en 3 attaques de héros (50 pièces d'or). Invisible, sans vision. 3 cierges au plus par équipe."},
		"lore": "Sa flamme est froide, et l'ombre n'y tient pas ses secrets."},
	{"id": "blade", "name": "Lame du vaillant", "cat": "misc", "recipe": ["larme", "sword", "gants"], "recette": 450,
		"stats": {"str": 8.0, "agi": 8.0, "int": 8.0, "ad": 22.0, "as": 0.12},
		"passive": {"id": "sunder", "name": "Brise-garde", "mult": 1.08, "duration": 3.0,
			"text": "Vos attaques exposent la cible : elle subit 8 % de dégâts en plus pendant 3 s."},
		"lore": "Elle ne quitte le fourreau que pour les causes justes, et les gagne."},
]

static var _list: Array[Dictionary] = []
static var _by_id := {}
static var _used_in := {}


## Construit le catalogue : prix total et ligne de stats de chaque objet, index des usages.
static func _build() -> void:
	if not _list.is_empty():
		return
	for raw: Dictionary in DATA:
		var it := raw.duplicate(true)
		_by_id[it.id] = it
		_list.append(it)
	for it in _list:
		if it.has("recipe"):
			var total := int(it.recette)
			for cid: String in it.recipe:
				total += int(_by_id[cid].cost)
				if not _used_in.has(cid):
					_used_in[cid] = []
				if not (_used_in[cid] as Array).has(it.id):
					(_used_in[cid] as Array).append(it.id)
			it.cost = total
		it.desc = stats_text(it)
		if it.desc == "" and it.has("charges"):
			it.desc = "%d usages" % int(it.charges)


## Tous les objets, dans l'ordre du registre.
static func all() -> Array[Dictionary]:
	_build()
	return _list


static func get_item(id: String) -> Dictionary:
	_build()
	return _by_id.get(id, {})


static func in_category(cat: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for it in all():
		if it.cat == cat:
			out.append(it)
	return out


static func is_component(it: Dictionary) -> bool:
	return not it.has("recipe")


## Identifiants des objets qui se construisent avec le composant `id`.
static func used_in(id: String) -> Array:
	_build()
	return _used_in.get(id, [])


## Attribut que sert l'objet ("str", "agi", "int"), ou "" s'il est neutre.
static func attribute_of(it: Dictionary) -> String:
	if ATTRS.has(String(it.cat)):
		return it.cat
	var best := ""
	var count := 0
	for a in ATTRS:
		if it.stats.has(a):
			best = a
			count += 1
	return best if count == 1 else ""


## Prix de revente ; un consommable entamé se revend au prorata des usages restants.
static func sell_price(it: Dictionary) -> int:
	var price := float(it.cost) * SELL_RATIO
	var full := int(get_item(String(it.id)).get("charges", 0))
	if full > 0:
		price *= float(it.get("charges", full)) / full
	return int(price)


## Ligne de stats lisible : « +10 Force, +15 dégâts ».
static func stats_text(it: Dictionary) -> String:
	var s: Dictionary = it.stats
	var parts: PackedStringArray = []
	if s.has("str") and s.has("agi") and s.has("int") and s.str == s.agi and s.agi == s["int"]:
		parts.append("+%d tous attributs" % int(s.str))
	else:
		# attribut dominant d'abord
		var order := ATTRS.duplicate()
		order.sort_custom(func(a: String, b: String) -> bool: return float(s.get(a, 0.0)) > float(s.get(b, 0.0)))
		for a: String in order:
			if s.has(a):
				parts.append("+%d %s" % [int(s[a]), ATTR_NAMES[a]])
	if it.has("toggle_attr"):
		parts.append("+%d à un attribut" % int(it.toggle_attr))
	if s.has("ad"):
		parts.append("+%d dégâts" % int(s.ad))
	if s.has("as"):
		parts.append("+%d %% vit. d'attaque" % int(round(float(s["as"]) * 100.0)))
	if s.has("armor"):
		parts.append("+%d armure" % int(s.armor))
	if s.has("hp"):
		parts.append("+%d PV" % int(s.hp))
	if s.has("regen"):
		parts.append("+%s PV/s" % _num(s.regen))
	if s.has("mana"):
		parts.append("+%d mana" % int(s.mana))
	if s.has("mregen"):
		parts.append("+%s mana/s" % _num(s.mregen))
	if s.has("ms"):
		parts.append("+%s vitesse" % _num(s.ms))
	return ", ".join(parts)


## Nombre à la française : entier si possible, sinon une décimale avec virgule.
static func _num(v: float) -> String:
	if is_equal_approx(v, roundf(v)):
		return "%d" % int(roundf(v))
	return ("%.1f" % v).replace(".", ",")


# --- Achat ------------------------------------------------------------------------------------

## Plan d'achat de `it` pour une besace contenant les objets `owned_ids`.
## Renvoie {price, use (indices de la besace consommés), missing (ids des composants à payer), slots (taille finale)}.
static func purchase_plan(it: Dictionary, owned_ids: Array) -> Dictionary:
	if is_component(it):
		return {"price": int(it.cost), "use": [], "missing": [it.id], "slots": owned_ids.size() + 1}
	var use: Array[int] = []
	var missing: Array[String] = []
	var price := int(it.recette)
	for cid: String in it.recipe:
		var found := -1
		for k in owned_ids.size():
			if owned_ids[k] == cid and not use.has(k):
				found = k
				break
		if found >= 0:
			use.append(found)
		else:
			missing.append(cid)
			price += int(get_item(cid).cost)
	return {"price": price, "use": use, "missing": missing, "slots": owned_ids.size() - use.size() + 1}
