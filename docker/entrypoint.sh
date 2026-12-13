#!/bin/sh
# Point d'entrée de l'image « Trois Voies » : traduit les variables d'environnement en
# arguments du jeu, puis remplace ce shell par Godot (exec), pour que tini lui relaie les signaux.
#
# Variables :
#   ROLE                salon (par défaut) | annuaire | brut
#   NOM                 nom du salon affiché dans l'annuaire (salon)
#   PORT                port UDP de jeu du salon (7350)
#   FORMAT              joueurs par équipe, de 1 à 5 (5)
#   BOTS                1 : des bots complètent les équipes ; 0 : pas de bots (1)
#   ANNUAIRE            hôte[:port] de l'annuaire où inscrire le salon (vide : pas d'inscription)
#   ADRESSE_PUBLIQUE    adresse que l'annuaire donnera aux clients pour joindre ce salon
#   PORT_PUBLIC         port que l'annuaire donnera aux clients (si différent de PORT)
#   CLE_ANNUAIRE        clé partagée entre l'annuaire et les salons
#   DELAI_RETOUR_SALON  secondes d'inactivité avant le retour au salon (--idle-reset)
#   PORT_ANNUAIRE       port UDP de l'annuaire (7351)
#
# Les arguments donnés à « docker run IMAGE … » sont passés tels quels au jeu, après ceux
# déduits des variables (ils l'emportent donc en cas de doublon).
# ROLE=brut, ou un premier argument « --host » / « --join=… », ne passe QUE ces arguments :
#   docker run --rm -p 7350:7350/udp troisvoies-serveur --host --lobby --dedicated --port=7350
# Un premier argument qui ne commence pas par « - » est exécuté comme une commande (ex. : sh).
set -eu

GODOT=${GODOT:-/usr/local/bin/godot}
PROJET=${PROJET:-/jeu}

erreur() {
	echo "entrypoint : $*" >&2
	exit 64
}

entier() { # entier VALEUR MIN MAX NOM
	case "$1" in
		'' | *[!0-9]*) erreur "$4 doit être un entier (reçu : « $1 »)" ;;
	esac
	if [ "$1" -lt "$2" ] || [ "$1" -gt "$3" ]; then
		erreur "$4 doit être compris entre $2 et $3 (reçu : $1)"
	fi
}

# Commande arbitraire (débogage) : docker run -it IMAGE sh
if [ $# -gt 0 ]; then
	case "$1" in
		-*) ;;
		*) exec "$@" ;;
	esac
fi

ROLE=${ROLE:-salon}
if [ $# -gt 0 ]; then
	case "$1" in
		--host | --join=*) ROLE=brut ;;
	esac
fi

case "$ROLE" in
	salon | serveur | server)
		PORT=${PORT:-7350}
		FORMAT=${FORMAT:-5}
		BOTS=${BOTS:-1}
		NOM=${NOM:-Salon Trois Voies}
		entier "$PORT" 1024 65535 PORT
		entier "$FORMAT" 1 5 FORMAT
		# Les arguments sont ajoutés en tête, du dernier au premier, devant ceux de docker run.
		if [ -n "${DELAI_RETOUR_SALON:-}" ]; then
			entier "$DELAI_RETOUR_SALON" 0 86400 DELAI_RETOUR_SALON
			set -- "--idle-reset=$DELAI_RETOUR_SALON" "$@"
		fi
		if [ -n "${CLE_ANNUAIRE:-}" ]; then
			set -- "--directory-key=$CLE_ANNUAIRE" "$@"
		fi
		if [ -n "${PORT_PUBLIC:-}" ]; then
			entier "$PORT_PUBLIC" 1 65535 PORT_PUBLIC
			set -- "--public-port=$PORT_PUBLIC" "$@"
		fi
		if [ -n "${ADRESSE_PUBLIQUE:-}" ]; then
			set -- "--public-address=$ADRESSE_PUBLIQUE" "$@"
		fi
		if [ -n "${ANNUAIRE:-}" ]; then
			set -- "--register=$ANNUAIRE" "$@"
		fi
		case "$BOTS" in
			1 | oui | true | yes) ;;
			0 | non | false | no) set -- "--no-bots" "$@" ;;
			*) erreur "BOTS doit valoir 1 ou 0 (reçu : « $BOTS »)" ;;
		esac
		set -- --server "--name=$NOM" "--port=$PORT" "--team-size=$FORMAT" "$@"
		echo "entrypoint : salon « $NOM », port UDP $PORT, $FORMAT contre $FORMAT"
		;;
	annuaire | directory)
		PORT_ANNUAIRE=${PORT_ANNUAIRE:-7351}
		entier "$PORT_ANNUAIRE" 1024 65535 PORT_ANNUAIRE
		if [ -n "${CLE_ANNUAIRE:-}" ]; then
			set -- "--directory-key=$CLE_ANNUAIRE" "$@"
		fi
		set -- "--directory=$PORT_ANNUAIRE" "$@"
		echo "entrypoint : annuaire, port UDP $PORT_ANNUAIRE"
		;;
	brut | raw)
		;;
	*)
		erreur "ROLE inconnu : « $ROLE » (attendu : salon, annuaire ou brut)"
		;;
esac

exec "$GODOT" --headless --path "$PROJET" -- "$@"
