class_name Hero
extends Unit
## Base commune des héros : niveaux (25), points de compétence et rangs des sorts, or, objets, mana, sorts,
## rappel et réapparition.
## Chaque personnage (ex. Archer) hérite de cette classe et définit ses sorts.

signal leveled_up(new_level: int)
signal skill_learned(slot: int)

const MAX_LEVEL := 25
const MAX_ITEMS := 6
const RECALL_TIME := 6.0
const DEATH_GOLD_PER_LEVEL := 30.0 ## or non fiable perdu à la mort, par niveau
const BUYBACK_BASE := 100.0
const BUYBACK_PER_LEVEL_SQ := 1.5
const BUYBACK_PER_SECOND := 0.25
const BUYBACK_COOLDOWN := 300.0
const DENY_MINION_HP := 0.5 ## un sbire allié peut être achevé sous cette fraction de sa vie
const DENY_TOWER_HP := 0.1 ## une tour alliée, sous cette fraction

var color := Color(0.9, 0.9, 0.9)
## Pair réseau qui commande ce héros (0 : un bot ; 1 : l'hôte, ou le joueur en solo).
var controller_peer := 0
## Identifiant du personnage (voir Game.HEROES), posé par Game.create_hero.
var hero_id := ""
var lane := "mid"
var jungler := false ## coureur des bois de son équipe : vit en forêt, du côté de sa voie (voir LaneDraft)
var level := 1
var xp := 0.0
var gold := 500.0
## Or fiable (compris dans `gold`) : primes de héros, d'assistance, de bâtiments et de monstres
## épiques. Il n'est jamais perdu à la mort ; les achats puisent d'abord dans l'or non fiable
## (sbires, monstres, revenu passif, ventes).
var reliable_gold := 0.0
var denies := 0
var buyback_ready_at := 0.0 ## Game.time à partir duquel le rachat est de nouveau possible
var mana := 300.0
var max_mana := 300.0
var mana_regen := 4.0
var kills := 0
var deaths := 0
var assists := 0
var cs := 0
var respawn_left := 0.0
## Dégâts infligés (bilan de fin de partie et tests) : à tous, aux héros, et par des sorts.
var damage_dealt := 0.0
var hero_damage_dealt := 0.0
var spell_damage_dealt := 0.0
var recall_left := 0.0
var attack_moving := false
var _auto_acquired := false ## la cible a été prise d'office à l'arrêt, pas ordonnée par le joueur
var _traced_held := 0 ## derniers états subis notés au journal de diagnostic
var _traced_target: Unit = null ## dernière cible notée au journal de diagnostic
var attack_move_goal := Vector3.ZERO
## Besace : une copie de la fiche de chaque objet (voir Items), avec son état propre :
## `cd` / `cd_max` (recharge de l'actif) et `mode` (attribut choisi des Bottes de l'errant).
var items: Array[Dictionary] = []
var bonus := {"hp": 0.0, "ad": 0.0, "armor": 0.0, "as": 0.0, "ms": 0.0, "mana": 0.0, "regen": 0.0, "mregen": 0.0,
	"str": 0.0, "agi": 0.0, "int": 0.0}
## Passifs uniques apportés par les objets : identifiant -> paramètres (voir Items).
var passives := {}
## Sorts : {id, name, desc, cooldown, mana, cd, range, aim, icon, ranks, scale, tip, ult…}
##   aim : forme de l'indicateur de visée : "line" (avec width), "cone" (avec angle en degrés),
##         "dash", "area" (avec radius), "self" (lancé aussitôt, sans visée).
##   mobility : true pour un déplacement (impossible quand le héros est immobilisé).
##   passive : true pour un sort passif (jamais lancé : ses rangs règlent un effet permanent).
##   stealth : true pour un sort qui ne rompt pas l'invisibilité.
##   icon : pictogramme dessiné dans le panneau du héros (voir HeroPanel._draw_icon).
##   ult : true pour l'ultime (3 rangs, aux niveaux 6, 11 et 16) ; sinon 4 rangs (niveaux 1, 3, 5, 7 au plus tôt).
##   rank : rang appris (0 : pas encore appris, le sort ne se lance pas). Posé par _init_ranks.
##   ranks : valeur -> tableau par rang (ex. "damage": [85, 150, 210, 275]). Les clés "cooldown", "mana",
##           "range", "radius", "width" et "angle" recopient au rang courant le champ du même nom.
##   scale : valeur -> part qui suit le héros : {"lvl": par niveau au-delà du 1er, "ad": × dégâts d'attaque,
##           "sp": × puissance des sorts, "hp": × PV max} (voir spell_value).
##   tip : lignes de l'infobulle : [libellé, clé, format] ; format "%" (fraction), "s" (secondes),
##         "x" (multiplicateur en %), "m" (mètres) ou "" (nombre entier).
var abilities: Array[Dictionary] = []
## Don inné du héros, hors des quatre sorts et sans rang : {name, desc, icon}. Vide : aucun.
var innate := {}
## Bonus temporaires : stat -> [valeur, fin]. "ad" (plat), "as" et "ms" (fractions), "armor" (plat).
## Les bonus des objets ont leur propre clé ("as:item") et s'ajoutent à ceux des sorts.
var buffs := {}
## Points de compétence à dépenser (un par niveau, celui du niveau 1 compris).
var skill_points := 1
## Rang de la ligne « Bonus d'attributs » (0 à STAT_MAX_RANK).
var stat_rank := 0
## Ordre d'apprentissage de l'IA : "q", "w", "e", "r" ou "s" (bonus d'attributs), un par niveau.
## Par défaut : sort principal (Q) monté en premier, ultime aux niveaux 6, 11 et 16, attributs en dernier.
var bot_skill_order: Array[String] = ["q", "w", "q", "e", "q", "r", "q", "w", "w", "w", "r", "e", "e", "e", "s",
	"r", "s", "s", "s", "s", "s", "s", "s", "s", "s"]
## Plan d'achat de l'IA : objets à posséder, dans l'ordre (elle achète leurs composants un à un).
var bot_build: Array[String] = ["boots", "brassard", "cognee", "errant", "maillet", "haubert", "heart"]

# --- Attributs ---------------------------------------------------------------
# Force : PV et régénération. Agilité : armure et vitesse d'attaque. Intelligence : mana et
# régénération de mana. Chaque point de l'attribut principal donne aussi +1 dégât.
const HP_PER_STR := 18.0
const REGEN_PER_STR := 0.05
const ARMOR_PER_AGI := 0.4
const AS_PER_AGI := 0.007 ## fraction de la vitesse d'attaque de base
const MANA_PER_INT := 12.0
const MREGEN_PER_INT := 0.06

var stealth_time := 0.0 ## invisibilité restante (voir enter_stealth)
var ambush_bonus := 0.0 ## dégâts ajoutés à l'attaque qui rompt l'invisibilité
var _ambush_pending := 0.0
var _stealth_shown := false
var primary := "str" ## attribut principal : "str", "agi" ou "int"
var base_str := 18.0
var str_per_level := 2.0
var base_agi := 16.0
var agi_per_level := 2.0
var base_int := 15.0
var int_per_level := 1.6
var strength := 18.0 ## valeurs courantes (niveaux et objets compris)
var agility := 16.0
var intellect := 15.0

# Statistiques au niveau 1 (attributs de base compris) et croissance propre par niveau, qui
# s'ajoute à celle des attributs (surchargées par chaque personnage).
var base_hp := 600.0
var hp_per_level := 50.0
var base_ad := 55.0
var base_armor := 20.0
var armor_per_level := 2.0
var base_as := 0.7
var as_growth := 0.005 ## fraction de base_as par niveau
var base_mana := 300.0
var mana_per_level := 14.0
var base_ms := 6.5

var last_damage_time := -100.0 ## dernier dégât subi
var last_hero_damage_time := -100.0 ## dernier dégât subi d'un héros
var aura_mana_regen := 0.0 ## mana/s reçu d'une aura alliée (Encensoir des veilleurs)
var _aura_timer := 0.0
var _bash_ready_at := 0.0
var _flurry_count := 0
var _is_bot := -1 ## 1 si une IA pilote ce héros (déterminé au premier besoin)

var _recall_fx: RecallFx = null


func _init() -> void:
	kind = Kind.HERO
	radius = 0.6
	height = 2.0
	think_interval = 0.15
	vision_radius = 13.0
	apply_character_scale()


func _ready() -> void:
	_init_ranks()
	recalc_stats()
	super._ready()
	mana = max_mana


## Anneau vert du héros du joueur (présentation : posé par main.gd sur Game.local_hero).
func add_local_marker() -> void:
	var ring := TorusMesh.new()
	ring.inner_radius = 0.85
	ring.outer_radius = 1.0
	var mi := _add_mesh(ring, Color(0.3, 1.0, 0.4), Vector3(0, 0.12, 0), 1.5, self)
	mi.scale = Vector3(visual_scale, 0.2, visual_scale)


func net_desc() -> Dictionary:
	return {"k": "hero", "hero": hero_id, "team": team, "lane": lane, "name": display_name, "color": color,
		"peer": controller_peer}


## Un humain commande ce héros (en solo : le joueur ; en réseau : un pair).
func is_human() -> bool:
	return controller_peer != 0


## Change de commandant : pair humain, ou 0 pour un bot (le cache de is_bot est invalidé).
func _obeys_orders_only() -> bool:
	return is_human()


func set_controller(peer: int) -> void:
	controller_peer = peer
	_is_bot = -1


func _physics_process(delta: float) -> void:
	if stealth != _stealth_shown:
		_stealth_shown = stealth
		_show_stealth(stealth)
	if not simulated:
		return
	gold += Game.PASSIVE_GOLD * delta
	if stealth_time > 0.0:
		stealth_time -= delta
		if stealth_time <= 0.0 or dead:
			break_stealth()
	if dead:
		respawn_left -= delta
		if respawn_left <= 0.0:
			respawn()
		return
	mana = minf(max_mana, mana + (mana_regen + aura_mana_regen) * delta)
	for a in abilities:
		a.cd = maxf(0.0, a.cd - delta)
	_process_items(delta)
	if buffs.has("armor") and Game.time >= buffs.armor[1]:
		buffs.erase("armor")
		recalc_stats()
	if recall_left > 0.0:
		_process_recall(delta)
	super._physics_process(delta)
	if self == Game.local_hero and (moving or target != null):
		# Diagnostic : trajet du héros, une fois par seconde tant qu'il marche ou combat.
		InputTrace.log_every("trajet", 1000, "trajet : héros en %s, en marche %s vers %s, cible %s" % [
			InputTrace.v(global_position), moving, InputTrace.v(move_goal),
			("%s à %.1f m" % [target.display_name, flat_distance(target)]) if target != null else "aucune"])
	if self == Game.local_hero:
		# Diagnostic : états subis pendant lesquels le héros n'obéit pas (étourdi, immobilisé, bond).
		var held := (1 if stun_time > 0.0 else 0) | (2 if root_time > 0.0 else 0) | (4 if busy_time > 0.0 else 0)
		if held != _traced_held:
			_traced_held = held
			InputTrace.log("état du héros : étourdi %.2f s, immobilisé %.2f s, occupé %.2f s | héros en %s" % [
				maxf(stun_time, 0.0), maxf(root_time, 0.0), maxf(busy_time, 0.0), InputTrace.v(global_position)])
	if self == Game.local_hero and target != _traced_target:
		# Diagnostic : toute prise ou perte de cible du héros du joueur (la poursuite le déplace).
		_traced_target = target
		InputTrace.log("cible du héros%s : %s | héros en %s, en marche %s vers %s" % [" (prise d'office)" if _auto_acquired and target != null else "",
			("%s à %.1f m" % [target.display_name, flat_distance(target)]) if target != null else "aucune",
			InputTrace.v(global_position), moving, InputTrace.v(move_goal)])


# --- Invisibilité ------------------------------------------------------------

## Rend le héros invisible `duration` s : l'adversaire ne le voit plus, sauf près d'une tour, d'un
## donjon ou d'un cierge de vérité. Attaquer ou lancer un sort rompt le voile ; l'attaque qui le
## rompt inflige `bonus` dégâts de plus.
func enter_stealth(duration: float, bonus := 0.0) -> void:
	stealth = true
	stealth_time = duration
	ambush_bonus = bonus
	target = null
	attack_moving = false


func break_stealth() -> void:
	stealth = false
	stealth_time = 0.0


func _on_attack_start() -> void:
	if stealth:
		_ambush_pending = ambush_bonus
		break_stealth()


## Silhouette translucide tant que le héros est invisible (pour ceux qui le voient malgré tout).
func _show_stealth(on: bool) -> void:
	if body == null:
		return
	for n in body.find_children("*", "MeshInstance3D", true, false):
		(n as MeshInstance3D).transparency = 0.65 if on else 0.0


func _think() -> void:
	if recall_left > 0.0:
		return
	if is_bot():
		_bot_use_items()
	if attack_moving:
		if not is_valid_target(target):
			target = Game.closest_unit(global_position, 8.0, _auto_target_filter)
			if target == null:
				if flat_dist_to(attack_move_goal) < 1.0:
					attack_moving = false
				elif not moving or move_goal.distance_to(attack_move_goal) > 0.5:
					_set_move(attack_move_goal)
	elif is_human() and target == null and not moving and not stealth:
		# À l'arrêt, le héros attaque tout seul l'ennemi le plus proche à portée.
		target = Game.closest_unit(global_position, attack_range + radius, _auto_target_filter)
		_auto_acquired = target != null


## Une cible prise d'office (héros à l'arrêt) n'est jamais poursuivie : dès qu'elle sort de portée,
## le héros la lâche et reste où le joueur l'a laissé. Sans cela il suivait un ennemi qui se
## repliait jusque sous ses tours, sans le moindre ordre, et repartait après chaque déplacement.
func _process_combat(delta: float) -> void:
	if target == null:
		_auto_acquired = false
	elif _auto_acquired and is_valid_target(target) and flat_distance(target) > attack_range + radius + target.radius:
		if self == Game.local_hero:
			InputTrace.log("cible prise d'office lâchée (hors de portée, pas de poursuite) : %s" % target.display_name)
		target = null
		_auto_acquired = false
		return
	super._process_combat(delta)


func _auto_target_filter(u: Unit) -> bool:
	return u.team != team and u.team != Game.NEUTRAL and u.targetable and not u.invulnerable and u.visible_to[team]


# --- Ordres ----------------------------------------------------------------

func command_move(pos: Vector3) -> void:
	target = null
	attack_moving = false
	_set_move(Game.snap_to_nav(pos))


func command_attack(u: Unit) -> void:
	attack_moving = false
	_auto_acquired = false
	if is_valid_target(u):
		target = u


func command_attack_move(pos: Vector3) -> void:
	target = null
	attack_moving = true
	attack_move_goal = Game.snap_to_nav(pos)
	_set_move(attack_move_goal)


func command_stop() -> void:
	target = null
	attack_moving = false
	stop_moving()


# --- Sorts -----------------------------------------------------------------

func can_cast(i: int) -> bool:
	if i < 0 or i >= abilities.size() or dead or busy_time > 0.0 or stun_time > 0.0:
		return false
	var a := abilities[i]
	if a.get("passive", false):
		return false
	if a.get("mobility", false) and root_time > 0.0:
		return false
	return int(a.rank) >= 1 and a.cd <= 0.0 and mana >= a.mana


func cast(i: int, point: Vector3) -> bool:
	if not can_cast(i):
		return false
	var a := abilities[i]
	var dir := point - global_position
	dir.y = 0.0
	var dist := dir.length()
	if dist < 0.01:
		dir = body.transform.basis.z
	dir = dir.normalized()
	cancel_recall()
	face(global_position + dir)
	NetEvents.actor_team = team
	var cast_ok := _cast_ability(String(a.id), dir, dist, point)
	NetEvents.actor_team = -1
	if not cast_ok:
		return false
	a.cd = a.cooldown * Game.PACE_COOLDOWN * (1.0 - passive_value("cdr", "pct"))
	mana -= a.mana
	if not a.get("stealth", false):
		break_stealth() # lancer un autre sort rompt l'invisibilité
	return true


## Vrai tant que le don inné agit (son insigne s'allume dans le panneau du héros).
func innate_active() -> bool:
	return false


## Vrai tant que le sort `_slot` est une bascule engagée (position couchée du Sniper) : son
## alvéole reste allumée dans le panneau du héros.
func ability_engaged(_slot: int) -> bool:
	return false


## Court repère affiché sur l'alvéole du sort `_slot` (chance en cours d'un passif…), ou "".
func ability_badge(_slot: int) -> String:
	return ""


## Démo des effets (--fx-demo) : montre sur `_dummy` le sort passif du héros, qui ne se lance pas.
func demo_passive(_dummy: Hero) -> void:
	pass


## Effet propre à chaque sort : surchargé par le personnage. Renvoie false si le sort n'a pas eu lieu.
func _cast_ability(_id: String, _dir: Vector3, _dist: float, _point: Vector3) -> bool:
	return false


## Les sorts touchent les ennemis (monstres compris) mais pas les bâtiments.
func ability_can_hit(u: Unit) -> bool:
	return u.team != team and u.kind != Kind.TOWER and u.kind != Kind.NEXUS and u.targetable and not u.invulnerable


## Indice du sort d'identifiant `id`, ou -1.
func ability_index(id: String) -> int:
	for i in abilities.size():
		if abilities[i].id == id:
			return i
	return -1


## Lance le sort `id` (raccourci pour l'IA).
func cast_id(id: String, point: Vector3) -> bool:
	return cast(ability_index(id), point)


func can_cast_id(id: String) -> bool:
	return can_cast(ability_index(id))


# --- Rangs des sorts et points de compétence --------------------------------
# Un point par niveau. Les sorts de base ont 4 rangs : le rang n s'apprend au niveau 2n - 1 au plus
# tôt (1, 3, 5, 7). L'ultime a 3 rangs, aux niveaux 6, 11 et 16. La ligne « Bonus d'attributs »
# (indice STAT_SLOT) a 10 rangs de +2 Force, +2 Agilité et +2 Intelligence. Total : 4 × 3 + 3 + 10 = 25.

const BASIC_RANKS := 4
const ULT_RANKS := 3
const ULT_LEVELS: Array[int] = [6, 11, 16]
const STAT_SLOT := 4
const STAT_MAX_RANK := 10
const STAT_PER_RANK := 2.0
## Clés des rangs recopiées dans le champ du même nom du sort (lu par l'interface et la visée).
const RANKED_FIELDS: Array[String] = ["cooldown", "mana", "range", "radius", "width", "angle"]


func _init_ranks() -> void:
	for a in abilities:
		if not a.has("rank"):
			a.rank = 0
		_apply_rank(a)


## Recopie les valeurs du rang courant (au moins le rang 1, pour l'aperçu d'un sort pas encore appris).
func _apply_rank(a: Dictionary) -> void:
	var ranks: Dictionary = a.get("ranks", {})
	for key in RANKED_FIELDS:
		if ranks.has(key):
			var t: Array = ranks[key]
			a[key] = float(t[clampi(int(a.get("rank", 0)) - 1, 0, t.size() - 1)])


func is_ult(slot: int) -> bool:
	return slot >= 0 and slot < abilities.size() and bool(abilities[slot].get("ult", false))


func max_rank(slot: int) -> int:
	if slot == STAT_SLOT:
		return STAT_MAX_RANK
	return ULT_RANKS if is_ult(slot) else BASIC_RANKS


func rank_of(slot: int) -> int:
	if slot == STAT_SLOT:
		return stat_rank
	if slot < 0 or slot >= abilities.size():
		return 0
	return int(abilities[slot].get("rank", 0))


## Niveau du héros requis pour apprendre le rang `r` (à partir de 1) de la ligne `slot`.
func required_level(slot: int, r: int) -> int:
	if slot == STAT_SLOT:
		return 1
	if is_ult(slot):
		return ULT_LEVELS[clampi(r - 1, 0, ULT_LEVELS.size() - 1)]
	return 2 * r - 1


func can_learn(slot: int) -> bool:
	if skill_points <= 0 or (slot != STAT_SLOT and (slot < 0 or slot >= abilities.size())):
		return false
	var r := rank_of(slot)
	return r < max_rank(slot) and level >= required_level(slot, r + 1)


## Dépense un point de compétence sur la ligne `slot` (0 à 3 : sorts, STAT_SLOT : attributs).
func learn_spell(slot: int) -> bool:
	if not can_learn(slot):
		return false
	skill_points -= 1
	if slot == STAT_SLOT:
		stat_rank += 1
		recalc_stats()
	else:
		var a := abilities[slot]
		a.rank = int(a.rank) + 1
		_apply_rank(a)
	skill_learned.emit(slot)
	return true


## Au moins une ligne peut recevoir un point.
func has_learnable() -> bool:
	for slot in STAT_SLOT + 1:
		if can_learn(slot):
			return true
	return false


## Valeur de `key` pour le sort `id` au rang `r` (rang courant par défaut, au moins 1) :
## valeur du tableau des rangs (ou du champ fixe) plus la part qui suit le héros (voir `scale`).
func spell_value(id: String, key: String, r := -1) -> float:
	var i := ability_index(id)
	if i < 0:
		return 0.0
	return ability_value(abilities[i], key, r)


func ability_value(a: Dictionary, key: String, r := -1) -> float:
	if r < 1:
		r = maxi(int(a.get("rank", 0)), 1)
	var v := 0.0
	var ranks: Dictionary = a.get("ranks", {})
	if ranks.has(key):
		var t: Array = ranks[key]
		v = float(t[clampi(r - 1, 0, t.size() - 1)])
	elif a.has(key):
		v = float(a[key])
	var scale: Dictionary = a.get("scale", {})
	if scale.has(key):
		var s: Dictionary = scale[key]
		v += float(s.get("lvl", 0.0)) * (level - 1)
		v += float(s.get("ad", 0.0)) * (attack_damage + buff("ad"))
		v += float(s.get("sp", 0.0)) * spell_power()
		v += float(s.get("hp", 0.0)) * max_hp
	return v


## Puissance des sorts (0 par défaut ; le Mage la tire de sa mana maximale).
func spell_power() -> float:
	return 0.0


## IA : dépense les points selon `bot_skill_order` (puis, à défaut : ultime, sorts, attributs).
func bot_learn() -> void:
	while skill_points > 0:
		var learned := false
		var want := {}
		for s in bot_skill_order:
			want[s] = int(want.get(s, 0)) + 1
			var slot := STAT_SLOT if s == "s" else ability_index(s)
			if rank_of(slot) < int(want[s]) and can_learn(slot):
				learned = learn_spell(slot)
				break
		if not learned:
			for slot in [3, 0, 1, 2, STAT_SLOT]:
				if can_learn(slot):
					learned = learn_spell(slot)
					break
		if not learned:
			return


# --- Bonus temporaires -----------------------------------------------------

## `source` distingue les bonus qui se cumulent ("" : sorts, "item" : objets).
## Part de dégâts en plus contre les monstres neutres (Randonneur). Prise en compte par les bots.
func monster_damage_bonus() -> float:
	return 0.0


func add_buff(stat: String, amount: float, duration: float, source := "") -> void:
	buffs[stat if source == "" else stat + ":" + source] = [amount, Game.time + duration]
	if stat == "armor":
		recalc_stats()


func buff(stat: String) -> float:
	return _buff_value(stat) + _buff_value(stat + ":item")


func _buff_value(key: String) -> float:
	if not buffs.has(key):
		return 0.0
	var b: Array = buffs[key]
	if Game.time >= b[1]:
		buffs.erase(key)
		return 0.0
	return b[0]


func get_attack_damage() -> float:
	return attack_damage + buff("ad")


func get_attack_speed() -> float:
	return attack_speed * Game.PACE_ATTACK * (1.0 + buff("as"))


func get_move_speed() -> float:
	return move_speed * Game.PACE_MOVE * (1.0 + buff("ms")) * (1.0 - slow_amount)


# --- Comportement de l'IA (surchargé par chaque personnage) -----------------
# `bot` est le BotController, `enemy` le héros ennemi visé, `d` la distance, `aim` sa position anticipée.

## Combat contre un héros ennemi : lancer les sorts adaptés.
func bot_fight(_enemy: Hero, _d: float, _aim: Vector3) -> void:
	pass


## Fuite : sorts de mobilité ou de contrôle. `home` est la direction du refuge.
func bot_escape(_threat: Hero, _home: Vector3) -> void:
	pass


## Farm : sorts sur une vague de sbires (si la mana le permet).
func bot_farm(_minion: Unit) -> void:
	pass


## Siège : sorts utiles contre un bâtiment ennemi que l'IA attaque.
func bot_siege(_structure: Unit) -> void:
	pass


## Occasion à saisir hors du combat rapproché, examinée à chaque décision (tir à très longue
## portée…). Renvoie true quand le héros s'en charge : l'IA ne décide alors rien d'autre.
func bot_opportunity() -> bool:
	return false


## Part de PV sous laquelle l'IA bat en retraite. Les héros les plus fragiles partent plus tôt.
func bot_retreat_hp() -> float:
	return 0.2


## En retraite, distance en deçà de laquelle un héros ennemi en vue est un poursuivant : tant
## qu'il y en a un, l'IA ne se rappelle pas.
func bot_threat_range() -> float:
	return 14.0


## L'IA pousse-t-elle jusqu'à la dernière position connue d'un adversaire perdu de vue ?
func bot_pursues() -> bool:
	return true


## Distance d'un adversaire plus fort que soi en deçà de laquelle l'IA se replie.
func bot_backoff_near() -> float:
	return BotController.BACKOFF_NEAR


## Distance du même adversaire en deçà de laquelle l'IA ne revient pas farmer ni tenir le front.
func bot_backoff_safe() -> float:
	return BotController.BACKOFF_SAFE


## Portée à laquelle l'IA engage un combat avec ce héros.
func bot_engage_range() -> float:
	return maxf(attack_range + 6.0, 14.0)


# --- Visuel ----------------------------------------------------------------

## Charge un modèle KayKit animé, garde les accessoires listés et teinte l'équipe rouge.
## `anim_from` : modèle dont on emprunte les animations qui manquent à celui-ci (voir CharacterModel).
func setup_model(file: String, scale_factor: float, keep_meshes: Array, anim_roles: Dictionary, red_tint := 0.0, anim_from := "") -> void:
	var team_c: Color = Game.TEAM_COLORS[team]
	# Fin anneau d'équipe au sol, discret
	var ring := TorusMesh.new()
	ring.inner_radius = 0.66
	ring.outer_radius = 0.72
	_add_mesh(ring, team_c.darkened(0.45), Vector3(0, 0.06, 0), 0.0).scale = Vector3(1, 0.3, 1)
	model = CharacterModel.new("res://assets/characters/%s.glb" % file, scale_factor)
	model.keep.assign(keep_meshes)
	model.roles = anim_roles
	model.anim_source = anim_from
	body.add_child(model)
	if team == Game.RED and red_tint > 0.0:
		model.tint(Color(1.0, 0.25, 0.2), red_tint)


## Bond rapide vers une destination (ramenée sur la zone praticable).
func dash_to(dest: Vector3, duration: float) -> void:
	dest = Game.snap_to_nav(dest)
	stop_moving()
	busy_time = duration
	Effects.trail(self, color, duration)
	var tw := create_tween()
	tw.tween_property(self, "global_position", dest, duration).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


# --- Progression -----------------------------------------------------------

## Expérience pour passer au niveau suivant : 250 au niveau 1, 575 au niveau 6, 1100 au niveau 11,
## 1825 au niveau 16, 3401 au niveau 24 (35 700 en tout pour atteindre le niveau 25).
## Repères (partie 3 contre 3) : niveau 6 vers 5 à 6 min, 11 vers 12 à 14 min, 16 vers 20 min ;
## le niveau 25 n'arrive que dans les longues parties.
func xp_to_next() -> float:
	var l := level - 1
	return 250.0 + 45.0 * l + 4.0 * l * l


func add_xp(amount: float) -> void:
	if level >= MAX_LEVEL:
		return
	xp += amount
	while level < MAX_LEVEL and xp >= xp_to_next():
		xp -= xp_to_next()
		level += 1
		skill_points += 1
		recalc_stats()
		Effects.ring(global_position, 2.5, Color(1.0, 0.9, 0.4), 0.6)
		leveled_up.emit(level)
	if level >= MAX_LEVEL:
		xp = 0.0


func add_gold(amount: float, at: Variant = null, reliable := false) -> void:
	gold += amount
	if reliable:
		reliable_gold += amount
	if at != null:
		owner_text(at, "+%d" % int(amount), Color(1.0, 0.85, 0.2))


func unreliable_gold() -> float:
	return maxf(gold - reliable_gold, 0.0)


## Dépense `amount` : l'or non fiable part en premier, le fiable ensuite.
func spend_gold(amount: float) -> void:
	gold -= amount
	reliable_gold = clampf(reliable_gold, 0.0, maxf(gold, 0.0))


## Or perdu à la mort : 30 par niveau, pris seulement dans l'or non fiable.
func death_gold_loss() -> float:
	return minf(unreliable_gold(), DEATH_GOLD_PER_LEVEL * level)


## Prix du rachat : grandit avec le niveau et la durée de la partie.
func buyback_cost() -> float:
	return BUYBACK_BASE + level * level * BUYBACK_PER_LEVEL_SQ + Game.time * BUYBACK_PER_SECOND


func buyback_cooldown_left() -> float:
	return maxf(buyback_ready_at - Game.time, 0.0)


## Rachat : réapparaît tout de suite à l'église contre de l'or, puis recharge de BUYBACK_COOLDOWN.
## Renvoie un message d'erreur, ou "" en cas de réussite.
func try_buyback() -> String:
	if not dead:
		return "Le rachat n'est possible que mort"
	if buyback_cooldown_left() > 0.0:
		return "Rachat en recharge (%d s)" % int(ceil(buyback_cooldown_left()))
	var cost := buyback_cost()
	if gold < cost:
		return "Il vous manque %d pièces d'or pour le rachat." % int(ceil(cost - gold))
	spend_gold(cost)
	buyback_ready_at = Game.time + BUYBACK_COOLDOWN
	respawn()
	Game.announce_buyback(self)
	return ""


## Refus (deny) : achever son propre sbire sous la moitié de sa vie, ou sa propre tour sous 10 %.
## L'adversaire perd l'or de la victime et une partie de l'expérience (voir Game.on_unit_died).
func can_deny(u: Unit) -> bool:
	if not is_instance_valid(u) or u == self or u.dead or u.team != team or not u.targetable or u.invulnerable:
		return false
	if u.kind == Kind.MINION and not u is Turret:
		return u.hp < u.max_hp * DENY_MINION_HP
	if u.kind == Kind.TOWER:
		return u.hp < u.max_hp * DENY_TOWER_HP
	return false


func is_valid_target(u) -> bool:
	if is_instance_valid(u) and u is Ward:
		# balise adverse : attaquable une fois révélée (voir Ward)
		return not u.dead and u.team != team and u.visible_to[team]
	return super.is_valid_target(u) or (is_instance_valid(u) and u is Unit and can_deny(u))


## Texte flottant réservé au joueur qui commande ce héros (or gagné, attribut choisi) : affiché ici
## s'il s'agit du héros local, envoyé à son seul pair s'il est tenu par un client.
func owner_text(at: Vector3, text: String, color: Color) -> void:
	if self == Game.local_hero:
		NetEvents.mute() # retour local au joueur, pas un effet de jeu
		var actor := NetEvents.actor_team
		NetEvents.actor_team = FogOfWar.FX_ALWAYS # montré même si l'endroit est dans le brouillard
		Effects.floating_text(at, text, color)
		NetEvents.actor_team = actor
		NetEvents.unmute()
	elif controller_peer > 1:
		NetEvents.fx_to_peer(controller_peer, "floating_text", [at, text, color])


## Croissance par niveau : la progression va jusqu'au niveau 25, mais un héros niveau 25 sans
## bonus d'attributs vaut l'ancien niveau 18 (17 niveaux de croissance répartis sur 24).
const LEVEL_GROWTH := 17.0 / 24.0


func recalc_stats() -> void:
	var hp_ratio := hp / max_hp if max_hp > 0.0 else 1.0
	var mana_ratio := mana / max_mana if max_mana > 0.0 else 1.0
	var l := (level - 1) * LEVEL_GROWTH
	var from_stats := STAT_PER_RANK * stat_rank
	strength = base_str + str_per_level * l + from_stats + bonus["str"]
	agility = base_agi + agi_per_level * l + from_stats + bonus.agi
	intellect = base_int + int_per_level * l + from_stats + bonus["int"]
	# Les statistiques de base valent pour les attributs de base : seuls les points gagnés comptent.
	var d_str := strength - base_str
	var d_agi := agility - base_agi
	var d_int := intellect - base_int
	var d_primary := attribute(primary) - base_attribute(primary)
	max_hp = base_hp + hp_per_level * l + HP_PER_STR * d_str + bonus.hp
	attack_damage = base_ad + d_primary + bonus.ad
	armor = base_armor + armor_per_level * l + ARMOR_PER_AGI * d_agi + bonus.armor + buff("armor")
	attack_speed = base_as * (1.0 + as_growth * l + AS_PER_AGI * d_agi) * (1.0 + bonus["as"])
	move_speed = base_ms + bonus.ms
	max_mana = base_mana + mana_per_level * l + MANA_PER_INT * d_int + bonus.mana
	hp_regen = 2.0 + 0.22 * l + REGEN_PER_STR * d_str + bonus.regen
	mana_regen = 4.0 + 0.25 * l + MREGEN_PER_INT * d_int + bonus.mregen
	xp_value = roundi(60.0 + 0.3 * xp_to_next()) # un tiers de niveau environ, pour le tueur et ses alliés
	hp = max_hp * hp_ratio
	mana = max_mana * mana_ratio


func can_shop() -> bool:
	return dead or flat_dist_to(Game.FOUNTAIN_POS[team]) <= Game.FOUNTAIN_RADIUS + 4.0


## Valeur courante de l'attribut `key` ("str", "agi", "int").
func attribute(key: String) -> float:
	match key:
		"agi":
			return agility
		"int":
			return intellect
	return strength


func base_attribute(key: String) -> float:
	match key:
		"agi":
			return base_agi
		"int":
			return base_int
	return base_str


# --- Objets ----------------------------------------------------------------
# Un composant s'achète tel quel. Un objet assemblé s'achète en payant sa recette et les
# composants qui manquent : ceux de la besace sont consommés (voir Items.purchase_plan).

func owned_ids() -> Array:
	var ids := []
	for it in items:
		ids.append(it.id)
	return ids


func count_item(id: String) -> int:
	var n := 0
	for it in items:
		if it.id == id:
			n += 1
	return n


## Plan d'achat de `item` avec la besace actuelle : {price, use, missing, slots}.
func purchase_plan(item: Dictionary) -> Dictionary:
	var plan := Items.purchase_plan(item, owned_ids())
	if item.has("charges") and count_item(String(item.id)) > 0:
		plan.slots = items.size() # consommable : garnit la pile déjà dans la besace
	return plan


func can_buy(item: Dictionary) -> bool:
	var plan := purchase_plan(item)
	return can_shop() and gold >= plan.price and plan.slots <= MAX_ITEMS


## Achète `item` : un composant, ou un objet assemblé (recette et pièces manquantes d'un coup).
## L'objet assemblé prend la place du premier composant consommé.
func buy(item: Dictionary) -> bool:
	if item.is_empty() or not can_shop():
		return false
	var plan := purchase_plan(item)
	if gold < plan.price or plan.slots > MAX_ITEMS:
		return false
	spend_gold(plan.price)
	if item.has("charges"):
		for owned in items:
			if owned.id == item.id:
				owned.charges = int(owned.charges) + int(item.charges)
				return true
	var inst := item.duplicate()
	inst.cd = 0.0
	inst.cd_max = 0.0
	inst.mode = Items.ATTRS.find(primary)
	var used: Array = plan.use
	used.sort()
	var at := items.size() - used.size()
	if not used.is_empty():
		at = used[0]
	for k in range(used.size() - 1, -1, -1):
		items.remove_at(used[k])
	items.insert(mini(at, items.size()), inst)
	_refresh_items()
	return true


## Prochain composant de `item` à acheter séparément (le premier manquant qu'on peut payer et
## loger), ou {} : sert à avancer pièce par pièce vers un objet trop cher pour l'instant.
func next_piece(item: Dictionary) -> Dictionary:
	if Items.is_component(item) or items.size() >= MAX_ITEMS:
		return {}
	for cid: String in purchase_plan(item).missing:
		var comp := Items.get_item(cid)
		if gold >= comp.cost:
			return comp
	return {}


## Revend l'objet de l'emplacement `slot` à moitié prix (à l'église seulement).
func sell(slot: int) -> bool:
	if slot < 0 or slot >= items.size() or not can_shop():
		return false
	gold += Items.sell_price(items[slot])
	items.remove_at(slot)
	_refresh_items()
	return true


## Recalcule les bonus et les passifs à partir de la besace.
func _refresh_items() -> void:
	for k in bonus:
		bonus[k] = 0.0
	passives.clear()
	for it in items:
		for k in it.stats:
			bonus[k] += it.stats[k]
		if it.has("toggle_attr"):
			bonus[Items.ATTRS[int(it.mode)]] += float(it.toggle_attr)
		# passif unique : un seul exemplaire compte
		if it.has("passive") and not passives.has(it.passive.id):
			passives[it.passive.id] = it.passive
	recalc_stats()


func passive_value(id: String, key: String) -> float:
	return float(passives[id][key]) if passives.has(id) else 0.0


func _process_items(delta: float) -> void:
	for it in items:
		if it.cd > 0.0:
			it.cd = maxf(0.0, it.cd - delta)
	# Aura de mana : la meilleure parmi les héros alliés proches (soi compris).
	_aura_timer -= delta
	if _aura_timer <= 0.0:
		_aura_timer = 0.5
		aura_mana_regen = 0.0
		for h in Game.heroes:
			if h.team == team and not h.dead and h.passives.has("mana_aura"):
				var aura: Dictionary = h.passives.mana_aura
				if flat_distance(h) <= float(aura.radius):
					aura_mana_regen = maxf(aura_mana_regen, float(aura.amount))
	if passives.has("giant") and hp < max_hp and Game.time >= last_damage_time + float(passives.giant.delay):
		hp = minf(max_hp, hp + max_hp * float(passives.giant.pct) * delta)


# --- Passifs des objets : accroches du combat (voir Unit.attack_hit / take_damage) -------------

func _modify_damage_dealt(victim: Unit, amount: float, dkind: DamageKind) -> float:
	if dkind == DamageKind.ATTACK and _ambush_pending > 0.0:
		# attaque portée depuis l'invisibilité
		amount += _ambush_pending
		_ambush_pending = 0.0
		Effects.floating_text(victim.global_position + Vector3(0, victim.height * 0.5, 0), "Embuscade", Color(0.8, 0.75, 0.9))
	if dkind == DamageKind.ATTACK:
		var structure := victim.kind == Kind.TOWER or victim.kind == Kind.NEXUS
		if passives.has("crit") and not structure and randf() < float(passives.crit.chance):
			amount *= float(passives.crit.mult)
			NetEvents.if_seen(victim, func() -> void:
				Effects.floating_text(victim.global_position + Vector3(0, victim.height * 0.3, 0), "Coup fatal !", Color(1.0, 0.5, 0.2)))
	elif dkind == DamageKind.SPELL:
		amount *= 1.0 + passive_value("spell_amp", "pct")
	return amount


func _modify_damage_taken(amount: float, source: Unit, dkind: DamageKind) -> float:
	if dkind == DamageKind.ATTACK:
		if passives.has("evasion") and randf() < float(passives.evasion.chance):
			NetEvents.if_seen(self, func() -> void:
				Effects.floating_text(global_position + Vector3(0, height * 0.3, 0), "Esquive", Color(0.75, 1.0, 0.75)))
			return 0.0
		if passives.has("block"):
			amount -= minf(float(passives.block.amount), amount * 0.5)
	elif dkind == DamageKind.SPELL and source != null:
		amount *= 1.0 - passive_value("spell_resist", "pct")
	return amount


func _on_attack_hit(t: Unit, dealt: float) -> void:
	if passives.is_empty():
		return
	var structure := t.kind == Kind.TOWER or t.kind == Kind.NEXUS
	if structure:
		return
	damage_kind = DamageKind.PROC # les dégâts ci-dessous ne redéclenchent ni bonus ni effets
	if passives.has("lifesteal"):
		heal(dealt * float(passives.lifesteal.pct))
	if passives.has("sunder"):
		t.apply_vulnerability(float(passives.sunder.mult), float(passives.sunder.duration))
	if passives.has("bash") and Game.time >= _bash_ready_at:
		var bash: Dictionary = passives.bash
		if randf() < float(bash.chance_ranged if ranged else bash.chance):
			_bash_ready_at = Game.time + float(bash.cooldown)
			t.apply_stun(float(bash.stun))
			t.take_damage(float(bash.damage), self)
			NetEvents.if_seen(t, func() -> void:
				Effects.burst(t.global_position + Vector3(0, t.height * 0.7, 0), Color(1.0, 0.85, 0.4), 1.4))
	if passives.has("flurry"):
		_flurry_count += 1
		if _flurry_count >= int(passives.flurry.every):
			_flurry_count = 0
			if not t.dead:
				t.take_damage(get_attack_damage() * float(passives.flurry.pct), self)
				NetEvents.if_seen(t, func() -> void:
					Effects.burst(t.global_position + Vector3(0, t.height * 0.6, 0), Color(0.6, 1.0, 0.6), 0.9))
	if passives.has("cleave") and not ranged:
		var cleave: Dictionary = passives.cleave
		var splash := get_attack_damage() * float(cleave.pct)
		var others := Game.find_units(t.global_position, float(cleave.radius), func(u: Unit) -> bool:
			return u != t and ability_can_hit(u))
		for u in others:
			u.take_damage(splash, self)
		if not others.is_empty():
			NetEvents.if_seen(t, func() -> void:
				Effects.ring(t.global_position, float(cleave.radius), Color(1.0, 0.45, 0.3, 0.7), 0.25))
	damage_kind = DamageKind.SPELL


# --- Actifs des objets -----------------------------------------------------

func can_use_item(slot: int) -> bool:
	if slot < 0 or slot >= items.size() or dead or stun_time > 0.0:
		return false
	var it := items[slot]
	if not it.has("active"):
		return false
	var a: Dictionary = it.active
	if a.id == "toggle":
		return true
	if a.id == "blink" and (root_time > 0.0 or Game.time < last_hero_damage_time + float(a.lock)):
		return false
	return busy_time <= 0.0 and it.cd <= 0.0 and mana >= float(a.mana)


## Déclenche l'actif de l'objet de l'emplacement `slot`, vers `point` pour ceux qui se visent.
func use_item(slot: int, point: Vector3) -> bool:
	NetEvents.actor_team = team
	var ok := _trigger_item(slot, point)
	NetEvents.actor_team = -1
	return ok


func _trigger_item(slot: int, point: Vector3) -> bool:
	if not can_use_item(slot):
		return false
	var it := items[slot]
	var a: Dictionary = it.active
	match String(a.id):
		"toggle":
			it.mode = (int(it.mode) + 1) % Items.ATTRS.size()
			_refresh_items()
			owner_text(global_position, String(Items.ATTR_NAMES[Items.ATTRS[it.mode]]), Color(1.0, 0.9, 0.6))
			return true
		"frenzy":
			var d := float(a.duration)
			add_buff("as", float(a["as"]), d, "item")
			add_buff("ms", float(a.ms), d, "item")
			apply_vulnerability(float(a.vulnerability), d)
			Effects.aura(self, Color(1.0, 0.3, 0.2), d)
		"blessing":
			Effects.ring(global_position, float(a.radius), Color(1.0, 0.9, 0.5), 0.6)
			for h in Game.heroes:
				if h.team == team and not h.dead and flat_distance(h) <= float(a.radius):
					var amount := float(a.heal) + h.max_hp * float(a.heal_pct)
					h.heal(amount)
					NetEvents.if_seen(h, func() -> void:
						Effects.blessing(h.global_position)
						Effects.floating_text(h.global_position, "+%d" % int(amount), Color(0.5, 1.0, 0.5)))
		"snare":
			var victim := _snare_target(point, float(a.range))
			if victim == null:
				return false
			face(victim.global_position)
			victim.apply_root(float(a.duration))
			victim.take_damage(float(a.damage), self)
			Effects.thorns(victim.global_position, 1.6, float(a.duration))
		"ward", "sentry":
			var to := point - global_position
			to.y = 0.0
			var reach := minf(to.length(), float(a.range))
			var at := Game.snap_to_nav(global_position + (to.normalized() * reach if reach > 0.01 else Vector3.ZERO))
			face(at)
			var is_sentry := String(a.id) == "sentry"
			Ward.place(team, is_sentry, at, float(a.radius), float(a.duration))
			NetEvents.if_seen(self, func() -> void:
				Effects.ring(at, 1.2, Color(0.55, 0.75, 1.0, 0.8) if is_sentry else Color(1.0, 0.85, 0.45, 0.8), 0.4))
			it.charges = int(it.charges) - 1
			if int(it.charges) <= 0:
				items.remove_at(slot)
				_refresh_items()
		"blink":
			var dir := point - global_position
			dir.y = 0.0
			var dist := minf(dir.length(), float(a.range))
			if dist < 1.0:
				return false
			var from := global_position
			var dest := Game.snap_to_nav(from + dir.normalized() * dist)
			var tint := Color(0.85, 0.75, 1.0)
			TeleportFx.blink_out(self, tint)
			stop_moving()
			global_position = dest
			TeleportFx.blink_in(self, from, tint)
		_:
			return false
	cancel_recall()
	mana -= float(a.mana)
	it.cd = float(a.cooldown) * Game.PACE_COOLDOWN
	it.cd_max = it.cd
	return true


## Héros ennemi visible le plus proche de `point`, à portée de l'Entrave.
func _snare_target(point: Vector3, cast_range: float) -> Hero:
	var best: Hero = null
	var best_d := 4.0
	for h in Game.heroes:
		if h.team == team or not is_valid_target(h) or not h.visible_to[team]:
			continue
		if flat_distance(h) > cast_range + radius + h.radius:
			continue
		var d := Vector2(h.global_position.x - point.x, h.global_position.z - point.z).length()
		if d < best_d:
			best_d = d
			best = h
	return best


## Emplacement de l'objet dont l'actif est `active_id`, ou -1.
func item_slot_with_active(active_id: String) -> int:
	for k in items.size():
		if items[k].has("active") and items[k].active.id == active_id:
			return k
	return -1


func is_bot() -> bool:
	if _is_bot < 0:
		_is_bot = 0
		for c in get_children():
			if c is BotController:
				_is_bot = 1
	return _is_bot == 1


## IA : usage simple des actifs. Frénésie quand elle frappe un héros, Entrave sur un héros à
## portée, Bénédiction quand un allié proche est blessé, Passage pour fuir vers sa base.
func _bot_use_items() -> void:
	for k in items.size():
		if not items[k].has("active") or not can_use_item(k):
			continue
		var a: Dictionary = items[k].active
		match String(a.id):
			"frenzy":
				# (cible libérée entre-temps : un sbire ou un piège disparu)
				if is_instance_valid(target) and target is Hero and hp > max_hp * 0.4 and flat_distance(target) <= attack_range + radius + target.radius + 1.0:
					use_item(k, global_position)
			"snare":
				var foe := Game.closest_unit(global_position, float(a.range), func(u: Unit) -> bool:
					return u is Hero and is_valid_target(u) and u.visible_to[team] and not u.is_rooted()) as Hero
				if foe != null and (target == foe or hp < max_hp * 0.5 or foe.hp < foe.max_hp * 0.6):
					use_item(k, foe.global_position)
			"blessing":
				for h in Game.heroes:
					if h.team == team and not h.dead and h.hp < h.max_hp * 0.55 and flat_distance(h) <= float(a.radius):
						use_item(k, global_position)
						break
			"blink":
				if hp < max_hp * 0.3 and Game.time < last_hero_damage_time + 6.0:
					var home := Game.church_front(team) - global_position
					home.y = 0.0
					if home.length() > 20.0:
						use_item(k, global_position + home.normalized() * float(a.range))


# --- Rappel ----------------------------------------------------------------
# Les effets (cercle runique, colonne de lumière, dissolution) sont dans world/recall_fx.gd
# et world/teleport_fx.gd ; ici, seulement les règles : 6 s de canalisation, rompue par
# un déplacement, une attaque, un sort ou des dégâts.

## Fin de la canalisation pendant laquelle le héros se change en lumière (visuel seulement).
const RECALL_DISSOLVE := 0.45

func start_recall() -> void:
	if dead or recall_left > 0.0 or busy_time > 0.0:
		return
	command_stop()
	recall_left = RECALL_TIME
	_recall_fx = RecallFx.new(self)
	add_child(_recall_fx)
	anim_channel("channel")


func cancel_recall() -> void:
	if recall_left > 0.0:
		anim_stop()
		TeleportFx.dissolve_stop(self)
	if _recall_fx != null:
		_recall_fx.fizzle()
		_recall_fx = null
	recall_left = 0.0


func _process_recall(delta: float) -> void:
	if moving or target != null:
		cancel_recall()
		return
	recall_left -= delta
	if recall_left <= 0.0:
		_finish_recall()
	elif recall_left < RECALL_DISSOLVE:
		TeleportFx.dissolve_set(self, 1.0 - recall_left / RECALL_DISSOLVE, Game.TEAM_COLORS[team])


## Rappel abouti : le héros quitte sa position et reparaît d'un coup devant son église.
func _finish_recall() -> void:
	recall_left = 0.0
	anim_stop()
	var team_c: Color = Game.TEAM_COLORS[team]
	if _recall_fx != null:
		_recall_fx.complete()
		_recall_fx = null
	var from := global_position
	NetEvents.if_seen(self, func() -> void: TeleportFx.recall_depart(from, team_c, true))
	global_position = Game.spawn_point(team)
	# Un ennemi reste caché à l'arrivée tant que le brouillard n'a pas été recalculé (présentation).
	if team != Game.local_team:
		set_fog_hidden(true)
	TeleportFx.recall_arrive(self, team_c)


## Comptes des dégâts infligés à `victim` (appelé par Unit.take_damage).
func note_damage_dealt(victim: Unit, dmg: float) -> void:
	damage_dealt += dmg
	if victim.kind == Kind.HERO:
		hero_damage_dealt += dmg
	if damage_kind == DamageKind.SPELL:
		spell_damage_dealt += dmg


func _on_damaged(_amount: float, source: Node) -> void:
	cancel_recall()
	last_damage_time = Game.time
	if source is Hero:
		last_hero_damage_time = Game.time


# --- Mort ------------------------------------------------------------------

func _on_death() -> void:
	break_stealth()
	cancel_recall()
	attack_moving = false
	var loss := death_gold_loss()
	if loss >= 1.0:
		spend_gold(loss)
		owner_text(global_position + Vector3(0, 2.0, 0), "-%d" % int(loss), Color(1.0, 0.45, 0.3))
	respawn_left = (5.0 + level * 1.75) * Game.PACE_RESPAWN # environ 5,5 s au niveau 1, 39 s au niveau 25
	_play_death_visual()


func _death_visual() -> void:
	if model != null:
		model.play_death()
	else:
		body.visible = false
	Effects.burst(global_position + Vector3.UP, color, 2.0)


## Réapparition (règles sur l'hôte), puis le visuel, que les clients rejouent d'eux-mêmes.
func respawn() -> void:
	dead = false
	hp = max_hp
	mana = max_mana
	target = null
	moving = false
	last_hero_damage.clear()
	global_position = Game.spawn_point(team)
	collision_layer = 2
	agent.avoidance_enabled = true
	NetEvents.mute()
	_respawn_visual()
	NetEvents.unmute()


func _respawn_visual() -> void:
	TeleportFx.dissolve_abandon(self)
	body.visible = not fog_hidden
	if model != null:
		model.reset()
	Effects.ring(global_position, 3.0, color, 0.6)


func puppet_revive() -> void:
	dead = false
	_respawn_visual()
