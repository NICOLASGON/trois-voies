#!/bin/sh
# Essais d'acceptation du serveur dédié en ligne (v5) : annuaire, salons sans joueur hôte, compte à
# rebours de départ, retours automatiques au salon.
#
#  local   sans Docker, processus Godot sans fenêtre sur 127.0.0.1 : un annuaire avec clé et un
#          serveur (--server) inscrit ; un faux serveur à la mauvaise clé n'est pas listé ; Alice
#          trouve le salon par l'annuaire (--discover --online=…), Bruno entre par IP ; tous prêts :
#          compte à rebours, arrêté quand Bruno retire son « Prêt » (--auto-unready), repris, puis
#          départ automatique ; tous partent : retour seul au salon (--idle-reset=5) ; Chloé, seule
#          et prête dans le salon rouvert, part en partie avec les bots.
#  docker  docker compose (projet « troisvoies-test », ports à part, rien de commun avec une pile
#          « troisvoies » déjà lancée) : construction de l'image, annuaire et trois salons, inscription
#          des salons, un client Godot local trouve un salon par l'annuaire publié, y entre, se déclare
#          prêt et part en partie au bout du compte à rebours, retour au salon après son départ ;
#          conteneurs et réseau de l'essai supprimés à la fin, même en cas d'échec. Sauté (avec un message) si Docker n'est pas disponible.
#
# Usage : tools/net_server_test.sh [local|docker ...]   (tous par défaut)
# Variables : GODOT, PORT (7470 par défaut : salon, PORT+1 annuaire, PORT+2 faux serveur),
# DOCKER_PORT (7480 par défaut : salons PORT, PORT+2, PORT+4, annuaire PORT+1), LOG_DIR (journaux).

cd "$(dirname "$0")/.." || exit 2
GODOT="${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}"
PORT="${PORT:-7470}"
DOCKER_PORT="${DOCKER_PORT:-7480}"
LOG_DIR="${LOG_DIR:-${TMPDIR:-/tmp}}"
mkdir -p "$LOG_DIR" || exit 2
SCENARIOS="${*:-local docker}"
PROJECT=troisvoies-test
FAILS=0
PIDS=""
COMPOSE_UP=0
OVERRIDE="$LOG_DIR/server_test_compose.yml"

if command -v timeout >/dev/null 2>&1; then TIMEOUT=timeout
elif command -v gtimeout >/dev/null 2>&1; then TIMEOUT=gtimeout
else TIMEOUT=""; fi

godot() { # godot <journal> <limite s> <arguments…> ; à lancer en arrière-plan, puis track $!
	log="$1"; limit="$2"; shift 2
	if [ -n "$TIMEOUT" ]; then
		exec "$TIMEOUT" "$limit" "$GODOT" --headless --path . -- "$@" > "$log" 2>&1
	fi
	exec "$GODOT" --headless --path . -- "$@" > "$log" 2>&1
}

track() { PIDS="$PIDS $1"; }

stop() { # stop <pid…> : arrête nos processus Godot (SIGTERM relayé par timeout)
	for p in "$@"; do kill "$p" 2>/dev/null; done
	for p in "$@"; do wait "$p" 2>/dev/null; done
}

compose() {
	docker compose -p "$PROJECT" -f docker-compose.yml -f "$OVERRIDE" "$@"
}

cleanup() {
	[ -n "$PIDS" ] && stop $PIDS
	PIDS=""
	if [ "$COMPOSE_UP" -eq 1 ]; then
		echo "[server-test] docker : nettoyage (conteneurs et réseau du projet $PROJECT)"
		compose down --remove-orphans --timeout 3 >/dev/null 2>&1
		COMPOSE_UP=0
	fi
	rm -f "$OVERRIDE"
}
trap cleanup EXIT
trap 'exit 130' INT TERM

wait_for() { # wait_for <journal> <motif> <secondes>
	i=0
	until grep -q "$2" "$1" 2>/dev/null; do
		i=$((i + 1))
		[ $i -gt $(($3 * 2)) ] && return 1
		sleep 0.5
	done
	return 0
}

wait_count() { # wait_count <journal> <motif> <nombre> <secondes>
	i=0
	until [ "$(grep -c "$2" "$1" 2>/dev/null)" -ge "$3" ]; do
		i=$((i + 1))
		[ $i -gt $(($4 * 2)) ] && return 1
		sleep 0.5
	done
	return 0
}

ok() { echo "  OK     $1"; }
fail() { echo "  ÉCHEC  $1"; FAILS=$((FAILS + 1)); }

check() { # check <libellé> <journal> <motif>
	if grep -q "$3" "$2" 2>/dev/null; then ok "$1"; else fail "$1"; fi
}

check_count() { # check_count <libellé> <journal> <motif> <nombre minimal>
	n=$(grep -c "$3" "$2" 2>/dev/null)
	if [ "$n" -ge "$4" ]; then ok "$1 ($n)"; else fail "$1 ($n, attendu au moins $4)"; fi
}

check_not() { # check_not <libellé> <motif> <journaux…>
	label="$1"; pattern="$2"; shift 2
	if grep -q "$pattern" "$@" 2>/dev/null; then fail "$label"; else ok "$label"; fi
}

no_errors() {
	n=$(cat "$@" | grep -c "SCRIPT ERROR")
	if [ "$n" -eq 0 ]; then ok "aucune SCRIPT ERROR"; else fail "$n SCRIPT ERROR"; grep -h -A2 "SCRIPT ERROR" "$@" | head -20; fi
}

port_busy() { # port_busy <port UDP> : vrai si un processus de cette machine l'écoute déjà
	command -v lsof >/dev/null 2>&1 && lsof -nP -iUDP:"$1" >/dev/null 2>&1
}


scenario_local() {
	SP=$PORT; DP=$((PORT + 1)); IP_=$((PORT + 2))
	KEY=cle-essai-locale
	echo "[server-test] local : annuaire (UDP $DP, clé), serveur « Salon Essai » (UDP $SP), faux serveur à la mauvaise clé"
	for p in $SP $DP $IP_; do
		if port_busy $p; then fail "port UDP $p déjà pris sur cette machine (PORT=… pour en changer)"; return; fi
	done
	D="$LOG_DIR/server_dir.log"; S="$LOG_DIR/server_srv.log"; I="$LOG_DIR/server_intrus.log"
	A="$LOG_DIR/server_alice.log"; B="$LOG_DIR/server_bruno.log"; C="$LOG_DIR/server_chloe.log"
	rm -f "$D" "$S" "$I" "$A" "$B" "$C"

	godot "$D" 300 --directory=$DP --directory-key=$KEY &
	DPID=$!; track $DPID
	if ! wait_for "$D" "\[annuaire\] à l'écoute du port UDP $DP (clé exigée)" 60; then fail "l'annuaire ne démarre pas"; stop $DPID; return; fi
	ok "annuaire à l'écoute avec clé"

	godot "$S" 300 --server "--name=Salon Essai" --port=$SP --team-size=2 --register=127.0.0.1:$DP \
		--directory-key=$KEY --idle-reset=5 &
	SPID=$!; track $SPID
	godot "$I" 300 --server --name=Intrus --port=$IP_ --team-size=1 --register=127.0.0.1:$DP --directory-key=mauvaise &
	IPID=$!; track $IPID
	if ! wait_for "$D" "salon inscrit : Salon Essai" 60; then fail "le serveur ne s'inscrit pas à l'annuaire"; stop $DPID $SPID $IPID; return; fi
	ok "serveur inscrit à l'annuaire"
	wait_for "$I" "battements envoyés à 127.0.0.1:$DP" 60
	sleep 3 # quelques battements du faux serveur

	# Alice est prête dès son arrivée (seule, elle lance déjà le décompte, que l'arrivée de Bruno arrête) ;
	# quand Bruno est prêt à son tour, le décompte part, puis Bruno retire son « Prêt » 4 s plus tard
	# (décompte arrêté) et le redonne 3 s après (décompte repris jusqu'au départ).
	godot "$A" 200 --discover --online=127.0.0.1:$DP --name=Alice --auto-hero=archer --auto-ready=1 &
	APID=$!; track $APID
	if ! wait_for "$A" "entré dans le salon de Salon Essai" 60; then fail "Alice n'entre pas au salon"; fi
	godot "$B" 200 --join=127.0.0.1 --port=$SP --name=Bruno --auto-hero=mage --auto-ready=1 --auto-unready=4 &
	BPID=$!; track $BPID
	wait_for "$S" "partie lancée" 90
	wait_for "$A" "\[lobby\] partie rejointe" 90
	wait_for "$B" "\[lobby\] partie rejointe" 30
	check "Alice trouve le salon par l'annuaire (en ligne)" "$A" "\[lan\] partie trouvée : Salon Essai (127.0.0.1:$SP, .*en ligne)"
	check "Alice se connecte au salon trouvé" "$A" "découverte : connexion à Salon Essai (127.0.0.1:$SP"
	check_not "faux serveur (mauvaise clé) refusé par l'annuaire" "Intrus" "$D"
	check_not "faux serveur absent de la liste d'Alice" "partie trouvée : Intrus" "$A"
	check "Alice entre au salon" "$A" "entré dans le salon de Salon Essai"
	check "Bruno entre au salon par IP" "$B" "entré dans le salon de Salon Essai"
	check "tous prêts : compte à rebours de 10 s" "$S" "\[lobby\] tous les joueurs sont prêts : départ dans 10 s"
	check "Bruno n'est plus prêt : départ annulé" "$S" "\[lobby\] départ annulé : Bruno n'est plus prêt"
	check_count "compte à rebours repris quand tous sont de nouveau prêts" "$S" "tous les joueurs sont prêts : départ dans 10 s" 2
	check "départ automatique à zéro : 2 contre 2, 2 humains, 2 bots" "$S" "partie lancée : 2 contre 2, 2 humain(s), 2 bot(s)"
	if grep -q "lancement refusé\|lancement demandé" "$S"; then fail "un lancement manuel a été tenté"; else ok "aucun lancement manuel tenté"; fi
	check "Alice en partie" "$A" "\[lobby\] partie rejointe : Alice (archer"
	check "Bruno en partie" "$B" "\[lobby\] partie rejointe : Bruno (mage"

	sleep 3
	stop $APID $BPID
	if wait_for "$S" "\[server\] aucun joueur depuis 5 s : retour au salon" 60; then
		ok "plus aucun joueur : retour seul au salon (--idle-reset=5)"
	else
		fail "pas de retour au salon après le départ de tous les joueurs"
	fi

	# Salon de nouveau ouvert : une joueuse seule et prête lance la partie (avec les bots).
	godot "$C" 120 --join=127.0.0.1 --port=$SP --name=Chloe --auto-hero=mage --auto-ready=1 &
	CPID=$!; track $CPID
	wait_for "$C" "\[lobby\] partie rejointe" 60
	check "salon de nouveau ouvert : Chloé y entre" "$C" "entré dans le salon"
	check "joueuse seule et prête : départ, 2 contre 2, 1 humain, 3 bots" "$S" "partie lancée : 2 contre 2, 1 humain(s), 3 bot(s)"
	sleep 1
	stop $CPID $SPID $IPID
	sleep 0.5
	stop $DPID
	PIDS=""
	no_errors "$D" "$S" "$I" "$A" "$B" "$C"
}

scenario_docker() {
	if ! command -v docker >/dev/null 2>&1 || ! docker info >/dev/null 2>&1 || ! docker compose version >/dev/null 2>&1; then
		echo "[server-test] docker : sauté (docker ou docker compose indisponible, ou démon arrêté)"
		return
	fi
	P1=$DOCKER_PORT; PD=$((DOCKER_PORT + 1)); P2=$((DOCKER_PORT + 2)); P3=$((DOCKER_PORT + 4))
	KEY=cle-essai-docker
	echo "[server-test] docker : projet $PROJECT, annuaire UDP $PD, salons UDP $P1 $P2 $P3"
	for p in $P1 $PD $P2 $P3; do
		if port_busy $p; then fail "port UDP $p déjà pris sur cette machine (DOCKER_PORT=… pour en changer)"; return; fi
	done
	if docker compose -p "$PROJECT" ps -q 2>/dev/null | grep -q .; then
		fail "un projet $PROJECT tourne déjà (docker compose -p $PROJECT down pour l'arrêter)"; return
	fi
	DL="$LOG_DIR/server_docker.log"; A="$LOG_DIR/server_docker_alice.log"; BL="$LOG_DIR/server_docker_build.log"
	rm -f "$DL" "$A" "$BL"
	# Surcharge du docker-compose.yml du dépôt : ports et réglages propres à l'essai (« !override »
	# remplace la liste des ports au lieu de l'allonger). Le port d'un salon reste égal à son port publié.
	cat > "$OVERRIDE" <<EOF
services:
  annuaire:
    restart: "no"
    environment:
      CLE_ANNUAIRE: $KEY
    ports: !override
      - "127.0.0.1:$PD:7351/udp"
  salon-1:
    restart: "no"
    environment:
      PORT: "$P1"
      CLE_ANNUAIRE: $KEY
      ADRESSE_PUBLIQUE: ""
      DELAI_RETOUR_SALON: "8"
    ports: !override
      - "127.0.0.1:$P1:$P1/udp"
  salon-2:
    restart: "no"
    environment:
      PORT: "$P2"
      CLE_ANNUAIRE: $KEY
      ADRESSE_PUBLIQUE: ""
      DELAI_RETOUR_SALON: "8"
    ports: !override
      - "127.0.0.1:$P2:$P2/udp"
  salon-3:
    restart: "no"
    environment:
      PORT: "$P3"
      CLE_ANNUAIRE: $KEY
      ADRESSE_PUBLIQUE: ""
      DELAI_RETOUR_SALON: "8"
    ports: !override
      - "127.0.0.1:$P3:$P3/udp"
EOF
	echo "  construction de l'image et démarrage (journal : $BL)"
	COMPOSE_UP=1
	if ! compose up -d --build > "$BL" 2>&1; then
		fail "docker compose up --build"; tail -20 "$BL"; return
	fi
	ok "image construite, annuaire et trois salons démarrés"
	i=0
	until [ "$(compose logs annuaire 2>/dev/null | grep -c 'salon inscrit')" -ge 3 ]; do
		i=$((i + 1)); [ $i -gt 120 ] && break; sleep 0.5
	done
	n=$(compose logs annuaire 2>/dev/null | grep -c 'salon inscrit')
	if [ "$n" -ge 3 ]; then ok "trois salons inscrits à l'annuaire avec la clé ($n)"; else fail "salons inscrits à l'annuaire : $n sur 3"; fi

	godot "$A" 150 --discover --online=127.0.0.1:$PD --name=Alice --auto-hero=archer --auto-ready=1 &
	APID=$!; track $APID
	wait_for "$A" "\[lobby\] partie rejointe" 120
	check "Alice trouve un salon par l'annuaire publié" "$A" "\[lan\] partie trouvée : .*(127.0.0.1:\($P1\|$P2\|$P3\), .*en ligne)"
	check "Alice se connecte à un salon de l'essai" "$A" "découverte : connexion à .*(127.0.0.1:\($P1\|$P2\|$P3\)"
	check "Alice entre au salon" "$A" "entré dans le salon"
	check "Alice en partie" "$A" "\[lobby\] partie rejointe : Alice"
	compose logs --no-color > "$DL" 2>&1
	check "salon : Alice seule et prête, compte à rebours de 10 s" "$DL" "tous les joueurs sont prêts : départ dans 10 s"
	check "salon : départ automatique de la partie" "$DL" "partie lancée : [0-9] contre [0-9], 1 humain(s)"
	sleep 2
	stop $APID
	PIDS=""
	i=0
	until compose logs salon-1 salon-2 salon-3 2>/dev/null | grep -q "aucun joueur depuis 8 s : retour au salon"; do
		i=$((i + 1)); [ $i -gt 80 ] && break; sleep 0.5
	done
	compose logs --no-color > "$DL" 2>&1
	check "salon : retour seul au salon après le départ d'Alice" "$DL" "aucun joueur depuis 8 s : retour au salon"
	no_errors "$DL" "$A"
	cleanup
	if docker ps -a --filter "label=com.docker.compose.project=$PROJECT" -q | grep -q . \
		|| docker network ls --filter "label=com.docker.compose.project=$PROJECT" -q | grep -q .; then
		fail "conteneurs ou réseau de l'essai encore présents"
	else
		ok "conteneurs et réseau de l'essai supprimés"
	fi
}

for s in $SCENARIOS; do
	case "$s" in
		local | docker) "scenario_$s" ;;
		*) echo "[server-test] scénario inconnu : $s (attendu : local, docker)"; FAILS=$((FAILS + 1)) ;;
	esac
done
if [ $FAILS -eq 0 ]; then echo "[server-test] OK"; exit 0; fi
echo "[server-test] ÉCHEC ($FAILS)"; exit 1
