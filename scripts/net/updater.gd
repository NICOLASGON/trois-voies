extends Node
## Mise à jour du jeu d'après les releases GitHub du dépôt (autoload « Updater »).
##
## Au lancement, demande à l'API GitHub la dernière release publiée (ni brouillon ni préversion) et compare
## son étiquette (« v1.2.3 ») à `config/version`. Si elle est plus récente, le menu principal l'annonce
## (UpdateBanner) et le joueur lance l'installation :
##   1. téléchargement de l'archive de la plateforme dans user://update, puis contrôle de sa taille et de
##      son empreinte SHA-256 d'après ce qu'annonce l'API ;
##   2. préparation de la nouvelle version à côté de l'ancienne (suffixe « .new ») : application tirée du
##      .dmg sous macOS, exécutable tiré du .zip sous Windows, binaire tiré du .tar.gz sous Linux ;
##   3. échange (l'ancienne prend le suffixe « .old », effacée au lancement suivant) puis relance du jeu.
##
## L'échange est toujours suivi d'un arrêt : le jeu relit ses ressources par le chemin de son paquet, qui
## désigne la nouvelle version dès l'échange fait. Il n'a donc lieu que depuis le menu principal. Si le
## joueur est parti en partie pendant le téléchargement, la version reste prête (READY) : elle s'installe
## quand il le demande au retour dans le menu, ou à la fermeture du jeu.
##
## Quand le jeu ne peut pas se remplacer lui-même (dossier protégé, application lancée depuis son image
## disque, archive absente de la release, lancement depuis l'éditeur), le bandeau ouvre la page de la
## release dans le navigateur à la place.
##
## Les archives attendues sont celles de tools/package.sh : TroisVoies-<version>-macos.dmg,
## TroisVoies-<version>-windows.zip et TroisVoies-<version>-linux.tar.gz.
##
## Options (après « -- ») :
##   --no-update            aucune vérification
##   --update-version=x.y.z version installée supposée (essais ; force la vérification depuis l'éditeur
##                          ou sans affichage)
##   --update-now           lance l'installation sans attendre le clic (essais)

signal changed ## état ou message modifiés (la progression se lit à la demande, voir progress())

enum State { IDLE, CHECKING, AVAILABLE, DOWNLOADING, INSTALLING, READY, RESTARTING }

const REPO := "NICOLASGON/trois-voies"
const LATEST_URL := "https://api.github.com/repos/%s/releases/latest"
const WORK_DIR := "user://update"
## Racines de confiance de Mozilla (celles de Godot 4.8), en secours de celles du système : voir _trust().
const CA_BUNDLE := "res://assets/certs/ca-bundle.crt"
const ARCHIVES := {"macOS": "-macos.dmg", "Windows": "-windows.zip", "Linux": "-linux.tar.gz"}

var state := State.IDLE
var current := "" ## version installée
var latest := "" ## version de la dernière release, quand elle est plus récente
var page_url := "" ## page de cette release
var error := "" ## dernier échec, affiché par le bandeau
var dismissed := false ## « Plus tard » : bandeau masqué jusqu'au prochain lancement
var menu_open := false ## menu principal affiché : le jeu peut se relancer sans rien interrompre

var _asset := {} ## archive de la plateforme : name, url, size, sha256
var _manual := false ## le jeu ne peut pas se remplacer lui-même : renvoi vers la page de la release
var _auto := false ## --update-now
var _target := "" ## ce que la mise à jour remplace : le paquet .app sous macOS, l'exécutable ailleurs
var _bundled_roots := false ## les racines du système ne suffisent pas : requêtes faites avec CA_BUNDLE
var _check: HTTPRequest
var _download: HTTPRequest
var _thread: Thread


func _ready() -> void:
	current = String(ProjectSettings.get_setting("application/config/version", "0"))
	var off := false
	var forced := false
	for a in OS.get_cmdline_user_args():
		if a == "--no-update":
			off = true
		elif a.begins_with("--update-version="):
			current = a.get_slice("=", 1)
			forced = true
		elif a == "--update-now":
			_auto = true
	_target = _find_target()
	if not _clean_up():
		# sous Windows, l'ancienne version peut encore tourner quelques instants après la relance
		get_tree().create_timer(5.0).timeout.connect(func() -> void: remove_tree(sibling(_target, "old")))
	if not off:
		_start.call_deferred(forced)


## Différé : main.gd a lu la ligne de commande (Game.autotest).
func _start(forced: bool) -> void:
	if forced or not (OS.has_feature("editor") or DisplayServer.get_name() == "headless" or Game.autotest):
		check()


func _exit_tree() -> void:
	if _thread != null:
		_thread.wait_to_finish()
		_thread = null
	if state == State.READY:
		swap(_target) # version prête mais jeu fermé avant la relance : elle servira au prochain lancement


# --- Vérification ------------------------------------------------------------------------

## Interroge GitHub ; passe à AVAILABLE si la dernière release est plus récente que la version installée.
func check() -> void:
	if state != State.IDLE:
		return
	_check = HTTPRequest.new()
	_check.timeout = 15.0
	_trust(_check)
	add_child(_check)
	_check.request_completed.connect(_on_checked)
	if _check.request(LATEST_URL % REPO, _headers(PackedStringArray(["Accept: application/vnd.github+json"]))) != OK:
		_check.queue_free()
		_check = null
		return
	_enter(State.CHECKING)


func _on_checked(result: int, code: int, _response_headers: PackedStringArray, body: PackedByteArray) -> void:
	_check.queue_free()
	_check = null
	state = State.IDLE
	if _retry_with_bundled_roots(result):
		check()
		return
	var data: Variant = null
	if result == HTTPRequest.RESULT_SUCCESS and code == 200:
		data = JSON.parse_string(body.get_string_from_utf8())
	if not data is Dictionary:
		# hors ligne, quota de l'API dépassé, dépôt sans release : le jeu se lance comme d'habitude
		print("[maj] vérification impossible (résultat %d, code HTTP %d)" % [result, code])
		changed.emit()
		return
	var release: Dictionary = data
	var tag := _text(release, "tag_name")
	if not is_newer(tag, current):
		print("[maj] version %s à jour (dernière release : %s)" % [current, tag])
		changed.emit()
		return
	latest = tag.trim_prefix("v")
	page_url = _text(release, "html_url")
	if not page_url.begins_with("https://github.com/"):
		page_url = "https://github.com/%s/releases/latest" % REPO
	_asset = _pick_asset(release.get("assets"))
	_manual = _asset.is_empty() or not _can_replace()
	print("[maj] version %s disponible (installée : %s)%s" % [latest, current, " ; installation à la main" if _manual else ""])
	_enter(State.AVAILABLE)
	if _auto:
		install()


## Vrai si la version `candidate` est strictement plus récente que `reference` (« v1.10.0 » > « 1.9.3 »).
static func is_newer(candidate: String, reference: String) -> bool:
	var a := _numbers(candidate)
	var b := _numbers(reference)
	if a.is_empty():
		return false
	for k in maxi(a.size(), b.size()):
		var x := a[k] if k < a.size() else 0
		var y := b[k] if k < b.size() else 0
		if x != y:
			return x > y
	return false


## « v1.2.3-beta+7 » donne [1, 2, 3] ; une étiquette qui n'est pas une version donne [].
static func _numbers(version: String) -> Array[int]:
	var out: Array[int] = []
	var core := version.strip_edges().trim_prefix("v").get_slice("-", 0).get_slice("+", 0)
	for part in core.split(".", false):
		if not part.is_valid_int():
			return []
		out.append(part.to_int())
	return out


## Archive de la release pour cette plateforme, ou {} si elle n'y figure pas.
func _pick_asset(assets: Variant) -> Dictionary:
	var suffix := String(ARCHIVES.get(OS.get_name(), ""))
	if suffix == "" or not assets is Array:
		return {}
	for a: Variant in assets:
		if not a is Dictionary:
			continue
		var asset: Dictionary = a
		var file := _text(asset, "name").get_file()
		var url := _text(asset, "browser_download_url")
		var size: Variant = asset.get("size")
		if file.ends_with(suffix) and url.begins_with("https://github.com/%s/releases/download/" % REPO):
			return {"name": file, "url": url, "size": int(size) if size is float or size is int else 0,
				"sha256": _text(asset, "digest").trim_prefix("sha256:")}
	return {}


# --- Téléchargement et installation ------------------------------------------------------

## Vrai si le jeu peut se remplacer lui-même ; sinon install() ouvre la page de la release.
func can_install() -> bool:
	return not _manual


## Télécharge puis installe la version annoncée (ou ouvre sa page si le jeu ne peut pas se remplacer).
func install() -> void:
	if state != State.AVAILABLE:
		return
	if _manual:
		open_page()
		return
	error = ""
	_start_download()


func _start_download() -> void:
	var dir := ProjectSettings.globalize_path(WORK_DIR)
	remove_tree(dir)
	DirAccess.make_dir_recursive_absolute(dir)
	_download = HTTPRequest.new()
	_download.use_threads = true
	_trust(_download)
	_download.download_chunk_size = 1 << 20
	_download.download_file = dir.path_join(String(_asset.name))
	add_child(_download)
	_download.request_completed.connect(_on_downloaded)
	if _download.request(String(_asset.url), _headers()) != OK:
		_stop_download()
		error = "Téléchargement impossible"
	else:
		state = State.DOWNLOADING
	changed.emit()


## Avancement du téléchargement, de 0 à 1.
func progress() -> float:
	if _download == null or int(_asset.get("size", 0)) <= 0:
		return 0.0
	return clampf(float(_download.get_downloaded_bytes()) / float(_asset.size), 0.0, 1.0)


## Taille de l'archive en Mo.
func megabytes() -> float:
	return float(_asset.get("size", 0)) / 1048576.0


func cancel() -> void:
	if state != State.DOWNLOADING:
		return
	_stop_download()
	remove_tree(ProjectSettings.globalize_path(WORK_DIR))
	_enter(State.AVAILABLE)


func _stop_download() -> void:
	if _download != null:
		_download.cancel_request()
		_download.queue_free()
		_download = null


func _on_downloaded(result: int, code: int, _response_headers: PackedStringArray, _body: PackedByteArray) -> void:
	var archive := _download.download_file
	_stop_download()
	if _retry_with_bundled_roots(result):
		_start_download()
		return
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		print("[maj] téléchargement interrompu (résultat %d, code HTTP %d)" % [result, code])
		remove_tree(ProjectSettings.globalize_path(WORK_DIR))
		error = "Téléchargement interrompu"
		_enter(State.AVAILABLE)
		return
	_enter(State.INSTALLING)
	# contrôle, extraction et copie hors du fil principal : plusieurs secondes sur une archive de 100 Mo
	_thread = Thread.new()
	_thread.start(_prepare_in_thread.bind(archive, _target, int(_asset.size), String(_asset.sha256), OS.get_name()))


func _prepare_in_thread(archive: String, target: String, size: int, sha256: String, platform: String) -> void:
	_on_prepared.call_deferred(prepare(archive, target, size, sha256, platform))


func _on_prepared(err: String) -> void:
	_thread.wait_to_finish()
	_thread = null
	remove_tree(ProjectSettings.globalize_path(WORK_DIR))
	if err != "":
		_give_up(err)
	elif menu_open:
		apply()
	else:
		_enter(State.READY)


## Échange l'ancienne version contre celle qui est prête, puis relance le jeu.
func apply() -> void:
	if state != State.INSTALLING and state != State.READY:
		return
	var err := swap(_target)
	if err != "":
		_give_up(err)
		return
	print("[maj] version %s installée, relance" % latest)
	_enter(State.RESTARTING)
	var args := _relaunch_args()
	if OS.get_name() == "Linux":
		# La relance du moteur retrouve son exécutable par /proc/self/exe, qui suit le fichier renommé :
		# elle relançait l'ancienne version, devenue « .old ». On lance donc nous-mêmes la nouvelle,
		# par le chemin relevé au démarrage.
		OS.create_process(_target, args)
	else:
		OS.set_restart_on_exit(true, args)
	get_tree().quit()


## Arguments pour relancer le jeu comme il a été lancé, sans les options d'essai de la mise à jour.
## Sous Linux, la ligne de commande entière : les options du moteur (rendu OpenGL, sans affichage…)
## ne figurent pas dans celles que le moteur redonne aux scripts, et la relance les perdait.
func _relaunch_args() -> PackedStringArray:
	var args := PackedStringArray()
	var f := FileAccess.open("/proc/self/cmdline", FileAccess.READ) if OS.get_name() == "Linux" else null
	if f != null:
		var raw := f.get_buffer(1 << 16) # arguments séparés par des octets nuls, exécutable en tête
		f.close()
		var start := 0
		var index := 0
		for i in raw.size():
			if raw[i] != 0:
				continue
			var arg := raw.slice(start, i).get_string_from_utf8()
			if index > 0 and not arg.begins_with("--update-"):
				args.append(arg)
			index += 1
			start = i + 1
		if index > 0:
			return args
	for a in OS.get_cmdline_user_args():
		if not a.begins_with("--update-"):
			args.append(a)
	if not args.is_empty():
		args.insert(0, "--")
	return args


## Installation impossible sur cette machine : le bandeau renvoie désormais à la page de la release.
func _give_up(err: String) -> void:
	print("[maj] installation impossible : %s" % err)
	remove_tree(sibling(_target, "new"))
	error = err
	_manual = true
	_enter(State.AVAILABLE)


func open_page() -> void:
	if page_url != "":
		OS.shell_open(page_url)


## « Plus tard » : masque le bandeau jusqu'au prochain lancement.
func dismiss() -> void:
	dismissed = true
	changed.emit()


## Vrai si le menu principal doit montrer le bandeau.
func wants_banner() -> bool:
	return not dismissed and state >= State.AVAILABLE


func _enter(s: State) -> void:
	state = s
	changed.emit()


func _headers(extra := PackedStringArray()) -> PackedStringArray:
	var headers := PackedStringArray(["User-Agent: TroisVoies/%s" % current]) # exigé par l'API GitHub
	headers.append_array(extra)
	return headers


## Racines de confiance d'une requête : celles du système, sauf si elles ont déjà échoué. Windows
## n'installe beaucoup de racines qu'au premier besoin de ses propres API ; Godot ne lit que celles déjà
## présentes et refuse alors le certificat de GitHub. Le système passe d'abord : lui seul connaît la
## racine d'un antivirus ou d'un proxy d'entreprise qui inspecte le trafic.
func _trust(request: HTTPRequest) -> void:
	if not _bundled_roots:
		return
	var roots := X509Certificate.new()
	if roots.load(CA_BUNDLE) == OK:
		request.set_tls_options(TLSOptions.client(roots))


## Vrai (une seule fois) si la requête est à refaire avec les racines embarquées.
func _retry_with_bundled_roots(result: int) -> bool:
	if result != HTTPRequest.RESULT_TLS_HANDSHAKE_ERROR or _bundled_roots:
		return false
	print("[maj] certificat refusé avec les racines du système, nouvel essai avec celles du jeu")
	_bundled_roots = true
	return true


## Champ texte d'une réponse JSON ("" s'il manque ou n'est pas une chaîne).
static func _text(d: Dictionary, key: String) -> String:
	var v: Variant = d.get(key)
	return v if v is String else ""


# --- Fichiers ----------------------------------------------------------------------------

## Ce que la mise à jour remplace, ou "" hors d'un jeu exporté (depuis l'éditeur, l'exécutable est Godot).
func _find_target() -> String:
	if not OS.has_feature("template"):
		return ""
	var exe := OS.get_executable_path()
	if OS.get_name() != "macOS":
		return exe
	var bundle := exe.get_base_dir().get_base_dir().get_base_dir() # Jeu.app/Contents/MacOS/Jeu
	return bundle if bundle.ends_with(".app") else ""


## Vrai si le jeu peut écrire à côté de lui-même, donc se remplacer.
func _can_replace() -> bool:
	if _target == "" or "/AppTranslocation/" in _target:
		return false # application macOS en quarantaine : elle tourne depuis une copie en lecture seule
	if OS.get_name() != "macOS" and Engine.get_architecture_name() != "x86_64":
		return false # les archives Windows et Linux sont en x86_64
	var probe := sibling(_target, "probe")
	var f := FileAccess.open(probe, FileAccess.WRITE)
	if f == null:
		return false
	f.close()
	DirAccess.remove_absolute(probe)
	return true


## Efface les restes d'une mise à jour passée (ancienne version, préparation ou téléchargement
## abandonnés). Faux s'il en reste.
func _clean_up() -> bool:
	var ok := remove_tree(ProjectSettings.globalize_path(WORK_DIR))
	if _target != "":
		ok = remove_tree(sibling(_target, "old")) and ok
		ok = remove_tree(sibling(_target, "new")) and ok
	return ok


## Voisin de `target` portant le suffixe `tag` (fichier caché hors de Windows).
static func sibling(target: String, tag: String) -> String:
	var prefix := "" if OS.get_name() == "Windows" else "."
	return target.get_base_dir().path_join("%s%s.%s" % [prefix, target.get_file(), tag])


## Contrôle l'archive téléchargée puis prépare la nouvelle version dans sibling(target, "new").
## Renvoie "" ou la raison de l'échec. Sans état : appelée hors du fil principal.
static func prepare(archive: String, target: String, size: int, sha256: String, platform: String) -> String:
	var f := FileAccess.open(archive, FileAccess.READ)
	if f == null or (size > 0 and f.get_length() != size):
		return "Archive incomplète"
	f.close()
	if sha256 != "" and FileAccess.get_sha256(archive) != sha256.to_lower():
		return "Archive corrompue (empreinte SHA-256 différente)"
	var staged := sibling(target, "new")
	remove_tree(staged)
	var err := ""
	match platform:
		"macOS":
			err = _prepare_macos(archive, staged)
		"Windows":
			err = _prepare_windows(archive, staged)
		_:
			err = _prepare_linux(archive, staged)
	if err != "":
		remove_tree(staged)
	return err


## macOS : monte l'image disque sans l'ouvrir dans le Finder et copie l'application (ditto garde sa
## signature). Un fichier téléchargé par le jeu ne porte pas l'attribut de quarantaine : la nouvelle
## version s'ouvre sans passer de nouveau par Gatekeeper.
static func _prepare_macos(archive: String, staged: String) -> String:
	var mount := archive.get_base_dir().path_join("mount")
	DirAccess.make_dir_recursive_absolute(mount)
	if OS.execute("/usr/bin/hdiutil", ["attach", archive, "-nobrowse", "-readonly", "-noautoopen", "-mountpoint", mount], [], true) != 0:
		return "Image disque illisible"
	var err := "Application introuvable dans l'image disque"
	for d in DirAccess.get_directories_at(mount):
		if d.ends_with(".app"):
			err = "" if OS.execute("/usr/bin/ditto", [mount.path_join(d), staged], [], true) == 0 else "Copie de l'application impossible"
			break
	OS.execute("/usr/bin/hdiutil", ["detach", mount, "-force"], [], true)
	if err == "" and DirAccess.get_files_at(staged.path_join("Contents/MacOS")).is_empty():
		err = "Application incomplète"
	return err


## Windows : l'exécutable (paquet de ressources inclus) est le seul fichier utile du .zip.
static func _prepare_windows(archive: String, staged: String) -> String:
	var zip := ZIPReader.new()
	if zip.open(archive) != OK:
		return "Archive illisible"
	var entry := ""
	for file in zip.get_files():
		if file.get_extension().to_lower() == "exe" and not ".console." in file and entry == "":
			entry = file
	var data := zip.read_file(entry) if entry != "" else PackedByteArray()
	zip.close()
	if data.is_empty():
		return "Exécutable introuvable dans l'archive"
	var out := FileAccess.open(staged, FileAccess.WRITE)
	if out == null or not out.store_buffer(data):
		return "Écriture impossible à côté du jeu"
	out.close()
	return ""


## Linux : Godot ne lit pas les .tar.gz, la commande tar du système s'en charge.
static func _prepare_linux(archive: String, staged: String) -> String:
	var dir := archive.get_base_dir().path_join("extract")
	DirAccess.make_dir_recursive_absolute(dir)
	if OS.execute("tar", ["-xzf", archive, "-C", dir], [], true) != 0:
		return "Archive illisible"
	for file in DirAccess.get_files_at(dir):
		if file.ends_with(".x86_64"):
			if DirAccess.copy_absolute(dir.path_join(file), staged, 0x1ED) != OK: # rwxr-xr-x
				return "Écriture impossible à côté du jeu"
			return ""
	return "Exécutable introuvable dans l'archive"


## Met la version préparée à la place de `target`, qui devient sibling(target, "old") ; revient en
## arrière si le second renommage échoue. Renommer un exécutable en cours d'exécution est permis sur
## les trois systèmes (pas l'écraser, sous Windows). Renvoie "" ou la raison de l'échec.
static func swap(target: String) -> String:
	var staged := sibling(target, "new")
	var old := sibling(target, "old")
	if target == "" or not (FileAccess.file_exists(staged) or DirAccess.dir_exists_absolute(staged)):
		return "Nouvelle version introuvable"
	remove_tree(old)
	if DirAccess.rename_absolute(target, old) != OK:
		return "Le jeu n'a pas pu être remplacé (dossier protégé)"
	if DirAccess.rename_absolute(staged, target) != OK:
		DirAccess.rename_absolute(old, target)
		return "Le jeu n'a pas pu être remplacé (dossier protégé)"
	return ""


## Efface un fichier ou un dossier entier, sans suivre les liens. Vrai s'il n'en reste rien.
static func remove_tree(path: String) -> bool:
	var parent := DirAccess.open(path.get_base_dir()) if path != "" else null
	if parent == null:
		return true # rien à cet endroit
	var link := parent.is_link(path)
	if not link and DirAccess.dir_exists_absolute(path):
		var d := DirAccess.open(path)
		if d != null:
			d.include_hidden = true
			for sub in d.get_directories():
				remove_tree(path.path_join(sub))
			for file in d.get_files():
				d.remove(file)
	elif not link and not FileAccess.file_exists(path):
		return true
	return DirAccess.remove_absolute(path) == OK
