class_name FxDemo
extends Node
## Démo des effets de sort (--fx-demo) : les héros du jeu alignés le long de la rivière, par groupes
## de cinq, chacun face à une cible. Chaque groupe lance tour à tour Q, W, E puis R ; la caméra passe
## d'un groupe au suivant, et la boucle recommence. Aucune vague, aucun bot : rien que les sorts.

const GROUP := 5
const SPACING := 5.5      ## entre deux héros d'un groupe (m)
const GROUP_STEP := 30.0  ## entre deux groupes, le long de la rivière (m)
const ALONG := Vector3(0.7071, 0, 0.7071)   ## sens de la rivière
const ACROSS := Vector3(0.7071, 0, -0.7071) ## d'une rive à l'autre
const KEYS := ["A", "Z", "E", "R"]

var main: Node = null
var only := PackedStringArray() ## --fx-demo=id,id : seulement ces héros, vus de près, une capture par sort
var keys := "" ## --fx-demo-keys=AR : seulement ces sorts (touches A Z E R)
var _aim: AimIndicator
var shots_dir := "" ## --fx-demo-shots=dossier : capture chaque sort (deux instants), puis quitte après un tour
var heroes: Array[Hero] = []
var dummies: Array[Hero] = []
var homes: Array[Vector3] = []
var dummy_homes: Array[Vector3] = []
var _label: Label


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--fx-demo-keys="):
			keys = a.get_slice("=", 1)
	# La partie normale s'efface : plus de camps ni de bots, le héros du joueur attend à sa base.
	for camp in JungleCamp.all.duplicate():
		camp.queue_free()
	for n in main.entities.get_children():
		if n is Hero and n.has_node("Bot"):
			n.get_node("Bot").queue_free()
	if main.hud != null:
		main.hud.visible = false
	var ids: Array[String] = []
	for info in Game.HEROES:
		if only.is_empty() or only.has(String(info.id)):
			ids.append(String(info.id))
	_aim = AimIndicator.new()
	add_child(_aim)
	var groups := ceili(ids.size() / float(GROUP))
	for k in ids.size():
		var g := k / GROUP
		var along := (g - (groups - 1) * 0.5) * GROUP_STEP + (k % GROUP - (GROUP - 1) * 0.5) * SPACING
		var h := _spawn(ids[k], Game.BLUE)
		var gap := 2.6 if not h.ranged and not h is Clanker and not h is Golem and not h is Demon else (7.0 if not only.is_empty() else 4.5)
		var home := ALONG * along - ACROSS * gap * 0.5
		var target := ALONG * along + ACROSS * gap * 0.5
		h.global_position = home
		var d := _spawn("soldier", Game.RED)
		d.display_name = "Cible"
		d.color = Color(0.9, 0.35, 0.3)
		d.global_position = target
		heroes.append(h)
		dummies.append(d)
		homes.append(home)
		dummy_homes.append(target)
	var layer := CanvasLayer.new()
	add_child(layer)
	_label = Label.new()
	_label.theme = UiStyle.theme()
	_label.label_settings = UiStyle.label_settings(20, UiStyle.GOLD, 5, UiStyle.title())
	_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_label.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.position.y = 28
	layer.add_child(_label)
	# Captures de près : au ralenti, pour saisir les projectiles en vol.
	if shots_dir != "" and not only.is_empty():
		Engine.time_scale = 0.2
	main.camera_rig.follow = null
	CameraRig.locked = false
	main.camera_rig.distance = 30.0 if only.is_empty() else 21.0
	_run()


func _spawn(id: String, team: int) -> Hero:
	var h := Game.create_hero(id)
	h.team = team
	h.lane = "mid"
	h.set_controller(0)
	main.entities.add_child(h)
	while h.level < 16:
		h.add_xp(h.xp_to_next())
	h.bot_learn()
	return h


func _physics_process(_delta: float) -> void:
	# Personne ne meurt, personne ne manque de mana.
	for u in heroes + dummies:
		if is_instance_valid(u) and not u.dead:
			u.hp = u.max_hp
			u.mana = u.max_mana


func _run() -> void:
	await get_tree().create_timer(1.0, false).timeout
	var groups := ceili(heroes.size() / float(GROUP))
	while true:
		for g in groups:
			var first := g * GROUP
			var last := mini(first + GROUP, heroes.size())
			var centre := (homes[first] + dummy_homes[last - 1]) * 0.5
			main.camera_rig.focus(centre + Vector3(0, 0, 1.5))
			for k in 4:
				if keys != "" and not keys.contains(KEYS[k]):
					continue
				_reset(first, last)
				var names: Array[String] = []
				for i in range(first, last):
					names.append(String(heroes[i].abilities[k].name))
				_label.text = "Sort %s   ·   %s" % [KEYS[k], "  ·  ".join(names)]
				await get_tree().create_timer(0.6, false).timeout
				for i in range(first, last):
					# L'indicateur de visée du sort, comme le voit le joueur, puis le lancer.
					var spell: Dictionary = heroes[i].abilities[k]
					if String(spell.get("aim", "area")) != "self":
						_aim.set_tint(heroes[i].color)
						_aim.show_for(spell)
						_aim.update(heroes[i].global_position, dummies[i].global_position)
						await get_tree().create_timer(0.9 if only.is_empty() else 1.2, false).timeout
						_solo_shot(heroes[i], k, "visee")
						_aim.hide_all()
					_cast(heroes[i], k, dummies[i])
					if not only.is_empty():
						await get_tree().create_timer(0.08, false).timeout
						_solo_shot(heroes[i], k, "tir1")
						await get_tree().create_timer(0.1 if k < 3 else 0.565, false).timeout
						_solo_shot(heroes[i], k, "tir2")
						await get_tree().create_timer(1.4, false).timeout
						_solo_shot(heroes[i], k, "tir3")
						if k == 3: # fin d'un ultime qui dure (surtension du Clanker)
							await get_tree().create_timer(0.55, false).timeout
							_solo_shot(heroes[i], k, "tir4")
					await get_tree().create_timer(0.45, false).timeout
				await get_tree().create_timer(0.12, false).timeout
				_shot(g, k, "a")
				await get_tree().create_timer(0.6, false).timeout
				_shot(g, k, "b")
				await get_tree().create_timer(3.5 if k == 3 else 1.9, false).timeout
		if shots_dir != "":
			get_tree().quit()
			return


func _solo_shot(h: Hero, k: int, tag: String) -> void:
	if shots_dir == "" or only.is_empty():
		return
	get_viewport().get_texture().get_image().save_png("%s/%s_%s_%s.png" % [shots_dir, h.hero_id, KEYS[k], tag])


func _shot(g: int, k: int, tag: String) -> void:
	if shots_dir == "" or not only.is_empty():
		return
	var img := get_viewport().get_texture().get_image()
	img.save_png("%s/g%d_%s_%s.png" % [shots_dir, g + 1, KEYS[k], tag])


func _reset(first: int, last: int) -> void:
	for i in range(first, last):
		for pair in [[heroes[i], homes[i], dummy_homes[i]], [dummies[i], dummy_homes[i], homes[i]]]:
			var u: Hero = pair[0]
			u.target = null
			u.stop_moving()
			u.stun_time = 0.0
			u.root_time = 0.0
			u.slow_time = 0.0
			u.global_position = pair[1]
			u.face(pair[2])


func _cast(h: Hero, k: int, dummy: Hero) -> void:
	h.abilities[k].cd = 0.0
	h.busy_time = 0.0
	h.stun_time = 0.0
	h.target = null
	if h.abilities[k].get("passive", false):
		h.demo_passive(dummy)
		return
	h.cast(k, dummy.global_position)
