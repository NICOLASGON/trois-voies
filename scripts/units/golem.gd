class_name Golem
extends Hero
## Le Golem : colosse de roche moussue qui roule dans la mêlée, la cloue sur place et encaisse.
##  Q  Pointes de roche : frappe le sol ; une rangée de pics jaillit en ligne, blesse, projette en l'air et étourdit.
##  W  Peau de granit : des rochers se plaquent sur son torse et son dos ; bouclier et armure pendant 10 s.
##  E  Roulade : ses pierres se resserrent en un rocher qui roule vers le curseur ; blesse les ennemis percutés et les envoie voler.
##  R  Éboulement : des rochers s'abattent d'un coup (0,9 s) sur une zone (dégâts, ralentissement), puis un dernier bloc
##     étourdit tout ce qui s'y trouve encore (niveaux 6, 11 et 16).
## À sa mort il s'écroule en tas de pierres, qui se rassemblent quand il réapparaît.

const STONE := Color(0.62, 0.58, 0.52)
const GRANITE := Color(0.36, 0.37, 0.41) ## plus sombre que son corps : l'armure se voit
const AMBER := Color(1.0, 0.68, 0.2)
const SPIKES_WIDTH := 7.5
const SPIKES_TOSS := 3.6 ## hauteur à laquelle les pics projettent leurs victimes
const SPIKES_AIR := 0.7 ## durée du vol ; avec SPIKES_TRAVEL, reste sous l'étourdissement de rang 1
const SPIKES_DELAY := 0.25 ## du lancer au poing qui touche le sol
const GRANITE_TIME := 10.0
const ROLL_TIME := 0.5
const ROLL_WIDTH := 1.6
const ROLL_TURN := 6.5 ## distance d'un tour complet du rocher (sa circonférence, voir BALL_RADIUS dans golem_rocks.py)
const ROLL_LANDING := 2.2
const ROLL_PUSH := 6.0 ## distance à laquelle le rocher projette ceux qu'il percute
const ROLL_PUSH_TIME := 0.5
const ROLL_TOSS := 1.8 ## hauteur de cette projection
const AVALANCHE_RADIUS := 5.0
const AVALANCHE_DELAY := 0.5
const AVALANCHE_TIME := 0.9 ## toutes les roches, dernier bloc compris, tombent en moins d'une seconde
const AVALANCHE_TICK := 0.25 ## quatre impulsions de dégâts sur la durée
const SPAWN_TIME := 0.9 ## durée du rassemblement des pierres à la réapparition

var _left_fist := false ## poing de la prochaine attaque de base


func _init() -> void:
	super._init()
	display_name = "Golem"
	color = Color(0.66, 0.62, 0.55)
	ranged = false
	attack_range = 1.9
	radius = 0.9
	height = 2.8
	base_hp = 760.0
	base_ad = 72.0 ## la frappe la plus lourde du jeu, pour la cadence la plus lente au corps à corps
	base_armor = 34.0
	base_as = 0.62
	base_mana = 260.0
	base_ms = 6.2
	primary = "str"
	base_str = 27.0
	str_per_level = 3.6
	base_agi = 11.0
	agi_per_level = 1.3
	base_int = 14.0
	int_per_level = 1.5
	hp_per_level = 56.0
	armor_per_level = 3.9
	as_growth = 0.011
	mana_per_level = 12.5
	bot_build = ["boots", "brassard", "haubert", "errant", "heart", "reliquaire", "maillet", "scapulaire"]
	abilities = [
		{"id": "q", "name": "Pointes de roche", "desc": "Frappe le sol du poing : une longue et large bande de pics jaillit en ligne droite, blesse, projette très haut et étourdit tous les ennemis sur son passage.",
			"cd": 0.0, "range": 18.0, "aim": "line", "width": SPIKES_WIDTH, "icon": "spikes",
			"ranks": {"damage": [75, 125, 175, 225], "stun": [0.95, 1.05, 1.15, 1.25], "range": [16.5, 17.0, 17.5, 18.0], "cooldown": [14.5, 14.0, 13.5, 13.0], "mana": [60, 65, 70, 75]},
			"scale": {"damage": {"lvl": 11.0, "ad": 0.5}},
			"tip": [["Dégâts", "damage", ""], ["Étourdissement", "stun", "s"], ["Portée", "range", "m"]]},
		{"id": "w", "name": "Peau de granit", "desc": "Entrechoque ses poings et arrache au sol des rochers qui se plaquent sur son torse et son dos : bouclier et armure pendant 10 s.",
			"cd": 0.0, "range": 0.0, "aim": "self", "icon": "granite",
			"ranks": {"shield": [90, 150, 210, 270], "armor": [12, 18, 24, 30], "cooldown": [21.0, 20.0, 19.0, 18.0], "mana": [60, 65, 70, 75]},
			"scale": {"shield": {"lvl": 10.0}},
			"tip": [["Bouclier", "shield", ""], ["Armure", "armor", "+"]]},
		{"id": "e", "name": "Roulade", "desc": "Se met en boule et roule vers le curseur : blesse les ennemis percutés en chemin et à l'arrivée, et les envoie voler sur 6 m.",
			"cd": 0.0, "range": 10.5, "aim": "dash", "mobility": true, "icon": "boulder",
			"ranks": {"damage": [65, 105, 145, 185], "range": [7.5, 8.5, 9.5, 10.5], "cooldown": [18.0, 17.0, 16.0, 15.0], "mana": [50, 50, 50, 50]},
			"scale": {"damage": {"lvl": 9.0, "ad": 0.4}},
			"tip": [["Dégâts", "damage", ""], ["Distance", "range", "m"]]},
		{"id": "r", "name": "Éboulement", "desc": "Une volée de rochers s'abat sur la zone en moins d'une seconde : dégâts toutes les 0,25 s et ralentissement de 35 %. Un dernier bloc s'écrase aussitôt au centre : dégâts et étourdissement de 1 s dans toute la zone.", "ult": true,
			"cd": 0.0, "range": 10.0, "aim": "area", "radius": AVALANCHE_RADIUS, "icon": "rockfall",
			"ranks": {"tick": [32, 47, 62], "damage": [100, 150, 200], "cooldown": [105.0, 95.0, 85.0], "mana": [110, 135, 160]},
			"scale": {"tick": {"lvl": 1.5}, "damage": {"lvl": 8.0, "ad": 0.5}},
			"tip": [["Dégâts par impulsion", "tick", ""], ["Dégâts du dernier bloc", "damage", ""]]},
	]
	# Pointes d'abord (contrôle), Roulade ensuite pour engager, Peau de granit en dernier.
	bot_skill_order = ["q", "e", "q", "w", "q", "r", "q", "e", "e", "e", "r", "w", "w", "w", "s",
		"r", "s", "s", "s", "s", "s", "s", "s", "s", "s"]


func _cast_ability(id: String, dir: Vector3, dist: float, _point: Vector3) -> bool:
	match id:
		"q":
			anim("spikes", 0.6)
			busy_time = SPIKES_DELAY + 0.1
			stop_moving()
			get_tree().create_timer(SPIKES_DELAY, false).timeout.connect(
				_spikes.bind(global_position, dir, spell_value("q", "range"), spell_value("q", "damage"), spell_value("q", "stun")))
		"w":
			anim("harden", 0.5)
			add_shield(spell_value("w", "shield"), GRANITE_TIME)
			add_buff("armor", spell_value("w", "armor"), GRANITE_TIME)
			SpellFx.stone_guard(self, GRANITE, GRANITE_TIME)
		"e":
			var length := clampf(dist, 2.0, spell_value("e", "range"))
			var start := global_position
			var end := Game.snap_to_nav(start + dir * length)
			length = maxf(Vector2(end.x - start.x, end.z - start.z).length(), 0.1) # un mur a pu l'arrêter plus tôt
			var dmg := spell_value("e", "damage")
			# Ennemis sur le trajet : chacun est percuté quand le rocher l'atteint.
			var hits: Array[Unit] = []
			for u in Game.find_units(start + dir * length * 0.5, length * 0.5 + ROLL_WIDTH, ability_can_hit):
				var rel := u.global_position - start
				rel.y = 0.0
				var along := clampf(rel.dot(dir), 0.0, length)
				if (rel - dir * along).length() <= ROLL_WIDTH + u.radius:
					# Instant du contact : dash_to ralentit en fin de course (QUAD, EASE_OUT).
					var at := ROLL_TIME * (1.0 - sqrt(1.0 - clampf(along - radius, 0.0, length) / length))
					get_tree().create_timer(maxf(at, 0.02), false).timeout.connect(
						_roll_hit.bind(u, hits, start + dir * along, dir, dmg))
			# Un ou deux tours selon la distance, pour rouler sans patiner.
			anim("roll_long" if length > ROLL_TURN * 1.5 else "roll", ROLL_TIME + 0.15)
			dash_to(end, ROLL_TIME)
			get_tree().create_timer(ROLL_TIME, false).timeout.connect(_roll_end.bind(hits, dir, dmg))
		"r":
			anim("avalanche", 0.75)
			busy_time = AVALANCHE_DELAY
			stop_moving()
			var center := Game.snap_to_nav(global_position + dir * minf(dist, 10.0))
			Effects.telegraph(center, AVALANCHE_RADIUS, STONE, AVALANCHE_DELAY)
			get_tree().create_timer(AVALANCHE_DELAY, false).timeout.connect(
				_avalanche.bind(center, spell_value("r", "tick"), spell_value("r", "damage")))
		_:
			return false
	return true


## Les pics jaillissent : tout ennemi dans la bande, de `from` sur `length` mètres, est blessé, projeté en l'air et étourdi.
func _spikes(from: Vector3, dir: Vector3, length: float, dmg: float, stun: float) -> void:
	if dead:
		return
	SpellFx.rock_spikes(from + dir * 1.0, dir, length - 1.0, STONE, SPIKES_WIDTH)
	for u in Game.find_units(from + dir * length * 0.5, length * 0.5 + SPIKES_WIDTH, ability_can_hit):
		var rel := u.global_position - from
		rel.y = 0.0
		var along := rel.dot(dir)
		if along < -u.radius or along > length + u.radius:
			continue
		if absf(rel.dot(Vector3(-dir.z, 0.0, dir.x))) <= SPIKES_WIDTH * 0.5 + u.radius:
			u.take_damage(dmg, self)
			u.apply_stun(stun)
			# Chacun décolle quand la vague de pics l'atteint.
			if not u.dead and u.can_move:
				SpellFx.toss(u, SPIKES_TOSS, SPIKES_AIR, clampf(along / length, 0.0, 1.0) * SpellFx.SPIKES_TRAVEL)


## Le rocher percute `victim` en passant au point `at` : dégâts, et l'ennemi est projeté de côté et vers
## l'avant, comme une quille. `hits` : ennemis déjà percutés par cette Roulade (une seule fois chacun).
func _roll_hit(victim: Variant, hits: Array[Unit], at: Vector3, dir: Vector3, dmg: float) -> void:
	if dead or not is_instance_valid(victim): # un sbire a pu mourir et disparaître entre-temps
		return
	var u := victim as Unit
	if u.dead or hits.has(u):
		return
	var side := u.global_position - at
	side.y = 0.0
	if side.length() > ROLL_WIDTH + u.radius + 1.0:
		return # il s'est écarté à temps
	hits.append(u)
	side -= dir * side.dot(dir)
	if side.length() < 0.1: # en plein dans l'axe : d'un côté ou de l'autre
		side = Vector3(-dir.z, 0.0, dir.x) * (1.0 if randf() < 0.5 else -1.0)
	_bowl_over(u, (side.normalized() + dir * 0.8).normalized(), dmg)


## Fin de la Roulade : ceux qui se trouvent au point d'arrivée sont projetés tout autour.
func _roll_end(hits: Array[Unit], dir: Vector3, dmg: float) -> void:
	if dead:
		return
	SpellFx.ground_slam(global_position, ROLL_LANDING, STONE, false)
	for u in Game.find_units(global_position, ROLL_LANDING, ability_can_hit):
		if hits.has(u):
			continue
		hits.append(u)
		var away := u.global_position - global_position
		away.y = 0.0
		_bowl_over(u, (away.normalized() + dir * 0.5).normalized() if away.length() > 0.1 else dir, dmg)


## Blesse `u` et l'envoie voler dans la direction `push`, sans lui faire traverser de mur.
func _bowl_over(u: Unit, push: Vector3, dmg: float) -> void:
	u.take_damage(dmg, self)
	if u.dead or not u.can_move:
		return
	var room := 0.0
	while room < ROLL_PUSH:
		var next := u.global_position + push * (room + 0.5)
		next.y = 0.0
		if Game.snap_to_nav(next).distance_to(next) > 0.6:
			break
		room += 0.5
	u.knockback(push, maxf(room, 0.5), ROLL_PUSH_TIME)
	SpellFx.toss(u, ROLL_TOSS, ROLL_PUSH_TIME)


## Les rochers tombent sur `center` pendant AVALANCHE_TIME, puis le dernier bloc s'y écrase.
func _avalanche(center: Vector3, tick: float, final_dmg: float) -> void:
	SpellFx.rockfall(center, AVALANCHE_RADIUS, AVALANCHE_TIME, STONE)
	GroundZone.spawn(center, team, AVALANCHE_RADIUS, AVALANCHE_TIME, STONE, func(z: GroundZone) -> void:
		for u in z.units_inside(ability_can_hit):
			u.take_damage(tick, self)
			u.apply_slow(0.35, 0.7), AVALANCHE_TICK)
	var fall := 0.45
	var tree := get_tree()
	tree.create_timer(AVALANCHE_TIME - fall, false).timeout.connect(func() -> void:
		Effects.telegraph(center, AVALANCHE_RADIUS, AMBER, fall)
		SpellFx.boulder(center, AVALANCHE_RADIUS, fall, STONE))
	tree.create_timer(AVALANCHE_TIME, false).timeout.connect(func() -> void:
		for u in Game.find_units(center, AVALANCHE_RADIUS, ability_can_hit):
			u.take_damage(final_dmg, self)
			u.apply_stun(1.0))


func bot_fight(enemy: Hero, d: float, aim: Vector3) -> void:
	if can_cast_id("e") and d > 3.5 and d < spell_value("e", "range") - 0.5:
		cast_id("e", aim)
	if can_cast_id("q") and d < 14.0:
		cast_id("q", aim)
	if can_cast_id("r") and d < 9.0 and (enemy.is_stunned() or enemy.hp / enemy.max_hp < 0.7):
		cast_id("r", aim)
	if can_cast_id("w") and d < 4.5:
		cast_id("w", global_position)


func bot_escape(threat: Hero, home: Vector3) -> void:
	if can_cast_id("w") and flat_distance(threat) < 5.0:
		cast_id("w", global_position)
	if can_cast_id("e"):
		cast_id("e", global_position + (home - global_position).normalized() * spell_value("e", "range"))
	elif can_cast_id("q") and flat_distance(threat) < 6.0:
		cast_id("q", threat.global_position)


func bot_farm(minion: Unit) -> void:
	if mana > max_mana * 0.7 and can_cast_id("q") and flat_distance(minion) < 6.0 and randf() < 0.1:
		cast_id("q", minion.global_position)


func bot_engage_range() -> float:
	return 12.0


## Réapparition : le temps que les pierres se rassemblent, il ne bouge pas.
func respawn() -> void:
	super.respawn()
	busy_time = SPAWN_TIME


func _respawn_visual() -> void:
	super._respawn_visual()
	if model != null:
		model.play_action("spawn", SPAWN_TIME, 0.0)


## Attaques de base : un poing puis l'autre.
func _attack_anim() -> void:
	super._attack_anim()
	_swap_fist()


func puppet_anim(role: String, duration: float) -> void:
	super.puppet_anim(role, duration)
	if role == "attack":
		_swap_fist()


func _swap_fist() -> void:
	_left_fist = not _left_fist
	if model != null:
		model.roles["attack"] = "Attack_L" if _left_fist else "Attack_R"


func _build_visual() -> void:
	# Modèle maison (Blender, voir assets/characters/golem), au gabarit du rig Large de KayKit,
	# avec ses propres animations : un os par pierre, pour qu'il s'écroule vraiment en tas.
	setup_model("golem/StoneGolem", 0.8, [], {
		"idle": "Idle",
		"move": "Run",
		"attack": "Attack_R",
		"death": "Death",
		"spawn": "Spawn",
		"spikes": "Spell_Spikes",
		"harden": "Spell_Harden",
		"roll": "Spell_Roll",
		"roll_long": "Spell_Roll_Long",
		"avalanche": "Spell_Avalanche",
		"channel": "Channel",
	})
