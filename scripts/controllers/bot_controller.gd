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
	if hp_ratio < 0.2 or (hero.mana < 30.0 and hp_ratio < 0.35):
		retreating = true
	if retreating:
		_leave_forest_plans()
		if hero.can_shop() and hp_ratio > 0.95:
			retreating = false
		else:
			_retreat()
			return
	if hero.recall_left > 0.0:
		return
	_juke = Vector3.INF
	_front = _lane_front()
	_threatened = _lane_threatened()

	if mode == Mode.GANK and _gank_step(hp_ratio):
		return

	var enemy := _visible_enemy_hero(hero.bot_engage_range())
	if enemy != null:
		var their_ratio := enemy.hp / enemy.max_hp
		var covered := _enemy_tower_covering(enemy.global_position) != null
		# Agressif : engage dès que l'échange n'est pas trop défavorable, plonge sur une cible affaiblie.
		var favorable := hp_ratio >= their_ratio * 0.7 or their_ratio < 0.4
		if favorable and (not covered or their_ratio < 0.25):
			if mode == Mode.JUNGLE:
				_leave_jungle(8.0)
			_fight(enemy)
			return
		if not favorable:
			# Surprise en forêt par plus fort que soi : on lâche le camp et on regagne la voie.
			if mode == Mode.JUNGLE:
				_leave_jungle(20.0)
			if hero.flat_distance(enemy) < 5.0:
				_back_off(enemy)
				return

	if mode == Mode.JUNGLE and _jungle_step(hp_ratio):
		return

	var structure := Game.closest_unit(hero.global_position, 12.0, func(u: Unit) -> bool:
		return (u.kind == Unit.Kind.TOWER or u.kind == Unit.Kind.NEXUS) and u.team != hero.team and not u.invulnerable)
	if structure != null and not (structure.kind == Unit.Kind.NEXUS or _allied_minions_near(structure.global_position, structure.attack_range + 1.0) >= 2):
		structure = null

	# Occasions à saisir en dehors d'un siège : embuscade, monstre épique.
	if structure == null and (_try_gank(hp_ratio) or _try_epic(hp_ratio)):
		return

	var minion := _pick_minion()
	if minion != null:
		hero.target = minion
		hero.bot_farm(minion)
		return

	if structure != null:
		hero.target = structure
		return

	# Voie calme : un tour en forêt.
	if _try_jungle(hp_ratio):
		return

	hero.target = null
	if hero.flat_dist_to(_front) > 2.5 and (not hero.moving or hero.move_goal.distance_to(_front) > 2.0):
		hero.move_to(_front)


# --- Comportements ---------------------------------------------------------

func _fight(enemy: Hero) -> void:
	hero.target = enemy
	var d := hero.flat_distance(enemy)
	var aim := enemy.global_position + enemy.velocity * clampf(d / 40.0, 0.0, 0.5)
	hero.bot_fight(enemy, d, aim)


func _back_off(enemy: Hero) -> void:
	hero.target = null
	var away := hero.global_position - enemy.global_position
	away.y = 0.0
	hero.move_to(Game.snap_to_nav(hero.global_position + away.normalized() * 6.0))


## Retraite vers l'église. Tant qu'un poursuivant est en vue, on cherche à rompre sa ligne de
## vue (sentier de la forêt, bouquet d'arbres) sans trop s'écarter du chemin ; on ne se rappelle
## qu'une fois le poursuivant semé depuis quelques secondes.
func _retreat() -> void:
	hero.target = null
	var home := Game.church_front(hero.team)
	var threat := _visible_enemy_hero(12.0)
	if threat != null:
		_threat_time = Game.time
	var calm := Game.time - _threat_time > 2.5
	if calm and hero.flat_dist_to(home) > Game.FOUNTAIN_RADIUS + 10.0 and _no_enemies_near(10.0):
		if hero.recall_left <= 0.0:
			hero.start_recall()
		return
	if hero.recall_left > 0.0:
		return
	var dest := home
	if threat != null and Game.time >= _juke_check_at:
		_juke_check_at = Game.time + 1.2
		var spot := BotJungle.juke_point(hero, threat.global_position, home)
		if spot != Vector3.INF:
			_juke = spot
			_juke_until = Game.time + 5.0
	if _juke != Vector3.INF:
		if Game.time > _juke_until or hero.flat_dist_to(_juke) < 1.5 or calm:
			_juke = Vector3.INF
		else:
			dest = _juke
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
	if Game.time < _jungle_ready_at or hero.level < 2 or hp_ratio < 0.6 or _threatened or _lane_work():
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
	if mode != Mode.LANE or Game.time < _gank_ready_at or hero.level < 3 or hp_ratio < 0.7 or hero.mana < hero.max_mana * 0.4 or _threatened:
		return false
	var best: Hero = null
	var best_score := INF
	var best_allies := 0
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
		if allies == 0 and (their > 0.9 or hp_ratio < their):
			continue
		var score := their * 40.0 + d * 0.4 - allies * 25.0
		if score < best_score:
			best_score = score
			best = h
			best_allies = allies
	if best == null:
		return false
	# Occasion nette (un allié est déjà au contact, ou nous sommes en chemin vers notre voie) :
	# on la saisit presque toujours ; sinon, seulement de temps en temps.
	var keen := best_allies > 0 or hero.flat_dist_to(_front) > 20.0
	if randf() > (0.6 if keen else 0.25):
		return false
	var route := BotJungle.plan_ambush(hero, best.global_position, 100.0)
	if route.is_empty():
		_gank_check_at += 4.0
		return false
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
	_gank_ready_at = Game.time + randf_range(60.0, 100.0)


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
		_gank_ready_at = Game.time + randf_range(60.0, 100.0)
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


## La tour vise-t-elle un sbire (et pas nous) ? On peut alors s'approcher.
func _tower_busy(t: Tower) -> bool:
	return is_instance_valid(t.target) and t.target != hero and t.target.kind == Unit.Kind.MINION


func _pick_minion() -> Unit:
	var best: Unit = null
	var best_score := INF
	for u in Game.find_units(hero.global_position, 10.0, func(u: Unit) -> bool:
			return u.kind == Unit.Kind.MINION and u.team != hero.team and u.visible_to[hero.team]):
		var tower := _enemy_tower_covering(u.global_position)
		if tower != null and not _tower_busy(tower):
			continue
		var score := u.hp + hero.flat_distance(u) * 10.0
		if u.hp <= hero.get_attack_damage() * 1.05:
			score -= 1000.0 # coup de grâce : l'or va à celui qui achève
		if score < best_score:
			best_score = score
			best = u
	# Refus : un sbire allié qu'un coup achève, quand il n'y a pas de coup de grâce adverse à porter.
	if best_score > -500.0:
		for u in Game.find_units(hero.global_position, hero.attack_range + 3.0, func(u: Unit) -> bool:
				return u.kind == Unit.Kind.MINION and u.team == hero.team and hero.can_deny(u)):
			if u.hp <= hero.get_attack_damage() * 1.05:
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


## Position juste derrière le sbire allié le plus avancé de la voie, sinon près de notre tour la plus avancée.
func _lane_front() -> Vector3:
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
		var back := best.path[maxi(best.waypoint - 1, 0)] - best.global_position
		back.y = 0.0
		return best.global_position + back.normalized() * 3.0 if back.length() > 0.1 else best.global_position
	var front_tower: Tower = null
	for t in Game.towers:
		if t.team == hero.team and t.lane == hero.lane and not t.dead and (front_tower == null or t.tier < front_tower.tier):
			front_tower = t
	if front_tower != null:
		var to_enemy: Vector3 = Game.NEXUS_POS[1 - hero.team] - front_tower.global_position
		to_enemy.y = 0.0
		return front_tower.global_position + to_enemy.normalized() * 3.0
	return Game.NEXUS_POS[hero.team]
