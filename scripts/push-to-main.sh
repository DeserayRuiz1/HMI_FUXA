#!/usr/bin/env bash
set -Eeuo pipefail

export TZ=America/Los_Angeles

log() {
    echo "[$(date '+%Y-%m-%d %H:%M:%S %Z')] $*"
}

fail() {
    log "ERROR: $*"
    exit 1
}

ROOT="$(git rev-parse --show-toplevel)" || exit 1
cd "$ROOT"

BRANCH="$(git branch --show-current)"

[[ "$BRANCH" == "main" ]] \
    || fail "Please switch to main before pushing."

git remote get-url origin >/dev/null 2>&1 \
    || fail "GitHub remote origin is unavailable."

# Require a clean staging area before beginning.
git diff --cached --quiet \
    || fail "Already-staged changes found. Review them first."

log "Checking GitHub synchronization..."
git fetch origin main

if ! git merge-base --is-ancestor origin/main HEAD; then
    fail "Local main is behind or diverged from GitHub. Reconcile first."
fi

FUXA_WAS_RUNNING=false

restart_fuxa() {
    if [[ "$FUXA_WAS_RUNNING" == "true" ]]; then
        log "Restarting FUXA..."
        if docker compose up -d fuxa; then
            log "FUXA restarted successfully."
        else
            log "WARNING: Please check FUXA with docker compose ps."
        fi
    fi
}

trap restart_fuxa EXIT

# Stop FUXA only when database changes need saving.
DB_CHANGES="$(git status --porcelain -- fuxa/appdata fuxa/db)"

if [[ -n "$DB_CHANGES" ]]; then
    log "Database changes detected."

    if docker compose ps --services --filter status=running \
        | grep -Fxq fuxa; then
        log "Stopping FUXA for a consistent database backup..."
        docker compose stop fuxa
        FUXA_WAS_RUNNING=true
    fi
fi

log "Staging project updates..."

git add -A

# Never include the changing FUXA activity logs.
git restore --staged -- fuxa/logs 2>/dev/null || true

if git diff --cached --quiet; then
    log "No new file changes to commit."
else
    log "Changes prepared for GitHub:"
    git --no-pager diff --cached --name-status

    git diff --cached --check \
        || fail "Whitespace check failed. Review staged changes."

    MESSAGE="${1:-}"

    if [[ -z "$MESSAGE" ]]; then
        read -r -p "Enter commit message: " MESSAGE
    fi

    [[ -n "$MESSAGE" ]] \
        || fail "Commit message cannot be empty."

    echo ""
    read -r -p "Commit and push these updates to main? [y/N] " ANSWER

    case "$ANSWER" in
        [Yy]|[Yy][Ee][Ss]) ;;
        *)
            git reset
            log "Cancelled. Changes remain in your working files."
            exit 0
            ;;
    esac

    log "Creating commit..."
    git commit -m "$MESSAGE"
fi

log "Pushing updates to GitHub main..."
git push origin main

log "Verifying GitHub commit..."

git fetch origin main

LOCAL_COMMIT="$(git rev-parse HEAD)"
REMOTE_COMMIT="$(git rev-parse origin/main)"

[[ "$LOCAL_COMMIT" == "$REMOTE_COMMIT" ]] \
    || fail "GitHub verification failed."

echo ""
echo "=================================================="
log "SUCCESS: MAIN BRANCH UPDATED AND VERIFIED."
echo "=================================================="
