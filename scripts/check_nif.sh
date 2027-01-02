#!/bin/sh
# Loads a library that scripts/build_nif.sh made, and runs the 1Password core in
# it. Installs it the way the Hex package does, so a bad file name or checksum
# fails too. Needs no 1Password account.
#
# Usage: scripts/check_nif.sh TARGET [LIBRARY_DIR]
#
# Linux targets run in Docker. macOS targets need Elixir, and a Mac of that kind.
set -eu

target=$1
root=$(cd "$(dirname "$0")/.." && pwd)
dir=$(cd "${2:-$root/dist}" && pwd)

version=$(sed -n 's/^  @version "\(.*\)"$/\1/p' "$root/mix.exs")
file=libonepassword_nif-v$version-nif-2.15-$target.so.tar.gz
[ -f "$dir/$file" ] || { echo "$dir/$file is missing" >&2; exit 1; }

# Work on a copy, so that the checksum file and build output stay out of the repo.
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
mkdir "$work/app" "$work/libs"
cp "$dir/$file" "$work/libs/"
cp -R "$root/mix.exs" "$root/mix.lock" "$root/lib" "$root/scripts" "$work/app/"
"$work/app/scripts/write_checksums.sh" "$work/libs" >/dev/null

cat > "$work/app/check.exs" <<'EOF'
[target] = System.argv()
{:ok, loaded} = RustlerPrecompiled.target()
true = String.ends_with?(loaded, target) || raise "this machine runs #{loaded}, not #{target}"

{:ok, password} = OnePassword.Secrets.generate_password()
true = String.length(password) > 0
:ok = OnePassword.Secrets.validate_reference("op://vault/item/field")
{:error, %{type: :invalid_reference}} = OnePassword.Secrets.validate_reference("nope")
IO.puts("#{target} works on Elixir #{System.version()}, OTP #{System.otp_release()}")
EOF

run="mix local.hex --force --if-missing && mix deps.get --only prod --check-locked && mix run check.exs $target"
# The core must also load where its cache folder cannot be made, as in a container
# with a read-only disk. Not even root can make a folder inside /dev/null.
run="$run && echo 'Again, with no home folder:' && env -u XDG_CACHE_HOME -u EXTISM_CACHE_CONFIG \
  HOME=/dev/null/none elixir -pa '_build/prod/lib/*/ebin' check.exs $target"

in_docker() {
  # Copied inside the container, so that root owns no files outside it.
  docker run --rm --platform "$1" -v "$work:/work:ro" -e MIX_ENV=prod \
    -e RUSTLER_PRECOMPILED_GLOBAL_CACHE_PATH=/work/libs \
    "$2" sh -euc "cp -R /work/app /app; cd /app; $run"
}

debian=hexpm/elixir:1.20.5-erlang-28.5.0.11-debian-bookworm-20261218
alpine=hexpm/elixir:1.18.6-erlang-26.2.5.21-alpine-3.25.1

case $target in
  aarch64-unknown-linux-gnu)  in_docker linux/arm64 "$debian" ;;
  x86_64-unknown-linux-gnu)   in_docker linux/amd64 "$debian" ;;
  aarch64-unknown-linux-musl) in_docker linux/arm64 "$alpine" ;;
  x86_64-unknown-linux-musl)  in_docker linux/amd64 "$alpine" ;;
  *-apple-darwin)
    cd "$work/app"
    export MIX_ENV=prod RUSTLER_PRECOMPILED_GLOBAL_CACHE_PATH="$work/libs"
    sh -euc "$run"
    ;;
  *) echo "unknown target: $target" >&2; exit 1 ;;
esac
