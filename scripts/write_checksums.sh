#!/bin/sh
# Writes the checksum file that the Hex package needs, from a folder of library
# files. It has the same content as `mix rustler_precompiled.download` writes,
# but needs no Rust.
#
# Usage: scripts/write_checksums.sh DIR
set -eu

dir=$1
root=$(cd "$(dirname "$0")/.." && pwd)
file=$root/checksum-Elixir.OnePassword.Core.Native.exs

sha256() {
  if command -v sha256sum >/dev/null; then sha256sum "$1"; else shasum -a 256 "$1"; fi | cut -d' ' -f1
}

{
  echo "%{"
  for path in "$dir"/libonepassword_nif-*.tar.gz; do
    [ -f "$path" ] || { echo "no library files in $dir" >&2; exit 1; }
    echo "  \"$(basename "$path")\" => \"sha256:$(sha256 "$path")\","
  done
  echo "}"
} > "$file.tmp"
mv "$file.tmp" "$file"
cat "$file"
