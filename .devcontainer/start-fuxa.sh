#!/usr/bin/env bash
set -Eeuo pipefail

LOG_FILE="/tmp/hmi-fuxa-startup.log"

exec > >(tee "$LOG_FILE") 2>&1

log() {
    echo "[$(date '+%H:%M:%S')] $*"
}

PROJECT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$PROJECT_DIR"

echo ""
echo "=========================================="
echo "       WATER SCADA - FUXA STARTUP"
echo "=========================================="

log "Initializing SCADA environment..."

# Check Docker
log "Checking Docker engine..."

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

log "SUCCESS: Docker is ready."

# Validate configuration
log "Validating FUXA configuration..."
docker compose config --quiet
log "SUCCESS: Configuration validated."

# Start FUXA
log "Starting FUXA container..."
docker compose up -d

# Wait for the web application
log "Waiting for FUXA web interface..."

READY=false

for attempt in {1..45}; do
    if command -v curl >/dev/null 2>&1; then
        RESPONSE=$(curl -sS -o /dev/null -w "%{http_code}" \
            --max-time 2 http://127.0.0.1:1881/ 2>/dev/null || true)

        if [[ -n "$RESPONSE" && "$RESPONSE" != "000" ]]; then
            READY=true
            break
        fi
    else
        if (echo > /dev/tcp/127.0.0.1/1881) 2>/dev/null; then
            READY=true
            break
        fi
    fi

    if (( attempt % 5 == 0 )); then
        log "FUXA is still initializing..."
    fi

    sleep 2
done

if [[ "$READY" != "true" ]]; then
    log "ERROR: FUXA did not respond on port 1881."
    docker compose logs --tail=40 fuxa || true
    exit 1
fi

echo ""
echo "=========================================="
echo "       SCADA SYSTEM READY"
echo "=========================================="

log "FUXA is responding."
log "Port 1881 is ready."

if [[ -n "${CODESPACE_NAME:-}" ]]; then
    echo ""
    echo "OPEN YOUR SCADA SYSTEM:"
    echo "https://${CODESPACE_NAME}-1881.app.github.dev"
fi

echo ""
log "Startup completed successfully."
log "Full startup log: $LOG_FILE"
echo "=========================================="
