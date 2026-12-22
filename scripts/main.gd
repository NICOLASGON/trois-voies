extends Node3D
## Scène principale : construit la carte, les bâtiments, la jungle, le héros, la caméra et l'interface,
## puis gère l'envoi des vagues de sbires.
##
## Arguments de lancement utiles (après `--`) :
##   --autotest                 partie accélérée pilotée automatiquement, avec un rapport dans la console
##   --autotest-seconds=N       durée simulée (secondes de jeu) avant de quitter
##   --screenshot=chemin.png    enregistre une capture puis quitte (fenêtre requise)
##   --camera=x,z[,distance]    place la caméra (libre) sur un point de la carte
##   --hero-at=x,z              fait apparaître le héros du joueur en ce point (captures de test)
##   --siege                    une catapulte (super-sbire) dans chaque vague, ateliers debout ou non (essais)
##   --no-fog                   retire le voile du brouillard à l'écran (captures d'ensemble)
##   --open=ui                  ouvre un écran pour les captures : select (choix du héros), shop, pause,
##                              pause_settings, victory, defeat, death, spell:N (infobulle du sort N, de 0 à 3 ; 4 : bonus d'attributs ; 5 : don inné)
##   --gold=N --items=a,b --level=N   or, objets (voir Items) et niveau du joueur au départ (captures de test)
##   --skills=q,w,q,e,s…        rangs appris par le joueur, dans l'ordre (q w e r : sorts, s : attributs) ;
##                              --skills=auto suit l'ordre de l'IA. Sans cette option, les points restent à dépenser.
##   --shop=onglet[,objet]      onglet (comp, str, agi, int, misc) et article montrés par la boutique
##   --use-item=N               déclenche l'objet de l'emplacement N juste avant la capture
##   --fx-demo                  démo des effets : tous les héros lancent leurs sorts à tour de rôle
##   --fx-demo=id,id            la même, de près, pour quelques héros seulement
##   --fx-demo-keys=AR         la même, pour ces sorts seulement (A Z E R)
##   --hero=id / --enemy=id     héros du joueur / de l'IA (archer, mage, barbarian, hunter, sniper, soldier, engineer, vampire, witch, tiefling, caveman, clanker, golem, demon, dragon, druid, mech, blackknight, elf, hiker ;
##                              sans --hero, un écran de choix s'affiche ; sans --enemy, adversaire au hasard)
##   --host, --join=ip, --name=nom, --windowed, --dedicated   partie en réseau local (voir net/net.gd)
##   --host --lobby             ouvre le salon (v3) au lieu de lancer la partie
##   --server, --directory      serveur de salons en ligne, annuaire seul (voir net/net.gd)
##   --open=menu|lan|join|host|online|settings  ouvre le menu principal (ou sa page Réseau local / Rejoindre /
##                              Héberger / En ligne / Paramètres)
##
## Sans argument qui désigne une partie, le menu principal s'affiche (Solo, Héberger, Rejoindre,
## Quitter). Le passage du salon à la partie (et le retour) recharge cette scène : Net.phase dit
## alors quoi construire (salon, ou partie décrite par Net.pending_setup).

const WAVE_INTERVAL := 30.0
const FIRST_WAVE := 8.0
const MINIONS_PER_WAVE := 6 ## 3 de mêlée puis 3 lanceurs
const SIEGE_EVERY := 3 ## une vague sur trois se termine par une catapulte (si l'atelier tient)

var entities: Node3D
var effects: Node3D
var camera_rig: CameraRig
var player_controller: PlayerController
var hud: Hud
var player: Hero
var enemy_hero: Hero
var fog: FogOfWar

var next_wave := FIRST_WAVE
var wave_count := 0
var spawn_queue: Array[Dictionary] = []

var autotest_end := 300.0
var test_pings: Array[Vector3] = [] ## --ping-at=t,x,z : signal de l'équipe bleue à l'instant t (essais des bots)
var bot_trace_path := "" ## --bot-trace=<fichier.csv> : trajectoires des bots (voir BotTrace)
var screenshot_path := ""
var screenshot_at := 4.0
var camera_override := Vector3.INF
var hero_at := Vector3.INF ## --hero-at=x,z
var no_fog := false ## --no-fog
var force_siege := false ## --siege
var _report_timer := 0.0
var _shot_taken := false
var player_hero_id := ""
var enemy_hero_id := ""
var demo_kill_at := -1.0 ## --demo-kill=T : simule une élimination par le joueur (captures de test)
var team_size := 5 ## héros par équipe (5 contre 5 par défaut ; --team-size=1 pour un duel)
## Voies des héros de chaque équipe, dans l'ordre : le premier est le joueur (ou son vis-à-vis).
const LANE_ORDER := ["mid", "top", "bot", "bot", "top"]
var started := false
var open_ui := "" ## --open=… : écran d'interface à montrer (captures de test)
var debug_gold := -1.0 ## --gold=N : or du joueur au départ
var debug_items := PackedStringArray() ## --items=a,b,c : objets donnés au joueur
var debug_level := 0 ## --level=N : niveau du joueur au départ
var debug_skills := PackedStringArray() ## --skills=q,w,… : rangs appris par le joueur
var debug_shop := "" ## --shop=onglet[,objet] : onglet et article montrés par la boutique
var debug_use_item := 0 ## --use-item=N : déclenche l'objet de l'emplacement N à l'ouverture de l'interface
var _ui_opened := false
## Description de la partie : {team_size, map_seed, slots: [{team, lane, hero_id, peer_id, name, bot}]}.
## En solo, construite à partir de --hero, --enemy et --team-size (voir _solo_setup).
var setup := {}
var net_world: NetWorld = null
var _net_smoke: Node = null
var fx_demo_shots := ""
var fx_demo_only := PackedStringArray()
var fx_demo := false ## --fx-demo : scène de démonstration des effets de sort (voir FxDemo)
var spell_test := false ## --net-spell-test : essai des sorts en réseau (voir NetSpellTest)
var cli_host := false ## partie hébergée par --host (sans salon), lancée aussitôt
var lobby_ui: Lobby = null
var loading_ui: LoadingScreen = null


func _ready() -> void:
	Game.reset()
	Net.reloading = false
	# Matériaux des modèles importés rendus mats dès leur ajout à la scène (voir _matte_imported).
	if not get_tree().node_added.is_connected(_matte_imported):
		get_tree().node_added.connect(_matte_imported)
	get_tree().root.theme = UiStyle.theme() # direction artistique commune des menus
	_parse_args()
	# --directory : cette instance n'est que l'annuaire des salons en ligne (ni menu, ni carte).
	if Net.directory_role:
		if not Net.directory.start_server(Net.directory_port, Net.directory_key):
			push_error("[directory] impossible d'écouter le port %d" % Net.directory_port)
			get_tree().quit(2)
		return
	_setup_input()
	_setup_window()
	if Net.loopback:
		Net.loopback_self_test()
	# Reconnexion à une partie en cours (scène rechargée après « Connexion perdue »).
	if not Net.pending_rejoin.is_empty():
		var w := Net.pending_rejoin
		Net.pending_rejoin = {}
		Game.autotest = false
		Engine.time_scale = 1.0
		Net.connection_failed.connect(_on_connection_failed)
		_join_running_game(w)
		return
	# Retour du salon ou départ d'une partie lancée depuis le salon (scène rechargée).
	if Net.phase == Net.Phase.LOADING and not Net.pending_setup.is_empty():
		_run_lobby_game()
		return
	if Net.phase == Net.Phase.LOBBY:
		_show_lobby()
		return
	# Arguments réseau de la ligne de commande : pris en compte au premier lancement seulement
	# (après un retour au menu, ils ne relancent rien).
	var first := not Net.cli_used
	Net.cli_used = true
	cli_host = first and Net.want_host
	if first and Net.join_address != "":
		_run_client()
		return
	if cli_host and Net.want_lobby:
		if Net.host_lobby(team_size, Net.fill_bots, Net.lobby_name_arg) != OK:
			push_error("[net] " + Net.last_error)
			get_tree().quit(2)
			return
		_show_lobby()
		return
	var no_player := Net.dedicated or (cli_host and DisplayServer.get_name() == "headless")
	var menu_page := open_ui if open_ui in ["menu", "lan", "join", "host", "online", "settings"] else ""
	var skip_menu := cli_host or no_player or player_hero_id != "" or Game.autotest or screenshot_path != "" \
		or (open_ui != "" and menu_page == "") or Net.solo_again
	Net.solo_again = false
	var show_menu := not skip_menu or menu_page != ""
	var want_select := (player_hero_id == "" and not Game.autotest and screenshot_path == "" and not no_player) or open_ui == "select"
	while true:
		if show_menu:
			var menu := MainMenu.new()
			add_child(menu)
			if menu_page in ["lan", "join", "host", "online", "settings"]:
				menu.open_page(menu_page)
			if menu_page != "" and screenshot_path != "":
				# le fond du menu (MenuScene) se monte puis apparaît en fondu : on attend qu'il soit en place
				get_tree().create_timer(3.0).timeout.connect(_take_screenshot)
			menu_page = "" # au retour du choix du héros, le menu rouvre sur l'accueil
			menu.lobby_entered.connect(_show_lobby)
			Net.connected.connect(_join_running_game, CONNECT_ONE_SHOT)
			await menu.solo_chosen
			if Net.connected.is_connected(_join_running_game):
				Net.connected.disconnect(_join_running_game)
		if not want_select:
			break
		var select := HeroSelect.new()
		select.can_go_back = show_menu # Retour / Échap : revient au menu principal
		add_child(select)
		if open_ui == "select" and screenshot_path != "":
			get_tree().create_timer(1.0).timeout.connect(_take_screenshot)
		var picks: Array = await select.chosen
		if picks[0] == "":
			continue
		player_hero_id = picks[0]
		if enemy_hero_id == "":
			enemy_hero_id = picks[1]
		break
	if player_hero_id == "":
		player_hero_id = Game.random_hero_id() if Game.autotest or no_player else "archer"
	if enemy_hero_id == "":
		enemy_hero_id = Game.random_hero_id()
	setup = _solo_setup()
	Game.time = 0.0
	_build_world(true)
	_spawn_heroes()
	if cli_host:
		_start_host()
	_build_presentation(player, not (cli_host and Net.dedicated)) # --dedicated : le héros de l'hôte peut revenir à un client
	if Game.autotest or Net.dedicated or (cli_host and DisplayServer.get_name() == "headless"):
		# En test automatique (ou sur un hôte sans joueur), le héros du joueur est piloté par l'IA.
		var bot := BotController.new()
		bot.name = "Bot"
		bot.hero = player
		player.add_child(bot)
		if not Game.autotest:
			player.set_controller(0)
	if camera_override != Vector3.INF:
		CameraRig.locked = false
		camera_rig.follow = null
		camera_rig.distance = camera_override.y
		camera_rig._update_camera()
		camera_rig.focus(Vector3(camera_override.x, 0, camera_override.z))
		print("[autotest] démarrage, durée simulée : %d s" % autotest_end)
	if Game.autotest:
		print("[autotest] %s (bleu) contre %s (rouge)" % [player.display_name, enemy_hero.display_name])
	if bot_trace_path != "":
		var trace: Node = preload("res://scripts/tools/bot_trace.gd").new()
		trace.name = "BotTrace"
		trace.path = bot_trace_path
		add_child(trace)
	if spell_test and net_world != null:
		var st := NetSpellTest.new()
		st.name = "NetSpellTest"
		st.host_side = true
		add_child(st)
		net_world.spell_test = st
		st.setup_dummy(player)
	TeleportFx.setup_demo(self, player) # --demo-recall / --demo-blink (captures de test)
	_apply_debug_kit()
	started = true
	if fx_demo:
		var demo := FxDemo.new()
		demo.name = "FxDemo"
		demo.main = self
		demo.shots_dir = fx_demo_shots
		demo.only = fx_demo_only
		add_child(demo)


## Carte, bâtiments et racines des entités. `simulate` : instance qui fait tourner les règles
## (solo, hôte) ; un client n'a ni camps de la jungle ni maillage de navigation.
func _build_world(simulate: bool) -> void:
	_setup_environment()
	BaseBuilder.map_seed = int(setup.get("map_seed", Net.map_seed))
	MapBuilder.skip_bake = not simulate
	var nav_region := MapBuilder.build(self)
	Game.nav_map = get_world_3d().navigation_map

	entities = Node3D.new()
	entities.name = "Entities"
	add_child(entities)
	effects = Node3D.new()
	effects.name = "Effects"
	add_child(effects)
	Game.entity_root = entities
	Game.fx_root = effects

	_spawn_structures()
	_add_structure_obstacles(nav_region)
	_spawn_fountains()
	if simulate:
		_spawn_camps()


## Caméra, brouillard affiché, contrôles et interface, liés au héros du joueur de cette instance.
## `control` faux : hôte sans joueur (--dedicated), qui regarde un héros sans le commander.
func _build_presentation(local: Hero, control := true) -> void:
	Game.set_local_hero(local)
	local.add_local_marker()
	camera_rig = CameraRig.new()
	camera_rig.name = "CameraRig"
	add_child(camera_rig)
	camera_rig.follow = local
	camera_rig.focus(local.global_position)
	Game.camera = camera_rig.camera

	fog = FogOfWar.new()
	fog.name = "FogOfWar"
	add_child(fog)
	fog.attach_to_camera(camera_rig.camera)
	fog.set_veil_visible(not no_fog)
	Game.fog = fog

	if control:
		player_controller = PlayerController.new()
		player_controller.name = "PlayerController"
		player_controller.hero = local
		player_controller.rig = camera_rig
		add_child(player_controller)

	hud = Hud.new()
	hud.name = "Hud"
	add_child(hud)

	Game.game_over.connect(_on_game_over)
	if Game.autotest:
		CameraRig.locked = true


## Solo (et hôte en v1) : le joueur au milieu côté bleu, l'adversaire en face, puis les coéquipiers
## et adversaires tirés au hasard parmi les héros pas encore pris dans leur équipe.
func _solo_setup() -> Dictionary:
	var slots: Array[Dictionary] = []
	var me_name := Net.player_name if cli_host else ""
	slots.append({"team": Game.BLUE, "lane": "mid", "hero_id": player_hero_id, "peer_id": 1, "name": me_name, "bot": false})
	slots.append({"team": Game.RED, "lane": "mid", "hero_id": enemy_hero_id, "peer_id": 0,
		"name": Game.bot_hero_name(enemy_hero_id, Game.RED, Game.BLUE), "bot": true})
	for team in [Game.BLUE, Game.RED]:
		var used: Array[String] = [player_hero_id if team == Game.BLUE else enemy_hero_id]
		for i in range(1, team_size):
			var pool: Array[String] = []
			for info in Game.HEROES:
				if not used.has(String(info.id)):
					pool.append(String(info.id))
			var id: String = pool[randi() % pool.size()] if not pool.is_empty() else Game.random_hero_id()
			used.append(id)
			slots.append({"team": team, "lane": LANE_ORDER[i], "hero_id": id, "peer_id": 0,
				"name": Game.bot_hero_name(id, team, Game.BLUE), "bot": true})
	# Répartition sur les voies selon les héros (milieu, voie en solitaire + forêt, duo).
	LaneDraft.assign(slots)
	for sl: Dictionary in slots:
		print("[voies] %s : %s (%s)%s" % ["Bleu" if int(sl.team) == Game.BLUE else "Rouge", sl.hero_id, sl.lane, ", forêt" if bool(sl.jungler) else ""])
	return {"team_size": team_size, "map_seed": Net.map_seed, "slots": slots}


# --- Réseau ------------------------------------------------------------------------

func _start_host() -> void:
	net_world = NetWorld.new()
	net_world.name = "NetWorld"
	net_world.team_size = team_size
	add_child(net_world)
	if Net.start_host() != OK:
		Game.announcement.emit("Impossible d'héberger : port %d occupé" % Net.port, Color(1, 0.5, 0.4))


## Client (--join) : connexion et poignée de main ; l'hôte répond par son salon (v3) ou, pour une
## partie lancée en ligne de commande, par la place d'un bot (v1).
func _run_client() -> void:
	Game.autotest = false
	Engine.time_scale = 1.0
	Net.connection_failed.connect(_on_connection_failed)
	Net.lobby_joined.connect(_show_lobby, CONNECT_ONE_SHOT)
	Net.connected.connect(_join_running_game, CONNECT_ONE_SHOT)
	if Net.start_client() != OK:
		return


func _add_test_drivers() -> void:
	if spell_test:
		var st := NetSpellTest.new()
		st.name = "NetSpellTest"
		add_child(st)
	elif OS.get_cmdline_user_args().has("--net-smoke") or Net.net_bot:
		_net_smoke = NetSmokeDriver.new()
		_net_smoke.name = "NetSmoke"
		add_child(_net_smoke)


## Partie en cours lancée en ligne de commande : carte, puis attente de son héros (créé par l'hôte).
func _join_running_game(welcome: Dictionary) -> void:
	for c in get_children():
		if c is MainMenu:
			c.queue_free()
	_add_test_drivers()
	team_size = int(welcome.team_size)
	setup = {"team_size": team_size, "map_seed": int(welcome.map_seed), "slots": []}
	Game.local_team = int(welcome.team)
	Game.time = float(welcome.time)
	net_world = NetWorld.new()
	net_world.name = "NetWorld"
	net_world.team_size = team_size
	net_world.local_hero_id = int(welcome.hero_id)
	add_child(net_world)
	_build_world(false)
	if NetWorld.structures_signature() != String(welcome.get("structures", "")):
		push_error("[net] les bâtiments ne correspondent pas à ceux de l'hôte (identifiants ou positions)")
	Net._c_ready.rpc_id(1)
	var h: Hero = await net_world.local_hero_spawned
	player = h
	_build_presentation(h)
	if Net.net_bot or spell_test:
		CameraRig.locked = true # test piloté : la caméra suit le héros
	print("[net] partie rejointe : %s (équipe %s)%s" % [h.display_name, Game.TEAM_NAMES[h.team], " après reconnexion" if Net.rejoined else ""])
	started = true


## Salon (v3) : écran du salon ; la partie part de Net.begin_game (rechargement de la scène).
func _show_lobby() -> void:
	if lobby_ui != null:
		return
	lobby_ui = Lobby.new()
	add_child(lobby_ui)


## Partie lancée depuis le salon : écran de chargement, carte, héros décrits par Net.pending_setup ;
## l'hôte attend que chaque client ait construit sa carte avant de lancer le temps de jeu.
func _run_lobby_game() -> void:
	setup = Net.pending_setup
	team_size = int(setup.team_size)
	Game.autotest = false
	Engine.time_scale = 1.0
	loading_ui = LoadingScreen.new(setup)
	add_child(loading_ui)
	await get_tree().process_frame
	await get_tree().process_frame
	Game.time = 0.0
	if Net.is_host_online():
		_build_world(true)
		_spawn_heroes()
		net_world = NetWorld.new()
		net_world.name = "NetWorld"
		net_world.team_size = team_size
		add_child(net_world)
		for h in Game.heroes:
			if h.controller_peer > 1 and Net.peers.has(h.controller_peer):
				Net.peers[h.controller_peer].hero = h.net_id
		var spectator := player == null
		if spectator:
			# --dedicated : pas de héros pour l'hôte ; il regarde un bot (ou le premier héros) sans
			# le commander, toutes les places allant aux clients et aux bots.
			for h in Game.heroes:
				if not h.is_human():
					player = h
					break
			if player == null:
				player = Game.heroes[0]
		elif DisplayServer.get_name() == "headless" or Net.dedicated:
			# hôte sans écran : son héros est confié à l'IA
			var bot := BotController.new()
			bot.name = "Bot"
			bot.hero = player
			player.add_child(bot)
			player.set_controller(0)
		_build_presentation(player, not spectator)
		started = true
		loading_ui.set_step("En attente des autres joueurs…")
		Net.host_loaded()
	else:
		for sl: Dictionary in setup.slots:
			if int(sl.peer_id) == Net.local_peer_id():
				Game.local_team = int(sl.team)
		net_world = NetWorld.new()
		net_world.name = "NetWorld"
		net_world.team_size = team_size
		add_child(net_world)
		_build_world(false)
		loading_ui.set_step("En attente des autres joueurs…")
		Net._c_ready.rpc_id(1)
		_add_test_drivers()
		var h: Hero = await net_world.local_hero_spawned
		player = h
		_build_presentation(h)
		started = true
	print("[lobby] partie rejointe : %s (%s, équipe %s)" % [player.display_name, player.hero_id, Game.TEAM_NAMES[player.team]])


func _on_connection_failed(reason: String) -> void:
	print("[net] ", reason)
	if hud != null:
		Game.announcement.emit(reason, Color(1, 0.5, 0.4))
	if Net.reconnecting:
		return # « Connexion perdue » : tentatives de reconnexion en cours
	if DisplayServer.get_name() == "headless":
		get_tree().create_timer(1.0, true, false, true).timeout.connect(get_tree().quit.bind(2))
	elif not started and not Net.reloading:
		Net.go_to_menu() # le menu principal affiche le motif (Net.last_error)


## --level, --items, --gold : équipe le héros du joueur pour les captures de test.
func _apply_debug_kit() -> void:
	while player.level < debug_level:
		player.add_xp(player.xp_to_next())
	if debug_skills.size() == 1 and debug_skills[0] == "auto":
		player.bot_learn()
	else:
		for s in debug_skills:
			player.learn_spell(Hero.STAT_SLOT if s == "s" else player.ability_index(s))
	var at := player.global_position
	player.global_position = Game.spawn_point(player.team) # les achats se font à l'église
	for id in debug_items:
		player.gold = 99999.0
		player.buy(Items.get_item(id))
		player.gold = 500.0
	player.global_position = at
	if debug_gold >= 0.0:
		player.gold = debug_gold
	player.hp = player.max_hp
	player.mana = player.max_mana
	if debug_shop != "":
		hud.shop.show_item(debug_shop.get_slice(",", 0), debug_shop.get_slice(",", 1) if "," in debug_shop else "")
	if Net.loopback:
		_loopback_commands.call_deferred()


## --net-loopback : envoie une commande de chaque type de jeu par Net.send_command (donc par la
## sérialisation) pour le héros du joueur, et affiche chaque résultat.
func _loopback_commands() -> void:
	var h := player
	var at := h.global_position
	var foe: Unit = null
	for t in Game.towers:
		if t.team != h.team and t.tier == 1:
			foe = t
			break
	var cmds: Array[Dictionary] = [HeroCommands.learn(0), HeroCommands.buy("boots"), HeroCommands.buy("heart"),
		HeroCommands.sell(0), HeroCommands.buy("boots"), HeroCommands.use_item(0, at), HeroCommands.move(at + Vector3(3, 0, -3)),
		HeroCommands.attack_move(at + Vector3(4, 0, -4)), HeroCommands.attack(foe), HeroCommands.stop(),
		HeroCommands.cast(0, at + Vector3(5, 0, -5)), HeroCommands.recall(), HeroCommands.stop()]
	for c in cmds:
		var r := Net.send_command(h, c)
		print("[net-loopback] %-12s -> %s%s" % [c.t, "accepté" if r.get("ok", false) else "refusé",
			(" (%s)" % r.msg) if String(r.get("msg", "")) != "" else ""])
	print(Net.loopback_report())


func _parse_args() -> void:
	for a in OS.get_cmdline_user_args():
		if a == "--autotest":
			Game.autotest = true
		elif a.begins_with("--ping-at="):
			var parts := a.get_slice("=", 1).split(",")
			test_pings.append(Vector3(parts[0].to_float(), parts[1].to_float(), parts[2].to_float()))
		elif a.begins_with("--bot-trace="):
			bot_trace_path = a.get_slice("=", 1)
		elif a.begins_with("--autotest-seconds="):
			autotest_end = a.get_slice("=", 1).to_float()
		elif a.begins_with("--screenshot="):
			screenshot_path = a.get_slice("=", 1)
		elif a.begins_with("--camera="):
			var parts := a.get_slice("=", 1).split(",")
			camera_override = Vector3(parts[0].to_float(), parts[2].to_float() if parts.size() > 2 else 34.0, parts[1].to_float())
		elif a.begins_with("--hero-at="):
			var parts := a.get_slice("=", 1).split(",")
			hero_at = Vector3(parts[0].to_float(), 0.0, parts[1].to_float())
		elif a == "--no-fog":
			no_fog = true
		elif a.begins_with("--fx-demo="):
			fx_demo_only = a.get_slice("=", 1).split(",", false)
			fx_demo = true
			no_fog = true
			team_size = 1
			if player_hero_id == "":
				player_hero_id = "soldier"
			if enemy_hero_id == "":
				enemy_hero_id = "soldier"
		elif a == "--fx-demo" or a.begins_with("--fx-demo-shots="):
			if a.begins_with("--fx-demo-shots="):
				fx_demo_shots = a.get_slice("=", 1)
			fx_demo = true
			no_fog = true
			team_size = 1
			if player_hero_id == "":
				player_hero_id = "archer"
			if enemy_hero_id == "":
				enemy_hero_id = "soldier"
		elif a.begins_with("--hero="):
			player_hero_id = a.get_slice("=", 1)
		elif a.begins_with("--enemy="):
			enemy_hero_id = a.get_slice("=", 1)
		elif a.begins_with("--demo-kill="):
			demo_kill_at = a.get_slice("=", 1).to_float()
		elif a.begins_with("--team-size="):
			team_size = clampi(a.get_slice("=", 1).to_int(), 1, 5)
		elif a.begins_with("--open="):
			open_ui = a.get_slice("=", 1)
		elif a == "--siege":
			force_siege = true
		elif a.begins_with("--screenshot-at="):
			screenshot_at = a.get_slice("=", 1).to_float()
		elif a.begins_with("--gold="):
			debug_gold = a.get_slice("=", 1).to_float()
		elif a.begins_with("--items="):
			debug_items = a.get_slice("=", 1).split(",", false)
		elif a.begins_with("--level="):
			debug_level = a.get_slice("=", 1).to_int()
		elif a.begins_with("--skills="):
			debug_skills = a.get_slice("=", 1).split(",", false)
		elif a.begins_with("--shop="):
			debug_shop = a.get_slice("=", 1)
		elif a.begins_with("--use-item="):
			debug_use_item = a.get_slice("=", 1).to_int()
		elif a == "--net-spell-test":
			spell_test = true
	if Game.autotest and (Net.want_host or Net.join_address != ""):
		push_warning("--autotest est ignoré en réseau (pas d'accélération du temps)")
		Game.autotest = false
	if Game.autotest:
		Engine.time_scale = 8.0
		# Le pas de la physique suit time_scale : on multiplie d'autant le nombre de pas par seconde,
		# pour garder le pas de 1/60 s du jeu normal. Sinon un héros avance de plus d'une unité par
		# pas, saute par-dessus les points rapprochés de son chemin (sentiers de la forêt) et piétine.
		Engine.physics_ticks_per_second = 480
		Engine.max_physics_steps_per_frame = 64


func _setup_input() -> void:
	var binds := {
		"ability_1": KEY_Q, "ability_2": KEY_W, "ability_3": KEY_E, "ability_4": KEY_R,
		"stop": KEY_S, "attack_move": KEY_A, "recall": KEY_B, "shop": KEY_P,
		"camera_center": KEY_SPACE, "camera_lock": KEY_Y, "toggle_fullscreen": KEY_F11,
		"cam_left": KEY_LEFT, "cam_right": KEY_RIGHT, "cam_up": KEY_UP, "cam_down": KEY_DOWN,
		# actifs des objets : un par emplacement de la besace
		"item_1": KEY_1, "item_2": KEY_2, "item_3": KEY_3, "item_4": KEY_4, "item_5": KEY_5, "item_6": KEY_6,
	}
	for action in binds:
		if InputMap.has_action(action):
			InputMap.erase_action(action)
		InputMap.add_action(action)
		var ev := InputEventKey.new()
		ev.physical_keycode = binds[action]
		InputMap.action_add_event(action, ev)


func _setup_environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.03, 0.04, 0.05)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.75, 0.8, 0.88)
	env.ambient_light_energy = 0.4
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.0
	# Occlusion ambiante : ancre les unités et bâtiments au sol.
	env.ssao_enabled = true
	env.ssao_radius = 1.6
	env.ssao_intensity = 1.2
	env.ssao_power = 1.2
	env.glow_enabled = true
	env.glow_intensity = 0.15
	env.glow_bloom = 0.0
	env.glow_hdr_threshold = 1.8
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.05
	env.adjustment_contrast = 1.0
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	# Soleil chaud avec ombres douces…
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-52, -38, 0)
	sun.light_color = Color(1.0, 0.95, 0.86)
	sun.light_energy = 0.95
	sun.shadow_enabled = true
	sun.shadow_blur = 1.0
	sun.shadow_bias = 0.03
	sun.shadow_normal_bias = 1.2
	sun.directional_shadow_blend_splits = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 75.0
	add_child(sun)
	GraphicsSettings.adopt(we, sun)
	# … et lumière d'appoint froide venant de l'autre côté.
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-35, 140, 0)
	fill.light_color = Color(0.55, 0.65, 0.95)
	fill.light_energy = 0.18
	add_child(fill)


## Plein écran exclusif : sous macOS, la barre des menus ne surgit plus quand le curseur
## touche le haut de l'écran. Le curseur reste confiné dans la fenêtre (défilement par les bords).
func _setup_window() -> void:
	GraphicsSettings.apply(get_viewport()) # cadence, synchro, résolution 3D, anticrénelage, ombres, effets
	if DisplayServer.get_name() != "headless":
		Cursors.apply_default() # curseur en forme d'épée
	if DisplayServer.get_name() == "headless":
		return
	if Net.windowed:
		_setup_windowed()
		return
	if Game.autotest or screenshot_path != "":
		return
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN)
	Input.mouse_mode = Input.MOUSE_MODE_CONFINED
	if not _launched:
		_launched = true
		_claim_foreground()


static var _launched := false ## vrai dès le premier affichage (la scène est rechargée à chaque partie)


## Au lancement, macOS donne au plein écran son propre bureau, mais laisse parfois l'application
## précédente au premier plan pendant la bascule : le jeu tournait alors caché derrière elle.
func _claim_foreground() -> void:
	if OS.get_name() != "macOS":
		return
	for k in 3:
		await get_tree().create_timer(0.8, true, false, true).timeout
		if not DisplayServer.window_is_focused():
			DisplayServer.window_move_to_foreground()


## --windowed : fenêtre sur une moitié de l'écran (hôte à gauche, client à droite), pour lancer
## plusieurs instances côte à côte sur une même machine.
func _setup_windowed() -> void:
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	var area := DisplayServer.screen_get_usable_rect()
	var w := area.size.x / 2
	var h := mini(area.size.y, w * 9 / 16 + 40)
	DisplayServer.window_set_size(Vector2i(w, h - 40))
	var x := area.position.x + (w if Net.join_address != "" else 0)
	DisplayServer.window_set_position(Vector2i(x, area.position.y + 30))
	DisplayServer.window_set_title("Moba : %s (%s)" % [Net.player_name, "client" if Net.join_address != "" else "hôte"])


## Garde des bords : sous macOS, le Dock (en bas) et la barre des menus (en haut) surgissent quand
## le curseur pousse contre le bord physique de l'écran, même en plein écran. On le ramène donc à
## quelques pixels de chaque bord de la fenêtre ; le défilement de la caméra (marge de 12 px) marche toujours.
const EDGE_GUARD_PX := 4


func _input(event: InputEvent) -> void:
	# Mouvement fictif que le moteur injecte quand la forme du curseur change (Cursors.set_mode) : il
	# porte la dernière position connue du moteur, pas un déplacement réel. On ne le suit pas, sauf
	# si le moteur y a fondu un vrai mouvement arrivé ensuite (son déplacement n'est alors plus nul).
	if event is InputEventMouseMotion and event.device == Cursors.ENGINE_DEVICE and event.relative == Vector2.ZERO:
		return
	if event is InputEventMouse:
		Game.mouse_pos = event.position
	if event is InputEventMouseButton and event.button_index <= MOUSE_BUTTON_MIDDLE and started:
		var over := get_viewport().gui_get_hovered_control()
		InputTrace.log("souris %s bouton %d à %s | sur %s | moteur %d système %d" % [
			"appui" if event.pressed else "relâche", event.button_index, InputTrace.v(event.position),
			str(over.get_path()) if over != null else "le terrain",
			Input.get_mouse_button_mask(), DisplayServer.mouse_get_button_state()])
	if event is InputEventMouseMotion and started:
		_trace_motion(event)
	if event is InputEventMouseMotion and _cursor_glitch(event):
		get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseMotion and _edge_guard_active():
		# Tout se calcule d'après la position portée par l'événement (repère de la fenêtre de jeu).
		# DisplayServer.mouse_get_position() renvoie (0, 0) quand le curseur touche le bord extrême
		# de l'écran sous macOS : le curseur sautait alors dans le coin haut gauche.
		var vp := get_viewport()
		var margin := Vector2.ONE * EDGE_GUARD_PX / vp.get_screen_transform().get_scale()
		var m: Vector2 = event.position
		var c := m.clamp(margin, vp.get_visible_rect().size - margin - Vector2.ONE)
		if c != m:
			if (c - m).length() > 12.0:
				InputTrace.log("GARDE DES BORDS : curseur ramené de %s à %s" % [InputTrace.v(m), InputTrace.v(c)])
			_guard_warps += 1
			_warp_confined(c)
			Game.mouse_pos = c


## Replace le curseur en mode confiné. Depuis Godot 4.8, le confinement est confié à macOS, mais
## warp_mouse, appelé en mode confiné, détache toujours le curseur de la souris sans que plus rien
## ne le rattache : il restait figé là où on l'avait posé (contre le bord, avec la garde des bords).
## Le passage par le mode normal fait rattacher le curseur par le moteur ; il lui fait aussi oublier
## ses déplacements en attente, sans quoi un saut annulé serait rejoué à l'envers.
func _warp_confined(pos: Vector2) -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_viewport().warp_mouse(pos)
	Input.mouse_mode = Input.MOUSE_MODE_CONFINED


## Saut parasite du curseur. Mesuré sous macOS avec un enregistreur extérieur au jeu : le système
## envoie parfois, d'un seul événement, un déplacement de 800 à 1000 points alors que les précédents
## en faisaient une dizaine (pavé tactile : un second doigt qui se pose, juste avant un clic droit).
## Le curseur filait alors contre un bord et le clic droit qui suivait envoyait le héros là-bas.
## Un vrai geste rapide monte en vitesse sur plusieurs images ; ici le pas est énorme d'emblée.
## On remet donc le curseur où il était (voir _warp_confined).
## Le pas se juge sur le temps où il a pu s'accumuler : en mode confiné, un mouvement sur quatre
## arrive avec une image de retard et porte alors un pas double. Jugé à l'image, un coup de souris
## ordinaire vers un bord (7 000 à 11 000 px/s) passait pour un saut et le curseur revenait en arrière.
const GLITCH_PX := 400.0 ## pas minimal (px de l'image) pour parler de saut
const GLITCH_SPEED := 16000.0 ## et vitesse minimale (px de l'image par seconde) sur le temps écoulé
const GLITCH_RATIO := 8.0 ## et au moins tant de fois le pas précédent
const GLITCH_REST_FRAMES := 3.0 ## au-delà de tant d'images sans mouvement, le curseur était au repos
const GLITCH_QUIET_MS := 400 ## pas de filtre juste après un retour de focus (le curseur revient d'ailleurs)
var _glitch_last := Vector2.INF
var _glitch_ms := 0
var _glitch_step := 0.0
var _glitch_quiet_until := 0
var _frame_ms := 0 ## instant de la dernière image (_process) : donne la durée réelle d'une image, à-coups compris


func _cursor_glitch(ev: InputEventMouseMotion) -> bool:
	if OS.get_name() != "macOS" or Game.autotest or not started or Input.mouse_mode != Input.MOUSE_MODE_CONFINED \
			or not DisplayServer.window_is_focused():
		_glitch_last = Vector2.INF
		return false
	var now := Time.get_ticks_msec()
	var prev := _glitch_last
	var step := (ev.position - prev).length() if prev != Vector2.INF else 0.0
	var before := _glitch_step if now - _glitch_ms <= 120 else 0.0
	# Temps sur lequel ce pas a pu s'accumuler : celui écoulé depuis le mouvement précédent, ou une
	# seule image si le curseur était au repos (le mouvement n'a alors commencé que dans cette image).
	var frame_ms := clampf(float(now - _frame_ms), 8.0, 250.0)
	var elapsed := float(now - _glitch_ms)
	var span := frame_ms if elapsed > GLITCH_REST_FRAMES * frame_ms else maxf(elapsed, 8.0)
	var limit := maxf(maxf(GLITCH_PX, GLITCH_SPEED * span / 1000.0), GLITCH_RATIO * before)
	if prev != Vector2.INF and now >= _glitch_quiet_until and step > limit:
		InputTrace.log("SAUT ANNULÉ : curseur remis de %s à %s (pas %d px en %d ms, précédent %d px)" % [
			InputTrace.v(ev.position), InputTrace.v(prev), int(step), int(span), int(before)])
		_warp_confined(prev)
		Game.mouse_pos = prev
		_glitch_ms = now
		_glitch_step = 0.0
		return true
	_glitch_last = ev.position
	_glitch_ms = now
	_glitch_step = step
	return false


## Diagnostic du curseur qui saute : un mouvement de souris trop grand pour un seul événement, ou
## dont la position ne suit pas le déplacement annoncé, est journalisé avec les mouvements qui le
## précèdent et les trois qui le suivent (position, déplacement annoncé, vitesse, écart de temps,
## durée de l'image, nombre de rappels de la garde des bords depuis le mouvement précédent).
const JUMP_PX := 250.0
const JUMP_MISMATCH_PX := 60.0
var _motion_last := Vector2.INF
var _motion_ms := 0
var _motion_history: Array[String] = []
var _motion_after := 0
var _guard_warps := 0


func _trace_motion(ev: InputEventMouseMotion) -> void:
	if not InputTrace.enabled() or Game.autotest or DisplayServer.get_name() == "headless":
		return
	var now := Time.get_ticks_msec()
	var step := ev.position - _motion_last if _motion_last != Vector2.INF else Vector2.ZERO
	var line := "%s (écart %s, annoncé %s, vitesse %s) +%d ms, image %d ms, garde %d" % [InputTrace.v(ev.position),
		InputTrace.v(step), InputTrace.v(ev.relative), InputTrace.v(ev.velocity), now - _motion_ms,
		int(get_process_delta_time() * 1000.0), _guard_warps]
	if step.length() > JUMP_PX or (step - ev.relative).length() > JUMP_MISMATCH_PX:
		InputTrace.log("SAUT DU CURSEUR : %s | horloge %.3f | système %s | boutons %d | mode souris %d | avant : %s" % [line,
			Time.get_unix_time_from_system(),
			InputTrace.v(get_viewport().get_mouse_position()), Input.get_mouse_button_mask(), Input.mouse_mode,
			" ; ".join(_motion_history)])
		_motion_after = 3
	elif _motion_after > 0:
		_motion_after -= 1
		InputTrace.log("  mouvement suivant : " + line)
	_motion_history.append(line)
	if _motion_history.size() > 6:
		_motion_history.pop_front()
	_motion_last = ev.position
	_motion_ms = now
	_guard_warps = 0


## Boutons de souris restés « enfoncés » pour le moteur alors que le système n'en voit plus aucun :
## le relâchement s'est perdu (lâché sur le Dock, la barre des menus, une notification, pendant un
## saut du curseur). L'interface garde alors la capture de la souris sur le dernier contrôle cliqué
## (la mini-carte, souvent) : tous les clics suivants lui parviennent, le héros file vers un point
## hors carte et le clic droit au sol ne répond plus. On rejoue donc le relâchement manquant.
var _stuck_frames := 0


var _unseen_frames := 0 ## images où le système voit un bouton enfoncé que le moteur n'a pas reçu
var _cursor_off := 0.0 ## durée d'écart entre le curseur du système et celui des événements


func _release_stuck_buttons() -> void:
	if Game.autotest or DisplayServer.get_name() == "headless":
		return # entrées simulées : le système ne voit aucun bouton
	var held := Input.get_mouse_button_mask()
	if started:
		# Diagnostic : un clic que le système voit mais que le jeu ne reçoit pas, et un curseur
		# dont la position vue par le jeu s'écarte de celle du système (curseur figé ou décalé).
		var sys := DisplayServer.mouse_get_button_state()
		_unseen_frames = _unseen_frames + 1 if sys & ~held != 0 else 0
		if _unseen_frames == 4:
			InputTrace.log("APPUI NON REÇU : système %d, moteur %d | curseur %s | fenêtre active %s | mode souris %d" % [
				sys, held, InputTrace.v(Game.mouse_position()), DisplayServer.window_is_focused(), Input.mouse_mode])
		var off := get_viewport().get_mouse_position().distance_to(Game.mouse_position())
		_cursor_off = _cursor_off + get_process_delta_time() if off > 40.0 else 0.0
		if _cursor_off > 0.3:
			InputTrace.log_every("curseur", 1000, "CURSEUR DÉCALÉ : jeu %s, système %s" % [
				InputTrace.v(Game.mouse_position()), InputTrace.v(get_viewport().get_mouse_position())])
	if held == 0 or DisplayServer.mouse_get_button_state() != 0:
		_stuck_frames = 0
		return
	# Quelques images de marge : un relâchement réel peut encore être en file d'attente.
	_stuck_frames += 1
	if _stuck_frames < 4:
		return
	_stuck_frames = 0
	InputTrace.log("RELÂCHEMENT PERDU : masque moteur %d, système 0 ; relâchement rejoué" % held)
	var vp := get_viewport()
	var at := vp.get_final_transform() * Game.mouse_position() # repère de la fenêtre
	for button in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE, MOUSE_BUTTON_XBUTTON1, MOUSE_BUTTON_XBUTTON2]:
		if held & (1 << (button - 1)) == 0:
			continue
		var ev := InputEventMouseButton.new()
		ev.button_index = button
		ev.pressed = false
		ev.position = at
		ev.global_position = at
		Input.parse_input_event(ev)


## --no-edge-guard : coupe la garde des bords (essai : est-elle à l'origine des sauts du curseur ?).
var _edge_guard_off := OS.get_cmdline_user_args().has("--no-edge-guard")


func _edge_guard_active() -> bool:
	return not _edge_guard_off and OS.get_name() == "macOS" and not Game.autotest and screenshot_path == "" and not Net.windowed \
		and DisplayServer.window_is_focused() and Input.mouse_mode == Input.MOUSE_MODE_CONFINED


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_fullscreen"):
		Game.toggle_fullscreen()


## Les modèles KayKit sortent avec rugosité 0,5 et spéculaire 0,5 : reflets brillants qui
## jurent avec le sol mat. On rend leurs matériaux mats, une seule fois par matériau partagé.
const IMPORTED_ROUGHNESS := 1.0
const IMPORTED_SPECULAR := 0.12
const IMPORTED_TONE := Color(0.93, 0.93, 0.93)


func _matte_imported(node: Node) -> void:
	var mi := node as MeshInstance3D
	if mi == null or mi.mesh == null:
		return
	for i in mi.mesh.get_surface_count():
		var mat := mi.mesh.surface_get_material(i) as StandardMaterial3D
		if mat == null or mat.has_meta("matte") or not mat.resource_path.begins_with("res://assets/"):
			continue
		mat.set_meta("matte", true)
		mat.roughness = IMPORTED_ROUGHNESS
		mat.metallic = 0.0
		mat.metallic_specular = IMPORTED_SPECULAR
		mat.albedo_color = mat.albedo_color * IMPORTED_TONE


func _exit_tree() -> void:
	if Game.autotest and Net.loopback:
		print(Net.loopback_report())
	if not Net.reloading:
		Net.shutdown()
	Cursors.release()
	MapBuilder.release()


func _notification(what: int) -> void:
	# Libère le curseur quand la fenêtre perd le focus (Cmd+Tab), le reconfine au retour.
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_APPLICATION_FOCUS_IN:
		if started:
			InputTrace.log("FENÊTRE : %s" % ("focus perdu" if what == NOTIFICATION_APPLICATION_FOCUS_OUT else "focus retrouvé"))
	if what == NOTIFICATION_APPLICATION_FOCUS_IN:
		_glitch_last = Vector2.INF
		_glitch_quiet_until = Time.get_ticks_msec() + GLITCH_QUIET_MS
	# Fin de pause : ce script n'a reçu aucun mouvement pendant le menu, sa position de référence est
	# périmée. Sans cela, le premier mouvement serait mesuré depuis l'endroit d'avant la pause.
	if what == NOTIFICATION_UNPAUSED:
		_glitch_last = Vector2.INF
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif what == NOTIFICATION_APPLICATION_FOCUS_IN and not Game.autotest and screenshot_path == "" and not Net.windowed:
		Input.mouse_mode = Input.MOUSE_MODE_CONFINED


func _spawn_structures() -> void:
	for team in [Game.BLUE, Game.RED]:
		var inners: Array[Tower] = [] ## tours du donjon (tier 3)
		for lane in Game.LANE_NAMES:
			var path := Game.lane_path(lane, team)
			var outer := _make_tower(team, lane, 1, Game.point_along(path, 0.36), null)
			var inner := _make_tower(team, lane, 2, BaseBuilder.gate_tower_position(team, lane), outer)
			# Tour du donjon : sur la rue qui mène de la porte au donjon, attaquable une fois la
			# tour de la porte tombée.
			var keep_pos := BaseBuilder.to3(BaseBuilder.mirror(BaseBuilder.NEXUS_TOWERS[lane], team))
			inners.append(_make_tower(team, lane, 3, keep_pos, inner))
			var ws := Workshop.new()
			var spec: Array = BaseBuilder.WORKSHOPS[lane]
			ws.setup(team, lane, Workshop.TIER, inner)
			ws.yaw_deg = float(spec[1]) + (0.0 if team == Game.BLUE else 180.0)
			ws.position = BaseBuilder.to3(BaseBuilder.mirror(spec[0], team))
			entities.add_child(ws)
		var nexus := Nexus.new()
		nexus.setup(team)
		nexus.guards = inners
		nexus.position = Game.NEXUS_POS[team]
		entities.add_child(nexus)


## Les tours et les donjons sont des unités (pas des obstacles du décor) : on leur ajoute une
## collision fixe intégrée au maillage de navigation, puis on le recalcule, pour que personne
## ne les traverse. Une tour détruite reste en ruine sur place : l'obstacle demeure.
func _add_structure_obstacles(region: NavigationRegion3D) -> void:
	for u in entities.get_children():
		if not (u is Tower or u is Nexus):
			continue
		var unit := u as Unit
		var sb := StaticBody3D.new()
		sb.collision_layer = 1
		sb.collision_mask = 0
		sb.position = Vector3(unit.position.x, 2.0, unit.position.z)
		var cs := CollisionShape3D.new()
		var cyl := CylinderShape3D.new()
		cyl.radius = unit.radius
		cyl.height = 4.0
		cs.shape = cyl
		sb.add_child(cs)
		region.add_child(sb)
	MapBuilder.bake(region)


func _make_tower(team: int, lane: String, tier: int, pos: Vector3, previous: Tower) -> Tower:
	var t := Tower.new()
	t.setup(team, lane, tier, previous)
	t.position = pos
	entities.add_child(t)
	return t


func _spawn_fountains() -> void:
	for team in [Game.BLUE, Game.RED]:
		var f := Fountain.new()
		f.team = team
		f.position = Game.FOUNTAIN_POS[team]
		entities.add_child(f)


func _spawn_camps() -> void:
	for c in MapBuilder.QUADRANT_CAMPS:
		for q in 4:
			var p := MapBuilder.transform_point(c.pos, q)
			_make_camp(Vector3(p.x, 0, p.y), c.types, 20.0, 75.0)
	_make_camp(Vector3(40, 0, 40), ["dragon"], 90.0, 180.0)
	_make_camp(Vector3(-40, 0, -40), ["baron"], 180.0, 240.0)


func _make_camp(pos: Vector3, types: Array, first_spawn: float, delay: float) -> void:
	var camp := JungleCamp.new()
	camp.setup(types, first_spawn, delay)
	camp.position = pos
	entities.add_child(camp)


## Crée les héros décrits par les places de `setup` (la première est le joueur de cette instance).
func _spawn_heroes() -> void:
	var slots: Array = setup.slots
	var my_team := Game.BLUE
	for sl: Dictionary in slots:
		if int(sl.peer_id) == Net.local_peer_id():
			my_team = int(sl.team)
	for k in slots.size():
		var slot: Dictionary = slots[k]
		var h := Game.create_hero(String(slot.hero_id))
		h.team = int(slot.team)
		h.lane = String(slot.lane)
		h.jungler = bool(slot.get("jungler", false))
		h.set_controller(int(slot.peer_id))
		if bool(slot.bot):
			h.display_name = Game.bot_hero_name(h.hero_id, h.team, my_team)
		elif String(slot.name) != "":
			h.display_name = String(slot.name)
		if h.team == Game.RED:
			h.color = Color(0.9, 0.35, 0.3)
		var mine := int(slot.peer_id) == Net.local_peer_id()
		h.position = hero_at if mine and hero_at != Vector3.INF else Game.spawn_point(h.team)
		entities.add_child(h)
		if mine and player == null:
			player = h
		elif enemy_hero == null and h.team == Game.RED:
			enemy_hero = h
		if bool(slot.bot):
			var bot := BotController.new()
			bot.name = "Bot"
			bot.hero = h
			h.add_child(bot)


func _physics_process(_delta: float) -> void:
	if not started or Net.is_client() or spell_test or fx_demo:
		return
	if Game.time >= next_wave:
		next_wave += WAVE_INTERVAL
		wave_count += 1
		for team in [Game.BLUE, Game.RED]:
			for lane in Game.LANE_NAMES:
				for i in MINIONS_PER_WAVE:
					spawn_queue.append({"t": Game.time + i * 0.8, "team": team, "lane": lane, "caster": i >= 3})
				# Super-sbire : une catapulte ferme une vague sur SIEGE_EVERY, tant que l'atelier de
				# siège de l'équipe sur cette voie est debout.
				if force_siege or (wave_count % SIEGE_EVERY == 0 and _workshop_alive(team, lane)):
					spawn_queue.append({"t": Game.time + MINIONS_PER_WAVE * 0.8, "team": team, "lane": lane, "siege": true})
	for i in range(spawn_queue.size() - 1, -1, -1):
		if Game.time >= spawn_queue[i].t:
			_spawn_minion(spawn_queue[i])
			spawn_queue.remove_at(i)
	if Game.autotest:
		_autotest_step(_delta)


## Vrai si l'atelier de siège de `team` sur cette voie est encore debout.
func _workshop_alive(team: int, lane: String) -> bool:
	for t in Game.towers:
		if t is Workshop and t.team == team and t.lane == lane:
			return not t.dead
	return false


func _spawn_minion(d: Dictionary) -> void:
	var m: Minion
	if d.get("siege", false):
		var s := SiegeMinion.new()
		s.setup_siege(d.team, d.lane)
		m = s
	else:
		m = Minion.new()
		m.setup(d.team, d.lane, d.caster)
	m.position = m.path[0]
	entities.add_child(m)


func _process(_delta: float) -> void:
	_frame_ms = Time.get_ticks_msec()
	_release_stuck_buttons()
	if not started:
		return
	if Net.is_client():
		if screenshot_path != "" and not _shot_taken and Game.time >= screenshot_at:
			_shot_taken = true
			_take_screenshot()
		return
	if demo_kill_at >= 0.0 and Game.time >= demo_kill_at:
		demo_kill_at = -1.0
		hud.kill_feedback.on_kill(enemy_hero, player)
	if open_ui != "" and not _ui_opened and Game.time >= maxf(screenshot_at - 0.6, 0.5):
		_ui_opened = true
		if debug_use_item > 0:
			player.use_item(debug_use_item - 1, player.global_position + Vector3(6, 0, -6))
		_open_ui()
	if screenshot_path != "" and not _shot_taken and Game.time >= screenshot_at:
		_shot_taken = true
		_take_screenshot()


## --open=… : montre un écran de l'interface. Pause et fin de partie figent le temps de jeu :
## la capture éventuelle est alors déclenchée par un minuteur en temps réel.
func _open_ui() -> void:
	if open_ui.begins_with("spell:"):
		hud.hero_panel.show_tip(open_ui.get_slice(":", 1).to_int())
		return
	match open_ui:
		"shop":
			hud.shop.visible = true
			return
		"chat":
			hud.chat.open_input()
			return
		"pause":
			hud.open_pause_menu()
		"pause_settings":
			hud.open_pause_menu()
			hud.open_settings()
		"victory":
			Game.end_game(player.team)
		"defeat":
			Game.end_game(1 - player.team)
		"death":
			var foe: Hero = null
			for h in Game.heroes:
				if h.team != player.team:
					foe = h
			player.die(foe)
			return
		_:
			return
	if screenshot_path != "" and not _shot_taken:
		_shot_taken = true
		get_tree().create_timer(0.5, true, false, true).timeout.connect(_take_screenshot)


func _take_screenshot() -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png(screenshot_path)
	print("Capture enregistrée : ", screenshot_path)
	get_tree().quit()


# --- Test automatique ------------------------------------------------------

func _autotest_step(delta: float) -> void:
	for k in range(test_pings.size() - 1, -1, -1):
		var tp := test_pings[k]
		if Game.time >= tp.x:
			test_pings.remove_at(k)
			var at := Game.snap_to_nav(Vector3(tp.y, 0.0, tp.z))
			print("[autotest t=%3ds] signal bleu en (%d, %d)" % [int(Game.time), int(at.x), int(at.z)])
			BotController.give_order(Game.BLUE, at, null, player)
	_report_timer -= delta
	if _report_timer <= 0.0:
		_report_timer = 30.0
		_report()
	if Game.time >= autotest_end:
		_report()
		_report_stats()
		print("[autotest] fin")
		get_tree().quit()


func _report() -> void:
	var alive := [0, 0]
	for t in Game.towers:
		if not t.dead:
			alive[t.team] += 1
	var counts := {}
	for u in Game.units:
		var k: String = Unit.Kind.keys()[u.kind]
		counts[k] = counts.get(k, 0) + 1
	print("[autotest t=%3ds] vague %d | unités %s | tours B%d R%d" % [int(Game.time), wave_count, counts, alive[0], alive[1]])
	for h in Game.heroes:
		print("      %-16s niv %2d | %4d or (%4d fiable) | %d/%d/%d | %3d sbires %2d refus | PV %4d/%4d | objets %d | %s" % [
			h.display_name, h.level, int(h.gold), int(h.reliable_gold), h.kills, h.deaths, h.assists, h.cs, h.denies, int(h.hp), int(h.max_hp),
			h.items.size(), "mort" if h.dead else ("vu par l'adversaire" if h.visible_to[1 - h.team] else "caché")])


## Bilan chiffré de fin de partie, une ligne par héros, facile à relire par un script (équilibrage) :
## identifiant, équipe, niveau, éliminations/morts/assistances, sbires, dégâts infligés (tous, aux
## héros, par les sorts) et valeur des objets portés.
func _report_stats() -> void:
	for h in Game.heroes:
		var worth := 0.0
		for it: Dictionary in h.items:
			worth += float(it.get("cost", 0.0))
		print("[autotest-stat] t=%d id=%s team=%d lane=%s level=%d k=%d d=%d a=%d cs=%d dmg=%d hero_dmg=%d spell_dmg=%d items=%d worth=%d gold=%d" % [
			int(Game.time), h.hero_id, h.team, h.lane, h.level, h.kills, h.deaths, h.assists, h.cs, int(h.damage_dealt),
			int(h.hero_damage_dealt), int(h.spell_damage_dealt), h.items.size(), int(worth), int(h.gold)])


func _on_game_over(winning_team: int) -> void:
	if Game.autotest:
		_report()
		_report_stats()
		print("[autotest] partie terminée, vainqueur : équipe %s" % Game.TEAM_NAMES[winning_team])
		get_tree().quit()
