#!/usr/bin/env bash
set -Eeuo pipefail

export TZ=America/Los_Angeles

log() {
    echo "[$(date '+%Y-%m-%d %H:%M:%S %Z')] $*"
}

cd "$(git rev-parse --show-toplevel)"

echo ""
echo "=========================================="
echo "       WATER SCADA - RESTART FUXA"
echo "PLEASE WAIT WHILE FUXA RESTARTS..."
echo "=========================================="

# Protect uncommitted database changes.
DB_CHANGES="$(git status --porcelain -- fuxa/appdata fuxa/db)"

if [[ -n "$DB_CHANGES" ]]; then
    log "ERROR: Uncommitted database changes detected."
    log "Back them up first using:"
    log "bash scripts/push-to-main.sh"
    exit 1
fi

log "Validating Docker Compose..."
docker compose config --quiet

RUNNING="$(docker compose ps --services --filter status=running 2>/dev/null || true)"

if grep -Fxq "fuxa" <<< "$RUNNING"; then
    log "Stopping existing FUXA instance..."
    docker compose stop fuxa
else
    log "FUXA is already stopped."
fi

log "Starting FUXA using the standard startup sequence..."

exec bash .devcontainer/start-fuxa.sh
