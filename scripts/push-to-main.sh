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

# Previously staged changes are allowed.
# The script will include them in the review and commit.
log "Checking existing staged changes..."

log "Checking GitHub synchronization..."
git fetch origin main

if ! git merge-base --is-ancestor origin/main HEAD; then
    fail "Local main is behind or diverged from GitHub. Reconcile first."
fi


# Stop FUXA only when database changes need saving.
DB_CHANGES="$(git status --porcelain -- fuxa/appdata fuxa/db)"

if [[ -n "$DB_CHANGES" ]]; then
    log "Database changes detected."

    if docker compose ps --services --filter status=running \
        | grep -Fxq fuxa; then
        log "Stopping FUXA for a consistent database backup..."
        docker compose stop fuxa
        log "FUXA will remain stopped after backup."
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

    if ! git diff --cached --check; then
        log "ERROR: Whitespace validation failed."
        log "Your staged changes have been preserved."
        log "Fix the reported formatting issues and run this script again."
        log "FUXA remains stopped until you restart it."
        exit 1
    fi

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
            log "If FUXA is stopped, restart it using scripts/restart-fuxa.sh."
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
log "FUXA was not restarted automatically."
log "To restart it, run: bash scripts/restart-fuxa.sh"
echo "=================================================="
