class_name PlayerController
extends Node
## Traduit les entrées du joueur en ordres pour son héros.
##  - Clic droit : se déplacer (maintenu : suivre le curseur) ou attaquer l'ennemi visé.
##  - Clic gauche sur un ennemi : l'attaquer.
##  - Touche de sort : affiche l'indicateur de visée ; clic gauche (ou la même touche) pour lancer,
##    clic droit ou Échap pour annuler.
##  - Touches 1 à 6 : actif de l'objet de l'emplacement correspondant, lancé aussitôt vers le curseur.
##  - Ctrl + touche de sort : apprend un rang du sort (point de compétence) ; Ctrl + T : bonus d'attributs.
## Les touches de sorts sont liées à la *position* QWER : sur un clavier AZERTY ce sont A Z E R.

## Touches physiques d'apprentissage (avec Ctrl) : Q W E R pour les sorts, T pour les attributs.
const LEARN_KEYS: Array[Key] = [KEY_Q, KEY_W, KEY_E, KEY_R, KEY_T]

var hero: Hero
var rig: CameraRig
var hovered: Unit = null
var aiming := -1 ## sort en cours de visée (-1 : aucun)
var indicator: AimIndicator
var _rmb_held := false
var _rmb_timer := 0.0


func _ready() -> void:
	add_to_group("player_controller")
	Net.command_result.connect(_on_command_result)
	indicator = AimIndicator.new()
	indicator.name = "AimIndicator"
	FogOfWar.always_show(indicator)
	Game.fx_root.add_child(indicator)


func _process(delta: float) -> void:
	if hero == null:
		return
	var mouse := Game.mouse_position()
	hovered = pick_unit(mouse)
	Cursors.set_mode("attack" if hovered != null and hero.is_valid_target(hovered) else "normal")
	_update_aim(mouse)
	# Clic droit maintenu : le héros suit le curseur.
	if _rmb_held:
		if hero.dead or Game.ended or not _mouse_button_really_down():
			_rmb_held = false
			InputTrace.log("suivi du clic droit arrêté sans relâchement vu (moteur %d, système %d)" % [
				Input.get_mouse_button_mask(), DisplayServer.mouse_get_button_state()])
		else:
			_rmb_timer -= delta
			if _rmb_timer <= 0.0:
				_rmb_timer = 0.15
				var g = Game.screen_to_ground(mouse)
				if g != null and hero.target == null:
					_send(HeroCommands.move(g), "suivi")


## Vrai si un bouton de la souris est réellement enfoncé. L'état suivi par Input reste « enfoncé »
## quand le relâchement n'arrive jamais au jeu (bouton lâché sur le Dock ou la barre des menus de
## macOS, sur une notification, pendant une perte de focus) : le héros suivrait alors le curseur
## sans fin. On interroge donc aussi le système. N'importe quel bouton compte : sous macOS,
## Ctrl + clic gauche vaut un clic droit.
func _mouse_button_really_down() -> bool:
	if not Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
		return false
	if Game.autotest or DisplayServer.get_name() == "headless":
		return true # entrées simulées : le système ne voit aucun bouton
	return DisplayServer.window_is_focused() and DisplayServer.mouse_get_button_state() != 0


func _notification(what: int) -> void:
	# Perte de focus (Cmd+Tab, Mission Control) : on cesse de suivre le curseur.
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		_rmb_held = false


func _input(event: InputEvent) -> void:
	# Relâchement vu ici plutôt que dans _unhandled_input : l'interface ne peut pas l'absorber.
	if event is InputEventMouseButton and not event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
		_rmb_held = false


func _unhandled_input(event: InputEvent) -> void:
	if hero == null or Game.ended:
		return
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_LEFT and (event.meta_pressed or event.alt_pressed):
			# Cmd (ou Alt) + clic gauche : signal à l'équipe, à l'endroit visé.
			# Sur une unité, un héros ou un bâtiment, le signal s'y accroche (attaquez / protégez).
			var marked := pick_unit(event.position)
			var g = Game.screen_to_ground(event.position)
			if marked != null:
				_send(HeroCommands.ping(marked.global_position, marked))
			elif g != null:
				_send(HeroCommands.ping(g))
			get_viewport().set_input_as_handled()
		elif event.button_index == MOUSE_BUTTON_LEFT:
			_left_click(event.position)
			get_viewport().set_input_as_handled()
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			cancel_aim()
			_right_click(event.position)
		return
	# Ctrl + touche : apprentissage (à tester avant les sorts, que Ctrl n'empêche pas de déclencher).
	var key := event as InputEventKey
	if key != null and key.pressed and key.ctrl_pressed:
		var slot := LEARN_KEYS.find(key.physical_keycode)
		if slot >= 0:
			if not key.echo:
				_send(HeroCommands.learn(slot))
			get_viewport().set_input_as_handled()
			return
	for i in 4:
		if event.is_action_pressed("ability_%d" % (i + 1)):
			if aiming == i:
				_confirm_cast()
			elif hero.can_cast(i):
				if String(hero.abilities[i].get("aim", "")) == "self":
					cancel_aim()
					_send(HeroCommands.cast(i, hero.global_position + hero.body.global_transform.basis.z))
				else:
					_start_aim(i)
			return
	for k in Hero.MAX_ITEMS:
		if event.is_action_pressed("item_%d" % (k + 1)):
			_use_item(k)
			return
	if event.is_action_pressed("ui_cancel") and aiming >= 0:
		cancel_aim()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("stop"):
		cancel_aim()
		_send(HeroCommands.stop())
	elif event.is_action_pressed("attack_move"):
		var g = Game.screen_to_ground(Game.mouse_position())
		if g != null:
			_send(HeroCommands.attack_move(g))
			Effects.click_marker(g, Color(1, 0.3, 0.2))
	elif event.is_action_pressed("recall"):
		cancel_aim()
		# Mort, la touche de rappel sert au rachat (réapparition immédiate contre de l'or).
		_send(HeroCommands.buyback() if hero.dead else HeroCommands.recall())
	elif event.is_action_pressed("camera_lock"):
		CameraRig.set_locked(not CameraRig.locked)
		Game.announcement.emit("Caméra verrouillée sur le héros" if CameraRig.locked else "Caméra libre", UiStyle.CREAM)


# --- Visée des sorts -------------------------------------------------------

func _start_aim(i: int) -> void:
	aiming = i
	var a := hero.abilities[i]
	indicator.set_tint(hero.color)
	indicator.show_for(a)


func cancel_aim() -> void:
	aiming = -1
	indicator.hide_all()


func _confirm_cast() -> void:
	var g = Game.screen_to_ground(Game.mouse_position())
	if g != null and aiming >= 0:
		_send(HeroCommands.cast(aiming, g))
	cancel_aim()


func _update_aim(mouse: Vector2) -> void:
	if aiming < 0:
		return
	if hero.dead or not hero.can_cast(aiming):
		cancel_aim()
		return
	var g = Game.screen_to_ground(mouse)
	if g != null:
		indicator.update(hero.global_position, g)


# --- Objets ----------------------------------------------------------------

## Déclenche l'actif de l'objet de l'emplacement `slot`, aussitôt : ceux qui se visent partent
## vers le curseur (l'Entrave prend le héros ennemi le plus proche du curseur).
func _use_item(slot: int) -> void:
	if slot >= hero.items.size() or not hero.items[slot].has("active"):
		return
	var g = Game.screen_to_ground(Game.mouse_position())
	var point: Vector3 = g if g != null else hero.global_position
	_send(HeroCommands.use_item(slot, point))


## Envoie un ordre pour le héros du joueur (appliqué aussitôt hors ligne, transmis à l'hôte en réseau).
func _send(cmd: Dictionary, source := "") -> void:
	var t := String(cmd.get("t", ""))
	if t in ["move", "attack", "attack_move", "stop", "cast", "use_item", "recall"]:
		var line := "ordre %s %s | source %s | curseur %s" % [t, InputTrace.v(cmd.get("pos", cmd.get("point", cmd.get("unit_id", "")))),
			source if source != "" else "touche/clic", InputTrace.v(Game.mouse_position())]
		if source == "suivi":
			InputTrace.log_every("suivi", 1000, line)
		else:
			InputTrace.log(line)
	Net.send_command(hero, cmd)


## Retour d'un ordre : objet utilisé (on quitte la visée) ou message pour le joueur.
func _on_command_result(cmd: Dictionary, result: Dictionary) -> void:
	var t := String(cmd.get("t", ""))
	if t == "use_item" and bool(result.get("ok", false)):
		cancel_aim()
	elif t in ["use_item", "attack"] and String(result.get("msg", "")) != "":
		Game.announcement.emit(String(result.msg), result.get("color", HeroCommands.MSG_COLOR))


# --- Clics -----------------------------------------------------------------

func _left_click(screen_pos: Vector2) -> void:
	if aiming >= 0:
		_confirm_cast()
		return
	var u := pick_unit(screen_pos)
	if u != null and hero.is_valid_target(u):
		_send(HeroCommands.attack(u))
		Effects.click_marker(u.global_position, Color(1, 0.3, 0.2))
	elif u != null and u.invulnerable and u.team != hero.team:
		_send(HeroCommands.attack(u)) # refusé : l'hôte répond par le message d'invulnérabilité


func _right_click(screen_pos: Vector2) -> void:
	var u := pick_unit(screen_pos)
	if u != null and hero.is_valid_target(u):
		_send(HeroCommands.attack(u))
		Effects.click_marker(u.global_position, Color(1, 0.3, 0.2))
		return
	var g = Game.screen_to_ground(screen_pos)
	if g != null:
		_send(HeroCommands.move(g))
		Effects.click_marker(g, Color(0.4, 1.0, 0.5))
		_rmb_held = true
		_rmb_timer = 0.15


## Unité sous le curseur : on teste toute la silhouette (du pied au sommet, sur sa largeur à
## l'écran), ce qui permet de cliquer n'importe où sur une tour ou un donjon.
var _box_cache := {} ## Unit -> AABB monde du modèle (bâtiments immobiles)


## Emprise 3D (monde) du modèle d'un bâtiment, rétrécie un peu pour coller à la silhouette.
func _structure_box(u: Unit) -> AABB:
	if _box_cache.has(u):
		return _box_cache[u]
	var box := AABB(u.global_position - Vector3(u.radius, 0, u.radius), Vector3(u.radius * 2.0, u.height, u.radius * 2.0))
	var first := true
	for n in u.body.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null or not mi.is_visible_in_tree():
			continue
		var b := mi.global_transform * mi.mesh.get_aabb()
		box = b if first else box.merge(b)
		first = false
	box = box.grow(-0.08 * minf(box.size.x, box.size.z))
	_box_cache[u] = box
	return box


## Rectangle écran englobant une boîte 3D. Vide si un coin de la boîte est derrière la caméra :
## sa projection est alors renvoyée à l'envers, très loin, et le rectangle couvrait une grande
## partie de l'écran (un clic droit sur le sol devenait « attaquer la tour » située hors champ).
func _screen_rect(cam: Camera3D, box: AABB) -> Rect2:
	var r := Rect2()
	for i in 8:
		if cam.is_position_behind(box.get_endpoint(i)):
			return Rect2()
	for i in 8:
		var p := cam.unproject_position(box.get_endpoint(i))
		r = Rect2(p, Vector2.ZERO) if i == 0 else r.expand(p)
	return r


func pick_unit(screen_pos: Vector2) -> Unit:
	var cam := Game.camera
	if cam == null:
		return null
	var right := cam.global_transform.basis.x
	var best: Unit = null
	var best_score := INF
	for u in Game.units:
		if u.dead or u == hero or u.fog_hidden:
			continue
		if not u.targetable and not (u is Ward and u.team != hero.team):
			continue # balise adverse révélée : on peut la viser
		var base := u.global_position
		var top := base + Vector3(0, u.height, 0)
		if cam.is_position_behind(base) or cam.is_position_behind(top):
			continue
		var structure := u.kind == Unit.Kind.TOWER or u.kind == Unit.Kind.NEXUS
		# Bâtiments : tout le modèle visible est survolable (le donjon est bien plus large
		# que son axe), d'après le rectangle écran de son emprise 3D.
		if structure and _screen_rect(cam, _structure_box(u)).has_point(screen_pos):
			var score_in := 1.0 + screen_pos.distance_to(cam.unproject_position(base)) / 1000.0
			if score_in < best_score:
				best_score = score_in
				best = u
			continue
		var a := cam.unproject_position(base)
		var b := cam.unproject_position(top)
		var half_w := u.radius * (1.4 if structure else 1.8)
		var px := cam.unproject_position(base + right * half_w).distance_to(a)
		var tolerance := maxf(px, 16.0 if structure else 30.0)
		var d := screen_pos.distance_to(Geometry2D.get_closest_point_to_segment(screen_pos, a, b))
		if d > tolerance:
			continue
		# Priorité aux petites unités devant les bâtiments (score relatif à la tolérance).
		var score := d / tolerance + (0.5 if structure else 0.0)
		if score < best_score:
			best_score = score
			best = u
	return best
