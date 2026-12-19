class_name BotController
extends Node
## IA d'un héros. Priorités, réévaluées toutes les ~0,2 s :
##   1. retraite (PV bas) : recule, se rappelle à la base dès qu'elle est à l'abri ; poursuivie,
##      elle rompt la ligne de vue par un sentier de la forêt ou derrière un bouquet d'arbres ;
##   2. embuscade en cours : approche d'un héros ennemi par la forêt, hors de sa vue ;
##   3. combat contre le héros ennemi s'il est visible et que l'échange est favorable,
##      sans plonger sous une tour ennemie ;
##   4. camp de la forêt en cours de nettoyage ;
##   5. farm des sbires (priorité aux coups de grâce), hors de portée des tours ennemies ;
##   6. attaque des bâtiments quand des sbires alliés encaissent les tirs ;
##   7. voie calme : part nettoyer un camp de la forêt à sa portée, sinon se place juste
##      derrière le front de sbires de sa voie.
## De temps en temps, elle tente aussi une embuscade ou un monstre épique (voir _try_gank, _try_epic).
## Le choix des sorts est propre à chaque héros (Hero.bot_fight / bot_escape / bot_farm), comme
## l'ordre d'apprentissage des rangs (Hero.bot_skill_order) ; un sort pas encore appris ne se lance pas.
## Les héros de mêlée cherchent le corps à corps ; les tireurs gardent leurs distances.
## L'IA respecte le brouillard de guerre : elle ne réagit qu'à ce que son équipe voit, et ce
## qu'elle sait de la forêt et des ennemis perdus de vue passe par BotJungle.

enum Mode { LANE, JUNGLE, GANK }

## Toutes les IA de la partie (pour se répartir les camps et s'entraider sur un monstre épique).
static var bots: Array[BotController] = []

var hero: Hero
var retreating := false
var mode := Mode.LANE
var _tick := 0.0
var _build_index := 0

# Forêt
var _camp: JungleCamp = null ## camp visé
var _camp_engaged := false ## le combat contre le camp a commencé
var _camp_since := 0.0
var _jungle_ready_at := 0.0 ## pas de nouveau camp avant cet instant : on reste sur la voie
var _camp_avoid := {} ## identifiant de camp -> instant jusqu'auquel on l'évite (il nous a fait fuir)
var _epic_check_at := 0.0

# Embuscade
var _prey: Hero = null
var _prey_pos := Vector3.ZERO ## dernière position connue de la proie
var _route: Array[Vector3] = [] ## points à rejoindre, le dernier est le poste d'embuscade
var _gank_since := 0.0
var _gank_arrived_at := -1.0
var _gank_ready_at := 0.0
var _gank_check_at := 0.0
var _gank_replan_at := 0.0

# Fuite
var _threat_time := -100.0 ## dernier instant où un poursuivant était en vue
var _juke := Vector3.INF ## point où rompre la ligne de vue
var _juke_until := 0.0
var _juke_check_at := 0.0
var _juke_ready_at := 0.0 ## pas de nouvelle cachette avant cet instant (on ne zigzague pas de sentier en sentier)
var _hide_until := 0.0 ## arrivé à couvert : on y reste, le temps de se faire oublier puis de se rappeler
var _hidden_since := -1.0 ## depuis quand l'équipe adverse ne nous voit plus (-1 : elle nous voit)
var _retreat_since := -1.0
## Dernier signal d'un joueur humain à chaque équipe : {"id", "pos", "unit", "at", "by"} ou null.
static var team_orders: Array = [null, null]
static var _order_serial := 0
const ORDER_TIME := 12.0 ## durée minimale pendant laquelle un signal reste un ordre
const ORDER_MAX_TIME := 45.0 ## un bot parti de loin tient l'ordre jusqu'à son arrivée, dans cette limite
const ORDER_NEAR := 25.0 ## en deçà, on répond toujours (si l'on est en état)
## Temps de marche au-delà duquel le signal ne vaut plus le déplacement, selon ce qu'il désigne.
const ORDER_TRAVEL := {"hero": 14.0, "ally": 22.0, "defend": 32.0, "push": 24.0, "creep": 10.0, "point": 24.0}
## Nombre de bots qui se déplacent de loin pour un même signal (les plus proches d'abord).
const ORDER_QUOTA := {"hero": 2, "ally": 2, "defend": 3, "push": 2, "creep": 1, "point": 2}
static var _order_takers := {} ## identifiant de signal -> bots qui y répondent
var _order_id := 0 ## dernier signal examiné
var _order_obey := false
var _order_until := 0.0 ## on suit l'ordre jusqu'à cet instant
var _said_at := -100.0
# Valeurs par défaut ; chaque héros peut tenir ses propres distances (Hero.bot_backoff_near / _safe).
const BACKOFF_NEAR := 5.0 ## plus près d'un adversaire plus fort que soi : on se replie
const BACKOFF_SAFE := 7.5 ## après quoi on ne revient pas à moins de cette distance (pas d'allers-retours)
var _backoff_dest := Vector3.INF ## repli en cours : on s'y tient un moment au lieu de recalculer sans cesse
var _backoff_until := 0.0
var _chase_pos := Vector3.INF ## dernière position connue d'un adversaire qu'on poursuivait
var _chase_until := 0.0

## Branche retenue à la dernière décision (traces de test, voir BotTrace).
var why := ""

# Valeurs calculées une fois par décision
var _front := Vector3.ZERO
var _threatened := false


func _enter_tree() -> void:
	if not bots.has(self):
		bots.append(self)


func _exit_tree() -> void:
	bots.erase(self)


func _physics_process(delta: float) -> void:
	if hero == null or Game.ended:
		return
	if hero.skill_points > 0:
		hero.bot_learn() # points de compétence dépensés dès le gain d'un niveau
	if hero.dead or hero.can_shop():
		_shop()
	if hero.dead:
		retreating = false
		_leave_forest_plans()
		_consider_buyback()
		return
	_tick -= delta
	if _tick > 0.0:
		return
	_tick = 0.12 + randf() * 0.06 # réactions plus vives
	_decide()


func _decide() -> void:
	BotJungle.begin(hero.team)
	var hp_ratio := hero.hp / hero.max_hp
	if hp_ratio < hero.bot_retreat_hp() or (hero.mana < 30.0 and hp_ratio < 0.35):
		retreating = true
	if retreating:
		_leave_forest_plans()
		if hero.can_shop() and hp_ratio > 0.95:
			retreating = false
		else:
			why = "retraite"
			_retreat()
			return
	if hero.recall_left > 0.0:
		why = "rappel"
		return
	_juke = Vector3.INF
	_hide_until = 0.0
	_retreat_since = -1.0
	_front = _lane_front()
	_threatened = _lane_threatened()

	# Occasion propre au héros (tir à très longue portée) : elle passe avant le reste.
	if hero.bot_opportunity():
		why = "tir"
		return

	# Signal d'un joueur de l'équipe : on en tient compte s'il est à notre portée.
	if _follow_order(hp_ratio):
		why = "ordre"
		return

	if mode == Mode.GANK and _gank_step(hp_ratio):
		why = "embuscade"
		return
	# En forêt, entre deux camps : une embuscade à tendre passe avant le camp suivant.
	if mode == Mode.JUNGLE and not _camp_engaged and _try_gank(hp_ratio):
		why = "embuscade"
		return

	var enemy := _visible_enemy_hero(hero.bot_engage_range())
	var danger: Hero = null ## héros ennemi plus fort que nous, dont on garde ses distances
	if enemy != null:
		var their_ratio := enemy.hp / enemy.max_hp
		# Engage quand l'échange n'est pas défavorable (plus prudent avant le niveau 6), sans être
		# en infériorité numérique.
		var favorable := hp_ratio >= their_ratio * (0.7 if hero.level >= 6 else 0.9) or their_ratio < 0.4
		# (_heroes_near ne nous compte pas : d'où le + 1 de notre côté.)
		var outnumbered := _heroes_near(enemy.global_position, 9.0, enemy.team) > _heroes_near(hero.global_position, 10.0, hero.team) + 1
		# Sous une tour ennemie (la cible ou nous-mêmes) : seulement pour achever, et en bonne santé.
		var tower_risk := _enemy_tower_covering(enemy.global_position) != null or _enemy_tower_covering(hero.global_position) != null
		var finish := their_ratio < 0.25 and hp_ratio > 0.45
		# Sur la voie, on ne poursuit pas loin de sa vague : la laisse se compte depuis son front.
		var in_reach := true
		if mode == Mode.LANE:
			var leash := 9.0 if hero.level >= 6 else 7.0
			var goal: Vector3 = Game.NEXUS_POS[1 - hero.team]
			var from_front := Vector2(enemy.global_position.x - _front.x, enemy.global_position.z - _front.z).length()
			# Trop avancé par rapport à notre vague : on n'insiste pas, on revient vers elle.
			var overextended := hero.global_position.distance_to(goal) < _front.distance_to(goal) - (leash + 3.0)
			in_reach = not overextended and (from_front <= leash + hero.attack_range or hero.flat_distance(enemy) <= hero.attack_range + 3.0)
		if favorable and not outnumbered and ((in_reach and not tower_risk) or (finish and (in_reach or not tower_risk))):
			if mode == Mode.JUNGLE:
				_leave_jungle(8.0)
			# On retient où il va : s'il disparaît dans le brouillard, on ira voir, un court instant.
			_chase_pos = enemy.global_position + enemy.velocity * 0.8
			_chase_until = Game.time + 2.2
			why = "combat"
			_fight(enemy)
			return
		if not favorable:
			# Surprise en forêt par plus fort que soi : on lâche le camp et on regagne la voie.
			if mode == Mode.JUNGLE:
				_leave_jungle(20.0)
			danger = enemy
			if hero.flat_distance(enemy) < hero.bot_backoff_near():
				why = "repli"
				_back_off(enemy)
				return

	# Frappé par un héros sans que rien de ce qui précède n'y réponde (hors de la laisse, tireur
	# au-delà de la distance de repli, caché dans le brouillard) : on ne reste jamais planté sous les coups.
	# On riposte si l'échange se tient, sinon on s'éloigne de lui.
	var attacker := _recent_attacker(1.0)
	if attacker != null:
		var their := attacker.hp / attacker.max_hp
		var can_reply := attacker.visible_to[hero.team] and hero.flat_distance(attacker) <= hero.bot_engage_range()
		var outnumbered := _heroes_near(attacker.global_position, 9.0, attacker.team) > _heroes_near(hero.global_position, 10.0, hero.team) + 1
		var under_tower := _enemy_tower_covering(attacker.global_position) != null or _enemy_tower_covering(hero.global_position) != null
		if can_reply and not outnumbered and not under_tower and (hp_ratio >= their * 0.8 or their < 0.4):
			if mode == Mode.JUNGLE:
				_leave_jungle(8.0)
			why = "riposte"
			_fight(attacker)
			return
		if mode == Mode.JUNGLE:
			_leave_jungle(20.0)
		why = "esquive"
		_back_off(attacker)
		return

	# Repli entamé : on le mène à son terme au lieu de repartir aussitôt vers l'adversaire.
	if Game.time < _backoff_until and _backoff_dest != Vector3.INF and hero.flat_dist_to(_backoff_dest) > 1.0:
		why = "repli"
		hero.target = null
		if not hero.moving or hero.move_goal.distance_to(_backoff_dest) > 1.0:
			hero.move_to(_backoff_dest)
		return

	# Adversaire perdu de vue en plein combat : on pousse jusqu'à sa dernière position connue,
	# sans dépasser notre vague ni entrer sous une tour, puis on renonce.
	if enemy == null and Game.time < _chase_until and _chase_pos != Vector3.INF and hero.bot_pursues():
		var lead := Vector2(_chase_pos.x - _front.x, _chase_pos.z - _front.z).length()
		if hero.flat_dist_to(_chase_pos) > 1.5 and _enemy_tower_covering(_chase_pos) == null and (mode != Mode.LANE or lead <= 12.0):
			hero.target = null
			if not hero.moving or hero.move_goal.distance_to(_chase_pos) > 1.0:
				hero.move_to(Game.snap_to_nav(_chase_pos))
			why = "poursuite"
			return
		_chase_until = 0.0

	if mode == Mode.JUNGLE and _jungle_step(hp_ratio):
		why = "foret"
		return

	var structure := Game.closest_unit(hero.global_position, 12.0, func(u: Unit) -> bool:
		return (u.kind == Unit.Kind.TOWER or u.kind == Unit.Kind.NEXUS) and u.team != hero.team and not u.invulnerable)
	if structure != null and not (structure.kind == Unit.Kind.NEXUS or _allied_minions_near(structure.global_position, structure.attack_range + 1.0) >= 2):
		structure = null
	if structure != null and danger != null and _flat(_strike_spot(structure), danger.global_position) < hero.bot_backoff_safe():
		structure = null

	# Occasions à saisir en dehors d'un siège : embuscade, monstre épique.
	if structure == null and (_try_gank(hp_ratio) or _try_epic(hp_ratio)):
		why = "occasion"
		return

	# Le coureur des bois préfère un camp à la vague de sa voie.
	if hero.jungler and structure == null and _try_jungle(hp_ratio):
		why = "foret"
		return

	var minion := _pick_minion(danger)
	if minion != null:
		hero.target = minion
		why = "farm"
		hero.bot_farm(minion)
		return

	if structure != null:
		why = "siege"
		hero.target = structure
		hero.bot_siege(structure)
		return

	# Voie calme : un tour en forêt.
	if _try_jungle(hp_ratio):
		why = "foret"
		return

	why = "front"
	hero.target = null
	# Le front est à portée d'un adversaire plus fort : on attend à distance qu'il s'en aille.
	if danger != null and _flat(_front, danger.global_position) < hero.bot_backoff_safe():
		why = "attente"
		hero.stop_moving()
		return
	# Un peu en avant du front (il recule quand la tête de vague tombe au contact) : on tient sa place
	# au lieu de reculer de quelques pas pour revenir aussitôt.
	var ahead := _lane_s(hero.global_position) - _lane_s(_front)
	if ahead > 0.0 and ahead < 4.0 and hero.flat_dist_to(_front) < 6.0:
		if hero.moving and _lane_s(hero.move_goal) < _lane_s(hero.global_position):
			hero.stop_moving()
		return
	# Marge large : le front bouge sans cesse au gré des sbires, on ne le suit pas pas à pas.
	if hero.flat_dist_to(_front) > 3.5 and (not hero.moving or hero.move_goal.distance_to(_front) > 3.0):
		hero.move_to(_front)


# --- Signaux des joueurs ---------------------------------------------------

## Donne un ordre aux bots d'une équipe (seuls les essais automatiques `--ping-at` s'en servent :
## le signal des joueurs, HeroCommands "ping", ne commande plus les bots).
static func give_order(team: int, pos: Vector3, unit: Unit, by: Hero) -> void:
	_order_serial += 1
	team_orders[team] = {"id": _order_serial, "pos": pos, "unit": unit, "at": Game.time, "by": by}


## Suit le signal en cours de son équipe, si c'est raisonnable. Renvoie true quand le bot s'en occupe.
## Chaque bot décide une fois par signal, où qu'il soit sur la carte (voir _judge_order), et
## l'annonce à l'équipe quand le signal est loin de lui. Une fois parti, il tient l'ordre le temps
## d'arriver. Sur place :
##  - héros ennemi : on l'attaque (pas en nette infériorité, pas sous sa tour sans pouvoir l'achever) ;
##  - bâtiment ennemi : on va le frapper, s'il y a des sbires pour encaisser ou qu'on y va à plusieurs ;
##  - sbire ou monstre : on le prend pour cible ;
##  - allié : on le rejoint et on combat ce qui le menace ;
##  - point au sol : on s'y regroupe.
func _follow_order(hp_ratio: float) -> bool:
	var order: Variant = team_orders[hero.team]
	if order == null:
		return false
	# L'auteur du signal a pu disparaître (ordre d'une partie précédente, gardé en variable
	# statique) : on teste avant de typer, sinon l'affectation d'une instance libérée échoue.
	if not is_instance_valid(order.by):
		team_orders[hero.team] = null
		return false
	var by: Hero = order.by
	if by == hero:
		return false
	var unit: Unit = order.unit if is_instance_valid(order.unit) else null
	if order.unit != null and (unit == null or unit.dead):
		return false # la cible a disparu : l'ordre tombe
	var pos: Vector3 = unit.global_position if unit != null else order.pos
	var d := hero.flat_dist_to(pos)
	if int(order.id) != _order_id:
		_order_id = int(order.id)
		if Game.time - float(order.at) > ORDER_TIME:
			_order_obey = false # signal ancien découvert en revenant à la vie : trop tard
		else:
			_judge_order(order, unit, pos, d, hp_ratio)
	if not _order_obey or Game.time > _order_until or hp_ratio < 0.35:
		return false
	# Pris à partie en chemin : le combat (ou la fuite) passe d'abord, l'ordre reste en mémoire.
	if d > 12.0:
		var foe_near := _visible_enemy_hero(6.0)
		if foe_near != null and foe_near != unit:
			return false
	var foe := unit != null and unit.team != hero.team
	var tower_here := _enemy_tower_covering(pos)
	if unit is Hero and foe:
		if not unit.visible_to[hero.team]:
			# Perdu de vue : on va jusqu'à sa dernière position connue, puis on renonce.
			if d > 4.0 and _enemy_tower_covering(order.pos) == null:
				return _walk_to(order.pos)
			return false
		order.pos = unit.global_position
		var their := unit.hp / unit.max_hp
		if _heroes_near(pos, 9.0, unit.team) > _heroes_near(hero.global_position, 12.0, hero.team) + 2:
			return false
		if tower_here != null and not (their < 0.35 and hp_ratio > 0.5):
			return false
		_leave_forest_plans()
		if d > hero.bot_engage_range():
			return _walk_to(pos) # encore loin : on approche sans s'arrêter aux sbires du chemin
		_fight(unit as Hero)
		return true
	if foe and (unit.kind == Unit.Kind.TOWER or unit.kind == Unit.Kind.NEXUS):
		if unit.invulnerable:
			return false
		var escort := _allied_minions_near(pos, unit.attack_range + 2.0) >= 1 or _heroes_near(pos, 14.0, hero.team) >= 2
		_leave_forest_plans()
		if escort and d <= unit.attack_range + 6.0:
			hero.target = unit
		else:
			# On s'approche jusqu'au bord de sa portée, le temps que la vague ou les alliés arrivent.
			var stand := pos + (hero.global_position - pos).normalized() * (unit.attack_range + unit.radius + 3.0)
			if hero.flat_dist_to(stand) > 2.0:
				return _walk_to(stand)
			hero.target = null
		return true
	if foe:
		# Sbire ou monstre désigné : on s'en occupe, sauf sous une tour sans sbires à nous.
		if tower_here != null and not _tower_busy(tower_here):
			return false
		_leave_forest_plans()
		hero.target = unit
		return true
	# Allié à protéger, ou point de ralliement : on s'y rend, et on combat l'ennemi qui s'y trouve.
	if tower_here != null and _allied_minions_near(pos, 8.0) < 2:
		return false
	_leave_forest_plans()
	var enemy := _visible_enemy_hero(hero.bot_engage_range())
	if enemy != null and Vector2(enemy.global_position.x - pos.x, enemy.global_position.z - pos.z).length() < 12.0 \
			and hp_ratio >= enemy.hp / enemy.max_hp * 0.6 and _enemy_tower_covering(enemy.global_position) == null:
		_fight(enemy)
		return true
	if d > 4.0:
		return _walk_to(pos)
	_order_until = 0.0 # arrivé : l'ordre est rempli, on reprend le cours normal (farm, combat) sur place
	return false


func _walk_to(p: Vector3) -> bool:
	hero.target = null
	var goal := Game.snap_to_nav(p)
	if not hero.moving or hero.move_goal.distance_to(goal) > 2.0:
		hero.move_to(goal)
	return true


## Ce que désigne un signal : héros ennemi, allié, défense de nos bâtiments, assaut d'un bâtiment
## ennemi, sbire ou monstre, ou simple point.
func _order_kind(unit: Unit, pos: Vector3) -> String:
	if unit != null:
		if unit.team == hero.team:
			return "defend" if unit.kind == Unit.Kind.TOWER or unit.kind == Unit.Kind.NEXUS else "ally"
		if unit is Hero:
			return "hero"
		if unit.kind == Unit.Kind.TOWER or unit.kind == Unit.Kind.NEXUS:
			return "push"
		return "creep"
	# Point au sol près d'un de nos bâtiments, ennemis en vue : appel à la défense.
	if _allied_tower_covering(pos) != null or Vector2(pos.x - Game.NEXUS_POS[hero.team].x, pos.z - Game.NEXUS_POS[hero.team].z).length() < 20.0:
		for u in Game.find_units(pos, 16.0, func(u: Unit) -> bool:
				return u.team == 1 - hero.team and u.visible_to[hero.team] and (u.kind == Unit.Kind.HERO or u.kind == Unit.Kind.MINION)):
			return "defend"
	return "point"


## Décision prise une fois par signal : y aller ou non. Près du signal, on y va dès qu'on est en
## état. De loin, on pèse le temps de marche (le signal vaut-il encore quelque chose à l'arrivée ?),
## notre état, la voie qu'on laisserait sans défense, et le nombre d'alliés mieux placés : seuls
## les plus proches se déplacent. Le bot annonce sa réponse à l'équipe.
func _judge_order(order: Dictionary, unit: Unit, pos: Vector3, d: float, hp_ratio: float) -> void:
	var kind := _order_kind(unit, pos)
	var id := int(order.id)
	var travel := 0.0
	if d > ORDER_NEAR:
		var walk := BotJungle.walk_distance(hero.global_position, pos)
		travel = (walk if walk != INF else d * 1.3) / maxf(hero.get_move_speed(), 1.0)
	var refuse := ""
	if hero.dead:
		refuse = "mort"
	elif retreating or hp_ratio < (0.45 if d > ORDER_NEAR else 0.35):
		refuse = "pv"
	elif d > ORDER_NEAR:
		if travel > float(ORDER_TRAVEL[kind]):
			refuse = "loin"
		elif _threatened and kind != "defend":
			refuse = "voie"
		elif mode == Mode.JUNGLE and _camp_engaged and kind in ["creep", "point"]:
			refuse = "camp"
		elif _farther_than_quota(id, pos, int(ORDER_QUOTA[kind])):
			refuse = "autres"
	_order_obey = refuse == ""
	if _order_obey:
		var takers: Array = _order_takers.get(id, [])
		takers.append(self)
		_order_takers[id] = takers
		if _order_takers.size() > 16:
			_order_takers.erase(_order_takers.keys().min())
		_order_until = float(order.at) + clampf(maxf(ORDER_TIME, travel * 1.3 + 6.0), ORDER_TIME, ORDER_MAX_TIME)
	# Réponse à l'équipe : seulement pour un signal lointain (de près, la réaction se voit).
	if d <= ORDER_NEAR or refuse == "autres" or refuse == "mort":
		return
	var text := ""
	match refuse:
		"":
			text = "J'arrive (%d s)." % ceili(travel) if travel >= 4.0 else "J'y vais."
		"loin":
			text = "Trop loin pour moi (%d s de marche)." % ceili(travel)
		"pv":
			text = "Je n'ai plus de vie, je rentre."
		"voie":
			text = "Ma voie est attaquée, je reste."
		"camp":
			text = "Je finis mon camp."
	_say(text)


## D'autres bots de l'équipe, en état et plus près du signal, suffisent-ils déjà ?
func _farther_than_quota(id: int, pos: Vector3, quota: int) -> bool:
	var taken: Array = _order_takers.get(id, [])
	if taken.size() >= quota:
		return true
	var closer := 0
	var mine := hero.flat_dist_to(pos)
	for b in bots:
		if b == self or b.hero == null or b.hero.team != hero.team or b.hero.dead or b.retreating or taken.has(b):
			continue
		if b.hero.hp < b.hero.max_hp * 0.45 or b.hero.is_human():
			continue
		if b.hero.flat_dist_to(pos) < mine:
			closer += 1
	return taken.size() + closer >= quota


## Message d'équipe du bot (pas plus d'un toutes les quelques secondes).
func _say(text: String) -> void:
	if text == "" or Game.time - _said_at < 4.0:
		return
	_said_at = Game.time
	if Net.lobby != null:
		Net.lobby.bot_say(hero.display_name, hero.team, text)


# --- Comportements ---------------------------------------------------------

func _fight(enemy: Hero) -> void:
	hero.target = enemy
	var d := hero.flat_distance(enemy)
	var aim := enemy.global_position + enemy.velocity * clampf(d / 40.0, 0.0, 0.5)
	hero.bot_fight(enemy, d, aim)


## Repli devant plus fort que soi : on se replie vers un abri (notre tour la plus proche, sinon
## l'église) et on s'y tient une bonne seconde, au lieu de calquer chaque écart du poursuivant.
func _back_off(enemy: Hero) -> void:
	hero.target = null
	_chase_until = 0.0
	if Game.time < _backoff_until and _backoff_dest != Vector3.INF and hero.flat_dist_to(_backoff_dest) > 1.0:
		if not hero.moving or hero.move_goal.distance_to(_backoff_dest) > 1.0:
			hero.move_to(_backoff_dest)
		return
	var shelter := _shelter()
	var path := BotJungle.nav_path(hero.global_position, shelter)
	var dest := shelter
	# Un point à une dizaine de mètres sur le chemin de l'abri.
	var left := 10.0
	for i in range(1, path.size()):
		var seg := path[i - 1].distance_to(path[i])
		if seg >= left:
			dest = path[i - 1].lerp(path[i], left / maxf(seg, 0.01))
			break
		left -= seg
		dest = path[i]
	# Si ce chemin passe par le poursuivant, on s'écarte d'abord de lui.
	var away := hero.global_position - enemy.global_position
	away.y = 0.0
	var go := dest - hero.global_position
	go.y = 0.0
	if away.length() > 0.1 and go.length() > 0.1 and away.normalized().dot(go.normalized()) < -0.35:
		dest = Game.snap_to_nav(hero.global_position + away.normalized() * 7.0)
	_backoff_dest = dest
	_backoff_until = Game.time + randf_range(1.0, 1.6)
	hero.move_to(dest)


## Abri le plus proche : une de nos tours encore debout, sinon le parvis de notre église.
func _shelter() -> Vector3:
	var best: Tower = null
	for t in Game.towers:
		if t.dead or t.team != hero.team:
			continue
		if best == null or hero.flat_distance(t) < hero.flat_distance(best):
			best = t
	return best.global_position if best != null else Game.church_front(hero.team)


## Dans l'enceinte de la base adverse ? (on n'y cherche pas de cachette : on sort par les portes)
func _in_enemy_base(p: Vector3) -> bool:
	var c := MapBuilder.base_center(1 - hero.team)
	return absf(p.x - c.x) < 32.0 and absf(p.z - c.z) < 32.0


## Retraite vers l'église. Tant qu'un poursuivant est en vue, on cherche à rompre sa ligne de
## vue (sentier de la forêt, bouquet d'arbres) sans trop s'écarter du chemin ; on ne se rappelle
## qu'une fois le poursuivant semé depuis quelques secondes.
func _retreat() -> void:
	hero.target = null
	if _retreat_since < 0.0:
		_retreat_since = Game.time
	var home := Game.church_front(hero.team)
	var threat := _visible_enemy_hero(hero.bot_threat_range())
	if threat != null:
		_threat_time = Game.time
	var calm := Game.time - _threat_time > 2.5
	# L'équipe adverse nous voit-elle encore ? On ne se rappelle bien qu'à l'abri des regards.
	if hero.visible_to[1 - hero.team]:
		_hidden_since = -1.0
	elif _hidden_since < 0.0:
		_hidden_since = Game.time
	var hidden := _hidden_since >= 0.0 and Game.time - _hidden_since > 1.0
	# Rappel en cours : on l'abandonne si un poursuivant arrive alors qu'il reste du temps à tenir.
	if hero.recall_left > 0.0:
		if threat != null and hero.flat_distance(threat) < 10.0 and hero.recall_left > 1.2:
			hero.cancel_recall()
			_hide_until = 0.0
		else:
			return
	# Où se rappeler : caché de l'adversaire, ou sous la garde d'une de nos tours, ou assez loin
	# de tout ennemi ; à défaut, après une longue retraite sans poursuivant.
	var guarded := _allied_tower_covering(hero.global_position) != null
	var safe := hidden or guarded or _no_enemies_near(24.0) or Game.time - maxf(_threat_time, _retreat_since) > 9.0
	if calm and safe and hero.flat_dist_to(home) > Game.FOUNTAIN_RADIUS + 10.0 and _no_enemies_near(10.0):
		hero.stop_moving()
		hero.start_recall()
		return
	var dest := home
	# Cachette : seulement avec un poursuivant proche, et pas deux fois de suite.
	if threat != null and hero.flat_distance(threat) < 10.0 and Game.time >= _juke_check_at and Game.time >= _juke_ready_at \
			and _juke == Vector3.INF and not _in_enemy_base(hero.global_position):
		_juke_check_at = Game.time + 1.2
		var spot := BotJungle.juke_point(hero, threat.global_position, home)
		# Jamais une cachette dans la base adverse, ni une qui nous éloigne de chez nous.
		if spot != Vector3.INF and (_in_enemy_base(spot) or spot.distance_to(home) > hero.global_position.distance_to(home) + 3.0):
			spot = Vector3.INF
		if spot != Vector3.INF:
			_juke = spot
			_juke_until = Game.time + 5.0
	if _juke != Vector3.INF:
		if hero.flat_dist_to(_juke) < 1.5:
			# À couvert : on y reste quelques secondes au lieu de ressortir aussitôt.
			_juke = Vector3.INF
			_juke_ready_at = Game.time + 10.0
			_hide_until = Game.time + 5.0
		elif Game.time > _juke_until:
			_juke = Vector3.INF
			_juke_ready_at = Game.time + 6.0
		else:
			dest = _juke
	if Game.time < _hide_until:
		if threat == null and not hero.visible_to[1 - hero.team]:
			hero.stop_moving()
			return
		_hide_until = 0.0 # découvert : on reprend la fuite
	if threat != null and hero.flat_distance(threat) < 9.0:
		hero.bot_escape(threat, dest)
	if not hero.moving or hero.move_goal.distance_to(dest) > 1.0:
		hero.move_to(dest)


## Suit le plan d'achat du héros (Hero.bot_build) : vise le prochain objet du plan, l'assemble dès
## que l'or suffit, sinon achète ses composants un à un. Besace pleine et rien à assembler : revend
## l'objet le moins cher si cela paie l'objet visé.
func _shop() -> void:
	var guard := 0
	while _build_index < hero.bot_build.size() and guard < 16:
		guard += 1
		var goal := Items.get_item(hero.bot_build[_build_index])
		if goal.is_empty() or hero.count_item(goal.id) > 0 or hero.buy(goal):
			_build_index += 1
			continue
		var piece := hero.next_piece(goal)
		if not piece.is_empty() and hero.buy(piece):
			continue
		var plan := hero.purchase_plan(goal)
		if plan.slots > Hero.MAX_ITEMS:
			var worst := 0
			for k in hero.items.size():
				if hero.items[k].cost < hero.items[worst].cost:
					worst = k
			if hero.items[worst].cost < goal.cost and hero.gold + Items.sell_price(hero.items[worst]) >= plan.price:
				hero.sell(worst)
				continue
		break


# --- Forêt : camps ------------------------------------------------------------

## Voie calme : choisit un camp à sa portée (côté allié de préférence) et y part.
func _try_jungle(hp_ratio: float) -> bool:
	# Le coureur des bois de l'équipe part en forêt dès le début et n'attend pas que sa voie soit calme.
	if Game.time < _jungle_ready_at or hp_ratio < 0.6 or _threatened:
		return false
	if not hero.jungler and (hero.level < 2 or _lane_work()):
		return false
	var best: JungleCamp = null
	var best_score := INF
	for camp in JungleCamp.all:
		if camp.is_epic() or not _camp_available(camp) or not _bots_on(camp).is_empty():
			continue
		var pos := camp.global_position
		var d := hero.flat_dist_to(pos)
		if d > 45.0 or Vector2(_front.x - pos.x, _front.z - pos.z).length() > 55.0:
			continue
		var score := d + Vector2(_front.x - pos.x, _front.z - pos.z).length() * 0.5
		if BotJungle.own_side(hero.team, pos) < 0.0:
			# Forêt adverse : seulement en forme, et si aucun ennemi ne peut rôder autour.
			if hero.level < 5 or hp_ratio < 0.75 or BotJungle.enemy_reach(hero.team, pos) < 30.0:
				continue
			score += 15.0
		var est := BotJungle.estimate(hero, camp)
		if est.x > 28.0 or est.y > hero.hp * 0.45:
			continue
		if score < best_score:
			best_score = score
			best = camp
	if best == null or BotJungle.walk_distance(hero.global_position, best.global_position) > 42.0:
		return false
	_start_jungle(best)
	return _jungle_step(hp_ratio)


## Monstre épique : en pleine forme, à haut niveau, et seulement si aucun héros ennemi ne peut
## être dans les parages (tous morts ou vus au loin). Seul si l'estimation le permet, sinon
## avec l'allié le plus proche.
func _try_epic(hp_ratio: float) -> bool:
	if Game.time < _epic_check_at:
		return false
	_epic_check_at = Game.time + randf_range(6.0, 10.0)
	if mode != Mode.LANE or hero.level < 7 or hp_ratio < 0.8 or _threatened:
		return false
	for camp in JungleCamp.all:
		if not camp.is_epic() or not _camp_available(camp):
			continue
		var pos := camp.global_position
		if hero.flat_dist_to(pos) > 65.0 or BotJungle.enemy_reach(hero.team, pos) < 40.0:
			continue
		var extra := 0.0
		for b in _bots_on(camp):
			extra += b.hero.get_attack_damage() * b.hero.get_attack_speed()
		var est := BotJungle.estimate(hero, camp, extra)
		if est.x <= 40.0 and est.y <= hero.hp * 0.5:
			_start_jungle(camp)
			return _jungle_step(hp_ratio)
		if extra > 0.0:
			continue
		# Pas assez fort seul : on appelle l'allié disponible le plus proche.
		var mate: BotController = null
		for b in bots:
			if b == self or b.hero.team != hero.team or not b._can_help(pos):
				continue
			if mate == null or b.hero.flat_dist_to(pos) < mate.hero.flat_dist_to(pos):
				mate = b
		if mate == null:
			continue
		est = BotJungle.estimate(hero, camp, mate.hero.get_attack_damage() * mate.hero.get_attack_speed())
		if est.x <= 40.0 and est.y <= hero.hp * 0.5:
			mate._start_jungle(camp)
			_start_jungle(camp)
			return _jungle_step(hp_ratio)
	return false


## Disponible pour aider un allié sur un monstre épique situé en `pos` ?
func _can_help(pos: Vector3) -> bool:
	if hero.dead or retreating or mode != Mode.LANE or hero.recall_left > 0.0:
		return false
	return hero.level >= 6 and hero.hp / hero.max_hp >= 0.7 and hero.flat_dist_to(pos) < 70.0 and not _lane_threatened()


func _start_jungle(camp: JungleCamp) -> void:
	mode = Mode.JUNGLE
	_camp = camp
	_camp_engaged = false
	_camp_since = Game.time


## Quitte la forêt ; pas de nouveau camp avant `rest` secondes.
func _leave_jungle(rest: float) -> void:
	if mode == Mode.JUNGLE:
		mode = Mode.LANE
	_camp = null
	_jungle_ready_at = maxf(_jungle_ready_at, Game.time + rest)
	if hero.target is Monster:
		hero.target = null


## Va au camp et le nettoie. Renvoie false quand il n'y a plus rien à y faire (camp vide,
## trop dangereux, voie à défendre) : l'IA reprend alors son comportement de voie.
func _jungle_step(hp_ratio: float) -> bool:
	if not is_instance_valid(_camp):
		_leave_jungle(0.0)
		return false
	var epic := _camp.is_epic()
	var pos := _camp.global_position
	var seen := BotJungle.visible_monsters(hero.team, _camp)
	# Le combat tourne mal (ou s'éternise) : on abandonne ce camp pour un moment.
	var extra := 0.0
	for b in _bots_on(_camp):
		extra += b.hero.get_attack_damage() * b.hero.get_attack_speed()
	var est := BotJungle.estimate(hero, _camp, extra)
	if hp_ratio < (0.35 if epic else 0.4) or est.y > hero.hp * 0.8 or Game.time - _camp_since > (75.0 if epic else 45.0):
		_camp_avoid[_camp.get_instance_id()] = Game.time + 60.0
		_leave_jungle(25.0)
		return false
	# La voie a besoin de nous : on rentre si une tour est menacée (sauf camp presque fini), ou
	# si une vague arrive alors qu'on est encore loin du camp.
	var wave := not epic and not _camp_engaged and hero.flat_dist_to(pos) > 12.0 and _lane_work()
	if wave or (_threatened and (not _camp_engaged or _camp_remaining(seen) > 0.4)):
		_leave_jungle(15.0)
		return false
	if not seen.is_empty():
		var prey: Monster = null
		for m in seen:
			if not m.returning and (prey == null or m.hp < prey.hp):
				prey = m
		if prey != null:
			_camp_engaged = true
			hero.target = prey
			hero.bot_farm(prey)
			return true
	elif hero.flat_dist_to(pos) < 5.0 and JungleLayout.sight_clear(hero.global_position.x, hero.global_position.z, pos.x, pos.z):
		# On voit la clairière et elle est vide : nettoyée (par nous ou par d'autres).
		BotJungle.note_camp_empty(hero.team, _camp)
		_leave_jungle(randf_range(20.0, 40.0) if _camp_engaged else 5.0)
		return false
	# Pas encore en vue (ou monstres qui rentrent se soigner) : on avance vers le camp.
	hero.target = null
	var goal := Game.snap_to_nav(pos)
	if not hero.moving or hero.move_goal.distance_to(goal) > 1.0:
		hero.move_to(goal)
	return true


## Le camp est-il une cible possible ? (supposé occupé, et il ne nous a pas fait fuir récemment)
func _camp_available(camp: JungleCamp) -> bool:
	return BotJungle.camp_believed_ready(hero.team, camp) and Game.time >= float(_camp_avoid.get(camp.get_instance_id(), 0.0))


## Part des PV du camp encore debout, d'après les monstres en vue.
func _camp_remaining(seen: Array[Monster]) -> float:
	var total := 0.0
	for t in _camp.types:
		total += float(BotJungle.type_stats(t)[0])
	var left := 0.0
	for m in seen:
		left += m.hp
	return left / maxf(total, 1.0)


## Les autres IA alliées déjà parties sur ce camp.
func _bots_on(camp: JungleCamp) -> Array[BotController]:
	var out: Array[BotController] = []
	for b in bots:
		if b != self and b.hero != null and b.hero.team == hero.team and b.mode == Mode.JUNGLE and b._camp == camp and not b.hero.dead:
			out.append(b)
	return out


# --- Forêt : embuscades ---------------------------------------------------------

## De temps en temps, tente de surprendre un héros ennemi en vue : seul contre lui avec
## l'avantage, ou pour prêter main-forte à un allié. L'approche se fait par la forêt, hors de
## la vue de la proie (BotJungle.plan_ambush).
func _try_gank(hp_ratio: float) -> bool:
	if Game.time < _gank_check_at:
		return false
	_gank_check_at = Game.time + randf_range(3.0, 5.0)
	# Depuis la voie, ou depuis la forêt tant que le combat contre un camp n'a pas commencé.
	if mode == Mode.GANK or (mode == Mode.JUNGLE and _camp_engaged):
		return false
	if Game.time < _gank_ready_at or hero.level < (2 if hero.jungler else 3) or hp_ratio < 0.7 or hero.mana < hero.max_mana * 0.4 or _threatened:
		return false
	var best: Hero = null
	var best_score := INF
	var best_allies := 0
	var best_pushed := 0.0
	for h in Game.heroes:
		if h.team == hero.team or h.dead or not h.visible_to[hero.team]:
			continue
		var p := h.global_position
		var d := hero.flat_dist_to(p)
		if d < 9.0 or d > 90.0 or hero.level < h.level - 1:
			continue
		# Ni sous une tour adverse, ni trop loin dans le camp d'en face.
		if BotJungle.own_side(hero.team, p) < -30.0 or _enemy_tower_covering(p) != null:
			continue
		var their := h.hp / h.max_hp
		var allies := _heroes_near(p, 16.0, hero.team)
		if _heroes_near(p, 12.0, 1 - hero.team) - 1 > allies:
			continue
		# Cible trop avancée : elle a poussé sa voie jusque de notre côté de la carte, loin de ses
		# tours. C'est le piège à tendre en priorité.
		var pushed := maxf(BotJungle.own_side(hero.team, p), 0.0)
		if allies == 0 and pushed < 10.0 and (their > 0.9 or hp_ratio < their):
			continue
		var score := their * 40.0 + d * 0.4 - allies * 25.0 - minf(pushed, 40.0) * 1.2
		if score < best_score:
			best_score = score
			best = h
			best_allies = allies
			best_pushed = pushed
	if best == null:
		return false
	# Occasion nette (un allié est déjà au contact, ou nous sommes en chemin vers notre voie) :
	# on la saisit presque toujours ; sinon, seulement de temps en temps.
	var keen := best_allies > 0 or hero.flat_dist_to(_front) > 20.0
	var chance := 0.6 if keen else 0.25
	if hero.jungler:
		chance = maxf(chance, 0.7) # le coureur des bois est là pour ça
	if best_pushed > 10.0:
		chance = maxf(chance, 0.85)
	if randf() > chance:
		return false
	var route := BotJungle.plan_ambush(hero, best.global_position, 100.0)
	if route.is_empty():
		_gank_check_at += 4.0
		return false
	if mode == Mode.JUNGLE:
		_leave_jungle(0.0)
	mode = Mode.GANK
	_prey = best
	_prey_pos = best.global_position
	_route = route
	_gank_since = Game.time
	_gank_arrived_at = -1.0
	_gank_replan_at = Game.time + 4.0
	return _gank_step(hp_ratio)


func _leave_gank(_reason: String) -> void:
	mode = Mode.LANE
	_prey = null
	_route.clear()
	_gank_ready_at = Game.time + (randf_range(30.0, 45.0) if hero.jungler else randf_range(45.0, 70.0))


## Approche de l'embuscade, puis attaque. Renvoie false quand l'embuscade est levée.
func _gank_step(hp_ratio: float) -> bool:
	if not is_instance_valid(_prey) or _prey.dead:
		_leave_gank("proie_morte")
		return false
	if hp_ratio < 0.5 or Game.time - _gank_since > 40.0:
		_leave_gank("delai")
		return false
	if _threatened and _prey.lane != hero.lane:
		_leave_gank("voie")
		return false
	# Un autre ennemi nous tombe dessus : l'IA reprend son évaluation de combat habituelle.
	var close := _visible_enemy_hero(8.0)
	if close != null and close != _prey:
		_leave_gank("rencontre")
		return false
	var visible := _prey.visible_to[hero.team]
	var post := _route[_route.size() - 1]
	if visible:
		_prey_pos = _prey.global_position
		if _enemy_tower_covering(_prey_pos) != null or BotJungle.own_side(hero.team, _prey_pos) < -30.0:
			_leave_gank("proie_partie")
			return false
		if _prey_pos.distance_to(post) > 18.0:
			# La proie s'est déplacée : on choisit un autre poste (pas plus d'une fois toutes les 4 s).
			if Game.time < _gank_replan_at:
				return true
			_gank_replan_at = Game.time + 4.0
			var route := BotJungle.plan_ambush(hero, _prey_pos, 90.0)
			if route.is_empty():
				_leave_gank("proie_partie")
				return false
			_route = route
			_gank_arrived_at = -1.0
			post = _route[_route.size() - 1]
	elif Game.time - float(BotJungle.last_seen(hero.team, _prey)[1]) > 7.0:
		_leave_gank("proie_perdue")
		return false
	while _route.size() > 1 and hero.flat_dist_to(_route[0]) < 2.0:
		_route.remove_at(0)
	var arrived := _route.size() == 1 and hero.flat_dist_to(post) < 1.8
	if arrived and _gank_arrived_at < 0.0:
		_gank_arrived_at = Game.time
	var d := hero.flat_dist_to(_prey_pos)
	# À l'affût derrière les arbres, on laisse la proie approcher quelques secondes ; on charge
	# dès qu'elle est proche, ou à la fin de l'attente si elle est restée à portée de course.
	var waited := arrived and Game.time - _gank_arrived_at > 6.0
	if visible and (d < 7.5 or (arrived and d < 15.0) or (waited and d < 26.0)):
		var their := _prey.hp / _prey.max_hp
		var outnumbered := _heroes_near(_prey_pos, 12.0, 1 - hero.team) - 1 > _heroes_near(_prey_pos, 16.0, hero.team)
		if outnumbered or not (hp_ratio >= their * 0.7 or their < 0.4):
			_leave_gank("defavorable")
			return false
		# À l'assaut : la suite est un combat ordinaire.
		var prey := _prey
		mode = Mode.LANE
		_prey = null
		_route.clear()
		_gank_ready_at = Game.time + (randf_range(30.0, 45.0) if hero.jungler else randf_range(45.0, 70.0))
		_fight(prey)
		return true
	if arrived:
		if waited:
			_leave_gank("attente")
			return false
		hero.target = null
		return true
	hero.target = null
	if not hero.moving or hero.move_goal.distance_to(_route[0]) > 1.0:
		hero.move_to(_route[0])
	return true


## Abandonne camp et embuscade en cours (retraite, mort).
func _leave_forest_plans() -> void:
	if mode == Mode.JUNGLE:
		_leave_jungle(20.0)
	elif mode == Mode.GANK:
		_leave_gank("retraite")


# --- Perception ------------------------------------------------------------

func _visible_enemy_hero(radius: float) -> Hero:
	return Game.closest_unit(hero.global_position, radius, func(u: Unit) -> bool:
		return u.kind == Unit.Kind.HERO and u.team != hero.team and u.visible_to[hero.team]) as Hero


## Héros ennemi qui nous a frappés il y a moins de `within` secondes (le plus récent), ou null.
func _recent_attacker(within: float) -> Hero:
	var best: Hero = null
	var best_t := Game.time - within
	for u in hero.last_hero_damage:
		if not is_instance_valid(u):
			continue
		var h := u as Hero
		if h == null or h.dead or h.team == hero.team:
			continue
		var t: float = hero.last_hero_damage[u]
		if t >= best_t:
			best_t = t
			best = h
	return best


## Nombre de héros vivants de l'équipe `team` autour de `p`, sans nous compter ; les ennemis
## ne comptent que si notre équipe les voit.
func _heroes_near(p: Vector3, radius: float, team: int) -> int:
	var n := 0
	for h in Game.heroes:
		if h == hero or h.dead or h.team != team or (team != hero.team and not h.visible_to[hero.team]):
			continue
		if Vector2(h.global_position.x - p.x, h.global_position.z - p.z).length() <= radius:
			n += 1
	return n


func _no_enemies_near(radius: float) -> bool:
	return Game.closest_unit(hero.global_position, radius, func(u: Unit) -> bool:
		return u.team != hero.team and u.team != Game.NEUTRAL and u.kind != Unit.Kind.TOWER and u.kind != Unit.Kind.NEXUS) == null


func _enemy_tower_covering(p: Vector3) -> Tower:
	for t in Game.towers:
		if t.dead or t.team == hero.team:
			continue
		if Vector2(t.global_position.x - p.x, t.global_position.z - p.z).length() <= t.attack_range + t.radius + 1.0:
			return t
	return null


## Une de nos tours couvre-t-elle `p` ?
func _allied_tower_covering(p: Vector3) -> Tower:
	for t in Game.towers:
		if t.dead or t.team != hero.team:
			continue
		if Vector2(t.global_position.x - p.x, t.global_position.z - p.z).length() <= t.attack_range + t.radius:
			return t
	return null


## La tour vise-t-elle un sbire (et pas nous) ? On peut alors s'approcher.
func _tower_busy(t: Tower) -> bool:
	return is_instance_valid(t.target) and t.target != hero and t.target.kind == Unit.Kind.MINION


## Sbire à frapper ; `danger` : héros ennemi plus fort que nous, dont on ne s'approche pas.
func _pick_minion(danger: Hero = null) -> Unit:
	var best: Unit = null
	var best_score := INF
	# Nouvelle cible à 10 m ; la cible en cours reste valable jusqu'à 13 m (sans quoi un sbire au bord
	# du cercle fait alterner farm et retour au front à chaque décision).
	for u in Game.find_units(hero.global_position, 13.0, func(u: Unit) -> bool:
			return u.kind == Unit.Kind.MINION and u.team != hero.team and u.visible_to[hero.team]):
		if u != hero.target and hero.flat_distance(u) > 10.0 + u.radius:
			continue
		var tower := _enemy_tower_covering(u.global_position)
		if tower != null and not _tower_busy(tower):
			continue
		if danger != null and _flat(_strike_spot(u), danger.global_position) < hero.bot_backoff_safe():
			continue
		var score := u.hp + hero.flat_distance(u) * 10.0
		if u == hero.target:
			score -= 150.0 # on garde sa cible : pas de va-et-vient entre deux sbires de valeur proche
		if u.hp <= hero.get_attack_damage() * 1.05:
			score -= 1000.0 # coup de grâce : l'or va à celui qui achève
		if score < best_score:
			best_score = score
			best = u
	# Refus : un sbire allié qu'un coup achève, quand il n'y a pas de coup de grâce adverse à porter.
	if best_score > -500.0:
		for u in Game.find_units(hero.global_position, hero.attack_range + 3.0, func(u: Unit) -> bool:
				return u.kind == Unit.Kind.MINION and u.team == hero.team and hero.can_deny(u)):
			if u.hp <= hero.get_attack_damage() * 1.05 and (danger == null or _flat(_strike_spot(u), danger.global_position) >= hero.bot_backoff_safe()):
				return u
	return best


## Rachat : seulement quand l'attente est longue et qu'il reste de quoi s'équiper ensuite,
## ou quand une tour de la base est menacée (la partie peut se jouer pendant l'attente).
func _consider_buyback() -> void:
	if hero.buyback_cooldown_left() > 0.0 or hero.respawn_left < 15.0:
		return
	var cost := hero.buyback_cost()
	if hero.gold < cost:
		return
	var base_threat := false
	for t in Game.towers:
		if t.team == hero.team and t.tier >= 2 and not t.dead and not t.invulnerable and t.hp < t.max_hp * 0.6:
			base_threat = true
			break
	if base_threat or hero.gold >= cost + 1200.0:
		hero.try_buyback()


## Où l'on se tiendra pour frapper `u` : sur place si on l'atteint déjà, sinon au bord de notre portée.
func _strike_spot(u: Unit) -> Vector3:
	var reach := hero.attack_range + hero.radius + u.radius
	var off := hero.global_position - u.global_position
	off.y = 0.0
	if off.length() <= reach:
		return hero.global_position
	return u.global_position + off.normalized() * reach


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _allied_minions_near(p: Vector3, radius: float) -> int:
	return Game.find_units(p, radius, func(u: Unit) -> bool:
		return u.kind == Unit.Kind.MINION and u.team == hero.team).size()


## Y a-t-il des sbires ennemis à farmer sur le front de notre voie ? (ceux que l'équipe voit,
## hors de la protection d'une tour)
func _lane_work() -> bool:
	var n := 0
	for u in Game.find_units(_front, 15.0, func(u: Unit) -> bool:
			return u.kind == Unit.Kind.MINION and u.team != hero.team and u.visible_to[hero.team]):
		var tower := _enemy_tower_covering(u.global_position)
		if tower == null or _tower_busy(tower):
			n += 1
	return n >= 2


## Notre voie est-elle attaquée ? (héros ennemi ou sbires en vue près de notre tour la plus avancée)
func _lane_threatened() -> bool:
	var guard: Unit = null
	for t in Game.towers:
		if t.team == hero.team and t.lane == hero.lane and not t.dead and (guard == null or t.tier < (guard as Tower).tier):
			guard = t
	var center: Vector3 = guard.global_position if guard != null else Game.NEXUS_POS[hero.team]
	var minions := 0
	for u in Game.find_units(center, 17.0, func(u: Unit) -> bool:
			return u.team == 1 - hero.team and u.visible_to[hero.team] and (u.kind == Unit.Kind.MINION or u.kind == Unit.Kind.HERO)):
		if u.kind == Unit.Kind.HERO:
			return true
		minions += 1
	return minions >= 2


## Position juste derrière le sbire allié le plus avancé de la voie, sinon près de notre tour la plus
## avancée. Jamais en retrait de cette tour : quand une vague sort de la base, on l'attend à la tour
## au lieu de rebrousser chemin à sa rencontre.
func _lane_front() -> Vector3:
	var tower_front := Vector3.INF
	var front_tower: Tower = null
	for t in Game.towers:
		if t.team == hero.team and t.lane == hero.lane and not t.dead and (front_tower == null or t.tier < front_tower.tier):
			front_tower = t
	if front_tower != null:
		var to_enemy: Vector3 = Game.NEXUS_POS[1 - hero.team] - front_tower.global_position
		to_enemy.y = 0.0
		tower_front = front_tower.global_position + to_enemy.normalized() * 3.0
	var best: Minion = null
	var best_prog := -1.0
	for u in Game.units:
		if not (u is Minion) or u.team != hero.team or u.dead:
			continue
		var m := u as Minion
		if m.lane != hero.lane:
			continue
		var prog := m.progress()
		if prog > best_prog:
			best_prog = prog
			best = m
	if best != null:
		# Centre de la tête de vague (les sbires à quelques pas du premier) : quand le premier tombe ou
		# piétine au contact, le front bouge peu, et le héros ne fait pas demi-tour pour si peu.
		var head := Vector3.ZERO
		var n := 0
		for u in Game.find_units(best.global_position, 6.0, func(u: Unit) -> bool:
				return u is Minion and u.team == hero.team and (u as Minion).lane == hero.lane):
			head += u.global_position
			n += 1
		head = head / n if n > 0 else best.global_position
		var back := best.path[maxi(best.waypoint - 1, 0)] - head
		back.y = 0.0
		var wave_front := head + back.normalized() * 3.0 if back.length() > 0.1 else head
		if tower_front == Vector3.INF or _lane_s(wave_front) >= _lane_s(tower_front):
			return wave_front
		return tower_front
	if tower_front != Vector3.INF:
		return tower_front
	return Game.NEXUS_POS[hero.team]


## Abscisse curviligne de `p` le long de notre voie (mètres depuis notre base) : pour comparer
## deux points d'une voie coudée.
func _lane_s(p: Vector3) -> float:
	var path := Game.lane_path(hero.lane, hero.team)
	var best_d := INF
	var best_s := 0.0
	var acc := 0.0
	var q := Vector2(p.x, p.z)
	for i in range(path.size() - 1):
		var a := Vector2(path[i].x, path[i].z)
		var b := Vector2(path[i + 1].x, path[i + 1].z)
		var ab := b - a
		var t := clampf((q - a).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
		var d := q.distance_to(a + ab * t)
		if d < best_d:
			best_d = d
			best_s = acc + ab.length() * t
		acc += ab.length()
	return best_s
