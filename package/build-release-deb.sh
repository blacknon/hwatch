#!/usr/bin/env bash
set -euo pipefail

# Package the standalone x86_64 musl binary for GitHub Releases.
version="${1:?missing version}"
binary="${2:?missing binary}"
output="${3:?missing output path}"
workdir="$(mktemp -d)"
trap 'rm -rf "$workdir"' EXIT
root="$workdir/hwatch"

export LC_ALL=C
readelf -h "$binary" | grep -q 'Machine:.*X86-64'
if readelf -l "$binary" | grep -q INTERP; then
  echo "Expected a statically linked musl binary" >&2
  exit 1
fi

install -Dm755 "$binary" "$root/usr/bin/hwatch"
x86_64-linux-gnu-strip --strip-unneeded "$root/usr/bin/hwatch"
install -Dm644 completion/bash/hwatch-completion.bash "$root/usr/share/bash-completion/completions/hwatch"
install -Dm644 completion/fish/hwatch.fish "$root/usr/share/fish/vendor_completions.d/hwatch.fish"
install -Dm644 completion/zsh/_hwatch "$root/usr/share/zsh/vendor-completions/_hwatch"
install -Dm644 package/debian/copyright "$root/usr/share/doc/hwatch/copyright"
mkdir -p "$root/DEBIAN" "$root/usr/share/man/man1"
gzip -9n -c man/hwatch.1 > "$root/usr/share/man/man1/hwatch.1.gz"
gzip -9n -c package/debian/changelog > "$root/usr/share/doc/hwatch/changelog.Debian.gz"
(
  cd "$root"
  find usr -type f -print0 | sort -z | xargs -0 md5sum > DEBIAN/md5sums
)

# This binary is built from Cargo.lock, outside the Debian Rust packaging system.
dpkg-gencontrol -phwatch -cpackage/debian/control -lpackage/debian/changelog \
  -v"$version" -P"$root" -f"$workdir/files" -DArchitecture=amd64 \
  -Vshlibs:Depends= -Vmisc:Depends= -Vcargo:Static-Built-Using= -UBuilt-Using -USource
dpkg-deb --root-owner-group -Zxz --build "$root" "$output"
