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
const SHADOW_LABELS := ["Basses", "Moyennes", "Hautes"]
const SHADOW_SIZES := [2048, 4096, 8192]
const SHADOW_FILTER := [1, 2, 3] ## qualité de l'adoucissement des ombres

static var fps := 1
static var vsync := true
static var msaa := 2
static var shadows := 1
static var _loaded := false


static func load_settings() -> void:
	_loaded = true
	var cfg := ConfigFile.new()
	if cfg.load(Net.SETTINGS_PATH) != OK:
		return
	fps = clampi(int(cfg.get_value(SECTION, "fps", fps)), 0, FPS_VALUES.size() - 1)
	vsync = bool(cfg.get_value(SECTION, "vsync", vsync))
	msaa = clampi(int(cfg.get_value(SECTION, "msaa", msaa)), 0, MSAA_VALUES.size() - 1)
	shadows = clampi(int(cfg.get_value(SECTION, "shadows", shadows)), 0, SHADOW_SIZES.size() - 1)


static func save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.load(Net.SETTINGS_PATH) # garde le reste du fichier (nom du joueur, jetons)
	cfg.set_value(SECTION, "fps", fps)
	cfg.set_value(SECTION, "vsync", vsync)
	cfg.set_value(SECTION, "msaa", msaa)
	cfg.set_value(SECTION, "shadows", shadows)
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
	RenderingServer.directional_shadow_atlas_set_size(SHADOW_SIZES[shadows], true)
	RenderingServer.directional_soft_shadow_filter_set_quality(SHADOW_FILTER[shadows])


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
	save_settings()
	apply(vp)
