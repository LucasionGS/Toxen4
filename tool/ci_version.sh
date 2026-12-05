#!/bin/bash
# Works out the version numbers CI stamps into a release or alpha build with tool/set_version.dart. Nothing is
# committed: the stamp only lives in the CI checkout. docs/release.md explains the scheme.
#
# Usage: tool/ci_version.sh <command>
#   build-number          Print the build number (Android versionCode): the number of commits up to HEAD, or
#                         pubspec.yaml's own build number when that is higher. Needs the full history.
#   alpha <notes file>    Print `publish=`, `version=`, `build-number=` and `previous=` lines for the next
#                         automatic alpha (GITHUB_OUTPUT format) and write its release notes to <notes file>.
#                         Needs the full history and the tags. Prints only `publish=false` (and a notice on
#                         stderr) when pubspec.yaml's version can't have automatic alphas.
#
# The alpha version is <base>-alpha.<N>:
#   pubspec 4.0.0-alpha.K  ->  base 4.0.0, N one above both K and the highest v4.0.0-alpha.* tag
#   pubspec 4.0.0          ->  base 4.0.1 (4.0.0 is out, so development continues towards the next patch)
#   pubspec 4.0.0-beta.1   ->  nothing published: 4.0.0-alpha.N would sort below the beta the app already has
# N is also kept clear of the tags of every GitHub release, drafts included (a run cut off while publishing can
# leave a draft with no tag), when GH_REPO or GITHUB_REPOSITORY (owner/name) is set and `gh` can read the
# releases (GH_TOKEN, with contents: write to see drafts). GITHUB_REPOSITORY also adds a compare link to the notes.
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# Shown at the top of every automatic alpha, so it can't be mistaken for a release. The marker comment is how
# the publish workflow tells automatic alphas apart from hand-made ones when it deletes old ones
ALPHA_MARKER="<!-- toxen-alpha-channel -->"
# How many commits the notes list before cutting the list short
MAX_COMMITS=100

# Prints pubspec.yaml's version line value, e.g. 4.0.0-alpha.0+1
pubspec_version() {
  sed -nE 's/^version:[[:space:]]*([^[:space:]]+).*/\1/p' "$ROOT_DIR/pubspec.yaml"
}

# Prints the build number: the commit count, or pubspec's build number when that is higher
version_build_number() {
  local PUBSPEC
  PUBSPEC="$(pubspec_version)"
  local PUBSPEC_BUILD=0
  if [[ "$PUBSPEC" == *+* ]]; then PUBSPEC_BUILD="${PUBSPEC##*+}"; fi
  if [[ "$(git -C "$ROOT_DIR" rev-parse --is-shallow-repository)" == "true" ]]; then
    echo "The checkout is shallow, so the commit count would be wrong. Check out with fetch-depth: 0." >&2
    return 1
  fi
  local COUNT
  COUNT="$(git -C "$ROOT_DIR" rev-list --count HEAD)"
  if (( PUBSPEC_BUILD > COUNT )); then echo "$PUBSPEC_BUILD"; else echo "$COUNT"; fi
}

# Prints the tag name of every release of the repository, drafts included. Prints nothing outside CI
release_tags() {
  local REPO="${GH_REPO:-${GITHUB_REPOSITORY:-}}"
  if [[ -z "$REPO" ]]; then return 0; fi
  if ! command -v gh > /dev/null; then
    echo "gh isn't installed, so the next alpha number only considers the tags." >&2
    return 0
  fi
  gh api --paginate "repos/$REPO/releases?per_page=100" --jq '.[].tag_name'
}

# Prints the next alpha version and writes its notes to $1
version_alpha() {
  local NOTES_FILE="$1"
  local PUBSPEC
  PUBSPEC="$(pubspec_version)"
  local SEMVER="${PUBSPEC%%+*}"
  if [[ ! "$SEMVER" =~ ^([0-9]+)\.([0-9]+)\.([0-9]+)(-(.+))?$ ]]; then
    echo "Could not read a version like 4.0.0-alpha.0+1 from pubspec.yaml (found \"$PUBSPEC\")." >&2
    return 1
  fi
  local MAJOR="${BASH_REMATCH[1]}" MINOR="${BASH_REMATCH[2]}" PATCH="${BASH_REMATCH[3]}" PRE="${BASH_REMATCH[5]}"
  local BASE FLOOR=0
  if [[ -z "$PRE" ]]; then
    BASE="$MAJOR.$MINOR.$((PATCH + 1))"
  elif [[ "$PRE" =~ ^alpha(\.([0-9]+))?$ ]]; then
    BASE="$MAJOR.$MINOR.$PATCH"
    FLOOR="${BASH_REMATCH[2]:-0}"
  else
    # Not an error: the build and checks still run, only nothing is published
    local NOTICE
    NOTICE="pubspec.yaml is at $SEMVER, so this push isn't published as an alpha. Automatic alphas only \
follow an alpha or a released version, because $MAJOR.$MINOR.$PATCH-alpha.N would sort below $SEMVER \
and installed apps would never take it. Release $MAJOR.$MINOR.$PATCH, or set pubspec.yaml to the next \
version's alpha with tool/set_version.dart."
    if [[ -n "${GITHUB_ACTIONS:-}" ]]; then echo "::notice::$NOTICE" >&2; else echo "$NOTICE" >&2; fi
    echo "publish=false"
    return 0
  fi

  # The highest N among v<base>-alpha.N tags and releases (drafts too), manual or automatic, so a new alpha
  # never reuses a name. Read into variables first so a failing `git` or `gh` stops the script
  local TAGS RELEASE_TAGS
  TAGS="$(git -C "$ROOT_DIR" tag --list "v$BASE-alpha.*")"
  RELEASE_TAGS="$(release_tags)"
  local HIGHEST="$FLOOR" TAG N
  while IFS= read -r TAG; do
    N="${TAG#"v$BASE-alpha."}"
    [[ "$N" =~ ^[0-9]+$ ]] || continue
    if (( N > HIGHEST )); then HIGHEST="$N"; fi
  done <<< "$TAGS"$'\n'"$RELEASE_TAGS"
  local VERSION="$BASE-alpha.$((HIGHEST + 1))"

  # The newest alpha of any base, for "changes since"
  local PREVIOUS=""
  while IFS= read -r TAG; do
    if [[ "$TAG" =~ ^v[0-9]+\.[0-9]+\.[0-9]+-alpha\.[0-9]+$ ]]; then PREVIOUS="$TAG"; break; fi
  done < <(git -C "$ROOT_DIR" tag --list "v*-alpha.*" --sort=-v:refname)

  local BUILD_NUMBER
  BUILD_NUMBER="$(version_build_number)"
  alpha_notes "$VERSION" "$PREVIOUS" > "$NOTES_FILE"

  echo "publish=true"
  echo "version=$VERSION"
  echo "build-number=$BUILD_NUMBER"
  echo "previous=$PREVIOUS"
}

# Prints the release notes of alpha $1, listing the commits since tag $2 (empty for none)
alpha_notes() {
  local VERSION="$1" PREVIOUS="$2"
  local HEAD_SHA
  HEAD_SHA="$(git -C "$ROOT_DIR" rev-parse HEAD)"
  local RANGE=(HEAD) HEADING="Recent changes"
  if [[ -n "$PREVIOUS" ]]; then
    RANGE=("$PREVIOUS..HEAD")
    HEADING="Changes since $PREVIOUS"
  fi
  local TOTAL
  TOTAL="$(git -C "$ROOT_DIR" rev-list --count --no-merges "${RANGE[@]}")"
  local LIMIT="$MAX_COMMITS"
  if [[ -z "$PREVIOUS" ]]; then LIMIT=20; fi

  echo "$ALPHA_MARKER"
  echo "> [!WARNING]"
  echo "> **Automatic development build, with no promises of anything working.** It was built from \`master\` at" \
    "\`${HEAD_SHA:0:7}\` without any testing beyond CI, and may crash, lose settings or not start. Use a" \
    "regular release for anything you rely on."
  echo
  echo "Installed alpha builds (Windows, macOS, the Linux tarball and Android) find and install the newest alpha" \
    "themselves; Android asks you to confirm the install. Only the newest few alphas are kept here."
  echo
  echo "## $HEADING"
  echo
  if (( TOTAL == 0 )); then
    echo "No new commits; this build only repeats $PREVIOUS."
  else
    git -C "$ROOT_DIR" log --no-merges --max-count="$LIMIT" --format="- %s (%h)" "${RANGE[@]}"
    if (( TOTAL > LIMIT )); then echo "- ...and $((TOTAL - LIMIT)) earlier commits"; fi
  fi
  if [[ -n "$PREVIOUS" && -n "${GITHUB_REPOSITORY:-}" ]]; then
    echo
    echo "**Full diff:** https://github.com/$GITHUB_REPOSITORY/compare/$PREVIOUS...$HEAD_SHA"
  fi
  echo
  echo "Version $VERSION"
}

case "${1:-}" in
  build-number)
    version_build_number
    ;;
  alpha)
    if [[ -z "${2:-}" ]]; then
      echo "Prints the next automatic alpha version and writes its release notes." >&2
      echo "Usage: tool/ci_version.sh alpha <notes file>" >&2
      exit 2
    fi
    version_alpha "$2"
    ;;
  *)
    echo "Usage: tool/ci_version.sh build-number | alpha <notes file>" >&2
    exit 2
    ;;
esac
