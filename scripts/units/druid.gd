class_name Druid
extends Hero
## Le Druide : gardien des bois à deux formes. Homme, il entrave et soigne à distance ; son ultime le
## change pour un temps en ours, combattant de mêlée massif. Chaque forme a ses propres sorts Q W E, aux
## mêmes rangs, mais dont les recharges sont séparées.
##  Q  Ronces (zone : blesse et immobilise)             | ours : Coup de griffes (cône : blesse et ralentit)
##  W  Sève de vie (soigne les héros alliés autour)     | ours : Rugissement (ralentit et affaiblit autour)
##  E  Peau d'écorce (bouclier et vitesse)              | ours : Charge (bond qui étourdit)
##  R  Forme d'ours (niveaux 6, 11 et 16)

const LEAF := Color(0.45, 0.8, 0.3)
const SPIRIT := Color(0.5, 1.0, 0.45)
const ROAR := Color(0.42, 0.3, 0.14)
const CLAW := Color(1.0, 0.72, 0.4)
const MODEL_SCALE := 0.9
const BEAR_SCALE := 0.8

const THORNS_RANGE := 9.0
const THORNS_RADIUS := 2.4
const THORNS_DELAY := 0.55
const SAP_RADIUS := 7.0
const SAP_TICKS := 4            ## la sève rend encore autant, en 4 fois, une par seconde
const BARK_TIME := 4.0

const CLAWS_REACH := 4.4
const CLAWS_ANGLE := 120.0
const CLAWS_DELAY := 0.2
const ROAR_RADIUS := 5.5
const ROAR_TIME := 3.0
const CHARGE_RADIUS := 2.8
const CHARGE_TIME := 0.32

const SHIFT_DELAY := 0.35       ## incantation, puis l'ours surgit
const HUMAN_RANGE := 6.0
const BEAR_RANGE := 2.0
const BEAR_SPEED := 0.5

var form_left := 0.0            ## durée restante de la forme d'ours
var _human: CharacterModel = null
var _bear: CharacterModel = null
var _form_shown := false        ## forme dont le modèle, les sorts et la portée sont en place
var _human_height := 0.0
var _human_radius := 0.0
var _spells: Array = [[], []]   ## sorts Q W E de l'homme, puis de l'ours


func _init() -> void:
	super._init()
	display_name = "Druide"
	color = Color(0.4, 0.68, 0.28)
	ranged = true
	attack_range = HUMAN_RANGE
	projectile_speed = 26.0
	base_hp = 580.0
	base_ad = 50.0
	base_armor = 19.0
	base_as = 0.67
	base_mana = 340.0
	base_ms = 6.5
	primary = "str"
	base_str = 21.0
	str_per_level = 2.8
	base_agi = 15.0
	agi_per_level = 1.6
	base_int = 20.0
	int_per_level = 2.0
	hp_per_level = 48.0
	armor_per_level = 2.4
	as_growth = 0.012
	mana_per_level = 13.0
	_human_height = height
	_human_radius = radius
	bot_build = ["boots", "brassard", "haubert", "errant", "maillet", "heart", "cognee"]
	abilities = [
		{"id": "q", "name": "Ronces", "desc": "Des ronces jaillissent du sol après un court délai : elles blessent et immobilisent les ennemis de la zone. En ours, ce sort devient Coup de griffes.",
			"cd": 0.0, "range": THORNS_RANGE, "aim": "area", "radius": THORNS_RADIUS, "icon": "druidthorns",
			"ranks": {"damage": [70, 115, 160, 205], "root": [0.9, 1.1, 1.3, 1.5], "cooldown": [13.0, 12.0, 11.0, 10.0], "mana": [60, 65, 70, 75]},
			"scale": {"damage": {"lvl": 9.0, "ad": 0.4}},
			"tip": [["Dégâts", "damage", ""], ["Immobilisation", "root", "s"]]},
		{"id": "w", "name": "Sève de vie", "desc": "Soigne aussitôt le druide et les héros alliés à moins de 7 m, puis leur rend encore autant en 4 s. En ours, ce sort devient Rugissement.",
			"cd": 0.0, "range": SAP_RADIUS, "aim": "self", "icon": "sap",
			"ranks": {"heal": [45, 75, 105, 135], "cooldown": [16.0, 15.0, 14.0, 13.0], "mana": [70, 80, 90, 100]},
			"scale": {"heal": {"lvl": 4.0, "hp": 0.02}},
			"tip": [["Soin immédiat", "heal", ""]]},
		{"id": "e", "name": "Peau d'écorce", "desc": "Se couvre d'écorce pendant 4 s : bouclier et vitesse de déplacement. En ours, ce sort devient Charge.",
			"cd": 0.0, "range": 0.0, "aim": "self", "icon": "bark",
			"ranks": {"shield": [80, 130, 180, 230], "haste": [0.18, 0.22, 0.26, 0.3], "cooldown": [18.0, 17.0, 16.0, 15.0], "mana": [50, 55, 60, 65]},
			"scale": {"shield": {"lvl": 8.0, "hp": 0.04}},
			"tip": [["Bouclier", "shield", ""], ["Vitesse", "haste", "+%"]]},
		{"id": "r", "name": "Forme d'ours", "desc": "Se change en ours : attaques de mêlée, PV, dégâts, armure et vitesse accrus. Ses trois autres sorts deviennent Coup de griffes, Rugissement et Charge, prêts à servir.", "ult": true,
			"cd": 0.0, "range": 0.0, "aim": "self", "icon": "bearform",
			"ranks": {"duration": [18.0, 21.0, 24.0], "hp": [350, 600, 850], "ad": [30, 55, 80], "armor": [12, 18, 24], "cooldown": [100.0, 90.0, 80.0], "mana": [100, 130, 160]},
			"tip": [["Durée", "duration", "s"], ["PV", "hp", "+"], ["Dégâts", "ad", "+"], ["Armure", "armor", "+"]]},
	]
	_spells[0] = abilities.slice(0, 3)
	_spells[1] = [
		{"id": "q", "name": "Coup de griffes", "desc": "Se dresse et abat ses deux pattes : blesse les ennemis devant lui et les ralentit de 35 % pendant 1,5 s.",
			"cd": 0.0, "range": CLAWS_REACH, "aim": "cone", "angle": CLAWS_ANGLE, "icon": "bearclaws",
			"ranks": {"damage": [60, 100, 140, 180], "cooldown": [6.0, 5.5, 5.0, 4.5], "mana": [30, 35, 40, 45]},
			"scale": {"damage": {"lvl": 6.0, "ad": 0.7}},
			"tip": [["Dégâts", "damage", ""]]},
		{"id": "w", "name": "Rugissement", "desc": "Terrifie les ennemis à moins de 5,5 m : pendant 3 s ils sont ralentis et subissent davantage de dégâts.",
			"cd": 0.0, "range": ROAR_RADIUS, "aim": "self", "icon": "bearroar",
			"ranks": {"slow": [0.25, 0.3, 0.35, 0.4], "weak": [1.1, 1.13, 1.16, 1.2], "cooldown": [14.0, 13.0, 12.0, 11.0], "mana": [40, 45, 50, 55]},
			"tip": [["Ralentissement", "slow", "%"], ["Dégâts subis", "weak", "x"]]},
		{"id": "e", "name": "Charge", "desc": "Bondit vers le curseur : blesse et étourdit les ennemis autour du point d'arrivée.",
			"cd": 0.0, "range": 7.5, "aim": "dash", "mobility": true, "icon": "bearcharge",
			"ranks": {"damage": [50, 85, 120, 155], "stun": [0.7, 0.85, 1.0, 1.15], "range": [6.0, 6.5, 7.0, 7.5], "cooldown": [13.0, 12.0, 11.0, 10.0], "mana": [40, 40, 40, 40]},
			"scale": {"damage": {"lvl": 6.0, "ad": 0.4}},
			"tip": [["Dégâts", "damage", ""], ["Étourdissement", "stun", "s"], ["Distance", "range", "m"]]},
	]
	# Ronces et griffes d'abord, Peau d'écorce et Charge ensuite.
	bot_skill_order = ["q", "e", "q", "w", "q", "r", "q", "e", "e", "e", "r", "w", "w", "w", "s",
		"r", "s", "s", "s", "s", "s", "s", "s", "s", "s"]


func _cast_ability(id: String, dir: Vector3, dist: float, _point: Vector3) -> bool:
	match id + ("_bear" if shifted else ""):
		"q":
			anim("thorns", 0.6)
			var center := global_position + dir * minf(dist, THORNS_RANGE)
			center.y = 0.0
			Effects.telegraph(center, THORNS_RADIUS, LEAF, THORNS_DELAY)
			var dmg := spell_value("q", "damage")
			var root := spell_value("q", "root")
			get_tree().create_timer(THORNS_DELAY, false).timeout.connect(_acting.bind(_thorns.bind(center, dmg, root)))
		"w":
			anim("sap", 0.6)
			var amount := spell_value("w", "heal")
			Effects.ring(global_position, SAP_RADIUS, SPIRIT, 0.6)
			for h in Game.heroes:
				if h.team == team and not h.dead and flat_distance(h) <= SAP_RADIUS:
					_heal(h, amount)
					SpellFx.leaves(h, LEAF, SAP_TICKS)
					for k in SAP_TICKS:
						get_tree().create_timer(k + 1.0, false).timeout.connect(h.heal.bind(amount / SAP_TICKS))
		"e":
			anim("bark", 0.5)
			add_shield(spell_value("e", "shield"), BARK_TIME)
			add_buff("ms", spell_value("e", "haste"), BARK_TIME)
			SpellFx.shield_dome(self, LEAF, BARK_TIME)
		"q_bear":
			anim("claws", 0.6)
			busy_time = CLAWS_DELAY + 0.08
			stop_moving()
			_after(CLAWS_DELAY, _claws.bind(dir, spell_value("q", "damage")))
		"w_bear":
			anim("roar", 1.0)
			busy_time = 0.45
			stop_moving()
			SpellFx.shout(global_position, ROAR_RADIUS, ROAR)
			for u in Game.find_units(global_position, ROAR_RADIUS, ability_can_hit):
				u.apply_slow(spell_value("w", "slow"), ROAR_TIME)
				u.apply_vulnerability(spell_value("w", "weak"), ROAR_TIME)
		"e_bear":
			anim("charge", 0.5)
			dash_to(global_position + dir * clampf(dist, 2.0, spell_value("e", "range")), CHARGE_TIME)
			_after(CHARGE_TIME, _charge_land.bind(spell_value("e", "damage"), spell_value("e", "stun")))
		"r", "r_bear":
			_shift(spell_value("r", "duration"))
		_:
			return false
	return true


## Exécute `what` après `delay` s, s'il n'est ni mort ni étourdi entre-temps.
func _after(delay: float, what: Callable) -> void:
	get_tree().create_timer(delay, false).timeout.connect(func() -> void:
		if not dead and not is_stunned():
			_acting(what))


## Effets lancés au nom de son équipe : montrés aux siens même dans le brouillard.
func _acting(what: Callable) -> void:
	var outer := NetEvents.actor_team
	NetEvents.actor_team = team
	what.call()
	NetEvents.actor_team = outer


# --- Sorts -------------------------------------------------------------------------------

func _thorns(center: Vector3, dmg: float, root: float) -> void:
	Effects.thorns(center, THORNS_RADIUS * 0.8, root)
	for u in Game.find_units(center, THORNS_RADIUS, ability_can_hit):
		u.take_damage(dmg, self)
		u.apply_root(root)


func _heal(h: Hero, amount: float) -> void:
	h.heal(amount)
	NetEvents.if_seen(h, func() -> void:
		Effects.floating_text(h.global_position, "+%d" % int(amount), Color(0.5, 1.0, 0.5)))


func _claws(dir: Vector3, dmg: float) -> void:
	SpellFx.claws(global_position, dir, CLAWS_REACH, CLAWS_ANGLE, CLAW)
	var cos_half := cos(deg_to_rad(CLAWS_ANGLE * 0.5))
	for u in Game.find_units(global_position, CLAWS_REACH, ability_can_hit):
		var rel := u.global_position - global_position
		rel.y = 0.0
		if rel.length() > radius + u.radius and rel.normalized().dot(dir) < cos_half:
			continue
		u.take_damage(dmg, self)
		u.apply_slow(0.35, 1.5)


func _charge_land(dmg: float, stun: float) -> void:
	SpellFx.ground_slam(global_position, CHARGE_RADIUS, Color(0.45, 0.38, 0.28))
	for u in Game.find_units(global_position, CHARGE_RADIUS, ability_can_hit):
		u.take_damage(dmg, self)
		u.apply_stun(stun)


# --- Métamorphose ------------------------------------------------------------------------
# `shifted` (Unit) est décidé par l'hôte et diffusé aux clients ; _set_form en tire partout le modèle,
# les sorts, la portée et la carrure. Les bonus de l'ours sont dans recalc_stats.

func _shift(duration: float) -> void:
	if shifted:
		form_left = duration
		return
	anim("shift", 0.6)
	busy_time = SHIFT_DELAY + 0.25
	stop_moving()
	SpellFx.leaves(self, LEAF, 0.8)
	# Une fois lancée, la métamorphose aboutit même s'il est étourdi : seule la mort l'empêche.
	get_tree().create_timer(SHIFT_DELAY, false).timeout.connect(func() -> void:
		if dead:
			return
		form_left = duration
		_change(true)
		anim("rise", 0.9))


func _change(bear: bool) -> void:
	shifted = bear
	if not bear:
		form_left = 0.0
	_set_form(bear)
	recalc_stats() # la part de PV est conservée
	_acting(func() -> void: SpellFx.shapeshift(global_position, 2.6 if bear else 1.8, SPIRIT))


## Met en place la forme (hôte et clients). Les rangs passent d'un jeu de sorts à l'autre.
func _set_form(bear: bool) -> void:
	if bear == _form_shown:
		return
	_form_shown = bear
	TeleportFx.dissolve_abandon(self)
	for i in 3:
		var a: Dictionary = _spells[1 if bear else 0][i]
		a.rank = abilities[i].rank
		_apply_rank(a)
		abilities[i] = a
	ranged = not bear
	attack_range = BEAR_RANGE if bear else HUMAN_RANGE
	height = _human_height * (1.05 if bear else 1.0)
	radius = _human_radius * (1.35 if bear else 1.0)
	if _bear == null:
		return
	_wake(_human, not bear)
	_wake(_bear, bear)
	model = _bear if bear else _human
	model.reset()


static func _wake(m: CharacterModel, on: bool) -> void:
	m.visible = on
	m.process_mode = Node.PROCESS_MODE_INHERIT if on else Node.PROCESS_MODE_DISABLED


func recalc_stats() -> void:
	super.recalc_stats()
	if not shifted:
		return
	var ratio := hp / max_hp if max_hp > 0.0 else 1.0
	max_hp += spell_value("r", "hp")
	hp = max_hp * ratio
	attack_damage += spell_value("r", "ad")
	armor += spell_value("r", "armor")
	move_speed += BEAR_SPEED


func learn_spell(slot: int) -> bool:
	var ok := super.learn_spell(slot)
	if ok and slot == 3 and shifted:
		recalc_stats()
	return ok


func _physics_process(delta: float) -> void:
	super._physics_process(delta)
	if not simulated or dead:
		return
	# Les sorts de l'autre forme se rechargent aussi.
	for a: Dictionary in _spells[0 if _form_shown else 1]:
		a.cd = maxf(0.0, a.cd - delta)
	if shifted:
		form_left -= delta
		if form_left <= 0.0 and busy_time <= 0.0:
			_change(false)


## Clients : la forme suit l'état reçu de l'hôte. Le temps restant, montré sur l'ultime, est décompté ici.
func _process(delta: float) -> void:
	if simulated:
		return
	if shifted != _form_shown:
		_set_form(shifted)
		form_left = spell_value("r", "duration") if shifted else 0.0
	elif shifted:
		form_left = maxf(form_left - delta, 0.0)


func respawn() -> void:
	if shifted:
		shifted = false
		form_left = 0.0
		_set_form(false)
		recalc_stats()
	super.respawn()


func ability_engaged(slot: int) -> bool:
	return slot == 3 and shifted


func ability_badge(slot: int) -> String:
	return "%d s" % ceili(form_left) if slot == 3 and shifted else ""


# --- Visuel ------------------------------------------------------------------------------

func _projectile_look() -> String:
	return "orb"


func _projectile_color() -> Color:
	return SPIRIT


func _build_visual() -> void:
	# Modèles maison (Blender, sources dans tools/druid). Le druide emprunte les animations du Mage.
	setup_model("druid/Druid", MODEL_SCALE, [], {
		"idle": "2H_Melee_Idle",
		"move": "Running_A",
		"attack": "1H_Ranged_Shoot",
		"death": "Death_A",
		"thorns": "Spellcast_Shoot",
		"sap": "Spellcast_Raise",
		"bark": "Block",
		"shift": "Spellcast_Raise",
		"channel": "Spellcasting",
	}, 0.0, "res://assets/characters/Mage.glb")
	_human = model
	if not is_inside_tree():
		return # portrait ou menu : la forme humaine suffit
	_bear = CharacterModel.new("res://assets/characters/druid/Bear.glb", BEAR_SCALE)
	_bear.roles = {
		"idle": "Idle",
		"move": "Run",
		"attack": "Attack",
		"death": "Death",
		"claws": "Spell_Claws",
		"roar": "Spell_Roar",
		"charge": "Spell_Charge",
		"rise": "Rise",
		"channel": "Channel",
	}
	body.add_child(_bear)
	_wake(_bear, false)


# --- IA ----------------------------------------------------------------------------------

func bot_fight(enemy: Hero, d: float, aim: Vector3) -> void:
	if shifted:
		if can_cast_id("e") and d > 3.0 and d < 7.5:
			cast_id("e", aim)
		if can_cast_id("w") and d < ROAR_RADIUS - 0.5:
			cast_id("w", global_position)
		if can_cast_id("q") and d < CLAWS_REACH - 0.4:
			cast_id("q", enemy.global_position)
		return
	if can_cast_id("q") and d < THORNS_RANGE + 1.0:
		cast_id("q", aim)
	if can_cast_id("r") and d < 8.0 and hp > max_hp * 0.3:
		cast_id("r", global_position)
		return
	if can_cast_id("w") and hp < max_hp * 0.7:
		cast_id("w", global_position)
	if can_cast_id("e") and d < 7.0:
		cast_id("e", global_position)


func bot_escape(threat: Hero, home: Vector3) -> void:
	if shifted:
		if can_cast_id("e"):
			cast_id("e", global_position + (home - global_position).normalized() * 7.5)
		return
	if can_cast_id("q") and flat_distance(threat) < THORNS_RANGE:
		cast_id("q", threat.global_position)
	if can_cast_id("e"):
		cast_id("e", global_position)
	if can_cast_id("w"):
		cast_id("w", global_position)


func bot_farm(minion: Unit) -> void:
	if mana > max_mana * 0.7 and can_cast_id("q") and randf() < 0.12 \
			and flat_distance(minion) < (CLAWS_REACH - 0.4 if shifted else THORNS_RANGE):
		cast_id("q", minion.global_position)
