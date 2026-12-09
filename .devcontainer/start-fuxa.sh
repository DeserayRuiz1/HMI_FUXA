#!/usr/bin/env bash
set -Eeuo pipefail

LOG_FILE="/tmp/hmi-fuxa-startup.log"
exec > >(tee "$LOG_FILE") 2>&1

export TZ=America/Los_Angeles

log() {
    echo "[$(date '+%Y-%m-%d %H:%M:%S %Z')] $*"
}

cd "$(dirname "${BASH_SOURCE[0]}")/.."

echo ""
echo "=========================================="
echo "       WATER SCADA - FUXA STARTUP"
echo ""
echo "PLEASE WAIT WHILE THE TERMINAL CONFIGURES..."
echo "Initializing Water SCADA environment..."
echo "=========================================="

log "Checking Docker..."

DOCKER_READY=false

for attempt in {1..30}; do
    if docker info >/dev/null 2>&1; then
        DOCKER_READY=true
        break
    fi
    sleep 2
done

if [[ "$DOCKER_READY" != "true" ]]; then
    log "ERROR: Docker is not available."
    exit 1
fi

log "Docker is ready."
log "Validating Docker Compose..."

docker compose config --quiet

log "Starting FUXA..."
docker compose up -d

log "Waiting for FUXA web interface..."

READY=false

for attempt in {1..60}; do
    RESPONSE=$(curl -sS -o /dev/null -w "%{http_code}" \
        --max-time 3 http://127.0.0.1:1881/ 2>/dev/null || true)

    if [[ "$RESPONSE" == "200" ]]; then
        READY=true
        break
    fi

    if (( attempt % 5 == 0 )); then
        log "FUXA is still starting..."
    fi

    sleep 2
done

if [[ "$READY" != "true" ]]; then
    log "ERROR: FUXA did not become ready."
    docker compose logs --tail=40 fuxa || true
    exit 1
fi

log "SUCCESS: FUXA returned HTTP 200."

# Allow Codespaces port forwarding to settle.
log "Allowing port forwarding to initialize..."
sleep 4

SCADA_URL=""

if [[ -n "${CODESPACE_NAME:-}" ]]; then
    SCADA_URL="https://${CODESPACE_NAME}-1881.app.github.dev"

    if [[ -n "${BROWSER:-}" ]]; then
        log "Opening Water SCADA in your browser..."

        if "$BROWSER" "$SCADA_URL"; then
            log "Browser opening requested successfully."
        else
            log "WARNING: Browser could not be opened."
            log "Open manually: $SCADA_URL"
        fi
    else
        log "Browser launcher unavailable."
        log "Open manually: $SCADA_URL"
    fi
else
    log "Codespace URL unavailable."
fi

echo ""
echo "=========================================="
echo "       WATER SCADA SYSTEM READY"
echo "=========================================="
log "FUXA is running on port 1881."
log "Startup log: $LOG_FILE"
echo "=========================================="

echo ""
echo "=========================================="
echo "       WATER SCADA - AVAILABLE COMMANDS"
echo "=========================================="
echo ""
echo "1. SAVE AND PUSH UPDATES TO GITHUB"
echo "   bash scripts/push-to-main.sh"
echo ""
echo "2. RESTART FUXA"
echo "   bash scripts/restart-fuxa.sh"
echo ""
echo "3. VIEW STARTUP LOG"
echo "   tail -f /tmp/hmi-fuxa-startup.log"
echo ""
echo "=========================================="
echo "       WATER SCADA - SYSTEM ONLINE"
echo "=========================================="
