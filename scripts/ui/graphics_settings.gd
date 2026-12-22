class_name GraphicsSettings
extends RefCounted
## Réglages graphiques du joueur (page Paramètres du menu principal), mémorisés dans
## user://settings.cfg (section « graphics ») et appliqués au lancement et à chaque changement.
## Chaque réglage est un indice dans sa liste d'options ; les valeurs par défaut visent un bon
## rendu sans faire tourner la machine à plein (60 images par seconde, ombres moyennes).

const SECTION := "graphics"

const FPS_LABELS := ["30", "60", "120", "Illimité"]
const FPS_VALUES := [30, 60, 120, 0]
const MSAA_LABELS := ["Aucun", "2x", "4x", "8x"]
const MSAA_VALUES := [Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X, Viewport.MSAA_8X]
const SHADOW_LABELS := ["Aucune", "Basses", "Moyennes", "Hautes"]
const SHADOW_SIZES := [2048, 2048, 4096, 8192]
const SHADOW_FILTER := [0, 1, 2, 3] ## qualité de l'adoucissement des ombres
## Résolution du rendu 3D, en part de celle de la fenêtre (l'interface reste nette).
const SCALE_LABELS := ["50 %", "67 %", "75 %", "100 %"]
const SCALE_VALUES := [0.5, 0.67, 0.75, 1.0]

## Préréglages. Ils ne touchent ni à la cadence ni à la synchronisation verticale, qui dépendent
## de l'écran et du goût du joueur plus que de la puissance de la machine.
const PRESET_LABELS := ["PC ancien", "Par défaut"]
const PRESETS := [
	{"scale": 0, "msaa": 0, "shadows": 0, "effects": false},
	{"scale": 3, "msaa": 2, "shadows": 2, "effects": true},
]

## Groupes des nœuds à régler dans les scènes 3D (partie et fond du menu), voir `adopt`.
const ENV_GROUP := &"gfx_environment"
const SUN_GROUP := &"gfx_sun"

static var fps := 1
static var vsync := true
static var msaa := 2
static var shadows := 2
static var scale := 3
static var effects := true ## occlusion ambiante et halo lumineux
static var _loaded := false


static func load_settings() -> void:
	_loaded = true
	var cfg := ConfigFile.new()
	if cfg.load(Net.SETTINGS_PATH) != OK:
		return
	fps = clampi(int(cfg.get_value(SECTION, "fps", fps)), 0, FPS_VALUES.size() - 1)
	vsync = bool(cfg.get_value(SECTION, "vsync", vsync))
	msaa = clampi(int(cfg.get_value(SECTION, "msaa", msaa)), 0, MSAA_VALUES.size() - 1)
	# Dans le fichier, 0 veut dire « Basses » (avant l'ajout de « Aucune », noté -1).
	shadows = clampi(int(cfg.get_value(SECTION, "shadows", shadows - 1)) + 1, 0, SHADOW_SIZES.size() - 1)
	scale = clampi(int(cfg.get_value(SECTION, "scale", scale)), 0, SCALE_VALUES.size() - 1)
	effects = bool(cfg.get_value(SECTION, "effects", effects))


static func save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.load(Net.SETTINGS_PATH) # garde le reste du fichier (nom du joueur, jetons)
	cfg.set_value(SECTION, "fps", fps)
	cfg.set_value(SECTION, "vsync", vsync)
	cfg.set_value(SECTION, "msaa", msaa)
	cfg.set_value(SECTION, "shadows", shadows - 1) # voir load_settings
	cfg.set_value(SECTION, "scale", scale)
	cfg.set_value(SECTION, "effects", effects)
	cfg.save(Net.SETTINGS_PATH)


## Applique les réglages au moteur et à la fenêtre `vp`. Sans effet sur le serveur sans écran
## et la partie accélérée (--autotest), dont la cadence ne doit pas être bridée.
static func apply(vp: Viewport) -> void:
	if not _loaded:
		load_settings()
	if DisplayServer.get_name() == "headless" or Game.autotest:
		return
	Engine.max_fps = FPS_VALUES[fps]
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if vsync else DisplayServer.VSYNC_DISABLED)
	vp.msaa_3d = MSAA_VALUES[msaa]
	vp.scaling_3d_scale = SCALE_VALUES[scale]
	RenderingServer.directional_shadow_atlas_set_size(SHADOW_SIZES[shadows], true)
	RenderingServer.directional_soft_shadow_filter_set_quality(SHADOW_FILTER[shadows])
	for we in vp.get_tree().get_nodes_in_group(ENV_GROUP):
		_apply_environment(we)
	for sun in vp.get_tree().get_nodes_in_group(SUN_GROUP):
		_apply_sun(sun)


## Confie l'ambiance et le soleil d'une scène 3D aux réglages : appliqués tout de suite, puis à
## chaque changement.
static func adopt(we: WorldEnvironment, sun: DirectionalLight3D) -> void:
	if not _loaded:
		load_settings()
	we.add_to_group(ENV_GROUP)
	sun.add_to_group(SUN_GROUP)
	_apply_environment(we)
	_apply_sun(sun)


static func _apply_environment(we: WorldEnvironment) -> void:
	we.environment.ssao_enabled = effects
	we.environment.glow_enabled = effects


static func _apply_sun(sun: DirectionalLight3D) -> void:
	sun.shadow_enabled = shadows > 0


## Indice du préréglage en vigueur, -1 si les réglages ne correspondent à aucun.
static func preset() -> int:
	return PRESETS.find({"scale": scale, "msaa": msaa, "shadows": shadows, "effects": effects})


static func use_preset(index: int, vp: Viewport) -> void:
	var p: Dictionary = PRESETS[index]
	scale = p.scale
	msaa = p.msaa
	shadows = p.shadows
	effects = p.effects
	save_settings()
	apply(vp)


## Change un réglage, l'enregistre et l'applique aussitôt.
static func change(key: String, value: Variant, vp: Viewport) -> void:
	match key:
		"fps":
			fps = int(value)
		"vsync":
			vsync = bool(value)
		"msaa":
			msaa = int(value)
		"shadows":
			shadows = int(value)
		"scale":
			scale = int(value)
		"effects":
			effects = bool(value)
	save_settings()
	apply(vp)
