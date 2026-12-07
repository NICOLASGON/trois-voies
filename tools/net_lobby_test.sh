#!/bin/sh
# Essais d'acceptation du salon (v3), sans fenêtre, sur cette machine :
#
#  1. salon : un hôte (format 5 contre 5, bots en renfort) et trois clients, l'un trouvé par la
#     découverte du réseau local, les deux autres par adresse IP. Deux humains par équipe, héros
#     sans doublon dans une équipe, lancement refusé tant que tous ne sont pas prêts, partie
#     complétée par 6 bots, discussion, « Rejouer » (retour de tous au salon), seconde manche.
#  2. version : un client d'une autre version est refusé (« Version différente »).
#  3. complet : un salon 1 contre 1 sans bots refuse un troisième joueur (« Partie pleine »).
#
# Usage : tools/net_lobby_test.sh [salon|version|complet ...]   (tous par défaut)
# Variables : GODOT, PORT (7360 par défaut), LOG_DIR (journaux).

cd "$(dirname "$0")/.." || exit 2
GODOT="${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}"
PORT="${PORT:-7360}"
LOG_DIR="${LOG_DIR:-${TMPDIR:-/tmp}}"
SCENARIOS="${*:-salon version complet}"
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

godot() { # godot <journal> <limite s> <arguments…> ; lancé en arrière-plan, « kill $! » arrête Godot
	log="$1"; limit="$2"; shift 2
	if command -v timeout >/dev/null 2>&1; then
		exec timeout "$limit" "$GODOT" --headless --path . -- --port="$PORT" "$@" > "$log" 2>&1
	fi
	run_limited "$limit" "$GODOT" --headless --path . -- --port="$PORT" "$@" > "$log" 2>&1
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

scenario_salon() {
	echo "[lobby-test] salon : hôte + 3 clients (1 par découverte, 2 par IP), 2 contre 2 humains complétés en 5 contre 5"
	H="$LOG_DIR/lobby_host.log"; A="$LOG_DIR/lobby_alice.log"; B="$LOG_DIR/lobby_bruno.log"; C="$LOG_DIR/lobby_chloe.log"
	rm -f "$H" "$A" "$B" "$C"
	godot "$H" 260 --host --lobby --team-size=5 --name=Hote --auto-hero=mage --auto-ready=1 --auto-launch=4 \
		--auto-end=25 --auto-replay=1 --auto-chat="Bonjour à tous" --auto-quit=240 &
	HP=$!
	if ! wait_for "$H" "découverte : à l'écoute" 60; then echo "  ÉCHEC  l'hôte n'ouvre pas son salon"; FAILS=$((FAILS + 1)); kill $HP 2>/dev/null; return; fi
	godot "$A" 260 --discover --name=Alice --auto-hero=archer --auto-ready=3 --auto-quit=240 &
	AP=$!
	wait_for "$H" "Alice (pair" 30
	godot "$B" 260 --join=127.0.0.1 --name=Bruno --auto-team --auto-hero=archer --auto-ready=3 --auto-surrender --auto-quit=240 &
	BP=$!
	wait_for "$H" "Bruno passe dans l'équipe Rouge" 30
	godot "$C" 260 --join=127.0.0.1 --name=Chloe --auto-hero=mage --auto-ready=4 --auto-quit=240 &
	CP=$!
	wait $HP; HC=$?
	wait $AP $BP $CP
	check "Alice trouve la partie par la découverte" "$A" "\[lan\] partie trouvée"
	check "Alice entre au salon" "$A" "entré dans le salon"
	check "Bruno et Chloé entrent au salon par IP" "$C" "entré dans le salon"
	check "lancement anticipé refusé (joueurs pas prêts)" "$H" "lancement anticipé refusé : .*pas encore prêt"
	check "partie lancée en 5 contre 5 : 4 humains, 6 bots" "$H" "partie lancée : 5 contre 5, 4 humain(s), 6 bot(s)"
	# Alice arrive chez les rouges (équilibrage) avec l'archère ; Bruno passe chez les rouges et voulait
	# aussi l'archère ; Chloé reste chez les bleus et voulait le mage de l'hôte : pas de doublon.
	check "Alice joue l'archère dans l'équipe rouge" "$A" "partie rejointe : Alice (archer, équipe Rouge)"
	check "Bruno change d'équipe (rouge)" "$B" "partie rejointe : Bruno ([a-z]*, équipe Rouge)"
	check "Chloé dans l'équipe bleue" "$C" "partie rejointe : Chloe ([a-z]*, équipe Bleue)"
	if grep -q "partie rejointe : Bruno (archer" "$B"; then echo "  ÉCHEC  Bruno a le même héros qu'Alice"; FAILS=$((FAILS + 1)); else echo "  OK     Bruno n'a pas l'archère d'Alice (pas de doublon)"; fi
	if grep -q "partie rejointe : Chloe (mage" "$C"; then echo "  ÉCHEC  Chloé a le même héros que l'hôte"; FAILS=$((FAILS + 1)); else echo "  OK     Chloé n'a pas le mage de l'hôte (pas de doublon)"; fi
	check "tous ont chargé la carte avant le départ" "$H" "tous les joueurs ont chargé la carte"
	check "discussion reçue par les clients" "$B" "\[chat\] Hote : Bonjour à tous"
	check "discussion en partie" "$A" "\[chat\] Hote : Bonjour à tous (en partie)"
	check "message d'équipe reçu par la coéquipière (Chloé)" "$C" "\[chat équipe\] Hote : Bonjour à tous (équipe)"
	if grep -q "Bonjour à tous (équipe)" "$A" "$B"; then echo "  ÉCHEC  message d'équipe reçu par l'équipe adverse"; FAILS=$((FAILS + 1)); else echo "  OK     message d'équipe caché à l'équipe adverse (Alice, Bruno)"; fi
	check "vote d'abandon ouvert (équipe rouge)" "$B" "vote d'abandon proposé"
	check "Rejouer : retour au salon chez les clients" "$A" "\[lobby\] retour au salon"
	check_count "deux manches lancées" "$H" "partie lancée : 5 contre 5" 2
	check "deux manches jouées par l'hôte" "$H" "2 manche(s) jouée(s)"
	[ "$HC" -eq 0 ] && echo "  OK     hôte terminé proprement" || { echo "  ÉCHEC  code de sortie de l'hôte : $HC"; FAILS=$((FAILS + 1)); }
	no_errors "$H" "$A" "$B" "$C"
}

scenario_version() {
	echo "[lobby-test] version : client d'une autre version"
	H="$LOG_DIR/lobby_v_host.log"; V="$LOG_DIR/lobby_v_client.log"
	rm -f "$H" "$V"
	godot "$H" 60 --host --lobby --team-size=2 --name=Hote --auto-quit=30 &
	HP=$!
	wait_for "$H" "hôte à l'écoute" 60
	( godot "$V" 40 --join=127.0.0.1 --name=Vieux --protocol=moba-net-0 --auto-ready --auto-quit=20 )
	kill $HP 2>/dev/null; wait $HP 2>/dev/null
	check "refus « Version différente »" "$V" "refusée ou perdue : Version différente"
	no_errors "$H" "$V"
}

scenario_complet() {
	echo "[lobby-test] complet : salon 1 contre 1 sans bots, troisième joueur"
	H="$LOG_DIR/lobby_f_host.log"; A="$LOG_DIR/lobby_f_a.log"; B="$LOG_DIR/lobby_f_b.log"
	rm -f "$H" "$A" "$B"
	godot "$H" 60 --host --lobby --team-size=1 --no-bots --name=Hote --auto-quit=40 &
	HP=$!
	wait_for "$H" "hôte à l'écoute" 60
	godot "$A" 60 --join=127.0.0.1 --name=Alice --auto-quit=30 &
	AP=$!
	wait_for "$H" "Alice (pair" 30
	( godot "$B" 40 --join=127.0.0.1 --name=Bruno --auto-quit=20 )
	kill $HP $AP 2>/dev/null; wait $HP $AP 2>/dev/null
	check "Alice entre au salon" "$A" "entré dans le salon"
	check "refus « Partie pleine »" "$B" "refusée ou perdue : Partie pleine"
	no_errors "$H" "$A" "$B"
}

for s in $SCENARIOS; do
	"scenario_$s"
	PORT=$((PORT + 1))
done
if [ $FAILS -eq 0 ]; then echo "[lobby-test] OK"; exit 0; fi
echo "[lobby-test] ÉCHEC ($FAILS)"; exit 1
