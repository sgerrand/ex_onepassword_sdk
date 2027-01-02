#!/bin/sh
# Builds the Rust library for one target and packs it the way that
# rustler_precompiled expects.
#
# Usage: scripts/build_nif.sh TARGET [OUTPUT_DIR]
#
# Linux targets build in Docker, so that the result works on older systems.
# macOS targets need a Mac.
set -eu

target=$1
root=$(cd "$(dirname "$0")/.." && pwd)
out=${2:-$root/dist}
crate=native/onepassword_nif
nif=2.15
rust=1.98

version=$(sed -n 's/^  @version "\(.*\)"$/\1/p' "$root/mix.exs")
[ -n "$version" ] || { echo "no version found in mix.exs" >&2; exit 1; }

mkdir -p "$out"
out=$(cd "$out" && pwd)
build=$out/build-$target
mkdir -p "$build"

in_docker() {
  platform=$1 image=$2 setup=$3 flags=$4
  docker run --rm --platform "$platform" \
    -v "$root:/src:ro" -v "$build:/build" -w "/src/$crate" \
    -e CARGO_TARGET_DIR=/build -e CARGO_HOME=/build/cargo \
    -e RUSTLER_NIF_VERSION="$nif" -e RUSTFLAGS="$flags" \
    "$image" sh -euc "$setup
      cargo build --release --locked --target $target
      chown -R $(id -u):$(id -g) /build"
}

# Debian 11 has glibc 2.31, so the result runs on that version and later.
debian=rust:$rust-bullseye
alpine=rust:$rust-alpine
alpine_setup="apk add --no-cache build-base cmake linux-headers perl"

case $target in
  aarch64-unknown-linux-gnu)  in_docker linux/arm64 "$debian" "" "" ;;
  x86_64-unknown-linux-gnu)   in_docker linux/amd64 "$debian" "" "" ;;
  # musl links everything statically by default, and then cannot make a library.
  aarch64-unknown-linux-musl) in_docker linux/arm64 "$alpine" "$alpine_setup" "-C target-feature=-crt-static" ;;
  x86_64-unknown-linux-musl)  in_docker linux/amd64 "$alpine" "$alpine_setup" "-C target-feature=-crt-static" ;;
  *-apple-darwin)
    # The Erlang VM provides the missing symbols when it loads the library.
    cd "$root/$crate"
    CARGO_TARGET_DIR=$build RUSTLER_NIF_VERSION=$nif \
      RUSTFLAGS="-C link-arg=-undefined -C link-arg=dynamic_lookup" \
      cargo build --release --locked --target "$target"
    ;;
  *) echo "unknown target: $target" >&2; exit 1 ;;
esac

case $target in
  *-apple-darwin) built=libonepassword_nif.dylib ;;
  *) built=libonepassword_nif.so ;;
esac

# Erlang wants ".so" on macOS too.
name=libonepassword_nif-v$version-nif-$nif-$target.so
cp "$build/$target/release/$built" "$build/$name"
# On a Mac, tar adds a file of Mac metadata and can store the library in a format
# that Erlang cannot unpack. These settings stop both. GNU tar accepts them too.
COPYFILE_DISABLE=1 tar --format=ustar -czf "$out/$name.tar.gz" -C "$build" "$name"
echo "$out/$name.tar.gz"
