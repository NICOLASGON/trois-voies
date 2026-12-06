#!/bin/sh
# Test de fumée du multijoueur : un hôte sans fenêtre et un client sans fenêtre piloté par
# NetSmokeDriver (--net-bot), sur 127.0.0.1. Le client se déplace, tue un sbire, meurt sous une
# tour puis réapparaît ; l'hôte compare la position affichée et les PV lus par le client avec
# son propre état. Sortie : « [net-smoke] OK » et code 0, sinon « [net-smoke] ÉCHEC » et code 1.
#
# Usage : tools/net_smoke.sh [durée max en secondes, 180 par défaut]
# Variables : GODOT (chemin de l'exécutable), PORT (7350 par défaut), LOG_DIR (journaux).

cd "$(dirname "$0")/.." || exit 2
GODOT="${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}"
PORT="${PORT:-7350}"
SECONDS_MAX="${1:-180}"
LOG_DIR="${LOG_DIR:-${TMPDIR:-/tmp}}"
HOST_LOG="$LOG_DIR/net_smoke_host.log"
CLIENT_LOG="$LOG_DIR/net_smoke_client.log"
LIMIT=$((SECONDS_MAX + 60))

# timeout (coreutils) s'il existe, sinon gtimeout, sinon une minuterie en shell.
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

echo "[net-smoke] hôte : port $PORT, journal $HOST_LOG"
run_limited "$LIMIT" "$GODOT" --headless --path . -- --host --port="$PORT" --team-size=1 --hero=mage --enemy=soldier \
	--net-smoke --net-stats > "$HOST_LOG" 2>&1 &
HOST_PID=$!

# Attend que l'hôte écoute (au plus 60 s : import et construction de la carte).
i=0
until grep -q "hôte à l'écoute" "$HOST_LOG" 2>/dev/null; do
	i=$((i + 1))
	if [ $i -gt 120 ] || ! kill -0 $HOST_PID 2>/dev/null; then
		echo "[net-smoke] ÉCHEC : l'hôte ne démarre pas"; tail -20 "$HOST_LOG"; kill $HOST_PID 2>/dev/null; exit 1
	fi
	sleep 0.5
done

echo "[net-smoke] client : journal $CLIENT_LOG"
run_limited "$LIMIT" "$GODOT" --headless --path . -- --join=127.0.0.1 --port="$PORT" --name=Fumee --net-bot \
	--net-smoke-seconds="$SECONDS_MAX" --net-stats > "$CLIENT_LOG" 2>&1
CLIENT_CODE=$?
wait $HOST_PID
HOST_CODE=$?

grep "^\[net-smoke\]\|^\[net\]" "$HOST_LOG" | sed 's/^/  hôte   | /'
grep "^\[net-smoke\]\|^\[net\]" "$CLIENT_LOG" | sed 's/^/  client | /'
ERRORS=$(cat "$HOST_LOG" "$CLIENT_LOG" | grep -c "SCRIPT ERROR")
if [ "$CLIENT_CODE" -eq 0 ] && [ "$HOST_CODE" -eq 0 ] && [ "$ERRORS" -eq 0 ]; then
	echo "[net-smoke] OK"
	exit 0
fi
echo "[net-smoke] ÉCHEC (client $CLIENT_CODE, hôte $HOST_CODE, $ERRORS erreur(s) de script)"
exit 1
