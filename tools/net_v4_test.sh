#!/bin/sh
# Essais d'acceptation de la v4 du multijoueur, sans fenêtre (sauf captures), sur 127.0.0.1 :
#
#  audit      salon 3 contre 3, hôte --dedicated, 3 clients pilotés (NetSmokeDriver) avec --net-audit :
#             aucune position ennemie hors de la vue envoyée ni reçue, drapeaux « caché » envoyés,
#             attaque d'une unité cachée refusée.
#  reconnect  un client coupe sa liaison (« Connexion perdue ») et se reconnecte seul ; puis il est tué,
#             un bot reprend son héros, la pause automatique expire, et le client relancé (même nom, jeton
#             de settings.cfg) retrouve son héros, son or et ses objets. Un observateur voit l'annonce.
#  pause      l'hôte met en pause : Game.time figé chez l'hôte et le client, reprise sans dérive ; pause
#             demandée par le client ; pause automatique à son départ, levée seule.
#  lag        test de fumée avec 120 ms de délai (dans chaque sens), 20 ms de gigue et 5 % de pertes.
#  bandwidth  5 contre 5 de fin de partie (niveau 16, six objets) et 3 clients : débit reçu par client
#             < 40 Ko/s, aucun morceau d'instantané ni paquet d'état privé > 1 200 octets.
#  lobby      réglages de l'hôte au salon (format, bots) et expulsion d'un joueur.
#
# Usage : tools/net_v4_test.sh [audit|reconnect|pause|lag|bandwidth|lobby ...]   (tous par défaut)
# Variables : GODOT, PORT (7370 par défaut), LOG_DIR (journaux), SHOTS (dossier : captures v4_*.png,
# l'observateur et le client de la pause ont alors une fenêtre).

cd "$(dirname "$0")/.." || exit 2
GODOT="${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}"
PORT="${PORT:-7370}"
LOG_DIR="${LOG_DIR:-${TMPDIR:-/tmp}}"
SCENARIOS="${*:-audit reconnect pause lag bandwidth lobby}"
FAILS=0

run_limited() {
	limit="$1"; shift
	if command -v timeout >/dev/null 2>&1; then timeout "$limit" "$@"
	elif command -v gtimeout >/dev/null 2>&1; then gtimeout "$limit" "$@"
	else
		"$@" & pid=$!
		( sleep "$limit"; kill "$pid" 2>/dev/null ) & watchdog=$!
		wait "$pid"; code=$?
		kill "$watchdog" 2>/dev/null
		return $code
	fi
}

godot() { # godot <journal> <limite s> <arguments…> (sans fenêtre)
	log="$1"; limit="$2"; shift 2
	run_limited "$limit" "$GODOT" --headless --path . -- --port="$PORT" "$@" > "$log" 2>&1
}

godot_win() { # godot_win <journal> <limite s> <arguments…> : avec fenêtre si SHOTS est défini
	log="$1"; limit="$2"; shift 2
	if [ -n "$SHOTS" ]; then
		run_limited "$limit" "$GODOT" --path . -- --port="$PORT" --windowed --net-v4-shots="$SHOTS" "$@" > "$log" 2>&1
	else
		run_limited "$limit" "$GODOT" --headless --path . -- --port="$PORT" "$@" > "$log" 2>&1
	fi
}

wait_for() { # wait_for <journal> <motif> <secondes>
	i=0
	until grep -q "$2" "$1" 2>/dev/null; do
		i=$((i + 1))
		[ $i -gt $(($3 * 2)) ] && return 1
		sleep 0.5
	done
	return 0
}

check() { # check <libellé> <journal> <motif>
	if grep -q "$3" "$2" 2>/dev/null; then
		echo "  OK     $1"
	else
		echo "  ÉCHEC  $1"
		FAILS=$((FAILS + 1))
	fi
}

check_count() { # check_count <libellé> <journal> <motif> <nombre minimal>
	n=$(grep -c "$3" "$2" 2>/dev/null)
	if [ "$n" -ge "$4" ]; then
		echo "  OK     $1 ($n)"
	else
		echo "  ÉCHEC  $1 ($n, attendu au moins $4)"
		FAILS=$((FAILS + 1))
	fi
}

no_errors() {
	n=$(cat "$@" | grep -c "SCRIPT ERROR")
	if [ "$n" -eq 0 ]; then echo "  OK     aucune SCRIPT ERROR"; else echo "  ÉCHEC  $n SCRIPT ERROR"; FAILS=$((FAILS + 1)); grep -h -A2 "SCRIPT ERROR" "$@" | head -20; fi
}

show() { # show <journal> <préfixe> : lignes utiles d'un journal
	grep "^\[net-v4\]\|^\[net-audit\]\|^\[pause\]\|^\[net-smoke\] \(OK\|ÉCHEC\|client\)" "$1" | sed "s/^/    $2 | /"
}

scenario_audit() {
	echo "[v4-test] audit : salon 3 contre 3 (hôte --dedicated), 3 clients pilotés, --net-audit"
	H="$LOG_DIR/v4_audit_host.log"; A="$LOG_DIR/v4_audit_alice.log"; B="$LOG_DIR/v4_audit_bruno.log"; C="$LOG_DIR/v4_audit_chloe.log"
	rm -f "$H" "$A" "$B" "$C"
	godot "$H" 320 --host --lobby --dedicated --team-size=3 --name=Hote --auto-launch=3 --auto-quit=300 \
		--net-audit --net-autopause=0 --net-v4-test=audit --net-v4-seconds=300 --net-stats &
	HP=$!
	if ! wait_for "$H" "hôte à l'écoute" 60; then echo "  ÉCHEC  l'hôte ne démarre pas"; FAILS=$((FAILS + 1)); kill $HP 2>/dev/null; return; fi
	for who in Alice:archer:"$A" Bruno:mage:"$B" Chloe:hunter:"$C"; do
		n=$(echo "$who" | cut -d: -f1); hero=$(echo "$who" | cut -d: -f2); log=$(echo "$who" | cut -d: -f3)
		godot "$log" 300 --join=127.0.0.1 --name="$n" --auto-hero="$hero" --auto-ready=2 --auto-quit=290 \
			--net-bot --net-smoke-seconds=240 --net-audit --net-v4-test=audit --net-v4-seconds=290 --net-stats &
		sleep 2
	done
	wait
	show "$H" "hôte "
	for l in "$A" "$B" "$C"; do show "$l" "client"; done
	check "partie 3 contre 3 lancée (3 humains, 3 bots, hôte sans héros)" "$H" "partie lancée : 3 contre 3, 3 humain(s), 3 bot(s)"
	check "aucune position ennemie envoyée hors de la vue" "$H" "OK    aucune position ennemie envoyée"
	check "positions reçues par les clients toutes dans la vue" "$H" "OK    positions ennemies reçues"
	check "drapeaux « caché » envoyés" "$H" "OK    drapeaux « caché »"
	check "morceaux d'instantané <= 1 200 octets" "$H" "OK    plus gros morceau"
	check_count "clients : test de fumée réussi (positions, PV, commandes)" "$A" "^\[net-smoke\] OK" 1
	check_count "Bruno : test de fumée réussi" "$B" "^\[net-smoke\] OK" 1
	check_count "Chloé : test de fumée réussi" "$C" "^\[net-smoke\] OK" 1
	n=$(cat "$A" "$B" "$C" | grep -c "OK    attaque d'une unité cachée refusée")
	if [ "$n" -ge 1 ]; then echo "  OK     attaque d'une unité cachée refusée ($n client(s))"; else echo "  ÉCHEC  aucune attaque d'unité cachée refusée"; FAILS=$((FAILS + 1)); fi
	check "verdict de l'hôte" "$H" "^\[net-v4\] audit : OK"
	no_errors "$H" "$A" "$B" "$C"
}

scenario_reconnect() {
	echo "[v4-test] reconnect : coupure et reconnexion automatique, puis client tué et relancé (jeton)"
	H="$LOG_DIR/v4_rc_host.log"; O="$LOG_DIR/v4_rc_observer.log"; R1="$LOG_DIR/v4_rc_remi1.log"; R2="$LOG_DIR/v4_rc_remi2.log"
	STATE="$LOG_DIR/v4_rc_state.json"
	rm -f "$H" "$O" "$R1" "$R2" "$STATE"
	godot "$H" 260 --host --team-size=2 --hero=mage --enemy=soldier --name=Hote --net-autopause=8 \
		--net-v4-test=reconnect --net-v4-seconds=240 &
	HP=$!
	if ! wait_for "$H" "hôte à l'écoute" 60; then echo "  ÉCHEC  l'hôte ne démarre pas"; FAILS=$((FAILS + 1)); kill $HP 2>/dev/null; return; fi
	godot "$R1" 150 --join=127.0.0.1 --name=Remi --net-v4-test=reconnect --net-v4-state="$STATE" --net-v4-seconds=140 &
	wait_for "$H" "Remi (pair" 60
	godot_win "$O" 220 --join=127.0.0.1 --name=Olga --net-v4-test=observer --net-v4-seconds=200 &
	OP=$!
	if wait_for "$R1" "prêt à être coupé" 120; then
		sleep 1
		pkill -9 -f -- "--name=Remi" 2>/dev/null
		echo "  (client Remi tué)"
		wait_for "$H" "fin de la pause automatique" 40
		sleep 6 # le bot joue le héros
		godot "$R2" 100 --join=127.0.0.1 --name=Remi --net-v4-test=rejoin --net-v4-state="$STATE" --net-v4-seconds=90
	else
		echo "  ÉCHEC  le client n'atteint pas l'étape de la coupure"; FAILS=$((FAILS + 1))
	fi
	wait $OP
	wait $HP
	show "$H" "hôte "
	show "$R1" "Remi 1"
	show "$R2" "Remi 2"
	show "$O" "Olga  "
	check "un bot reprend le héros du client parti" "$H" "un bot reprend"
	check "place gardée pour la reconnexion" "$H" "place de Remi gardée pour une reconnexion"
	check "pause automatique à la déconnexion" "$H" "\[pause\] partie en pause par Remi (déconnexion"
	check "reconnexion automatique depuis « Connexion perdue » (même héros, or, objets)" "$R1" "OK    reconnexion automatique"
	check_count "reconnexions par jeton acceptées" "$H" "Remi s'est reconnecté·e (pair [0-9]*, jeton)" 2
	check_count "état identique chez l'hôte et le client après chaque reconnexion" "$H" "OK    état du héros reconnecté identique" 2
	check "pause automatique levée seule (client absent)" "$H" "fin de la pause automatique"
	check "client relancé : partie reprise après reconnexion" "$R2" "partie rejointe : Remi .*après reconnexion"
	check "client relancé : même héros, objets conservés" "$R2" "OK    relancé avec le même jeton"
	check "annonce « Remi s'est reconnecté·e » chez un autre joueur" "$O" "annonce de reconnexion reçue"
	check "verdict de l'hôte" "$H" "^\[net-v4\] reconnect : OK"
	no_errors "$H" "$O" "$R1" "$R2"
}

scenario_pause() {
	echo "[v4-test] pause : pause de l'hôte, pause demandée par le client, pause automatique"
	H="$LOG_DIR/v4_pause_host.log"; C="$LOG_DIR/v4_pause_client.log"
	rm -f "$H" "$C"
	godot "$H" 160 --host --team-size=1 --hero=mage --enemy=soldier --name=Hote --net-autopause=4 \
		--net-v4-test=pause --net-v4-seconds=140 &
	HP=$!
	if ! wait_for "$H" "hôte à l'écoute" 60; then echo "  ÉCHEC  l'hôte ne démarre pas"; FAILS=$((FAILS + 1)); kill $HP 2>/dev/null; return; fi
	godot_win "$C" 140 --join=127.0.0.1 --name=Paula --net-v4-test=pause --net-v4-seconds=120
	wait $HP
	show "$H" "hôte  "
	show "$C" "client"
	check "hôte : Game.time figé et héros immobiles pendant la pause" "$H" "OK    hôte : Game.time figé"
	check "client : Game.time et position figés pendant la pause" "$C" "OK    client : Game.time et position figés"
	check "client : pas de dérive de l'horloge à la reprise" "$C" "OK    client : pas de dérive"
	check "client : Game.time reprend où il s'était figé" "$C" "OK    client : Game.time reprend"
	check "pause demandée par le client accordée" "$C" "OK    pause demandée par le client accordée"
	check "reprise demandée par le client" "$C" "OK    reprise accordée"
	check "pause automatique au départ du client" "$H" "OK    pause automatique à la déconnexion"
	check "pause automatique levée seule" "$H" "OK    pause automatique levée seule"
	check "verdict du client" "$C" "^\[net-v4\] pause : OK"
	check "verdict de l'hôte" "$H" "^\[net-v4\] pause : OK"
	no_errors "$H" "$C"
}

scenario_lag() {
	echo "[v4-test] lag : test de fumée à 120 ms (chaque sens), 20 ms de gigue, 5 % de pertes"
	H="$LOG_DIR/v4_lag_host.log"; C="$LOG_DIR/v4_lag_client.log"
	rm -f "$H" "$C"
	godot "$H" 300 --host --team-size=1 --hero=mage --enemy=soldier --net-autopause=0 --net-smoke --net-stats &
	HP=$!
	if ! wait_for "$H" "hôte à l'écoute" 60; then echo "  ÉCHEC  l'hôte ne démarre pas"; FAILS=$((FAILS + 1)); kill $HP 2>/dev/null; return; fi
	godot "$C" 280 --join=127.0.0.1 --name=Lent --net-bot --net-smoke-seconds=240 --net-lag=120 --net-jitter=20 --net-loss=5 --net-stats
	CC=$?
	wait $HP
	HC=$?
	grep "^\[net-smoke\]\|conditions simulées\|^\[net-stats\] client" "$C" | tail -8 | sed "s/^/    client | /"
	grep "^\[net-smoke\] hôte" "$H" | sed "s/^/    hôte   | /"
	check "conditions simulées actives" "$C" "conditions simulées : délai 120 ms, gigue 20 ms, pertes 5.0 %"
	check "client : positions, PV et commandes cohérents (fumée OK)" "$C" "^\[net-smoke\] OK"
	check "hôte : écarts de position et de PV dans les tolérances" "$H" "^\[net-smoke\] hôte OK"
	[ "$CC" -eq 0 ] && [ "$HC" -eq 0 ] && echo "  OK     codes de sortie" || { echo "  ÉCHEC  codes de sortie (client $CC, hôte $HC)"; FAILS=$((FAILS + 1)); }
	no_errors "$H" "$C"
}

scenario_bandwidth() {
	echo "[v4-test] bandwidth : 5 contre 5 de fin de partie, 3 clients"
	H="$LOG_DIR/v4_bw_host.log"
	rm -f "$H" "$LOG_DIR"/v4_bw_client*.log
	godot "$H" 260 --host --team-size=5 --name=Hote --net-autopause=0 --net-stats --net-v4-test=bandwidth --net-v4-seconds=240 &
	HP=$!
	if ! wait_for "$H" "hôte à l'écoute" 60; then echo "  ÉCHEC  l'hôte ne démarre pas"; FAILS=$((FAILS + 1)); kill $HP 2>/dev/null; return; fi
	for k in 1 2 3; do
		godot "$LOG_DIR/v4_bw_client$k.log" 200 --join=127.0.0.1 --name="Bande$k" --net-bot --net-smoke-seconds=150 --net-stats &
		sleep 2
	done
	wait
	grep "^\[net-v4\]\|^\[net-stats\]" "$H" | tail -4 | sed "s/^/    hôte   | /"
	check "morceaux d'instantané <= 1 200 octets" "$H" "OK    plus gros morceau"
	check "paquets d'état privé <= 1 200 octets" "$H" "OK    plus gros paquet d'état privé"
	MAX=0
	for k in 1 2 3; do
		L="$LOG_DIR/v4_bw_client$k.log"
		# débit reçu sur chaque fenêtre de 5 s (sauf la première : chargement), et moyenne
		peak=$(grep "^\[net-stats\] client" "$L" | tail -n +2 | sed 's/.*reçus \([0-9.]*\) Ko\/s.*/\1/' | sort -n | tail -1)
		avg=$(grep "reçu en moyenne" "$L" | sed 's/.*reçu en moyenne \([0-9.]*\) Ko\/s.*/\1/')
		echo "    client $k | pic sur 5 s : ${peak:-?} Ko/s, moyenne : ${avg:-?} Ko/s"
		MAX=$(echo "$MAX ${peak:-999}" | awk '{ print ($2 > $1) ? $2 : $1 }')
	done
	if echo "$MAX" | awk '{ exit !($1 < 40) }'; then echo "  OK     débit reçu par client < 40 Ko/s (pic $MAX Ko/s)"; else echo "  ÉCHEC  débit reçu par client : pic $MAX Ko/s"; FAILS=$((FAILS + 1)); fi
	check "verdict de l'hôte" "$H" "^\[net-v4\] bandwidth : OK"
	no_errors "$H" "$LOG_DIR"/v4_bw_client*.log
}

scenario_lobby() {
	echo "[v4-test] lobby : réglages de l'hôte (format, bots) et expulsion d'un joueur"
	H="$LOG_DIR/v4_lobby_host.log"; A="$LOG_DIR/v4_lobby_alice.log"; I="$LOG_DIR/v4_lobby_intrus.log"
	rm -f "$H" "$A" "$I"
	godot "$H" 60 --host --lobby --team-size=2 --name=Hote --auto-hero=mage --auto-settings=3,0 --auto-kick=Intrus --auto-quit=30 &
	HP=$!
	if ! wait_for "$H" "hôte à l'écoute" 60; then echo "  ÉCHEC  l'hôte ne démarre pas"; FAILS=$((FAILS + 1)); kill $HP 2>/dev/null; return; fi
	godot "$A" 50 --join=127.0.0.1 --name=Alice --auto-hero=archer --auto-quit=25 &
	AP=$!
	wait_for "$H" "Alice (pair" 30
	godot "$I" 40 --join=127.0.0.1 --name=Intrus --auto-quit=20
	wait $HP $AP
	check "hôte : format et bots changés depuis le salon" "$H" "\[lobby\] réglages : 3 contre 3, sans bots"
	check "client : réglages de l'hôte reçus" "$A" "\[lobby\] réglages de l'hôte : 3 contre 3, sans bots"
	check "hôte : joueur expulsé" "$H" "Intrus est expulsé·e par l'hôte"
	check "client expulsé : motif affiché" "$I" "refusée ou perdue : Expulsé·e du salon par l'hôte"
	check "les autres voient l'expulsion" "$A" "Intrus a été expulsé·e du salon"
	no_errors "$H" "$A" "$I"
}

for s in $SCENARIOS; do
	"scenario_$s"
	PORT=$((PORT + 1))
done
if [ $FAILS -eq 0 ]; then echo "[v4-test] OK"; exit 0; fi
echo "[v4-test] ÉCHEC ($FAILS)"; exit 1
