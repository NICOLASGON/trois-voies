#!/bin/sh
# Essai des sorts en réseau, héros par héros : un hôte sans fenêtre (son héros sert de mannequin)
# et un client piloté par NetSpellTest qui lance Q W E R puis les actifs des objets, sur 127.0.0.1.
# Pour chaque essai, l'hôte vérifie les effets de jeu et le client les effets rejoués.
#
# Usage : tools/net_spell_test.sh [héros…]   (tous par défaut : archer mage barbarian hunter sniper soldier engineer vampire witch tiefling caveman clanker golem demon dragon druid mech blackknight elf hiker)
# Variables : GODOT, PORT (7350), LOG_DIR (journaux), SHOTS (dossier de captures : client avec fenêtre).

cd "$(dirname "$0")/.." || exit 2
GODOT="${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}"
PORT="${PORT:-7350}"
LOG_DIR="${LOG_DIR:-${TMPDIR:-/tmp}}"
HEROES="${*:-archer mage barbarian hunter sniper soldier engineer vampire witch tiefling caveman clanker golem demon dragon druid mech blackknight elf hiker}"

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

FAILED=""
for HERO in $HEROES; do
	HOST_LOG="$LOG_DIR/net_spell_${HERO}_host.log"
	CLIENT_LOG="$LOG_DIR/net_spell_${HERO}_client.log"
	run_limited 200 "$GODOT" --headless --path . -- --host --port="$PORT" --team-size=1 --hero=soldier --enemy="$HERO" \
		--net-spell-test > "$HOST_LOG" 2>&1 &
	HOST_PID=$!
	i=0
	until grep -q "hôte à l'écoute" "$HOST_LOG" 2>/dev/null; do
		i=$((i + 1))
		if [ $i -gt 120 ] || ! kill -0 $HOST_PID 2>/dev/null; then
			echo "[net-spell] ÉCHEC : l'hôte ne démarre pas ($HERO)"; kill $HOST_PID 2>/dev/null; FAILED="$FAILED $HERO"; continue 2
		fi
		sleep 0.5
	done
	if [ -n "$SHOTS" ]; then
		run_limited 180 "$GODOT" --path . -- --join=127.0.0.1 --port="$PORT" --name=Essai --windowed --net-spell-test \
			--net-smoke-seconds=150 --net-shots="$SHOTS" > "$CLIENT_LOG" 2>&1
	else
		run_limited 180 "$GODOT" --headless --path . -- --join=127.0.0.1 --port="$PORT" --name=Essai --net-spell-test \
			--net-smoke-seconds=150 > "$CLIENT_LOG" 2>&1
	fi
	CLIENT_CODE=$?
	wait $HOST_PID
	HOST_CODE=$?
	grep "^\[net-spell\]" "$HOST_LOG" | grep -v "prêt$" | sed 's/^/  hôte   | /'
	grep "^\[net-spell\] \(OK\|ÉCHEC\)" "$CLIENT_LOG" | sed 's/^/  client | /'
	ERRORS=$(cat "$HOST_LOG" "$CLIENT_LOG" | grep -c "SCRIPT ERROR")
	if [ "$CLIENT_CODE" -ne 0 ] || [ "$HOST_CODE" -ne 0 ] || [ "$ERRORS" -ne 0 ]; then
		echo "[net-spell] $HERO : ÉCHEC (client $CLIENT_CODE, hôte $HOST_CODE, $ERRORS erreur(s) de script)"
		FAILED="$FAILED $HERO"
	else
		echo "[net-spell] $HERO : OK"
	fi
done
if [ -z "$FAILED" ]; then
	echo "[net-spell] OK"
	exit 0
fi
echo "[net-spell] ÉCHEC :$FAILED"
exit 1
