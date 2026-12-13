# syntax=docker/dockerfile:1
#
# Serveur dédié « Trois Voies » : une seule image pour deux rôles.
#   - salon     : un processus Godot headless qui héberge une partie sur un port UDP ;
#   - annuaire  : le même binaire, qui liste les salons pour les clients.
# Le rôle et les réglages passent par des variables d'environnement (voir docker/entrypoint.sh).
#
# Construction (multi-architecture, arm64 et amd64) :
#   docker build -t troisvoies-serveur .
#   docker buildx build --platform linux/amd64,linux/arm64 -t troisvoies-serveur .

ARG GODOT_VERSION=4.7.2
ARG DEBIAN_IMAGE=debian:bookworm-slim

# --- Étape 1 : téléchargement de l'éditeur Godot officiel ---------------------------------
FROM ${DEBIAN_IMAGE} AS telechargement
ARG GODOT_VERSION
ARG TARGETARCH
ARG DEBIAN_FRONTEND=noninteractive
RUN apt-get update \
 && apt-get install -y --no-install-recommends ca-certificates curl unzip \
 && rm -rf /var/lib/apt/lists/*
RUN set -eu; \
    case "${TARGETARCH:-$(dpkg --print-architecture)}" in \
      amd64) suffixe=x86_64 ;; \
      arm64) suffixe=arm64 ;; \
      *) echo "Architecture non prise en charge : ${TARGETARCH}" >&2; exit 1 ;; \
    esac; \
    nom="Godot_v${GODOT_VERSION}-stable_linux.${suffixe}"; \
    curl -fsSL --retry 3 -o /tmp/godot.zip \
      "https://github.com/godotengine/godot/releases/download/${GODOT_VERSION}-stable/${nom}.zip"; \
    unzip -q /tmp/godot.zip -d /tmp/godot; \
    install -m 0755 "/tmp/godot/${nom}" /usr/local/bin/godot; \
    rm -rf /tmp/godot /tmp/godot.zip; \
    /usr/local/bin/godot --headless --version

# --- Base commune : Debian minimal, tini et un utilisateur non root ------------------------
FROM ${DEBIAN_IMAGE} AS base
ARG DEBIAN_FRONTEND=noninteractive
RUN apt-get update \
 && apt-get install -y --no-install-recommends tini ca-certificates libfontconfig1 \
 && rm -rf /var/lib/apt/lists/* \
 && groupadd --system --gid 1000 jeu \
 && useradd --system --uid 1000 --gid jeu --create-home --home-dir /home/jeu --shell /usr/sbin/nologin jeu
COPY --from=telechargement /usr/local/bin/godot /usr/local/bin/godot

# --- Étape 2 : import des ressources (génère .godot/) --------------------------------------
FROM base AS import
COPY --chown=jeu:jeu . /jeu
USER jeu
# Le premier passage de --import sort parfois en erreur alors que l'import a abouti (classes
# globales découvertes en cours de route). On relance une fois si besoin, puis on vérifie le
# résultat réel : la construction échoue si le cache des classes ou les ressources importées
# sont absents.
RUN set -u; \
    godot --headless --path /jeu --import || echo "Premier passage d'import en erreur ($?), nouvel essai." >&2; \
    if [ ! -s /jeu/.godot/global_script_class_cache.cfg ] || [ -z "$(ls -A /jeu/.godot/imported 2>/dev/null)" ]; then \
      godot --headless --path /jeu --import || echo "Second passage d'import en erreur ($?)." >&2; \
    fi; \
    test -s /jeu/.godot/global_script_class_cache.cfg \
      || { echo "ÉCHEC : .godot/global_script_class_cache.cfg absent après l'import" >&2; exit 1; }; \
    test -n "$(ls -A /jeu/.godot/imported 2>/dev/null)" \
      || { echo "ÉCHEC : .godot/imported vide ou absent après l'import" >&2; exit 1; }; \
    echo "Import terminé : $(ls /jeu/.godot/imported | wc -l) fichiers importés."

# --- Étape finale : image d'exécution -------------------------------------------------------
FROM base
ARG GODOT_VERSION
LABEL org.opencontainers.image.title="Trois Voies, serveur dédié" \
      org.opencontainers.image.description="Salon de jeu ou annuaire de salons (Godot ${GODOT_VERSION} headless)"
# Le projet importé seul (sans les caches de l'utilisateur de l'étape d'import).
COPY --from=import --chown=jeu:jeu /jeu /jeu
COPY --chmod=0755 docker/entrypoint.sh /usr/local/bin/entrypoint.sh
ENV GODOT_VERSION=${GODOT_VERSION} \
    ROLE=salon \
    PORT=7350 \
    PORT_ANNUAIRE=7351
USER jeu
WORKDIR /home/jeu
# 7350 : port de jeu par défaut d'un salon ; 7351 : annuaire.
EXPOSE 7350/udp 7351/udp
# tini relaie SIGTERM au jeu et récolte les processus : « docker stop » rend la main tout de suite.
ENTRYPOINT ["/usr/bin/tini", "--", "/usr/local/bin/entrypoint.sh"]
CMD []
