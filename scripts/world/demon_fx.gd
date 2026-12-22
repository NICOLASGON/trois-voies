class_name DemonFx
extends Node3D
## Effets de sort du Démon de feu : scènes animées sorties de Blender (assets/characters/demon/fx,
## sources dans tools/demon), jouées telles quelles : des flammes en volume, sans particules.
## Chaque effet enchaîne ses animations (début, boucle, fin) puis se retire de lui-même.
## Purement visuel. Appelé par SpellFx (ignite, fire_breath, eruption, fire_blast), qui le diffuse
## aux clients, et par Projectile (apparence « hellfire »).

const FIREBALL := preload("res://assets/characters/demon/fx/fireball.glb")
const IGNITE := preload("res://assets/characters/demon/fx/ignite.glb")
const BREATH := preload("res://assets/characters/demon/fx/breath.glb")
const ERUPTION := preload("res://assets/characters/demon/fx/eruption.glb")

const HERO := preload("res://assets/characters/demon/Demon.glb")

const FIRE := Color(1.0, 0.42, 0.1)
## Éclat des matières lumineuses en jeu, par nom de matière : les valeurs sorties de Blender, réglées
## pour ses rendus, blanchissent sous le rendu filmique du jeu.
const GLOW := {"FlammeHeros": 0.75, "Flamme": 1.15, "Lave": 1.4, "CoeurDeFeu": 2.0}
const ERUPTION_ALPHA := 0.6 ## opacité des flammes de l'Éruption : on doit voir les unités prises dedans
const IGNITE_BODY := 1.4    ## hauteur du corps (m) que le brasier modelé enveloppe
const IGNITE_RISE := 0.63   ## durée de l'animation de départ du brasier (s)
const BREATH_RISE := 0.38   ## durée de l'animation de départ du souffle (s)
const BREATH_REACH := 2.9   ## longueur du cône modelé (m)
const ERUPTION_SIZE := 1.5  ## rayon de l'éruption modelée (m)
const BLAST_SIZE := 1.4     ## rayon de l'explosion modelée (m)
const BLEND := 0.08

var _player: AnimationPlayer
var _steps: Array = []    ## [animation, durée (s ; 0 : la sienne), en boucle] restant à jouer
var _left := 0.0
var _carrier: Unit = null ## unité porteuse : si elle meurt (ou est étourdie, pour le souffle), l'effet passe à sa fin
var _stun_ends := false
var _sink := 0.0          ## à la fin, l'effet s'enfonce dans le sol pendant ce délai (s)
var _light: OmniLight3D = null

static var _tuned := false


## Règle une fois pour toutes l'éclat des matières du démon et de ses sorts (voir GLOW). Les scènes
## restent chargées (constantes de ce script) : le réglage vaut pour toutes leurs instances.
static func tune() -> void:
	if _tuned:
		return
	_tuned = true
	for scene: PackedScene in [HERO, FIREBALL, IGNITE, BREATH, ERUPTION]:
		var inst := scene.instantiate()
		for mi in inst.find_children("*", "MeshInstance3D", true, false):
			var mesh := (mi as MeshInstance3D).mesh
			for s in mesh.get_surface_count():
				var m := mesh.surface_get_material(s) as BaseMaterial3D
				if m != null and GLOW.has(m.resource_name):
					m.emission_energy_multiplier = float(GLOW[m.resource_name])
				if m != null and scene == ERUPTION and m.resource_name == "Flamme":
					m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
					m.albedo_color.a = ERUPTION_ALPHA
		inst.free()


static func _make(scene: PackedScene, steps: Array) -> DemonFx:
	tune()
	var fx := DemonFx.new()
	var inst := scene.instantiate() as Node3D
	fx.add_child(inst)
	fx._player = inst.find_child("AnimationPlayer", true, false) as AnimationPlayer
	for mi in inst.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	fx._steps = steps
	return fx


func _add_light(light_range: float, energy: float, height: float) -> void:
	_light = TeleportFx.light(FIRE, light_range, energy)
	_light.position = Vector3(0, height, 0)
	add_child(_light)


func _ready() -> void:
	_next()


func _process(delta: float) -> void:
	if _carrier != null and _steps.size() > 0:
		if not is_instance_valid(_carrier) or _carrier.dead or (_stun_ends and _carrier.stun_time > 0.0):
			_steps = [_steps.back()]
			_carrier = null
			_next()
			return
	_left -= delta
	if _left <= 0.0:
		_next()


## Passe à l'animation suivante ; après la dernière, l'effet se retire.
func _next() -> void:
	if _steps.is_empty():
		set_process(false)
		if _sink > 0.0:
			var tw := create_tween()
			tw.tween_property(self, "position:y", position.y - 3.0 * scale.y, _sink).set_ease(Tween.EASE_IN)
			tw.tween_callback(queue_free)
		else:
			queue_free()
		return
	var step: Array = _steps.pop_front()
	var anim_name := String(step[0])
	if _player == null or not _player.has_animation(anim_name):
		_left = 0.0
		return
	var a := _player.get_animation(anim_name)
	a.loop_mode = Animation.LOOP_LINEAR if step[2] else Animation.LOOP_NONE
	_player.play(anim_name, BLEND)
	_player.advance(0.0) # pose appliquée tout de suite : jamais une image au repos (flammes à pleine taille)
	_left = float(step[1]) if float(step[1]) > 0.0 else a.length
	if _steps.is_empty() and _light != null:
		_light.create_tween().tween_property(_light, "light_energy", 0.0, _left)


## Embrasement : l'unité `u` prend feu et se consume pendant `duration` secondes. Relancé sur une
## unité qui brûle déjà, il remplace l'ancien brasier.
static func ignite(u: Unit, duration: float) -> void:
	if not is_instance_valid(u) or u.body == null:
		return
	var old := u.body.get_node_or_null("DemonIgnite")
	if old != null:
		old.name = "DemonIgniteOld"
		old.queue_free()
	var fx := _make(IGNITE, [["Embrasement_Debut", 0.0, false], ["Embrasement_Brule", maxf(duration - IGNITE_RISE, 0.1), true],
		["Embrasement_Fin", 0.0, false]])
	fx.name = "DemonIgnite"
	fx._carrier = u
	fx.scale = Vector3.ONE * u.height / (IGNITE_BODY * maxf(u.visual_scale, 0.01))
	fx._add_light(5.0, 2.2, 1.0)
	u.body.add_child(fx)


## Souffle infernal : cône de flammes craché par `u` sur `reach` mètres pendant `duration` secondes.
## Il part de la gueule du modèle quand elle existe (point d'accroche « Sort_Bouche »), sinon du buste,
## à plat et dans l'axe du corps : le sort touche un cône au sol, quelle que soit l'inclinaison de la tête.
static func breath(u: Unit, reach: float, duration: float) -> void:
	if not is_instance_valid(u) or u.body == null:
		return
	var fx := _make(BREATH, [["Souffle_Debut", 0.0, false], ["Souffle_Boucle", maxf(duration - BREATH_RISE, 0.1), true],
		["Souffle_Fin", 0.0, false]])
	fx._carrier = u
	fx._stun_ends = true
	var vs := maxf(u.visual_scale, 0.01)
	var at := Vector3(0, u.height * 0.72 / vs, 0.45)
	var mouth: Node3D = u.model.get_slot("Sort_Bouche") if u.model != null else null
	if mouth != null:
		at = u.body.to_local(mouth.global_position)
	fx.position = Vector3(0, at.y, at.z)
	# La gueule est haute : le cône plonge vers le torse d'une cible placée aux trois quarts de la portée.
	var drop := maxf(at.y * vs - 1.2, 0.0)
	var tilt := atan2(drop, reach * 0.75)
	fx.rotation.x = tilt
	fx.scale = Vector3.ONE * reach / (BREATH_REACH * vs * cos(tilt))
	fx._add_light(reach * 1.2, 3.0, 0.0)
	fx._light.position = Vector3(0, 0, BREATH_REACH * 0.5)
	u.body.add_child(fx)


## Éruption : le sol s'ouvre en `pos`, une colonne de lave jaillit sur un disque de rayon `radius`,
## puis les pics de roche qu'elle laisse s'enfoncent.
static func eruption(pos: Vector3, radius: float) -> void:
	var holder := Effects._holder(Vector3(pos.x, 0.0, pos.z), 3.0)
	var fx := _make(ERUPTION, [["Eruption", 0.0, false]])
	fx.scale = Vector3.ONE * radius / ERUPTION_SIZE
	fx._sink = 0.45
	holder.add_child(fx)
	var l := TeleportFx.light(FIRE, radius * 4.0, 0.0)
	l.position = Vector3(0, 2.0, 0)
	holder.add_child(l)
	var tw := l.create_tween()
	tw.tween_interval(0.3)
	tw.tween_property(l, "light_energy", 6.0, 0.12)
	tw.tween_property(l, "light_energy", 0.0, 1.2)


## Explosion d'une boule de feu en `pos`, sur un rayon `radius`.
static func blast(pos: Vector3, radius: float) -> void:
	var holder := Effects._holder(pos, 1.2)
	var fx := _make(FIREBALL, [["BouleDeFeu_Impact", 0.0, false]])
	fx.scale = Vector3.ONE * radius / BLAST_SIZE
	holder.add_child(fx)
	var l := TeleportFx.light(FIRE, radius * 3.5, 5.0)
	l.position = Vector3.ZERO
	holder.add_child(l)
	l.create_tween().tween_property(l, "light_energy", 0.0, 0.6)


## Boule de feu en vol, à fixer à un projectile (elle avance vers +Z).
static func fireball(size: float) -> DemonFx:
	var fx := _make(FIREBALL, [["BouleDeFeu_Vol", 3600.0, true]])
	fx.scale = Vector3.ONE * size
	fx._add_light(6.0, 3.0, 0.0)
	return fx


## Souffle du Dragon : le même cône de flammes, libre de tout porteur ; l'appelant l'oriente (vers +Z)
## et le met à l'échelle (BREATH_REACH : longueur à l'échelle 1) à chaque image.
static func free_breath(duration: float) -> DemonFx:
	return _make(BREATH, [["Souffle_Debut", 0.12, false], ["Souffle_Boucle", maxf(duration - 0.12, 0.1), true],
		["Souffle_Fin", 0.0, false]])


## Brasier posé au sol pendant `duration` secondes, haut de `size` m environ (sol en feu du Dragon).
static func ground_fire(size: float, duration: float) -> DemonFx:
	var fx := _make(IGNITE, [["Embrasement_Debut", 0.3, false], ["Embrasement_Brule", maxf(duration - 0.3, 0.1), true],
		["Embrasement_Fin", 0.0, false]])
	fx.scale = Vector3.ONE * size / IGNITE_BODY
	return fx
