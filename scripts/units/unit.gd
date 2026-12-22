class_name Unit
extends CharacterBody3D
## Classe de base de tout ce qui a des points de vie : héros, sbires, tours, nexus, monstres.

signal died(unit: Unit, killer: Node)

enum Kind { HERO, MINION, TOWER, NEXUS, MONSTER, WARD }
## Nature des dégâts qu'une unité inflige : sort (par défaut), attaque de base, ou effet d'objet
## déclenché par une attaque (qui ne redéclenche rien).
enum DamageKind { SPELL, ATTACK, PROC }

var team := 0
var kind := Kind.MINION
var display_name := "Unité"
var max_hp := 500.0
var hp := 500.0
var hp_regen := 0.0
var armor := 0.0
var attack_damage := 20.0
var attack_range := 1.5
var attack_speed := 1.0 ## attaques par seconde
var move_speed := 5.0
var radius := 0.5
var height := 1.6
var ranged := false
var projectile_speed := 28.0
var gold_value := 0
var xp_value := 0
var can_move := true
var invulnerable := false
var targetable := true
var stealth := false ## invisible : l'équipe adverse ne la voit que dans un rayon de révélation (true_sight)
var prone := false ## couchée (Sniper à plat ventre) : état diffusé aux clients, voir NetWorld.F_PRONE
var aloft := false ## en altitude (Plein ciel du Dragon) : voit et se voit par-dessus les obstacles ; diffusé, voir NetWorld.F_ALOFT
var shifted := false ## métamorphosée (Forme d'ours du Druide) : état diffusé aux clients, voir NetWorld.F_SHIFTED
var true_sight := 0.0 ## rayon où cette unité révèle les unités invisibles adverses (cierge de vérité)
var dead := false
var think_interval := 0.25
var vision_radius := 0.0 ## rayon de vision fourni à son équipe (brouillard de guerre)
var visible_to: Array[bool] = [true, true] ## visible par l'équipe bleue / rouge
var fog_hidden := false
## Client : l'hôte a signalé que l'équipe du joueur ne voit plus cette unité (v4 : il n'envoie
## plus sa position). Le brouillard du client s'y fie pour les unités non alliées.
var net_hidden := false
var visual_scale := 1.0 ## agrandissement du visuel (voir apply_character_scale)
## Identifiant réseau (u16, attribué par Game.register ; 0 : pas encore enregistrée).
var net_id := 0
## false pour une marionnette de client : ni navigation, ni IA, ni combat ; position, PV et
## états viennent de l'hôte (voir NetWorld).
var simulated := true

var target: Unit = null
var moving := false
var move_goal := Vector3.ZERO
var attack_cooldown := 0.0
var busy_time := 0.0 ## immobilisé (bond, canalisation…)
var slow_amount := 0.0
var slow_time := 0.0
var stun_time := 0.0 ## étourdi : ni déplacement, ni attaque, ni sort
var root_time := 0.0 ## immobilisé : peut attaquer et lancer des sorts, mais pas se déplacer
var shield := 0.0 ## bouclier : absorbe les dégâts avant les PV
var shield_time := 0.0
var damage_taken_mult := 1.0 ## > 1 : l'unité subit davantage de dégâts (marque)
var damage_taken_time := 0.0
var hero_aggression_until := -100.0 ## a frappé un héros récemment (priorité des tours)
var last_hero_damage := {} ## Hero -> instant du dernier dégât (assistances)
var damage_kind := DamageKind.SPELL ## nature des dégâts infligés en ce moment (voir attack_hit)

var body: Node3D
var model: CharacterModel = null ## modèle animé (optionnel)
var agent: NavigationAgent3D
var _think_timer := 0.0
var _repath_timer := 0.0

const NAV_BODY_RADIUS := 0.4 ## rayon physique max d'une unité mobile (< agent_radius du maillage)
const STUCK_DELAY := 0.5 ## durée sans avancer avant de considérer l'unité coincée
var _stuck_time := 0.0
var _stuck_from := Vector3.ZERO ## position au début de la fenêtre de mesure
var _moved_frame := -1
var _unstuck_time := 0.0 ## évitement coupé temporairement pour se dégager
var _real_speed := 0.0 ## vitesse réellement parcourue (pour l'animation de course)


func _ready() -> void:
	if Net.is_client():
		simulated = false
	collision_layer = 2 if simulated else 0
	collision_mask = (1 if can_move else 0) if simulated else 0
	motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	var shape := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	# Une unité mobile garde un corps physique plus fin que la marge du maillage de
	# navigation (MapBuilder : agent_radius 0,5) : sinon le chemin longe les murs de trop
	# près, le corps frotte contre l'angle et l'unité court sur place. Le rayon de jeu
	# (portée, sélection, impacts) reste `radius`.
	cyl.radius = minf(radius, NAV_BODY_RADIUS) if can_move else radius
	cyl.height = height
	shape.shape = cyl
	shape.position.y = height * 0.5 + 0.1
	add_child(shape)

	body = Node3D.new()
	body.name = "Body"
	add_child(body)
	_build_visual()
	body.scale = Vector3.ONE * visual_scale

	if can_move and simulated:
		agent = NavigationAgent3D.new()
		agent.radius = radius
		agent.height = height
		agent.path_desired_distance = 0.8
		agent.target_desired_distance = 0.5
		agent.max_speed = 40.0
		agent.avoidance_enabled = true
		agent.neighbor_distance = 5.0
		agent.max_neighbors = 8
		agent.time_horizon_agents = 0.6
		agent.velocity_computed.connect(_on_velocity_computed)
		add_child(agent)

	hp = max_hp
	_think_timer = randf() * think_interval
	add_to_group("units")
	Game.register(self)


func _physics_process(delta: float) -> void:
	if dead or not simulated:
		return
	attack_cooldown = maxf(attack_cooldown - delta, 0.0)
	if slow_time > 0.0:
		slow_time -= delta
		if slow_time <= 0.0:
			slow_amount = 0.0
	if hp_regen > 0.0 and hp < max_hp:
		hp = minf(max_hp, hp + hp_regen * delta)
	_process_status(delta)
	if stun_time > 0.0:
		velocity = Vector3.ZERO
		if agent:
			agent.velocity = Vector3.ZERO
		return
	_think_timer -= delta
	if _think_timer <= 0.0:
		_think_timer = think_interval
		_think()
	if busy_time > 0.0:
		busy_time -= delta
		velocity = Vector3.ZERO
		if agent:
			agent.velocity = Vector3.ZERO
		return
	_process_combat(delta)
	_process_movement(delta)
	if model != null:
		# Vitesse réelle, pas la vitesse demandée : une unité bloquée ne court pas sur place.
		var spd := _real_speed if moving else 0.0
		model.set_moving(spd > 0.6, spd / maxf(move_speed * Game.PACE_MOVE, 0.1) * 1.1)


func _process_status(delta: float) -> void:
	if stun_time > 0.0:
		stun_time -= delta
	if root_time > 0.0:
		root_time -= delta
	if shield_time > 0.0:
		shield_time -= delta
		if shield_time <= 0.0:
			shield = 0.0
	if damage_taken_time > 0.0:
		damage_taken_time -= delta
		if damage_taken_time <= 0.0:
			damage_taken_mult = 1.0


## Agrandit un personnage selon Game.CHARACTER_SCALE : visuel et hauteur à l'échelle,
## rayon de collision un peu moins (pour que les groupes ne s'encombrent pas trop).
func apply_character_scale() -> void:
	var s := Game.CHARACTER_SCALE
	visual_scale = s
	height *= s
	radius *= 1.0 + (s - 1.0) * 0.5


## Décision périodique (IA). Surchargée par les sous-classes.
func _think() -> void:
	pass


# --- Combat ----------------------------------------------------------------

func _process_combat(delta: float) -> void:
	if target == null:
		return
	if not is_valid_target(target) or not can_see(target):
		target = null # cible morte, ou perdue de vue (brouillard, arbres, hautes terres)
		return
	var dist := flat_distance(target)
	var in_range := dist <= attack_range + radius + target.radius
	if not in_range and root_time > 0.0:
		return # immobilisé, cible hors de portée : on attend
	if in_range:
		if moving:
			stop_moving()
		face(target.global_position)
		if attack_cooldown <= 0.0:
			_on_attack_start()
			_attack(target)
	elif can_move:
		_repath_timer -= delta
		if not moving or _repath_timer <= 0.0:
			_repath_timer = 0.25
			_set_move(target.global_position)
	else:
		target = null


## Juste avant de porter une attaque de base (voir Hero : rompt l'invisibilité).
func _on_attack_start() -> void:
	pass


## Apparence des projectiles d'attaque de base (voir Projectile.look).
func _projectile_look() -> String:
	return "bolt"


func _attack(t: Unit) -> void:
	attack_cooldown = 1.0 / get_attack_speed()
	_attack_anim()
	if ranged:
		var shot := Projectile.spawn_homing(self, t, get_attack_damage(), projectile_speed, _projectile_color())
		shot.is_attack = true
		shot.look = _projectile_look()
	else:
		attack_hit(t, get_attack_damage())


## Impact d'une attaque de base (au contact, ou à l'arrivée du projectile) : inflige les dégâts
## en les marquant comme attaque, puis déclenche les effets à l'impact (voir Hero).
func attack_hit(t: Unit, dmg: float) -> void:
	damage_kind = DamageKind.ATTACK
	var dealt := t.take_damage(dmg, self)
	damage_kind = DamageKind.SPELL
	if dealt > 0.0:
		_on_attack_hit(t, dealt)


## Effets à l'impact d'une attaque de base ayant infligé `dealt` dégâts (objets des héros).
func _on_attack_hit(_t: Unit, _dealt: float) -> void:
	pass


## Dégâts infligés à `victim`, avant son armure : point d'accroche des bonus offensifs.
func _modify_damage_dealt(_victim: Unit, amount: float, _dkind: DamageKind) -> float:
	return amount


## Dégâts reçus, avant l'armure : point d'accroche des défenses (esquive, parade, résistance).
## Renvoyer 0 annule le coup.
func _modify_damage_taken(amount: float, _source: Unit, _dkind: DamageKind) -> float:
	return amount


func _projectile_color() -> Color:
	return Game.TEAM_COLORS[team]


func _attack_anim() -> void:
	if model != null:
		anim("attack", minf(0.75, 0.9 / get_attack_speed()))
		return
	if body == null or not can_move:
		return
	var fwd := body.transform.basis.z * 0.25
	var tw := create_tween()
	tw.tween_property(body, "position", fwd, 0.06)
	tw.tween_property(body, "position", Vector3.ZERO, 0.12)


## `u` sans type : une cible libérée entre-temps (piège, tente) ne doit pas faire planter l'appel.
func is_valid_target(u) -> bool:
	return is_instance_valid(u) and u is Unit and not u.dead and u.targetable and not u.invulnerable and u.team != team


## Vrai si l'équipe de cette unité voit `u` (brouillard, ligne de vue, hautes terres).
## Les monstres neutres ne sont pas soumis au brouillard.
func can_see(u: Unit) -> bool:
	return team == Game.NEUTRAL or u.visible_to[team]


func get_attack_damage() -> float:
	return attack_damage


func get_attack_speed() -> float:
	return attack_speed * Game.PACE_ATTACK


func get_move_speed() -> float:
	return move_speed * Game.PACE_MOVE * (1.0 - slow_amount)


func take_damage(amount: float, source: Node, true_damage := false) -> float:
	if dead or invulnerable or not simulated:
		return 0.0
	if not true_damage:
		var attacker := source as Unit if is_instance_valid(source) else null
		var dkind := attacker.damage_kind if attacker != null else DamageKind.SPELL
		if attacker != null:
			amount = attacker._modify_damage_dealt(self, amount, dkind)
		amount = _modify_damage_taken(amount, attacker, dkind)
		if amount <= 0.0:
			return 0.0
	var dmg := amount if true_damage else amount * 100.0 / (100.0 + maxf(armor, 0.0))
	dmg *= damage_taken_mult
	if shield > 0.0:
		var absorbed := minf(shield, dmg)
		shield -= absorbed
		dmg -= absorbed
	hp -= dmg
	if source is Unit and is_instance_valid(source):
		var src := source as Unit
		if src.kind == Kind.HERO:
			(src as Hero).note_damage_dealt(self, dmg)
			last_hero_damage[src] = Game.time
			if kind == Kind.HERO and src.team != team:
				src.hero_aggression_until = Game.time + 3.0
				if src.damage_kind == DamageKind.ATTACK:
					Minion.draw_aggro(src) # attaque de base sur un héros : ses sbires ripostent
	_on_damaged(dmg, source)
	if hp <= 0.0:
		hp = 0.0
		die(source)
	return dmg


func _on_damaged(_amount: float, _source: Node) -> void:
	pass


func heal(amount: float) -> void:
	if not dead:
		hp = minf(max_hp, hp + amount)


func apply_slow(amount: float, duration: float) -> void:
	slow_amount = maxf(slow_amount, amount)
	slow_time = maxf(slow_time, duration)


## Étourdissement (les bâtiments y sont insensibles).
func apply_stun(duration: float) -> void:
	if dead or not can_move:
		return
	if stun_time <= 0.0:
		Effects.floating_text(global_position + Vector3(0, height * 0.4, 0), "Étourdi", Color(1.0, 0.9, 0.3))
	stun_time = maxf(stun_time, duration)
	stop_moving()
	_on_crowd_controlled()


## Immobilisation : l'unité reste sur place mais peut encore attaquer.
func apply_root(duration: float) -> void:
	if dead or not can_move:
		return
	if root_time <= 0.0:
		Effects.floating_text(global_position + Vector3(0, height * 0.4, 0), "Immobilisé", Color(0.6, 0.9, 1.0))
	root_time = maxf(root_time, duration)
	stop_moving()
	_on_crowd_controlled()


func add_shield(amount: float, duration: float) -> void:
	shield = maxf(shield, 0.0) + amount
	shield_time = maxf(shield_time, duration)


func apply_vulnerability(mult: float, duration: float) -> void:
	damage_taken_mult = maxf(damage_taken_mult, mult)
	damage_taken_time = maxf(damage_taken_time, duration)


## Repoussement court (tween) ; ignoré par les unités immobiles.
func knockback(dir: Vector3, dist: float, duration := 0.2) -> void:
	if dead or not can_move:
		return
	dir.y = 0.0
	var dest := Game.snap_to_nav(global_position + dir.normalized() * dist)
	stop_moving()
	stun_time = maxf(stun_time, duration)
	create_tween().tween_property(self, "global_position", dest, duration).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


func _on_crowd_controlled() -> void:
	pass


func is_stunned() -> bool:
	return stun_time > 0.0


func is_rooted() -> bool:
	return root_time > 0.0 or stun_time > 0.0


func die(killer: Node) -> void:
	if dead or not simulated:
		return
	dead = true
	target = null
	moving = false
	velocity = Vector3.ZERO
	collision_layer = 0
	if agent:
		agent.avoidance_enabled = false
	Game.on_unit_died(self, killer)
	died.emit(self, killer)
	Sfx.on_death(self)
	_on_death()


## Règles de la mort (sur l'hôte), puis le visuel. Par défaut : l'unité quitte le registre.
func _on_death() -> void:
	Game.unregister(self)
	_play_death_visual()


## Lance le visuel de mort sans le diffuser : les clients le rejouent d'eux-mêmes à la
## réception du drapeau « mort » de l'instantané.
func _play_death_visual() -> void:
	NetEvents.mute()
	_death_visual()
	NetEvents.unmute()


## Visuel de la mort. Par défaut : animation de mort, puis le corps s'enfonce et disparaît
## (une marionnette attend l'ordre de disparition de l'hôte).
func _death_visual() -> void:
	var tw := create_tween()
	if model != null:
		model.play_death()
		tw.tween_interval(1.4)
		tw.tween_property(body, "position:y", -1.5, 0.6)
	else:
		tw.tween_property(body, "scale", Vector3(1.2, 0.05, 1.2), 0.35)
	if simulated:
		tw.tween_callback(queue_free)


# --- Marionnette (client) --------------------------------------------------

## Description d'apparition envoyée aux clients (voir NetFactory). Vide : l'unité n'est pas
## annoncée (bâtiments : créés à l'identique par chaque instance).
func net_desc() -> Dictionary:
	return {}


## Mort reçue de l'hôte : état et visuel, sans aucune règle (ni récompense ni signal).
func puppet_die() -> void:
	if dead:
		return
	dead = true
	target = null
	moving = false
	if kind != Kind.HERO:
		Game.unregister(self)
	Sfx.on_death(self)
	_death_visual()


## Réapparition reçue de l'hôte (héros seulement, voir Hero).
func puppet_revive() -> void:
	dead = false


## Animation reçue de l'hôte (voir anim) : durée >= 0 : action, -2 : canalisation, rôle vide : arrêt.
func puppet_anim(role: String, duration: float) -> void:
	if duration > -2.0:
		Sfx.on_anim(self, role)
	if model == null:
		if role == "attack":
			_attack_anim() # tours et tourelles : animation propre, sans modèle
		return
	if role == "":
		model.stop_action()
	elif duration <= -2.0:
		model.play_channel(role)
	else:
		model.play_action(role, duration)


# --- Animations ------------------------------------------------------------

## Joue l'action `role` du modèle (accélérée pour tenir en `duration` s si > 0) ; l'hôte la diffuse.
func anim(role: String, duration := -1.0) -> void:
	NetEvents.anim(self, role, duration)
	Sfx.on_anim(self, role)
	if model != null:
		model.play_action(role, duration)


## Animation en boucle jusqu'à anim_stop (canalisation).
func anim_channel(role: String) -> void:
	NetEvents.anim(self, role, -2.0)
	if model != null:
		model.play_channel(role)


## Interrompt l'action ou la canalisation en cours.
func anim_stop() -> void:
	NetEvents.anim(self, "", 0.0)
	if model != null:
		model.stop_action()


## Masque l'unité quand elle est dans le brouillard de guerre du joueur.
func set_fog_hidden(hidden: bool) -> void:
	if hidden == fog_hidden:
		return
	fog_hidden = hidden
	if body != null:
		TeleportFx.dissolve_abandon(self)
		body.visible = not hidden


# --- Déplacement -----------------------------------------------------------

func move_to(pos: Vector3) -> void:
	_set_move(pos)


func _set_move(pos: Vector3) -> void:
	if not can_move or agent == null:
		return
	move_goal = pos
	moving = true
	agent.target_position = pos


func stop_moving() -> void:
	moving = false


func _process_movement(_delta: float) -> void:
	if not can_move:
		return
	var desired := Vector3.ZERO
	if moving and root_time > 0.0:
		pass
	elif moving:
		if agent.is_navigation_finished():
			moving = false
		else:
			var next := agent.get_next_path_position()
			var dir := next - global_position
			dir.y = 0.0
			if dir.length_squared() > 0.0001:
				desired = dir.normalized() * get_move_speed()
	agent.velocity = desired
	if not agent.avoidance_enabled:
		# Évitement coupé (dégagement) : le signal velocity_computed n'est plus émis,
		# on applique donc la vitesse nous-mêmes.
		_on_velocity_computed(desired)


## Vrai si l'évitement ne doit jamais dévier l'unité (voir Hero : héros tenu par un joueur).
func _obeys_orders_only() -> bool:
	return false


func _on_velocity_computed(safe: Vector3) -> void:
	if dead or busy_time > 0.0 or _moved_frame == Engine.get_physics_frames():
		return
	_moved_frame = Engine.get_physics_frames() # un seul déplacement par image physique
	var dt := get_physics_process_delta_time()
	var wanted := agent.velocity # vitesse demandée avant l'évitement
	wanted.y = 0.0
	if _unstuck_time > 0.0:
		# Dégagement : on ignore l'évitement des autres unités (elles ne se bloquent pas
		# physiquement entre elles) et on suit le chemin tel quel.
		_unstuck_time -= dt
		if _unstuck_time <= 0.0:
			agent.avoidance_enabled = true
		safe = wanted
	safe.y = 0.0
	# L'évitement peut renvoyer n'importe quelle vitesse jusqu'à agent.max_speed quand des unités
	# se chevauchent (elles ne se bloquent pas physiquement) : une unité à l'arrêt se faisait
	# projeter à plusieurs fois sa vitesse dans une direction arbitraire. On borne donc à sa vitesse.
	safe = safe.limit_length(get_move_speed())
	# Les unités ne se poussent jamais entre elles : l'évitement sert seulement à contourner.
	# Une unité qui ne veut pas bouger reste en place même chevauchée (unité téléportée sur
	# elle, foule), et une unité en marche n'est jamais renvoyée en arrière.
	if wanted.length_squared() < 0.01:
		safe = Vector3.ZERO
	else:
		var fwd := wanted.normalized()
		var along := safe.dot(fwd)
		if along < 0.0:
			safe -= fwd * along
	if _obeys_orders_only():
		if self == Game.local_hero and (safe - wanted).length() > 2.0:
			# Diagnostic : ce que l'évitement aurait imposé au héros du joueur (désormais ignoré).
			InputTrace.log_every("evitement", 1000, "évitement ignoré : voulu %s, il imposait %s | en marche %s | héros en %s" % [
				InputTrace.v(wanted), InputTrace.v(safe), moving, InputTrace.v(global_position)])
		safe = wanted # héros d'un joueur : il ne va que là où on l'envoie
	var before := global_position
	velocity = safe
	move_and_slide()
	global_position.y = 0.0
	var moved := Vector2(global_position.x - before.x, global_position.z - before.z).length()
	_real_speed = moved / maxf(dt, 0.0001)
	if safe.length_squared() > 0.25:
		face(global_position + safe)
	_check_stuck(wanted, moved, dt)


## Détecte une unité qui veut avancer mais ne progresse plus (angle de mur, foule, va-et-vient
## de l'évitement devant une unité immobile) et la débloque. On mesure le chemin réellement
## parcouru sur une fenêtre de STUCK_DELAY, pas image par image.
func _check_stuck(wanted: Vector3, _moved: float, dt: float) -> void:
	var want_speed := wanted.length()
	if not moving or want_speed < 0.5:
		_stuck_time = 0.0
		return
	if _stuck_time <= 0.0:
		_stuck_from = global_position
	_stuck_time += dt
	if _stuck_time < STUCK_DELAY:
		return
	_stuck_time = 0.0
	if flat_dist_to(_stuck_from) > want_speed * STUCK_DELAY * 0.25:
		return
	# 1) On recalcule le chemin depuis la position actuelle, ramenée sur le maillage.
	var here := Game.snap_to_nav(global_position)
	if Vector2(here.x - global_position.x, here.z - global_position.z).length() > 0.05:
		global_position = Vector3(here.x, 0.0, here.z)
	agent.target_position = move_goal
	# 2) On coupe l'évitement un court instant, au cas où la foule bloquait.
	agent.avoidance_enabled = false
	_unstuck_time = 0.6


func face(pos: Vector3) -> void:
	if body == null:
		return
	var d := pos - global_position
	d.y = 0.0
	if d.length_squared() < 0.0001:
		return
	body.rotation.y = atan2(d.x, d.z)


func flat_distance(u: Node3D) -> float:
	return flat_dist_to(u.global_position)


func flat_dist_to(p: Vector3) -> float:
	return Vector2(global_position.x - p.x, global_position.z - p.z).length()


# --- Visuel ----------------------------------------------------------------

func _build_visual() -> void:
	_add_mesh(Unit.box_mesh(Vector3(0.8, 0.8, 0.8)), Game.TEAM_COLORS[team], Vector3(0, 0.5, 0))


static func make_mat(color: Color, emission := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 0.75
	if emission > 0.0:
		m.emission_enabled = true
		m.emission = color
		m.emission_energy_multiplier = Unit.emission_energy(color, emission)
	return m


## Énergie d'émission adaptée au moteur de rendu. En Vulkan, une émission forte (cristal des tours :
## 3) reste colorée grâce au rendu HDR. En OpenGL (rendu Compatibilité), l'image est limitée à 1 par
## canal : la même émission sature en blanc pur. On la borne donc pour garder la teinte.
static func emission_energy(color: Color, energy: float) -> float:
	if RenderingServer.get_current_rendering_method() != "gl_compatibility":
		return energy
	return minf(energy, 0.9 / maxf(maxf(color.r, color.g), maxf(color.b, 0.05)))


static func box_mesh(size: Vector3) -> BoxMesh:
	var m := BoxMesh.new()
	m.size = size
	return m


static func cyl_mesh(top: float, bottom: float, h: float, segments := 16) -> CylinderMesh:
	var m := CylinderMesh.new()
	m.top_radius = top
	m.bottom_radius = bottom
	m.height = h
	m.radial_segments = segments
	return m


static func sphere_mesh(r: float) -> SphereMesh:
	var m := SphereMesh.new()
	m.radius = r
	m.height = r * 2.0
	m.radial_segments = 16
	m.rings = 8
	return m


func _add_mesh(mesh: Mesh, color: Color, pos := Vector3.ZERO, emission := 0.0, parent: Node3D = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = Unit.make_mat(color, emission)
	mi.position = pos
	if parent != null:
		parent.add_child(mi)
	else:
		body.add_child(mi)
	return mi
