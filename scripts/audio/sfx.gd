extends Node3D
## Singleton « Sfx » : effets sonores des combats, des sorts et de l'interface.
##
## Les sons du monde sont placés dans l'espace : l'oreille (AudioListener3D) se tient au-dessus du
## point du sol que regarde la caméra, donc ce qui est à l'écran s'entend bien, ce qui est loin
## s'éteint, et la gauche et la droite suivent l'image. On n'entend que ce que son équipe voit
## (brouillard de guerre).
##
## Rien n'est demandé aux héros : les sons se greffent sur ce qui est déjà diffusé aux clients.
##   - `on_fx` : appelé par NetEvents.fx, donc par chaque effet visuel (Effects, SpellFx,
##     TeleportFx), chez l'hôte comme chez le client qui le rejoue ;
##   - `on_anim` : animations des unités (Unit.anim et Unit.puppet_anim) ;
##   - `on_shot` et `on_projectile_hit` : projectiles ;
##   - `on_death` : morts (Unit.die et Unit.puppet_die) ;
##   - `ui` : sons d'interface, sans position.
## Fichiers : assets/sfx/<son>_<n>.ogg, tous en CC0 (voir assets/sfx/CREDITS.md).
## Volume : réglage « Effets » des Paramètres (user://settings.cfg, section « audio »).

const DIR := "res://assets/sfx/"
const BUS := "Sfx"
const SECTION := "audio"
const VOLUME_LABELS := ["Coupés", "Bas", "Moyens", "Forts"]
const VOLUME_DB := [-80.0, -16.0, -8.0, -2.0]

## son -> [nombre de variantes, volume (dB), variation de hauteur, écart minimal entre deux (s)]
const SOUNDS := {
	"swing": [5, -9.0, 0.12, 0.06],
	"swing_heavy": [3, -6.0, 0.1, 0.08],
	"whoosh": [3, -8.0, 0.15, 0.08],
	"hit": [4, -8.0, 0.12, 0.06],
	"blade": [3, -8.0, 0.1, 0.08],
	"arrow": [3, -9.0, 0.12, 0.05],
	"arrow_hit": [3, -11.0, 0.12, 0.06],
	"magic": [3, -9.0, 0.1, 0.06],
	"cast": [4, -9.0, 0.08, 0.15],
	"fire": [4, -7.0, 0.1, 0.15],
	"fireball": [1, -6.0, 0.08, 0.2],
	"ice": [3, -7.0, 0.08, 0.2],
	"explosion": [2, -4.0, 0.1, 0.12],
	"slam": [4, -5.0, 0.1, 0.1],
	"stones": [3, -6.0, 0.1, 0.15],
	"thunder": [1, -6.0, 0.1, 0.2],
	"heal": [3, -10.0, 0.05, 0.3],
	"recall": [1, -10.0, 0.0, 0.3],
	"roar": [3, -6.0, 0.1, 0.4],
	"monster": [3, -9.0, 0.12, 0.6],
	"golem": [3, -5.0, 0.08, 0.8],
	"monster_die": [2, -7.0, 0.1, 0.2],
	"bones": [4, -13.0, 0.15, 0.08],
	"death": [1, -5.0, 0.05, 0.3],
	"teleport": [2, -8.0, 0.08, 0.15],
	"coins": [4, -12.0, 0.08, 0.2],
	"click": [3, -10.0, 0.04, 0.03],
	"switch": [1, -10.0, 0.04, 0.03],
	"levelup": [1, -8.0, 0.0, 0.5],
	"gong": [1, -12.0, 0.0, 1.5],
	"chain": [3, -8.0, 0.1, 0.15],
	"cloth": [3, -8.0, 0.1, 0.15],
	"spring": [3, -7.0, 0.1, 0.15],
	"build": [3, -8.0, 0.1, 0.2],
	"metal": [3, -8.0, 0.1, 0.15],
	"shield": [1, -8.0, 0.08, 0.2],
	"drink": [3, -9.0, 0.1, 0.2],
	"splash": [2, -7.0, 0.1, 0.15],
	"dark": [3, -8.0, 0.1, 0.25],
	"gem": [3, -10.0, 0.08, 0.15],
	# voix de l'annonceur (éliminations du joueur, voir KillFeedback ; sa mort, voir DeathScreen)
	"announce_first_blood": [1, -3.0, 0.0, 0.0],
	"announce_elimination": [1, -3.0, 0.0, 0.0],
	"announce_double": [1, -3.0, 0.0, 0.0],
	"announce_triple": [1, -3.0, 0.0, 0.0],
	"announce_quadra": [1, -3.0, 0.0, 0.0],
	"announce_penta": [1, -3.0, 0.0, 0.0],
	"announce_you_died": [1, -3.0, 0.0, 0.0], # mort du joueur (voir DeathScreen)
}

## effet visuel (nom donné à NetEvents.fx) -> son
const FX_SOUNDS := {
	"explosion": "explosion",
	"sweep": "swing_heavy",
	"lob": "whoosh",
	"falling_orb": "whoosh",
	"falling_arrow": "arrow",
	"blessing": "heal",
	"thorns": "stones",
	"blood_splash": "blade",
	"bat_swarm": "dark",
	"light_beam": "cast",
	"sp.arcane": "cast",
	"sp.arrow_fall": "arrow_hit",
	"sp.broom_flight": "whoosh",
	"sp.bubbles": "drink",
	"sp.flames": "fire",
	"sp.ignite": "fire",
	"sp.fire_breath": "fire",
	"sp.fire_blast": "explosion",
	"sp.eruption": "explosion",
	"sp.ember_bounce": "fireball",
	"sp.gust": "whoosh",
	"sp.claws": "blade",
	"sp.shapeshift": "stones",
	"sp.wing_dust": "whoosh",
	"sp.dragon_jet": "roar",
	"sp.fire_strip": "fire",
	"sp.ground_slam": "slam",
	"sp.rock_spikes": "stones",
	"sp.rockfall": "stones",
	"sp.boulder": "whoosh",
	"sp.ice_spikes": "ice",
	"sp.laser_sight": "gem",
	"sp.leaves": "whoosh",
	"sp.lightning": "thunder",
	"sp.magnet": "metal",
	"sp.magnet_surge": "explosion",
	"sp.muzzle": "explosion",
	"sp.shadow_burst": "dark",
	"sp.shield_dome": "shield",
	"sp.stone_guard": "shield",
	"sp.shout": "roar",
	"sp.spiral": "cast",
	"sp.splash": "splash",
	"sp.stars": "gem",
	"sp.steam": "fire",
	"sp.thrust": "whoosh",
	"sp.whirlwind": "swing_heavy",
	"tp.blink_in": "teleport",
	"tp.recall_depart": "teleport",
	"tp.recall_arrive": "recall",
}

## animation d'une unité (voir Unit.anim) -> son ; « attack » est traité à part
const ANIM_SOUNDS := {
	"cast": "cast", "cast_area": "cast", "cast_big": "cast",
	"hunt": "cast", "instinct": "cast", "boost": "cast", "burst": "cast",
	"slash": "blade", "cleave": "blade", "execute": "blade",
	"smash": "slam", "quake": "slam", "bash": "slam",
	"throw": "whoosh", "pitch": "whoosh", "volley": "whoosh", "rain": "whoosh", "missiles": "whoosh",
	"dash": "whoosh", "charge": "whoosh", "leap": "whoosh", "hop": "whoosh", "dodge": "whoosh",
	"thrust": "whoosh", "jets": "whoosh",
	"drink": "drink", "elixir": "drink", "feast": "drink", "thirst": "dark", "cauldron": "drink",
	"build": "build", "train": "build", "camp": "build",
	"block": "metal", "oath": "metal", "banner": "metal",
	"hook": "chain", "bite": "monster", "shout": "roar",
	"overheat": "fire", "magnet": "cast",
	"spikes": "slam", "harden": "stones", "roll": "whoosh", "roll_long": "whoosh", "avalanche": "roar",
	"fireball": "whoosh", "ignite": "cast", "breath": "roar", "eruption": "roar",
	"thorns": "cast", "sap": "heal", "bark": "shield", "shift": "cast", "rise": "roar", "claws": "swing_heavy",
	"ember": "cast", "gust": "cloth", "takeoff": "cloth",
	"ward": "gem",
	"plant": "build", "prone_in": "cloth", "prone_out": "cloth",
}

const POOL := 20 ## sons du monde joués en même temps
const UI_POOL := 4
const HEAR_RANGE := 46.0 ## au-delà de cette distance de l'oreille, un son n'est pas lancé
const EAR_HEIGHT := 8.0 ## hauteur de l'oreille au-dessus du point regardé
const MINION_DB := -7.0 ## les sbires se font discrets
const FILTER_CUTOFF_HZ := 2000.0 ## coupure du filtre des lecteurs 3D, stable dès 8 kHz de sortie

var volume := 2 ## indice dans VOLUME_LABELS
var _enabled := true
var _ear: AudioListener3D
var _players: Array[AudioStreamPlayer3D] = []
var _ui_players: Array[AudioStreamPlayer] = []
var _started := {} ## lecteur -> instant de lancement (ms), pour reprendre le plus ancien
var _streams := {} ## fichier -> AudioStream (null s'il manque)
var _last := {} ## son -> instant du dernier lancement (ms)
var _poll := 0.0
var _hero_seen: Hero = null
var _level := 0
var _items := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_enabled = DisplayServer.get_name() != "headless"
	if not _enabled:
		set_process(false)
		return
	if AudioServer.get_bus_index(BUS) < 0:
		AudioServer.add_bus()
		AudioServer.set_bus_name(AudioServer.bus_count - 1, BUS)
	_ear = AudioListener3D.new()
	add_child(_ear)
	for k in POOL:
		var p := AudioStreamPlayer3D.new()
		p.bus = BUS
		p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_SQUARE_DISTANCE
		p.unit_size = 12.0
		p.max_db = 0.0
		p.max_distance = HEAR_RANGE + 10.0
		p.panning_strength = 0.6
		# Pas de filtre d'éloignement : gain nul. Godot applique quand même le filtre, et il
		# diverge si sa coupure dépasse la moitié de la fréquence de sortie : avec un casque
		# Bluetooth en mode micro (appel vocal, 8 à 24 kHz), les effets devenaient du bruit.
		p.attenuation_filter_db = 0.0
		p.attenuation_filter_cutoff_hz = FILTER_CUTOFF_HZ
		p.process_mode = Node.PROCESS_MODE_PAUSABLE # les sons du monde se taisent en pause
		add_child(p)
		_players.append(p)
	for k in UI_POOL:
		var p := AudioStreamPlayer.new()
		p.bus = BUS
		add_child(p)
		_ui_players.append(p)
	var cfg := ConfigFile.new()
	if cfg.load(Net.SETTINGS_PATH) == OK:
		volume = clampi(int(cfg.get_value(SECTION, "sfx", volume)), 0, VOLUME_DB.size() - 1)
	_apply_volume()
	Game.announcement.connect(func(_text: String, _color: Color) -> void: ui("gong"))


func _exit_tree() -> void:
	for p in _players:
		p.stop()
		p.stream = null
	for p in _ui_players:
		p.stop()
		p.stream = null
	_streams.clear()


## Change le volume (indice dans VOLUME_LABELS), l'applique et l'enregistre.
func set_volume(k: int) -> void:
	volume = clampi(k, 0, VOLUME_DB.size() - 1)
	_apply_volume()
	var cfg := ConfigFile.new()
	cfg.load(Net.SETTINGS_PATH) # garde le reste du fichier
	cfg.set_value(SECTION, "sfx", volume)
	cfg.save(Net.SETTINGS_PATH)
	ui("coins") # aperçu du nouveau volume


func _apply_volume() -> void:
	var bus := AudioServer.get_bus_index(BUS)
	if bus < 0:
		return
	AudioServer.set_bus_volume_db(bus, VOLUME_DB[volume])
	AudioServer.set_bus_mute(bus, volume == 0)


func _active() -> bool:
	return _enabled and volume > 0 and not Game.autotest and not Net.dedicated


func _process(delta: float) -> void:
	_place_ear()
	_poll -= delta
	if _poll > 0.0:
		return
	_poll = 0.25
	# Montée de niveau du héros du joueur : suivie ici, pour valoir aussi chez un client, dont
	# le héros est une marionnette.
	var hero: Hero = Game.local_hero
	if hero == null or not is_instance_valid(hero):
		_hero_seen = null
		return
	if hero != _hero_seen:
		_hero_seen = hero
		_level = hero.level
		_items = hero.items.size()
		return
	# Achat, vente ou assemblage réussi : la besace a changé.
	if hero.items.size() != _items:
		_items = hero.items.size()
		ui("coins")
	if hero.level > _level:
		ui("levelup")
	_level = hero.level


## L'oreille suit le point du sol au centre de l'écran, tournée comme la caméra.
func _place_ear() -> void:
	var cam := Game.camera
	if cam == null or not is_instance_valid(cam) or not cam.is_inside_tree():
		if _ear.is_current():
			_ear.clear_current()
		return
	var ground: Variant = Game.screen_to_ground(get_viewport().get_visible_rect().size * 0.5)
	var at: Vector3 = ground if ground is Vector3 else cam.global_position
	_ear.global_transform = Transform3D(Basis(Vector3.UP, cam.global_rotation.y), at + Vector3(0, EAR_HEIGHT, 0))
	if not _ear.is_current():
		_ear.make_current()


# --- Lecture -------------------------------------------------------------------------------

## Joue le son `key` au point `pos` du monde. `db` et `pitch` s'ajoutent aux réglages du son.
func play(key: String, pos: Vector3, db := 0.0, pitch := 1.0) -> void:
	if not _active() or not _ear.is_current():
		return
	# Effet enregistré pour les clients mais caché à l'hôte (voir NetEvents.if_seen) : muet ici.
	if Game.fx_root != null and is_instance_valid(Game.fx_root) and not Game.fx_root.is_visible_in_tree():
		return
	if pos.distance_to(_ear.global_position) > HEAR_RANGE:
		return
	var stream := _pick(key)
	if stream == null:
		return
	var p := _free_player()
	var s: Array = SOUNDS[key]
	p.stream = stream
	p.volume_db = float(s[1]) + db
	p.pitch_scale = pitch * randf_range(1.0 - float(s[2]), 1.0 + float(s[2]))
	p.global_position = pos
	p.play()
	_started[p] = Time.get_ticks_msec()


## Le son `key` au point `pos`, si l'équipe du joueur voit ce point.
func at(key: String, pos: Vector3, db := 0.0) -> void:
	if _active() and _seen(pos):
		play(key, pos, db)


## Son d'interface, sans position.
func ui(key: String, db := 0.0) -> void:
	if not _active():
		return
	var stream := _pick(key)
	if stream == null:
		return
	var s: Array = SOUNDS[key]
	var p: AudioStreamPlayer = _ui_players[0]
	for q in _ui_players:
		if not q.playing:
			p = q
			break
	p.stream = stream
	p.volume_db = float(s[1]) + db
	p.pitch_scale = randf_range(1.0 - float(s[2]), 1.0 + float(s[2]))
	p.play()


## Le son plus tard (impact après un geste, chute d'un météore).
func play_later(delay: float, key: String, pos: Vector3, db := 0.0, pitch := 1.0) -> void:
	if not _active():
		return
	get_tree().create_timer(maxf(delay, 0.01), false).timeout.connect(play.bind(key, pos, db, pitch))


## Variante au hasard du son `key`, ou null s'il vient d'être joué (écart minimal) ou s'il manque.
func _pick(key: String) -> AudioStream:
	if not SOUNDS.has(key):
		return null
	var s: Array = SOUNDS[key]
	var now := Time.get_ticks_msec()
	if now - int(_last.get(key, -100000)) < int(float(s[3]) * 1000.0):
		return null
	var file := "%s_%d" % [key, randi_range(1, int(s[0]))]
	if not _streams.has(file):
		var path := DIR + file + ".ogg"
		_streams[file] = load(path) if ResourceLoader.exists(path) else null
	if _streams[file] != null:
		_last[key] = now
	return _streams[file]


func _free_player() -> AudioStreamPlayer3D:
	var oldest := _players[0]
	for p in _players:
		if not p.playing:
			return p
		if int(_started.get(p, 0)) < int(_started.get(oldest, 0)):
			oldest = p
	return oldest


## Vrai si l'équipe du joueur voit le point (sans brouillard : tout s'entend).
func _seen(pos: Vector3) -> bool:
	return Game.fog == null or not is_instance_valid(Game.fog) or Game.fog.point_visible(Game.local_team, pos)


func _unit_db(u: Unit) -> float:
	return MINION_DB if u.kind == Unit.Kind.MINION else 0.0


# --- Crochets ------------------------------------------------------------------------------

## Effet visuel `fx_name` (voir NetEvents.fx) : son de sa famille, à son premier point ou à sa
## première unité.
func on_fx(fx_name: String, args: Array) -> void:
	if not _active():
		return
	if fx_name == "floating_text":
		# Or gagné par le joueur (Hero.owner_text) : « +N » doré.
		if args.size() >= 3 and String(args[1]).begins_with("+") and args[2] is Color:
			var c: Color = args[2]
			if c.r > 0.9 and c.g > 0.75 and c.b < 0.4:
				ui("coins")
		return
	if not FX_SOUNDS.has(fx_name) and fx_name != "sp.meteor":
		return
	var pos := Vector3.INF
	for a in args:
		if a is Vector3:
			pos = a
			break
		if a is Unit and is_instance_valid(a):
			if (a as Unit).fog_hidden:
				return
			pos = (a as Unit).global_position
			break
	if pos == Vector3.INF or not _seen(pos):
		return
	if fx_name == "sp.meteor":
		# Sifflement de la chute, puis l'impact (args : point, rayon, durée de la chute).
		play("fireball", pos)
		var fall := float(args[2]) if args.size() >= 3 else 0.8
		play_later(fall, "explosion", pos, 2.0, 0.85)
		return
	play(String(FX_SOUNDS[fx_name]), pos)


## Animation `role` de l'unité `u`.
func on_anim(u: Unit, role: String) -> void:
	if not _active() or role == "" or u.fog_hidden or u.dead:
		return
	var pos := u.global_position
	if role != "attack":
		if ANIM_SOUNDS.has(role):
			play(String(ANIM_SOUNDS[role]), pos, _unit_db(u))
		return
	if u.ranged:
		return # le projectile fait le bruit
	match u.kind:
		Unit.Kind.MINION:
			play("swing", pos, MINION_DB)
			play_later(0.18, "hit", pos, MINION_DB - 4.0)
		Unit.Kind.MONSTER:
			if u is Monster and (u as Monster).species in ["dragon", "baron"]:
				play("golem", pos)
				play_later(0.25, "slam", pos)
			else:
				play("monster", pos)
				play_later(0.2, "hit", pos)
		_:
			play("swing", pos)
			play_later(0.18, "hit", pos)


## Départ d'un projectile.
func on_shot(p: Projectile) -> void:
	if not _active():
		return
	var src := p.source
	var db := 0.0
	var pitch := 1.0
	if is_instance_valid(src):
		if src.fog_hidden:
			return
		db = _unit_db(src)
		if src.kind == Unit.Kind.TOWER or src.kind == Unit.Kind.NEXUS:
			pitch = 0.7
	elif not _seen(p.global_position):
		return
	var key := "whoosh"
	match p.look:
		"bullet":
			# Coup de fusil : claquement sec (grave et fort pour une grosse balle).
			var big := p.scale_factor >= 2.5
			play("explosion", p.global_position, db + (0.0 if big else -7.0), 1.0 if big else 1.7)
			return
		"bolt":
			key = "arrow"
		"orb":
			key = "magic"
		"net":
			key = "cloth"
		"hook":
			key = "chain"
	play(key, p.global_position, db, pitch)


## Arrivée d'un projectile à tête chercheuse sur sa cible.
func on_projectile_hit(p: Projectile) -> void:
	if not _active() or not is_instance_valid(p.target) or p.target.fog_hidden:
		return
	var db := _unit_db(p.source) if is_instance_valid(p.source) else 0.0
	play("arrow_hit" if p.look == "bolt" else "hit", p.global_position, db - 2.0)


## Mort de l'unité `u`.
func on_death(u: Unit) -> void:
	if not _active() or u.fog_hidden:
		return
	var pos := u.global_position
	match u.kind:
		Unit.Kind.HERO:
			play("death", pos)
			if u is Golem: # il s'écroule en tas de pierres
				play_later(0.3, "stones", pos, 1.5)
		Unit.Kind.MINION:
			play("bones", pos)
		Unit.Kind.MONSTER:
			if u is Monster and (u as Monster).species in ["dragon", "baron"]:
				play("roar", pos, 2.0, 0.7)
				play_later(0.5, "stones", pos, 2.0)
			else:
				play("monster_die", pos)
		Unit.Kind.TOWER, Unit.Kind.NEXUS:
			play("explosion", pos, 3.0, 0.8)
			play_later(0.3, "stones", pos, 3.0)
		Unit.Kind.WARD:
			play("gem", pos)
