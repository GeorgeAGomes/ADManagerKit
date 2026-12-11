#!/usr/bin/env bash
set -euo pipefail

# ---------------------------------------------------------------------------
# bump_version.sh — semver bump using Git tags as source of truth
# Usage: bump_version.sh [patch|minor|major] [alpha|beta|""]
# ---------------------------------------------------------------------------

BUMP="${1:-patch}"
PRE="${2:-}"   # e.g. "alpha", "beta", or "" for stable

# --- validate working tree ---------------------------------------------------
# --porcelain also catches untracked files, which git diff does not.
if [[ -n "$(git status --porcelain)" ]]; then
  echo "error: working tree is not clean. commit, stash or remove your changes (untracked files too) first." >&2
  exit 1
fi

# --- discover latest stable semver tag (X.Y.Z only) -------------------------
LATEST=$(git tag --list '[0-9]*.[0-9]*.[0-9]*' \
           | grep -E '^[0-9]+\.[0-9]+\.[0-9]+$' \
           | sort -t. -k1,1n -k2,2n -k3,3n \
           | tail -n1 || true)

if [[ -z "$LATEST" ]]; then
  LATEST="0.0.0"
  echo "no existing semver tag found — starting from 0.0.0"
fi

IFS='.' read -r MAJOR MINOR PATCH <<< "$LATEST"

# --- bump -------------------------------------------------------------------
case "$BUMP" in
  major) MAJOR=$((MAJOR + 1)); MINOR=0; PATCH=0 ;;
  minor) MINOR=$((MINOR + 1)); PATCH=0 ;;
  patch) PATCH=$((PATCH + 1)) ;;
  *)
    echo "error: unknown bump type '$BUMP'. use patch, minor, or major." >&2
    exit 1 ;;
esac

BASE="${MAJOR}.${MINOR}.${PATCH}"

# --- resolve pre-release tag (auto-increment N in X.Y.Z-pre.N) --------------
if [[ -n "$PRE" ]]; then
  # find highest existing X.Y.Z-pre.N
  LAST_N=$(git tag --list "${BASE}-${PRE}.*" \
             | grep -E "^${BASE}-${PRE}\.[0-9]+$" \
             | sed "s/^${BASE}-${PRE}\.//" \
             | sort -n \
             | tail -n1 || true)
  N=$(( ${LAST_N:-0} + 1 ))
  NEW_TAG="${BASE}-${PRE}.${N}"
else
  NEW_TAG="${BASE}"
fi

echo "current: ${LATEST}"
echo "new:     ${NEW_TAG}  (${BUMP} bump${PRE:+ / ${PRE}})"

# --- release notes from CHANGELOG.md -----------------------------------------
# Uses the "## [X.Y.Z-pre.N]" section if there is one, otherwise "## [X.Y.Z]".
changelog_section() {
  [[ -f CHANGELOG.md ]] || return 0
  awk -v v="$1" 'index($0, "## [" v "]") == 1 {found=1; next} /^## \[/ {if (found) exit} found {print}' CHANGELOG.md
}

NOTES="$(changelog_section "$NEW_TAG")"
[[ -z "${NOTES//[[:space:]]/}" ]] && NOTES="$(changelog_section "$BASE")"
if [[ -z "${NOTES//[[:space:]]/}" ]]; then
  echo "error: CHANGELOG.md has no section for [${NEW_TAG}] or [${BASE}]." >&2
  echo "       move the [Unreleased] entries under '## [${BASE}] - $(date +%F)', commit, and run again." >&2
  exit 1
fi

if ! command -v gh >/dev/null 2>&1; then
  echo "error: GitHub CLI (gh) not found. install it with 'brew install gh' and run 'gh auth login'." >&2
  exit 1
fi

# Checked before tagging: a pushed tag without its release is hard to undo.
if ! gh auth status >/dev/null 2>&1; then
  echo "error: GitHub CLI is not logged in. run 'gh auth login' and try again." >&2
  exit 1
fi

# --- create and push tag -----------------------------------------------------
git tag "$NEW_TAG"
git push origin "$NEW_TAG"
echo "tag '$NEW_TAG' created and pushed."

# --- GitHub release (local, no GitHub Actions) --------------------------------
PRERELEASE_FLAG=()
[[ -n "$PRE" ]] && PRERELEASE_FLAG=(--prerelease)
gh release create "$NEW_TAG" --title "$NEW_TAG" --notes "$NOTES" --verify-tag ${PRERELEASE_FLAG[@]+"${PRERELEASE_FLAG[@]}"}
echo "GitHub release '$NEW_TAG' created."
