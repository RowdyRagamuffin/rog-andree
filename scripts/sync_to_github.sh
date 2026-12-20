#!/usr/bin/env bash
# ==============================================================================
# sync_to_github.sh: Atomic Git Sync Pipeline for rog-andree
# Works across /home/stevenandree/Server/rog-andree, /home/rog-andree/Server/rog-andree, and Termux.
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
WORKSTATION_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"

# 1. Execute local quality gate
bash "${SCRIPT_DIR}/validate.sh"

echo "=== [Sync Pipeline] Synchronizing to GitHub (rog-andree) ==="
echo "Repository Root: ${WORKSTATION_ROOT}"

cd "${WORKSTATION_ROOT}"

# 2. Ensure this directory is a git repository
if [[ ! -d ".git" && ! -f ".git" ]]; then
    echo "ERROR: ${WORKSTATION_ROOT} is not a git repository!" >&2
    exit 1
fi

# 3. Guard against concurrent git/Syncthing lock files
if [[ -e ".git/index.lock" ]]; then
    echo "ERROR: Detected '.git/index.lock' in ${WORKSTATION_ROOT}." >&2
    echo "Another git process or Syncthing sync may be active. Wait for it to finish before syncing." >&2
    exit 1
fi

# 4. Guard against unresolved Syncthing conflict files
CONFLICT_FILES="$(find "${WORKSTATION_ROOT}" -path "${WORKSTATION_ROOT}/.git" -prune -o -name "*sync-conflict*" -print)"
if [[ -n "${CONFLICT_FILES}" ]]; then
    echo "ERROR: Unresolved Syncthing conflict file(s) detected in rog-andree:" >&2
    printf '%s\n' "${CONFLICT_FILES}" >&2
    echo "Resolve and remove these conflict files before syncing to GitHub." >&2
    exit 1
fi

# 5. Verify remote configuration points to rog-andree
if ! git remote get-url origin >/dev/null 2>&1; then
    echo "ERROR: Git remote 'origin' is not configured in ${WORKSTATION_ROOT}!" >&2
    exit 1
fi

TARGET_REMOTE_URL="$(git remote get-url origin)"
echo "Target Remote:   ${TARGET_REMOTE_URL}"
if [[ "${TARGET_REMOTE_URL}" != *"rog-andree"* ]]; then
    echo "ERROR: Expected 'origin' remote to point to 'rog-andree', got '${TARGET_REMOTE_URL}'!" >&2
    exit 1
fi

# 6. Configure git user if unset
if [[ -z "$(git config user.name || true)" ]]; then
    git config user.name "Steven Andree"
fi
if [[ -z "$(git config user.email || true)" ]]; then
    git config user.email "stevenandree@outlook.com"
fi

# 7. Stage all changes
git add -A

# 8. Commit staged changes if present
if git diff --cached --quiet; then
    echo "No local working-tree changes to commit."
else
    COMMIT_MSG="${1:-chore(rog-andree): sync updates $(date +%Y-%m-%d)}"
    echo "Committing staged changes: '${COMMIT_MSG}'..."
    git commit -m "${COMMIT_MSG}"
fi

# 9. Push to target GitHub repository only if local branch is ahead (or has no upstream ref yet)
CURRENT_BRANCH="$(git rev-parse --abbrev-ref HEAD)"
if [[ "${CURRENT_BRANCH}" == "HEAD" ]]; then
    echo "ERROR: Repository is in a detached HEAD state. Checkout a branch before syncing." >&2
    exit 1
fi

UPSTREAM_REF="origin/${CURRENT_BRANCH}"
if git rev-parse --verify "${UPSTREAM_REF}" >/dev/null 2>&1; then
    AHEAD_COUNT="$(git rev-list --count "${UPSTREAM_REF}..HEAD")"
    if [[ "${AHEAD_COUNT}" -gt 0 ]]; then
        echo "Pushing ${AHEAD_COUNT} commit(s) on branch '${CURRENT_BRANCH}' to origin..."
        git push origin "${CURRENT_BRANCH}"
    else
        echo "Branch '${CURRENT_BRANCH}' is already up to date with '${UPSTREAM_REF}'. Nothing to push."
    fi
else
    echo "Pushing branch '${CURRENT_BRANCH}' to origin (setting upstream)..."
    git push -u origin "${CURRENT_BRANCH}"
fi

echo "=== [Sync Pipeline] Successfully synchronized rog-andree to GitHub! ==="
