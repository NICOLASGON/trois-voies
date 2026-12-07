class_name Hunter
extends Hero
## Le Chasseur : tireur à l'arbalète qui traque une proie et l'achève de loin.
##  Q  Carreau lourd : tir qui s'arrête au premier ennemi ; la cible subit plus de dégâts 4 s.
##  W  Instinct du traqueur : vitesse d'attaque et de déplacement pendant 4 s.
##  E  Filet : lance un filet qui immobilise le premier ennemi touché ; le chasseur recule.
##  R  Tir du traqueur : après une courte visée, carreau à très longue portée qui ne touche que les héros ;
##                            plus la cible est blessée, plus il fait mal (niveaux 6, 11 et 16).

const BOLT := Color(0.85, 0.95, 0.55)
const NET := Color(0.85, 0.75, 0.5)


func _init() -> void:
	super._init()
	display_name = "Chasseur"
	color = Color(0.55, 0.65, 0.3)
	ranged = true
	attack_range = 6.5
	projectile_speed = 42.0
	base_hp = 560.0
	base_ad = 60.0
	base_armor = 20.0
	base_as = 0.66
	base_mana = 300.0
	base_ms = 6.6
	primary = "agi"
	base_str = 18.0
	str_per_level = 1.8
	base_agi = 23.0
	agi_per_level = 3.6
	base_int = 14.0
	int_per_level = 1.5
	hp_per_level = 53.6
	armor_per_level = 1.96
	as_growth = 0.0127
	mana_per_level = 17.0
	bot_build = ["boots", "bandeau", "croc", "errant", "masque", "jumelles", "blade", "cape"]
	abilities = [
		{"id": "q", "name": "Carreau lourd", "desc": "Tir qui s'arrête au premier ennemi ; la cible marquée subit plus de dégâts pendant 4 s.",
			"cd": 0.0, "range": 14.0, "aim": "line", "width": 1.0, "icon": "bolt",
			"ranks": {"damage": [90, 165, 240, 315], "mark": [1.1, 1.13, 1.16, 1.2], "cooldown": [7.0, 7.0, 6.5, 6.0], "mana": [40, 45, 50, 55]},
			"scale": {"damage": {"lvl": 15.0, "ad": 1.1}},
			"tip": [["Dégâts", "damage", ""], ["Dégâts subis", "mark", "x"]]},
		{"id": "w", "name": "Instinct du traqueur", "desc": "Gagne de la vitesse d'attaque et de déplacement pendant 4 s.",
			"cd": 0.0, "range": 0.0, "aim": "self", "icon": "instinct",
			"ranks": {"as": [0.3, 0.4, 0.5, 0.6], "ms": [0.14, 0.18, 0.22, 0.26], "cooldown": [14.0, 13.0, 12.0, 11.0], "mana": [40, 40, 40, 40]},
			"tip": [["Vitesse d'attaque", "as", "+%"], ["Vitesse", "ms", "+%"]]},
		{"id": "e", "name": "Filet", "desc": "Immobilise le premier ennemi touché ; le chasseur bondit en arrière.",
			"cd": 0.0, "range": 9.0, "aim": "line", "width": 1.6, "icon": "net",
			"ranks": {"damage": [45, 83, 120, 158], "root": [1.0, 1.25, 1.5, 1.75], "cooldown": [14.0, 13.0, 12.0, 11.0], "mana": [50, 50, 50, 50]},
			"scale": {"damage": {"lvl": 7.5}},
			"tip": [["Dégâts", "damage", ""], ["Immobilisation", "root", "s"]]},
		{"id": "r", "name": "Tir du traqueur", "desc": "Carreau à très longue portée qui ne touche que les héros ; jusqu'à +100 % sur une cible blessée.", "ult": true,
			"cd": 0.0, "range": 32.0, "aim": "line", "width": 1.4, "icon": "snipe",
			"ranks": {"damage": [345, 480, 620], "cooldown": [85.0, 75.0, 65.0], "mana": [100, 125, 150]},
			"scale": {"damage": {"lvl": 27.5, "ad": 1.4}},
			"tip": [["Dégâts (cible intacte)", "damage", ""]]},
	]
	# Carreau lourd d'abord, puis l'Instinct (dégâts soutenus), le Filet en dernier.
	bot_skill_order = ["q", "e", "q", "w", "q", "r", "q", "w", "w", "w", "r", "e", "e", "e", "s",
		"r", "s", "s", "s", "s", "s", "s", "s", "s", "s"]


func q_damage() -> float:
	return spell_value("q", "damage")


func e_damage() -> float:
	return spell_value("e", "damage")


func r_damage(victim: Unit) -> float:
	var missing := 1.0 - victim.hp / victim.max_hp
	return spell_value("r", "damage") * (1.0 + missing)


func _cast_ability(id: String, dir: Vector3, _dist: float, _point: Vector3) -> bool:
	var origin := global_position + Vector3(0, 1.3, 0)
	match id:
		"q":
			anim("attack", 0.4)
			var p := Projectile.spawn_skillshot(self, origin + dir * 0.8, dir, 14.0, 44.0, 1.0, q_damage(), BOLT)
			p.look = "arrow"
			p.scale_factor = 1.6
			var mark := spell_value("q", "mark")
			p.on_hit = func(u: Unit) -> void:
				u.apply_vulnerability(mark, 4.0)
				Effects.floating_text(u.global_position + Vector3(0, u.height * 0.4, 0), "Marqué", BOLT)
		"w":
			anim("instinct", 0.5)
			add_buff("as", spell_value("w", "as"), 4.0)
			add_buff("ms", spell_value("w", "ms"), 4.0)
			attack_cooldown = 0.0
			SpellFx.leaves(self, Color(0.45, 0.7, 0.3), 4.0)
		"e":
			anim("throw", 0.35)
			var p := Projectile.spawn_skillshot(self, origin + dir * 0.6, dir, 9.0, 30.0, 0.9, e_damage(), NET)
			p.look = "net"
			var root := spell_value("e", "root")
			p.on_hit = func(u: Unit) -> void:
				u.apply_root(root)
			get_tree().create_timer(0.12, false).timeout.connect(func() -> void:
				if not dead:
					dash_to(global_position - dir * 4.0, 0.25)
					anim("dodge", 0.35))
		"r":
			anim_channel("aim")
			busy_time = 0.6
			stop_moving()
			Effects.telegraph(global_position + dir * 2.0, 1.0, BOLT, 0.6)
			get_tree().create_timer(0.6, false).timeout.connect(_snipe.bind(dir))
		_:
			return false
	return true


func _projectile_look() -> String:
	return "arrow"


func _snipe(dir: Vector3) -> void:
	if dead:
		return
	anim_stop()
	anim("attack", 0.4)
	var p := Projectile.spawn_skillshot(self, global_position + Vector3(0, 1.3, 0) + dir, dir, 32.0, 60.0, 1.4, 0.0, BOLT)
	p.look = "arrow"
	p.scale_factor = 4.5
	p.heroes_only = true
	SpellFx.muzzle(global_position + Vector3(0, 1.3, 0) + dir, dir, BOLT)
	p.on_hit = func(u: Unit) -> void:
		u.take_damage(r_damage(u), self)
		Effects.burst(u.global_position + Vector3(0, u.height * 0.6, 0), BOLT, 2.2)
		SpellFx.stars(u.global_position + Vector3(0, u.height * 0.6, 0), 0.8, BOLT, 0.2)


func bot_fight(enemy: Hero, d: float, aim: Vector3) -> void:
	if can_cast_id("w") and d < attack_range + 2.0:
		cast_id("w", global_position)
	if can_cast_id("q") and d < 13.0:
		cast_id("q", aim)
	if can_cast_id("e") and d < 4.0:
		cast_id("e", enemy.global_position)
	if can_cast_id("r") and d < 28.0 and (enemy.hp / enemy.max_hp < 0.4 or enemy.is_rooted()):
		cast_id("r", aim)


func bot_escape(threat: Hero, _home: Vector3) -> void:
	if can_cast_id("e") and flat_distance(threat) < 8.0:
		cast_id("e", threat.global_position)
	elif can_cast_id("w"):
		cast_id("w", global_position)


func bot_farm(minion: Unit) -> void:
	if mana > max_mana * 0.8 and can_cast_id("q") and randf() < 0.1:
		cast_id("q", minion.global_position)


func _projectile_color() -> Color:
	return BOLT


func _build_visual() -> void:
	setup_model("Rogue", 0.92, ["2H_Crossbow", "Rogue_Cape"], {
		"idle": "2H_Melee_Idle",
		"move": "Running_A",
		"attack": "2H_Ranged_Shoot",
		"death": "Death_B",
		"aim": "2H_Ranged_Aiming",
		"throw": "Throw",
		"dodge": "Dodge_Backward",
		"instinct": "Use_Item",
		"channel": "Spellcasting",
	})
	if team == Game.BLUE:
		model.tint(Color(0.35, 0.5, 0.2), 0.08)
