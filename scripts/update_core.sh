#!/bin/sh
# Gets 1Password's core from a release of onepassword-sdk-go, and records where it
# came from in the README next to it. Needs the GitHub CLI, signed in.
#
# Usage: scripts/update_core.sh [VERSION]
#
# With no version, it gets the latest release, and does nothing if that is not
# newer than the core we have. Prints the version we had and the one it got.
set -eu

repo=1Password/onepassword-sdk-go
root=$(cd "$(dirname "$0")/.." && pwd)
core=$root/native/onepassword_nif/core
readme=$core/README.md

fail() { echo "$1" >&2; exit 1; }

old=$(sed -n 's/^- SDK version: \([0-9.]*\) .*/\1/p' "$readme")
[ -n "$old" ] || fail "no SDK version found in $readme"

if [ $# -gt 0 ]; then
  new=$1
else
  # Leaves out drafts and pre-releases.
  tag=$(gh api "repos/$repo/releases/latest" --jq .tag_name)
  new=${tag#v}
fi
echo "$new" | grep -qxE '[0-9]+\.[0-9]+\.[0-9]+' || fail "unexpected version: $new"

if [ $# -eq 0 ]; then
  newest=$(printf '%s\n%s\n' "$old" "$new" | sort -V | tail -n 1)
  if [ "$new" = "$old" ] || [ "$newest" = "$old" ]; then
    echo "The core is up to date: we have $old, and the latest release is $new." >&2
    exit 0
  fi
fi

# Fetch by commit, because a tag can move.
commit=$(gh api "repos/$repo/commits/v$new" --jq .sha)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

fetch() {
  gh api -H "Accept: application/vnd.github.raw" "repos/$repo/contents/$1?ref=$commit" > "$2"
}
fetch internal/wasm/core.wasm "$work/core.wasm"
fetch internal/release/version-build "$work/build"
fetch LICENSE "$work/LICENSE"

# Every WASM file starts with these bytes. Git LFS pointers and error pages do not.
[ "$(head -c 4 "$work/core.wasm" | od -An -tx1 | tr -d ' \n')" = 0061736d ] ||
  fail "the new core is not a WASM file"
build=$(tr -d ' \r\n' < "$work/build")
echo "$build" | grep -qxE '[0-9]+' || fail "unexpected core build: $build"

if command -v sha256sum >/dev/null; then
  sha=$(sha256sum "$work/core.wasm" | cut -d' ' -f1)
else
  sha=$(shasum -a 256 "$work/core.wasm" | cut -d' ' -f1)
fi

sed -e "s/^- SDK version: .*/- SDK version: $new (core build \`$build\`)/" \
  -e "s/^- Commit: .*/- Commit: \`$commit\`/" \
  -e "s/^- SHA-256: .*/- SHA-256: \`$sha\`/" "$readme" > "$work/README.md"
for text in "$new" "$commit" "$sha"; do
  grep -qF "$text" "$work/README.md" || fail "could not record $text in $readme"
done

cp "$work/core.wasm" "$work/LICENSE" "$work/README.md" "$core/"
echo "$old $new"
