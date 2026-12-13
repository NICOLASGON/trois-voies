extends Node
## Singleton « Music » : musique de fond, choisie d'après l'état du jeu et fondue d'une piste
## à l'autre. Il survit au rechargement de la scène (menu, salon, partie) et tourne même quand
## l'arbre est en pause (menu de pause, écran de fin).
##
## Ambiances : « menu » (menu, salon, choix du héros, chargement), « lane » (partie au calme),
## « base » (dans l'enceinte de sa base), « battle » (héros adverse en vue et à portée),
## « boss » (combat contre un monstre épique), « victory » et « defeat » (fin de partie).
## Pistes : assets/music/ (toutes en CC0, voir assets/music/CREDITS.md).
## Volume : réglage « Musique » des Paramètres, mémorisé dans user://settings.cfg (section « audio »).

const DIR := "res://assets/music/"
## Fichiers de chaque ambiance ; quand il y en a plusieurs, ils alternent à chaque retour.
const TRACKS := {
	"menu": ["menu", "menu_alt"],
	"lane": ["lane"],
	"base": ["base"],
	"battle": ["battle", "pursuit"],
	"boss": ["boss"],
	"victory": ["victory"],
	"defeat": ["defeat"],
}
const ONE_SHOT := ["victory", "defeat"] ## jouées une fois, sans boucle
const BUS := "Music"
const SECTION := "audio"
const VOLUME_LABELS := ["Coupée", "Basse", "Moyenne", "Forte"]
const VOLUME_DB := [-80.0, -20.0, -12.0, -6.0]

## Blancs des fichiers (mesurés à -45 dB) : début de la musique, et fin avant le silence final.
## Une piste démarre (et reboucle) à START ; une piste en boucle repart sur son propre début
## un peu avant END, en fondu court, pour ne pas laisser de trou à chaque tour.
const START := {"lane": 1.05, "defeat": 1.45}
const END := {"lane": 232.2, "battle": 94.8}

const FADE := 3.0 ## durée d'un fondu entre deux ambiances (s)
const LOOP_FADE := 0.8 ## durée du fondu d'une piste sur son propre début (s)
const SILENT_DB := -80.0
const CHECK_INTERVAL := 0.4
const BATTLE_RANGE := 18.0 ## héros adverse visible à cette distance : combat
const BATTLE_HOLD := 7.0 ## le thème de combat tient encore ce temps après le dernier contact
const BOSS_RANGE := 16.0
const BOSS_HOLD := 5.0
const BASE_RADIUS := 30.0 ## autour de son donjon : ambiance de la base
const CALM_HOLD := 4.0 ## délai avant de changer entre les deux ambiances calmes (voie, base)

var volume := 2 ## indice dans VOLUME_LABELS
var _players: Array[AudioStreamPlayer] = []
var _active := 0 ## lecteur qui porte la piste en cours
var _gain: Array[float] = [0.0, 0.0] ## avancée du fondu de chaque lecteur (0 muet, 1 plein)
var _fade_time := FADE ## durée du fondu en cours
var _mood := ""
var _file := ""
var _streams := {} ## fichier -> AudioStream (null s'il manque)
var _resume := {} ## fichier -> position de reprise (s)
var _turn := {} ## ambiance -> nombre de passages (alternance des fichiers)
var _check := 0.0
var _battle_until := -1.0
var _boss_until := -1.0
var _calm := "lane"
var _calm_since := 0.0
var _clock := 0.0 ## horloge réelle (Game.time s'arrête en pause)
var _enabled := true


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_enabled = DisplayServer.get_name() != "headless"
	if not _enabled:
		set_process(false)
		return
	if AudioServer.get_bus_index(BUS) < 0:
		AudioServer.add_bus()
		AudioServer.set_bus_name(AudioServer.bus_count - 1, BUS)
	for k in 2:
		var p := AudioStreamPlayer.new()
		p.bus = BUS
		p.volume_db = SILENT_DB
		add_child(p)
		_players.append(p)
	var cfg := ConfigFile.new()
	if cfg.load(Net.SETTINGS_PATH) == OK:
		volume = clampi(int(cfg.get_value(SECTION, "music", volume)), 0, VOLUME_DB.size() - 1)
	_apply_volume()


func _exit_tree() -> void:
	for p in _players:
		p.stop()
		p.stream = null
	_streams.clear()


## Change le volume (indice dans VOLUME_LABELS), l'applique et l'enregistre.
func set_volume(k: int) -> void:
	volume = clampi(k, 0, VOLUME_DB.size() - 1)
	_apply_volume()
	var cfg := ConfigFile.new()
	cfg.load(Net.SETTINGS_PATH) # garde le reste du fichier (nom du joueur, graphismes)
	cfg.set_value(SECTION, "music", volume)
	cfg.save(Net.SETTINGS_PATH)


func _apply_volume() -> void:
	var bus := AudioServer.get_bus_index(BUS)
	if bus < 0:
		return
	AudioServer.set_bus_volume_db(bus, VOLUME_DB[volume])
	AudioServer.set_bus_mute(bus, volume == 0)


func _process(delta: float) -> void:
	_clock += delta
	_loop_seam()
	_fade(delta)
	_check -= delta
	if _check > 0.0:
		return
	_check = CHECK_INTERVAL
	# Partie accélérée (--autotest) et serveur dédié : pas de musique.
	_set_mood("" if Game.autotest or Net.dedicated else _wanted_mood())


## Fondu à puissance constante : les gains suivent sin et cos d'un quart de tour, si bien que
## la somme des puissances reste égale pendant la transition (pas de creux au milieu).
func _fade(delta: float) -> void:
	var step := delta / _fade_time
	for k in _players.size():
		var p := _players[k]
		if k == _active and _file != "":
			_gain[k] = minf(1.0, _gain[k] + step)
		elif p.playing:
			_gain[k] = maxf(0.0, _gain[k] - step)
			if _gain[k] <= 0.0:
				p.stop()
		p.volume_db = maxf(SILENT_DB, linear_to_db(sin(_gain[k] * PI * 0.5)))


## Piste en boucle qui approche de son silence final : elle repart sur son début, en fondu.
func _loop_seam() -> void:
	if not END.has(_file) or _mood in ONE_SHOT:
		return
	var p := _players[_active]
	if p.playing and p.get_playback_position() >= float(END[_file]) - LOOP_FADE:
		_start(_file, p.stream, float(START.get(_file, 0.0)), LOOP_FADE)


## Ambiance voulue d'après l'état du jeu.
func _wanted_mood() -> String:
	var hero: Hero = Game.local_hero
	# Partie lancée du salon : le héros existe dès l'écran de chargement, mais la musique du jeu
	# attend le départ (tous les joueurs prêts) pour ne pas jouer sous l'écran de chargement.
	if hero == null or not is_instance_valid(hero) or Net.phase == Net.Phase.LOADING:
		return "menu"
	if Game.ended:
		if Game.winner < 0:
			return _mood
		return "victory" if Game.winner == Game.local_team else "defeat"
	if not hero.dead:
		var pos := hero.global_position
		for u in Game.units:
			if not is_instance_valid(u) or u.dead or u.fog_hidden:
				continue
			if u.kind == Unit.Kind.HERO and u.team != hero.team:
				if _flat_dist(pos, u.global_position) < BATTLE_RANGE:
					_battle_until = _clock + BATTLE_HOLD
			elif u is Monster and (u as Monster).species in ["dragon", "baron"] and u.hp < u.max_hp:
				if _flat_dist(pos, u.global_position) < BOSS_RANGE:
					_boss_until = _clock + BOSS_HOLD
	else:
		_battle_until = minf(_battle_until, _clock + 2.0)
		_boss_until = -1.0
	if _clock < _boss_until:
		return "boss"
	if _clock < _battle_until:
		return "battle"
	# Entre la voie et la base, on attend un peu : pas d'aller-retour de piste au seuil de la porte.
	var calm := "base" if _flat_dist(hero.global_position, Game.NEXUS_POS[hero.team]) < BASE_RADIUS else "lane"
	if calm != _calm:
		_calm = calm
		_calm_since = _clock
	if _mood in ["lane", "base"] and _mood != _calm and _clock - _calm_since < CALM_HOLD:
		return _mood
	return _calm


func _flat_dist(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _set_mood(mood: String) -> void:
	if mood == _mood:
		return
	_mood = mood
	_fade_time = FADE
	# Mémorise où reprendre la piste quittée (les pistes en boucle seulement).
	if _file != "" and _players[_active].playing:
		_resume[_file] = _players[_active].get_playback_position()
	_file = ""
	if mood == "" or not TRACKS.has(mood):
		return
	var files: Array = TRACKS[mood]
	var turn := int(_turn.get(mood, 0))
	_turn[mood] = turn + 1
	var file := String(files[turn % files.size()])
	var stream := _stream(file, mood not in ONE_SHOT)
	if stream == null:
		return
	var start := float(START.get(file, 0.0))
	var end := float(END.get(file, stream.get_length())) - LOOP_FADE - 1.0
	var from := start if mood in ONE_SHOT else maxf(start, float(_resume.get(file, 0.0)))
	_start(file, stream, from if from < end else start, FADE)


## Lance `file` sur l'autre lecteur depuis `from` ; l'ancien s'efface en `fade` secondes.
func _start(file: String, stream: AudioStream, from: float, fade: float) -> void:
	_file = file
	_fade_time = fade
	_active = 1 - _active
	var p := _players[_active]
	p.stream = stream
	_gain[_active] = 0.0
	p.volume_db = SILENT_DB
	p.play(from)


func _stream(file: String, looped: bool) -> AudioStream:
	if not _streams.has(file):
		var path := DIR + file + ".ogg"
		var s: AudioStream = load(path) if ResourceLoader.exists(path) else null
		if s is AudioStreamOggVorbis:
			(s as AudioStreamOggVorbis).loop = looped
			(s as AudioStreamOggVorbis).loop_offset = float(START.get(file, 0.0))
		_streams[file] = s
	return _streams[file]
